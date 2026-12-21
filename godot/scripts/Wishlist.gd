class_name Wishlist
extends RefCounted
## 試玩版裡的「把完整版加入願望清單」（2026-12-10 Neon 交接：Steam 的 Download Demo 上架前補上）。
## 只有試玩版（AppConfig.demo）有：正式版一律不出。目標一律是完整版 SteamItems.APP_ID（5574930），不是試玩版自己的 DEMO_APP_ID。
## 打開的方式：
##   1. Steamworks 有初始化、而且 Steam 覆蓋介面（overlay）開著 → activateGameOverlayToStore（不用離開遊戲，登入的帳號一鍵就加）。
##      2026-12-18：試玩版現在也叫 steamInitEx（AppConfig.steam_wanted：為了 Steam stats / A/B），收藏庫照舊走本機，
##      所以打包的試玩版 overlay 開著就走 1（第一次真機上架前要親眼看一次 overlay 在透明小視窗裡開得好不好）。
##   2. 不然開瀏覽器到商店頁 STORE_URL（乾淨的網址，不帶追蹤參數）。
## 畫在哪：收藏／設定面板（Dashboard）最下面一條小橫幅（Dashboard._wishlist_strip），每個分頁都看得到、不蓋到桌面上的雞。
## 數字（2026-12-18）：Dashboard 開著且橫幅在 = A/B 曝光（AbTest exp_wishlist_cta），按了 = stat_wishlist_clicked + 轉換，
## 當場 storeStats（Telemetry.flush(true)）。標題換哪一句見 Dashboard.wishlist_title。

const APP_ID := SteamItems.APP_ID   # 完整版；試玩版自己的 app id 沒有獨立商店頁（SteamItems.DEMO_APP_ID 的註解）
const STORE_URL := "https://store.steampowered.com/app/5574930/"
const OVERLAY_NONE := 0             # EOverlayToStoreFlag::k_EOverlayToStoreFlag_None（只打開商店頁，不加進購物車）


## 這一版要不要出願望清單的橫幅：只有試玩版。
static func shown() -> bool:
	return false   # open-source edition: no Steam wishlist banner


## 完整版的商店頁網址（瀏覽器那條路）。
static func url() -> String:
	return STORE_URL


## 打開完整版的商店頁。steam：GodotSteam 單例（null = 自己找 Engine 的 "Steam"；測試給假的）；
## open_url：測試用，代替 OS.shell_open。回傳走了哪條路："overlay" 或 "browser"。
static func open(steam = null, open_url := Callable()) -> String:
	if steam == null and Engine.has_singleton("Steam"):
		steam = Engine.get_singleton("Steam")
	if _overlay_ready(steam):
		steam.activateGameOverlayToStore(APP_ID, OVERLAY_NONE)
		print("[wishlist] Steam overlay → app %d" % APP_ID)
		return "overlay"
	if open_url.is_valid():
		open_url.call(STORE_URL)
	else:
		OS.shell_open(STORE_URL)
	print("[wishlist] 瀏覽器 → %s" % STORE_URL)
	return "browser"


## Steam 覆蓋介面用得了嗎：GodotSteam 有初始化才會回 true（沒 steamInitEx 過、Steam 沒開、玩家關掉 overlay 都是 false）。
static func _overlay_ready(steam) -> bool:
	if steam == null or not steam.has_method("isOverlayEnabled") or not steam.has_method("activateGameOverlayToStore"):
		return false
	return bool(steam.isOverlayEnabled())
