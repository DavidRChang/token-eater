class_name ComboCounter
extends Node2D
## 連吃計數器（juice moment "combo"，數字見 Juice.COMBO；2026-11-09 David：把 Daniel 預告片裡的
## 「COMBO ×27 / +270,000 tokens」做進遊戲，樣子照 ads/video/src/Overlays.tsx 的 Combo）。
## 三行字疊在一起、整塊歪 6°：「COMBO」（中文「連吃」）/ 金色大字「×N」/「+N tokens」（中文「+N 萬 token」）；坐在雞上面、尾巴那側。
## Main._on_bite 每一口叫 bite()：第 min_combo 口跳出來（一出來就是 ×3），之後每口 ×N 那行彈一下；
## 回傳 true = 計數器在畫面上、這口不用飄「+1」。
## 一趟一趟算（2026-12-03 Daniel：進化不該斷連吃；雞在想事情也不斷——prompt 是玩家送出去的，後面是 AI 自己在想）：
## Claude 還在做事（在忙、在問你）就不收：在忙的時候她一兩顆慢慢啄（CoinQueue 想事情慢慢啄），字一直亮著；
## 她停下來等（在問你、借滿了）的時候字淡成 wait_alpha，下一口亮回來；
## 大演出（進化、消風、變身、合成）字先收起來、口數記著，演完下一口在新位置彈回來接著數；
## Claude 閒下來、她吃完 hold_sec 秒內沒有新的一口 → 縮小淡出、歸零；睡著、看不到她 → 立刻收。
## B 的里程碑：×10、×25、×50，之後每 100 口一個（×100、×200…；2026-11-16 David 把 ×10／×25／×50 加回來）：換色、彈更大、冒星星與衝擊波、整塊抖，
## 發 milestone（帶 cha-ching 的音高：一個里程碑高一階，大調音階 do re mi fa so la 往上爬；這裡不碰音效，Main 接這個訊號播）。
## 只看不點：Label 全部 MOUSE_FILTER_IGNORE、不在 Main._hit_at 裡。座標是 World 的（跟「+1」一樣跟著視窗縮放）。

signal milestone(n: int, tier: int, ding_pitch: float)   # 這口 ×n 跨過第 tier 個里程碑（0 起算）；ding_pitch = 那聲「叮」的 pitch_scale

const FONT_PATH := "res://assets/fonts/Fredoka-Variable.ttf"   # 可變字重 300–700（= Steam/fonts/Fredoka-Bold.ttf），這裡用 700
const DailyBurn := preload("res://scripts/DailyBurn.gd")   # 今天最好的連吃（分享胖胖卡，2026-12-04）
const LINE_H := 1.08            # 行高 × 字級（CSS lineHeight 1.08）
const GAP_LABEL := -6.0 / 128.0  # 「COMBO」與 ×N 之間（× ×N 字級；預告片 marginTop -6 @ 128 px）
const GAP_TOKENS := -4.0 / 128.0 # ×N 與 token 那行之間（marginTop -4）

## 跑馬燈彩虹（2026-11-11 David：「rainbow should be full looped in 1 second and gradient running like those signs」）：
## 沿字的 x 一道彩虹漸層（span px 一整圈），每秒往右跑 hz 圈；flash 1 = 全白（跨里程碑那下從白閃回來）。
const RAINBOW_SHADER := """
shader_type canvas_item;
uniform float hz = 1.0;
uniform float span = 135.0;
uniform float sat = 0.6;
uniform float flash = 0.0;
varying float vx;

void vertex() {
	vx = VERTEX.x;
}

vec3 hsv(float h, float s, float v) {
	vec3 p = abs(fract(vec3(h) + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return v * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), s);
}

void fragment() {
	vec3 rb = mix(hsv(fract(vx / span - TIME * hz), sat, 1.0), vec3(1.0), flash);
	float fill = smoothstep(0.3, 0.9, dot(COLOR.rgb, vec3(0.299, 0.587, 0.114)));   // 白的字填才上色，墨色外框／陰影不動
	COLOR.rgb *= mix(vec3(1.0), rb, fill);
}
"""

