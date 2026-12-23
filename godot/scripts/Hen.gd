class_name Hen
extends AnimatedSprite2D
## 母雞狀態機：idle / peck / eat / nest_lay / lay_egg / deflate / sleep。
## 動畫幀從 assets/sprites/hen/ 的 sprite sheet 在執行期組成 SpriteFrames；
## 缺哪張就退回 assets/sprites/placeholder/ 的色塊版（同檔名同幀數）；第二批（fat / nest_lay）沒有佔位版，缺檔就退回第一批的做法（scale 補間肥度、lay_egg、hen_eat）。
## 肥度：idle 顯示 hen_sit_4（坐在窩裡，2026-09-16 起；缺檔退 hen_fat_4 站姿）對應格（美術只管形狀與表情），尺寸差由小幅 scale 補（ART_PROMPTS #11 結論）；
## Lv1–3 外形差不多，啄地／吃幣照播一般 sheet；Lv4 是一顆球，換成原地 squash & stretch 的「嚼」，免得每口閃回瘦雞。
## 坐姿雙胞胎（第四批，ART_PROMPTS #18–#20）：eat / peck / nest_lay 各有坐姿版 hen_sit_eat_6 / hen_sit_peck_4 / hen_sit_lay_6，
## 幀數與幀義相同，_anim() 有檔就用坐姿、缺檔退站姿；狀態名不變（state 仍是 eat / peck / nest_lay）。hen_sleep_2 本來就是坐姿。
## 雞常駐窩裡（2026-09-15）：home = 窩座，站姿雞站在窩凹洞、腳被窩前緣草堆遮住（Main 疊在雞前面）。
## 生蛋：原地坐窩 nest_lay，「pop」那格生蛋；蛋在窩裡期間雞被頂到蛋尖上 egg_lift（set_lifted，由 Main 依窩裡有沒有蛋呼叫），
## 點蛋破殼時 hop() 小跳一下讓殼頂有地方飛，蛋拿掉才「噗通」坐回窩座。走去窩／走回來的 hen_walk_4 已停用（圖留著）。
## 演出（juice pass 1，2026-10-16，數字在 Juice.gd）：變胖（level_up）與消風（deflate）是「演出狀態」——等雞閒著、佇列吃完才演，
## 演的時候 scale／rotation／self_modulate／position 歸演出管（不吃硬幣、不呼吸、不閃金光）。level 是後端／血條說的目標，
## _shown_level 是畫面上真的那一級，演出換圖那刻才跟上；連升好幾級一級一級演。戴配件（play_equip）不是演出狀態，只動配件插槽。
## 裝備（M2）：set_eat_style 換吃法（收藏庫的吃法覆蓋 config 預設；金幣雨 = bounce 每口多枚）、
## set_skin 皮膚 placeholder = self_modulate 染色（不染到硬幣子節點）＋可選常駐金光。
## position = 腳底中心（offset 把 64×64 格的底邊中點對到原點），變胖不離地。
## 切件骨架（2026-09-18，DESIGN §12）：有 rig/（tools/cut_head.py 切出的頭、身體、anchors.json）就由子節點 HenRig 畫
## idle / peck / eat / sleep / nest_lay，這個 AnimatedSprite2D 自己停在空動畫 "blank"；肥度、消風、Lv4 嚼、頂高等
## 都是本節點的 scale / position 補間，rig 是子節點自然跟著。缺 rig/ 就照舊走 sprite sheet。吃法在 rig 模式一律 bounce。

signal egg_laid
signal deflated
signal state_changed(state: String)
signal petted                      # the player petted her and she took it (PetQuips: a personality line)
signal heart_up(hearts: int)       # her friendship reached a new whole heart, and the heart burst just played (PetBond)

const PetShape := preload("res://scripts/PetShape.gd")
const TOUCH_SEC := 2.0        # touch()
const TOUCH_PX := 12.0
const CELL := 256           # 貼圖每格邊長。style-test：平滑風格 256（像素版 64；其餘 sheet 用 tools/upscale4.py 放大 4 倍）
const UNIT := 64.0           # 格內座標的單位：以下量出來的座標一律照 64 px 格寫，由 K 換算
const K := CELL / UNIT
const SPEC := {"idle": 6, "peck": 4, "eat": 6, "catch_coin": 6, "peck_coin": 6, "lay_egg": 8, "nest_lay": 6,
	"sleep": 2, "fat": 4, "sit": 4, "sit_eat": 6, "sit_peck": 4, "sit_lay": 6}
const FPS := {"idle": 6.0, "peck": 10.0, "eat": 8.0, "catch_coin": 8.0, "peck_coin": 9.0, "lay_egg": 6.0,
	"nest_lay": 5.0, "sleep": 1.5, "fat": 1.0, "sit": 1.0, "sit_eat": 8.0, "sit_peck": 10.0, "sit_lay": 5.0}
const SIT_TWIN := {"eat": "sit_eat", "peck": "sit_peck", "nest_lay": "sit_lay"}   # 站姿 → 坐姿版（有檔才用）
const LOOPS := {"idle": true, "sleep": true}
const FIRST_BATCH := ["idle", "peck", "eat", "lay_egg", "sleep"]   # 有佔位版，缺檔算錯
const NEST_LAY_POP_FRAME := 4       # hen_nest_lay_6 第 5 格「pop」：蛋在這格出現
const SCALES_FAT := [1.0, 1.08, 1.15, 1.2]     # 有 hen_fat_4：形狀靠圖，尺寸只補一點
const SCALES_LEGACY := [1.0, 1.25, 1.6, 2.0]   # 沒有 hen_fat_4：全靠 scale（DESIGN §03）
const BALL_LEVEL := 4
const BASE_SCALE := 3.0 / K  # 一格 → 192 px 桌面
const BREATH_SEC := 1.2
const SHOWS := ["level_up", "deflate", "transform", "craft"]   # 演出狀態（見檔頭；craft = 合成的吞下去再生出來）
const TRANSFORM_STYLES := ["transform", "smoke", "pillar", "curtain"]   # equip 這幾種 style 都是「變身」：排隊、hold 硬幣、鎖收藏頁
const TOP_MARGIN := 6.0      # 演出拉高時頭頂（含帽）至少離視窗上緣幾 px（World y = 0 就是視窗頂）
## 每級坐姿高度修正（桌面 px，負 = 抬高）。2026-09-18 David：胖雞要從窩「上緣」鼓出來——Lv3/4 抬高一點，肚子壓在窩口上、
## 下緣仍被前緣草堆遮住；坐深反而會從窩底兩側露出肚子（雞比窩寬）。有蛋時不套用：四級都坐在蛋尖上。
const SEAT_ADJ_FAT := [0.0, 0.0, -6.0, -12.0]
const SEAT_ADJ_X_FAT := [0.0, 0.0, 6.0, 0.0]   # 每級左右微調（桌面 px，正 = 螢幕右邊）：Lv3 那格畫得偏左，2026-09-18 David 實機看要往右一點
## 兩隻雞同時在（Claude ＋ Codex）時的羽毛色（2026-11-23 David：像兩家的 logo）：Claude 的橘、Codex 的藍紫。
const CLAUDE_ORANGE := Color("#D97757")
const CODEX_PURPLE := Color("#7A73F5")
var egg_lift := 80.0        # 窩裡有蛋時雞被頂高多少（桌面 px）；Main 依蛋的實際高度算好塞進來（雞屁股坐在蛋尖上），這裡只是缺省
const LIFT_SEC := 0.25      # 被頂起來（TRANS_BACK 過衝一下）
const DROP_SEC := 0.3       # 蛋拿掉後掉回窩座（TRANS_BOUNCE 噗通）
const HOP_H := 30.0         # 破殼時小跳高度
const HOP_SEC := 0.3
## 硬幣（coin_4.png 一格 62 px，縮到跟 sheet 裡畫的硬幣一樣約 11 px）。座標都是雞的本地格內座標（腳底中心為原點）。
const COIN_SCALE := 0.18 / K   # _coin_layer 已放大 K 倍
## peck_coin（獎品）：硬幣從嘴前方（視窗左緣＝螢幕中央那側，跟 bounce 同一個起點 x）胸口高度拋出、落在 hen_peck_coin_6 第 1 格畫的硬幣位置（格內 (56.5, 57)）。
## 座標照「原圖面向右」寫、由 _coin_layer 鏡射：x 正 = 嘴前方。2026-09-17 由 (-60, -40) 改：那是翻面前「從雞背後拋」的舊值，翻面後變成從右邊（螢幕外側）飛來，David 實機看不對。
const COIN_LAND := Vector2(56.5 - UNIT / 2.0, 57.0 - UNIT)
const COIN_FROM := Vector2(95.0, -40.0)
const COIN_ARC := 22.0           # 拋物線最高點比起終點連線高多少（格內 px）
const COIN_TOSS_MAX_SEC := 0.3
const COIN_TOSS_MIN_SEC := 0.08  # 尖峰時口與口間隔太短就不丟，直接啄
## bounce（預設）：硬幣從嘴那側飛來、在地上隨機一點彈一下、直接進嘴（hen_eat_6 第 3 格畫的嘴裡硬幣在格內 (56.5, 21)）。
## 2026-09-16 整隻雞 flip_h 面向左、硬幣全掛在 x 鏡射的 _coin_layer 底下：以下座標都照「原圖面向右」寫，鏡射由 layer 做。
## 嘴裡硬幣的位置依吃幣 sheet 而定：坐姿 hen_sit_eat_6 的頭比站姿低，第 3 格硬幣中心量出來填進 "sit_eat"。
const COIN_BEAK := {
	"eat": Vector2(56.5 - UNIT / 2.0, 21.0 - UNIT),
	"sit_eat": Vector2(54.5 - UNIT / 2.0, 26.5 - UNIT),   # 2026-09-17 量自 hen_sit_eat_6 第 3 格（square_cells 重切後；硬幣 x 47–62、y 21–32）
}
## 視窗 400 寬、窩靠右、雞在 x=284（Lv4 最胖 230 px 寬也不出框）：腳到視窗左緣約 95 格 px。起點就在左緣（等於從螢幕中央飛進來），
## 彈點在窩緣草堆到跑道中段之間；彈點一律在嘴前方，硬幣只朝雞走（不會先遠再近）。
const BOUNCE_FROM_X := 95.0      # 起點（格內 px，嘴前方；鏡射後為桌面 x≈-1，從框外飛進來）
const BOUNCE_X_MIN := 20.0       # 彈點範圍
const BOUNCE_X_MAX := 60.0
const BOUNCE_ARC_B_MAX := 6.0    # 第二跳最多比「彈點→嘴」的直線高幾格（rig 之後硬幣在頭後面，不能高過喙）
const FLIGHT_MIN_SEC := 0.4      # 每枚硬幣飛行時間（與口的間隔無關：快吃時多枚同時在飛）
const FLIGHT_MAX_SEC := 0.65
const COIN_POOL := 24            # 同時在飛的硬幣上限，超過就只算不畫
const COIN_BEHIND_DIST := 2.5    # rig：硬幣離嘴裡的點幾格內才鑽到頭後面（之前畫在臉頰前面：2026-09-27 David，挖空臉頰沒硬幣時像破圖）
const ENTRY_U := 0.7             # rig 有硬幣通道（rig/coin_path.json）時：最後一段的前 70% 飛到通道口，後 30% 沿通道直線進嘴
const BEAK_OPEN_AT := 0.6        # 飛行進度到這裡張嘴（eat 第 2 格）；rig：從這裡開始縮頭、伸出去啄（HenRig.reach）
## 好幾枚一起來（Juice coins，2026-10-20 David）：手感數字在 Juice.COINS，這裡只放幾何上的底線（格內 px）。
const COIN_R := 5.8              # 硬幣半徑（coin_4 一格 256 px × COIN_SCALE 的一半，多留一點）：進場高度、弧頂離視窗頂都要留這麼多（× 遠近）
const ARC_MIN := 4.0             # 第一段最少的弧高：再小就是一條直線，看不出重力
const SKIP_GAP := 16.0           # 彈兩次：兩個彈點至少隔幾格
const SKIP_FAR := 15.0           # 彈兩次：第一個彈點最遠到 BOUNCE_X_MAX 再往外幾格（起點前至少留 14 格給第一段）
const HOP_MIN_SEC := 0.12        # 彈兩次：進場那段、最後跳進嘴那段至少幾秒（太短看起來是瞬移）
const SWISH_SHRINK_AT := 0.5     # 不彈、直接拋進嘴的那枚：飛到一半開始縮（有彈的照舊從最後一個彈點開始縮）
const SWISH_ABOVE := 5.0         # 不彈的那枚最高從嘴（通道口）上方幾格拋：再高就只能陡陡地往下砸進嘴

var cfg: AppConfig
var fx: JuiceFx                 # 演出特效層（Main 掛在 World 底下再塞進來；null = 不放粒子，測試用）
var level := 1                  # 目標等級（後端／血條說的）
var state := "idle"
var _naps := {}   # 睡覺的理由（set_nap）：offline / limit；空 = 醒著
var home := Vector2.ZERO        # 窩座（腳底中心）；Main 依窩位置用 set_home 設
var lifted := false             # 窩裡有蛋、雞被頂著
var nest_busy := false          # 窩裡有合成蛋（Main 設；2026-10-19）：平常的蛋時間到了也先別生，等合成蛋開掉（nest_freed）

var _scales: Array = SCALES_LEGACY
var _eat_anim := "eat"
var _egg_pending := false   # 待演的生蛋（窩裡最多一顆，所以是旗標不是計數）
var _pending_deflates := 0
var _egg_spawned := false
var _shown_level := 1            # 畫面上真的是哪一級（演出換圖那刻才跟上 level）
var _glow: Tween
var _show_tw: Tween              # 演出主補間（level_up / deflate）
var _flash_tw: Tween             # 演出的閃白
var _wobble_tw: Tween            # 消風的搖晃（跟主補間平行，長度跨好幾段）
var _side_tw: Tween              # 大演出旁邊排的事（雲鼓起來、丟舊配件、收布幕）：跟 _show_tw 一起收
var _equip_tw: Tween             # 戴配件的排程（一件接一件噗、落地放火花、點頭）
var _pose_x := 0.0               # 演出姿勢算出來的 x（還沒扣掉搖晃的往左補償）
var _pos_owned := false          # 氣球飛行中：位置整個歸演出管（被蛋頂起來、破殼小跳都不動她，只記狀態）
var _pending_transform: Array = []   # 按了「穿上」、等著變身的換裝（Juice.outfit_diff 的項目）
var _egg_watch := 0.0            # 滑鼠在蛋上：低頭盯著蛋看幾度（0 = 沒在看）；被蛋頂一下之後回到這個角度
var _startle_ms := -100000       # 上次被一直抖的蛋嚇一跳（Time 毫秒）：滑鼠進進出出不要一直跳
var _tint_before := Color.WHITE  # 換皮膚前的顏色：變身時一直用它，擺姿勢那刻才閃成新的
var _pending_feast := {}         # 按了「合成」、等著演的吞下去再生出來（request_feast 的參數）
var _feast := {}                 # 正在演的那場：{p, rarity, color, ready, release, gulps, swell, lift, magic, released}
var _breath: Tween
var _touch_at := Vector2.ZERO    # touch(): the last click on her (window coordinates)
var _touch_ms := -100000
var _lift: Tween
var _chomp: Tween
var _toss: Tween
var _coin: Sprite2D
var _coin_layer: Node2D          # x 鏡射：硬幣座標照原圖（面向右）寫，這層翻成跟 flip_h 的雞同向
var _eat_style := "bounce"
var _coins_per_bite := 1         # bounce 每口幾枚硬幣（金幣雨獎品 = 3）
var _skin_tint := Color.WHITE    # 皮膚 placeholder：常駐染色
var _skin_glow := false          # 皮膚要不要常駐金光（鎏金母雞）
var _pool: Array[Sprite2D] = []  # bounce 用的硬幣池（每口一枚、各飛各的）
var _pool_tweens := {}           # Sprite2D → Tween
var _flying := 0
var _coin_u := {}                # Sprite2D → 飛行進度 0–1（rig：判斷「下一枚已經快到、嘴先別閉」用）
var _coin_rng := RandomNumberGenerator.new()   # 硬幣路線的亂數（Juice coins 的 seed 固定時，審片錄出來每次一樣）
var _coin_seed := -1             # 上次套用的 seed（-1 = 還沒套過）
var _coin_serial := 0            # 這個 seed 之下第幾枚
var _meal_coins := 0             # 這一餐（開始吃到回 idle）已經飛了幾枚：第二枚起算「好幾枚」
var _last_gap := 1.0             # 最近一口的間隔：吞的動畫要壓進這個時間
var _rig: HenRig                 # 切件骨架（有 rig/ 素材才有）
const BEDTIME_FILE := "bedtime.png"   # 角色包裡蓋被子睡覺的那張（bedtime_texture）
var _char_dir := ""              # 粉絲角色包資料夾（assets/sprites/characters/<id>/；"" = 雞）：rig 與 texture_for 先找這裡、缺檔退回雞
var _mouth_coin: Sprite2D        # rig 模式：已經進嘴、等閉嘴才收掉的那枚
var _use_rig := false
var _legacy_frames := false       # sprite_frames 是載了舊整張 sprite sheet 的那份（_ensure_frames；rig 模式不載）
var _feather := Color(0, 0, 0, 0)   # 羽毛換色（set_feather；a = 0 = 白的）：只染雞自己，粉絲角色包不染
var _walk_hidden := false         # 正走去別的窩（set_walk_hidden）：rig 先不畫
var _walk_ok := true              # 有走路圖（雞一律 true、由 Main 看 hen_walk；角色包看 walk.json + walk_lv1..4.png；_build_rig 算）

@onready var queue: CoinQueue = $CoinQueue


func _ready() -> void:
	centered = false
	offset = Vector2(-CELL / 2.0, -CELL)
	flip_h = true   # 雞面向左（螢幕中央）；格子以 x=0 對稱，hit_rect/head_point 不受影響
	scale = Vector2.ONE * BASE_SCALE
	home = position
	_coin_layer = Node2D.new()
	_coin_layer.scale = Vector2(-K, K)   # 鏡射 + 64 px 格座標 → 貼圖座標
	add_child(_coin_layer)
	_coin = Sprite2D.new()
	_coin.hframes = 4
	_coin.scale = Vector2.ONE * COIN_SCALE
	_coin.visible = false
	_coin_layer.add_child(_coin)
	animation_finished.connect(_on_anim_finished)
	frame_changed.connect(_on_frame_changed)
	queue.bite.connect(_on_bite)
	queue.drained.connect(_on_drained)


func setup(c: AppConfig) -> void:
	cfg = c
	queue.eat_base_sec = c.eat_base_sec
	queue.burst_drain_sec = c.burst_drain_sec
	if c.character != "":
		_char_dir = c.characters_dir + c.character + "/"   # --character=<id>：一開始就是這個角色（Main 的 _apply_equipment 也會尊重它）
		print("[hen] 角色包預覽：%s" % _char_dir)
	_build_rig()   # 先建 rig（2026-12-17 perf-lag-fix）：rig 成了就不載 13 張舊 sprite sheet（每隻約 17 MB，rig 模式一張都不畫）
	# 吃法：config hen.eat_style 是預設；收藏庫裝了吃法就由 Main 再呼叫 set_eat_style 覆蓋。
	set_eat_style(c.eat_style)
	_coin.texture = texture_for("coin_4.png")
	for i in COIN_POOL:
		var pooled := Sprite2D.new()
		pooled.texture = _coin.texture
		pooled.hframes = 4
		pooled.scale = Vector2.ONE * COIN_SCALE
		pooled.visible = false
		_coin_layer.add_child(pooled)
		_pool.append(pooled)
	print("[hen] rig=%s sheets: sit=%s fat=%s eat=%s nest_lay=%s sit_eat=%s sit_peck=%s sit_lay=%s" % [
		_use_rig, _has("sit"), _has("fat"), _eat_style, _has("nest_lay"), _has("sit_eat"), _has("sit_peck"), _has("sit_lay")])
	_to_idle()


## 建切件骨架：先試角色包（_char_dir），不齊就警告並退回雞的 rig/；雞的也沒有才退回 sprite sheet（舊路徑）。
func _build_rig() -> void:
	if _rig:
		_rig.queue_free()
		_rig = null
	_use_rig = false
	for dir in [_char_dir, cfg.hen_dir]:
		if dir == "":
			continue
		var rig := HenRig.new()
		add_child(rig)
		if rig.setup(self, dir, CELL):
			_rig = rig
			_use_rig = true
			break
		rig.queue_free()
		if dir == _char_dir:
			push_warning("角色包 %s 不齊（要 rig/body_1..4、head_1..4、anchors.json），改用雞" % dir)
			_char_dir = ""
	_ensure_frames()
	move_child(_coin_layer, -1)   # 硬幣畫在 rig 前面
	_apply_feather()
	if _rig and _walk_hidden:
		_rig.visible = false
	_scales = SCALES_FAT if _has_shape() else SCALES_LEGACY
	_walk_ok = _char_dir == "" or HenWalkSwap.has_art(_char_dir, true)


## 執行期換角色（收藏庫裝備／卸下粉絲角色）：只重建 HenRig，Hen 本身（縮放補間、被蛋頂起、金光、硬幣池）都留著。
## dir = "" 回到雞。舊 rig 上跑的補間跟它一起死，所以先把飛行中的硬幣收掉；正在生蛋還沒生出來就先生出來；然後照目前狀態把新 rig 擺好。
## 配件不會自動帶過去：Main._apply_equipment 換完角色會再 set_accessory。
func set_character(dir: String) -> void:
	if dir == _char_dir:
		return
	print("[hen] 角色 %s → %s" % ["雞" if _char_dir == "" else _char_dir, "雞" if dir == "" else dir])
	_abort_show()   # 演到一半：姿勢對齊目前那一級，換好 rig 再由 _to_idle → _try_pending 接著演
	_pending_transform.clear()   # 換角色：Main 直接把衣服套上新 rig，不演變身
	queue.release("transform_pending")
	_cancel_toss()
	_stop_breath()
	if state == "nest_lay" and not _egg_spawned:
		_spawn_from_nest()
	_char_dir = dir
	_build_rig()
	if state == "sleep":
		if _use_rig:
			_rig.set_level(_shown_level)
			_rig.set_sleep(true)
	else:
		_to_idle()
	if state not in SHOWS:
		_set_glow(_shown_level == _scales.size() or _skin_glow)


## 目前的角色包資料夾（"" = 雞）。
func character_dir() -> String:
	return _char_dir


## 待機畫面蓋被子睡覺的那張圖（2026-12-14 David：每隻寵物睡自己的）：角色包自己的 bedtime.png（256 格、面向右、被子底邊在
## 第 BED_BOTTOM 列，同 hen_bedtime.png；tools/bedtime_key.py）；雞、或角色包沒畫（粉絲包可省）= 雞的 hen_bedtime.png。缺圖回 null。
func bedtime_texture() -> Texture2D:
	if _char_dir != "" and CustomPets.exists(_char_dir + BEDTIME_FILE):
		return CustomPets.load_tex(_char_dir + BEDTIME_FILE)
	return texture_for("hen_bedtime.png", false)


## 被子裡那隻要不要染羽毛色：只有雞自己（同 feather()）。寵物（小馬、白兔、章魚…）睡著也是原本的顏色。
func bedtime_tinted() -> bool:
	return _char_dir == ""


## 照用量換位置、她正走去別的窩（HenWalkSwap 那個視窗在畫她）：窩裡這隻先不畫。只藏 rig——硬幣、連吃、泡泡照常，吃的不會停。
func set_walk_hidden(on: bool) -> void:
	_walk_hidden = on
	if on:
		_alive_cancel()
	if _rig:
		_rig.visible = not on


func walk_hidden() -> bool:
	return _walk_hidden


## 走路圖在哪個資料夾、是不是角色包的檔名（HenWalkSwap.load_art 的兩個參數）：雞 = cfg.hen_dir 的 hen_walk*，角色包 = 自己資料夾的 walk*。
func walk_art_dir() -> String:
	return _char_dir if _char_dir != "" else cfg.hen_dir


func walk_art_pack() -> bool:
	return _char_dir != ""


## 現在能不能演「走去別的窩」：是雞、或有走路圖的角色包（walk.json + walk_lv1..4.png：小馬、白兔、章魚；沒有的照舊整排滑）、
## 有切件骨架、看得到、醒著、沒在消風／變身／合成、沒被氣球帶著飛。
## 正在變胖（level_up）可以：% 一更新就會換位置，常常剛好在變胖——rig 藏著照演，走的那隻用演出前那一級。
## 不行的話 Main 退回整排視窗滑過去。
func can_walk() -> bool:
	return _use_rig and _walk_ok and visible and not _walk_hidden and state != "sleep" and not _pos_owned \
		and (state not in SHOWS or state == "level_up")


## 換吃法（config 預設或收藏庫裝備）：peck_coin 是獎品動畫，缺圖就退回 bounce；不認得的也退回 bounce。
## 吃到一半換：把飛行中的硬幣收掉、回 idle，佇列裡剩下的口照新吃法吃。
func set_eat_style(style: String, coins_per_bite := 1) -> void:
	var resolved := _resolve_eat_style(style)
	var per_bite := clampi(coins_per_bite, 1, 6)
	if resolved != _eat_style or per_bite != _coins_per_bite:
		print("[hen] 吃法 %s ×%d → %s ×%d" % [_eat_style, _coins_per_bite, resolved, per_bite])
	_eat_style = resolved
	_eat_anim = "peck_coin" if _eat_style == "peck_coin" else _anim("eat")
	_coins_per_bite = per_bite
	if state == "eat":
		_cancel_toss()
		_to_idle()


func _resolve_eat_style(style: String) -> String:
	if _use_rig and style != "bounce":
		return "bounce"   # rig 模式只有 bounce（peck_coin 是整張 sheet 的獎品動畫，之後改成 rig 動作）
	if style == "peck_coin" and not _has("peck_coin"):
		return "bounce"
	if style not in ["bounce", "peck_coin", "classic"]:
		push_warning("eat_style 不認得：%s，改用 bounce" % style)
		return "bounce"
	return style


## 皮膚 placeholder：染色 + 可選常駐金光（Lv4 本來就有金光，兩者取或）。tint = 白就是沒皮膚。
## 羽毛換色（a = 0 換回白的）：rig 的著色器只換白羽毛，雞冠、喙、尾巴、外框、配件都不動。換角色包時自己重套（角色包不染）。
func set_feather(c: Color) -> void:
	_feather = c
	_apply_feather()


func feather() -> Color:
	return _feather if _char_dir == "" else Color(0, 0, 0, 0)


