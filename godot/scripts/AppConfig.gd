class_name AppConfig
extends RefCounted
## 前端設定：從 repo 根的 config.json 讀 hen.*、counter.deflate_sec 與 events.heartbeat_sec。
## 預設由內建的 TokenEngine 直接監看 Claude Code 紀錄（M1.5，不需 monitor.py）。
## 命令列（測試用）：
##   godot --path godot -- --events=events.jsonl [--from-start] [--heartbeat=3]
##       改為 tail 事件檔（搭配 tools/fake_events.py）
##   godot --headless --path godot -- --replay=<紀錄目錄> [--replay-out=replay_events.jsonl]
##       把一份紀錄目錄結算成事件流後結束（tools/check_replay.sh 回歸測試）
##   godot --path godot -- --reset     清除計數、蛋計時器與統計後開始
##   godot --path godot -- --hud       顯示視窗上方的除錯狀態列（預設不顯示）
##   godot --path godot -- --screenshot=shot.png [--screenshot-sec=2]   開始 N 秒後把視窗畫面存成 PNG（含透明）後結束，檢查實際渲染用
##   godot --path godot -- --open-panel   一開始就打開 Dashboard
##   godot --path godot -- --no-session   這次不看 Claude session %（config session_usage 暫時關掉）：肥度照事件檔的 level，預覽 Lv2–4 用
##   godot --path godot -- --bedtime      一直停在待機畫面（蓋被子睡覺的雞），讀到 session % 也不醒：看 hen_bedtime.png 用
##   godot --path godot -- --character=dino   不管收藏庫，直接換成 assets/sprites/characters/dino/ 的角色包（粉絲角色預覽用）
##   godot --path godot -- --juice=level_up:C,deflate:off   這次的演出手感改用這幾組（蓋過 config.json 的 "juice"；組名見 Juice.gd）
##   godot --path godot -- --lang=en      這次的介面語言（en / zh / ja / ko / auto；不寫回 window.json，設定頁的選擇照舊）
##   godot --path godot -- --mute         這次不出聲（設定頁的音效開關照舊）
##   godot --path godot -- --ui-scale=1.5 介面（字、底欄、氣泡、收藏／設定視窗）這次當作顯示比例 150%，不看螢幕（UiScale.gd；在 100% 的螢幕上預覽用）
##   godot --path godot -- --steam        開發期也走 Steam 收藏庫（打包版一律走）：蛋、合成由 Steam 決定，收藏存 inventory.steam.json；
##       要先 python tools/get_godotsteam.py、Steam 開著登入、帳號在 Steamworks 合作夥伴群組（物品還是 Private 時）
##   godot --path godot -- --steam-grant=1002x10,1006   Steam 模式開發用：用 Steam 的開發者專用 GenerateItems 給自己這些 itemdef（合成測試）
##   godot --path godot -- --fake-limit=60   假裝額度用完：開遊戲 AutoContinue.FAKE_DELAY_SEC 秒後「到 100%」、再過 60 秒重置（看睡覺／鬧鐘、測重開 Claude）
##   godot --path godot -- --fake-weekly=60,5   假裝主視窗那隻的每週額度用了 60%、5 小時後重置（看「餓了」的泡泡 HungerNudge；可配 --no-session、--bedtime）
##   godot --path godot -- --fake-reset=2   假裝手上有免費重置券、N 天後到期（不看本機、不下載清單；看窩裡的券、雞叼券提醒用，可配 --fake-limit、--no-session）
##   godot --path godot -- --data-dir=<資料夾>   存檔、window.json、事件檔改放這裡（空資料夾 = 模擬全新玩家第一次開；量開場速度看 console 的 [onboard]）
##   godot --path godot -- --reopen-dry-run  自動繼續 Claude 要開終端機／裝 claude-auto-retry 時只印指令、不真的跑
##   godot --path godot -- --share-style=b   收藏頁相機「分享胖胖卡」這次用哪個樣子（a 母雞護照 / b 一個數字 / c 桌面快照 / d 母雞卡；預設 a，ShareCard.gd）
##   godot --path godot -- --reopen-only=<資料夾或 sessionId>  測重開用：只有在這個資料夾（含底下）／這個 session 的 Claude 才算被打斷
##       （別的真的 session 關掉也不會被重開；新資料夾會卡在 Claude 的「信任這個資料夾？」，所以通常在 repo 裡用 claude --session-id <uuid> 開一個、這裡給那個 uuid）
##   godot --path godot -- --demo-accounts  其他帳號的雞換成五隻假的（Claude B、Claude C、Codex A、Codex B、Grok；錄影用，不打端點、不寫 window.json；DemoSource.gd）
##   godot --path godot -- --grok-dir=fake_grok  Grok 那隻雞看假的 Grok 資料夾（python tools/fake_grok.py 寫的；GrokUsage.gd）
##   godot --path godot -- --antigravity-dir=fake_antigravity  Antigravity 那隻雞看假的資料夾（python tools/fake_antigravity.py 寫的；AntigravityUsage.gd）
##   godot --path godot -- --agent-picker 一開始照樣跳「你用哪幾個 AI」選擇畫面（新玩家才會自己跳；選了照常存進 window.json）
##   godot --path godot -- --starter-picker  open the first-launch "Pick your starter companion" window again (StarterPicker; the pick is applied and saved)
##   godot --path godot -- --demo         當試玩版跑（demo()：不走 Steam 收藏庫、沒有 Grok；打包的試玩版靠 "demo" 功能標籤，見 tools/build_steam.py --demo）
##   godot --path godot -- --ab=exp_wishlist_cta:B   force an A/B variant this run (AbTest; dev preview / screenshots only)
## 打包版（Steam）只認 PLAYER_ARGS：其他都是開發用，會讓人看到沒拿到的物品（--events、--character）或清掉進度（--reset）。
## 2026-12-18 security pass: every flag the game reads goes through cli_args() / has_flag() / flag_value() below, which drop
## everything but PLAYER_ARGS in a shipped build (filter_args). Never call OS.get_cmdline_user_args() / get_cmdline_args()
## anywhere else (tools/release_audit.py check 8 fails the build if a script does). Dev-only code paths also test
## allow_dev_flag(), so a flag that slips into PLAYER_ARGS by mistake still cannot switch a dev feature on.

