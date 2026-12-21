class_name Chicks
extends Node2D
## 小雞（2026-11-27，Clawd on Desk 研究：他們的螃蟹 1 個子 agent 戴耳機、2 個以上耍雜技；我們一個子 agent 一隻小雞）。
## Claude 每多一個在跑的子 agent（ClaudeStatus.subagents_working → TokenEngine／EventTailer 的 subagents），就有一隻小雞從視窗左邊
## 跑進來（一跳一跳、面向右），在窩的左前方轉身坐下（面向左，跟媽媽看同一邊）；子 agent 跑完，最後來的那隻起身往左跑出去。最多 MAX 隻。
## 圖：godot/assets/sprites/hen/chick_stand.png、chick_step.png、chick_sit.png（ART_PROMPTS 第十六批，David 生；面向左、底邊中心 = 腳底）。
## 還沒有圖：程式畫的臨時小雞（黃色圓身體、橘喙、黑眼睛、小翅膀、兩隻腳；同遊戲的深棕外框），圖一放進去就自動換掉。
## 不接滑鼠、不擋硬幣（硬幣從上面飛過去）。

const MAX := 4
const ORBIT_OFFSET := Vector2(-14.0, -14.0)   # 繞著窩跑的橢圓中心（比窩底中心略偏左，右邊不切視窗）
const ORBIT_RX := 92.0           # 左右半徑（World px）：繞過整個窩
const ORBIT_RY := 14.0           # 前後半徑（World px）：前面貼地、後面繞到窩後
const ORBIT_SPEED := 1.65        # 繞圈角速度（rad/s，約 3.8 秒一圈）
const BACK_SCALE := 0.84         # 繞到窩後面時稍微縮小（有前後景深）
const FRONT_SCALE := 1.04        # 跑到窩前面時稍微放大
const GROUND_DY := -4.0          # 進出場的地面高度
const START_X := -64.0           # 從視窗左邊外面跑進來
const RUN_SPEED := 150.0         # 進出場速度（World px／秒）
const HOP_HZ := 3.5              # 一秒跳幾下（每跳換一次腳）
const HOP_PX := 7.0
const STAGGER_SEC := 0.35        # 好幾隻一起來：一隻接一隻出發
const PAUSE_MIN_SEC := 3.5       # 跑多久在前面小歇一下
const PAUSE_MAX_SEC := 6.5
const REST_MIN_SEC := 0.45       # 小歇多久再繼續跑
const REST_MAX_SEC := 0.85
const HEIGHT := 64.0             # 小雞高（World px；媽媽 Lv1 約 150）：臨時的照這個畫，圖照這個高縮放
const ART := ["chick_stand.png", "chick_step.png", "chick_sit.png"]
const ART_DIR := "res://assets/sprites/hen/"
const CHAR_ART := ["subagent_stand.png", "subagent_step.png", "subagent_sit.png"]

var home := Vector2.ZERO       # 窩底中心（World；Main / CoopHen 給）
var _char_dir := ""            # 目前角色包資料夾（"" = 預設母雞）
var _want := 0
var _wait := 0.0               # 下一隻出發前還要等幾秒
var _list: Array[Chick] = []
var _tex := {}                 # "stand"/"step"/"sit" → Texture2D（三張都在才用圖）


func _ready() -> void:
	_reload_textures()


## 跟著主人的角色包換子 agent 小夥伴（Hen -> chick, Pony -> pony, Bunny -> bunny, Inkbox -> octopus, Sheep -> sheep）。
## 該角色資料夾有 subagent_stand/step/sit.png 就用那組，沒有（預設母雞、ian_hen）回退到 hen/chick_*.png。
func set_character(char_dir: String) -> void:
	var norm := char_dir
	if norm != "" and not norm.ends_with("/"):
		norm += "/"
	if norm == _char_dir and not _tex.is_empty() and not CustomPets.is_custom(norm):   # a custom pack may have been reloaded with new art
		return
	_char_dir = norm
	_reload_textures()
	for c in _list:
		c.set_textures(_tex)


func character_dir() -> String:
	return _char_dir


func textures() -> Dictionary:
	return _tex


static func _load_pack(dir: String, names: Array) -> Dictionary:
	for n in names:
		if not CustomPets.exists(dir + String(n)):   # res:// or a player's custom pack
			return {}
	return {
		"stand": CustomPets.load_tex(dir + String(names[0])),
		"step": CustomPets.load_tex(dir + String(names[1])),
		"sit": CustomPets.load_tex(dir + String(names[2])),
	}


func _reload_textures() -> void:
	var t := {}
	if _char_dir != "":
		t = _load_pack(_char_dir, CHAR_ART)
	if t.is_empty():
		t = _load_pack(ART_DIR, ART)
	_tex = t


## 在跑的子 agent 有幾個（訊號直接接這裡）。
func set_count(n: int) -> void:
	_want = clampi(n, 0, MAX)


