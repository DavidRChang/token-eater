class_name PrizeCard
extends Control
## 獎品卡（M2；2026-10-16 juice pass 1b 改成有正反兩面）：正面 = 色塊（物品色、稀有度框）+ 圖 + 名稱 + 稀有度；
## 背面 = 深藍底、金框、中間一顆金蛋；後面一層稀有度色的光暈。PrizeReveal 排演出，這裡只提供動作：
## 升起（show_at，off）、噴出來（burst_to）、抖 + 光暈閃（anticipate）、翻面（flip）、閃白（flash）、反光（shine）、
## 蓋章（stamp）、飛走（fly_to）。點擊由 Main 用 hit_rect 判定（與蛋、雞同一套）。
## 座標：position = 卡片（沒縮放時）的左上角，pivot 在卡片中心；center() / set_center() 用中心算。
## 結構：本節點 → _faces（翻面動它的 scale.x、抖動動它的 position）→ 光暈 _glow、正面 _front、背面 _back；蓋的章掛在本節點（不跟著翻）。

signal landed    # 飛到目的地、要消失了
signal flipped   # 翻面翻到側面、正面露出來那一刻

const CARD := Vector2(120.0, 64.0)
const GLOW_PAD := 8.0
const RISE := 70.0
const RISE_SEC := 0.45
const FLY_SEC := 0.5
const BACK_FILL := Color("#2B2450")   # 背面：深藍紫
const BACK_GOLD := Color("#E8B83A")
const FLY_TO_SCALE := 0.15

var face_up := true
var _faces: Control
var _glow: Panel
var _front: Panel          # 正面色塊；clip_children：反光只畫在卡面上（圓角外不畫）
var _back: Panel
var _shine: TextureRect
var _pulse: Tween          # 光暈一閃一閃（off）
var _move: Tween           # 位置：升起、噴出來、飛走
var _shake_tw: Tween       # 翻面前的抖 + 光暈閃
var _flip_tw: Tween
var _dismissing := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## 建卡（還不動）：up = false 先蓋著（背面朝上）；back_tex = 背面中間那顆蛋（角色包有自己的蛋就用它的），沒有就只畫框。
## glow_alpha：光暈多亮（off 是改版前的 0.35；揭曉時亮一點）。
func build(item: Dictionary, prizes: PrizeTable, up := true, back_tex: Texture2D = null, glow_alpha := 0.35) -> void:
	var rarity := String(item.get("rarity", ""))
	var rc := prizes.rarity_color(rarity)
	size = CARD
	pivot_offset = CARD / 2.0
	z_index = 3   # 帽子（z 3，樹裡比較早）之上、特效層（z 4）之下：慶祝的星星、衝擊波、彩紙畫在卡片前面
	_faces = Control.new()
	_faces.size = CARD
	_faces.pivot_offset = CARD / 2.0
	_faces.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_faces)
	_glow = PrizeArt.make_swatch(Color(rc, glow_alpha), Color(rc, 0.0), CARD + Vector2.ONE * GLOW_PAD * 2.0, 12, 0)
	_glow.position = -Vector2.ONE * GLOW_PAD
	_glow.pivot_offset = _glow.size / 2.0
	_faces.add_child(_glow)
	_front = _build_front(item, prizes, rc)
	_faces.add_child(_front)
	_back = _build_back(back_tex)
	_faces.add_child(_back)
	face_up = up
	_front.visible = up
	_back.visible = not up


