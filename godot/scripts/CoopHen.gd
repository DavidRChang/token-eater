class_name CoopHen
extends Window
## 主視窗以外的雞：一個帳號一隻（2026-11-25 David：「each agent should be an individual animal (hen for now), with its own bars」）。
## 原本是第二隻雞 Codex（2026-11-23 David：「build Codex, make it hen #2 for now」，之後換成別的動物做出區隔），現在每個 Codex 資料夾、
## 預設以外的每個 Claude 資料夾（Accounts.gd）各開一個。資料來源三選一，訊號都一樣（tokens / reply / state_changed / limits_changed）：
##   Codex → CodexUsage；Grok → GrokUsage；Antigravity → AntigravityUsage（2026-12-06）；別的 Claude 帳號 → ClaudeSource；--demo-accounts → DemoSource。名字（血條、提示）用 Accounts 給的 label：
##   那家只有一個帳號叫「Codex」，兩個以上才帶字母「Codex B」「Claude B」。羽毛：Claude 的橘、Codex 的藍紫。
## 以下原本的說明寫的是 Codex，別的 Claude 帳號一樣（Claude 的「?」也有：狀態檔有 waiting）。
## 另一個透明、無邊框、置頂的原生視窗（同收藏頁、合成飛行），自己一個窩、一隻雞，底下一條 Codex % 血條。
## 資料全部來自 CodexUsage（讀 Codex 寫在本機的 session 紀錄，不打任何端點）：
##   硬幣 = Codex 用掉的 token（每 tokens_per_count 一枚，同 Claude 那隻）；
##   胖瘦 = Codex 的額度 %：有 5 小時就看 5 小時（同 Claude 那隻看 session），只有每週（Pro、部分 Plus）就看每週；
##     兩個都有時血條下面多一條 Weekly 小血條（設定頁這家的 Weekly 開關關掉就不出：AppConfig.weekly_enabled，2026-12-06）；
##     沒有額度 %（還沒問到本機 hub 的 Antigravity、用 API key 的 Codex、Grok 免費方案）= 照吃的枚數胖，滿 cfg.deflate_counts 消風（AppConfig.token_cycle，
##     同 Claude 那隻的引擎計數；2026-12-06 Boss）；之後讀到 % 就換 % 管；
##   想事情 = Codex 在跑（task_started → task_complete）；沒有「?」（核准對話框不寫進紀錄）；
##   用完（任一個額度 100%）= 打呵欠睡到重置、窩邊鬧鐘、上面一張「Codex 額度用完了 · 幾點重置」；重置了鬧鐘響、醒來、消風；
##   還沒讀到任何 Codex 資料 = 蓋被子睡覺、上面一行「開 Codex 叫醒這隻雞」。
## 不生蛋、沒有 ≡：蛋、收藏、Steam 掉落都在主視窗那隻。
## 2026-12-10 Boss 交接單 per-hen-outfits：這隻穿自己帳號那一套（apply_outfit：寵物的角色包跟牠的家、皮膚、帽／臉／頸；
##   Inventory.equipped_by[account.id]，Main 給）——照用量換位置時衣服、寵物跟著帳號走。
## 幾何同 Main（World 400×484、窩在 (284, 480)、硬幣從左邊飛進來），縮放跟著 Main 的 zoom；開場擺在 Claude 那隻的左邊，可以拖。
## 滑鼠穿透同 Main：每幀看全域游標，落在雞、窩、血條上才接滑鼠（Windows 另開一個 win_passthrough.ps1 小幫手管這個視窗；Linux: WinPassthrough.set_areas）。
## 不是 transient：置頂的視窗 Godot 不讓它被主視窗擁有（實測報錯），跟收藏頁一樣是獨立的原生視窗。
## Compact Coop（2026-12-06 Boss 交接單 compact-coop-ae，David 選 A + E + 右邊的在上面）：
##   A 擠一點：窩跟右邊那隻的窩隔 MIN_NEST_PITCH（窩剛好碰在一起，Lv4 胖的那側貼著隔壁），兩條底欄至少隔 BAR_GAP_X（beside_pos）；
##     視窗會疊在一起：視窗大部分是透明穿透的，點雞照樣點得到底下那隻（_hit_at 只算雞、窩、血條、氣泡）。
##   疊順序：右邊那隻在上面（Main._restack_coops 照 z_order_by_x 拉）；這隻畫好搬進來、放開滑鼠、氣泡開關時發 restack_needed。
##   E 底欄瘦身：World 高 500 → 484（窩底下的空白少 16）、Weekly 小血條改 5 px 細條（UsageBar.compact_stripe），
##     數字在滑過血條／細條跳出來的氣泡裡；沒有額度 % 的（Antigravity 沒開、還沒問到 % 時等）血條照這一輪吃的 token 填天藍色（_show_tokens）。

signal quit_requested   # 在這個視窗按 Esc / Alt+F4：跟 Claude 那隻一樣結束遊戲
signal task_done        # 這隻的 agent 做完一件事（忙 → idle）：Main 這時看要不要照用量換位置
signal usage_changed    # 額度 % 更新了
signal ask_clicked      # 點了在問你（「?」）的那隻：Main 跳到在等你的 Claude 視窗（只有預設的 Claude 那隻）
signal extra_pressed    # 按在 extra_hit 上（Main 借這個視窗畫的 Claude 免費重置券）
signal restack_needed(user_action: bool)   # 疊順序要照左右重排（Main._restack_coops）。user_action = 剛搬進來、拖完（別的平台拉視窗會搶焦點，只在這時候拉）
signal ate(n: int)      # 這隻的 agent 用掉 n 個 token（usage.tokens 原樣轉出去）

const PetShape := preload("res://scripts/PetShape.gd")
const WinPassthrough := preload("res://scripts/WinPassthrough.gd")
const DailyBurn := preload("res://scripts/DailyBurn.gd")   # 今天吃掉多少 token（分享胖胖卡，2026-12-04）
# 以下幾何同 Main（Main 沒有 class_name，抄過來）
const BASE_WINDOW := Vector2i(400, 475)   # 同 Main（2026-12-07 484 → 475：nest.png 實底在 474.5，讓血條緊貼窩底）
const NEST_POS := Vector2(284, 480)
const NEST_SCALE := 1.5
const NEST_FRONT_Y := 40
const NEST_HOLLOW_DY := 22.0
const NEST_SEAT_DY := 6.0
const NEST_SEAT_DX := 4.0
const DRAG_MIN_PX := 4.0
const BAR_H := 28.0
const BAR_MARGIN := 1.0
const BAR_BOTTOM_MARGIN := 4.0
const BAR_STRIPE_SEP := 3          # 血條跟 Weekly 細條之間（同 Main）
const BAR_BOX_W := 120.0
const BAR_BG := Color(0.93, 0.93, 0.93)
const BAR_INK := Color(0.15, 0.15, 0.15)
const TIP_SEC := 3.0               # 點一下血條：氣泡釘住幾秒
const TIP_LINGER_SEC := 0.35       # 滑鼠離開血條／細條／氣泡之後氣泡再留多久（同 Main）
const MIN_NEST_PITCH := 124.0      # 排成一排時，窩中心跟右邊那隻的窩中心至少隔多少（World px × 大小；2026-12-07 David 嫌預設兩條血條之間有空隙：162 → 124，兩隻 CoopHen 剛好 60 + 60 + 4 = 124、主視窗旁照底欄 77 + 60 + 4 = 141）
const BAR_GAP_X := 4.0             # 兩隻雞的底欄之間至少隔多少（介面座標；2026-12-07 10 → 4：貼緊又不撞到框；字長的血條自己把雞撐開）
const AG_COLOR := Color("#38BDF8")   # Antigravity 血條的天藍（還沒問到額度 % 時，照 token 填）
const COUNTER_GAP := 10.0
const FLOAT_RISE := 44.0
const FLOAT_FONT := 30
const FLOAT_STAGGER := 22.0
const FLOAT_SEC := 0.8
const BED_BOTTOM := 202.0
const BED_Z_FROM := Vector2(100.0, 48.0)
const BED_BREATH_SEC := 1.8
const BED_Z_SEC := 1.2
const BED_Z_RISE := 60.0
const BED_Z_LIFE := 2.0
const BED_WAKE_SEC := 0.5
const BED_WAKE_SLIDE := 40.0
const CLOCK_FROM_NEST := Vector2(-86.0, -4.0)
const CLOCK_SCALE := 1.3
const RING_SEC := 1.2
const NAP_DELAY_SEC := 3.0
const LINE_SLACK_X := 2           # is_beside：左右差幾 px 內還算貼著（取整）
const LINE_SLACK_Y := 80          # is_beside：上下差幾 px 內還算同一排（多一條 Weekly 細條，視窗從右下角往上長 8 × 顯示比例）

