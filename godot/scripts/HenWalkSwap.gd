class_name HenWalkSwap
extends Window
## 照用量換位置時，雞自己走過去（2026-12-10 Boss 交接單 hen-walk-swap，David 選 (a)：窩不動、只有雞走）。
## 每隻雞是一個原生視窗，走到隔壁的窩會被自己的視窗切掉，所以另開一個透明、無邊框、不接滑鼠、置頂的視窗（同 CraftFlight）
## 蓋住要換位置的那幾個窩：Main 把窩裡坐著的雞先藏起來（Hen.set_walk_hidden），這裡畫走路的雞，走完 Main 關掉這個視窗、
## 窩裡的雞再出來（已經換好帳號）。座標一律螢幕 px（content_scale_factor = 1，大小由 Main 算好給）。
## 三拍共 TOTAL 秒：
##   站起來（STAND_SEC）：壓扁再彈高；Lv1 用 hen_stand_sit_lv1 第 1 格，Lv2–4 用走路圖兩腳併攏那格；要往右走的站到一半轉身。
##   走過去（WALK_SEC）：hen_walk_lv1..4 四格照 FPS 輪、上下小跳；原圖面向右，往右走不翻、往左走翻面。
##     往右走的（% 比較高、要去右邊的）畫在前面。
##   坐下去（SIT_SEC）：到了轉回面向左、壓扁坐進窩；Lv1 用 hen_stand_sit_lv1 第 2 格。
## 開出來之後別改它的旗標（同 CraftFlight：Godot 重寫視窗 style 之後畫面會停住）；疊順序交給 Main（WinPassthrough.raise_window）。
## 圖：tools/hen_walk.py 轉的 hen_walk_lv1..4.png、hen_stand_sit_lv1.png、hen_walk.json（每張在遊戲裡再放大多少才跟 hen_sit_4 同大小）。
## 角色包（小馬、白兔、章魚；2026-12-10）：characters/<id>/walk_lv1..4.png + walk.json（tools/hen_walk.py --character），沒有 stand_sit 圖——
## 站起來、坐下去用走路圖的 stand_frame 那格（walk.json，缺 = STAND_FRAME）；scale 已含 anchors.json 那一級的 "scale"；不套羽毛換色。
## 一次可以混著走（雞跟小馬換位置）：每隻 walker 帶自己的 art。

const STAND_SEC := 0.15
const WALK_SEC := 0.70
const SIT_SEC := 0.15
const TOTAL := STAND_SEC + WALK_SEC + SIT_SEC
const FPS := 9.0              # 走路圖每秒幾格
const BOB := 3.0              # 走路時上下跳幾 px（× 雞放大幾倍）
const STAND_FRAME := 1        # 走路圖裡兩腳併攏的那格（Lv2–4 站起來、坐下去用）
const SQUASH := Vector2(1.08, 0.82)   # 坐著的樣子：站起來從這裡彈開、坐下去壓回這裡
const MARGIN := 12.0          # 視窗比雞再大一圈
const CELL := 256.0

var _walkers: Array = []      # [{from, to, line_from, line_to, px, level, scale, sit_scale, s: Sprite2D, walk: Texture2D, sit: Texture2D}]
var _t := 0.0


func _init() -> void:
	title = "walk"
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


## 檔名：雞是 hen_walk*.png / hen_walk.json（在 hen_dir），角色包是 walk*.png / walk.json（在角色包資料夾）。
static func _prefix(pack: bool) -> String:
	return "" if pack else "hen_"


## 走路圖齊不齊（只看檔案在不在，不讀圖；Hen.can_walk 用）。
static func has_art(dir: String, pack := false) -> bool:
	var pre := dir + _prefix(pack)
	if CustomPets.is_custom(dir):   # player's custom pack: only walk art that CustomPets.scan accepted
		return not CustomPets.walk_meta(dir).is_empty()
	if dir == "" or not FileAccess.file_exists(pre + "walk.json"):
		return false
	for lv in range(1, 5):
		if not ResourceLoader.exists(pre + "walk_lv%d.png" % lv):
			return false
	return true


