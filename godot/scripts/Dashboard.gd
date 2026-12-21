class_name Dashboard
extends Window
## Dashboard（DESIGN §08「Dashboard」，2026-09-18 依 Claude Design 稿；取代 SettingsWindow + 畫在主視窗裡的 InventoryPanel）：
## 獨立的原生 OS 視窗 440×600（不透明、有標題列、不走穿透邏輯），三個分頁（收藏、寵物、設定）——
##   收藏：篩選列（全部 + 有東西的類型）+ 「合成」toggle、5 欄物品格（裝備中的格子打綠勾；2026-09-18 使用者定：不要上面那排裝備欄）。
##   2026-11-17（Daniel P1「排序還是有點亂」、David：照 Bongo Cat）：照稀有度分成幾層（神話 → 傳說 → 稀有 → 普通，每層一行標題＋件數），
##   層裡帽子 → 臉部 → 頸部、同類照目錄順序；篩選改成只列那一類（原本是把別類變暗）、每顆篩選鈕帶件數；名字可以兩行；
##   穿著中的格子保留稀有度框，底下一條綠色「穿著中」（原本整個換成墨色粗框，看不出稀有度）。
##   2026-09-23 使用者定：只列「有畫好的圖」（item.image 的檔案存在）而且「持有」的物品，格子直接放那張圖；
##   程式畫 placeholder 的物品（皮膚／吃法／窩飾）和沒取得的都不列（原本的「?」格拿掉），什麼都沒有時顯示一行提示。
##   設定（2026-11-21 Daniel「dashboard需要更新UIUX針對這些新按鈕(關閉雞雞」、David 選 C）：一張清單卡，一排一件事——
##   大小（− 125% +，按一下就生效）、音量、語言、Weekly／Fable 使用率條、自動繼續 Claude（ⓘ 看說明）；開資料夾那顆拿掉（David：存檔封起來了，玩家用不到）；
##   標題列右邊三顆快捷鈕：靜音、回到右下角、關閉母雞（直接結束遊戲，不再問；David 定）。Daniel 11-22 加的「開機時自動打開」是清單裡一排，
##   他的「結束遊戲」鈕就是標題列那顆紅色電源鈕。清單卡放在 ScrollContainer 裡：再加排不用再把面板加高。
##   寵物（2026-12-07 David：寵物 type = character 改成解鎖制，從收藏頁搬出來）：預設母雞＋每隻寵物一張卡，解鎖的點了就換、
##   沒解鎖的是深色剪影＋稀有度＋「未解鎖」；收藏、寵物分頁上各自有沒看過的新東西就亮小紅點。
## 唯一入口是主視窗底欄的 ≡（點母雞不開）；開在上次看的分頁，第一次是收藏。
## 「合成」開一個 CraftWindow 在右邊 16 px（放不下改左邊）、頂端對齊，跟著 Dashboard 移動。
##   合成視窗關著：點物品 = 試穿（2026-10-16 David：每次換配件都先預覽——母雞身上畫成閃閃的鬼影，點正穿著的 = 試脫），
##   格子下面出現「取消／穿上」，按「穿上」才真的換、母雞演變身；關視窗、Esc、切到設定、開合成都等於取消。
##   開著：點物品 = 放 1 件進合成格（pot），點合成格 = 取回，關掉 = 全部取回。
##   按「合成」：Main 演合成（Juice.CRAFT：十件材料從合成格飛進母雞嘴裡、元氣彈、在窩裡生一顆合成蛋），演完前收藏頁鎖住（「合成中…」）；
##   窩裡有蛋（金蛋或合成蛋）時合成按鈕寫「先打開窩裡的蛋」不能按（set_craft_block）。
##   格子的框照稀有度加粗，傳說、神話的框會發光、有反光掃過（DashUI.rarity_fx；2026-10-18 David）。
##   新拿到、還沒點過的物品左上角有 NEW。
##   規則：同稀有度 cost 件（第一件決定稀有度）、最高級不能合、裝備中的那件保留 1 件；不能放的格子變暗。
## 資料不自己改：裝備／卸下／合成都發訊號給 Main，Main 改完 Inventory 再呼叫 refresh()。
## 需要 project.godot 的 display/window/subwindows/embed_subwindows=false，否則會被畫進主視窗裡。

signal equip_requested(slot: String, item: Dictionary)   # 寵物頁點了一隻解鎖的寵物（slot = "character"）：點了就換，不試穿
signal unequip_requested(slot: String)   # 寵物頁點了預設母雞：slot = "character"
signal custom_pets_reload_requested      # Pets tab "Reload": Main rescans <data_dir>/custom_pets/ and redraws every hen (CustomPets, 2026-12-12)
signal hen_selected(id: String)            # 收藏／寵物頁上面那排點了另一隻雞（帳號 id）：之後換裝的是牠（2026-12-10 每隻各穿各的）
signal preview_toggled(item: Dictionary)   # 點了一件（試穿／試脫／取消那件）：Main 算新的試穿、回呼 set_preview
signal wear_requested                      # 「穿上」
signal preview_cancelled                   # 「取消」、關視窗、切分頁、開合成
signal craft_requested(ids: Array, starts: Array)   # 合成格滿了按「合成」：ids = 那 cost 件；starts = CraftWindow.slot_icons()（材料起飛的地方）
signal demo_pressed                    # 測試用：demo_craft 停完、按了「合成」（合成了沒都發）：Main 的自動合成排隊再看一次
signal apply_requested(zoom: float)     # 設定頁大小那排按了 − 或 +（新的倍率，馬上套用）
signal snap_requested                   # 標題列「回到右下角」
signal quit_requested                   # 標題列「關閉母雞」：Main 存檔、結束遊戲（macOS 配件 app 沒有 Dock 圖示、Cmd+Tab，主要靠這顆和 Esc）
signal autostart_toggled(on: bool)      # 設定頁「開機時自動打開」開／關（Main 寫／刪 Autostart 的檔，用 set_autostart 回報）
signal language_changed(choice: String)   # 設定頁按了「自動／English／中文／日本語／한국어」（Lang.CHOICES 之一）
signal hen_toggled(id: String, on: bool)         # 設定頁「母雞」那排勾／取消一家（id = "agent:<家>"；立刻生效）
signal hen_count_changed(service: String, n: int)   # 那家旁邊的 1／2／3 選了別的（2026-12-05 David：那家要幾隻雞）
signal weekly_toggled(key: String, on: bool)   # 設定頁勾／取消 weekly 那兩個選項（key = SessionUsage.WEEKLY_*；立刻生效）
signal sound_changed(on: bool, volume: float)  # 設定頁音效那排：勾開關、放開音量滑桿（立刻生效）
signal quips_toggled(on: bool)                 # Settings "Pet quips" on / off (2026-12-12; PetQuips.gd; default on)
signal hungry_toggled(on: bool)                # 設定頁「額度快重置時喊餓」開／關（2026-12-08；立刻生效）
signal alert_toggled(on: bool)                 # 設定頁「Claude 做完、問你時叫一聲」開／關（2026-11-27；立刻生效）
signal meeting_requested(minutes: int)         # 設定頁「會議模式」按了 30 分／1 小時／2 小時：Main 關面板、把雞藏起來（2026-11-27）
signal reset_reminders_toggled(on: bool)   # 設定頁「免費重置券提醒」開／關（Main 存 window.json）
signal reset_restore_requested             # 那排的「顯示藏起來的券（N）」：被記成用掉的券放回來（按錯「已經用過了」時用）
signal auto_continue_toggled(on: bool, reopen: bool)   # 「自動繼續 Claude」：on = 在同意畫面按了「允許」（reopen = 那格「重開關掉的視窗」，只有 Windows）；off = 取消勾
signal share_requested(style: String, how: String)   # 分享面板的「複製圖片」（how = copy）、「分享」（share）（2026-12-04）：Main 存那張卡、放剪貼簿或開分享視窗，再用 share_status 回報
signal share_preview_requested(style: String)  # 分享面板要看 style 那張：Main 離屏畫好，用 share_preview 送回來
signal share_style_changed(style: String)      # 玩家在分享面板換了樣子：Main 記進 window.json（下次打開停在這個）
signal wishlist_opened(how: String)            # 試玩版按了「加入願望清單」："overlay"（Steam 覆蓋介面）／"browser"（Wishlist.open）

const SIZE := Vector2i(440, 712)   # 2026-11-09 600 → 656：設定頁加了音效那排（含署名），600 會把最下面的按鈕擠出去；2026-11-16 → 712：「自動繼續 Claude」那排；11-22 Daniel 加開機那排時 → 768，同天設定頁改成一張可捲動的清單卡，回到 712
const AC_TIP := "額度重置後，Claude 會從中斷的地方接著做。"   # 「自動繼續 Claude」的 ⓘ 氣泡（2026-11-21 David：說明收進 ⓘ，那排只留一行）
const QUIPS_TIP := "連吃破紀錄、想很久、胖到 Lv4、大家一起吃、摸摸牠的時候，寵物會說一句話。"   # the ⓘ next to "Pet quips"
const IMPORT_NOTE_SEC := 5.0   # how long the "Imported: ..." line stays under the Pets tab buttons
const HUNGRY_TIP := "每週額度 24 小時內就要重置、還剩 10% 以上時，母雞會冒泡泡跟你討代幣。"   # 「額度快重置時喊餓」那排的 ⓘ（2026-12-08）
const TICKET_TIP := "Claude 送免費的額度重置時，母雞會叼給你看，快到期時提醒你去用。"   # 「免費重置券提醒」那排的 ⓘ（2026-11-23）
const BUBBLE_MAX_W := 280.0   # ⓘ／快捷鈕小氣泡的字最寬多少，再長就換行
const GAP_ABOVE_HEAD := 16
const CRAFT_GAP := 16
const TAB_INV := "inv"
const TAB_PETS := "pets"
const TAB_SETTINGS := "settings"
const TABS := [[TAB_INV, "收藏", DashUI.ICON_GRID], [TAB_PETS, "寵物", DashUI.ICON_PAW], [TAB_SETTINGS, "設定", DashUI.ICON_SLIDERS]]
const FILTERS := [["all", "全部"], ["skin", "造型"], ["eat_anim", "吃法"], ["nest_deco", "窩飾"], ["hat", "帽子"], ["face", "臉部"], ["neck", "頸部"]]   # 篩選 = PrizeTable.SLOTS（2026-09-20 加配件三欄）；只畫出有物品可列的那幾顆。2026-10-19 David 嫌標籤怪：一律兩個字，皮膚不叫「寵物」。2026-12-07 角色搬到寵物頁
const TYPE_ORDER := ["hat", "face", "neck", "skin", "eat_anim", "nest_deco"]   # 同一層稀有度裡的順序（戴上去由上往下）
const HEN_DIR := "res://assets/sprites/hen/"   # 預設母雞的骨架（寵物頁第一張卡的縮圖）；Main 用 set_data 傳 AppConfig.hen_dir
const PET_COLS := 3
const PET_H := 178            # 寵物卡高度：縮圖 + 名字 + 稀有度 + 署名／未解鎖 + 「使用中」那條
const PET_PIC := 84
const PET_LOCKED := Color("#3c3a44")   # 還沒解鎖的剪影色
const NEW_DOT := Color("#E5483B")      # 分頁上的小紅點（同 Main 的 ≡ 紅點）
const COLS := 5
const CELL_H := 88   # 名字兩行放得下（2026-11-17 原本 76、一行截斷）
const ACCESSORY_DIR := "res://assets/sprites/accessories/"   # 跟 AppConfig.accessory_dir 預設相同；Main 用 set_data 傳真正的值
const DIM := Color(1, 1, 1, 0.35)
const ShareCardScript := preload("res://scripts/ShareCard.gd")   # 只拿相機圖示（ShareCard 沒有 class_name）
const TOAST_SEC := 4.0        # 分享胖胖卡的結果在相機上留幾秒
## 分享面板的四種樣子（ShareCard 的 a–d；David 12-04：「players should have the options」，預設 A）：[style, 按鈕上的字]
## 試玩版的願望清單橫幅（Wishlist.gd，2026-12-10）
const WISHLIST_TITLE := "喜歡這個試玩版嗎？"
const WISHLIST_TITLE_B := "解鎖全部 %d 隻寵物"   # A/B exp_wishlist_cta variant B (AbTest, 2026-12-18): benefit headline; %d = full_pet_count
const WISHLIST_SUB := "完整版上架時，Steam 會通知你"
const WISHLIST_BTN := "加入願望清單"
const WISHLIST_TIP := "在 Steam 打開 Token Eater 完整版的商店頁"
const WISHLIST_BG := Color("#FFF6DA")   # 同選擇畫面勾著的卡
const WISHLIST_BTN_MIN_W := 112.0
const ICON_HEART := '<svg xmlns="http://www.w3.org/2000/svg" width="SIZE" height="SIZE" viewBox="0 0 24 24" fill="FILL" stroke="COLOR" stroke-width="2.2" stroke-linejoin="round"><path d="M12 20.5s-7.5-4.6-7.5-10.2A4.3 4.3 0 0 1 12 7.6a4.3 4.3 0 0 1 7.5 2.7c0 5.6-7.5 10.2-7.5 10.2z"/></svg>'
const SHARE_STYLES := [["a", "護照卡"], ["b", "Token 卡"], ["c", "桌面卡"], ["d", "母雞卡"]]   # B 的英文 Tokens（David 12-04：不叫 Big number）

var _inv: Inventory
var _prizes: PrizeTable
var _tab := TAB_INV
var _filter := "all"
var _acc_dir := ACCESSORY_DIR   # 配件圖資料夾（判斷「有沒有畫好的圖」＋ 格子裡放的圖）
var _hen_dir := HEN_DIR         # 預設母雞的骨架資料夾（寵物頁）
var _pot: Array = []          # 合成格裡的物品 id（依放入順序）
var _hidden := {}             # item id -> 還在路上的件數（Main._arriving：獎品卡還沒飛進 ≡、合成蛋還沒開）：先不算進收藏頁，免得還沒開就看到
var _craft_block := ""        # 不能合成的原因（Main：窩裡有蛋時「先打開窩裡的蛋」）；空 = 可以
var _craft: CraftWindow
var _last_pos := Vector2i.ZERO   # 上一幀的位置：變了就把合成視窗帶著走（只在合成視窗開著時逐幀看）
var _ui := 1.0                # 這次開的顯示比例（UiScale.fit 過）：視窗整窗放大這麼多，合成視窗跟著用同一個
var zoom_max := AppConfig.ZOOM_MAX   # 大小那排的 + 最大到哪（Main._zoom_cap：雞的視窗要塞得進螢幕）
var _avoid: Array = []        # 每隻雞（雞＋窩）在螢幕上的框（Rect2i）：面板、合成視窗不能蓋到（2026-12-05 David）
var _head := Vector2i.ZERO    # 主視窗那隻的頭（螢幕 px）
var _hen_bottom := 0          # 主視窗那隻的腳（螢幕 px）

var _stats: Label
var _tab_btns := {}           # tab id -> Button
var _pages := {}              # tab id -> Control
var _applied := 1.0           # 目前的倍率（大小那排中間的數字）
var _size_l: Label            # 「125%」
var _minus: Button            # 大小 −／+（到頭的那顆變淡不能按）
var _plus: Button
var _chip_icon: TextureRect   # _row 剛做好的那排左邊小圖示（音量那排記成 _vol_icon）
var _lang_btns := {}          # Lang.CHOICES -> Button（設定頁語言那排，五顆連在一起）
var hen_rows: Array = []:     # 「母雞」那排的勾勾框：[{id: "agent:<家>", label, on, note?, count?, soon?}]（Main._hen_rows 設）。面板在 _init 就蓋好了：設的時候才插進去
	set(v):
		hen_rows = v
		_rebuild_hen_rows()
