class_name JuiceFx
extends Node2D
## 演出特效層（juice pass 1）：火花、噴氣／煙、羽毛。Main 掛在 World 底下（z 4：帽子、獎品卡 z 3、窩前緣 z 1 之上），
## 跟著縮放；不掛在雞底下，雞的呼吸／彈跳／搖晃不會拖著粒子走，換角色重建 rig 也不會把飛到一半的特效殺掉。
## 座標一律是 World 座標（= 100% 縮放時的視窗 px），出界的點夾回視窗內（BOUNDS）。不管遊戲狀態，只管畫。
## 貼圖：先找 fx_sparkle.png / fx_puff.png / fx_feather.png（tex_loader = Hen.texture_for：角色包 → 雞 → 佔位），
## 沒有就用程式畫的替身（ART_PROMPTS 第十三批之前先用；長得像正式圖：四角星、三團雲、一根羽毛，都有深色外框）。
## 尺寸 px（World px）換成 scale 時除以貼圖長邊，正式圖解析度不同也不用重調數字。

const BOUNDS := Rect2(8.0, 8.0, 384.0, 484.0)   # 視窗 400×500（World 座標）往內縮 8 px
const OUTLINE := Color(0.17, 0.11, 0.09)          # 同 PrizeArt.OUTLINE_COLOR
const CREAM := Color(1.0, 0.957, 0.863)            # #FFF4DC（商店圖的奶油色）
const GOLD := Color(0.961, 0.753, 0.235)           # #F5C03C
const FEATHER := Color(1.0, 0.973, 0.933)          # #FFF8EE
const QUILL := Color(0.62, 0.48, 0.36)
const SS := 3                                      # 替身貼圖每 px 取樣 3×3（邊緣反鋸齒）
const WINDOW := Rect2(0.0, 0.0, 400.0, 500.0)      # 視窗（World 座標）：大特效碰到這個邊之前要淡掉

var tex_loader: Callable
var _standins := {}
var _streams: Array = []   # [{e: CPUParticles2D, src: Callable}]
var _back: Node2D          # 後層（z −1）：光環、光芒、緞帶的後半，畫在窩與雞後面
var _live: Array = []      # [{node, owner}]：大演出放的效果，中斷時 stop_live(owner) 一起收（雞的跟獎品卡的分開收）
var party_count := 0       # how many party bursts / shiny glint rounds were fired (tests)
var shiny_count := 0
var heart_up_count := 0   # how many new-heart bursts were fired (tests)
const SHINY_TINTS := [Color("#FFE9A8"), Color("#FFD3E8"), Color("#C9F5E4"), Color("#CFE6FF")]   # pastel gold, pink, mint, sky
var _coin: Texture2D       # 代幣（雞吃的硬幣 coin_4.png，4 格翻面），自己補 mipmap：縮到十幾 px 才不會一閃一閃


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # 貼圖縮很小畫（64 px 的煙縮成十幾 px）：沒有 mipmap 會只取到外框那幾點，變成灰色碎點
	_back = Node2D.new()
	_back.z_index = -5   # 本層 z 4 → 後層 z −1：比窩（z 0）、雞都早畫
	add_child(_back)
	set_process(false)


## 從 c 沿 dir 走到視窗邊緣的距離（World px；c 在視窗外回 0）。
static func edge_dist(c: Vector2, dir: Vector2) -> float:
	if not WINDOW.has_point(c):
		return 0.0
	var best := INF
	if dir.x > 0.0001:
		best = minf(best, (WINDOW.end.x - c.x) / dir.x)
	elif dir.x < -0.0001:
		best = minf(best, (WINDOW.position.x - c.x) / dir.x)
	if dir.y > 0.0001:
		best = minf(best, (WINDOW.end.y - c.y) / dir.y)
	elif dir.y < -0.0001:
		best = minf(best, (WINDOW.position.y - c.y) / dir.y)
	return best * dir.length() if best < INF else 0.0


## loader(file_name, required) -> Texture2D（Hen.texture_for）。
func setup(loader: Callable) -> void:
	tex_loader = loader


## 特效貼圖（fx_sparkle.png 之類；沒有就是程式畫的替身）：別的視窗要畫同一種星星時用（合成的 CraftFlight）。
func texture(file_name: String) -> Texture2D:
	return _tex(file_name)


# ---------------------------------------------------------------- effects

## 火花：在 area 裡原地一閃一閃（不飛遠，不會出框）。rays > 0 再加一圈往上斜噴的星（level_up C）。
## clamp = false：不夾回 World 視窗內（≡ 在底欄那條，World 的 500 px 以下）。
func sparkles(area: Rect2, count: int, px: float, life: float, rays := 0, clamp := true) -> void:
	if count <= 0:
		return
	if clamp:
		area = _clamp_rect(area)
	var tex := _tex("fx_sparkle.png")
	var e := _emitter(tex, count, life)
	e.explosiveness = 0.6
	e.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	e.emission_rect_extents = area.size / 2.0
	e.direction = Vector2(0.0, -1.0)
	e.spread = 40.0
	e.gravity = Vector2.ZERO
	e.initial_velocity_min = 6.0
	e.initial_velocity_max = 20.0
	e.angle_min = -25.0
	e.angle_max = 25.0
	_set_size(e, tex, px, 0.7)
	e.scale_amount_curve = _curve([Vector2(0.0, 0.0), Vector2(0.3, 1.0), Vector2(1.0, 0.0)])
	_fire(e, area.get_center())
	if rays <= 0:
		return
	var r := _emitter(tex, rays, life * 0.8)
	r.explosiveness = 1.0
	r.direction = Vector2(-0.5, -1.0)
	r.spread = 70.0
	r.gravity = Vector2.ZERO
	r.initial_velocity_min = 140.0
	r.initial_velocity_max = 220.0
	r.damping_min = 260.0 * _zoom()
	r.damping_max = 260.0 * _zoom()
	_set_size(r, tex, px * 0.7, 0.8)
	r.scale_amount_curve = _curve([Vector2(0.0, 1.0), Vector2(1.0, 0.0)])
	_fire(r, area.get_center())