## 現在有幾隻（含跑進來、跑出去中的；測試用）。
func count() -> int:
	return _list.size()


## 已經進場繞著主人跑的有幾隻（含小歇；測試用）。
func running() -> int:
	return _list.filter(func(c: Chick) -> bool: return c.phase == "run" or c.phase == "rest").size()


## 相容舊測試介面：等同 running()。
func sitting() -> int:
	return running()


func _process(delta: float) -> void:
	var staying := _list.filter(func(c: Chick) -> bool: return c.phase != "out")
	_wait = maxf(0.0, _wait - delta)
	if staying.size() < _want and _wait <= 0.0:
		_spawn(_free_slot())
		_wait = STAGGER_SEC
	elif staying.size() > _want:
		var last: Chick = staying[0]
		for c in staying:
			if c.slot > last.slot:
				last = c
		last.leave()
	for c in _list.duplicate():
		c.step(delta)
		if c.phase == "gone":
			_list.erase(c)
			c.queue_free()


func _free_slot() -> int:
	var used := {}
	for c in _list:
		if c.phase != "out":
			used[c.slot] = true
	for i in MAX:
		if not used.has(i):
			return i
	return MAX - 1


func _spawn(slot: int) -> void:
	var c := Chick.new()
	c.slot = slot
	c.tex = _tex
	c.center = home + ORBIT_OFFSET
	c.angle = PI   # 從窩的左緣切進橢圓，無縫接上繞圈
	c.orbit_dir = -1.0 if slot % 2 == 0 else 1.0   # 奇偶隻反向繞，像一群小夥伴在周圍跑來跑去
	c.speed = ORBIT_SPEED * (0.92 + float(slot) * 0.08)
	c.seat = c.center + Vector2(-ORBIT_RX, 0.0)
	c.position = Vector2(START_X, c.seat.y)
	c.phase = "in"
	c.seed_t = randf() * 10.0
	c.next_rest = randf_range(PAUSE_MIN_SEC, PAUSE_MAX_SEC)
	c.z_as_relative = false
	c.z_index = 2
	add_child(c)
	_list.append(c)