func _apply_feather() -> void:
	if _rig:
		_rig.set_feather(feather())


## 噴出來的羽毛（消風、變身）：換了色就用羽毛色，不然照皮膚色。
func _puff_tint() -> Color:
	var f := feather()
	return f if f.a > 0.0 else _skin_tint


func set_skin(tint: Color, glow: bool) -> void:
	if not transform_busy():
		_tint_before = _skin_tint
	_skin_tint = tint
	_skin_glow = glow
	if state not in SHOWS and not transform_busy():   # 演出中、等變身時由演出收尾套上（變身擺姿勢那刻閃一下換色）
		_set_glow(_shown_level == _scales.size() or _skin_glow)


## 配件（帽 / 臉 / 領）：只有切件骨架畫得出來，sheet 模式默默忽略（配件是 rig 之後才有的獎品）。tex = null 拆掉。placement 見 HenRig.set_accessory。
func set_accessory(slot: String, tex: Texture2D, placement := {}) -> void:
	if _use_rig:
		_rig.set_accessory(slot, tex, placement)


func has_rig() -> bool:
	return _use_rig


## 有 flash_image 的配件（雷射眼）短暫換成發射圖：咬一口（_on_bite）與點雞（Main._on_press）時叫。
## sec > 0：這次閃 sec 秒（點雞：跟雷射音效一樣長）；不給 = 配件自己的 flash_sec（咬一口那一下）。
func flash_accessories(sec := -1.0) -> bool:
	return _rig.flash_accessories(sec) if _use_rig else false


## 窩座（腳底中心，World 座標）：雞常駐這裡；有蛋時站在 home 上方 egg_lift。
func set_home(seat: Vector2) -> void:
	home = seat
	position = _rest_pos()


## 窩裡有蛋 → 被頂起來；蛋拿掉 → 掉回窩座。animate=false 用在啟動快照（蛋本來就在，直接站在上面）。
func set_lifted(on: bool, animate := true) -> void:
	if on == lifted and not (_lift and _lift.is_running()):
		return
	lifted = on
	_kill_lift()
	if not on:
		_end_ride()
	if _pos_owned:
		return   # 氣球在天上：落地點會照新的 lifted 重算
	var target := _rest_pos()
	if not animate:
		position = target
		return
	_lift = create_tween()
	if on:
		_lift.tween_property(self, "position:y", target.y, LIFT_SEC).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		_lift.tween_property(self, "position:y", target.y, DROP_SEC).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