## 噴氣：從 at 朝 dir 噴一團一團（像漏氣），很快慢下來、變大、淡掉。
func puffs(at: Vector2, dir: Vector2, count: int, px: float, life := 0.55, speed := 110.0, spread := 28.0) -> void:
	if count <= 0:
		return
	var tex := _tex("fx_puff.png")
	var e := _emitter(tex, count, life)
	_puff_look(e, tex, px)
	e.explosiveness = 0.85
	e.direction = dir.normalized()
	e.spread = spread
	e.initial_velocity_min = speed * 0.6
	e.initial_velocity_max = speed
	_fire(e, _clamp_point(at))


## 噗：一團煙往四面散開（配件出現的那一下）。
func poof(at: Vector2, count: int, px: float, life: float) -> void:
	if count <= 0:
		return
	var tex := _tex("fx_puff.png")
	var e := _emitter(tex, count, life)
	_puff_look(e, tex, px)
	e.explosiveness = 1.0
	e.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	e.emission_sphere_radius = px * 0.25
	e.direction = Vector2(0.0, -1.0)
	e.spread = 180.0
	e.initial_velocity_min = 40.0
	e.initial_velocity_max = 75.0
	_fire(e, _clamp_point(at))


## 連續噴氣（deflate C：從一直在動的嘴裡一直漏）：source() 每幀回傳 [位置, 方向]（World），stop_streams() 停。
func start_stream(rate: float, px: float, source: Callable) -> void:
	if rate <= 0.0 or not source.is_valid():
		return
	var tex := _tex("fx_puff.png")
	var e := CPUParticles2D.new()
	e.texture = tex
	e.lifetime = 0.45
	e.amount = maxi(int(ceil(rate * e.lifetime)), 4)
	e.one_shot = false
	e.local_coords = false
	e.emitting = false
	add_child(e)
	_puff_look(e, tex, px * 0.7)
	e.spread = 18.0
	e.initial_velocity_min = 90.0
	e.initial_velocity_max = 140.0
	_streams.append({"e": e, "src": source})
	_follow(_streams[-1])
	e.emitting = true
	set_process(true)


func stop_streams() -> void:
	for s in _streams:
		var e: CPUParticles2D = s["e"]
		if is_instance_valid(e):
			e.emitting = false
			if is_inside_tree():
				get_tree().create_timer(e.lifetime + 0.1).timeout.connect(e.queue_free)
			else:
				e.queue_free()
	_streams.clear()
	set_process(false)


## 羽毛：從 area 裡彈出去，再左右擺盪慢慢飄下來（CPU 粒子沒有擾流，擺不起來，所以一根一根自己補間）。tint = 皮膚色。
## burst：往四面炸開（氣球落地那一下），主要往左上（右邊是視窗邊緣）。
func feathers(area: Rect2, count: int, px: float, life: float, tint := Color.WHITE, burst := false) -> void:
	if count <= 0:
		return
	area = _clamp_rect(area)
	var tex := _tex("fx_feather.png")
	var k := px / float(maxi(tex.get_width(), tex.get_height()))
	for i in count:
		var s := Sprite2D.new()
		s.texture = tex
		s.modulate = tint
		s.scale = Vector2.ONE * k * randf_range(0.8, 1.15)
		var p0 := Vector2(randf_range(area.position.x, area.end.x), randf_range(area.position.y, area.end.y))
		var v0 := Vector2(randf_range(-70.0, 30.0), randf_range(-120.0, -60.0))   # 先往上彈出去，偏左（嘴那側；右邊是視窗邊緣）
		if burst:
			v0 = Vector2.from_angle(deg_to_rad(randf_range(-210.0, -40.0))) * randf_range(110.0, 170.0)
		var sway := randf_range(12.0, 22.0)
		var hz := randf_range(1.2, 1.8)
		var phase := randf() * TAU
		var l := life * randf_range(0.85, 1.1)
		s.position = p0
		add_child(s)
		var tw := s.create_tween()
		tw.tween_method(_feather_step.bind(s, p0, v0, sway, hz, phase, l), 0.0, l, l)
		tw.tween_callback(s.queue_free)


