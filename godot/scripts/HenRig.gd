class_name HenRig
extends Node2D
## 切件骨架（DESIGN §12）：身體一張 / 級 + 頭一張 / 級，頭掛在頸關節上；配件掛在頭頂 / 臉 / 背的插槽，
## dir 也可以是粉絲角色包（assets/sprites/characters/<id>/，tools/fan_pack.py 做的，檔名、座標、anchors 都跟雞的 rig/ 一樣）。
## 只要畫一次就能跟著任何肥度的頭。素材由 tools/cut_head.py 從 hen_sit_4.png 切出：
##   rig/body_N.png、rig/head_N.png（跟原格同尺寸同座標，疊回去 = 原圖）、rig/anchors.json（64 格制：neck / beak / hat / eye / chest / back）。
## 掛在 Hen 底下、原點 = 腳底中心；Hen 用 flip_h 面向左，這裡用 scale.x = -1 做同樣的鏡射。
## 動作全是補間：peck = 頸關節轉下去再回來、reach = 硬幣快到時張嘴、縮頭、伸出去啄（姿勢跟著硬幣進度走）、swallow = 咬到閉嘴再收回來、
## sleep = 換閉眼的頭（Lv3 那顆本來就閉眼）、lay = 身體壓扁再彈起（pop 那刻回呼生蛋）。
## Hen 的 self_modulate（皮膚染色、金光、消風閃白）不會傳給子節點，_process 每幀跟上。

const PetShape := preload("res://scripts/PetShape.gd")
const SLEEP_HEAD_LEVEL := 3   # 閉眼的頭
const MOUTH_DEPTH := 5.0      # 硬幣終點在喙尖往內幾格：夠深，露在嘴洞外的部分才會被臉擋住
const TIP_DEPTH := 1.0        # 合成的材料飛進來的點在喙尖往內幾格（材料畫在最上層，飛到嘴裡那點會像飛過喙、落在嘴角）
const COIN_IN_MOUTH := 0.55   # 硬幣進嘴時縮到幾成（像真的吞進去）
## 吞硬幣時身體跟肥肉的抖動（2026-09-21 Daniel：只有頭在動不夠 juicy）。手感都在這幾個數字：
const JIGGLE_FAT := [0.6, 0.8, 1.0, 1.3]      # 每級抖動幅度倍率：越胖越晃
const JIGGLE_SQUASH := Vector2(0.07, -0.08)   # 吞下去那一下身體變寬、變矮幾成（× 倍率）
## 主動啄硬幣（2026-09-21 David：雞要自己伸頭去吃，不是等硬幣進嘴才點頭）。頭的姿勢直接跟著領頭那枚硬幣的飛行進度走：
const STRIKE_U := 0.5                         # 張嘴之後的進度 0–1：前半蓄力（頭往後上縮）、後半出擊（往前下啄），u = 1 剛好咬到
const WINDUP_DEG := -5.0                      # 蓄力：抬喙幾度（負 = 喙往上）。別太大：肉垂離開胸口會裂出一條縫
const WINDUP_POS := Vector2(-1.0, -0.8)       # 蓄力：頭往後、往上幾格（原圖面向右：x 正 = 嘴前方）
const STRIKE_DEG := 16.0                      # 出擊到底：喙往下幾度
const STRIKE_POS := Vector2(3.0, 1.5)         # 出擊到底：頭往前、往下幾格
const STRIKE_FAT := [1.0, 1.0, 0.85, 0.55]     # 每級出擊幅度倍率：越胖脖子越短，伸太遠後腦會跟身體分家
const BITE_HOLD := 0.05                       # 咬到之後閉著嘴停多久才收回來
const JIGGLE_DELAY := 0.02                    # 閉嘴後隔多久身體才壓下去（硬幣「掉進肚子」的時間差）
const JIGGLE_SQUASH_SEC := 0.07
const JIGGLE_SEC := 0.5                       # 肥肉晃多久（越胖晃越久）
const JIGGLE_DECAY := 7.0                     # 衰減：越大停得越快
const JIGGLE_HZ := 3.6                        # 每秒晃幾下（每胖一級慢 0.25：肉多晃得慢）
const STRETCH := Vector2(0.98, 1.03)          # 硬幣快到時身體往上伸一點（預備動作）
const GULP_POP := 0.07                        # 閉嘴那刻頭脹大幾成再縮回（咕嚕）
## 演出（juice pass 1）：每級腳底到尾巴尖幾格 px（量自 rig/body_N.png 最左的不透明欄）。Lv3/4 尾巴本來就貼著視窗右緣，
## 演出的肥肉晃、變寬都以尾巴為準（尾巴不動、往嘴那側長），不然一晃尾巴就出框被裁掉。吃幣的晃照舊以腳底為準（David 看過的手感）。
const TAIL_CELL := [99.0, 117.0, 123.0, 126.0]
## 大演出的著色器（juice pass 1b）：white = 變成純白剪影（進化、配件「變出來」那一下；美術的外框有純黑、零通道的點，
## self_modulate 調亮不會變白，只能用著色器）、shimmer = 斜斜掃過的閃光帶（目前沒用：2026-10-17 試穿鬼影拿掉了）、
## dissolve = 化成星屑消失（變身時脫掉的配件）。
## feather = 羽毛換色（2026-11-23 David：兩隻雞同時在時 Claude 那隻橘、Codex 那隻藍紫，像兩家的 logo）：只換「亮、不太飽和」的像素
## （白羽毛跟它的灰陰影：亮度 0.8–1.0、飽和度 ≤ 0.2），雞冠、喙、尾羽（飽和度 0.7–0.8）、外框（亮度 ≤ 0.1）、冷色（Lv4 淡藍汗滴，2026-12-04）不動；
## 換成 feather_color × (亮度 / 0.9)：奶油白 = 剛好 logo 色，陰影跟著暗。配件掛在自己的插槽、不吃 rig 的著色器，不會被染到。
## 只在有效果時才掛上去（material = null 時畫法跟以前一模一樣）。
const FX_SHADER := """
shader_type canvas_item;
uniform float white = 0.0;
uniform float feather = 0.0;
uniform vec4 feather_color : source_color = vec4(1.0);
uniform float shimmer = 0.0;
uniform float dissolve = 0.0;
uniform vec4 edge_color : source_color = vec4(1.0, 0.86, 0.42, 1.0);
varying vec4 v_mod;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() { v_mod = COLOR; }
void fragment() {
	vec4 c = COLOR;
	if (feather > 0.0) {
		vec4 t = texture(TEXTURE, UV);
		float lum = dot(t.rgb, vec3(0.299, 0.587, 0.114));
		float mx = max(t.r, max(t.g, t.b));
		float sat = mx > 0.001 ? (mx - min(t.r, min(t.g, t.b))) / mx : 0.0;
		float w = smoothstep(0.45, 0.65, lum) * (1.0 - smoothstep(0.3, 0.45, sat)) * feather;
		w *= 1.0 - smoothstep(4.0 / 255.0, 10.0 / 255.0, max(t.g, t.b) - t.r);   // 冷色不換：Lv4 的淡藍汗滴（羽毛、陰影都是暖的，max(g,b) − r ≤ 3/255）
		t.rgb = mix(t.rgb, clamp(feather_color.rgb * (lum / 0.9), 0.0, 1.0), w);
		vec3 m = mix(v_mod.rgb, vec3(dot(v_mod.rgb, vec3(0.299, 0.587, 0.114))), w);   // 換過色的羽毛只吃亮度：Lv4 的金光不會把藍紫壓成灰
		c = vec4(t.rgb * m, t.a * v_mod.a);
	}
	if (dissolve > 0.0) {
		float n = hash(floor(UV / TEXTURE_PIXEL_SIZE / 4.0));
		if (n < dissolve) { discard; }
		c.rgb = mix(c.rgb, edge_color.rgb, step(n, dissolve + 0.08));
	}
	float band = 1.0 - smoothstep(0.0, 0.12, abs(fract((UV.x + UV.y) * 0.6 - TIME * 0.5) - 0.5));
	c.rgb = mix(c.rgb, vec3(1.0), clamp(white + shimmer * 0.55 * band, 0.0, 1.0));
	COLOR = c;
}
"""
## 身體＋頭實際有畫的範圍（雞本地座標、未乘 Hen.scale）：讀不到圖時用這組（量自雞的 rig/body_N、head_N）。
const BOX_FALLBACK := [Rect2(-99, -236, 198, 235), Rect2(-117, -244, 234, 243), Rect2(-123, -232, 246, 231), Rect2(-125, -224, 251, 222)]
const SLOTS := ["hat", "face", "neck", "back"]
static var _shader: Shader

var level := 1
var busy := false             # 有動作補間在跑

