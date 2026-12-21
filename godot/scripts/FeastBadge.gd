class_name FeastBadge
extends Node2D
## 大餐的牌子（2026-12-10 Boss 交接單 Task 4；偵測在 AgentFeast.gd，數字見 Juice.MULTI_FEAST，moment "multi_feast"）。
## 2026-12-17 David：一隻寵物一塊（主視窗那隻＋每個 CoopHen 各一塊）＝那隻的 agent 同時開了 N 個 session（不再是好幾個不同的 agent）：
## 同一個 agent 有 2 個以上的 session 在忙 → 那隻寵物頭頂上方「2× 大餐！」（英文「2× FEAST!」），金色大字、墨色外框、
## 往頭那側歪一點，背後一團暖金色的軟光一明一暗；開始時從小彈出來＋衝擊波＋星星，升級（3×、4×）彈更大、冒更多星星、抖一下，
## 降級輕輕彈一下，大餐中每 beat_sec 秒字跳一下（一起嚼），結束時縮小淡出。不畫圖：字、程式畫的軟光、JuiceFx 的星星與衝擊波。
## 位置閃開雞（框含帽子）、想事情的泡泡、連吃計數器，底欄在雞下面本來就碰不到；整塊夾在視窗內。
## 只看不點：Label MOUSE_FILTER_IGNORE、不在 Main._hit_at 裡（點得穿、不搶焦點）。座標是 World 的（跟著視窗縮放、pet-scale 一起變大）。
## Main／CoopHen 每次 AgentFeast 的數目變了叫 show_count(n)，結束叫 end()；睡著、藏著先收，醒來還在大餐再彈出來。

var count := 0                  # 牌子上的 N（0 = 沒在大餐）
var _hen: Hen
var _cfg: AppConfig
var _combo: ComboCounter        # 閃開它（可以 null）
var _p := {}                    # 這一場的演出數字（開始時查 Juice.preset，一場之內不換）
var _showing := false
var _anchor := Vector2.ZERO     # 整塊中心（World 座標）
var _block: Node2D              # 整塊：歪斜、彈進彈出的縮放、抖
var _glow: Sprite2D             # 背後的暖光
var _label: Label
var _tw: Tween                  # 進場／收
var _tw_punch: Tween
var _tw_shake: Tween
var _beat := 0.0
var _glow_t := 0.0


## 牌子上的字（照介面語言）：「2× 大餐！」／「2× FEAST!」。
static func label_text(n: int) -> String:
	return Lang.t("%d× 大餐！") % n


func setup(hen: Hen, cfg: AppConfig, combo: ComboCounter = null) -> void:
	_hen = hen
	_cfg = cfg
	_combo = combo
	_block = Node2D.new()
	_block.visible = false
	add_child(_block)
	_glow = Sprite2D.new()
	_glow.texture = JuiceFx.soft_ball()
	_block.add_child(_glow)
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_block.add_child(_label)


func showing() -> bool:
	return _showing


## 牌子現在寫的字（測試用）。
func text() -> String:
	return _label.text if _label != null else ""


## 整塊（含歪斜）現在佔的地方（World 座標）；沒在畫面上 = 空的 Rect2。
func block_rect() -> Rect2:
	if not _showing:
		return Rect2()
	var s := _rotated_size()
	return Rect2(_anchor - s / 2.0, s)


## 大餐的數目（AgentFeast.count）：不到 MIN_SESSIONS = 收；第一次 = 彈出來；變多 = 升級；變少 = 輕輕彈一下。
func show_count(n: int) -> void:
	if n < AgentFeast.MIN_SESSIONS:
		end()
		return
	var prev := count
	count = n
	if not _showing:
		_p = Juice.preset(_cfg, "multi_feast")
	if _p.get("off", false) or not _can_show():
		_hide()   # 關掉、看不到她：數字記著，醒來 _process 再彈出來
		return
	_refresh()
	if not _showing:
		_pop_in()
		_celebrate(false)
	elif n > prev:
		_punch(float(_p.up_punch))
		_celebrate(true)
		_shake()
	elif n < prev:
		_punch(float(_p.down_punch))


## 大餐結束：縮小淡出、歸零。
func end() -> void:
	count = 0
	_hide()


func _process(delta: float) -> void:
	if count == 0 or _block == null:
		return
	if not _can_show():
		_hide()
		return
	if not _showing:
		_p = Juice.preset(_cfg, "multi_feast")
		if _p.get("off", false):
			return
		_refresh()
		_pop_in()   # 醒來、回到畫面：還在大餐就彈回來（不再放衝擊波）
		return
	_anchor = _anchor.lerp(_target(), clampf(delta * float(_p.follow), 0.0, 1.0))   # 雞變胖、連吃跳出來：滑過去，不跳
	if _tw_shake == null or not _tw_shake.is_running():
		_block.position = _anchor
	_glow_t += delta
	var ga: Array = _p.glow_alpha
	var k := 0.5 - 0.5 * cos(_glow_t * TAU / maxf(float(_p.glow_sec), 0.05))
	_glow.modulate.a = lerpf(float(ga[0]), float(ga[1]), k)
	_beat += delta
	if _beat >= float(_p.beat_sec):
		_beat = 0.0
		if _tw_punch == null or not _tw_punch.is_running():
			_punch(float(_p.beat_punch))


# ---------------------------------------------------------------- internals

func _can_show() -> bool:
	return _hen != null and _hen.is_visible_in_tree() and not _hen.napping() and _hen.state != "sleep"