var cfg: AppConfig
var ui := 1.0   # 介面的顯示比例（Main._ui 給；2026-12-04 跟主視窗一起跟著電腦的比例放大）
var pet_scale := false   # 整隻寵物一起放大 ui × zoom（Main 真的在玩時給 true；apply_zoom）
var account := {}                # Accounts.list 的那一筆：{id, service, dir, letter, label}（demo 多一個 demo）
var usage: Node                  # CodexUsage／ClaudeSource／DemoSource（訊號一樣）
var world: Node2D
var nest: Sprite2D
var nest_front: Sprite2D
var _nest_morph: NestMorph   # 換位置時窩變成別隻的家（morph_nest_to；用到才建）
var hen: Hen
var _name := "Codex"             # 血條、提示上的名字（account.label）
var _fx: JuiceFx
var _floats: Node2D
var _combo: ComboCounter
var _feast := AgentFeast.new()   # 這隻自己的大餐偵測（2026-12-17）：這個帳號同時開了幾個 session（usage.sessions_changed），2 個以上 = 大餐；變少撐 5 秒
var _feast_badge: FeastBadge     # 這隻頭上的「N× 大餐！」（world 底下，z 5，同 Main 那塊）
var _float_settings: LabelSettings
var _z_settings: LabelSettings
var _bar: VBoxContainer          # 血條那一欄（視窗座標、固定大小）：Codex % + Weekly 小血條
var _usage_bar: UsageBar
var strip_min := 0              # 整排最高的那條底欄（介面座標；Main._apply_zoom 給）：一排視窗都留一樣高，血條、細條才會對齊在同一條線上（2026-12-14 David：「The bars should be aligned」）
var _weekly_bar: UsageBar
var _tip: PanelContainer
var _tip_main: Label
var _tip_weekly: Label
var _tip_pin_msec := 0           # 點了血條：氣泡釘到這時（TIP_SEC）
var _tip_hover_msec := 0         # 滑鼠在血條／細條／氣泡上：氣泡留到這時（離開後再留 TIP_LINGER_SEC）
var _tip_dismissed := false      # 釘著時又點一下 = 收起來：滑鼠離開血條前不再因為滑過打開
var hungry_hover_override := -1  # 測試、審圖用：1 / 0 = 當作滑鼠在／不在「餓了」的泡泡上；-1 = 看真的滑鼠
var _hungry_tip: PanelContainer  # 滑鼠移到「餓了」的泡泡上跳的那句（HungerNudge）
var _hungry_label: Label
var _quips: PetQuips            # milestone quips above this pet (PetQuips.gd, 2026-12-12)
var tip_hover_override := -1     # 審圖用（coop_compact_shot）：1 / 0 = 當作滑鼠在／不在血條上；-1 = 看真的滑鼠
var _placed := false             # place_beside 擺過（_placed_at、_placed_right 有值）
var _placed_at := Vector2i.ZERO  # place_beside 最後擺的位置
var _placed_right := Vector2i.ZERO   # 那時右邊那個視窗的位置（都沒動 = 還排著，底欄寬度變了也算：Main 照新的寬度重排）
var _pass := WinPassthrough.new()
var _passthrough := false
var _press_armed := false
var _dragging := false
var _press_pet := false     # 按在她身上：放開（沒拖）就算摸一下（Hen.pet）
var _drag_offset := Vector2i.ZERO
var _press_screen := Vector2i.ZERO
var _drawn := false              # 在畫面外畫好兩幀了（之前不搬進來：Windows 改大小後第一幀會閃灰框）
var _pending_place := Vector2i(-1, -1)
var extra_hit := Callable()      # (World 座標) -> bool：Main 借這個視窗畫的東西（Claude 的券）也接滑鼠
var extra_areas := Callable()    # () -> Array[Rect2]（視窗座標）：券、券的氣泡、「復原」
var _press_ask := false          # 按下時她在問你：放開（沒拖）就 ask_clicked
var _fable_bar: UsageBar         # Fable 細條（只有預設的 Claude 那隻；Main 給 set_fable）
var _fable := {}                 # {pct, resets_at}
var _tip_fable: Label
var _state_was := "idle"         # 上一個狀態（忙 → idle = 做完一件事）
var _awake := false              # 讀到過 Codex 的資料（額度或在用）：被子收掉
var _meter := false              # 讀到過額度：血條顯示 %（不然顯示吃了幾枚）
var _bed: Sprite2D
var _z_timer: Timer
var _wait: PanelContainer
var _wait_label: Label           # 那張提示的那句（Claude 走 WakeHint.line、別家走 WakeHint.agent_line；每 AGENT_REFRESH_SEC 秒重看）
var _wait_tip: Label             # 滑過提示才出來的 ⓘ 說明（Claude 的 WakeHint.tip；"" = 沒有）
var _wake_kind := ""             # ClaudeSource.hint 最近一次給的原因（WakeHint 那幾種）；"" = 還沒失敗過
var _main := {}                  # 管胖瘦的那個額度 {pct, resets_at, minutes}
var _weekly := {}                # 兩個都有時的每週額度（不然空）
var _carry := 0                  # 還不到一枚的 token
var _count_total := 0
var _napping := false
var _nap_started := false
var _nap_seq := 0
var _nap_until := 0.0
var _nap_panel: PanelContainer
var _nap_label: Label
var _nap_z: Timer
var _clock: Sprite2D
var _clock_ring: Array = []
var _outfit := {}                # 上次 apply_outfit 畫的（配件插槽 + skin 的 id）：換了才演
var _outfit_char := ""           # 那時的角色包資料夾
var _outfit_known := false
var _shown := {}                 # slot -> 配件插槽現在畫的是哪件（id）
var _chicks: Chicks              # 子 agent 小夥伴（跟著角色包換小雞／小馬／小兔／小章魚／小羊）


func _init() -> void:
	visible = false   # 先藏：force_native 之類的旗標在顯示中不能改
	title = "Token Eater"
	borderless = true
	transparent = true
	transparent_bg = true
	always_on_top = true
	transient = false
	exclusive = false
	wrap_controls = false
	force_native = true
	unresizable = true
	visible = false


## 加進場景樹之前叫：設定、哪個帳號（Accounts.list／DemoSource.accounts 的一筆）。
func setup(c: AppConfig, acct: Dictionary) -> void:
	cfg = c
	account = acct
	_name = String(acct.get("label", "Codex"))


## 這隻的羽毛色：Claude 幾種橘、Codex 幾種藍紫，照字母輪（Accounts.FEATHERS；A = logo 色）。
func feather() -> Color:
	return Accounts.feather(String(account.get("service", "codex")), int(account.get("order", 0)))


func _ready() -> void:
	close_requested.connect(func() -> void: quit_requested.emit())
	world = Node2D.new()
	world.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # 同 Main：平滑風格用線性取樣
	add_child(world)
	nest = Sprite2D.new()
	nest.position = NEST_POS
	world.add_child(nest)
	nest_front = Sprite2D.new()
	world.add_child(nest_front)
	hen = Hen.new()
	hen.name = "Hen"
	hen.position = NEST_POS + Vector2(0, -16)
	var q := CoinQueue.new()
	q.name = "CoinQueue"
	hen.add_child(q)
	world.add_child(hen)
	hen.setup(cfg)
	hen.set_feather(feather())   # 2026-11-23 David：Codex 那隻藍紫（Codex logo），Claude 的橘（主視窗那隻同時變橘，Main）
	_fx = JuiceFx.new()
	_fx.z_index = 4
	world.add_child(_fx)
	_fx.setup(hen.texture_for)
	hen.fx = _fx
	_build_nest()
	hen.set_home(nest.position + Vector2(NEST_SEAT_DX, -NEST_HOLLOW_DY + NEST_SEAT_DY))
	_chicks = Chicks.new()
	_chicks.name = "Chicks"
	_chicks.home = nest.position
	_chicks.z_index = 2   # 窩前緣（z 1）前面，同鬧鐘
	world.add_child(_chicks)
	_floats = Node2D.new()
	world.add_child(_floats)
	_combo = ComboCounter.new()
	_combo.z_index = 5
	world.add_child(_combo)
	_combo.setup(hen, cfg)
	_combo.book = String(account.get("id", "codex"))   # 今天最好的連吃記在這個帳號那本（同 DailyBurn.add）
	_combo.extra_hold_sec = 2.5 if String(account.get("service", "")) == "antigravity" else 0.0
	_combo.milestone.connect(func(_n: int, _tier: int, pitch: float) -> void: Sfx.play("combo_ding", pitch))
	_float_settings = PrizeArt.make_settings(FLOAT_FONT, Color.WHITE, 8)
	_z_settings = PrizeArt.make_settings(24, Color.WHITE, 6)
	hen.queue.bite.connect(_on_bite)
	_build_bar()
	_build_tip()
	_quips = PetQuips.new()
	add_child(_quips)
	_quips.setup(hen, cfg, world, func() -> Vector2: return Vector2(size) / content_scale_factor, _style(Color.WHITE, 10.0), _label(PetQuips.FONT_SIZE))
	_combo.milestone.connect(func(n: int, _tier: int, _pitch: float) -> void: _quips.on_combo(n))
	_feast_badge = FeastBadge.new()
	_feast_badge.z_index = 5   # 同連吃：特效層之上
	world.add_child(_feast_badge)
	_feast_badge.setup(hen, cfg, _combo)   # 閃開這隻自己的帽子、想事情的泡泡、連吃
	_feast.started.connect(_feast_badge.show_count)
	_feast.changed.connect(func(n: int, _prev: int) -> void: _feast_badge.show_count(n))
	_feast.ended.connect(func(_peak: int, _sec: float) -> void: _feast_badge.end())
	_feast.started.connect(func(_n: int) -> void: _quips.say("feast"))
	_nap_z = Timer.new()
	_nap_z.wait_time = BED_Z_SEC
	_nap_z.timeout.connect(_float_nap_z)
	add_child(_nap_z)
	_begin_wait()

	if account.has("demo"):
		usage = DemoSource.new()
	elif account.get("service", "codex") == "claude":
		usage = ClaudeSource.new()
	elif account.get("service", "codex") == "grok":
		usage = GrokUsage.new()   # 2026-11-26：Grok Build 的本機紀錄（GrokUsage.gd）
	elif account.get("service", "codex") == "antigravity":
		usage = AntigravityUsage.new()   # 2026-12-06：Antigravity 的本機對話紀錄（AntigravityUsage.gd）
	else:
		usage = CodexUsage.new()
	usage.name = "Usage"
	add_child(usage)
	usage.tokens.connect(_on_tokens)
	usage.reply.connect(_on_reply)
	usage.state_changed.connect(_on_state)
	usage.limits_changed.connect(_on_limits)
	if usage is ClaudeSource:
		usage.hint.connect(_on_hint)
	if usage.has_signal("subagents"):
		usage.subagents.connect(_chicks.set_count)
	if usage.has_signal("sessions_changed"):
		usage.sessions_changed.connect(_on_sessions)   # 這個帳號同時開好幾個 session：頭上「N× 大餐！」
	if usage is DemoSource:
		usage.start(account)
	elif usage is ClaudeSource:
		usage.start(String(account.dir), cfg.session_poll_sec)
	else:
		usage.start(String(account.dir))

	position = Vector2i(-20000, -20000)   # 先在畫面外畫好，Main 叫 place_beside 才搬進來
	apply_zoom(cfg.zoom)
	show()
	_wait_first_frames()