## 走路的圖齊不齊（四級的走路圖＋ walk.json）：{"walk": {lv: {tex, scale}}, "stand_sit": {tex, scale}, "stand_frame", "pack"}；
## 缺一張就回 {}（Main 退回整排滑過去）。pack = 角色包（檔名沒有 hen_ 開頭）。
static func load_art(dir: String, pack := false) -> Dictionary:
	var pre := dir + _prefix(pack)
	var json_path := pre + "walk.json"
	var custom := CustomPets.is_custom(dir)
	if dir == "" or (not custom and not FileAccess.file_exists(json_path)):
		return {}
	var meta: Variant = CustomPets.walk_meta(dir) if custom else JSON.parse_string(FileAccess.get_file_as_string(json_path))
	if not (meta is Dictionary) or not (meta.get("walk") is Dictionary):
		return {}
	var art := {"walk": {}, "stand_sit": {}, "stand_frame": maxi(int(meta.get("stand_frame", STAND_FRAME)), 0), "pack": pack}
	for lv in range(1, 5):
		var path := pre + "walk_lv%d.png" % lv
		var m: Variant = meta.walk.get(str(lv))
		if not (m is Dictionary) or not CustomPets.exists(path):
			return {}
		art.walk[lv] = {"tex": CustomPets.load_tex(path), "scale": float(m.get("scale", 1.0)), "frames": int(m.get("frames", 4))}
	var ss: Variant = meta.get("stand_sit")
	if ss is Dictionary and ResourceLoader.exists(pre + "stand_sit_lv1.png"):   # 沒有也行：Lv1 跟別級一樣用走路圖
		art.stand_sit = {"tex": load(pre + "stand_sit_lv1.png"), "scale": float(ss.get("scale", 1.0)), "frames": int(ss.get("frames", 2))}
	return art


## walkers：每隻 {from, to（開始、結束時腳底中心，螢幕 px）, line_from, line_to（走路那條線在兩個窩的位置，螢幕 px）,
##   px（hen_sit_4 一格的 1 px 在螢幕上幾 px：Hen 那一級的 scale × 雞放大幾倍）, level, feather（Color，a = 0 = 白的）,
##   art（可省：這隻自己的 load_art()——角色包；沒帶就用下面那份）}。
## art = load_art()（沒帶自己那份的 walker 用）。加進場景樹、show() 之前叫。
func setup(walkers: Array, art: Dictionary = {}) -> void:
	var area := Rect2()
	var first := true
	for w: Dictionary in walkers:
		var lv := clampi(int(w.level), 1, 4)
		var own: Dictionary = w.get("art", art)
		var walk: Dictionary = own.walk[lv]
		var sit: Dictionary = own.get("stand_sit", {}) if lv == 1 else {}
		var item := w.duplicate()
		item.erase("art")
		item.pack = bool(own.get("pack", false))
		item.stand_frame = clampi(int(own.get("stand_frame", STAND_FRAME)), 0, maxi(int(walk.frames) - 1, 0))
		item.level = lv
		item.walk = walk.tex
		item.walk_frames = int(walk.frames)
		item.scale = float(walk.scale)
		item.sit = sit.get("tex")
		item.sit_frames = int(sit.get("frames", 2))
		item.sit_scale = float(sit.get("scale", 1.0))
		_walkers.append(item)
		var half := CELL * float(w.px) * maxf(item.scale, item.sit_scale) * SQUASH.x / 2.0 + MARGIN
		var tall := CELL * float(w.px) * maxf(item.scale, item.sit_scale) * 1.06 + BOB * float(w.px) + MARGIN
		for p: Vector2 in [w.from, w.to, w.line_from, w.line_to]:
			var r := Rect2(p.x - half, p.y - tall, half * 2.0, tall + MARGIN)
			area = r if first else area.merge(r)
			first = false
	position = Vector2i(area.position.floor())
	size = Vector2i(area.size.ceil()).max(Vector2i.ONE)
	var layer := Node2D.new()
	layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(layer)
	for item: Dictionary in _walkers:
		var s := Sprite2D.new()
		s.centered = false
		s.offset = Vector2(-CELL / 2.0, -CELL)   # 腳底中心在原點（同 Hen）
		s.z_index = 2 if heading(item) > 0.0 else 1   # 往右走的在前面
		var c: Color = item.get("feather", Color(0, 0, 0, 0))
		if c.a > 0.0 and not bool(item.pack):   # 角色包不套羽毛換色
			s.material = HenRig.feather_material(c)
		layer.add_child(s)
		item.s = s
	_apply()