static var _font: Font

var count := 0                  # 這一批連吃幾口（還沒到 min_combo 也照數）
var book := "claude"            # DailyBurn 記在哪一本（主視窗那隻 "claude"；CoopHen 那幾隻 = 帳號 id，同 DailyBurn.add）
var extra_hold_sec := 0.0       # 額外連吃緩衝秒數（Antigravity 靠紀錄推狀態、沒有 Claude 的 2 秒尾段，多給 2.5 秒防短暫換手斷連吃）
var _hen: Hen
var _cfg: AppConfig
var _tokens_per := 10000
var _p := {}                    # 這一批的演出數字（第一口查 Juice.preset，一批之內不換）
var _showing := false
var _since_bite := 0.0          # 上一口到現在幾秒（遊戲時間）
var _idle_t := 0.0              # 她沒在吃、Claude 也沒在做事幾秒了（到 hold_sec 收）
var _wait_t := 0.0              # 她沒在吃幾秒了（Claude 還在做事：到 hold_sec 淡一點）
var _tier := -1                 # B：過了第幾個里程碑（-1 = 還沒）
var _anchor := Vector2.ZERO     # 整塊中心（World 座標；跳出來時算一次，之後只在變寬時往內夾）
var _block: Node2D              # 整塊：歪斜、彈進彈出的縮放、抖
var _num_holder: Node2D         # ×N 那行：每口彈一下
var _label: Label
var _num: Label
var _tokens: Label
var _num_ls: LabelSettings      # ×N 的字設定（B 換色用自己這份）
var _tw: Tween                  # 進場／收
var _tw_punch: Tween
var _tw_shake: Tween
var _tw_color: Tween            # 跨里程碑：×N 從白閃到新顏色
var _tw_dim: Tween              # 等 Claude：整塊淡一點／下一口亮回來
var _dimmed := false
var _rainbow := false           # B：×1000 起 ×N 是跑馬燈彩虹（RAINBOW_SHADER）
var _rainbow_mat: ShaderMaterial


## 字：Fredoka 700，中日韓文（連吃、萬）缺字退回系統字（DashUI.font，照介面語言挑字型）。沒匯入過（.ttf 剛加、還沒 --import）就整個用系統字。
static func font() -> Font:
	if _font == null:
		var base: FontFile = null
		if ResourceLoader.exists(FONT_PATH):
			base = load(FONT_PATH) as FontFile
		if base == null:
			push_warning("找不到 %s（要先 --import？）：連吃計數器改用系統字" % FONT_PATH)
			_font = DashUI.font(700)
		else:
			var v := FontVariation.new()
			v.base_font = base
			v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700}
			v.fallbacks = [DashUI.font(700)]
			_font = v
	return _font


## 第 tier 個里程碑的音高（pitch_scale）：ding_steps 是比 combo_ding 原音高幾個半音（大調 do re mi fa so la ti = 0, 2, 4, 5, 7, 9, 11，
## 再上一個八度 12…；負的 = 比原音低）；一個比一個高，里程碑比 ding_steps 多就停在最後一個音（×2000 的大批也不會爬到刺耳）。
static func ding_pitch(steps: Array, tier: int) -> float:
	if steps.is_empty():
		return 1.0
	return pow(2.0, float(steps[clampi(tier, 0, steps.size() - 1)]) / 12.0)


## 「+N tokens」那行的數字：英文千分位（270,000）；中文、日文（万）、韓文（만）都用萬（27，不整除留一位小數）。
static func token_text(tokens: int, lang: String) -> String:
	var num := ""
	if lang in ["zh", "ja", "ko"]:
		num = str(roundi(tokens / 10000.0)) if tokens % 10000 == 0 else String.num(tokens / 10000.0, 1)
	else:
		num = PyCompat.commas(tokens)
	return Lang.t("+%s 萬 token") % [num]