const PLAYER_ARGS := ["--lang=", "--mute", "--open-panel", "--ui-scale=", "--strict-privacy", "--otel-port="]   # display / accessibility + privacy (open-source edition)
## Godot's own engine flags we look at (Main._fps_wanted: stay out of the way of a fixed FPS). The engine applies them
## itself in every build; reading them unlocks nothing. engine_flag() only answers for these.
const ENGINE_ARGS := ["--max-fps", "--fixed-fps"]

## 視窗縮放的合法範圍：設定面板的滑桿與 Main 的 _apply_zoom 都以這裡為準（zoom 是設定值，範圍屬於它、不屬於編輯它的 UI）。
const ZOOM_MIN := 0.25   # 2026-09-18 由 0.5 下修（Dashboard 設計稿：25%–200%）
const ZOOM_MAX := 2.0
const ZOOM_STEP := 0.25
const ZOOM_STEPS: Array[float] = [0.25, 0.33, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0]


## Snap z to the nearest ZOOM_STEPS value that fits within cap.
static func snap_zoom(z: float, cap := ZOOM_MAX) -> float:
	var hi := maxf(cap, ZOOM_MIN)
	var best := ZOOM_MIN
	var best_d := INF
	for s in ZOOM_STEPS:
		if s > hi + 0.001:
			break
		var d := absf(z - s)
		if d < best_d:
			best_d = d
			best = s
	return best


## Largest ZOOM_STEPS value that fits in room (clamped to ZOOM_MIN..ZOOM_MAX).
static func floor_zoom(room: float) -> float:
	var out := ZOOM_MIN
	for s in ZOOM_STEPS:
		if s <= room + 0.001:
			out = s
	return clampf(out, ZOOM_MIN, ZOOM_MAX)


## Step current zoom up (dir > 0) or down (dir < 0) along ZOOM_STEPS within cap.
static func step_zoom(current: float, dir: int, cap := ZOOM_MAX) -> float:
	var hi := maxf(cap, ZOOM_MIN)
	if dir > 0:
		for s in ZOOM_STEPS:
			if s > current + 0.001 and s <= hi + 0.001:
				return s
		return snap_zoom(current, hi)
	if dir < 0:
		for i in range(ZOOM_STEPS.size() - 1, -1, -1):
			var s := ZOOM_STEPS[i]
			if s < current - 0.001:
				return s
		return ZOOM_MIN
	return snap_zoom(current, hi)
## 設定頁的 Weekly 細條開關（cfg.weekly 的鍵）：Claude 兩個（SessionUsage.WEEKLY_ALL／WEEKLY_FABLE）＋ Codex、Antigravity 各一個（2026-12-06 Boss 交接單 4.2）。
const WEEKLY_CODEX := "codex_weekly"
const WEEKLY_ANTIGRAVITY := "antigravity_weekly"
const WEEKLY_JSON := {SessionUsage.WEEKLY_ALL: "weekly_all", SessionUsage.WEEKLY_FABLE: "fable_weekly",
	WEEKLY_CODEX: "codex_weekly", WEEKLY_ANTIGRAVITY: "antigravity_weekly"}   # window.json 裡的欄位名
## 沒存過的預設：Claude 那兩個照舊關著；Codex、Antigravity 開著（讀到每週 % 就直接出 5 px 細條，不用設定）。
const WEEKLY_DEFAULT := {SessionUsage.WEEKLY_ALL: false, SessionUsage.WEEKLY_FABLE: false, WEEKLY_CODEX: true, WEEKLY_ANTIGRAVITY: true}

