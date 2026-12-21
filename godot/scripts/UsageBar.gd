class_name UsageBar
extends Control
## 底欄計數格（Bongo Cat 式淺灰圓角格），兩種模式：
##   引擎計數：set_text("1234")——跟以前一樣只有字。
##   session %：set_pct(pct)——RPG 血條（2026-10-16 David）：
##     1 平滑填滿：填色慢慢長過去，不是一下跳到；數字跟著填色數上去
##     2 殘影：被打那一下，新增的那段先亮白（殘影），停一下，填色再追上把它吃掉
##     3 被打：整條抖一下、壓一下（漲越多抖越大；平常一分鐘 +1–2% 只是輕輕一顫）
##     4 危險色：填色照肥度分級——Lv1 綠、Lv2 黃、Lv3 橘、Lv4 紅；滿 100%（用完）紅色閃
##   填色往上跨過分界（fatness_levels 的 min_ratio：25 / 50 / 80%）那刻發 level_reached：Main 這時才叫雞變胖，
##   雞跟著血條變色那刻「碰」地長大。往下（session 重置）慢慢退回去：不抖、沒殘影、不發訊號（消風由 Main 直接叫）。
##   第一筆（起床）從空的填上來，不抖、不發訊號（雞直接定在那一級）。
## 全部自己畫（_draw）：抖動用 draw_set_transform，不跟 HBox／VBox 排版打架（容器重排會蓋掉子節點的 scale／position）。
## 手感數字在 Juice.USAGE_BAR（config.json juice.usage_bar：off = 改版前只有字 / A / B / C）。
## Weekly／Fable 那兩格也是這個（2026-10-20 David：「juice up the Weekly and Fable percentage bars」）：
##   moment = "weekly_bar"（Juice.WEEKLY_BAR）、title = 字前面的名字（「Weekly: 42%」）、分界固定 tiers 25 / 50 / 80%（不看肥度設定）；
##   它們不叫雞變胖（Main 沒接 level_reached）。另加「反光」：填色停下來那刻一道白光從左掃到右（glint_*，session 血條的組沒有這幾個數字 = 不掃）；
##   own_colors 有這格的 key（B）= 還沒到最後一級前用自己的顏色（Weekly 藍、Fable 紫），到了才變紅。
## Compact Coop（2026-12-06 Boss 交接單 compact-coop-ae，David 選 A + E）：
##   compact_stripe = 細條（Weekly／Fable）：只畫 STRIPE_H 高的深槽＋填色（不寫字、不畫淺灰外框），手感照舊（殘影、抖、反光、80% 變紅）；
##     數字在滑過血條跳出來的氣泡裡（Main／CoopHen）。
##   custom_text／custom_color = 沒有額度 % 的那幾家（Antigravity、用 API key 的 Codex）：血條照這一輪吃的 token 填（set_pct），
##     字寫 custom_text（「AG · 140k」）、填色用 custom_color（不照級數換色）；讀到真的 % 就清掉（clear_custom），回到一般的 %。

signal level_reached(level: int)