var _settings_list: VBoxContainer   # 設定頁那張清單卡
var _hen_after: Control             # 「母雞」那排插在這排（語言）後面
var _hen_nodes: Array = []          # 「母雞」那排（含上面的細線）：換一批時整排拿掉
var _hen_btns := {}           # hen_rows 的 id -> 勾勾框
var _hen_on := {}             # hen_rows 的 id -> 勾著沒
var _count_btns := {}         # hen_rows 的 id -> 「1 ▾」（那家勾著才出現）
var _count_menu: Control      # 「1 ▾」按下去攤開的那塊（連同後面接點擊的透明層；蓋在面板上，同 _bubble；null = 沒開）
var _claude_rows: Array = []  # 只跟 Claude 有關的那幾排（Weekly、Fable weekly、自動繼續、免費重置券）：Claude 關掉就藏（set_claude_on）
var _service_rows := {}       # "codex"／"antigravity" -> 只跟那家有關的那幾排（Weekly 細條開關）：那家有雞才出（set_active_services）
var _quips_btn: Button   # the "Pet quips" switch
var dna_seed := ""       # the player's Shiny seed (Main gives cfg.dna_seed; PetDna.is_shiny(seed, pet id))
var _import_dialog: FileDialog   # Pets tab "Import Pet" (made on first use)
var _import_note := ""           # result of the last import, already translated; shown until _import_note_until (msec)
var _import_note_ok := true
var _import_note_until := 0
var _hungry_btn: Button  # 「額度快重置時喊餓」的開關
var _alert_btn: Button   # 「Claude 做完、問你時叫一聲」的開關
var _alert_title: Label  # 那排的名稱：Claude 關掉時拿掉「Claude」（叫一聲跟著主視窗那隻，不管是哪家）
var _weekly_btns := {}        # AppConfig.WEEKLY_JSON 的鍵（SessionUsage.WEEKLY_*、AppConfig.WEEKLY_CODEX／WEEKLY_ANTIGRAVITY）-> Button（開關）
var _mute_btn: Button         # 標題列的喇叭：靜音／開聲音
var _sound_on := true
var _vol_icon: TextureRect    # 音量那排的小圖示：靜音時換成打叉的喇叭
var _vol_slider: HSlider      # 音效音量 0–1
var _vol_l: Label             # 「70%」
var _vol_dragging := false    # 拖滑桿中：放開才發 sound_changed（點軌道跳過去的那下直接發）
var _boot_btn: Button         # 「開機時自動打開」開關（這個作業系統不支援就沒有那排 = null）
var _boot_err: Label          # 開／關失敗的原因（平常藏著）
var _ac_btn: Button           # 「自動繼續 Claude」開關
var _ac_info: Button          # 那排標題旁的 ⓘ：滑過去（或按）出 AC_TIP 的小氣泡
var _bubble: PanelContainer   # 滑過 ⓘ、標題列快捷鈕時馬上出的小氣泡（_show_bubble；第一次用才做）
var _bubble_l: Label
var _ac_status: Label         # Main 給的狀態（設定中、關掉中、出錯、macOS 要開新終端機）；空 = 藏起來
var _ac_link: LinkButton      # 缺 Node.js 之類：一顆開網頁的連結（平常藏著）
var _consent: Control         # 同意畫面（蓋在整個 Dashboard 上；null = 沒開）
var _rt_btn: Button           # 「免費重置券提醒」開關（ResetTicket.gd）
var _rt_info: Button          # 那排的 ⓘ
var _rt_restore: LinkButton   # 「顯示藏起來的券（N）」：有券被記成用掉才出現（2026-11-25 David：按錯了救不回來）
var _hens: Array = []         # 兩隻以上的雞時，收藏／寵物頁上面那排「幫誰換裝」：[{id, label, color}]（Main._dress_hens；一隻 = 空，不出那排）
var _acct := ""               # 現在幫哪個帳號那隻換裝（Inventory 的 acct；"" = 預設帳號）
var _marks := {}              # 試穿中：id -> "add"（試穿）/"remove"（試脫）；Main 用 set_preview 給
var _summary := ""
var _note := ""               # 試穿時的附註（例如母雞在睡覺：按「穿上」直接換好、沒有變身）
var _look := {}               # 試穿的小預覽要畫什麼（Main._look_of；空 = 不畫）
var _portrait: OutfitPreview  # 試穿那一排左邊的小雞（2026-10-17 David：雞身上不放鬼影，改在收藏頁小小預覽）；頁面重建時搬過去，不重做
var _locked := false          # 變身中：格子、合成都先不能點
var _lock_text := ""
var _demo_wait := false       # 測試用：demo_craft 放好了、還在停（還沒按「合成」，收藏頁還沒鎖）
var _share_btn: Button        # 標題列的相機（分享胖胖卡）
var _toast := ""              # 相機上那句結果（「已複製！也存到…」）；留到 _toast_until（msec），這之前滑鼠移開也不收
var _toast_until := 0
var share_style := "a"        # 分享面板停在哪個樣子（Main 從 window.json 給；玩家換了就改、發 share_style_changed）
var _share_panel: Control     # 分享面板（蓋在整個收藏頁上，同同意畫面；null = 沒開）
var _share_pic: TextureRect   # 預覽那張卡
var _share_wait: Label        # 預覽還沒畫好時的「做卡中…」
var _share_chips := {}        # style -> Button
var _share_note: Label        # 按「複製圖片」之後的結果（已複製！也存到…）
var _share_busy := false      # 正在存、放剪貼簿、開分享視窗：「複製圖片」「分享」先不能按
var _share_copy: Button       # 「複製圖片」
var _share_send: Button       # 「分享」（系統的分享視窗）
var wishlist_strip: PanelContainer   # 試玩版最下面那條願望清單橫幅（正式版藏著）
var _wishlist_btn: Button
var _wishlist_title: Label
var wishlist_variant := "A"          # AbTest exp_wishlist_cta: which headline the strip shows (Main: set_wishlist_variant)
var wishlist_steam = null            # 測試用：假的 GodotSteam（null = Wishlist.open 自己找）
var wishlist_opener := Callable()    # 測試用：代替 OS.shell_open


func _init() -> void:
	close_requested.connect(close)
	window_input.connect(_on_window_input)
	_portrait = OutfitPreview.new()
	_build()
	set_process(false)
	_craft = CraftWindow.new()
	_craft.close_requested.connect(_set_craft_open.bind(false))
	_craft.take_requested.connect(_on_take)
	_craft.clear_requested.connect(_on_clear)
	_craft.craft_requested.connect(_on_craft)
	add_child(_craft)


func set_data(inv: Inventory, prizes: PrizeTable, accessory_dir := ACCESSORY_DIR, hen_dir := HEN_DIR) -> void:
	_inv = inv
	_prizes = prizes
	_acc_dir = accessory_dir
	_hen_dir = hen_dir
	_refresh_wishlist_copy()   # variant B counts the pets in this catalog


## 不能合成的原因（空 = 可以）：合成視窗的按鈕改寫這句、不能按（2026-10-19：合成蛋要生在窩裡，窩裡最多一顆）。
## 現在有哪幾隻雞、收藏頁在幫哪一隻換裝（Main）：兩隻以上才出上面那排；只有一隻時什麼都不多。
func set_hens(hens: Array, selected: String) -> void:
	var same := selected == _acct and hens.size() == _hens.size()
	if same:
		for i in hens.size():
			same = same and String(hens[i].id) == String(_hens[i].id) and String(hens[i].label) == String(_hens[i].label)
	_hens = hens
	_acct = selected
	if not same:
		refresh()


## 上面那排「幫誰換裝」：每隻一顆（牠的羽毛色圓點 + 名字），選中的墨底白字；點了發 hen_selected。兩隻以上才叫。
func _hen_bar() -> HFlowContainer:
	var bar := HFlowContainer.new()
	bar.add_theme_constant_override("h_separation", 6)
	bar.add_theme_constant_override("v_separation", 6)
	for h in _hens:
		var id := String(h.id)
		var on := id == _acct
		var fg := Color.WHITE if on else DashUI.INK
		var pill := DashUI.button("", 12, 700, DashUI.padded(DashUI.style(DashUI.INK if on else Color.WHITE, DashUI.INK if on else DashUI.LINE, 16), 10, 0), fg)
		pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pill.disabled = _locked
		pill.tooltip_text = Lang.t("幫 %s 換裝") % String(h.label)
		pill.pressed.connect(hen_selected.emit.bind(id))
		var center := CenterContainer.new()
		center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 5)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var dot := PanelContainer.new()
		dot.custom_minimum_size = Vector2(10, 10)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var c: Color = h.get("color", DashUI.MUTED)
		dot.add_theme_stylebox_override("panel", DashUI.style(Color(c, 1.0), Color.WHITE if on else DashUI.INK, 5, 1))
		row.add_child(dot)
		var name_l := DashUI.label(String(h.label), 12, fg, 700)
		name_l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # 帳號的名字不翻；先量寬度
		row.add_child(name_l)
		center.add_child(row)
		pill.add_child(center)
		pill.custom_minimum_size = Vector2(row.get_combined_minimum_size().x + 22, 30)
		bar.add_child(pill)
	return bar


## 帳號 id → 那排上的名字（找不到就寫 id 的前半：「codex|…」→「codex」）。
func _hen_label(id: String) -> String:
	for h in _hens:
		if String(h.id) == id:
			return String(h.label)
	return id.get_slice("|", 0)


func set_craft_block(text: String) -> void:
	if text == _craft_block:
		return
	_craft_block = text
	refresh()


func is_locked() -> bool:
	return _locked


## 測試用：demo_craft 放好了、還沒按「合成」（Main 的自動合成排隊看這個：不然那一秒裡會一次拿走好幾個，只合到最後一個）。
func demo_waiting() -> bool:
	return _demo_wait


## Main 的 _arriving（同一個字典，Main 改了這裡就看得到）：還在路上的獎品先不列（2026-10-19：合成蛋還沒開就在收藏頁看到成品會破梗）。
func set_hidden(counts: Dictionary) -> void:
	_hidden = counts


## 收藏頁上這件算幾件：持有數扣掉還在路上的。
func _shown_count(id: String) -> int:
	return maxi(_inv.count_of(id) - int(_hidden.get(id, 0)), 0)


## 這件有沒有畫好的圖（prizes.json item.image 指的檔案存在）；沒有的是程式畫的 placeholder，收藏頁不列。
func _image_path(item: Dictionary) -> String:
	return DashUI.item_image(item, _acc_dir)


## 收藏頁列出來的物品：有畫好的圖、而且持有至少 1 件（不算還在路上的）。寵物不列（2026-12-07：在寵物頁）。
## 排序（2026-11-17）：稀有度高的在前，同稀有度照 TYPE_ORDER（帽 → 臉 → 頸），同類照目錄順序。
func _listed_items() -> Array:
	var out: Array = []
	var cat := {}
	for i in _prizes.items.size():
		var item: Dictionary = _prizes.items[i]
		if not PrizeTable.is_pet(item) and _image_path(item) != "" and _shown_count(String(item.id)) > 0:
			out.append(item)
			cat[String(item.id)] = i
	var rank := func(item: Dictionary) -> Array:
		var t := TYPE_ORDER.find(String(item.type))
		return [-_prizes.rarity_order.find(String(item.rarity)), t if t >= 0 else TYPE_ORDER.size(), int(cat[String(item.id)])]
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra: Array = rank.call(a)
		var rb: Array = rank.call(b)
		for k in ra.size():
			if ra[k] != rb[k]:
				return ra[k] < rb[k]
		return false)
	return out


## 打開（或已開著就拉到前面），分頁停在上次看的那頁：大小那排寫目前倍率，面板擺在不蓋到任何一隻雞的地方（_clear_spot）；之後不再跟著雞動。
## ui = 面板放大幾倍（Main._panel_scale：電腦的顯示比例 × 大小，2026-12-05 David「the settings panel should also scale」）：
## 整個視窗連字一起放大；螢幕放不下就放大到剛好塞得下（UiScale.fit）。avoid = 每隻雞在螢幕上的框（Main._hen_rects）。
func open_at(head_screen: Vector2i, applied: float, hen_bottom_screen: int, ui := 1.0, avoid: Array = []) -> void:
	_applied = applied
	_refresh_zoom()
	wishlist_strip.visible = Wishlist.shown()   # 試玩版才有（正式版永遠藏著）
	if wishlist_strip.visible:   # the player sees this variant of the wishlist headline now (A/B exposure, once per player)
		Telemetry.record_ab_exposure(AbTest.EXP_WISHLIST_CTA, wishlist_variant)
	if not visible:
		_head = head_screen
		_hen_bottom = hen_bottom_screen
		_avoid = avoid
		var usable := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
		set_ui_scale(UiScale.fit(SIZE, ui, usable))
		position = _clear_spot(usable)
		show()
	elif mode == Window.MODE_MINIMIZED:   # 2026-11-21 David：最小化之後按 ≡ 要叫得回來（Windows 會還原成最小化前的樣子，最大化的照樣最大化）
		mode = Window.MODE_WINDOWED
	_set_tab(_tab)
	grab_focus()


## 設定頁改了大小（Main._on_settings_apply）：面板跟著雞一起放大縮小。按的那顆 − ／ + 留在滑鼠底下（連按不用追著按鈕跑）；
## 雞變大之後蓋到她就重新找位子（_clear_spot）。最大化、最小化的時候不動。
func rescale(ui: float, head_screen: Vector2i, hen_bottom_screen: int, avoid: Array) -> void:
	_head = head_screen
	_hen_bottom = hen_bottom_screen
	_avoid = avoid
	if not visible or mode != Window.MODE_WINDOWED:
		return
	var usable := DisplayServer.screen_get_usable_rect(current_screen)
	var s := UiScale.fit(SIZE, ui, usable)
	if not is_equal_approx(s, _ui):
		var mouse := DisplayServer.mouse_get_position()
		var anchor := mouse if Rect2i(position, size).has_point(mouse) else position   # 滑鼠不在面板上（測試）：左上角不動
		var at := Vector2(anchor - position) / _ui   # 那一點在面板裡的哪裡（100% 的座標）
		set_ui_scale(s)
		position = _clamp_in(Vector2i((Vector2(anchor) - at * s).round()), usable)
	if _cover(position) > 0:
		position = _clear_spot(usable)


## 面板擺哪（2026-12-05 David：「never cover the hen」）：依序試 雞頭正上方 → 整排雞的左邊 → 右邊 → 雞下方，
## 夾進螢幕後一點都不碰到雞（_avoid）的第一個就用；每個都會碰到就把面板縮小一點再試（最小 UiScale.MIN）；
## 縮到最小還是不行（螢幕太小、雞太大）就照原本的大小、選碰到最少的那個。
func _clear_spot(usable: Rect2i) -> Vector2i:
	var want := _ui
	var s := want
	while true:
		for p: Vector2i in _spots(usable):
			if _cover(p) == 0:
				return p
		if s <= UiScale.MIN + 0.001:
			break
		s = maxf(s * 0.85, UiScale.MIN)
		set_ui_scale(s)
	set_ui_scale(want)
	var best := Vector2i.ZERO
	var least := -1
	for p: Vector2i in _spots(usable):
		var c := _cover(p)
		if least < 0 or c < least:
			best = p
			least = c
	return best


## _clear_spot 依序試的位置（已夾進螢幕）。整排雞 = 所有雞的框合起來（其他帳號的雞排在主視窗那隻左邊）。
func _spots(usable: Rect2i) -> Array:
	var gap := roundi(GAP_ABOVE_HEAD * _ui)
	var title := roundi(UiScale.TITLE_BAR * _ui)
	var row := Rect2i(_head, Vector2i.ZERO)
	for r: Rect2i in _avoid:
		row = row.merge(r)
	var raw := [
		Vector2i(_head.x - size.x / 2, _head.y - gap - size.y),   # 雞頭正上方（面板下緣離頭 gap）
		Vector2i(row.position.x - gap - size.x, row.end.y - size.y),   # 整排雞的左邊，下緣對齊雞腳
		Vector2i(row.end.x + gap, row.end.y - size.y),   # 整排雞的右邊
		Vector2i(_head.x - size.x / 2, _hen_bottom + gap + title),   # 雞下方（舊的退路）
	]
	return raw.map(func(p: Vector2i) -> Vector2i: return _clamp_in(p, usable))


## 夾進螢幕可用範圍；上面留標題列（Windows 畫在 position 上面）。
func _clamp_in(p: Vector2i, usable: Rect2i) -> Vector2i:
	var title := roundi(UiScale.TITLE_BAR * _ui)
	return Vector2i(clampi(p.x, usable.position.x, maxi(usable.end.x - size.x, usable.position.x)),
		clampi(p.y, usable.position.y + title, maxi(usable.end.y - size.y, usable.position.y + title)))