func _wait_first_frames() -> void:
	get_tree().create_timer(1.0).timeout.connect(_on_drawn)   # 保險：1 秒內沒畫出兩幀也照樣搬
	for i in 2:
		await RenderingServer.frame_post_draw
	_on_drawn()


func _on_drawn() -> void:
	if _drawn:
		return
	_drawn = true
	_pass.start(AppConfig.repo_root(), self)
	size_changed.connect(_pass.reapply)
	if _pending_place.x != -1 or _pending_place.y != -1:
		position = _pending_place
	restack_needed.emit(true)   # 剛 show 出來的視窗在最上面：照左右重排（右邊那隻在上面）


func _exit_tree() -> void:
	_pass.stop()


## 擺在右邊那個視窗（主視窗或前一隻，螢幕座標）的左邊（beside_pos）。回傳擺的位置（Main 接著擺下一隻）。
func place_beside(right_pos: Vector2i, right_size: Vector2i, right_nest_dx := -1.0, right_bar_left := -1.0) -> Vector2i:
	var p := beside_pos(right_pos, right_size, right_nest_dx, right_bar_left)
	if _drawn:
		position = p
	else:
		_pending_place = p
	_placed = true
	_placed_at = p
	_placed_right = right_pos
	return p


## place_beside 會擺的位置（只算，不搬）：上緣對齊（窩在視窗裡的高度都一樣：一排窩對齊；血條多一條的視窗往下長），
## 窩中心在右邊那隻的窩中心左邊 nest_pitch（Compact Coop A：窩剛好碰在一起、兩條底欄至少隔 BAR_GAP_X）；放不下就夾在那個螢幕的可用範圍裡。
## right_nest_dx = 右邊那個視窗的窩中心離它左緣幾 px；right_bar_left = 那個窩中心到它底欄左緣幾 px（實際 px，line_anchor 給的）。
## 不給（-1）= 當作跟這隻同一個版面（World 靠右、同一個倍率、一樣寬的底欄）。
## 取整往左（floor）：底欄之間一定 >= BAR_GAP_X × 這隻的倍率，任何大小、顯示比例、血條字多長都一樣（tests/test_coop_layout.gd）。
func beside_pos(right_pos: Vector2i, right_size: Vector2i, right_nest_dx := -1.0, right_bar_left := -1.0) -> Vector2i:
	var k := content_scale_factor
	var pet := world.scale.x * k   # 雞在螢幕上放大幾倍（apply_zoom）
	var mine := bar_extents()
	if right_nest_dx < 0.0:
		right_nest_dx = float(right_size.x - roundi(BASE_WINDOW.x * pet)) + NEST_POS.x * pet
	if right_bar_left < 0.0:
		right_bar_left = mine.x * k
	return beside_calc(right_pos, right_size, right_nest_dx, right_bar_left, k, pet, mine.y, nest_local_x(), size)


## beside_pos 的算法，數字都用給的（主視窗排在別隻左邊時 Main 也用這個：照用量排左右，2026-12-09）：
## k = 那個視窗的整窗倍率、pet = 雞放大幾倍、my_bar_right = 窩中心到底欄右緣（介面座標）、my_nest_x = 窩中心離視窗左緣（介面座標）、my_size = 視窗大小（px）。
static func beside_calc(right_pos: Vector2i, right_size: Vector2i, right_nest_dx: float, right_bar_left: float,
		k: float, pet: float, my_bar_right: float, my_nest_x: float, my_size: Vector2i) -> Vector2i:
	var nest_x := float(right_pos.x) + right_nest_dx - nest_pitch(pet, k, right_bar_left, my_bar_right)
	var p := Vector2i(floori(nest_x - my_nest_x * k), right_pos.y)
	var screen := DisplayServer.get_screen_from_rect(Rect2(right_pos, right_size))
	var usable := DisplayServer.screen_get_usable_rect(maxi(screen, 0))
	if usable.has_area():   # headless（測試）拿不到螢幕：不夾
		p.x = clampi(p.x, usable.position.x, maxi(usable.end.x - my_size.x, usable.position.x))
		p.y = clampi(p.y, usable.position.y, maxi(usable.end.y - my_size.y, usable.position.y))
	return p


## 照用量排左右（2026-12-09 David：「automatically swap the pets' places based on token usage %」）：pcts = 現在由右到左每隻血條的 %，
## 回傳新的由右到左順序（pcts 的索引）。有哪一隻比排在它右邊的任何一隻多 margin 以上，才整排照 % 由多到少重排（一樣多的照原本的順序）；
## 都差不到 margin 就不動（兩隻很接近時不會換來換去）。
static func usage_order(pcts: Array, margin: float) -> Array:
	var idx := range(pcts.size())
	var off := false
	for i in pcts.size():
		for j in range(i + 1, pcts.size()):
			if float(pcts[j]) > float(pcts[i]) + margin:
				off = true
	if off:
		idx.sort_custom(func(a: int, b: int) -> bool:
			return float(pcts[a]) > float(pcts[b]) if float(pcts[a]) != float(pcts[b]) else a < b)
	return idx


## 窩中心跟右邊那隻的窩中心隔多遠（實際 px）：至少 MIN_NEST_PITCH × pet（雞放大幾倍）；兩條底欄要更寬就再撐開——
## 右邊那條往左伸 right_bar_left（實際 px）＋這條往右伸 my_bar_right（介面座標）＋ BAR_GAP_X，後兩個乘這隻的整窗倍率 k。
static func nest_pitch(pet: float, k: float, right_bar_left: float, my_bar_right: float) -> float:
	return maxf(MIN_NEST_PITCH * pet, right_bar_left + (my_bar_right + BAR_GAP_X) * k)


## 寬 w 的底欄對窩中心（nest_x）置中、不出寬 win_w 的視窗（_place_bar）時，從窩中心往左、往右各伸多遠（同一個座標）。
## right_extra = 右邊再多凸出去的（Main 的 ≡ 紅點 NEW_DOT_OUT）。
static func bar_span(nest_x: float, w: float, win_w: float, right_extra := 0.0) -> Vector2:
	var x := clampf(nest_x - w / 2.0, 0.0, maxf(win_w - w, 0.0))
	return Vector2(nest_x - x, x + w - nest_x + right_extra)


## 疊順序（2026-12-06 David：「Right hen should be a layer on top of the left」）：entries = [{id, x（窩的螢幕 x）, front（氣泡開著）}]，
## 回傳 id 由下到上：照 x 由左到右（最右邊最後拉 = 在最上面，Lv4 胖的時候右邊那隻的臉蓋在左邊那隻的尾巴前面）；
## front 的排最後（氣泡才不會被右邊那隻的窩蓋住）；x 一樣照原本的順序。Main._restack_coops 照這個一個一個拉到最上面。
static func z_order_by_x(entries: Array) -> Array:
	var idx := range(entries.size())
	idx.sort_custom(func(a: int, b: int) -> bool:
		var ea: Dictionary = entries[a]
		var eb: Dictionary = entries[b]
		var fa := bool(ea.get("front", false))
		var fb := bool(eb.get("front", false))
		if fa != fb:
			return fb
		if float(ea.x) != float(eb.x):
			return float(ea.x) < float(eb.x)
		return a < b)
	return idx.map(func(i: int): return entries[i].id)


## 滑到新位置途中的一步（Main._slide_step）：只搬，不記「排好了」（滑完 Main 再 place_beside）。
func slide_to(p: Vector2i) -> void:
	if _drawn:
		position = p
	else:
		_pending_place = p


## 管胖瘦的那個額度現在的 %（還沒讀到 = 0；睡著／額度滿準備去睡／蓋被子待機 = -10 排最左）：Main 照用量排左右時問。
func usage_pct() -> float:
	if _napping or _nap_started or not _awake:
		return -10.0
	return float(_main.get("pct", 0.0)) if _meter else 0.0


## 這隻現在的資料（Main 換人跟時帶給接手的視窗，同 Main._feed_state）。
func feed_state() -> Dictionary:
	return {"awake": _awake, "short": _main, "long": _weekly, "count": _count_total, "carry": _carry,
		"state": hen._claude, "combo": _combo.carry(), "fable": _fable, "napping": _napping}


## 剛開的視窗接手別的視窗跟過的帳號：已經讀到的資料直接接上，不蓋被子、不演起床（真的資料下一輪就到）。
func seed(st: Dictionary) -> void:
	_state_was = String(st.get("state", "idle"))   # agent 還在忙：接著忙（連吃不斷、之後做完才算「做完一件事」）
	hen.set_claude_state(_state_was)
	if bool(st.get("awake", false)):
		if _bed != null:
			_bed.queue_free()
			_bed = null
		_carry = int(st.get("carry", 0))
		_count_total = int(st.get("count", 0))
		var short: Dictionary = st.get("short", {})
		if not short.is_empty():
			_on_limits(short, st.get("long", {}), bool(st.get("napping", false)))
		else:
			var cyc := cfg.token_cycle(_count_total, _count_total)
			hen.on_snapshot(int(cyc.level), float(cyc.ratio))
			_wake()
	var fable: Dictionary = st.get("fable", {})
	if not fable.is_empty():
		set_fable(float(fable.pct), float(fable.resets_at))
	_combo.restore(st.get("combo", {}))