func setup(hen: Hen, cfg: AppConfig) -> void:
	_hen = hen
	_cfg = cfg
	_tokens_per = cfg.tokens_per_count if cfg != null else 10000
	_block = Node2D.new()
	_block.visible = false
	add_child(_block)
	_label = _make_label()
	_block.add_child(_label)
	_num_holder = Node2D.new()
	_block.add_child(_num_holder)
	_num = _make_label()
	_num_holder.add_child(_num)
	_tokens = _make_label()
	_block.add_child(_tokens)


func showing() -> bool:
	return _showing


## 整塊（含歪斜）現在佔的地方（父節點座標 = World）；沒在畫面上 = 空的 Rect2。多 AI 大餐的牌子（FeastBadge）照這個閃開。
func block_rect() -> Rect2:
	if not _showing:
		return Rect2()
	var s := _rotated_size()
	return Rect2(_anchor - s / 2.0, s)


## 照用量換位置時這個帳號換視窗住（Main._sync_coops）：這趟連吃帶過去，不斷（2026-12-09 David：「Walking should not break the combo」）。
## carry() = 現在這趟；restore() = 接手（空的 = 歸零）。口數、里程碑顏色、淡著等都接上，不重演彈出來以外的東西。
func carry() -> Dictionary:
	return {"count": count, "p": _p, "tier": _tier, "rainbow": _rainbow, "showing": _showing, "dimmed": _dimmed}


func restore(d: Dictionary) -> void:
	var dimmed := bool(d.get("dimmed", false))
	_end()
	count = int(d.get("count", 0))
	if count == 0:
		return
	_p = d.get("p", {})
	_tier = int(d.get("tier", -1))
	_rainbow = bool(d.get("rainbow", false))
	_since_bite = 0.0
	_idle_t = 0.0
	_wait_t = 0.0
	if bool(d.get("showing", false)) and _hen != null and _hen.is_visible_in_tree():
		_refresh()
		_pop_in()
		if dimmed:
			_dim(true)


## 一口。回傳 true = 計數器在畫面上（Main 這口就不飄「+1」）。
func bite() -> bool:
	if count == 0:
		_p = Juice.preset(_cfg, "combo")
		_tier = -1
	if _p.get("off", false) or _hen == null or not _hen.is_visible_in_tree():
		_end()   # 看不到她（待機畫面）：已經在畫面上的也收掉，不要卡著
		return false
	count += 1
	_since_bite = 0.0
	_idle_t = 0.0
	if count < int(_p.min_combo):
		return false
	DailyBurn.note_combo(book, count)   # 分享胖胖卡：今天最好的連吃（只記看得見的 ×N，演出中照數的也算）
	Telemetry.record_milestone(Telemetry.BEST_COMBO, count)   # Steam stat: best visible combo ever (a max; repeats are free)
	if _hen.state in Hen.SHOWS:
		return bool(_p.get("hide_plus_one", true))   # 演出中（不 hold 硬幣的樣式）：照數，演完下一口再彈出來
	_refresh()
	if not _showing:
		_pop_in()
	elif _dimmed:
		_dim(false)
	var crossed := _update_tier()
	_punch(float(_p.get("milestone_punch", _p.punch)) if crossed else float(_p.punch))
	if crossed:
		_celebrate()
	return bool(_p.get("hide_plus_one", true))


