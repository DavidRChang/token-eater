extends Node2D
## 場景根：把事件來源（預設內建 TokenEngine；--events= 時改為 EventTailer）接到 Hen，
## 擺雞窩與金蛋（窩裡寫死最多一顆；雞常駐窩裡，有蛋時被頂高、蛋拿掉才坐回去——2026-09-15）、「+1」浮字，滑鼠穿透（只有雞與窩接滑鼠，其餘穿到底下的視窗）、拖曳移動視窗、
## 鳥巢下方有一條 Bongo Cat 式底欄（計數格 + ≡ 按鈕；固定像素大小不隨縮放，視窗底部多留 _bar_strip() 高的一條給它；設定頁勾了 Weekly／Fable weekly 就在計數格下面各多一條 5 px 細條（2026-12-06 Compact Coop E：原本是「Weekly: X%」小血條），% 與重置倒數在滑過血條跳出來的氣泡裡），≡ 開 Dashboard（收藏 + 設定兩個分頁；唯一入口）。
## 其他帳號的雞（CoopHen）往左一隻接一隻排，窩跟窩隔 CoopHen.MIN_NEST_PITCH、底欄永遠不疊（Compact Coop A），右邊的雞疊在上面（_restack_coops）。
## M2：開蛋 → item_granted → 獎品揭曉（PrizeReveal：卡片翻面、依稀有度慶祝，Juice.PRIZE）→ 飛進 ≡（≡ 彈一下、亮紅點 NEW）；
## 2026-10-16 起獎品不再自己穿上，要在收藏頁試穿、按「穿上」。收藏頁看不到的（沒圖的吃法、窩飾等）照舊飛進雞、自動用上。
## 收藏庫在 Dashboard 裡（2026-09-18 起不再畫在主視窗裡；點雞不開任何東西，雞與窩只能拖）。
## Esc 關 Dashboard，再 Esc（或 Cmd+Q / Alt+F4）結束（先存檔、發 stop 事件）。
##
## 滑鼠穿透不用 mouse_passthrough_polygon（Windows 上多邊形以外不會畫），改整窗穿透開關（WinPassthrough：
## 不裁切繪製）：每幀讀全域游標，落在雞／窩（含蛋）上就關穿透（視窗吃事件），否則開穿透，點擊直接到底下的 app。
## Linux (X11) is the exception: the window hands the X server its clickable areas as that polygon (WinPassthrough.set_areas).
## 頭上計數、浮字、倒數、硬幣、HUD 都只看不點。
##
## 縮放：雞、窩、蛋、計數與浮字都掛在 World 底下，World.scale = zoom，視窗同步改成 BASE_WINDOW × zoom，
## 右下角錨定不跳位。hit_rect 類函式回 World 座標，滑鼠點先用 world.to_local 轉過再比。獎品卡也掛在 World 下；
## Dashboard（收藏 + 設定）與合成視窗是另外的原生視窗，主視窗怎麼縮怎麼拖都不動它們。

const CRAFT_WAIT_SEC := 30.0   # Steam 合成最多等多久（沒回就當沒成、解開收藏頁、重新同步）
const EGG_SCENE := preload("res://scenes/Egg.tscn")
const PetShape := preload("res://scripts/PetShape.gd")
const WinPassthrough := preload("res://scripts/WinPassthrough.gd")
const BASE_WINDOW := Vector2i(400, 475)   # zoom 1.0 的視窗（project.godot viewport 尺寸）；2026-12-07 高 484→475（nest.png 底部透明 8 px，草堆實底在 474.5，讓底欄緊貼窩底）；2026-12-06 高 500→484；2026-09-18 高 440→500、窩下移 60：Lv4 坐在 3.0 倍蛋尖上時頭頂只剩 17 px，破殼小跳（+30）會出框；2026-09-15 由 800 減半：雞常駐窩裡，只剩一個窩寬＋硬幣跑道。2026-09-16 窩靠右（x=284：窩寬 192、Lv4 最胖的雞 230 寬剛好不出框）、跑道在左：硬幣從螢幕中央飛進角落的雞
const BOTTOM_MARGIN := 24          # 「回到右下角」時視窗離螢幕右邊、下緣幾 px；大小的上限也替它留著（_zoom_cap）
const NEST_SCALE := 1.5
const EGG_SCALE := 3.0    # 2026-09-16 由 1.5 → 2.5（David：雞坐在細細一根蛋上很怪）；2026-09-18 → 3.0（蛋要大到撐得起胖雞）：蛋寬約 126 px、高約 159。再大 Lv4 被頂上去頭會出視窗
const EGG_TOP_UNITS := 58.0   # egg_gold_2 畫的蛋尖離格底幾格 px（bbox y=6..59 of 64）
const EGG_PERCH_OVERLAP := 12.0   # 雞屁股蓋住蛋尖多少桌面 px：四級都坐在蛋的「尖端」上，不是埋進去
## 雞窩圖 64 px 高：凹洞（深褐色）約在 y=24..39，前緣草堆從 y=40 到底。
## 繪製順序 Nest（整張）→ EggSlot（至多一顆蛋）→ Hen → NestFront（z=1，只切前緣 y≥NEST_FRONT_Y 那段再畫一次），
## 蛋底落在前緣後方（y≈46，×1.5 後從窩底往上約 22 px），下緣被草堆遮住才像「在窩裡」；雞站在蛋前方再高 egg_lift（Main 依 EGG_SCALE 算），屁股坐在蛋尖上。
const NEST_FRONT_Y := 40
const NEST_HOLLOW_DY := 22.0
const NEST_SEAT_DY := 6.0   # 坐窩的雞腳底比蛋底再低一點，肚子壓在凹洞裡
const NEST_SEAT_DX := 4.0   # 雞的窩座往螢幕右邊一點（桌面 px）：2026-09-20 David 放大 200% 看，四級都偏左幾個 px；蛋不動
const NEST_DECO_ANCHOR := Vector2(24.0, 46.0)   # 窩飾（nest_deco）錨點：窩圖 128×64 格制的座標，左前緣草堆上（雞面向的那側）；窩飾圖的底邊中心落在這裡，掛在 NestFront 下所以永遠在雞前面
const PLACEMENT_KEYS := HenLook.PLACEMENT_KEYS   # prizes.json 配件的位置欄位（搬到 HenLook：每隻雞共用）
const DRAG_MIN_PX := 4.0         # 按著移動超過這個距離才開始拖曳視窗（手抖不算）
const ShareCard := preload("res://scripts/ShareCard.gd")   # 分享胖胖卡（2026-12-04）；兩個都沒有 class_name，preload 取用
const DailyBurn := preload("res://scripts/DailyBurn.gd")   # 今天吃掉多少 token（卡片上那個數字）
const DONE_MIN_BUSY_SEC := 20.0  # Claude 忙這麼久以上才閒下來 = 做完一件事：叫一聲（短短一問一答你多半還盯著，不吵；2026-11-27）

var cfg: AppConfig
var _dragging := false
var _drag_offset := Vector2i.ZERO
var _parked := false   # 開場視窗先停在畫面外（Windows），畫完第一幀才搬到右下角
var _ui := 1.0         # 介面的顯示比例（UiScale：Windows 縮放 150% = 1.5）：主視窗整窗放大這麼多、World 縮回去，雞的大小只看 zoom
var _owns_scale := false   # 真的在玩（Main 是主場景）或命令列給了 --ui-scale 才自己管主視窗的 content_scale_factor；測試、錄影（腳本自己生 Main）維持 1，錄影自己放大整個畫面
var _ui_screen := -1   # 上次算比例時主視窗在哪個螢幕：拖到別的螢幕就重算
var _passthrough := false   # 目前整窗穿透的狀態（只在改變時才切）
var _pass := WinPassthrough.new()
var _dash: Dashboard        # Dashboard（原生子視窗）：收藏 + 設定兩個分頁，合成視窗掛在它底下
var _reveal: PrizeReveal    # 正在演的新獎品（同時只有一張；在演時不開下一顆蛋）
var _craft_job := {}        # 按「合成」那一刻記的 {starts, p}（source.craft 同步發 item_granted 之前）：item_granted 看到就改演合成（_feast）
var _demo_queue: Array = []    # 自動合成的測試（craft 事件）排隊：收藏頁沒鎖、窩是空的、沒有卡在演才合下一次（_pump_demo）
var _egg_deferred := false     # 合成蛋在窩裡時快照說有平常的蛋：合成蛋開掉才放
var _demo_open_egg := false    # 這次自動合成（craft 事件帶 open_egg）生出來的合成蛋，等一下替玩家點開
var _fusion_egg: Egg           # 合成蛋（2026-10-19 David：合成改成生一顆蛋，跟平常的蛋一樣生在窩裡、她坐在上面）：等人點；不碰生蛋計時（null = 沒有）
var _fusion_job := {}          # 那顆合成蛋裡的獎品：{item, stamp, listable}
var _raise_left := 0.0         # 卡片在舞台上、收藏頁開著時，隔多久再把母雞的視窗拉到最上面一次（玩家點了收藏頁它會跑到前面）
var _flight: CraftFlight       # 合成的材料正在飛的那個透明視窗（飛完自己關）；_flight_hwnd = 它的原生 handle（小幫手疊順序用）
var _flight_hwnd := 0
var _card: PrizeCard        # 那張卡（_reveal.card）：點擊判定、預告片腳本看它
var _missing_art := {}      # 已經提醒過「圖還沒畫」的配件路徑（每次換裝都會重套，只講一次）
var _last_open_pos := Vector2.ZERO   # 最近開殼那顆蛋的位置（World 座標）：獎品卡從這裡升起
var _press_armed := false   # 在雞或窩上按下了、還沒放開：移動超過 DRAG_MIN_PX 就拖曳視窗
var _press_screen := Vector2i.ZERO
var _press_pet := false     # 按在雞上：放開（沒拖、不是跳去「?」）就算摸她一下（Hen.pet：愛心）
var _press_ask := false     # 按下去時「?」冒著、按在雞或泡泡上：放開（沒拖）就跳到在等你的 Claude 視窗
var _claude_was := "idle"   # Claude 上一個總狀態（做完那聲用）
var _claude_busy_at := -1.0 # 這一趟從什麼時候開始忙（引擎時間秒；-1 = 閒著）
var _jump_status: ClaudeStatus   # 點「?」時讀 Claude 的狀態檔（tail 模式也自己讀；第一次點才建）
var _meeting_until := 0.0   # 會議模式藏到什麼時候（unix 秒；0 = 沒藏）
var _meeting_pos := Vector2i.ZERO   # 藏之前視窗在哪（回來時放回去）
var _meeting_tray: StatusIndicator  # 藏著時工作列右下角的小圖示：點一下叫回來
var _chicks: Chicks         # 小雞：一個在跑的子 agent 一隻（2026-11-27）

const COUNTER_GAP := 10.0      # 「+1」浮字起點距頭頂
const BAR_H := 28.0            # 底欄高度（計數格與 ≡ 都是這個高）
const BAR_MARGIN := 1.0        # 底欄上方留的空隙（2026-12-07 David 要血條更貼近窩：6→1，配 BASE_WINDOW.y 475 剛好離草底 ~1.5 px）
const BAR_BOTTOM_MARGIN := 4.0 # 底欄下方留的空隙（避免圓角／細條貼到視窗底被切）
const BAR_STRIPE_SEP := 3      # 計數格跟 Weekly／Fable 細條（UsageBar.STRIPE_H 高，設定頁勾了才有）之間、細條跟細條之間
const WEEKLY_NAMES := {SessionUsage.WEEKLY_ALL: "Weekly", SessionUsage.WEEKLY_FABLE: "Fable"}
const BAR_SEP := 6             # 計數格與 ≡ 之間的間隔
const BAR_BOX_W := 120.0       # 計數格最小寬
const NEW_DOT_OUT := 4.0       # ≡ 右上角的紅點凸出 ≡ 右邊幾 px（_new_dot：x = BAR_H - 8、寬 11）
const BAR_MIN_W := int(BAR_BOX_W + BAR_SEP + BAR_H + NEW_DOT_OUT)   # 底欄最小寬：視窗縮到比它窄（25%；顯示比例 200% 時 75% 就是）時視窗寬度停在這裡，≡ 跟紅點才不會被裁掉
const PANEL_MIN_SIZE := 0.75   # 設定面板跟著大小縮，最小到顯示比例的 75%（_panel_scale）
const BAR_BG := Color(0.93, 0.93, 0.93)    # 底欄底色（計數格與 ≡ 同色）
const BAR_INK := Color(0.15, 0.15, 0.15)   # 底欄文字色
const ORDER_MARGIN := 2.0      # 照用量排左右：左邊那隻的 session % 要比右邊的多這麼多才換（CoopHen.usage_order）
const ORDER_MEAL_WAIT := 10.0  # 做完事還在吃最後幾口：最多等幾秒再換
const ORDER_SLIDE := 0.6       # 換位置滑幾秒（雞走不了的時候：整排視窗滑過去）
const WALK_FEET_UP := 8.0      # 換位置走路的那條線：腳踩在窩底往上幾 px（World 座標；HenWalkSwap）
const TIP_SEC := 3.0           # 點一下計數格：氣泡釘住幾秒
const TIP_LINGER_SEC := 0.35   # 滑鼠離開計數格／細條／氣泡之後氣泡再留多久（2026-12-06 滑過就跳）
const ACCOUNTS_RESCAN_SEC := 60.0
const FLOAT_RISE := 44.0       # 「+1」上飄距離
const FLOAT_FONT := 30         # 「+1」字級（2026-09-17 由 18 放大）
const FLOAT_STAGGER := 22.0    # 連續浮字往上錯開
const FLOAT_SEC := 0.8         # 「+1」上飄秒數
## 待機畫面（hen_bedtime.png，256 格、圖面向右、遊戲裡翻成面向左）：量自 tools/pixelize.py 的輸出
const BED_BOTTOM := 202.0                  # 被子底邊在格內第幾列（pixelize 印的 baseline）
const BED_Z_FROM := Vector2(100.0, 48.0)   # Z 的起點：睡帽頂端（格內座標，翻面後）
const BED_BREATH_SEC := 1.8
const BED_Z_SEC := 1.2
const BED_Z_RISE := 60.0
const BED_Z_LIFE := 2.0
const BED_WAKE_SEC := 0.5
const BED_WAKE_SLIDE := 40.0   # 起床時被子往下滑進草堆的距離（World px）
const CLOCK_FROM_NEST := Vector2(-86.0, -4.0)   # 鬧鐘底邊中心在窩底中心的哪裡（World px，窩的左前方＝雞面向的那側）
const CLOCK_SCALE := 1.3       # 鬧鐘比窩的縮放再大一點（跟窩一樣大小時畫面上只有 25 px，看不太出是鬧鐘）
const RING_SEC := 1.2          # 鬧鐘響多久（alarm 音效、抖）才叫醒雞
const NAP_DELAY_SEC := 3.0     # 額度用完後多久才打呵欠睡著：先讓血條填到 100%、空襲警報（full，約 2.3 秒）響完
const NAP_NOTE_LAYOUT_FRAMES := 3   # 睡著時的提示先透明這幾幀（等自動換行排好版，不然白框閃一下）
const NAP_NOTE_FADE_SEC := 0.25     # 排好之後淡入
var source: Node             # 啟用中的事件來源（tailer 或 engine），兩者訊號與 open_egg() 同介面
var _usage_bar: UsageBar     # 底欄計數格：引擎計數（只有字）或 session %（RPG 血條，2026-10-16 David）
var _count_total := 0        # 後端回報的總數；顯示值扣掉還在佇列裡沒吃的
var _bar: HBoxContainer      # 底欄（視窗座標、固定大小）：計數格 + ≡，同高並排
var _menu_holder: Control    # ≡ 外面包一層一般的 Control：容器會把子節點的 scale 蓋回 1，包著 ≡ 才彈得起來
var _menu_btn: Button        # ≡（獎品卡飛進來時彈一下）
var _menu_tw: Tween
var _new_dot: Panel          # ≡ 右上角的紅點：收藏頁有沒看過的新東西（Inventory.unseen）
var _arriving := {}          # item id -> 幾張卡還在路上：那件的紅點等卡飛進 ≡ 才亮
var egg_hover_override := -1 # 審片錄影用（trailer_render 的 hover 動作）：1 / 0 = 當作滑鼠在／不在蛋上；-1 = 看真的滑鼠
var hungry_hover_override := -1   # 測試、審圖用：1 / 0 = 當作滑鼠在／不在「餓了」的泡泡上；-1 = 看真的滑鼠
## 動態 FPS 上限（2026-12-17 perf-lag-fix：以前兩三個透明 OpenGL 視窗閒著也 60 FPS 一直畫）：有東西在動、游標在任何一隻的視窗上 → ACTIVE_FPS；
## 都歇著了再撐 ACTIVE_HOLD_SEC 才降到 IDLE_FPS。只在真的在玩（主場景、有視窗、不是回放／截圖、命令列沒給 --fixed-fps／--max-fps）時管。
const IDLE_FPS := 24
const ACTIVE_FPS := 60
const ACTIVE_HOLD_SEC := 1.5
var fps_hover_override := -1   # 測試用：1 / 0 = 當作游標在／不在我們的視窗上；-1 = 看真的游標
var _fps_live := false         # 這次有沒有在管 Engine.max_fps
var _fps_hold := 0.0           # 還要撐在 ACTIVE_FPS 幾秒
var _fps_now := 0              # 最後一次寫進 Engine.max_fps 的值（變了才寫）
var _hungry_tip: PanelContainer   # 滑鼠移到「餓了」的泡泡上跳的那句（HungerNudge）
var _hungry_label: Label
var _quips: PetQuips              # milestone quips above the main window's pet (PetQuips.gd, 2026-12-12)
var tip_hover_override := -1 # 審圖用（coop_compact_shot）：1 / 0 = 當作滑鼠在／不在計數格上；-1 = 看真的滑鼠
var _tip: PanelContainer     # 滑過計數格／細條跳出的氣泡（蛋倒數、session、Weekly／Fable %），離開就收；點一下釘住 TIP_SEC
var _tip_pin_msec := 0       # 點了：釘到這時
var _tip_hover_msec := 0     # 滑鼠在上面：留到這時（離開後再留 TIP_LINGER_SEC）
var _tip_dismissed := false  # 釘著時又點一下 = 收起來：滑鼠離開前不再因為滑過打開
var _restack_queued := false # 這一幀已經排了一次「照左右重排疊順序」（_queue_restack）
var _restack_loud := false   # 排的那次有沒有玩家動作（剛出現、拖完）：別的平台只有這時才拉視窗（會搶焦點）
var auto_order := true       # 照用量排左右（_order_check）；審圖／排版測試要固定順序時關掉
var _usage_rank: Array = []  # 帳號 id 由右到左（照 session % 排過）：_sync_coops 照這個決定主視窗跟誰、其他雞的順序；沒排到的照原本順序接在後面
var _hen_ids: Array = []     # 上次 _sync_coops 有哪幾隻（排序過的 id）：多一隻少一隻就照 % 重排
var _order_wait := {}        # 帳號 id → 剛做完一件事（或剛出現），等它下一筆 % 來再看一次要不要換
var _order_pending := false  # 想看要不要換、但正在拖／開蛋／合成：每秒再試一次，直到看成
var _order_clock := 0.0
var _order_meal_until := 0.0   # 等她吃完最後幾口最多等到這時（ticks 秒；0 = 沒在等）：ORDER_MEAL_WAIT 秒還沒吃完就照換
var _claude_side: CoopHen    # 預設的 Claude 住在旁邊的視窗（% 不是最高）時是哪一隻；null = 她住主視窗、或沒有 Claude
var _side_prev := {}         # Claude 住旁邊時上一筆 {session / weekly_<key>: [pct, resets_at]}（_check_ticket_used 比這個）
var _ticket_host: Node       # 券現在畫在哪個視窗（self 或 _claude_side；null = 沒畫）
var _ticket_ui_host: Node    # 券的氣泡、「復原」加在哪個視窗
var _syncing := false        # _sync_coops 進行中（補資料時不要又回頭換位置）
var _slide: Array = []       # 正在滑：[{m, from, to}]（空 = 沒在滑）；_slide_t = 0–1
var _slide_line: Array = []  # 滑完要變成的順序（由右到左，self 或 CoopHen）
var _slide_home := Vector2i.ZERO   # 開始滑時主視窗的右下角：滑完主視窗回這裡（最右邊永遠是主視窗）
var _slide_t := 0.0
var walk_swap := true        # 換位置時雞自己走過去（_start_walk）；false = 一律整排視窗滑過去
var _walk: HenWalkSwap       # 雞正在走的那個透明視窗（HenWalkSwap；null = 沒在走：整排滑）；_walk_hwnd = 它的原生 handle（疊順序用）
var _walk_hwnd := 0
var _walk_hens: Array = []   # 正在走的那幾隻（窩裡的先藏著：Hen.set_walk_hidden）
var _walk_pairs: Array = []  # 正在走的 [走的那隻, 她要去的那個窩現在是誰的]（self 或 CoopHen）：站起來之後看哪幾個窩要變（_start_nest_morphs）
var _walk_morphed := false   # 這趟走路已經看過窩要不要變了（一趟只看一次）
var _walk_morphs: Array = [] # 窩正在變／變過的那幾個視窗（self 或 CoopHen）：_end_walk 一定把它們收回原樣
var _nest_morph: NestMorph   # 主視窗的窩「噗」一下變成別隻的家（morph_nest_to）
var _walk_hid := false       # 窩裡的已經藏了（走路的視窗開出來的下一幀才藏，不會閃一下空窩）
var _walk_arts := {}         # 走路圖資料夾 → HenWalkSwap.load_art（第一次用到才讀；雞 = cfg.hen_dir，角色包各自的資料夾；{} = 不齊）
var _strip_applied := -1     # 視窗現在照多高的底欄排的（_line_strip；變了 _check_line 就整排重排）
var _line_sig: Array = []    # 上一幀每隻雞的底欄寬（bar_extents）：變了就把排著的重排（_check_line）
var _fx: JuiceFx             # 演出特效層（World 底下，z 4）：雞的變胖／消風／戴配件放火花、噴氣、羽毛
var _outfit := {}            # 上次套用時真的裝備（配件插槽 + skin 的 id）：換了才演 equip（啟動、換角色不演）
var _dress_id := ""          # 收藏頁現在幫哪個帳號那隻換裝（"" = 主視窗那隻；_dress）
var _sel: Array = []         # 收藏頁的試穿選擇（Outfit）：空 = 沒在試穿（試穿只畫在收藏頁的小預覽，主視窗的雞不變）
var _shown := {}             # slot -> 配件插槽現在畫的是哪件（id）：變身要把畫著的舊配件化成星屑
var _outfit_char := ""
var _outfit_known := false
var _timer_label: Label
var _timer_sec := 0.0        # 上次後端回報的計時器值
var _timer_interval := 3600.0
var _timer_paused := false
var _timer_known_msec := 0   # 回報時刻，之後本地插值倒數
var _timer_shown := -2       # 目前顯示的剩餘整秒（-1 = 暫停、-2 = 尚未顯示），變了才重排
var _timer_text := ""        # 目前顯示的那句（Steam 的「蛋快好了」「要開著 Steam」也算），變了才重排
var _drop_status := ""       # Steam 模式的蛋（TokenEngine.drop_status）："" 照常 / "due" 在等 Steam / "offline" 沒連上
var _steam: SteamItems       # Steam 模式才有（打包版、--steam）：關遊戲時收掉
var _steam_link: SteamItems  # whoever runs the Steam API this launch (pumps callbacks, shuts it down): _steam in the full
                             # game; in the Demo a SteamItems with no catalog, for stats / A/B / the overlay only
var _steam_boot := {}        # SteamItems.boot() result from the top of _ready ({} = Steam not wanted this run)
var _craft_seq := 0          # 第幾次按「合成」：等 Steam 逾時只管自己那次
var _session: SessionUsage   # 實驗：Claude 官方 session 使用 %（config session_usage.enabled）；null = 沒開
var _session_live := false   # 讀到過一次：底欄改顯示 %、肥度改看 %，引擎的 fatness / deflate 不再餵給雞
var _session_wait: PanelContainer   # 開著 session 實驗、還沒讀到第一筆 %：雞先藏起來，窩上方顯示這張提示（2026-09-27 David：不要先胖再消風）；null = 沒在等
var _wait_label: Label       # 那張提示的那句話（WakeHint.line：照讀不到的原因換）
var _wait_tip: Label         # 滑過提示才出來的 ⓘ 說明（WakeHint.tip；"" = 沒有）
var _wake_kind := ""         # SessionUsage.hint 最近一次給的原因（WakeHint 那幾種）；"" = 還沒失敗過
var _bed: Sprite2D           # 待機畫面：蓋被子睡覺的雞（hen_bedtime.png）；null = 沒在等或缺圖
var _z_timer: Timer          # 待機畫面每 BED_Z_SEC 飄一個 Z
var _z_settings: LabelSettings
var _session_pct := 0.0
var _session_resets_at := 0.0   # unix 秒；0 = 不知道
var _session_label: Label    # 氣泡第二排：session 重置倒數
var _session_shown := -2     # 目前顯示的剩餘整秒（-1 = 沒資料、-2 = 尚未顯示）
var _weekly := {}            # SessionUsage.WEEKLY_KEYS -> {box（底欄「Weekly: X%」那格 UsageBar）, tip（氣泡裡的重置倒數）, resets_at（unix 秒，0 = 不知道）, shown}
var _floats: Node2D
var _combo: ComboCounter         # 連吃計數器「COMBO ×N」（World 底下，z 5；Juice moment "combo"）
var _agent_feast := AgentFeast.new()   # 主視窗這隻的大餐偵測（2026-12-17：她跟的那個 agent 同時開了幾個 session，2 個以上 = 大餐；變少撐 5 秒；_feast_sessions）
var _feast_badge: FeastBadge     # 「N× 大餐！」牌子（World 底下，z 5；Juice moment "multi_feast"）：主視窗那隻頭頂上方（每個 CoopHen 自己也有一塊）
var _egg: Egg               # 窩裡那顆蛋（null = 窩空）；最多一顆是設計寫死的，不做堆疊
var _nest_deco: Sprite2D    # 窩飾（prizes.json type nest_deco 的 image），NestFront 的子節點；沒裝或沒圖就隱藏
var _float_settings: LabelSettings
var _auto: AutoContinue      # 額度用完時的母雞（open-source edition: nap only, no auto-continue）；回放模式沒有
var _napping := false        # 額度用完（AutoContinue.nap_changed）：等 NAP_DELAY_SEC 之後雞才真的睡（_nap_started）
var _nap_started := false    # 雞已經打完呵欠睡著了（提示、鬧鐘、Z 都出來了）
var _nap_seq := 0            # 每次用完／重置 +1：延後的「睡著」看到號碼變了就不睡（還沒睡就重置了）
var _nap_until := 0.0        # 重置的 unix 秒（0 = 不知道）
var _nap_gave_up := false    # claude-auto-retry 放棄了（macOS）
var _nap_panel: PanelContainer   # 雞上方那張提示「額度用完了 · Claude 3:45 PM 自己接著做」
var _nap_label: Label
var _nap_z: Timer            # 睡著時每 BED_Z_SEC 飄一個 Z
var _clock: Sprite2D         # 窩邊的鬧鐘（assets 有 alarm_clock.png 才有；ART_PROMPTS 第十三批）
var _clock_ring: Array = []  # 響的時候輪流換的兩張（alarm_clock_ring_1/2.png；缺一張就只搖靜止那張）
var _auto_status := ""       # 設定頁「自動繼續 Claude」那排現在的狀態（已翻好；空 = 平常的說明）
var _share: ShareCard        # 正在存、放剪貼簿的胖胖卡（同時只做一張）；null = 沒在做
var _share_last := {}         # 分享面板最後畫好的預覽 {style, img}：按「複製圖片」就存這張
var _share_want := ""         # 預覽：畫完這張接著要畫的樣子（空 = 沒有）
var _share_drawing := false   # 預覽正在畫
var _coops: Array = []      # 主視窗以外的雞（CoopHen）：一個帳號一隻（2026-11-25 David；原本只有 Codex 那隻，2026-11-23），照 _accounts 的順序往左排
var _accounts: Array = []   # 這台電腦的帳號（Accounts.list；--demo-accounts 是 DemoSource.accounts）
var _accounts_sec := 0.0    # 距上次重找帳號資料夾幾秒（ACCOUNTS_RESCAN_SEC 找一次：新登入的帳號不用重開遊戲）
var _single: SingleCopy     # 同時只開一份（SingleCopy.gd）：這份佔著位時有；第二份開起來會叫這份出來
## 主視窗這隻跟哪個帳號（2026-12-04 David：玩家選用哪幾家，Claude 也可以不要；Accounts.hens 的第一隻）。
## 預設的 Claude = 原本的接法（TokenEngine 的硬幣、SessionUsage 的 %、免費重置券）；別家 = _alt：引擎照跑（蛋、收藏、Steam）但不餵雞。
var _main_acct := {}
var _main_id := ""          # _main_acct.id（換了才重接；"" = 還沒定）
var _alt: Node              # 主視窗那隻跟的不是預設的 Claude：那家的資料來源（CodexUsage／GrokUsage／AntigravityUsage／ClaudeSource，同 CoopHen）；null = 跟預設的 Claude
var _alt_main := {}         # 那家管胖瘦的額度 {pct, resets_at, minutes}（同 CoopHen._main）
var _alt_weekly := {}       # 那家兩個額度都有時的每週那個（底欄的 Weekly 小格）
var _alt_carry := 0         # 那家還不到一枚的 token
var _picking := false       # 第一次開的「你用哪幾個 AI」還沒選完（AgentPicker）：其他的雞先不開，主視窗停在畫面外（Windows）
var _picker: AgentPicker
var _starter: StarterPicker   # step 2 of the first launch: "Pick your starter companion" (_picking stays true until it is done)
var _pick_screen := 0
var _unpark_screen := -1    # 選擇畫面開著時本來要搬回來的螢幕（選完才搬）

## 免費重置券（2026-11-20 Daniel 轉 Threads 的建議；ResetTicket.gd）：手上有券時窩的左前緣草裡插一張，點它跳氣泡（種類、到期、「去 Claude 用掉」）；
## 最後 3 天她每隔一陣子叼起來晃給你看；額度用完時先叼給你看再睡，睡著時提示多一句、點提示也開氣泡。
## 券從哪來（2026-11-22 Daniel：零帳號風險，不冒充官方 CLI、不打未公開端點問券）：Claude Code 留在 ~/.claude.json 的紀錄，沒有就用設定頁手動登記的。
const TICKET_FROM_NEST := Vector2(-38.4, -54.4)   # 券中心在窩底中心的哪裡（World px）：窩左前緣的草裡（草的上緣在這裡約 y −55），鬧鐘（CLOCK_FROM_NEST）的右邊；12-03 David：順著券的方向（TICKET_TILT_DEG）再往草裡插 1/3 張（52 px / 3），原本 (−46, −70)
const TICKET_SCALE := 0.5      # 券貼圖（128 格）縮放：替身的券 52×28 px
const TICKET_TILT_DEG := 64.0  # 幾乎直立插在草裡：票根那端插進草、↻ 那端朝左上露出來
const TICKET_POP_SEC := 0.35   # 冒出來（彈大）
const TICKET_FADE_SEC := 0.4   # 用掉／過期：淡掉
const TICKET_TIP_SEC := 6.0    # 氣泡開多久（滑鼠在氣泡上就不收）
const TICKET_SPARKLE_SEC := Vector2(3.5, 6.0)   # 快到期或她睡著時，券每隔幾秒閃一下
## 12-03 David：券不再叼到喙上（圖層不對勁），改成每 10 分鐘自己繞她飛一圈再插回窩裡（路線：ResetTicket.orbit_pose）。
const TICKET_ORBIT_EVERY_SEC := 600.0   # 多久飛一圈
const TICKET_ORBIT_FIRST_SEC := 8.0     # 券剛插進窩：過幾秒先飛第一圈
const TICKET_ORBIT_SEC := 2.6           # 一趟：拔出草 → 繞一圈 → 插回去
const TICKET_ORBIT_PULL := 0.55         # 先順著券的方向拔出多少（券長的比例；插在草裡的大約 1/3 多）
const TICKET_ORBIT_GAP := 12.0          # 繞到她左右兩邊時離她（含帽子、尾巴）多遠，World px：在她旁邊才換前後層，換的那一下不會蓋在她身上
const TICKET_ORBIT_FLAT := 0.3          # 軌道上下 / 左右：側面看過去的扁圓
const TICKET_ORBIT_MID := 0.6           # 軌道中心在她的框從上往下幾成（帽子把框頂高了）
const TICKET_ORBIT_DEPTH := 0.14        # 飛到前面大一點、後面小一點
const TICKET_ORBIT_SHADE := 0.2         # 繞到後面暗一點
const TICKET_LOCAL_SEC := 60.0 # 多久看一次 ~/.claude.json 有沒有改過（改過才重讀）
var _ticket := {}              # 現在窩裡那張（ResetTicket 的格式）；{} = 沒有
var _ticket_local := {}        # Claude Code 本機紀錄說的那張（{} = 沒說）
var _ticket_local_mtime := -1  # 上次讀的 ~/.claude.json 修改時間：沒變就不重讀
var _ticket_local_muted := -1  # 剛看到用掉了：這一版的本機紀錄還寫著有券，不信（Claude Code 再寫一次檔才再看）
var _ticket_local_next := 0.0  # 下一次看 ~/.claude.json 的 unix 秒
var _ticket_prop: Sprite2D     # 窩裡那張（World，z 3：畫在雞跟她所有飾品前面；下緣被 _ticket_grass 蓋住 = 插在草裡）
var _ticket_grass: Sprite2D    # 券的子節點：窩前緣草堆（含窩飾）在原位再畫一次，clip_children 只畫在券上
var _ticket_body := Rect2()    # 券實際有畫的範圍（貼圖 px、以貼圖中心為原點）
var _ticket_tip: PanelContainer   # 點券跳出的氣泡（視窗座標）
var _ticket_title: Label
var _ticket_rows: VBoxContainer   # 氣泡裡一張 grant 一排：說明＋「已經用過了」
var _ticket_rows_key := ""     # 那幾排是照哪幾張 grant 做的（變了才重做）
var _ticket_note: Label
var _ticket_tip_until_msec := 0
var _feed: ResetFeed           # 我們網站上的券清單（reset_offers.json）
var _offers: Array = []        # ResetFeed.parse 過的清單
var _plan := ""                # 玩家的方案（SessionUsage.plan_known；"" = 還不知道）
var _usage_snap := {}          # 上次記下的 %（usage_snapshot.json）：key → [pct, resets_at]；開遊戲時比一次，看關著的時候有沒有用券
var _usage_snap_checked := {}  # 這次執行已經跟上次記下的比過的 key
var _usage_snap_saved := 0.0   # 上次寫檔的 unix 秒
const TICKET_UNDO_SEC := 8.0   # 記成用掉之後「復原」那張小提示留多久（滑鼠在上面不收）
var _undo_note: PanelContainer # 「已標記用掉 · 復原」（2026-11-25 David：按錯「已經用過了」救不回來）
var _undo_until_msec := 0
var _last_used := {}           # 最後一次記成用掉的：{grant, source}（復原用）
var _ticket_tip_sec := -2      # 氣泡到期倒數目前顯示的整秒（變了才重排）
var _ticket_next_fly := 0.0    # unix 秒：下一次繞她飛一圈
var _ticket_fly_tw: Tween      # 正在繞的那趟；null = 插在窩裡
var _ticket_next_sparkle := 0.0

