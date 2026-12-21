class_name Egg
extends Sprite2D
## 雞窩旁待點擊的金蛋：2 幀 sheet（常態 / 發亮）。點擊 → hatch()：換成 egg_hatch_6 sheet 演破殼，演完發 hatched
## （Main 收到才向事件來源要 egg_opened）。沒有破殼圖就立刻發 hatched。M2：hatched → 事件來源 open_egg → egg_opened + item_granted
## → Main 讓獎品卡從蛋的位置噴出來。
## 演出手感 Juice.EGG（2026-10-17 David：要把金蛋做得更 juicy），Main 用 setup_juice 給：
##   off（plain）：改版前——生出來直接出現、每 1.6 秒閃一下、點了逐格破殼。
##   D（juicy）：生出來「啵」地彈出來（pop_in）→ 等人點：背後金光一明一暗、每隔幾秒自己搖一搖、一道反光掃過、冒兩顆星；
##   滑鼠在上面（set_hover）一直抖、變亮 → 點下去：敲三下（一下比一下大、裂痕一次比一次多、裂縫透出金光）→ 縮一下蓄力 →
##   「碰」殼炸開（白閃、衝擊波、蛋殼碎片噴出來、星星；發 burst，Main 讓雞被彈起來）→ 剩下半個殼停一下 → hatched。
## 位置 = 蛋底中心（旋轉、壓扁都以這點為準）；特效座標是 World（EggSlot 在 World 的原點）。
## 合成蛋（2026-10-19 David：合成改成生一顆蛋，跟平常生蛋一樣生在窩裡、她坐在上面，蛋的光照合成結果的稀有度上色）：
## 同一張金蛋圖，tint = 成品的稀有度色——背後那團光、彈出來的衝擊波、破殼時裂縫透出來的光、炸開的光都用它
## （金蛋 tint 就是金色，跟以前一模一樣）。合成蛋的光比較強（preset 的 glow_core：貼著蛋的那圈不減，再往外才淡掉），
## 再加一圈貼著輪廓的色光（aura：蛋的剪影放大幾層畫在後面，跟著一明一暗；敲殼時一下比一下大，殼炸開那下收掉）——
## 2026-10-19：原本只有背後那團淡淡的光，白底的桌面上藍色幾乎看不出來，神話的金色又跟一般金蛋一樣。

signal hatched
signal burst                     # D：殼炸開那一下
signal jolted(strength: float)   # D：蛋晃了一下（等人點時每 5 秒、破殼敲那三下）：Main 讓坐在上面的雞有反應
signal tilted(rot: float)        # D：蛋歪了幾度（弧度，繞蛋底；滑鼠在上面一直抖、每 5 秒晃、敲三下，每格都發）：坐在蛋尖上的雞跟著晃（Hen.ride_egg）
signal hovered(on: bool)         # D：滑鼠移到蛋上／移開：雞嚇一跳、低頭盯著蛋／抬頭（Hen.egg_hover）

const HATCH_FRAMES := 6
const HATCH_FRAME_SEC := 0.14
const HOLD_SEC := 0.5   # 最後一格（空殼＋星星）停一下再消失
const BODY_CENTER := Vector2(0.0, -31.5)   # 蛋身中心（64 格制、蛋底為原點；圖裡的蛋 y 6–59）
const BODY_HALF := Vector2(22.0, 27.0)     # 蛋身半寬、半高（64 格制）
const GOLD := Color(1.0, 0.84, 0.35)
const AURA_SHADER := "shader_type canvas_item;
uniform vec4 aura_color : source_color = vec4(1.0);
void fragment() {
	COLOR = vec4(aura_color.rgb, aura_color.a * texture(TEXTURE, UV).a);
}
"

static var _aura_sh: Shader