## 摸摸她：一顆小愛心從 at（World）往上飄 rise px、左右輕輕晃、最後淡掉（2026-12-12）。畫出來的（暖粉紅＋深咖啡描邊），不用圖。
## 回那顆愛心（測試看）；飄完自己收。
## hearts（2026-12-13，PetBond）：這隻寵物現在幾顆心 → 愛心照好感度的顏色（藍 → 綠 → 黃 → 紅 → 紫；10 顆 = 銥紫，一樣只有愛心、沒有星）。-1 = 原本的暖粉紅。
func heart(at: Vector2, px := 16.0, rise := 34.0, life := 0.9, hearts := -1) -> Node2D:
	var h := Heart.new()
	h.px = px
	h.hearts = hearts
	h.position = _clamp_point(at)
	h.scale = Vector2.ONE * 0.2
	add_child(h)
	var x0 := h.position.x
	var y0 := h.position.y
	var sway := randf_range(3.0, 5.0) * (1.0 if randf() < 0.5 else -1.0)
	var tw := h.create_tween()
	tw.tween_property(h, "scale", Vector2.ONE, life * 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_method(func(u: float) -> void:
		h.position = Vector2(x0 + sway * sin(u * TAU * 0.9), y0 - rise * (1.0 - pow(1.0 - u, 2.0)))
		h.modulate.a = clampf((1.0 - u) / 0.45, 0.0, 1.0), 0.0, 1.0, life)
	tw.chain().tween_callback(h.queue_free)
	return h


## A new friendship heart (Hen._bond_step): a small fan of hearts in the new colour rises from the head + sparkles.
## area = the pet's cell (Hen.hit_rect, World).
func heart_up(area: Rect2, hearts: int) -> void:
	heart_up_count += 1
	var top := Vector2(area.get_center().x, area.position.y + area.size.y * 0.3)
	var half := area.size.x * 0.28
	for i in 7:
		var at := top + Vector2(lerpf(-half, half, float(i) / 6.0) + randf_range(-4.0, 4.0), randf_range(-6.0, 8.0))
		heart(at, randf_range(13.0, 20.0), randf_range(40.0, 66.0), randf_range(1.0, 1.4), hearts)
	sparkles(area.grow(-area.size.x * 0.15), 10, 14.0, 0.8)


## Party dance (Hen.celebrate): confetti thrown up from both sides of the head + a few sparkles on the body.
## area = the pet's cell (Hen.hit_rect, World).
func party(area: Rect2) -> void:
	party_count += 1
	var top := Vector2(area.get_center().x, area.position.y + area.size.y * 0.35)
	confetti(top, 14, Vector2(-0.45, -1.0), 38.0, 1.1)
	confetti(top, 14, Vector2(0.45, -1.0), 38.0, 1.1)
	sparkles(area.grow(-area.size.x * 0.15), 8, 14.0, 0.7)


## Shiny pet (PetDna): a few small pastel four-point stars (the outlined sparkle, so they read on any pet colour and
## any desktop) that pop in and fade out in place on the pet's outline. Particles on this layer only: nothing on the pet's rig is changed. area = the pet's cell (Hen.hit_rect, World).
func shiny_glints(area: Rect2, count := 4, px := 24.0, life := 0.9) -> void:
	shiny_count += 1
	var c := area.get_center() + Vector2(0.0, area.size.y * 0.12)
	var rx := area.size.x * 0.37
	var ry := area.size.y * 0.34
	var pts := PackedVector2Array()
	var a0 := randf() * TAU
	for i in count:   # spread round the body (upper half more often: the nest hides the lower edge)
		var a := a0 + TAU * (float(i) + randf_range(-0.3, 0.3)) / float(count)
		var p := c + Vector2(cos(a) * rx, sin(a) * ry * (1.0 if sin(a) < 0.0 else 0.45))
		pts.append(_clamp_point(p) - c)
	var tex := _tex("fx_sparkle.png")
	var e := _emitter(tex, count, life)
	e.explosiveness = 0.7
	e.emission_shape = CPUParticles2D.EMISSION_SHAPE_POINTS
	e.emission_points = pts
	e.gravity = Vector2.ZERO
	e.initial_velocity_min = 0.0
	e.initial_velocity_max = 0.0
	e.angle_min = -12.0
	e.angle_max = 12.0
	_set_size(e, tex, px, 0.65)
	e.scale_amount_curve = _curve([Vector2(0.0, 0.0), Vector2(0.25, 1.0), Vector2(0.6, 0.75), Vector2(1.0, 0.0)])
	var g := Gradient.new()
	g.colors = PackedColorArray(SHINY_TINTS)
	g.offsets = PackedFloat32Array([0.0, 0.34, 0.67, 1.0])
	e.color_initial_ramp = g
	_fire(e, c)


## 現在飄著幾顆愛心（測試用）。
func heart_count() -> int:
	return get_children().filter(func(c: Node) -> bool: return c is Heart and not c.is_queued_for_deletion()).size()


class Heart extends Node2D:
	const FILL := Color(1.0, 0.42, 0.52)       # 暖粉紅偏紅
	const SHINE := Color(1.0, 0.78, 0.82)
	var px := 16.0
	var hearts := -1   # >= 0: drawn in that friendship colour (PetBond)

	func _draw() -> void:
		if hearts >= 0:
			PetBond.draw_heart(self, Vector2.ZERO, px, PetBond.color(hearts), JuiceFx.OUTLINE)
			draw_circle(Vector2(-0.2, -0.2) * px, px * 0.07, Color(1.0, 1.0, 1.0, 0.7))
			return

		var pts := PackedVector2Array()
		for i in 28:
			var t := TAU * float(i) / 28.0
			# 心形曲線（寬約 32、高約 30），縮到 px
			var x := 16.0 * pow(sin(t), 3.0)
			var y := -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
			pts.append(Vector2(x, y + 2.0) * px / 32.0)
		draw_colored_polygon(pts, FILL)
		var ring := pts.duplicate()
		ring.append(pts[0])
		draw_polyline(ring, JuiceFx.OUTLINE, maxf(px * 0.11, 1.5), true)
		draw_circle(Vector2(-0.2, -0.2) * px, px * 0.07, SHINE)


## 測試／換場景用：全部收掉。
func clear() -> void:
	_streams.clear()
	_live.clear()
	set_process(false)
	for c in get_children():
		if c != _back:
			c.queue_free()
	for c in _back.get_children():
		c.queue_free()


# ---------------------------------------------------------------- big-show effects（juice pass 1b：進化、氣球、變身、獎品揭曉）

## 一個畫出來的效果（FxShape）；back = 畫在雞後面。src：每格回傳中心點（跟著雞走），可省。
func _shape(kind: String, at: Vector2, p: Dictionary, life: float, who: String, back := false, src := Callable(), tex: Texture2D = null) -> FxShape:
	var s := FxShape.new()
	s.kind = kind
	s.p = p
	s.life = maxf(life, 0.01)
	s.src = src
	s.tex = tex
	s.position = src.call() if src.is_valid() else at
	(_back if back else self).add_child(s)
	if _live.size() > 64:
		_live = _live.filter(func(e: Dictionary) -> bool: return is_instance_valid(e["node"]))   # 演完自己消失的就別一直記著
	_live.append({"node": s, "owner": who})
	return s


## 大演出被中斷：這個 owner 放的效果 sec 秒內淡掉（粒子停噴、跑完自己消失）。
func stop_live(who: String, sec := 0.25) -> void:
	var keep: Array = []
	for e in _live:
		if not is_instance_valid(e["node"]):   # 先檢查再指定給有型別的變數（已經 free 的指定過去會報錯）
			continue
		var n: Node = e["node"]
		if e["owner"] != who:
			keep.append(e)
			continue
		if n is FxShape:
			n.stop(sec)
		elif n is CPUParticles2D:
			n.emitting = false
			if not n.one_shot and is_inside_tree():   # 一直噴的（閃光柱）：停噴後等最後一批飛完再收
				get_tree().create_timer(n.lifetime + 0.1).timeout.connect(n.queue_free)
	_live = keep


func live_count(who: String) -> int:
	var n := 0
	for e in _live:
		if e["owner"] == who and is_instance_valid(e["node"]):
			n += 1
	return n


## 光環（後層）：c_in 中心、外緣 α 0；半徑每個方向夾在視窗內。in / hold / out 秒。
func aura(at: Vector2, c_in: Color, c_out: Color, r: float, t_in: float, hold: float, t_out: float, who := "hen", src := Callable(), alpha := 0.6) -> FxShape:
	return _shape("aura", at, {"c_in": c_in, "c_out": c_out, "r": r, "in": t_in, "out": t_out, "alpha": alpha}, t_in + hold + t_out, who, true, src)


## 一下子的白光（前、後兩層）：進化的高潮、神話卡翻面。
func bloom(at: Vector2, color: Color, r: float, sec: float, who := "hen") -> void:
	_shape("aura", at, {"c_in": color, "c_out": color, "r": r, "in": sec * 0.15, "out": sec * 0.85, "alpha": 0.95, "r_from": 0.3}, sec, who, true)
	_shape("aura", at, {"c_in": Color.WHITE, "c_out": color, "r": r * 0.6, "in": sec * 0.15, "out": sec * 0.85, "alpha": 0.8, "r_from": 0.3}, sec, who, false)


## 光芒（後層）：n 條細光從中心往外慢慢轉；每條的長度夾在它那個方向的視窗邊緣內。
func rays(at: Vector2, colors: Array, n: int, length: float, t_in: float, hold: float, t_out: float, spin_dps := 15.0, who := "hen", src := Callable(), phase := 0.0, width_deg := 7.0) -> FxShape:
	return _shape("rays", at, {"colors": colors, "n": n, "len": length, "in": t_in, "out": t_out, "spin_dps": spin_dps, "phase": phase, "width_deg": width_deg}, t_in + hold + t_out, who, true, src)


## 衝擊波（前層）：圓圈從 r_from 擴到 r_to，delay 秒後才出發。
func ring(at: Vector2, color: Color, r_to: float, width: float, sec: float, delay := 0.0, who := "hen") -> FxShape:
	return _shape("ring", at, {"color": color, "r_to": r_to, "width": width, "sec": sec, "delay": delay}, delay + sec, who)


## 匯聚（前層）：n 顆星從半徑 r 螺旋轉進 at（進化的集氣、獎品卡翻面前、合成的光點）。tint = 星星染色。
func converge(at: Vector2, n: int, r: float, turns: float, sec: float, px: float, who := "hen", src := Callable(), tint := Color.WHITE) -> FxShape:
	return _shape("converge", at, {"n": n, "r": r, "turns": turns, "sec": sec, "px": px, "tint": tint}, sec, who, false, src, _tex("fx_sparkle.png"))


## 代幣（前層）：n 枚硬幣從 at 噴出去、再螺旋轉回來被吸進去（進化集氣）。out_frac = 噴出去佔整段的比例。
func tokens(at: Vector2, n: int, r: float, out_frac: float, turns: float, sec: float, px: float, who := "hen", src := Callable()) -> FxShape:
	var tex := _coin_tex()
	var frames := 4 if tex.get_width() >= tex.get_height() * 3 else 1
	return _shape("tokens", at, {"n": n, "r": r, "out_frac": out_frac, "turns": turns, "sec": sec, "px": px, "frames": frames}, sec, who, false, src, tex)


## 元氣彈（前層；合成的魔法，2026-10-19 David：像七龍珠的元氣彈，很多光球被吸進母雞的肚子，要很戲劇化）：sec 秒內陸續冒出
## n 顆光球（越後面冒得越密），從視窗裡離 at 至少 min_dist 的地方被吸進 at（src 跟著肚子走）：越飛越快、拖三個殘影、
## 快到時縮小；orb_px / orb_sec = 光球大小、飛多久的範圍；colors 輪流用。
func gather(at: Vector2, n: int, sec: float, orb_px: Array, orb_sec: Array, min_dist: float, colors: Array, who := "hen", src := Callable()) -> FxShape:
	return _shape("gather", at, {"n": n, "sec": sec, "orb_px": orb_px, "orb_sec": orb_sec, "min_dist": min_dist, "colors": colors,
		"area": BOUNDS, "origin": at, "seed": randi()}, sec + float(orb_sec[1]) + 0.1, who, false, src, soft_ball())


## 肚子裡的光（前層；合成的魔法）：at 一團越長越大的光（grow 秒內 r_from → r_to），一明一暗；life 秒後收（in 0.3、out 0.15）。
func core(at: Vector2, color: Color, r_from: float, r_to: float, grow: float, life: float, who := "hen", src := Callable()) -> FxShape:
	return _shape("core", at, {"color": color, "r_from": r_from, "r_to": r_to, "grow": grow, "in": 0.3, "out": 0.15},
		life, who, false, src, soft_ball())


## 天上劈下來的雷（前層；合成神話的魔法，2026-10-19 David：最高級要更多電，像雷神索爾集雷）：從 sky 劈到 at，sec 秒（一閃就收），
## 粗、帶分岔；width = 粗細倍率。
func strike(sky: Vector2, at: Vector2, width: float, sec: float, color: Color, who := "hen") -> FxShape:
	return _shape("strike", at, {"sky": sky, "width": width, "color": color, "seed": randi()}, sec, who)


## 柔邊光球貼圖（中心白、往外淡到 0）：元氣彈、肚子裡的光共用，程式畫一次。
static var _ball: ImageTexture


static func soft_ball() -> ImageTexture:
	if _ball == null:
		var size := 64
		var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
		for y in size:
			for x in size:
				var d := Vector2(x + 0.5 - size / 2.0, y + 0.5 - size / 2.0).length() / (size / 2.0)
				var a := clampf(1.0 - d, 0.0, 1.0)
				img.set_pixel(x, y, Color(1, 1, 1, a * a * (3.0 - 2.0 * a)))
		img.generate_mipmaps()
		_ball = ImageTexture.create_from_image(img)
	return _ball


## 閃電（前層；合成傳說以上的魔法，2026-10-18 David：像超級賽亞人 2）：at 周圍半寬 rx、半高 ry 的橢圓上一直冒 n 道鋸齒狀的電，
## 每 0.07 秒換一批、每道隨機閃；長 len_min–len_max。color = 外層的光（白芯）。
func lightning(at: Vector2, n: int, rx: float, ry: float, len_min: float, len_max: float, t_in: float, hold: float, t_out: float, color: Color, who := "hen", src := Callable()) -> FxShape:
	return _shape("lightning", at, {"n": n, "rx": rx, "ry": ry, "len_min": len_min, "len_max": len_max, "color": color,
		"in": t_in, "out": t_out, "reroll": 0.07, "seed": randi()}, t_in + hold + t_out, who, false, src)


## 爆開（前層）：n 顆星往四面飛出去。
func burst(at: Vector2, n: int, travel: float, sec: float, px: float, who := "hen") -> FxShape:
	return _shape("burst", at, {"n": n, "travel": travel, "sec": sec, "px": px}, sec, who, false, Callable(), _tex("fx_sparkle.png"))


## 緞帶（變身）：兩條螺旋繞著雞往上轉；前半畫在雞前面、後半在後面。at = 腳底中心，h = 往上多高。
func ribbons(at: Vector2, colors: Array, r: float, h: float, turns: float, width: float, sec: float, who := "hen", src := Callable()) -> void:
	var p := {"colors": colors, "r": r, "h": h, "turns": turns, "width": width, "in": 0.3, "out": 0.4, "scroll": 1.2}
	for side in [1.0, -1.0]:
		var q := p.duplicate()
		q["side"] = side
		_shape("ribbons", at, q, sec, who, side < 0.0, src)


## 頭暈星（前層）：n 顆星繞著頭轉，fling_at 秒後甩出去。src = 頭頂位置。
func dizzy(src: Callable, n: int, rx: float, ry: float, hz: float, sec: float, fling_at: float, who := "hen") -> FxShape:
	return _shape("dizzy", Vector2.ZERO, {"n": n, "rx": rx, "ry": ry, "hz": hz, "fling_at": fling_at, "px": 18.0}, sec, who, false, src, _tex("fx_star.png"))


## 落地的灰圈（前層）。
func dust_ring(at: Vector2, rx_to: float, sec: float, who := "hen") -> FxShape:
	return _shape("dust_ring", at, {"rx_to": rx_to}, sec, who)


## 光柱（後層）：從 base 往上的一道光（獎品揭曉）。
func beam(base: Vector2, color: Color, w: float, h: float, t_in: float, hold: float, t_out: float, side_beams := false, core := false, who := "prize") -> FxShape:
	return _shape("beam", base, {"color": color, "w": w, "h": h, "in": t_in, "out": t_out, "side_beams": side_beams, "core": core}, t_in + hold + t_out, who, true)


## 煙霧（前層，變身 E）：at 為中心、蓋住半寬 rx、半高 ry 的一團卡通雲；in 秒「碰」地長出來、out 秒散開；bumps = 第幾秒某一團鼓一下。
func cloud(at: Vector2, rx: float, ry: float, t_in: float, hold: float, t_out: float, bumps: Array, rumble_px := 3.0, who := "hen") -> FxShape:
	return _shape("cloud", at, {"rx": rx, "ry": ry, "in": t_in, "out": t_out, "bumps": bumps, "rumble_px": rumble_px}, t_in + hold + t_out, who)


## 魔法陣（變身 F）：地上一個橢圓陣，後半畫在雞後面、前半在前面。draw_sec 秒畫出來、shatter_at 秒碎掉、life 秒收。
func magic_circle(at: Vector2, rx: float, ry: float, color: Color, draw_sec: float, shatter_at: float, life: float, who := "hen") -> void:
	for side in [-1.0, 1.0]:
		_shape("magic_circle", at, {"rx": rx, "ry": ry, "color": color, "draw": draw_sec, "shatter": shatter_at, "side": side,
			"in": 0.0, "out": 0.25, "spin_dps": 24.0}, life, who, side < 0.0)


## 光柱（變身 F）：從 base（腳底）往上長到視窗頂，後層亮、前層淡（帶往上飄的光點）。src：每格回傳 base（跟著雞浮起來）。
func pillar(base: Vector2, w: float, color: Color, t_in: float, hold: float, t_out: float, who := "hen", src := Callable()) -> void:
	for side in [-1.0, 1.0]:
		_shape("pillar", base, {"w": w, "color": color, "in": t_in, "out": t_out, "side": side}, t_in + hold + t_out, who, side < 0.0, src)


## 布幕（前層，變身 G）：position = 帷幔底邊中間；回傳那個 FxShape，演出每格改它的 p（drop / close / lift / bumps）。
func curtain(at: Vector2, w: float, h: float, life: float, who := "hen") -> FxShape:
	return _shape("curtain", at, {"w": w, "h": h, "drop": 0.0, "close": 0.0, "lift": 0.0, "bumps": []}, life, who)


## 聚光燈（前層）：從視窗頂打到 at（腳底），下面那圈 w_bot 寬。
func spotlight(at: Vector2, w_bot: float, t_in: float, hold: float, t_out: float, alpha := 0.35, who := "hen") -> FxShape:
	return _shape("spotlight", at, {"w_top": 34.0, "w_bot": w_bot, "in": t_in, "out": t_out, "alpha": alpha}, t_in + hold + t_out, who)


## 蛋殼碎片（前層，金蛋破殼）：n 片從 at 往上往外噴、轉著掉下來，life 秒；size = 碎片大小倍率。
func shards(at: Vector2, n: int, life: float, size := 1.0, who := "hen") -> FxShape:
	return _shape("shards", at, {"n": n, "size": size}, life, who)


## 閃光「叮」（前層）：配件落定、卡片翻面。
func glint(at: Vector2, px: float, sec: float, who := "hen") -> FxShape:
	return _shape("glint", at, {"px": px}, sec, who, false, Callable(), _tex("fx_glint.png"))


## 驚訝線（前層）：頭上冒三條短線（進化的「咦？」，不用字）。
func surprise_lines(at: Vector2, sec: float, who := "hen") -> FxShape:
	return _shape("surprise", at, {}, sec, who)


## 想事情的泡泡（前層；Claude 在忙，Hen 的 think 那段）：owner 是 "think"，演出收 "hen" 的特效時不會被收掉。
## src = 每格回傳泡泡中心（World）；p = Juice.THINK 那組數字，另帶 vis（Callable → 0–1，0 = 先藏起來）、tail（Callable → 頭那一點，World）、
## mode（"dots" / "land" 點點一顆一顆變多、"bulb" 燈泡、"ask" 紅色「?」）。一直在，直到 stop()（縮掉）或 think_done()（噗）。
func think_bubble(src: Callable, p: Dictionary) -> FxShape:
	return _shape("think", Vector2.ZERO, p, 1.0e9, "think", false, src)


## 「餓了」的泡泡（前層；HungerNudge：每週額度快重置還沒用完）：跟想事情的泡泡同一種畫法，owner 是 "hungry"。
## p = Juice.HUNGRY 那組數字，另帶 vis、tail（同 think_bubble）、shape（"speak" 漫畫對話框／"dream" 作夢的雲）；裡面是硬幣＋紅色「!」。
func hungry_bubble(src: Callable, p: Dictionary) -> FxShape:
	p["mode"] = "feed"
	return _shape("think", Vector2.ZERO, p, 1.0e9, "hungry", false, src, _coin_tex())


## 泡泡「噗」（回覆到了）：很快鼓一下，散成一團一團小雲往外、往上飄、縮到不見。不冒星星（2026-10-19 David）。
func think_done(s: FxShape) -> void:
	if not is_instance_valid(s):
		return
	s.p["done_at"] = s.t
	s.life = s.t + maxf(float(s.p.get("done_sec", 0.6)), 0.05)


## 金粉（前層）：從 area 慢慢飄落的小閃光。
func glitter(area: Rect2, n: int, px: float, life: float, who := "hen") -> void:
	if n <= 0:
		return
	area = _clamp_rect(area)
	var tex := _tex("fx_sparkle.png")
	var e := _emitter(tex, n, life)
	var z := _zoom()
	e.explosiveness = 0.5
	e.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	e.emission_rect_extents = area.size / 2.0
	e.direction = Vector2(0.0, 1.0)
	e.spread = 30.0
	e.initial_velocity_min = 5.0
	e.initial_velocity_max = 25.0
	e.gravity = Vector2(0.0, 90.0) * z
	e.damping_min = 20.0 * z
	e.damping_max = 20.0 * z
	e.angle_min = -40.0
	e.angle_max = 40.0
	_set_size(e, tex, px, 0.5)
	e.scale_amount_curve = _curve([Vector2(0.0, 0.2), Vector2(0.15, 1.0), Vector2(0.5, 0.55), Vector2(0.7, 1.0), Vector2(1.0, 0.0)])
	_fire(e, area.get_center())
	_live.append({"node": e, "owner": who})


## 彩紙（前層）：從 at 朝 dir 噴出、翻轉著落下。飛的距離 v²/(2·阻力) 壓在 130 px 內，而且不超過噴的那個扇形裡
## 離視窗邊緣最近的距離 − 16（獎品卡的舞台靠左邊：往左上噴的會飛出視窗），不會一路噴出視窗。
func confetti(at: Vector2, n: int, dir: Vector2, spread: float, life: float, who := "hen") -> void:
	if n <= 0:
		return
	var tex := _tex("fx_confetti.png")
	var e := _emitter(tex, n, life)
	var z := _zoom()
	at = _clamp_point(at)
	var reach := 130.0
	for k in [-1.0, -0.5, 0.0, 0.5, 1.0]:   # × 0.7：重力比阻力大，往下掉的時候橫向還會再滑一段
		reach = minf(reach, (edge_dist(at, dir.normalized().rotated(deg_to_rad(spread) * k)) - 16.0) * 0.7)
	reach = maxf(reach, 40.0)
	e.explosiveness = 0.9
	e.direction = dir.normalized()
	e.spread = spread
	e.initial_velocity_max = sqrt(2.0 * 260.0 * reach)   # 阻力 260（× 縮放）：飛 reach px 停下
	e.initial_velocity_min = e.initial_velocity_max * 0.7
	e.damping_min = 260.0 * z
	e.damping_max = 260.0 * z
	e.gravity = Vector2(0.0, 380.0) * z
	e.angular_velocity_min = -420.0
	e.angular_velocity_max = 420.0
	e.angle_min = 0.0
	e.angle_max = 360.0
	_set_size(e, tex, 10.0, 0.6)
	var g := Gradient.new()
	g.colors = PackedColorArray([Color("#FF6FA8"), Color("#FFD24A"), Color("#6FD3FF"), Color("#8BE07A"), Color("#B58CFF")])
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	e.color_initial_ramp = g
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.65, Color(1, 1, 1, 1))
	e.color_ramp = fade
	_fire(e, _clamp_point(at))
	_live.append({"node": e, "owner": who})