var events_path: String
var use_tailer := false
var from_start := false
var reset := false
var show_hud := false
var screenshot_path := ""
var screenshot_sec := 2.0
var open_panel := false
var bedtime := false        # --bedtime：待機畫面不結束（預覽用）
var strict_privacy := false   # --strict-privacy / config.json "strict_privacy": Claude tokens from local OpenTelemetry only (docs/PRIVACY.md)
var otel_port := 4318         # --otel-port=<port> / config.json "otel_port": 127.0.0.1 port of OtelReceiver (1024..65535)
static var test_overrides := {}   # tests only (ignored in a shipped build): property -> value, set at the end of load_default()
var steam := false          # --steam：開發期走 Steam 收藏庫（打包版不看這個，一律走；use_steam()）
var steam_grant := ""       # --steam-grant=<itemdef>x<數量>,...：Steam 模式開發用，GenerateItems 給自己
var replay_dir := ""
var replay_out := ""
var eat_base_sec := 1.0
var burst_drain_sec := 5.0
var eat_style := "bounce"   # bounce（預設：硬幣從右邊來、彈一下、進嘴）/ peck_coin（獎品：丟腳邊啄食）/ classic（只播 hen_eat_6）
var heartbeat_sec := 30.0
var deflate_sec := 1.2      # 消風演出秒數
var tokens_per_count := 10000   # 一枚幣（一口、一個「+1」）是幾個 token（config.json counter.tokens_per_count；連吃計數器換算 token 用）
var deflate_counts := 1000      # 吃滿幾枚消風（config.json counter.deflate_counts，同 TokenEngine）：沒有額度 % 的那幾家照這個變胖（token_cycle）
var interval_sec := 3600.0  # 生蛋間隔（倒數顯示用）
var session_usage := false  # 實驗：底欄與肥度改看 Claude 官方 session 使用 %（SessionUsage.gd）
var session_poll_sec := 60.0
var mac_accessory := true   # macOS：切成配件 app（Dock 沒圖示），雞才蓋得上別的 app 的全螢幕（native/mac_spaces；config mac_fullscreen.accessory）
var fatness_ratios: Array = [0.0, 0.25, 0.5, 0.8]   # fatness_levels 的 min_ratio（session % 換肥度用）
var juice := {}             # 演出手感：時刻（Juice.MOMENTS）→ 組名 "off"/"A"/"B"/"C" 或覆寫字典；缺的用 Juice.DEFAULT
var zoom := 1.0             # 視窗縮放倍率（設定面板改，存 window.json）；範圍見 ZOOM_MIN/MAX/STEP
var weekly := WEEKLY_DEFAULT.duplicate()   # 設定頁勾選：底欄下面多「Weekly: X%」／「Fable: Y%」那格、Codex／Antigravity 的雞多 Weekly 細條（存 window.json，欄位名見 WEEKLY_JSON；weekly_enabled）
var window_path: String    # window.json：程式自己寫的視窗設定，與手編的 config.json 分開
var language := "auto"      # 介面語言 auto / en / zh / ja / ko（設定頁切，存 window.json；見 Lang.gd）
var language_once := ""     # --lang=en|zh|ja|ko：只管這次、不寫回 window.json（截圖、測試用）
var sound := true           # 音效開關（設定頁，存 window.json；Sfx.gd）
var volume := 0.7           # 音效音量 0–1（設定頁滑桿，存 window.json）
var mute_once := false      # --mute：這次不出聲、不寫回 window.json
var ui_scale := 0.0         # --ui-scale=F：介面的顯示比例這次用 F（0 = 看螢幕；UiScale.override）
var auto_continue := false  # 設定頁「自動繼續 Claude」（2026-11-16 Daniel；玩家按「允許」才開，存 window.json）：AutoContinue.gd
var auto_reopen := true     # 同意對話框裡那格（Windows）：被額度打斷的 Claude 視窗關掉了，重置後開終端機接著做
var agents := {}            # 玩家用哪幾家（2026-12-04 David：第一次開先選、設定頁再改）："claude"/"codex"/"grok"/"antigravity" → true/false（存 window.json）；
                            # 沒有那個鍵 = 沒選過：找得到就有雞（舊玩家照舊）。false = 那家整家沒有雞；true = 找不到也給一隻（蓋被子等它）。見 Accounts.hens
var hen_count := {}         # 每家幾隻雞（2026-12-05 David：設定頁那家勾著時旁邊一個 1／2／3 下拉，預設 1）：service → 1..Accounts.MAX_HENS（存 window.json；沒有 = 1）。
                            # 那家照字母前幾個帳號各一隻，這台電腦的帳號不夠就給佔位的（Accounts.hens）