## 面板（含標題列、外面留一點空隙）擺在 p 時蓋到雞多少（px²）；0 = 一點都沒碰到。
func _cover(p: Vector2i) -> int:
	return _cover_rect(Rect2i(p - Vector2i(0, roundi(UiScale.TITLE_BAR * _ui)), size + Vector2i(0, roundi(UiScale.TITLE_BAR * _ui))))


## 合成視窗擺在 x（頂端對齊面板）時蓋到雞多少。
func _craft_cover(x: int) -> int:
	var title := roundi(UiScale.TITLE_BAR * _ui)
	return _cover_rect(Rect2i(Vector2i(x, position.y - title), _craft.size + Vector2i(0, title)))


func _cover_rect(r: Rect2i) -> int:
	var me := r.grow(roundi(GAP_ABOVE_HEAD * _ui * 0.5))
	var n := 0
	for h: Rect2i in _avoid:
		n += me.intersection(h).get_area()
	return n


## 整個視窗（跟合成視窗）放大 s 倍：內容照 100% 的 SIZE 排版，視窗實際是 SIZE × s px。
func set_ui_scale(s: float) -> void:
	_ui = s
	UiScale.apply_to_window(self, SIZE, s)
	_craft.set_ui_scale(s)


## 收藏庫內容變了（拿到獎品、裝備、合成）就叫一次；沒開著不做事。
func refresh() -> void:
	if not visible or _inv == null or _prizes == null:
		return
	_stats.text = Lang.t("開蛋 %d · 合成 %d") % [_inv.eggs_opened, _inv.crafted]
	_paint_tabs()   # 分頁上的 NEW 小紅點跟著收藏庫變
	if _tab == TAB_INV:
		_build_inv_page()
	elif _tab == TAB_PETS:
		_build_pets_page()
	if _craft.visible:
		_craft.refresh(_pot, _prizes, _acc_dir, _lock_text if _locked else _craft_block)


func _process(_delta: float) -> void:
	if position != _last_pos:
		_craft.position += position - _last_pos
		_last_pos = position


## 開著（沒最小化）的收藏頁、合成視窗：Main 照左右重排雞的疊順序之後把它們拉回最上面（Main._restack_coops）。
func open_windows() -> Array:
	return [self, _craft].filter(func(w: Window) -> bool: return w.visible and w.mode != Window.MODE_MINIMIZED)


## 關 Dashboard：合成視窗一起關（合成格全部取回），試穿取消。
func close() -> void:
	_close_share()
	_cancel_preview()
	_set_craft_open(false, false)
	hide()


func _on_window_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if _share_panel != null:   # 分享面板開著：Esc 先關面板
			_close_share()
		else:
			close()


## Main 算好的試穿：marks（id -> add / remove）、那一排的字、附註、小預覽（look）。空 marks = 沒在試穿。
func set_preview(marks: Dictionary, summary := "", note := "", look := {}) -> void:
	_marks = marks
	_summary = summary
	_note = note
	_look = look
	refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _portrait != null and is_instance_valid(_portrait) and _portrait.get_parent() == null:
		_portrait.free()   # 沒在試穿時小預覽不在樹上：自己收


## 變身中：格子、合成先不能點，下面顯示 text；演完 Main 再解開。
func set_locked(on: bool, text := "") -> void:
	if on == _locked and text == _lock_text:
		return
	_locked = on
	_lock_text = text
	refresh()


func _cancel_preview() -> void:
	if not _marks.is_empty():
		preview_cancelled.emit()


# ---------------------------------------------------------------- 骨架

func _build() -> void:
	var col := DashUI.window_root(self, "Token Eater", SIZE)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	header.add_child(DashUI.badge(40.0, 12, DashUI.icon(DashUI.ICON_EGG)))
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.add_child(DashUI.label("金蛋母雞", 18, DashUI.INK, 700))
	_stats = DashUI.label("開蛋 0 · 合成 0", 12, DashUI.MUTED)
	names.add_child(_stats)
	header.add_child(names)
	# 快捷鈕（2026-11-21 David 選 C）：哪個分頁都按得到；關閉母雞直接結束，不再問（David 定）
	var quick := HBoxContainer.new()
	quick.add_theme_constant_override("separation", 6)
	# 分享胖胖卡（2026-12-04）：一按就做好一張卡、放進剪貼簿；金黃底（主按鈕的顏色）讓它比旁邊三顆顯眼
	_share_btn = _quick_button(ShareCardScript.ICON_CAMERA, DashUI.INK, func() -> String: return _toast if Time.get_ticks_msec() < _toast_until else "分享胖胖卡")
	DashUI.restyle(_share_btn, DashUI.style(DashUI.GOLD, DashUI.INK, 10))
	_share_btn.pressed.connect(_open_share)
	quick.add_child(_share_btn)
	_mute_btn =_quick_button(DashUI.ICON_SOUND_ON, DashUI.INK, func() -> String: return "靜音" if _sound_on else "開聲音")
	_mute_btn.pressed.connect(func() -> void:
		var on := not _sound_on
		set_sound(on, _vol_slider.value)
		sound_changed.emit(on, _vol_slider.value)
		_show_bubble(_mute_btn, "靜音" if _sound_on else "開聲音"))   # 滑鼠還停在上面：氣泡跟著換
	quick.add_child(_mute_btn)
	var snap := _quick_button(DashUI.ICON_CORNER, DashUI.INK, func() -> String: return "回到右下角")
	snap.pressed.connect(snap_requested.emit)
	quick.add_child(snap)
	var power := _quick_button(DashUI.ICON_POWER, DashUI.RED, func() -> String: return "關閉母雞")
	power.pressed.connect(quit_requested.emit)
	quick.add_child(power)
	header.add_child(quick)
	col.add_child(header)

	var track := PanelContainer.new()
	track.add_theme_stylebox_override("panel", DashUI.padded(DashUI.style(DashUI.TRACK, Color.TRANSPARENT, 14, 0), 4, 4))
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	for spec in TABS:
		var b := DashUI.button("", 14, 700, DashUI.style(Color.TRANSPARENT, Color.TRANSPARENT, 10))
		b.custom_minimum_size = Vector2(0, 40)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_set_tab.bind(spec[0]))
		_tab_btns[spec[0]] = b
		tabs.add_child(b)
	track.add_child(tabs)
	col.add_child(track)

	var inv_page := VBoxContainer.new()
	inv_page.add_theme_constant_override("separation", DashUI.GAP)
	inv_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(inv_page)
	_pages[TAB_INV] = inv_page
	var pets_page := VBoxContainer.new()
	pets_page.add_theme_constant_override("separation", DashUI.GAP)
	pets_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(pets_page)
	_pages[TAB_PETS] = pets_page
	var settings := _build_settings_page()
	col.add_child(settings)
	_pages[TAB_SETTINGS] = settings
	# 試玩版：最下面一條「把完整版加入願望清單」（Wishlist.gd；正式版不出）。每個分頁都在、不蓋到桌面上的雞
	wishlist_strip = _wishlist_strip()
	wishlist_strip.visible = Wishlist.shown()
	col.add_child(wishlist_strip)


## 試玩版的願望清單橫幅：淡金底、金框（同選擇畫面勾著的卡），左邊愛心、中間兩行字、右邊金色主按鈕。
## 整條都按得到（按鈕以外的地方也是）、滑過去手指游標＋墨色小氣泡說會打開哪裡。字放不下就先縮小（英文、日文比中文長）。
func _wishlist_strip() -> PanelContainer:
	var strip := PanelContainer.new()
	strip.name = "WishlistStrip"
	var idle_sb := DashUI.padded(DashUI.style(WISHLIST_BG, DashUI.GOLD, 14, 2), 10, 6)
	var hover_sb := idle_sb.duplicate() as StyleBoxFlat
	hover_sb.bg_color = WISHLIST_BG.darkened(0.05)
	hover_sb.border_color = DashUI.INK   # 滑過去框變墨色：看得出整條都按得到
	strip.add_theme_stylebox_override("panel", idle_sb)
	strip.mouse_filter = Control.MOUSE_FILTER_STOP
	strip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	strip.mouse_entered.connect(func() -> void: strip.add_theme_stylebox_override("panel", hover_sb))
	strip.mouse_exited.connect(func() -> void: strip.add_theme_stylebox_override("panel", idle_sb))
	strip.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
			Sfx.play("click")
			_on_wishlist())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var heart := DashUI.icon_rect(DashUI.icon(ICON_HEART, DashUI.INK, "#" + DashUI.GOLD.to_html(false), 18))
	heart.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(heart)
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", 0)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := DashUI.clip_label(WISHLIST_TITLE, 13, DashUI.INK, 900)
	DashUI.shrink_to_fit(title, 13, 10)
	text.add_child(title)
	_wishlist_title = title
	var sub := DashUI.clip_label(WISHLIST_SUB, 11, DashUI.MUTED, 600)
	DashUI.shrink_to_fit(sub, 11, 8)
	text.add_child(sub)
	row.add_child(text)
	_wishlist_btn = DashUI.button(WISHLIST_BTN, 13, 900, DashUI.padded(DashUI.primary_style(true, 10, 3), 12, 2))   # 左右留 12：日文「ウィッシュリスト」不貼邊
	_wishlist_btn.name = "WishlistButton"
	_wishlist_btn.custom_minimum_size = Vector2(WISHLIST_BTN_MIN_W, 34)
	_wishlist_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_wishlist_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_wishlist_btn.pressed.connect(_on_wishlist)
	_hover_tip(_wishlist_btn, func() -> String: return WISHLIST_TIP)
	row.add_child(_wishlist_btn)
	strip.add_child(row)
	return strip


## 按了願望清單（按鈕或那一條）：Steam 覆蓋介面開得了就開，不然開瀏覽器（Wishlist.open）。測試可以換掉 wishlist_opener。
func _on_wishlist() -> void:
	if not Wishlist.shown():
		return   # 正式版不出這條（保險：就算被叫到也不開）
	var how := Wishlist.open(wishlist_steam, wishlist_opener)
	Telemetry.record_milestone(Telemetry.WISHLIST_CLICKED)
	Telemetry.record_ab_conversion(AbTest.EXP_WISHLIST_CTA, wishlist_variant)
	Telemetry.flush(true)   # the number the Demo is for: hand it to Steam now, not 30 s later
	wishlist_opened.emit(how)


## AbTest exp_wishlist_cta (2026-12-18): Main gives this player's variant once Steam is up. Unknown -> "A" (control).
func set_wishlist_variant(v: String) -> void:
	wishlist_variant = v if AbTest.has_variant(AbTest.EXP_WISHLIST_CTA, v) else "A"
	_refresh_wishlist_copy()


## The strip's headline now: A = WISHLIST_TITLE; B = WISHLIST_TITLE_B with the full game's pet count, already translated
## (it is formatted). B needs a catalog with at least 2 pets, else A.
func wishlist_title() -> String:
	var n := full_pet_count(_prizes)
	if wishlist_variant == "B" and n >= 2:
		return Lang.t(WISHLIST_TITLE_B) % n
	return WISHLIST_TITLE


## The full game's pets, for variant B: every built-in pet with its art in this build. The Demo's catalog still lists the
## pets it cannot hatch ("demo": false), so this is the full game's number there too. The Hen is not counted (everyone
## starts with her); players' custom pets are not in prizes.items.
static func full_pet_count(prizes: PrizeTable) -> int:
	if prizes == null or not prizes.valid:
		return 0
	var n := 0
	for item: Dictionary in prizes.items:
		if PrizeTable.is_pet(item) and not PrizeTable.is_custom(item) and prizes.has_art(item):
			n += 1
	return n


## Headline text for the variant and language. A keeps Godot's auto-translate (the key itself); B is formatted, so it is
## translated here and redone on a language switch (relabel).
func _refresh_wishlist_copy() -> void:
	if _wishlist_title == null:
		return
	var t := wishlist_title()
	_wishlist_title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_INHERIT if t == WISHLIST_TITLE else Node.AUTO_TRANSLATE_MODE_DISABLED
	_wishlist_title.text = t
	_wishlist_title.resized.emit()   # DashUI.shrink_to_fit only re-fits on a resize


func _set_tab(tab: String) -> void:
	_tab = tab
	if tab != TAB_INV:
		_cancel_preview()
		_set_craft_open(false, false)   # 合成只在收藏頁有意義：離開就全部取回
	for spec in TABS:
		_pages[spec[0]].visible = spec[0] == tab
	_paint_tabs()
	refresh()


## 分頁鈕：選中的白底墨框；收藏、寵物那兩顆有沒看過的新東西時字後面一顆小紅點（2026-12-07：NEW 分開算，見 _tab_has_new）。
func _paint_tabs() -> void:
	for spec in TABS:
		var id: String = spec[0]
		var on := id == _tab
		var b: Button = _tab_btns[id]
		var fg := DashUI.INK if on else Color("#6E5A49")
		DashUI.restyle(b, DashUI.style(Color.WHITE if on else Color.TRANSPARENT, DashUI.INK if on else Color.TRANSPARENT, 10), fg)
		DashUI.clear(b)
		DashUI.button_content(b, DashUI.icon(spec[2], fg), spec[1], 14, 700, fg)
		if _tab_has_new(id):
			var dot := PanelContainer.new()
			dot.custom_minimum_size = Vector2(8, 8)
			dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			dot.add_theme_stylebox_override("panel", DashUI.style(NEW_DOT, Color.TRANSPARENT, 4, 0))
			b.get_child(b.get_child_count() - 1).get_child(0).add_child(dot)   # button_content 的那排（圖示、字）後面


## 這個分頁有沒有標 NEW 的東西（卡片還在飛的不算）：收藏 = 寵物以外收藏頁看得到的，寵物 = 解鎖了還沒點過的寵物。
func _tab_has_new(tab: String) -> bool:
	if _inv == null or _prizes == null or tab == TAB_SETTINGS:
		return false
	for id in _inv.unseen:
		var item: Dictionary = _prizes.by_id.get(String(id), {})
		if item.is_empty() or _shown_count(String(id)) <= 0 or PrizeTable.is_pet(item) != (tab == TAB_PETS):
			continue
		if tab == TAB_PETS or _image_path(item) != "":
			return true
	return false


# ---------------------------------------------------------------- 收藏頁

## 這件現在能不能放進合成格（規則在 Inventory.can_add_to_craft；還在路上的那幾件不能放）。
func _can_put(item: Dictionary) -> bool:
	var id := String(item.id)
	return _craft.visible and _inv.can_add_to_craft(_prizes, _pot, id) and _pot.count(id) < _shown_count(id)