const TRACK := Color(0.93, 0.93, 0.93)    # 同 Main.BAR_BG：外框（跟 ≡、weekly 小格同色）
const INK := Color(0.15, 0.15, 0.15)      # 同 Main.BAR_INK
const CHANNEL := Color(0.23, 0.24, 0.27)  # 血條的槽（深色）：白的殘影、亮的填色在淺灰上看不出來，RPG 血條都是深槽
const INSET := 3.0                         # 槽離外框幾 px
const RADIUS := 6
const PAD_X := 16.0                        # 字左右至少留這麼多（同舊計數格的內距）
const FONT_SIZE := 16
const OUTLINE_PX := 5
const LEVEL_COLORS := [Color("#4CC35A"), Color("#F2C230"), Color("#F28C28"), Color("#E5483B")]   # Lv1–4
const FULL_FLASH := Color("#FF9A8F")       # 滿 100% 時紅色跟這個交替閃
const SNAP := 0.05                         # 填色離目標這麼近（百分點）就直接貼上
const MIN_SPEED := 4.0                     # 填色最慢每秒幾個百分點（最後一小段不要拖）
const INTRO_DELAY := 0.15
const WEEKLY_TIERS := [25.0, 50.0, 80.0]   # weekly 那兩格的分界（%）：顏色一樣綠 → 黃 → 橘 → 紅
const STRIPE_H := 5.0                      # compact_stripe 的高（Weekly／Fable 細條）
const STRIPE_CHANNEL := Color("#3F3F46")   # 細條的槽
const AGENT_BADGES := {
	"claude":      {"mark": "C",  "bg": Color("#E07A3C"), "fg": Color("#FFFFFF")},
	"antigravity": {"mark": "A",  "bg": Color("#38BDF8"), "fg": Color("#0B1220")},
	"codex":       {"mark": ">_", "bg": Color("#6366F1"), "fg": Color("#FFFFFF")},
	"grok":        {"mark": "G",  "bg": Color("#27272A"), "fg": Color("#FFFFFF")},
}
const BADGE_D := 24.0                      # 左側圓形品牌徽章直徑（含外圈）
const BADGE_GAP := 4.0                     # 圓形徽章與右側血條之間的間隙

var cfg: AppConfig
var moment := "usage_bar"  # 手感數字查哪個 Juice 時刻（weekly 那兩格 = "weekly_bar"）
var title := ""            # % 前面的名字（weekly 那兩格：「Weekly」「Fable」；session 血條沒有）
var key := ""              # weekly 那兩格是哪一格（SessionUsage.WEEKLY_*）：own_colors 用這個查自己的顏色
var tiers: Array = []      # 分界（%）；空 = 照 cfg.fatness_levels（session 血條跟雞的肥度同一套）
var font_size := FONT_SIZE
var outline_px := OUTLINE_PX
var intro_delay := INTRO_DELAY   # 起床填滿前先等幾秒（weekly 那兩格晚一點：三條由上往下一條接一條填）
var badge_service := ""    # 左側圓形品牌徽章的 agent 種類（"claude"／"antigravity"／"codex"／"grok"；"" = 不畫）
var badge_label := ""      # 徽章標記（"C"、"A"、">_"、"G"）
var _badge_letter := ""    # 同家多帳號時的字母尾碼（"A"、"B"…；單帳號為 ""）
var compact_stripe := false:     # 細條：只有槽＋填色，沒有字、沒有外框（最小尺寸照 custom_minimum_size）
	set(v):
		compact_stripe = v
		update_minimum_size()
		queue_redraw()
var custom_text := "":           # % 模式改寫這句（沒有額度 % 的那幾家：「AG · 140k」）；"" = 照舊「Weekly: 42%」
	set(v):
		if v == custom_text:
			return
		custom_text = v
		update_minimum_size()
		queue_redraw()
var custom_color := Color(0, 0, 0, 0):   # a > 0 = 填色固定用這個（殘影、閃、抖、反光照舊）；透明 = 照級數的危險色
	set(v):
		custom_color = v
		queue_redraw()
var _meter := false        # session 模式（有 % 可畫）
var _text := "0"           # 引擎計數模式的字
var _p := {}               # 這次的手感數字（每次 set_pct 重查 Juice.preset）
var _target := 0.0         # 目標 %
var _fill := 0.0           # 畫面上的填色 %
var _ghost := 0.0          # 殘影右端 %（>= _fill 才看得到）
var _ghost_glow := 0.0     # 殘影亮度：1 = 剛被打的白 → 0 = 淡成填色的淺色
var _hold_until := 0.0     # _time 到這之前填色不動（殘影先亮著）
var _quiet := false        # 起床的填滿：不抖、不發訊號
var _time := 0.0
var _hit_t := 99.0         # 距上次被打幾秒（抖、壓、白閃）
var _hit_amp := 0.0        # 這次抖幾 px
var _cross_t := 99.0       # 距上次換色幾秒（顏色漸變、小彈一下）
var _color_from: Color = LEVEL_COLORS[0]
var _fill_level := 1       # 填色現在在哪一級：1–4，滿 100% = 5（只畫，不發訊號）
var _glint_t := 99.0       # 距上次反光幾秒（填色停下來那刻歸零；glint_sec 0 = 這組不掃）
var _glint_down := false   # 這道反光是往下退完的（重置）：掃整條槽，不是只掃填色
var _sb := StyleBoxFlat.new()