## 換字、字的樣子、背後的光照字的大小。
func _refresh() -> void:
	var size := int(_p.font_px)
	var ink: Color = _p.ink
	var ls := LabelSettings.new()
	ls.font = ComboCounter.font()
	ls.font_size = size
	ls.font_color = _p.num_color
	ls.outline_size = roundi(size * float(_p.outline))
	ls.outline_color = ink
	ls.shadow_size = ls.outline_size
	ls.shadow_color = Color(ink, float(_p.shadow_alpha))
	ls.shadow_offset = Vector2(0.0, size * float(_p.shadow_drop))
	_label.label_settings = ls
	_label.text = label_text(count)
	_label.reset_size()
	_label.size = _label.get_minimum_size()
	_label.position = -_label.size / 2.0
	var tex := _glow.texture
	var gs := float(_p.glow_scale)
	_glow.scale = Vector2(_label.size.x * gs / tex.get_width(), _label.size.y * gs * 1.6 / tex.get_height())
	_glow.modulate = Color(_p.glow_color, float(_p.glow_alpha[0]))
	if _showing:
		_anchor = _clamp(_target())


## 歪斜之後的外接框大小（字 + 一點外框）。
func _rotated_size() -> Vector2:
	var s := _label.size if _label != null else Vector2.ZERO
	var a := deg_to_rad(absf(float(_p.get("tilt_deg", 0.0))))
	return Vector2(s.x * cos(a) + s.y * sin(a), s.x * sin(a) + s.y * cos(a))


## 想要的位置：雞頭頂正上方，底邊在雞的框、想事情的泡泡、連吃三者最上緣再往上 gap。夾在視窗內；夾過之後還壓到連吃，就往連吃的頭那側（左）讓。
func _target() -> Vector2:
	var box: Rect2 = _hen.visual_box_world()
	var top := minf(box.position.y, _hen.head_point().y - float(_p.bubble_clear))
	var combo := _combo.block_rect() if _combo != null and _combo.showing() else Rect2()
	if combo.has_area():
		top = minf(top, combo.position.y)
	var half := _rotated_size() / 2.0
	var at := _clamp(Vector2(box.get_center().x, top - float(_p.gap) - half.y))
	if combo.has_area() and Rect2(at - half, half * 2.0).intersects(combo):
		at.x = combo.position.x - float(_p.gap) - half.x   # 上面沒位子（Lv4 戴高帽、連吃也頂到天花板）：站到連吃的左邊
		at = _clamp(at)
	return at


func _clamp(at: Vector2) -> Vector2:
	var half := _rotated_size() / 2.0
	var b := JuiceFx.BOUNDS
	at.x = clampf(at.x, b.position.x + half.x, maxf(b.position.x + half.x, b.end.x - half.x))
	at.y = clampf(at.y, b.position.y + half.y, maxf(b.position.y + half.y, b.end.y - half.y))
	return at


func _pop_in() -> void:
	_showing = true
	_anchor = _clamp(_target())
	_block.position = _anchor
	_block.rotation_degrees = float(_p.tilt_deg)
	_block.scale = Vector2.ONE * float(_p.in_from)
	_block.modulate.a = 0.0
	_block.visible = true
	_beat = 0.0
	if _tw:
		_tw.kill()
	var sec := float(_p.in_sec)
	_tw = create_tween().set_parallel()
	_tw.tween_property(_block, "scale", Vector2.ONE, sec).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tw.tween_property(_block, "modulate:a", 1.0, sec / 3.0)


## 收起來（縮小淡出）；count 留著（看不到她的時候：回來還在大餐就再彈出來）。
func _hide() -> void:
	if not _showing:
		return
	_showing = false
	if _tw:
		_tw.kill()
	if _tw_shake:
		_tw_shake.kill()
	var sec := float(_p.get("out_sec", 0.25))
	_tw = create_tween().set_parallel()
	_tw.tween_property(_block, "scale", _block.scale * float(_p.get("out_to", 0.8)), sec)
	_tw.tween_property(_block, "modulate:a", 0.0, sec)
	_tw.chain().tween_callback(func() -> void: _block.visible = false)


func _punch(amount: float) -> void:
	if _tw_punch:
		_tw_punch.kill()
	_label.pivot_offset = _label.size / 2.0
	_label.scale = Vector2.ONE * (1.0 + amount)
	_tw_punch = create_tween()
	_tw_punch.tween_property(_label, "scale", Vector2.ONE, float(_p.punch_sec)).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)


## 衝擊波＋星星（JuiceFx：雞的特效層；測試沒有特效層就不放）。up = 升級：大一點、多一點。
func _celebrate(up: bool) -> void:
	var fx: JuiceFx = _hen.fx if _hen != null else null
	if fx == null:
		return
	var r := _rotated_size() * 0.6
	var ring_r := float(_p.ring_r) * (float(_p.up_ring) if up else 1.0)
	fx.ring(_anchor, _p.ring_color, ring_r, 5.0, 0.4, 0.0, "feast")
	fx.sparkles(Rect2(_anchor - r, r * 2.0), int(_p.up_sparkles if up else _p.sparkles), float(_p.sparkle_px), 0.7, 0, true)


func _shake() -> void:
	var px := float(_p.get("shake_px", 0.0))
	var sec := float(_p.get("shake_sec", 0.0))
	if px <= 0.0 or sec <= 0.0:
		return
	if _tw_shake:
		_tw_shake.kill()
	_tw_shake = create_tween()
	_tw_shake.tween_method(func(t: float) -> void:
		_block.position = _anchor + Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * px * (1.0 - t), 0.0, 1.0, sec)
	_tw_shake.tween_callback(func() -> void: _block.position = _anchor)