var _hen: AnimatedSprite2D
var _cell := 256.0
var _k := 4.0
var _anchors := {}            # "1".."4" → {neck, beak, hat, eye}
var _bodies := {}             # level → Texture2D
var _heads := {}
var _heads_open := {}         # 張嘴版（cut_head.py 生成；缺檔就不張嘴）
var _heads_sleep := {}        # 閉眼版（每級自己的頭換閉眼；缺檔退回 Lv3 的頭——2026-09-22 David：Lv1 身體配 Lv3 頭，後緣沒描邊露白）
var _heads_over := {}         # 蓋在帽子前面的頭前景層（例：pony Lv1–3、bunny Lv1–4 靠前那隻耳朵）
var _heads_over_cheek := {}   # 延伸到臉頰的前景層（只給 hat_fit/acc_fit 有 "head_over": "cheek" 的帽子用）
var _faces_over := {}         # 蓋在眼鏡前面的頭前景層（例：axolotl 左側第二支鰓、corgi 鼻子）
var _hat_head_over := ""
var _mouths := {}             # 嘴裡的深色（畫在硬幣後面）
var _coin_path := {}          # rig/coin_path.json（tools/beak_paint.py split 寫）："3" → {entry: [x, y]}：David 畫的洋紅通道最前端，硬幣沿它飛進嘴
var _beak_open := false
var _body: Sprite2D
var _neck: Node2D
var _head: Sprite2D
var _blush: Node2D            # pink cheeks while the player rubs her head (set_blush)
var _blush_tw: Tween
var _head_over: Sprite2D
var _face_over: Sprite2D
var _mouth: Sprite2D
var _hat: Node2D
var _face: Node2D
var _face_clip: Sprite2D      # 頭的輪廓當遮罩
var _face_behind: Node2D      # 臉飾被頭裁掉的那段掛這裡
var _neck_acc: Node2D         # 領結插槽（胸口）
var _accessories := {}        # slot → {tex, placement}；換肥度時依 placement.by_level 重建
var _acc_parts := {}          # slot → {"base": [pivot...], "flash": [pivot...], "sec": float}；flash 空就不會閃
var _flash_timers := {}       # slot → SceneTreeTimer（閃到一半再閃就重算）
var _flash_end := {}          # slot → 這次閃到幾點（msec）：短閃不切掉還沒閃完的長光束
var _back: Node2D
var _carrier: Node2D          # 頸關節的上一層：身體壓扁／拉長時把頭帶到脖子的新位置（_neck 不是 _body 的子節點）
var _tw: Tween
var _jig: Tween               # 身體抖動自己一條補間：下一枚硬幣的 swallow 會 _kill() 頭的補間，肥肉要繼續晃
var _sleeping := false
var _pop: Tween               # 尖峰連吃的咕嚕（頭脹→縮回），獨立於 _tw
var _reach_u := 0.0           # 目前帶著頭走的那枚硬幣的進度（後面的硬幣進度比較小，不搶）
var _tail_jig := false        # 這次的肥肉晃以尾巴為準（演出用，見 TAIL_CELL）
var _slot_rest := {}          # slot → 插槽節點的靜止位置（set_level 依 anchors 算）
var _slot_fx := {}            # slot → {pos, scale, rot, alpha}：戴上時的掉落／壓扁，套在插槽節點上（換級重建配件也不會斷）
var _slot_tw := {}            # slot → Tween
var _white := 0.0             # 整隻變白（進化）：雞跟所有配件
var _mat_rig: ShaderMaterial
var _feather := Color(0, 0, 0, 0)   # 羽毛換色（a = 0：不換）
var _slot_mats := {}          # slot → ShaderMaterial（有效果才掛到插槽節點上）
var _slot_await := {}         # slot → true：按了「穿上」、等變身把它變出來：先藏著（2026-10-17：變身那刻才是揭曉）
var _slot_white := {}         # slot → 0–1：配件自己變白（變出來那一下）
var _leaving := {}            # slot → {nodes, mat}：變身時要化成星屑的舊配件（換裝前複製一份）
var _boxes := {}              # lv → Rect2（見 BOX_FALLBACK）
var _size := 1.0              # 這一級整隻（身體、頭、配件）繞腳底中心放大幾倍：anchors.json 每級可選 "scale"，缺 = 1（雞）。
                              # 2026-12-06 白兔：耳朵已頂到格子上緣，身體只能在執行期放大（圖不重切、耳朵不裁）


## 讀素材；缺任何一張就回 false（Hen 退回 sprite sheet）。
func setup(hen: AnimatedSprite2D, dir: String, cell: int) -> bool:
	_hen = hen
	_cell = float(cell)
	_k = _cell / 64.0
	if CustomPets.is_custom(dir):   # player's own pack (custom_pets/<id>/): CustomPets.scan already read and checked it, textures are runtime ImageTextures
		var custom := CustomPets.rig_data(dir)
		if custom.is_empty():
			return false
		_anchors = custom.anchors
		_bodies = custom.bodies
		_heads = custom.heads
		_heads_open = custom.heads_open
		_mouths = custom.mouths
		_heads_sleep = custom.heads_sleep
		_heads_over = custom.get("heads_over", {})   # open-source edition: a custom pack's front layers (CustomPets._read_rig)
		_heads_over_cheek = custom.get("heads_over_cheek", {})
		_faces_over = custom.get("faces_over", {})
		_build_nodes()
		return true
	var json_path := dir + "rig/anchors.json"
	if not FileAccess.file_exists(json_path):
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("levels"):
		push_warning("rig/anchors.json 格式不對")
		return false
	_anchors = parsed["levels"]
	var cp_path := dir + "rig/coin_path.json"
	if FileAccess.file_exists(cp_path):
		var cp: Variant = JSON.parse_string(FileAccess.get_file_as_string(cp_path))
		if typeof(cp) == TYPE_DICTIONARY:
			_coin_path = cp
	for lv in range(1, 5):
		var b := dir + "rig/body_%d.png" % lv
		var h := dir + "rig/head_%d.png" % lv
		if not ResourceLoader.exists(b) or not ResourceLoader.exists(h) or not _anchors.has(str(lv)):
			return false
		for key in ["neck", "beak", "hat", "eye"]:   # 粉絲角色包的 anchors.json 缺欄位：這裡擋下，別等 set_level 才炸
			if not (_anchors[str(lv)] as Dictionary).has(key):
				push_warning("%srig/anchors.json 第 %d 級缺 %s" % [dir, lv, key])
				return false
		_bodies[lv] = load(b)
		_heads[lv] = load(h)
		var ho := dir + "rig/head_open_%d.png" % lv
		var mo := dir + "rig/mouth_%d.png" % lv
		if ResourceLoader.exists(ho) and ResourceLoader.exists(mo):
			_heads_open[lv] = load(ho)
			_mouths[lv] = load(mo)
		var hs := dir + "rig/head_sleep_%d.png" % lv
		if ResourceLoader.exists(hs):
			_heads_sleep[lv] = load(hs)
		var hv := dir + "rig/head_over_%d.png" % lv
		if ResourceLoader.exists(hv):
			_heads_over[lv] = load(hv)
		var hvc := dir + "rig/head_over_cheek_%d.png" % lv
		if ResourceLoader.exists(hvc):
			_heads_over_cheek[lv] = load(hvc)
		var fv := dir + "rig/face_over_%d.png" % lv
		if ResourceLoader.exists(fv):
			_faces_over[lv] = load(fv)
	_build_nodes()
	return true


## The sprite tree (body, neck joint, head, accessory slots); setup() calls it once the textures and anchors are in.
func _build_nodes() -> void:
	scale = Vector2(-1.0, 1.0)   # 鏡射，跟 Hen.flip_h 同向
	_body = Sprite2D.new()
	_body.centered = false
	_body.offset = Vector2(-_cell / 2.0, -_cell)
	add_child(_body)
	_back = Node2D.new()
	_body.add_child(_back)
	_neck_acc = Node2D.new()   # 領結：跟著身體（不跟頭轉），但要畫在頭前面——頭那張圖的橢圓裡含一片脖子的白毛，
	_neck_acc.z_index = 2      # 畫在頭後面的話領結上半會被那片白毛蓋掉（2026-09-20 David 看到的 defect）。錨點放在肉垂下面，不跟肉垂搶
	_body.add_child(_neck_acc)
	_carrier = Node2D.new()
	add_child(_carrier)
	_neck = Node2D.new()
	_carrier.add_child(_neck)
	_mouth = Sprite2D.new()   # z 0：跟身體同層，在 Hen 的硬幣層後面
	_mouth.centered = false
	_mouth.visible = false
	_neck.add_child(_mouth)
	_head = Sprite2D.new()
	_head.centered = false
	_head.z_index = 1         # 硬幣層（z 0）前面：硬幣飛進嘴時被喙擋住，只從嘴的洞看到
	_neck.add_child(_head)
	_blush = Node2D.new()
	_blush.z_index = 1        # added after the head on the same layer: over the face, under glasses and hats
	_blush.modulate.a = 0.0
	_neck.add_child(_blush)
	_hat = Node2D.new()
	_hat.z_index = 3          # 帽、臉在硬幣（z 2）前面；頸飾前層 z 2 在頭（z 1）前面、硬幣後面（2026-10-11 David：Lv4 硬幣從皮夾克前襟底下飛過）
	_neck.add_child(_hat)
	_head_over = Sprite2D.new()
	_head_over.centered = false
	_head_over.z_index = 3    # 在 _hat 後加入同層：蓋在帽子前面、臉飾後面（例：pony Lv1–3 靠前的耳朵）
	_head_over.visible = false
	_neck.add_child(_head_over)
	_face_clip = Sprite2D.new()   # 跟頭同一張圖、自己不畫，只拿輪廓裁子節點：臉飾「繞到頭後面」的那段（鏡腳）只在頭的範圍內看得到
	_face_clip.centered = false
	_face_clip.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	_face_clip.z_index = 3
	_neck.add_child(_face_clip)
	_face_behind = Node2D.new()
	_face_clip.add_child(_face_behind)
	_face = Node2D.new()
	_face.z_index = 3
	_neck.add_child(_face)
	_face_over = Sprite2D.new()
	_face_over.centered = false
	_face_over.z_index = 3    # 在 _face 後加入同層：蓋在眼鏡前面（例：axolotl 第二支鰓、corgi 鼻子）
	_face_over.visible = false
	_neck.add_child(_face_over)
	for n: CanvasItem in [_body, _carrier, _neck, _mouth, _head, _head_over, _face_over]:
		n.use_parent_material = true   # 整隻變白／換羽毛色時 rig 掛上著色器，這些一起套；_face_clip 只當 CLIP_CHILDREN_ONLY 遮罩，不可繼承父材質（GL Compatibility 下自訂 shader 會把遮罩本身畫在 z=3 上、把帽子蓋掉）
	_measure_boxes()
	set_level(level)


func _process(_delta: float) -> void:
	if _hen and modulate != _hen.self_modulate:   # 沒變就不寫（寫 modulate 每次都讓整個 rig 重畫，2026-12-17 perf-lag-fix）
		modulate = _hen.self_modulate