func being_dragged() -> bool:
	return _dragging


## agent 做完了但她還在吃最後幾口：Main 等她吃完再換位置（連吃數完）。agent 還在忙的不算（那趟連吃整個帶過去）。
func finishing_meal() -> bool:
	return not hen.claude_working() and (hen.state == "eat" or not hen.queue.is_empty())


## 現在的位置（螢幕座標）；還在畫面外畫第一幀時 = 等著要搬去的位置。
func spot() -> Vector2i:
	return position if _drawn else _pending_place


## 窩中心的 x（介面座標，視窗左緣起算）。
func nest_local_x() -> float:
	return world.to_global(nest.position).x


## 窩中心的螢幕 x（實際 px）：疊順序照這個排（Main._restack_coops）。
func nest_screen_x() -> int:
	return spot().x + roundi(nest_local_x() * content_scale_factor)


## 底欄（血條＋細條那一欄）從窩中心往左、往右各伸多遠（介面座標）：_place_bar 照這個擺，左右的雞照這個排（beside_pos）。
func bar_extents() -> Vector2:
	var w := maxf(_bar.get_combined_minimum_size().x, BAR_BOX_W)
	return bar_span(nest_local_x(), w, float(size.x) / content_scale_factor)


## 排在這隻左邊的那隻要的：x = 窩中心離這個視窗左緣幾 px、y = 窩中心到底欄左緣幾 px（實際 px；beside_pos 的 right_nest_dx、right_bar_left）。
func line_anchor() -> Vector2:
	var k := content_scale_factor
	return Vector2(nest_local_x() * k, bar_extents().x * k)


## 氣泡開著（Main._restack_coops：開著的那隻拉到最上面）。
func tip_open() -> bool:
	return _tip != null and _tip.visible


## 還排在隊伍裡嗎：在 place_beside 擺的那樣（沒被拖走）。Main 改大小前、底欄寬度變了時問，之後把排著的重新貼好。
## 擺好之後這隻跟右邊那個都沒動過 = 排著（底欄寬度變了 beside_pos 會變，但它還是排著）；不然照 beside_pos 比：
## 上下放寬一點（這隻多出 Weekly 細條時視窗從右下角往上長，上緣就不再跟右邊那個對齊，但還是排在隊伍裡）。
func is_beside(right_pos: Vector2i, right_size: Vector2i, right_nest_dx := -1.0, right_bar_left := -1.0) -> bool:
	var at := spot()
	if _placed and at == _placed_at and right_pos == _placed_right:
		return true
	var want := beside_pos(right_pos, right_size, right_nest_dx, right_bar_left)
	return absi(at.x - want.x) <= LINE_SLACK_X and absi(at.y - want.y) <= LINE_SLACK_Y


## 縮放（Main 設定頁改了倍率、換到顯示比例不同的螢幕也叫）：整隻寵物放大、視窗跟著變大，右下角不動（同 Main._apply_zoom）。
## u = 電腦的顯示比例（Main._ui；不給 = 照舊）。pet_scale（2026-12-05 David「Whole pet scales」）：雞、窩、底欄、氣泡都放大 ui × z 倍
## （整窗 content_scale_factor，World 不另外縮）；false（測試、錄影）= 以前的：整窗 ui、World 縮回 z / ui，雞只看 zoom。
func apply_zoom(z: float, u := -1.0) -> void:
	if u > 0.0:
		ui = u
	var pet := ui * z if pet_scale else z   # 雞在螢幕上放大幾倍
	var k := pet if pet_scale else ui       # 整窗 content_scale_factor
	content_scale_factor = k
	world.scale = Vector2.ONE * pet / k
	var old_size := size
	var world_px := Vector2i((Vector2(BASE_WINDOW) * pet).round())   # 雞的那塊（實際 px）
	var new_size := Vector2i(maxi(world_px.x, ceili(BAR_BOX_W * k)), world_px.y + ceili(strip_h() * k))
	world.position.x = float(new_size.x - world_px.x) / k
	if new_size == old_size:
		return
	size = new_size
	if old_size.x > 0 and position.x > -10000:
		var still := _placed and position == _placed_at   # 還待在排好的位置：自己從右下角長大不算被拖走（is_beside）——
		position += old_size - new_size                   # Antigravity 從照枚數換成真的 % 時，字變寬＋多一條 Weekly 細條同一幀發生（2026-12-08）
		if still:
			_placed_at = position


# ---------------------------------------------------------------- 窩

func _build_nest() -> void:
	nest.texture = hen.texture_for("nest.png")
	nest.centered = false
	nest.offset = Vector2(-64, -64) * Hen.K
	nest.scale = Vector2.ONE * NEST_SCALE / Hen.K
	nest_front.centered = false
	var front_tex := hen.texture_for("nest_front.png", false)
	if front_tex:
		nest_front.texture = front_tex
		nest_front.offset = nest.offset
	else:
		nest_front.texture = nest.texture
		nest_front.region_enabled = true
		nest_front.region_rect = Rect2(0, NEST_FRONT_Y * Hen.K, 128 * Hen.K, (64 - NEST_FRONT_Y) * Hen.K)
		nest_front.offset = nest.offset + Vector2(0, NEST_FRONT_Y * Hen.K)
	nest_front.scale = nest.scale
	nest_front.position = nest.position
	nest_front.z_index = 1


## 這隻穿上 eq 這一套（Inventory.outfit_of(account.id)）：寵物（角色包換掉整個骨架，牠有自己的家 nest.png / nest_front.png 就換掉窩；
## 標 "accessories": false 的不穿配件，例如小馬）、皮膚（染色、金光、招牌配件補空位；寵物在身上時不套）、帽／臉／頸、吃法。
## 羽毛色只染雞自己（Hen.feather：角色包不染）。規則同 Main._apply_equipment（HenLook）。
## show："auto" = 真的換裝了就演（收藏頁按「穿上」：變身或掉下來）；"none" = 只畫（剛開、換位置）。
func apply_outfit(eq: Dictionary, prizes: PrizeTable, show := "none") -> void:
	if hen == null or prizes == null:
		return
	hen.set_character(HenLook.char_dir(cfg, prizes, eq))   # 先換角色再掛配件：配件掛在新 rig 上
	hen.set_shiny(PetDna.is_shiny(cfg.dna_seed, String(eq.get("character", ""))))   # a shiny pet glints
	hen.set_bond_pet(String(eq.get("character", "")))   # friendship is kept per pet (PetBond); also today's greeting
	if _chicks != null:
		_chicks.set_character(hen.character_dir())
	_apply_nest_textures()
	_refresh_bed()   # 正在蓋被子睡覺：被子裡馬上換成新的這隻
	var char_on := hen.character_dir() != ""
	var skin: Dictionary = prizes.by_id.get(String(eq.get("skin", "")), {})
	var items := HenLook.drawn(cfg, prizes, eq, hen)
	var outfit := {}
	for slot in items:
		outfit[slot] = String(items[slot].id)
	if String(eq.get("skin", "")) != "" and not char_on:
		outfit["skin"] = String(eq.skin)
	var changes := Juice.outfit_diff(_outfit, outfit)
	var will_show := show != "none" and _outfit_known and hen.character_dir() == _outfit_char and not changes.is_empty()
	if will_show and hen.will_transform():
		for c in changes:   # 變身要把舊配件化成星屑：換圖之前先複製一份畫著的
			if String(c.from) != "" and String(c.slot) in PrizeTable.ACCESSORY_SLOTS and String(_shown.get(String(c.slot), "")) == String(c.from):
				hen.capture_leaving(String(c.slot))
	for slot in PrizeTable.ACCESSORY_SLOTS:
		var it: Dictionary = items.get(slot, {})
		if it.is_empty():
			hen.set_accessory(slot, null)
		else:
			hen.set_accessory(slot, HenLook.accessory_texture(cfg, slot, it), HenLook.placement_for(it, cfg.accessory_dir))
		_shown[slot] = String(it.get("id", ""))
	if will_show:
		hen.play_equip(changes)
	_outfit = outfit
	_outfit_char = hen.character_dir()
	_outfit_known = true
	var eat: Dictionary = prizes.by_id.get(String(eq.get("eat_anim", "")), {})
	if eat.is_empty():
		hen.set_eat_style(cfg.eat_style)
	else:
		hen.set_eat_style(String(eat.get("eat_style", "bounce")), int(eat.get("coins_per_bite", 1)))
	if skin.is_empty() or char_on:
		hen.set_skin(Color.WHITE, false)
	else:
		hen.set_skin(Color.html(String(skin.get("tint", "#ffffff"))), bool(skin.get("glow", false)))


## 窩與窩前緣的貼圖照這隻現在的角色包（有自己的家就用它的，沒有就用雞的窩；同 Main._apply_nest_textures）。位置、縮放不動。
func _apply_nest_textures() -> void:
	NestMorph.apply(nest, nest_front, NestMorph.home_of(hen), NEST_FRONT_Y)


## 換位置走到一半：窩壓扁、噗一下變成 home（NestMorph.home_of(走過來那隻)）、彈回來（同 Main.morph_nest_to）。
func morph_nest_to(home: Dictionary) -> void:
	if _nest_morph == null:
		_nest_morph = NestMorph.new(nest, nest_front, NEST_FRONT_Y)
	_nest_morph.start(home, _fx)


## 往前演 delta 秒（Main 照走路的時鐘每幀叫）。
func step_nest_morph(delta: float) -> void:
	if _nest_morph != null:
		_nest_morph.step(delta)


## 收掉（走完、被打斷）：scale 馬上回原樣、窩換回這隻真正的家。沒在演就什麼都不做。
func end_nest_morph() -> void:
	if _nest_morph != null and _nest_morph.stop():
		_apply_nest_textures()