## 整頁重建（篩選列、物品格、合成提示）：狀態一變就重畫，東西少不用做差異更新。
func _build_inv_page() -> void:
	var page: VBoxContainer = _pages[TAB_INV]
	if _portrait.get_parent():
		_portrait.get_parent().remove_child(_portrait)   # 先拿出來：舊的那一排要被清掉
	DashUI.clear(page)
	var crafting := _craft.visible
	if _hens.size() >= 2:
		page.add_child(_hen_bar())   # 兩隻以上：先選幫哪一隻換裝

	var listed := _listed_items()
	var types := {}
	for item in listed:
		var t := String(item.type)
		types[t] = int(types.get(t, 0)) + 1
	if _filter != "all" and not types.has(_filter):
		_filter = "all"   # 篩到的那類已經沒東西（合成掉了）就退回全部

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	for f in FILTERS:
		if f[0] != "all" and not types.has(f[0]):
			continue
		var on: bool = _filter == f[0]
		bar.add_child(_filter_pill(f[0], f[1], listed.size() if f[0] == "all" else int(types[f[0]]), on))
	bar.add_child(DashUI.spacer())
	var toggle := DashUI.button("", 13, 900, DashUI.style(DashUI.GOLD if crafting else Color.WHITE, DashUI.INK, 12, 2, 0 if crafting else 3))
	toggle.custom_minimum_size = Vector2(80, 36)
	toggle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	toggle.disabled = _locked
	DashUI.button_content(toggle, DashUI.icon(DashUI.ICON_STAR, DashUI.INK, "none", 15), "合成", 13, 900)
	toggle.pressed.connect(_toggle_craft)
	bar.add_child(toggle)
	page.add_child(bar)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var shelves := VBoxContainer.new()
	shelves.add_theme_constant_override("separation", 12)
	shelves.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var shown := listed.filter(func(it: Dictionary) -> bool: return _filter == "all" or String(it.type) == _filter)
	for i in range(_prizes.rarity_order.size() - 1, -1, -1):   # 神話 → 普通（Bongo Cat 的收藏也是高稀有度在上）
		var r := String(_prizes.rarity_order[i])
		var group := shown.filter(func(it: Dictionary) -> bool: return String(it.rarity) == r)
		if group.is_empty():
			continue
		var shelf := VBoxContainer.new()
		shelf.add_theme_constant_override("separation", 6)
		shelf.add_child(_shelf_header(r, group.size()))
		var grid := GridContainer.new()
		grid.columns = COLS
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for item in group:
			grid.add_child(_make_cell(item, crafting))
		for k in (COLS - group.size() % COLS) % COLS:   # 補滿最後一排：不然只有兩件的那層，格子會被撐成兩倍寬
			var pad := Control.new()
			pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
			grid.add_child(pad)
		shelf.add_child(grid)
		shelves.add_child(shelf)
	if listed.is_empty():
		# 放進 shelves，不能直接塞進 ScrollContainer：它只排第一個子節點，第二個沒有寬度，
		# 自動換行就變成一個字一行（2026-11-18 Steam 版新存檔、0 件收藏實測）
		var empty := DashUI.label("還沒有收藏。開蛋拿到的配件會列在這裡。", 13, DashUI.MUTED)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.custom_minimum_size = Vector2(0, 160)
		shelves.add_child(empty)
	scroll.add_child(shelves)
	page.add_child(scroll)

	if _locked:   # 變身中、合成中：格子、合成都先不能點
		var lock := DashUI.label(_lock_text, 13, DashUI.INK, 700)
		lock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		page.add_child(lock)
	elif crafting:
		var hint := DashUI.label(_craft_hint(), 12, DashUI.MUTED)
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		page.add_child(hint)
	elif not _marks.is_empty():
		page.add_child(_preview_row())


## 篩選鈕：名稱＋淡一點的件數（「帽子 15」）。內容是自己排的子節點，按鈕寬度照內容算。
func _filter_pill(id: String, text: String, n: int, on: bool) -> Button:
	var fg := Color.WHITE if on else DashUI.INK
	var pill := DashUI.button("", 12, 700, DashUI.padded(DashUI.style(DashUI.INK if on else Color.WHITE, DashUI.INK if on else DashUI.LINE, 16), 10, 0), fg)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.pressed.connect(_set_filter.bind(id))
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_l := DashUI.label(Lang.t(text), 12, fg, 700)
	name_l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # 先翻好再量寬度（還沒進場景樹時 Label 不會自己翻）
	row.add_child(name_l)
	var cnt := DashUI.label(str(n), 12, Color(1, 1, 1, 0.7) if on else DashUI.MUTED, 500)
	cnt.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	row.add_child(cnt)
	center.add_child(row)
	pill.add_child(center)
	pill.custom_minimum_size = Vector2(row.get_combined_minimum_size().x + 22, 32)
	return pill


## 一層稀有度的標題：稀有度色圓點、名稱、件數、一條淡線拉到右邊。
func _shelf_header(rarity_id: String, n: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dot := PanelContainer.new()
	dot.custom_minimum_size = Vector2(10, 10)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.add_theme_stylebox_override("panel", DashUI.style(_prizes.rarity_color(rarity_id), Color.TRANSPARENT, 5, 0))
	row.add_child(dot)
	row.add_child(DashUI.label(_prizes.rarity_name(rarity_id), 13, DashUI.INK, 700))
	var cnt := DashUI.label(str(n), 13, DashUI.MUTED, 500)
	cnt.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	row.add_child(cnt)
	var rule := ColorRect.new()
	rule.color = DashUI.LINE
	rule.custom_minimum_size = Vector2(0, 2)
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(rule)
	return row


## 試穿那一排（格子下面）：左邊小預覽（雞穿上試穿那套的樣子），右邊試穿／試脫了哪些 + 附註 +「取消」「穿上」（只有試脫時寫「脫下」）。
func _preview_row() -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", DashUI.padded(DashUI.style(Color.WHITE, DashUI.GOLD, 14, 2), 12, 10))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	if not _look.is_empty():
		var frame := PanelContainer.new()
		frame.add_theme_stylebox_override("panel", DashUI.style(Color("#FFF8EA"), DashUI.LINE, 12, 1))
		frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		frame.add_child(_portrait)
		row.add_child(frame)
		_portrait.show_look(_look)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(col)
	var what := DashUI.label(_summary, 13, DashUI.INK, 700)
	what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(what)
	if _note != "":
		var note := DashUI.label(_note, 12, DashUI.MUTED)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(note)
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 8)
	var cancel := DashUI.button("取消", 14, 700, DashUI.style(Color.WHITE, DashUI.INK, 12))
	cancel.pressed.connect(preview_cancelled.emit)
	var only_remove := not _marks.values().has("add")
	var wear := DashUI.button("脫下" if only_remove else "穿上", 14, 900, DashUI.primary_style(true, 12, 3))
	wear.pressed.connect(wear_requested.emit)
	for b in [cancel, wear]:
		b.custom_minimum_size = Vector2(0, 44)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btns.add_child(b)
	col.add_child(btns)
	return card


func _craft_hint() -> String:
	if _pot.size() >= _prizes.craft_cost:
		return "合成格滿了，到合成視窗按「合成」。"
	if not _pot.is_empty():
		return Lang.t("目前放的是「%s」，只能再放同稀有度的物品；裝備中的那件會保留。") % _prizes.rarity_name(_prizes.rarity_of(_pot[0]))
	return Lang.t("先放的第一件決定稀有度；裝備中的那件會保留，%s不能再進階。") % _prizes.rarity_name(String(_prizes.rarity_order[-1]))


## 物品格（只給 _listed_items 的物品：有圖、持有）：白底稀有度框 + 那張圖 + 名稱，右上剩餘數、左上綠勾 = 裝備中。
## 框照稀有度加粗（DashUI.RARITY_BORDER；2026-10-18 David），傳說、神話另外疊會動的光（DashUI.rarity_fx）。
## 篩選不符、或合成開著但放不進去的格子變暗。
func _make_cell(item: Dictionary, crafting: bool) -> Button:
	var id := String(item.id)
	var n := _shown_count(id)
	var in_pot := _pot.count(id)
	var left := n - in_pot
	var equipped := _inv.is_equipped(id, _acct)
	var put := _can_put(item)
	var mark := "" if crafting else String(_marks.get(id, ""))
	var others := _inv.worn_count_other(id, _acct)   # 別隻身上穿了幾件
	var taken := not crafting and not equipped and mark == "" and not _inv.can_wear(item, _acct)   # 每一件都被別隻穿走了：這隻不能穿
	var pet_id := String(_inv.outfit_of(_acct).get("character", ""))
	var pet_item: Dictionary = _prizes.by_id.get(pet_id, {}) if pet_id != "" else {}
	var incompatible := not crafting and not equipped and mark == "" and not HenLook.is_compatible(pet_item, id)
	var rarity_id := String(item.rarity)
	var rc := _prizes.rarity_color(rarity_id)
	var sb := DashUI.rarity_style(rc, rarity_id, 12)
	var own_ring := true   # 框是稀有度色（傳說、神話的框上效果照畫）
	if mark == "add":
		sb = DashUI.style(Color.WHITE, DashUI.GOLD, 12, 5, 3)   # 試穿中：金色粗框
		own_ring = false
	# 穿著中：保留稀有度框，底下一條綠色「穿著中」（2026-11-17；原本整個換成墨色粗框，看不出稀有度）
	var wearing := equipped and not crafting and mark == ""
	var b := DashUI.button("", 11, 400, sb)
	b.custom_minimum_size = Vector2(0, CELL_H)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.disabled = (crafting and not put) or _locked or taken or incompatible
	if (crafting and not put) or taken or incompatible:
		b.modulate = DIM
	elif mark == "remove":
		b.modulate = Color(1, 1, 1, 0.55)   # 試脫：淡掉

	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 6
	col.offset_right = -6
	col.offset_top = 8
	col.offset_bottom = -18 if wearing else -6
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(col)
	var shine := DashUI.rarity_fx(rarity_id, rc, 12, own_ring, float(id.hash() % 1000) / 1000.0 * 3.0)
	if shine:
		b.add_child(shine)

	var rarity := _prizes.rarity_name(rarity_id)
	if crafting:
		b.tooltip_text = Lang.t("%s（%s）%s") % [Lang.t(item.name), rarity, Lang.t("：點擊放入合成格" if put else "：不能放入")]
	else:
		var tip := "：點擊試穿"
		if incompatible:
			tip = "：目前寵物不適用"
		elif taken:
			var who: Array = _inv.wearers(id, _acct).map(_hen_label)
			tip = Lang.t("：每一件都穿在別隻身上了（%s）") % Lang.t("、").join(PackedStringArray(who))
		elif mark == "add":
			tip = "：試穿中，再點一次取消"
		elif mark == "remove":
			tip = "：試脫中，再點一次取消"
		elif equipped:
			tip = "：裝備中，點擊試脫"
		b.tooltip_text = Lang.t("%s（%s）%s") % [Lang.t(item.name), rarity, Lang.t(tip)]
	b.pressed.connect(_on_cell.bind(item))
	col.add_child(DashUI.item_pic(_image_path(item), 40))   # 畫好的配件圖：等比縮進 40 px 高
	col.add_child(DashUI.spacer())
	var name_l := DashUI.label(Lang.t(String(item.name)), 11, DashUI.INK, 500)
	name_l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # 英文名較長（Golden Combover、Leather Jacket）：換到第二行，不截斷
	name_l.max_lines_visible = 2
	name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_l.custom_minimum_size = Vector2(1, 26)   # 一律留兩行高：一行的名字置中，圖都對齊在同一高度
	col.add_child(name_l)
	if wearing:
		var strip := PanelContainer.new()
		strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bw := int(DashUI.RARITY_BORDER.get(rarity_id, 4))
		var ssb := DashUI.style(DashUI.GREEN, Color.TRANSPARENT, 0, 0)
		ssb.corner_radius_bottom_left = 12 - bw
		ssb.corner_radius_bottom_right = 12 - bw
		strip.add_theme_stylebox_override("panel", ssb)
		var wl := DashUI.label("穿著中", 10, Color.WHITE, 700)
		wl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		strip.add_child(wl)
		strip.anchor_left = 0.0
		strip.anchor_right = 1.0
		strip.anchor_top = 1.0
		strip.anchor_bottom = 1.0
		strip.offset_left = bw
		strip.offset_right = -bw
		strip.offset_bottom = -bw
		strip.grow_vertical = Control.GROW_DIRECTION_BEGIN
		b.add_child(strip)

	var free := n - others   # 這隻還穿得到幾件（別隻穿走的不算）
	var split := not crafting and others > 0   # 有別隻穿著：寫「還有幾件／一共幾件」
	if left != 1 or in_pot > 0 or split:
		var cnt := PanelContainer.new()
		cnt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cnt.add_theme_stylebox_override("panel", DashUI.padded(DashUI.style(DashUI.INK if (free if split else left) > 0 else DashUI.FAINT, Color.TRANSPARENT, 8, 0), 4, 0))
		cnt.add_child(DashUI.label("%d/%d" % [maxi(free, 0), n] if split else "×%d" % left, 11, Color.WHITE, 600))
		cnt.anchor_left = 1.0
		cnt.anchor_right = 1.0
		cnt.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		cnt.offset_right = -7
		cnt.offset_top = 7
		b.add_child(cnt)
	if _inv.is_new(id) and not crafting:
		b.add_child(_tag("NEW", DashUI.GOLD, DashUI.INK, Vector2(6, 6)))
	elif equipped:
		var chk := PanelContainer.new()
		chk.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chk.custom_minimum_size = Vector2(16, 16)
		chk.add_theme_stylebox_override("panel", DashUI.style(DashUI.GREEN, Color.TRANSPARENT, 8, 0))
		chk.add_child(DashUI.icon_rect(DashUI.icon(DashUI.ICON_CHECK, Color.WHITE)))
		chk.position = Vector2(7, 7)
		b.add_child(chk)
	if mark != "":
		var t := _tag("試穿" if mark == "add" else "試脫", DashUI.GOLD if mark == "add" else Color.WHITE, DashUI.INK, Vector2.ZERO)
		t.anchor_top = 1.0
		t.anchor_bottom = 1.0
		t.anchor_left = 0.5
		t.anchor_right = 0.5
		t.grow_horizontal = Control.GROW_DIRECTION_BOTH
		t.grow_vertical = Control.GROW_DIRECTION_BEGIN
		t.offset_bottom = -20
		b.add_child(t)
	return b


## 格子上的小標籤（NEW、試穿、試脫）。
func _tag(text: String, bg: Color, fg: Color, at: Vector2) -> PanelContainer:
	var t := PanelContainer.new()
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.add_theme_stylebox_override("panel", DashUI.padded(DashUI.style(bg, fg, 8, 1), 4, 0))
	t.add_child(DashUI.label(text, 10, fg, 900))
	t.position = at
	return t


func _set_filter(f: String) -> void:
	_filter = f
	refresh()


func _on_cell(item: Dictionary) -> void:
	if _locked:
		return
	if _craft.visible:
		if _can_put(item):
			_pot.append(String(item.id))
			refresh()
		return
	preview_toggled.emit(item)


# ---------------------------------------------------------------- 寵物頁（2026-12-07 David：寵物改成解鎖制）

## 寵物頁列的寵物：有縮圖、角色包齊了（跟擲骰同一套 has_art）；試玩版擲不到的（item.demo = false）沒解鎖就不列。
## 排序：解鎖的在前，再來稀有度高的在前、同稀有度照目錄順序。
func _pet_items() -> Array:
	var out: Array = []
	var cat := {}
	for i in _prizes.items.size():
		var item: Dictionary = _prizes.items[i]
		if not PrizeTable.is_pet(item) or _image_path(item) == "" or not PrizeTable.character_ready(PrizeTable.character_dir(item)):
			continue
		if not PrizeTable.in_demo(item) and not _pet_unlocked(item):
			continue
		out.append(item)
		cat[String(item.id)] = i
	var rank := func(item: Dictionary) -> Array:
		return [0 if _pet_unlocked(item) else 1, -_prizes.rarity_order.find(String(item.rarity)), int(cat[String(item.id)])]
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra: Array = rank.call(a)
		var rb: Array = rank.call(b)
		for k in ra.size():
			if ra[k] != rb[k]:
				return ra[k] < rb[k]
		return false)
	return out


## 解鎖了沒（還在路上的不算：獎品卡飛進 ≡ 之前寵物頁先別破梗）。
func _pet_unlocked(item: Dictionary) -> bool:
	if PrizeTable.is_custom(item):
		return true   # the player's own pack: there is nothing to unlock
	return _shown_count(String(item.id)) > 0


## 整頁重建：一行「已解鎖 N / M」，下面 PET_COLS 欄的卡——預設母雞永遠在第一張，再來每隻寵物（解鎖的彩色、沒解鎖的深色剪影）。
func _build_pets_page() -> void:
	var page: VBoxContainer = _pages[TAB_PETS]
	DashUI.clear(page)
	var pets := _pet_items()
	var n_open := pets.filter(_pet_unlocked).size()
	if _hens.size() >= 2:
		page.add_child(_hen_bar())   # 兩隻以上：先選換哪一隻（寵物解鎖了每隻都能用）

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var count_l := DashUI.label(Lang.t("已解鎖 %d / %d") % [n_open, pets.size()], 13, DashUI.INK, 700)
	count_l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	head.add_child(count_l)
	var rule := ColorRect.new()
	rule.color = DashUI.LINE
	rule.custom_minimum_size = Vector2(0, 2)
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(rule)
	box.add_child(head)

	var grid := GridContainer.new()
	grid.columns = PET_COLS
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(_pet_card({}))
	var customs: Array = _prizes.custom_pets   # players' own packs (CustomPets): right after the default hen, not in the "Unlocked N / M" count
	for item in customs:
		grid.add_child(_pet_card(item))
	for item in pets:
		grid.add_child(_pet_card(item))
	for k in (PET_COLS - (pets.size() + customs.size() + 1) % PET_COLS) % PET_COLS:   # 補滿最後一排（同收藏頁）
		var pad := Control.new()
		pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		grid.add_child(pad)
	box.add_child(grid)
	scroll.add_child(box)
	page.add_child(scroll)
	page.add_child(_bond_strip())        # personality + friendship hearts of the pet this hen wears (PetBond)
	page.add_child(_custom_pets_row())   # under the list, always in view
	if _import_note != "" and Time.get_ticks_msec() < _import_note_until:
		var note := DashUI.label(_import_note, 12, DashUI.GREEN if _import_note_ok else Color("#C0392B"), 700)
		note.name = "ImportNote"
		note.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.clip_text = true
		note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		page.add_child(note)

	if _locked:   # 變身中、合成中：先不能換
		var lock := DashUI.label(_lock_text, 13, DashUI.INK, 700)
		lock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		page.add_child(lock)