## 換肥度：身體、頭、頸關節位置都換成該級的。
func set_level(lv: int) -> void:
	level = clampi(lv, 1, 4)
	var a: Dictionary = _anchors[str(level)]
	_size = _size_of(level)
	scale = Vector2(-_size, _size)   # 鏡射（跟 Hen.flip_h 同向）× 這一級的放大
	_body.texture = _bodies[level]
	_apply_head()
	var neck := _tex(a["neck"])
	_neck.position = neck
	_head.offset = Vector2(-_cell / 2.0, -_cell) - neck   # 頭畫在原格位置，只是繞頸關節轉
	_head_over.offset = _head.offset
	_face_over.offset = _head.offset
	_place_blush(neck)
	_mouth.offset = _head.offset
	_hat.position = _tex(a["hat"]) - neck
	_face.position = _tex(a["eye"]) - neck
	_face_clip.offset = _head.offset
	_face_behind.position = _face.position
	_back.position = _tex(a.get("back", [24, 36]))   # _body 的子節點：_body 在原點、offset 只影響貼圖，子節點座標就是腳底中心制
	_neck_acc.position = _tex(a.get("chest", [50, 38]))
	_slot_rest = {"hat": _hat.position, "face": _face.position, "neck": _neck_acc.position, "back": _back.position}
	for slot in _accessories:
		var pl: Dictionary = _accessories[slot].get("placement", {})
		if not pl.get("by_level", {}).is_empty() or pl.has("front_facing"):
			_build_accessory(slot)   # 這一級可能換另一張圖／另一組位置
	for slot in _slot_fx:
		_place_slot(slot)   # 掉到一半換級：插槽回到新一級的位置再接著掉


## 嘴裡（雞的本地格內座標，原圖面向右、腳底中心為原點）：硬幣的終點——喙尖往內 MOUTH_DEPTH 格、往下 1 格，張嘴時在上下喙之間。
## 跟著頭走：頭正在點的時候硬幣也要飛到「現在」的嘴，不然快吃時一枚枚撞在點下去的頭上。
func beak_point() -> Vector2:
	var a: Dictionary = _anchors[str(level)]
	return _head_point([a["beak"][0] - MOUTH_DEPTH, a["beak"][1] + 1.0])


## 喙尖（跟 beak_point 同一套座標、一樣跟著頭轉）：合成的材料飛進來的地方
## （2026-10-18 David：材料要飛進喙尖，原本飛到 beak_point 看起來是從喙上面飛過去、落到喙根）。
func beak_tip_point() -> Vector2:
	var a: Dictionary = _anchors[str(level)]
	return _head_point([a["beak"][0] - TIP_DEPTH, a["beak"][1] + 1.0])


## 這一級有沒有 David 畫的硬幣通道（臉頰上挖空的那條洋紅）。
func has_mouth_entry() -> bool:
	return _coin_path.has(str(level)) and _beak_open_allowed()


## 通道最前端（跟 beak_point 同一套座標、一樣跟著頭轉）：硬幣最後一段從這裡直線飛進嘴。
func mouth_entry_point() -> Vector2:
	return _head_point(_coin_path[str(level)]["entry"])


func _beak_open_allowed() -> bool:
	return _heads_open.has(level)


## 頭上一點（64 格制、原格座標）→ 雞的本地格內座標，跟著頸關節現在的位置／角度走。
func _head_point(p: Array) -> Vector2:
	var a: Dictionary = _anchors[str(level)]
	var neck_rest := _tex(a["neck"])
	var px := _carrier.position + _neck.position + (_tex(p) - neck_rest).rotated(_neck.rotation)
	return px * _size / _k   # rig 自己放大（_size）也算進去：回的是雞本地的格內座標


func set_sleep(on: bool) -> void:
	_sleeping = on
	_reach_u = 0.0
	_kill()
	_blinking = false
	_idle_tw = null
	if on:
		_kill_jig()   # 醒著回 idle（on = false）時不停：最後一枚硬幣的肥肉還在晃
	_neck.scale = Vector2.ONE
	_neck.rotation = 0.0
	_neck.position = _tex(_anchors[str(level)]["neck"])
	_beak_open = false
	_apply_head()


func set_beak_open(on: bool) -> void:
	_beak_open = on
	_apply_head()


func _apply_head_over() -> void:
	if _hat_head_over == "none":
		_head_over.visible = false
	elif _hat_head_over == "cheek" and _heads_over_cheek.has(level):
		_head_over.texture = _heads_over_cheek[level]
		_head_over.visible = true
	elif _heads_over.has(level):
		_head_over.texture = _heads_over[level]
		_head_over.visible = true
	else:
		_head_over.visible = false


func _apply_head() -> void:
	var sleep_head: Texture2D = _heads_sleep.get(level, _heads[SLEEP_HEAD_LEVEL])
	_face_clip.texture = sleep_head if _sleeping else _heads[level]   # 遮罩用閉嘴的頭（嘴的洞跟鏡腳無關）
	_apply_head_over()
	_face_over.visible = _faces_over.has(level)
	if _face_over.visible:
		_face_over.texture = _faces_over[level]
	if _sleeping:
		_head.texture = sleep_head
	elif _beak_open and _heads_open.has(level):
		_head.texture = _heads_open[level]
		_mouth.texture = _mouths[level]
		_mouth.visible = true
		return
	elif _blinking and _heads_sleep.has(level):
		_head.texture = sleep_head   # 眨眼：這一級自己的閉眼頭（輪廓同睜眼的，帽子眼鏡不動）
	else:
		_head.texture = _heads[level]
	_mouth.visible = false