var hatching := false
var tint := GOLD               # 光的顏色（合成蛋 = 成品的稀有度色；setup_juice 之前設）
var p := {"style": "plain"}   # Juice.preset(cfg, "egg")
var fx: JuiceFx
var _t := 0.0
var _hover := false
var _rocking := false
var _rock_tw: Tween           # 自己晃的那一下：剛好晃到一半被點，破殼要先收掉它（不然兩條補間搶 rotation）
var _rest_scale := Vector2.ONE   # 原尺寸（setup_juice 時記下：彈出來、晃、敲都從這裡算，不會接著上一下壓扁的尺寸）
var _next_rock := 2.0         # 下次自己晃還有幾秒（setup_juice 設成 nudge_first：生出來後第一次快一點）
var _glow: _EggGlow
var _mask: Sprite2D           # 跟蛋同一張圖、自己不畫，只拿輪廓裁反光（不能在蛋本身開 clip_children：後面那團金光也會被裁掉）
var _band: Node2D             # 反光（掛在 _mask 底下）
var _aura: Array = []         # 合成蛋貼著輪廓的色光，一層一個 {node, sprite, mat, s, a}（preset 的 aura；金蛋沒有）


func _ready() -> void:
	hframes = 2
	centered = false
	offset = Vector2(-32, -64) * Hen.K  # position = 蛋底中心


func juicy() -> bool:
	return String(p.get("style", "plain")) == "juicy"


## 現在點得開嗎：還沒在破殼。
func can_open() -> bool:
	return not hatching


## Main 生蛋時給：這顆蛋用哪組演出手感、特效層。
func setup_juice(preset: Dictionary, juice_fx: JuiceFx) -> void:
	p = preset
	fx = juice_fx
	_rest_scale = scale
	if not juicy():
		return
	_next_rock = float(p.nudge_first)
	_glow = _EggGlow.new()
	_glow.z_index = -1   # 蛋（和窩）後面
	_glow.center = BODY_CENTER * Hen.K
	_glow.radius = BODY_HALF * Hen.K * float(p.glow_scale)
	_glow.core = float(p.get("glow_core", 0.0))
	if tint != GOLD:
		_glow.c_in = tint.lightened(0.25)
		_glow.c_out = tint
	add_child(_glow)
	for layer in p.get("aura", []):   # 外圈先畫，裡圈疊在上面
		_add_aura(float(layer[0]), float(layer[1]))
	_mask = Sprite2D.new()
	_mask.texture = texture
	_mask.hframes = 2
	_mask.centered = false
	_mask.offset = offset
	_mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	add_child(_mask)
	_band = Node2D.new()
	_band.visible = false
	_mask.add_child(_band)
	var w := 7.0 * Hen.K
	var h := 80.0 * Hen.K
	for side in [-1.0, 1.0]:   # 兩半：中間亮、兩邊 α 0
		var q := Polygon2D.new()
		q.polygon = PackedVector2Array([Vector2(0.0, -h), Vector2(w * side, -h), Vector2(w * side, h), Vector2(0.0, h)])
		q.vertex_colors = PackedColorArray([Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.6)])
		_band.add_child(q)
	_band.rotation = deg_to_rad(22.0)


## 合成蛋貼著輪廓的一層色光：蛋的剪影（tint 色、alpha a）以蛋身中心放大 s 倍、畫在蛋後面。
func _add_aura(s: float, a: float) -> void:
	if _aura_sh == null:
		_aura_sh = Shader.new()
		_aura_sh.code = AURA_SHADER
	var pivot := Node2D.new()
	pivot.z_index = -1   # 跟背後那團光一樣在蛋（和窩）後面，疊在那團光上面
	pivot.position = BODY_CENTER * Hen.K
	var sil := Sprite2D.new()
	sil.texture = texture
	sil.hframes = 2
	sil.centered = false
	sil.offset = offset - BODY_CENTER * Hen.K   # pivot 在蛋身中心：放大時以蛋身中心為準
	var m := ShaderMaterial.new()
	m.shader = _aura_sh
	sil.material = m
	pivot.add_child(sil)
	add_child(pivot)
	_aura.append({"node": pivot, "sprite": sil, "mat": m, "s": s, "a": a})
	_paint_aura(1.0)