## 往上冒的閃光柱（變身轉圈時從窩邊冒上來）：stop 用 stop_live。
func column(area: Rect2, rate: float, px: float, who := "hen") -> void:
	area = _clamp_rect(area)
	var tex := _tex("fx_sparkle.png")
	var e := CPUParticles2D.new()
	e.texture = tex
	e.lifetime = 0.9
	e.amount = maxi(int(ceil(rate * e.lifetime)), 4)
	e.one_shot = false
	e.local_coords = false
	e.emitting = false
	add_child(e)
	var z := _zoom()
	e.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	e.emission_rect_extents = area.size / 2.0
	e.direction = Vector2(0.0, -1.0)
	e.spread = 12.0
	e.initial_velocity_min = 60.0
	e.initial_velocity_max = 120.0
	e.damping_min = 60.0 * z
	e.damping_max = 60.0 * z
	e.gravity = Vector2(0.0, -20.0) * z
	_set_size(e, tex, px, 0.5)
	e.scale_amount_curve = _curve([Vector2(0.0, 0.0), Vector2(0.25, 1.0), Vector2(1.0, 0.0)])
	_fire(e, area.get_center())
	_live.append({"node": e, "owner": who})


# ---------------------------------------------------------------- internals

func _process(_delta: float) -> void:
	for s in _streams:
		_follow(s)