@onready var tailer: EventTailer = $EventTailer
@onready var engine: TokenEngine = $TokenEngine
@onready var world: Node2D = $World
@onready var hen: Hen = $World/Hen
@onready var nest: Sprite2D = $World/Nest
@onready var nest_front: Sprite2D = $World/NestFront
@onready var egg_slot: Node2D = $World/EggSlot
@onready var status_label: Label = $StatusLabel


func _ready() -> void:
	cfg = AppConfig.load_default()
	if get_tree().current_scene == self and SteamItems.relaunch_through_steam():
		_leave_at_once()   # shipped build not started by Steam: Steam starts it again (DRM guard, before steamInitEx)
		return
	if _second_copy():
		return
	Onboard.mark("ready")
	Lang.apply(cfg.language_once if cfg.language_once != "" else cfg.language)   # 先定語言再蓋畫面（Label 一建好就是對的語言）
	if cfg.replay_dir != "":
		# 回放模式：只跑數值引擎、寫出事件流、結束（等價測試，不開畫面）
		var ok := engine.replay(cfg.replay_dir, AppConfig.repo_root(), cfg.replay_out)
		get_tree().quit(0 if ok else 1)
		return
	if cfg.steam_wanted():   # before any save file is read: the seal's account scope needs the Steam ID (SaveSeal)
		_steam_boot = SteamItems.boot(SteamItems.app_id())
		var api = _steam_boot.steam
		if api != null:
			SaveSeal.set_account(str(api.getSteamID()))
		Telemetry.bind(api)
	get_tree().auto_accept_quit = false
	if OS.get_name() == "macOS":   # native/mac_spaces 每秒看這個變數切 Dock 圖示有無（擴充沒裝就沒人看，無害）
		OS.set_environment("TOKEN_EATER_MAC_ACCESSORY", "1" if cfg.mac_accessory else "0")
	# 像素圖一律用最近點取樣：project.godot 的 default_texture_filter 實測沒生效（Lv2 起非整數 scale 會糊成一片），
	# 在場景根明講，子節點（雞、窩、蛋、硬幣、獎品卡）預設繼承。
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # style-test：平滑風格用線性取樣（像素版是 NEAREST）
	if get_tree().current_scene == self:   # 音效（Sfx.gd）：測試、預告片錄製是腳本自己生 Main，不是主場景 → 不出聲
		var sfx := Sfx.new()
		sfx.cfg = cfg
		add_child(sfx)
	hen.setup(cfg)
	if cfg.dna_seed == "":   # Shiny roll (PetDna): the player's seed is made once. A first-run player has no window.json yet
		cfg.dna_seed = PetDna.new_seed()   # (the agent picker writes it, seed included); everyone else gets it saved now
		if FileAccess.file_exists(cfg.window_path):
			cfg.save_window()
	PetDna.force_shiny = cfg.force_shiny
	_fx = JuiceFx.new()
	_fx.z_index = 4   # 帽子、墨鏡、獎品卡（z 3）與窩前緣（z 1）之上：慶祝的星星、彩紙畫在卡片前面
	world.add_child(_fx)
	_fx.setup(hen.texture_for)
	hen.fx = _fx
	hen.think_veto = _reveal_alive   # 獎品卡在她頭上的時候，想事情的泡泡先藏起來

	nest.centered = false
	nest.offset = Vector2(-64, -64) * Hen.K  # position = 窩底中心（128×64 原生）
	nest.scale = Vector2.ONE * NEST_SCALE / Hen.K
	nest_front.centered = false
	_nest_morph = NestMorph.new(nest, nest_front, NEST_FRONT_Y)
	_apply_nest_textures()
	nest_front.scale = nest.scale
	nest_front.position = nest.position
	nest_front.z_index = 1   # 蛋與坐窩的雞都畫在前緣草堆後面
	_nest_deco = Sprite2D.new()
	_nest_deco.centered = false
	_nest_deco.visible = false
	nest_front.add_child(_nest_deco)   # 跟著前緣草堆的座標與縮放：子節點座標 = 窩圖 px
	hen.egg_lift = EGG_TOP_UNITS * EGG_SCALE + NEST_SEAT_DY - EGG_PERCH_OVERLAP   # 蛋尖在窩座上方的高度 − 蓋住的一點
	hen.set_home(nest.position + Vector2(NEST_SEAT_DX, -NEST_HOLLOW_DY + NEST_SEAT_DY))   # 雞常駐窩座
	_last_open_pos = nest.position + Vector2(0, -NEST_HOLLOW_DY)

	# 兩種事件來源訊號同名同參數，只接啟用的那個
	source = tailer if cfg.use_tailer else engine
	if not cfg.use_tailer:   # 真的在玩（內建引擎）才把「今天吃掉多少」寫檔；tail 模式（測試、錄影）只記在記憶體
		DailyBurn.open(AppConfig.data_dir().path_join("daily_burn.json"))
		PetBond.open(AppConfig.data_dir().path_join("pet_bonds.json"))   # friendship hearts per pet (same rule: only real play is saved)
	source.snapshot.connect(_on_snapshot)
	source.tick.connect(_on_engine_tick)   # 回覆落地：想事情的泡泡換燈泡／噗，硬幣等噗完（要接在 count 前面，tick 本來就先發）
	source.count.connect(_on_engine_count)
	source.fatness.connect(_on_fatness)
	source.deflate.connect(_on_deflate)
	source.egg.connect(hen.on_egg)
	source.egg.connect(_set_timer_paused.bind(true))
	source.egg_opened.connect(_on_egg_opened)
	source.item_granted.connect(_on_item_granted)
	source.craft_failed.connect(_on_craft_failed)
	source.claude_state.connect(_on_engine_state)   # Claude 在忙 → 雞想事情（2026-10-18 David）、做完了叫一聲（2026-11-27）
	_chicks = Chicks.new()
	_chicks.name = "Chicks"
	_chicks.home = nest.position
	_chicks.z_index = 2   # 窩前緣（z 1）前面，同鬧鐘
	world.add_child(_chicks)
	source.subagents.connect(_on_engine_subagents)   # 子 agent 一個一隻小夥伴跑進窩邊
	if source.has_signal("sessions_changed"):
		source.sessions_changed.connect(_on_engine_sessions)   # 同時開好幾個 session：頭上「N× 大餐！」
	var chicks := AppConfig.flag_value("--chicks=")
	if chicks != "" and AppConfig.allow_dev_flag():   # 開發：直接看 N 隻小夥伴（不用真的開子 agent）
		_chicks.set_count(int(chicks))
	hen.egg_laid.connect(_spawn_egg.bind(true))
	hen.queue.bite.connect(_on_bite)
	hen.deflated.connect(_on_deflated)
	hen.state_changed.connect(_on_hen_state)
	_build_counter()
	_build_dashboard()

	# Windows：改視窗大小後、畫出第一幀前，螢幕上會閃一個半透明灰框（2026-11-18 Steam 版實測）。
	# 先移到畫面外再改大小，畫完第一幀才搬到右下角（搬移不會閃）。
	var screen := DisplayServer.window_get_current_screen()
	UiScale.override = cfg.ui_scale
	_owns_scale = get_tree().current_scene == self or cfg.ui_scale > 0.0   # 審圖腳本（nap_shot 之類）明講 --ui-scale 也照用
	if _owns_scale:
		_ui = UiScale.for_screen(screen)
		_ui_screen = screen
		print("[main] 介面顯示比例 %.2f（螢幕 %d）" % [_ui, screen])
	_parked = OS.get_name() == "Windows"
	if _parked:
		DisplayServer.window_set_position(Vector2i(-20000, -20000))
	_apply_zoom(cfg.zoom)
	if _parked:
		_place_window_after_first_frame(screen)
	else:
		_place_window_bottom_right(screen)
		Onboard.mark("window")
	_pass.start(AppConfig.repo_root(), get_window())
	get_window().size_changed.connect(_pass.reapply)   # 改視窗大小後 ex-style 可能被洗掉，重送一次
	_update_passthrough()
	_fps_live = _fps_wanted()
	status_label.visible = false
	if cfg.use_tailer:
		tailer.offline.connect(_on_offline)
		tailer.online.connect(_on_online)
		tailer.schema_mismatch.connect(_on_schema_mismatch)
		tailer.outfit_changed.connect(_on_outfit_event)
		tailer.craft_demo.connect(_on_craft_demo)
		print("[main] tail events: %s  heartbeat: %.0fs  eat: %.1fs  burst: %.1fs" % [
			cfg.events_path, cfg.heartbeat_sec, cfg.eat_base_sec, cfg.burst_drain_sec])
		tailer.start(cfg.events_path, cfg.heartbeat_sec, cfg.from_start, AppConfig.repo_root())
	else:
		engine.failed.connect(_on_engine_failed)
		engine.otel_error.connect(_on_otel_error)
		engine.timer.connect(_on_timer)
		if not _steam_boot.is_empty():
			_steam_link = _boot_steam()
		if cfg.use_steam():
			_steam = _steam_link
			engine.steam = _steam
			engine.drop_status.connect(_on_drop_status)
			engine.inventory_changed.connect(_on_inventory_changed)
			engine.egg_revoked.connect(_on_egg_revoked)
		print("[main] built-in engine  watch: %s  eat: %.1fs  burst: %.1fs" % [
			TokenEngine.claude_projects_dir(), cfg.eat_base_sec, cfg.burst_drain_sec])
		engine.strict_privacy = cfg.strict_privacy   # Strict Privacy Mode: tokens from local OTel only (docs/PRIVACY.md)
		engine.pet_only = cfg.pet_only   # Pet-Only Mode: no AI agent folder is read, clicks feed the pet
		engine.otel_port = cfg.otel_port
		engine.start(AppConfig.data_dir(), cfg.reset, AppConfig.bundle_dir())
		if cfg.reads_agents() and DirAccess.dir_exists_absolute(TokenEngine.claude_dir()):
			Onboard.mark("claude")
		if _steam != null and cfg.steam_grant != "":
			_steam.dev_grant(cfg.steam_grant)
	_assign_experiments(_steam_link.api() if _steam_link != null else null)
	_auto = AutoContinue.new()
	_auto.setup(cfg, null if cfg.use_tailer else engine.claude, AppConfig.data_dir())
	add_child(_auto)
	_auto.nap_changed.connect(_on_auto_nap)
	_auto.note.connect(_set_auto_status)
	_usage_snap = _load_usage_snap()   # 要在 _sync_session 之前：第一筆 % 進來時跟它比
	_picking = _picker_wanted() or _starter_wanted()
	_pick_screen = screen
	_refresh_accounts()   # 要在 _sync_session 之前：主視窗那隻不跟 Claude（_alt）就不開 Claude 的 SessionUsage（不白打端點）
	_sync_session()
	if _picker_wanted():
		_open_picker(screen)
	elif _picking and not _open_starter():   # agents were picked on an earlier launch that quit before the starter pet: only step 2
		_finish_picking()
	if cfg.fake_reset_days > 0.0:   # --fake-reset：預覽用的假券（本機紀錄、清單都不看）：照 David 帳號 11-20 實測的兩張
		var end := Time.get_unix_time_from_system() + cfg.fake_reset_days * 86400.0
		var fable := Time.get_unix_time_from_system() + 109.0 * 86400.0
		_set_ticket(ResetTicket.combine([{"id": "fake-full", "kind": "full", "count": 1, "ends_at": end, "needs_limit": false},
			{"id": "fake-fable", "kind": "fable", "count": 1, "ends_at": fable, "needs_limit": false}], "fake"))
	elif not cfg.strict_privacy:   # Strict Privacy Mode: no reset tickets (they pair offers with ~/.claude.json)
		_feed = ResetFeed.new()
		add_child(_feed)
		_feed.offers_changed.connect(_on_offers)
		_feed.start(AppConfig.data_dir().path_join("reset_offers_cache.json"), AppConfig.bundle_dir().path_join("reset_offers.json"))
		_refresh_ticket(true)
	if (cfg.session_usage and not cfg.pet_only) or cfg.bedtime:
		_begin_session_wait()
	_apply_equipment()   # 上次裝備的皮膚／吃法／窩飾在第一個事件前就套好
	_update_new_dot()
	if cfg.open_panel and not _parked:   # 停在畫面外的話等搬到右下角再開（_place_window_after_first_frame）
		_open_dashboard.call_deferred()
	if cfg.screenshot_path != "":
		get_tree().create_timer(cfg.screenshot_sec).timeout.connect(_save_screenshot)


## 同時只開一份（SingleCopy.gd；2026-12-04 David 的「改大小後 Codex 那隻變兩隻」= 開了兩份）。正式版、開發期一般的開法才管
## （AppConfig.plain_launch；測試、預覽、截圖照開、也不佔位）。已經有一份在跑：叫它出來，這份什麼都不開就結束（回 true）。
func _second_copy() -> bool:
	if get_tree().current_scene != self or not AppConfig.plain_launch():
		return false
	_single = SingleCopy.new()
	match _single.claim():
		SingleCopy.OWNER:
			_single.show_requested.connect(_on_second_copy)
			return false
		SingleCopy.OTHER_COPY:
			print("[single] 已經有一份在跑：叫她出來，這份結束")
			_single = null
			DisplayServer.window_set_position(Vector2i(-20000, -20000))   # 結束前那一幀別在畫面上閃
			process_mode = Node.PROCESS_MODE_DISABLED   # 什麼都還沒建：這一幀的 _process（雞、底欄）別跑
			get_tree().quit()
			return true
	print("[single] port %d 被別的程式佔了：不擋第二份" % SingleCopy.PORT)
	_single = null
	return false


## 玩家又開了一次遊戲（多半是找不到她）：會議模式提早結束、視窗不在任何螢幕上就搬回右下角、拉到最上面、跳一下叫一聲。
func _on_second_copy() -> void:
	print("[single] 又開了一次：叫她出來")
	_end_meeting()
	var rect := Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size())
	var seen := false
	for s in DisplayServer.get_screen_count():
		seen = seen or DisplayServer.screen_get_usable_rect(s).intersects(rect)
	if not seen and not _parked:
		_place_window_bottom_right(DisplayServer.get_primary_screen())
	_pass.raise_window()
	_restack_coops(true)   # 其他的雞也拉上來，照左右疊（右邊的在上面）
	hen.hop()
	Sfx.play("cluck")
	if _picker != null:   # 第一次開的「你用哪幾個 AI？」還開著：拉到最上面（主視窗還停在畫面外）
		_picker.grab_focus()
	if _starter != null:
		_starter.grab_focus()


## 除錯：把視窗實際渲染結果存成 PNG（透明背景保留）再結束。
func _save_screenshot() -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(cfg.screenshot_path)
	print("[screenshot] %s" % cfg.screenshot_path)
	_quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_quit()


func _exit_tree() -> void:
	_end_walk()
	_pass.stop()   # --quit-after 或 Esc 以外的結束路徑也要收掉小幫手
	if _single != null:
		_single.stop()


func _quit() -> void:
	if not _usage_snap.is_empty():
		_save_usage_snap()   # 下次開遊戲比對：關著的時候有沒有用免費重置券
	engine.stop()
	DailyBurn.flush()
	PetBond.flush()
	Telemetry.flush(true)   # whatever waited on the 30 s debounce goes to Steam before it shuts down
	Telemetry.bind(null)
	if _steam_link != null:
		_steam_link.shutdown()
	get_tree().quit()


## DRM guard said quit (SteamItems.relaunch_through_steam): nothing is built yet; leave without a frame on screen
## (same as a second copy: _second_copy).
func _leave_at_once() -> void:
	DisplayServer.window_set_position(Vector2i(-20000, -20000))
	process_mode = Node.PROCESS_MODE_DISABLED
	get_tree().quit()


## Steam 模式（2026-11-18，DESIGN §07）：啟動 Steam、交給引擎。Steam 沒開、沒裝 GodotSteam 也照樣建（available = false）：
## 引擎照樣是 Steam 模式，只是不生新蛋、不能合成（狀態列說要開著 Steam），收藏頁照舊看得到上次同步的快取。
## 2026-12-18: Steam itself starts at the top of _ready (_steam_boot: SaveSeal needs the Steam ID before any save is read);
## this builds the node that pumps its callbacks. The Demo gets one too (stats, A/B, overlay) but never attaches a catalog.
func _boot_steam() -> SteamItems:
	var s := SteamItems.new()
	s.name = "SteamItems"
	s.setup(_steam_boot.get("steam"), String(_steam_boot.get("reason", "")))
	add_child(s)
	return s


## This player's variant of each experiment, handed to whoever shows it. Steam ID when Steam is up, else the Shiny seed
## (dev runs: --ab=exp:variant forces one).
func _assign_experiments(steam) -> void:
	var key := AbTest.user_key(steam, cfg.dna_seed)
	var v := AbTest.variant(AbTest.EXP_WISHLIST_CTA, key, cfg.ab_force)
	print("[ab] %s = %s" % [AbTest.EXP_WISHLIST_CTA, v])
	if _dash != null:
		_dash.set_wishlist_variant(v)


func _process(_delta: float) -> void:
	if _single != null:
		_single.poll()   # 第二份開起來在敲門
	# 底欄要跟著視窗尺寸／鳥巢位置走（縮放、拖曳都會變）；回放模式沒建計數器也沒視窗
	if _usage_bar == null:
		return
	if _meeting_until > 0.0 and Time.get_unix_time_from_system() >= _meeting_until:
		_end_meeting()   # 會議模式時間到：自己回來
	_follow_screen_scale()
	_update_passthrough()
	_update_fps(_delta)
	_keep_card_on_top(_delta)
	_tip_tick()
	_hungry_tick()
	_place_bar()
	_check_line()
	_order_frame(_delta)
	_place_session_wait()
	_place_nap()
	_accounts_sec += _delta
	if _accounts_sec >= ACCOUNTS_RESCAN_SEC:   # 新登入的帳號（多一個 .claude-* 資料夾）不用重開遊戲就多一隻雞
		_accounts_sec = 0.0
		_refresh_accounts()
	_update_timer_label()
	_update_session_label()
	_update_weekly_labels()
	_ticket_tick()
	_agent_feast.update(_feast_now())   # 大餐：session 變少撐滿 5 秒才降級／收牌子


# ---------------------------------------------------------------- counter / floats

## 浮字容器、底欄與氣泡（視窗座標、固定像素大小，不隨 World 縮放）。
func _build_counter() -> void:
	_floats = Node2D.new()
	world.add_child(_floats)
	_combo = ComboCounter.new()
	_combo.z_index = 5   # 特效層（z 4）之上：里程碑的星星在字後面
	world.add_child(_combo)
	_combo.setup(hen, cfg)
	_combo.book = _book()
	_combo.milestone.connect(func(_n: int, _tier: int, pitch: float) -> void: Sfx.play("combo_ding", pitch))   # 連吃里程碑「叮」（一個比一個高）
	_feast_badge = FeastBadge.new()
	_feast_badge.z_index = 5   # 同連吃：特效層（z 4）之上
	world.add_child(_feast_badge)
	_feast_badge.setup(hen, cfg, _combo)
	_agent_feast.started.connect(_feast_badge.show_count)
	_agent_feast.changed.connect(func(n: int, _prev: int) -> void: _feast_badge.show_count(n))
	_agent_feast.ended.connect(_on_feast_ended)
	_build_bar()
	_build_tip()
	_quips = PetQuips.new()
	add_child(_quips)
	_quips.setup(hen, cfg, world, _win_size, _bar_style(Color(1.0, 1.0, 1.0), 10.0), _bar_label(PetQuips.FONT_SIZE))
	_combo.milestone.connect(func(n: int, _tier: int, _pitch: float) -> void: _quips.on_combo(n))
	_agent_feast.started.connect(func(_n: int) -> void: _quips.say("feast"))
	_float_settings = PrizeArt.make_settings(FLOAT_FONT, Color.WHITE, 8)
	_z_settings = PrizeArt.make_settings(24, Color.WHITE, 6)
	_nap_z = Timer.new()
	_nap_z.wait_time = BED_Z_SEC
	_nap_z.timeout.connect(_float_nap_z)
	add_child(_nap_z)
	_on_timer(0.0, cfg.interval_sec, false)
	_update_timer_label()


## Bongo Cat 式底欄：淺灰圓角計數格 + ≡ 按鈕（同色同高、HBox 並排），擺在視窗底部那條固定區域、對鳥巢置中。
## 計數格（UsageBar）：引擎計數時只有字；session % 時是 RPG 血條，填色跨過肥度分界才叫雞變胖（_on_bar_level）。
## 計數格那一欄是 VBox：勾了的 weekly 細條疊在它正下方、同寬（容器自己排，穿透矩形也跟著 _bar 走）。
## 2026-12-06 Compact Coop E：Weekly／Fable 從 24 px 的「Weekly: 42%」小血條改成 5 px 細條（UsageBar.compact_stripe，Weekly 藍、Fable 紫、
## 80% 起變紅，填色、殘影、反光照舊），間隔 BAR_STRIPE_SEP；數字在滑過計數格或細條跳出來的氣泡裡。
func _build_bar() -> void:
	_bar = HBoxContainer.new()
	_bar.add_theme_constant_override("separation", BAR_SEP)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar)
	_usage_bar = UsageBar.new()
	_usage_bar.cfg = cfg
	_usage_bar.custom_minimum_size = Vector2(BAR_BOX_W, BAR_H)
	_usage_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_usage_bar.gui_input.connect(_on_count_box_input)
	_usage_bar.level_reached.connect(_on_bar_level)
	_usage_bar.set_agent_badge("claude", "Claude")
	_usage_bar.set_text("0")
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", BAR_STRIPE_SEP)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_usage_bar)
	_bar.add_child(column)
	var btn := Button.new()
	btn.text = "≡"
	btn.add_theme_font_size_override("font_size", 18)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(state, BAR_INK)   # 四態同色：只有底色會變
	btn.add_theme_stylebox_override("normal", _bar_style(BAR_BG, 0.0))
	btn.add_theme_stylebox_override("hover", _bar_style(Color(0.86, 0.86, 0.86), 0.0))
	btn.add_theme_stylebox_override("pressed", _bar_style(Color(0.78, 0.78, 0.78), 0.0))
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.custom_minimum_size = Vector2(BAR_H, BAR_H)
	btn.size = Vector2(BAR_H, BAR_H)
	btn.pivot_offset = Vector2(BAR_H, BAR_H) / 2.0
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(_toggle_dashboard)
	_menu_holder = Control.new()
	_menu_holder.custom_minimum_size = Vector2(BAR_H, BAR_H)
	_menu_holder.size_flags_vertical = Control.SIZE_SHRINK_BEGIN   # 左欄多了 weekly 小格也不跟著拉高
	_menu_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_holder.add_child(btn)
	_bar.add_child(_menu_holder)
	_menu_btn = btn
	_new_dot = PrizeArt.make_swatch(Color("#E5483B"), Color.WHITE, Vector2(11.0, 11.0), 6, 2)
	_new_dot.position = Vector2(BAR_H - 8.0, -3.0)
	_new_dot.visible = false
	btn.add_child(_new_dot)   # 掛在 ≡ 上：≡ 彈的時候一起彈
	# weekly 細條也是 UsageBar（2026-10-20 David：juice 一下）：讀到之前是空的深槽，讀到就跟 session 血條一樣填上來
	for i in SessionUsage.WEEKLY_KEYS.size():
		var key: String = SessionUsage.WEEKLY_KEYS[i]
		var box := UsageBar.new()
		box.cfg = cfg
		box.moment = "weekly_bar"
		box.key = key
		box.title = WEEKLY_NAMES[key]
		box.tiers = UsageBar.WEEKLY_TIERS
		box.compact_stripe = true   # 5 px 細條（Compact Coop E）
		box.intro_delay = UsageBar.INTRO_DELAY * (i + 2)   # 起床：session、Weekly、Fable 由上往下一條接一條填
		box.custom_minimum_size = Vector2(BAR_BOX_W, UsageBar.STRIPE_H)
		box.mouse_filter = Control.MOUSE_FILTER_STOP   # 點 weekly 細條也能釘住氣泡（David）
		box.gui_input.connect(_on_count_box_input)
		box.visible = _box_on(key)
		box.set_text("%s: …" % WEEKLY_NAMES[key])
		column.add_child(box)
		_weekly[key] = {"box": box, "tip": null, "resets_at": 0.0, "shown": -2}


## 視窗底部為底欄多留的一條（不縮放）：跟著 BAR_H 走，每勾一個 weekly 再多一條細條。
func _bar_strip() -> int:
	var h := BAR_H + BAR_MARGIN + BAR_BOTTOM_MARGIN
	for key in SessionUsage.WEEKLY_KEYS:
		if _box_on(key):
			h += UsageBar.STRIPE_H + BAR_STRIPE_SEP
	return int(h)


## 視窗底部真的留多高：整排（主視窗＋其他帳號的雞）最高的那條。每個視窗都留一樣高、血條從那條的上緣擺起，
## 所以不管誰有幾條細條、字多長、顯示比例多少，血條跟細條都在同一條線上（2026-12-14 David：「The bars should be aligned」）。
func _line_strip() -> int:
	var h := _bar_strip()
	for c: CoopHen in _coops:
		h = maxi(h, c._bar_strip())
	return h


## 那格 weekly 小格要不要出來：跟預設的 Claude 時照設定頁的勾；跟別家時（_alt）那家兩個額度都有、設定頁那家的 Weekly 開關開著
## 才出 Weekly 那格（同 CoopHen；AppConfig.weekly_enabled），Fable 那格不出。
func _box_on(key: String) -> bool:
	if _alt != null:
		return key == SessionUsage.WEEKLY_ALL and not _alt_weekly.is_empty() and cfg.weekly_enabled(String(_main_acct.get("service", "")))
	return bool(cfg.weekly.get(key, false)) and not cfg.pet_only


## 照 _box_on 把 weekly 小格、氣泡裡那排收起來或放出來，視窗底部那條跟著變高變矮（右下角不動）。
func _apply_weekly_boxes() -> void:
	for key in SessionUsage.WEEKLY_KEYS:
		var on := _box_on(key)
		_weekly[key]["box"].visible = on
		if _weekly[key]["tip"] != null:
			_weekly[key]["tip"].visible = on
	_bar.reset_size()   # 少一格之後縮回最小尺寸（最上層的 Control 不會自己縮）
	_apply_zoom(cfg.zoom)


## 滑過（或點）計數格 → 計數格上方跳出氣泡（Bongo Cat 式 tooltip）：蛋倒數、session 重置倒數、勾了的 Weekly／Fable 的 % 與重置倒數；
## 主視窗那隻跟沒有額度 % 的別家時，session 那排寫這一輪吃了多少 token（_update_session_label）。
func _build_tip() -> void:
	_tip = PanelContainer.new()
	_tip.visible = false
	_tip.z_index = 10   # 兩排之後會疊到鳥巢：畫在雞與窩（NestFront z=1）上面
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.add_theme_stylebox_override("panel", _bar_style(Color(1.0, 1.0, 1.0), 12.0))
	_timer_label = _bar_label(16)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 0)
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(_timer_label)
	_session_label = _bar_label(16)   # session 實驗關著、也不是跟別家時收起來（_update_session_label）
	_session_label.visible = cfg.session_usage
	rows.add_child(_session_label)
	for key in SessionUsage.WEEKLY_KEYS:   # session 重置那排的下面：勾了的 weekly 各一排重置倒數
		var tip := _bar_label(16)
		tip.visible = _box_on(key)
		rows.add_child(tip)
		_weekly[key]["tip"] = tip
	_tip.add_child(rows)
	add_child(_tip)


# ---------------------------------------------------------------- 「別浪費」提醒（2026-12-08 David；HungerNudge）

## 主視窗那隻現在看哪個長額度 {pct, resets_at, minutes}：Claude = 每週（全部模型那格，Fable 不看）；
## 跟別家 = 它的每週／每月（只有長額度的帳號放在 _alt_main）。沒有 = {}。
func _hungry_window() -> Dictionary:
	if not cfg.fake_weekly.is_empty():
		return cfg.fake_weekly
	if _alt != null:
		return _alt_weekly if not _alt_weekly.is_empty() else _alt_main
	var w: Dictionary = _weekly.get(SessionUsage.WEEKLY_ALL, {})
	if not w.has("pct"):
		return {}
	return {"pct": float(w["pct"]), "resets_at": float(w["resets_at"]), "minutes": HungerNudge.WEEK_MIN}


## 每格：告訴雞該不該喊餓（她自己挑對話框／作夢、什麼時候先收起來）；滑鼠在泡泡上就跳那句話（泡泡上方，夾在視窗裡）。
func _hungry_tick() -> void:
	var now := Time.get_unix_time_from_system()
	var w := _hungry_window()
	var bed := Vector2.INF
	if _session_wait != null and _bed != null:
		var br := _bed_rect()
		bed = Vector2(br.get_center().x, br.position.y)
	hen.set_hungry(cfg.hungry_nudge and _meeting_until <= 0.0 and HungerNudge.wants(w, now), bed)
	var r := hen.hungry_rect()
	var over := false
	if r.has_area():
		if hungry_hover_override >= 0:
			over = hungry_hover_override == 1
		else:
			over = r.has_point(world.to_local(_mouse_point()))
	if not over:
		if _hungry_tip != null and _hungry_tip.visible:
			_hungry_tip.visible = false
		return
	if _hungry_tip == null:
		_hungry_tip = PanelContainer.new()
		_hungry_tip.z_index = 11
		_hungry_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hungry_tip.add_theme_stylebox_override("panel", _bar_style(Color(1.0, 1.0, 1.0), 12.0))
		_hungry_label = _bar_label(16)
		_hungry_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		_hungry_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_hungry_tip.add_child(_hungry_label)
		add_child(_hungry_tip)
	var text := HungerNudge.tip_of(w, now)
	if text != _hungry_label.text:
		_hungry_label.text = text
		_hungry_tip.reset_size()
	if not _hungry_tip.visible:
		_hungry_tip.visible = true
		_queue_restack()
	var top := world.to_global(Vector2(r.get_center().x, r.position.y))
	var win := _win_size()
	var s := _hungry_tip.size
	_hungry_tip.position = Vector2(clampf(top.x - s.x / 2.0, 0.0, maxf(win.x - s.x, 0.0)), clampf(top.y - 4.0 - s.y, 0.0, maxf(win.y - s.y, 0.0)))