var agents_picked := true   # 選過了（第一次開的選擇畫面按過「開始」）。新玩家（還沒有 window.json）= false；舊玩家的 window.json 沒寫 = 當作選過
var pet_only := false       # Pet-Only Mode ("I haven't installed an AI agent yet" in the AgentPicker): no agent folder is looked at, clicks feed the pet (window.json)
var starter_picked := true  # first-launch starter pet picker done (StarterPicker). New player (no window.json) = false; an old window.json without the key = done
var starter_picker := false  # --starter-picker: open the starter pet picker this launch too (preview; the pick is applied and saved as usual)
var agent_picker := false   # --agent-picker：這次照樣開選擇畫面（預覽用；選了照常存）
var account_letters := {}   # 帳號資料夾 → 字母（"claude|<路徑>": "A"；Accounts 第一次看到時給，之後不換；存 window.json）
var demo_accounts := false  # --demo-accounts：其他帳號的雞用假資料（錄影用；不寫回 window.json）
var no_codex := false       # --no-codex：這次不開主視窗以外的雞（截圖、錄影用；不寫回 window.json）
var alert_sound := true    # Claude 做完、問你時叫一聲（2026-11-27；設定頁開關，存 window.json；總靜音照樣蓋過它）
var codex_dir := ""         # --codex-dir=<資料夾>：開發用，假的 Codex 資料夾（tools/fake_codex.py 寫的）；空 = CODEX_HOME 或 ~/.codex
var grok_dir := ""          # --grok-dir=<資料夾>：開發用，假的 Grok 資料夾（tools/fake_grok.py 寫的）；空 = GROK_HOME 或 ~/.grok
var antigravity_dir := ""   # --antigravity-dir=<資料夾>：開發用，假的 Antigravity 資料夾（tools/fake_antigravity.py 寫的）；空 = ANTIGRAVITY_HOME 或 ~/.gemini/antigravity
var auto_flipped := false   # 開關打開時是我們把 Claude 的 autoContinueAtUsageLimit 從 false 改成 true（關掉時才改回去；ClaudeSettings.gd）
var hungry_nudge := true   # 每週額度快重置還沒用完時雞喊餓（2026-12-08；設定頁開關，存 window.json）
var quips_enabled := true  # Settings "Pet quips" (2026-12-12; PetQuips.gd): a short line on big combos, long thinks, Lv4, group feasts (window.json)
var dna_seed := ""          # the player's Shiny seed (PetDna.gd): made once, kept in window.json, so the same pets stay Shiny
var force_shiny := false    # --force-shiny: every pet is shiny this run (screenshots, tests; never saved)
var fake_weekly := {}      # --fake-weekly=PCT,HOURS：假的每週額度 {pct, resets_at, minutes}；空 = 沒有
var fake_limit_sec := -1.0  # --fake-limit=N：假的額度用完（N 秒後重置）；-1 = 沒有
var fake_reset_days := -1.0 # --fake-reset=N：假的免費重置券（N 天後到期）；-1 = 沒有
var reset_reminders := true # 設定頁「免費重置券提醒」開關（存 window.json；預設開）。見 ResetTicket.gd
var reset_used := {}        # 已經用掉的免費重置券（存 window.json）：reset_offers.json 那檔的 id → 用掉幾張
var reopen_dry_run := false # --reopen-dry-run：只印指令
var reopen_only := ""       # --reopen-only=<資料夾或 sessionId>：測試用，只看這裡面／這一個 Claude
var ab_force := {}          # --ab=<experiment>:<variant> (dev only): AbTest variant forced for this run, never saved
const SHARE_STYLES := ["a", "b", "c", "d"]   # 玩家挑得到的（同 ShareCard.STYLES；b1–b3 只給開發期 --share-style 看）
var share_style := "a"      # 分享胖胖卡的樣子 a|b|c|d（玩家在分享面板挑，存 window.json；預設 A 護照，David 12-04）；--share-style= 開發期指定
var hen_dir := "res://assets/sprites/hen/"
var characters_dir := PrizeTable.CHARACTERS_DIR   # 粉絲角色包的根目錄（prizes.json 角色物品的 dir 在底下）
var character := ""         # --character=<dir>：強制用這個角色包（預覽用；蓋過收藏庫的裝備）
var placeholder_dir := "res://assets/sprites/placeholder/"
var accessory_dir := "res://assets/sprites/accessories/"   # 配件獎品的圖（prizes.json item.image 的檔名）；缺圖就用 PrizeArt 畫的剪影


static func repo_root() -> String:
	# 開發期 res:// = <repo>/godot/，上一層就是 config.json 所在的 repo 根。
	return ProjectSettings.globalize_path("res://").path_join("..").simplify_path()


## 打包版（匯出的執行檔，Steam 上架用）：旁邊沒有 repo。
## 開發期（godot --path godot、編輯器）以下三個函式都回 repo 根，行為跟以前一樣。
static func shipped() -> bool:
	return OS.has_feature("template")


## 遊戲自己寫的檔（state / inventory / window.json、events / token_samples.jsonl）放哪：
## 打包版 = 玩家的使用者資料夾（user://，project.godot 設成 %APPDATA%\Token Eater、macOS ~/Library/Application Support/Token Eater）。
## 開發期 --data-dir=<資料夾>：改放這裡（模擬第一次開遊戲：空資料夾 = 全新玩家，不動 repo 根那份真的存檔；打包版不認）。
static var _data_arg = null   # --data-dir= 的值；null = 還沒看過命令列，"" = 沒給


static func data_dir() -> String:
	if shipped():
		if demo():   # 試玩版：%APPDATA%\Token Eater\demo（本機收藏跟正式版分開）
			var d := OS.get_user_data_dir().path_join("demo")
			DirAccess.make_dir_recursive_absolute(d)
			return d
		return OS.get_user_data_dir()
	if _data_arg == null:
		_data_arg = ""
		var d := flag_value("--data-dir=")
		if d != "" and allow_dev_flag():
			_data_arg = _abs(repo_root(), d)
			DirAccess.make_dir_recursive_absolute(_data_arg)
	return repo_root() if _data_arg == "" else _data_arg


## 唯讀預設檔（config.json、prizes.json、win_passthrough.ps1）放哪：
## 打包版 = 包進 pck 的 res://bundle/（tools/build_steam.py 匯出前從 repo 複製進 godot/bundle/，該資料夾不進 git）。
static func bundle_dir() -> String:
	return "res://bundle" if shipped() else repo_root()