func _build_front(item: Dictionary, prizes: PrizeTable, rc: Color) -> Panel:
	var card := PrizeArt.make_swatch(PrizeArt.item_color_dim(item), rc, CARD, 8, 3)
	card.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	# 有圖的物品（配件、角色縮圖）卡上直接放圖；沒圖的照舊放色塊
	var img_path := PrizeTable.ACCESSORY_DIR + String(item.get("image", ""))
	if item.has("image") and ResourceLoader.exists(img_path):
		var pic := TextureRect.new()
		pic.texture = load(img_path)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		pic.position = Vector2(10.0, 14.0)
		pic.size = Vector2(36.0, 36.0)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(pic)
	else:
		var swatch := PrizeArt.make_swatch(PrizeTable.item_color(item), Color(rc, 0.6), Vector2(36.0, 36.0), 6, 1)
		swatch.position = Vector2(10.0, 14.0)
		card.add_child(swatch)
	# 名稱、稀有度：預告片腳本（trailer_render._fit_card_text）照順序找 _front 底下的頭兩個 Label
	var name_l := PrizeArt.make_label(Lang.t(String(item.get("name", "?"))), 16, Color.WHITE)
	name_l.position = Vector2(52.0, 10.0)
	name_l.size = Vector2(62.0, 24.0)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	card.add_child(name_l)
	var rar_l := PrizeArt.make_label(prizes.rarity_name(String(item.get("rarity", ""))), 11, rc, 3)
	rar_l.position = Vector2(52.0, 36.0)
	rar_l.size = Vector2(62.0, 18.0)
	rar_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	card.add_child(rar_l)
	# 反光：一道斜的白光帶（兩邊透明），shine() 時從左掃到右
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.5, Color(1, 1, 1, 0.75))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 32
	gt.height = 4
	_shine = TextureRect.new()
	_shine.texture = gt
	_shine.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shine.stretch_mode = TextureRect.STRETCH_SCALE
	_shine.size = Vector2(26.0, CARD.y + 50.0)
	_shine.pivot_offset = _shine.size / 2.0
	_shine.position = Vector2(-60.0, -25.0)
	_shine.rotation = 0.38
	_shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shine.visible = false
	card.add_child(_shine)
	return card


func _build_back(egg: Texture2D) -> Panel:
	var back := PrizeArt.make_swatch(BACK_FILL, BACK_GOLD, CARD, 8, 3)
	var frame := PrizeArt.make_swatch(Color(0, 0, 0, 0), Color(BACK_GOLD, 0.55), CARD - Vector2(12.0, 12.0), 5, 1)
	frame.position = Vector2(6.0, 6.0)
	back.add_child(frame)
	if egg:
		var pic := TextureRect.new()
		pic.texture = egg
		if egg.get_width() >= egg.get_height() * 1.5:   # 蛋圖是一排動畫格（egg_gold_2 = 2 格）：只取第一格
			var cell := AtlasTexture.new()
			cell.atlas = egg
			cell.region = Rect2(0.0, 0.0, egg.get_height(), egg.get_height())
			pic.texture = cell
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		pic.size = Vector2(52.0, 52.0)
		pic.position = (CARD - pic.size) / 2.0
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		back.add_child(pic)
	for x in [24.0, CARD.x - 24.0]:   # 蛋兩邊各一顆四角星（用多邊形畫：字型不一定有 ✦）
		var star := Polygon2D.new()
		star.polygon = _star_points(Vector2(x, CARD.y / 2.0), 7.0, 2.0)
		star.color = Color(BACK_GOLD, 0.9)
		back.add_child(star)
	return back