func _ready() -> void:
	set_process(false)


## 引擎計數（不是 session %）：只有字，跟改版前一樣。
func set_text(t: String) -> void:
	_meter = false
	if t == _text:
		return
	_text = t
	update_minimum_size()
	queue_redraw()


## session % 來了（Main._on_session_usage）。intro = 第一筆：從空的填上來，不抖、不發訊號。
func set_pct(pct: float, intro := false) -> void:
	_p = Juice.preset(cfg, moment)
	pct = maxf(pct, 0.0)
	var was := _meter
	_meter = true
	if not bool(_p.get("meter", true)):
		# off：改版前只有字；等級訊號一讀到就發（雞跟以前一樣立刻變）
		var old := _fill
		_target = pct
		_fill = pct
		_ghost = pct
		_quiet = intro or not was
		_reach_level(old)
		_quiet = false
		update_minimum_size()
		queue_redraw()
		return
	if intro or not was:
		_quiet = true
		_fill = 0.0
		_ghost = 0.0   # 起床的填滿沒有殘影，填色自己長上去
		_ghost_glow = 0.0
		_fill_level = _level_of(0.0)
		_color_from = _base_color(_fill_level)
		_hold_until = _time + intro_delay
	elif pct > _target + 0.001:
		if _fill >= _ghost - SNAP:
			_hold_until = _time + float(_p.hold)   # 靜止中被打：殘影先亮一下才開始填；已經在填就接著填，不重新等
		_ghost = pct
		_ghost_glow = 1.0
		_hit_t = 0.0
		var full := maxf(float(_p.jump_full), 0.01)
		_hit_amp = float(_p.shake_px) * clampf((pct - _target) / full, float(_p.jump_min), 1.0)
		_quiet = false
	elif pct < _target - 0.001:
		_ghost = _fill   # 往下：沒有殘影，填色慢慢退
		_hold_until = _time
		_quiet = false
	_target = pct
	set_process(true)
	queue_redraw()


## 分享卡（ShareCard C 的桌面快照）：直接定在 pct，不填、不抖、不發訊號、不出聲。
func set_still(pct: float) -> void:
	_p = Juice.preset(cfg, moment)
	_meter = true
	_target = maxf(pct, 0.0)
	_fill = _target
	_ghost = _target
	_fill_level = _level_of(_fill)
	set_process(false)
	update_minimum_size()
	queue_redraw()


## 畫面上的填色 %（預告片合成照抄這個數字，大字 % 才跟著血條數上去）。
func shown_pct() -> float:
	return _fill if _meter else 0.0


## 有沒有在畫填色（set_pct 之後；set_text 回到只有字）。
func is_meter() -> bool:
	return _meter


## 設定血條左側的圓形品牌色 Agent 徽章（2026-12-17 David：C / A / >_ / G，1 隻也永遠顯示）。
func set_agent_badge(service: String, label := "") -> void:
	var svc := service.to_lower()
	if not AGENT_BADGES.has(svc):
		svc = ""
	var txt := agent_badge_text(svc, label) if svc != "" else ""
	var ltr := _account_letter(label) if svc != "" else ""
	if svc == badge_service and txt == badge_label and ltr == _badge_letter:
		return
	badge_service = svc
	badge_label = txt
	_badge_letter = ltr
	update_minimum_size()
	queue_redraw()