static func load_default() -> AppConfig:
	var c := AppConfig.new()
	var root := repo_root()
	c.events_path = data_dir().path_join("events.jsonl")
	c.replay_out = data_dir().path_join("replay_events.jsonl")

	var cfg_path := bundle_dir().path_join("config.json")
	if FileAccess.file_exists(cfg_path):
		var parsed = PyCompat.read_json(cfg_path)
		if parsed is Dictionary:
			var hen: Dictionary = parsed.get("hen", {})
			c.eat_base_sec = float(hen.get("eat_base_sec", c.eat_base_sec))
			c.burst_drain_sec = float(hen.get("burst_drain_sec", c.burst_drain_sec))
			c.eat_style = str(hen.get("eat_style", c.eat_style))
			var ev: Dictionary = parsed.get("events", {})
			c.heartbeat_sec = float(ev.get("heartbeat_sec", c.heartbeat_sec))
			var counter: Dictionary = parsed.get("counter", {})
			c.deflate_sec = float(counter.get("deflate_sec", c.deflate_sec))
			c.tokens_per_count = maxi(1, int(counter.get("tokens_per_count", c.tokens_per_count)))
			c.deflate_counts = maxi(1, int(counter.get("deflate_counts", c.deflate_counts)))
			var egg: Dictionary = parsed.get("egg", {})
			c.interval_sec = float(egg.get("interval_min", 60.0)) * 60.0
			var su: Dictionary = parsed.get("session_usage", {})
			c.session_usage = bool(su.get("enabled", c.session_usage))
			c.session_poll_sec = float(su.get("poll_sec", c.session_poll_sec))
			var mf: Dictionary = parsed.get("mac_fullscreen", {})
			c.mac_accessory = bool(mf.get("accessory", c.mac_accessory))
			_apply_privacy_config(c, parsed)
			var ratios: Array = []
			for lv in parsed.get("fatness_levels", []):
				if lv is Dictionary:
					ratios.append(float(lv.get("min_ratio", 0.0)))
			if not ratios.is_empty():
				c.fatness_ratios = ratios
			var jc: Dictionary = parsed.get("juice", {})
			for k in jc:
				if not String(k).begins_with("//"):
					c.juice[String(k)] = jc[k]
	else:
		push_warning("找不到 %s，使用預設值" % cfg_path)
	c.window_path = data_dir().path_join("window.json")
	c.starter_picked = FileAccess.file_exists(c.window_path)   # same for the starter pet picker (step 2 of the first launch)
	c.agents_picked = FileAccess.file_exists(c.window_path)   # 還沒有 window.json = 第一次開：先選用哪幾家（AgentPicker）
	if FileAccess.file_exists(c.window_path):
		var w = PyCompat.read_json(c.window_path)
		if w is Dictionary:
			c.zoom = float(w.get("zoom", c.zoom))
			var lang := String(w.get("language", "auto"))
			c.language = lang if lang in Lang.CHOICES else "auto"
			for key in WEEKLY_JSON:
				c.weekly[key] = bool(w.get(WEEKLY_JSON[key], WEEKLY_DEFAULT[key]))
			c.sound = bool(w.get("sound", c.sound))
			c.volume = clampf(float(w.get("volume", c.volume)), 0.0, 1.0)
			c.auto_continue = bool(w.get("auto_continue", c.auto_continue))
			c.auto_reopen = bool(w.get("auto_reopen", c.auto_reopen))
			c.auto_flipped = bool(w.get("auto_flipped", c.auto_flipped))
			# 舊版的開關換成「那家整家不要」：2026-11-23 版的「Codex 母雞」關著；11-25～12-04 版一個帳號一個開關（hens_off），預設資料夾那隻關著。
			# 下面 agents 有寫的照 agents（存檔就只剩 agents）
			if w.get("codex_hen") == false:
				c.agents["codex"] = false
			var off = w.get("hens_off")
			if off is Dictionary:
				for k in off:
					var sv := String(k).get_slice("|", 0)
					if sv in Accounts.SERVICES and String(k) == "%s|%s" % [sv, Accounts.norm(Accounts.default_dir(c, sv))]:
						c.agents[sv] = false
			var ag = w.get("agents")
			if ag is Dictionary:
				for k in ag:
					if String(k) in Accounts.SERVICES and ag[k] is bool:
						c.agents[String(k)] = ag[k]
			var hc = w.get("hen_count")
			if hc is Dictionary:
				for k in hc:
					if String(k) in Accounts.SERVICES and (hc[k] is float or hc[k] is int):
						c.hen_count[String(k)] = clampi(int(hc[k]), 1, Accounts.MAX_HENS)
			c.pet_only = w.get("pet_only", false) is bool and w.get("pet_only", false)
			c.starter_picked = bool(w.get("starter_picked", true))   # existing players have no key: never asked
			c.agents_picked = bool(w.get("agents_picked", true))   # 舊玩家沒寫這個鍵：當作選過，不跳選擇畫面
			var al = w.get("account_letters")
			if al is Dictionary:
				for k in al:
					c.account_letters[String(k)] = String(al[k])
			c.alert_sound = bool(w.get("alert_sound", c.alert_sound))
			c.hungry_nudge = bool(w.get("hungry_nudge", c.hungry_nudge))
			c.quips_enabled = bool(w.get("quips_enabled", c.quips_enabled))
			c.dna_seed = String(w.get("dna_seed", "")).left(64)
			if String(w.get("share_style", "")) in SHARE_STYLES:
				c.share_style = String(w["share_style"])
			c.reset_reminders = bool(w.get("reset_reminders", c.reset_reminders))
			var ru = w.get("reset_used")
			if ru is Dictionary:
				for k in ru:
					if ru[k] is float or ru[k] is int:
						c.reset_used[String(k)] = int(ru[k])

	apply_args(c, cli_args(), root)
	if not shipped():
		for k in test_overrides:
			c.set(k, test_overrides[k])
	c.otel_port = clamp_otel_port(c.otel_port)
	c.auto_continue = false   # open-source edition (v0.3.1): no auto-continue, ~/.claude/settings.json is never written
	c.auto_flipped = false
	if c.strict_privacy:   # Strict Privacy Mode: no ~/.claude/.credentials.json, no Anthropic usage endpoint
		c.session_usage = false
	return c