## 啄地：頸關節往下轉再回來（原圖面向右：正角度 = 喙往下）。
func peck(sec: float, done: Callable) -> void:
	_kill()
	busy = true
	_tw = create_tween()
	_tw.tween_property(_neck, "rotation", deg_to_rad(22.0), sec * 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tw.tween_property(_neck, "rotation", 0.0, sec * 0.65).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tw.tween_callback(_finish.bind(done))


## 硬幣快到（u = 張嘴之後的飛行進度 0–1，每幀由 Hen 餵）：張嘴 → 蓄力往後縮 → 加速往前下啄，u = 1 時喙剛好在出擊到底的位置咬到硬幣。
## 硬幣的終點本來就追著「現在」的嘴（beak_point），所以頭伸出去、硬幣飛過來，兩邊一定碰在一起。
## 多枚同時在飛：進度最大的那枚帶頭；正在收回（busy）時不理，快吃時 amp 小、頭幾乎不動。
func reach(u: float, sec: float) -> void:
	if busy or _sleeping or u < _reach_u:
		return
	if _reach_u == 0.0 and (_jig == null or not _jig.is_running()):   # 身體跟著往上伸一點；硬幣沒進嘴（被打斷）也會自己縮回
		_tail_jig = false
		_jig = create_tween()
		_jig.tween_method(_set_body_squash, _body.scale, STRETCH, 0.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_jig.tween_interval(0.3)
		_jig.tween_method(_set_body_squash, STRETCH, Vector2.ONE, 0.15)
	_reach_u = u
	_kill()
	set_beak_open(true)
	var amp := _amp(sec)
	var rest := _tex(_anchors[str(level)]["neck"])
	var rot := 0.0
	var pos := Vector2.ZERO
	if u < STRIKE_U:
		var w := sin(u / STRIKE_U * PI / 2.0)   # 緩出：縮到底停一下
		rot = WINDUP_DEG * w
		pos = WINDUP_POS * w
	else:
		var k := pow((u - STRIKE_U) / (1.0 - STRIKE_U), 2.0)   # 緩入：越啄越快
		rot = lerpf(WINDUP_DEG, STRIKE_DEG, k)
		pos = WINDUP_POS.lerp(STRIKE_POS, k)
	_neck.rotation = deg_to_rad(rot) * amp
	_neck.position = rest + pos * _k * amp


## 咬到：閉嘴（on_close：Hen 把硬幣收掉）、頭脹一下（咕嚕）、身體抖，停一下再收回來。長度壓進 sec（尖峰快轉）。
## more_coming：後面還有硬幣在飛（尖峰）→ 嘴不閉、頭不收回、不佔 busy，只收掉硬幣＋咕嚕一下（頭脹、身體抖），
## 下一枚的 reach 接著帶頭；最後一枚才真的閉嘴收回。不然一串硬幣接連到嘴時每枚都重頭 swallow（閉嘴、頭壓低、busy），
## 尖峰 0.02 秒一枚連咬一口都來不及張回來，雞永遠閉著嘴、頭低著（David 2026-10-09 實測：嘴要一直開著）。
func swallow(sec: float, done: Callable, on_close: Callable = Callable(), more_coming := false) -> void:
	var amp := _amp(sec)
	if more_coming:
		_kill()   # 上一口若還在收回（busy）就停在原地，別讓它 _finish 把嘴閉上
		_reach_u = 0.0
		if on_close.is_valid():
			on_close.call()
		jiggle(amp / STRIKE_FAT[level - 1], level >= 3)   # Lv3、Lv4 的尾巴本來就貼著視窗右緣：肥肉晃以尾巴為準，不然每口都把尾巴擠出視窗
		if _pop:
			_pop.kill()
		_neck.scale = Vector2.ONE * (1.0 + GULP_POP * amp)
		_pop = create_tween()   # 自己一條補間：reach 每幀 _kill() 的是 _tw，別把它殺掉卡在脹大
		_pop.tween_property(_neck, "scale", Vector2.ONE, sec * 0.4)
		set_beak_open(true)
		return
	_kill()
	busy = true
	_reach_u = 0.0
	var rest := _tex(_anchors[str(level)]["neck"])
	set_beak_open(false)
	if on_close.is_valid():
		on_close.call()
	jiggle(amp / STRIKE_FAT[level - 1], level >= 3)   # 身體抖動不吃出擊倍率（JIGGLE_FAT 自己管）；Lv3、Lv4 以尾巴為準（同上）
	if _pop:
		_pop.kill()
	_neck.scale = Vector2.ONE * (1.0 + GULP_POP * amp)
	_tw = create_tween()
	# 沒跟到 reach 的（上一口還在收、頭不在出擊位置）也補到位，再收回
	_tw.tween_property(_neck, "rotation", deg_to_rad(STRIKE_DEG) * amp, BITE_HOLD).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tw.parallel().tween_property(_neck, "position", rest + STRIKE_POS * _k * amp, BITE_HOLD)
	_tw.tween_property(_neck, "rotation", 0.0, sec * 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tw.parallel().tween_property(_neck, "position", rest, sec * 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tw.parallel().tween_property(_neck, "scale", Vector2.ONE, sec * 0.4)
	_tw.tween_callback(_finish.bind(done))


## 快吃（口的間隔短）動作幅度縮小：一串硬幣飛進來時頭幾乎不動。
func _amp(sec: float) -> float:
	return clampf(sec / 0.4, 0.25, 1.0) * STRIKE_FAT[level - 1]


## 吞下去的那一下：身體壓寬壓矮，再像肥肉一樣晃幾下停住（衰減餘弦，x、y 反相 = 體積不變的感覺）。
## amp = swallow 的幅度（快吃時小）；再乘每級的 JIGGLE_FAT。連續吃：每枚重新觸發，從目前的形狀接下去。
## tail_anchor：演出用（變胖、戴配件），以尾巴為準晃（TAIL_CELL）。
func jiggle(amp: float, tail_anchor := false) -> void:
	_tail_jig = tail_anchor
	var f: float = JIGGLE_FAT[level - 1] * amp
	var peak := Vector2.ONE + JIGGLE_SQUASH * f
	var hz := JIGGLE_HZ - 0.25 * level
	if _jig:
		_jig.kill()
	_jig = create_tween()
	_jig.tween_interval(JIGGLE_DELAY)
	_jig.tween_method(_set_body_squash, _body.scale, peak, JIGGLE_SQUASH_SEC).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var sec := JIGGLE_SEC * (0.8 + 0.3 * f)
	_jig.tween_method(_wobble.bind(peak - Vector2.ONE, hz), 0.0, sec, sec)
	_jig.tween_callback(_set_body_squash.bind(Vector2.ONE))


func _wobble(t: float, a: Vector2, hz: float) -> void:
	_set_body_squash(Vector2.ONE + a * exp(-JIGGLE_DECAY * t) * cos(TAU * hz * t))


## 身體縮放（繞腳底中心；_tail_jig 時繞尾巴尖）＋把頭帶到脖子的新位置；帽子、臉飾跟頭，領結、背飾本來就是 _body 的子節點。
## 原圖面向右、尾巴在 x 負的那邊：變寬 s.x 倍時尾巴跑到 -tail·s.x，整個身體往 +x 挪 (s.x − 1)·tail 就貼回原處。
func _set_body_squash(s: Vector2) -> void:
	_body.scale = s
	var rest := _tex(_anchors[str(level)]["neck"])
	var shift := Vector2((s.x - 1.0) * TAIL_CELL[level - 1], 0.0) if _tail_jig else Vector2.ZERO
	_body.position = shift
	_carrier.position = rest * s - rest + shift


func _kill_jig() -> void:
	if _jig:
		_jig.kill()
		_jig = null
	_set_body_squash(Vector2.ONE)


## 坐著生蛋：身體先鼓、憋住、壓扁一下、「pop」彈回（那刻回呼 on_pop，蛋出現），頭跟著點一下；結束 done。
## 2026-10-18 David（Hen Neck Studio 逐格審 Lv2、Lv3，選 C）：原本只縮放 _body、頭留在原地，壓扁那下脖子往下掉 16 px、頭像斷掉；
## 改成跟吃東西的肥肉晃一樣走 _set_body_squash（頭跟著脖子走），而且頭也跟身體一起縮放，脖子上的羽毛陰影才接得起來。
func lay(sec: float, on_pop: Callable, done: Callable) -> void:
	_kill()
	_kill_jig()
	_tail_jig = false   # 以腳底為準
	busy = true
	_tw = create_tween()
	_tw.tween_method(_lay_squash, Vector2.ONE, Vector2(1.06, 1.06), sec * 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tw.parallel().tween_property(_neck, "rotation", deg_to_rad(-10.0), sec * 0.3)
	_tw.tween_interval(sec * 0.2)
	_tw.tween_method(_lay_squash, Vector2(1.06, 1.06), Vector2(1.1, 0.88), sec * 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tw.tween_callback(on_pop)
	_tw.tween_method(_lay_squash, Vector2(1.1, 0.88), Vector2.ONE, sec * 0.38).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_tw.parallel().tween_property(_neck, "rotation", 0.0, sec * 0.38).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tw.tween_callback(_finish.bind(done))


## 生蛋的鼓／壓扁：身體照 _set_body_squash（頭被帶到脖子的新位置），頭（連帽子、臉飾）也一起縮放。_finish 會把兩個都歸 1。
func _lay_squash(s: Vector2) -> void:
	_set_body_squash(s)
	_neck.scale = s


## 配件：slot = "hat" / "face" / "neck" / "back"，tex = null 拆掉。圖以 64 格制、每格 K px 畫（跟 rig 同比例）、畫成雞面向右（跟 sheet 一樣，這裡整個鏡射）；
## 錨點在圖的底邊中心（帽：頭骨頂）／中心（臉：眼睛；領：胸口、肉垂下面；背：背脊）。帽、臉跟著頭轉，領、背跟著身體（領畫在身體前、頭後面）。
## placement（都可省；單位格、原圖面向右的座標）：
##   offset [dx, dy]   從錨點再移多少
##   tilt_deg          繞錨點轉幾度（負 = 往尾巴那邊倒；帽子斜戴）
##   lean_deg          這張圖裡已經烤進去的旋轉（同 tilt_deg 的正負；by_level = acc_lean.py 量的，物品層 = 手填，武士盔 +8：圖本身往喙那邊斜，−8 是把它轉正、不是順著雞頭）；只有 anchors 有 hat_upright 的角色會用它把帽子轉正
##   scale             執行期縮放（只給個別肥度微調用；主要大小在轉檔時決定，畫質才好）
##   clip_behind       只有 face：離錨點往後腦方向超過這麼多格的部分（鏡腳）由頭的輪廓裁切，超出頭的看不到，像繞到頭後面
##   by_level          {肥度 int: {上面任何一項, tex（可省 = 用主圖）}}——Lv1–3 的頭是純側面、Lv4 是 3/4 面且頭比較小，個別覆寫
##                     臉飾查哪一級由 anchors.json 該級的 "face_level" 決定（缺 = 同級；白兔 Lv3 = 4），"face_scale" 再乘上 scale
##   flash_tex         可省：flash_accessories() 時把圖短暫換成這張（同錨點、同位置欄位）flash_sec 秒（預設 0.5）——雷射眼的光束
##   front_tex         只有 neck：同尺寸同位置的第二張圖，畫在頭前面、固定在身體上——皮夾克的前領（painted_extract 以頸關節 x 切的）；
##                     主圖配 behind_head 在頭後面 → 三層：前領／頭／後領＋身體（David 2026-10-08）
##   behind_head       只有 neck：畫在頭後面（身體前面）。領結要在頭前面（頭圖裡那片脖子白毛會蓋住結）；
##                     皮夾克是畫在組好的雞上再抽出來的、本來就不含頭的像素，放頭後面低頭啄時喙才不會鑽到領子底下（David 2026-10-07）
func set_accessory(slot: String, tex: Texture2D, placement := {}) -> void:
	if not _slot_node(slot):
		return
	_accessories[slot] = {"tex": tex, "placement": placement}
	_build_accessory(slot)
	if tex == null and _slot_fx.has(slot):
		_slot_reset(slot)   # 掉到一半就被拆掉：插槽歸位


func _slot_node(slot: String) -> Node2D:
	return {"hat": _hat, "face": _face, "neck": _neck_acc, "back": _back}.get(slot)


func _build_accessory(slot: String) -> void:
	var node := _slot_node(slot)
	var spec: Dictionary = _accessories.get(slot, {})
	for c in node.get_children():
		c.queue_free()
	if slot == "face":
		for c in _face_behind.get_children():
			c.queue_free()
	_acc_parts.erase(slot)
	var tex: Texture2D = spec.get("tex")
	if tex == null:
		if slot == "hat":
			_hat_head_over = ""
			_apply_head_over()
		return
	var p: Dictionary = spec.get("placement", {}).duplicate()
	var a: Dictionary = _anchors[str(level)]
	if slot == "hat":
		var hid := String(p.get("id", ""))
		_hat_head_over = String(a.get("acc_fit", {}).get(hid, {}).get("head_over", a.get("hat_fit", {}).get(hid, {}).get("head_over", "")))
		_apply_head_over()
	var lv_key := level
	if slot == "face":
		lv_key = int(a.get("face_level", level))   # 角色包這一級的臉跟雞哪一級同方向（白兔 Lv3 是 3/4 正面 = 雞 Lv4）；缺 = 同級
	var override: Dictionary = p.get("by_level", {}).get(lv_key, {})
	# "front_facing": true（2026-12-14 David：章魚面向我們，側面畫的領結戴起來歪一邊）：這一級的角色正對鏡頭。配件有正面版
	# （prizes.json "front_facing": {image, offset…} → placement.front_facing，HenLook.placement_for）就整組換成它：
	# 物品自己的 offset／tilt_deg／by_level 都是照雞的側面量的，不沿用（正面版沒寫的 = 置中、不轉）。沒有正面版的配件照舊。
	var front: Dictionary = p.get("front_facing", {}) if bool(a.get("front_facing", false)) else {}
	if not front.is_empty():
		override = front
		for key in ["offset", "tilt_deg", "lean_deg", "behind_head", "front_tex", "clip_behind"]:
			p.erase(key)
	p.merge(override, true)
	# "acc_fit": {物品 id: {image?, offset?, scale?, tilt_deg?, clip_behind?, behind_head?, use_front_eye?}}
	# 角色包這一級這件配件的專用貼圖與位置（最終值，不再乘 <slot>_scale，offset_k = 1.0；不影響雞或其他角色）。
	var acc_fit: Dictionary = a.get("acc_fit", {}).get(String(p.get("id", "")), {})
	var front_face := slot == "face" and not front.is_empty() and a.has("front_eye")
	var front_fit: Dictionary = a.get("front_fit", {}).get(String(p.get("id", "")), {}) if not front.is_empty() else {}
	if not acc_fit.is_empty():
		if acc_fit.has("image"):
			var img_path := "res://assets/sprites/accessories/" + String(acc_fit["image"])
			if ResourceLoader.exists(img_path):
				for key in ["offset", "tilt_deg", "lean_deg", "behind_head", "front_tex", "clip_behind"]:
					p.erase(key)
				p["tex"] = load(img_path)
		if acc_fit.has("flash_image"):
			var f_path := "res://assets/sprites/accessories/" + String(acc_fit["flash_image"])
			if ResourceLoader.exists(f_path):
				p["flash_tex"] = load(f_path)
		p.merge(acc_fit, true)
		if bool(acc_fit.get("use_front_eye", false)) and a.has("front_eye"):
			p["anchor_shift"] = _tex(a["front_eye"]) - _tex(a["eye"])
	elif not front_fit.is_empty():
		p.merge(front_fit, true)
		if front_face:
			p["anchor_shift"] = _tex(a["front_eye"]) - _tex(a["eye"])
	elif front_face:
		p["scale"] = float(p.get("scale", 1.0)) * float(a.get("front_face_scale", a.get("face_scale", 1.0)))
		p["anchor_shift"] = _tex(a["front_eye"]) - _tex(a["eye"])
	elif slot == "face" and a.has("face_scale"):
		p["scale"] = float(p.get("scale", 1.0)) * float(a["face_scale"])   # 借來的那一級的臉飾要再縮放才合這顆頭
	elif slot == "hat" and a.get("hat_fit", {}).has(String(p.get("id", ""))):
		# "hat_fit": {物品 id: {offset, scale, tilt_deg…}}（2026-12-12 David：武士盔在 Lv4 歪）：這一級這件帽子的位置整組照這裡
		# （最終值，不再乘 hat_scale）。武士盔每一級同一張圖、全靠 offset／scale 擺；它的 Lv4（scale 0.75、offset [-1, 13]）
		# 是照雞 Lv4 那顆又小又 3/4 面的頭縮的，角色包 Lv4 的頭跟 Lv3 一樣寬，照戴就變成一頂小盔掛在頭的一角、護頸蓋住眼睛。
		p.merge(a["hat_fit"][String(p.get("id", ""))], true)
	elif slot == "hat" and a.has("hat_scale"):
		p["scale"] = float(p.get("scale", 1.0)) * float(a["hat_scale"])
	elif slot == "neck" and a.has("neck_scale"):
		p["scale"] = float(p.get("scale", 1.0)) * float(a["neck_scale"])
	# "<slot>_about_anchor": true（2026-12-12 鴨／水豚／小飛龍）：這一級的 <slot>_scale 連配件自己的 offset 一起放大（整件繞錨點縮放）。
	# 每件配件的 offset 是照雞量的（眼鏡中心離眼睛錨點幾格）；頭比雞大的角色只放大圖、不放大 offset，每件會各偏各的
	# （雷射眼的兩點跟眼鏡的兩片鏡片對不到同一雙眼睛）。缺 = 照舊只放大圖（白兔、小羊、章魚、小馬不變）。
	if not acc_fit.is_empty() or not front_fit.is_empty():
		p["offset_k"] = 1.0
	elif front_face:
		p["offset_k"] = float(a.get("front_face_scale", 1.0))
	elif bool(a.get(slot + "_about_anchor", false)) and a.has(slot + "_scale"):
		p["offset_k"] = float(a[slot + "_scale"])
	# "hat_upright": 0..1（2026-12-12 鴨／水豚／小飛龍的帽子歪）：David 在雞頭上擺的帽子，旋轉烤在每一級的圖裡
	# （prizes.json by_level 的 lean_deg，tools/acc_lean.py 量的；派對帽 −21°…−30°），再加物品自己的 tilt_deg（武士盔 −8°）。
	# 那是順著雞斜斜的頭頂；頭又圓又正的角色照戴就歪一邊。這一級把這個比例的角度轉回來（1 = 帽子站直）。缺 = 照雞的角度。
	if slot == "hat" and a.has("hat_upright"):
		var u := clampf(float(a["hat_upright"]), 0.0, 1.0)
		p["tilt_deg"] = float(p.get("tilt_deg", 0.0)) * (1.0 - u) - float(p.get("lean_deg", 0.0)) * u
	# "face_tilt": 度（2026-12-12）：3/4 面的眼鏡是照雞 Lv4 的兩隻眼睛擺的，雞那條眼睛連線斜 −5.8°（雷射眼兩點量的）；
	# 角色兩眼比較平，眼鏡照戴就一邊高一邊低。這一級整件臉飾繞眼睛錨點多轉這麼多度（= 角色眼線角度 − 雞的）。缺 = 不轉。
	if not acc_fit.is_empty():
		pass
	elif front_face:
		p["tilt_deg"] = float(p.get("tilt_deg", 0.0)) + float(a.get("front_face_tilt", 0.0))
		p["offset_rot"] = deg_to_rad(float(a.get("front_face_tilt", 0.0)))
	elif slot == "face" and a.has("face_tilt"):
		p["tilt_deg"] = float(p.get("tilt_deg", 0.0)) + float(a["face_tilt"])
		p["offset_rot"] = deg_to_rad(float(a["face_tilt"]))
	tex = p.get("tex", tex)
	var flash: Texture2D = p.get("flash_tex")
	var base_parts := _place_sprites(slot, node, tex, p, true)
	var front_tex: Texture2D = p.get("front_tex")
	if slot == "neck" and front_tex != null:
		base_parts.append_array(_place_sprites(slot, node, front_tex, p, true, true))   # 前領：不吃 behind_head，留在頭前面
	var flash_parts: Array = _place_sprites(slot, node, flash, p, false) if flash != null else []
	_acc_parts[slot] = {"base": base_parts, "flash": flash_parts, "sec": float(p.get("flash_sec", 0.5))}


## 一張貼圖照位置欄位掛到插槽（臉飾的鏡腳那段切到 _face_behind 被頭裁）。回傳掛上去的 pivot 們，visible 照 shown。
func _place_sprites(slot: String, node: Node2D, tex: Texture2D, p: Dictionary, shown: bool, in_front := false) -> Array:
	var off: Array = p.get("offset", [0.0, 0.0])
	var clip_behind := float(p.get("clip_behind", 0.0))
	var w := float(tex.get_width())
	var h := float(tex.get_height())
	var origin := Vector2(-w / 2.0, -h) if slot == "hat" else Vector2(-w / 2.0, -h / 2.0)   # 圖的哪一點放在錨點上
	var parts := [[node, Rect2(0.0, 0.0, w, h)]]
	if slot == "face" and clip_behind > 0.0:
		var cut := clampf(w / 2.0 - clip_behind * _k, 0.0, w)   # 圖面向右：後腦在圖的左邊
		parts = [[_face_behind, Rect2(0.0, 0.0, cut, h)], [node, Rect2(cut, 0.0, w - cut, h)]]
	var pivots: Array = []
	for part in parts:
		var pivot := Node2D.new()   # 位移、傾斜、縮放都繞錨點；被裁的那半也掛同樣的 pivot，兩半才接得起來
		pivot.position = (Vector2(float(off[0]), float(off[1])) * _k * float(p.get("offset_k", 1.0))).rotated(float(p.get("offset_rot", 0.0)))
		pivot.position += p.get("anchor_shift", Vector2.ZERO)   # 正面版臉飾：從 eye 錨點移到 front_eye（兩眼中點）
		pivot.rotation = deg_to_rad(float(p.get("tilt_deg", 0.0)))
		var sc = p.get("scale", 1.0)
		pivot.scale = Vector2(float(sc[0]), float(sc[1])) if sc is Array else Vector2.ONE * float(sc)
		if bool(p.get("flip_x", false)):
			pivot.scale.x = -pivot.scale.x
		pivot.visible = shown
		if slot == "neck" and not in_front and bool(p.get("behind_head", false)):
			pivot.z_index = -node.z_index   # 抵掉 _neck_acc 的 z 2 → 跟身體同層、在頭（z 1）後面（前領 in_front 不受影響）
		var ps := Sprite2D.new()
		ps.texture = tex
		pivot.use_parent_material = true   # 插槽節點掛著色器（鬼影、變白、化掉）時一起套
		ps.use_parent_material = true
		ps.centered = false
		ps.region_enabled = true
		ps.region_rect = part[1]
		ps.offset = origin + Vector2(part[1].position.x, 0.0)
		pivot.add_child(ps)
		part[0].add_child(pivot)
		pivots.append(pivot)
	return pivots


## 每個有 flash_tex 的配件換成發射圖 flash_sec 秒再換回來；閃到一半再叫就從頭算（但不會把還沒閃完的長光束縮短）。
## sec > 0：這次閃 sec 秒（2026-11-11 David：點雞時光束要跟雷射音效一樣長；咬一口照舊 flash_sec 一下）。
## 回 true = 有配件閃了（Main 點雞時才放雷射音效）。
func flash_accessories(sec := -1.0) -> bool:
	var any := false
	var now := Time.get_ticks_msec()
	for slot in _acc_parts:
		var ap: Dictionary = _acc_parts[slot]
		if ap["flash"].is_empty():
			continue
		any = true
		var hold: float = sec if sec > 0.0 else float(ap["sec"])
		if now + int(hold * 1000.0) < int(_flash_end.get(slot, 0)) and _acc_parts.get(slot) == ap:
			continue   # 長光束還沒閃完（點雞射的），咬一口的短閃不要把它切掉
		_flash_end[slot] = now + int(hold * 1000.0)
		_show_parts(ap, true)
		var t := get_tree().create_timer(hold)
		_flash_timers[slot] = t
		t.timeout.connect(func() -> void:
			if _flash_timers.get(slot) == t and _acc_parts.get(slot) == ap:   # 更晚的那次閃、或配件已重建，就不管
				_show_parts(ap, false))
	return any


func _show_parts(ap: Dictionary, flashing: bool) -> void:
	for n in ap["base"]:
		if is_instance_valid(n):
			n.visible = not flashing
	for n in ap["flash"]:
		if is_instance_valid(n):
			n.visible = flashing


# ---------------------------------------------------------------- 演出（juice pass 1；數字在 Juice.gd，Hen 呼叫）

## 變胖前的蓄力：喙往上抬 deg 度（負 = 往上），抬的時候抖 ±tremble 度（C 才有）。用 _tw：啄地／吞到一半的都停掉。
func show_tilt(deg: float, tremble: float, sec: float) -> void:
	_kill()
	if deg == 0.0 and tremble == 0.0:
		return
	_tw = create_tween()
	_tw.tween_method(func(t: float) -> void:
		var e := 1.0 - pow(1.0 - t / sec, 2.0)   # 緩出
		_neck.rotation = deg_to_rad(deg * e + tremble * sin(TAU * 20.0 * t) * e), 0.0, sec, sec)


## 換圖那刻把頭彈回正（過衝一下）。
func release_tilt(sec: float) -> void:
	_kill()
	if is_zero_approx(_neck.rotation):
		return
	_tw = create_tween()
	_tw.tween_property(_neck, "rotation", 0.0, sec).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 消風完頭暈：左右甩 deg 度、越甩越小，sec 秒停正。
func head_shake(deg: float, sec: float) -> void:
	_kill()
	if deg <= 0.0 or sec <= 0.0:
		return
	_tw = create_tween()
	_tw.tween_method(func(t: float) -> void:
		_neck.rotation = deg_to_rad(deg * exp(-3.0 * t / sec) * sin(TAU * 3.0 * t / sec)), 0.0, sec, sec)
	_tw.tween_callback(func() -> void: _neck.rotation = 0.0)


## 戴上新配件後得意地抬一下喙（neck_pop：頭順便脹一下）。不佔 busy：硬幣一來 reach 照常接手。
func proud_bob(deg: float, sec: float, neck_pop := 0.0) -> void:
	if busy or _sleeping or deg <= 0.0:
		return
	_kill()
	_tw = create_tween()
	_tw.tween_property(_neck, "rotation", deg_to_rad(-deg), sec * 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tw.parallel().tween_property(_neck, "scale", Vector2.ONE * (1.0 + neck_pop), sec * 0.35)
	_tw.tween_property(_neck, "rotation", 0.0, sec * 0.65).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tw.parallel().tween_property(_neck, "scale", Vector2.ONE, sec * 0.65)


## 演出用（合成：元氣彈時慢慢抬頭、生蛋前低回來）：喙從現在的角度轉到 deg 度（負 = 往上），sec 秒緩出。
## show_tilt 是從 0 開始轉，這個接著現在的角度。用 _tw。
func tilt_to(deg: float, sec: float) -> void:
	_kill()
	_tw = create_tween()
	_tw.tween_property(_neck, "rotation", deg_to_rad(deg), maxf(sec, 0.01)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## 戴上配件的那一下（Juice.EQUIP 的一組數字 p）：先藏著等 delay 秒，再從 drop 格 px 高掉下來（或 pop：從小彈到原尺寸）、落地壓扁晃回。
## 動的是插槽節點（_slot_fx），不是配件本身：換級時 set_level 會整個重建配件，插槽照樣接著掉。中途再叫一次就從頭來。
func drop_in(slot: String, p: Dictionary, delay: float, drop: float) -> void:
	if _slot_node(slot) == null or not _accessories.has(slot):
		return
	if _slot_tw.get(slot):
		_slot_tw[slot].kill()
	var spin := deg_to_rad(float(p.get("spin_deg", 0.0)))
	var pop_from := float(p.get("pop_from", 1.0))
	var is_pop := String(p.get("entry", "drop")) == "pop"
	_set_slot_fx(slot, Vector2(0.0, 0.0 if is_pop else -drop), Vector2.ONE * pop_from, 0.0 if is_pop else spin, 0.0)
	var tw := create_tween()
	_slot_tw[slot] = tw
	if delay > 0.0:
		tw.tween_interval(delay)
	var sec := maxf(float(p.get("entry_sec", 0.2)), 0.01)
	if is_pop:
		tw.tween_method(_pop_step.bind(slot, pop_from), 0.0, 1.0, sec)
	else:
		tw.tween_method(_drop_step.bind(slot, drop, spin), 0.0, 1.0, sec)
	var land_sec := float(p.get("land_sec", 0.0))
	if land_sec > 0.0:
		tw.tween_method(_land_step.bind(slot, p.get("land_scale", Vector2.ONE), land_sec), 0.0, land_sec, land_sec)
	tw.tween_callback(_slot_reset.bind(slot))


func _drop_step(u: float, slot: String, drop: float, spin: float) -> void:
	_set_slot_fx(slot, Vector2(0.0, -drop * (1.0 - u * u)), Vector2.ONE, spin * (1.0 - u), clampf(u / 0.4, 0.0, 1.0))   # 緩入：越掉越快


func _pop_step(u: float, slot: String, from: float) -> void:
	var c := 1.70158   # TRANS_BACK 的過衝
	var e := 1.0 + (c + 1.0) * pow(u - 1.0, 3.0) + c * pow(u - 1.0, 2.0)
	_set_slot_fx(slot, Vector2.ZERO, Vector2.ONE * lerpf(from, 1.0, e), 0.0, clampf(u / 0.3, 0.0, 1.0))


## 落地：壓成 squash 再衰減晃回 1（約 1.6 下）。
func _land_step(t: float, slot: String, squash: Vector2, sec: float) -> void:
	var w := exp(-4.5 * t / sec) * cos(TAU * 1.6 * t / sec)
	_set_slot_fx(slot, Vector2.ZERO, Vector2.ONE + (squash - Vector2.ONE) * w, 0.0, 1.0)


func _set_slot_fx(slot: String, pos: Vector2, sc: Vector2, rot: float, alpha: float) -> void:
	_slot_fx[slot] = {"pos": pos, "scale": sc, "rot": rot, "alpha": alpha}
	_place_slot(slot)


func _slot_reset(slot: String) -> void:
	if _slot_tw.get(slot):
		_slot_tw[slot].kill()
	_slot_tw.erase(slot)
	_slot_fx.erase(slot)
	_place_slot(slot)


## 插槽節點 = 靜止位置 + 演出位移；縮放、旋轉繞配件自己的錨點（帽簷中心／鏡片中心，含 offset），不是繞插槽原點。
## 臉飾被頭裁掉的那段（_face_behind）跟著同樣動。
func _place_slot(slot: String) -> void:
	var node := _slot_node(slot)
	if node == null:
		return
	var f: Dictionary = _slot_fx.get(slot, {})
	var pos: Vector2 = f.get("pos", Vector2.ZERO)
	var sc: Vector2 = f.get("scale", Vector2.ONE)
	var rot: float = f.get("rot", 0.0)
	var b := _slot_pivot(slot)
	var at: Vector2 = _slot_rest.get(slot, node.position) + pos + b - (b * sc).rotated(rot)
	var nodes: Array = [node, _face_behind] if slot == "face" else [node]
	var a: float = f.get("alpha", 1.0) * _await_alpha(slot)
	for n in nodes:
		n.position = at
		n.scale = sc
		n.rotation = rot
		n.modulate.a = a


func _slot_pivot(slot: String) -> Vector2:
	for pivot in _acc_parts.get(slot, {}).get("base", []):
		if is_instance_valid(pivot):
			return pivot.position
	return Vector2.ZERO


## 這個插槽的配件畫在哪（全域矩形；沒戴 = 空矩形）：噗的煙、火花、帽簷的灰都放這裡。
func slot_rect_global(slot: String) -> Rect2:
	var out := Rect2()
	var first := true
	for pivot in _acc_parts.get(slot, {}).get("base", []):
		if not is_instance_valid(pivot):
			continue
		for c in pivot.get_children():
			if c is Sprite2D:
				var r: Rect2 = c.get_global_transform() * c.get_rect()
				out = r if first else out.merge(r)
				first = false
	return out


## 帽子最高點（全域 y；沒戴帽 = INF）：演出拉高、帽子掉下來的高度都不能讓它出視窗上緣。
func hat_top_global() -> float:
	var r := slot_rect_global("hat")
	return INF if r.size == Vector2.ZERO else r.position.y


# ---------------------------------------------------------------- 大演出（juice pass 1b）：變白、試穿鬼影、變出來、化掉

static func _new_mat() -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = FX_SHADER
	var m := ShaderMaterial.new()
	m.shader = _shader
	return m


## 整隻變白（0–1）：進化的剪影。配件跟著一起變（插槽的白 = max(整隻, 自己)）。
func set_white(v: float) -> void:
	_white = clampf(v, 0.0, 1.0)
	_refresh_rig_mat()
	for slot in SLOTS:
		_refresh_slot_mat(slot)


func white() -> float:
	return _white


## 羽毛換色（a = 0 換回白的）：見 FX_SHADER 上面的說明。
func set_feather(c: Color) -> void:
	_feather = c
	_refresh_rig_mat()


## rig 本體的著色器：變白或換色有一樣在用才掛上去。
func _refresh_rig_mat() -> void:
	if _white <= 0.0 and _feather.a <= 0.0:
		material = null
		return
	if _mat_rig == null:
		_mat_rig = _new_mat()
	_mat_rig.set_shader_parameter("white", _white)
	_mat_rig.set_shader_parameter("feather", 1.0 if _feather.a > 0.0 else 0.0)
	_mat_rig.set_shader_parameter("feather_color", _feather)
	material = _mat_rig


## 給 rig 以外的整張圖（待機畫面的蓋被子雞）用的換色材質。
static func feather_material(c: Color) -> ShaderMaterial:
	var m := _new_mat()
	m.set_shader_parameter("feather", 1.0)
	m.set_shader_parameter("feather_color", c)
	return m


## 按了「穿上」、等變身把它變出來：先藏著（2026-10-17 David：試穿只在收藏頁的小預覽，雞身上不先露出來，變身那刻才揭曉）。
func set_slot_await(slot: String, on: bool) -> void:
	if on:
		_slot_await[slot] = true
	else:
		_slot_await.erase(slot)
	_place_slot(slot)
	_refresh_slot_mat(slot)


## 等變身的那件藏著（舊的那件若有，還在原地，化掉那刻新的才變出來）。
func _await_alpha(slot: String) -> float:
	return 0.0 if _slot_await.has(slot) else 1.0


## 插槽的著色器：有效果（變白、化掉）才掛上去，沒有就拿掉（平常畫法不變）。臉飾被頭裁掉的那段跟著一起。
func _refresh_slot_mat(slot: String) -> void:
	var node := _slot_node(slot)
	if node == null:
		return
	var w := maxf(_white, float(_slot_white.get(slot, 0.0)))
	var m: ShaderMaterial = null
	if w > 0.0:
		m = _slot_mats.get(slot)
		if m == null:
			m = _new_mat()
			_slot_mats[slot] = m
		m.set_shader_parameter("white", w)
	node.material = m
	if slot == "face":
		_face_behind.material = m


## 變身時把一件配件「變出來」：先藏著等 delay 秒，從上面 drop 格 px 處以白色剪影出現、緩緩落下（0.4 秒），
## 落定那刻呼叫 on_land（Hen 放閃光、火花），白色褪成原色、彈一下。
func materialize(slot: String, delay: float, drop: float, on_land: Callable) -> void:
	if _slot_node(slot) == null or not _accessories.has(slot):
		return
	if _slot_tw.get(slot):
		_slot_tw[slot].kill()
	_slot_await.erase(slot)
	_slot_white[slot] = 1.0
	_set_slot_fx(slot, Vector2(0.0, -drop), Vector2.ONE, 0.0, 0.0)
	_refresh_slot_mat(slot)
	var tw := create_tween()
	_slot_tw[slot] = tw
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_method(_mat_drift.bind(slot, drop), 0.0, 1.0, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(on_land)
	tw.tween_method(_mat_land.bind(slot), 0.0, 1.0, 0.2)
	tw.tween_callback(_mat_done.bind(slot))


func _mat_drift(u: float, slot: String, drop: float) -> void:
	_set_slot_fx(slot, Vector2(0.0, -drop * (1.0 - u)), Vector2.ONE, 0.0, minf(u / 0.3, 1.0))


func _mat_land(u: float, slot: String) -> void:
	_slot_white[slot] = 1.0 - u
	_set_slot_fx(slot, Vector2.ZERO, Vector2.ONE * lerpf(1.15, 1.0, u), 0.0, 1.0)
	_refresh_slot_mat(slot)


func _mat_done(slot: String) -> void:
	_slot_white.erase(slot)
	_slot_reset(slot)
	_refresh_slot_mat(slot)


## 變身前：把這個插槽現在戴的配件複製一份（同位置、同層），換裝後它還在原地，等 dissolve_leaving 化成星屑。沒戴東西回 false。
func capture_leaving(slot: String) -> bool:
	var node := _slot_node(slot)
	if node == null or _acc_parts.get(slot, {}).get("base", []).is_empty():
		return false
	_free_leaving(slot)
	var m := _new_mat()
	var copies: Array = []
	var c: Node2D = node.duplicate()
	node.get_parent().add_child(c)
	c.transform = node.transform
	c.material = m
	c.modulate.a = 1.0   # 複製出來的是真的那件，照常不透明
	copies.append(c)
	if slot == "face":
		var cb: Node2D = _face_behind.duplicate()
		_face_clip.add_child(cb)
		cb.transform = _face_behind.transform
		cb.material = m
		cb.modulate.a = 1.0
		copies.append(cb)
	_leaving[slot] = {"nodes": copies, "mat": m}
	return true


## 舊配件化成星屑（sec 秒），化完收掉、呼叫 done。
func dissolve_leaving(slot: String, sec: float, done := Callable()) -> void:
	var l: Dictionary = _leaving.get(slot, {})
	if l.is_empty():
		if done.is_valid():
			done.call()
		return
	var tw := create_tween()
	tw.tween_method(_set_dissolve.bind(l["mat"]), 0.0, 1.0, sec)
	tw.tween_callback(_free_leaving.bind(slot))
	if done.is_valid():
		tw.tween_callback(done)


## 舊配件被甩出去（變身 E 煙霧、G 布幕：從雲裡、布幕上面飛出來）：複製出來的那份搬到 to（World，脫離雞、畫在雲和布幕前面），
## 沿拋物線飛走（vel 初速、gravity 往下拉）、一直轉（spin rad/s）、最後 35% 淡掉，飛完收掉。沒有那份就不做事。
func fling_leaving(slot: String, to: Node2D, vel: Vector2, spin: float, sec: float, gravity := 900.0) -> void:
	var l: Dictionary = _leaving.get(slot, {})
	if l.is_empty() or to == null:
		return
	_leaving.erase(slot)
	for n in l.get("nodes", []):
		if not is_instance_valid(n):
			continue
		var node: Node2D = n
		node.reparent(to)
		node.material = null
		node.z_index = 6
		node.z_as_relative = false
		var p0 := node.position
		var r0 := node.rotation
		var tw := node.create_tween()
		tw.tween_method(func(t: float) -> void:
			node.position = p0 + vel * t + Vector2(0.0, 0.5 * gravity * t * t)
			node.rotation = r0 + spin * t
			node.modulate.a = clampf((sec - t) / (sec * 0.35), 0.0, 1.0), 0.0, sec, sec)
		tw.tween_callback(node.queue_free)


func _set_dissolve(u: float, m: ShaderMaterial) -> void:
	m.set_shader_parameter("dissolve", u)


func _free_leaving(slot: String) -> void:
	var l: Dictionary = _leaving.get(slot, {})
	for n in l.get("nodes", []):
		if is_instance_valid(n):
			n.queue_free()
	_leaving.erase(slot)


func leaving_count() -> int:
	return _leaving.size()


## 演出收尾或中斷：配件的位移、變白、等待、化到一半的舊配件全部清掉，整隻不白。
func reset_show_fx() -> void:
	visible = true   # 煙霧、布幕變身時雞先藏起來
	for slot in _slot_tw.keys():
		_slot_reset(slot)
	_slot_white.clear()
	_slot_await.clear()
	for slot in _leaving.keys():
		_free_leaving(slot)
	set_white(0.0)
	for slot in SLOTS:
		_place_slot(slot)


## 身體＋頭實際有畫的範圍（雞本地座標、未乘 Hen.scale）：氣球飛的時候拿來算會不會出框。setup 時量一次（粉絲角色包也適用）。
func _measure_boxes() -> void:
	for lv in range(1, 5):
		var r := Rect2()
		var first := true
		for tex: Texture2D in [_bodies[lv], _heads[lv]]:
			var img := tex.get_image()
			if img == null or img.is_compressed():
				continue
			var u := img.get_used_rect()
			if not u.has_area():
				continue   # fully transparent (a custom pack with no separate head)
			var k := _cell / float(img.get_width())   # 圖跟格子同尺寸時 k = 1
			var hr := Rect2(_cell / 2.0 - u.end.x * k, u.position.y * k - _cell, u.size.x * k, u.size.y * k)   # 鏡射：原圖面向右
			r = hr if first else r.merge(hr)
			first = false
		var box: Rect2 = BOX_FALLBACK[lv - 1] if first else r
		var s := _size_of(lv)
		_boxes[lv] = Rect2(box.position * s, box.size * s)   # 繞腳底中心（原點）放大


func body_box(lv: int) -> Rect2:
	return _boxes.get(clampi(lv, 1, 4), BOX_FALLBACK[clampi(lv, 1, 4) - 1])


func body_center(lv: int) -> Vector2:
	return body_box(lv).get_center()


## 身體＋頭＋帽子（雞本地座標）：帽子現在畫在哪（含演出位移）換算回雞本地。
func content_box(lv: int) -> Rect2:
	var r := body_box(lv)
	var ref: Node2D = _hen if _hen else get_parent() as Node2D   # 收藏頁的小預覽沒有 Hen：用 rig 的上一層（座標系相同）
	if ref == null:
		return r
	var inv := ref.get_global_transform().affine_inverse()
	for pivot in _acc_parts.get("hat", {}).get("base", []):
		if not is_instance_valid(pivot):
			continue
		for c in pivot.get_children():
			if c is Sprite2D:
				r = r.merge((inv * c.get_global_transform()) * c.get_rect())
	return r


## What of her takes the mouse (window coordinates): body, head and what she wears, as drawn right now. Not the beams of
## the laser eyes (the "flash" parts), nor the temples of glasses behind her head: only what lies over the head is drawn.
func hit_areas() -> Array[PackedVector2Array]:
	var out := PetShape.of(_body)
	out.append_array(PetShape.of(_head))
	for slot in _acc_parts:
		for pivot in _acc_parts[slot]["base"]:
			if is_instance_valid(pivot) and pivot.get_parent() != _face_behind:
				for c in pivot.get_children():
					if c is Sprite2D:
						out.append_array(PetShape.of(c))
	return out


func _tex(p: Array) -> Vector2:
	return Vector2(p[0] * _k - _cell / 2.0, p[1] * _k - _cell)


func _finish(done: Callable) -> void:
	busy = false
	set_beak_open(false)
	if _jig == null or not _jig.is_running():   # 肥肉還在晃就讓它晃完（它自己會回到 1）
		_set_body_squash(Vector2.ONE)
	_neck.scale = Vector2.ONE
	_neck.rotation = 0.0
	_neck.position = _tex(_anchors[str(level)]["neck"])
	if done.is_valid():
		done.call()


func _kill() -> void:
	busy = false
	if _tw:
		_tw.kill()
		_tw = null


# ---------------------------------------------------------------- Claude 在想事情（2026-10-18 David；Hen 叫，手感數字在 Juice.THINK）

const PONDER_UP_MAX := -WINDUP_DEG   # 想事情抬頭最多幾度：跟吃硬幣的蓄力一樣（再大肉垂會跟胸口裂開，見 WINDUP_DEG）
const PONDER_NOD_MAX := 8.0          # 抬著頭再往下點一下：最多幾度
var _ponder_tw: Tween


## 某一級的 anchor（64 格制）→ 雞本地座標（已鏡射、未乘 Hen.scale；腳底中心為原點）。不跟著頸關節轉：給「坐好不動時」的位置用。
func anchor_local(lv: int, key: String) -> Vector2:
	var a: Dictionary = _anchors[str(clampi(lv, 1, 4))]
	var t := _tex(a[key])
	return Vector2(-t.x, t.y) * _size_of(lv)


## 某一級整隻放大幾倍（anchors.json 的 "scale"，缺 = 1）。
func _size_of(lv: int) -> float:
	return float((_anchors.get(str(clampi(lv, 1, 4)), {}) as Dictionary).get("scale", 1.0))


## 某一級在家上面再坐低幾 px（World 座標，負 = 坐高一點；anchors.json 的 "seat_dy"，缺 = 0）。整隻一起移，錨點都跟著。
## 小飛龍 Lv1（David 2026-12-11）：坐在金幣堆前緣太低，往上抬到堆的中間。
func seat_dy_of(lv: int) -> float:
	return float((_anchors.get(str(clampi(lv, 1, 4)), {}) as Dictionary).get("seat_dy", 0.0))


## 目前這一級的放大（Hen.hit_rect 用：點得到、浮字、演出頭頂空間都跟著畫出來的大小）。
func size_now() -> float:
	return _size


## 頭擺正、沒在動（沒在啄、吃、甩、睡）。
func head_at_rest() -> bool:
	return not busy and not _sleeping and (_tw == null or not _tw.is_running()) and is_zero_approx(_neck.rotation)


## 想事情：慢慢抬頭 up_deg 度（夾在 PONDER_UP_MAX 內）、停 hold_sec 秒（停到一半往下點一下 nod_deg、再抬回去）、慢慢放下。
## 用 _tw 但不佔 busy：硬幣（reach）、啄地、演出、蛋的反應一來都會 _kill() 掉它。頭沒擺正就不動（不搶別的姿勢）。
func ponder(up_deg: float, in_sec: float, hold_sec: float, out_sec: float, nod_deg := 0.0) -> void:
	if not head_at_rest():
		return
	var up := minf(absf(up_deg), PONDER_UP_MAX)
	var nod := clampf(nod_deg, 0.0, PONDER_NOD_MAX)
	var hold := maxf(hold_sec, 0.0)
	_kill()
	_tw = create_tween()
	_ponder_tw = _tw
	_tw.tween_property(_neck, "rotation", deg_to_rad(-up), maxf(in_sec, 0.01)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if nod > 0.0 and hold >= 0.4:
		_tw.tween_interval(hold * 0.35)
		_tw.tween_property(_neck, "rotation", deg_to_rad(-up + nod), hold * 0.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_tw.tween_property(_neck, "rotation", deg_to_rad(-up), hold * 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_tw.tween_interval(hold * 0.3)
	else:
		_tw.tween_interval(maxf(hold, 0.01))
	_tw.tween_property(_neck, "rotation", 0.0, maxf(out_sec, 0.01)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## 抬頭想事情還在動嗎（_tw 還是那一條）。
func ponder_active() -> bool:
	return _ponder_tw != null and _ponder_tw == _tw and _ponder_tw.is_running()


## 不想了：還抬著頭就 sec 秒慢慢放下（別的動作已經接手就不管）。
func end_ponder(sec: float) -> void:
	if not ponder_active():
		return
	_kill()
	_ponder_tw = null
	if is_zero_approx(_neck.rotation):
		return
	_tw = create_tween()
	_tw.tween_property(_neck, "rotation", 0.0, maxf(sec, 0.01)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


# ---------------------------------------------------------------- 閒著的小動作（2026-12-12 Boss：眨眼、歪頭；Hen._alive_step 叫，不用新圖）

const IDLE_TILT_UP_MAX := PONDER_UP_MAX   # 喙往上最多幾度（同想事情：再大肉垂／脖子會跟胸口裂開）
const IDLE_TILT_DOWN_MAX := 6.0           # 喙往下最多幾度
var _blinking := false
var _idle_tw: Tween


## 這一級有沒有自己的閉眼頭（沒有就不眨：退回 Lv3 的頭會整顆換形狀）。
func can_blink() -> bool:
	return _heads_sleep.has(level)


## 眨眼（閉眼的頭換上去／換回來）。張嘴、睡著時那兩個優先（_apply_head）；set_sleep 會清掉。
func set_blink(on: bool) -> void:
	if on and (_sleeping or not can_blink()):
		return
	if on == _blinking:
		return
	_blinking = on
	_apply_head()


func blinking() -> bool:
	return _blinking


# ---------------------------------------------------------------- Rubbing her head (Hen.rub): where the head is, pink cheeks

const HEAD_HALF_W := 14.0                            # head_box of a rig without "ellipse" (custom packs), 64-unit grid
const BLUSH_SIZE := Vector2(7.0, 4.6)                # one cheek, 64-unit grid
const BLUSH_COLOR := Color(1.0, 0.25, 0.36, 0.85)
const BLUSH_IN_SEC := 0.15
const BLUSH_OUT_SEC := 0.5


## The head at this level in the hen's local coordinates (mirrored, before Hen.scale), sitting still: anchors.json
## "ellipse" [cx, cy, rx, ry], or from the hat and neck points when a custom pack has none.
func head_box(lv: int) -> Rect2:
	var a: Dictionary = _anchors[str(clampi(lv, 1, 4))]
	var e: Array = a.get("ellipse", [])
	if e.size() < 4:
		e = [a["hat"][0], (a["hat"][1] + a["neck"][1]) / 2.0, HEAD_HALF_W, absf(a["neck"][1] - a["hat"][1]) / 2.0]
	var c := _tex(e)
	var r := Vector2(e[2], e[3]) * _k
	return Rect2((Vector2(-c.x, c.y) - r) * _size_of(lv), r * 2.0 * _size_of(lv))


## The cheeks of this level: anchors.json "cheeks" [[x, y], ...]; without it (custom packs) one spot under the eye.
func _place_blush(neck: Vector2) -> void:
	var a: Dictionary = _anchors[str(level)]
	var spots: Array = a.get("cheeks", [[a["eye"][0] - 2.0, a["eye"][1] + 6.0]])
	for c in _blush.get_children():
		c.free()
	for p in spots:
		var s := Sprite2D.new()
		s.texture = JuiceFx.soft_ball()
		s.self_modulate = BLUSH_COLOR
		s.scale = BLUSH_SIZE * _k / s.texture.get_size()
		s.position = _tex(p) - neck
		_blush.add_child(s)


## Pink cheeks fade in / out.
func set_blush(on: bool) -> void:
	if _blush_tw != null:
		_blush_tw.kill()
	_blush_tw = create_tween()
	_blush_tw.tween_property(_blush, "modulate:a", 1.0 if on else 0.0, BLUSH_IN_SEC if on else BLUSH_OUT_SEC)


## How pink the cheeks are now, 0..1 (tests).
func blush() -> float:
	return _blush.modulate.a


## 好奇地歪一下頭：轉 deg 度（負 = 喙往上，夾在 IDLE_TILT_UP_MAX／IDLE_TILT_DOWN_MAX 內）、停 hold_sec、轉回來。
## 帽子、眼鏡掛在頸關節底下，跟著頭轉。同 ponder：用 _tw、不佔 busy（硬幣、啄、演出、蛋的反應一來都會 _kill() 掉它）；頭沒擺正就不動。
func idle_tilt(deg: float, in_sec: float, hold_sec: float, out_sec: float) -> bool:
	if not head_at_rest():
		return false
	var to := clampf(deg, -IDLE_TILT_UP_MAX, IDLE_TILT_DOWN_MAX)
	_kill()
	_tw = create_tween()
	_idle_tw = _tw
	_tw.tween_property(_neck, "rotation", deg_to_rad(to), maxf(in_sec, 0.01)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tw.tween_interval(maxf(hold_sec, 0.01))
	_tw.tween_property(_neck, "rotation", 0.0, maxf(out_sec, 0.01)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return true


## 歪頭還在動嗎（_tw 還是那一條）。
func idle_tilt_active() -> bool:
	return _idle_tw != null and _idle_tw == _tw and _idle_tw.is_running()


## 不歪了：sec 秒轉回正；sec <= 0 = 馬上擺正（離開閒著：下一個動作從 0 度開始）。別的動作已經接手就不管。
func end_idle_tilt(sec := 0.0) -> void:
	if not idle_tilt_active():
		_idle_tw = null
		return
	_kill()
	_idle_tw = null
	if sec <= 0.0 or is_zero_approx(_neck.rotation):
		_neck.rotation = 0.0
		return
	_tw = create_tween()
	_tw.tween_property(_neck, "rotation", 0.0, sec).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
