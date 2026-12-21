class_name CraftFlight
extends Window
## 合成的材料飛進母雞嘴裡（Juice.CRAFT A，2026-10-18 David：十件材料飛進母雞嘴裡 → 發光、像魔法一樣抖 → 吐出新東西）。
## 合成視窗、收藏頁、母雞是三個原生視窗，材料要從一個飛到另一個，所以另開一個透明、無邊框、不接滑鼠、置頂的視窗
## 蓋住它們（座標一律螢幕 px），飛完就關。2026-10-18 實機（Windows、GL 相容模式）驗過：透明視窗疊在別的視窗上看得到後面。
## 開出來之後別再改它的 always_on_top 之類的旗標：Godot 會重寫視窗 style（SWP_FRAMECHANGED），實測之後畫面就停住不更新了；
## 要疊順序交給 Main（WinPassthrough.raise_window，只改 z 順序）。
## 開出來時十件材料疊在合成格的圖上，浮起來（lift_px）、一閃一閃地等（母雞在忙就等她，最多 wait_max 秒）；
## launch() 之後一件接一件（stagger）起飛：三次貝茲曲線——先往上拱（arc）、往旁邊拐（swirl），最後一段順著喙的方向
## 從喙前面 approach_px 倒著飛進喙尖（2026-10-18 David：原本像從喙上面飛過去、落到喙根），越飛越快（t^1.6）、轉圈、
## 先大一點（grow）再縮進嘴（end_scale）。目標（喙尖、喙的方向）每格重問一次——她咕嚕的時候頭會動。
## 沒有拖尾的星星（2026-10-18 David：螺旋的星星看起來很亂，拿掉）；每件進嘴時喙尖冒幾顆星。
## 每件進嘴發 arrived(i, n)；全部進嘴、星星淡完發 finished、關掉自己。

signal arrived(i: int, n: int)
signal finished

const MARGIN := 48.0       # 視窗比材料、嘴再大一圈：材料起飛時放大、星星飄開
const POP_STARS := 3       # 每件進嘴時喙尖冒幾顆星
const POP_GOLD := Color(1.0, 0.86, 0.35)   # 冒的星星偏金色、帶一點材料的稀有度色（普通是灰色，單用會灰灰的）

var _p := {}
var _target: Callable      # () -> Vector2：喙尖（螢幕 px）
var _approach: Callable    # () -> Vector2：喙朝哪裡（單位向量，從嘴裡指向喙尖）
var _items: Array = []     # [{s, from（螢幕 px）, base（剛好蓋住格子那張圖的 scale）, color, sec, arc, spin, swirl, delay, p0, done}]
var _layer: Node2D
var _star: Texture2D
var _stars: Array = []     # [{s: Sprite2D, t, life, v: Vector2, k: float}]
var _launched := false
var _lead := 0.0           # launch 時還沒浮完的那段：第一件等浮完才起飛
var _wait := 0.0           # 開出來之後的秒數（浮起來、等）
var _t := 0.0              # launch 之後的秒數
var _landed := 0
var _done := false


func _init() -> void:
	title = "craft"
	borderless = true
	transparent = true
	transparent_bg = true
	always_on_top = true
	unfocusable = true
	mouse_passthrough = true
	transient = false
	exclusive = false
	wrap_controls = false
	visible = false


## starts：CraftWindow.slot_icons()（螢幕 px 的圖框 + 貼圖，依放入順序）；target：喙尖（螢幕 px）；approach：喙的方向；
## colors：每件的稀有度色（進嘴時冒的星）；star：星星貼圖；p：Juice.preset(cfg, "craft")；usable：螢幕可用範圍（視窗夾在裡面）。
## 加進場景樹、show() 之前叫。
func setup(starts: Array, target: Callable, approach: Callable, colors: Array, star: Texture2D, p: Dictionary, usable: Rect2i) -> void:
	_p = p
	_target = target
	_approach = approach
	_star = star
	var tip: Vector2 = target.call()
	var area := Rect2(tip, Vector2.ZERO)
	for st in starts:
		area = area.merge(st.rect)
	var front := tip + (approach.call() as Vector2) * float(p.approach_px) * 1.5   # 最後一段從喙前面進來：那一塊也要在視窗裡
	area = area.expand(front)
	var arc: Array = p.arc
	var rise := area.size.length() * float(arc[1]) * 0.6   # 弧線往上拱的那段也要在視窗裡
	area = area.grow(MARGIN)
	area.position.y -= rise + float(p.lift_px)
	area.size.y += rise + float(p.lift_px)
	area = area.intersection(Rect2(usable))
	position = Vector2i(area.position.floor())
	size = Vector2i(area.size.ceil()).max(Vector2i.ONE)
	_layer = Node2D.new()
	add_child(_layer)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var fly: Array = p.fly_sec
	var spin: Array = p.spin_turns
	var swirl: Array = p.swirl
	for i in starts.size():
		var st: Dictionary = starts[i]
		var r: Rect2 = st.rect
		var tex: Texture2D = st.get("tex")
		var s := Sprite2D.new()
		s.texture = tex if tex != null else star
		s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var base := minf(r.size.x / maxf(s.texture.get_width(), 1.0), r.size.y / maxf(s.texture.get_height(), 1.0))
		s.scale = Vector2.ONE * base
		s.position = r.get_center() - Vector2(position)
		_layer.add_child(s)
		_items.append({"s": s, "from": r.get_center(), "base": base, "color": colors[i] if i < colors.size() else Color.WHITE,
			"sec": rng.randf_range(float(fly[0]), float(fly[1])), "arc": rng.randf_range(float(arc[0]), float(arc[1])),
			"spin": rng.randf_range(float(spin[0]), float(spin[1])) * (1.0 if rng.randf() < 0.5 else -1.0),
			"swirl": rng.randf_range(float(swirl[0]), float(swirl[1])) * (1.0 if i % 2 == 0 else -1.0),   # 左右輪流往外拐
			"delay": float(p.stagger) * i, "p0": Vector2.INF, "done": false})