## 一隻小夥伴：跑進來 → 繞著主人的窩前後跑（前面 z=2、後面 z=-1，偶爾在前面小歇一下）→ 跑出去。
## 原點 = 腳底中心；圖、臨時的都畫成面向左，往右跑時左右翻。
class Chick extends Node2D:
	var slot := 0
	var center := Vector2.ZERO
	var seat := Vector2.ZERO
	var angle := PI
	var orbit_dir := -1.0      # -1 = 前面往右、後面往左；+1 = 前面往左、後面往右
	var speed := Chicks.ORBIT_SPEED
	var phase := "in"          # in / run / rest / out / gone
	var tex := {}
	var seed_t := 0.0
	var next_rest := 4.0
	var _rest_left := 0.0
	var _t := 0.0
	var _pose := "stand"
	var _spr: Sprite2D

	func _ready() -> void:
		if not tex.is_empty():
			_spr = Sprite2D.new()
			_spr.centered = false
			add_child(_spr)
		_apply()

	func set_textures(t: Dictionary) -> void:
		tex = t
		if not tex.is_empty() and _spr == null:
			_spr = Sprite2D.new()
			_spr.centered = false
			add_child(_spr)
		elif tex.is_empty() and _spr != null:
			_spr.queue_free()
			_spr = null
		_apply()

	func leave() -> void:
		if phase != "out" and phase != "gone":
			phase = "out"
			z_index = 2

	func step(delta: float) -> void:
		_t += delta
		match phase:
			"in", "out":
				var target := seat.x if phase == "in" else Chicks.START_X
				var dir := signf(target - position.x)
				position.x = move_toward(position.x, target, Chicks.RUN_SPEED * delta)
				var hop := absf(sin(_t * Chicks.HOP_HZ * PI))
				position.y = move_toward(position.y, seat.y, Chicks.RUN_SPEED * delta) - hop * Chicks.HOP_PX
				_pose = "step" if int(_t * Chicks.HOP_HZ * 2.0) % 2 == 0 else "stand"
				scale = Vector2(-1.0 if dir > 0.0 else 1.0, 1.0)
				z_index = 2
				if is_equal_approx(position.x, target):
					if phase == "in":
						phase = "run"
						angle = PI
						_t = 0.0
					else:
						phase = "gone"
			"run":
				angle = wrapf(angle + orbit_dir * speed * delta, 0.0, TAU)
				var depth := sin(angle)   # +1 = 窩正前方，-1 = 窩正後方
				var k := lerpf(Chicks.BACK_SCALE, Chicks.FRONT_SCALE, (depth + 1.0) * 0.5)
				var hop := absf(sin((_t + seed_t) * Chicks.HOP_HZ * PI))
				position = center + Vector2(cos(angle) * Chicks.ORBIT_RX, depth * Chicks.ORBIT_RY - hop * Chicks.HOP_PX * k)
				var vx := -sin(angle) * orbit_dir
				scale = Vector2(-k if vx > 0.0 else k, k)
				z_index = 2 if depth >= 0.0 else -1
				_pose = "step" if int((_t + seed_t) * Chicks.HOP_HZ * 2.0) % 2 == 0 else "stand"
				next_rest -= delta
				if next_rest <= 0.0 and depth > 0.35:
					phase = "rest"
					_rest_left = randf_range(Chicks.REST_MIN_SEC, Chicks.REST_MAX_SEC)
					next_rest = randf_range(Chicks.PAUSE_MIN_SEC, Chicks.PAUSE_MAX_SEC)
			"rest":
				_rest_left -= delta
				var depth := sin(angle)
				var k := lerpf(Chicks.BACK_SCALE, Chicks.FRONT_SCALE, (depth + 1.0) * 0.5)
				position = center + Vector2(cos(angle) * Chicks.ORBIT_RX, depth * Chicks.ORBIT_RY)
				var br := sin((_t + seed_t) * TAU / 1.4)
				scale = Vector2(k, k * (1.0 + br * 0.03))
				z_index = 2
				_pose = "sit"
				if _rest_left <= 0.0:
					phase = "run"
		_apply()

	func _apply() -> void:
		if _spr != null:
			var t: Texture2D = tex[_pose]
			_spr.texture = t
			var k := Chicks.HEIGHT / float(t.get_height())
			_spr.scale = Vector2(k, k)
			_spr.position = Vector2(-t.get_width() * k / 2.0, -t.get_height() * k)
		else:
			queue_redraw()

	# ---- 臨時小雞（沒圖的時候）：面向左，高約 HEIGHT。先畫外框（放大一圈的深色），再畫填色，身體跟頭的外框才會連成一塊。
	const INK := Color("#2B1B17")
	const YELLOW := Color("#FFD84D")
	const SHADE := Color("#F2BE2E")
	const ORANGE := Color("#F29A2E")

	func _draw() -> void:
		if _spr != null:
			return
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * Chicks.HEIGHT / 26.0)   # 下面的座標是照 26 px 高畫的
		var sit := _pose == "sit"
		var body_c := Vector2(2.0, -8.0) if sit else Vector2(2.0, -10.0)
		var body_r := Vector2(12.0, 8.0) if sit else Vector2(10.5, 8.5)
		var head_c := Vector2(-5.0, -17.0) if sit else Vector2(-5.0, -19.5)
		var head_r := 7.0
		if not sit:
			var spread := 4.0 if _pose == "step" else 1.5
			for lx in [-1.0 - spread, 4.0 + spread * 0.5]:
				draw_line(Vector2(lx * 0.6 + 1.0, -3.0), Vector2(lx, 0.0), INK, 3.2, true)
				draw_line(Vector2(lx * 0.6 + 1.0, -3.0), Vector2(lx, 0.0), ORANGE, 1.6, true)
		_ellipse(body_c, body_r + Vector2(2, 2), INK)
		draw_circle(head_c, head_r + 2.0, INK)
		_ellipse(body_c, body_r, YELLOW)
		_ellipse(body_c + Vector2(1.0, 2.5), body_r * Vector2(0.85, 0.55), SHADE)   # 肚子下面一點影子
		_ellipse(body_c, body_r * Vector2(0.92, 0.78) - Vector2(0, 1.0), YELLOW)
		draw_circle(head_c, head_r, YELLOW)
		_ellipse(body_c + Vector2(4.5, 0.0), Vector2(5.0, 3.4) + Vector2(1.2, 1.2), INK)   # 小翅膀
		_ellipse(body_c + Vector2(4.5, 0.0), Vector2(5.0, 3.4), SHADE)
		var tip := head_c + Vector2(-head_r - 5.0, 1.5)
		var beak := PackedVector2Array([head_c + Vector2(-head_r + 1.0, -1.2), tip, head_c + Vector2(-head_r + 1.0, 3.2)])
		draw_colored_polygon(beak, ORANGE)
		draw_polyline(PackedVector2Array([beak[0], beak[1], beak[2]]), INK, 1.4, true)
		draw_circle(head_c + Vector2(-2.5, -1.2), 1.7, INK)                                # 眼睛
		draw_circle(head_c + Vector2(-2.9, -1.8), 0.6, Color.WHITE)
		draw_circle(head_c + Vector2(-1.0, 2.6), 1.5, Color(1.0, 0.6, 0.55, 0.55))        # 腮紅

	func _ellipse(c: Vector2, r: Vector2, col: Color) -> void:
		var pts := PackedVector2Array()
		for i in 24:
			var a := TAU * i / 24.0
			pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
		draw_colored_polygon(pts, col)