## 色光這一格：k 0–1 跟背後那團光一起一明一暗（放大的那圈也跟著呼吸），boost 敲殼時一下比一下大、比一下亮。
func _paint_aura(k: float, boost := 1.0) -> void:
	for l in _aura:
		var s := 1.0 + (float(l.s) - 1.0) * lerpf(0.85, 1.15, k) * boost
		(l.node as Node2D).scale = Vector2(s, s)
		(l.mat as ShaderMaterial).set_shader_parameter("aura_color", Color(tint, minf(float(l.a) * lerpf(0.7, 1.0, k) * boost, 1.0)))


## 命中區（World 座標，已含蛋自己的 scale；Main 把滑鼠點轉成 World 座標再比）；get_rect 已依 hframes / offset 算好單格。
func hit_rect() -> Rect2:
	return get_transform() * get_rect()


## 蛋身中心（World）。
func center_world() -> Vector2:
	return position + (BODY_CENTER * Hen.K * scale).rotated(rotation)


func _process(delta: float) -> void:
	if hatching:
		return
	_t += delta
	if not juicy():
		frame = 1 if fmod(_t, 1.6) > 1.2 else 0
		return
	frame = 0
	var a: Array = p.glow_alpha
	var k := 0.5 + 0.5 * sin(TAU * float(p.glow_hz) * _t)
	_glow.alpha = lerpf(float(a[0]), float(a[1]), k) + (float(p.glow_hover) if _hover else 0.0)
	_glow.queue_redraw()
	for l in _aura:   # 換了皮膚／角色包，蛋的圖換掉：剪影跟著換
		if (l.sprite as Sprite2D).texture != texture:
			(l.sprite as Sprite2D).texture = texture
	_paint_aura(k)
	if _rocking:
		return
	_tilt(deg_to_rad(float(p.hover_deg)) * sin(TAU * float(p.hover_hz) * _t) if _hover else 0.0)
	_next_rock -= delta
	if _next_rock <= 0.0:
		_rock()


## 蛋歪 r（弧度）：每次改 rotation 都走這裡，坐在上面的雞才跟得上（同一格）。
func _tilt(r: float) -> void:
	if r == rotation:
		return
	rotation = r
	tilted.emit(r)


## D：滑鼠在蛋上（Main 每格給）：一直抖、變亮——「可以點我」。
func set_hover(on: bool) -> void:
	if on == _hover or hatching or not juicy():
		return
	_hover = on
	var b := float(p.hover_bright) if on else 1.0
	self_modulate = Color(b, b, b)
	hovered.emit(on)


## D：剛生出來，「啵」地彈出來——從小小的拉長往上彈、落下壓扁、彈回；金色衝擊波、一圈星星、頂端「叮」。
func pop_in() -> void:
	if not juicy():
		return
	var base := _rest_scale
	scale = base * 0.3
	var sec := float(p.pop_sec)
	var tw := create_tween()
	tw.tween_property(self, "scale", base * Vector2(0.88, 1.22), sec * 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "scale", base * Vector2(1.14, 0.86), sec * 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "scale", base, sec * 0.43).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_pop_fx(base)


## 彈出來／落地那一下的特效：tint 色的衝擊波、一圈星星、頂端「叮」。
func _pop_fx(base: Vector2) -> void:
	if fx == null:
		return
	var c := position + BODY_CENTER * Hen.K * base
	fx.ring(c, tint, float(p.pop_ring), 6.0, 0.5, 0.05, "egg")
	fx.sparkles(Rect2(c - BODY_HALF * Hen.K * base * 1.3, BODY_HALF * Hen.K * base * 2.6), int(p.pop_sparkles), 16.0, 0.7)
	fx.glint(c + Vector2(-8.0, -14.0) * Hen.K * base, float(p.pop_glint), 0.45, "egg")