func _nest_rect() -> Rect2:
	return nest.get_transform() * nest.get_rect() if nest.texture else Rect2(nest.position, Vector2.ZERO)


## 這隻（雞＋窩）在螢幕上的框（實際 px）：Main 開設定面板時不能蓋到（Dashboard._clear_spot）。
func hen_screen_rect() -> Rect2i:
	var r := hen.hit_rect().merge(_nest_rect())
	var a := Vector2(spot()) + world.to_global(r.position) * content_scale_factor
	var b := Vector2(spot()) + world.to_global(r.end) * content_scale_factor
	return Rect2i(Vector2i(a.round()), Vector2i((b - a).round()))


# ---------------------------------------------------------------- 血條、氣泡

func _build_bar() -> void:
	_bar = VBoxContainer.new()
	_bar.add_theme_constant_override("separation", BAR_STRIPE_SEP)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar)
	_usage_bar = UsageBar.new()
	_usage_bar.cfg = cfg
	_usage_bar.title = _name
	_usage_bar.set_agent_badge(String(account.get("service", "codex")), _name)
	_usage_bar.custom_minimum_size = Vector2(BAR_BOX_W, BAR_H)
	_usage_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_usage_bar.gui_input.connect(_on_bar_input)
	_usage_bar.level_reached.connect(_on_bar_level)
	_usage_bar.set_text(_name)
	_bar.add_child(_usage_bar)
	_weekly_bar = UsageBar.new()
	_weekly_bar.cfg = cfg
	_weekly_bar.moment = "weekly_bar"
	_weekly_bar.key = SessionUsage.WEEKLY_ALL   # 顏色同 Claude 那隻的 Weekly（藍）
	_weekly_bar.title = "Weekly"
	_weekly_bar.tiers = UsageBar.WEEKLY_TIERS
	_weekly_bar.compact_stripe = true   # 5 px 細條（Compact Coop E）：數字在氣泡裡
	_weekly_bar.intro_delay = UsageBar.INTRO_DELAY * 2
	_weekly_bar.custom_minimum_size = Vector2(BAR_BOX_W, UsageBar.STRIPE_H)
	_weekly_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_weekly_bar.gui_input.connect(_on_bar_input)
	_weekly_bar.visible = false
	_bar.add_child(_weekly_bar)
	_fable_bar = UsageBar.new()   # Claude 的 Fable weekly（2026-12-09 David：Claude 專屬的東西跟著 Claude 那隻）
	_fable_bar.cfg = cfg
	_fable_bar.moment = "weekly_bar"
	_fable_bar.key = SessionUsage.WEEKLY_FABLE   # 紫
	_fable_bar.title = "Fable"
	_fable_bar.tiers = UsageBar.WEEKLY_TIERS
	_fable_bar.compact_stripe = true
	_fable_bar.intro_delay = UsageBar.INTRO_DELAY * 3
	_fable_bar.custom_minimum_size = Vector2(BAR_BOX_W, UsageBar.STRIPE_H)
	_fable_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_fable_bar.gui_input.connect(_on_bar_input)
	_fable_bar.visible = false
	_bar.add_child(_fable_bar)


func _bar_strip() -> int:
	var h := BAR_H + BAR_MARGIN + BAR_BOTTOM_MARGIN
	for b in [_weekly_bar, _fable_bar]:
		if b != null and b.visible:
			h += UsageBar.STRIPE_H + BAR_STRIPE_SEP
	return int(h)


## 視窗底部真的留多高：自己的 _bar_strip，至少 strip_min（隔壁細條比較多時下面空著，血條的上緣還是跟整排同一條線）。
func strip_h() -> int:
	return maxi(_bar_strip(), strip_min)


func _build_tip() -> void:
	_tip = PanelContainer.new()
	_tip.visible = false
	_tip.z_index = 10
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.add_theme_stylebox_override("panel", _style(Color.WHITE, 12.0))
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 0)
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip_main = _label(16)
	_tip_weekly = _label(16)
	_tip_weekly.visible = false
	_tip_fable = _label(16)
	_tip_fable.visible = false
	rows.add_child(_tip_main)
	rows.add_child(_tip_weekly)
	rows.add_child(_tip_fable)
	_tip.add_child(rows)
	add_child(_tip)


func _label(font_size: int, centered := false) -> Label:
	var l := Label.new()
	l.add_theme_color_override("font_color", BAR_INK)
	l.add_theme_font_size_override("font_size", font_size)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if centered:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


static func _style(bg: Color, side_margin: float) -> StyleBoxFlat:
	var sb := PrizeArt.make_style(bg, Color.TRANSPARENT, 6, 0)
	sb.content_margin_left = side_margin
	sb.content_margin_right = side_margin
	return sb


## 點血條或細條：釘住氣泡 TIP_SEC 秒；釘著時再點一下收起來（滑鼠離開血條前不會因為滑過又打開）。
func _on_bar_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var now := Time.get_ticks_msec()
		if _tip.visible and now < _tip_pin_msec:
			_tip_pin_msec = 0
			_tip_hover_msec = 0
			_tip_dismissed = true
		else:
			_tip_pin_msec = now + int(TIP_SEC * 1000.0)
			_tip_dismissed = false
		_set_tip(now < _tip_pin_msec)
		set_input_as_handled()


## 滑過血條／細條就跳氣泡（Compact Coop E：細條沒有字，數字在這裡），離開 TIP_LINGER_SEC 後收（點過的釘到 TIP_SEC）。
## 看全域游標（同穿透）：穿透開著時視窗收不到滑鼠事件，mouse_entered／exited 靠不住。
func _tip_tick(win_point: Vector2) -> void:
	var now := Time.get_ticks_msec()
	var over := tip_hover_override == 1 if tip_hover_override >= 0 else (_bar.get_rect().has_point(win_point) or (_tip.visible and _tip.get_rect().has_point(win_point)))
	if not over:
		_tip_dismissed = false
	elif not _tip_dismissed:
		_tip_hover_msec = now + int(TIP_LINGER_SEC * 1000.0)
	_set_tip(now < _tip_hover_msec or now < _tip_pin_msec)


func _set_tip(on: bool) -> void:
	if on == _tip.visible:
		return
	_tip.visible = on
	if on:
		_update_tip()
		_tip.reset_size()   # 最上層的 Control 不會自己縮：排數／字寬變過就在打開時縮回最小尺寸
	restack_needed.emit(false)   # 開著的這隻拉到最上面（氣泡不被右邊那隻的窩蓋住）；收了回到右邊的在上面


## 底欄對窩置中、不出視窗（bar_extents，左右的雞照同一個算法排）；氣泡開著就貼在血條上方。
func _place_bar() -> void:
	if _bar.size != _bar.get_combined_minimum_size():
		_bar.reset_size()   # 字變短（「AG · 1.2M」→「AG · 0」）縮回最小尺寸：bar_extents 照最小尺寸算（沒變就不叫，2026-12-17 perf-lag-fix）
	var win := Vector2(size) / content_scale_factor   # 介面座標
	var at := Vector2(nest_local_x() - bar_extents().x, win.y - strip_h() + BAR_MARGIN)
	if not _bar.position.is_equal_approx(at):
		_bar.position = at
	if _tip.visible:
		var box := _usage_bar.get_global_rect()
		_tip.position = Vector2(clampf(box.get_center().x - _tip.size.x / 2.0, 0.0, maxf(win.x - _tip.size.x, 0.0)), box.position.y - 6.0 - _tip.size.y)


## 氣泡：管胖瘦的那個額度（% 與重置倒數；沒有額度 % 的寫這一輪吃了多少 token），有每週細條就再一排 Weekly %。
## 每幀重寫（Label 字一樣就不重排）。
func _update_tip() -> void:
	if not _tip.visible:
		return
	var now := Time.get_unix_time_from_system()
	var sec := _secs_left(_main, now)
	if _main.is_empty():
		var line: String = Lang.t("%s 讀取中…") % _name if not _awake else token_detail(_name, posmod(_count_total, maxi(cfg.deflate_counts, 1)), cfg)
		if _awake and String(account.get("service", "")) == "antigravity":   # open-source edition (v0.3.1): why there is no % yet
			line += "\n" + Lang.t("額度 % 會在你開始用 AI agent 幾分鐘後出現\n在那之前，血條顯示即時吃掉的 token")
		_tip_main.text = line   # one assignment per frame (a Label with the same text does not re-layout)
	elif sec < 0:
		_tip_main.text = "%s %d%%" % [_window_title(_name, _main), roundi(float(_main.pct))]
	else:
		_tip_main.text = _reset_text(_window_title(_name, _main), sec)
	_tip_weekly.visible = _weekly_shown()
	if _tip_weekly.visible:
		var title := "%s %d%%" % [_window_title(_name, _weekly), roundi(float(_weekly.pct))]   # 細條沒有字：% 寫在這裡
		var wsec := _secs_left(_weekly, now)
		_tip_weekly.text = title if wsec < 0 else _reset_text(title, wsec)
	_tip_fable.visible = _fable_shown()
	if _tip_fable.visible:
		var ftitle := "Fable %d%%" % roundi(float(_fable.pct))
		var fsec := _secs_left(_fable, now)
		_tip_fable.text = ftitle if fsec < 0 else _reset_text(ftitle, fsec)


static func _secs_left(w: Dictionary, now: float) -> int:
	if w.is_empty() or float(w.resets_at) <= 0.0:
		return -1
	return maxi(int(float(w.resets_at) - now), 0)


## 「Codex 5h」「Claude B weekly」：照 window_minutes 寫。
static func _window_title(who: String, w: Dictionary) -> String:
	var m := int(w.get("minutes", 0))
	if m > 0 and m <= CodexUsage.SHORT_MAX_MIN:
		return "%s %dh" % [who, maxi(m / 60, 1)]
	if m > 20160:   # Grok 有些方案是每月的額度
		return "%s monthly" % who
	return "%s weekly" % who