func _process(delta: float) -> void:
	if count == 0:
		return
	_since_bite += delta
	if _hen.napping() or _hen.state == "sleep" or not _hen.is_visible_in_tree():
		_end()   # 睡著（離線、額度用完）、待機畫面：這趟到此為止
		return
	if _hen.state in Hen.SHOWS:
		_idle_t = 0.0
		_hide()   # 大演出：字先收起來、口數記著（她可能變大了，演完下一口重新找位置彈出來）
		return
	# 她在吃、還有口等著吃（想事情的泡泡、演出排隊時 hold 住）、AI 在想她慢慢啄（2026-12-07）→ 沒在等；再加上 Claude 還在做事 → 連吃不斷
	# （借滿、在問你：不啄了 → 淡一點等著）
	var eating := _hen.state == "eat" or not _hen.queue.is_empty() or _hen.queue.is_nibbling()
	_wait_t = 0.0 if eating else _wait_t + delta
	_idle_t = 0.0 if eating or _hen.claude_working() else _idle_t + delta
	var hold := float(_p.get("hold_sec", 0.9))
	if _idle_t >= hold + extra_hold_sec and _since_bite >= hold + extra_hold_sec:
		_end()
	elif _showing and not _dimmed and _wait_t >= hold and _since_bite >= hold:
		_dim(true)   # 吃完了、Claude 還在想：淡一點，表示連吃還在、只是暫停


# ---------------------------------------------------------------- internals

func _make_label() -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


func _settings(size: int, color: Color) -> LabelSettings:
	var ink: Color = _p.ink
	var ls := LabelSettings.new()
	ls.font = font()
	ls.font_size = size
	ls.font_color = color
	ls.outline_size = roundi(size * float(_p.outline))
	ls.outline_color = ink
	ls.shadow_size = ls.outline_size
	ls.shadow_color = Color(ink, float(_p.shadow_alpha))
	ls.shadow_offset = Vector2(0.0, size * float(_p.shadow_drop))
	return ls


## 換字、排三行（各自置中、照預告片的行距疊緊）。
func _refresh() -> void:
	if not _showing:
		_label.label_settings = _settings(int(_p.size_label), _p.cream)
		_num_ls = _settings(int(_p.size_n), _p.num_color if _tier < 0 else _tier_color(_tier))   # 演完彈回來：接著用這趟的顏色
		_num.label_settings = _num_ls
		_num.material = null   # 上一批的彩虹拿掉，從金色重來
		if _rainbow:
			_use_rainbow()
		_tokens.label_settings = _settings(int(_p.size_tokens), _p.cream)
	_label.text = Lang.t("連吃")
	_num.text = "×%d" % count
	_tokens.text = token_text(count * _tokens_per, Lang.current())
	var sn := float(_p.size_n)
	var heights := [float(_p.size_label) * LINE_H, sn * LINE_H, float(_p.size_tokens) * LINE_H]
	var total: float = heights[0] + heights[1] + heights[2] + (GAP_LABEL + GAP_TOKENS) * sn
	var y := -total / 2.0
	var centers: Array[float] = []
	for i in 3:
		centers.append(y + heights[i] / 2.0)
		y += heights[i] + (GAP_LABEL if i == 0 else GAP_TOKENS) * sn
	_center(_label, Vector2(0.0, centers[0]))
	_num_holder.position = Vector2(0.0, centers[1])
	_center(_num, Vector2.ZERO)
	_center(_tokens, Vector2(0.0, centers[2]))
	if _showing:
		_clamp_anchor()


func _center(l: Label, at: Vector2) -> void:
	l.reset_size()
	l.size = l.get_minimum_size()
	l.position = at - l.size / 2.0


## 整塊（沒歪之前）的大小。
func _block_size() -> Vector2:
	var w := maxf(_label.size.x, maxf(_num.size.x, _tokens.size.x))
	var top := _label.position.y
	var bottom := _tokens.position.y + _tokens.size.y
	return Vector2(w, bottom - top)


## 坐在她上面、尾巴那側（框含帽子；預告片也是在尾巴那側），底邊只壓進框頂 anchor_y × 高；整塊夾在視窗內。
func _place() -> void:
	var box: Rect2 = _hen.visual_box_world()
	var half_h := _rotated_size().y / 2.0
	_anchor = Vector2(box.end.x - float(_p.anchor_x) * box.size.x, box.position.y + float(_p.anchor_y) * box.size.y - half_h)
	_clamp_anchor()