## Personality + Friendship strip (2026-12-13, PetBond; replaces the Chonk DNA stat bars) of the pet the selected hen
## wears. Row 1: the personality badge (a custom pet pack gets < > buttons to pick any of the 11) and the gold SHINY
## tag for a shiny pet. Row 2: 10 hearts filled in the pet's friendship colour + "7/10" ("10/10" at 10: hearts only, no star); hover = how
## friendship grows.
func _bond_strip() -> PanelContainer:
	var pet_id := String(_inv.outfit_of(_acct).get("character", "")) if _inv != null else ""
	var hearts := PetBond.hearts(pet_id)
	var panel := PanelContainer.new()
	panel.name = "BondStrip"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", DashUI.padded(DashUI.style(Color.WHITE, DashUI.LINE, 10), 10, 6))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 5)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var custom := PetBond.is_custom(pet_id)
	if custom:
		head.add_child(_personality_step(pet_id, -1))
	var badge := PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_theme_stylebox_override("panel", DashUI.padded(DashUI.style(DashUI.INK, Color.TRANSPARENT, 9, 0), 9, 1))
	var title := DashUI.label(PetBond.personality_name(pet_id), 12, Color.WHITE, 700)
	title.name = "BondPersonality"
	title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	badge.add_child(title)
	head.add_child(badge)
	if custom:
		head.add_child(_personality_step(pet_id, 1))
	head.add_child(DashUI.spacer())
	if PetDna.is_shiny(dna_seed, pet_id):
		var pill := PanelContainer.new()
		pill.name = "BondShiny"
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pill.add_theme_stylebox_override("panel", DashUI.padded(DashUI.style(PetDna.SHINY_COLOR, Color.TRANSPARENT, 8, 0), 7, 0))
		var sl := DashUI.label("✦ " + PetDna.shiny_name(), 10, Color.WHITE, 900)
		sl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		pill.add_child(sl)
		head.add_child(pill)
	col.add_child(head)
	var row := HBoxContainer.new()
	row.name = "BondMeter"
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_STOP   # hover: how friendship grows
	row.tooltip_text = Lang.t("好感度 %d / 10。每天打招呼、摸摸、跳舞、換裝、一起吃 token 都會加一點，不會掉。") % hearts
	var meter := HeartMeter.new()
	meter.name = "Hearts"
	meter.hearts = hearts
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(meter)
	var score := DashUI.label(PetBond.score(hearts), 12, DashUI.INK, 900)
	score.name = "BondScore"
	score.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	score.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(score)
	col.add_child(row)
	return panel


## "<" / ">" next to the personality badge of a custom pet: the previous / next of the 11 personalities.
func _personality_step(pet_id: String, dir: int) -> Button:
	var b := DashUI.button("<" if dir < 0 else ">", 12, 900, DashUI.padded(DashUI.style(Color.WHITE, DashUI.LINE, 8), 7, 0))
	b.name = "PersonalityPrev" if dir < 0 else "PersonalityNext"
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.tooltip_text = Lang.t("選這隻寵物的個性")
	b.pressed.connect(func() -> void:
		var all := PetBond.PERSONALITIES
		var i := all.find(PetBond.personality(pet_id))
		PetBond.set_personality(pet_id, all[posmod(i + dir, all.size())])
		_build_pets_page())
	return b


## 10 small hearts in a row: the first `hearts` filled in the friendship colour of that many hearts, the rest pale.
class HeartMeter extends Control:
	const PX := 15.0
	const STEP := 18.0
	var hearts := 0

	func _init() -> void:
		custom_minimum_size = Vector2(STEP * PetBond.MAX_HEARTS, PX + 3.0)

	func _draw() -> void:
		for i in PetBond.MAX_HEARTS:
			PetBond.draw_heart(self, Vector2(STEP * (i + 0.5), size.y / 2.0), PX, PetBond.color(hearts) if i < hearts else DashUI.DASH)


## Pets tab "Import Pet": pick one .png or .zip in the system file dialog; import_pet_file does the rest.
func _open_import_dialog() -> void:
	if _import_dialog == null:
		_import_dialog = FileDialog.new()
		_import_dialog.name = "ImportPetDialog"
		_import_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_import_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_import_dialog.filters = PackedStringArray(["*.png, *.zip"])
		_import_dialog.use_native_dialog = true
		_import_dialog.title = Lang.t("匯入寵物")
		_import_dialog.file_selected.connect(import_pet_file)
		add_child(_import_dialog)
	_import_dialog.popup_centered(Vector2i(640, 440))


## Import one .png / .zip as a custom pet (CustomPets.import_file), then ask Main to rescan (it refreshes this page) and
## show one line under the buttons for IMPORT_NOTE_SEC: "Imported: <name>" or why it failed. Returns the import result.
func import_pet_file(path: String) -> Dictionary:
	if _prizes == null or _locked:
		return {"ok": false, "error": "write"}
	var res := CustomPets.import_file(path, _prizes.custom_root())
	_import_note_ok = bool(res.ok)
	_import_note = Lang.t("已匯入：%s") % String(res.name) if res.ok else Lang.t(String(CustomPets.IMPORT_ERRORS.get(String(res.error), "匯入失敗：圖片讀不了")))
	_import_note_until = Time.get_ticks_msec() + int(IMPORT_NOTE_SEC * 1000.0)
	if res.ok:
		custom_pets_reload_requested.emit()   # Main rescans and calls refresh()
	if _tab == TAB_PETS:
		_build_pets_page()
	var until := _import_note_until
	get_tree().create_timer(IMPORT_NOTE_SEC + 0.1).timeout.connect(func() -> void:
		if _import_note_until == until and visible and _tab == TAB_PETS:
			_build_pets_page())
	return res


## The line under the Pets tab buttons right now ("" = none; tests).
func import_note() -> String:
	return _import_note if Time.get_ticks_msec() < _import_note_until else ""


## Under the pet cards: "Open Custom Pets Folder" (makes <data_dir>/custom_pets/ if needed and opens it in the file manager),
## "Import Pet" (one .png / .zip becomes a pack, CustomPets.import_file) and "Reload" (rescan after dropping a pack in;
## Main redraws the hens). Guide: docs/CUSTOM_PETS.md.
func _custom_pets_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "CustomPetsRow"
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var open := DashUI.button("打開自訂寵物資料夾", 12, 700, DashUI.padded(DashUI.style(Color.WHITE, DashUI.INK, 10), 10, 4))
	open.name = "OpenCustomPets"
	open.tooltip_text = Lang.t("把你自己畫的寵物資料夾放進去，再按「重新載入」")
	open.pressed.connect(func() -> void: CustomPets.open_folder(_prizes.custom_root()))
	row.add_child(open)
	var imp := DashUI.button("匯入寵物", 12, 700, DashUI.padded(DashUI.style(DashUI.GOLD, DashUI.INK, 10), 10, 4))
	imp.name = "ImportPet"
	imp.tooltip_text = Lang.t("選一張 PNG 或 ZIP，自動變成寵物")
	imp.disabled = _locked
	imp.pressed.connect(_open_import_dialog)
	row.add_child(imp)
	var reload := DashUI.button("重新載入", 12, 700, DashUI.padded(DashUI.style(Color.WHITE, DashUI.LINE, 10), 10, 4))
	reload.name = "ReloadCustomPets"
	reload.disabled = _locked
	reload.pressed.connect(func() -> void: custom_pets_reload_requested.emit())
	row.add_child(reload)
	return row


## 一張寵物卡。item 空 = 預設母雞（永遠解鎖，縮圖用雞骨架 Lv1 拼，DashUI.rig_portrait）。
## 解鎖：白底稀有度框（傳說、神話照收藏格發光）、彩色縮圖、稀有度小標、署名（item.credit）；點了馬上換上。
## 沒解鎖：淡底、淡掉的稀有度框、深色剪影、稀有度小標＋鎖頭「未解鎖」；點了沒反應，滑過去寫從金蛋解鎖。
## 正在用的：左上綠勾、底下一條綠色「使用中」；沒點過的：左上 NEW。
func _pet_card(item: Dictionary) -> Button:
	var hen := item.is_empty()
	var custom := PrizeTable.is_custom(item)   # the player's own pack: plain frame like the default hen, a "Custom" tag instead of a rarity
	var id := "" if hen else String(item.id)
	var open := hen or _pet_unlocked(item)
	var active := String(_inv.outfit_of(_acct).get("character", "")) == id
	if not hen and not open:
		active = false
	var rarity_id := "" if hen else String(item.rarity)
	var rc := DashUI.DASH if hen or custom else _prizes.rarity_color(rarity_id)
	var bw := 4 if hen else int(DashUI.RARITY_BORDER.get(rarity_id, 4))
	var sb: StyleBoxFlat
	if hen or custom:
		sb = DashUI.style(Color.WHITE, rc, 14, bw)
	elif open:
		sb = DashUI.rarity_style(rc, rarity_id, 14)
	else:
		sb = DashUI.style(DashUI.UNOWNED, Color(rc, 0.45), 14, bw)
	var b := DashUI.button("", 11, 400, sb)
	b.custom_minimum_size = Vector2(0, PET_H)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.disabled = _locked or not open   # 沒解鎖的不能點（停用的樣式同 sb、沒有喀一聲；滑過去照樣出說明）

	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 8
	col.offset_right = -8
	col.offset_top = 10
	col.offset_bottom = -20 if active else -8
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(col)
	if open and not hen and not custom:
		var shine := DashUI.rarity_fx(rarity_id, rc, 14, true, float(id.hash() % 1000) / 1000.0 * 3.0)
		if shine:
			b.add_child(shine)

	var pic: TextureRect
	if hen:
		pic = DashUI.tex_pic(DashUI.rig_portrait(_hen_dir, 1), PET_PIC)
	elif custom:
		pic = DashUI.tex_pic(CustomPets.thumb(PrizeTable.character_dir(item)), PET_PIC)
	elif open:
		pic = DashUI.item_pic(_image_path(item), PET_PIC)
	else:
		pic = DashUI.silhouette_pic(_image_path(item), PET_PIC, PET_LOCKED)
	col.add_child(pic)
	var name_l := DashUI.label(Lang.hen_name() if hen else Lang.t(String(item.name)), 13, DashUI.INK if open else DashUI.MUTED, 700)
	name_l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.clip_text = true
	name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	DashUI.shrink_to_fit(name_l, 13, 10)   # 英文名較長（Inkbox Octopus）：先縮字
	col.add_child(name_l)
	if not hen:
		var tags := HBoxContainer.new()
		tags.alignment = BoxContainer.ALIGNMENT_CENTER
		tags.add_theme_constant_override("separation", 4)
		tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pill := PanelContainer.new()
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_theme_stylebox_override("panel", DashUI.padded(DashUI.style(DashUI.INK if custom else rc, Color.TRANSPARENT, 8, 0), 6, 0))
		var rl := DashUI.label(Lang.t("自訂") if custom else _prizes.rarity_name(rarity_id), 10, Color.WHITE, 900)
		rl.name = "RarityTag"
		rl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		pill.add_child(rl)
		tags.add_child(pill)
		col.add_child(tags)
		var foot := HBoxContainer.new()
		foot.alignment = BoxContainer.ALIGNMENT_CENTER
		foot.add_theme_constant_override("separation", 3)
		foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		foot.custom_minimum_size = Vector2(0, 15)
		if not open:
			foot.add_child(DashUI.icon_rect(DashUI.icon(DashUI.ICON_LOCK, DashUI.MUTED)))
			foot.add_child(DashUI.label("未解鎖", 10, DashUI.MUTED, 700))
		elif String(item.get("credit", "")) != "":
			var cl := DashUI.label(Lang.t("%s 畫的") % String(item.credit), 10, DashUI.MUTED, 500)
			cl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			foot.add_child(cl)
		col.add_child(foot)
	col.add_child(DashUI.spacer())   # 多的高度放最下面：每張卡的縮圖、名字都對齊同一高度

	if active:
		var strip := PanelContainer.new()
		strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ssb := DashUI.style(DashUI.GREEN, Color.TRANSPARENT, 0, 0)
		ssb.corner_radius_bottom_left = 14 - bw
		ssb.corner_radius_bottom_right = 14 - bw
		strip.add_theme_stylebox_override("panel", ssb)
		var wl := DashUI.label("使用中", 10, Color.WHITE, 700)
		wl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		strip.add_child(wl)
		strip.anchor_left = 0.0
		strip.anchor_right = 1.0
		strip.anchor_top = 1.0
		strip.anchor_bottom = 1.0
		strip.offset_left = bw
		strip.offset_right = -bw
		strip.offset_bottom = -bw
		strip.grow_vertical = Control.GROW_DIRECTION_BEGIN
		b.add_child(strip)
	if not hen and open and _inv.is_new(id):
		b.add_child(_tag("NEW", DashUI.GOLD, DashUI.INK, Vector2(8, 8)))
	elif active:
		var chk := PanelContainer.new()
		chk.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chk.custom_minimum_size = Vector2(16, 16)
		chk.add_theme_stylebox_override("panel", DashUI.style(DashUI.GREEN, Color.TRANSPARENT, 8, 0))
		chk.add_child(DashUI.icon_rect(DashUI.icon(DashUI.ICON_CHECK, Color.WHITE)))
		chk.position = Vector2(8, 8)
		b.add_child(chk)

	var title := Lang.hen_name() if hen else Lang.t("%s（%s）%s") % [Lang.t(String(item.name)), Lang.t("自訂") if custom else _prizes.rarity_name(rarity_id), ""]
	var tip := "：使用中" if active else ("：點擊換上" if open else "：從金蛋解鎖")
	b.tooltip_text = title + Lang.t(tip)
	if open:
		b.tooltip_text += "\n" + PetBond.tooltip(id) + ("\n✦ " + PetDna.shiny_name() if PetDna.is_shiny(dna_seed, id) else "")   # personality, hearts, SHINY
		b.pressed.connect(_on_pet.bind(item))
	return b


## 寵物頁點了一張（解鎖的才會到這）：寵物 → 換上（Main：equipped.character = id、皮膚卸下）；預設母雞 → 卸下寵物。
## 點正在用的那張：沒事（還標著 NEW 的話照樣發 equip_requested，Main 拿掉 NEW；同一隻再換一次什麼都不變）。
func _on_pet(item: Dictionary) -> void:
	if _locked or _inv == null:
		return
	var current := String(_inv.outfit_of(_acct).get("character", ""))
	if item.is_empty():
		if current != "":
			unequip_requested.emit("character")
		return
	if current == String(item.id) and not _inv.is_new(current):
		return
	equip_requested.emit("character", item)


# ---------------------------------------------------------------- 合成視窗

func _toggle_craft() -> void:
	_set_craft_open(not _craft.visible)


## 開：擺在 Dashboard 右邊 CRAFT_GAP（螢幕放不下改左邊）、頂端對齊。關：合成格全部取回。
## do_refresh = false：呼叫端自己會重畫（換分頁）或馬上要藏起來（關 Dashboard）。
func _set_craft_open(open: bool, do_refresh := true) -> void:
	if open == _craft.visible:
		return
	if open:
		_cancel_preview()
	_pot.clear()
	_last_pos = position
	set_process(open)   # 合成視窗開著才需要逐幀跟著 Dashboard 移動
	if open:
		var usable := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
		var gap := roundi(CRAFT_GAP * _ui)
		var right := position.x + size.x + gap
		var left := position.x - gap - _craft.size.x
		var fits_right := right + _craft.size.x <= usable.end.x
		var fits_left := left >= usable.position.x
		var x := right if fits_right or not fits_left else left
		if fits_right and fits_left and _craft_cover(right) > _craft_cover(left):
			x = left   # 兩邊都放得下：挑不蓋到雞的那邊（2026-12-05 David：面板不能蓋到雞）
		_craft.position = Vector2i(x, position.y)
		_craft.show()
	else:
		_craft.hide()
	if do_refresh:
		refresh()