## 滑鼠移到「餓了」的泡泡上跳的那句（測試看；沒跳 = ""）。
func hungry_tip_text() -> String:
	return _hungry_label.text if _hungry_tip != null and _hungry_tip.visible else ""


## 設定頁「額度快重置時喊餓」開／關：寫 window.json（_hungry_tick 每格看 cfg.hungry_nudge）。
func _on_hungry_toggled(on: bool) -> void:
	cfg.hungry_nudge = on
	cfg.save_window()
	for c in _coops:
		if is_instance_valid(c):
			c.cfg.hungry_nudge = on


## Settings "Pet quips" on / off: saved in window.json (PetQuips reads cfg.quips_enabled; every window shares this cfg).
func _on_quips_toggled(on: bool) -> void:
	cfg.quips_enabled = on
	cfg.save_window()


## The milestone quip bubble of the main window's pet (tests).
func quips() -> PetQuips:
	return _quips


## 底欄與氣泡共用的字：同色、不接滑鼠；centered = 在格子裡水平垂直置中。
func _bar_label(font_size: int, centered := false) -> Label:
	var label := Label.new()
	label.add_theme_color_override("font_color", BAR_INK)
	label.add_theme_font_size_override("font_size", font_size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if centered:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


## 底欄用的無框圓角色塊：PrizeArt.make_style 再補左右內距。
static func _bar_style(bg: Color, side_margin: float) -> StyleBoxFlat:
	var sb := PrizeArt.make_style(bg, Color.TRANSPARENT, 6, 0)
	sb.content_margin_left = side_margin
	sb.content_margin_right = side_margin
	return sb


## 底欄擺在視窗底部那條固定區域、對鳥巢置中（視窗座標，不隨縮放），不出視窗左右邊（bar_extents，旁邊的雞照同一個算法排）；
## 氣泡開著就貼在計數格上方。
func _place_bar() -> void:
	if _bar.size != _bar.get_combined_minimum_size():
		_bar.reset_size()   # 字變短縮回最小尺寸：bar_extents 照最小尺寸算（沒變就不叫：每幀 reset_size 會讓整條重排重畫，2026-12-17 perf-lag-fix）
	var win := _win_size()
	var at := Vector2(world.to_global(nest.position).x - bar_extents().x, win.y - _line_strip() + BAR_MARGIN)
	if not _bar.position.is_equal_approx(at):
		_bar.position = at
	if _tip.visible:
		var box := _usage_bar.get_global_rect()
		_tip.position = Vector2(clampf(box.get_center().x - _tip.size.x / 2.0, 0.0, maxf(win.x - _tip.size.x, 0.0)), box.position.y - 6.0 - _tip.size.y)


## 底欄（計數格＋≡；≡ 右上紅點凸出 NEW_DOT_OUT）從窩中心往左、往右各伸多遠（介面座標）：x = 到左緣、y = 到右緣。
## 對窩置中、不出視窗（同 CoopHen.bar_span）；旁邊的雞照這個排，底欄才不會疊（CoopHen.beside_pos）。
func bar_extents() -> Vector2:
	var w := maxf(_bar.get_combined_minimum_size().x, BAR_BOX_W + BAR_SEP + BAR_H)
	return CoopHen.bar_span(world.to_global(nest.position).x, w, _win_size().x, NEW_DOT_OUT)


## 窩中心的螢幕 x（實際 px）：疊順序照這個排（_restack_coops）。
func nest_screen_x() -> int:
	return DisplayServer.window_get_position().x + roundi(world.to_global(nest.position).x * get_window().content_scale_factor)


## 排在主視窗左邊那隻要的：x = 窩中心離視窗左緣幾 px、y = 窩中心到底欄左緣幾 px（實際 px；CoopHen.beside_pos）。
func line_anchor() -> Vector2:
	var k := get_window().content_scale_factor
	return Vector2(world.to_global(nest.position).x * k, bar_extents().x * k)


## 底欄與氣泡矩形（視窗座標），給穿透判斷。
func _bar_rect() -> Rect2:
	return _bar.get_rect().merge(_tip.get_rect()) if _tip.visible else _bar.get_rect()


## 點計數格或 weekly 細條：釘住氣泡 TIP_SEC 秒（氣泡一律停在計數格上方）；釘著時再點一下收起來。
func _on_count_box_input(event: InputEvent) -> void:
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
		get_viewport().set_input_as_handled()


## 滑過計數格或細條就跳氣泡（2026-12-06 Compact Coop E：細條沒有字），離開 TIP_LINGER_SEC 後收（點過的釘到 TIP_SEC）。
## 看全域游標（同穿透）：穿透開著時視窗收不到滑鼠事件，mouse_entered／exited 靠不住。≡ 不算（滑過 ≡ 不跳）。
func _tip_tick() -> void:
	var now := Time.get_ticks_msec()
	var over := false
	if tip_hover_override >= 0:
		over = tip_hover_override == 1
	else:
		var win_point := _mouse_point()
		over = (_usage_bar.get_parent() as Control).get_global_rect().has_point(win_point) or (_tip.visible and _tip.get_rect().has_point(win_point))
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
		_session_shown = -2   # 打開那刻每排重寫一次
		for key in SessionUsage.WEEKLY_KEYS:
			_weekly[key]["shown"] = -2
		_update_session_label()
		_update_weekly_labels()
		_tip.reset_size()   # 最上層的 Control 不會自己縮：排數／字寬變過就在打開時縮回最小尺寸
	_queue_restack()   # 主視窗不在最右邊時（拖過）：氣泡開著就拉到最上面


static func _make_settings(size: int, color: Color) -> LabelSettings:
	return PrizeArt.make_settings(size, color, 6)


static func _make_label(size: int, color: Color) -> Label:
	var l := Label.new()
	l.label_settings = _make_settings(size, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## Claude 的紀錄（內建引擎／tail 事件檔）→ 雞：主視窗這隻跟預設的 Claude 才餵；跟別家時（_alt）Claude 的硬幣、想事情不算她的。
func _on_engine_tick(sessions: int) -> void:
	if _alt == null:
		hen.on_tick(sessions)
		hen.think_reply(sessions)


func _on_engine_count(n: int, total: int) -> void:
	if _alt == null:
		hen.bond_eat(n * cfg.tokens_per_count)   # friendship: eating tokens together (PetBond, capped per day)
		hen.on_count(n, total)
		_on_count(n, total)


## 大餐（AgentFeast，2026-12-17 David：一隻寵物看自己的 agent 同時開了幾個 session）：主視窗這隻跟預設的 Claude 時聽引擎的
## sessions_changed，跟別家時（_alt）聽那家的；每個 CoopHen 自己有一套（CoopHen._feast）。
func _on_engine_sessions(n: int) -> void:
	if _alt == null:
		_feast_sessions(n)


func _feast_sessions(n: int) -> void:
	_agent_feast.set_sessions(n, _feast_now())


func _on_feast_ended(peak: int, sec: float) -> void:
	if _feast_badge != null:
		_feast_badge.end()
	print("[feast] 大餐結束：最多同時 %d 個 session、%.0f 秒" % [peak, sec])


## AgentFeast 的時鐘：開遊戲到現在幾秒（不怕電腦時間被改）。
static func _feast_now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _on_engine_state(s: String) -> void:
	if _alt == null:
		hen.set_claude_state(s)
		_on_claude_state(s)


func _on_engine_subagents(n: int) -> void:
	if _alt == null and _chicks != null:
		_chicks.set_count(n)


func _on_alt_subagents(n: int) -> void:
	if _chicks != null:
		_chicks.set_count(n)


## 後端一次可能 +很多：只記總數，底欄數字跟著咬的口數一口一口 +1（顯示 = 總數 − 還沒吃的）。
func _on_count(_n: int, total: int) -> void:
	Onboard.mark("coin")
	_count_total = total
	_show_count(hen.queue.size())
	if _session_wait != null and _wake_kind != "" and not cfg.bedtime:
		# 2026-12-04：讀不到 %（用 API key、Claude Code 在 WSL、網路擋掉…）但 Claude 真的在做事：先醒來吃，底欄照計數；% 讀到了再接手（_on_session_usage）。
		# 離線（David 09-27：就一直睡）不會走到這裡：沒網路 Claude 也不會回覆、不會有硬幣。
		print("[session] 還讀不到 session %%（%s），Claude 在做事：先醒來吃硬幣" % _wake_kind)
		_end_session_wait()


func _show_count(remaining: int) -> void:
	if _session_live or _alt != null:
		return   # 實驗：底欄改顯示 session %，計數先藏起來（總數照記，關掉實驗就回來）。跟別家：_show_tokens 管
	if cfg.pet_only:   # Pet-Only Mode: the bar fills with the coins eaten this round (100 clicks = 100% deflate)
		var per := maxi(TokenEngine.PET_DEFLATE_COUNTS, 1)
		var coins := posmod(_count_total - remaining, per)
		_usage_bar.custom_text = UsageBar.format_tokens_short(coins * cfg.tokens_per_count)
		_usage_bar.set_pct(100.0 * coins / per)
		return
	_usage_bar.set_text(str(maxi(_count_total - remaining, 0)))


## 跟沒有額度 % 的別家（Antigravity、用 API key 的 Codex；還沒讀到 %）：血條照這一輪吃了多少 token 填（同 CoopHen._show_tokens：
## 總數一直加、滿 deflate_counts 枚 = 滿、跨過去消風退回去），字「AG · 140k」、Antigravity 天藍。讀到 % 就由 _on_session_usage 接手。
func _show_tokens() -> void:
	if _alt == null or _session_live:
		return
	var n := maxi(cfg.deflate_counts, 1)
	var coins := posmod(_count_total, n)
	_usage_bar.custom_text = CoopHen.token_label(String(_main_acct.get("label", "")), coins * cfg.tokens_per_count)
	_usage_bar.custom_color = CoopHen.token_color(String(_main_acct.get("service", "codex")), int(_main_acct.get("order", 0)))
	_usage_bar.set_pct(100.0 * coins / n)


## 每咬一口飄一個「+1」（Bongo Cat 的計數器）、底欄數字同步 +1；連續跳出時往上錯開。
## 連吃（ComboCounter）第 3 口起跳出來之後，那一批就不飄「+1」（2026-11-09 David：大量時「+1」疊成一柱看不清）。
func _on_bite(_interval: float, remaining: int) -> void:
	_show_count(remaining)
	if _combo != null and _combo.bite():
		_hush_floats()
		return
	var l := Label.new()
	l.text = "+1"
	l.label_settings = _float_settings
	var head := hen.head_point()
	var stagger := float(_floats.get_child_count() % 4) * FLOAT_STAGGER
	l.position = Vector2(head.x - 20.0 + randf_range(-10.0, 10.0), head.y - COUNTER_GAP - 16.0 - stagger)
	_floats.add_child(l)
	l.pivot_offset = l.get_minimum_size() / 2.0   # 蹦出來：從中心 0.6 → 過衝 → 1
	l.scale = Vector2.ONE * 0.6
	l.create_tween().tween_property(l, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var t := create_tween()
	t.tween_property(l, "position:y", l.position.y - FLOAT_RISE, FLOAT_SEC).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(l, "modulate:a", 0.0, FLOAT_SEC).set_delay(FLOAT_SEC * 0.4)
	t.tween_callback(l.queue_free)


## 連吃跳出來了：前兩口還在飄的「+1」很快淡掉（不然會疊在 COMBO 上半秒）。
func _hush_floats() -> void:
	for l in _floats.get_children():
		if l is Label and l.text == "+1" and not l.has_meta("hushed"):
			l.set_meta("hushed", true)
			l.create_tween().tween_property(l, "modulate:a", 0.0, 0.12)


func _on_deflated() -> void:
	if _session_live or _alt != null:
		return   # session 重置的消風：計數是引擎的，不歸零。跟別家：總數照加，_show_count 自己取這一輪
	_count_total = engine.current_count() if cfg.pet_only else 0   # Pet-Only Mode: coins clicked since the 100% belong to the new round
	_show_count(0)


# ---------------------------------------------------------------- egg timer

## 引擎每輪 poll 回報；tail 模式沒有計時器，由 egg / egg_opened / snapshot 只維護暫停與否。
func _on_timer(timer_sec: float, interval_sec: float, paused: bool) -> void:
	_timer_sec = timer_sec
	_timer_interval = interval_sec
	_timer_paused = paused
	_timer_known_msec = Time.get_ticks_msec()


## 只切暫停與否（蛋生了／開了／快照），倒數值沿用上次回報。
func _set_timer_paused(paused: bool) -> void:
	_on_timer(_timer_sec, _timer_interval, paused)


## 兩次 poll 之間本地插值，倒數才會每秒跳；暫停時顯示提示。只在整秒變動時重排。
## Steam 模式：沒連上 Steam 說要開著 Steam；倒數到了、在等 Steam 給的那幾秒說蛋快好了。
func _update_timer_label() -> void:
	var shown := -1
	if not _timer_paused:
		var elapsed := (Time.get_ticks_msec() - _timer_known_msec) / 1000.0
		shown = maxi(int(_timer_interval - (_timer_sec + elapsed)), 0)
	if shown == _timer_shown and _timer_text != "":
		return
	_timer_shown = shown
	var text := ""
	if shown < 0:
		text = Lang.t("窩裡有蛋，點蛋開殼 ⏸")
	elif _drop_status == "offline":
		text = Lang.t("要開著 Steam 才會生蛋")
	elif _drop_status == "due" and shown == 0:
		text = Lang.t("蛋快好了…")
	else:
		text = Lang.t("下一顆蛋 🥚 ") + PyCompat.mmss(shown)
	if text != _timer_text:
		_timer_text = text
		_timer_label.text = text


## Steam 模式的蛋：在等 Steam／沒連上（TokenEngine.drop_status）。底欄那句、合成鈕跟著換。
func _on_drop_status(status: String) -> void:
	_drop_status = status
	_timer_shown = -2
	_timer_text = ""
	_sync_craft_block()


## Steam 同步改了收藏（交易、別台電腦、沒了的卸下）：重畫裝備、紅點、收藏頁。
func _on_inventory_changed() -> void:
	_apply_all_outfits()
	_update_new_dot()
	if _dash != null:
		_dash.refresh()


## 窩裡那顆 Steam 收藏庫裡沒有了（TokenEngine.egg_revoked）：收掉、倒數恢復。
func _on_egg_revoked() -> void:
	_remove_egg()
	_set_timer_paused(false)


# ---------------------------------------------------------------- session usage（實驗）

## 引擎的肥度／消風：session % 接手之後（或還在等第一筆、雞藏著）不再餵給雞（計數與「+1」照舊）。
func _engine_sizes_hen() -> bool:
	return _alt == null and not _session_live and _session_wait == null


func _on_fatness(level: int, progress: float) -> void:
	if _engine_sizes_hen():
		hen.on_fatness(level, progress)


func _on_deflate(deflate_total: int) -> void:
	if _engine_sizes_hen():
		hen.on_deflate(deflate_total)


## 開著 session 實驗：第一筆 % 來之前是待機畫面（2026-09-27 David + Daniel：等待玩家開啟 Claude）——雞藏起來，
## 窩裡換成蓋被子睡覺的雞（hen_bedtime.png，ART_PROMPTS #27；被子蓋住看不出胖瘦）、頭上飄 Z、上方一行提示；
## 免得先照引擎計數變胖、讀到 % 又消風。缺圖就只有提示。
## 沒有逾時（2026-09-27 David）：讀不到（離線、沒登入）就一直等，SessionUsage 自己會重試。
## 2026-12-04（第一次開要零設定）：上方那句照讀不到的原因換（WakeHint：沒裝 Claude Code、沒登入、連不上…，ⓘ 滑過去看怎麼做）；
## 讀不到 % 但硬幣來了（Claude 真的在做事：API key、WSL）就先醒來吃（_on_count）。
func _begin_session_wait() -> void:
	if _session_wait != null:
		return   # 已經在等（開場時主視窗那隻先換成別家，_switch_feed 已經蓋好被子）
	hen.visible = false
	var tex := hen.bedtime_texture()   # 這隻現在是哪個角色就睡哪張（雞 = hen_bedtime.png）
	if tex:
		_bed = Sprite2D.new()
		_bed.centered = false
		_bed.offset = Vector2(-Hen.CELL / 2.0, -BED_BOTTOM)   # 被子底邊（格內第 BED_BOTTOM 列）落在雞的坐點
		_bed.flip_h = true   # 跟雞一樣面向左（圖是面向右畫的）
		_bed.scale = Vector2.ONE * Hen.BASE_SCALE
		_bed.position = hen.position
		_refresh_bed()   # 貼圖 + 羽毛色（好幾隻雞：被子裡的也是這隻的橘；寵物不染）
		hen.add_sibling(_bed)   # 跟雞同一層：窩後、NestFront 前緣草堆前面蓋住被子底邊
		var breath := _bed.create_tween().set_loops()
		breath.tween_property(_bed, "scale:y", Hen.BASE_SCALE * 1.03, BED_BREATH_SEC / 2.0).set_trans(Tween.TRANS_SINE)
		breath.tween_property(_bed, "scale:y", Hen.BASE_SCALE, BED_BREATH_SEC / 2.0).set_trans(Tween.TRANS_SINE)
		_z_timer = Timer.new()
		_z_timer.wait_time = BED_Z_SEC
		_z_timer.timeout.connect(_float_z)
		add_child(_z_timer)
		_z_timer.start()
		_float_z()
	_session_wait = PanelContainer.new()
	_session_wait.z_index = 10
	_session_wait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_session_wait.add_theme_stylebox_override("panel", _bar_style(Color(1.0, 1.0, 1.0), 12.0))
	# 2026-12-04：那句照讀不到的原因換（WakeHint：沒裝、沒登入、連不上…），有說明的帶 ⓘ、滑過去才出說明（_place_session_wait）
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wait_label = _bar_label(13, true)
	_wait_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # WakeHint 已經翻好（後面還有 ⓘ）；換語言時 _show_wake_hint 重寫
	_wait_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_wait_tip = _bar_label(11, true)
	_wait_tip.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_wait_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_wait_tip.add_theme_color_override("font_color", BAR_INK.lightened(0.3))
	_wait_tip.visible = false
	rows.add_child(_wait_label)
	rows.add_child(_wait_tip)
	_session_wait.add_child(rows)
	_show_wake_hint()
	# 2026-12-10：等的時候每幾秒重看一次（跟別家：那家剛裝好、第一次用了，「還沒找到」換成「開 X 叫醒」；Claude 那句靠 SessionUsage.hint 也一樣重寫）
	var recheck := Timer.new()
	recheck.wait_time = WakeHint.AGENT_REFRESH_SEC
	recheck.autostart = true
	recheck.timeout.connect(_show_wake_hint)
	_session_wait.add_child(recheck)
	add_child(_session_wait)
	var pulse := _session_wait.create_tween().set_loops()
	pulse.tween_property(_session_wait, "modulate:a", 0.55, 0.9).set_trans(Tween.TRANS_SINE)
	pulse.tween_property(_session_wait, "modulate:a", 1.0, 0.9).set_trans(Tween.TRANS_SINE)


## 起床：Z 停、被子往下滑進草堆後面並淡出，同時雞（已由 on_snapshot 定好大小）淡入。
func _end_session_wait() -> void:
	if _session_wait == null:
		return
	_session_wait.queue_free()
	_session_wait = null
	_wait_label = null
	_wait_tip = null
	Onboard.mark("awake")
	hen.visible = true
	_show_tokens()   # 跟沒有額度 % 的別家：「AG · 0」、空的天藍血條（同 CoopHen._wake）
	if _z_timer:
		_z_timer.queue_free()
		_z_timer = null
	if _bed:
		var bed := _bed
		_bed = null
		var t := bed.create_tween().set_parallel()
		t.tween_property(bed, "position:y", bed.position.y + BED_WAKE_SLIDE, BED_WAKE_SEC).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_property(bed, "modulate:a", 0.0, BED_WAKE_SEC)
		t.chain().tween_callback(bed.queue_free)
		hen.modulate.a = 0.0
		hen.create_tween().tween_property(hen, "modulate:a", 1.0, BED_WAKE_SEC)


## 被子矩形（World 座標）：擺東西用；滑鼠看 _hold_areas（照被子的外形）。
func _bed_rect() -> Rect2:
	return _bed.get_transform() * _bed.get_rect() if _bed else Rect2()


## 睡覺的雞頭上飄一個 Z（跟「+1」同一種字、同一層），往上往外飄、淡出。
func _float_z() -> void:
	if _bed == null:
		return
	_spawn_z(_bed.position + (BED_Z_FROM - Vector2(Hen.CELL / 2.0, BED_BOTTOM)) * _bed.scale)


## 從 head（World）往上往外飄一個 Z、淡出。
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


## 提示擺在窩（有被子就被子）正上方（視窗座標、不隨縮放）；寬度跟視窗走，窄的時候自動換行。被子跟著雞的坐點（有蛋時被頂高）。
func _place_session_wait() -> void:
	if _session_wait == null:
		return
	if _bed:
		_bed.position = hen.position
	_wait_tip.visible = _wait_hint_at(_mouse_point())   # 滑過提示才出 ⓘ 的說明（介面座標）
	var win := _win_size()
	var w := minf(260.0, win.x - 16.0)
	_session_wait.custom_minimum_size.x = w
	_session_wait.reset_size()
	var top := _nest_rect().position.y
	if _bed:
		top = _bed_rect().position.y - BED_Z_RISE * 0.6   # 留空間給飄上去的 Z
	elif _egg != null:
		top = _egg.hit_rect().position.y   # 窩裡有蛋就擺在蛋尖上方，不蓋住蛋
	top = world.to_global(Vector2(0.0, top)).y
	var x := clampf(world.to_global(nest.position).x - w / 2.0, 0.0, maxf(win.x - w, 0.0))
	_session_wait.position = Vector2(x, maxf(top - 12.0 - _session_wait.size.y, 0.0))


## 這個視窗座標點在待機提示上、而且那句有 ⓘ 說明（要接滑鼠才滑得出說明；沒說明的照舊整片穿透）。
func _wait_hint_at(win_point: Vector2) -> bool:
	return _session_wait != null and _wait_tip.text != "" and _session_wait.get_rect().has_point(win_point)


## SessionUsage 讀不到的原因（2026-12-04）：記著（第一次失敗比待機畫面還早到），待機畫面那句跟著換（同一個原因也重寫：剛裝好 Claude Code 會從「沒找到」變「登入」）。
func _on_session_hint(kind: String) -> void:
	_wake_kind = kind
	_show_wake_hint()


## 待機提示寫成現在的原因（WakeHint）。--bedtime（預覽被子）照舊是預設那句。
func _show_wake_hint() -> void:
	if _wait_label == null:
		return
	if _alt != null:   # 跟別家：「開 Codex 叫醒這隻雞」／還沒裝「還沒找到 Codex：…」（同 CoopHen，WakeHint.agent_line）；WakeHint 那幾種原因是 Claude 的
		_wait_label.text = WakeHint.agent_line(String(_main_acct.get("service", "codex")), String(_main_acct.get("dir", "")))
		_wait_tip.text = ""
		_wait_tip.visible = false
		return
	var kind := "" if cfg.bedtime else WakeHint.kind_for(_wake_kind, TokenEngine.claude_dir())
	_wait_label.text = WakeHint.line(kind)
	_wait_tip.text = WakeHint.tip(kind)
	if _wait_tip.text == "":
		_wait_tip.visible = false


# ---------------------------------------------------------------- 額度用完：雞睡到重置（AutoContinue，2026-11-16）

## 額度用完：先讓血條填到 100%、警報響完（NAP_DELAY_SEC），雞才打個呵欠（yawn）睡著（Hen.set_nap "limit"，斷線那種睡不會互相叫醒）、
## 頭上飄 Z、上方一張提示寫重置時間、窩邊擺鬧鐘（alarm_clock.png）。
## 重置：鬧鐘響（alarm、抖 RING_SEC）、提示收掉、雞醒來咯一聲；消風照舊由 _on_session_usage 演（AutoContinue 接在它前面，雞先醒）。
## 還沒睡著就重置了：什麼都不演。待機畫面（還沒讀到第一筆 %、雞藏著蓋被子）時只記狀態，不擺提示。
func _on_limit_nap(on: bool, until: float, gave_up: bool) -> void:
	_nap_until = until
	_nap_gave_up = gave_up
	if on == _napping:
		_update_nap_text()
		return
	_napping = on
	_nap_seq += 1
	if on:
		print("[nap] 額度用完：%.0f 秒後雞打呵欠、睡到重置" % NAP_DELAY_SEC)
		_order_check.call_deferred()   # 還沒睡著（能走）：先走到左邊再睡，把最右邊留給還在工作的寵物
		var seq := _nap_seq
		get_tree().create_timer(NAP_DELAY_SEC).timeout.connect(func() -> void:
			if seq != _nap_seq:
				return
			# 手上有免費重置券：券繞她飛一圈（「用這張就不用等了」），她照樣打呵欠睡
			if _ticket_mine() and _fly_ticket_around():
				_ticket_next_fly = Time.get_unix_time_from_system() + TICKET_ORBIT_EVERY_SEC
			_fall_asleep_for_limit())
		return
	if not _nap_started:
		return
	_nap_started = false
	print("[nap] 額度重置：鬧鐘響、雞起床")
	_nap_z.stop()
	Sfx.play("alarm")
	var shake := create_tween()
	shake.tween_method(_ring_shake, 0.0, 1.0, RING_SEC)
	shake.tween_callback(_wake_from_nap)


## 鬧鐘響：提示跟鬧鐘左右搖（越搖越小）；鬧鐘從底邊中心搖（像在桌上跳）。
func _ring_shake(k: float) -> void:
	var a := sin(k * TAU * 9.0) * deg_to_rad(5.0) * (1.0 - k)
	if _nap_panel != null:
		_nap_panel.pivot_offset = _nap_panel.size / 2.0
		_nap_panel.rotation = a
	if _clock != null:
		_clock.rotation = a * 2.0   # 從底邊中心左右搖（Gemini 畫的響鈴圖是正的，搖要靠這裡）
		if _clock_ring.size() == 2:   # 兩張響鈴圖（小錘、震動線換邊）輪流換
			_clock.texture = _clock_ring[int(k * RING_SEC / 0.09) % 2]


func _fall_asleep_for_limit() -> void:
	_nap_started = true
	Sfx.play("yawn")
	hen.set_nap("limit", true)
	if _session_wait == null:
		_build_nap_panel()
		_show_clock()
	_nap_z.start()
	_float_nap_z()


func _wake_from_nap() -> void:
	if _napping:
		return   # 響的時候又用完了：繼續睡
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
	_nap_panel.add_theme_stylebox_override("panel", _bar_style(Color(1.0, 1.0, 1.0), 12.0))
	_nap_label = _bar_label(13, true)
	_nap_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_nap_panel.add_child(_nap_label)
	add_child(_nap_panel)
	_update_nap_text()
	_fade_in_nap_panel(_nap_panel)


## 提示剛建好的頭兩幀還沒排好版：第一幀寬度 0（自動換行變成一個字一行，細長一條貼在視窗左上）、第二幀寬度對了高度還沒縮回來，
## 白框會閃一下（2026-11-19 錄 ads/sync_short 時 David 看到）。先全透明，排好了再淡入。
func _fade_in_nap_panel(panel: PanelContainer) -> void:
	panel.modulate.a = 0.0
	for i in NAP_NOTE_LAYOUT_FRAMES:
		await get_tree().process_frame
	if not is_instance_valid(panel) or panel != _nap_panel:
		return   # 還沒排好就醒了（提示已經在淡出、收掉）
	panel.create_tween().tween_property(panel, "modulate:a", 1.0, NAP_NOTE_FADE_SEC)


## 提示那句：claude-auto-retry 放棄了 → 叫玩家自己打；開關開著 → 「Claude 幾點自己接著做」；不然 → 「幾點重置」。
func _update_nap_text() -> void:
	if _nap_label == null:
		return
	var at := AutoContinue.clock_text(_nap_until, Time.get_unix_time_from_system(), Lang.current())
	if _nap_gave_up:
		_nap_label.text = Lang.t("自動繼續放棄了：回 Claude 打 continue")
	elif at == "":
		_nap_label.text = Lang.t("額度用完了，等重置")
	elif cfg.auto_continue and _alt == null:   # 自動繼續只管 Claude
		_nap_label.text = Lang.t("額度用完了 · Claude %s 自己接著做") % at
	else:
		_nap_label.text = Lang.t("額度用完了 · %s 重置") % at
	if _ticket_held():
		_nap_label.text += "\n" + Lang.t("你有免費重置券：點這裡現在就用")
	_sync_nap_mouse()


## 窩邊的鬧鐘（alarm_clock.png 畫好才有；沒圖就只有提示）：底邊中心擺在窩的左前方，跟窩同一種縮放。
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
	_clock.z_index = 2   # 窩前緣（z 1）前面
	world.add_child(_clock)


## 提示擺在睡著的雞頭上（視窗座標、不隨縮放），規則同待機畫面那張（_place_session_wait）。
func _place_nap() -> void:
	if _nap_panel == null:
		return
	var win := _win_size()
	var w := minf(260.0, win.x - 16.0)
	_nap_panel.custom_minimum_size.x = w
	_nap_panel.reset_size()
	var top := world.to_global(Vector2(0.0, hen.hit_rect().position.y - BED_Z_RISE * 0.6)).y
	var x := clampf(world.to_global(nest.position).x - w / 2.0, 0.0, maxf(win.x - w, 0.0))
	_nap_panel.position = Vector2(x, maxf(top - 12.0 - _nap_panel.size.y, 0.0))


## 睡著的雞頭上飄一個 Z（同待機畫面的 _float_z，起點換成雞頭）。雞藏著（待機畫面）就不飄：那邊被子自己會飄。
func _float_nap_z() -> void:
	if not _napping or not hen.visible:
		return
	_spawn_z(hen.head_point() + Vector2(-18.0, 18.0))


# ---------------------------------------------------------------- 免費重置券（ResetTicket.gd；2026-11-20，資料來源 11-22 改成零帳號風險、11-23 改成全自動）

## 重新決定窩裡該有哪張（--fake-reset 預覽時不動）：規則在 ResetTicket.choose——設定頁關掉提醒、第一次開還在選用哪幾個 AI（_picking）、
## 主視窗那隻跟別家（_alt）→ 沒有；Claude Code 的本機紀錄有 → 用它（最準）；不然這台電腦真的有 Claude（_claude_on_machine）才看
## 我們網站上的清單（玩家的方案、扣掉用掉的 cfg.reset_used）。本機紀錄每 TICKET_LOCAL_SEC 看一次 ~/.claude.json 改過沒。
## 不該有券時連「已標記用掉 · 復原」也收掉（2026-12-06 Boss 交接單 4.1：不用 Claude 的玩家什麼都不該看到）。
func _refresh_ticket(force_local := false) -> void:
	if cfg.fake_reset_days > 0.0 or not cfg.reads_agents():   # Strict Privacy Mode / Pet-Only Mode: ~/.claude.json is never read
		return
	var now := Time.get_unix_time_from_system()
	if _claude_here() and (force_local or now >= _ticket_local_next):
		_ticket_local_next = now + TICKET_LOCAL_SEC
		_read_local_ticket(now)
	var t := ResetTicket.choose(cfg.reset_reminders, _picking, not _claude_here(), _claude_on_machine(),
		_ticket_local, _offers, _plan, cfg.reset_used, now)
	if t != _ticket:
		_set_ticket(t)
	if not ResetTicket.allowed(cfg.reset_reminders, _picking, not _claude_here()):
		_hide_undo_note()
		_last_used = {}
	_sync_dash_reset()


## 預設的 Claude 現在有雞嗎：住主視窗（_alt == null），或 % 不是最高、住旁邊的視窗（_claude_side）。
## Claude 專屬的東西（免費重置券、Fable、自動繼續、點「?」）都跟著她那隻（2026-12-09 David：「Claude-only extras should only be on the Claude pet」）。
func _claude_here() -> bool:
	return _alt == null or is_instance_valid(_claude_side)


## Claude 那隻住的視窗：主視窗（self）或 _claude_side（CoopHen）。兩邊都有 world、nest、nest_front、hen、_fx 這幾個同名的東西，券就畫在那裡。
func _tk() -> Node:
	return _claude_side if _alt != null and is_instance_valid(_claude_side) else self


## 那個視窗的大小（介面座標）、看得到的範圍、左上角的螢幕位置、content_scale_factor。
func _tk_win(h: Node) -> Vector2:
	return _win_size() if h == self else Vector2((h as Window).size) / (h as Window).content_scale_factor


func _tk_mouse(h: Node) -> Vector2:
	return _mouse_point() if h == self else (h as CoopHen).mouse_point()


## 券要換視窗住了（主視窗換人跟、Claude 那個視窗要收掉）：畫在舊視窗的券、氣泡、「復原」馬上收，_sync_coops 最後在新的視窗重插。
func _ticket_unhost() -> void:
	if _ticket_fly_tw != null:
		_ticket_fly_tw.kill()
		_ticket_fly_tw = null
	for n in [_ticket_prop, _ticket_tip, _undo_note]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	_ticket_prop = null
	_ticket_grass = null
	_ticket_tip = null
	_ticket_title = null
	_ticket_rows = null
	_ticket_note = null
	_ticket_rows_key = ""
	_ticket_tip_sec = -2
	_undo_note = null
	_ticket_host = null
	_ticket_ui_host = null


## Claude 住旁邊的視窗：她那邊的 SessionUsage（ClaudeSource 自己開的）接給自動繼續、券有沒有用掉、方案、Fable 細條；點「?」、點券也接回來。
func _wire_claude_side(c: CoopHen, prev: Dictionary) -> void:
	_side_prev = prev
	var su: SessionUsage = (c.usage as ClaudeSource)._usage
	if _auto != null:
		su.updated.connect(_auto.on_session)
		su.weekly_updated.connect(_auto.on_weekly)
	su.updated.connect(_on_side_session)
	su.weekly_updated.connect(_on_side_weekly.bind(c))
	su.plan_known.connect(_on_plan)
	c.ask_clicked.connect(_jump_to_waiting)
	c.extra_pressed.connect(_toggle_ticket_tip)
	c.extra_hit = func(p: Vector2) -> bool: return _ticket_host == c and _ticket_at_any(p)
	c.extra_areas = _ticket_areas.bind(c)


func _on_side_session(pct: float, resets_at: float) -> void:
	_check_ticket_used("session", _side_prev.get("session", [-1.0, 0.0]), pct, resets_at)
	_side_prev["session"] = [pct, resets_at]


func _on_side_weekly(key: String, pct: float, resets_at: float, c: CoopHen) -> void:
	_check_ticket_used("weekly_" + key, _side_prev.get("weekly_" + key, [-1.0, 0.0]), pct, resets_at)
	_side_prev["weekly_" + key] = [pct, resets_at]
	if key == SessionUsage.WEEKLY_FABLE and is_instance_valid(c):
		c.set_fable(pct, resets_at)


## AutoContinue 說 Claude 的額度用完／重置：Claude 住主視窗才讓主視窗那隻睡（住旁邊的那隻自己看額度睡，CoopHen._on_limit_nap）。
func _on_auto_nap(on: bool, until: float, gave_up: bool) -> void:
	if _alt == null:
		_on_limit_nap(on, until, gave_up)


## 這台電腦真的有 Claude Code 嗎（第二層的清單只給這種玩家；只用 Codex／Antigravity、或第一次開勾了 Claude 但還沒裝的看不到）：
## 找得到 Claude 的資料夾、有 Claude Code 的 ~/.claude.json、讀到過 Claude 的方案或 session %。
func _claude_on_machine() -> bool:
	return Accounts.found(_accounts, "claude") or FileAccess.file_exists(ResetTicket.claude_config_path()) \
		or _plan != "" or (_alt == null and _session_live)


## 第一層：~/.claude.json 改過才重讀（只取 ResetTicket.read_local 那兩個鍵）。剛看到券用掉了的那一版不信（_ticket_local_muted）。
func _read_local_ticket(now: float) -> void:
	var path := ResetTicket.claude_config_path()
	if not FileAccess.file_exists(path):
		_ticket_local = {}
		return
	var mtime := int(FileAccess.get_modified_time(path))
	if mtime == _ticket_local_mtime:
		return
	_ticket_local_mtime = mtime
	var t := {} if mtime == _ticket_local_muted else ResetTicket.read_local(PyCompat.read_json(path), now)
	if t != _ticket_local:
		print("[ticket] 本機（Claude Code 的 .claude.json）：%s" % ResetTicket.describe(t))
	_ticket_local = t


## 第二層的清單更新了（ResetFeed：啟動時手上那份、之後下載到的）。
func _on_offers(offers: Array) -> void:
	_offers = offers
	_refresh_ticket()


## 玩家的方案（SessionUsage 讀憑證時順便給的）：清單裡有的券只給某些方案。
func _on_plan(plan: String) -> void:
	Onboard.mark("login")
	print("[ticket] 方案：%s" % plan)
	_plan = plan
	_refresh_ticket()


## 設定頁「免費重置券提醒」：存 window.json、窩裡馬上跟著換。
func _on_reset_reminders_toggled(on: bool) -> void:
	cfg.reset_reminders = on
	cfg.save_window()
	print("[ticket] 提醒 %s" % ("開" if on else "關"))
	_refresh_ticket()
	_sync_dash_reset()


## 設定頁「顯示藏起來的券（N）」：還有效的那幾檔不再算用掉（按錯了、或自動判斷錯了）。
func _on_reset_restore() -> void:
	var now := Time.get_unix_time_from_system()
	for o in _offers:
		if now < float(o.ends_at):
			cfg.reset_used.erase(String(o.id))
	cfg.save_window()
	if _ticket_local_muted >= 0:
		_ticket_local_muted = -1
		_ticket_local_mtime = -1   # 本機那份也再讀一次
	print("[ticket] 藏起來的券全部放回來")
	_hide_undo_note()
	_refresh_ticket(true)
	_sync_dash_reset()


## 告訴設定頁：提醒開沒開、有幾張被記成用掉藏起來（> 0 才出現「顯示藏起來的券」）。
func _sync_dash_reset() -> void:
	if _dash != null:
		_dash.set_reset_reminders(cfg.reset_reminders, ResetTicket.hidden_count(_offers, _plan, cfg.reset_used, Time.get_unix_time_from_system()))


## 券用掉了（% 比重置時間早一大截就掉下來、或按了「已經用過了」）：記下用掉的是清單裡哪一檔（cfg.reset_used，下次清單再來也不會再出現）；
## 本機那一版紀錄還寫著有券，先不信，等 Claude Code 再寫檔。grant = 用掉哪一張（{} = ResetTicket.pick_used 照 hint 挑）。
## 每次都跳「已標記用掉 · 復原」8 秒（按錯、判斷錯都救得回來；之後還有設定頁那顆）。
func _ticket_used(why: String, hint := "", grant := {}) -> void:
	if _ticket.is_empty():
		return
	var g: Dictionary = grant if not grant.is_empty() else ResetTicket.pick_used(_ticket, hint)
	print("[ticket] %s：當作用掉了 %s" % [why, String(g.get("id", g.get("kind", "?")))])
	var id := String(g.get("id", ""))
	var src := String(_ticket.get("source", ""))
	_last_used = {"grant": g.duplicate(), "source": src}
	_show_undo_note()
	if src == "fake":
		var rest := (_ticket.get("grants", []) as Array).filter(func(x: Dictionary) -> bool: return String(x.get("id", "")) != id)
		_set_ticket(ResetTicket.combine(rest, "fake"))   # 預覽的假券：拿掉那張就好（測自動清除用）
		return
	if src == "local":
		_ticket_local_muted = _ticket_local_mtime
		_ticket_local = {}
	if id != "":
		cfg.reset_used[id] = int(cfg.reset_used.get(id, 0)) + 1
		cfg.save_window()
	_refresh_ticket()
	_sync_dash_reset()


## 「復原」：剛才那張不算用掉（清單的 reset_used 減回去；本機的再信一次；假券放回去）。
func _undo_used() -> void:
	if _last_used.is_empty():
		return
	var g: Dictionary = _last_used.grant
	var id := String(g.get("id", ""))
	print("[ticket] 復原：%s 不算用掉" % String(g.get("id", g.get("kind", "?"))))
	match String(_last_used.source):
		"fake":
			_set_ticket(ResetTicket.combine((_ticket.get("grants", []) as Array) + [g], "fake"))
		"local":
			_ticket_local_muted = -1
			_ticket_local_mtime = -1
		_:
			if id != "" and cfg.reset_used.has(id):
				cfg.reset_used[id] = int(cfg.reset_used[id]) - 1
				if int(cfg.reset_used[id]) <= 0:
					cfg.reset_used.erase(id)
				cfg.save_window()
	_last_used = {}
	_hide_undo_note()
	_refresh_ticket(true)
	_sync_dash_reset()


## 「已標記用掉 · 復原」的小提示：擺在券的位置左邊（同券的氣泡），TICKET_UNDO_SEC 秒後收。
func _show_undo_note() -> void:
	if _undo_note == null:
		_undo_note = PanelContainer.new()
		_undo_note.z_index = 12
		_undo_note.mouse_filter = Control.MOUSE_FILTER_STOP
		_undo_note.add_theme_stylebox_override("panel", _bar_style(Color(1.0, 1.0, 1.0), 10.0))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var l := _bar_label(13, true)
		l.text = "已標記用掉"
		row.add_child(l)
		var undo := _ticket_button("復原", Color(1.0, 0.86, 0.45), 13)
		undo.pressed.connect(_undo_used)
		row.add_child(undo)
		_undo_note.add_child(row)
		_ticket_ui_host = _tk()
		_ticket_ui_host.add_child(_undo_note)
	_close_ticket_tip()
	_undo_note.visible = true
	_undo_note.reset_size()
	_undo_until_msec = Time.get_ticks_msec() + int(TICKET_UNDO_SEC * 1000.0)
	_place_undo_note()


func _hide_undo_note() -> void:
	if _undo_note != null:
		_undo_note.visible = false


## 每幀：時間到就收（滑鼠在上面不收）；擺在券的位置左邊、跟券同高（券可能已經淡掉了，照它原本的位置）。
func _place_undo_note() -> void:
	if _undo_note == null or not _undo_note.visible:
		return
	var h: Variant = _ticket_ui_host
	if not is_instance_valid(h):
		return
	var mouse := _tk_mouse(h)
	if _undo_note.get_rect().has_point(mouse):
		_undo_until_msec = maxi(_undo_until_msec, Time.get_ticks_msec() + 1500)
	elif Time.get_ticks_msec() >= _undo_until_msec:
		_undo_note.visible = false
		_last_used = {}
		return
	var spot: Vector2 = h.world.to_global(h.nest.position + TICKET_FROM_NEST)
	var win := _tk_win(h)
	var s := _undo_note.size
	_undo_note.position = Vector2(clampf(spot.x - 20.0 - s.x, 0.0, maxf(win.x - s.x, 0.0)), clampf(spot.y - s.y / 2.0, 0.0, maxf(win.y - s.y, 0.0)))


## 這筆 % 跟之前比，看是不是用了券。key = session / weekly_all / weekly_fable；prev = 遊戲開著時上一筆 [pct, resets_at]（[-1, 0] = 沒有）。
## 這次執行的第一筆改跟上次關遊戲前記下的比（usage_snapshot.json：別台電腦、關著遊戲時用的；Gemini 11-23），門檻用 USED_DROP_SLOW。
## 用掉的是哪張：全模型 weekly 掉了 → 全額度券；只有 Fable weekly 掉了 → Fable 券；session → 最快到期那張。
func _check_ticket_used(key: String, prev: Array, pct: float, resets_at: float) -> void:
	var now := Time.get_unix_time_from_system()
	var drop := ResetTicket.USED_DROP_PCT if key == "session" else ResetTicket.USED_DROP_SLOW
	var since := ""
	if not _usage_snap_checked.has(key):
		_usage_snap_checked[key] = true
		var saved = _usage_snap.get(key)
		if saved is Array and saved.size() == 2:
			prev = [float(saved[0]), float(saved[1])]
			drop = ResetTicket.USED_DROP_SLOW
			since = "（跟上次開遊戲時比）"
	if ResetTicket.looks_used(float(prev[0]), float(prev[1]), pct, now, drop):
		var hint: String = {"weekly_all": "full", "weekly_fable": "fable"}.get(key, "")
		_ticket_used("%s %.0f%% → %.0f%%，還沒到重置時間%s" % [key, float(prev[0]), pct, since], hint)
	_usage_snap[key] = [pct, resets_at]
	if now - _usage_snap_saved >= 60.0:
		_save_usage_snap()


## 上次記下的 %（data_dir/usage_snapshot.json）：{key: [pct, resets_at]}。
func _load_usage_snap() -> Dictionary:
	var path := AppConfig.data_dir().path_join("usage_snapshot.json")
	var d = PyCompat.read_json(path) if FileAccess.file_exists(path) else null
	return d if d is Dictionary else {}


func _save_usage_snap() -> void:
	_usage_snap_saved = Time.get_unix_time_from_system()
	var f := FileAccess.open(AppConfig.data_dir().path_join("usage_snapshot.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_usage_snap))
		f.close()


## 換成這張（{} = 沒有）：有 → 窩裡插一張（快到期的話她坐好一下就叼給你看）；沒了（用掉、過期）→ 淡掉、氣泡收起來。睡著時的提示跟著改。
func _set_ticket(t: Dictionary) -> void:
	var had := _ticket_held()
	_ticket = t
	_ticket_tip_sec = -2
	if _ticket_held():
		if not had:
			print("[ticket] 窩裡插一張：%s" % ResetTicket.describe(t))
			_ticket_next_fly = Time.get_unix_time_from_system() + TICKET_ORBIT_FIRST_SEC
		_show_ticket_prop()
	else:
		if had:
			print("[ticket] 券沒了")
		_ticket = {}
		_hide_ticket_prop()
		_close_ticket_tip()
	_update_nap_text()


func _ticket_held() -> bool:
	return ResetTicket.held(_ticket, Time.get_unix_time_from_system())


## 窩裡那張：正式圖 reset_ticket.png（ART_PROMPTS 第十四批）還沒畫好就用 ResetTicket 的替身。冒出來時彈大、閃一下。
## z 3、加在雞後面：畫在雞跟帽子、墨鏡、頸飾前層（z 2–3）前面（2026-12-03 David：券被金鍊子擋住，要在最上層、只輸鳥巢）。
## 窩前緣草堆（z 1）沒辦法再抬高（頸飾、硬幣、鬧鐘都靠它在後面），所以券自己帶一份草堆（_ticket_grass，只畫在券上）：下緣照樣被草蓋住，像插在草裡。
func _show_ticket_prop() -> void:
	if _ticket_prop != null:
		return
	var tex := hen.texture_for("reset_ticket.png", false)
	if tex == null:
		tex = ResetTicket.standin()
	_ticket_body = ResetTicket.body_rect(tex)
	var h: Variant = _tk()
	_ticket_host = h
	_ticket_prop = Sprite2D.new()
	_ticket_prop.texture = tex
	_ticket_prop.position = h.nest.position + TICKET_FROM_NEST
	_ticket_prop.rotation = deg_to_rad(TICKET_TILT_DEG)
	_ticket_prop.scale = Vector2.ONE * TICKET_SCALE * 0.01
	_ticket_prop.z_index = 3
	_ticket_prop.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_ticket_grass = Sprite2D.new()
	var deco := Sprite2D.new()
	deco.centered = false
	_ticket_grass.add_child(deco)
	_ticket_prop.add_child(_ticket_grass)
	h.world.add_child(_ticket_prop)
	_sync_ticket_grass()
	var tw := _ticket_prop.create_tween()
	var prop := _ticket_prop
	tw.tween_method(func(k: float) -> void:
		if is_instance_valid(prop):
			prop.scale = Vector2.ONE * k
			_sync_ticket_grass(), TICKET_SCALE * 0.01, TICKET_SCALE, TICKET_POP_SEC).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if h._fx != null:
		h._fx.sparkles(Rect2(_ticket_prop.position - _ticket_body.size * TICKET_SCALE / 2.0, _ticket_body.size * TICKET_SCALE), 4, 14.0, 0.6)


## 券裡那份草堆跟著窩前緣草堆擺回原位、換成同一張圖（券彈大時每幀叫；換窩飾、換家時也叫）。
func _sync_ticket_grass() -> void:
	if _ticket_prop == null or _ticket_grass == null or not is_instance_valid(_ticket_host):
		return
	var nest_front: Sprite2D = (_ticket_host as Variant).nest_front
	_ticket_grass.texture = nest_front.texture
	_ticket_grass.centered = nest_front.centered
	_ticket_grass.offset = nest_front.offset
	_ticket_grass.region_enabled = nest_front.region_enabled
	_ticket_grass.region_rect = nest_front.region_rect
	_ticket_grass.transform = _ticket_prop.transform.affine_inverse() * nest_front.transform
	var deco: Sprite2D = _ticket_grass.get_child(0)
	deco.visible = _ticket_host == self and _nest_deco.visible   # 窩飾只有主視窗有
	deco.texture = _nest_deco.texture
	deco.offset = _nest_deco.offset
	deco.scale = _nest_deco.scale
	deco.position = _nest_deco.position


func _hide_ticket_prop() -> void:
	if _ticket_prop == null:
		return
	var p := _ticket_prop
	_ticket_prop = null
	_ticket_grass = null
	if _ticket_fly_tw != null:
		_ticket_fly_tw.kill()   # 飛到一半用掉／過期：停在那裡淡掉
		_ticket_fly_tw = null
	var tw := p.create_tween()
	tw.tween_property(p, "modulate:a", 0.0, TICKET_FADE_SEC)
	tw.tween_callback(p.queue_free)


## 券（實際有畫的那塊）在 World 的範圍：點擊、閃光、氣泡位置用。
func _ticket_rect() -> Rect2:
	return _ticket_prop.get_transform() * _ticket_body if _ticket_prop != null else Rect2()


func _ticket_at(p: Vector2) -> bool:
	return _ticket_host == self and _ticket_at_any(p)


## p = 券住的那個視窗的 World 座標（主視窗 _ticket_at、Claude 那個視窗 extra_hit 各自先確認是自己）。
func _ticket_at_any(p: Vector2) -> bool:
	return _ticket_prop != null and _ticket_prop.visible and _ticket_rect().grow(4.0).has_point(p)


## 那個視窗裡券的部分哪幾塊要接滑鼠（視窗座標）：券、券的氣泡、「復原」。
func _ticket_areas(h: Node) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if _ticket_host == h and _ticket_prop != null and _ticket_prop.visible:
		out.append((h.world as Node2D).global_transform * _ticket_rect().grow(4.0))
	if _ticket_ui_host == h:
		for ui: Control in [_ticket_tip, _undo_note]:
			if ui != null and ui.visible:
				out.append(ui.get_rect())
	return out


## 手上有券、而且 Claude 住主視窗（睡著的提示、睡前券繞一圈是主視窗這隻的事）。
func _ticket_mine() -> bool:
	return _ticket_held() and _tk() == self


## 券自己繞她飛一圈再插回窩裡：拔出草 → 往左飛、繞到她後面 → 從右邊繞回前面 → 插回去（ResetTicket.orbit_pose）。
## 軌道左右兩端在她的框（含帽子、尾巴）外面，前後層在那裡才換；視窗放不下就整圈往裡挪，還放不下才縮小。
## 沒有券、已經在飛、氣泡開著、她不在窩裡（氣球帶著飛、演出中、藏著）→ 回 false（晚點再試）。
func _fly_ticket_around() -> bool:
	var h: Variant = _ticket_host
	if not _ticket_held() or _ticket_prop == null or _ticket_fly_tw != null or not is_instance_valid(h) or not h.hen.can_ticket_orbit():
		return false
	if _ticket_tip != null and _ticket_tip.visible:
		return false
	var home: Vector2 = h.nest.position + TICKET_FROM_NEST
	var home_rot := deg_to_rad(TICKET_TILT_DEG)
	var lift := home - Vector2.RIGHT.rotated(home_rot) * _ticket_body.size.x * TICKET_SCALE * TICKET_ORBIT_PULL
	var box: Rect2 = h.hen.visual_box_world()
	var tilt := deg_to_rad(ResetTicket.ORBIT_TILT_DEG)
	var half := _ticket_body.size * TICKET_SCALE / 2.0
	var side := absf(half.x * cos(tilt)) + absf(half.y * sin(tilt))   # 飛的時候券橫向的半寬
	var rx := box.size.x / 2.0 + TICKET_ORBIT_GAP + side
	var c := Vector2(box.get_center().x, box.position.y + box.size.y * TICKET_ORBIT_MID)
	var view: Rect2 = h.world.get_global_transform().affine_inverse() * Rect2(Vector2.ZERO, _tk_win(h))
	var lo := view.position.x + side + 2.0
	var hi := view.end.x - side - 2.0
	rx = minf(rx, (hi - lo) / 2.0)
	c.x = clampf(c.x, lo + rx, hi - rx)
	var r := Vector2(rx, rx * TICKET_ORBIT_FLAT)
	_ticket_fly_tw = _ticket_prop.create_tween()
	_ticket_fly_tw.tween_method(_ticket_fly_step.bind(home, home_rot, lift, c, r), 0.0, 1.0, TICKET_ORBIT_SEC)
	_ticket_fly_tw.tween_callback(_ticket_fly_land)
	Sfx.play("card_fly")
	print("[ticket] 繞她飛一圈（中心 %s、半徑 %s、她的框 %s、視窗 %s）" % [c.round(), r.round(), box, view])
	return true


func _ticket_fly_step(u: float, home: Vector2, home_rot: float, lift: Vector2, c: Vector2, r: Vector2) -> void:
	if _ticket_prop == null:
		return
	var p := ResetTicket.orbit_pose(u, home, home_rot, lift, c, r)
	var depth: float = p.depth
	var face: float = p.face
	face = (1.0 if face >= 0.0 else -1.0) * maxf(absf(face), 0.05)   # 側面也留一條線（縮放 0 算不出反矩陣）
	var shade := 1.0 - TICKET_ORBIT_SHADE * maxf(-depth, 0.0)
	_ticket_prop.position = p.pos
	_ticket_prop.rotation = p.rot
	# 券的貼圖 y 軸（短邊）飛的時候幾乎是畫面的水平方向：縮它 = 券轉成側面
	_ticket_prop.scale = Vector2(1.0, face) * TICKET_SCALE * (1.0 + TICKET_ORBIT_DEPTH * depth)
	_ticket_prop.z_index = 3 if depth >= 0.0 else -1   # 繞到她後面：畫在雞（跟窩）後面
	_ticket_prop.modulate = Color(shade, shade, shade, _ticket_prop.modulate.a)
	_ticket_grass.visible = p.in_grass   # 飛在半空：草堆不蓋它（飛過窩前面也是在草前面）
	if p.in_grass:
		_sync_ticket_grass()


## 插回窩裡：擺回原位、閃一下。
func _ticket_fly_land() -> void:
	_ticket_fly_tw = null
	if _ticket_prop == null or not is_instance_valid(_ticket_host):
		return
	var h: Variant = _ticket_host
	_ticket_prop.position = h.nest.position + TICKET_FROM_NEST
	_ticket_prop.rotation = deg_to_rad(TICKET_TILT_DEG)
	_ticket_prop.scale = Vector2.ONE * TICKET_SCALE
	_ticket_prop.z_index = 3
	_ticket_prop.modulate = Color(1, 1, 1, _ticket_prop.modulate.a)
	_ticket_grass.visible = true
	_sync_ticket_grass()
	if h._fx != null:
		h._fx.sparkles(_ticket_rect(), 3, 12.0, 0.5)


## 每幀：看本機紀錄／手動登記有沒有變、過期就收、氣泡跟著券、每 10 分鐘券繞她飛一圈（她不在窩裡就晚點再試）；快到期或她睡著時券一閃一閃。
func _ticket_tick() -> void:
	var now := Time.get_unix_time_from_system()
	if cfg.fake_reset_days <= 0.0 and now >= _ticket_local_next:
		_refresh_ticket()
	_place_undo_note()   # 最後一張用掉了窩裡就空了：「復原」還是要擺、要收
	if _ticket.is_empty():
		return
	if not ResetTicket.held(_ticket, now):
		_set_ticket({})   # 過期了
		_refresh_ticket()
		return
	_place_ticket_tip()
	if _ticket_prop == null:
		return
	if _ticket_fly_tw == null and now >= _ticket_next_fly:
		_ticket_next_fly = now + (TICKET_ORBIT_EVERY_SEC if _fly_ticket_around() else ResetTicket.RETRY_SEC)
	var urgent := ResetTicket.urgent(_ticket, now)
	var h: Variant = _ticket_host
	if not is_instance_valid(h):
		return
	if (urgent or h._nap_started) and now >= _ticket_next_sparkle and _ticket_fly_tw == null and h._fx != null:
		_ticket_next_sparkle = now + randf_range(TICKET_SPARKLE_SEC.x, TICKET_SPARKLE_SEC.y)
		h._fx.sparkles(_ticket_rect(), 2, 12.0, 0.6)


## 點券（或睡著時點提示）：開／關氣泡。
func _toggle_ticket_tip() -> void:
	if not _ticket_held():
		return
	if _ticket_tip == null or not is_instance_valid(_ticket_tip):
		_build_ticket_tip()
	_ticket_tip.visible = not _ticket_tip.visible
	if _ticket_tip.visible:
		_ticket_tip_sec = -2
		_update_ticket_tip()
		_ticket_tip_until_msec = Time.get_ticks_msec() + int(TICKET_TIP_SEC * 1000.0)
		_place_ticket_tip()


func _close_ticket_tip() -> void:
	if _ticket_tip != null:
		_ticket_tip.visible = false


## 氣泡：「免費全額度重置券 ×1」，下面一張一排（「到期 ⏳ 19d 5h」＋小按鈕「已經用過了」；好幾張就「全額度 · 到期…」「Fable · 到期…」各一排），
## （只有一張、要撞到上限才能用：「撞到額度上限時才能用」），最下面金色按鈕「去 Claude 用掉 →」。
## 「已經用過了」：裝遊戲前就用掉、用的時候 % 本來就很低（看不出來）的人按一下，那一檔就不再出現（Gemini 11-23）。
func _build_ticket_tip() -> void:
	_ticket_tip = PanelContainer.new()
	_ticket_tip.visible = false
	_ticket_tip.z_index = 11   # 睡著的提示（z 10）上面
	_ticket_tip.mouse_filter = Control.MOUSE_FILTER_STOP
	_ticket_tip.add_theme_stylebox_override("panel", _bar_style(Color(1.0, 1.0, 1.0), 12.0))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ticket_title = _bar_label(16, true)
	_ticket_rows = VBoxContainer.new()
	_ticket_rows.add_theme_constant_override("separation", 2)
	_ticket_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ticket_note = _bar_label(13, true)
	var use := _ticket_button("去 Claude 用掉 →", Color(1.0, 0.86, 0.45), 14)
	use.pressed.connect(_use_ticket)
	use.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for n: Control in [_ticket_title, _ticket_rows, _ticket_note, use]:
		col.add_child(n)
	_ticket_tip.add_child(col)
	_ticket_ui_host = _tk()
	_ticket_ui_host.add_child(_ticket_tip)


## 氣泡裡的按鈕：底欄同款圓角色塊（hover／按下深一點），墨色字。
func _ticket_button(text: String, bg: Color, font_size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(state, BAR_INK)
	for look in [["normal", bg], ["hover", bg.darkened(0.06)], ["pressed", bg.darkened(0.14)]]:
		var sb := _bar_style(look[1], 10.0)
		sb.content_margin_top = 3.0
		sb.content_margin_bottom = 3.0
		b.add_theme_stylebox_override(look[0], sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return b


## 氣泡的字：到期倒數整秒變了才重排（語言切換時 _ticket_tip_sec 歸 -2 也會重排）；grant 換了（用掉一張）才重做那幾排。
func _update_ticket_tip() -> void:
	var now := Time.get_unix_time_from_system()
	var sec := int(float(_ticket.get("ends_at", 0.0)) - now)
	if sec == _ticket_tip_sec:
		return
	_ticket_tip_sec = sec
	_ticket_title.text = ResetTicket.title(_ticket)
	var grants: Array = _ticket.get("grants", [])
	var key := ",".join(grants.map(func(g: Dictionary) -> String: return "%s:%s:%d" % [g.get("id", ""), g.get("kind", ""), int(g.get("count", 1))]))
	if key != _ticket_rows_key:
		_ticket_rows_key = key
		for c in _ticket_rows.get_children():
			_ticket_rows.remove_child(c)   # 馬上拿掉：queue_free 要等這一幀結束，下面照 index 填字會填到舊的那幾排
			c.queue_free()
		for g: Dictionary in grants:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 6)
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(_bar_label(13, true))
			var done := _ticket_button("已經用過了", BAR_BG, 11)
			done.pressed.connect(func() -> void: _ticket_used("按了「已經用過了」", "", g))
			row.add_child(done)
			_ticket_rows.add_child(row)
	for i in grants.size():
		var line: Label = _ticket_rows.get_child(i).get_child(0)
		line.text = ResetTicket.grant_line(_ticket, grants[i], now)
		line.visible = line.text != ""
	_ticket_note.text = Lang.t("撞到額度上限時才能用")
	_ticket_note.visible = bool(_ticket.get("needs_limit", false)) and grants.size() <= 1   # 好幾張的時候寫在各自那排
	_ticket_tip.reset_size()


## 氣泡擺在券的左邊、跟券同高（視窗座標；左邊是硬幣跑道、空的，擺上面會蓋住她的臉）；視窗窄（縮放小）時貼著左緣，蓋到券一點點沒關係。
## 時間到就收，滑鼠在氣泡上就先不收（要讓人按得到按鈕）。
func _place_ticket_tip() -> void:
	if _ticket_tip == null or not _ticket_tip.visible:
		return
	var h: Variant = _ticket_ui_host
	if not is_instance_valid(h):
		return
	var mouse := _tk_mouse(h)
	if _ticket_tip.get_rect().has_point(mouse):
		_ticket_tip_until_msec = maxi(_ticket_tip_until_msec, Time.get_ticks_msec() + 1500)
	elif Time.get_ticks_msec() >= _ticket_tip_until_msec:
		_ticket_tip.visible = false
		return
	_update_ticket_tip()
	var r: Rect2 = _ticket_rect() if _ticket_prop != null else Rect2(h.nest.position + TICKET_FROM_NEST, Vector2.ZERO)
	var left: Vector2 = h.world.to_global(Vector2(r.position.x, r.get_center().y))
	var win := _tk_win(h)
	var s := _ticket_tip.size
	_ticket_tip.position = Vector2(clampf(left.x - 8.0 - s.x, 0.0, maxf(win.x - s.x, 0.0)), clampf(left.y - s.y / 2.0, 0.0, maxf(win.y - s.y, 0.0)))


## 「去 Claude 用掉 →」：用系統的瀏覽器打開 claude.ai 的用量頁，玩家自己按 Reset for free（遊戲不替你用）。
## 用了之後 session／weekly % 會提早掉下來，_check_ticket_used 看到就自動當作用掉（看不出來的話玩家按「已經用過了」）。
func _use_ticket() -> void:
	print("[ticket] 打開 %s" % ResetTicket.URL)
	OS.shell_open(ResetTicket.URL)
	_close_ticket_tip()


## 睡著的提示：手上有券才接滑鼠（點它開券的氣泡）；沒有券照舊穿透。
func _sync_nap_mouse() -> void:
	if _nap_panel == null:
		return
	if not _nap_panel.gui_input.is_connected(_on_nap_input):
		_nap_panel.gui_input.connect(_on_nap_input)
	var held := _ticket_mine()
	_nap_panel.mouse_filter = Control.MOUSE_FILTER_STOP if held else Control.MOUSE_FILTER_IGNORE
	_nap_panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if held else Control.CURSOR_ARROW


func _on_nap_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_toggle_ticket_tip()
		get_viewport().set_input_as_handled()


## 官方使用量的輪詢跟著需求開關：session 實驗（config）或 weekly 那兩格（設定頁）任一開著才跑，都沒有就收掉（不白打未公開端點）。
func _sync_session() -> void:
	var want := cfg.reads_agents() and _alt == null and (cfg.session_usage or cfg.any_weekly())   # 主視窗那隻跟別家：Claude 的 % 沒人看，不打
	if want == (_session != null):
		return
	if not want:
		_session.queue_free()
		_session = null
		return
	_session = SessionUsage.new()
	add_child(_session)
	if _auto != null:   # 接在前面：重置那一筆先叫醒睡著的雞（AutoContinue），_on_session_usage 再演消風
		_session.updated.connect(_auto.on_session)
		_session.weekly_updated.connect(_auto.on_weekly)
	if cfg.session_usage:
		_session.updated.connect(_on_session_usage)
	_session.weekly_updated.connect(_on_weekly_usage)
	_session.unavailable.connect(_on_session_unavailable)
	_session.hint.connect(_on_session_hint)
	_session.plan_known.connect(_on_plan)
	_session.start(cfg.session_poll_sec)


## 官方 session % 進來：底欄血條填過去、肥度照 fatness_levels 的 min_ratio 分級。
## 往上：等血條的填色跨過分界（_on_bar_level）才叫雞變胖——雞跟著血條變色那刻長大。往下 = session 重置，立刻演消風（血條同時退回去）。
## 第一筆不是 session 重置（只是從引擎計數換手）：直接定在該級、不演消風，藏著的雞這時才出來；血條從空的填上來。
func _on_session_usage(pct: float, resets_at: float) -> void:
	var first := not _session_live
	if first:
		Onboard.mark("pct")
		print("[session] 接手底欄與肥度：%.0f%%" % pct)
	if _alt == null:   # 免費重置券是 Claude 的：跟別家時（_on_alt_limits 也走這裡）不看
		_check_ticket_used("session", [_session_pct if not first else -1.0, _session_resets_at], pct, resets_at)   # 提早掉下來 = 用了重置券（雞由 AutoContinue 叫醒）
	_session_live = true
	_session_pct = pct
	_session_resets_at = resets_at
	_session_shown = -2
	_usage_bar.clear_custom()   # 跟別家、本來照 token 填（天藍「AG · 140k」）：換回一般的 %，從空的填上來
	_usage_bar.set_pct(pct, first)
	var level := cfg.fatness_level_for(pct / 100.0)
	if first:
		hen.on_snapshot(level, pct / 100.0)
		if not cfg.bedtime:
			_end_session_wait()
		_order_usage(_main_id)
		return
	_order_usage(_main_id)
	if level < hen.level:
		hen.on_deflate(0)
		hen.on_fatness(level, pct / 100.0)


## 血條的填色往上跨過肥度分界：雞變胖到那一級（還在演上一級就排隊，一級一級演）。
func _on_bar_level(lv: int) -> void:
	if _session_live and lv > hen.level:
		hen.on_fatness(lv, _session_pct / 100.0)


## 讀不到：還沒接手就維持原本的計數與肥度；接手過就留著上次的值（下一輪再試）。
func _on_session_unavailable(reason: String) -> void:
	print("[session] 讀不到 session 使用量：%s" % reason)


## 重置倒數的剩餘整秒（-1 = 不知道重置時間）；剛數到 0 就催一次重抓。
func _countdown(resets_at: float, prev: int) -> int:
	if resets_at <= 0.0:
		return -1
	var shown := maxi(int(resets_at - Time.get_unix_time_from_system()), 0)
	if shown == 0 and prev != 0 and _session != null:
		_session.refresh_now()
	return shown


## 「Weekly 重置 ⏳ 3d 17h」：一天以上寫天＋小時，不到一天 h:mm:ss。
static func _reset_text(title: String, sec: int) -> String:
	if sec >= 86400:
		return Lang.t("%s 重置 ⏳ %dd %dh") % [title, sec / 86400, sec % 86400 / 3600]
	return Lang.t("%s 重置 ⏳ %s") % [title, PyCompat.hmmss(sec)]


## 氣泡第二排：session 重置倒數（本地每秒跳）。只在整秒變動時重排。
## 跟沒有額度 % 的別家（還沒讀到 %）：寫這一輪吃了多少 token「Antigravity · 140,000 / 10.0M (14/1000)」（同 CoopHen 的氣泡），吃了就換。
func _update_session_label() -> void:
	if _session_label == null:
		return
	_session_label.visible = (cfg.session_usage and not cfg.pet_only) or _alt != null
	if _alt != null and not _session_live and _session_wait == null:
		_session_label.text = CoopHen.token_detail(String(_main_acct.label), posmod(_count_total, maxi(cfg.deflate_counts, 1)), cfg)
		return
	var shown := _countdown(_session_resets_at, _session_shown)
	if shown == _session_shown:
		return
	_session_shown = shown
	if _alt != null:   # 跟別家：照那家的額度寫「Codex 5h」「Codex weekly」（同 CoopHen 的氣泡）
		var title := CoopHen._window_title(String(_main_acct.label), _alt_main)
		if shown >= 0:
			_session_label.text = _reset_text(title, shown)
		elif _session_live:
			_session_label.text = "%s %d%%" % [title, roundi(_session_pct)]
		else:
			_session_label.text = Lang.t("%s 讀取中…") % String(_main_acct.label)
	elif shown < 0:
		_session_label.text = "Session %d%%" % roundi(_session_pct) if _session_live else Lang.t("Session 讀取中…")
	else:
		_session_label.text = _reset_text("Session", shown)


func _on_weekly_usage(key: String, pct: float, resets_at: float) -> void:
	var w: Dictionary = _weekly[key]
	_check_ticket_used("weekly_" + key, [float(w.get("pct", -1.0)), float(w["resets_at"])], pct, resets_at)   # 提早掉下來 = 用了重置券
	w["pct"] = pct
	w["resets_at"] = resets_at
	w["shown"] = -2
	w["box"].set_pct(pct)   # 第一筆從空的填上來；之後漲了殘影、抖一下，填完反光（重置 = 慢慢退回去）


## 氣泡裡勾了的 weekly 各一排重置倒數，規則同 session 那排。
func _update_weekly_labels() -> void:
	for key in SessionUsage.WEEKLY_KEYS:
		if not _box_on(key):
			continue
		var w: Dictionary = _weekly[key]
		var shown := _countdown(w["resets_at"], w["shown"])
		if shown == w["shown"]:
			continue
		w["shown"] = shown
		var title: String = WEEKLY_NAMES[key] if _alt == null else CoopHen._window_title(String(_main_acct.label), _alt_weekly)   # 「Codex weekly」
		if not w.has("pct"):
			w["tip"].text = Lang.t("%s 讀取中…") % title
			continue
		title = "%s %d%%" % [title, roundi(float(w["pct"]))]   # 細條沒有字（Compact Coop E）：「Weekly 42%」寫在氣泡裡
		w["tip"].text = _reset_text(title, shown) if shown >= 0 else title


## 設定頁勾／取消 weekly 那幾格（Claude 的 Weekly、Fable，Codex、Antigravity 的 Weekly）：主視窗那格與氣泡裡那排、其他雞的細條
## 顯示或收起，視窗底部那條跟著變高變矮（右下角不動），還排在隊伍裡的雞重新貼好；寫 window.json。不用重開遊戲。
func _on_weekly_toggled(key: String, on: bool) -> void:
	if not AppConfig.WEEKLY_JSON.has(key):
		return
	var in_line := _coops_in_line()
	cfg.weekly[key] = on
	_sync_session()
	for c: CoopHen in _coops:
		c.apply_weekly_setting()
	_apply_weekly_boxes()
	_reline_coops(in_line)
	cfg.save_window()


func _on_egg_opened() -> void:
	if _egg != null:
		_last_open_pos = _egg.position   # 緊接著的 item_granted 讓獎品卡從這裡升起
	_remove_egg()
	_set_timer_paused(false)
	Telemetry.record_milestone(Telemetry.EGGS_OPENED)


# ---------------------------------------------------------------- prizes / equipment (M2)

## 拿到獎品（開蛋或合成）：演獎品揭曉（PrizeReveal，掛 World 下、跟著縮放；Juice.PRIZE），卡片飛進 ≡ 收藏。
## 收藏頁看不到的（沒圖：Inventory 照舊自動用上）飛進雞，落地才套用（雞在卡飛進來那刻變樣）。
## 卡上蓋章：第一件「NEW」，重複的「×N」（現在有幾件）。前一張還在演就直接飛走。
func _on_item_granted(item_id: String, _rarity: String, via: String) -> void:
	var prizes: PrizeTable = source.prizes
	var item: Dictionary = prizes.by_id.get(item_id, {})
	if item.is_empty():
		return
	var listable := prizes.has_art(item)
	print("[prize] %s「%s」（%s）→ %s" % [item.rarity, item.name, via, "≡ 收藏" if listable else "直接用上"])
	if _reveal_alive():
		_reveal.dismiss(true)
	var n: int = source.inventory.count_of(item_id)
	_arriving[item_id] = int(_arriving.get(item_id, 0)) + 1
	var stamp := "NEW" if n <= 1 else "×%d" % n
	if PrizeTable.is_pet(item):
		stamp = "NEW" if n <= 1 else ""   # 寵物是解鎖的，不寫件數（2026-12-07；Steam 收藏庫可能有第二隻）
	var job := {}
	if via == "craft":
		job = _craft_job
		_craft_job = {}
		_unlock_dash()   # 按「合成」時鎖上等結果的；_feast 演的話會再鎖上
	if not job.is_empty():
		var p: Dictionary = job.p
		if String(p.get("style", "")) == "feast":
			_raise_over_dashboard()
			if _feast(item, stamp, listable, job.starts, p):
				return
	_start_reveal(item, _last_open_pos, via, stamp, listable)
	_last_open_pos = nest.position + Vector2(0, -NEST_HOLLOW_DY)


## 獎品揭曉（PrizeReveal）：from = 卡片從哪裡出來（World：窩裡的金蛋、合成蛋）；via 給 PrizeReveal（"craft" = 舞台上匯聚光點）。
func _start_reveal(item: Dictionary, from: Vector2, via: String, stamp: String, listable: bool) -> void:
	var reveal := PrizeReveal.new()
	reveal.fx = _fx
	reveal.hen = hen
	reveal.target = _menu_target_world if listable else hen.head_point
	world.add_child(reveal)
	reveal.landed.connect(_on_card_landed.bind(reveal, String(item.id), listable))
	reveal.start(item, source.prizes, from, via, stamp, Juice.preset(cfg, "prize"), hen.texture_for("egg_gold_2.png", false))
	_reveal = reveal
	_card = reveal.card


## 合成 A（Juice.CRAFT，2026-10-18/19 David）：鎖住收藏頁、十件材料浮在合成格上（CraftFlight 透明置頂視窗），排一場母雞的
## 吞下去再生出來（Hen.request_feast）：她張好嘴材料就起飛，每件到嘴咕嚕一下；元氣彈之後生蛋那刻（_on_feast_lay）冒出一顆
## 合成蛋，玩家點開才揭曉。母雞演不了（睡著、待機畫面、沒有切件骨架、上一場還沒演完）或沒有起飛點就回 false：照舊在舞台上揭曉。
func _feast(item: Dictionary, stamp: String, listable: bool, starts: Array, p: Dictionary) -> bool:
	if starts.is_empty() or not hen.can_feast():
		return false
	var prizes: PrizeTable = source.prizes
	var rarity := String(item.rarity)
	_dash.set_locked(true, "合成中…")
	var colors: Array = []
	var input := PrizeReveal._input_color(prizes, rarity)   # 材料那個稀有度（比成品低一級）
	for i in starts.size():
		colors.append(input)
	var flight := CraftFlight.new()
	flight.setup(starts, _beak_screen, hen.beak_dir_world, colors, _fx.texture("fx_sparkle.png"), p,
		DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen()))   # World 只有等比縮放：喙的方向在螢幕上一樣
	add_child(flight)
	flight.show()
	_flight = flight
	if DisplayServer.get_name() != "headless":   # 小幫手照順序拉：母雞（_raise_over_dashboard）先、材料後，材料才在母雞上面
		_flight_hwnd = DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE, flight.get_window_id())
		_pass.raise_window(_flight_hwnd)
	flight.arrived.connect(hen.feast_gulp)
	hen.request_feast(p, rarity, prizes.rarity_color(rarity), flight.launch, _on_feast_lay.bind(item, stamp, listable, p))
	return true


## 母雞的喙尖（螢幕 px）：合成的材料飛進來的地方；每格重問（她咕嚕的時候頭會動）。
func _beak_screen() -> Vector2:
	return _to_screen(world.to_global(hen.beak_world()))


## 合成 A 生蛋 pop 那格（Hen 叫，_at = 她腳底）：跟平常生蛋一模一樣（2026-10-19 David 第五輪）——窩的凹洞裡冒出一顆蛋、「啵」地
## 彈出來、她被頂到蛋上坐著；只是這顆是合成蛋：金蛋的圖、成品稀有度色的光（比一般金蛋亮、大），裡面是剛合成的獎品，
## 玩家點了才破殼（_open_fusion_egg）。不經過後端、不碰生蛋計時；在窩裡的時候平常的蛋時間到了也先不生（Hen.nest_busy）。
## 窩裡已經有蛋（照理按不了合成，平常的蛋剛好在那幾格生出來才會）：放不進去，獎品卡直接從窩那裡揭曉。
func _on_feast_lay(_at: Vector2, item: Dictionary, stamp: String, listable: bool, p: Dictionary) -> void:
	if _egg != null or _fusion_egg != null:
		_start_reveal(item, nest.position + Vector2(0, -NEST_HOLLOW_DY), "egg", stamp, listable)
		return
	var ep := Juice.preset(cfg, "egg")
	ep["glow_alpha"] = p.egg_glow_alpha
	ep["glow_scale"] = float(p.egg_glow_scale)
	ep["glow_core"] = float(p.egg_glow_core)
	ep["aura"] = p.egg_aura
	var e := _new_nest_egg(source.prizes.rarity_color(String(item.rarity)), ep)
	_fusion_egg = e
	_fusion_job = {"item": item, "stamp": stamp, "listable": listable}
	hen.nest_busy = true
	hen.set_lifted(true, true)
	e.pop_in()
	Sfx.play("egg_lay")
	_sync_craft_block()
	if _demo_open_egg:   # 測試（craft_test.ps1 -OpenEggs）：等一下替玩家點開
		_demo_open_egg = false
		get_tree().create_timer(2.5).timeout.connect(func() -> void:
			if is_instance_valid(e) and e == _fusion_egg:
				_open_fusion_egg(e))


## 點合成蛋：跟點金蛋一樣（還有卡在演就先等它飛走）——敲三下、炸開（裂縫透出來的光是成品的稀有度色），殼炸開那下坐在上面的雞
## 被彈起來；破完獎品卡從蛋裡噴出來照常揭曉（_on_fusion_hatched）。不經過事件來源：獎品合成時就決定好、放進收藏庫了。
func _open_fusion_egg(e: Egg) -> void:
	if not e.can_open() or _card_alive():
		return
	if e.juicy():
		e.burst.connect(hen.hop, CONNECT_ONE_SHOT)
	else:
		hen.hop()
	e.hatched.connect(_on_fusion_hatched.bind(e), CONNECT_ONE_SHOT)
	e.hatch(hen.texture_for("egg_hatch_6.png", false))


## 合成蛋破完：拿掉蛋、她坐回窩裡（在等的平常的蛋這時才生），獎品卡從蛋那裡噴出來，照開蛋的揭曉演（光柱、翻面、慶祝、飛進 ≡）。
func _on_fusion_hatched(e: Egg) -> void:
	var job := _fusion_job
	_fusion_job = {}
	var at := e.position
	if e == _fusion_egg:
		_fusion_egg = null
	e.queue_free()
	hen.set_lifted(false)
	hen.nest_freed()
	if _egg_deferred:   # 合成蛋在窩裡時來的快照說有平常的蛋：現在放
		_egg_deferred = false
		_spawn_egg()
	_sync_craft_block()
	if not job.is_empty():
		_start_reveal(job.item, at, "egg", job.stamp, job.listable)


## 這個 World 座標點有沒有點到等人點的合成蛋（破殼中的不算）。
func _fusion_egg_at(p: Vector2) -> bool:
	return _fusion_egg != null and _fusion_egg.can_open() and _fusion_egg.hit_rect().has_point(p)


## 窩裡有蛋（金蛋或合成蛋）就不能合成：合成視窗的按鈕寫「先打開窩裡的蛋」（窩裡最多一顆，合成蛋要生在窩裡）。
## Steam 模式沒連上 Steam 也不能合成（合成在 Steam 那邊算）。
func _sync_craft_block() -> void:
	if _dash == null:
		return
	var block := ""
	if _egg != null or _fusion_egg != null:
		block = "先打開窩裡的蛋"
	elif _steam != null and (not _steam.available or _drop_status == "offline"):
		block = "要開著 Steam 才能合成"
	_dash.set_craft_block(block)


## 合成在演、或卡片在舞台上（揭曉中），而且收藏頁開著：每 0.5 秒把母雞的視窗再拉到最上面一次——玩家點了收藏頁，它會跑到前面
## 把元氣彈、卡片蓋住（合成的卡等人點時一定要看得到）。只在小幫手能不搶焦點地拉時做（Windows）；母雞的視窗除了雞、卡、特效都是
## 透明的，收藏頁照樣點得到。
func _keep_card_on_top(delta: float) -> void:
	if not ((_reveal_alive() or hen.feast_busy()) and _dash.visible and _pass.can_raise_quietly()):
		_raise_left = 0.0
		return
	_raise_left -= delta
	if _raise_left <= 0.0:
		_raise_left = 0.5
		_pass.raise_window()
		if is_instance_valid(_flight):   # 合成的材料還在飛：再把它疊回母雞上面
			_pass.raise_window(_flight_hwnd)


## 合成時收藏頁一定開著、而且開在雞頭正上方（Dashboard.open_at），獎品揭曉的舞台就在它後面（2026-10-18 David：看不到拿到什麼）。
## 母雞的視窗拉到所有置頂視窗最上面、不搶焦點（WinPassthrough.raise_window）；之後點一下收藏頁它就回到前面。
func _raise_over_dashboard() -> void:
	_pass.raise_window()


func _reveal_alive() -> bool:
	return _reveal != null and is_instance_valid(_reveal)


func _card_alive() -> bool:
	return _card != null and is_instance_valid(_card)


## 這個 World 座標點有沒有點到展示中的獎品卡。
func _card_at(p: Vector2) -> bool:
	return _card_alive() and _card.visible and _card.hit_rect().has_point(p)


## 點卡：還沒翻面就馬上翻，翻了就飛走。
func _dismiss_card() -> void:
	if _reveal_alive():
		_reveal.dismiss()


func _on_card_landed(reveal: PrizeReveal, item_id: String, listable: bool) -> void:
	if reveal == _reveal:
		_reveal = null
		_card = null
	var left := int(_arriving.get(item_id, 1)) - 1
	if left > 0:
		_arriving[item_id] = left
	else:
		_arriving.erase(item_id)
	if listable:
		_bump_menu()
	else:
		_apply_equipment()   # 自動用上的（吃法、窩飾）這時才換
	_update_new_dot()
	_dash.refresh()
	_pump_demo()


## ≡ 的中心（World 座標）：獎品卡飛進來的地方。底欄沒建（回放模式）就飛向雞頭。
func _menu_target_world() -> Vector2:
	if _menu_holder == null or not _menu_holder.is_visible_in_tree():
		return hen.head_point()
	return world.to_local(_menu_holder.get_global_rect().get_center())


## 卡片飛進 ≡：≡ 彈一下（1 → 1.35 → 彈性回 1）、冒星星。
func _bump_menu() -> void:
	if _menu_btn == null:
		return
	if _menu_tw:
		_menu_tw.kill()
	_menu_btn.scale = Vector2.ONE
	_menu_tw = create_tween()
	_menu_tw.tween_property(_menu_btn, "scale", Vector2.ONE * 1.35, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_menu_tw.tween_property(_menu_btn, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	if _fx:
		var c := _menu_target_world()
		_fx.sparkles(Rect2(c - Vector2(18.0, 18.0), Vector2(36.0, 36.0)), 8, 14.0, 0.6, 0, false)


## 窩與窩前緣的貼圖：角色包有 nest.png / nest_front.png 就用它的（不住窩的動物，例如小馬的燕麥堆：tools/home_art.py），沒有就用雞的窩。
## 開場跟每次換角色都叫（2026-11-29：以前只在開場設一次，執行中換角色窩不會跟著換）。位置、縮放不動，兩種家同尺寸。
func _apply_nest_textures() -> void:
	NestMorph.apply(nest, nest_front, NestMorph.home_of(hen), NEST_FRONT_Y)   # 沒有前緣圖：從第 NEST_FRONT_Y 列往下整塊再畫一次
	_sync_ticket_grass()   # 券裡那份草堆也換成新的家


## 換位置走到一半：窩壓扁、噗一下變成 home（NestMorph.home_of(走過來那隻)）、彈回來。CoopHen 有同名的一對。
func morph_nest_to(home: Dictionary) -> void:
	_nest_morph.start(home, _fx)


## 往前演 delta 秒（Main 照走路的時鐘每幀叫）。
func step_nest_morph(delta: float) -> void:
	if _nest_morph != null:
		_nest_morph.step(delta)


## 收掉（走完、被打斷）：scale 馬上回原樣、窩換回這個視窗現在這隻真正的家。沒在演就什麼都不做。
func end_nest_morph() -> void:
	if _nest_morph != null and _nest_morph.stop():
		_apply_nest_textures()


## 把收藏庫的裝備套到畫面：吃法（沒裝就回 config 預設）、皮膚（染色 + 金光，2026-09-24 起可另帶一件「招牌配件」：
## skin 的 image + slot，掛法跟同 slot 的配件一樣；該 slot 有明確裝配件時配件優先，皮膚那件只補空位）、
## 配件（帽 / 臉 / 頸：貼圖掛到切件骨架的插槽；item.image 在 accessory_dir 找不到就用程式畫的剪影）、
## 窩飾（nest_deco：image 掛在窩左前緣 NEST_DECO_ANCHOR，沒圖就不畫——2026-09-18 拿掉色塊 placeholder，2026-09-24 接上美術圖）、
## 角色（character，2026-10-09：粉絲角色包換掉整個骨架與蛋；--character 命令列蓋過收藏庫。角色在身上時皮膚不套（Inventory 已互斥，這裡再擋手改的存檔），
## 配件照掛——模板畫的頭跟雞同錨點）。
## show："auto" = 真的換裝了就演（變身或掉下來）；"none" = 只畫。
## 試穿（2026-10-16 David 定、10-17 改）：雞永遠穿著真的那套；收藏頁的選擇 _sel 只畫在收藏頁的小預覽（_look_of → OutfitPreview），
## 按「穿上」存檔之後才在雞身上演變身（雞身上先露出鬼影會讓變身不夠戲劇化）。
func _apply_equipment(show := "auto") -> void:
	var inv: Inventory = source.inventory
	var prizes: PrizeTable = source.prizes
	if inv == null or prizes == null:
		return
	var real: Dictionary = inv.outfit_of(_main_key())   # 主視窗現在跟的那個帳號那一套（2026-12-10：每個帳號各穿各的）
	var eq := real
	hen.set_character(HenLook.char_dir(cfg, prizes, eq))   # 先換角色再掛配件：配件掛在新 rig 上
	hen.set_shiny(PetDna.is_shiny(cfg.dna_seed, String(eq.get("character", ""))))   # a shiny pet glints
	hen.set_bond_pet(String(eq.get("character", "")))   # friendship is kept per pet (PetBond); also today's greeting
	if _chicks != null:
		_chicks.set_character(hen.character_dir())
	_apply_nest_textures()   # 角色包有自己的家（燕麥堆…）就換掉窩；換回雞就換回窩
	_refresh_bed()   # 正在蓋被子睡覺（等 session）：被子裡馬上換成新的這隻
	var char_on := hen.character_dir() != ""
	if _egg != null and not _egg.hatching:
		_egg.texture = hen.texture_for("egg_gold_2.png")   # 窩裡已有蛋：換成這個角色的蛋
	if _fusion_egg != null and not _fusion_egg.hatching:
		_fusion_egg.texture = hen.texture_for("egg_gold_2.png")
	var skin: Dictionary = prizes.by_id.get(String(eq.get("skin", "")), {})
	var outfit := {}
	for slot in PrizeTable.ACCESSORY_SLOTS:
		var acc := _slot_item(eq, skin, slot, char_on, prizes)
		if not acc.is_empty():
			outfit[slot] = String(acc.id)
	if String(real.get("skin", "")) != "" and not char_on:
		outfit["skin"] = String(real.skin)
	var changes := Juice.outfit_diff(_outfit, outfit)
	var will_show := show != "none" and _outfit_known and hen.character_dir() == _outfit_char and not changes.is_empty()
	if will_show and hen.will_transform():
		# 變身要把舊配件化成星屑：換圖之前先複製一份畫著的
		for c in changes:
			if String(c.from) != "" and String(c.slot) in PrizeTable.ACCESSORY_SLOTS and String(_shown.get(String(c.slot), "")) == String(c.from):
				hen.capture_leaving(String(c.slot))
	for slot in PrizeTable.ACCESSORY_SLOTS:
		var drawn := _slot_item(eq, skin, slot, char_on, prizes)
		if drawn.is_empty():
			hen.set_accessory(slot, null)
		else:
			hen.set_accessory(slot, _accessory_texture(slot, drawn), _placement(drawn))
		_shown[slot] = String(drawn.get("id", ""))
	if will_show:
		# 換裝的演出（收藏頁按「穿上」、合成、預告片換裝都走這裡）：跟上次比，啟動那次與換角色不演
		if hen.play_equip(changes) == "transform" and _dash != null:
			_dash.set_locked(true, "變身中…")
	_outfit = outfit
	_outfit_char = hen.character_dir()
	_outfit_known = true
	var eat: Dictionary = prizes.by_id.get(String(eq.get("eat_anim", "")), {})
	if eat.is_empty():
		hen.set_eat_style(cfg.eat_style)
	else:
		hen.set_eat_style(String(eat.get("eat_style", "bounce")), int(eat.get("coins_per_bite", 1)))
	if skin.is_empty() or char_on:
		hen.set_skin(Color.WHITE, false)   # 等變身時 Hen 先記著，擺姿勢那刻才換色
	else:
		hen.set_skin(Color.html(String(skin.get("tint", "#ffffff"))), bool(skin.get("glow", false)))
	_apply_nest_deco(prizes.by_id.get(String(eq.get("nest_deco", "")), {}))


## 這一欄要畫哪件：明確裝的配件優先；空著才用皮膚的招牌配件補（角色在身上時皮膚不算；角色標 "accessories": false 時不穿配件，除非命令列 --character 審圖）。
func _slot_item(eq: Dictionary, skin: Dictionary, slot: String, char_on: bool, prizes: PrizeTable) -> Dictionary:
	return HenLook.slot_item(cfg, prizes, eq, skin, slot, char_on)


func _placement(acc: Dictionary) -> Dictionary:
	return placement_for(acc, cfg.accessory_dir)


## 配件的位置欄位（offset / tilt_deg / scale / clip_behind）原樣往下傳；by_level：{"4": {...}} 某一級個別覆寫，
## 其中 image 換成載好的 tex（視角不同的頭換另一張圖；圖找不到就沿用主圖）。static：除錯工具（shot_dashboard）也用。
static func placement_for(acc: Dictionary, accessory_dir: String) -> Dictionary:
	return HenLook.placement_for(acc, accessory_dir)


# ---------------------------------------------------------------- 試穿（收藏頁）

## 收藏頁點了一件：拿掉 NEW，試穿選擇照 Outfit.toggle 改，收藏頁的小預覽跟那一排跟著更新（雞不變）。
## 換的是收藏頁上面選的那隻（_dress_id；只有一隻雞 = 主視窗那隻）。
func _on_preview_toggled(item: Dictionary) -> void:
	var inv: Inventory = source.inventory
	if inv.mark_seen(String(item.id)):
		_update_new_dot()
	_sel = Outfit.toggle(_sel, inv.outfit_of(_dress()), item)
	_sync_dash_preview()


## 「穿上」：試穿那套存檔（有一件不能穿就整套不換，拿掉不能穿的再讓玩家按一次），那隻演變身。
func _on_wear_requested() -> void:
	var inv: Inventory = source.inventory
	var prizes: PrizeTable = source.prizes
	if _sel.is_empty():
		return
	var id := _dress()
	if not inv.set_equipped(Outfit.fold(inv.outfit_of(id), _sel, prizes), prizes, id):
		_sel = _sel.filter(func(s: Dictionary) -> bool:
			return String(s.id) == "" or inv.can_wear(prizes.by_id.get(String(s.id), {}), id))   # 沒有的、每一件都被別隻穿走的
		_sync_dash_preview()
		_dash.refresh()
		return
	_sel.clear()
	_apply_outfit_of(id, "auto")
	_hen_of(id).bond("dress")   # friendship: dressing up (once a day)
	Telemetry.record_milestone(Telemetry.PET_DRESSED)
	_sync_dash_preview()
	_dash.refresh()


func _on_preview_cancelled() -> void:
	if _sel.is_empty():
		return
	_sel.clear()
	_sync_dash_preview()


## 把試穿狀態告訴收藏頁（哪些格子標試穿／試脫、那一排的字、母雞睡著時的附註、小預覽穿什麼）。
func _sync_dash_preview() -> void:
	if _dash == null:
		return
	var inv: Inventory = source.inventory
	var prizes: PrizeTable = source.prizes
	if _sel.is_empty():
		_dash.set_preview({})
		return
	var id := _dress()
	var h := _hen_of(id)
	var eq := Outfit.fold(inv.outfit_of(id), _sel, prizes)
	var m := Outfit.marks(inv.outfit_of(id), eq)
	var note := "" if h.will_transform() else "母雞在睡覺或還沒出來：按「穿上」會直接換好（沒有變身）。"
	_dash.set_preview(m, Outfit.summary(prizes, m), note, _look_of(eq, h))


## 收藏頁小預覽（OutfitPreview）要畫的樣子：跟那隻（h；不給 = 主視窗那隻）同一套骨架、同一級，穿上 eq 那套
## （配件、皮膚招牌配件補空位、皮膚染色；規則同 _apply_equipment）。畫不出切件骨架回空字典（預覽藏起來）。
func _look_of(eq: Dictionary, h: Hen = null) -> Dictionary:
	return HenLook.look_of(cfg, source.prizes, eq, hen if h == null else h)


# ---------------------------------------------------------------- 每隻雞各穿各的（2026-12-10 per-hen-outfits）

## 收藏頁現在幫哪個帳號那隻換裝：玩家在收藏頁上面選的（_dress_id）；那隻不在了、還沒選 = 主視窗那隻。
func _dress() -> String:
	if _dress_id != "" and _dress_id != _main_id and not _coops.any(func(c: CoopHen): return String(c.account.get("id", "")) == _dress_id):
		_dress_id = ""
	return _dress_id if _dress_id != "" else _main_key()


## 主視窗那隻在收藏庫裡是哪個帳號：_main_id；收藏庫還不知道有哪些帳號（測試直接換了一個新的 Inventory）= ""（預設那一套）。
func _main_key() -> String:
	return _main_id if source != null and source.inventory != null and source.inventory.primary != "" else ""


## 這個帳號那隻雞（主視窗的或旁邊的；找不到 = 主視窗那隻）。
func _hen_of(id: String) -> Hen:
	for c: CoopHen in _coops:
		if String(c.account.get("id", "")) == id:
			return c.hen
	return hen


## 把收藏庫裡這個帳號那一套畫到它那隻身上（主視窗 → _apply_equipment；旁邊的 → CoopHen.apply_outfit）。
func _apply_outfit_of(id: String, show := "auto") -> void:
	if id == _main_id or id == "":
		_apply_equipment(show)
		return
	for c: CoopHen in _coops:
		if String(c.account.get("id", "")) == id:
			c.apply_outfit(source.inventory.outfit_of(id), source.prizes, show)


## 每一隻都重畫（Steam 對過收藏、有東西被卸下時）。
func _apply_all_outfits(show := "auto") -> void:
	_apply_equipment(show)
	_apply_coop_outfits()


func _apply_coop_outfits() -> void:
	if source == null or source.inventory == null or source.prizes == null:
		return
	for c: CoopHen in _coops:
		c.apply_outfit(source.inventory.outfit_of(String(c.account.get("id", ""))), source.prizes, "none")


## 收藏庫要知道現在有哪幾隻雞（只算牠們身上穿的件數）、預設帳號是誰（舊存檔那一套歸牠：預設的 Claude 有雞就是它，不然第一隻）。
## 主視窗現在跟的那個帳號一定算在內（測試、錄影時主視窗一律是預設的 Claude）。
func _sync_outfit_accounts(hens: Array, lead: Dictionary) -> void:
	if source == null or source.inventory == null:
		return
	var ids: Array = hens.map(func(a): return String(a.id))
	var lead_id := String(lead.get("id", ""))
	if lead_id != "" and not ids.has(lead_id):
		ids.push_front(lead_id)
	if ids.is_empty():
		return
	var def := String(_default_claude().id)
	if source.inventory.set_accounts(ids, def if ids.has(def) else String(ids[0]), source.prizes):
		print("[outfit] 每隻雞各穿各的：預設帳號 %s，%d 隻" % [source.inventory.primary, ids.size()])


## 收藏頁上面那排「幫誰換裝」（兩隻以上才有）：照畫面上由左到右，每隻 {id, label, color（牠的羽毛色）}。
func _dress_hens() -> Array:
	var out: Array = []
	if _coops.is_empty():
		return out
	var line := _line()
	for i in range(line.size() - 1, -1, -1):
		var a: Dictionary = _main_acct if line[i] == self else (line[i] as CoopHen).account
		if a.is_empty():
			a = _default_claude()
		out.append({"id": String(a.get("id", "")), "label": String(a.get("label", "")),
			"color": Accounts.feather(String(a.get("service", "claude")), int(a.get("order", 0)))})
	return out


func _sync_dash_hens() -> void:
	if _dash != null:
		_dash.set_hens(_dress_hens(), _dress())


## 收藏頁上面選了另一隻：試穿取消，之後點的、穿上的都是牠的。
func _on_dress_selected(id: String) -> void:
	if id == _dress():
		return
	_sel.clear()
	_dress_id = id
	_sync_dash_hens()
	_sync_dash_preview()


## 變身、合成演完（合成的卡也翻面了；或沒有在等的）就解開收藏頁；試穿中雞換了一級，小預覽跟著換。
func _on_hen_state(_s: String) -> void:
	if _dash != null and _craft_job.is_empty() and not hen.transform_busy() and not hen.feast_busy():
		_dash.set_locked(false)
		_pump_demo()
	if not _sel.is_empty():
		_sync_dash_preview()


## 有沒看過的新東西：≡ 右上角的紅點（收藏頁點過那件就拿掉 NEW）。卡片還在飛的那件不算：飛進 ≡ 那刻才亮。
func _update_new_dot() -> void:
	if _new_dot == null:
		return
	var any := false
	if source.inventory != null:
		for id in source.inventory.unseen:
			any = any or not _arriving.has(id)
	_new_dot.visible = any


## 窩飾：item.image（accessory_dir 下，跟配件同資料夾、同 64 格制 4 px/格）貼在窩左前緣。
## 圖的底邊中心對 NEST_DECO_ANCHOR（+ item.offset，單位格）；item.scale 執行期縮放。沒裝、或圖還沒畫 → 隱藏（不畫剪影）。
func _apply_nest_deco(item: Dictionary) -> void:
	if _nest_deco == null:
		return
	var file := String(item.get("image", ""))
	var p := cfg.accessory_dir + file
	if file == "" or not ResourceLoader.exists(p):
		if file != "" and not _missing_art.has(p):
			_missing_art[p] = true
			print("[prize] 窩飾 %s 的圖還沒畫（%s），先不畫" % [item.get("id", "?"), p])
		_nest_deco.visible = false
		_sync_ticket_grass()
		return
	var tex: Texture2D = load(p)
	var off: Array = item.get("offset", [0, 0])
	var sc := float(item.get("scale", 1.0))
	_nest_deco.texture = tex
	_nest_deco.offset = Vector2(-tex.get_width() / 2.0, -float(tex.get_height()))   # 底邊中心對錨點
	_nest_deco.scale = Vector2.ONE * sc
	# 子節點座標 = 窩圖 px：nest.offset 是窩底中心到圖左上角的位移（兩種 NestFront 都以 nest.offset 為準）
	_nest_deco.position = (NEST_DECO_ANCHOR + Vector2(float(off[0]), float(off[1]))) * Hen.K + nest.offset
	_nest_deco.visible = true
	_sync_ticket_grass()


## 配件貼圖：有畫好的圖（accessory_dir/<item.image>）就用；沒有就依 slot 畫剪影（顏色 = 物品色）。
## 圖以 64 格制、每格 Hen.K px 畫（跟 rig 同比例）；帽的錨點在圖的底邊中心、臉／背在中心（HenRig.set_accessory）。
func _accessory_texture(slot: String, item: Dictionary) -> Texture2D:
	return HenLook.accessory_texture(cfg, slot, item)


## 測試用的 outfit 事件（tail 模式，tools/juice_test.ps1）已經換好裝：照收藏頁按「穿上」那樣畫、演變身。
func _on_outfit_event() -> void:
	_apply_equipment()
	_sync_dash_preview()
	_dash.refresh()


## 角色（收藏頁點了照舊直接換）：點過就拿掉 NEW。
func _on_equip_requested(slot: String, item: Dictionary) -> void:
	if source.inventory.mark_seen(String(item.get("id", ""))):
		_update_new_dot()
	var id := _dress()
	if source.inventory.equip(slot, item, id):
		_apply_outfit_of(id)
	_dash.refresh()


## Pets tab "Reload" (CustomPets, 2026-12-12): read <data_dir>/custom_pets/ again. Hens wearing a custom pet are rebuilt
## from the new files; a pet whose folder is gone goes back to the default hen (Inventory.set_custom_pets).
func reload_custom_pets() -> void:
	if source == null or source.prizes == null or source.inventory == null:
		return
	var worn: Array = []   # hens showing a custom pack now: their rig holds the old textures
	for h: Hen in [hen] + _coops.map(func(c: CoopHen) -> Hen: return c.hen):
		if h != null and CustomPets.is_custom(h.character_dir()):
			worn.append(h)
	source.prizes.refresh_custom_pets(source.inventory)
	for h: Hen in worn:
		h.set_character("")
	_apply_all_outfits("none")
	_sync_dash_preview()
	if _dash != null:
		_dash.refresh()


func _on_unequip_requested(slot: String) -> void:
	var id := _dress()
	source.inventory.unequip(slot, id)
	_apply_outfit_of(id)
	_dash.refresh()


## Dashboard 合成格滿了按「合成」：ids = 那 craft_cost 件，starts = 每件的圖在螢幕上的位置（CraftWindow.slot_icons）。
## 成功會發 item_granted（via = "craft"）：juice.craft A 演吞下去、在窩裡生一顆合成蛋（_feast），off 照舊在舞台上匯聚光點、蹦出卡片。
## 合成掉的如果是 NEW 的，紅點跟著更新。
## 2026-11-18 Steam 模式的合成結果要等 Steam 回（不到一秒）：先鎖住收藏頁（「合成中…」）再送；本機模式 source.craft 裡就回了。
## 沒成（craft_failed）或等太久（CRAFT_WAIT_SEC）就解開、合成鈕閃一下原因。
func _on_craft_requested(ids: Array, starts: Array = []) -> void:
	_craft_seq += 1
	var seq := _craft_seq
	_craft_job = {"starts": starts, "p": Juice.preset(cfg, "craft"), "seq": seq}
	_dash.set_locked(true, "合成中…")
	source.craft(ids)
	if not _craft_job.is_empty():   # 還在等 Steam
		get_tree().create_timer(CRAFT_WAIT_SEC).timeout.connect(func() -> void:
			if not _craft_job.is_empty() and int(_craft_job.seq) == seq:
				print("[craft] Steam %.0f 秒沒回，先解開收藏頁" % CRAFT_WAIT_SEC)
				_on_craft_failed("timeout")
				engine.refresh_items(true))
	_update_new_dot()
	_dash.refresh()


## 合成沒成（規則不合、Steam 拒絕、沒連上、逾時）：解開收藏頁，合成鈕寫原因幾秒。
func _on_craft_failed(reason: String) -> void:
	_craft_job = {}
	_unlock_dash()
	_dash.set_craft_block("要開著 Steam 才能合成" if reason == "offline" else "合成沒成功，再試一次")
	get_tree().create_timer(3.0).timeout.connect(_sync_craft_block)
	_update_new_dot()
	_dash.refresh()


## 收藏頁解鎖（母雞沒在變身、沒在演合成的話；在演的演完 _on_hen_state 會解）。
func _unlock_dash() -> void:
	if _dash != null and not hen.transform_busy() and not hen.feast_busy():
		_dash.set_locked(false)


## 測試用（tail 模式的 craft 事件，tools/craft_test.ps1 -Auto）：像玩家一樣開收藏頁、開合成視窗、放進這幾件、按「合成」；
## 好幾個 craft 事件一起來就排隊（_pump_demo）；生出來的合成蛋要玩家自己點（2026-10-19 David：點了才破殼），
## 事件帶 open_egg（craft_test.ps1 -OpenEggs）才替玩家點開。
func _on_craft_demo(ids: Array, open_egg := false) -> void:
	_demo_queue.append({"ids": ids, "open": open_egg})
	_pump_demo()


## 測試用：排著的自動合成，能合的時候（收藏頁沒鎖、上一個沒在等按「合成」、窩是空的、母雞沒在演、沒有卡在演）合下一次。
func _pump_demo() -> void:
	if _demo_queue.is_empty() or _dash == null or _dash.is_locked() or _dash.demo_waiting() or _egg != null \
			or _fusion_egg != null or _reveal_alive() or hen.feast_busy():
		return
	var job: Dictionary = _demo_queue.pop_front()
	_demo_open_egg = bool(job.open)
	_open_dashboard()
	_dash.demo_craft(job.ids)


## 這個 World 座標點有沒有點到窩裡的蛋（破殼中的不算）。
func _egg_at(p: Vector2) -> Egg:
	if _egg != null and not _egg.hatching and _egg.hit_rect().has_point(p):
		return _egg
	return null


# ---------------------------------------------------------------- events

func _on_snapshot(level: int, progress: float, egg_pending: bool, count: int) -> void:
	if _engine_sizes_hen():
		hen.on_snapshot(level, progress)
	if _alt == null:   # 主視窗那隻跟別家：計數是那家的，不拿 Claude 的蓋掉（蛋照舊）
		_count_total = count
		_show_count(0)
	_set_timer_paused(egg_pending)
	if egg_pending:
		_spawn_egg()
	else:
		_remove_egg()


## 在窩的凹洞正中放一顆蛋、把雞頂起來；已經有就不動（窩裡最多一顆，寫死）。
## animate：雞剛生的（pop 那格）彈上去；啟動快照本來就有蛋就直接站在上面。
func _spawn_egg(animate := false) -> void:
	if _egg != null:
		return
	if _fusion_egg != null:   # 窩裡是合成蛋（窩裡最多一顆）：等它開掉再放
		_egg_deferred = true
		return
	_egg = _new_nest_egg(Egg.GOLD, Juice.preset(cfg, "egg"))
	hen.set_lifted(true, animate)
	if animate:
		_egg.pop_in()   # Juice.EGG D：「啵」地彈出來
		Sfx.play("egg_lay")
	_sync_craft_block()


## 窩的凹洞正中一顆蛋（金蛋，或合成蛋：tint = 成品稀有度色）：坐在上面的雞會跟著它晃、被頂、低頭看。
func _new_nest_egg(tint: Color, preset: Dictionary) -> Egg:
	var e: Egg = EGG_SCENE.instantiate()
	e.texture = hen.texture_for("egg_gold_2.png")
	e.tint = tint
	e.position = nest.position + Vector2(0, -NEST_HOLLOW_DY)
	e.scale = Vector2.ONE * EGG_SCALE / Hen.K
	egg_slot.add_child(e)
	e.setup_juice(preset, _fx)
	e.jolted.connect(hen.egg_jolt)   # 蛋晃一下，坐在上面的雞也被頂一下、低頭看
	e.tilted.connect(hen.ride_egg.bind(e.position, e.p))   # 蛋歪：坐在蛋尖上的雞跟著晃（EggSlot 在 World 原點，蛋的 position 就是蛋底的 World 座標）
	e.hovered.connect(hen.egg_hover.bind(e.p))   # 滑鼠移到蛋上（蛋開始一直抖）：雞嚇一跳、低頭盯著蛋
	return e


func _remove_egg() -> void:
	_egg_deferred = false
	if _egg == null:
		return
	_egg.queue_free()
	_egg = null
	if _fusion_egg == null:
		hen.set_lifted(false)   # 噗通坐回窩座
	_sync_craft_block()


func _on_offline() -> void:
	hen.on_offline()
	status_label.text = "後端離線：事件來源沒在寫（或 heartbeat 逾時）"
	status_label.visible = true


func _on_online() -> void:
	hen.on_online()
	status_label.visible = false


func _on_schema_mismatch(schema: int) -> void:
	status_label.text = "事件契約版本不符：檔案 schema %d，前端只認 %d" % [schema, EventTailer.SCHEMA]
	status_label.visible = true


## Strict Privacy Mode: OtelReceiver could not open its port (another app has it). Say so on screen instead of
## silently never counting a token.
func _on_otel_error(msg: String) -> void:
	push_warning("[otel] " + msg)
	status_label.text = msg
	status_label.visible = true


func _on_engine_failed(msg: String) -> void:
	hen.on_offline()
	status_label.text = msg
	status_label.visible = true


## 點蛋開殼：先播破殼，播完再交給事件來源，發 egg_opened 回來才拿掉蛋（tail 模式由 EventTailer 本地模擬）。
## 破殼中 _egg_at 不會再回傳它，所以不會重複開；獎品卡還在時等它飛進雞再開下一顆。
func _open_egg(e: Egg) -> void:
	if _card_alive():
		return
	e.hatched.connect(source.open_egg, CONNECT_ONE_SHOT)
	if e.juicy():
		e.burst.connect(hen.hop, CONNECT_ONE_SHOT)   # 敲完三下殼炸開那刻雞才被彈起來
	else:
		hen.hop()   # 殼頂要往上飛，雞先跳開一下
	e.hatch(hen.texture_for("egg_hatch_6.png", false))


# ---------------------------------------------------------------- window

func _place_window_bottom_right(screen: int = -1) -> void:
	if screen < 0:
		screen = DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(screen)
	var size := DisplayServer.window_get_size()
	DisplayServer.window_set_position(usable.position + usable.size - size - Vector2i(BOTTOM_MARGIN, BOTTOM_MARGIN))
	if _coops.is_empty() or not auto_order:
		_place_coops()
		return
	# 「回到右下角」順便照現在的 % 重排（2026-12-09 David），不用等、不滑
	var line := _line()
	_apply_rank(_order_of(line, 0.0).map(func(i: int): return line[i]), DisplayServer.window_get_position() + size)


## 其他帳號的雞從主視窗往左一隻接一隻排（開場、「回到右下角」、多一隻少一隻時）：窩跟右邊那隻的窩隔 CoopHen.MIN_NEST_PITCH、
## 底欄至少隔 CoopHen.BAR_GAP_X（Compact Coop A，2026-12-06；右邊那個的窩、底欄左緣照 line_anchor 給），排完照左右重排疊順序。
func _place_coops() -> void:
	_end_walk()
	_slide = []
	_slide_line = []
	if _parked:
		return
	var pos := DisplayServer.window_get_position()
	var size := DisplayServer.window_get_size()
	var anchor := line_anchor()
	for c: CoopHen in _coops:
		pos = c.place_beside(pos, size, anchor.x, anchor.y)
		size = c.size
		anchor = c.line_anchor()
	_queue_restack(true)


## 改大小前記下每隻還排不排在隊伍裡（在右邊那個視窗旁邊 place_beside 擺的地方，CoopHen.is_beside）。
func _coops_in_line() -> Array:
	_finish_slide()   # 正在滑：先到位再量
	var out := []
	var line := _line()
	var pos := _m_pos(line[0])
	var size := _m_size(line[0])
	var anchor: Vector2 = line[0].line_anchor()
	for i in range(1, line.size()):
		var m = line[i]
		out.append(_m_is_beside(m, pos, size, anchor))
		pos = _m_pos(m)
		size = _m_size(m)
		anchor = m.line_anchor()
	return out


## 隊伍由右到左（self = 主視窗那隻，其他是 CoopHen）：主視窗永遠最右，_coops 往左（順序 = _usage_rank，_sync_coops 排的）。
func _line() -> Array:
	var all: Array = [self]
	all.append_array(_coops)
	return all


## 隊伍裡那一隻（self 或 CoopHen）的位置、大小（螢幕 px）；排在右邊那個（right_*、anchor = 它的 line_anchor）左邊會擺哪（只算）、擺過去、是不是還排著。
func _m_pos(m) -> Vector2i:
	return DisplayServer.window_get_position() if m == self else (m as CoopHen).spot()


func _m_size(m) -> Vector2i:
	return DisplayServer.window_get_size() if m == self else (m as CoopHen).size


func _m_beside(m, right_pos: Vector2i, right_size: Vector2i, anchor: Vector2) -> Vector2i:
	if m != self:
		return (m as CoopHen).beside_pos(right_pos, right_size, anchor.x, anchor.y)
	var k := get_window().content_scale_factor
	return CoopHen.beside_calc(right_pos, right_size, anchor.x, anchor.y, k, world.scale.x * k, bar_extents().y,
		world.to_global(nest.position).x, DisplayServer.window_get_size())


func _m_place(m, right_pos: Vector2i, right_size: Vector2i, anchor: Vector2) -> Vector2i:
	if m != self:
		return (m as CoopHen).place_beside(right_pos, right_size, anchor.x, anchor.y)
	var p := _m_beside(self, right_pos, right_size, anchor)
	DisplayServer.window_set_position(p)
	return p


func _m_is_beside(m, right_pos: Vector2i, right_size: Vector2i, anchor: Vector2) -> bool:
	if m != self:
		return (m as CoopHen).is_beside(right_pos, right_size, anchor.x, anchor.y)
	var d := DisplayServer.window_get_position() - _m_beside(self, right_pos, right_size, anchor)
	return absi(d.x) <= CoopHen.LINE_SLACK_X and absi(d.y) <= CoopHen.LINE_SLACK_Y


## 管胖瘦的那個額度現在的 %（主視窗那隻；還沒讀到 = 0；睡著／額度滿準備去睡／蓋被子待機 = -10 排最左）：照用量排左右用。
func usage_pct() -> float:
	if _napping or _nap_started or _bed != null:
		return -10.0
	return _session_pct if _session_live else 0.0


## 主視窗那隻不能換人跟（測試、錄影、tail 模式、--demo-accounts、還在選用哪幾家）：只排其他雞。
func _lead_fixed() -> bool:
	return get_tree().current_scene != self or _picking or cfg.use_tailer or cfg.demo_accounts


func _acct_id(m) -> String:
	return _main_id if m == self else String((m as CoopHen).account.get("id", ""))


## 照用量排左右（2026-12-09 David：「the game should automatically swap the pets' places based on token usage %. Do a sliding swap for the first batch」）。
## 最右邊永遠是主視窗（蛋、≡ 只在她那裡；David：「The right most hen is always the main hen」）：換的是「主視窗跟哪個帳號」——
## session % 最高的帳號住主視窗，其他照 % 往左排。
## 什麼時候看（David：「Check after every task, not second」）：哪一隻的 agent 做完一件事（忙 → idle）看一次，它下一筆 % 進來再看一次
## （% 常常比「做完」晚到）；剛出現的雞第一筆 % 進來也看一次。平常不輪詢。
## 左邊那隻要多 ORDER_MARGIN 以上才換。換的時候窩不動、要換的雞自己走過去（_start_walk，約 1 秒；2026-12-10），走完主視窗改跟新的帳號（_apply_rank）；
## 雞走不了（角色包、睡著…）就照舊整排滑到新位置（ORDER_SLIDE 秒），滑完主視窗回到最右。
## 這些時候不換：藏著（會議模式、停到別處）、有一隻被拖離隊伍（下次做完事再看）；正在拖、開蛋／合成／變身（每秒再試到看成為止）。
## 只有一隻雞時什麼都不做。
func _order_task_done(id: String) -> void:
	_order_wait[id] = true
	_order_check()


func _order_usage(id: String) -> void:
	var napping := _coops.any(func(c: CoopHen): return String(c.account.get("id", "")) == id and c._napping)
	if _order_wait.erase(id) or napping:
		_order_check()


## 每幀：正在滑就走一步；有一次想看沒看成（_order_pending）就每秒再試。其他時候什麼都不做。
func _order_frame(delta: float) -> void:
	if not _slide.is_empty():
		_slide_step(delta)
		return
	if not _order_pending:
		return
	_order_clock += delta
	if _order_clock >= 1.0:
		_order_clock = 0.0
		_order_check()


func _order_check() -> void:
	_order_pending = false
	if not auto_order or _coops.is_empty() or _parked or _meeting_until > 0.0:
		return
	if _syncing or not _slide.is_empty() or _order_busy():
		_order_pending = true
		return
	if _order_meal() and not _limit_walk_pending():
		var t := Time.get_ticks_msec() / 1000.0
		if _order_meal_until <= 0.0:
			_order_meal_until = t + ORDER_MEAL_WAIT
		if t < _order_meal_until:
			_order_pending = true
			return
	_order_meal_until = 0.0
	if _coops_in_line().has(false):
		return
	var line := _line()
	var want := _order_of(line, ORDER_MARGIN)
	if want == range(line.size()):
		return
	_start_slide(want.map(func(i: int): return line[i]))


## line（由右到左）照 % 該怎麼排（回傳 line 的索引）；主視窗不能換人跟時她留在最右，只排其他的。
func _order_of(line: Array, margin: float) -> Array:
	var pcts := line.map(func(m): return m.usage_pct())
	if not _lead_fixed():
		return CoopHen.usage_order(pcts, margin)
	var out: Array = [0]
	for i in CoopHen.usage_order(pcts.slice(1), margin):
		out.append(int(i) + 1)
	return out


func _order_busy() -> bool:
	if _dragging or _reveal_alive() or hen.feast_busy() or hen.transform_busy() or is_instance_valid(_flight):
		return true
	return _coops.any(func(c: CoopHen): return c.being_dragged())


## 有一隻剛用完額度、還沒睡著（2026-12-14 David：用完的先走到左邊再睡）：不等吃完最後幾口，
## 不然 ORDER_MEAL_WAIT 等太久，NAP_DELAY_SEC 一到她就睡著、走不了，只能整排滑過去。
func _limit_walk_pending() -> bool:
	if _napping and not _nap_started:
		return true
	return _coops.any(func(c: CoopHen): return c._napping and not c._nap_started)


## 有哪隻做完了還在吃最後幾口：吃完再換，連吃數完（2026-12-09 David：換位置不能斷連吃；agent 還在忙的那趟整個帶過去，不用等）。
func _order_meal() -> bool:
	if not hen.claude_working() and (hen.state == "eat" or not hen.queue.is_empty()):
		return true
	return _coops.any(func(c: CoopHen): return c.finishing_meal())


## 換成 new_line（由右到左）：算好每隻的新位置（最右那隻貼著主視窗現在的右緣、下緣；其他照 _m_beside 一隻接一隻），開始換——
## 雞走得了就視窗不動、雞走過去（_start_walk，_slide 只是記著「正在換」），不然視窗滑過去。
func _start_slide(new_line: Array) -> void:
	_slide_home = DisplayServer.window_get_position() + DisplayServer.window_get_size()
	var pos := _slide_home - _m_size(new_line[0])
	_slide = []
	for i in new_line.size():
		var m = new_line[i]
		if i > 0:
			pos = _m_beside(m, pos, _m_size(new_line[i - 1]), new_line[i - 1].line_anchor())
		_slide.append({"m": m, "from": _m_pos(m), "to": pos})
	_slide_line = new_line
	_slide_t = 0.0
	var walking := _start_walk(new_line)
	print("[order] 照用量換位置（由右到左，%s）：%s" % ["雞走過去" if walking else "整排滑", ", ".join(new_line.map(func(m): return "%d%%" % roundi(m.usage_pct())))])


## 雞自己走過去（2026-12-10 Boss 交接單 hen-walk-swap，David 選 (a)）：窩、視窗都不動，只有真的換位置的那幾隻站起來、走到新的窩、坐下
## （HenWalkSwap：另一個透明置頂的視窗蓋在窩上面畫走路的雞，同 CraftFlight）。走的時候窩裡那隻只藏 rig（Hen.set_walk_hidden）：
## 硬幣照飛照算、連吃不斷。走完 _finish_slide 照舊 _apply_rank（主視窗改跟新的帳號），窩裡的雞再出來。
## 回 false = 走不了，照舊整排視窗滑過去：有一隻是沒有走路圖的角色包、沒有切件骨架、蓋著被子／睡著、正在消風／變身／合成，
## 或走路圖不齊（雞：hen_walk_lv1..4.png、hen_walk.json；角色包：walk_lv1..4.png、walk.json）、walk_swap 關著。
## 每隻用自己的圖（雞跟小馬可以一起走）：_walk_arts 照資料夾記著。
func _start_walk(new_line: Array) -> bool:
	if not walk_swap:
		return false
	var line := _line()
	var movers: Array = []   # [走的那隻（self 或 CoopHen）, 她要去的那個窩現在是誰的]
	for i in new_line.size():
		var m = new_line[i]
		if line[i] == m:
			continue
		if not (m.hen as Hen).can_walk():
			return false
		movers.append([m, line[i]])
	if movers.is_empty():
		return false
	var arts: Array = []
	for pair in movers:
		var art := _walk_art_for(pair[0].hen)
		if art.is_empty():
			return false
		arts.append(art)
	var walkers: Array = []
	for pair in movers:
		var m = pair[0]
		var dst = pair[1]
		var h: Hen = m.hen
		var lv := h.shown_level()
		var at := h._rest_pos() if h.state in Hen.SHOWS else h.position   # 正在變胖（位置歸演出管）：從坐好的位置出發
		var line_from := Vector2(at.x, _m_walk_y(m))
		var rest := (dst.hen as Hen)._rest_pos_for(lv)   # 她在新的窩坐好的位置（那個窩有蛋就坐在蛋上）
		var line_to := Vector2(rest.x, _m_walk_y(dst))
		walkers.append({"level": lv, "feather": h.feather(), "art": arts[walkers.size()], "px": h._target_scale(lv).x * _m_pet(m),
			"from": _m_screen(m, Vector2(at.x, minf(at.y + WALK_FEET_UP, line_from.y))), "line_from": _m_screen(m, line_from),
			"to": _m_screen(dst, Vector2(rest.x, minf(rest.y + WALK_FEET_UP, line_to.y))), "line_to": _m_screen(dst, line_to)})
	var walk := HenWalkSwap.new()
	walk.setup(walkers)
	add_child(walk)
	walk.show()
	_walk = walk
	_walk_hens = movers.map(func(pair): return pair[0].hen)
	_walk_pairs = movers
	_walk_morphed = false
	_walk_hid = false
	if DisplayServer.get_name() != "headless":
		_walk_hwnd = _hwnd(walk.get_window_id())
		_pass.raise_window(_walk_hwnd)
	return true


## 這隻的走路圖（照資料夾記在 _walk_arts；不齊 = {}）。
func _walk_art_for(h: Hen) -> Dictionary:
	var dir := h.walk_art_dir()
	if not _walk_arts.has(dir):
		_walk_arts[dir] = HenWalkSwap.load_art(dir, h.walk_art_pack())
	return _walk_arts[dir]


## 走路的視窗收掉、窩裡藏著的雞放出來（走完、被打斷都走這裡；沒在走就什麼都不做）。
func _end_walk() -> void:
	for h in _walk_hens:
		if is_instance_valid(h):
			(h as Hen).set_walk_hidden(false)
	_walk_hens = []
	_walk_hid = false
	_end_nest_morphs()
	if is_instance_valid(_walk):
		_walk.hide()
		_walk.queue_free()
	_walk = null
	_walk_hwnd = 0


## 雞都站起來了（HenWalkSwap.STAND_SEC）：走過來那隻的家跟那個窩現在的不一樣，那個窩就噗一下變過去（NestMorph，約 0.32 秒，
## 她坐下之前早就好了）；一樣的（兩隻母雞）完全不動。之後 _finish_slide → _apply_rank 換帳號時窩已經是對的圖，不會再跳一下。
func _start_nest_morphs() -> void:
	for pair in _walk_pairs:
		var m = pair[0]
		var dst = pair[1]
		if not is_instance_valid(m) or not is_instance_valid(dst):
			continue
		var home := NestMorph.home_of(m.hen)
		if NestMorph.same(home, NestMorph.home_of(dst.hen)):
			continue
		dst.morph_nest_to(home)
		_walk_morphs.append(dst)


## 變到一半／變完的窩全部收回原樣（scale、圖都回到那個視窗自己那隻的家）。走完也走這裡：緊接著 _apply_rank 在同一幀
## 讓視窗換人跟（主視窗）或搬到新位置（旁邊的），畫面上窩不會閃。
func _end_nest_morphs() -> void:
	var had := not _walk_morphs.is_empty()
	for d in _walk_morphs:
		if is_instance_valid(d):
			d.end_nest_morph()
	_walk_morphs = []
	_walk_pairs = []
	_walk_morphed = false
	if had:
		_sync_ticket_grass()   # 券裡那份草堆跟回原樣


## 走路那條線的 y（那個視窗的 World 座標）；World 座標 → 螢幕 px；雞在螢幕上放大幾倍。
func _m_walk_y(m) -> float:
	return (m.nest as Sprite2D).position.y - WALK_FEET_UP


func _m_k(m) -> float:
	return get_window().content_scale_factor if m == self else (m as CoopHen).content_scale_factor


func _m_screen(m, p: Vector2) -> Vector2:
	return Vector2(_m_pos(m)) + (m.world as Node2D).to_global(p) * _m_k(m)


func _m_pet(m) -> float:
	return (m.world as Node2D).scale.x * _m_k(m)


func _slide_step(delta: float) -> void:
	if _walk != null:
		if not is_instance_valid(_walk) or _dragging or _coops.any(func(c: CoopHen): return c.being_dragged()):
			_finish_slide()   # 走到一半視窗被拖走：直接到位
			return
		if not _walk_hid:   # 走路的視窗已經畫出來了：窩裡的收起來
			_walk_hid = true
			for h in _walk_hens:
				if is_instance_valid(h):
					(h as Hen).set_walk_hidden(true)
		var step := minf(delta, 0.05)   # 剛開視窗那一幀常常卡一下：不要一口氣跳過半段路
		if _walk.advance(step):
			_finish_slide()
			return
		if not _walk_morphed and _walk.elapsed() >= HenWalkSwap.STAND_SEC:
			_walk_morphed = true
			_start_nest_morphs()
			step = _walk.elapsed() - HenWalkSwap.STAND_SEC   # 這一幀超過站起來的那一點點
		if not _walk_morphs.is_empty():   # 窩照走路的時鐘演（同一個 step）
			for d in _walk_morphs:
				if is_instance_valid(d):
					d.step_nest_morph(step)
			_sync_ticket_grass()   # 券裡那份草堆跟著窩前緣一起壓扁、彈回來
		return
	_slide_t = minf(_slide_t + delta / ORDER_SLIDE, 1.0)
	var e := smoothstep(0.0, 1.0, _slide_t)
	for s: Dictionary in _slide:
		if is_instance_valid(s.m):
			_m_move(s.m, Vector2i(Vector2(s.from).lerp(Vector2(s.to), e).round()))
	if _slide_t >= 1.0:
		_finish_slide()


## 滑完（或要量位置、改大小前先到位）：照新的順序定下來（_apply_rank）。滑到一半有雞不見了：主視窗回原位、照舊排。
func _finish_slide() -> void:
	_end_walk()
	if _slide.is_empty():
		return
	var new_line := _slide_line
	_slide = []
	_slide_line = []
	var all := _line()
	if new_line.size() != all.size() or new_line.any(func(m): return not is_instance_valid(m) or not all.has(m)):
		DisplayServer.window_set_position(_slide_home - DisplayServer.window_get_size())
		_place_coops()
		return
	_apply_rank(new_line, _slide_home)
	if _order_pending:
		_order_clock = 1.0   # 走／滑到一半有新的 % 進來：下一幀馬上再看一次


## 順序定成 new_line（由右到左）：記下帳號的順序（_usage_rank），_sync_coops 照它讓主視窗改跟最右那個帳號、其他雞重排
## （換了人跟的兩隻把 %、胖瘦直接帶過去，不用蓋被子重等），主視窗回到 home_br（她的右下角），其他雞一隻接一隻排好。
func _apply_rank(new_line: Array, home_br: Vector2i) -> void:
	_end_walk()
	_slide = []
	_slide_line = []
	var changed := new_line != _line()
	_usage_rank = new_line.map(_acct_id)
	DisplayServer.window_set_position(home_br - DisplayServer.window_get_size())
	if changed:
		_sync_coops()
		DisplayServer.window_set_position(home_br - DisplayServer.window_get_size())
	_place_coops()


## hens 照 _usage_rank 排（沒排到的照原本順序接在後面）。
func _ranked(hens: Array) -> Array:
	var key := {}
	for i in hens.size():
		var r := _usage_rank.find(String(hens[i].id))
		key[String(hens[i].id)] = r if r >= 0 else 1000 + i
	var out := hens.duplicate()
	out.sort_custom(func(a, b): return int(key[String(a.id)]) < int(key[String(b.id)]))
	return out


## 主視窗那隻現在的資料（換人跟時帶給接手的那個視窗，同 CoopHen.feed_state）：醒了沒、管胖瘦的額度、每週額度、照 token 填的枚數。
func _feed_state() -> Dictionary:
	var st := {"awake": _session_wait == null, "short": {}, "long": {}, "count": 0, "carry": 0, "state": hen._claude, "combo": _combo.carry(), "fable": {}, "napping": _napping}
	if _alt != null:
		st.short = _alt_main
		st.long = _alt_weekly
		st.count = _count_total
		st.carry = _alt_carry
	elif _session_live:
		st.short = {"pct": _session_pct, "resets_at": _session_resets_at, "minutes": ClaudeSource.SHORT_MIN}
		var w: Dictionary = _weekly.get(SessionUsage.WEEKLY_ALL, {})
		if float(w.get("pct", -1.0)) >= 0.0 and float(w.get("resets_at", 0.0)) > 0.0:
			st.long = {"pct": float(w.pct), "resets_at": float(w.resets_at), "minutes": ClaudeSource.LONG_MIN}
		var f: Dictionary = _weekly.get(SessionUsage.WEEKLY_FABLE, {})
		if f.has("pct"):
			st.fable = {"pct": float(f.pct), "resets_at": float(f.resets_at)}
	return st


## 主視窗剛改跟別的帳號（_switch_feed 蓋了被子）：那個帳號原本的視窗已經讀到的資料直接接上，不演起床（真的資料下一輪就到）。
func _seed_feed(st: Dictionary) -> void:
	if not bool(st.get("awake", false)):
		return
	if _bed != null:
		_bed.queue_free()
		_bed = null
	var short: Dictionary = st.get("short", {})
	if _alt == null:
		if not short.is_empty() and cfg.session_usage:
			_on_session_usage(float(short.pct), float(short.resets_at))
		var long: Dictionary = st.get("long", {})   # Weekly、Fable 小格也直接接上（真的資料下一輪就到）
		if not long.is_empty():
			_on_weekly_usage(SessionUsage.WEEKLY_ALL, float(long.pct), float(long.resets_at))
		var fable: Dictionary = st.get("fable", {})
		if not fable.is_empty():
			_on_weekly_usage(SessionUsage.WEEKLY_FABLE, float(fable.pct), float(fable.resets_at))
		return
	_alt_carry = int(st.get("carry", 0))
	_count_total = int(st.get("count", 0))
	if not short.is_empty():
		_on_alt_limits(short, st.get("long", {}), bool(st.get("napping", false)))
		return
	var cyc := cfg.token_cycle(_count_total, _count_total)
	hen.on_snapshot(int(cyc.level), float(cyc.ratio))
	if not cfg.bedtime:
		_end_session_wait()


func _m_move(m, p: Vector2i) -> void:
	if m == self:
		DisplayServer.window_set_position(p)
	else:
		(m as CoopHen).slide_to(p)


## 改大小後把排在隊伍裡的重新擺到右邊那個視窗旁邊：雞之間的距離跟著大小變（2026-12-04 David：150% 時雞跟血條擠在一起——
## 每個視窗都從自己的右下角長大，雞跟雞的距離就一直是 100% 時那樣）。拖走的那幾隻照舊：右下角不動。
func _reline_coops(in_line: Array) -> void:
	if _parked or _meeting_until > 0.0:
		return   # 藏著：回來時 _place_coops 會整排重排
	_finish_slide()
	var line := _line()
	var pos := _m_pos(line[0])
	var size := _m_size(line[0])
	var anchor: Vector2 = line[0].line_anchor()
	for i in range(1, line.size()):
		var m = line[i]
		pos = _m_place(m, pos, size, anchor) if i - 1 < in_line.size() and in_line[i - 1] else _m_pos(m)
		size = _m_size(m)
		anchor = m.line_anchor()
	_queue_restack()


## 每幀：哪一隻的底欄寬度變了（字變長變短：「Codex B · 999k」→「Codex B · 1.2M」、名字多了字母、Weekly 細條開關）
## 就把還排著的照新的寬度重排——底欄永遠不疊（字長的把雞撐開，變短了又靠回來）。
func _check_line() -> void:
	if not _slide.is_empty():
		return
	if _strip_applied >= 0 and _line_strip() != _strip_applied:
		_apply_zoom(cfg.zoom)   # 哪一隻多了／少了細條（或那隻收掉了）：整排的視窗一起變高變矮，血條留在同一條線上
	if _coops.is_empty():
		return
	var sig: Array = [bar_extents()]
	for c: CoopHen in _coops:
		sig.append(c.bar_extents())
	if sig == _line_sig:
		return
	var first := _line_sig.is_empty()
	_line_sig = sig
	if not first:
		_reline_coops(_coops_in_line())


## 疊順序要照左右重排：同一幀叫好幾次只排一次（幀尾）。user_action = 剛出現、拖完（別的平台這時才拉，會搶焦點）。
func _queue_restack(user_action := false) -> void:
	_restack_loud = _restack_loud or user_action
	if _restack_queued:
		return
	_restack_queued = true
	_run_restack.call_deferred()


func _run_restack() -> void:
	_restack_queued = false
	var loud := _restack_loud
	_restack_loud = false
	_restack_coops(loud)


## 疊順序（2026-12-06 David：「Right hen should be a layer on top of the left」）：主視窗＋看得到的其他雞照窩的螢幕 x
## 由左到右一個一個拉到最上面（CoopHen.z_order_by_x），最右邊那隻最後拉、在最上面——Lv4 胖的時候右邊那隻的臉蓋在左邊那隻的尾巴前面。
## 氣泡開著的那隻排最後（不然氣泡被右邊那隻的窩蓋住）。
## Windows：小幫手（WinPassthrough.raise_window，SWP_NOACTIVATE）照順序拉，不搶焦點、隨時可以排；拉完收藏頁、合成視窗開著就再拉回最上面
## （揭曉、合成中母雞要蓋過它們：不拉），合成材料的視窗再疊上去。
## 別的平台（拉視窗會搶焦點）：只在剛出現、拖完（loud）時照順序 move_to_foreground。
func _restack_coops(loud := false) -> void:
	if _parked or _meeting_until > 0.0 or _coops.is_empty():
		return
	var order := CoopHen.z_order_by_x(_z_entries())
	if _pass.can_raise_quietly():
		for id in order:
			_pass.raise_window(0 if id == DisplayServer.MAIN_WINDOW_ID else _hwnd(id))
		if not (_reveal_alive() or hen.feast_busy()):
			for w: Window in _dash.open_windows():
				_pass.raise_window(_hwnd(w.get_window_id()))
		if is_instance_valid(_flight):
			_pass.raise_window(_flight_hwnd)
		if is_instance_valid(_walk):   # 換位置的雞正在走：走路的視窗疊回窩上面
			_pass.raise_window(_walk_hwnd)
	elif loud and DisplayServer.get_name() != "headless":
		for id in order:
			DisplayServer.window_move_to_foreground(id)


## 疊順序要排的視窗：主視窗＋看得到的其他雞 {id（window id）, x（窩的螢幕 x）, front（氣泡開著）}（CoopHen.z_order_by_x）。
func _z_entries() -> Array:
	var entries := [{"id": DisplayServer.MAIN_WINDOW_ID, "x": nest_screen_x(), "front": _tip.visible}]
	for c: CoopHen in _coops:
		if c.visible:
			entries.append({"id": c.get_window_id(), "x": c.nest_screen_x(), "front": c.tip_open()})
	return entries


static func _hwnd(window_id: int) -> int:
	return DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE, window_id)


## 重找這台電腦的帳號（開場、每 ACCOUNTS_RESCAN_SEC 秒）；--demo-accounts 用假的。有變才重排雞、重做設定頁那幾排。
func _refresh_accounts() -> void:
	var found: Array = DemoSource.accounts() if cfg.demo_accounts else Accounts.list(cfg)
	if cfg.demo_accounts and not _accounts.is_empty():
		return   # 假的只建一次（故事從頭開始只在開場）
	var ids := found.map(func(a): return "%s=%s" % [a.id, a.label])
	if ids == _accounts.map(func(a): return "%s=%s" % [a.id, a.label]):
		return
	_accounts = found
	if not cfg.demo_accounts:
		print("[accounts] %s" % ", ".join(found.map(func(a): return "%s%s" % [a.label, "（預設）" if a.main else ""])))
	_sync_coops()
	_update_hen_rows()


## 一個帳號一隻雞（2026-11-25 David：「each agent should be an individual animal (hen for now), with its own bars」），
## 玩家選用哪幾家（2026-12-04 David：第一次開先選、設定頁再改；Claude 也可以不要）：Accounts.hens 的第一隻住主視窗（蛋、收藏、≡ 都在她那裡），
## 其他每隻一個 CoopHen 視窗。主視窗那隻不是預設的 Claude 就換接法（_set_main_acct → _switch_feed）。
## 測試、錄影（不是主場景、tail 模式）、--demo-accounts：主視窗一律是預設的 Claude。
## 其他的雞要真的在玩（不是測試、截圖、--no-codex）才開；--demo-accounts 一律開假的；第一次開的選擇畫面還沒選完（_picking）先不開。
## 名字變了（多了同一家的帳號，「Codex」→「Codex A」）就重開那隻。
func _sync_coops() -> void:
	if not _slide.is_empty() and not _syncing:
		_finish_slide()   # 換位置換到一半雞有變（開關哪一家、多了帳號）：先到位（走路的視窗收掉），再照新的排
	var live := get_tree().current_scene == self
	_syncing = true
	var hens: Array = _accounts.duplicate() if cfg.demo_accounts else Accounts.hens(cfg, _accounts)
	# 多一隻少一隻：照現在的 % 重排（2026-12-09 David）；新來的還沒有 %，先排最左，第一筆 % 來了再看（_order_wait）
	var ids: Array = hens.map(func(a): return String(a.id))
	ids.sort()
	if ids != _hen_ids:
		if not _hen_ids.is_empty() and auto_order:
			var line := _line()
			_usage_rank = _order_of(line, 0.0).map(func(i: int): return _acct_id(line[i]))
		_hen_ids = ids
		for id in ids:
			_order_wait[id] = true
	hens = _ranked(hens)
	# 換人跟的視窗把已經讀到的資料帶過去（_seed_feed／CoopHen.seed）
	var states := {}
	if _main_id != "":
		states[_main_id] = _feed_state()
	for c: CoopHen in _coops:
		states[String(c.account.get("id", ""))] = c.feed_state()
	var was := _main_id
	var claude_prev := {}   # Claude 現在住主視窗：她搬去旁邊時，券有沒有用掉接著比這幾筆
	if _alt == null and _session_live:
		claude_prev["session"] = [_session_pct, _session_resets_at]
		for key in SessionUsage.WEEKLY_KEYS:
			var w: Dictionary = _weekly.get(key, {})
			if w.has("pct"):
				claude_prev["weekly_" + key] = [float(w.pct), float(w.resets_at)]
	var lead := _default_claude()
	if live and not _picking and not cfg.use_tailer and not cfg.demo_accounts and not hens.is_empty():
		lead = hens[0]
	if String(lead.get("id", "")) != _main_id:
		_ticket_unhost()   # 主視窗要換人跟：券先收，最後在 Claude 那隻的新視窗重插
	_set_main_acct(lead)
	_sync_outfit_accounts(hens, lead)
	if _main_id != was:
		if was != "":
			_apply_equipment("none")   # 主視窗改跟別的帳號：換成那個帳號那一套（角色包、家、配件跟著帳號走，不留在右邊）
		var st: Dictionary = states.get(_main_id, {})
		_seed_feed(st)
		_claude_was = String(st.get("state", "idle"))   # agent 還在忙：接著忙
		hen.set_claude_state(_claude_was)
		_combo.restore(st.get("combo", {}))   # 這趟連吃帶過來（沒有 = 上一家的歸零）
		if _alt == null and _auto != null and _auto.is_limited():
			_on_limit_nap(true, _auto.until(), _auto.gave_up())   # Claude 搬回主視窗、額度還是滿的：主視窗這隻接著睡
	var want: Array = []
	if live and not _picking and (cfg.demo_accounts or (not cfg.no_codex and cfg.screenshot_path == "")):
		want = hens.filter(func(a): return a.id != lead.id)
	var keep: Array = []
	for c: CoopHen in _coops:
		var still := want.filter(func(a): return a.id == c.account.id and a.label == c.account.label)
		if still.is_empty():
			if c == _ticket_host or c == _ticket_ui_host:
				_ticket_unhost()
			c.queue_free()
		else:
			keep.append(c)
	var changed := keep.size() != _coops.size()
	var ordered: Array = []
	for a in want:
		var have := keep.filter(func(c): return c.account.id == a.id)
		if not have.is_empty():
			ordered.append(have[0])
			continue
		var c := CoopHen.new()
		c.name = "Coop_" + String(a.id).md5_text().substr(0, 8)
		c.ui = _ui   # 底欄、字跟主視窗一樣跟著顯示比例
		c.pet_scale = _owns_scale   # 整隻寵物一起放大（測試、錄影照舊）
		c.strip_min = maxi(_strip_applied, 0)   # 一出來就留跟整排一樣高的底欄（血條對齊）
		c.setup(cfg, a)
		c.quit_requested.connect(_quit)
		c.restack_needed.connect(_queue_restack)   # 畫好搬進來、放開滑鼠、氣泡開關：照左右重排疊順序
		c.task_done.connect(_order_task_done.bind(String(a.id)))   # 做完一件事、% 更新：看要不要照用量換位置
		c.usage_changed.connect(_order_usage.bind(String(a.id)))
		add_child(c)
		if source != null and source.inventory != null and source.prizes != null:
			c.apply_outfit(source.inventory.outfit_of(String(a.id)), source.prizes, "none")   # 這個帳號那一套（角色包、家、配件）
		if states.has(String(a.id)):
			c.seed(states[String(a.id)])
		if bool(a.get("main", false)) and c.usage is ClaudeSource:
			_wire_claude_side(c, claude_prev)
		if _meeting_until > 0.0:
			c.hide()   # 會議模式藏著時才出現的（剛裝 Codex、剛打開開關）：等回來再一起出現
		ordered.append(c)
		changed = true
	_coops = ordered
	_claude_side = null
	for c: CoopHen in _coops:
		if bool(c.account.get("main", false)) and c.usage is ClaudeSource:
			_claude_side = c
	# 血條上的名字：跟別家（「Codex: 42%」）或同一家好幾隻（「Claude A: 42%」）才寫；一隻 Claude 照舊只寫 %
	var same := hens.filter(func(a): return a.service == lead.get("service", "claude")).size()
	if _alt != null or same > 1:
		_usage_bar.title = String(lead.get("label", ""))
	else:
		_usage_bar.title = "Claude A" if cfg.demo_accounts else ""
	var badge_svc := String(lead.get("service", "claude"))
	var badge_lbl := String(lead.get("label", "Claude"))
	if cfg.demo_accounts and badge_svc == "claude" and same <= 1 and _alt == null:
		badge_lbl = "Claude A"
	_usage_bar.set_agent_badge("" if cfg.pet_only else badge_svc, badge_lbl)
	if changed:
		_place_coops()
	_apply_brand_colors()
	if _sel.is_empty():
		_sync_dash_hens()   # 收藏頁上面那排「幫誰換裝」跟著現在的雞
	else:
		_on_preview_cancelled()   # 試穿到一半雞換了位置／多一隻少一隻：試穿取消
		_sync_dash_hens()
	_refresh_ticket()   # 選完用哪幾個 AI、設定頁關掉／打開 Claude、這台電腦剛找到 Claude：券跟著出來或收掉（ResetTicket.choose）
	if _ticket_held() and _ticket_prop == null:
		_show_ticket_prop()   # 換過視窗：在 Claude 那隻現在住的視窗重插
	_syncing = false


## 預設的 Claude 帳號（Accounts.list 一定有；還沒找過就照預設資料夾湊一筆）。
func _default_claude() -> Dictionary:
	for a in _accounts:
		if a.get("main", false):
			return a
	var d := TokenEngine.claude_dir()
	return {"id": "claude|" + Accounts.norm(d), "service": "claude", "dir": d, "letter": "A", "order": 0, "main": true, "label": "Claude"}


## 主視窗那隻改跟 a（Accounts 的一筆）。帳號換了才重接（只是名字變了，「Claude」→「Claude A」，不動）；
## 開場就是預設的 Claude：原本的接法已經接好，什麼都不用做。
func _set_main_acct(a: Dictionary) -> void:
	_main_acct = a
	var id := String(a.get("id", ""))
	if id == _main_id:
		return
	var first := _main_id == ""
	_main_id = id
	var claude := bool(a.get("main", false))
	if first and claude:
		return
	print("[hens] 主視窗那隻跟 %s%s" % [a.get("label", "?"), "" if claude else "（不跟 Claude）"])
	_switch_feed({} if claude else a)


## 換接法：上一家的資料來源收掉、上一家的 % 跟硬幣數忘掉（_reset_feed），acct = {} 接回預設的 Claude（引擎、SessionUsage、券），
## 不然開那家的資料來源（_alt）。換完雞先蓋被子，等新的那家第一筆資料才起床（同開場）。
func _switch_feed(acct: Dictionary) -> void:
	if _alt != null:
		_alt.queue_free()
		_alt = null
	_reset_feed()
	if not acct.is_empty():
		_alt = _new_usage(acct)
	elif source != null and source.has_method("parallel_sessions"):
		_feast_sessions(int(source.parallel_sessions()))   # 接回預設的 Claude：它現在開著幾個 session
	_combo.book = _book()   # 分享胖胖卡的「今天最好的連吃」記在這家那本（同 DailyBurn.add）
	_combo.extra_hold_sec = 2.5 if _alt != null and String(acct.get("service", "")) == "antigravity" else 0.0
	_sync_session()
	_refresh_ticket(true)
	_apply_weekly_boxes()
	if _alt != null or cfg.session_usage:
		_begin_session_wait()
	_show_wake_hint()


## 那家的資料來源（同 CoopHen：訊號都一樣 tokens / reply / state_changed / limits_changed）。
func _new_usage(acct: Dictionary) -> Node:
	var u: Node
	match String(acct.get("service", "codex")):
		"claude":
			u = ClaudeSource.new()   # 預設以外的 Claude 資料夾
		"grok":
			u = GrokUsage.new()
		"antigravity":
			u = AntigravityUsage.new()   # 額度 % 問本機 Antigravity（2026-12-08）；沒開、還沒問到就照枚數變胖（_on_alt_tokens）
		_:
			u = CodexUsage.new()
	add_child(u)
	u.tokens.connect(_on_alt_tokens)
	u.reply.connect(_on_alt_reply)
	u.state_changed.connect(_on_alt_state)
	u.limits_changed.connect(_on_alt_limits)
	if u.has_signal("subagents"):
		u.subagents.connect(_on_alt_subagents)
	if u.has_signal("sessions_changed"):
		u.sessions_changed.connect(_feast_sessions)   # 那家同時開好幾個 session：頭上「N× 大餐！」
	if u is ClaudeSource:
		u.start(String(acct.dir), cfg.session_poll_sec)
	else:
		u.start(String(acct.dir))
	return u


## 換一家跟：上一家的 %、每週、硬幣數、睡到重置（不響鬧鐘）都忘掉，血條回到只有字、雞回到第一級、不想事情。
func _reset_feed() -> void:
	_session_live = false
	_session_pct = 0.0
	_session_resets_at = 0.0
	_session_shown = -2
	_alt_main = {}
	_alt_weekly = {}
	_alt_carry = 0
	_count_total = 0
	_usage_bar.clear_custom()
	_usage_bar.set_text("0")
	for key in SessionUsage.WEEKLY_KEYS:
		var w: Dictionary = _weekly[key]
		w.erase("pct")
		w["resets_at"] = 0.0
		w["shown"] = -2
		w["box"].set_text("%s: …" % WEEKLY_NAMES[key])
	_clear_nap()
	if _chicks != null:
		_chicks.set_count(0)
	_agent_feast.reset(_feast_now())   # 上一家的大餐不算她的了（馬上收，不撐 5 秒）
	hen.set_claude_state("idle")
	hen.on_snapshot(1, 0.0)


## 睡到重置的那覺直接收掉（換一家跟的時候：不打呵欠、不響鬧鐘）。
func _clear_nap() -> void:
	_napping = false
	_nap_seq += 1   # 還在等打呵欠的那下不睡了
	_nap_until = 0.0
	_nap_gave_up = false
	if not _nap_started:
		return
	_nap_started = false
	_nap_z.stop()
	for n in [_nap_panel, _clock]:
		if n != null:
			n.queue_free()
	_nap_panel = null
	_nap_label = null
	_clock = null
	hen.set_nap("limit", false)


## 那家新用掉的 token → 每 tokens_per_count 一枚硬幣（零頭留著；同 CoopHen._on_tokens），照 Claude 的硬幣那條路走（「+1」、連吃、底欄數字）。
## 那家沒有額度 %（Antigravity、用 API key 的 Codex）：照枚數變胖、滿 deflate_counts 消風（同 CoopHen.token_fatness）；讀到 % 就換 % 管。
func _on_alt_tokens(n: int) -> void:
	if not cfg.bedtime:
		_end_session_wait()   # 用 API key 的 Codex、Antigravity 沒有額度：有硬幣就起床
	DailyBurn.add(String(_main_acct.get("id", "codex")), n)   # 分享胖胖卡上的「今天吃掉」：這家那本
	Telemetry.record_active_agent(String(_main_acct.get("id", "codex")))   # Steam stat: this agent is in use (a flag)
	hen.bond_eat(n)
	_alt_carry += n
	var coins := _alt_carry / cfg.tokens_per_count
	if coins <= 0:
		return
	_alt_carry -= coins * cfg.tokens_per_count
	var before := _count_total
	var total := before + coins
	hen.on_count(coins, total)
	_on_count(coins, total)
	if not _session_live:
		CoopHen.token_fatness(hen, cfg, before, total)
		_show_tokens()


## 那家一則回覆落地：啄一下、想事情的泡泡換燈泡／噗（同 CoopHen._on_reply）。
func _on_alt_reply() -> void:
	hen.on_tick(1)
	hen.think_reply(1)


func _on_alt_state(s: String) -> void:
	if s != "idle" and not cfg.bedtime:
		_end_session_wait()
	hen.set_claude_state(s)
	_on_claude_state(s)   # 做完了叫一聲（同 Claude）


## 那家的額度（同 CoopHen._on_limits）：先處理用完／重置，再把管胖瘦的那個 % 交給 _on_session_usage（血條、肥度、第一筆起床都同 Claude）；
## 兩個額度都有時每週那個放進底欄的 Weekly 小格。
func _on_alt_limits(short: Dictionary, long: Dictionary, reached: bool) -> void:
	var drive := short if not short.is_empty() else long
	var had_weekly := not _alt_weekly.is_empty()
	_alt_main = drive
	_alt_weekly = long if not short.is_empty() else {}
	_on_limit_nap(reached, CoopHen._reset_of_full(short, long), false)
	if had_weekly != (not _alt_weekly.is_empty()):
		_apply_weekly_boxes()
	if not _alt_weekly.is_empty():
		var w: Dictionary = _weekly[SessionUsage.WEEKLY_ALL]
		w["pct"] = float(_alt_weekly.pct)
		w["resets_at"] = float(_alt_weekly.resets_at)
		w["shown"] = -2
		w["box"].set_pct(float(_alt_weekly.pct))
	if drive.is_empty():
		return
	_session_shown = -2
	_on_session_usage(float(drive.pct), float(drive.resets_at))


## 主視窗這隻的羽毛色：照她跟的那個帳號（那家的色盤、它的字母；Accounts.FEATHERS）。
func _main_feather() -> Color:
	var a := _main_acct if not _main_acct.is_empty() else _default_claude()
	return Accounts.feather(String(a.get("service", "claude")), int(a.get("order", 0)))


## 好幾隻雞同時在：主視窗這隻的白羽毛換成她那家的顏色（其他每隻自己一種橘／藍紫／炭黑）；只剩一隻就換回白的（2026-11-23 David）。
func _apply_brand_colors() -> void:
	var c := _main_feather() if not _coops.is_empty() else Color(0, 0, 0, 0)
	hen.set_feather(c)
	_refresh_bed()


## 被子裡那隻照主視窗這隻現在的樣子重畫（2026-12-14 David：「睡著的時候換不了寵物」——換了角色但被子裡還是原來那隻）：
## 貼圖 = 現在這個角色的 bedtime.png（Hen.bedtime_texture）；羽毛色只染雞自己、而且要好幾隻雞同時在（同 _apply_brand_colors），
## 寵物睡著也是原本的顏色。剛蓋被子、換裝（_apply_equipment）、雞的數量變了都叫這個。沒在睡就不做事。
func _refresh_bed() -> void:
	if _bed == null:
		return
	var tex := hen.bedtime_texture()
	if tex != null:
		_bed.texture = tex
	var tint := hen.bedtime_tinted() and not _coops.is_empty()
	_bed.material = HenRig.feather_material(_main_feather()) if tint else null


## 設定頁「母雞」那排的勾勾框（2026-12-04 David：一排從左到右）：每家一格（Claude、Codex、Grok；試玩版沒有 Grok），這台電腦找不到的那家滑過去說一聲；
## 同一家有兩個以上帳號，那家改成每個帳號一格（「Codex A」「Codex B」）。勾著 = 那家（那個帳號）現在有雞。
func _hen_rows() -> Array:
	var rows := []
	var hens := Accounts.hens(cfg, _accounts)
	for s in Accounts.services():
		rows.append({"id": "agent:" + s, "label": Accounts.long_name(s), "on": hens.any(func(h): return h.service == s),
			"note": _hen_note(s), "count": Accounts.count(cfg, s), "tip": String(Accounts.TIPS.get(s, ""))})
	for s in Accounts.SOON:
		rows.append({"id": "agent:" + s, "label": String(Accounts.SOON[s]), "on": false, "soon": true})
	return rows


## What a hover on that agent's tick box says. Pet-Only Mode never looked for the agents, so it cannot say "not found".
func _hen_note(service: String) -> String:
	if cfg.pet_only:
		return "勾一個 AI agent 就離開純寵物模式"
	return "" if Accounts.found(_accounts, service) else "這台電腦還沒找到"


## 設定頁那幾排照現在的帳號、開關重做（真的在玩才有：測試、錄影的 Main 不動設定頁）。
## 只跟某家有關的那幾排（Claude 的 Weekly／Fable／自動繼續／免費重置券、Codex Weekly、Antigravity Weekly）：那家有雞才出（Dashboard.set_active_services）。
func _update_hen_rows() -> void:
	if _dash != null and get_tree().current_scene == self and not cfg.demo_accounts:
		_dash.hen_rows = _hen_rows()
		_dash.set_active_services(_active_services())


## 現在有雞的那幾家：{"claude": true, "codex": false, …}（Accounts.services() 每家一個鍵）。
func _active_services() -> Dictionary:
	var hens := Accounts.hens(cfg, _accounts)
	var out := {}
	for s in Accounts.services():
		out[s] = hens.any(func(h): return h.service == s)
	return out


## 設定頁「母雞」那排勾／取消一家（id = "agent:<家>"）：馬上出現或收掉、寫 window.json；
## 主視窗那隻關掉了就換下一隻住進主視窗（_sync_coops）。最後一隻不能關（2026-12-04：至少留一隻，不然蛋、收藏都沒地方放）。
func _on_hen_toggled(id: String, on: bool) -> void:
	var s := id.trim_prefix("agent:")
	if not s in Accounts.SERVICES:
		return
	if cfg.pet_only:   # ticking an agent in Settings = back to AI agents
		cfg.agents[s] = true
		_set_pet_only(false)
		cfg.save_window()
		return
	var was = cfg.agents.get(s)
	cfg.agents[s] = on
	if Accounts.hens(cfg, _accounts).is_empty():
		if was == null:
			cfg.agents.erase(s)
		else:
			cfg.agents[s] = was
		if _dash != null:
			_dash.refuse_hen(id, "至少要留一隻雞")
		return
	cfg.save_window()
	_sync_coops()
	_update_hen_rows()


## Pet-Only Mode on (AgentPicker) / off (an agent ticked in Settings), effective at once. The one pet stays in the main
## window under the default account, so her outfit, eggs and friendship carry over both ways. The caller saves cfg.
func _set_pet_only(on: bool) -> void:
	if on == cfg.pet_only:
		return
	cfg.pet_only = on
	_reset_feed()   # before the engine reopens: it reports at once whether Claude is busy
	engine.set_pet_only(on)
	if _auto != null:
		_auto.claude = engine.claude
	_accounts = Accounts.list(cfg)
	_sync_coops()   # also redraws the agent badge; an agent other than Claude takes the main window over here (_switch_feed)
	_sync_session()   # after that, as in _ready: when she follows another agent, Claude's % is not asked for
	if _alt == null:
		_combo.book = _book()
		if on:
			_end_session_wait()   # no "install Claude Code" hint: she is awake and hungry
		_on_snapshot(engine.fatness_level(engine.state.cycle_tokens)[0], engine.progress(), engine.state.egg_pending, engine.current_count())
		if not on and cfg.session_usage:
			_begin_session_wait()   # after the snapshot: under the blanket she would not take her size from the engine
	_apply_weekly_boxes()
	_refresh_ticket(true)
	_update_hen_rows()


## The DailyBurn book of the main window's pet: the default Claude, Pet-Only Mode's own, or the other agent's account.
func _book() -> String:
	if _alt != null:
		return String(_main_acct.get("id", "codex"))
	return TokenEngine.PET_BOOK if cfg.pet_only else "claude"


## 設定頁那家旁邊的 1／2／3（2026-12-05 David）：那家要幾隻雞。多的照字母拿下一個帳號，沒有就先給一隻蓋被子等的（Accounts.hens）。
func _on_hen_count(service: String, n: int) -> void:
	cfg.hen_count[service] = clampi(n, 1, Accounts.MAX_HENS)
	cfg.save_window()
	_sync_coops()
	_update_hen_rows()


## 第一次開（或 --agent-picker）要不要先問用哪幾個 AI：真的在玩（主場景、內建引擎、不是截圖、錄影用的假帳號）才問。
func _picker_wanted() -> bool:
	return _may_ask() and (not cfg.agents_picked or cfg.agent_picker)


## The first-launch windows only open in real play: main scene, built-in engine, not a screenshot / replay / fake accounts.
## Tests, recorders and --tail runs never get one (nothing waits on a click).
func _may_ask() -> bool:
	return get_tree().current_scene == self and not cfg.use_tailer and cfg.replay_dir == "" and cfg.screenshot_path == "" \
		and not cfg.demo_accounts


## Step 2 of the first launch (2026-12-13 David): pick a starter pet. New players only (cfg.starter_picked; an existing
## window.json without the key = already done), or --starter-picker to preview.
func _starter_wanted() -> bool:
	return _may_ask() and (not cfg.starter_picked or cfg.starter_picker)


## Open the StarterPicker in the middle of the screen. Returns false (and marks it done) when there is nothing to pick:
## no prize catalog or no pet pack in this build.
func _open_starter() -> bool:
	var pets: Array = StarterPicker.eligible(source.prizes, cfg.accessory_dir) if source != null else []
	if pets.is_empty() or source.inventory == null:
		cfg.starter_picked = true
		if FileAccess.file_exists(cfg.window_path):
			cfg.save_window()
		return false
	var agents := _starter_agents()
	_starter = StarterPicker.new()
	_starter.setup(pets, cfg.hen_dir, cfg.accessory_dir, agents, cfg.pet_only)
	_starter.picked.connect(_on_starter_picked)
	add_child(_starter)
	_starter.open_on(_pick_screen, _ui)
	Onboard.mark("starter")
	print("[starter] asking for a starter pet for %s (%d pets + the hen)" % [", ".join(agents), pets.size()])
	return true


## The AI agents that get a starter pet, in Accounts order: the ones that have a hen now (ticked in the AgentPicker /
## cfg.agents; an agent never asked about counts when it is on this computer). None = just Claude.
func _starter_agents() -> Array:
	var out: Array = []
	for h in Accounts.hens(cfg, _accounts):
		if not out.has(String(h.service)):
			out.append(String(h.service))
	return out if not out.is_empty() else ["claude"]


## Starter pets picked (picks: agent -> pet id, "" = Hen): each pet is unlocked for free (Inventory.grant_starter) and
## put on that agent's hens only (every account of that agent); an agent that got the Hen is left as it is.
## Then the hens come out (_finish_picking).
func _on_starter_picked(picks: Dictionary) -> void:
	if _starter != null and AppConfig.live_game():   # open-source edition (v0.3.1): feedback before the hens spawn
		_starter.show_waking()
		await get_tree().process_frame
		await get_tree().process_frame   # the first resumes before this frame is drawn; after the second it is on screen
	cfg.starter_picked = true
	cfg.save_window()
	if _starter != null:
		_starter.queue_free()
		_starter = null
	var items := {}   # agent -> prizes.json item, for the agents that got a pet
	for s in picks:
		Telemetry.record_starter_pet(String(picks[s]))
		var item: Dictionary = source.prizes.by_id.get(String(picks[s]), {}) if String(picks[s]) != "" else {}
		if not item.is_empty() and not StarterPicker.is_locked(item) and source.inventory.grant_starter(item):
			items[String(s)] = item
	print("[starter] picked: %s" % ", ".join(picks.keys().map(func(k): return "%s=%s" % [k, items[k].id if items.has(k) else "hen"])))
	Onboard.mark("starter_picked")
	_finish_picking()   # first: the inventory learns which accounts have a hen (_sync_outfit_accounts)
	if items.is_empty():
		return
	var ids: Array = source.inventory.active.duplicate()
	if ids.is_empty():
		ids = [String(_default_claude().id)]
	for id in ids:
		var service := String(id).get_slice("|", 0)   # account ids are "<agent>|<folder>" (Accounts.list)
		if items.has(service):
			source.inventory.equip("character", items[service], String(id))
	_apply_all_outfits("none")
	_sync_dash_preview()
	if _dash != null:
		_dash.refresh()


## 「你用哪幾個 AI？」（AgentPicker）開在主視窗要去的那個螢幕正中間：找得到的先勾好。選完之前其他的雞不開、主視窗停在畫面外（Windows，_unpark）。
func _open_picker(screen: int) -> void:
	var found := {}
	for s in Accounts.services():
		found[s] = Accounts.found(_accounts, s)
	_picker = AgentPicker.new()
	_picker.setup(Accounts.services(), found, hen.rig_dir(), cfg.agents, not cfg.strict_privacy)   # Strict Privacy Mode did not look for the agents
	_picker.picked.connect(_on_agents_picked)
	add_child(_picker)
	_picker.open_on(screen, _ui)
	Onboard.mark("picker")
	print("[agents] 問玩家用哪幾家（找到：%s）" % ", ".join(found.keys().filter(func(s): return found[s])))


## 選好了：存進 window.json，放雞出來、主視窗搬到右下角。
func _on_agents_picked(choice: Dictionary) -> void:
	for s in choice:
		if s != AgentPicker.PET_ONLY:
			cfg.agents[s] = bool(choice[s])
	_set_pet_only(bool(choice.get(AgentPicker.PET_ONLY, false)))
	cfg.agents_picked = true
	cfg.save_window()
	print("[agents] 選了：%s" % ", ".join(choice.keys().filter(func(s): return choice[s])))
	Onboard.mark("picked")
	if _picker != null:
		_picker.queue_free()
		_picker = null
	if _starter_wanted() and _open_starter():
		return   # step 2: the hens stay in until the starter pet is picked too
	_finish_picking()


## Both first-launch windows are done: let the hens out and move the main window to the bottom right.
func _finish_picking() -> void:
	_picking = false
	_sync_coops()
	_update_hen_rows()
	if _unpark_screen >= 0:
		_unpark(_unpark_screen)
	else:
		_place_coops()


## Claude 的總狀態變了：忙了 DONE_MIN_BUSY_SEC 以上、直接從忙變閒 = 做完一件事 → 叫一聲（2026-11-27 Clawd on Desk 研究：
## 放著 Claude 跑、跑去滑網頁就忘了回來）。從「在等你」變閒（你按 Esc 取消）不叫：你人就在那裡。「?」那聲在 Hen（換泡泡時）。
## 設定頁開關、總靜音在 Sfx 擋；最多 20 秒響一次（Sfx 的 gap）。
func _on_claude_state(s: String, at := -1.0) -> void:
	var now := at if at >= 0.0 else Time.get_ticks_msec() / 1000.0   # at：測試塞假的時間
	if s == "idle":
		if _claude_was == "busy" and _claude_busy_at >= 0.0 and now - _claude_busy_at >= DONE_MIN_BUSY_SEC:
			Sfx.play("done")
		_claude_busy_at = -1.0
	elif _claude_busy_at < 0.0:
		_claude_busy_at = now
	if s == "idle" and _claude_was != "idle":
		_order_task_done(_main_id)   # 做完一件事：看要不要照用量換位置
	_claude_was = s


## 「?」冒出來時點雞或泡泡：把在等你的那個 Claude 的視窗拉到前面（2026-11-27 Clawd on Desk 研究；先做 Windows）。
## 讀 Claude 的狀態檔（tail 模式沒有引擎，所以這裡自己讀；只開「數字.json」，不碰 .key）：status = waiting、最近變的那個 session，
## 它的 pid 交給小幫手往上找終端機／VS Code 的視窗，標題有那個 session 資料夾名的優先（VS Code 開好幾個視窗時）。
func _jump_to_waiting() -> void:
	if cfg != null and not cfg.reads_agents():
		return   # Strict Privacy Mode / Pet-Only Mode: ~/.claude/sessions is never read (no "?" jump)
	if _jump_status == null:
		_jump_status = ClaudeStatus.new(TokenEngine.claude_dir())
	_jump_status.poll(int(Time.get_unix_time_from_system() * 1000.0))
	var best := {}
	for st in _jump_status.sessions():
		if String(st.status) == "waiting" and int(st.pid) > 0 and (best.is_empty() or int(st.at) > int(best.at)):
			best = st
	if best.is_empty():
		print("[jump] 沒有在等你的 Claude session")
		return
	var folder := String(best.cwd).replace("\\", "/").get_file()
	print("[jump] pid %d（%s）" % [int(best.pid), folder])
	_pass.focus_process(int(best.pid), folder)


## 會議模式（2026-11-27 Clawd on Desk 研究：分享螢幕時把雞跟泡泡藏起來，時間到自己回來）：關面板、視窗搬到畫面外
## （同開場的 park；其他帳號的雞視窗收起來）、音效全停。藏著時工作列右下角（Mac 是選單列）有個小圖示，點一下馬上回來。
## 吃幣、計時照常（回來時該胖就胖）。不存檔：藏著時關掉遊戲，下次開就照常出現。再按一次 = 從現在重算。
func _start_meeting(minutes: int) -> void:
	_finish_slide()   # 換位置換到一半：先到位（走路的視窗收掉）再藏
	if _dash.visible:
		_dash.close()
	if _meeting_until <= 0.0:
		_meeting_pos = DisplayServer.window_get_position()
		DisplayServer.window_set_position(Vector2i(-20000, -20000))
		for c: CoopHen in _coops:
			c.hide()
		Sfx.stop_all()
		Sfx.hush = true
		_meeting_tray = StatusIndicator.new()
		_meeting_tray.icon = load("res://assets/icon.png")
		_meeting_tray.pressed.connect(func(_button: int, _pos: Vector2i) -> void: _end_meeting())
		add_child(_meeting_tray)
	_meeting_until = Time.get_unix_time_from_system() + minutes * 60.0
	var local := Time.get_datetime_dict_from_unix_time(int(_meeting_until) + int(Time.get_time_zone_from_system().get("bias", 0)) * 60)
	_meeting_tray.tooltip = Lang.t("Token Eater：母雞藏到 %02d:%02d，點一下叫她回來") % [local.hour, local.minute]
	print("[meeting] 藏 %d 分鐘" % minutes)


## 會議模式結束（時間到、或點了小圖示）：視窗放回原處、其他雞回來、音效恢復、小圖示拿掉。
func _end_meeting() -> void:
	if _meeting_until <= 0.0:
		return
	_meeting_until = 0.0
	Sfx.hush = false
	DisplayServer.window_set_position(_meeting_pos)
	for c: CoopHen in _coops:
		c.show()
	_place_coops()
	if _meeting_tray != null:
		_meeting_tray.queue_free()
		_meeting_tray = null
	print("[meeting] 回來了")


## 設定頁「Claude 做完、問你時叫一聲」開／關：寫 window.json（Sfx 每次播都看 cfg.alert_sound）。
func _on_alert_toggled(on: bool) -> void:
	cfg.alert_sound = on
	cfg.save_window()
	cfg.save_window()


## 開場：視窗在畫面外畫好兩幀（第一幀可能還是空的）才搬到右下角。
## 保險：1 秒內沒畫出兩幀（例如系統判定視窗不用畫）也照樣搬回來，雞不能卡在畫面外。
func _place_window_after_first_frame(screen: int) -> void:
	get_tree().create_timer(1.0).timeout.connect(_unpark.bind(screen))
	for i in 2:
		await RenderingServer.frame_post_draw
	_unpark(screen)


func _unpark(screen: int) -> void:
	if not _parked:
		return
	if _picking:   # 還在選用哪幾個 AI：選完（_on_agents_picked）才搬進來
		_unpark_screen = screen
		return
	_parked = false
	_place_window_bottom_right(screen)
	Onboard.mark("window")
	if cfg.open_panel:
		_open_dashboard()


## 雞窩矩形（World 座標）。
func _nest_rect() -> Rect2:
	return nest.get_transform() * nest.get_rect() if nest.texture else Rect2(nest.position, Vector2.ZERO)


## 會接滑鼠的每一塊（視窗座標）：雞、窩、蛋、獎品卡、底欄、券、睡著的提示（手上有券時）。Dashboard 是另一個視窗，不在這裡管。
func _hit_areas() -> Array[PackedVector2Array]:
	var boxes := _ticket_areas(self)
	boxes.append(_bar_rect())
	if _nap_panel != null and _ticket_mine():
		boxes.append(_nap_panel.get_rect())
	if _session_wait != null and _wait_tip.text != "":
		boxes.append(_session_wait.get_rect())
	var on_world: Array[Rect2] = [hen.think_rect(), hen.hungry_rect()]
	if _egg != null and not _egg.hatching:
		on_world.append(_egg.hit_rect())
	if _card_alive() and _card.visible:
		on_world.append(_card.hit_rect())
	if _fusion_egg != null and _fusion_egg.can_open():
		on_world.append(_fusion_egg.hit_rect())
	for r in on_world:
		boxes.append(world.global_transform * r)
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


## 這個視窗座標點有沒有落在會接滑鼠的東西上。
func _hit_at(win_point: Vector2) -> bool:
	return PetShape.hit(_hit_areas(), win_point)


## 游標在主視窗的哪裡（介面座標）。
func _mouse_point() -> Vector2:
	return Vector2(WinPassthrough.mouse_position() - DisplayServer.window_get_position()) / get_window().content_scale_factor


## 每幀依全域游標位置切整窗穿透旗標；按著雞／拖曳中整窗都接。
func _update_passthrough() -> void:
	var win_point := _mouse_point()
	if _egg != null:   # 滑鼠在蛋上：蛋一直抖、變亮（Juice.EGG D）
		_egg.set_hover(egg_hover_override == 1 if egg_hover_override >= 0 else _egg_at(world.to_local(win_point)) != null)
	if _fusion_egg != null:   # 滑鼠在合成蛋上：跟金蛋一樣一直抖、變亮
		_fusion_egg.set_hover(_fusion_egg_at(world.to_local(win_point)))
	_rub_at(win_point)
	if WinPassthrough.by_areas():
		_pass.set_areas(_hit_areas())
		return
	var want := not (_press_armed or _hit_at(win_point))
	if want == _passthrough:
		return
	_passthrough = want
	_pass.set_passthrough(want)


## The mouse is here (window coordinates) and no button holds the pet: back and forth over her head = rubbing her (Hen.rub).
func _rub_at(win_point: Vector2) -> void:
	if not _press_armed:
		hen.rub(world.to_local(win_point))


# ---------------------------------------------------------------- 動態 FPS（2026-12-17 perf-lag-fix）

## 這次要不要管 Engine.max_fps：真的在玩（主場景、有視窗、不是回放／截圖），命令列也沒自己給 --fixed-fps／--max-fps。
func _fps_wanted() -> bool:
	if get_tree().current_scene != self or DisplayServer.get_name() == "headless" or cfg.replay_dir != "" or cfg.screenshot_path != "":
		return false
	return not (AppConfig.engine_flag("--fixed-fps") or AppConfig.engine_flag("--max-fps"))


static func desired_fps(active: bool) -> int:
	return ACTIVE_FPS if active else IDLE_FPS


## 這一格的 FPS 上限：有動靜就 ACTIVE_FPS 並重新撐滿 ACTIVE_HOLD_SEC；沒動靜先撐完 hold 才降到 IDLE_FPS（不會一停就頓）。
func fps_target(active: bool, delta: float) -> int:
	if active:
		_fps_hold = ACTIVE_HOLD_SEC
	else:
		_fps_hold = maxf(_fps_hold - delta, 0.0)
	return desired_fps(active or _fps_hold > 0.0)


## 每格：照 fps_active 換上限，變了才寫 Engine.max_fps。
func _update_fps(delta: float) -> void:
	if not _fps_live:
		return
	var want := fps_target(fps_active(), delta)
	if want != _fps_now:
		_fps_now = want
		Engine.max_fps = want


## 現在要不要跑滿 ACTIVE_FPS：游標在主視窗或任何一隻的視窗上（滑過、穿透切換、點、拖都要跟手），
## 或有任何一隻沒在歇著、有動畫／介面在動（走路換位置、整排滑、合成的材料在飛、獎品卡、券在繞、小夥伴、血條在填、連吃、俏皮話、
## 收藏頁、第一次開的選擇畫面）。
func fps_active() -> bool:
	var mouse := WinPassthrough.mouse_position()
	if fps_hover_override == 1 or (fps_hover_override < 0 and _mouse_on_main(mouse)):
		return true
	if fps_hover_override == 0:
		mouse = Vector2i(-100000, -100000)   # 測試：當作游標不在任何一個視窗上（其他的雞也一樣）
	if _dragging or _press_armed:
		return true
	if hen != null and not hen.resting():
		return true
	if is_instance_valid(_walk) or not _slide.is_empty() or is_instance_valid(_flight) or _reveal_alive() \
			or (_ticket_fly_tw != null and _ticket_fly_tw.is_valid()):
		return true
	if _chicks != null and _chicks.count() > 0:
		return true
	if _usage_bar != null and _usage_bar.is_processing():
		return true
	for key in _weekly:
		var box = _weekly[key].get("box")
		if box != null and (box as Control).is_processing():
			return true
	if (_combo != null and _combo.count > 0) or (_quips != null and _quips.showing()):
		return true
	if (_dash != null and _dash.visible) or _picker != null or _starter != null:
		return true
	for c in _coops:
		if is_instance_valid(c) and (c as CoopHen).fps_active(mouse):
			return true
	return false


func _mouse_on_main(mouse: Vector2i) -> bool:
	return is_inside_tree() and Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size()).has_point(mouse)


## 套用縮放（寫進 cfg.zoom，不存檔）：整隻寵物放大、視窗跟著變大、右下角不動。倍率吸到 0.25 一格，最大到 _zoom_cap（視窗塞得進螢幕）。
## 視窗寬度不小於底欄（BAR_MIN_W）；多出來的寬度留在左邊，World 靠右貼齊，雞還是在右下角。
## 整隻寵物一起放大（2026-12-05 David 選「Whole pet scales」：「The bars should scale with the hens」）：
## 雞、窩、底欄、氣泡在螢幕上都放大 pet = 電腦的顯示比例 _ui × 大小 zoom 倍，比例永遠跟設計圖一樣。做法是整窗 content_scale_factor = pet
## （字用放大後的解析度重畫，照樣銳利）、World 不另外縮放。以前（2026-11-21 Daniel 的顯示比例）只有底欄、字跟著顯示比例、雞只看 zoom，
## 200% 的螢幕上底欄比雞大一倍。測試、錄影（腳本自己生 Main，_owns_scale = false）照舊：整窗 1、World 放大 zoom 倍。
func _apply_zoom(z: float) -> void:
	var in_line := _coops_in_line()   # 其他帳號的雞：改完大小，還排在隊伍裡的重新貼好（_reline_coops）
	var cap := _zoom_cap()
	cfg.zoom = AppConfig.snap_zoom(z, cap)
	var pet := _ui * cfg.zoom   # 雞在螢幕上放大幾倍（_owns_scale = false 時 _ui = 1）
	var k := pet if _owns_scale else 1.0   # 整窗 content_scale_factor：介面座標 1 = 實際 k px
	if _owns_scale:
		get_window().content_scale_factor = k
	world.scale = Vector2.ONE * pet / k
	var old_size := DisplayServer.window_get_size()
	var world_px := Vector2i((Vector2(BASE_WINDOW) * pet).round())   # 雞的那塊（實際 px）
	_strip_applied = _line_strip()
	var new_size := Vector2i(maxi(world_px.x, ceili(BAR_MIN_W * k)), world_px.y + ceili(_strip_applied * k))
	world.position.x = float(new_size.x - world_px.x) / k
	for c: CoopHen in _coops:
		c.strip_min = _strip_applied
		c.apply_zoom(cfg.zoom, _ui)
	if new_size != old_size:
		var pos := DisplayServer.window_get_position()
		DisplayServer.window_set_size(new_size)
		if DisplayServer.get_name() == "X11":
			get_window().size = new_size   # Godot's X11 does not tell the root Window: it went on drawing the old size, without the bar
		DisplayServer.window_set_position(pos + old_size - new_size)
	_reline_coops(in_line)
	if _dash != null:
		_dash.set_zoom(cfg.zoom, cap)


## 大小最大到哪：整隻寵物一起放大之後，雞的視窗（雞那塊＋最高的那條底欄，含其他帳號的雞）要塞得進這個螢幕的可用高度
## （200% 的筆電 2880×1800 上 200% 會比螢幕高一倍，最大就是 125%）。測試、錄影不管螢幕。
func _zoom_cap() -> float:
	if not _owns_scale or DisplayServer.get_name() == "headless":
		return AppConfig.ZOOM_MAX
	var usable := DisplayServer.screen_get_usable_rect(maxi(_ui_screen, 0))
	if usable.size.y <= 0:
		return AppConfig.ZOOM_MAX
	var strip := float(_line_strip())
	var per := (BASE_WINDOW.y + strip) * _ui   # 大小 100% 時的視窗高（實際 px）
	var room := float(usable.size.y - BOTTOM_MARGIN) / per
	return AppConfig.floor_zoom(room)


## 主視窗拖到另一個顯示比例不同的螢幕（例如筆電 200% 接外接螢幕 100%）：介面改用那個螢幕的比例重排（右下角不動）；雞的大小不變。
## 拖曳中先不動（視窗一改大小，游標跟視窗的相對位置就跑掉），放開之後下一幀才換。
func _follow_screen_scale() -> void:
	if not _owns_scale or _parked or _dragging:
		return
	var screen := DisplayServer.window_get_current_screen()
	if screen == _ui_screen:
		return
	_ui_screen = screen
	var s := UiScale.for_screen(screen)
	if is_equal_approx(s, _ui):
		return
	print("[main] 換到螢幕 %d：介面顯示比例 %.2f → %.2f" % [screen, _ui, s])
	_ui = s
	_apply_zoom(cfg.zoom)


## 主視窗的大小，用介面座標（實際 px ÷ 整窗放大倍率）：Control 的位置、World.to_global 都是這個座標。
func _win_size() -> Vector2:
	return Vector2(DisplayServer.window_get_size()) / get_window().content_scale_factor


## 主視窗裡的一點（介面座標）→ 螢幕 px：Dashboard 開在雞頭上、合成材料飛向喙尖用。
func _to_screen(p: Vector2) -> Vector2:
	return Vector2(DisplayServer.window_get_position()) + p * get_window().content_scale_factor


# ---------------------------------------------------------------- dashboard window

func _build_dashboard() -> void:
	_dash = Dashboard.new()
	_dash.apply_requested.connect(_on_settings_apply)
	_dash.snap_requested.connect(_place_window_bottom_right)
	_dash.quit_requested.connect(_quit)
	_dash.autostart_toggled.connect(_on_autostart_toggled)
	_dash.weekly_toggled.connect(_on_weekly_toggled)
	_dash.hen_toggled.connect(_on_hen_toggled)
	_dash.hen_count_changed.connect(_on_hen_count)   # 設定頁雞那幾排：找到帳號之後才有（_update_hen_rows）
	_dash.alert_toggled.connect(_on_alert_toggled)
	_dash.hungry_toggled.connect(_on_hungry_toggled)
	_dash.quips_toggled.connect(_on_quips_toggled)
	_dash.dna_seed = cfg.dna_seed
	_dash.meeting_requested.connect(_start_meeting)
	_dash.language_changed.connect(_on_language_changed)
	_dash.sound_changed.connect(_on_sound_changed)
	_dash.reset_reminders_toggled.connect(_on_reset_reminders_toggled)
	_dash.reset_restore_requested.connect(_on_reset_restore)
	_dash.equip_requested.connect(_on_equip_requested)
	_dash.unequip_requested.connect(_on_unequip_requested)
	_dash.custom_pets_reload_requested.connect(reload_custom_pets)
	_dash.preview_toggled.connect(_on_preview_toggled)
	_dash.wear_requested.connect(_on_wear_requested)
	_dash.preview_cancelled.connect(_on_preview_cancelled)
	_dash.hen_selected.connect(_on_dress_selected)
	_dash.craft_requested.connect(_on_craft_requested)
	_dash.demo_pressed.connect(_pump_demo)   # 合不成（放不進去之類）就換下一個；合成了她在演、收藏頁鎖著，那裡什麼都不做
	_dash.share_requested.connect(_share_card)
	_dash.share_preview_requested.connect(_share_preview)
	_dash.share_style_changed.connect(func(s: String) -> void:
		cfg.share_style = s
		cfg.save_window())
	_dash.set_hidden(_arriving)   # 還在路上的獎品（卡還沒飛進 ≡、合成蛋還沒開）收藏頁先不列
	add_child(_dash)


## 底欄 ≡（唯一入口，2026-09-18 使用者定：點雞不開）；再按一次就關（2026-11-23 David）：開著（沒最小化）就關，跟按 X 一樣（合成格取回、試穿取消）；沒開或最小化就照舊開／叫回來。
func _toggle_dashboard() -> void:
	if _dash.visible and _dash.mode != Window.MODE_MINIMIZED:
		_dash.close()
	else:
		_open_dashboard()


## Dashboard 開在雞頭正上方（螢幕座標），停在上次看的分頁（第一次是收藏）；已開著就拉到前面。
func _open_dashboard() -> void:
	var head := Vector2i(_to_screen(world.to_global(hen.head_point())).round())
	var hen_bottom := int(_to_screen(world.to_global(hen.hit_rect().end)).y)
	_dash.set_data(source.inventory, source.prizes, cfg.accessory_dir, cfg.hen_dir)
	_sync_dash_hens()
	if _steam != null:
		engine.refresh_items()   # 跟 Steam 對一次（最多一分鐘一次）：交易來的、別台電腦合成的
	for key in AppConfig.WEEKLY_JSON:   # Claude 的 Weekly、Fable，Codex、Antigravity 的 Weekly
		_dash.set_weekly(key, bool(cfg.weekly.get(key, AppConfig.WEEKLY_DEFAULT[key])))
	_update_hen_rows()   # 雞那幾排照現在的開關重做
	_dash.set_alert(cfg.alert_sound)
	_dash.set_hungry(cfg.hungry_nudge)
	_dash.set_quips(cfg.quips_enabled)
	_dash.share_style = cfg.share_style
	_dash.set_language(cfg.language)
	_dash.set_sound(cfg.sound, cfg.volume)
	_dash.set_autostart(Autostart.is_enabled())   # 以系統那邊的檔為準：玩家可能從系統設定刪掉了
	_sync_dash_reset()
	_dash.zoom_max = _zoom_cap()
	_dash.open_at(head, cfg.zoom, hen_bottom, _panel_scale(), _hen_rects())


## 設定面板放大幾倍：跟著雞一起（電腦的顯示比例 × 大小，2026-12-05 David「the settings panel should also scale」），
## 但不小於顯示比例的 PANEL_MIN_SIZE（大小 25%、50% 時字會小到看不清楚）。螢幕放不下再由 Dashboard 縮（UiScale.fit）。
func _panel_scale() -> float:
	return _ui * maxf(cfg.zoom, PANEL_MIN_SIZE)


## 每隻雞（雞＋窩）在螢幕上的框（實際 px）：設定面板、合成視窗擺的時候不能蓋到（2026-12-05 David：「never cover the hen」）。
func _hen_rects() -> Array:
	var out := [_screen_rect(hen.hit_rect().merge(_nest_rect()))]
	for c: CoopHen in _coops:
		if c.visible:
			out.append(c.hen_screen_rect())
	return out


## World 座標的框 → 螢幕 px。
func _screen_rect(r: Rect2) -> Rect2i:
	var a := _to_screen(world.to_global(r.position))
	var b := _to_screen(world.to_global(r.end))
	return Rect2i(Vector2i(a.round()), Vector2i((b - a).round()))


## 設定頁「開機時自動打開」：寫／刪登入項目（Autostart），再照實際結果回報勾選框。
func _on_autostart_toggled(on: bool) -> void:
	var err := Autostart.set_enabled(on)
	if err != "":
		print("[autostart] %s" % err)
	_dash.set_autostart(Autostart.is_enabled(), err)


## 設定頁切語言：畫面上的 Label／Button 自己換；底欄計時、氣泡倒數下一秒就是新語言；面板裡組出來的字重畫。寫 window.json。
func _on_language_changed(choice: String) -> void:
	cfg.language = choice
	cfg.language_once = ""
	Lang.apply(choice)
	_timer_shown = -2
	_timer_text = ""
	_session_shown = -2
	for key in SessionUsage.WEEKLY_KEYS:
		_weekly[key]["shown"] = -2
	_dash.relabel()
	_update_nap_text()
	_show_wake_hint()
	_ticket_tip_sec = -2
	cfg.save_window()


## 設定頁音效那排：開關、音量（放開滑桿才發）。立刻生效、寫 window.json；有開就咯一聲讓人聽聽多大聲，
## 關掉就連正在響的也馬上停（2026-11-11 David：上班時不能突然出聲）。
func _on_sound_changed(on: bool, volume: float) -> void:
	cfg.sound = on
	cfg.volume = volume
	cfg.save_window()
	if on and volume > 0.001:
		Sfx.play("cluck")
	else:
		Sfx.stop_all()


## Open-source edition (v0.3.1): there is no "Auto-continue Claude" (the Settings row is gone). The game never writes
## ~/.claude/settings.json, never installs claude-auto-retry and never reopens Claude windows: it is read-only on
## ~/.claude. The hen still naps when Claude hits a usage limit (AutoContinue only watches the session % for that).
## AutoContinue.note (status text for the removed row) is just remembered here.
func _set_auto_status(text: String) -> void:
	_auto_status = text


## 設定頁大小那排按了 − 或 +：套用並寫 window.json。
func _on_settings_apply(z: float) -> void:
	_apply_zoom(z)
	cfg.save_window()
	var head := Vector2i(_to_screen(world.to_global(hen.head_point())).round())
	var hen_bottom := int(_to_screen(world.to_global(hen.hit_rect().end)).y)
	_dash.rescale(_panel_scale(), head, hen_bottom, _hen_rects())   # 面板跟著雞一起變大變小；變大的雞不能被它蓋到


## 收藏頁的分享面板「複製圖片」「分享」（2026-12-04 上市計畫 build the viral loop）：把剛剛預覽的那張（同一個樣子；沒有就照她現在的樣子重畫）
## 存到圖片資料夾；how = copy 放進剪貼簿，share 開系統的分享視窗（擺在收藏頁中間）；面板上寫一句結果（ShareCard.gd）。style 空 = cfg.share_style。
func _share_card(style := "", how := "copy") -> void:
	if _share != null or source.inventory == null:
		return
	if style == "":
		style = cfg.share_style
	var data := _share_data()
	_share = ShareCard.new()
	add_child(_share)
	_dash.share_status(Lang.t("做卡中…"), 10.0, false)
	var img: Image = _share_last.get("img") if _share_last.get("style") == style else null
	if img == null:
		img = await _share.render(data, style)
	var res: Dictionary = await _share.deliver(img, data, "", how == "copy")
	_share.queue_free()
	_share = null
	var path := String(res.path)
	if path == "":
		_dash.share_status(Lang.t("存不了卡片"))
	elif how == "share":
		match ShareCard.open_share(path, _dash.position + _dash.size / 2):
			"sheet":
				_dash.share_status(Lang.t("選一個 app 分享！也存到 %s") % ShareCard.short_dir(path))
			"reveal":
				_dash.share_status(Lang.t("已存到 %s，在 Finder 裡按右鍵分享") % ShareCard.short_dir(path))
			_:
				_dash.share_status(Lang.t("已存到 %s") % ShareCard.short_dir(path))
	elif bool(res.copied):
		_dash.share_status(Lang.t("已複製！也存到 %s") % ShareCard.short_dir(path))
	else:
		_dash.share_status(Lang.t("已存到 %s") % ShareCard.short_dir(path))


## 這隻雞現在的卡片資料（她這一級、身上那套、窩）。胖瘦進度：session % 接手了看 %，不然看引擎的消風週期；
## tail 模式不知道（體重取那一級的中間）。今天吃掉多少、今天最好的連吃 = DailyBurn（只算遊戲開著時吃到的）。
func _share_data() -> Dictionary:
	var ratio := -1.0
	if _session_live:
		ratio = _session_pct / 100.0
	elif _alt == null and source == engine and engine.state != null:
		ratio = engine.progress()
	var agent := _book() if _alt == null else String(_main_acct.get("service", "codex"))   # 主視窗那隻跟別家：卡上寫那家、數字是那家那本
	var book := _book()
	var outfit: Dictionary = source.inventory.outfit_of(_main_key())
	var data := ShareCard.make_data(agent, _look_of(outfit), hen, nest_front, ratio, cfg.fatness_ratios, DailyBurn.today(book),
		DailyBurn.best_combo(book), cfg.tokens_per_count, ShareCard.pet_name(source.prizes, String(outfit.get("character", ""))))   # the card names the pet that is on it
	var pet_id := String(outfit.get("character", ""))
	data["bond"] = PetBond.card(pet_id, PetDna.is_shiny(cfg.dna_seed, pet_id))   # footer: personality + friendship hearts (+ SHINY)

	return data


## 分享面板要看 style 那張：離屏畫一張（不存、不碰剪貼簿），送回收藏頁；記在 _share_last（按「複製圖片」就存這張，跟看到的一樣）。
## 同時只畫一張：畫的時候玩家又換了樣子，畫完接著畫最後要的那個。
func _share_preview(style: String) -> void:
	_share_want = style
	if _share_drawing or source.inventory == null:
		return
	_share_drawing = true
	while _share_want != "":
		var s := _share_want
		_share_want = ""
		var card := ShareCard.new()
		add_child(card)
		var img: Image = await card.render(_share_data(), s)
		card.queue_free()
		if img == null:
			continue
		_share_last = {"style": s, "img": img}
		var small := img.duplicate() as Image   # 縮成收藏頁那麼小要 mipmap，不然字會鋸齒；存檔的那張不動
		small.generate_mipmaps()
		var tex := ImageTexture.create_from_image(small)
		_dash.share_preview(s, tex)
	_share_drawing = false


## 放開左鍵（點哪裡都算，GUI 吃掉之前）：Windows 按下去就把主視窗拉到最上面了，主視窗不在最右邊（拖過）時要照左右重排。
## 拖完 = 玩家動作（別的平台也重排）；只是點一下 ≡ 之類的不拉（別的平台會把焦點從剛開的收藏頁搶回來）。
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and not _coops.is_empty():
		_queue_restack(_dragging)


## 用 _unhandled_input：底欄上的點擊先被 Control 吃掉，到這裡的才輪到雞／蛋／卡／拖曳。
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if _dash.visible:
			_dash.close()
		else:
			_quit()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_on_press(event.position)
		else:
			_on_release()
	elif event is InputEventMouseMotion and _press_armed:
		var moved := DisplayServer.mouse_get_position() - _press_screen
		if not _dragging and Vector2(moved).length() > DRAG_MIN_PX:
			_dragging = true
		if _dragging:
			DisplayServer.window_set_position(DisplayServer.mouse_get_position() - _drag_offset)


## 左鍵按下（視窗座標）：依序看獎品卡、蛋、雞、窩。雞與窩只能拖曳視窗，單點不做事。
func _on_press(win_point: Vector2) -> void:
	var p := world.to_local(win_point)
	if _card_at(p):
		_dismiss_card()
		return
	if _fusion_egg_at(p):
		_open_fusion_egg(_fusion_egg)
		return
	var e := _egg_at(p)
	if e != null:
		_open_egg(e)
		return
	if _ticket_at(p):
		_toggle_ticket_tip()
		return
	var on_hen := PetShape.hit(hen.hit_areas(), win_point)
	var on_bubble := hen.think_rect().has_point(p)
	_press_ask = _alt == null and (on_hen or on_bubble) and hen.think_mode() == "ask"   # 放開時（沒拖）跳到在等你的 Claude 視窗（跟別家時不跳）
	_press_pet = on_hen
	if on_hen:
		hen.touch(win_point)
		# 雷射眼之類有 flash_image 的配件閃一下（2026-10-07 David：咬一口或點雞才射）；有閃就「咻」，沒有就咯一聲
		# 2026-11-11 David：點雞時光束要亮到雷射音效播完（Sfx.length；沒有音效檔就用配件自己的 flash_sec）
		Sfx.play("laser" if hen.flash_accessories(Sfx.length("laser")) else "cluck")
	if on_hen or on_bubble or PetShape.hit(_hold_areas(), win_point):
		# 先不動視窗：移動超過 DRAG_MIN_PX 才開始拖
		_press_armed = true
		_dragging = false
		_press_screen = DisplayServer.mouse_get_position()
		_drag_offset = _press_screen - DisplayServer.window_get_position()   # 實際 px（win_point 是介面座標，放大後不一樣）


func _on_release() -> void:
	if _press_ask and not _dragging:
		_jump_to_waiting()
	elif _press_pet and not _dragging and cfg.pet_only:
		engine.feed_coin()   # Pet-Only Mode: every click tosses her a coin (petting her = rubbing her head, _rub_at)
	elif _press_pet and not _dragging:
		hen.click()   # one click = pet (heart); a second one within Hen.DOUBLE_CLICK_SEC = party dance
	_press_pet = false
	_press_ask = false
	_press_armed = false
	_dragging = false