func _follow(s: Dictionary) -> void:
	var e: CPUParticles2D = s["e"]
	if not is_instance_valid(e):
		return
	var r: Array = s["src"].call()
	if r.size() < 2:
		return
	e.position = _clamp_point(r[0])
	e.direction = Vector2(r[1]).normalized()


func _emitter(tex: Texture2D, count: int, life: float) -> CPUParticles2D:
	var e := CPUParticles2D.new()
	e.texture = tex
	e.amount = maxi(count, 1)
	e.lifetime = maxf(life, 0.05)
	e.one_shot = true
	e.local_coords = false   # 粒子留在世界座標：發射後雞動也不拖著走
	e.emitting = false
	add_child(e)
	e.finished.connect(e.queue_free)
	return e


## 先擺好位置再開噴：不然第一格會從 (0, 0) 噴出來。
func _fire(e: CPUParticles2D, at: Vector2) -> void:
	e.position = at
	e.emitting = true


## 煙的共同樣子：很快慢下來（像空氣）、越飄越大、淡掉、稍微往上浮、隨機轉。
func _puff_look(e: CPUParticles2D, tex: Texture2D, px: float) -> void:
	var z := _zoom()
	e.gravity = Vector2(0.0, -14.0) * z
	e.damping_min = 150.0 * z
	e.damping_max = 220.0 * z
	e.angle_min = 0.0
	e.angle_max = 360.0
	_set_size(e, tex, px, 0.6)
	e.scale_amount_curve = _curve([Vector2(0.0, 0.6), Vector2(1.0, 1.3)], 2.0)
	var g := Gradient.new()   # 前半段不透明、後面才淡掉（一路線性淡的話在深色桌面上整朵都是灰的）
	g.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	g.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	g.add_point(0.55, Color(1.0, 1.0, 1.0, 0.9))
	e.color_ramp = g