func _on_take(index: int) -> void:
	if index < _pot.size():
		_pot.remove_at(index)
		refresh()


func _on_clear() -> void:
	_pot.clear()
	refresh()


## 合成格滿了按「合成」：交給 Main → Inventory 扣 cost 件、擲高一級，Main 演合成（Juice.CRAFT）。
## 清掉合成格之前先記下每件的圖在螢幕上的位置：材料從那裡飛進母雞嘴裡。
func _on_craft() -> void:
	if _pot.size() < _prizes.craft_cost or _locked or _craft_block != "":
		return
	var ids := _pot.duplicate()
	var starts := _craft.slot_icons() if _craft.visible else []
	_pot.clear()
	craft_requested.emit(ids, starts)   # Main 改完會呼叫 refresh()


## 測試用（tail 模式的 craft 事件，tools/craft_test.ps1 -Auto）：像玩家一樣切到收藏頁、開合成視窗、把 ids 照順序放進合成格
## （放不進去的跳過），停 hold 秒讓人看清楚，再按「合成」。
func demo_craft(ids: Array, hold := 1.0) -> void:
	if _locked or _inv == null:
		return
	_set_tab(TAB_INV)
	_set_craft_open(true)
	_pot.clear()
	for id in ids:
		if _inv.can_add_to_craft(_prizes, _pot, String(id)):
			_pot.append(String(id))
	refresh()
	_demo_wait = true
	get_tree().create_timer(hold).timeout.connect(func() -> void:
		_demo_wait = false
		_on_craft()
		demo_pressed.emit())


# ---------------------------------------------------------------- 設定頁（2026-11-21 David 選 C：一張清單卡）

## 一張白卡，一排一件事（左邊淡底小圖示、中間名稱、右邊控制項），排跟排之間一條細線；
## 靜音、回到右下角、關閉母雞在標題列（_build）。最下面是音效署名（母雞叫聲 CC-BY 3.0，一定要寫作者＋授權；點了開來源頁）跟版本。
func _build_settings_page() -> VBoxContainer:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", DashUI.GAP)
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", DashUI.padded(DashUI.style(Color.WHITE, DashUI.LINE, 16), 16, 4))
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 0)
	card.add_child(list)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()   # 排數多過面板高度就捲（Daniel 11-22：不要再一直加高）
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(card)
	page.add_child(scroll)
	_add_row(list, _size_row())
	_add_row(list, _volume_row())
	_add_row(list, _alert_row())
	_add_row(list, _hungry_row())
	_add_row(list, _quips_row())
	_add_row(list, _meeting_row())
	_add_row(list, _language_row())
	_settings_list = list
	_hen_after = list.get_child(list.get_child_count() - 1)
	_claude_rows = [_add_row(list, _switch_row(SessionUsage.WEEKLY_ALL, "Weekly 使用率條")),
		_add_row(list, _switch_row(SessionUsage.WEEKLY_FABLE, "Fable weekly 使用率條"))]
	# Codex、Antigravity 的雞的 Weekly 細條（2026-12-06 Boss 交接單 4.2）：那家有雞才出（set_active_services），一開始藏著
	_service_rows = {"codex": [_add_row(list, _switch_row(AppConfig.WEEKLY_CODEX, "Codex Weekly 使用率條"))],
		"antigravity": [_add_row(list, _switch_row(AppConfig.WEEKLY_ANTIGRAVITY, "Antigravity Weekly 使用率條"))]}
	for s in _service_rows:
		_show_rows(_service_rows[s], false)
	_claude_rows += [_add_row(list, _ticket_row())]   # open-source edition (v0.3.1): no "Auto-continue Claude" row
	if Autostart.supported():
		_add_row(list, _boot_row())

	var foot := VBoxContainer.new()
	foot.add_theme_constant_override("separation", 0)
	var credit := LinkButton.new()
	credit.text = "來源：Kenney、OpenGameArt · 母雞叫聲 IMadeIt（CC-BY 3.0）"
	credit.uri = "https://opengameart.org/content/chicken-sound-effect"
	credit.underline = LinkButton.UNDERLINE_MODE_ON_HOVER
	credit.focus_mode = Control.FOCUS_NONE
	credit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	credit.add_theme_font_override("font", DashUI.font(400))
	credit.add_theme_font_size_override("font_size", 11)
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		credit.add_theme_color_override(c, DashUI.MUTED)
	foot.add_child(credit)
	var ver := DashUI.label("%s %s" % [ProjectSettings.get_setting("application/config/name", ""),
		ProjectSettings.get_setting("application/config/version", "")], 11, DashUI.MUTED)
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	foot.add_child(ver)
	page.add_child(foot)
	set_sound(true, 0.7)   # 預設（Main 開面板前會用存檔的值蓋掉）
	_refresh_zoom()
	return page


## 標題列的方形快捷鈕（36×36，只有圖示；滑過去馬上出小氣泡，tip 回傳氣泡的字）。
func _quick_button(svg: String, color: Color, tip: Callable) -> Button:
	var b := DashUI.button("", 13, 700, DashUI.style(Color.WHITE, color, 10))
	b.custom_minimum_size = Vector2(36, 36)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.icon = DashUI.icon(svg, color)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hover_tip(b, tip)
	return b


## 小「i」圓鈕（ⓘ）：滑過去或按下去，上面冒 tip 的小氣泡。
func _info_btn(tip: String) -> Button:
	var b := DashUI.button("i", 11, 900, DashUI.style(Color.WHITE, DashUI.MUTED, 9))
	b.custom_minimum_size = Vector2(18, 18)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # 「i」本身不翻（氣泡的字照樣翻）
	DashUI.restyle(b, DashUI.style(Color.WHITE, DashUI.MUTED, 9), DashUI.MUTED)
	_hover_tip(b, func() -> String: return tip)
	b.pressed.connect(func() -> void: _show_bubble(b, tip))
	return b


## 滑過去馬上出、移開就收的小氣泡（2026-11-21 David：Godot 內建 tooltip 要等、是灰框，ⓘ 那個還沒翻譯，又跟按下去攤開的字重複）。
func _hover_tip(c: Control, tip: Callable) -> void:
	c.mouse_entered.connect(func() -> void: _show_bubble(c, String(tip.call())))
	c.mouse_exited.connect(_hide_bubble)


## 墨色小氣泡擺在 anchor 正上方（2026-11-21 David：放下面會被游標擋住；上面放不下才改下面）、水平置中，超出視窗就往內推。
## 字是 Label，照目前語言自己翻。座標都是畫面座標（最大化時等比放大，用 get_visible_rect，不用視窗像素）。
## 字太長（比 BUBBLE_MAX_W 或面板寬）就換行（2026-11-23 David：免費重置券的 ⓘ 一行到底、後半截跑出面板看不到）。
func _show_bubble(anchor: Control, text: String) -> void:
	if _bubble == null:
		_bubble = PanelContainer.new()
		_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bubble.z_index = 10
		_bubble.add_theme_stylebox_override("panel", DashUI.padded(DashUI.style(DashUI.INK, DashUI.INK, 8, 0), 10, 6))
		_bubble_l = DashUI.label("", 12, Color.WHITE, 700)
		_bubble_l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # 放進去的已經翻好、斷好行
		_bubble.add_child(_bubble_l)
		add_child(_bubble)
	# 自己翻、自己斷行再放進去（Label 的 autowrap 在這裡最小高度照 0 寬算：一字一行、1500 px 高，字被擠到看不到的地方）
	var f := _bubble_l.get_theme_font("font")
	var fs := _bubble_l.get_theme_font_size("font_size")
	var max_w := minf(BUBBLE_MAX_W, get_visible_rect().size.x - 16.0 - 20.0)   # 左右各留 8、氣泡內距 10
	_bubble_l.text = _wrap_text(Lang.t(text), f, fs, max_w)
	_bubble.visible = true
	_bubble.reset_size()
	var r := anchor.get_global_rect()
	var w := _bubble.size.x
	var y := r.position.y - _bubble.size.y - 6.0
	if y < 4.0:
		y = r.end.y + 6.0
	_bubble.position = Vector2(clampf(r.get_center().x - w / 2.0, 8.0, get_visible_rect().size.x - 8.0 - w), y)


## 一句字照 width 斷成好幾行（TextParagraph：英文在空白斷、中文可以在字跟字之間斷）；一行放得下就原樣。
static func _wrap_text(s: String, font: Font, font_size: int, width: float) -> String:
	if font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width:
		return s
	var p := TextParagraph.new()
	p.width = width
	p.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	p.add_string(s, font, font_size)
	var lines := PackedStringArray()
	for i in p.get_line_count():
		var r := p.get_line_range(i)
		lines.append(s.substr(r.x, r.y - r.x).strip_edges())
	return "\n".join(lines)


func _hide_bubble() -> void:
	if _bubble != null and Time.get_ticks_msec() >= _toast_until:
		_bubble.visible = false


## 分享胖胖卡的進度、結果（Main 給，已翻好）：分享面板開著就寫在面板最下面那行（存好了「複製圖片」才又能按）；
## 沒開著就在相機上冒小氣泡，留 sec 秒（滑鼠移開也不收；再來一句就換掉、重新計時）。
func share_status(text: String, sec := TOAST_SEC, done := true) -> void:
	if not visible:
		return
	if _share_panel != null:
		_share_note.text = text
		_share_note.visible = text != ""
		if done:
			_share_busy = false
			_share_select(share_style, false)
		return
	_toast = text
	_toast_until = Time.get_ticks_msec() + int(sec * 1000.0)
	_show_bubble(_share_btn, text)
	var until := _toast_until
	get_tree().create_timer(sec).timeout.connect(func() -> void:
		if _toast_until == until:
			_toast_until = 0
			_bubble.visible = false)


## 清單卡加一排：前面先畫一條細線（第一排不用），每排上下各留 6 px。回傳包著那排的 MarginContainer（藏那排用）。
func _add_row(list: VBoxContainer, row: Control) -> MarginContainer:
	if list.get_child_count() > 0:
		var line := ColorRect.new()
		line.color = DashUI.LINE
		line.custom_minimum_size = Vector2(0, 1)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		list.add_child(line)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_top", 6)
	m.add_theme_constant_override("margin_bottom", 6)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(row)
	list.add_child(m)
	return m


## 一排的骨架：左邊 30×30 淡底小方塊放圖示（記在 _chip_icon），回傳 HBox 讓呼叫端接著放名稱、控制項。
func _row(svg: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.custom_minimum_size = Vector2(0, 34)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var chip := PanelContainer.new()
	chip.custom_minimum_size = Vector2(30, 30)
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_theme_stylebox_override("panel", DashUI.style(DashUI.TRACK, DashUI.TRACK, 9, 0))
	_chip_icon = DashUI.icon_rect(DashUI.icon(svg))
	chip.add_child(_chip_icon)
	row.add_child(chip)
	return row


func _row_title(text: String, expand := true) -> Label:
	var l := DashUI.label(text, 15, DashUI.INK, 900)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if expand:
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## 大小：− 125% +，按一下就套用（一次 AppConfig.ZOOM_STEP；原本的滑桿＋「套用」「回到 100%」拿掉）。
func _size_row() -> HBoxContainer:
	var row := _row(DashUI.ICON_RESIZE)
	row.add_child(_row_title("大小"))
	var box := PanelContainer.new()
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_theme_stylebox_override("panel", DashUI.style(Color.WHITE, DashUI.INK, 10))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 0)
	_minus = _step_button("−", true)
	_minus.pressed.connect(_step_zoom.bind(-1))
	hb.add_child(_minus)
	var mid := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = DashUI.TRACK
	sb.border_color = DashUI.INK
	sb.border_width_left = 2
	sb.border_width_right = 2
	mid.add_theme_stylebox_override("panel", sb)
	mid.custom_minimum_size = Vector2(60, 30)
	_size_l = DashUI.label("100%", 14, DashUI.INK, 900)
	_size_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_size_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_size_l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	mid.add_child(_size_l)
	hb.add_child(mid)
	_plus = _step_button("+", false)
	_plus.pressed.connect(_step_zoom.bind(1))
	hb.add_child(_plus)
	box.add_child(hb)
	row.add_child(box)
	return row


func _step_button(text: String, left: bool) -> Button:
	var b := DashUI.button(text, 17, 900, _step_style(left))
	b.custom_minimum_size = Vector2(32, 30)
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.set_meta("left", left)
	return b


static func _step_style(left: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color.WHITE
	sb.anti_aliasing = true
	if left:
		sb.corner_radius_top_left = 8
		sb.corner_radius_bottom_left = 8
	else:
		sb.corner_radius_top_right = 8
		sb.corner_radius_bottom_right = 8
	return sb


## − ／ + 能不能按（到 ZOOM_MIN／ZOOM_MAX 那顆變淡）；狀態沒變就不重做樣式。
func _set_step(b: Button, enabled: bool) -> void:
	if b.disabled != enabled:
		return
	b.disabled = not enabled
	DashUI.restyle(b, _step_style(bool(b.get_meta("left"))), DashUI.INK if enabled else DashUI.FAINT)


func _step_zoom(dir: int) -> void:
	var z := AppConfig.step_zoom(_applied, dir, maxf(zoom_max, AppConfig.ZOOM_MIN))
	if is_equal_approx(z, _applied):
		return
	_applied = z
	_refresh_zoom()
	apply_requested.emit(z)


## Main 改大小後（或換了螢幕）告訴面板：現在的倍率、+ 最大到哪。
func set_zoom(applied: float, cap: float) -> void:
	_applied = applied
	zoom_max = cap
	if _size_l != null:
		_refresh_zoom()


func _refresh_zoom() -> void:
	_size_l.text = "%d%%" % roundi(_applied * 100.0)
	_set_step(_minus, _applied > AppConfig.ZOOM_MIN + 0.001)
	_set_step(_plus, _applied < zoom_max - 0.001)


## 音量：滑桿＋百分比。靜音在標題列（喇叭）；靜音時這排的喇叭打叉、滑桿變淡（還是能先調好）。
func _volume_row() -> HBoxContainer:
	var row := _row(DashUI.ICON_SOUND_ON)
	_vol_icon = _chip_icon
	row.add_child(_row_title("音量", false))
	_vol_slider = HSlider.new()
	_vol_slider.min_value = 0.0
	_vol_slider.max_value = 1.0
	_vol_slider.step = 0.05
	_vol_slider.value = 0.7
	_vol_slider.custom_minimum_size = Vector2(0, 24)
	_vol_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vol_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_vol_slider.focus_mode = Control.FOCUS_NONE
	var groove := DashUI.padded(DashUI.style(DashUI.TRACK, Color.TRANSPARENT, 4, 0), 0, 4)
	var fill := DashUI.padded(DashUI.style(DashUI.GOLD, Color.TRANSPARENT, 4, 0), 0, 4)
	for g in ["grabber", "grabber_highlight", "grabber_disabled"]:
		_vol_slider.add_theme_icon_override(g, DashUI.icon(DashUI.ICON_KNOB))
	_vol_slider.add_theme_stylebox_override("slider", groove)
	_vol_slider.add_theme_stylebox_override("grabber_area", fill)
	_vol_slider.add_theme_stylebox_override("grabber_area_highlight", fill)
	_vol_slider.value_changed.connect(_on_volume_changed)
	_vol_slider.drag_started.connect(func() -> void: _vol_dragging = true)
	_vol_slider.drag_ended.connect(func(_changed: bool) -> void:
		_vol_dragging = false
		sound_changed.emit(_sound_on, _vol_slider.value))
	row.add_child(_vol_slider)
	_vol_l = DashUI.label("70%", 13, DashUI.MUTED, 700)
	_vol_l.custom_minimum_size = Vector2(40, 0)
	_vol_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_vol_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_vol_l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	row.add_child(_vol_l)
	return row


## 「Claude 做完、問你時叫一聲」（2026-11-27 Clawd on Desk 研究：放著 Claude 跑、跑去滑網頁就忘了回來）：
## 一行名稱＋開關，管「?」那聲（ask）跟做完那聲（done）。總靜音（標題列喇叭）關著就都不響。
func _alert_row() -> HBoxContainer:
	var row := _row(DashUI.ICON_BELL)
	_alert_title = _row_title("Claude 做完、問你時叫一聲")
	row.add_child(_alert_title)
	_alert_btn = _switch()
	_alert_btn.toggled.connect(func(on: bool) -> void:
		_show_switch(_alert_btn, on)
		alert_toggled.emit(on))
	row.add_child(_alert_btn)
	return row


## 「會議模式」（2026-11-27 Clawd on Desk 研究：分享螢幕時把雞藏起來，時間到自己回來）：名稱＋三顆連在一起的按鈕（同語言那排的樣子）。
## 按了就藏（Main 關面板）；藏著的時候工作列右下角有個小圖示，點一下馬上叫回來。
func _meeting_row() -> HBoxContainer:
	var row := _row(DashUI.ICON_HIDE)
	row.add_child(_row_title("會議模式：藏起來"))
	var box := PanelContainer.new()
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_theme_stylebox_override("panel", DashUI.style(Color.WHITE, DashUI.INK, 10))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 0)
	var opts := [[30, "30 分"], [60, "1 小時"], [120, "2 小時"]]
	for i in opts.size():
		var b := DashUI.button(String(opts[i][1]), 12, 900, _lang_style(false, i, opts.size()))
		b.custom_minimum_size = Vector2(0, 28)
		b.pressed.connect(func() -> void: meeting_requested.emit(int(opts[i][0])))
		hb.add_child(b)
	box.add_child(hb)
	row.add_child(box)
	return row