## 破殼時小跳一下（殼頂要往上飛），落回目前的站位。
func hop() -> void:
	if _pos_owned:
		return
	_kill_lift()
	var base := _rest_pos()
	_lift = create_tween()
	_lift.tween_property(self, "position:y", base.y - HOP_H, HOP_SEC * 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_lift.tween_property(self, "position:y", base.y, HOP_SEC * 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## 開到好東西（獎品卡翻面，傳說、神話）：開心地跳起來（最多 px，頭上空間不夠就跳低一點）、抬喙點頭。
## 在演別的、睡著、被氣球帶著飛、藏著（待機畫面）就不跳。
func cheer(px: float) -> void:
	if state in SHOWS or state == "sleep" or _pos_owned or not is_visible_in_tree():
		return
	var h := _hop_room(px)
	if h >= 2.0:
		_kill_lift()
		var base := _rest_pos()
		_lift = create_tween()
		_lift.tween_property(self, "position:y", base.y - h, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_lift.tween_property(self, "position:y", base.y, 0.34).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	if _use_rig:
		_rig.proud_bob(12.0, 0.5, 0.05)


func _rest_pos() -> Vector2:
	return _rest_pos_for(_shown_level)


## 某一級的坐點（腳底中心，World 座標）：每級的坐姿修正；被蛋頂著時四級都在蛋尖上。
func _rest_pos_for(lv: int) -> Vector2:
	var i := clampi(lv, 1, SEAT_ADJ_FAT.size()) - 1
	var dx: float = SEAT_ADJ_X_FAT[i] if _has_shape() else 0.0
	if lifted:
		return home + Vector2(dx, -egg_lift)
	var pack_dy: float = _rig.seat_dy_of(lv) if _use_rig else 0.0   # 角色包這一級自己的坐高（anchors.json "seat_dy"）
	return home + Vector2(dx, (SEAT_ADJ_FAT[i] if _has_shape() else 0.0) + pack_dy)


func _kill_lift() -> void:
	if _lift:
		_lift.kill()
		_lift = null


## 地面（窩座）在雞本地座標的 y：被頂著時腳離地 egg_lift、抬高時腳在地面上，硬幣要落在窩緣而不是半空或雞肚子裡。
func _ground_local_y() -> float:
	return (home.y - _rest_pos().y) / (scale.y * K)


## 角色包 → 正式圖 → 佔位圖，哪裡有就用哪裡的。Main 也用這個拿蛋、窩的貼圖（角色包有自己的蛋就換蛋，沒有的照用雞的）。required=false 時缺檔安靜回 null。
func texture_for(file_name: String, required := true) -> Texture2D:
	for d in [_char_dir, cfg.hen_dir, cfg.placeholder_dir]:
		if d != "" and CustomPets.exists(d + file_name):   # res:// = ResourceLoader; a player's custom pack = its runtime textures (nest.png, nest_front.png)
			return CustomPets.load_tex(d + file_name)
	if required:
		push_error("找不到貼圖：%s（先跑 python tools/make_placeholder_sheet.py）" % file_name)
	return null


## 本節點（AnimatedSprite2D）要的 SpriteFrames：rig 模式只要空動畫 "blank"（_blank_frames，不載任何圖）；
## 沒有 rig（雞的 rig/ 也不齊）才載舊的整張 sprite sheet（_build_frames）。執行期換角色 rig 掉了也照這個補載。
func _ensure_frames() -> void:
	if _use_rig:
		if sprite_frames == null:
			sprite_frames = _blank_frames()
		return
	if not _legacy_frames:
		sprite_frames = _build_frames()
		_legacy_frames = true
		if _eat_style != "":
			_eat_anim = "peck_coin" if _eat_style == "peck_coin" else _anim("eat")   # 坐姿圖這時才有：吃的動畫照新的圖重挑


## 只有 "blank" 的 SpriteFrames（rig 模式）。
static func _blank_frames() -> SpriteFrames:
	var sf := SpriteFrames.new()
	sf.remove_animation("default")
	sf.add_animation("blank")
	return sf


## 載了舊的整張 sprite sheet 沒（測試看：rig 模式不該載）。
func legacy_frames_loaded() -> bool:
	return _legacy_frames


func _build_frames() -> SpriteFrames:
	var sf := SpriteFrames.new()
	sf.remove_animation("default")
	sf.add_animation("blank")   # rig 模式時本節點停在這個空動畫，什麼都不畫
	for anim_name: String in SPEC:
		var n: int = SPEC[anim_name]
		var tex := texture_for("hen_%s_%d.png" % [anim_name, n], anim_name in FIRST_BATCH)
		sf.add_animation(anim_name)
		sf.set_animation_speed(anim_name, FPS[anim_name])
		sf.set_animation_loop(anim_name, LOOPS.get(anim_name, false))
		if tex == null:
			continue
		for i in n:
			var at := AtlasTexture.new()
			at.atlas = tex
			at.region = Rect2(i * CELL, 0, CELL, CELL)
			sf.add_frame(anim_name, at)
	return sf


func _has(anim_name: String) -> bool:
	return sprite_frames != null and sprite_frames.has_animation(anim_name) and sprite_frames.get_frame_count(anim_name) > 0


## 站姿動畫名 → 有坐姿版就回坐姿版（第四批），否則原名。
func _anim(base: String) -> String:
	var twin: String = SIT_TWIN.get(base, "")
	return twin if twin != "" and _has(twin) else base


## 肥度外形圖：坐姿 hen_sit_4 優先，缺檔退站姿 hen_fat_4；兩張都沒有回傳空字串（全靠 scale）。
func _shape_anim() -> String:
	if _has("sit"):
		return "sit"
	return "fat" if _has("fat") else ""


func _has_shape() -> bool:
	return _use_rig or _shape_anim() != ""


## 整格的框（World 座標，已含肥度 scale）：擺東西、特效用；滑鼠看 hit_areas（照她的外形）。
func hit_rect() -> Rect2:
	var s := scale * (_rig.size_now() if _use_rig else 1.0)   # 角色包這一級整隻放大（anchors.json "scale"，白兔）：格子繞腳底中心一起放大
	return Rect2(position + offset * s, Vector2(CELL, CELL) * s).abs()   # 變身轉圈時 scale.x 會是負的


## What of her takes the mouse (window coordinates): her shape; a pet drawn from a sprite sheet: the whole cell.
func hit_areas() -> Array[PackedVector2Array]:
	if not visible:
		return []
	var out: Array[PackedVector2Array] = []
	if _use_rig:
		out = _rig.hit_areas()
	else:
		out.append((get_parent() as Node2D).global_transform * PetShape.box(hit_rect()))
	if Time.get_ticks_msec() - _touch_ms < TOUCH_SEC * 1000.0:
		out.append(PetShape.box(Rect2(_touch_at, Vector2.ZERO).grow(TOUCH_PX)))
	return out


## She was clicked here (window coordinates). She may move her head away under a mouse that goes on clicking (a combo, a
## double click): for TOUCH_SEC the spot still counts as her, or the next click would go to the app below.
func touch(win_point: Vector2) -> void:
	_touch_at = win_point
	_touch_ms = Time.get_ticks_msec()


## 頭頂位置（World 座標），給計數器與「+1」浮字定位。
func head_point() -> Vector2:
	var r := hit_rect()
	return Vector2(r.get_center().x, r.position.y)


func is_ball() -> bool:
	return _has_shape() and _shown_level >= BALL_LEVEL


## 畫面上現在是哪一級（演出換圖之前會比 level 慢）。
func shown_level() -> int:
	return _shown_level


# ---------------------------------------------------------------- events

## 快照（啟動、session % 第一筆）：直接定在這一級，不演；演到一半的收掉、還沒演的消風作廢。
func on_snapshot(lv: int, _progress: float) -> void:
	_abort_show()
	_pending_deflates = 0
	_snap_level(lv)
	_note_level()
	if not _pending_feast.is_empty():
		_try_pending.call_deferred()   # 合成的材料還浮在合成格上等她


func on_tick(_sessions: int) -> void:
	if state != "idle":
		return
	if is_ball():
		_chomp_once(0.25)   # 球形沒有啄地圖，抖一下就好
		return
	_set_state("peck")
	if _use_rig:
		_rig.peck(0.4, _to_idle)
		return
	_restart(_anim("peck"))


func on_count(n: int, _total: int) -> void:
	queue.feed(n)


## 目標等級變了：只記下來，等雞閒著由 _try_pending 演（往上 = 變胖演出，一次一級；往下 = 消風演出）。
## 延後一格才看：同一格裡 Main 會先發 deflate 再發 fatness，消風開演時就讀得到目標（不然會先縮回舊尺寸再一口氣跳小）。
func on_fatness(lv: int, _progress: float) -> void:
	lv = clampi(lv, 1, _scales.size())
	if lv < _shown_level and _pending_deflates == 0 and state != "deflate":
		_pending_deflates += 1   # 往下卻沒有 deflate（後端直接報小一級）：一律當消風演
	level = lv
	_note_level()
	_try_pending.call_deferred()


## Steam stat (Telemetry): this pet got to Lv4 (a flag per player; free after the first time).
func _note_level() -> void:
	if level >= 4:
		Telemetry.record_milestone(Telemetry.REACHED_LV4)


func on_deflate(_deflate_total: int) -> void:
	_pending_deflates += 1
	bond("reset")   # friendship: you got through a limit reset together (once a day)
	_try_pending.call_deferred()


func on_egg() -> void:
	_egg_pending = true
	_try_pending()


func on_offline() -> void:
	set_nap("offline", true)


func on_online() -> void:
	set_nap("offline", false)


## 睡覺的理由（2026-11-16）：offline（事件來源斷線）、limit（Claude 額度用完，AutoContinue）。
## 有任一個就睡、全部解除才醒——斷線恢復不會把等額度重置的雞叫醒，反過來也一樣。
func set_nap(reason: String, on: bool) -> void:
	if on:
		var was := not _naps.is_empty()
		_naps[reason] = true
		if not was:
			_fall_asleep()
		return
	if not _naps.erase(reason) or not _naps.is_empty():
		return
	queue.release("sleep")
	if state == "sleep":
		_to_idle()


func napping() -> bool:
	return not _naps.is_empty()


func _fall_asleep() -> void:
	# 坐窩中離線：直接睡；蛋還沒生出來就留在待播，上線再演（演到一半的變胖／消風也是：醒來 _to_idle 接著演）
	_abort_show()
	_feast_drop_pending()   # 合成還沒開演：不等她醒，卡片直接出來
	queue.hold("sleep")   # 睡著不吃：積的口醒來再吃
	_set_state("sleep")
	speed_scale = 1.0
	if _use_rig:
		_cancel_toss()
		_stop_breath()
		_rig.set_sleep(true)
		return
	_restart("sleep")


# ---------------------------------------------------------------- internals

func _on_bite(interval: float, remaining: int) -> void:
	_eat_is_nibble = queue.last_bite_was_nibble()   # 想事情慢慢啄的那口：點點泡泡不噗
	if state in ["lay_egg", "nest_lay"] or state in SHOWS:
		return  # 演出中不打斷；佇列會繼續倒數，之後的口數照吃（這幾口沒有硬幣，「+1」照飄；5 秒的大演出會先 hold 住佇列，一口都不掉）
	flash_accessories()
	_set_state("eat")
	if is_ball() and not _use_rig:   # rig 的 Lv4 有張嘴的頭，四級都照常吃硬幣（2026-09-21 Daniel：800 的胖雞 +1 卻沒硬幣）
		_chomp_once(minf(interval, 0.35))
		return
	_stop_breath()
	match _eat_style:
		"peck_coin":
			_eat_peck_coin(interval)
		"bounce":
			_eat_bounce(interval, remaining)
		_:
			_play_eat(interval, 0)


## 播吃幣動畫（從 first_frame 起），長度壓進 budget 秒內（尖峰快轉）。
func _play_eat(budget: float, first_frame: int) -> void:
	_coin.visible = false
	var n: int = SPEC[_eat_anim] - first_frame
	var anim_len: float = n / FPS[_eat_anim]
	speed_scale = maxf(1.0, anim_len / maxf(budget, 0.05))
	_restart(_eat_anim)
	if first_frame > 0:
		set_frame_and_progress(first_frame, 0.0)


## 獎品吃法：丟到腳邊、啄起來。口與口間隔夠長才丟，否則直接啄。
func _eat_peck_coin(interval: float) -> void:
	var toss_sec := minf(interval * 0.35, COIN_TOSS_MAX_SEC)
	if toss_sec < COIN_TOSS_MIN_SEC:
		_play_eat(interval, 0)
		return
	pause()
	_toss_coin(toss_sec, interval - toss_sec)


## 硬幣從嘴前方（桌面左側）拋成拋物線落到腳前（雞的本地座標，跟著 scale），落地那格剛好接上 peck_coin 第 1 格畫的硬幣。
func _toss_coin(sec: float, budget_after: float) -> void:
	if _toss:
		_toss.kill()
	_coin.position = Vector2(_from_x(COIN_FROM.x), COIN_FROM.y)
	_coin.frame = 0
	_coin.visible = true
	_toss = create_tween()
	_toss.tween_property(_coin, "position:x", COIN_LAND.x, sec)
	_toss.parallel().tween_method(_coin_arc_y, 0.0, 1.0, sec)
	_toss.parallel().tween_method(_coin_spin, 0.0, 1.0, sec)
	_toss.tween_callback(_play_eat.bind(budget_after, 0))


func _coin_arc_y(t: float) -> void:
	var y := lerpf(COIN_FROM.y, COIN_LAND.y, t) - COIN_ARC * 4.0 * t * (1.0 - t)
	_coin.position.y = y


func _coin_spin(t: float) -> void:
	_coin.frame = int(t * 8.0) % 4


## 預設吃法：每口丟一枚硬幣，從右邊飛來、在地上隨機一點彈一下、直直進嘴。硬幣各飛各的（0.4–0.65 秒），
## 與口的間隔無關——快吃時就是一串硬幣接連飛進來。雞：沒在吞的時候停在 eat 第 1 格看著、硬幣快到就張嘴（第 2 格），
## 每枚到嘴那刻從第 3 格（嘴裡有幣）播到吞完；下一枚先到就重新從第 3 格播。
## 只有一枚（佇列空了、這一餐的第一枚、不是金幣雨）照舊；好幾枚一起來，每枚自己抽遠近、進場、彈幾次（Juice coins，_coin_plan）。
func _eat_bounce(interval: float, remaining := 0) -> void:
	_last_gap = interval
	if _use_rig:
		pass   # 雞停在 idle 外形，硬幣快到時 rig 抬喙、到嘴時 rig 吞
	elif animation != _eat_anim:
		_restart(_eat_anim)
		set_frame_and_progress(0, 0.0)
		pause()
	elif not is_playing():
		set_frame_and_progress(0, 0.0)   # 上一枚吞完停在最後一格：回到看著的姿勢
	var p := Juice.preset(cfg, "coins")
	_seed_coins(p)
	var lively := not bool(p.get("off", false))
	for i in _coins_per_bite:   # 金幣雨獎品：一口多枚，各自隨機路徑、同時起飛
		_launch_bounce_coin(lively and (remaining > 0 or _meal_coins > 0 or _coins_per_bite > 1), p)


func _launch_bounce_coin(crowd := false, p: Dictionary = {}) -> void:
	var c := _take_coin()
	if c == null:
		return   # 池子用光（極端尖峰）：這枚不畫
	if _pool_tweens.has(c):
		_pool_tweens[c].kill()   # 上一輪在嘴裡壓扁的補間可能還沒跑完
	var plan := _coin_plan(crowd, p)
	c.position = plan.pts[0]
	c.scale = Vector2.ONE * COIN_SCALE * float(plan.d0)
	c.frame = 0
	c.z_index = 2 if _use_rig else 0   # 頭 z 1、頸飾前層 z 2 的前面（硬幣層在 rig 後面加，同 z 也畫在上面）；帽子、墨鏡（z 3）還是在硬幣前面
	c.visible = true
	_meal_coins += 1
	_flying += 1
	_coin_u[c] = 0.0
	_sort_coin(c, float(plan.d0))
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void: _fly_step(c, plan, t), 0.0, 1.0, float(plan.flight))
	tw.tween_callback(_coin_arrived.bind(c))
	_pool_tweens[c] = tw


## Juice coins 的 seed 變了才重設亂數（0 = 每次隨機）：審片固定 seed，錄出來每次一樣。
## 固定 seed 時每枚用 hash([seed, 第幾枚]) 重設：前面幾枚抽了幾次亂數都不影響這枚，改一個數字其他硬幣的路線照舊。
func _seed_coins(p: Dictionary) -> void:
	var sd := int(p.get("seed", 0))
	if sd == _coin_seed:
		return
	_coin_seed = sd
	_coin_serial = 0
	if sd == 0:
		_coin_rng.randomize()


## 一枚硬幣的飛行計畫（格內座標，原圖面向右：x 正 = 嘴前方，y 往下為正）：
##   pts = 起點＋各彈點（固定不動）、arcs = 每段的弧高（最後一段飛向「現在」的嘴）、ts = 各彈點的飛行進度、
##   d0 = 起飛時的遠近（1 = 原本大小）、ease = 變回原本大小的快慢、entry_u = 最後一段飛到通道口佔幾成、spin、flight（秒）。
## crowd = false：只有一枚，照 David 看過的飛法（2026-09-13 起的數字，一個都不動）。
## crowd = true（好幾枚，Juice coins）：遠近、進場高度與角度、彈 0／1／2 次，速度範圍放寬（flight_sec），彈兩次的又高又慢。
func _coin_plan(crowd: bool, p: Dictionary) -> Dictionary:
	var r := _coin_rng
	if _coin_seed != 0 and _coin_seed != -1:
		r.seed = hash([_coin_seed, _coin_serial])
	_coin_serial += 1
	var beak := _beak_point()
	var channel := _use_rig and _rig.has_mouth_entry()
	var target := _rig.mouth_entry_point() if channel else beak   # 最後一段先飛到哪：有通道 = 通道口
	var hit_min := maxf(BOUNCE_X_MIN, target.x + 4.0) if channel else BOUNCE_X_MIN   # 彈點要在通道口前面，x 才會一路遞減
	var ground := _ground_local_y()
	var x0 := _from_x(BOUNCE_FROM_X)
	var plan := {"d0": 1.0, "ease": 1.0, "entry_u": ENTRY_U,
		"spin": r.randf_range(4.0, 14.0) * (1.0 if r.randf() < 0.5 else -1.0)}
	if not crowd:
		var from := Vector2(x0, r.randf_range(-75.0, -15.0))
		var hit := Vector2(maxf(r.randf_range(BOUNCE_X_MIN, BOUNCE_X_MAX), hit_min), ground)
		var arc_a := r.randf_range(6.0, 40.0)
		var arc_b := minf(arc_a * r.randf_range(0.3, 0.8), BOUNCE_ARC_B_MAX)   # 第二跳矮一截；封頂：硬幣畫在頭後面，弧太高會從眼睛高度鑽進去
		plan.merge({"pts": [from, hit], "arcs": [arc_a, arc_b],
			"ts": [clampf((from.x - hit.x) / (from.x - beak.x), 0.3, 0.85)],   # 依水平距離分配時間，速度才均勻
			"flight": r.randf_range(FLIGHT_MIN_SEC, FLIGHT_MAX_SEC)})
		return plan
	var rest := _rest_pos()   # 跳一下、被頂一下都會動到 position：視窗邊界照坐好的位置算（World 左上角 = 視窗左上角）
	var px := 1.0 / (K * scale.y)   # World px → 格
	# 遠近：對數均勻（近、遠一樣常見）
	var dr := _pair(p.get("depth", [1.0, 1.0]))
	var d0 := exp(r.randf_range(log(dr.x), log(dr.y)))
	var big := COIN_R * maxf(d0, 1.0)   # 這枚飛的時候最大的半徑（格）
	plan.d0 = d0
	plan.ease = float(p.get("depth_ease", 1.0))
	# 速度：flight_sec 範圍裡挑（2026-10-20 David：比只有一枚時寬，有快有慢才不無聊）；w 0 = 最快那頭、1 = 最慢那頭，近的偏快、遠的偏慢。
	# （同一天試過「大多慢慢飛、偶爾一枚快的」，David：慢慢飄不像地球上的物理，退回這個）
	var w := lerpf(r.randf(), (1.0 - _depth_side(d0, dr)) * 0.5, 0.6)
	var fr := _pair(p.get("flight_sec", [FLIGHT_MIN_SEC, FLIGHT_MAX_SEC]))
	plan.flight = lerpf(fr.x, fr.y, w)
	# 起點在視窗左緣外面一整枚（大的不會第一格就冒出半個）；高度從視窗頂下 entry_top_px 到地面上 entry_low_px，
	# top 已經扣掉硬幣半徑與 TOP_MARGIN，弧頂也照它
	x0 = rest.x / (K * absf(scale.x)) + big + px
	var top := -rest.y * px + big + TOP_MARGIN * px
	var y_hi := ground - float(p.get("entry_low_px", 30.0)) * px
	var y_lo := minf(top + float(p.get("entry_top_px", 40.0)) * px, y_hi)
	# 彈點在嘴前面（頭往前啄 +3 格也還在前面）；第一次落地再到身體最前面之外，遠的小硬幣才不會從臉上、肚子上滑下來
	hit_min = maxf(hit_min, beak.x + 6.0)
	var box := _rig.body_box(_shown_level) if _use_rig else Rect2(-CELL * 0.4, -CELL * 0.8, CELL * 0.8, CELL * 0.8)
	var land_min := maxf(hit_min, -box.position.x / K + 4.0)
	var none := float(p.get("bounce0_chance", 0.0))
	var twice := float(p.get("bounce2_chance", 0.0))
	var roll := r.randf()
	if roll < none:
		# 不彈：從嘴的高度附近拋，進嘴（通道口）時往下 swish_deg 度——從上面陡陡地下來會砸在上喙
		var from := Vector2(x0, r.randf_range(clampf(target.y - SWISH_ABOVE, y_lo, y_hi), y_hi))
		var sw := _pair(p.get("swish_deg", [0.0, 20.0]))
		var dx := from.x - target.x
		var a := (dx * tan(deg_to_rad(r.randf_range(sw.x, sw.y))) + from.y - target.y) / 4.0
		plan.merge({"pts": [from], "ts": [], "arcs": [clampf(a, ARC_MIN, maxf(_arc_cap(from.y - top, target.y - from.y), ARC_MIN))],
			"entry_u": clampf(dx / maxf(from.x - beak.x, 0.01), ENTRY_U, 0.95)}, true)   # 通道那段照距離分時間，不會慢慢爬
		return plan
	var hits: Array = []
	if roll < none + twice:
		# 彈兩次：遠的一下、高高跳一下、再照常跳進嘴（x 一路遞減）
		var h2 := r.randf_range(hit_min, maxf(minf(hit_min + 22.0, BOUNCE_X_MAX - SKIP_GAP), hit_min))
		var h1_lo := maxf(h2 + SKIP_GAP, land_min)
		var h1_hi := minf(x0 - 14.0, BOUNCE_X_MAX + SKIP_FAR)
		if h1_hi >= h1_lo:
			hits = [r.randf_range(h1_lo, h1_hi), h2]
	if hits.is_empty():
		hits = [r.randf_range(land_min, maxf(BOUNCE_X_MAX, land_min))]
	var span := maxf(x0 - beak.x, 0.01)
	var ts: Array = [clampf((x0 - float(hits[0])) / span, 0.3, 0.85)]   # 依水平距離分配時間，速度才均勻
	var skip := 0.0
	if hits.size() == 2:
		# 彈兩次又高又慢（2026-10-20 David：跟別枚一個速度很無聊）：中間那一跳高 skip_px，在空中的時間照重力算
		# （2·√(2h/g)，越高停越久，至少 skip_hang_min_sec）；進場那段、最後跳進嘴那段照水平距離，
		# 用只有一枚時的速度範圍（同一個 w）再慢 bounce2_slow 倍，各至少 HOP_MIN_SEC
		var sk := _pair(p.get("skip_px", [15.0, 36.0]))
		var skip_px := r.randf_range(sk.x, sk.y)
		skip = skip_px * px
		var hang := maxf(2.0 * sqrt(2.0 * skip_px / maxf(float(p.get("skip_gravity_px", 2400.0)), 1.0)), float(p.get("skip_hang_min_sec", 0.0)))
		var pace := lerpf(FLIGHT_MIN_SEC, FLIGHT_MAX_SEC, w) * float(p.get("bounce2_slow", 1.0)) / span   # 秒／格（水平）
		var t_in := maxf(pace * (x0 - float(hits[0])), HOP_MIN_SEC)
		var t_out := maxf(pace * (float(hits[1]) - beak.x), HOP_MIN_SEC)
		plan.flight = t_in + hang + t_out
		ts = [t_in / plan.flight, (t_in + hang) / plan.flight]
	# 彈點：遠的往上一點（地面往後退），照落地那刻的遠近
	var lift := float(p.get("depth_ground_px", 0.0)) * px
	var from := Vector2(x0, r.randf_range(y_lo, y_hi))
	var pts: Array = [from]
	for i in hits.size():
		var dep := lerpf(d0, 1.0, pow(float(ts[i]), float(plan.ease)))
		pts.append(Vector2(float(hits[i]), ground - lift * maxf(0.0, -_depth_side(dep, dr))))
	# 起飛角 → 第一段弧高：a = (dx·tanθ + dy) / 4（θ 正 = 往上拋）；弧至少 ARC_MIN、弧頂不出視窗
	var first: Vector2 = pts[1]
	var dx := maxf(from.x - first.x, 0.01)
	var dy := first.y - from.y
	var cap := maxf(_arc_cap(from.y - top, dy), ARC_MIN)
	var ang := _pair(p.get("entry_deg", [0.0, 0.0]))
	var lo_t := maxf(tan(deg_to_rad(ang.x)), (4.0 * ARC_MIN - dy) / dx)
	var hi_t := minf(tan(deg_to_rad(ang.y)), (4.0 * cap - dy) / dx)
	var a := clampf((dx * lo_t + dy) / 4.0, ARC_MIN, cap)   # 角度範圍跟這個高度擺不在一起（極少）：取最接近的
	if hi_t >= lo_t:
		a = clampf((dx * tan(r.randf_range(atan(lo_t), atan(hi_t))) + dy) / 4.0, ARC_MIN, cap)
	var arcs: Array = [a]
	if hits.size() == 2:
		arcs.append(skip)
		arcs.append(minf(skip * r.randf_range(0.3, 0.8), BOUNCE_ARC_B_MAX))
	else:
		arcs.append(minf(a * r.randf_range(0.3, 0.8), BOUNCE_ARC_B_MAX))   # 跟只有一枚時同一條規矩
	plan.merge({"pts": pts, "arcs": arcs, "ts": ts}, true)
	return plan


## 拋物線 lerp(a, b, u) − arc·4u(1−u) 的弧頂不高過 a 上方 room 格的最大弧高（dy = b.y − a.y，往下為正）。
static func _arc_cap(room: float, dy: float) -> float:
	room = maxf(room, 0.0)
	return (dy + 2.0 * room + 2.0 * sqrt(maxf(room * (dy + room), 0.0))) / 4.0


## Juice 的 [a, b] 範圍（覆寫進來的兩個數會變成 Vector2）。
static func _pair(v: Variant) -> Vector2:
	if v is Vector2:
		return v
	if v is Array and (v as Array).size() >= 2:
		return Vector2(float(v[0]), float(v[1]))
	return Vector2(float(v), float(v))


## 遠近換成 −1（最遠 dr.x）… 0（原本大小）… +1（最近 dr.y），對數比例。
static func _depth_side(d: float, dr: Vector2) -> float:
	if d >= 1.0:
		return clampf(log(d) / log(dr.y), 0.0, 1.0) if dr.y > 1.0 else 0.0
	return -clampf(log(d) / log(dr.x), 0.0, 1.0) if dr.x < 1.0 else 0.0


## 進度 t 時的遠近（倍率）：從 d0 照 t^ease 回到 1（嘴在雞的那個深度），所以每枚進嘴時都是原本大小。
static func coin_depth(plan: Dictionary, t: float) -> float:
	return lerpf(float(plan.d0), 1.0, pow(clampf(t, 0.0, 1.0), float(plan.ease)))


## 近的畫在遠的前面：同 z_index 時後面的子節點畫在上面。起飛時照遠近插進還在飛的硬幣之間（每次都這樣插，順序就一直是排好的）。
func _sort_coin(c: Sprite2D, d0: float) -> void:
	c.set_meta("depth", d0)
	_coin_layer.move_child(c, -1)
	for o in _coin_layer.get_children():
		if o != c and _coin_u.has(o) and float(o.get_meta("depth", 1.0)) > d0:
			_coin_layer.move_child(c, o.get_index())
			return


## 起點 x 是雞的本地座標、會跟著肥度 scale 放大：除回去，四級都從視窗左緣起飛（不然 Lv4 的起點在框外 54 px，前段飛行看不到）。
func _from_x(x: float) -> float:
	return x / float(_scales[clampi(_shown_level, 1, _scales.size()) - 1])


func _take_coin() -> Sprite2D:
	for c in _pool:
		if not c.visible:
			return c
	return null


## 一枚硬幣在進度 t 的位置、遠近、壓扁、旋轉；快到時讓雞張嘴。
func _fly_step(c: Sprite2D, plan: Dictionary, t: float) -> void:
	c.position = coin_point(plan, t)
	_coin_u[c] = t
	var ts: Array = plan.ts
	var squash := 1.0
	for tb in ts:   # 每次落地前後 6% 時間壓扁到 0.6
		squash = minf(squash, 1.0 - 0.4 * maxf(0.0, 1.0 - absf(t - float(tb)) / 0.06))
	var tail := SWISH_SHRINK_AT if ts.is_empty() else float(ts[-1])
	var shrink := 1.0
	if _use_rig and t > tail:   # 最後一段進嘴時縮小（rig：硬幣畫在嘴洞裡、喙後面）
		shrink = lerpf(1.0, HenRig.COIN_IN_MOUTH, clampf((t - tail) / (1.0 - tail), 0.0, 1.0))
	c.scale = Vector2(COIN_SCALE * shrink, COIN_SCALE * squash * shrink) * coin_depth(plan, t)
	c.frame = int(absf(t * float(plan.spin))) % 4
	if _use_rig and c.z_index == 2 and c.position.distance_to(_beak_point()) < COIN_BEHIND_DIST:
		c.z_index = 0   # 已經在上下喙之間：鑽到頭後面，只從嘴的洞看得到
	if t < BEAK_OPEN_AT:
		return
	if _use_rig:
		_rig.reach((t - BEAK_OPEN_AT) / (1.0 - BEAK_OPEN_AT), clampf(_last_gap, 0.15, 0.4))
	elif animation == _eat_anim and frame == 0:
		set_frame_and_progress(1, 0.0)


func _coin_arrived(c: Sprite2D) -> void:
	_pool_tweens.erase(c)
	_coin_u.erase(c)
	_flying = maxi(_flying - 1, 0)
	if state == "eat":
		Sfx.play("gulp")
	if _use_rig and state == "eat":
		# 硬幣留在嘴裡（嘴開著看得到），閉嘴那刻才收掉；上一枚還含著就先吞掉
		if _mouth_coin and _mouth_coin != c:
			_mouth_coin.visible = false
		_mouth_coin = c
		c.z_index = 0
		c.position = _beak_point()
		c.scale = Vector2.ONE * COIN_SCALE * HenRig.COIN_IN_MOUTH
		# 咬到那刻就閉嘴、收掉硬幣；後面還有硬幣在飛就不閉嘴、只咕嚕一下（尖峰時嘴要一直開著，最後一枚才閉）
		# more_coming 只算「另一枚已經過了張嘴點（BEAK_OPEN_AT）」的：那枚的 reach 下一幀就會再張嘴，閉了也是白閉。
		# 用 _flying > 0 的話，平常 0.6 秒一口、硬幣飛 0.4–0.65 秒，幾乎每口都有下一枚剛起飛 → 整餐嘴都不閉（David 2026-10-11）
		_rig.swallow(clampf(_last_gap, 0.15, 0.4), _after_swallow, _hide_mouth_coin, _coin_about_to_land())
		return
	c.visible = false
	if state != "eat":
		return
	if animation != _eat_anim:
		return
	# 從第 3 格（嘴裡有幣）吞到底，長度壓進口的間隔（尖峰快轉）
	var n: int = SPEC[_eat_anim] - 2
	speed_scale = maxf(1.0, (n / FPS[_eat_anim]) / maxf(_last_gap, 0.05))
	set_frame_and_progress(2, 0.0)
	play(_eat_anim)


## 還在飛的硬幣裡有沒有已經過了張嘴點的（真的尖峰才會有：好幾枚擠在最後一段）。
func _coin_about_to_land() -> bool:
	for u in _coin_u.values():
		if u >= BEAK_OPEN_AT:
			return true
	return false


func _hide_mouth_coin() -> void:
	if _mouth_coin:
		_mouth_coin.visible = false
		_mouth_coin = null


func _after_swallow() -> void:
	if state == "eat" and _eat_done():
		_to_idle()


## 這一餐吃完了沒：沒有硬幣在飛，而且佇列空了或被 hold 住（等著變身：積的口變身完再吃）。
func _eat_done() -> bool:
	return _flying == 0 and (queue.is_empty() or queue.held())


## 嘴裡硬幣的位置（格內座標）：rig 用 anchors 的喙尖，否則吃幣 sheet 第 3 格量的。
func _beak_point() -> Vector2:
	if _use_rig:
		return _rig.beak_point()
	return COIN_BEAK.get(_eat_anim, COIN_BEAK["eat"])


## 飛行計畫（_coin_plan）上進度 t 的位置（格內座標）：pts 之間是拋物線（弧高 arcs），最後一段從最後一個點飛向「現在」的嘴
## （頭正在點的時候硬幣也要飛到現在的嘴）。x 一路遞減（起點 > 彈點 > 嘴），硬幣不會先左再右。
## 只有一枚的計畫（一個彈點）就是原本的 bounce_point：前段 from→hit、後段 hit→嘴，算法一樣。
func coin_point(plan: Dictionary, t: float) -> Vector2:
	var pts: Array = plan.pts
	var arcs: Array = plan.arcs
	var ts: Array = plan.ts
	var t0 := 0.0
	for i in ts.size():
		var t1 := float(ts[i])
		if t < t1:
			return _arc_point(pts[i], pts[i + 1], float(arcs[i]), (t - t0) / (t1 - t0))
		t0 = t1
	var u := (t - t0) / (1.0 - t0)
	if _use_rig and _rig.has_mouth_entry():
		# David 畫的通道：先拋到通道口，再沿通道直線飛進嘴（通道在頭上挖空，硬幣畫在頭後面也看得到）
		var entry := _rig.mouth_entry_point()
		var eu := float(plan.get("entry_u", ENTRY_U))
		if u < eu:
			return _arc_point(pts[-1], entry, float(arcs[-1]), u / eu)
		return entry.lerp(_beak_point(), (u - eu) / (1.0 - eu))
	return _arc_point(pts[-1], _beak_point(), float(arcs[-1]), u)


## a→b 的拋物線上 u 的那一點：直線往上拱 arc（u = 0.5 最高）。
static func _arc_point(a: Vector2, b: Vector2, arc: float, u: float) -> Vector2:
	var p := a.lerp(b, u)
	p.y -= arc * 4.0 * u * (1.0 - u)
	return p


func _on_drained() -> void:
	# 佇列空了，但硬幣還在飛／還在吞就等它們：飛到會接吞、吞完 animation_finished 會回 idle
	var settled: bool = (not _rig.busy) if _use_rig else (not is_playing() and not (_toss and _toss.is_running()))
	if state == "eat" and _flying == 0 and settled:
		_to_idle()
	elif state in ["idle", "peck"]:
		# 已經閒著才空：最後一口之後佇列還「忙」約 1 秒（等下一口的時間），這時睡著（額度用完）會把它凍住，
		# 醒來 _to_idle 看佇列沒空就不演；等這裡空了才演積著的消風／變胖／生蛋（2026-11-19：重置後雞醒來卻一直是球）
		_try_pending()


func _on_anim_finished() -> void:
	match state:
		"peck":
			_to_idle()
		"eat":
			if _eat_done():
				_to_idle()
			else:
				pause()  # 下一口／下一枚還沒到：停在最後一格等（切回 fat 格會一閃一閃）
		"lay_egg":
			_egg_pending = false
			egg_laid.emit()
			_to_idle()
		"nest_lay":
			if not _egg_spawned:   # 保險：frame_changed 沒打到 pop 格
				_spawn_from_nest()
			_to_idle()


func _on_frame_changed() -> void:
	if state == "nest_lay" and frame >= NEST_LAY_POP_FRAME and not _egg_spawned:
		_spawn_from_nest()


func _spawn_from_nest() -> void:
	_egg_spawned = true
	_egg_pending = false
	egg_laid.emit()


## 待播演出：等佇列吃完（切段順序保證消風前的口都先吃）、雞閒著才演。順序：消風（好幾次併成一次）→ 變胖 → 生蛋。
## 畫面比目標胖（保險：消風被中斷之類）也當消風演。這裡查好手感數字再交給演出（不重查）。
func _try_pending() -> void:
	if state not in ["idle", "peck"]:
		return
	if not _pending_feast.is_empty():
		_play_feast()   # 按了「合成」：材料浮在合成格上等她，插隊
		return
	if not _pending_transform.is_empty():
		_play_transform()   # 按了「穿上」：插隊（佇列 hold 著，吃到一半的那口落地後就演）
		return
	if not queue.is_empty():
		return
	if _pending_deflates > 0 or _shown_level > level:
		_pending_deflates = 0
		var pd := Juice.preset(cfg, "deflate")
		if pd.get("style", "") == "balloon":
			if _shown_level > level:
				_play_balloon(pd)
			else:   # 已經最瘦還重置：氣球飛不起來，演 same_level 那組的「呼」
				_play_deflate(Juice.named("deflate", String(pd.get("same_level", "C"))))
		else:
			_play_deflate(pd)
	elif _shown_level < level:
		var p := Juice.preset(cfg, "level_up")
		if p.get("style", "") == "evolve":
			_play_evolve(p)
		else:
			_play_level_up(_shown_level + 1, level > _shown_level + 1, p)
	elif _egg_pending and not nest_busy:   # 窩裡有合成蛋：平常的蛋等它開掉再生（窩裡最多一顆）
		if _use_rig or _has("nest_lay") or _has("sit_lay"):
			_sit_and_lay()
		else:
			_set_state("lay_egg")
			speed_scale = 1.0
			Sfx.play("egg_squawk")
			_restart("lay_egg")


## 原地坐窩生蛋（雞本來就在窩裡）。
func _sit_and_lay() -> void:
	_egg_spawned = false
	_set_state("nest_lay")
	speed_scale = 1.0
	Sfx.play("egg_squawk")   # 用力生蛋時叫（0.86 秒），叫完 rig 的 pop（1.4 秒的 62%）才放蛋「啵」
	if _use_rig:
		_cancel_toss()
		_stop_breath()
		_rig.lay(1.4, _spawn_from_nest, _on_rig_lay_done)
		return
	_restart(_anim("nest_lay"))


func _on_rig_lay_done() -> void:
	if not _egg_spawned:
		_spawn_from_nest()
	_to_idle()


# ---------------------------------------------------------------- shows（演出：變胖、消風、戴配件；手感數字在 Juice.gd）

## 演出開場：狀態改成演出名，停掉呼吸、嚼、飛行中的硬幣、金光；rig 的頭擺正、閉嘴（殺掉頭的補間：啄地的 done 不會在演出中途把狀態改回 idle）。
func _begin_show(s: String, p := {}) -> void:
	_set_state(s)
	if p.get("hold_coins", false):
		queue.hold("show")   # 5 秒的大演出：這段時間來的口先記著，演完再吃
	speed_scale = 1.0
	_stop_breath()
	if _chomp:
		_chomp.kill()
		_chomp = null
	_cancel_toss()
	_kill_show()
	_set_glow(false)
	rotation = 0.0
	if _use_rig:
		_rig.set_sleep(false)


func _kill_show() -> void:
	for tw: Tween in [_show_tw, _flash_tw, _wobble_tw, _side_tw]:
		if tw:
			tw.kill()
	_show_tw = null
	_flash_tw = null
	_wobble_tw = null
	_side_tw = null


## 演出收尾或中斷：姿勢對齊畫面上那一級（尺寸、坐點、不歪、皮膚色、金光），停掉連續噴氣。
func _settle_pose() -> void:
	_kill_show()
	queue.release("show")
	_pos_owned = false
	_feast = {}
	if fx:
		fx.stop_streams()
		fx.stop_live("hen", 0.25)
	if _use_rig:
		_rig.reset_show_fx()   # 變白、配件位移、化到一半的舊配件；試穿的鬼影留著
	else:
		_set_white(0.0)
	rotation = 0.0
	scale = _target_scale(_shown_level)
	if not (_lift and _lift.is_running()):
		position = _rest_pos()
	self_modulate = _skin_tint
	if _use_rig:
		_rig.set_beak_open(false)
	_set_glow(_shown_level == _scales.size() or _skin_glow)


func _end_show() -> void:
	_settle_pose()
	_to_idle()   # 還有沒演完的（連升的下一級、蛋）由 _try_pending 接著演


## 快照、離線、換角色時收掉演到一半的演出（姿勢對齊畫面上那一級、回 idle）；呼叫端再決定接下來的狀態。
## 沒演完的部分會再演：_shown_level 還沒追上 level，下次 _try_pending 接著演。
func _abort_show() -> void:
	if state not in SHOWS:
		return
	print("[juice] %s 中斷（畫面停在 Lv%d，目標 Lv%d）" % [state, _shown_level, level])
	if state == "craft":
		_feast_release_now()   # 合成演到一半被打斷：蛋照樣生出來
	_settle_pose()
	_set_state("idle")


## 某一級靜止時的錨：x = 尾巴尖的 World x，y = 坐點 y。演出時尾巴貼著這條線（換級時兩級的線之間漸變）：
## Lv3/4 的尾巴本來就貼著視窗右緣，不貼住的話一晃、一換圖（Lv3 的坐點比 Lv4 偏右 6 px）尾巴就出框被裁掉。
func _anchor(lv: int) -> Vector2:
	var r := _rest_pos_for(lv)
	return Vector2(r.x + HenRig.TAIL_CELL[clampi(lv, 1, 4) - 1] * _target_scale(lv).x, r.y)


## 演出中每格的姿勢：scale = base × factor；尾巴尖貼著 anchor.x（畫面上那一級的尾巴長度算），變寬往嘴那側長、變窄往尾巴縮；
## 腳底 y = anchor.y。被蛋頂起來／破殼小跳（_lift）在跑時 y 交給它。
func _show_pose(base: Vector2, factor: Vector2, anchor: Vector2, lift := 0.0) -> void:
	scale = base * factor
	_pose_x = anchor.x - HenRig.TAIL_CELL[clampi(_shown_level, 1, 4) - 1] * scale.x
	position.x = _pose_x - _lean_shift()
	if not (_lift and _lift.is_running()):
		position.y = anchor.y - lift


## 往右（尾巴、視窗右緣那側）歪的時候整隻往左挪：以腳底為軸轉，身體右半邊會往右甩出去（約半格高 × sin 角度）。
func _lean_shift() -> float:
	return maxf(sin(rotation), 0.0) * CELL * 0.5 * scale.y


## 閃白：self_modulate 衝到 peak 倍亮再回皮膚色（rig 每格照抄 Hen 的 self_modulate，配件一起亮）。peak ≤ 1 不閃。
func _flash(peak: float, sec_in: float, sec_out: float) -> void:
	if peak <= 1.0:
		return
	if _flash_tw:
		_flash_tw.kill()
	_flash_tw = create_tween()
	_flash_tw.tween_property(self, "self_modulate", _skin_tint * Color(peak, peak, peak), maxf(sec_in, 0.01))
	_flash_tw.tween_property(self, "self_modulate", _skin_tint, maxf(sec_out, 0.01))


## 畫面上現在的頭頂（World y，含帽子；整格的頂比真的頭頂高一點，偏保守）。
## 蛋在下面晃（金蛋 D：等人點時每 5 秒晃一下、破殼前敲三下；2026-10-17 David：雞也要有反應）：坐在上面的雞被頂一下、
## 低頭看蛋、肚子肉晃一下，晃得最大那下（strength ≥ 0.9）頭上冒驚訝線。在演別的、睡著、沒坐在蛋上就不理；在吃就只被頂一下。
func egg_jolt(strength: float) -> void:
	if not _egg_awake():
		return
	_bump(4.0 + 8.0 * strength)
	if not _rig_free():
		return
	_rig.jiggle(0.4 + 0.6 * strength, true)
	_rig.show_tilt(6.0 + 8.0 * strength, 0.0, 0.08)   # 正 = 喙往下：低頭看蛋
	var back := create_tween()
	back.tween_interval(0.3 + 0.2 * strength)
	back.tween_callback(_egg_look_back)
	if strength >= 0.9 and fx:
		fx.surprise_lines(head_point() + Vector2(0.0, -4.0), 0.6)


## 滑鼠移到蛋上／移開（Egg.hovered；2026-10-17 David 第五輪：蛋一直抖的時候雞也要有反應）：
## 蛋開始一直抖 → 她嚇一跳（被頂一下、頭上冒驚訝線、肚子肉晃），然後低頭盯著蛋（watch_deg）一直看到滑鼠移開才抬頭；
## 抖的本身由 ride_egg 跟著晃。滑鼠在蛋上進進出出：startle_sec 秒內不再嚇一跳。睡著就不理（照樣被晃）。
func egg_hover(on: bool, p: Dictionary) -> void:
	_egg_watch = float(p.get("watch_deg", 0.0)) if on else 0.0
	if not _egg_awake():
		return
	var now := Time.get_ticks_msec()
	if on and now - _startle_ms >= int(float(p.get("startle_sec", 1.0)) * 1000.0):
		_startle_ms = now
		_bump(float(p.get("startle_px", 6.0)))
		if fx:
			fx.surprise_lines(head_point() + Vector2(0.0, -4.0), 0.5)
		if _rig_free():
			_rig.jiggle(0.6, true)
	if not _rig_free():
		return
	if on:
		_rig.show_tilt(_egg_watch, 0.0, 0.15)
	else:
		_rig.release_tilt(0.3)


## 坐著的蛋歪了 rot（弧度，繞蛋底 pivot 轉；Egg.tilted 每格發：滑鼠在上面一直抖、每 5 秒晃一下、敲三下）：
## 屁股坐在蛋尖上，蛋尖往哪挪她就跟著挪（ride_follow 成、最多 ride_max px）、跟著歪（ride_tilt 成、最多 ride_tilt_max 度）。
## 只動 x 跟旋轉：y 歸被頂起來那些補間（_bump、hop）。右邊是視窗邊（Lv3/4 尾巴本來就貼著）：尾巴尖不比坐好時更出去，
## 超過的整隻往左挪回來。在演別的、被氣球帶著飛就不動；睡著照樣被晃（她就坐在上面）。
func ride_egg(rot: float, pivot: Vector2, p: Dictionary) -> void:
	if not lifted or state in SHOWS or _pos_owned:
		return
	var seat := _rest_pos()
	if is_zero_approx(rot):
		rotation = 0.0
		position.x = seat.x
		return
	var v := seat - pivot
	var m := float(p.get("ride_max", 10.0))
	var lim := deg_to_rad(float(p.get("ride_tilt_max", 6.0)))
	var r := clampf(rot * float(p.get("ride_tilt", 0.7)), -lim, lim)
	var x := seat.x + clampf((v.rotated(rot) - v).x * float(p.get("ride_follow", 0.8)), -m, m)
	var tail_rest := _tail_x(seat.x, 0.0)
	var over := _tail_x(x, r) - maxf(tail_rest, 398.0)
	rotation = r
	position.x = x - maxf(over, 0.0)


## 尾巴那段最右邊的 World x（腳底在 x、轉 rot）：身體外框的右緣，在尾巴羽毛那個高度（外框高的 25%–65%）轉過以後最右的一點。
## 往右歪（順時針）時越高的點甩得越出去，所以兩端都要看。Lv3/4 坐好時就貼著視窗右緣，晃的時候不能再往外。
func _tail_x(x: float, rot: float) -> float:
	return x + _tail_reach(_shown_level, scale, rot)


## 尾巴那段伸出腳底右邊多少 px（lv 那一級、縮放 sc、轉 rot）：_tail_x 用；鼓起來時算右邊還有沒有地方長也用。
func _tail_reach(lv: int, sc: Vector2, rot: float) -> float:
	var box := _rig.body_box(clampi(lv, 1, 4)) if _use_rig else Rect2(-CELL * 0.4, -CELL * 0.8, CELL * 0.8, CELL * 0.8)
	var right := -INF
	for f in [0.25, 0.65]:
		right = maxf(right, (Vector2(box.end.x, box.position.y * f) * sc).rotated(rot).x)
	return right


## 蛋拿掉（破殼、快照）：不再跟著晃、不再盯著看。
func _end_ride() -> void:
	_egg_watch = 0.0
	if state in SHOWS or _pos_owned:
		return
	rotation = 0.0
	position.x = _rest_pos().x
	if _rig_free():
		_rig.release_tilt(0.3)


## 晃完抬頭；滑鼠還在蛋上就回到盯著蛋看的角度。這段時間開始吃了就不碰頭（別把啄到一半的補間殺掉）。
func _egg_look_back() -> void:
	if not _rig_free() or state in SHOWS:
		return
	if _egg_watch > 0.0 and lifted:
		_rig.show_tilt(_egg_watch, 0.0, 0.15)
	else:
		_rig.release_tilt(0.3)


## 蛋的事（被頂、嚇一跳）她會不會理：坐在蛋上、醒著、沒在演、看得到。
func _egg_awake() -> bool:
	return lifted and state not in SHOWS and state != "sleep" and not _pos_owned and is_visible_in_tree()


## 頭空著（rig、沒在吃、沒在啄）：可以拿來低頭、抬頭。
func _rig_free() -> bool:
	return _use_rig and state != "eat" and not _rig.busy


## 被底下的蛋頂一下：往上 px、彈回坐點（只動 y）。
func _bump(px: float) -> void:
	_kill_lift()
	var base := _rest_pos()
	_lift = create_tween()
	_lift.tween_property(self, "position:y", base.y - px, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_lift.tween_property(self, "position:y", base.y, 0.24).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


## 頭頂（含帽子）現在在哪（World y）：獎品卡停在雞的正上方要閃開。
func top_world() -> float:
	return _visual_top()


## 坐好不動時頭頂（含帽子）在哪（World y）：破殼時她正在跳、剛從蛋上掉回窩裡，用現在的位置算會忽高忽低。
func rest_top_world() -> float:
	return _visual_top() + _rest_pos().y - position.y


func _visual_top() -> float:
	var top := hit_rect().position.y
	var parent := get_parent() as Node2D
	if _use_rig and parent:
		var hat := _rig.hat_top_global()
		if hat < INF:
			top = minf(top, parent.to_local(Vector2(0.0, hat)).y)
	return top


## 長成 lv 那一級時最多還能往上拉幾倍（y）：頭頂（含帽）不出視窗上緣。坐在蛋上又戴高帽時才會卡到。
## margin：頭頂至少離視窗上緣幾 px（會發抖的演出多留一點：轉幾度時外框的角會翹高）。
func _max_stretch_y(lv: int, margin := TOP_MARGIN) -> float:
	var h := (position.y - _visual_top()) * _target_scale(lv).y / maxf(scale.y, 0.001)   # 換算成 lv 那一級的身高
	if h <= 1.0:
		return 1.0
	return 1.0 + maxf(position.y - h - margin, 0.0) / h


## World 座標的幾個點：嘴（噴氣）、身體（火花、羽毛）。
func _to_world(global: Vector2) -> Vector2:
	var parent := get_parent() as Node2D
	return parent.to_local(global) if parent else global


func _beak_world() -> Vector2:
	return _to_world(_coin_layer.to_global(_beak_point()))


func _body_rect(x0: float, x1: float, y0: float, y1: float) -> Rect2:
	var r := hit_rect()   # 整格（World）；比例取身體那塊
	return Rect2(r.position + r.size * Vector2(x0, y0), r.size * Vector2(x1 - x0, y1 - y0))


## 變胖一步（from = 畫面上這一級 → to）：蓄力（舊圖壓扁、rig 抬喙）→ 閃白那刻換新圖、灑火花、肥肉晃 →
## 彈過頭（變高變瘦）→ 衰減晃回新尺寸。chained = 後面還要再升（連升好幾級）：不蓄力、時間乘 chain——「咚、咚、碰」。
## off：改版前的樣子（0.6 秒 TRANS_BACK 長大，長完才換圖）。
func _play_level_up(to: int, chained: bool, p: Dictionary) -> void:
	var from := _shown_level
	_begin_show("level_up", p)
	print("[juice] level_up %s Lv%d→Lv%d%s" % [p.name, from, to, "（連升）" if chained else ""])
	var s_from := _target_scale(from)
	var s_to := _target_scale(to)
	var r_from := _rest_pos_for(from)
	var r_to := _rest_pos_for(to)
	_show_tw = create_tween()
	if p.get("legacy", false):
		var sec := float(p.sec)
		_show_tw.tween_property(self, "scale", s_to, sec).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		if not (_lift and _lift.is_running()):
			_show_tw.parallel().tween_property(self, "position", r_to, sec).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_show_tw.tween_callback(_swap_to.bind(to))
		_show_tw.tween_callback(func() -> void: Sfx.play("level_up"))
		_show_tw.tween_callback(_end_show)
		return
	var k := float(p.chain) if chained else 1.0
	var brace_sec := 0.0 if chained else float(p.brace_sec)
	var bs: Vector2 = Vector2.ONE if chained else p.brace_scale
	var pop: Vector2 = p.pop_scale
	pop.y = minf(pop.y, _max_stretch_y(to))
	var a_from := _anchor(from)
	var a_to := _anchor(to)
	if brace_sec > 0.0:
		_show_tw.tween_method(func(u: float) -> void: _show_pose(s_from, Vector2.ONE.lerp(bs, u), a_from),
			0.0, 1.0, brace_sec).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		if _use_rig:
			_rig.show_tilt(float(p.tilt_deg), float(p.tremble_deg), brace_sec)
	var f0 := s_from * bs / s_to   # 換圖那刻還是舊尺寸 × 蓄力（新圖比較胖），從這裡彈到新尺寸 × pop
	_show_tw.tween_callback(_level_up_swap.bind(to, p, k, s_to * f0, a_from))
	_show_tw.tween_method(func(u: float) -> void: _show_pose(s_to, f0.lerp(pop, u), a_from.lerp(a_to, u)),
		0.0, 1.0, float(p.pop_sec) * k).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var settle := float(p.settle_sec) * k
	var hz := float(p.settle_hz) / k
	var decay := float(p.settle_decay) / k
	_show_tw.tween_method(func(t: float) -> void:
		_show_pose(s_to, Vector2.ONE + (pop - Vector2.ONE) * exp(-decay * t) * cos(TAU * hz * t), a_to), 0.0, settle, settle)
	_show_tw.tween_callback(_end_show)


## 身體中心（World）：大演出的光環、光芒、衝擊波都從這裡出來。
func _body_center_world() -> Vector2:
	if _use_rig:
		return transform * _rig.body_center(_shown_level)
	return hit_rect().get_center()


## 頭頂上方還有幾 px 可以跳（最多 want）：坐在蛋上又戴高帽時小跳要縮。
func _hop_room(want: float) -> float:
	return clampf(_visual_top() - TOP_MARGIN - 2.0, 0.0, want)


## 進化（level_up D）第一段：咦？抬頭、驚訝線、小跳 → 金光環、代幣噴出去再螺旋轉回來集氣、發抖、身體微微脹 → 變成純白剪影。
## 一次只升一級（2026-10-17 David：血條一次跨好幾格也要一級一級進化，比較爽）：演完 _try_pending 接著演下一級。
func _play_evolve(p: Dictionary) -> void:
	var from := _shown_level
	_begin_show("level_up", p)
	print("[juice] level_up %s（進化）從 Lv%d" % [p.name, from])
	var s_from := _target_scale(from)
	var a_from := _anchor(from)
	var hop := _hop_room(float(p.hop_px))
	if _use_rig:
		_rig.show_tilt(float(p.tilt_deg), 0.0, 0.2)
	if fx:
		fx.surprise_lines(head_point() + Vector2(0.0, -4.0), 0.7)
	_show_tw = create_tween()
	_show_tw.tween_method(func(u: float) -> void: _show_pose(s_from, Vector2.ONE, a_from, hop * sin(PI * u)),
		0.0, 1.0, float(p.notice_sec))
	_show_tw.tween_callback(_evolve_gather.bind(p))
	var gather := float(p.gather_sec)
	_show_tw.tween_method(_evolve_tremble.bind(p, s_from, a_from), 0.0, gather, gather)
	_show_tw.tween_method(_evolve_whiten.bind(p, s_from, a_from), 0.0, 1.0, float(p.white_sec))
	_show_tw.tween_callback(_evolve_morph.bind(p))


var _evo_aura: FxShape


func _evolve_gather(p: Dictionary) -> void:
	Sfx.play("charge")
	if fx == null:
		return
	var total := float(p.gather_sec) + float(p.white_sec) + 1.9 + float(p.reveal_sec) + 0.9
	_evo_aura = fx.aura(_body_center_world(), p.aura_in, p.aura_out, float(p.aura_r), 0.6, total - 1.2, 0.6, "hen", _body_center_world, float(p.aura_alpha))
	fx.tokens(_body_center_world(), int(p.tokens), float(p.aura_r) * 0.85, float(p.token_out), float(p.token_turns), float(p.gather_sec), float(p.token_px), "hen", _body_center_world)


## 集氣時發抖（越抖越大）、身體慢慢脹一點。
func _evolve_tremble(t: float, p: Dictionary, base: Vector2, anchor: Vector2) -> void:
	var u := t / maxf(float(p.gather_sec), 0.01)
	var amp := lerpf(float(p.tremble_from), float(p.tremble_to), u)
	rotation = deg_to_rad(amp * sin(TAU * float(p.tremble_hz) * t))
	var b := lerpf(1.0, float(p.breath), u)
	_show_pose(base, Vector2(b, b), anchor)


func _evolve_whiten(u: float, p: Dictionary, base: Vector2, anchor: Vector2) -> void:
	_set_white(u * u)
	rotation = 0.0
	_show_pose(base, Vector2.ONE * float(p.breath), anchor)
	if _evo_aura and is_instance_valid(_evo_aura):
		_evo_aura.p["alpha"] = lerpf(float(p.aura_alpha), float(p.aura_white_alpha), u)


## 進化第二段：升一級；新舊兩種體型的白色剪影越換越快（停在新的）→ 高潮 → 褪色 → 開心跳兩下。目標沒有比較大（演到一半被重置）就褪回原色收工。
func _evolve_morph(p: Dictionary) -> void:
	var from := _shown_level
	var to := mini(level, from + 1)
	_show_tw = create_tween()
	if to <= from:
		print("[juice] level_up 進化取消（目標 Lv%d）" % to)
		Sfx.stop("charge")
		_show_tw.tween_method(_set_white, 1.0, 0.0, 0.3)
		_show_tw.tween_callback(_end_show)
		return
	print("[juice] level_up %s（進化）Lv%d→Lv%d" % [p.name, from, to])
	var gaps: Array = p.gaps
	for i in gaps.size():
		var lv := to if i % 2 == 0 else from
		var s_lv := _target_scale(lv)
		var a_lv := _anchor(lv)
		var pop := float(p.swap_pop)
		# 每換一次叮一下：新體型高、舊體型低（差 3 個半音），整串慢慢往上爬（2026-11-10 David：要像寶可夢進化）
		var tick_pitch := (1.0 if i % 2 == 0 else 0.84) * (1.0 + 0.3 * float(i) / float(maxi(gaps.size() - 1, 1)))
		_show_tw.tween_callback(func() -> void: Sfx.play("evolve_tick", tick_pitch))
		_show_tw.tween_callback(_swap_to.bind(lv))
		_show_tw.tween_method(func(u: float) -> void: _show_pose(s_lv, Vector2.ONE * lerpf(pop, 1.0, u), a_lv), 0.0, 1.0, 0.04)
		_show_tw.tween_interval(maxf(float(gaps[i]) - 0.04, 0.0))
	if gaps.size() % 2 == 0:   # 最後一下一定停在新的體型
		_show_tw.tween_callback(_swap_to.bind(to))
	_show_tw.tween_callback(_evolve_climax.bind(p))
	var s_to := _target_scale(to)
	var a_to := _anchor(to)
	var pop2: Vector2 = p.pop_scale
	pop2.y = minf(pop2.y, _max_stretch_y(to))
	var settle := float(p.settle_sec)
	var hz := float(p.settle_hz)
	var decay := float(p.settle_decay)
	_show_tw.tween_method(func(t: float) -> void:
		_show_pose(s_to, Vector2.ONE + (pop2 - Vector2.ONE) * exp(-decay * t) * cos(TAU * hz * t), a_to), 0.0, settle, settle)
	_show_tw.parallel().tween_method(_set_white, 1.0, 0.0, float(p.reveal_sec)).set_delay(0.35)
	var bounces: Array = p.bounce_px
	var bsec := float(p.bounce_sec)
	for b in bounces:
		var h := _hop_room(float(b))
		_show_tw.tween_method(func(u: float) -> void: _show_pose(s_to, Vector2.ONE, a_to, h * sin(PI * u)), 0.0, 1.0, bsec)
	_show_tw.tween_callback(_end_show)


## 進化的高潮：白光、光芒、兩圈衝擊波、星星炸開；褪色時金粉從頭上飄落、得意抬喙。
func _evolve_climax(p: Dictionary) -> void:
	Sfx.play("level_up")
	if _use_rig:
		_rig.release_tilt(0.3)
	if fx == null:
		return
	var c := _body_center_world()
	fx.bloom(c, Color(1.0, 0.92, 0.6), float(p.bloom_r), 0.4)
	fx.rays(c, [Color(1.0, 0.86, 0.35), Color(1, 1, 1)], int(p.rays), float(p.ray_len), 0.12, float(p.ray_hold), 0.4, float(p.ray_dps))
	fx.ring(c, Color(1.0, 0.95, 0.75), float(p.ring_r), 6.0, 0.6)
	fx.ring(c, Color(1.0, 0.86, 0.4), float(p.ring_r) * 0.85, 4.0, 0.6, 0.12)
	fx.burst(c, int(p.burst), float(p.burst_travel), 0.5, 18.0)
	var top := hit_rect()
	fx.glitter(Rect2(top.position.x + top.size.x * 0.2, top.position.y, top.size.x * 0.6, 30.0), int(p.glitter), 14.0, 1.6)


## 換到 lv 那一級的圖（rig：身體、頭、配件的 by_level 一起換），畫面上的等級跟著改。
func _swap_to(lv: int) -> void:
	_shown_level = lv
	_show_shape_frame(lv)


func _level_up_swap(to: int, p: Dictionary, k: float, at_scale: Vector2, anchor: Vector2) -> void:
	_swap_to(to)
	Sfx.play("level_up")
	_show_pose(at_scale, Vector2.ONE, anchor)   # 換圖這一格就用新圖的尾巴長度貼線（不等下一段補間）
	_flash(float(p.flash), float(p.flash_in) * k, float(p.flash_out) * k)
	if _use_rig:
		_rig.release_tilt(float(p.pop_sec) * k + 0.12)
		if float(p.rig_jiggle) > 0.0:
			_rig.jiggle(float(p.rig_jiggle), true)
	if fx:
		fx.sparkles(_body_rect(0.18, 0.82, 0.12, 0.85), int(p.sparkles), float(p.sparkle_px), float(p.sparkle_life), int(p.rays))


## 消風（session 重置，from = 畫面上這一級 → to = 目標）：先鼓（rig 張嘴「呃」）、一拍一拍漏氣降級（每拍換小一級的圖、閃一下、
## 從嘴噴氣、縮），同時整隻以腳底為軸搖晃（往尾巴那側擺得小：視窗右緣）；最後壓扁彈回、甩頭。羽毛最後一拍才掉，回 idle 後還在飄。
## from == to（已經最瘦還重置）：小小一聲「呼」——鼓一下、噴一口氣、掉一根羽毛。
## deflated 一開演就發（Main 歸零計數），好幾次消風併成一次演也只發一次。off：改版前的 placeholder（counter.deflate_sec）。
func _play_deflate(p: Dictionary) -> void:
	var from := _shown_level
	var to := level
	_begin_show("deflate", p)
	print("[juice] deflate %s Lv%d→Lv%d" % [p.name, from, to])
	deflated.emit()
	_show_tw = create_tween()
	var s_from := _target_scale(from)
	var s_to := _target_scale(to)
	var a_from := _anchor(from)
	var a_to := _anchor(to)
	if p.get("legacy", false):
		var sec := cfg.deflate_sec if cfg else 1.2
		_show_tw.tween_property(self, "scale", s_from * 1.15, sec * 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_show_tw.parallel().tween_property(self, "self_modulate", _skin_tint * Color(1.6, 1.6, 1.6), sec * 0.25)
		_show_tw.tween_callback(_swap_to.bind(to))
		_show_tw.tween_property(self, "scale", s_to, sec * 0.75).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		_show_tw.parallel().tween_property(self, "self_modulate", _skin_tint, sec * 0.3)
		if not (_lift and _lift.is_running()):
			_show_tw.parallel().tween_property(self, "position", _rest_pos_for(to), sec * 0.3)
		_show_tw.tween_callback(_end_show)
		return
	var beats := deflate_beats(from, to, int(p.max_beats))
	var swell: Vector2 = p.swell_scale
	swell.y = minf(swell.y, _max_stretch_y(from))
	var swell_sec := float(p.swell_sec)
	var beat_sec := float(p.beat_sec)
	var end_sec := float(p.end_sec)
	var end_scale: Vector2 = p.end_scale
	var shake := float(p.shake_deg) if _use_rig else 0.0
	var total := swell_sec + beat_sec * maxi(beats.size(), 1) + 0.08 + end_sec
	# 搖晃：一條補間從頭跑到尾（鼓的時候抖、漏氣時以腳底為軸左右擺，越擺越小，最後 0.25 秒收到 0）
	_wobble_tw = create_tween()
	_wobble_tw.tween_method(_deflate_wobble.bind(p, swell_sec, total), 0.0, total, total)
	# 1 鼓起來
	if _use_rig and bool(p.beak_open):
		_rig.set_beak_open(true)
	_show_tw.tween_method(func(u: float) -> void: _show_pose(s_from, Vector2.ONE.lerp(swell, u), a_from),
		0.0, 1.0, swell_sec).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# 2 一拍一拍漏氣（C 另有一路從嘴一直噴）
	if fx and float(p.stream) > 0.0:
		_show_tw.tween_callback(func() -> void: fx.start_stream(float(p.stream), float(p.puff_px), _stream_source))
	var prev := s_from * swell
	var prev_anchor := a_from
	if beats.is_empty():
		_show_tw.tween_callback(_deflate_phew.bind(p))
		_show_tw.tween_method(func(u: float) -> void: _show_pose(s_from, swell.lerp(Vector2.ONE, u), a_from),
			0.0, 1.0, beat_sec).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		prev = s_from
	for i in beats.size():
		var lv: int = beats[i]
		var s_lv := _target_scale(lv)
		var a_lv := _anchor(lv)
		var f0 := prev / s_lv
		var a0 := prev_anchor
		_show_tw.tween_callback(_deflate_beat.bind(lv, p, i == beats.size() - 1, prev, a0))
		_show_tw.tween_method(func(u: float) -> void: _show_pose(s_lv, f0.lerp(Vector2.ONE, u), a0.lerp(a_lv, u)),
			0.0, 1.0, beat_sec).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		prev = s_lv
		prev_anchor = a_lv
	# 3 收尾：壓扁一下彈回、閉嘴、甩頭
	_show_tw.tween_callback(_deflate_end.bind(shake, float(p.shake_sec)))
	_show_tw.tween_method(func(u: float) -> void: _show_pose(s_to, Vector2.ONE.lerp(end_scale, u), a_to),
		0.0, 1.0, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_show_tw.tween_method(func(u: float) -> void: _show_pose(s_to, end_scale.lerp(Vector2.ONE, u), a_to),
		0.0, 1.0, end_sec).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if shake > 0.0 and float(p.shake_sec) > end_sec + 0.08:
		_show_tw.tween_interval(float(p.shake_sec) - end_sec - 0.08)   # 甩頭甩完才回 idle（回 idle 會把頭擺正）
	_show_tw.tween_callback(_end_show)


## 放掉的氣球（deflate D）：越吹越鼓、發抖、臉紅 → 張嘴「噗——」→ 噴著氣亂飛（每趟飛法不一樣、撞到邊會彈）、邊飛邊縮 →
## 最後一口氣噴到窩的正上方、愣一下、直直摔下來壓成餅、
## 揚灰、羽毛炸開 → 彈回瘦雞 → 頭上轉星星、甩頭。飛行時位置整個歸演出管（_pos_owned），每格推回視窗內。
func _play_balloon(p: Dictionary) -> void:
	var from := _shown_level
	var to := level
	_begin_show("deflate", p)
	print("[juice] deflate %s（放掉的氣球）Lv%d→Lv%d" % [p.name, from, to])
	deflated.emit()
	var s_from := _target_scale(from)
	var swell: Vector2 = p.swell_scale
	swell.y = minf(swell.y, _max_stretch_y(from, TOP_MARGIN + 12.0))   # 鼓到最大時還在發抖（±4°）
	_bal = {"p": p, "from": from, "to": to, "beats": deflate_beats(from, to, 99), "beat_i": 0, "strain_i": 0, "beak": false}
	Sfx.play("inflate")
	_show_tw = create_tween()
	var inflate := float(p.inflate_sec)
	_show_tw.tween_method(_balloon_inflate.bind(s_from, swell), 0.0, inflate, inflate)
	_show_tw.tween_callback(_balloon_pfft)
	_show_tw.tween_interval(float(p.pfft_hold))
	_show_tw.tween_callback(_balloon_launch)
	_show_tw.tween_method(_balloon_fly, 0.0, 1.0, float(p.flight_sec))
	_show_tw.tween_callback(_balloon_flop)   # 剩下的（往上噴、愣住、直直掉下來、摔扁、頭暈）要等飛完才知道從哪裡開始：在那裡重建


var _bal := {}   # 氣球這一趟的資料（起飛點、路徑、還沒演的縮小拍）


## 越吹越鼓：以窩為中心寬高一起長（2026-10-17 David 第六、七輪：以窩為中心、只要 Wide——Lv3/4 鼓到最大時尾巴超出視窗右緣
## 被切掉一秒，David 看過選的；不要只長高）、抖得越來越快越大、慢慢臉紅；中途從嘴漏兩口氣，快滿時張嘴。
func _balloon_inflate(t: float, base: Vector2, swell: Vector2) -> void:
	var p: Dictionary = _bal.p
	var u := t / maxf(float(p.inflate_sec), 0.01)
	var e := 1.0 - pow(1.0 - u, 2.0)
	var amp := lerpf(float(p.tremble_from), float(p.tremble_to), u)
	var hz := lerpf(float(p.hz_from), float(p.hz_to), u)
	rotation = deg_to_rad(amp * sin(TAU * hz * t))
	_center_pose(base, Vector2.ONE.lerp(swell, e))
	self_modulate = _skin_tint * Color.WHITE.lerp(p.flush, u)
	var strain: Array = p.strain_at
	var si := int(_bal.strain_i)
	if si < strain.size() and u >= float(strain[si]):
		_bal.strain_i = si + 1
		if fx:
			fx.puffs(_beak_world(), _puff_dir(), 2, float(p.pfft_px) * 0.6)
	if not _bal.beak and u >= float(p.beak_at) and _use_rig:
		_bal.beak = true
		_rig.set_beak_open(true)


## 以坐點為中心的姿勢（2026-10-17 David 第六輪：鼓起來要以窩為中心，不要往左長）：scale = base × factor，
## 腳底留在坐點（左右各長一半、往上長；長到視窗外的就被切掉）；發抖往右（尾巴那側）歪時，尾巴甩出去多少就整隻往左挪多少，
## 不會因為抖再多切掉一截。被頂起來（_lift）在跑時 y 交給它。
func _center_pose(base: Vector2, factor: Vector2) -> void:
	scale = base * factor
	var rest := _rest_pos()
	var push := maxf(_tail_reach(_shown_level, scale, rotation) - _tail_reach(_shown_level, scale, 0.0), 0.0)
	position.x = rest.x - push
	if not (_lift and _lift.is_running()):
		position.y = rest.y


## 以坐點為中心、但不出視窗右緣的姿勢（摔扁的餅、彈回原形；2026-10-17 David 第六輪：要以窩為中心）：右邊（窩旁）放得下就
## 左右各長一半；放不下就整隻往左挪到尾巴剛好碰到視窗邊（Lv3/4 坐好時就貼著：不比坐好時更出去）。
func _fit_pose(base: Vector2, factor: Vector2) -> void:
	scale = base * factor
	var rest := _rest_pos()
	var lim := maxf(398.0, rest.x + _tail_reach(_shown_level, base, 0.0))
	var over := rest.x + _tail_reach(_shown_level, scale, rotation) - lim
	position.x = rest.x - maxf(over, 0.0)
	if not (_lift and _lift.is_running()):
		position.y = rest.y


## 噗——：一大口氣從嘴噴出、閃一下、臉色恢復，開始一直噴（飛行時跟著嘴走）。
func _balloon_pfft() -> void:
	var p: Dictionary = _bal.p
	self_modulate = _skin_tint
	_flash(1.4, 0.04, 0.2)
	Sfx.play("balloon")   # 噗——（噴著氣飛的那整段，約 2.7 秒）
	if fx:
		fx.puffs(_beak_world(), _puff_dir(), int(p.pfft_puffs), float(p.pfft_px), 0.6, float(p.pfft_speed), 22.0)
		fx.start_stream(float(p.stream), float(p.stream_px), _stream_source)


## 起飛（2026-10-17 David：要更順、更亂，像真的氣球）：記下起點（身體中心）、抽這一趟的亂數（每趟飛法都不一樣）。
## 推力 = 從嘴往尾巴（氣從嘴噴出去，身體往反方向衝）：一放手先朝左上那塊空地衝出去，之後方向亂轉。
func _balloon_launch() -> void:
	var p: Dictionary = _bal.p
	_pos_owned = true
	_kill_lift()
	var rng := RandomNumberGenerator.new()
	if int(p.get("seed", 0)) != 0:
		rng.seed = int(p.seed)
	else:
		rng.randomize()
	var waves: Array = []   # 亂轉 = 三個頻率、相位都亂抽的正弦加起來：順（沒有一格一格的跳）又不規則
	for amp in [1.0, 0.7, 0.45]:
		waves.append([rng.randf_range(3.5, 11.0), rng.randf_range(0.0, TAU), amp])
	_bal.waves = waves
	_bal.heading = deg_to_rad(rng.randf_range(-150.0, -110.0))   # -90° 是正上方
	_bal.pos = _body_center_world()
	_bal.vel = Vector2.from_angle(float(_bal.heading)) * float(p.kick)
	_bal.rot = rotation
	_bal.s_from = _target_scale(_shown_level)
	_bal.u = 0.0
	_bal.t = 0.0


## 飛行（u 0–1）：推力沿著 heading，氣越來越少（推力、亂轉、嘴巴的抖都跟著小），沒氣了重力接手；
## heading 被三個正弦亂轉，靠近視窗邊就往裡轉、被推回來，真的撞到邊會彈；身體方向追著 heading（慢半拍）＋噴氣的抖動。
## 每到一拍換小一級的圖、噴氣、閃一下；尺寸是連續縮的（不會一拍跳一下）。
func _balloon_fly(u: float) -> void:
	var p: Dictionary = _bal.p
	var dt := maxf((u - float(_bal.u)) * float(p.flight_sec), 0.0)
	_bal.u = u
	_bal.t = float(_bal.t) + dt
	var t: float = _bal.t
	var beats: Array = _bal.beats
	var bi := int(_bal.beat_i)
	if bi < beats.size() and u >= float(bi + 1) / float(beats.size() + 1):
		_bal.beat_i = bi + 1
		_swap_to(int(beats[bi]))
		_flash(float(p.beat_flash), 0.04, 0.14)
		if fx:
			fx.puffs(_beak_world(), _puff_dir(), int(p.beat_puffs), float(p.pfft_px) * 0.8)
			if bi == beats.size() - 1:
				fx.feathers(_body_rect(0.3, 0.7, 0.3, 0.6), 2, float(p.feather_px), float(p.feather_life), _puff_tint())
	var air := pow(maxf(1.0 - u, 0.0), 0.7)
	var omega := 0.0
	for w in _bal.waves:
		omega += float(w[2]) * sin(float(w[0]) * t + float(w[1]))
	omega *= float(p.turn_rate) * (0.35 + 0.65 * air)
	var inward := _balloon_inward()
	if inward != Vector2.ZERO:
		omega += float(p.wall_turn) * signf(Vector2.from_angle(float(_bal.heading)).cross(inward)) * minf(inward.length(), 1.0)
	omega = clampf(omega, -float(p.turn_max), float(p.turn_max))
	_bal.heading = float(_bal.heading) + omega * dt
	var vel: Vector2 = _bal.vel
	# lift：還有氣時往上飄一點，飛的範圍才會用到上面那塊空地；氣沒了 gravity 接手
	var fall := Vector2(0.0, float(p.gravity) * (1.0 - air) - float(p.lift) * air)
	var acc := Vector2.from_angle(float(_bal.heading)) * float(p.thrust) * air + inward * float(p.wall_push) - vel * float(p.drag) + fall
	vel += acc * dt
	var want: Vector2 = Vector2(_bal.pos) + vel * dt
	var spin := wrapf(float(_bal.heading) - float(_bal.rot), -PI, PI) * minf(dt * float(p.rot_follow), 1.0)
	spin = clampf(spin, -float(p.spin_max) * dt, float(p.spin_max) * dt)   # 轉太快 30 fps 看起來一跳一跳
	_bal.rot = float(_bal.rot) + spin
	if dt > 0.0:
		_bal.rot_rate = spin / dt   # 掉下來時接著轉
	var flutter := deg_to_rad(float(p.flutter_deg)) * air * sin(TAU * float(p.flutter_hz) * t)
	var k := lerpf(1.0, float(p.fly_scale), minf(u / 0.25, 1.0))
	_place_rotated(want, float(_bal.rot) + flutter, _bal_scale(u) * k)
	var got := _body_center_world()
	var push := got - want   # 被推回視窗內 = 撞到邊：往牆的那個方向的速度反彈
	if push.length() > 0.01:
		var n := push.normalized()
		var vn := vel.dot(n)
		if vn < 0.0:
			vel -= n * vn * (1.0 + float(p.bounce))
	_bal.vel = vel
	_bal.pos = got


## 飛行中的尺寸：從起飛那一級連續縮到目標那一級（緩入緩出）。
func _bal_scale(u: float) -> Vector2:
	var s_from: Vector2 = _bal.s_from
	return s_from.lerp(_target_scale(int(_bal.to)), u * u * (3.0 - 2.0 * u))


## 外框離視窗邊 wall_margin px 內時，往裡面的方向（0–1，越貼邊越大）；離邊遠回 (0, 0)。
func _balloon_inward() -> Vector2:
	var m := maxf(float(_bal.p.wall_margin), 1.0)
	var b := visual_box_world()
	var v := Vector2.ZERO
	v.x = clampf(1.0 - (b.position.x - 2.0) / m, 0.0, 1.0) - clampf(1.0 - (398.0 - b.end.x) / m, 0.0, 1.0)
	v.y = clampf(1.0 - (b.position.y - TOP_MARGIN) / m, 0.0, 1.0) - clampf(1.0 - (500.0 - b.end.y) / m, 0.0, 1.0)
	return v


## 飛完（2026-10-17 David 第四輪：最後從旁邊被拉進窩不合重力，要飛得高高的再摔下來；第五輪：落地要 zigzag——衝過頭再修正；
## 第六輪：往上噴要瞄準窩的正上方）：最後一口氣「噗」把她往上噴到窩的正上方——拋體：水平等速、垂直被拉慢，到頂點正好停住
## （還有一點氣撐著，拉慢的力 ≤ 重力）→ 在頂點愣一下（驚訝線、嘴閉上）→ 像片葉子一樣左右盪下來：先飄偏、盪回來衝過窩、
## 再拉回來，一次比一次小（_balloon_zig）→ 對準窩的正上方，照重力直直摔下去（_balloon_plunge）→ 啪地摔扁在窩／蛋上。
## 軌跡要等飛完才知道起點，所以這裡重建剩下的 _show_tw。
func _balloon_flop() -> void:
	var p: Dictionary = _bal.p
	var to := int(_bal.to)
	var g := float(p.flop_gravity)
	var p0: Vector2 = _bal.pos
	var land := _balloon_land()
	var sc := _target_scale(to)
	var box := _rig.content_box(to) if _use_rig else Rect2(-CELL / 2.0, -CELL, CELL, CELL)
	var bc := _rig.body_center(to) if _use_rig else Vector2(0.0, -CELL * 0.5)
	var top := TOP_MARGIN + box.size.y * sc.y / 2.0 + 2.0   # 站正時身體中心最高到哪（頭頂含帽子不出框）
	var apex_y := clampf(land.y - float(p.flop_apex), top, maxf(top, p0.y - float(p.flop_min_rise)))
	var zig := _zig_plan(p, p0, land, box, bc, sc, apex_y)
	_bal.zig = zig
	var rise := maxf(p0.y - apex_y, 0.0)
	var dx := land.x - p0.x   # 頂點在窩的正上方
	var t1 := maxf(maxf(sqrt(2.0 * rise / g), absf(dx) / float(p.flop_vx_max)), float(p.flop_t1_min))
	var r0 := float(_bal.rot)
	var w0 := float(_bal.get("rot_rate", 0.0))
	_bal.flop = {"p0": p0, "dx": dx, "t1": t1, "g1": 2.0 * rise / (t1 * t1), "r0": r0, "w0": w0,
		"r1": roundf((r0 + w0 * t1 * 0.4) / TAU) * TAU}
	if fx:
		fx.stop_streams()
		fx.puffs(_beak_world(), _puff_dir(), 6, float(p.pfft_px) * 0.8, 0.5, 160.0, 25.0)   # 最後一口氣
	_show_tw = create_tween()
	_show_tw.tween_method(_balloon_rise, 0.0, t1, t1)
	_show_tw.tween_callback(_balloon_hang)
	_show_tw.tween_method(_balloon_hang_wobble, 0.0, 1.0, float(p.hang_sec))
	_show_tw.tween_method(_balloon_zig, 0.0, float(zig.sec), float(zig.sec))
	_show_tw.tween_callback(_balloon_plunge)   # 摔下去要多久看那時候她在哪、落點在哪（盪的時候蛋被拿走也摔對地方）：在那裡重建


## 盪下來的路線：每一盪停在落點左右幾 px（xs：第一個 0 = 頂點在窩的正上方，最後一個 0 = 對準了）、每段往下凹多少（dips）、
## 盪的時候掉多少（fall）。從頂點先往空間大的那邊飄偏（窩在視窗右邊：通常是左邊）→ 盪回來衝過窩 → 再拉回來 → …，
## 每盪 zig_decay 倍小；每個端點各自不出視窗（右邊窩旁空間小：往右盪得比較近）。盪的時候掉 zig_fall 成的高度，剩下的直直摔。
func _zig_plan(p: Dictionary, _p0: Vector2, land: Vector2, box: Rect2, bc: Vector2, sc: Vector2, apex_y: float) -> Dictionary:
	var m := float(p.zig_margin)
	var room_l := maxf(land.x + (box.position.x - bc.x) * sc.x - 2.0 - m, 0.0)
	var room_r := maxf(398.0 - m - (land.x + (box.end.x - bc.x) * sc.x), 0.0)
	var side := -1.0 if room_l >= room_r else 1.0
	var secs: Array = p.zig_sec
	var xs: Array = [0.0]
	var a := float(p.zig_px)
	for k in secs.size() - 1:
		var s := side if k % 2 == 0 else -side
		xs.append(s * minf(a, room_r if s > 0.0 else room_l))
		a *= float(p.zig_decay)
	xs.append(0.0)
	var h := maxf(land.y - apex_y, 0.0)
	var fall := h * float(p.zig_fall)
	var dips: Array = []
	var sec := 0.0
	var v_ref := 1.0
	for k in secs.size():
		var dx := absf(float(xs[k + 1]) - float(xs[k]))
		dips.append(minf(float(p.zig_dip) * dx, 0.25 * (h - fall)))
		sec += float(secs[k])
		v_ref = maxf(v_ref, dx * PI * 0.5 / float(secs[k]))   # 盪得最快的那段斜 zig_bank 度
	return {"xs": xs, "dips": dips, "fall": fall, "sec": sec, "v_ref": v_ref, "seg": 0, "side": side}


## 落點：目標那一級坐好時的身體中心（每格重算：飛行中蛋被拿走／生出來也落對地方）。
func _balloon_land() -> Vector2:
	var to := int(_bal.to)
	var bc := _rig.body_center(to) if _use_rig else Vector2(0.0, -CELL * 0.5)
	return _rest_pos_for(to) + bc * _target_scale(to)


## 往上噴（t 秒）：水平等速飄到窩的正上方、垂直越來越慢、到頂點停住；轉速接著飛行的，到頂點轉回最近的整圈站正；縮回原尺寸。
func _balloon_rise(t: float) -> void:
	var f: Dictionary = _bal.flop
	var p: Dictionary = _bal.p
	var t1: float = f.t1
	var g1: float = f.g1
	var u := clampf(t / t1, 0.0, 1.0)
	var p0: Vector2 = f.p0
	var pos := Vector2(p0.x + float(f.dx) * u, p0.y - g1 * t1 * t + 0.5 * g1 * t * t)
	var r0: float = f.r0
	var rot := r0 * (2.0 * u * u * u - 3.0 * u * u + 1.0) + float(f.w0) * t1 * (u * u * u - 2.0 * u * u + u) + float(f.r1) * (-2.0 * u * u * u + 3.0 * u * u)
	_place_rotated(pos, rot, _target_scale(int(_bal.to)) * lerpf(float(p.fly_scale), 1.0, u))
	_bal.pos = _body_center_world()


## 頂點：愣住——驚訝線、嘴閉上（氣沒了）。
func _balloon_hang() -> void:
	_bal.flop["hang"] = _bal.pos
	if _use_rig:
		_rig.set_beak_open(false)
	if fx:
		fx.surprise_lines(head_point() + Vector2(0.0, -4.0), 0.55)


func _balloon_hang_wobble(u: float) -> void:
	_place_rotated(_bal.flop.hang, deg_to_rad(5.0) * sin(TAU * 2.0 * u) * (1.0 - u), _target_scale(int(_bal.to)))


## 盪下來（τ 秒）：每一段從這一盪的端點緩緩起步、盪過去、緩緩停在下一個端點（停的那下低頭看一眼窩 = 修正方向）；
## 盪到中間最低、兩端高一點（鐘擺），身體往要去的那邊斜（越快斜越多，zig_bank）；整體越掉越快（還有一點空氣托著）。
## 橫向以落點 x 為準（每格重算），縱向照自己的時間（蛋被拿走也不會跳）。最後一段停在落點正上方、往下的速度接給 _balloon_plunge。
func _balloon_zig(tau: float) -> void:
	var z: Dictionary = _bal.zig
	var p: Dictionary = _bal.p
	var xs: Array = z.xs
	var secs: Array = p.zig_sec
	var hang: Vector2 = _bal.flop.hang
	var land_x := _balloon_land().x
	var k := 0
	var t0 := 0.0
	while k < secs.size() - 1 and tau >= t0 + float(secs[k]):
		t0 += float(secs[k])
		k += 1
	if k > int(z.seg):
		z.seg = k
		_zig_glance(float(p.zig_glance), 0.16)
	var sec := float(secs[k])
	var u := clampf((tau - t0) / sec, 0.0, 1.0)
	var x0: float = hang.x - land_x if k == 0 else float(xs[k])
	var x1: float = float(xs[k + 1])
	var last := k == secs.size() - 1
	var dip := float(z.dips[k]) * (sin(PI * u * 0.5) if last else sin(PI * u))   # 最後一段盪到中間就停：停在最低點、繼續往下
	var y := hang.y + float(z.fall) * pow(tau / float(z.sec), 2.0) + dip
	var vx := (x1 - x0) * PI * 0.5 * sin(PI * u) / sec
	var rot := deg_to_rad(float(p.zig_bank)) * clampf(vx / float(z.v_ref), -1.0, 1.0)
	_place_rotated(Vector2(land_x + lerpf(x0, x1, 0.5 - 0.5 * cos(PI * u)), y), rot, _target_scale(int(_bal.to)))
	_bal.pos = _body_center_world()


## 盪到端點：低頭看一眼窩（deg 度），hold 秒後抬回來；hold < 0 = 一直看著（摔下去那段，落地才抬頭）。
func _zig_glance(deg: float, hold: float) -> void:
	if not _use_rig:
		return
	_rig.show_tilt(deg, 0.0, 0.1)
	if _side_tw:
		_side_tw.kill()
		_side_tw = null
	if hold < 0.0:
		return
	_side_tw = create_tween()
	_side_tw.tween_interval(hold)
	_side_tw.tween_callback(_rig.release_tilt.bind(0.18))


## 對準窩了：低頭盯著、照重力直直摔下去（接著盪下來往下的速度、越掉越快、拉長一點）→ 啪地摔扁 → 彈回 → 頭暈、甩頭。
## 這時才算要摔多久（盪的時候蛋被拿走、生出來都摔對地方），剩下的 _show_tw 在這裡重建。
func _balloon_plunge() -> void:
	var p: Dictionary = _bal.p
	var z: Dictionary = _bal.zig
	var g := float(p.flop_gravity)
	var start: Vector2 = _bal.pos
	var v0 := 2.0 * float(z.fall) / float(z.sec)
	var h := maxf(_balloon_land().y - start.y, 0.0)
	var t2 := maxf((sqrt(v0 * v0 + 2.0 * g * h) - v0) / g, 0.05)
	_bal.drop = {"start": start, "v0": v0, "g": g, "t2": t2}
	_zig_glance(float(p.zig_glance) * 1.4, -1.0)
	_show_tw = create_tween()
	_show_tw.tween_method(_balloon_drop, 0.0, t2, t2)
	_show_tw.tween_callback(_balloon_impact)
	_show_tw.tween_interval(float(p.pancake_hold))
	_show_tw.tween_method(_balloon_pop, 0.0, 1.0, float(p.pop_sec)).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_show_tw.tween_callback(_balloon_dizzy)
	_show_tw.tween_interval(float(p.dizzy_fling))
	_show_tw.tween_callback(_balloon_shake)
	_show_tw.tween_interval(maxf(float(p.dizzy_sec) - float(p.dizzy_fling), float(p.shake_sec)))
	_show_tw.tween_callback(_end_show)


## 直直摔下去（t 秒）：從對準的地方落到落點，初速接著盪下來的、照重力越掉越快，身體拉長一點（摔扁前的對比）。
func _balloon_drop(t: float) -> void:
	var d: Dictionary = _bal.drop
	var p: Dictionary = _bal.p
	var land := _balloon_land()
	var start: Vector2 = d.start
	var k := clampf(t / float(d.t2), 0.0, 1.0)
	var pos := Vector2(lerpf(start.x, land.x, k), minf(start.y + float(d.v0) * t + 0.5 * float(d.g) * t * t, land.y))
	var stretch: Vector2 = p.drop_stretch
	_place_rotated(pos, 0.0, _target_scale(int(_bal.to)) * Vector2.ONE.lerp(stretch, k))
	_bal.pos = _body_center_world()


## 落地：位置還給尾巴錨點，壓成一張餅；窩邊揚起灰圈（坐在蛋上就只在腳邊噗一下）、羽毛炸開、閃一下。
func _balloon_impact() -> void:
	var p: Dictionary = _bal.p
	var to := int(_bal.to)
	Sfx.stop("balloon")
	Sfx.play("splat")
	if fx:
		fx.stop_streams()
	_pos_owned = false
	rotation = 0.0
	if _use_rig:
		_rig.release_tilt(0.15)   # 摔下去那段一直低頭盯著窩
	if _shown_level != to:
		_swap_to(to)
	_fit_pose(_target_scale(to), p.pancake)
	_flash(1.2, 0.03, 0.2)
	if fx == null:
		return
	var feet := position
	if lifted:
		fx.poof(feet, 6, 24.0, 0.45)
	else:
		fx.dust_ring(feet + Vector2(0.0, -4.0), float(p.dust_rx), 0.6)
		fx.puffs(feet + Vector2(-30.0, -6.0), Vector2(-1.0, -0.15), 8, 18.0, 0.5, 120.0, 25.0)
		fx.puffs(feet + Vector2(30.0, -6.0), Vector2(1.0, -0.15), 8, 18.0, 0.5, 90.0, 25.0)
	fx.feathers(_body_rect(0.2, 0.8, 0.4, 0.75), int(p.feathers), float(p.feather_px), float(p.feather_life), _puff_tint(), true)


## 從餅彈回原形（ELASTIC 由補間給）。
func _balloon_pop(u: float) -> void:
	var p: Dictionary = _bal.p
	var to := int(_bal.to)
	if _use_rig and u > 0.2:
		_rig.set_beak_open(false)
	var pancake: Vector2 = p.pancake
	_fit_pose(_target_scale(to), pancake.lerp(Vector2.ONE, u))


## 頭暈：三顆星繞著頭轉、頭輕輕晃；dizzy_fling 秒後甩頭（_balloon_shake）、星星甩出去。
func _balloon_dizzy() -> void:
	var p: Dictionary = _bal.p
	if _use_rig:
		_rig.head_shake(4.0, float(p.dizzy_fling))
	if fx:
		fx.dizzy(_dizzy_point, 3, 26.0, 8.0, 1.2, float(p.dizzy_sec), float(p.dizzy_fling))


func _balloon_shake() -> void:
	if _use_rig:
		_rig.head_shake(float(_bal.p.shake_deg), float(_bal.p.shake_sec))


func _dizzy_point() -> Vector2:
	return head_point() + Vector2(0.0, hit_rect().size.y * 0.12)


## 繞身體中心轉：中心放在 c、轉 rot、縮放 sc；轉過的身體＋頭＋帽子外框出了視窗就整隻推回來（連續的，不會跳）。
func _place_rotated(c: Vector2, rot: float, sc: Vector2) -> void:
	scale = sc
	rotation = rot
	var bc := _rig.body_center(_shown_level) if _use_rig else Vector2(0.0, -CELL * 0.5)
	position = c - (bc * sc).rotated(rot)
	var box := visual_box_world()
	var dx := maxf(2.0 - box.position.x, 0.0) - maxf(box.end.x - 398.0, 0.0)
	var dy := maxf(TOP_MARGIN - box.position.y, 0.0) - maxf(box.end.y - 500.0, 0.0)
	position += Vector2(dx, dy)


## 從 from 降到 to 要經過哪幾級（每拍一級）：級數比 max_beats 多就平均挑，最後一拍一定是 to。from == to 回空陣列。
static func deflate_beats(from: int, to: int, max_beats: int) -> Array:
	var all: Array = []
	for lv in range(from - 1, to - 1, -1):
		all.append(lv)
	if all.size() <= max_beats:
		return all
	if max_beats <= 1:
		return [to]
	var out: Array = []
	for i in max_beats:
		out.append(all[int(round(float(i + 1) * all.size() / max_beats)) - 1])
	return out


## 漏氣一拍：換小一級的圖（這一格就用新圖的尾巴長度貼線）、閃一下、從嘴噴一團氣；最後一拍掉羽毛。
func _deflate_beat(lv: int, p: Dictionary, last: bool, at_scale: Vector2, anchor: Vector2) -> void:
	_swap_to(lv)
	_show_pose(at_scale, Vector2.ONE, anchor)
	_flash(float(p.flash), 0.04, 0.16)
	Sfx.play("puff", 0.8, 7.0)   # 漏一口氣（A–C 消風；D 是氣球）
	if fx == null:
		return
	fx.puffs(_beak_world(), _puff_dir(), int(p.puffs), float(p.puff_px))
	if last:
		fx.feathers(_body_rect(0.25, 0.75, 0.3, 0.62), int(p.feathers), float(p.feather_px), float(p.feather_life), _puff_tint())


func _deflate_phew(p: Dictionary) -> void:
	Sfx.play("puff", 0.9, 4.0)
	if fx:
		fx.puffs(_beak_world(), _puff_dir(), 3, float(p.puff_px))
		fx.feathers(_body_rect(0.3, 0.7, 0.3, 0.6), 1, float(p.feather_px), float(p.feather_life), _puff_tint())


func _deflate_end(shake: float, shake_sec: float) -> void:
	if fx:
		fx.stop_streams()
	if _use_rig:
		_rig.set_beak_open(false)
		if shake > 0.0:
			_rig.head_shake(shake, shake_sec)


## 消風搖晃在第 t 秒：鼓的時候快速抖 ±tremble；之後以腳底為軸衰減擺盪，先往左（嘴那側）倒，往右（尾巴、視窗邊緣）的那半擺 right_lobe 倍；
## 最後 0.25 秒收到 0，回 idle 時不會一下彈正。
func _deflate_wobble(t: float, p: Dictionary, swell_sec: float, total: float) -> void:
	var deg := 0.0
	if t < swell_sec:
		deg = float(p.tremble_deg) * sin(TAU * 18.0 * t)
	else:
		var u := t - swell_sec
		deg = -float(p.wobble_deg) * exp(-float(p.wobble_decay) * u) * sin(TAU * float(p.wobble_hz) * u)
		if deg > 0.0:
			deg *= float(p.right_lobe)
	rotation = deg_to_rad(deg) * clampf((total - t) / 0.25, 0.0, 1.0)
	position.x = _pose_x - _lean_shift()


## 噴氣方向：嘴朝左（雞面向螢幕中央），稍微往上，跟著身體歪。
func _puff_dir() -> Vector2:
	return Vector2(-1.0, -0.25).rotated(rotation)


func _stream_source() -> Array:
	return [_beak_world(), _puff_dir()]


## 切件骨架讀哪個資料夾（角色包或雞的；畫不出 rig 回 ""）：收藏頁的試穿小預覽用同一套。
func rig_dir() -> String:
	if not _use_rig:
		return ""
	return _char_dir if _char_dir != "" else cfg.hen_dir


## 變身前（Main 換裝前）：把這個插槽現在戴的配件複製一份，等變身時化成星屑。
func capture_leaving(slot: String) -> bool:
	return _use_rig and _rig.capture_leaving(slot)


## 整隻變白（進化的剪影）：rig 的著色器；sheet 模式掛在自己身上。
func _set_white(v: float) -> void:
	if _use_rig:
		_rig.set_white(v)
		return
	if v <= 0.0:
		material = null
		return
	if not (material is ShaderMaterial):
		material = HenRig._new_mat()
	(material as ShaderMaterial).set_shader_parameter("white", v)


## 雞現在畫在哪（World，含帽子、轉圈、壓扁）：氣球飛的時候檢查不出框，測試也用。
func visual_box_world() -> Rect2:
	if not _use_rig:
		return hit_rect()
	return transform * _rig.content_box(_shown_level)


## 戴上新配件（Main 換裝後比出來的插槽，照 Juice.EQUIP_ORDER）：一件接一件「噗」地出現、掉下來壓扁、雞得意地抬一下喙。
## 不是演出狀態：不擋吃幣，只動配件插槽、頭（閒著才抬）跟特效層。sheet 模式畫不出配件，只在頭上噗一下。
## 換裝（Main 比出來的 [{slot, from, to}]）：A/B/C 照舊讓戴上的配件掉下來；D 排一場變身（等雞閒著才演）；
## 睡著、藏著（待機畫面）或畫不出配件就直接換好、不演。回傳 "none" / "drop" / "transform"。
func play_equip(changes: Array) -> String:
	var p := Juice.preset(cfg, "equip")
	if changes.is_empty() or p.get("none", false):
		return "none"
	if String(p.get("style", "")) in TRANSFORM_STYLES:
		if not will_transform():
			return "none"
		request_transform(changes)
		return "transform"
	var slots: Array = []
	for c in changes:
		if String(c.to) != "" and String(c.slot) in Juice.EQUIP_ORDER:
			slots.append(String(c.slot))
	if slots.is_empty():
		return "none"
	_play_drops(slots, p)
	return "drop"


## 這次換裝會不會演變身（D、畫得出配件、看得到、醒著）：Main 換裝前先問，要演才把舊配件複製一份留著化掉。
func will_transform() -> bool:
	return _use_rig and is_visible_in_tree() and state != "sleep" and String(Juice.preset(cfg, "equip").get("style", "")) in TRANSFORM_STYLES


## 有變身在等或在演（Main 用來鎖住收藏頁）。
func transform_busy() -> bool:
	return not _pending_transform.is_empty() or state == "transform"


## 排一場變身：新配件先閃著等（鬼影），佇列 hold 住；雞在吃就等飛到一半的硬幣落地再演，在演別的就排在下一個。
func request_transform(changes: Array) -> void:
	_pending_transform.append_array(changes)
	queue.hold("transform_pending")
	for c in changes:
		if String(c.to) != "" and String(c.slot) in Juice.EQUIP_ORDER:
			_rig.set_slot_await(String(c.slot), true)
	if state == "eat" and _flying == 0 and not _rig.busy:
		_to_idle()
	else:
		_try_pending.call_deferred()


## 變身（equip D）：粉紫光環、抬喙 → 轉三圈、緞帶、閃光柱 → 一件一件化掉／變出來 → 擺姿勢、放光、彩紙 → 收。
func _play_transform() -> void:
	var p := Juice.preset(cfg, "equip")
	if String(p.get("style", "")) not in TRANSFORM_STYLES:
		p = Juice.named("equip", "D")   # 排進來之後改了設定：照 D 演完
	var changes: Array = _pending_transform.duplicate()
	_pending_transform.clear()
	_begin_show("transform", p)
	Sfx.play("equip")
	queue.release("transform_pending")
	var skin_change := changes.any(func(c: Dictionary) -> bool: return String(c.slot) == "skin")
	if skin_change:
		self_modulate = _tint_before   # 換皮膚：擺姿勢那刻才換色
	var steps: Array = []
	for slot in Juice.EQUIP_ORDER:
		for c in changes:
			if String(c.slot) == slot:
				steps.append(c)
	print("[juice] equip %s（變身 %s）%s" % [p.name, p.style, ", ".join(PackedStringArray(changes.map(func(c: Dictionary) -> String: return "%s %s→%s" % [c.slot, c.from, c.to])))])
	match String(p.style):
		"smoke":
			_play_smoke(p, steps)
			return
		"pillar":
			_play_pillar(p, steps, skin_change)
			return
		"curtain":
			_play_curtain(p, steps)
			return
	var lv := _shown_level
	var base := _target_scale(lv)
	var a := _anchor(lv)
	var hover := _hop_room(float(p.hover_px))
	var spin := float(p.spin_sec)
	var items_sec := float(p.step_sec) * maxi(steps.size() - 1, 0) + float(p.item_sec)
	var pose: Vector2 = p.pose_scale
	pose.y = minf(pose.y, _max_stretch_y(lv))
	var total := float(p.intro_sec) + spin + items_sec + float(p.pose_sec) + float(p.pose_hold) + float(p.release_sec) + float(p.outro_sec)
	if _use_rig:
		_rig.show_tilt(float(p.intro_tilt), 0.0, 0.25)
	if fx:
		fx.aura(_body_center_world(), p.aura_in, p.aura_out, float(p.aura_r), 0.5, total - 1.1, 0.6, "hen", _body_center_world, float(p.aura_alpha))
		fx.sparkles(_body_rect(0.15, 0.85, 0.1, 0.8), int(p.twinkles), 16.0, 0.8)
	_show_tw = create_tween()
	_show_tw.tween_interval(float(p.intro_sec))
	_show_tw.tween_callback(_transform_spin_fx.bind(p, spin + items_sec + float(p.pose_sec)))
	_show_tw.tween_method(_transform_spin.bind(p, base, a, hover), 0.0, 1.0, spin)
	for i in steps.size():
		_show_tw.tween_callback(_transform_step.bind(steps[i], p))
		_show_tw.tween_interval(float(p.step_sec) if i < steps.size() - 1 else float(p.item_sec))
	if steps.is_empty():
		_show_tw.tween_interval(float(p.item_sec))
	_show_tw.tween_callback(_transform_pose_fx.bind(p, skin_change))
	_show_tw.tween_method(func(u: float) -> void: _show_pose(base, Vector2.ONE.lerp(pose, u), a), 0.0, 1.0, float(p.pose_sec)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_show_tw.tween_interval(float(p.pose_hold))
	var rel := float(p.release_sec)
	_show_tw.tween_method(func(t: float) -> void:
		_show_pose(base, Vector2.ONE + (pose - Vector2.ONE) * exp(-5.0 * t / rel) * cos(TAU * 1.6 * t / rel), a), 0.0, rel, rel)
	_show_tw.tween_callback(func() -> void:
		if _use_rig:
			_rig.release_tilt(0.3))
	_show_tw.tween_interval(float(p.outro_sec))
	_show_tw.tween_callback(_end_show)


## 轉圈（u 0–1）：scale.x = cos θ 的 2D 轉身（先快後慢，轉完面向左），浮起一點。
func _transform_spin(u: float, p: Dictionary, base: Vector2, anchor: Vector2, hover: float) -> void:
	var e := u * u * (3.0 - 2.0 * u)
	var sx := cos(TAU * float(p.spin_turns) * e)
	_spin_pose(base, sx, anchor, hover * sin(PI * u))


## 轉圈的姿勢：以腳底中心轉（不是尾巴錨點），鏡射時嘴那側在右邊——右邊伸出去的不能超過靜止時的尾巴尖（或視窗內 2 px）。
func _spin_pose(base: Vector2, sx: float, anchor: Vector2, lift: float) -> void:
	scale = Vector2(base.x * sx, base.y)
	var rest := _rest_pos_for(_shown_level)
	var box := _rig.body_box(_shown_level) if _use_rig else Rect2(-CELL / 2.0, -CELL, CELL, CELL)
	var limit := maxf(rest.x + box.end.x * base.x, 398.0)
	var ext := (box.end.x if sx >= 0.0 else -box.position.x) * absf(sx) * base.x
	position.x = minf(rest.x, limit - ext)
	if not (_lift and _lift.is_running()):
		position.y = anchor.y - lift


## 轉圈開始：兩條緞帶繞著往上（跟著雞）、窩邊冒閃光柱。
func _transform_spin_fx(p: Dictionary, sec: float) -> void:
	if fx == null:
		return
	var box := hit_rect()
	var r := minf(float(p.ribbon_r), JuiceFx.WINDOW.end.x - position.x - 10.0)
	fx.ribbons(position, p.ribbons, maxf(r, 20.0), box.size.y * 0.85, float(p.ribbon_turns), float(p.ribbon_w), sec, "hen", _ribbon_base)
	fx.column(Rect2(position.x - box.size.x * 0.3, position.y - 10.0, box.size.x * 0.6, 8.0), float(p.column_rate), float(p.column_px))


func _ribbon_base() -> Vector2:
	return position + Vector2(0.0, -4.0)


## 一件：脫掉的化成星屑往上飄；穿上的從上面以白色剪影飄下來、落定那刻「叮」。
func _transform_step(c: Dictionary, p: Dictionary) -> void:
	var slot := String(c.slot)
	if String(c.from) != "":
		_rig.dissolve_leaving(slot, float(p.dissolve_sec))
		if fx and String(c.to) == "":
			fx.sparkles(slot_rect_world(slot).grow(6.0), 12, 14.0, 0.7)
	if String(c.to) != "":
		_rig.materialize(slot, 0.0, float(p.drop_px) / maxf(scale.y, 0.001), _transform_landed.bind(slot, p))


func _transform_landed(slot: String, p: Dictionary) -> void:
	if fx == null:
		return
	var r := slot_rect_world(slot)
	fx.glint(Vector2(r.end.x - r.size.x * 0.2, r.position.y + r.size.y * 0.2), float(p.glint_px), 0.4)
	fx.sparkles(r.grow(6.0), 8, 14.0, 0.6)


## 擺姿勢：抬喙、背後放光（金、粉）、彩紙從頭上噴出來；換了皮膚就閃一下換成新顏色。
func _transform_pose_fx(p: Dictionary, skin_change: bool) -> void:
	if _use_rig:
		_rig.show_tilt(float(p.pose_tilt), 0.0, float(p.pose_sec))
	if skin_change:
		_flash(1.6, 0.06, 0.35)   # 閃完回到 _skin_tint（新的）
	if fx == null:
		return
	var c := _body_center_world()
	fx.rays(c, [Color(1.0, 0.86, 0.35), Color("#FF9BD2")], int(p.starburst), 160.0, 0.15, float(p.pose_hold) + 0.3, 0.4, 12.0)
	var top := hit_rect()
	fx.confetti(Vector2(top.get_center().x, top.position.y + top.size.y * 0.2), int(p.confetti), Vector2(-0.35, -1.0), 55.0, 1.6)

## 變身收尾（E、F、G 共用）：擺姿勢那刻放 pose_fx → 挺胸抬喙（TRANS_BACK）→ 停 → 晃回 → 頭擺正 → 收。
func _transform_finale(p: Dictionary, base: Vector2, a: Vector2, pose_fx: Callable) -> void:
	var pose: Vector2 = p.pose_scale
	pose.y = minf(pose.y, _max_stretch_y(_shown_level))
	_show_tw.tween_callback(pose_fx)
	_show_tw.tween_method(func(u: float) -> void: _show_pose(base, Vector2.ONE.lerp(pose, u), a), 0.0, 1.0, float(p.pose_sec)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_show_tw.tween_interval(float(p.pose_hold))
	var rel := float(p.release_sec)
	_show_tw.tween_method(func(t: float) -> void:
		_show_pose(base, Vector2.ONE + (pose - Vector2.ONE) * exp(-5.0 * t / rel) * cos(TAU * 1.6 * t / rel), a), 0.0, rel, rel)
	_show_tw.tween_callback(func() -> void:
		if _use_rig:
			_rig.release_tilt(0.3))
	_show_tw.tween_interval(float(p.outro_sec))
	_show_tw.tween_callback(_end_show)


## 雲、布幕後面換裝：舊配件一件一件被甩出去（第 i 件從 at 秒起、每件隔 0.25 秒，左上、右上輪流），新的趁機穿好（雞藏著看不到）。
func _swap_hidden(p: Dictionary, steps: Array, at: float, lift_dir := 1.0) -> void:
	var i := 0
	for c in steps:
		var slot := String(c.slot)
		if String(c.to) != "":
			_rig.set_slot_await(slot, false)
		if String(c.from) == "":
			continue
		var dir := Vector2(-0.55 if i % 2 == 0 else 0.35, -lift_dir).normalized()
		var spin := float(p.fling_spin) * (1.0 if i % 2 == 0 else -1.0)
		_side_tw.tween_callback(_rig.fling_leaving.bind(slot, get_parent() as Node2D, dir * float(p.fling_speed), spin, float(p.fling_sec))).set_delay(at + 0.25 * i)
		i += 1


# ---------------------------------------------------------------- 變身 E：煙霧

## 變身 E「煙霧」（2026-10-17 David：變身要有轉圈、星星以外的選項）：蹲一下 → 「碰」一團卡通雲把雞蓋住（雞藏起來）→
## 雲裡乒乒乓乓（雲抖、某一團鼓起來、雲邊噴小煙），舊配件從雲裡被甩出去、新的趁機穿好 → 雲散開，雞擺姿勢、頭上冒驚訝線、背後一點光。
func _play_smoke(p: Dictionary, steps: Array) -> void:
	var lv := _shown_level
	var base := _target_scale(lv)
	var a := _anchor(lv)
	var crouch: Vector2 = p.crouch_scale
	if _use_rig:
		_rig.show_tilt(float(p.intro_tilt), 0.0, float(p.crouch_sec))
	_show_tw = create_tween()
	_show_tw.tween_method(func(u: float) -> void: _show_pose(base, Vector2.ONE.lerp(crouch, u), a), 0.0, 1.0, float(p.crouch_sec)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_show_tw.tween_callback(_smoke_poof.bind(p, steps, base, a))
	_show_tw.tween_interval(float(p.poof_sec) + float(p.rumble_sec))
	_show_tw.tween_callback(_smoke_clear.bind(p))
	_transform_finale(p, base, a, _smoke_pose_fx.bind(p))


func _smoke_poof(p: Dictionary, steps: Array, base: Vector2, a: Vector2) -> void:
	_show_pose(base, Vector2.ONE, a)
	var box := visual_box_world()
	if _use_rig:
		_rig.visible = false
	var poof := float(p.poof_sec)
	var rumble := float(p.rumble_sec)
	var n := int(p.bumps)
	var bumps: Array = []
	for i in n:
		bumps.append(poof + rumble * (0.18 + 0.7 * float(i) / maxf(float(n - 1), 1.0)))
	var c := box.get_center()
	_side_tw = create_tween().set_parallel(true)
	if _use_rig:
		_swap_hidden(p, steps, poof + rumble * float(p.fling_at))
	if fx == null:
		return
	fx.cloud(c, box.size.x / 2.0 + float(p.cloud_pad), box.size.y / 2.0 + float(p.cloud_pad), poof, rumble, float(p.clear_sec), bumps, float(p.rumble_px))
	fx.puffs(c, Vector2.UP, 8, 34.0, 0.5, 170.0, 180.0)
	for i in n:
		_side_tw.tween_callback(_smoke_bump.bind(c, box.size, i)).set_delay(float(bumps[i]))


## 雲裡乒一下：雲邊往外噴一小團煙（往左上、上、左：右邊是視窗邊緣）。
func _smoke_bump(c: Vector2, size: Vector2, i: int) -> void:
	if fx == null:
		return
	var dir := Vector2.from_angle([-2.3, -1.57, -2.9][i % 3])
	fx.puffs(c + dir * size * 0.45, dir, 3, 22.0, 0.45, 90.0, 25.0)


## 雲散開：雞露出來（已經穿好），換了皮膚就閃一下換色，四周噴一圈煙。
func _smoke_clear(p: Dictionary) -> void:
	if _use_rig:
		_rig.visible = not _walk_hidden
	if self_modulate != _skin_tint:
		_flash(1.6, 0.06, 0.35)   # 換了皮膚：閃完回到新顏色
	if fx == null:
		return
	var box := visual_box_world()
	for k in 6:
		var dir := Vector2.from_angle(TAU * k / 6.0)
		if dir.x > 0.3:
			continue   # 右邊是視窗邊緣
		fx.puffs(box.get_center() + dir * box.size * 0.4, dir, 2, 26.0, 0.5, 90.0, 25.0)


func _smoke_pose_fx(p: Dictionary) -> void:
	if _use_rig:
		_rig.show_tilt(float(p.pose_tilt), 0.0, float(p.pose_sec))
	if fx == null:
		return
	fx.surprise_lines(head_point() + Vector2(0.0, -4.0), 0.8)
	fx.rays(_body_center_world(), [Color(1.0, 0.92, 0.6), Color.WHITE], int(p.starburst), 140.0, 0.15, float(p.pose_hold) + 0.2, 0.4, 10.0)


# ---------------------------------------------------------------- 變身 F：光柱

## 變身 F「光柱」：腳下畫出魔法陣 → 光柱從陣裡升起、雞浮起來變成白色剪影 → 舊的化掉、新的從光柱上面降下來扣上 →
## 光柱收成一條線、閃一下、魔法陣碎掉 → 雞落地、褪回原色、擺姿勢。
func _play_pillar(p: Dictionary, steps: Array, skin_change: bool) -> void:
	var lv := _shown_level
	var base := _target_scale(lv)
	var a := _anchor(lv)
	var hover := _hop_room(float(p.hover_px))
	var items_sec := float(p.step_sec) * maxi(steps.size() - 1, 0) + float(p.item_sec)
	var circle := float(p.circle_sec)
	var rise := float(p.rise_sec)
	var white_sec := float(p.white_sec)
	var collapse := float(p.collapse_sec)
	var held := white_sec + items_sec
	var col: Color = p.color
	var box := visual_box_world()
	var feet := position
	if fx:
		var rx := box.size.x / 2.0 + float(p.circle_pad)
		fx.magic_circle(feet + Vector2(0.0, -6.0), rx, rx * 0.3, col, circle, circle + rise + held + collapse, circle + rise + held + collapse + 0.7)
	if _use_rig:
		_rig.show_tilt(-6.0, 0.0, 0.3)
	_show_tw = create_tween()
	_show_tw.tween_interval(circle)
	_show_tw.tween_callback(func() -> void:
		if fx:
			fx.pillar(feet, box.size.x * float(p.pillar_w), col, rise, held, collapse))
	_show_tw.tween_method(func(u: float) -> void: _show_pose(base, Vector2.ONE, a, hover * u), 0.0, 1.0, rise).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_show_tw.tween_method(func(u: float) -> void:
		_set_white(float(p.white) * u)
		_show_pose(base, Vector2.ONE, a, hover), 0.0, 1.0, white_sec)
	for i in steps.size():
		_show_tw.tween_callback(_pillar_step.bind(steps[i], p))
		_show_tw.tween_interval(float(p.step_sec) if i < steps.size() - 1 else float(p.item_sec))
	if steps.is_empty():
		_show_tw.tween_interval(float(p.item_sec))
	_show_tw.tween_callback(_pillar_collapse.bind(p, skin_change))
	var land := float(p.land_sec)
	_show_tw.tween_method(func(u: float) -> void:
		_set_white(float(p.white) * (1.0 - u))
		_show_pose(base, Vector2.ONE, a, hover * (1.0 - u)), 0.0, 1.0, land).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_transform_finale(p, base, a, _pillar_pose_fx.bind(p))


## 光柱裡一件：舊的化掉；新的從光柱上面以白色剪影降下來，扣上那刻「叮」。
func _pillar_step(c: Dictionary, p: Dictionary) -> void:
	var slot := String(c.slot)
	if String(c.from) != "":
		_rig.dissolve_leaving(slot, float(p.dissolve_sec))
	if String(c.to) != "":
		_rig.materialize(slot, 0.0, float(p.drop_px) / maxf(scale.y, 0.001), _pillar_landed.bind(slot, p))


func _pillar_landed(slot: String, p: Dictionary) -> void:
	if fx:
		var r := slot_rect_world(slot)
		fx.glint(Vector2(r.end.x - r.size.x * 0.2, r.position.y + r.size.y * 0.2), float(p.glint_px), 0.4)


## 光柱收掉：閃一下（換了皮膚就換成新顏色）。
func _pillar_collapse(p: Dictionary, skin_change: bool) -> void:
	if skin_change:
		_flash(1.6, 0.06, 0.35)
	if fx:
		var col: Color = p.color
		fx.bloom(_body_center_world(), col.lightened(0.3), 150.0, 0.45)


func _pillar_pose_fx(p: Dictionary) -> void:
	if _use_rig:
		_rig.show_tilt(float(p.pose_tilt), 0.0, float(p.pose_sec))
	if fx:
		fx.ring(_body_center_world(), p.color, 140.0, 4.0, 0.5)


# ---------------------------------------------------------------- 變身 G：布幕

var _curtain: FxShape


## 變身 G「布幕」：舞台布幕從上面降下來、兩片拉上把雞蓋住（雞藏起來）→ 布後面窸窸窣窣（布鼓起來、下面揚灰），
## 舊配件從布幕上面被丟出去、新的趁機穿好 → 布幕「唰」地拉開，聚光燈打在穿好新衣服的雞身上、擺姿勢 → 布幕往上收走。
func _play_curtain(p: Dictionary, steps: Array) -> void:
	var lv := _shown_level
	var base := _target_scale(lv)
	var a := _anchor(lv)
	var box := visual_box_world()
	var x0 := maxf(box.position.x - 14.0, 4.0)
	var x1 := minf(box.end.x + 14.0, JuiceFx.WINDOW.end.x - 4.0)
	var top := maxf(box.position.y - 6.0, 30.0)
	var bottom := position.y + 4.0
	var drop := float(p.drop_sec)
	var close := float(p.close_sec)
	var rustle := float(p.rustle_sec)
	var open := float(p.open_sec)
	var life := drop + close + rustle + open + float(p.pose_sec) + float(p.pose_hold) + float(p.release_sec) + float(p.outro_sec) + 0.3
	_curtain = fx.curtain(Vector2((x0 + x1) / 2.0, top), x1 - x0, bottom - top, life) if fx else null
	_show_tw = create_tween()
	_show_tw.tween_method(_curtain_set.bind("drop"), 0.0, 1.0, drop).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_show_tw.tween_method(_curtain_set.bind("close"), 0.0, 1.0, close).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	_show_tw.tween_callback(_curtain_closed.bind(p, steps))
	_show_tw.tween_method(_curtain_rustle.bind(p, x1 - x0, bottom - top), 0.0, rustle, rustle)
	_show_tw.tween_callback(_curtain_open.bind(p, box))
	_show_tw.tween_method(_curtain_set.bind("close"), 1.0, 0.0, open).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_transform_finale(p, base, a, _curtain_pose_fx.bind(p))


func _curtain_set(v: float, key: String) -> void:
	if _curtain and is_instance_valid(_curtain):
		_curtain.p[key] = v


## 布幕合起來：雞藏起來，排好丟舊配件、換新的。
func _curtain_closed(p: Dictionary, steps: Array) -> void:
	if _use_rig:
		_rig.visible = false
		_side_tw = create_tween().set_parallel(true)
		_swap_hidden(p, steps, float(p.rustle_sec) * float(p.fling_at), 1.6)


## 布後面窸窸窣窣（t 秒）：bumps 個地方輪流鼓起來（左右交替、越來越下面），每鼓一下布幕下緣揚一點灰。
func _curtain_rustle(t: float, p: Dictionary, w: float, h: float) -> void:
	if _curtain == null or not is_instance_valid(_curtain):
		return
	var n := int(p.bumps)
	var rustle := float(p.rustle_sec)
	var bumps: Array = []
	for i in n:
		var t0 := rustle * (0.12 + 0.68 * float(i) / maxf(float(n - 1), 1.0))
		var u := clampf((t - t0) / 0.32, 0.0, 1.0)
		if u > 0.0 and u < 1.0:
			bumps.append([w * (-0.22 if i % 2 == 0 else 0.22), h * (0.35 + 0.15 * float(i % 3)), sin(PI * u)])
			if fx and not _curtain.p.has("dust_%d" % i):
				_curtain.p["dust_%d" % i] = true
				var at: Vector2 = _curtain.position + Vector2(w * (-0.22 if i % 2 == 0 else 0.22), h)
				fx.puffs(at, Vector2(-1.0 if i % 2 == 0 else 1.0, -0.3), 3, 18.0, 0.45, 80.0, 30.0)
	_curtain.p["bumps"] = bumps


## 拉開那刻：雞露出來（已經穿好），換了皮膚就閃一下換色，聚光燈打下來。
func _curtain_open(p: Dictionary, box: Rect2) -> void:
	if _use_rig:
		_rig.visible = not _walk_hidden
	if self_modulate != _skin_tint:
		_flash(1.6, 0.06, 0.35)
	if fx:
		var spot := float(p.open_sec) + float(p.pose_sec) + float(p.pose_hold) + float(p.release_sec)
		fx.spotlight(position, box.size.x * 1.15, 0.15, spot, 0.35, float(p.spot_alpha))


## 擺姿勢：抬喙；布幕在晃回那段往上收走。
func _curtain_pose_fx(p: Dictionary) -> void:
	if _use_rig:
		_rig.show_tilt(float(p.pose_tilt), 0.0, float(p.pose_sec))
	_side_tw = create_tween()
	_side_tw.tween_interval(maxf(float(p.pose_sec) + float(p.pose_hold) + float(p.release_sec) - 0.25, 0.0))
	_side_tw.tween_method(_curtain_set.bind("lift"), 0.0, 1.0, float(p.lift_sec)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _play_drops(slots: Array, p: Dictionary) -> void:
	print("[juice] equip %s %s" % [p.name, ",".join(PackedStringArray(slots))])
	Sfx.play("equip")
	if _equip_tw:
		_equip_tw.kill()
	if not _use_rig:
		if fx:
			fx.poof(head_point(), int(p.poof), float(p.poof_px), float(p.poof_life))
		return
	_equip_tw = create_tween().set_parallel(true)
	var stagger := float(p.stagger)
	var entry := float(p.entry_sec)
	for i in slots.size():
		var slot: String = slots[i]
		var drop_px := float(p.drop_px) * float({"hat": 1.0, "face": 0.4, "neck": 0.6}.get(slot, 0.5))
		if slot == "hat":
			drop_px = clampf(drop_px, 0.0, maxf(_visual_top() - TOP_MARGIN, 0.0))   # 掉下來的起點不出視窗上緣
		_rig.drop_in(slot, p, stagger * i, drop_px / maxf(scale.y, 0.001))
		_equip_tw.tween_callback(_equip_poof.bind(slot, p)).set_delay(stagger * i)
		_equip_tw.tween_callback(_equip_land.bind(slot, p)).set_delay(stagger * i + entry)
	_equip_tw.tween_callback(_equip_bob.bind(p)).set_delay(stagger * (slots.size() - 1) + entry + 0.04)


func slot_rect_world(slot: String) -> Rect2:
	var g := _rig.slot_rect_global(slot)
	if g.size == Vector2.ZERO:
		return Rect2(head_point(), Vector2.ZERO)
	var a := _to_world(g.position)
	return Rect2(a, _to_world(g.end) - a)


## 配件出現的那一下：在它（還在高處）的位置噗一團煙。
func _equip_poof(slot: String, p: Dictionary) -> void:
	if fx:
		fx.poof(slot_rect_world(slot).get_center(), int(p.poof), float(p.poof_px), float(p.poof_life))


## 落地：配件上閃幾顆火花；C 再從帽簷兩邊揚一點灰。
func _equip_land(slot: String, p: Dictionary) -> void:
	if fx == null:
		return
	var r := slot_rect_world(slot)
	fx.sparkles(r.grow(4.0), int(p.sparkles), 16.0, 0.5)
	var dust := int(p.dust)
	if dust > 0:
		var brim := Vector2(r.get_center().x, r.end.y)
		fx.puffs(brim - Vector2(r.size.x * 0.4, 0.0), Vector2(-1.0, -0.2), dust, 12.0, 0.4, 60.0, 30.0)
		fx.puffs(brim + Vector2(r.size.x * 0.4, 0.0), Vector2(1.0, -0.2), dust, 12.0, 0.4, 60.0, 30.0)


## 全部落地後：閒著就得意地抬一下喙（C 頭脹一下、身體晃一下）。
func _equip_bob(p: Dictionary) -> void:
	if state != "idle" or _rig.busy:
		return
	_rig.proud_bob(float(p.bob_deg), float(p.bob_sec), float(p.neck_pop))
	if float(p.body_jiggle) > 0.0:
		_rig.jiggle(float(p.body_jiggle), true)


# ---------------------------------------------------------------- 合成：吞下去再生出來（Juice.CRAFT A，2026-10-18/19 David）

## 這次合成能不能演吞下去再生出來：畫得出切件骨架（張嘴的頭）、看得到（不是待機畫面）、醒著、沒有另一場合成在等或在演。
func can_feast() -> bool:
	return _use_rig and is_visible_in_tree() and state != "sleep" and not feast_busy()


## 有合成在等或在演（Main 用來鎖住收藏頁）。
func feast_busy() -> bool:
	return not _pending_feast.is_empty() or state == "craft"


## 她在歇著：待機或睡著、沒有要吃的口、沒有硬幣在飛、rig 沒在演動作（Main 的動態 FPS：歇著才降到 IDLE_FPS，2026-12-17 perf-lag-fix）。
func resting() -> bool:
	return (state == "idle" or state == "sleep") and (queue == null or queue.is_empty()) and _flying == 0 \
		and not (_use_rig and _rig != null and _rig.busy)


## 窩裡的合成蛋開掉了：時間到了在等的平常的蛋，這時才生。
func nest_freed() -> void:
	nest_busy = false
	_try_pending.call_deferred()


## 喙尖（World 座標）：合成的材料飛進來的地方（2026-10-18 David：要飛進喙尖）。沒有切件骨架就用嘴裡那點。
func beak_world() -> Vector2:
	if _use_rig:
		return _to_world(_coin_layer.to_global(_rig.beak_tip_point()))
	return _beak_world()


## 喙朝哪裡（World 的單位向量，從嘴裡指向喙尖）：合成的材料最後一段順著喙的方向倒著飛進喙尖。
func beak_dir_world() -> Vector2:
	var d := beak_world() - _beak_world()
	return d.normalized() if d.length() > 0.5 else Vector2.LEFT


## 排一場合成：雞閒著就馬上演；在吃就等飛到一半的硬幣落地、在演別的就等那場演完（佇列 hold 住）。
## 開演時 ready.call()：Main 讓浮在合成格上的材料起飛，每件到嘴叫 feast_gulp。生蛋那刻 release.call(她腳底的 World 座標)：
## Main 放一顆合成蛋。中途被打斷（快照、離線、換角色）也一定會 release 一次，蛋照樣生出來。
## p = Juice.preset(cfg, "craft")；rarity / color = 合成出來那件的稀有度與顏色（魔法那段的光照它）。
func request_feast(p: Dictionary, rarity: String, color: Color, ready: Callable, release: Callable) -> void:
	_pending_feast = {"p": p, "rarity": rarity, "color": color, "ready": ready, "release": release}
	queue.hold("feast_pending")
	if state == "eat" and _flying == 0 and not (_use_rig and _rig.busy):
		_to_idle()
	else:
		_try_pending.call_deferred()


## 開演：抬頭、張嘴、脖子伸長一點等著接；叫 ready 讓材料起飛。
func _play_feast() -> void:
	_feast = _pending_feast
	_pending_feast = {}
	var p: Dictionary = _feast.p
	_begin_show("craft", p)
	queue.release("feast_pending")
	_feast["gulps"] = 0
	_feast["swell"] = 1.0
	_feast["lift"] = 0.0
	print("[juice] craft %s（吞下去再生出來 → %s）" % [p.get("name", "A"), _feast.rarity])
	var base := _target_scale(_shown_level)
	var a := _anchor(_shown_level)
	if _use_rig:
		_rig.show_tilt(float(p.open_tilt), 0.0, float(p.open_sec))
		_rig.set_beak_open(true)
	_show_tw = create_tween()
	_show_tw.tween_method(func(u: float) -> void: _show_pose(base, Vector2.ONE.lerp(FEAST_REACH, u), a),
		0.0, 1.0, float(p.open_sec)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var ready: Callable = _feast.ready
	if ready.is_valid():
		ready.call()


const FEAST_REACH := Vector2(0.97, 1.04)   # 張嘴接材料：脖子伸長一點（身體變高變瘦）


## 合成的材料第 i 件（0 起，共 n 件）進嘴：咕嚕一下、身體鼓一點（最後鼓到 swell）；最後一件閉嘴大口吞，接著演魔法。
func feast_gulp(_i: int, n: int) -> void:
	if state != "craft" or _feast.is_empty() or _feast.get("magic", false):
		return
	var p: Dictionary = _feast.p
	_feast.gulps = int(_feast.gulps) + 1
	var last := int(_feast.gulps) >= n
	Sfx.play("gulp", 0.85, 3.0)   # 吞材料：比硬幣低沉、大聲一點
	var from := float(_feast.swell)
	var to := lerpf(1.0, float(p.swell), float(_feast.gulps) / maxf(float(n), 1.0))
	_feast.swell = to
	var base := _target_scale(_shown_level)
	var a := _anchor(_shown_level)
	var reach_to := Vector2.ONE if last else FEAST_REACH   # 最後一口吞完脖子縮回來
	if _show_tw:
		_show_tw.kill()
	_show_tw = create_tween()
	_show_tw.tween_method(func(u: float) -> void:
		var k := lerpf(from, to, u) + 0.05 * sin(PI * u)   # 吞下去撐一下再回來
		_show_pose(base, FEAST_REACH.lerp(reach_to, u) * k, a), 0.0, 1.0, 0.18)
	if _use_rig:
		_rig.swallow(float(p.final_gulp_sec) if last else float(p.gulp_sec), Callable(), Callable(), not last)
	if fx:
		fx.sparkles(Rect2(beak_world() - Vector2(12.0, 12.0), Vector2(24.0, 24.0)), 3, 12.0, 0.35)
	if last:
		_feast["magic"] = true
		_show_tw.tween_interval(float(p.final_gulp_sec))
		_show_tw.tween_callback(_feast_magic)


## 元氣彈（照成品稀有度那組 r；2026-10-19 David 第三輪：魔法陣拿掉——跟換裝的光柱太像；改成像元氣彈，很多光球被吸進肚子，
## 要很戲劇化）：視窗各處的光球越來越密地被吸進肚子、肚子裡那團光越長越大；她慢慢抬頭、越吸越鼓、果凍一樣抖、發抖、浮起來、
## 越來越白（_feast_wobble 每格算），成品色的光環；傳說以上背後放光芒、身體周圍冒電（像超級賽亞人 2），
## 神話再加天雷（_feast_strike：像雷神索爾集雷）、灑金粉。第二輪拿掉往身上螺旋收的星星（看起來很亂）。
func _feast_magic() -> void:
	var p: Dictionary = _feast.p
	var r := _feast_tier()
	var sec := float(r.magic_sec)
	var rc: Color = _feast.color
	var base := _target_scale(_shown_level)
	var a := _anchor(_shown_level)
	var hover := _hop_room(float(r.hover_px))
	_feast["swell0"] = float(_feast.swell)
	_feast["flash_at"] = -10.0
	Sfx.play("charge")
	if _use_rig:
		_rig.tilt_to(float(p.gather_tilt), sec)
	if fx:
		var c := _body_center_world()
		var release := sec + _feast_release_sec(p)
		var total := release + 0.5   # 光環在蛋生出來之後再淡掉
		var box := visual_box_world()
		fx.aura(c, rc.lightened(0.45), rc, float(r.aura_r), sec * 0.5, total - sec * 0.5 - 0.4, 0.4, "hen", _body_center_world, float(r.aura_alpha))
		# 光球外圈用飽和的成品色、中心白：淺色桌面上也看得到（2026-10-19 實機：淡金、白的光球在白底上幾乎看不見）
		fx.gather(_belly_world(), int(r.orbs), sec, p.orb_px, p.orb_sec, float(p.orb_min_dist),
			[rc, rc.lightened(0.2), rc.lerp(Color(1.0, 0.95, 0.75), 0.3)], "hen", _belly_world)
		var cr: Array = r.core_r
		fx.core(_belly_world(), rc, float(cr[0]), float(cr[1]), sec, release, "hen", _belly_world)
		if int(r.rays) > 0:
			fx.rays(c, [rc.lightened(0.3), Color.WHITE], int(r.rays), float(r.aura_r) * 1.1, sec * 0.5, release - sec * 0.5, 0.5, 20.0, "hen", _body_center_world)
		if int(r.get("lightning", 0)) > 0:
			var bolt: Array = p.bolt_px
			fx.lightning(c, int(r.lightning), box.size.x * 0.48, box.size.y * 0.46, float(bolt[0]), float(bolt[1]),
				0.5, release - 0.5, 0.35, p.bolt_color, "hen", _body_center_world)
		if int(r.glitter) > 0:
			fx.glitter(Rect2(box.position.x, box.position.y - 24.0, box.size.x, 40.0), int(r.glitter), 12.0, sec + 0.8)
	var strikes := int(r.get("strikes", 0))
	if strikes > 0:   # 越後面越密
		_wobble_tw = create_tween().set_parallel(true)
		for i in strikes:
			_wobble_tw.tween_callback(_feast_strike).set_delay((0.08 + 0.84 * sqrt((i + 0.5) / strikes)) * sec)
	_show_tw = create_tween()
	_show_tw.tween_method(_feast_wobble.bind(r, base, a, hover, rc), 0.0, sec, sec)
	_show_tw.tween_callback(_feast_lay_seq)


## 肚子（World）：元氣彈的光球吸進來、肚子裡那團光的地方——身體中心往下一點。
func _belly_world() -> Vector2:
	return _body_center_world() + Vector2(0.0, hit_rect().size.y * 0.1)


## 元氣彈那段每格：越吸越鼓（charge_swell）、果凍抖（x、y 反相；振幅、頻率從 r.jiggle / r.hz 前一個數字長到後一個，
## 相位照頻率積分，加速不會跳）、發抖、浮起來、發成品色的光（一明一暗）、越來越白；天雷打到那一下整隻閃白。
func _feast_wobble(t: float, r: Dictionary, base: Vector2, anchor: Vector2, hover: float, rc: Color) -> void:
	var sec := maxf(float(r.magic_sec), 0.01)
	var u := clampf(t / sec, 0.0, 1.0)
	var j: Array = r.jiggle
	var hz: Array = r.hz
	var tr: Array = r.tremble
	var amp := lerpf(float(j[0]), float(j[1]), u)
	var w := sin(TAU * (float(hz[0]) * t + (float(hz[1]) - float(hz[0])) * t * t / (2.0 * sec)))
	var sw := float(_feast.swell0) + float(r.get("charge_swell", 0.0)) * u * u
	_feast.swell = sw
	_feast["t"] = t
	var flash := exp(-(t - float(_feast.get("flash_at", -10.0))) * 10.0)
	var lift := hover * (1.0 - pow(1.0 - minf(u * 2.5, 1.0), 2.0))
	_feast.lift = lift
	rotation = deg_to_rad(lerpf(float(tr[0]), float(tr[1]), u) * sin(TAU * 17.0 * t))
	_show_pose(base, Vector2(sw * (1.0 + amp * w), sw * (1.0 - amp * w)), anchor, lift)
	var g := float(r.glow) * (0.6 + 0.4 * sin(TAU * 3.0 * t)) * minf(u * 3.0, 1.0)
	var br := 1.0 + 0.3 * u + 0.6 * flash
	self_modulate = _skin_tint.lerp(rc.lightened(0.35), g) * Color(br, br, br)
	_set_white(minf(float(r.white) * u * u * (0.75 + 0.25 * sin(TAU * 5.0 * t)) + 0.6 * flash, 1.0))


## 神話的天雷（2026-10-19 David 第三輪：最高級要更多電，像雷神索爾集雷）：從視窗頂上劈一道粗的雷打在她頭上，
## 打到的地方一團白光，她整隻閃白一下（_feast_wobble 看 flash_at）。
func _feast_strike() -> void:
	if state != "craft" or _feast.is_empty():
		return
	_feast["flash_at"] = float(_feast.get("t", 0.0))
	if fx == null:
		return
	var head := Vector2(visual_box_world().get_center().x + randf_range(-18.0, 18.0), _visual_top() + 14.0)
	var sky := Vector2(clampf(head.x + randf_range(-150.0, 110.0), 16.0, JuiceFx.WINDOW.end.x - 16.0), -12.0)
	fx.strike(sky, head, randf_range(0.8, 1.25), 0.18, _feast.p.bolt_color)
	Sfx.play("zap")
	fx.bloom(head, Color(0.85, 0.95, 1.0), 46.0, 0.25)


## 魔法演完到蛋生出來（生蛋「pop」那格）要幾秒：落回原本的樣子 settle_sec ＋ 生蛋動作到 pop（HenRig.lay 的 62%）。
func _feast_release_sec(p: Dictionary) -> float:
	return float(p.settle_sec) + float(p.lay_sec) * 0.62


## 生蛋（2026-10-19 David 第五輪：跟平常生蛋一模一樣——蛋生在她屁股底下、她坐在蛋上，只是蛋有成品稀有度色的光；
## 玩家點了才破殼）：元氣彈演完先落回原本的樣子（settle_sec：不鼓、不浮、不白、頭回正），再演平常的生蛋動作
## （HenRig.lay，lay_sec 秒：鼓起來、憋住、壓扁、pop）；pop 那格叫 release（_feast_pop：Main 在窩裡放合成蛋、把她頂上去），
## 動作做完收。
func _feast_lay_seq() -> void:
	var p: Dictionary = _feast.p
	var base := _target_scale(_shown_level)
	var a := _anchor(_shown_level)
	var sw := float(_feast.swell)
	var lift := float(_feast.lift)
	var mod0 := self_modulate
	var white0 := _rig.white() if _use_rig else 0.0
	var settle := maxf(float(p.settle_sec), 0.01)
	rotation = 0.0
	if _use_rig:
		_rig.tilt_to(0.0, settle)
	_show_tw = create_tween()
	_show_tw.tween_method(func(u: float) -> void:
		var e := u * u * (3.0 - 2.0 * u)
		_show_pose(base, Vector2.ONE * lerpf(sw, 1.0, e), a, lift * (1.0 - e))
		self_modulate = mod0.lerp(_skin_tint, e)
		_set_white(white0 * (1.0 - e)), 0.0, 1.0, settle)
	_show_tw.tween_callback(func() -> void:
		Sfx.play("egg_squawk")   # 合成蛋也一樣：先叫，再「啵」
		if _use_rig:
			_rig.lay(float(p.lay_sec), _feast_pop, _end_show)
		else:
			_feast_pop()
			_end_show())


## 生蛋 pop 那格：窩上一團成品色的光（肚子裡那團光這時剛好收掉），叫 release（Main 在窩裡放一顆成品色光環的合成蛋、
## 「啵」地彈出來、把她頂到蛋上，跟平常生蛋一樣）。
func _feast_pop() -> void:
	if fx:
		fx.bloom(position + Vector2(0.0, -10.0), (_feast.color as Color).lightened(0.3), 70.0, 0.45)
	_feast_release_now(position)


## 叫 release（一場只叫一次，at = 她腳底：蛋從這裡生出來）：正常是「啵」那刻；被打斷時由 _abort_show 叫，蛋照樣生出來。
func _feast_release_now(at := Vector2.INF) -> void:
	if _feast.is_empty() or _feast.get("released", false):
		return
	_feast["released"] = true
	var release: Callable = _feast.release
	if release.is_valid():
		release.call(position if at == Vector2.INF else at)


## 還在等的合成（還沒開演就離線）：不等了，蛋直接生出來。
func _feast_drop_pending() -> void:
	if _pending_feast.is_empty():
		return
	var job := _pending_feast
	_pending_feast = {}
	queue.release("feast_pending")
	var release: Callable = job.release
	if release.is_valid():
		release.call(position)


## 魔法那段用成品稀有度的那組（普通合不出來；不認得的退回稀有那組）。
func _feast_tier() -> Dictionary:
	var p: Dictionary = _feast.p
	var r: Variant = p.get(String(_feast.rarity))
	return r if r is Dictionary else p.get("rare", {})


## 回 idle 後順便接續待播的演出（_to_idle 一律是呼叫端的最後一句）。
func _to_idle() -> void:
	_set_state("idle")
	speed_scale = 1.0
	_show_idle_shape()
	_try_pending()


## 閒置外形：有坐姿圖時四級都停在 hen_sit_4 對應格 + 呼吸（雞常駐窩裡，Lv1 也坐）；
## 只有站姿 hen_fat_4 時 Lv1 播 idle 動畫、Lv2+ 停在 fat 對應格；兩張都沒有就只播 idle。
## 消風中也會被叫到（鼓完那一下換外形），那時不開呼吸，免得跟消風的 scale 補間打架。
func _show_idle_shape() -> void:
	if _use_rig:
		_rig.set_sleep(false)
	if _use_rig or _has("sit") or (_has("fat") and _shown_level >= 2):
		_show_shape_frame(_shown_level)
		if state == "idle":
			_start_breath()
	else:
		_stop_breath()
		play("idle")


func _show_shape_frame(lv: int) -> void:
	_stop_breath()
	if _use_rig:
		_rig.set_level(lv)
		stop()
		animation = "blank"
		return
	var anim := _shape_anim()
	play(anim)
	set_frame_and_progress(clampi(lv, 1, SPEC[anim]) - 1, 0.0)
	pause()


func _start_breath() -> void:
	_stop_breath()
	var base := _target_scale(_shown_level)
	_breath = create_tween().set_loops()
	_breath.tween_property(self, "scale:y", base.y * 1.03, BREATH_SEC).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_breath.tween_property(self, "scale:y", base.y, BREATH_SEC).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _stop_breath() -> void:
	if _breath:
		_breath.kill()
		_breath = null


## 球形的「嚼」：壓扁再彈回（腳底不動，因為 offset 把底邊對到原點）；結束時若佇列空就回 idle。
func _chomp_once(sec: float) -> void:
	_stop_breath()
	if _chomp:
		_chomp.kill()
	var base := _target_scale(_shown_level)
	scale = base
	_chomp = create_tween()
	_chomp.tween_property(self, "scale", Vector2(base.x * 1.08, base.y * 0.9), sec * 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_chomp.tween_property(self, "scale", base, sec * 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_chomp.tween_callback(_on_chomp_done)


func _on_chomp_done() -> void:
	if state == "eat" and _eat_done():
		_to_idle()
	elif state == "idle":
		_start_breath()


func _restart(anim_name: String) -> void:
	_stop_breath()
	if anim_name != _eat_anim or state != "eat":
		_cancel_toss()
	stop()
	play(anim_name)


func _cancel_toss() -> void:
	if _toss:
		_toss.kill()
		_toss = null
	_coin.visible = false
	for tw in _pool_tweens.values():
		tw.kill()
	_pool_tweens.clear()
	_coin_u.clear()
	for c in _pool:
		c.visible = false
	_mouth_coin = null
	_flying = 0


func _set_state(s: String) -> void:
	if s != state:
		print("[hen] %s → %s" % [state, s])
		state = s
		if s != "idle":
			_alive_cancel()   # 離開閒著：眨眼、歪頭馬上收（下一個動作從擺正的頭開始）
			_dance_stop()     # the party dance too (the next action owns rotation / position)
		if s != "eat":
			_meal_coins = 0   # 這一餐吃完（或被打斷）：下一枚又是「只有一枚」
		state_changed.emit(s)


func _target_scale(lv: int) -> Vector2:
	return Vector2.ONE * BASE_SCALE * _scales[clampi(lv, 1, _scales.size()) - 1]


## 直接定在這一級（快照）：目標與畫面同步，不演。睡著時 rig 也換成這一級（閉眼的頭）。
func _snap_level(lv: int) -> void:
	level = clampi(lv, 1, _scales.size())
	_shown_level = level
	_stop_breath()
	scale = _target_scale(_shown_level)
	if not (_lift and _lift.is_running()):
		position = _rest_pos()   # 每級坐姿高度（SEAT_ADJ_FAT）
	if state == "idle":
		_show_idle_shape()
	elif state == "sleep" and _use_rig:
		_rig.set_level(_shown_level)
		_rig.set_sleep(true)
	_set_glow(_shown_level == _scales.size() or _skin_glow)


func _set_glow(on: bool) -> void:
	if _glow:
		_glow.kill()
		_glow = null
	if on:
		_glow = create_tween().set_loops()
		_glow.tween_property(self, "self_modulate", _skin_tint * Color(1.0, 0.92, 0.6), 0.6)
		_glow.tween_property(self, "self_modulate", _skin_tint, 0.6)
	else:
		self_modulate = _skin_tint


# ---------------------------------------------------------------- Claude 在想事情（2026-10-18 David；2026-10-19 定案；手感數字在 Juice.THINK）
# Claude 在忙、她沒在吃 → 頭旁邊冒泡泡，點點一顆一顆變多（"..." → "......"），偶爾抬頭想一下。
# 回覆落地（tick）：這一趟的第一則 → 點點變燈泡 →「噗」散成小雲 → 吃這則的代幣（硬幣先 hold 到噗完）；之後的回覆 → 泡泡直接噗 → 吃。
# 吃的時候不冒泡泡；吃完 Claude 還在忙，點點泡泡再冒出來。Claude 停下來問你 →「?」、硬幣先等；你回了 → 燈泡 → 噗 → 吃。
# 不改任何既有的動作：泡泡是特效層（owner "think"），抬頭用 HenRig.ponder（不佔 busy，硬幣、啄地、演出一來就讓它們）。

const THINK_HEAD_SHEET := Vector2(46.0, 8.0)   # 沒有 rig（sprite sheet 退路）：頭頂前緣在格內哪裡（64 格制，原圖面向右）

var think_veto: Callable          # Main 塞：回 true 就先把泡泡藏起來（獎品卡在她頭上）
var _claude := "idle"             # Claude 的總狀態（ClaudeStatus）：busy / waiting / idle
var _think_p := {}                # Juice.preset(cfg, "think")：狀態變了才查
var _think_mode := ""             # "" 沒泡泡／"dots" 想事情／"bulb" 燈泡（等著噗）／"land" 回覆到了（點點等著噗）／"ask" Claude 在問你
var _think_t := 0.0               # 進這個模式幾秒（遊戲時間）
var _think_age := 0.0             # 這顆泡泡冒出來幾秒
var _think_idle := 0.0            # Claude 閒下來幾秒：緩衝 grace_sec 再收，免得一閃一閃
var _task_new := false            # 這一趟還沒亮過燈泡（Claude 從閒著開始忙）：下一則回覆換燈泡
var _held := false                # 硬幣是不是被這裡 hold 住（"think"）
var _eat_quiet := 99.0            # 多久沒在很快吃了（秒；想事情慢慢啄的那幾口不算）
var _eat_is_nibble := false       # 現在吃的這口是想事情慢慢啄的（CoinQueue.last_bite_was_nibble）
var _think_fx: FxShape            # 泡泡
var _think_c := Vector2.INF       # 泡泡中心（平滑過的 World 座標；INF = 下一格直接定位）
var _think_head := Vector2.ZERO   # 坐好時頭頂前緣（World）：泡泡的小尾巴朝這裡
var _think_hat := Rect2()         # 帽子（相對雞的位置；頭擺正、閒著時才更新）
var _ponder_in := 0.0             # 再過幾秒抬頭想下一下
var _ponder_rest := 0.0           # 剛做完別的事（啄、吃、演出）：先等這麼久才抬頭
var _think_rng := RandomNumberGenerator.new()


## Claude 的狀態變了（TokenEngine / EventTailer 的 claude_state）：記下來，_process 每格照著換泡泡。
## 從閒著開始忙 = 新的一趟（第一則回覆換燈泡）。
func set_claude_state(s: String) -> void:
	if _claude == "idle" and s != "idle":
		_task_new = true
	_claude = s
	_think_p = Juice.preset(cfg, "think")
	if queue != null:
		queue.set_work_state(s)   # 想事情慢慢啄（CoinQueue：忙 = 留尾巴、先借；問你 = 停；做完 = 吃完清掉）


## Claude 的一則回覆落地了（tick，在這則的 count 前面）：點點泡泡在 → 硬幣先 hold 住，這一趟第一則換燈泡（bulb）、
## 之後的停一下（land），_process 時間到就「噗」、放硬幣。沒有泡泡（在吃、藏起來）就照常吃。
func think_reply(_sessions: int) -> void:
	if _think_mode != "dots" or not is_instance_valid(_think_fx) or think_alpha() < 0.5:
		return
	_hold_coins(true)
	_set_think_mode("bulb" if _task_new else "land")
	_task_new = false


## 現在冒的是什麼泡泡（測試、審片看）。
func think_mode() -> String:
	return _think_mode


## The agent's state as this pet knows it: "busy" / "waiting" / "idle" (PetQuips).
func claude_state() -> String:
	return _claude


## Claude 還在做事（在忙或在問你）：連吃計數器靠這個決定收不收（2026-12-03 Daniel：雞在想事情不斷連吃）。
func claude_working() -> bool:
	return _claude != "idle"


## 泡泡佔的範圍（World；沒泡泡、看不到 = 空的）：「?」冒出來時點泡泡也跳到在等你的視窗（Main，2026-11-27）。
func think_rect() -> Rect2:
	if _think_mode == "" or not is_instance_valid(_think_fx) or think_alpha() < 0.5 or _think_c == Vector2.INF:
		return Rect2()
	var half: Vector2 = _think_p.get("size", Vector2(30.0, 21.0))
	return Rect2(_think_c - half * 1.25, half * 2.5)


## 每格：多久沒在吃、照 Claude 的狀態換泡泡、燈泡／停一下的時間到了就噗、閒下來的緩衝、抬頭的節奏。
func _process(delta: float) -> void:
	if state != "eat":
		_eat_is_nibble = false
	# 想事情慢慢啄（2026-12-07）不算在吃：點點泡泡照冒、啄的時候也不噗；回覆的那一陣（很快吃）才算
	if (state == "eat" and not _eat_is_nibble) or (queue.is_burst_active() and not queue.held()):
		_eat_quiet = 0.0
	else:
		_eat_quiet += delta
	_hungry_step(delta)
	_alive_step(delta)
	_shiny_step(delta)
	_bond_step(delta)
	if _think_p.is_empty():
		return
	if _think_p.get("off", false):
		if _think_mode != "":
			_think_finish(false)
		return
	_think_t += delta
	_think_age += delta
	_think_idle = _think_idle + delta if _claude == "idle" else 0.0
	var quiet := _think_idle >= float(_think_p.get("grace_sec", 0.6)) and _think_age >= float(_think_p.get("min_show_sec", 1.2))
	var hold := float(_think_p.get("eat_hold_sec", 0.8))
	match _think_mode:
		"bulb", "land":
			if think_alpha() < 0.5:
				_think_finish(false)   # 演出、睡著、藏起來：不演了，硬幣放掉
			elif _claude == "waiting":
				_set_think_mode("ask")   # 這則回覆是在問你：換成「?」，硬幣繼續等
			elif _think_t >= float(_think_p.get("aha_sec" if _think_mode == "bulb" else "settle_sec", 0.5)):
				_think_finish(true)
		"ask":
			if _claude == "busy":
				_set_think_mode("bulb")   # 你回了：燈泡 → 噗 → 吃
				_task_new = false
			elif _claude == "idle" and quiet:
				_think_finish(false)   # Claude 不做了：「?」縮掉，照吃
		"dots":
			if _claude == "waiting":
				_hold_coins(true)
				_set_think_mode("ask")
			elif _claude == "idle":
				if quiet:
					_think_finish(false)
			elif _eat_quiet < hold:
				_think_finish(think_alpha() >= 0.5)   # 沒等到 tick 就在吃了（別的 session 的硬幣）：噗掉
			elif bool(_think_p.get("ponder", false)):
				_ponder_step(delta)
		_:
			if _claude == "waiting":
				_think_open("ask")
				if _think_mode == "ask":
					_hold_coins(true)
			elif _claude == "busy" and _eat_quiet >= hold:
				_think_open("dots")


## 冒一顆新泡泡（點點或「?」）；沒有特效層（測試）就不冒。
func _think_open(m: String) -> void:
	if fx == null:
		return
	var q := _think_p.duplicate()
	q["vis"] = think_alpha
	q["tail"] = _think_tail
	_think_c = Vector2.INF
	_think_fx = fx.think_bubble(_think_src, q)
	_think_age = 0.0
	_think_idle = 0.0
	var sd := int(_think_p.get("seed", 0))
	if sd != 0:
		_think_rng.seed = sd
	else:
		_think_rng.randomize()
	_ponder_in = float(_think_p.get("ponder_first", 1.2))
	_ponder_rest = 0.0
	_set_think_mode(m)


## 換泡泡裡的東西（點點／燈泡／「?」）；不是在想（點點）就不抬頭。
func _set_think_mode(m: String) -> void:
	if m != _think_mode and m in ["bulb", "ask"]:
		Sfx.play(m)   # 想到了「叮」／Claude 在問你（這聲最有用：提醒你回去看終端機）
	_think_mode = m
	_think_t = 0.0
	if is_instance_valid(_think_fx):
		_think_fx.p["mode"] = m
	if m != "dots" and _use_rig:
		_rig.end_ponder(0.3)


## 收泡泡：poof =「噗」散成一團一團小雲（回覆到了）；不然安靜縮掉（閒下來、藏起來）。硬幣放開；噗完先等 eat_hold_sec 才再冒點點。
func _think_finish(poof: bool) -> void:
	if is_instance_valid(_think_fx):
		if poof and fx != null:
			fx.think_done(_think_fx)
			Sfx.play("puff")
		else:
			_think_fx.stop(float(_think_p.get("out_sec", 0.25)))
	_think_fx = null
	_think_mode = ""
	_think_t = 0.0
	_hold_coins(false)
	if poof:
		_eat_quiet = 0.0
	if _use_rig:
		_rig.end_ponder(0.3)


## 硬幣先等（燈泡、「?」、回覆到了那一下）／放開。原因叫 "think"，CoinQueue 其他原因（演出、睡覺）各管各的。
func _hold_coins(on: bool) -> void:
	if on == _held:
		return
	_held = on
	if on:
		queue.hold("think")
	else:
		queue.release("think")


## 泡泡現在該多不透明（0 = 先藏起來）：看不到她（待機畫面）、睡著、大演出、被氣球帶著飛、獎品卡在頭上 → 0；
## 其他時候跟著她的透明度（待機畫面結束她淡入時一起出來）。
func think_alpha() -> float:
	if not is_visible_in_tree() or state == "sleep" or state in SHOWS or _pos_owned:
		return 0.0
	if think_veto.is_valid() and bool(think_veto.call()):
		return 0.0
	return modulate.a


## 泡泡中心（World；FxShape 每格問）。只看坐好不動時的姿勢（不跟著啄、吃、呼吸、被蛋頂一下）；換級、被蛋頂高、換帽子才滑過去。
func _think_src() -> Vector2:
	var want := _think_layout()
	if _think_c == Vector2.INF or think_alpha() <= 0.01:
		_think_c = want
	else:
		_think_c = _think_c.lerp(want, 1.0 - exp(-12.0 * get_process_delta_time()))
	return _think_c


func _think_tail() -> Vector2:
	return _think_head


## 泡泡該在哪（World 中心）：坐好時頭頂前緣（喙那側；她面向左）+ offset；跟帽子重疊就挪到帽子左邊；
## 夾在視窗裡（留邊給彈出來、啵）。順便記下頭頂前緣（_think_head）給小尾巴。
func _think_layout() -> Vector2:
	return _bubble_layout(_think_p)


## p = 那顆泡泡的手感數字（size、offset）：想事情的（Juice.THINK）、餓了的（Juice.HUNGRY）共用。
func _bubble_layout(p: Dictionary) -> Vector2:
	var lv := _shown_level
	var rest := _rest_pos_for(lv)
	var sc := _target_scale(lv)
	var head: Vector2
	if _use_rig:
		var front := (_rig.anchor_local(lv, "beak").x + _rig.anchor_local(lv, "eye").x) * 0.5
		head = rest + Vector2(front, _rig.body_box(lv).position.y) * sc
		if state == "idle" and _rig.head_at_rest():
			var hat := slot_rect_world("hat")
			_think_hat = Rect2(hat.position - position, hat.size) if hat.has_area() else Rect2()
	else:
		head = rest + Vector2(UNIT / 2.0 - THINK_HEAD_SHEET.x, THINK_HEAD_SHEET.y - UNIT) * K * sc
	_think_head = head
	var half: Vector2 = p.get("size", Vector2(30.0, 21.0))
	var off: Vector2 = p.get("offset", Vector2(-40.0, -36.0))
	var c := head + off
	if _think_hat.has_area():
		var hat_now := Rect2(rest + _think_hat.position, _think_hat.size)
		if Rect2(c - half, half * 2.0).grow(4.0).intersects(hat_now):
			c.x = hat_now.position.x - half.x - 6.0
	var m := half * 1.25 + Vector2(4.0, 4.0)
	var b := JuiceFx.BOUNDS
	c.x = clampf(c.x, b.position.x + m.x, b.end.x - m.x)
	c.y = clampf(c.y, b.position.y + m.y, b.end.y - m.y)
	return c


## 抬頭想一下（B / C）：只在閒著、頭空著、沒在盯蛋、看得到的時候；剛做完別的事先等 ponder_rest_sec。
## 閒著變成別的（硬幣要來了）時還抬著頭：0.12 秒放下（硬幣飛到六成才開始動頭，不會跳一下）。
func _ponder_step(delta: float) -> void:
	if not _use_rig:
		return
	var can := state == "idle" and _rig_free() and _egg_watch <= 0.0 and not _pos_owned and is_visible_in_tree()
	if not can:
		if state != "idle" and _rig.ponder_active():
			_rig.end_ponder(0.12)
		_ponder_rest = float(_think_p.get("ponder_rest_sec", 1.5))
		return
	if _ponder_rest > 0.0:
		_ponder_rest -= delta
		return
	_ponder_in -= delta
	if _ponder_in > 0.0:
		return
	if not _rig.head_at_rest():
		_ponder_in = 0.3
		return
	var up := _think_pick(_think_p.get("ponder_up_deg", 4.0))
	var t_in := float(_think_p.get("ponder_in_sec", 0.7))
	var hold := _think_pick(_think_p.get("ponder_hold_sec", 1.2))
	var t_out := float(_think_p.get("ponder_out_sec", 0.8))
	_rig.ponder(up, t_in, hold, t_out, float(_think_p.get("ponder_nod_deg", 0.0)))
	_ponder_in = t_in + hold + t_out + _think_pick(_think_p.get("ponder_every", 5.0))


## 手感數字：[a, b] = 在 a～b 之間挑一個；單一數字就是它。
func _think_pick(v: Variant) -> float:
	if v is Array and v.size() == 2:
		return _think_rng.randf_range(float(v[0]), float(v[1]))
	return float(v)


# ---------------------------------------------------------------- 餓了（2026-12-08 David；HungerNudge；手感數字在 Juice.HUNGRY）
# 每週額度 24 小時內重置、還剩 10% 以上（Main／CoopHen 每秒算好用 set_hungry 告訴她）→ 頭旁邊冒泡泡：硬幣＋紅色「!」。
# 醒著、閒著 = 漫畫對話框（speak）；睡著（打盹、蓋被子）= 作夢的雲（dream）。她在想、在吃、演出、被氣球帶走、獎品卡在頭上 → 先收起來。
# 跟想事情的泡泡同一個位置（兩顆不會同時在）；不出聲、不改任何動作。滑鼠移上去的字由 Main／CoopHen 顯示（hungry_rect）。

var _hungry := false              # 現在該提醒（Main／CoopHen 說的）
var _hungry_bed := Vector2.INF    # 她藏在被子裡時泡泡從哪冒（World；INF = 沒有床）
var _hungry_p := {}               # Juice.preset(cfg, "hungry")：冒泡泡時查
var _hungry_mode := ""            # "" 沒泡泡／"speak" 對話框／"dream" 作夢
var _hungry_next := ""            # 現在想冒哪一種
var _hungry_wait := 0.0           # 想冒這一種幾秒了：滿 grace_sec 才冒，免得一閃一閃
var _hungry_fx: FxShape
var _hungry_c := Vector2.INF      # 泡泡中心（平滑過的 World 座標）
var _hungry_head := Vector2.ZERO  # 小尾巴朝哪（World）


## Main／CoopHen 每秒說一次：現在該不該提醒；bed = 她藏在被子裡時床頭的位置（World），沒有就不給。
func set_hungry(on: bool, bed := Vector2.INF) -> void:
	_hungry = on
	_hungry_bed = bed


## 現在冒的是哪一種（"" / "speak" / "dream"；測試、滑鼠移上去看）。
func hungry_mode() -> String:
	return _hungry_mode


## 泡泡佔的範圍（World；沒泡泡 = 空的）：滑鼠移上去顯示那句話。
func hungry_rect() -> Rect2:
	if _hungry_mode == "" or not is_instance_valid(_hungry_fx) or _hungry_c == Vector2.INF:
		return Rect2()
	var half: Vector2 = _hungry_p.get("size", Vector2(34.0, 21.0))
	return Rect2(_hungry_c - half * 1.25, half * 2.5)


func _hungry_want() -> String:
	if not _hungry or fx == null or state in SHOWS or _pos_owned:
		return ""
	if think_veto.is_valid() and bool(think_veto.call()):
		return ""
	if not is_visible_in_tree():
		return "dream" if _hungry_bed != Vector2.INF else ""
	if state == "sleep" or napping():
		return "dream"
	if _claude != "idle" or _think_mode != "" or state == "eat" or _eat_quiet < float(_hungry_p.get("eat_hold_sec", 1.5)):
		return ""
	return "speak"


func _hungry_step(delta: float) -> void:
	var want := _hungry_want()
	if want != _hungry_next:
		_hungry_next = want
		_hungry_wait = 0.0
	else:
		_hungry_wait += delta
	if want == _hungry_mode:
		return
	if _hungry_mode != "":
		if is_instance_valid(_hungry_fx):
			_hungry_fx.stop(float(_hungry_p.get("out_sec", 0.25)))
		_hungry_fx = null
		_hungry_mode = ""
	elif _hungry_wait >= float(_hungry_p.get("grace_sec", 0.6)):
		_hungry_p = Juice.preset(cfg, "hungry")
		if _hungry_p.get("off", false):
			return
		var q := _hungry_p.duplicate()
		q["vis"] = _hungry_alpha
		q["tail"] = _hungry_tail
		q["shape"] = want
		_hungry_c = Vector2.INF
		_hungry_fx = fx.hungry_bubble(_hungry_src, q)
		_hungry_mode = want


func _hungry_alpha() -> float:
	return modulate.a if is_visible_in_tree() else 1.0


func _hungry_tail() -> Vector2:
	return _hungry_head


func _hungry_src() -> Vector2:
	var want: Vector2
	if not is_visible_in_tree() and _hungry_bed != Vector2.INF:
		_hungry_head = _hungry_bed
		var half: Vector2 = _hungry_p.get("size", Vector2(34.0, 21.0))
		var m := half * 1.25 + Vector2(4.0, 4.0)
		var b := JuiceFx.BOUNDS
		want = _hungry_bed + _hungry_p.get("bed_offset", Vector2(-10.0, -46.0))
		want = Vector2(clampf(want.x, b.position.x + m.x, b.end.x - m.x), clampf(want.y, b.position.y + m.y, b.end.y - m.y))
	else:
		want = _bubble_layout(_hungry_p)
		_hungry_head = _think_head
	if _hungry_c == Vector2.INF:
		_hungry_c = want
	else:
		_hungry_c = _hungry_c.lerp(want, 1.0 - exp(-12.0 * get_process_delta_time()))
	return _hungry_c


# ---------------------------------------------------------------- 免費重置券（2026-11-20；12-03 David：不再叼到喙上，券自己每 10 分鐘繞她飛一圈，Main 演）

## 券可以繞她飛一圈嗎：在窩裡（沒被氣球帶走）、沒在演出（升級、消風、變身、合成會變大變形）、看得到（不是待機畫面）。
func can_ticket_orbit() -> bool:
	return not _pos_owned and not (state in SHOWS) and is_visible_in_tree()


# ---------------------------------------------------------------- 閒著的小動作：眨眼、歪頭、摸摸冒愛心（2026-12-12 Boss「Feel Alive」；不用新圖）
# 只在醒著閒著（state == "idle"）、Claude 也閒著、沒泡泡、頭空著、看得到、沒在走去別的窩時演；
# 一離開 idle（吃、睡、升級、消風、變身、合成）馬上收（_set_state → _alive_cancel）；想事情、「?」、盯蛋時 0.12 秒擺正。
# 每隻自己的亂數：旁邊的寵物不會一起眨。

const BLINK_SEC := 0.13
const BLINK_EVERY := [4.0, 9.0]
const TILT_EVERY := [8.0, 16.0]
const TILT_DEG := [4.0, 6.0]            # 歪幾度（往上會被 HenRig.IDLE_TILT_UP_MAX 夾住）
const TILT_HOLD := [1.0, 1.8]
const TILT_IN_SEC := 0.45
const TILT_OUT_SEC := 0.55
const PET_SQUINT_SEC := 0.32            # 被摸：開心瞇眼多久
const PET_HOP := 9.0                    # 被摸：小彈一下幾 px
const PET_HEART_PX := 37.5   # 2.5x larger than original 15.0 (2026-12-14 David)
const PET_HEART_GAP_SEC := 0.12         # 連點：愛心最快多久一顆
var _alive_rng := RandomNumberGenerator.new()   # 預設隨機種子：每隻不同步
var _blink_in := -1.0             # 再過幾秒眨（< 0 = 還沒排）
var _blink_left := 0.0            # 這次閉眼還剩幾秒（> 0 = 閉著）
var _tilt_in := -1.0              # 再過幾秒歪頭
var _pet_wait := 0.0              # 再過幾秒才能再冒一顆愛心（遊戲時間）


## 現在可以做閒著的小動作嗎。
func alive_ok() -> bool:
	return _use_rig and state == "idle" and _naps.is_empty() and _claude == "idle" and _think_mode == "" \
			and not _walk_hidden and not _pos_owned and _egg_watch <= 0.0 and not _rig.busy and is_visible_in_tree()


func _alive_step(delta: float) -> void:
	_pet_wait = maxf(_pet_wait - delta, 0.0)
	_rub_step(delta)
	if not _use_rig or being_rubbed():   # rubbed: the eyes stay closed, no blink or tilt of her own
		return
	if not alive_ok():
		if state == "idle":
			_alive_cancel(0.12)   # 還在 idle（開始想事情、盯蛋、被藏起來）：頭慢慢擺正
		return
	if _blink_in < 0.0:
		_blink_in = _alive_rng.randf_range(BLINK_EVERY[0], BLINK_EVERY[1])
	if _tilt_in < 0.0:
		_tilt_in = _alive_rng.randf_range(TILT_EVERY[0], TILT_EVERY[1]) * _alive_rng.randf_range(0.5, 1.0)   # 第一次早一點、錯開
	if _blink_left > 0.0:
		_blink_left -= delta
		if _blink_left <= 0.0:
			_rig.set_blink(false)
	else:
		_blink_in -= delta
		if _blink_in <= 0.0:
			_blink_in = _alive_rng.randf_range(BLINK_EVERY[0], BLINK_EVERY[1])
			_blink(BLINK_SEC)
	_tilt_in -= delta
	if _tilt_in <= 0.0:
		var hold := _alive_rng.randf_range(TILT_HOLD[0], TILT_HOLD[1])
		var deg := _alive_rng.randf_range(TILT_DEG[0], TILT_DEG[1]) * (1.0 if _alive_rng.randf() < 0.5 else -1.0)
		if _rig.idle_tilt(deg, TILT_IN_SEC, hold, TILT_OUT_SEC):
			_tilt_in = TILT_IN_SEC + hold + TILT_OUT_SEC + _alive_rng.randf_range(TILT_EVERY[0], TILT_EVERY[1])
		else:
			_tilt_in = 0.5   # 頭還沒擺正（剛啄完、蛋頂了一下）：等等再試


func _blink(sec: float) -> void:
	if not _rig.can_blink():
		return
	_rig.set_blink(true)
	_blink_left = sec


## 眨眼、歪頭收掉、重新排時間。sec <= 0 = 馬上（頭直接擺正）。
func _alive_cancel(sec := 0.0) -> void:
	if not _use_rig or _rig == null:
		return
	_blink_left = 0.0
	_blink_in = -1.0
	_tilt_in = -1.0
	_rig.set_blink(false)
	_rig.end_idle_tilt(sec)


## 眨眼／歪頭正在演嗎（測試用）。
func alive_blinking() -> bool:
	return _use_rig and _rig.blinking()


func alive_tilting() -> bool:
	return _use_rig and _rig.idle_tilt_active()


## 玩家摸她（點一下、沒拖）：頭上飄一顆愛心；醒著閒著時再開心瞇一下眼、小彈一下。
## 睡著、演出中（升級、消風、變身、合成）、被氣球帶著飛、走去別的窩、藏著：不理（回 false）。吃東西、想事情時只冒愛心。
func pet() -> bool:
	if not can_pet():
		return false
	bond("pet")   # friendship: the first pet of the day counts; later ones still get the heart
	_pet_heart(PET_HEART_GAP_SEC, 6.0)
	if state != "idle":
		return true
	if alive_ok():
		_blink(PET_SQUINT_SEC)
	var h := _hop_room(PET_HOP)
	if h >= 2.0:
		_kill_lift()
		var base := _rest_pos()
		_lift = create_tween()
		_lift.tween_property(self, "position:y", base.y - h, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_lift.tween_property(self, "position:y", base.y, 0.2).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	return true


## Can she notice a hand now? Not asleep, in a show, on the balloon, walking to another nest or hidden.
func can_pet() -> bool:
	return not (state in SHOWS) and state != "sleep" and _naps.is_empty() and not _pos_owned and not _walk_hidden and is_visible_in_tree()


## One heart off her head, at most one every gap seconds, up to spread px left or right of the middle.
func _pet_heart(gap: float, spread: float) -> void:
	if fx == null or _pet_wait > 0.0:
		return
	_pet_wait = gap
	var n := PetBond.hearts(bond_pet)   # the heart is in her friendship colour; at 10 hearts (iridium, still a plain heart) a little bigger
	fx.heart(head_point() + Vector2(_alive_rng.randf_range(-spread, spread), -6.0), PET_HEART_PX * (1.3 if n >= PetBond.MAX_HEARTS else 1.0), 46.0, 0.9, n)


# ---------------------------------------------------------------- Rubbing her head
# The mouse goes back and forth over her head with no button held (Main / CoopHen call rub() every frame): she blushes,
# closes her eyes and hearts float up until the hand stops; the first rub of the day also earns friendship (PetBond).

const RUB_STROKE_PX := 10.0        # how far the hand must come back before it counts as a turn (World px)
const RUB_TURNS := 2               # there, back and there again: passing over her on the way elsewhere is not a rub
const RUB_GAP_SEC := 0.6           # a longer pause between two turns starts over
const RUB_HOLD_SEC := 0.8          # she stays blissful this long after the last turn
const RUB_HEART_GAP_SEC := 0.3
const RUB_HEART_SPREAD := 26.0
var _rub_seen := -1.0e9            # when the mouse was last over her head (seconds)
var _rub_x := 0.0                  # the far end of the current stroke (World x)
var _rub_dir := 0.0                # which way that stroke goes (-1 / 1; 0 = not known yet)
var _rub_turns := 0
var _rub_at := -1.0e9              # when the last turn was (seconds)
var _rub_left := 0.0               # > 0: being rubbed, this many seconds to go


## Her head (World). The rubbing area; a pet drawn from a sprite sheet has no head point: the upper part of the cell.
func head_rect() -> Rect2:
	if _use_rig:
		return transform * _rig.head_box(_shown_level)
	var r := hit_rect()
	return Rect2(r.position, Vector2(r.size.x, r.size.y * 0.45))


## The mouse is at p (World) with no button held. Strokes may run past the edge of the head: only the part over it counts.
## `now` = seconds (tests pass their own clock). Returns true on a turn that she enjoys.
func rub(p: Vector2, now := -1.0) -> bool:
	if not can_pet() or not head_rect().has_point(p):
		return false
	var t := now if now >= 0.0 else Time.get_ticks_msec() / 1000.0
	if t - _rub_seen > RUB_GAP_SEC:   # the hand was away: a new first stroke
		_rub_x = p.x
		_rub_dir = 0.0
	_rub_seen = t
	if t - _rub_at > RUB_GAP_SEC:
		_rub_turns = 0
	var d := p.x - _rub_x
	if d * _rub_dir > 0.0:
		_rub_x = p.x   # the stroke goes on
		return false
	if absf(d) < RUB_STROKE_PX:
		return false
	var first := _rub_dir == 0.0
	_rub_dir = signf(d)
	_rub_x = p.x
	if first:
		return false
	_rub_turns += 1
	_rub_at = t
	if _rub_turns < RUB_TURNS:
		return false
	if not being_rubbed() and _use_rig:
		_rig.set_blush(true)
	_rub_left = RUB_HOLD_SEC
	bond("rub")
	_pet_heart(RUB_HEART_GAP_SEC, RUB_HEART_SPREAD)
	return true


func being_rubbed() -> bool:
	return _rub_left > 0.0


## Every frame: eyes closed while she is rubbed (also while thinking or eating), back to normal when the hand stops or
## something bigger starts (a show, sleep).
func _rub_step(delta: float) -> void:
	if not being_rubbed():
		return
	_rub_left = _rub_left - delta if can_pet() else 0.0
	if _use_rig:
		_rig.set_blink(being_rubbed())
		if not being_rubbed():
			_rig.set_blush(false)


# ---------------------------------------------------------------- Party Dance (double-click) + Shiny glints (2026-12-12)
# Double-click the pet (two clicks within DOUBLE_CLICK_SEC): a happy double hop, a left-right wiggle, a small burst of
# confetti and sparkles, and a chime. The first click of the pair is still a normal pet (heart). Same limits as pet():
# not while asleep, in a show, flying on the balloon, walking to another nest or hidden. While eating or thinking only
# the confetti and the chime play (the body is busy). Any state change stops the dance (_set_state -> _dance_stop).
# Shiny pets (PetDna, 2% per pet): a few tiny pastel glints around the body about every SHINY_EVERY seconds. They are
# JuiceFx particles in World space: the rig, its materials and the feather tint are never touched.

const DOUBLE_CLICK_SEC := 0.35
const DANCE_HOP := 16.0
const DANCE_SEC := 0.95
const DANCE_WIGGLE_DEG := 8.0
const DANCE_CHIME_PITCH := 1.3
const SHINY_EVERY := 2.5
var _dance: Tween
var _click_at := -1.0e9           # when the last single click landed (seconds)
var _shiny := false
var _shiny_in := 1.0


## The player clicked the pet (pressed and released without dragging). A second click within DOUBLE_CLICK_SEC of the
## first one is a double-click: party dance; otherwise she is petted. `now` = seconds (tests pass their own clock).
## Returns "dance", "pet" or "" (she ignored it).
func click(now := -1.0) -> String:
	var t := now if now >= 0.0 else Time.get_ticks_msec() / 1000.0
	if t - _click_at <= DOUBLE_CLICK_SEC:
		_click_at = -1.0e9   # a third quick click starts over as a single click
		if not celebrate():
			return ""
		bond("dance")
		return "dance"
	_click_at = t
	if not pet():
		return ""
	if not _cheer_due:   # a new heart speaks for itself (heart_up)
		petted.emit()
	return "pet"


## Party dance. Returns false when she cannot (asleep, in a show, away, hidden).
func celebrate() -> bool:
	if not can_pet():
		return false
	if fx != null:
		fx.party(hit_rect())
	Sfx.play("bulb", DANCE_CHIME_PITCH)
	if state != "idle":
		return true
	_alive_cancel(0.1)
	_dance_stop()
	_kill_lift()
	var base := _rest_pos()
	var h := _hop_room(DANCE_HOP)
	if h >= 2.0:
		_lift = create_tween()
		_lift.tween_property(self, "position:y", base.y - h, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_lift.tween_property(self, "position:y", base.y, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_lift.tween_property(self, "position:y", base.y - h * 0.8, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_lift.tween_property(self, "position:y", base.y, 0.24).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	_dance = create_tween()
	_dance.tween_method(_dance_wiggle, 0.0, 1.0, DANCE_SEC)
	_dance.tween_callback(_dance_stop)
	return true


## Left, right, left, right: a sine that starts and ends at rest.
func _dance_wiggle(u: float) -> void:
	rotation = deg_to_rad(DANCE_WIGGLE_DEG) * sin(TAU * 2.5 * u) * sin(PI * u)


func _dance_stop() -> void:
	if _dance == null:
		return
	_dance.kill()
	_dance = null
	rotation = 0.0


## Where a small speech bubble sits (World): just above the head. The pet's cell has empty rows above the drawing,
## so this is a little lower than head_point(); a hat pushes it up to the hat's top.
func bubble_point() -> Vector2:
	var r := hit_rect()
	var y := r.position.y + r.size.y * 0.1
	var parent := get_parent() as Node2D
	if _use_rig and parent:
		var hat := _rig.hat_top_global()
		if hat < INF:
			y = minf(y, parent.to_local(Vector2(0.0, hat)).y)
	return Vector2(r.get_center().x, y)


## Is the party dance playing (tests)?
func dancing() -> bool:
	return _dance != null and _dance.is_running()


# ---------------------------------------------------------------- Friendship (PetBond, 2026-12-13)
# Each pet has its own friendship points (PetBond, saved per pet id). This hen earns them for the pet she is showing:
# greeting (once a day, at launch and when the day changes), petting, the party dance, dressing up, eating tokens,
# getting through a limit reset. When the points reach a new whole heart she plays a small burst of hearts in the new
# colour as soon as she is able to (awake, on screen, not in a show) and emits heart_up (PetQuips says a line).

const GREET_CHECK_SEC := 60.0
const HEART_UP_PITCH := 1.5
var bond_pet := PetBond.HEN_ID    # the pet id her friendship is kept under (set_bond_pet)
var _cheer_due := false           # a new heart was reached: play the burst when she can
var _greet_in := 0.0


## The pet this hen shows now ("" = the default hen). Main / CoopHen call it when the outfit is applied.
func set_bond_pet(pet_id: String) -> void:
	bond_pet = PetBond.key(pet_id)
	bond("greet")


## A once-a-day friendship action (PetBond.AWARDS) with the pet she shows. Returns PetBond.award's result.
func bond(action: String) -> Dictionary:
	var r := PetBond.award(bond_pet, action)
	if bool(r.heart_up):
		_cheer_due = true
	return r


## She ate `tokens` raw tokens (Main / CoopHen).
func bond_eat(tokens: int) -> void:
	if bool(PetBond.eat(bond_pet, tokens).heart_up):
		_cheer_due = true


func _bond_step(delta: float) -> void:
	_greet_in -= delta
	if _greet_in <= 0.0:   # the game stays open over midnight: greet again on the new day
		_greet_in = GREET_CHECK_SEC
		bond("greet")
	if not _cheer_due or state in SHOWS or state == "sleep" or not _naps.is_empty() or _pos_owned or _walk_hidden or not is_visible_in_tree():
		return
	_cheer_due = false
	var n := PetBond.hearts(bond_pet)
	if fx != null:
		fx.heart_up(hit_rect(), n)
	Sfx.play("bulb", HEART_UP_PITCH)
	heart_up.emit(n)


## Shiny on / off (Main / CoopHen: PetDna.is_shiny of the pet this hen wears).

func set_shiny(on: bool) -> void:
	if on != _shiny:
		_shiny = on
		_shiny_in = 0.6


func is_shiny() -> bool:
	return _shiny


func _shiny_step(delta: float) -> void:
	if not _shiny or fx == null:
		return
	_shiny_in -= delta
	if _shiny_in > 0.0:
		return
	_shiny_in = SHINY_EVERY * randf_range(0.85, 1.15)
	if state == "sleep" or state in SHOWS or _pos_owned or _walk_hidden or not is_visible_in_tree():
		return
	fx.shiny_glints(hit_rect())