## Command-line flags -> settings. args must already be filtered (cli_args / filter_args): a shipped build only ever
## passes PLAYER_ARGS in here. Split out of load_default so tests can feed it what a shipped build would see.
static func apply_args(c: AppConfig, args: PackedStringArray, root: String) -> void:
	for a in args:
		if a.begins_with("--events="):
			c.events_path = _abs(root, a.trim_prefix("--events="))
			c.use_tailer = true
		elif a.begins_with("--heartbeat="):
			c.heartbeat_sec = float(a.trim_prefix("--heartbeat="))
		elif a == "--from-start":
			c.from_start = true
		elif a == "--reset":
			c.reset = true
		elif a == "--hud":
			c.show_hud = true
		elif a.begins_with("--screenshot="):
			c.screenshot_path = _abs(root, a.trim_prefix("--screenshot="))
		elif a.begins_with("--screenshot-sec="):
			c.screenshot_sec = float(a.trim_prefix("--screenshot-sec="))
		elif a == "--open-panel":
			c.open_panel = true
		elif a == "--bedtime":
			c.bedtime = true
		elif a == "--steam":
			c.steam = true
		elif a.begins_with("--steam-grant="):
			c.steam_grant = a.trim_prefix("--steam-grant=")
		elif a.begins_with("--character="):
			c.character = a.trim_prefix("--character=")
		elif a.begins_with("--codex-dir="):
			c.codex_dir = _abs(root, a.trim_prefix("--codex-dir="))
		elif a.begins_with("--grok-dir="):
			c.grok_dir = _abs(root, a.trim_prefix("--grok-dir="))
		elif a.begins_with("--antigravity-dir="):
			c.antigravity_dir = _abs(root, a.trim_prefix("--antigravity-dir="))
		elif a == "--force-shiny":
			c.force_shiny = true
		elif a == "--no-codex":
			c.no_codex = true
		elif a == "--strict-privacy":
			c.strict_privacy = true
		elif a.begins_with("--otel-port="):
			c.otel_port = clamp_otel_port(a.trim_prefix("--otel-port=").to_int())
		elif a == "--demo-accounts":
			c.demo_accounts = true
		elif a == "--agent-picker":
			c.agent_picker = true
		elif a == "--starter-picker":
			c.starter_picker = true
		elif a == "--no-session":
			c.session_usage = false
		elif a == "--mute":
			c.mute_once = true
		elif a.begins_with("--ui-scale="):
			c.ui_scale = maxf(float(a.trim_prefix("--ui-scale=")), 0.0)
		elif a.begins_with("--fake-weekly="):
			var fw := a.trim_prefix("--fake-weekly=").split(",")
			if fw.size() == 2:
				c.fake_weekly = {"pct": clampf(float(fw[0]), 0.0, 100.0), "resets_at": Time.get_unix_time_from_system() + float(fw[1]) * 3600.0, "minutes": HungerNudge.WEEK_MIN}
		elif a.begins_with("--fake-limit="):
			c.fake_limit_sec = maxf(float(a.trim_prefix("--fake-limit=")), 1.0)
		elif a.begins_with("--fake-reset="):
			c.fake_reset_days = maxf(float(a.trim_prefix("--fake-reset=")), 0.01)
		elif a == "--reopen-dry-run":
			c.reopen_dry_run = true
		elif a.begins_with("--reopen-only="):
			c.reopen_only = a.trim_prefix("--reopen-only=")
		elif a.begins_with("--share-style="):
			c.share_style = a.trim_prefix("--share-style=").to_lower()
		elif a.begins_with("--lang="):
			var lang := a.trim_prefix("--lang=")
			if lang in Lang.CHOICES:
				c.language_once = lang
		elif a.begins_with("--juice="):
			for pair in a.trim_prefix("--juice=").split(",", false):
				var kv := pair.split(":")
				if kv.size() == 2:
					c.juice[kv[0].strip_edges()] = kv[1].strip_edges()
		elif a.begins_with("--replay="):
			c.replay_dir = _abs(root, a.trim_prefix("--replay="))
		elif a.begins_with("--replay-out="):
			c.replay_out = _abs(root, a.trim_prefix("--replay-out="))
		elif a.begins_with("--ab="):
			var kv := a.trim_prefix("--ab=").split(":")
			if kv.size() == 2:
				c.ab_force[kv[0].strip_edges()] = kv[1].strip_edges()