## 「額度快重置時喊餓」（2026-12-08 David；HungerNudge）：名稱＋ⓘ＋開關，預設開。
func _hungry_row() -> HBoxContainer:
	var row := _row(DashUI.ICON_COIN)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(_row_title("額度快重置時喊餓", false))
	head.add_child(_info_btn(HUNGRY_TIP))
	row.add_child(head)
	_hungry_btn = _switch()
	_hungry_btn.toggled.connect(func(on: bool) -> void:
		_show_switch(_hungry_btn, on)
		hungry_toggled.emit(on))
	row.add_child(_hungry_btn)
	return row


func set_hungry(on: bool) -> void:
	if _hungry_btn != null:
		_show_switch(_hungry_btn, on)


## "Pet quips" (2026-12-12; PetQuips): name + ⓘ + switch, on by default.
func _quips_row() -> HBoxContainer:
	var row := _row(DashUI.ICON_COIN)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(_row_title("寵物碎碎念", false))
	head.add_child(_info_btn(QUIPS_TIP))
	row.add_child(head)
	_quips_btn = _switch()
	_quips_btn.name = "QuipsSwitch"
	_quips_btn.toggled.connect(func(on: bool) -> void:
		_show_switch(_quips_btn, on)
		quips_toggled.emit(on))
	row.add_child(_quips_btn)
	return row


func set_quips(on: bool) -> void:
	if _quips_btn != null:
		_show_switch(_quips_btn, on)


## Main 開面板前告訴它提醒聲開著沒（不發訊號）。
func set_alert(on: bool) -> void:
	if _alert_btn != null:
		_show_switch(_alert_btn, on)


## Main 開面板前告訴它目前的音效設定（不發訊號）；標題列的喇叭、音量那排一起換。
func set_sound(on: bool, volume: float) -> void:
	_sound_on = on
	var tex := DashUI.icon(DashUI.ICON_SOUND_ON if on else DashUI.ICON_SOUND_OFF)
	DashUI.restyle(_mute_btn, DashUI.style(Color.WHITE if on else DashUI.TRACK, DashUI.INK, 10))
	_mute_btn.icon = tex
	_vol_icon.texture = tex
	_vol_slider.set_value_no_signal(volume)
	_vol_l.text = "%d%%" % roundi(volume * 100.0)
	_vol_slider.modulate.a = 1.0 if on else 0.45


func _on_volume_changed(v: float) -> void:
	_vol_l.text = "%d%%" % roundi(v * 100.0)
	if not _vol_dragging:
		sound_changed.emit(_sound_on, v)


const LANG_NAMES := {"auto": "自動", "en": "English", "zh": "中文", "ja": "日本語", "ko": "한국어"}   # 語言那排的按鈕字（Lang.CHOICES 每個都要有）


## 語言：標題兩種語言都寫（目前語言＋英文／中文，切錯了也找得到），「自動｜English｜中文｜日本語｜한국어」連成一塊，選中的金底。
## 「English」「中文」「日本語」「한국어」各用自己的語言寫，不翻；「自動」照目前語言。
## 2026-11-27 加日文、韓文後五顆跟標題擠不進同一行：標題一行，下面整排按鈕撐滿（設定清單本來就能捲）。
func _language_row() -> HBoxContainer:
	var row := _row(DashUI.ICON_GLOBE)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_row_title("語言 Language"))
	var box := PanelContainer.new()
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_theme_stylebox_override("panel", DashUI.style(Color.WHITE, DashUI.INK, 10))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 0)
	var n: int = Lang.CHOICES.size()
	for i in n:
		var choice: String = Lang.CHOICES[i]
		var text: String = LANG_NAMES[choice]
		var b := DashUI.button(text, 12, 900, _lang_style(false, i, n))
		if choice != "auto":
			b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 28)
		b.set_meta("i", i)
		b.pressed.connect(_on_language_pressed.bind(choice))
		hb.add_child(b)
		_lang_btns[choice] = b
	box.add_child(hb)
	col.add_child(box)
	row.add_child(col)
	return row


## 幾顆連在一起：第 2 顆起左邊一條墨線隔開，頭尾那顆的外側圓角。
static func _lang_style(on: bool, i: int, n: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = DashUI.GOLD if on else Color.WHITE
	sb.border_color = DashUI.INK
	sb.anti_aliasing = true
	if i > 0:
		sb.border_width_left = 2
	if i == 0:
		sb.corner_radius_top_left = 8
		sb.corner_radius_bottom_left = 8
	if i == n - 1:
		sb.corner_radius_top_right = 8
		sb.corner_radius_bottom_right = 8
	sb.content_margin_left = 11 if i > 0 else 9
	sb.content_margin_right = 9
	return sb


## Main 開面板前告訴它目前選哪個（不發訊號）。
func set_language(choice: String) -> void:
	for c in _lang_btns:
		var b: Button = _lang_btns[c]
		DashUI.restyle(b, _lang_style(c == choice, int(b.get_meta("i")), _lang_btns.size()))


func _on_language_pressed(choice: String) -> void:
	set_language(choice)
	language_changed.emit(choice)


## 換語言後：Label／Button 自己換了，組出來的字（統計、收藏格的名字與提示）重畫一次。
func relabel() -> void:
	_refresh_zoom()
	refresh()
	_refresh_wishlist_copy()


## Weekly／Fable 使用率條：一行名稱＋開關（2026-11-21 David：只要一行，不要底下那行說明）。
func _switch_row(key: String, title: String) -> HBoxContainer:
	var row := _row(DashUI.ICON_BARS)
	row.add_child(_row_title(title))
	var b := _switch()
	b.toggled.connect(_on_weekly_toggled.bind(key))
	row.add_child(b)
	_weekly_btns[key] = b
	return row


## 「母雞」那排（2026-12-04 David：一家一排開關太長，改成勾勾框；12-05：「Claude ()  Codex () Grok () Antigravity ()」，勾了旁邊出一個 1／2／3 的下拉，預設 1）：
## 名稱一行（同語言那排），下面兩欄：每家一格勾勾框＋勾著時的「1 ▾」（那家要幾隻雞，一個帳號一隻）。
## 這台電腦找不到的那家字淡一點，滑過去說「這台電腦還沒找到」；還沒接上的（Accounts.SOON；Antigravity 12-06 接上了，現在沒有）灰的、寫「快來了」，不能勾。
const CHEVRON := '<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10" viewBox="0 0 24 24" fill="none" stroke="COLOR" stroke-width="3.5" stroke-linecap="round" stroke-linejoin="round"><path d="M6 9l6 6 6-6"/></svg>'


func _hens_row() -> HBoxContainer:
	var row := _row(DashUI.ICON_TERMINAL)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_row_title("Agent 數量"))   # open-source edition (v0.3.1): "Number of agents" (was 母雞 / "Hens")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 2)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for h in hen_rows:
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 4)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.custom_minimum_size = Vector2(0, 30)
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var id := String(h.id)
		var soon := bool(h.get("soon", false))
		cell.add_child(_hen_check(id, String(h.label), String(h.get("note", "")), soon))
		if String(h.get("tip", "")) != "":   # 「Grok Build ⓘ」（2026-12-08 David：不是 X 上的 Grok）
			cell.add_child(_info_btn(String(h.tip)))
		if soon:
			var tag := DashUI.label("快來了", 11, DashUI.FAINT, 700)
			tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			cell.add_child(tag)
		else:
			cell.add_child(_count_pick(id, String(h.label), int(h.get("count", 1))))
		grid.add_child(cell)
	col.add_child(grid)
	row.add_child(col)
	return row


## 一格勾勾框：左邊 20×20 的框（勾了金底打勾、沒勾白底淡框），右邊名字（產品名不翻）。整格都能點，滑過去淡淡一層底。soon：灰的、不能點。
func _hen_check(id: String, label: String, note: String, soon := false) -> Button:
	var sb := DashUI.style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 8, 0)
	sb.content_margin_left = 4
	sb.content_margin_right = 4
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	var b := DashUI.button(label, 14, 800, sb, DashUI.FAINT if soon else (DashUI.INK if note == "" else DashUI.MUTED))
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.add_theme_constant_override("h_separation", 6)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if soon:
		b.disabled = true
		b.icon = DashUI.icon(_check_svg(false))
		b.add_theme_color_override("icon_disabled_color", Color(1, 1, 1, 0.5))
		return b
	b.pressed.connect(func() -> void:
		var on := not bool(_hen_on.get(id, false))
		_show_check(id, on)
		hen_toggled.emit(id, on))
	if note != "":
		_hover_tip(b, func() -> String: return note)
	_hen_btns[id] = b
	return b


## 那家要幾隻：小小的「1 ▾」，按了在下面攤開 1、2、3（自己畫在面板裡，不開系統選單：顏色、字、顯示比例都跟面板一樣）。滑過去說是什麼。
func _count_pick(id: String, label: String, n: int) -> Button:
	var b := DashUI.button(str(n), 13, 900, DashUI.padded(DashUI.style(Color.WHITE, DashUI.INK, 8), 7, 1))
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.icon = DashUI.icon(CHEVRON, DashUI.INK)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	b.add_theme_constant_override("h_separation", 5)
	b.custom_minimum_size = Vector2(0, 24)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(_open_count_menu.bind(b, id))
	_hover_tip(b, func() -> String: return Lang.t("%s 要幾隻雞（一個帳號一隻）") % label)
	_count_btns[id] = b
	return b


func _open_count_menu(anchor: Button, id: String) -> void:
	_close_count_menu()
	_toast_until = 0
	_hide_bubble()
	var cur := int(anchor.text)
	var layer := Control.new()   # 透明的一整片：點旁邊（或捲動）就收起來
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.z_index = 20
	layer.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			_close_count_menu())
	var menu := PanelContainer.new()
	menu.add_theme_stylebox_override("panel", DashUI.padded(DashUI.style(Color.WHITE, DashUI.INK, 8), 3, 3))
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 0)
	for i in range(1, Accounts.MAX_HENS + 1):
		var it := DashUI.button(str(i), 13, 900, DashUI.style(Color("#FFF6DA") if i == cur else Color(0, 0, 0, 0), Color(0, 0, 0, 0), 6, 0))
		it.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		it.custom_minimum_size = Vector2(maxf(anchor.size.x - 6.0, 30.0), 26)
		it.pressed.connect(func() -> void:
			_close_count_menu()
			if i != int(anchor.text):
				anchor.text = str(i)
				hen_count_changed.emit(id.trim_prefix("agent:"), i))
		list.add_child(it)
	menu.add_child(list)
	layer.add_child(menu)
	add_child(layer)
	_count_menu = layer
	menu.reset_size()
	var r := anchor.get_global_rect()
	var y := r.end.y + 2.0
	if y + menu.size.y > get_visible_rect().size.y - 4.0:
		y = r.position.y - menu.size.y - 2.0   # 下面放不下就往上開
	menu.position = Vector2(r.position.x, y)


func _close_count_menu() -> void:
	if _count_menu != null:
		_count_menu.queue_free()
		_count_menu = null


static func _check_svg(on: bool) -> String:
	if on:
		return ('<svg xmlns="http://www.w3.org/2000/svg" width="20" height="20" viewBox="0 0 20 20"><rect x="1" y="1" width="18" height="18" rx="5" fill="#%s" stroke="#%s" stroke-width="2"/>'
			+ '<path d="M5.5 10.5l3 3 6-7" fill="none" stroke="#%s" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/></svg>') % [
			DashUI.GOLD.to_html(false), DashUI.INK.to_html(false), DashUI.INK.to_html(false)]
	return '<svg xmlns="http://www.w3.org/2000/svg" width="20" height="20" viewBox="0 0 20 20"><rect x="1" y="1" width="18" height="18" rx="5" fill="#FFFFFF" stroke="#%s" stroke-width="2"/></svg>' % DashUI.DASH.to_html(false)


## 勾勾照 on 畫；那家的「1 ▾」勾著才出現。
func _show_check(id: String, on: bool) -> void:
	_hen_on[id] = on
	if _hen_btns.has(id):
		_hen_btns[id].icon = DashUI.icon(_check_svg(on))
	if _count_btns.has(id):
		_count_btns[id].visible = on


## 「母雞」那排：整排拿掉、照 hen_rows 重做一排插在語言那排後面（上面一條細線，同 _add_row），勾勾照 on 擺好。
func _rebuild_hen_rows() -> void:
	if _settings_list == null:
		return
	for n in _hen_nodes:
		_settings_list.remove_child(n)
		n.queue_free()
	_hen_nodes.clear()
	_hen_btns.clear()
	_hen_on.clear()
	_count_btns.clear()
	_close_count_menu()
	if hen_rows.is_empty():
		return
	var tmp := VBoxContainer.new()   # 借 _add_row 做好細線＋那排，再搬進清單
	tmp.add_child(Control.new())
	_add_row(tmp, _hens_row())
	var at := _hen_after.get_index() + 1
	for n in tmp.get_children().slice(1):
		tmp.remove_child(n)
		_settings_list.add_child(n)
		_settings_list.move_child(n, at)
		at += 1
		_hen_nodes.append(n)
	tmp.free()
	for h in hen_rows:
		if not h.get("soon", false):
			_show_check(String(h.id), bool(h.get("on", true)))


## Main 開面板前告訴它那格勾著沒（不發訊號）。
func set_hen(id: String, on: bool) -> void:
	_show_check(id, on)


## 那格取消不了（Main：最後一隻雞）：勾回去，上面冒一下小氣泡說為什麼。
func refuse_hen(id: String, why: String) -> void:
	if not _hen_btns.has(id):
		return
	_show_check(id, true)
	_show_bubble(_hen_btns[id], why)
	get_tree().create_timer(2.5).timeout.connect(_hide_bubble)


## Claude 有沒有雞（Main 每次重做「母雞」那排時給）：沒有就把只跟 Claude 有關的那幾排藏起來（2026-12-04 David：
## 「should only show the settings that are related with their AI agents (e.g., Fable only when Claude hen is on)」），
## 叫一聲那排拿掉「Claude」（做完、問你的那聲跟著主視窗那隻，不管是哪家）。
func set_claude_on(on: bool) -> void:
	_show_rows(_claude_rows, on)
	if _alert_title != null:
		_alert_title.text = "Claude 做完、問你時叫一聲" if on else "做完、問你時叫一聲"