## 圓形徽章裡的標記（C / A / >_ / G）。
static func agent_badge_text(service: String, _label := "") -> String:
	var info: Dictionary = AGENT_BADGES.get(service.to_lower(), {})
	return String(info.mark) if not info.is_empty() else ""


static func _account_letter(label: String) -> String:
	var trimmed := label.strip_edges()
	var sp := trimmed.rfind(" ")
	if sp > 0:
		var tail := trimmed.substr(sp + 1)
		if tail.length() == 1 and tail >= "A" and tail <= "Z":
			return tail
	return ""


## 讀到真的額度 %：拿掉 custom_text／custom_color，回到一般的「名字: 42%」、危險色。
func clear_custom() -> void:
	custom_text = ""
	custom_color = Color(0, 0, 0, 0)


## 血條上的短 token 數（Compact Coop 2026-12-06）：0 → "0"、140000 → "140k"、1250000 → "1.2M"（無條件捨去，不多算）。
static func format_tokens_short(n: int) -> String:
	n = maxi(n, 0)
	if n < 1000:
		return str(n)
	if n < 1000000:
		return "%dk" % (n / 1000)
	return "%d.%dM" % [n / 1000000, n % 1000000 / 100000]


func _process(delta: float) -> void:
	_time += delta
	_hit_t += delta
	_cross_t += delta
	_glint_t += delta
	if not _p.is_empty():
		_ghost_glow = maxf(_ghost_glow - delta / maxf(float(_p.hold) + 0.25, 0.1), 0.0)
		if _time >= _hold_until and _fill != _target:
			# 指數逼近（先快後慢、像追上去），再加一個最低速度；中途再被打只是換目標，不會重來
			var before := _fill
			var rate := 3.0 / maxf(float(_p.fill_sec), 0.05)
			var step := (_target - _fill) * (1.0 - exp(-rate * delta))
			if absf(step) < MIN_SPEED * delta:
				step = signf(_target - _fill) * MIN_SPEED * delta
			_fill += step
			if absf(_target - _fill) < SNAP or signf(_target - _fill) != signf(_target - before):
				_fill = _target
				_glint_t = 0.0   # 填色停下來：反光掃過去（往下退完 = 重置，掃整條空的槽）
				_glint_down = _fill < before
			_reach_level(before)
	# 殘影 = 還沒填到的那段（目標在填色右邊才有）；往下退、起床填滿時沒有
	_ghost = _fill if _quiet else maxf(_target, _fill)
	if _fill == _target:
		_quiet = false
	var busy := _fill != _target or _hit_t < 0.6 or _cross_t < 0.6 or _ghost_glow > 0.0 or _fill_level >= 5 \
		or _glint_t < float(_p.get("glint_sec", 0.0))
	set_process(busy)
	queue_redraw()


## 填色換到另一級：顏色漸變、小彈一下；往上（不是起床填滿）每跨一級發一次 level_reached（滿 100% 那「級」只畫不發）。
func _reach_level(before: float) -> void:
	var lv := _level_of(_fill)
	if lv == _fill_level:
		return
	if lv > _fill_level and not _quiet:
		for l in range(_fill_level + 1, mini(lv, 4) + 1):
			level_reached.emit(l)
		if lv >= 5:
			Sfx.play("full")   # 填到 100%（用完）：開始紅色閃那刻
	var recolor := lv >= 5 or _fill_level >= 5 or _base_color(lv) != _base_color(_fill_level)
	if recolor:   # 自己的顏色（B）跨 25／50% 顏色沒變：不漸變、不彈
		_color_from = _fill_color()
		_cross_t = 0.0
	_fill_level = lv


func _level_of(v: float) -> int:
	if v >= 100.0:
		return 5
	if not tiers.is_empty():
		var lv := 1
		for t in tiers:
			lv += int(v >= float(t))
		return lv
	if cfg == null:
		return 1 + int(v >= 25.0) + int(v >= 50.0) + int(v >= 80.0)
	return cfg.fatness_level_for(v / 100.0)