## 蛋與收藏走 Steam：打包版一律；開發期要 --steam（tail 模式、回放不走）。試玩版一律不走（demo()）。
func use_steam() -> bool:
	return false   # open-source edition: local inventory only, no Steamworks


## Start the Steam API at all (2026-12-18): everything use_steam() covers, plus the Demo. The Demo still keeps eggs and
## crafting local (use_steam() is false there); it only needs Steam for its stats (Telemetry), the A/B bucket (the
## Steam ID, AbTest) and the save seal's account scope (SaveSeal). Shipped builds always; dev runs need --steam.
func steam_wanted() -> bool:
	return false   # open-source edition: no Steamworks


## 試玩版（2026-12-04 David：Steam 商店頁的 Download Demo，12/15 上）：tools/build_steam.py --demo 匯出時加 "demo" 功能標籤；
## 開發期 --demo 預覽。David 定的內容：算 token（session %、肥度）、換衣服（所有穿戴物）、蛋、合成、小馬、「?」、連吃、音效、
## 免費重置券提醒、額度重置消風、Codex 那隻——幾乎整套；不同的只有：
##   - 不走 Steam 收藏庫（試玩版是另一個 app id，正式版的 itemdefs 用不了）：蛋、合成、收藏走本機（同開發期）。
##   - 沒有 Grok 那隻雞（Accounts.list）。
##   - 存檔放使用者資料夾底下的 demo/（data_dir）：本機收藏不會跟正式版的混在一起。
static var _demo_arg = null   # --demo；null = 還沒看過命令列


static func demo() -> bool:   # open-source edition: no "demo" export; a shipped build is never the demo
	if shipped():
		return false   # 正式版不認 --demo（PLAYER_ARGS 也不收）
	if _demo_arg == null:
		_demo_arg = has_flag("--demo")
	return bool(_demo_arg)


## 一般的開法：打包版一律算；開發期 `--` 後面只有 PLAYER_ARGS（開機自動開那種）才算。
## 帶了任何開發參數（--events、--codex-dir、測試、預覽……）就不算：同時只開一份（SingleCopy）不管它，照開、也不佔位。
## 開發期想多開一份一般的：加 `-- --second-copy`（不認得的參數一樣讓它不算）。
static func plain_launch() -> bool:
	if shipped():
		return true
	for a in OS.get_cmdline_user_args():
		if not _player_arg(a) or a.begins_with("--ui-scale="):   # --ui-scale in a dev run is a preview (2026-12-18: kept as before it became a player flag)
			return false
	return true


static func _player_arg(a: String) -> bool:
	for p in PLAYER_ARGS:
		if a == p or (p.ends_with("=") and a.begins_with(p)):
			return true
	return false


# ---------------------------------------------------------------- command-line lockdown (2026-12-18)

## Dev / test / cheat flags (--character, --events, --data-dir, --steam, --demo, --chicks, ...) count at all? Only in a
## dev run (godot --path godot). A shipped build (export template) ignores every one of them.
static func allow_dev_flag() -> bool:
	return not shipped()


## What a build is allowed to see of args: everything in a dev run, only PLAYER_ARGS when shipped. Pure function (tests
## call it with shipped = true; nothing can make shipped() itself lie).
static func filter_args(args: Array, is_shipped: bool) -> PackedStringArray:
	var out := PackedStringArray()
	for a in args:
		if not is_shipped or _player_arg(String(a)):
			out.append(String(a))
	return out


## Every command-line flag the game reads: user args (after `--`) and the engine's, filtered for this build.
static func cli_args() -> PackedStringArray:
	return filter_args(Array(OS.get_cmdline_user_args() + OS.get_cmdline_args()), shipped())


## This exact flag is on the (filtered) command line.
static func has_flag(flag: String) -> bool:
	return flag in cli_args()


## The value of the last "--name=value" on the (filtered) command line; "" = not given (or not allowed in this build).
static func flag_value(prefix: String) -> String:
	var out := ""
	for a in cli_args():
		if a.begins_with(prefix):
			out = a.trim_prefix(prefix)
	return out


## One of Godot's own ENGINE_ARGS was given (any build: the engine honours it either way).
static func engine_flag(name: String) -> bool:
	if not name in ENGINE_ARGS:
		push_error("engine_flag: %s is not in AppConfig.ENGINE_ARGS" % name)
		return false
	for a in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if a == name or a.begins_with(name + "="):
			return true
	return false


## 命令列給的路徑：相對路徑以 repo 根為準。
static func _abs(root: String, p: String) -> String:
	return p if p.is_absolute_path() else root.path_join(p)


## 比例（0–1）-> 肥度等級（1 起算）；規則同 TokenEngine.fatness_level：最後一個 min_ratio <= ratio 的那級。
func fatness_level_for(ratio: float) -> int:
	var level := 1
	for i in fatness_ratios.size():
		if ratio >= float(fatness_ratios[i]):
			level = i + 1
	return level