## CPU 粒子在 local_coords = false 時每格重算自己的大小、不吃上層（World）的縮放：大小、重力、阻力都要自己乘縮放倍率，
## 不然 200% 時粒子只有一半大、飛的距離也跟 100% 不一樣（速度、發射範圍會被縮放，這兩個不用乘）。
func _zoom() -> float:
	return absf(get_global_transform().get_scale().x) if is_inside_tree() else 1.0


func _set_size(e: CPUParticles2D, tex: Texture2D, px: float, min_frac: float) -> void:
	var k := px / float(maxi(tex.get_width(), tex.get_height())) * _zoom()
	e.scale_amount_min = k * min_frac
	e.scale_amount_max = k


func _curve(points: Array, max_value := 1.0) -> Curve:
	var c := Curve.new()
	c.max_value = max_value
	for p in points:
		c.add_point(p)
	return c


## 羽毛在第 t 秒：往上彈出去被重力拉回，降到終端速度後慢慢飄；左右擺盪、跟著擺的方向斜；最後 35% 淡掉。
func _feather_step(t: float, s: Sprite2D, p0: Vector2, v0: Vector2, sway: float, hz: float, phase: float, life: float) -> void:
	if not is_instance_valid(s):
		return
	const G := 220.0
	const FALL := 45.0   # 終端速度（px/s）：羽毛飄得慢
	var t1 := (FALL - v0.y) / G
	var y := v0.y * t + 0.5 * G * t * t if t < t1 else v0.y * t1 + 0.5 * G * t1 * t1 + FALL * (t - t1)
	var x := v0.x * (1.0 - exp(-3.0 * t)) / 3.0 + sway * sin(TAU * hz * t + phase) * minf(t * 2.0, 1.0)
	var p := _clamp_point(p0 + Vector2(x, y))
	s.position = p
	s.rotation = 0.6 * cos(TAU * hz * t + phase) * minf(t * 2.0, 1.0)
	var a := clampf((life - t) / (life * 0.35), 0.0, 1.0)
	if p.y >= BOUNDS.end.y:
		a = 0.0
	s.self_modulate.a = a