## 現在有雞的那幾家（Main._active_services：{"claude": true, "codex": false, …}；沒寫的家當作沒有）：只跟那家有關的那幾排跟著出來或藏起來——
## Claude 那幾排（set_claude_on）、Codex Weekly、Antigravity Weekly（2026-12-06 Boss 交接單 4.2）。
func set_active_services(active: Dictionary) -> void:
	set_claude_on(bool(active.get("claude", false)))
	for s in _service_rows:
		_show_rows(_service_rows[s], bool(active.get(s, false)))


## 那幾排（_add_row 回的那層）連同上面的細線一起出來或藏起來。
func _show_rows(rows: Array, on: bool) -> void:
	for m in rows:
		m.visible = on
		var line: Control = _settings_list.get_child(m.get_index() - 1)   # 那排上面的細線（_add_row 跟那排一起放的）
		line.visible = on


## 開關（46×28 圓角膠囊、墨色框；關 = 白底、墨色圓鈕在左，開 = 金底、白色圓鈕在右；toggle_mode）。
func _switch() -> Button:
	var b := DashUI.button("", 13, 900, _switch_style(false))
	b.custom_minimum_size = Vector2(46, 28)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.toggle_mode = true
	var knob := Panel.new()
	knob.name = "Knob"
	knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	knob.size = Vector2(18, 18)
	b.add_child(knob)
	_show_switch(b, false)
	return b


static func _switch_style(on: bool) -> StyleBoxFlat:
	return DashUI.style(DashUI.GOLD if on else Color.WHITE, DashUI.INK, 14)


func _show_switch(b: Button, on: bool) -> void:
	b.set_pressed_no_signal(on)
	DashUI.restyle(b, _switch_style(on))
	var knob: Panel = b.get_node("Knob")
	knob.add_theme_stylebox_override("panel", DashUI.style(Color.WHITE if on else DashUI.INK, DashUI.INK, 9, 2 if on else 0))
	knob.position = Vector2(23.0 if on else 5.0, 5.0)


# ---------------------------------------------------------------- 開機時自動打開（2026-11-22 Daniel，Autostart.gd）

## 一行名稱＋開關；開／關失敗才在名稱下面寫原因。開沒開以系統那邊的檔為準（Main 開面板時用 set_autostart 告訴它）。
func _boot_row() -> HBoxContainer:
	var row := _row(DashUI.ICON_BOOT)
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", 2)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_child(_row_title("開機時自動打開"))
	_boot_err = _wrap(DashUI.label("", 12, DashUI.MUTED))
	_boot_err.visible = false
	text.add_child(_boot_err)
	row.add_child(text)
	_boot_btn = _switch()
	_boot_btn.toggled.connect(func(on: bool) -> void:
		_show_switch(_boot_btn, on)
		autostart_toggled.emit(on))
	row.add_child(_boot_btn)
	return row


## Main 告訴它現在的樣子（不發訊號）：err = 剛才開／關失敗的原因（已翻好；空 = 不顯示）。
func set_autostart(on: bool, err := "") -> void:
	if _boot_btn == null:
		return   # 這個作業系統沒有那一排
	_show_switch(_boot_btn, on)
	_boot_err.text = err
	_boot_err.visible = err != ""


# ---------------------------------------------------------------- 自動繼續 Claude（2026-11-16 Daniel）

## 那一排：一行標題＋ⓘ＋開關（2026-11-21 David：說明收進 ⓘ，滑過去就出小氣泡）。
## 打開開關先跳同意畫面（_show_consent，只有打開那一次），按「允許」才發 auto_continue_toggled(true)；關掉直接發 false。
## 改玩家的 Claude 設定、裝東西都是 Main 收到之後做（Windows：ClaudeSettings + AutoContinue；macOS 再加 AutoRetryMac），做完用 set_auto_continue 回報。
func _build_auto_row() -> HBoxContainer:
	var row := _row(DashUI.ICON_LOOP)
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", 2)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(_row_title("自動繼續 Claude", false))
	_ac_info = _info_btn(AC_TIP)
	head.add_child(_ac_info)
	text.add_child(head)
	_ac_status = _wrap(DashUI.label("", 12, DashUI.MUTED))
	_ac_status.visible = false
	text.add_child(_ac_status)
	_ac_link = LinkButton.new()
	_ac_link.visible = false
	_ac_link.focus_mode = Control.FOCUS_NONE
	_ac_link.underline = LinkButton.UNDERLINE_MODE_ALWAYS
	_ac_link.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_ac_link.add_theme_font_override("font", DashUI.font(700))
	_ac_link.add_theme_font_size_override("font_size", 12)
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		_ac_link.add_theme_color_override(c, DashUI.INK)
	text.add_child(_ac_link)
	row.add_child(text)
	_ac_btn = _switch()
	_ac_btn.toggled.connect(_on_auto_toggled)
	row.add_child(_ac_btn)
	return row


## Main 告訴它現在的樣子（不發訊號）：on = 開著；status = 標題下面那行（Main 給的已經翻好；空 = 不顯示）；
## busy = 正在設定（開關先不能按、變淡）；link = 出錯時給一個網址（例如 nodejs.org）。_reopen 不用了（同意畫面那格拿掉，Windows 一律重開）。
func set_auto_continue(on: bool, status := "", busy := false, link := "", _reopen := true) -> void:
	if _ac_btn == null:
		return   # open-source edition: the row is not built
	_show_switch(_ac_btn, on)
	_ac_btn.disabled = busy
	_ac_btn.modulate.a = 0.5 if busy else 1.0
	_ac_status.text = status
	_ac_status.visible = status != ""
	_ac_link.visible = link != ""
	_ac_link.text = link.trim_prefix("https://").trim_suffix("/")
	_ac_link.uri = link


func _on_auto_toggled(on: bool) -> void:
	if on:
		_show_switch(_ac_btn, false)   # 先不開：按「允許」才算
		_show_consent()
		return
	set_auto_continue(false, Lang.t("關掉中…"), true)
	auto_continue_toggled.emit(false, false)


## 打開「自動繼續 Claude」時的確認（2026-11-21 David：只要提醒 VS Code 不行，越懶越好）：一行提醒——
## Windows 順便講關掉的視窗會在終端機重開（David 喜歡這招，一律開，原本那格勾選拿掉）；macOS 多一行小字
## （會改 ~/.zshrc、可能用 Homebrew 裝 tmux：裝東西要先講）。「取消」什麼都不做，「允許」才發訊號。os_name 只給截圖腳本換。
func _show_consent(os_name := OS.get_name()) -> void:
	if _consent != null:
		return
	_hide_bubble()
	_consent = Control.new()
	_consent.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_consent.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(DashUI.INK, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_consent.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_consent.add_child(center)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", DashUI.padded(DashUI.style(Color.WHITE, DashUI.INK, 16, 2, 4), 18, 16))
	card.custom_minimum_size = Vector2(SIZE.x - 2 * DashUI.PAD - 8, 0)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	card.add_child(col)
	center.add_child(card)
	col.add_child(DashUI.label("自動繼續 Claude", 18, DashUI.INK, 900))
	var note := "提醒：VS Code 裡的 Claude 不會自己接著做。"
	if os_name == "Windows":
		note = "提醒：VS Code 裡的 Claude 不會自己接著做。關掉的 Claude 視窗，重置後會在終端機重開。"
	col.add_child(_wrap(DashUI.label(note, 14, DashUI.INK)))
	if os_name == "macOS":
		col.add_child(_wrap(DashUI.label("Mac 會在 ~/.zshrc 加 claude-auto-retry，沒有 tmux 就用 Homebrew 裝。", 12, DashUI.MUTED)))
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 8)
	var cancel := DashUI.button("取消", 14, 700, DashUI.style(Color.WHITE, DashUI.INK, 12))
	cancel.pressed.connect(_close_consent)
	var allow := DashUI.button("允許", 14, 900, DashUI.primary_style(true, 12, 3))
	allow.pressed.connect(func() -> void:
		var reopen := os_name == "Windows"
		_close_consent()
		set_auto_continue(false, Lang.t("設定中…"), true)
		auto_continue_toggled.emit(true, reopen))
	for b in [cancel, allow]:
		b.custom_minimum_size = Vector2(0, 44)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btns.add_child(b)
	col.add_child(btns)
	add_child(_consent)


## 分享面板（2026-12-04 David：A、C、D 都好，玩家要能選）：蓋在收藏頁上，上面一張大預覽（她現在的樣子，Main 離屏畫），
## 下面四顆樣子（護照卡、Token 卡、桌面卡、母雞卡；選中的金黃底），再兩顆：「複製圖片」（存到圖片資料夾＋放進剪貼簿）、
## 「分享」（存好開系統的分享視窗，玩家挑 app；2026-12-04 David 加的）。
## 停在上次選的樣子（window.json）。Esc、右上的 ×、點面板外面都會關。
func _open_share() -> void:
	if _share_panel != null:
		return
	_hide_bubble()
	_share_panel = Control.new()
	_share_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_share_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(DashUI.INK, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_close_share())
	_share_panel.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_share_panel.add_child(center)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", DashUI.padded(DashUI.style(Color.WHITE, DashUI.INK, 16, 2, 4), 16, 14))
	var w := SIZE.x - 2 * DashUI.PAD - 8
	card.custom_minimum_size = Vector2(w, 0)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	card.add_child(col)
	center.add_child(card)
	var head := HBoxContainer.new()
	var title := DashUI.label("分享胖胖卡", 18, DashUI.INK, 900)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var x := DashUI.button("", 13, 700, DashUI.style(Color.WHITE, Color.TRANSPARENT, 8, 0))
	x.icon = DashUI.icon(DashUI.ICON_CLOSE, DashUI.MUTED)
	x.custom_minimum_size = Vector2(32, 32)
	x.pressed.connect(_close_share)
	head.add_child(x)
	col.add_child(head)
	# 預覽：卡片 16:9，四周一圈細框（米色紙的卡放在白底上看得出邊）
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", DashUI.padded(DashUI.style(DashUI.EMPTY, DashUI.LINE, 10, 2), 2, 2))
	var pic_w := float(w) - 32.0 - 4.0
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(pic_w, round(pic_w * 9.0 / 16.0))
	_share_pic = TextureRect.new()
	_share_pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_share_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_share_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_share_pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	holder.add_child(_share_pic)
	_share_wait = DashUI.label("做卡中…", 13, DashUI.MUTED, 700)
	_share_wait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_share_wait.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_share_wait.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	holder.add_child(_share_wait)
	frame.add_child(holder)
	col.add_child(frame)
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 6)
	_share_chips.clear()
	var chip_w := (float(w) - 32.0 - 6.0 * 3.0) / 4.0 - 14.0   # 一顆裡字最寬多少（日文「めんどりカード」13 px 會貼邊：縮一兩級）
	for spec in SHARE_STYLES:
		var b := DashUI.button(spec[1], 13, 700, DashUI.style(Color.WHITE, DashUI.INK, 10))
		var fs := 13
		while fs > 10 and DashUI.font(700).get_string_size(Lang.t(spec[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > chip_w:
			fs -= 1
		b.add_theme_font_size_override("font_size", fs)
		b.custom_minimum_size = Vector2(0, 36)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_share_select.bind(spec[0]))
		_share_chips[spec[0]] = b
		chips.add_child(b)
	col.add_child(chips)
	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", 10)
	_share_copy = DashUI.button("複製圖片", 15, 900, DashUI.style(Color.WHITE, DashUI.INK, 12, 2, 3))
	_share_send = DashUI.button("分享", 15, 900, DashUI.primary_style(true, 12, 3))
	for b in [_share_copy, _share_send]:
		b.custom_minimum_size = Vector2(0, 46)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		acts.add_child(b)
	_share_copy.pressed.connect(_share_go.bind("copy"))
	_share_send.pressed.connect(_share_go.bind("share"))
	col.add_child(acts)
	_share_note = DashUI.label("", 12, DashUI.MUTED, 700)
	_share_note.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # Main 給的已經翻好
	_share_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_share_note.visible = false
	col.add_child(_share_note)
	add_child(_share_panel)
	_share_busy = false
	_share_select(share_style if _share_chips.has(share_style) else "a")


## 選 style 那顆：金黃底、預覽換成「做卡中…」、請 Main 畫那張；changed = 玩家按的（記進 window.json）。
func _share_select(style: String, changed := true) -> void:
	if _share_panel == null:
		return
	var redraw := style != share_style or _share_pic.texture == null
	if changed and style != share_style:
		share_style = style
		share_style_changed.emit(style)
	share_style = style
	for s in _share_chips:
		var on: bool = s == style
		DashUI.restyle(_share_chips[s], DashUI.style(DashUI.GOLD if on else Color.WHITE, DashUI.INK, 10))
	if redraw and changed or _share_pic.texture == null:
		_share_pic.texture = null
		_share_wait.visible = true
		share_preview_requested.emit(style)


## 「複製圖片」（how = copy）、「分享」（share）：預覽好了才能按；先寫「做卡中…」，Main 存好、放剪貼簿或開分享視窗後用 share_status 回報。
func _share_go(how: String) -> void:
	if _share_busy or _share_pic == null or _share_pic.texture == null:
		return
	_share_busy = true
	_share_note.text = Lang.t("做卡中…")
	_share_note.visible = true
	share_requested.emit(share_style, how)


## Main 畫好的預覽：還停在那個樣子才換上去（畫的時候玩家又換了就丟掉，等下一張）。
func share_preview(style: String, tex: Texture2D) -> void:
	if _share_panel == null or style != share_style:
		return
	_share_pic.texture = tex
	_share_wait.visible = tex == null


func _close_share() -> void:
	if _share_panel != null:
		_share_panel.queue_free()
		_share_panel = null
		_share_pic = null
		_share_note = null
		_share_copy = null
		_share_send = null
		_share_chips.clear()


func _close_consent() -> void:
	if _consent != null:
		_consent.queue_free()
		_consent = null


static func _wrap(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## Main 開面板前告訴它目前開著沒（不發訊號）。
func set_weekly(key: String, on: bool) -> void:
	if _weekly_btns.has(key):
		_show_switch(_weekly_btns[key], on)


func _on_weekly_toggled(on: bool, key: String) -> void:
	set_weekly(key, on)
	weekly_toggled.emit(key, on)


# ---------------------------------------------------------------- 免費重置券提醒（2026-11-23 David：越懶越好，只要一個開關；ResetTicket.gd）

## 一行標題＋ⓘ＋開關（預設開）。到期日、張數都是自動的（Claude Code 的本機紀錄或我們網站上的清單），玩家什麼都不用填。
## 有券被記成用掉時標題下面多一行小連結「顯示藏起來的券（N）」（按錯「已經用過了」、或自動判斷錯了，都在這裡救回來）。
func _ticket_row() -> HBoxContainer:
	var row := _row(DashUI.ICON_TICKET)
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", 2)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(_row_title("免費重置券提醒", false))
	_rt_info = _info_btn(TICKET_TIP)
	head.add_child(_rt_info)
	text.add_child(head)
	_rt_restore = LinkButton.new()
	_rt_restore.visible = false
	_rt_restore.focus_mode = Control.FOCUS_NONE
	_rt_restore.underline = LinkButton.UNDERLINE_MODE_ALWAYS
	_rt_restore.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_rt_restore.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # 字是 set_reset_reminders 翻好、填好數字的
	_rt_restore.add_theme_font_override("font", DashUI.font(700))
	_rt_restore.add_theme_font_size_override("font_size", 12)
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		_rt_restore.add_theme_color_override(c, DashUI.INK)
	_rt_restore.pressed.connect(func() -> void:
		Sfx.play("click")
		reset_restore_requested.emit())
	text.add_child(_rt_restore)
	row.add_child(text)
	_rt_btn = _switch()
	_rt_btn.toggled.connect(func(on: bool) -> void:
		_show_switch(_rt_btn, on)
		reset_reminders_toggled.emit(on))
	row.add_child(_rt_btn)
	return row


## Main 告訴它現在的樣子（不發訊號）：on = 提醒開著；hidden = 被記成用掉而藏起來的券（> 0 才出現「顯示藏起來的券（N）」）。
func set_reset_reminders(on: bool, hidden := 0) -> void:
	if _rt_btn == null:
		return
	_show_switch(_rt_btn, on)
	_rt_restore.visible = hidden > 0
	_rt_restore.text = Lang.t("顯示藏起來的券（%d）") % hidden