## 這一級的顏色：危險色；這組有 own_colors[key]（weekly B）就最後一級（80% 起）之前都用自己的顏色。
func _base_color(lv: int) -> Color:
	if custom_color.a > 0.0:
		return custom_color   # 沒有額度 % 的那幾家：一種顏色（Antigravity 天藍）
	var own: Dictionary = _p.get("own_colors", {})
	if lv < 4 and own.has(key):
		var c: Variant = own[key]
		return c if c is Color else Color(String(c))
	return LEVEL_COLORS[clampi(lv, 1, 4) - 1]


## 現在的填色：跨級後 cross_sec 秒從舊色漸變過去；滿 100% 紅色跟淺紅交替閃（C 是硬切）。
func _fill_color() -> Color:
	var c := _base_color(_fill_level)
	if _fill_level >= 5 and not _p.is_empty():
		var w := 0.5 + 0.5 * sin(TAU * float(_p.full_hz) * _time)
		if bool(_p.full_hard):
			w = 1.0 if w > 0.5 else 0.0
		c = LEVEL_COLORS[3].lerp(FULL_FLASH, w)
	var cs := float(_p.get("cross_sec", 0.15))
	if _cross_t < cs:
		c = _mix(_color_from, c, _cross_t / cs)
	return c


## 換色的漸變：預設 RGB 直線（session 血條：綠黃橘紅本來就挨著）；hue_mix（weekly 那兩格）走色相環，藍 → 紅中間是紫、不是髒灰。
func _mix(a: Color, b: Color, t: float) -> Color:
	if not bool(_p.get("hue_mix", false)):
		return a.lerp(b, t)
	var dh := wrapf(b.h - a.h, -0.5, 0.5)
	return Color.from_hsv(wrapf(a.h + dh * t, 0.0, 1.0), lerpf(a.s, b.s, t), lerpf(a.v, b.v, t), lerpf(a.a, b.a, t))


func _label() -> String:
	if not _meter:
		return _text
	if custom_text != "":
		return custom_text
	var pct := "%d%%" % roundi(_fill if bool(_p.get("meter", true)) else _target)
	return "%s: %s" % [title, pct] if title != "" else pct


func _value_label() -> String:
	var core := ""
	if not _meter:
		core = "…" if (_text == "" or _text == title or _text == badge_label) else _text
	elif custom_text != "":
		var sep := custom_text.find(" · ")
		core = custom_text.substr(sep + 3) if sep >= 0 else custom_text
	else:
		core = "%d%%" % roundi(_fill if bool(_p.get("meter", true)) else _target)
	return "%s: %s" % [_badge_letter, core] if _badge_letter != "" else core