## 往哪邊走：+1 右、-1 左（沒有左右移動 = 0）。
static func heading(w: Dictionary) -> float:
	return signf(float(w.to.x) - float(w.from.x))


## 走一步；回 true = 走完了（Main 關掉這個視窗、讓窩裡的雞出來）。
func advance(delta: float) -> bool:
	_t = minf(_t + delta, TOTAL)
	_apply()
	return _t >= TOTAL


func elapsed() -> float:
	return _t


func walker_count() -> int:
	return _walkers.size()


## 第 i 隻現在的樣子（pose()），測試、審圖用。
func walker_pose(i: int) -> Dictionary:
	return pose(_walkers[i], _t)


## t 秒時的樣子：{pos（腳底中心，螢幕 px）, flip（true = 面向左）, frame, sit（用 hen_stand_sit 那張）, squash（x、y 各乘多少）, beat}。
static func pose(w: Dictionary, t: float) -> Dictionary:
	var dir := heading(w)
	var lv1_art: bool = w.get("sit") != null
	var stand_frame := int(w.get("stand_frame", STAND_FRAME))   # 沒有 stand_sit 圖：走路圖裡站好的那格
	if t < STAND_SEC:
		var u := t / STAND_SEC
		var e := 1.0 - pow(1.0 - u, 2.0)
		var pop := sin(u * PI) * 0.06   # 彈起來過頭一點
		return {"beat": "stand", "pos": Vector2(w.from.x, lerpf(w.from.y, w.line_from.y, e)), "flip": u < 0.5 or dir < 0.0,
			"frame": 0 if lv1_art else stand_frame, "sit": lv1_art,
			"squash": Vector2(lerpf(SQUASH.x, 1.0, e), lerpf(SQUASH.y, 1.0, e) + pop)}
	if t < STAND_SEC + WALK_SEC:
		var wt := t - STAND_SEC
		var u := wt / WALK_SEC
		var e := lerpf(u, smoothstep(0.0, 1.0, u), 0.5)   # 起步、停下來緩一點，中間幾乎等速
		var line: Vector2 = (w.line_from as Vector2).lerp(w.line_to, e)
		var hop := absf(sin(PI * wt * FPS / 2.0)) * BOB * float(w.px)
		return {"beat": "walk", "pos": Vector2(line.x, line.y - hop), "flip": dir < 0.0,
			"frame": int(wt * FPS) % maxi(int(w.get("walk_frames", 4)), 1), "sit": false, "squash": Vector2.ONE}
	var u := clampf((t - STAND_SEC - WALK_SEC) / SIT_SEC, 0.0, 1.0)
	var e := u * u
	var seated := lv1_art and u >= 0.35
	return {"beat": "sit", "pos": Vector2(w.to.x, lerpf(w.line_to.y, w.to.y, e)), "flip": true,
		"frame": (1 if seated else 0) if lv1_art else stand_frame, "sit": lv1_art,
		"squash": Vector2.ONE if seated else Vector2(lerpf(1.0, SQUASH.x, e), lerpf(1.0, SQUASH.y, e))}


func _apply() -> void:
	for item: Dictionary in _walkers:
		var s: Sprite2D = item.s
		var p := pose(item, _t)
		var use_sit := bool(p.sit)
		s.texture = item.sit if use_sit else item.walk
		s.hframes = int(item.sit_frames) if use_sit else int(item.walk_frames)
		s.frame = clampi(int(p.frame), 0, s.hframes - 1)
		s.flip_h = bool(p.flip)
		s.scale = (p.squash as Vector2) * float(item.px) * (float(item.sit_scale) if use_sit else float(item.scale))
		s.position = (p.pos as Vector2) - Vector2(position)