## D：每 nudge_every 秒照破殼時敲的樣子晃一下（快速左右晃三下、壓扁一下），一道反光掃過，頂上冒兩顆星，坐在上面的雞被頂一下。
func _rock() -> void:
	_rocking = true
	var base := _rest_scale
	_rock_tw = create_tween()
	_rock_tw.tween_method(_shake.bind(deg_to_rad(float(p.nudge_deg)), base), 0.0, 1.0, float(p.nudge_sec))
	_rock_tw.tween_callback(func() -> void:
		_tilt(0.0)
		scale = base
		_rocking = false
		_next_rock = float(p.nudge_every))
	jolted.emit(0.5)
	_shine()
	if fx:
		var c := center_world()
		fx.sparkles(Rect2(c + Vector2(-BODY_HALF.x, -BODY_HALF.y * 1.4) * Hen.K * scale, Vector2(BODY_HALF.x * 2.0, BODY_HALF.y * 0.8) * Hen.K * scale), 2, 14.0, 0.6)


func _shine() -> void:
	if _band == null:
		return
	_band.visible = true
	var from := Vector2(-40.0, -32.0) * Hen.K
	var to := Vector2(40.0, -32.0) * Hen.K
	_band.position = from
	var tw := create_tween()
	tw.tween_property(_band, "position", to, float(p.shine_sec)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func() -> void: _band.visible = false)


func hatch(sheet: Texture2D) -> void:
	if hatching:
		return
	hatching = true
	if sheet == null:
		burst.emit()
		hatched.emit()
		return
	if juicy():
		_hatch_juicy(sheet)
		return
	Sfx.play("egg_burst")
	texture = sheet
	hframes = HATCH_FRAMES
	frame = 0
	var t := create_tween()
	for i in range(1, HATCH_FRAMES):
		t.tween_interval(HATCH_FRAME_SEC)
		t.tween_callback(set_frame.bind(i))
	t.tween_interval(HOLD_SEC)
	t.tween_callback(hatched.emit)