## 歪斜之後的外接框大小。
func _rotated_size() -> Vector2:
	var s := _block_size()
	var a := deg_to_rad(absf(float(_p.tilt_deg)))
	return Vector2(s.x * cos(a) + s.y * sin(a), s.x * sin(a) + s.y * cos(a))


func _clamp_anchor() -> void:
	var half := _rotated_size() / 2.0
	var b := JuiceFx.BOUNDS
	_anchor.x = clampf(_anchor.x, b.position.x + half.x, maxf(b.position.x + half.x, b.end.x - half.x))
	_anchor.y = clampf(_anchor.y, b.position.y + half.y, maxf(b.position.y + half.y, b.end.y - half.y))
	if _tw_shake == null or not _tw_shake.is_running():
		_block.position = _anchor


func _pop_in() -> void:
	_showing = true
	_place()
	_block.position = _anchor
	_block.rotation_degrees = float(_p.tilt_deg)
	_block.scale = Vector2.ONE * float(_p.in_from)
	_block.modulate.a = 0.0
	_block.visible = true
	if _tw:
		_tw.kill()
	_stop_dim()
	var sec := float(_p.in_sec)
	_tw = create_tween().set_parallel()
	_tw.tween_property(_block, "scale", Vector2.ONE, sec).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tw.tween_property(_block, "modulate:a", 1.0, sec / 3.0)


## 這趟結束：歸零、收起來。
func _end() -> void:
	count = 0
	_tier = -1
	_rainbow = false   # 彩虹 shader 留到下一批跳出來才拿掉（不然收的那 0.17 秒數字會變白）
	_hide()


## 收起來（縮小淡出）；口數、里程碑、顏色留著（大演出中：演完下一口彈回來接著數）。
func _hide() -> void:
	if not _showing:
		return
	_showing = false
	_stop_dim()
	if _tw:
		_tw.kill()
	var sec := float(_p.get("out_sec", 0.17))
	_tw = create_tween().set_parallel()
	_tw.tween_property(_block, "scale", _block.scale * float(_p.get("out_to", 0.85)), sec)
	_tw.tween_property(_block, "modulate:a", 0.0, sec)
	_tw.chain().tween_callback(func() -> void: _block.visible = false)


## 等 Claude（她吃完了、Claude 還在做事）：整塊淡到 wait_alpha；下一口 dim_sec 的一半就亮回來。
func _dim(on: bool) -> void:
	_stop_dim()
	_dimmed = on
	var sec := float(_p.get("dim_sec", 0.3))
	_tw_dim = create_tween()
	_tw_dim.tween_property(_block, "modulate:a", float(_p.get("wait_alpha", 1.0)) if on else 1.0, sec if on else sec / 2.0)


func _stop_dim() -> void:
	if _tw_dim:
		_tw_dim.kill()
		_tw_dim = null
	_dimmed = false


func _punch(amount: float) -> void:
	if _tw_punch:
		_tw_punch.kill()
	_num_holder.scale = Vector2.ONE * (1.0 + amount)
	_tw_punch = create_tween()
	_tw_punch.tween_property(_num_holder, "scale", Vector2.ONE, float(_p.punch_sec)).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)


## 數到 n 口過了第幾個里程碑（0 起算，-1 = 還沒）：先 milestones 那串（×10、×25、×50），再每 every 口一個（×100、×200…）；
## 那串裡 >= every 的不算（每 every 口那邊已經算到了）。
static func tier_for(n: int, milestones: Array, every: int) -> int:
	var tier := -1
	for m in milestones:
		if n >= int(m) and (every <= 0 or int(m) < every):
			tier += 1
	if every > 0:
		tier += floori(n / float(every))
	return tier