## 母雞張好嘴了：一件接一件起飛（還沒浮完的話等浮完）。
func launch() -> void:
	if _launched:
		return
	_launched = true
	_lead = maxf(float(_p.lift_sec) - _wait, 0.0)


func _process(delta: float) -> void:
	if _done:
		return
	_wait += delta
	if _launched:
		_t += delta
	elif _wait > float(_p.wait_max):
		launch()   # 母雞一直沒空（演出被打斷之類）：照飛，別卡在半空
	var tip: Vector2 = _target.call() - Vector2(position) if _target.is_valid() else Vector2(size) / 2.0
	var dir: Vector2 = _approach.call() if _approach.is_valid() else Vector2.LEFT
	for i in _items.size():
		var it: Dictionary = _items[i]
		if it.done:
			continue
		var s: Sprite2D = it.s
		var lt := _t - _lead - float(it.delay) if _launched else -1.0
		if lt < 0.0:
			_hover(it, s)
			continue
		if it.p0 == Vector2.INF:
			it.p0 = s.position
		_fly(i, it, s, clampf(lt / float(it.sec), 0.0, 1.0), tip, dir)
	_update_stars(delta)
	if _landed >= _items.size() and _stars.is_empty():
		_done = true
		finished.emit()
		queue_free()


## 還沒起飛：從格子裡浮起來（緩出），浮好之後上下輕輕晃、一閃一閃。
func _hover(it: Dictionary, s: Sprite2D) -> void:
	var u := clampf(_wait / maxf(float(_p.lift_sec), 0.01), 0.0, 1.0)
	var e := 1.0 - pow(1.0 - u, 3.0)
	var bob := sin(_wait * 7.0 + float(it.delay) * 25.0) * 1.5 * u
	s.position = it.from - Vector2(position) + Vector2(0.0, -float(_p.lift_px) * e + bob)
	s.scale = Vector2.ONE * float(it.base) * (1.0 + 0.06 * e)
	var glow := 1.0 + 0.35 * e * (0.5 + 0.5 * sin(_wait * 9.0 + float(it.delay) * 25.0))
	s.modulate = Color(glow, glow, glow)


## 飛（u 0–1）：三次貝茲曲線（起點往上拱 arc、往旁邊拐 swirl 成距離；終點前一個控制點在喙前面 approach_px，
## 最後一段順著喙倒著進喙尖）、越飛越快、轉圈；前四分之一長到 grow 倍、撐到六成、最後四成縮進嘴（end_scale）；
## 到喙尖就收掉、冒星、發 arrived。
func _fly(i: int, it: Dictionary, s: Sprite2D, u: float, tip: Vector2, dir: Vector2) -> void:
	var e := pow(u, 1.6)
	var p0: Vector2 = it.p0
	var span := tip - p0
	var dist := span.length()
	var side := Vector2(-span.y, span.x).normalized() if dist > 1.0 else Vector2.RIGHT
	var c1 := p0 + Vector2(0.0, -dist * float(it.arc)) + side * dist * float(it.swirl)
	var c2 := tip + dir * maxf(float(_p.approach_px), dist * 0.3)
	s.position = p0.bezier_interpolate(c1, c2, tip, e)
	var grow := float(_p.grow)
	var k := grow
	if u < 0.25:
		k = lerpf(1.06, grow, sin(u / 0.25 * PI / 2.0))
	elif u > 0.6:
		k = lerpf(grow, float(_p.end_scale), pow((u - 0.6) / 0.4, 1.5))
	s.scale = Vector2.ONE * float(it.base) * k
	s.rotation = TAU * float(it.spin) * e
	s.modulate = Color(1.25, 1.25, 1.25)
	if u < 1.0:
		return
	it.done = true
	s.visible = false
	_landed += 1
	for j in POP_STARS:
		_spawn_star(tip, it.color, float(_p.pop_px), 0.3, Vector2.from_angle(randf() * TAU) * randf_range(40.0, 90.0))
	arrived.emit(i, _items.size())


func _spawn_star(at: Vector2, color: Color, px: float, life: float, v: Vector2) -> void:
	if _star == null:
		return
	var s := Sprite2D.new()
	s.texture = _star
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	s.position = at
	s.rotation = randf() * TAU
	s.modulate = POP_GOLD.lerp(color, 0.35).lightened(0.25)
	var k := px / maxf(float(maxi(_star.get_width(), _star.get_height())), 1.0)
	s.scale = Vector2.ONE * k
	_layer.add_child(s)
	_layer.move_child(s, 0)   # 星星在材料後面
	_stars.append({"s": s, "t": 0.0, "life": life, "v": v, "k": k})


func _update_stars(delta: float) -> void:
	var keep: Array = []
	for st in _stars:
		var s: Sprite2D = st.s
		st.t = float(st.t) + delta
		var u := float(st.t) / maxf(float(st.life), 0.01)
		if u >= 1.0:
			s.queue_free()
			continue
		s.position += st.v * delta
		st.v = st.v * maxf(1.0 - 4.0 * delta, 0.0)
		s.scale = Vector2.ONE * float(st.k) * (1.0 - u * 0.6)
		s.modulate.a = 1.0 - u * u
		keep.append(st)
	_stars = keep