static func _star_points(c: Vector2, r: float, inner: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 8:
		var d := Vector2.UP.rotated(TAU * i / 8.0)
		pts.append(c + d * (r if i % 2 == 0 else inner))
	return pts


## 改版前的卡（juice prize off）：正面朝上，從 from（World，蛋底中心）升起，光暈一閃一閃。
func show_at(item: Dictionary, prizes: PrizeTable, from: Vector2) -> void:
	build(item, prizes, true)
	position = from - Vector2(CARD.x / 2.0, CARD.y)
	scale = Vector2.ONE * 0.2
	_move = create_tween()
	_move.tween_property(self, "scale", Vector2.ONE, RISE_SEC).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_move.parallel().tween_property(self, "position:y", position.y - RISE, RISE_SEC).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	pulse()


## 光暈一閃一閃（一直到飛走）。
func pulse() -> void:
	if _pulse:
		_pulse.kill()
	_pulse = create_tween().set_loops()
	_pulse.tween_property(_glow, "modulate:a", 0.4, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_pulse.tween_property(_glow, "modulate:a", 1.0, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func center() -> Vector2:
	return position + pivot_offset


func set_center(c: Vector2) -> void:
	position = c - pivot_offset


## 從 from 噴到 to（World，卡片中心）：先快後慢劃一道往上拱 arc_px 的弧、轉一圈、從 0.2 長到 scale_to，落定彈一下。
func burst_to(from: Vector2, to: Vector2, sec: float, arc_px: float, scale_to: float) -> void:
	set_center(from)
	scale = Vector2.ONE * 0.2
	var ctrl := (from + to) / 2.0 + Vector2(0.0, -arc_px)
	if _move:
		_move.kill()
	_move = create_tween()
	_move.tween_method(func(u: float) -> void:
		var e := 1.0 - pow(1.0 - u, 3.0)
		set_center(_bezier(from, ctrl, to, e))
		scale = Vector2.ONE * lerpf(0.2, scale_to * 1.1, e)
		rotation = -TAU * (1.0 - e), 0.0, 1.0, sec)
	_move.tween_property(self, "scale", Vector2.ONE * scale_to, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 停在 c、大小 s（點卡跳過噴出來那段時）。
func settle_at(c: Vector2, s: float) -> void:
	if _move:
		_move.kill()
	set_center(c)
	scale = Vector2.ONE * s
	rotation = 0.0


## 在 c 原地蹦出來（合成）：從 0.2 彈到 s。
func pop_in(c: Vector2, s: float, sec := 0.22) -> void:
	settle_at(c, 0.2)
	visible = true
	_move = create_tween()
	_move.tween_property(self, "scale", Vector2.ONE * s, sec).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 翻面前的蓄力（sec 秒）：抖動越來越大（最大 px）、光暈從 hz_from 加快到 hz_to 下一閃一閃（hz 0 = 不閃）。
func anticipate(sec: float, px: float, hz_from: float, hz_to: float) -> void:
	if _shake_tw:
		_shake_tw.kill()
	if _pulse:
		_pulse.kill()
	_shake_tw = create_tween()
	var strobe := hz_to > 0.0
	_shake_tw.tween_method(func(u: float) -> void:
		var t := u * sec
		var amp := px * (0.3 + 0.7 * u)
		_faces.position = Vector2(sin(t * 71.0) * amp, cos(t * 53.0) * amp * 0.6)
		var s := 0.5 + 0.5 * sin(TAU * (hz_from * t + 0.5 * (hz_to - hz_from) * t * t / maxf(sec, 0.01))) if strobe else 1.0
		_glow.modulate.a = 0.35 + 0.65 * s
		_glow.scale = Vector2.ONE * (1.0 + (0.07 * s if strobe else 0.0)), 0.0, 1.0, sec)
	_shake_tw.tween_callback(calm)


## 停止抖動、光暈回原狀。
func calm() -> void:
	if _shake_tw and _shake_tw.is_running():
		_shake_tw.kill()
	if _faces:
		_faces.position = Vector2.ZERO
		_glow.modulate.a = 1.0
		_glow.scale = Vector2.ONE


## 翻面（sec 秒）：橫向縮到側面 → 換正面（發 flipped）→ 撐開，中間整張彈大一點。
## slowmo（神話）：前 75% 的時間慢慢轉到快要側面，最後 25% 一口氣翻完。已經是正面就不理。
func flip(sec: float, slowmo := false) -> void:
	if face_up:
		return
	calm()
	if _flip_tw:
		_flip_tw.kill()
	_flip_tw = create_tween()
	_flip_tw.tween_method(func(u: float) -> void:
		var e := u
		if slowmo:
			e = 0.45 * u / 0.75 if u < 0.75 else 0.45 + 0.55 * (u - 0.75) / 0.25
		if not face_up and e >= 0.5:
			_show_front()
		var pop := 1.0 + 0.12 * sin(PI * u)
		_faces.scale = Vector2(maxf(absf(cos(PI * e)), 0.02) * pop, pop), 0.0, 1.0, maxf(sec, 0.02))
	_flip_tw.tween_callback(func() -> void: _faces.scale = Vector2.ONE)


func _show_front() -> void:
	if face_up:
		return
	face_up = true
	_back.visible = false
	_front.visible = true
	flipped.emit()


## 整張閃白一下（sec 秒褪回）。
func flash(sec := 0.35) -> void:
	_faces.modulate = Color(2.2, 2.2, 2.2)
	create_tween().tween_property(_faces, "modulate", Color.WHITE, sec).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## 一道反光從卡面左邊掃到右邊。
func shine(sec := 0.55, delay := 0.0) -> void:
	_shine.position.x = -60.0
	var t := create_tween()
	if delay > 0.0:
		t.tween_interval(delay)
	t.tween_callback(func() -> void: _shine.visible = true)
	t.tween_property(_shine, "position:x", CARD.x + 30.0, sec).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_callback(func() -> void: _shine.visible = false)


## 左上角蓋一個章（「NEW」紅、「×3」金；跟收藏頁格子的 NEW 同一角）：從大一點的砸下來、卡片被敲得往下一沉。
## 卡停在雞的正上方、靠視窗右邊，章放左上角才不會在砸下來那一下超出視窗。
func stamp(text: String, fill: Color, sec := 0.25) -> void:
	var w := 16.0 + 9.0 * text.length()
	var pill := PrizeArt.make_swatch(fill, Color.WHITE, Vector2(w, 20.0), 10, 2)
	pill.pivot_offset = pill.size / 2.0
	var l := PrizeArt.make_label(text, 12, Color.WHITE, 3)
	l.size = pill.size
	pill.add_child(l)
	pill.position = Vector2(-w * 0.4, -10.0)
	pill.rotation = deg_to_rad(-12.0)
	pill.scale = Vector2.ONE * 1.8
	pill.modulate.a = 0.0
	add_child(pill)
	var t := create_tween()
	t.tween_property(pill, "scale", Vector2.ONE * 0.9, sec * 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(pill, "modulate:a", 1.0, sec * 0.4)
	t.tween_property(pill, "scale", Vector2.ONE, sec * 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(_faces, "position:y", 3.0, 0.05)
	t.tween_property(_faces, "position:y", 0.0, 0.12)


## 飛走：從現在的位置劃一道先往上拱的弧飛到 target_fn()（每格重算，World），越飛越快、縮小、最後 40% 淡掉，到了發 landed、自毀。
## 還蓋著就直接翻成正面。重複呼叫不理。
func fly_to(target_fn: Callable, sec := FLY_SEC) -> void:
	if _dismissing:
		return
	_dismissing = true
	for tw in [_pulse, _move, _shake_tw, _flip_tw]:
		if tw:
			tw.kill()
	if _faces:
		_faces.position = Vector2.ZERO
		_faces.scale = Vector2.ONE
		_show_front()
	var start := center()
	var s0 := scale
	var r0 := rotation
	_move = create_tween()
	_move.tween_method(func(u: float) -> void:
		var e := u * u
		var end: Vector2 = target_fn.call()
		var ctrl := Vector2(lerpf(start.x, end.x, 0.25), minf(start.y, end.y) - 60.0)
		set_center(_bezier(start, ctrl, end, e))
		scale = s0.lerp(Vector2.ONE * FLY_TO_SCALE, e)
		rotation = lerpf(r0, deg_to_rad(-25.0), e)
		modulate.a = 1.0 - clampf((u - 0.6) / 0.4, 0.0, 1.0), 0.0, 1.0, maxf(sec, 0.02))
	_move.tween_callback(_on_landed)


## 改版前的介面：飛向固定的一點（World）。
func dismiss(target: Vector2) -> void:
	fly_to(func() -> Vector2: return target, FLY_SEC)


func is_flying() -> bool:
	return _dismissing


## 命中區（World，含光暈；以中心算，跟著縮放）。
func hit_rect() -> Rect2:
	var half := (CARD / 2.0 + Vector2.ONE * GLOW_PAD) * scale.abs()
	return Rect2(center() - half, half * 2.0)


static func _bezier(a: Vector2, c: Vector2, b: Vector2, t: float) -> Vector2:
	return a.lerp(c, t).lerp(c.lerp(b, t), t)


func _on_landed() -> void:
	landed.emit()
	queue_free()