## D 破殼：敲三下（每下換一格裂得更開的圖、晃得更大、裂縫透出更多金光）→ 縮一下 →「碰」→ 半個殼停一下。
func _hatch_juicy(sheet: Texture2D) -> void:
	var base := _rest_scale
	if _rocking:   # 自己晃到一半被點：收掉（晃的時候壓扁過，尺寸用記下來的）
		_rock_tw.kill()
		_rocking = false
	scale = base
	if _hover:
		_hover = false
		hovered.emit(false)
	self_modulate = Color.WHITE
	_tilt(0.0)
	if _glow:
		_glow.visible = false
	if _mask:
		_mask.visible = false
	texture = sheet
	hframes = HATCH_FRAMES
	frame = 0
	var degs: Array = p.knock_deg
	var gaps: Array = p.knock_gap
	var knock := float(p.knock_sec)
	var t := create_tween()
	for k in degs.size():
		t.tween_callback(_knock.bind(k))
		t.tween_method(_shake.bind(deg_to_rad(float(degs[k])), base), 0.0, 1.0, knock)
		t.tween_interval(float(gaps[k]))
	t.tween_callback(_tilt.bind(0.0))
	t.tween_property(self, "scale", base * Vector2(p.squeeze), float(p.squeeze_sec)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(_burst.bind(base))
	t.tween_property(self, "scale", base, 0.3).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	t.parallel().tween_callback(set_frame.bind(4)).set_delay(0.06)
	t.parallel().tween_callback(set_frame.bind(5)).set_delay(0.16)
	t.tween_interval(float(p.hold_sec))
	t.tween_callback(hatched.emit)


## 敲第 k 下：裂得更開（破殼圖第 k 格）、裂縫透出金光（光芒在蛋後面，從輪廓旁邊露出來）、掉一點金粉；
## 合成蛋貼著輪廓的色光一下比一下大（破殼圖前三格跟整顆蛋同一個輪廓，剪影不用換）。
func _knock(k: int) -> void:
	frame = mini(k, 2)
	jolted.emit(0.6 + 0.2 * k)
	Sfx.play("egg_knock", 1.0 + 0.09 * k, 1.5 * k)   # 一下比一下高、大聲
	_paint_aura(1.0, 1.0 + 0.25 * (k + 1))
	if fx == null:
		return
	var c := center_world()
	var rays: Array = p.leak_rays
	var lens: Array = p.leak_len
	var gaps: Array = p.knock_gap
	fx.rays(c, [tint, _light(Color(1.0, 0.97, 0.8), 0.7)], int(rays[k]), float(lens[k]), 0.06, float(p.knock_sec) + float(gaps[k]), 0.12, 40.0, "egg")
	var crack := position + Vector2(0.0, -38.0) * Hen.K * scale   # 裂縫大概在蛋的上三分之一
	fx.bloom(crack, tint, 38.0 + 18.0 * k, float(p.knock_sec) + 0.1, "egg")   # 每敲一下，裂縫亮一下
	fx.sparkles(Rect2(c + Vector2(-BODY_HALF.x, -BODY_HALF.y) * Hen.K * scale, Vector2(BODY_HALF.x * 2.0, BODY_HALF.y) * Hen.K * scale), 2 + k, 12.0, 0.45)


## 敲那一下的晃（u 0–1）：左右晃三下、越晃越小，順便壓扁一下。
func _shake(u: float, amp: float, base: Vector2) -> void:
	_tilt(amp * sin(TAU * 3.0 * u) * (1.0 - u))
	var s := 0.05 * sin(PI * u)
	scale = base * Vector2(1.0 + s, 1.0 - s)


## 「碰」：殼頂飛走（破殼圖第 3 格）、白閃、金光一閃、衝擊波、蛋殼碎片往上往外噴、星星炸開；發 burst（Main 讓雞被彈起來）。
func _burst(base: Vector2) -> void:
	frame = 3
	for l in _aura:   # 殼頂飛走：輪廓不一樣了，色光收掉（同一下 tint 色的光炸開）
		(l.node as Node2D).visible = false
	var f := float(p.flash)
	self_modulate = Color(f, f, f)
	create_tween().tween_property(self, "self_modulate", Color.WHITE, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	Sfx.play("egg_burst")
	burst.emit()
	if fx == null:
		return
	var c := position + BODY_CENTER * Hen.K * base
	var top := position + Vector2(0.0, -40.0) * Hen.K * base
	fx.bloom(c, tint, 120.0, 0.4, "egg")
	fx.ring(c, _light(Color(1.0, 0.93, 0.6), 0.5), float(p.burst_ring), 7.0, 0.5, 0.0, "egg")
	fx.shards(top, int(p.shards), 1.1, 1.0, "egg")
	fx.burst(c, int(p.burst_stars), 120.0, 0.55, 16.0, "egg")


## 淺一點的光：金蛋照舊用原本那個顏色，合成蛋用 tint 調淺 amount。
func _light(gold_version: Color, amount: float) -> Color:
	return gold_version if tint == GOLD else tint.lightened(amount)


## 蛋後面那團光（金蛋金色、合成蛋 c_in / c_out 換成稀有度色）：橢圓，中心 alpha、邊緣 0（三角扇）；
## core > 0（合成蛋）：半徑的 core 倍以內都是 alpha（那圈用 c_out），再往外才淡到 0。
class _EggGlow extends Node2D:
	var center := Vector2.ZERO
	var radius := Vector2(80.0, 100.0)
	var alpha := 0.3
	var core := 0.0
	var c_in := Color(1.0, 0.86, 0.4)
	var c_out := Color(1.0, 0.8, 0.3)

	func _draw() -> void:
		var n := 36
		var pts := PackedVector2Array([center])
		var cols := PackedColorArray([Color(c_in, alpha)])
		var rings: Array[float] = [1.0]
		if core > 0.0:
			rings = [core, 1.0]
		for r in rings:
			for i in n + 1:
				var a := TAU * i / n
				pts.append(center + Vector2(cos(a) * radius.x, sin(a) * radius.y) * r)
				cols.append(Color(c_out, alpha if r < 1.0 else 0.0))
		var idx := PackedInt32Array()
		for i in n:
			idx.append_array([0, 1 + i, 2 + i])
		if rings.size() == 2:   # 那圈到邊緣：一段一段四邊形
			for i in n:
				var a0 := 1 + i
				var b0 := 2 + n + i
				idx.append_array([a0, a0 + 1, b0, a0 + 1, b0 + 1, b0])
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), idx, pts, cols)