func _get_minimum_size() -> Vector2:
	if compact_stripe:
		return Vector2.ZERO   # 細條不寫字：寬高照 custom_minimum_size
	var font := get_theme_default_font()
	if font == null:
		return Vector2.ZERO
	if badge_service != "":
		var vw := font.get_string_size(_value_label(), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		return Vector2(BADGE_D + BADGE_GAP + maxf(vw + 20.0, 64.0), 0.0)
	return Vector2(font.get_string_size(_label(), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + PAD_X * 2.0, 0.0)


func _draw() -> void:
	var meter := _meter and bool(_p.get("meter", true))
	var half := size / 2.0
	var shake := 0.0
	var sc := Vector2.ONE
	if meter:
		var ss := float(_p.shake_sec)
		if _hit_t < ss:
			shake = _hit_amp * (1.0 - _hit_t / ss) * sin(TAU * float(_p.shake_hz) * _hit_t)
		var ps := float(_p.punch_sec)
		if _hit_t < ps and float(_p.punch) > 0.0:
			var b := float(_p.punch) * sin(PI * _hit_t / ps)   # 被打：往上下撐一下（橫向一點點）
			sc += Vector2(b * 0.35, b)
		var cs := float(_p.cross_sec) * 2.0
		if _cross_t < cs and float(_p.cross_pop) > 0.0 and not _quiet:
			sc += Vector2.ONE * float(_p.cross_pop) * sin(PI * _cross_t / cs)   # 換色：整條彈一下
	draw_set_transform(half + Vector2(shake, 0.0), 0.0, sc)
	var box := Rect2(-half, size)
	if compact_stripe:
		# 細條：整條就是槽（深色、圓頭），沒有淺灰外框、沒有字；還沒讀到 % 就只有空槽
		var r := ceili(minf(box.size.y, box.size.x) / 2.0)
		_rrect(box, STRIPE_CHANNEL, r)
		if meter:
			_draw_fill(box, r)
		draw_set_transform(Vector2.ZERO)
		return
	var font := get_theme_default_font()
	var has_badge := badge_service != "" and AGENT_BADGES.has(badge_service)
	var bar_box := box
	if has_badge:
		var d := minf(BADGE_D, box.size.y)
		var center := Vector2(box.position.x + d * 0.5, box.position.y + box.size.y * 0.5)
		_draw_agent_circle(center, d * 0.5, font)
		var bx := box.position.x + d + BADGE_GAP
		bar_box = Rect2(bx, box.position.y, maxf(box.end.x - bx, 24.0), box.size.y)
	_rrect(bar_box, TRACK)
	var text := _value_label() if has_badge else _label()
	var fs := font_size
	var text_w := bar_box.size.x
	var max_w := maxf(text_w - 10.0, 20.0)
	while fs > 11 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > max_w:
		fs -= 1
	var base_y := (font.get_ascent(fs) - font.get_descent(fs)) / 2.0
	var at := Vector2(bar_box.position.x, base_y)
	if not meter:
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, text_w, fs, INK)
		draw_set_transform(Vector2.ZERO)
		return
	var chan := bar_box.grow(-INSET)
	_rrect(chan, CHANNEL, RADIUS - 2)
	_draw_fill(chan, RADIUS - 2)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, text_w, fs, outline_px, PrizeArt.OUTLINE_COLOR)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, text_w, fs, Color.WHITE)
	draw_set_transform(Vector2.ZERO)


## 左側圓形品牌色 Agent 徽章（C / A / >_ / G，外圈同血條淺灰外框）。
func _draw_agent_circle(c: Vector2, r: float, fallback_font: Font) -> void:
	var info: Dictionary = AGENT_BADGES[badge_service]
	var bg: Color = info.bg
	var fg: Color = info.fg
	draw_circle(c, r, TRACK, true)
	draw_circle(c, maxf(r - 2.0, 4.0), bg, true)
	if badge_service == "codex":
		# Crisp centered >_ glyph
		var s := (r - 2.0) * 0.52
		var chev := PackedVector2Array([
			c + Vector2(-s * 1.0, -s * 0.72),
			c + Vector2(-s * 0.12, 0.0),
			c + Vector2(-s * 1.0, s * 0.72),
		])
		draw_polyline(chev, fg, 1.8, true)
		draw_line(c + Vector2(s * 0.12, s * 0.65), c + Vector2(s * 1.05, s * 0.65), fg, 1.8, true)
		return
	var bfont: Font = ComboCounter.font() if ComboCounter.font() != null else fallback_font
	var bfs := roundi(r * 1.15)
	var mark := String(info.mark)
	var by := c.y + (bfont.get_ascent(bfs) - bfont.get_descent(bfs)) * 0.5
	draw_string(bfont, Vector2(c.x - r, by), mark, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, bfs, fg)