func _clamp_point(p: Vector2) -> Vector2:
	return p.clamp(BOUNDS.position, BOUNDS.end)


func _clamp_rect(r: Rect2) -> Rect2:
	var out := r.intersection(BOUNDS)
	if out.size.x < 2.0 or out.size.y < 2.0:
		return Rect2(_clamp_point(r.get_center()) - Vector2(1.0, 1.0), Vector2(2.0, 2.0))
	return out


func _coin_tex() -> Texture2D:
	if _coin != null:
		return _coin
	var t: Texture2D = tex_loader.call("coin_4.png", false) if tex_loader.is_valid() else null
	if t == null:
		_coin = _tex("fx_sparkle.png")
		return _coin
	var img := t.get_image()
	if img == null:
		_coin = t
		return _coin
	if img.is_compressed():
		img.decompress()
	img.generate_mipmaps()
	_coin = ImageTexture.create_from_image(img)
	return _coin


func _tex(file_name: String) -> Texture2D:
	if tex_loader.is_valid():
		var t: Texture2D = tex_loader.call(file_name, false)
		if t:
			return t
	if not _standins.has(file_name):
		_standins[file_name] = _make_standin(file_name)
	return _standins[file_name]


# ---------------------------------------------------------------- stand-in textures（正式圖：ART_PROMPTS 第十三批）