## 同 Main._reset_text：一天以上寫天＋小時，不到一天 h:mm:ss。
static func _reset_text(t: String, sec: int) -> String:
	if sec >= 86400:
		return Lang.t("%s 重置 ⏳ %dd %dh") % [t, sec / 86400, sec % 86400 / 3600]
	return Lang.t("%s 重置 ⏳ %s") % [t, PyCompat.hmmss(sec)]


# ---------------------------------------------------------------- 這個帳號的資料

## 新用掉的 token → 每 tokens_per_count 一枚硬幣（零頭留著）。沒有額度 % 的：照枚數變胖、滿一輪消風（token_fatness）。
func _on_tokens(n: int) -> void:
	ate.emit(n)
	_wake()
	DailyBurn.add(String(account.get("id", "codex")), n)   # 分享胖胖卡上的「今天吃掉」：每個帳號一本（主視窗那隻是 "claude"，不混進別的帳號）
	Telemetry.record_active_agent(String(account.get("id", "codex")))   # Steam stat: this agent is in use (a flag)
	hen.bond_eat(n)   # friendship: eating tokens together (PetBond, capped per day)

	_carry += n
	var coins := _carry / cfg.tokens_per_count
	if coins <= 0:
		return
	_carry -= coins * cfg.tokens_per_count
	var before := _count_total
	_count_total += coins
	hen.on_count(coins, _count_total)
	if not _meter:
		token_fatness(hen, cfg, before, _count_total)
		_show_tokens()


## 沒有額度 % 的雞（CoopHen、Main 跟別家時共用）：吃的枚數從 before 變 after。跨過 deflate_counts 的倍數 = 消風回到這一輪的級數
## （同引擎：先 deflate 再 fatness）；這一輪的級數比雞現在的高 = 變胖（Hen 一級一級演）。
static func token_fatness(h: Hen, c: AppConfig, before: int, after: int) -> void:
	var cyc := c.token_cycle(before, after)
	if int(cyc.deflates) > 0:
		h.on_deflate(0)
		h.on_fatness(int(cyc.level), float(cyc.ratio))
	elif int(cyc.level) > h.level:
		h.on_fatness(int(cyc.level), float(cyc.ratio))


## 一則回覆落地：啄一下、想事情的泡泡換燈泡／噗（硬幣等噗完）。要在 tokens 前面（CodexUsage 照這個順序發）。
## 這個帳號同時在忙／在等你的 session 數變了（各家資料來源的 sessions_changed；子 agent 不算）。
func _on_sessions(n: int) -> void:
	_feast.set_sessions(n, _feast_now())


## 大餐的時鐘：開遊戲到現在幾秒（同 Main._feast_now）。
static func _feast_now() -> float:
	return Time.get_ticks_msec() / 1000.0


## 這隻的大餐牌子、偵測（測試用）。
func feast_badge() -> FeastBadge:
	return _feast_badge


func feast() -> AgentFeast:
	return _feast


func _on_reply() -> void:
	hen.on_tick(1)
	hen.think_reply(1)


func _on_state(s: String) -> void:
	if s != "idle":
		_wake()
	hen.set_claude_state(s)
	var done := s == "idle" and _state_was != "idle"
	_state_was = s
	if done:
		task_done.emit()


## 額度：先處理用完／重置（雞先醒），再處理胖瘦（同 Main：AutoContinue 接在 _on_session_usage 前面）。
func _on_limits(short: Dictionary, long: Dictionary, reached: bool) -> void:
	var drive := short if not short.is_empty() else long
	_weekly = long if not short.is_empty() else {}
	_main = drive
	_on_limit_nap(reached, _reset_of_full(short, long))
	if drive.is_empty():
		return
	_wake_kind = ""
	var pct := float(drive.pct)
	var first := not _meter
	_meter = true
	_usage_bar.clear_custom()   # 本來照 token 填（天藍、「AG · 140k」）：換回一般的「名字: 42%」、危險色，從空的填上來
	_usage_bar.set_pct(pct, first)
	_sync_weekly_bar()
	var level := cfg.fatness_level_for(pct / 100.0)
	if first:
		print("[%s] 雞跟著 %s：%.0f%%" % [_name, _window_title(_name, drive), pct])
		hen.on_snapshot(level, pct / 100.0)
		_wake()
		usage_changed.emit()
		return
	if level < hen.level:
		hen.on_deflate(0)
		hen.on_fatness(level, pct / 100.0)
	usage_changed.emit()


## Weekly 細條（與氣泡裡那排）要不要出：兩個額度都有、設定頁這家的 Weekly 開關開著（AppConfig.weekly_enabled；2026-12-06 Boss 交接單 4.2）。
func _weekly_shown() -> bool:
	return not _weekly.is_empty() and cfg.weekly_enabled(String(account.get("service", "codex")))


## 照 _weekly_shown 收起或放出 Weekly 細條（視窗底部那條跟著變高變矮、右下角不動），出著就填到現在的 %。
func _sync_weekly_bar() -> void:
	var show := _weekly_shown()
	var fable := _fable_shown()
	if show != _weekly_bar.visible or fable != _fable_bar.visible:
		_weekly_bar.visible = show
		_fable_bar.visible = fable
		_bar.reset_size()
		apply_zoom(cfg.zoom)
	if show:
		_weekly_bar.set_pct(float(_weekly.pct))
	if fable:
		_fable_bar.set_pct(float(_fable.pct))


## Fable 細條要不要出：讀到了、設定頁 Fable 那格勾著（同主視窗的 Fable 小格）。
func _fable_shown() -> bool:
	return not _fable.is_empty() and bool(cfg.weekly.get(SessionUsage.WEEKLY_FABLE, false))


## Claude 的 Fable weekly（Main 從這隻的 SessionUsage 接過來給；只有預設的 Claude 那隻有）。
func set_fable(pct: float, resets_at: float) -> void:
	_fable = {"pct": pct, "resets_at": resets_at}
	if _fable_bar != null:
		_sync_weekly_bar()


## 設定頁切了 Weekly 開關（Main._on_weekly_toggled）：不用重開遊戲，細條、氣泡那排馬上跟著出來或收起。
## 還沒讀到兩個額度（只照 token 填的雞、只有一個額度的）就沒有細條可出：等 _on_limits。
func apply_weekly_setting() -> void:
	if _weekly_bar == null:
		return
	_sync_weekly_bar()
	if _tip != null and _tip.visible:
		_update_tip()
		_tip.reset_size()


## 用完的那個額度幾點重置（兩個都滿就等比較晚的那個）。
static func _reset_of_full(short: Dictionary, long: Dictionary) -> float:
	var at := 0.0
	for w in [short, long]:
		if not w.is_empty() and float(w.pct) >= 99.95:
			at = maxf(at, float(w.resets_at))
	return at


## 血條的填色往上跨過肥度分界：雞變胖到那一級（同 Main._on_bar_level）。
func _on_bar_level(lv: int) -> void:
	if _meter and lv > hen.level:
		hen.on_fatness(lv, float(_main.get("pct", 0.0)) / 100.0)


## 還沒讀到額度（Antigravity 沒開所以還沒問到、用 API key 的 Codex、Grok 免費方案沒有額度 %）：血條照這一輪吃了多少 token 填（滿 deflate_counts 枚 = 滿、
## 跨過去消風 = 退回去；Compact Coop E，2026-12-06），字寫「AG · 140k」、填色天藍（別家用自己的羽毛色）。
## 一批 token 進來就填（同 % 血條是「用了多少」、雞的胖瘦也是那時候算），一口一口的「+1」照舊。
func _show_tokens() -> void:
	if _meter:
		return
	var n := maxi(cfg.deflate_counts, 1)
	var coins := posmod(_count_total, n)
	_usage_bar.custom_text = token_label(_name, coins * cfg.tokens_per_count)
	_usage_bar.custom_color = token_color(String(account.get("service", "codex")), int(account.get("order", 0)))
	_usage_bar.set_pct(100.0 * coins / n)


## 沒有額度 % 的血條上的字：「AG · 140k」「AG B · 0」「Codex B · 1.2M」（Antigravity 寫 AG，血條才窄得下）。
static func token_label(who: String, tokens: int) -> String:
	return "%s · %s" % [who.replace("Antigravity", "AG"), UsageBar.format_tokens_short(tokens)]


## 沒有額度 % 的血條填色：Antigravity 天藍，別家照羽毛色（太暗的 Grok 炭黑在深槽上看不到：調亮）。
static func token_color(service: String, order: int) -> Color:
	if service == "antigravity":
		return AG_COLOR
	var c := Accounts.feather(service, order)
	return c.lerp(Color.WHITE, 0.45) if c.get_luminance() < 0.35 else c


## 氣泡裡的完整數字：「Antigravity · 140,000 / 10.0M (14/1000)」= 這一輪吃了幾個 token／一輪多少（枚數／一輪幾枚）。
static func token_detail(who: String, coins: int, c: AppConfig) -> String:
	var n := maxi(c.deflate_counts, 1)
	return "%s · %s / %s (%d/%d)" % [who, PyCompat.commas(coins * c.tokens_per_count), UsageBar.format_tokens_short(n * c.tokens_per_count), coins, n]