## 沒有額度 % 的那幾家（Antigravity、用 API key 的 Codex、Grok 的免費方案）怎麼變胖：吃的枚數照 deflate_counts 一輪，
## 同 Claude 那隻的引擎計數（TokenEngine：滿 deflate_counts 消風歸零、肥度分界 = fatness_levels 的 min_ratio × deflate_counts）。
## before／after = 這次之前／之後總共吃了幾枚（開場起算）。回傳 {deflates（這次跨過幾次 deflate_counts 的倍數）, count（這一輪第幾枚）,
## ratio（這一輪的比例 0–1）, level（這一輪的肥度）}。
func token_cycle(before: int, after: int) -> Dictionary:
	var n := maxi(deflate_counts, 1)
	var c := posmod(after, n)
	var ratio := float(c) / float(n)
	return {"deflates": maxi(after / n - before / n, 0), "count": c, "ratio": ratio, "level": fatness_level_for(ratio)}


## 第二隻雞看哪個 Codex 資料夾：--codex-dir 優先，不然 CODEX_HOME 或 ~/.codex。
func codex_home() -> String:
	return codex_dir if codex_dir != "" else CodexUsage.default_home()


## 預設的 Grok 資料夾：--grok-dir 優先，不然 GROK_HOME 或 ~/.grok。
func grok_home() -> String:
	return grok_dir if grok_dir != "" else GrokUsage.default_home()


## 預設的 Antigravity 資料夾：--antigravity-dir 優先，不然 ANTIGRAVITY_HOME 或 ~/.gemini/antigravity。
func antigravity_home() -> String:
	return antigravity_dir if antigravity_dir != "" else AntigravityUsage.default_home()


## Claude 的 Weekly／Fable 有沒有勾一個（Main._sync_session：要不要問 Claude 的 %）。Codex、Antigravity 的開關不算：那兩家的 % 不靠 Claude 的端點。
func any_weekly() -> bool:
	for key in SessionUsage.WEEKLY_KEYS:
		if bool(weekly.get(key, false)):
			return true
	return false


## 這家的雞要不要出 Weekly 細條（讀到每週 % 時；CoopHen、Main 跟別家時）：Claude 照「Weekly 使用率條」、Codex／Antigravity 照各自那格，
## 其他（Grok）一律出。
func weekly_enabled(service: String) -> bool:
	match service:
		"claude":
			return bool(weekly.get(SessionUsage.WEEKLY_ALL, false))
		"codex":
			return bool(weekly.get(WEEKLY_CODEX, true))
		"antigravity":
			return bool(weekly.get(WEEKLY_ANTIGRAVITY, true))
	return true


## 視窗設定只有程式改（縮放倍率、weekly 開關、語言、音效、自動繼續 Claude），寫獨立的 window.json，不動使用者手編的 config.json。
func save_window() -> void:
	var f := FileAccess.open(window_path, FileAccess.WRITE)
	if f == null:
		push_warning("寫不進 %s" % window_path)
		return
	var d := {"zoom": zoom, "language": language, "sound": sound, "volume": snappedf(volume, 0.01),
		"auto_continue": auto_continue, "auto_reopen": auto_reopen, "auto_flipped": auto_flipped,
		"alert_sound": alert_sound, "hungry_nudge": hungry_nudge, "share_style": share_style, "quips_enabled": quips_enabled}
	if dna_seed != "":
		d["dna_seed"] = dna_seed
	if not hen_count.is_empty():
		d["hen_count"] = hen_count
	if not agents.is_empty():
		d["agents"] = agents
	d["agents_picked"] = agents_picked
	if pet_only:
		d["pet_only"] = true
	d["starter_picked"] = starter_picked
	if not account_letters.is_empty():
		d["account_letters"] = account_letters
	for key in WEEKLY_JSON:
		d[WEEKLY_JSON[key]] = bool(weekly.get(key, WEEKLY_DEFAULT[key]))
	d["reset_reminders"] = reset_reminders
	if not reset_used.is_empty():
		d["reset_used"] = reset_used
	f.store_string(JSON.stringify(d, "  ", false) + "
")


## May the game look at the AI agents' folders (~/.claude, ~/.codex, ...)? Not in Strict Privacy Mode, not in Pet-Only Mode.
func reads_agents() -> bool:
	return not strict_privacy and not pet_only


## Open-source edition: the OTel port, kept in the unprivileged range.
static func clamp_otel_port(p: int) -> int:
	return clampi(p, 1024, 65535)


## Open-source edition (v0.3.1): the game is running as itself, not under a tests/*.gd SceneTree script or a recorder
## (those set a script on the main loop). Start-up log scans then run on WorkerThreadPool (AntigravityUsage /
## CodexUsage async_start) and the starter picker shows its "Waking up" frame; tests keep the synchronous behaviour.
static func live_game() -> bool:
	var ml := Engine.get_main_loop()
	return ml != null and ml.get_script() == null


## Open-source edition: config.json "strict_privacy" (bool) and "otel_port" (number). Wrong types are ignored.
static func _apply_privacy_config(c: AppConfig, parsed: Dictionary) -> void:
	var sp = parsed.get("strict_privacy", c.strict_privacy)
	if sp is bool:
		c.strict_privacy = sp
	var port = parsed.get("otel_port", c.otel_port)
	if port is float or port is int:
		c.otel_port = clamp_otel_port(int(port))