## 槽裡的東西：殘影、填色、被打的白閃、反光（一般血條跟細條共用；radius = 圓角）。
func _draw_fill(chan: Rect2, radius: int) -> void:
	var w := chan.size.x
	var ghost_w := w * clampf(_ghost / 100.0, 0.0, 1.0)
	var fill_w := w * clampf(_fill / 100.0, 0.0, 1.0)
	if ghost_w > fill_w + 0.5:
		var pale := _base_color(_level_of(_ghost)).lerp(Color.WHITE, 0.45)
		_rrect(Rect2(chan.position, Vector2(ghost_w, chan.size.y)), Color.WHITE.lerp(pale, 1.0 - _ghost_glow), radius)
	if fill_w > 0.5:
		_rrect(Rect2(chan.position, Vector2(fill_w, chan.size.y)), _fill_color(), radius)
	var flash := float(_p.fill_flash)
	if flash > 0.0 and _hit_t < 0.2:
		_rrect(Rect2(chan.position, Vector2(maxf(ghost_w, fill_w), chan.size.y)), Color(1, 1, 1, flash * (1.0 - _hit_t / 0.2)), radius)
	var gs := float(_p.get("glint_sec", 0.0))
	if gs > 0.0 and _glint_t < gs:
		var span := chan.size.x if _glint_down else fill_w
		if span >= 6.0:
			_glint(Rect2(chan.position, Vector2(span, chan.size.y)), _glint_t / gs, 0.5 if _glint_down else 1.0, radius)


## 反光：一寬一窄兩道斜白光從 r 的左邊外面掃到右邊外面（先快後慢），只畫在 r 的圓角裡面。k = 0–1 走到哪；dim = 亮度倍率。
func _glint(r: Rect2, k: float, dim: float, radius := RADIUS - 2) -> void:
	var bw := float(_p.get("glint_w", 10.0))
	var slant := r.size.y * 0.7
	var travel := r.size.x + bw * 2.6 + slant
	var x0 := r.position.x - bw * 2.6 - slant + travel * (1.0 - pow(1.0 - k, 2.0))
	var clip := _round_poly(r, radius)
	var a := float(_p.get("glint_alpha", 0.6)) * dim * minf((1.0 - k) * 4.0, 1.0)   # 最後四分之一淡掉
	for band in [[0.0, bw, 1.0], [bw * 1.5, bw * 0.45, 0.7]]:
		var bx := x0 + float(band[0])
		var w := float(band[1])
		var quad := PackedVector2Array([Vector2(bx + slant, r.position.y), Vector2(bx + slant + w, r.position.y),
			Vector2(bx + w, r.end.y), Vector2(bx, r.end.y)])
		for poly in Geometry2D.intersect_polygons(quad, clip):
			if Geometry2D.triangulate_polygon(poly).is_empty():
				continue   # 剛好擦到圓角的一條細縫：畫不出來就跳過
			draw_colored_polygon(poly, Color(1, 1, 1, a * float(band[2])))


## 圓角矩形的多邊形（每個角 4 段），給反光裁切用。
static func _round_poly(r: Rect2, radius: float) -> PackedVector2Array:
	var rad := minf(radius, minf(r.size.x, r.size.y) / 2.0)
	var pts := PackedVector2Array()
	var corners := [[r.end - Vector2(rad, rad), 0.0], [Vector2(r.position.x + rad, r.end.y - rad), PI * 0.5],
		[r.position + Vector2(rad, rad), PI], [Vector2(r.end.x - rad, r.position.y + rad), PI * 1.5]]
	for c in corners:
		for i in 5:
			var ang: float = float(c[1]) + PI * 0.5 * i / 4.0
			pts.append(Vector2(c[0]) + Vector2(cos(ang), sin(ang)) * rad)
	return pts


## 圓角色塊（很窄時 StyleBoxFlat 自己把圓角縮小）。
func _rrect(r: Rect2, c: Color, radius := RADIUS) -> void:
	_sb.bg_color = c
	_sb.set_corner_radius_all(radius)
	_sb.draw(get_canvas_item(), r)