## 每咬一口飄「+1」（同 Main._on_bite）；連吃跳出來之後那一批不飄。
func _on_bite(_interval: float, _remaining: int) -> void:
	if _combo != null and _combo.bite():
		for l in _floats.get_children():
			if l is Label and l.text == "+1" and not l.has_meta("hushed"):
				l.set_meta("hushed", true)
				l.create_tween().tween_property(l, "modulate:a", 0.0, 0.12)
		return
	var l := Label.new()
	l.text = "+1"
	l.label_settings = _float_settings
	var head := hen.head_point()
	var stagger := float(_floats.get_child_count() % 4) * FLOAT_STAGGER
	l.position = Vector2(head.x - 20.0 + randf_range(-10.0, 10.0), head.y - COUNTER_GAP - 16.0 - stagger)
	_floats.add_child(l)
	l.pivot_offset = l.get_minimum_size() / 2.0
	l.scale = Vector2.ONE * 0.6
	l.create_tween().tween_property(l, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var t := create_tween()
	t.tween_property(l, "position:y", l.position.y - FLOAT_RISE, FLOAT_SEC).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(l, "modulate:a", 0.0, FLOAT_SEC).set_delay(FLOAT_SEC * 0.4)
	t.tween_callback(l.queue_free)


# ---------------------------------------------------------------- 還沒有資料：蓋被子睡覺（同 Main 的待機畫面）

## 被子裡那隻照這隻現在的樣子重畫（同 Main._refresh_bed；2026-12-14 David：睡著的時候換寵物，被子裡要馬上換）：
## 貼圖 = 現在這個角色的 bedtime.png，羽毛色只染雞自己。剛蓋被子、換裝（apply_outfit）都叫這個。沒在睡就不做事。
func _refresh_bed() -> void:
	if _bed == null:
		return
	var tex := hen.bedtime_texture()
	if tex != null:
		_bed.texture = tex
	_bed.material = HenRig.feather_material(feather()) if hen.bedtime_tinted() else null


func _begin_wait() -> void:
	hen.visible = false
	var tex := hen.bedtime_texture()   # 這隻現在是哪個角色就睡哪張（雞 = hen_bedtime.png）
	if tex:
		_bed = Sprite2D.new()
		_bed.centered = false
		_bed.offset = Vector2(-Hen.CELL / 2.0, -BED_BOTTOM)
		_bed.flip_h = true
		_bed.scale = Vector2.ONE * Hen.BASE_SCALE
		_bed.position = hen.position
		_refresh_bed()   # 貼圖 + 羽毛色（寵物不染）
		hen.add_sibling(_bed)
		var breath := _bed.create_tween().set_loops()
		breath.tween_property(_bed, "scale:y", Hen.BASE_SCALE * 1.03, BED_BREATH_SEC / 2.0).set_trans(Tween.TRANS_SINE)
		breath.tween_property(_bed, "scale:y", Hen.BASE_SCALE, BED_BREATH_SEC / 2.0).set_trans(Tween.TRANS_SINE)
		_z_timer = Timer.new()
		_z_timer.wait_time = BED_Z_SEC
		_z_timer.timeout.connect(_float_bed_z)
		add_child(_z_timer)
		_z_timer.start()
	_wait = PanelContainer.new()
	_wait.z_index = 10
	_wait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wait.add_theme_stylebox_override("panel", _style(Color.WHITE, 12.0))
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wait_label = _label(13, true)
	_wait_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # 名字是填進去的／WakeHint 已翻好：自己翻
	_wait_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_wait_tip = _label(11, true)
	_wait_tip.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_wait_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_wait_tip.add_theme_color_override("font_color", BAR_INK.lightened(0.3))
	_wait_tip.visible = false
	rows.add_child(_wait_label)
	rows.add_child(_wait_tip)
	_wait.add_child(rows)
	_show_wait_text()
	# 新電腦（2026-12-10）：那家還沒裝／還沒用過時寫「還沒找到」，裝好、第一次用了就換成「開 X 叫醒」；換語言也跟著換
	var recheck := Timer.new()
	recheck.wait_time = WakeHint.AGENT_REFRESH_SEC
	recheck.autostart = true
	recheck.timeout.connect(_show_wait_text)
	_wait.add_child(recheck)
	add_child(_wait)
	var pulse := _wait.create_tween().set_loops()
	pulse.tween_property(_wait, "modulate:a", 0.55, 0.9).set_trans(Tween.TRANS_SINE)
	pulse.tween_property(_wait, "modulate:a", 1.0, 0.9).set_trans(Tween.TRANS_SINE)


## ClaudeSource 轉來的 SessionUsage.hint（讀不到 /api/oauth/usage 的原因）：待機提示照它換（同 Main._on_session_hint）。
func _on_hint(kind: String) -> void:
	if _awake:
		return
	_wake_kind = kind
	_show_wait_text()


## 蓋被子等的那句：Claude（非 demo）照 WakeHint.line／tip（同主視窗）；別家照 WakeHint.agent_line。
func _show_wait_text() -> void:
	if _wait_label == null:
		return
	var service := String(account.get("service", "codex"))
	var dir := String(account.get("dir", ""))
	if service == "claude" and not account.has("demo"):
		var kind := WakeHint.kind_for(_wake_kind, dir)
		_wait_label.text = WakeHint.line(kind)
		if _wait_tip != null:
			_wait_tip.text = WakeHint.tip(kind)
			if _wait_tip.text == "":
				_wait_tip.visible = false
		return
	_wait_label.text = WakeHint.agent_line(service, dir)
	if _wait_tip != null:
		_wait_tip.text = ""
		_wait_tip.visible = false


## 起床：被子滑進草堆後面、淡出，雞淡入。
func _wake() -> void:
	if _awake:
		return
	_awake = true
	_wake_kind = ""
	if _wait != null:
		_wait.queue_free()
		_wait = null
		_wait_label = null
		_wait_tip = null
	if _z_timer:
		_z_timer.queue_free()
		_z_timer = null
	hen.visible = true
	if _bed:
		var bed := _bed
		_bed = null
		var t := bed.create_tween().set_parallel()
		t.tween_property(bed, "position:y", bed.position.y + BED_WAKE_SLIDE, BED_WAKE_SEC).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_property(bed, "modulate:a", 0.0, BED_WAKE_SEC)
		t.chain().tween_callback(bed.queue_free)
		hen.modulate.a = 0.0
		hen.create_tween().tween_property(hen, "modulate:a", 1.0, BED_WAKE_SEC)
	if not _meter:
		_show_tokens()   # 「AG · 0」、空的天藍血條


func _bed_rect() -> Rect2:
	return _bed.get_transform() * _bed.get_rect() if _bed else Rect2()


func _float_bed_z() -> void:
	if _bed != null:
		_spawn_z(_bed.position + (BED_Z_FROM - Vector2(Hen.CELL / 2.0, BED_BOTTOM)) * _bed.scale)


func _spawn_z(head: Vector2) -> void:
	var l := Label.new()
	l.text = "Z" if randf() < 0.5 else "z"
	l.label_settings = _z_settings
	l.position = head + Vector2(randf_range(-6.0, 6.0), -l.get_minimum_size().y)
	_floats.add_child(l)
	var t := create_tween().set_parallel()
	t.tween_property(l, "position", l.position + Vector2(-26.0, -BED_Z_RISE), BED_Z_LIFE).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_property(l, "modulate:a", 0.0, BED_Z_LIFE * 0.6).set_delay(BED_Z_LIFE * 0.4)
	t.chain().tween_callback(l.queue_free)


## 上方的提示（待機、用完）擺在窩／被子／雞頭上（視窗座標，同 Main._place_session_wait / _place_nap）。
func _place_panel(panel: PanelContainer, top_world: float) -> void:
	var win := Vector2(size) / content_scale_factor   # 介面座標
	var w := minf(260.0, win.x - 16.0)
	panel.custom_minimum_size.x = w
	panel.reset_size()
	var top := world.to_global(Vector2(0.0, top_world)).y
	var x := clampf(world.to_global(nest.position).x - w / 2.0, 0.0, maxf(win.x - w, 0.0))
	panel.position = Vector2(x, maxf(top - 12.0 - panel.size.y, 0.0))


# ---------------------------------------------------------------- 額度用完：睡到重置（同 Main 的 _on_limit_nap，沒有自動繼續）

func _on_limit_nap(on: bool, until: float) -> void:
	_nap_until = until
	if on == _napping:
		_update_nap_text()
		return
	_napping = on
	_nap_seq += 1
	if on:
		print("[%s] 額度用完：%.0f 秒後雞打呵欠、睡到重置" % [_name, NAP_DELAY_SEC])
		usage_changed.emit()   # 還沒睡著（能走）：通知 Main 讓這隻先走到左邊再睡
		var seq := _nap_seq
		get_tree().create_timer(NAP_DELAY_SEC).timeout.connect(func() -> void:
			if seq == _nap_seq:
				_fall_asleep())
		return
	if not _nap_started:
		return
	_nap_started = false
	print("[%s] 額度重置：鬧鐘響、雞起床" % _name)
	_nap_z.stop()
	Sfx.play("alarm")
	var shake := create_tween()
	shake.tween_method(_ring_shake, 0.0, 1.0, RING_SEC)
	shake.tween_callback(_wake_from_nap)


func _ring_shake(k: float) -> void:
	var a := sin(k * TAU * 9.0) * deg_to_rad(5.0) * (1.0 - k)
	if _nap_panel != null:
		_nap_panel.pivot_offset = _nap_panel.size / 2.0
		_nap_panel.rotation = a
	if _clock != null:
		_clock.rotation = a * 2.0
		if _clock_ring.size() == 2:
			_clock.texture = _clock_ring[int(k * RING_SEC / 0.09) % 2]


func _fall_asleep() -> void:
	_wake()   # 開場就是用完的：被子先收掉，雞才睡得下去
	_nap_started = true
	Sfx.play("yawn")
	hen.set_nap("limit", true)
	_build_nap_panel()
	_show_clock()
	_nap_z.start()
	_float_nap_z()


func _wake_from_nap() -> void:
	if _napping:
		return
	for n: CanvasItem in [_nap_panel, _clock]:
		if n != null:
			var t := n.create_tween()
			t.tween_property(n, "modulate:a", 0.0, BED_WAKE_SEC)
			t.tween_callback(n.queue_free)
	_nap_panel = null
	_nap_label = null
	_clock = null
	hen.set_nap("limit", false)
	Sfx.play("cluck")


func _build_nap_panel() -> void:
	if _nap_panel != null:
		_update_nap_text()
		return
	_nap_panel = PanelContainer.new()
	_nap_panel.z_index = 10
	_nap_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nap_panel.add_theme_stylebox_override("panel", _style(Color.WHITE, 12.0))
	_nap_label = _label(13, true)
	_nap_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_nap_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_nap_panel.add_child(_nap_label)
	add_child(_nap_panel)
	_update_nap_text()


func _update_nap_text() -> void:
	if _nap_label == null:
		return
	var at := AutoContinue.clock_text(_nap_until, Time.get_unix_time_from_system(), Lang.current())
	_nap_label.text = Lang.t("%s 額度用完了，等重置") % _name if at == "" else Lang.t("%s 額度用完了 · %s 重置") % [_name, at]


func _show_clock() -> void:
	var tex := hen.texture_for("alarm_clock.png", false)
	if tex == null or _clock != null:
		return
	_clock_ring.clear()
	for n in ["alarm_clock_ring_1.png", "alarm_clock_ring_2.png"]:
		var t := hen.texture_for(n, false)
		if t != null:
			_clock_ring.append(t)
	_clock = Sprite2D.new()
	_clock.texture = tex
	_clock.centered = false
	_clock.scale = nest.scale * CLOCK_SCALE
	_clock.offset = Vector2(-tex.get_width() / 2.0, -tex.get_height())
	_clock.position = nest.position + CLOCK_FROM_NEST
	_clock.z_index = 2
	world.add_child(_clock)


func _float_nap_z() -> void:
	if _napping and hen.visible:
		_spawn_z(hen.head_point() + Vector2(-18.0, 18.0))


# ---------------------------------------------------------------- 每幀：擺位、穿透；拖曳

func _process(_delta: float) -> void:
	_feast.update(_feast_now())   # 大餐：session 變少撐滿 5 秒才降級／收牌子
	if _bar == null:
		return
	var win_point := mouse_point()
	_tip_tick(win_point)
	_hungry_tick(win_point)
	_place_bar()
	_update_tip()
	if _wait != null:
		if _wait_tip != null:
			_wait_tip.visible = _wait_hint_at(win_point)
		var top := _bed_rect().position.y - BED_Z_RISE * 0.6 if _bed else _nest_rect().position.y
		_place_panel(_wait, top)
	if _nap_panel != null:
		_place_panel(_nap_panel, hen.hit_rect().position.y - BED_Z_RISE * 0.6)
	_rub_at(win_point)
	_update_passthrough(win_point)


## 「別浪費」提醒（2026-12-08 David；HungerNudge；同 Main._hungry_tick）：這個帳號的長額度（每週；Grok 月繳 = 每月）
## 24 小時內重置、還剩 10% 以上 → 告訴雞喊餓；滑鼠在泡泡上就跳那句話。兩個額度都有 = _weekly，只有長的 = _main。
func _hungry_window() -> Dictionary:
	return _weekly if not _weekly.is_empty() else _main


func _hungry_tick(win_point: Vector2) -> void:
	var now := Time.get_unix_time_from_system()
	var w := _hungry_window()
	var bed := Vector2.INF
	if _wait != null and _bed != null:
		var br := _bed_rect()
		bed = Vector2(br.get_center().x, br.position.y)
	hen.set_hungry(cfg.hungry_nudge and HungerNudge.wants(w, now), bed)
	var r := hen.hungry_rect()
	var over := false
	if r.has_area():
		over = hungry_hover_override == 1 if hungry_hover_override >= 0 else r.has_point(world.to_local(win_point))
	if not over:
		if _hungry_tip != null and _hungry_tip.visible:
			_hungry_tip.visible = false
		return
	if _hungry_tip == null:
		_hungry_tip = PanelContainer.new()
		_hungry_tip.z_index = 11
		_hungry_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hungry_tip.add_theme_stylebox_override("panel", _style(Color.WHITE, 12.0))
		_hungry_label = _label(16)
		_hungry_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		_hungry_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_hungry_tip.add_child(_hungry_label)
		add_child(_hungry_tip)
	var text := HungerNudge.tip_of(w, now)
	if text != _hungry_label.text:
		_hungry_label.text = text
		_hungry_tip.reset_size()
	_hungry_tip.visible = true
	var top := world.to_global(Vector2(r.get_center().x, r.position.y))
	var win := Vector2(size) / content_scale_factor
	var s := _hungry_tip.size
	_hungry_tip.position = Vector2(clampf(top.x - s.x / 2.0, 0.0, maxf(win.x - s.x, 0.0)), clampf(top.y - 4.0 - s.y, 0.0, maxf(win.y - s.y, 0.0)))


## The milestone quip bubble of this pet (tests).
func quips() -> PetQuips:
	return _quips


func hungry_tip_text() -> String:
	return _hungry_label.text if _hungry_tip != null and _hungry_tip.visible else ""


## 這個視窗座標點在待機提示上、而且那句有 ⓘ 說明（要接滑鼠才滑得出說明；沒說明的照舊整片穿透；同 Main._wait_hint_at）。
func _wait_hint_at(win_point: Vector2) -> bool:
	return _wait != null and _wait_tip != null and _wait_tip.text != "" and _wait.get_rect().has_point(win_point)


## 會接滑鼠的只有雞、被子、窩、底欄（血條＋細條）、開著的氣泡、有 ⓘ 說明的待機提示；其餘（硬幣跑道、視窗疊到隔壁那隻的部分）都穿透。
func _hit_areas() -> Array[PackedVector2Array]:
	var boxes: Array[Rect2] = [_bar.get_rect(), world.global_transform * hen.hungry_rect()]
	if _tip.visible:
		boxes.append(_tip.get_rect())
	if _wait != null and _wait_tip != null and _wait_tip.text != "":
		boxes.append(_wait.get_rect())
	if extra_areas.is_valid():
		boxes.append_array(extra_areas.call())
	var out := _hold_areas()
	out.append_array(hen.hit_areas())
	for r in boxes:
		out.append(PetShape.box(r))
	return out


## The nest and the blanket she sleeps under (window coordinates): not her, but they can be dragged too.
func _hold_areas() -> Array[PackedVector2Array]:
	var out := PetShape.of(nest)
	out.append_array(PetShape.of(_bed))
	return out


func _hit_at(win_point: Vector2) -> bool:
	return PetShape.hit(_hit_areas(), win_point)


## 游標在這個視窗的哪裡（介面座標）。
func mouse_point() -> Vector2:
	return Vector2(WinPassthrough.mouse_position() - position) / content_scale_factor


## Main 的動態 FPS（2026-12-17 perf-lag-fix）：游標在這個視窗上、正被按著／拖著、她沒在歇著、小夥伴、血條在填、連吃、俏皮話 → 要 ACTIVE_FPS。
func fps_active(mouse: Vector2i) -> bool:
	if visible and Rect2i(position, size).has_point(mouse):
		return true
	if _dragging or _press_armed:
		return true
	if hen != null and not hen.resting():
		return true
	if _chicks != null and _chicks.count() > 0:
		return true
	for bar in [_usage_bar, _weekly_bar, _fable_bar]:
		if bar != null and (bar as Control).is_processing():
			return true
	return (_combo != null and _combo.count > 0) or (_quips != null and _quips.showing())


## The mouse is here (window coordinates) and no button holds the pet: back and forth over her head = rubbing her (Hen.rub).
func _rub_at(win_point: Vector2) -> void:
	if not _press_armed:
		hen.rub(world.to_local(win_point))


func _update_passthrough(win_point: Vector2) -> void:
	if not _drawn:
		return
	if WinPassthrough.by_areas():
		_pass.set_areas(_hit_areas())
		return
	var want := not (_press_armed or _hit_at(win_point))
	if want == _passthrough:
		return
	_passthrough = want
	_pass.set_passthrough(want)


## 放開左鍵（點雞、點血條、拖完；_unhandled_input 之前、GUI 吃掉之前都看得到）：Windows 按下去就把這個視窗拉到最上面了，
## 請 Main 照左右重排（右邊的在上面）。拖完 = user_action（別的平台也重排）。
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		restack_needed.emit(_dragging)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		quit_requested.emit()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_on_press(event.position)
		else:
			if _press_ask and not _dragging:
				ask_clicked.emit()
			elif _press_pet and not _dragging:
				hen.click()   # one click = pet (heart); a second one within Hen.DOUBLE_CLICK_SEC = party dance
			_press_pet = false
			_press_ask = false
			_press_armed = false
			_dragging = false
	elif event is InputEventMouseMotion and _press_armed:
		var moved := DisplayServer.mouse_get_position() - _press_screen
		if not _dragging and Vector2(moved).length() > DRAG_MIN_PX:
			_dragging = true
		if _dragging:
			position = DisplayServer.mouse_get_position() - _drag_offset


## 按在雞、被子或窩上：咯一聲；移動超過 DRAG_MIN_PX 才開始拖。
func _on_press(win_point: Vector2) -> void:
	var p := world.to_local(win_point)
	if extra_hit.is_valid() and extra_hit.call(p):
		extra_pressed.emit()
		return
	var on_hen := PetShape.hit(hen.hit_areas(), win_point)
	_press_ask = bool(account.get("main", false)) and (on_hen or hen.think_rect().has_point(p)) and hen.think_mode() == "ask"
	_press_pet = on_hen
	if on_hen:
		hen.touch(win_point)
		Sfx.play("cluck")
	if on_hen or PetShape.hit(_hold_areas(), win_point):
		_press_armed = true
		_dragging = false
		_press_screen = DisplayServer.mouse_get_position()
		_drag_offset = Vector2i(win_point)