## B：這口剛好跨過里程碑？跨過就換色（從白閃過去）。
func _update_tier() -> bool:
	var tier := tier_for(count, _p.get("milestones", []), int(_p.get("milestone_every", 0)))
	if tier == _tier:
		return false
	_tier = tier
	var colors: Array = _p.get("tier_colors", [])
	var rainbow_from := int(_p.get("rainbow_from", -1))
	_rainbow = rainbow_from >= 0 and tier >= rainbow_from
	if tier < 0 or (colors.is_empty() and not _rainbow):
		return false
	if _tw_color:
		_tw_color.kill()
	_tw_color = create_tween()
	if _rainbow:
		_use_rainbow()
		var mat := _rainbow_mat
		_tw_color.tween_method(func(v: float) -> void: mat.set_shader_parameter("flash", v), 1.0, 0.0, 0.25)
	else:
		_tw_color.tween_property(_num_ls, "font_color", _tier_color(tier), 0.25).from(Color.WHITE)
	return true   # 一口只 +1：tier 變了就是這口剛好跨過


func _celebrate() -> void:
	milestone.emit(count, _tier, ding_pitch(_p.get("ding_steps", []), _tier))
	var fx: JuiceFx = _hen.fx
	if fx != null:
		var at := (get_parent() as Node2D).to_local(_num_holder.global_position) if get_parent() is Node2D else _anchor
		var r := _num.size * 0.6
		var c := _rainbow_color() if _rainbow else _tier_color(_tier)
		fx.sparkles(Rect2(at - r, r * 2.0), int(_p.get("milestone_sparkles", 10)), float(_p.get("milestone_px", 14.0)), 0.6, 0, true)
		fx.ring(at, c, float(_p.get("ring_r", 64.0)), 5.0, 0.35, 0.0, "combo")
	var px := float(_p.get("shake_px", 0.0))
	var sec := float(_p.get("shake_sec", 0.0))
	if px > 0.0 and sec > 0.0:
		if _tw_shake:
			_tw_shake.kill()
		_tw_shake = create_tween()
		_tw_shake.tween_method(func(t: float) -> void:
			_block.position = _anchor + Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * px * (1.0 - t), 0.0, 1.0, sec)
		_tw_shake.tween_callback(func() -> void: _block.position = _anchor)


## 第 tier 個里程碑的顏色（tier_colors 用完就停在最後一個；沒有就白）。
func _tier_color(tier: int) -> Color:
	var colors: Array = _p.get("tier_colors", [])
	if colors.is_empty():
		return Color.WHITE
	var c: Variant = colors[clampi(tier, 0, colors.size() - 1)]
	return c if c is Color else Color(String(c))


## 彩虹差不多現在的顏色（衝擊波用；跟 shader 一樣一秒轉 rainbow_hz 圈）。
func _rainbow_color() -> Color:
	var hue := fposmod(Time.get_ticks_msec() / 1000.0 * float(_p.get("rainbow_hz", 1.0)), 1.0)
	return Color.from_hsv(hue, float(_p.get("rainbow_s", 0.6)), 1.0)


## ×N 換成跑馬燈彩虹：字填白、shader 只在亮的（字填）像素乘上沿 x 跑的彩虹（墨色外框、陰影不上色，深色桌布上才不會泛彩邊）。
func _use_rainbow() -> void:
	if _rainbow_mat == null:
		_rainbow_mat = ShaderMaterial.new()
		_rainbow_mat.shader = Shader.new()
		_rainbow_mat.shader.code = RAINBOW_SHADER
	_rainbow_mat.set_shader_parameter("hz", float(_p.get("rainbow_hz", 1.0)))
	_rainbow_mat.set_shader_parameter("span", float(_p.get("rainbow_span", 2.6)) * float(_p.size_n))
	_rainbow_mat.set_shader_parameter("sat", float(_p.get("rainbow_s", 0.6)))
	_num_ls.font_color = Color.WHITE
	_num.material = _rainbow_mat