func _make_standin(file_name: String) -> Texture2D:
	match file_name:
		"fx_sparkle.png":
			return _raster(Vector2i(64, 64), _sparkle_px)
		"fx_puff.png":
			return _raster(Vector2i(64, 64), _puff_px)
		"fx_confetti.png":
			return _raster(Vector2i(16, 10), _confetti_px)
		"fx_star.png":
			return _raster(Vector2i(48, 48), _star_px)
		"fx_glint.png":
			return _raster(Vector2i(64, 64), _glint_px)
		_:
			return _raster(Vector2i(32, 64), _feather_px)


## 彩紙：一小片白色長方形（顏色由粒子的 color_initial_ramp 上）。
static func _confetti_px(p: Vector2) -> Color:
	return Color.WHITE if absf(p.x) <= 7.0 and absf(p.y) <= 4.0 else Color(0, 0, 0, 0)


## 五角星（頭暈星）：奶油黃、深色外框。
static func _star_px(p: Vector2) -> Color:
	var ang := atan2(p.y, p.x) + PI / 2.0
	var spike := lerpf(0.45, 1.0, pow(absf(cos(ang * 2.5)), 2.0))   # 五個尖
	var edge := 21.0 * spike
	var r := p.length()
	if r <= edge - 3.0:
		return Color(1.0, 0.9, 0.42)
	if r <= edge:
		return OUTLINE
	return Color(0, 0, 0, 0)


## 長四角星（「叮」的閃光）：白色、金芯，上下長左右短。
static func _glint_px(p: Vector2) -> Color:
	var v := pow(absf(p.x) / 12.0, 0.6) + pow(absf(p.y) / 30.0, 0.6)
	var h := pow(absf(p.x) / 30.0, 0.6) + pow(absf(p.y) / 12.0, 0.6)
	var s := minf(v, h)
	if s <= 0.35:
		return GOLD
	if s <= 1.0:
		return Color(1, 1, 1, clampf((1.0 - s) * 3.0, 0.0, 1.0))
	return Color(0, 0, 0, 0)


## 四角星：凹邊的星（|x|^e + |y|^e ≤ R^e，e < 1 邊往內凹），外圈深色框、裡面奶油色、中心金色。p 以圖中心為原點。
static func _sparkle_px(p: Vector2) -> Color:
	var r := 30.0
	if _star(p, r * 0.45) <= 1.0:
		return GOLD
	if _star(p, r * 0.76) <= 1.0:
		return CREAM
	if _star(p, r) <= 1.0:
		return OUTLINE
	return Color(0, 0, 0, 0)


static func _star(p: Vector2, r: float) -> float:
	return pow(absf(p.x) / r, 0.75) + pow(absf(p.y) / r, 0.75)


## 三團圓疊成一朵雲：先整朵畫深色框（半徑 +2.5），再整朵畫白（下緣一點點灰），框就只留在外圈。
static func _puff_px(p: Vector2) -> Color:
	var blobs := [[Vector2(-10.0, 5.0), 13.0], [Vector2(10.0, 6.0), 14.0], [Vector2(0.0, -7.0), 16.0]]
	var inside := false
	var edge := false
	for b in blobs:
		var d: float = p.distance_to(b[0])
		if d <= b[1]:
			inside = true
		elif d <= b[1] + 2.5:
			edge = true
	if inside:
		return Color(1, 1, 1).lerp(Color(0.86, 0.87, 0.9), clampf((p.y - 4.0) / 18.0, 0.0, 1.0))
	if edge:
		return OUTLINE
	return Color(0, 0, 0, 0)


## 一根羽毛：兩個圓交出來的葉形（寬 18、高 52，尖朝上），深色框、奶油色、中間一根羽軸（往下多伸出一截）。
static func _feather_px(p: Vector2) -> Color:
	var w := 18.0
	var h := 52.0
	var rc := (w / 2.0 + h * h / (2.0 * w)) / 2.0   # 交出寬 w、高 h 的兩圓：半徑 r、圓心 ±c
	var c := rc - w / 2.0
	var q := p - Vector2(0.0, -3.0)
	var d := maxf(q.distance_to(Vector2(-c, 0.0)), q.distance_to(Vector2(c, 0.0))) - rc
	if absf(p.x) <= 0.9 and p.y > -h * 0.3 and p.y < h / 2.0 + 4.0:
		return QUILL
	if d <= -2.0:
		return FEATHER
	if d <= 0.0:
		return OUTLINE
	return Color(0, 0, 0, 0)


## 每 px 取樣 SS×SS 平均（預乘 alpha）→ 邊緣反鋸齒。fn(以圖中心為原點的座標) -> Color。
static func _raster(size: Vector2i, fn: Callable) -> ImageTexture:
	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var half := Vector2(size) / 2.0
	var n := float(SS * SS)
	for y in size.y:
		for x in size.x:
			var acc := Color(0, 0, 0, 0)
			for sy in SS:
				for sx in SS:
					var c: Color = fn.call(Vector2(x + (sx + 0.5) / SS, y + (sy + 0.5) / SS) - half)
					acc += Color(c.r * c.a, c.g * c.a, c.b * c.a, c.a)
			if acc.a <= 0.0:
				continue
			img.set_pixel(x, y, Color(acc.r / acc.a, acc.g / acc.a, acc.b / acc.a, acc.a / n))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
