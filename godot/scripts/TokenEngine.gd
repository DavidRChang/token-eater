class_name TokenEngine
extends Node
## 遊戲內數值引擎（DESIGN v1.3，M1.6）：
##   肥度——監看 ~/.claude/projects，每則 assistant 訊息當下結算：每 tokens_per_count 個 token 計數 +1
##          （count 事件），滿 deflate_counts 消風歸零（deflate 事件），跨分界切段發 fatness。
##   蛋——遊戲開著就計時，每 interval_min 分鐘一顆（egg 事件），跨次啟動累積；
##        窩裡最多一顆（寫死）：有蛋沒開殼就暫停計時，點蛋開殼（open_egg → egg_opened 事件）後才繼續，
##        所以永遠不會攢第二顆。
##        2026-11-18 起生蛋那刻就決定蛋裡是什麼（state.egg_item），開殼只是揭曉。
##        Steam 模式（打包版、開發期 --steam；steam 不是 null）：倒數到了跟 Steam 要（SteamItems.request_drop，Steam 再算一次
##        遊玩時間、決定掉哪件），Steam 給了才生蛋；收藏以 Steam 為準（inventory.steam.json 只是快取），合成走 Steam 的 exchange。
## 事件照 §10 契約 schema 3 寫進 events.jsonl（除錯、回放、fake_events 對照用）。
## 內部一律以「token × 10」整數運算；對外換算回 token。
##
## 訊號與 EventTailer 同名同參數，Main 可以無縫切換兩種來源。

signal snapshot(level: int, progress: float, egg_pending: bool, count: int)
signal tick(sessions: int)
signal count(n: int, total: int)
signal fatness(level: int, progress: float)
signal deflate(deflate_total: int)
signal egg
signal egg_opened
signal item_granted(item_id: String, rarity: String, via: String)   # 開蛋 / 合成拿到獎品（M2）；via = "egg" | "craft"
signal timer(timer_sec: float, interval_sec: float, paused: bool)   # 每輪 poll 後的倒數資料
signal stats(snap: Dictionary, sessions: int)   # 每輪 poll 後的狀態列資料
signal failed(msg: String)                      # 無法啟動（config 壞）；找不到紀錄目錄不算（2026-12-04 起照常開始、等它出現）
signal claude_state(state: String)              # Claude 在忙／在等你／閒著（ClaudeStatus 的總狀態變了才發）：雞跟著想事情
signal subagents(n: int)                        # 在跑的子 agent 有幾個（變了才發，2026-11-27）：一個一隻小雞跑進窩邊
signal sessions_changed(n: int)                  # 同時在忙／在等你的最上層 session 有幾個（變了才發，2026-12-17）：2 個以上 = 這隻寵物頭上「N× 大餐！」
signal craft_failed(reason: String)             # 合成沒成（規則不合 "rules"、Steam 拒絕、沒連上 "offline"…）：Main 解開收藏頁
signal drop_status(status: String)              # Steam 模式的蛋："" 照常 / "due" 時間到了、在等 Steam / "offline" 沒連上 Steam
signal inventory_changed                        # Steam 同步改了收藏（新的 NEW、沒了的被卸下）：Main 重畫收藏頁、紅點、裝備
signal egg_revoked                              # 窩裡那顆不算了（Steam 收藏庫裡沒有那件）：Main 收掉蛋
signal otel_error(msg: String)                   # Strict Privacy Mode: the local OTel port could not be opened (Main shows it)

const SCHEMA := EventTailer.SCHEMA   # §10 契約版本只在讀端定義一次
const DailyBurn := preload("res://scripts/DailyBurn.gd")   # 今天吃掉多少 token（分享胖胖卡，2026-12-04）
const PET_BOOK := "pet"               # DailyBurn book of the coins fed by hand in Pet-Only Mode (never mixed with an agent's tokens)
const PET_DEFLATE_COUNTS := 100       # Pet-Only Mode: 100 clicks = 100% deflate
const PET_FATNESS_RATIOS := [0.0, 0.25, 0.50, 0.75]   # Pet-Only Mode: Lv2 at 25, Lv3 at 50, Lv4 at 75, deflate at 100
const DROP_RETRY_SEC := 60.0          # Steam 說還沒到／沒連上：隔多久再問
const DROP_RETRY_SLOW_SEC := 300.0    # 連續 DROP_RETRY_SLOW_AFTER 次沒拿到就放慢（Steam 有頻率限制）
const DROP_RETRY_SLOW_AFTER := 10
const SYNC_EVERY_SEC := 900.0         # 收藏庫每 15 分鐘跟 Steam 對一次（交易、別台電腦合成的會跟上）
const SYNC_MIN_GAP_SEC := 60.0        # 開收藏頁時的同步最多一分鐘一次

var cfg: GameConfig
var state: GameState
var watcher: UsageWatcher
var otel: OtelReceiver = null   # Strict Privacy Mode only: local OTLP/HTTP JSON listener on 127.0.0.1 (OtelReceiver.gd)
var strict_privacy := false     # Main sets it before start(): tokens come from OTel only, nothing under ~/.claude is read
var pet_only := false           # Pet-Only Mode: no token source at all, only feed_coin(). Main sets it before start(), later through set_pet_only()
var otel_port := 4318           # Main sets it before start() (AppConfig.otel_port, 1024..65535)
var _otel_seen := {}            # Strict Privacy Mode: OTel session id -> last unix time (active-session count)
var prizes: PrizeTable       # 獎品目錄（prizes.json）；tail 模式的 EventTailer 也有同名欄位，Main 透過 source 取用
var inventory: Inventory     # 本機收藏庫（inventory.json）
var _rng := RandomNumberGenerator.new()   # 開蛋擲骰；回放模式不用，不影響等價測試

var _running := false
var _quiet := false          # --replay：關閉 console 輸出
var _poll_acc := 0.0
var _last_emit_msec := 0
var _last_timer_msec := 0    # 蛋計時器上次結算的單調時鐘
var _since_save_sec := 0.0   # 計時器距上次存檔累積秒數
var _events_fh: FileAccess   # events.jsonl / replay 輸出，常駐開啟、每行 flush
var _samples_fh: FileAccess  # token_samples.jsonl；回放模式不開（null = 不寫）
var claude: ClaudeStatus     # Claude 在不在忙（sessions/<pid>.json）；回放模式不建
var wsl: WslClaude           # WSL 裡的 Claude（2026-11-27）：只有 Windows、回放模式不建
var _claude_all := "idle"    # Windows 跟 WSL 合起來的狀態（變了才發 claude_state）
var _claude_acc := 0.0
var _subagents := 0          # 上次發的子 agent 數
var _sessions_n := 0         # 上次發的同時開的 session 數（parallel_sessions）
var _dirty_fast := false     # _poll_active 結算過、還沒存檔（留給下一輪 2 秒的 poll 一起存）
var steam: SteamItems = null # Steam 模式：Main 在 start() 前給（打包版、--steam）；null = 本機擲骰（開發、測試）
var _drop_in_flight := false # 已經跟 Steam 要了、還沒回
var _retry_left := 0.0       # 再過幾秒才能再要
var _empty_streak := 0       # 連續幾次沒拿到
var _drop_status := ""
var _owned := {}             # Steam 模式：prize id -> {instance id: 數量}（最後一次同步，加上之後的掉落、合成）
var _craft_job := {}         # 送去 Steam 合成、還在等結果的：{"ids": [...], "picks": {iid: 數量}}
var _sync_left := 0.0
var _last_sync_msec := -1000000
## 2 秒那輪的 watcher.poll 在 WorkerThreadPool 上跑（2026-12-17 perf-lag-fix：在主執行緒上每 2–3 秒卡 50–110 ms，點擊被吃掉）。
## 背景那輪還沒做完 = watcher 歸背景：主執行緒不碰它（0.5 秒那輪等它做完再補跑、log_busy 用上次的值），做完才在主執行緒結算。
var _poll_task := -1         # 背景那輪的 task id（-1 = 沒在跑）
var _poll_out: Array = []    # 背景那輪讀到的記錄（_poll_mutex 保護）
var _poll_mutex := Mutex.new()
var _fast_pending := false   # 0.5 秒那輪碰上背景在跑：做完再補
var _log_busy := false       # watcher.log_busy() 最後一次的值（背景在跑時用）
var _sessions := 0           # watcher.active_sessions() 最後一次的值（背景在跑時用）


## Claude Code 的設定目錄：$CLAUDE_CONFIG_DIR，沒設就是 ~/.claude（家目錄照 Accounts.home_dir：Windows 先看 USERPROFILE，同 Claude Code）。
static func claude_dir() -> String:
	var d := OS.get_environment("CLAUDE_CONFIG_DIR")
	if d.is_empty():
		d = Accounts.home_dir().path_join(".claude")
	return d


static func claude_projects_dir() -> String:
	return claude_dir().path_join("projects")


# ---------------------------------------------------------------- 即時監測

## repo_root：寫檔的資料夾（state / inventory / events / token_samples）；bundle_root：唯讀的 config.json、prizes.json，
## 空字串 = 跟 repo_root 同一處（開發期、測試）。打包版由 Main 傳 AppConfig.data_dir() / bundle_dir()。
func start(repo_root: String, reset: bool = false, bundle_root: String = "") -> void:
	if bundle_root == "":
		bundle_root = repo_root
	var projects := claude_projects_dir()
	if not strict_privacy and not pet_only and not DirAccess.dir_exists_absolute(projects):
		# 2026-12-04（上架計畫：第一次開要零設定）：以前這裡就 failed、整個引擎不跑——蛋不計時，之後才裝好／第一次跑 Claude Code 也要重開遊戲。
		# 現在照常開始：資料夾出現後，Claude 在忙的 session（_poll_active）與重掃（rescan_interval_sec）看到的新檔都從頭算（都是開遊戲之後才有的）。
		print("[baseline] 還沒有 %s（Claude Code 還沒裝或還沒跑過）：照常開始，等它出現" % projects)
	cfg = GameConfig.new(bundle_root.path_join("config.json"))
	if not cfg.valid:
		failed.emit(cfg.error)
		return
	state = GameState.new(repo_root.path_join("state.json"))
	if reset:
		state.save()
	else:
		state.load()
	prizes = PrizeTable.new(bundle_root.path_join("prizes.json"))
	if not prizes.valid:
		push_error("獎品目錄無法使用（%s）——開蛋照常，但不會有獎品" % prizes.error)
	# Steam 模式的收藏庫快取另存一檔：開發期 --steam 不會蓋掉本機那份；打包版舊的本機收藏不帶過去（2026-11-18 David：從零開始）
	inventory = Inventory.new(repo_root.path_join("inventory.steam.json" if steam != null else "inventory.json"))
	inventory.load()
	prizes.refresh_custom_pets(inventory, repo_root.path_join(CustomPets.FOLDER))   # players' own pets in <data_dir>/custom_pets/ (CustomPets)
	inventory.fix_slots(prizes)
	_check_egg_books()
	if steam != null:
		_steam_start()
	_rng.randomize()
	_open_tokens()

	var events_path := repo_root.path_join("events.jsonl")
	var samples_path := repo_root.path_join("token_samples.jsonl")
	_rotate(events_path, cfg.rotate_bytes)
	_rotate(samples_path, cfg.rotate_bytes)
	_events_fh = _open_append(events_path)
	_samples_fh = _open_append(samples_path)

	var snap := snapshot_dict()
	print("[start] %s tk/格 · 滿 %d 格消風 · 蛋每 %.0f 分 | 計數 %d（Lv%d·%s）| 蛋計時 %s | %s | 歷史蛋 %d · 消風 %d" % [
		PyCompat.tokens_str(cfg.per_count), cfg.deflate_counts, cfg.interval_sec / 60.0,
		current_count(), snap.level, snap.name, PyCompat.mmss(state.egg_timer_sec),
		"窩裡有蛋待開" if state.egg_pending else "窩空", state.eggs_total, state.deflate_total])
	var worn := PackedStringArray()
	for slot in PrizeTable.SLOTS:
		worn.append("%s=%s" % [slot, inventory.equipped.get(slot, "")])
	print("[inventory] %d 件（%d 種）· 開蛋 %d · 合成 %d · 裝備 %s" % [
		inventory.total_items(), inventory.items.size(), inventory.eggs_opened, inventory.crafted, " ".join(worn)])
	var ev := {"event": "start", "schema": SCHEMA}
	ev.merge(snap)
	_emit(ev, Time.get_unix_time_from_system())
	snapshot.emit(snap.level, progress(), state.egg_pending, current_count())
	_last_timer_msec = Time.get_ticks_msec()
	_running = true
	stats.emit(snapshot_dict(), 0)
	_emit_timer()
	_open_status()


## Where tokens come from: Claude Code's logs, its OpenTelemetry in Strict Privacy Mode, nothing in Pet-Only Mode (feed_coin).
func _open_tokens() -> void:
	watcher = null
	if otel != null:
		otel.stop_listening()
		otel.queue_free()
		otel = null
	if pet_only:
		print("[pet] Pet-Only Mode: no AI agent folder is read; clicks feed the pet")
	elif strict_privacy:   # ~/.claude/projects is never listed or read
		print("[privacy] Strict Privacy Mode: no log files are read; tokens come from Claude Code's OpenTelemetry on 127.0.0.1:%d" % otel_port)
		otel = OtelReceiver.new()
		otel.name = "OtelReceiver"
		otel.tokens_received.connect(ingest_otel)
		otel.bind_failed.connect(_on_otel_bind_failed)
		add_child(otel)
		otel.start_listening(otel_port)
	else:
		watcher = UsageWatcher.new(claude_projects_dir())
		watcher.live_poll = true   # 即時監看：只看熱的檔、資料夾沒變不重列（回放 replay() 不開，逐位元不變）
		watcher.rescan(true)
		print("[baseline] 已記錄 %d 個既有紀錄檔，僅計算此刻之後的用量" % watcher.offsets.size())


## Whether Claude is busy: its status files and WSL. Neither in Strict Privacy Mode nor in Pet-Only Mode.
func _open_status() -> void:
	claude = null
	if wsl != null:
		wsl.close()
		wsl = null
	if strict_privacy or pet_only:
		return
	claude = ClaudeStatus.new(claude_dir())
	if OS.get_name() == "Windows":
		wsl = WslClaude.new()   # WSL 裡的 Claude：硬幣、想事情也算這隻雞（背景問 wsl.exe，不會把停掉的 distro 叫醒）
	_poll_claude()   # 開遊戲時 Claude 已經在忙：馬上就想


## Pet-Only Mode on / off while the game runs (picked in the AgentPicker, left in Settings): the token source and the
## status files are closed or opened; the count, fatness, eggs and inventory carry on.
func set_pet_only(on: bool) -> void:
	if on == pet_only:
		return
	_collect_poll(true)   # a read still running in the background belongs to the mode we are leaving
	pet_only = on
	if not _running:
		return
	_otel_seen.clear()
	_sessions = 0
	_log_busy = false
	_open_tokens()
	_open_status()
	if on:   # nobody reports these any more
		_claude_all = "idle"
		claude_state.emit("idle")
		_subagents = 0
		subagents.emit(0)
		_sessions_n = 0
		sessions_changed.emit(0)


## Pet-Only Mode: the player tossed her one coin = tokens_per_count tokens. Same path as a log line: count, fatness, deflate.
func feed_coin() -> void:
	if not _running or not pet_only:
		return
	var now := Time.get_unix_time_from_system()
	var usage := {"input_tokens": cfg.per_count / PyCompat.SCALE}
	if _process_records([{"ts": now, "ts_us": int(now * 1000000.0), "session": PET_BOOK, "model": PET_BOOK, "usage": usage}]):
		_dirty_fast = true   # saved by the next 2-second round, not on every click


func stop() -> void:
	if not _running:
		return
	_running = false
	if otel != null:
		otel.stop_listening()
	if wsl != null:
		wsl.close()
	_collect_poll(true)   # 背景那輪還在跑：等它做完、讀到的照樣結算（offsets 已經往前了，不算就漏掉）
	_advance_timer()
	state.save()
	var ev := {"event": "stop", "schema": SCHEMA}
	ev.merge(snapshot_dict())
	_emit(ev, Time.get_unix_time_from_system())
	_close_files()
	print("[stop] 進度已存檔（%s）" % state.path.get_file())


func _process(delta: float) -> void:
	if not _running:
		return
	_collect_poll(false)   # 背景那輪做完了：在主執行緒結算
	_claude_acc += delta
	if _claude_acc >= ClaudeStatus.POLL_SEC:
		_claude_acc = 0.0
		if poll_in_flight():
			_fast_pending = true   # watcher 正歸背景：Claude 的狀態照看，讀檔等背景做完再補
			_poll_claude()
		else:
			_fast_round()
	if steam != null:
		_sync_left -= delta
		if _sync_left <= 0.0:
			refresh_items(true)
	_poll_acc += delta
	if _poll_acc < cfg.poll_interval_sec:
		return
	_poll_acc = 0.0
	if cfg.reload():
		print("[config] 設定已熱重載（%s tk/格 × %d，蛋每 %.0f 分）" % [
			PyCompat.tokens_str(cfg.per_count), cfg.deflate_counts, cfg.interval_sec / 60.0])
	if _advance_timer() or _dirty_fast:
		_dirty_fast = false
		state.save()
	# 心跳：一段時間沒任何事件就發一筆，tail events.jsonl 的人據此分辨「後端死了」與「玩家在休息」
	if Time.get_ticks_msec() - _last_emit_msec >= int(cfg.heartbeat_sec * 1000.0):
		_emit({"event": "heartbeat"}, Time.get_unix_time_from_system())
	stats.emit(snapshot_dict(), _active_sessions())
	_emit_timer()
	_poll_subagents()
	# 最後才交給背景：重掃（cfg.rescan_interval_sec，預設 30 秒；不再壓到 3 秒——在忙的 session 走 0.5 秒那輪的 track）＋讀新行
	_start_poll()


## 0.5 秒那輪：WSL、Claude 的狀態、在忙的 session 的紀錄檔（都在主執行緒，watcher 不歸背景時才跑）。
func _fast_round() -> void:
	_poll_wsl()
	_poll_claude()
	_poll_active()


## 背景那輪還沒做完（watcher 歸背景）。
func poll_in_flight() -> bool:
	return _poll_task >= 0


## 2 秒那輪的讀檔交給 WorkerThreadPool（同 WslClaude 的做法）；上一輪還沒做完就不再排。
func _start_poll() -> void:
	if strict_privacy or _poll_task >= 0 or watcher == null:
		return
	_poll_task = WorkerThreadPool.add_task(_bg_poll.bind(watcher, cfg.rescan_interval_sec), false, "TokenEngine.poll")


## 背景執行緒：只碰傳進來的 watcher（這時主執行緒不碰它），結果放 _poll_out。
func _bg_poll(w: UsageWatcher, rescan_sec: float) -> void:
	var recs := w.poll(rescan_sec)
	_poll_mutex.lock()
	_poll_out = recs
	_poll_mutex.unlock()


## 背景那輪做完了就收：記錄在主執行緒結算（tick／count 訊號照舊從主執行緒發）、存檔、同步 Claude 的狀態，
## 碰上背景而延後的 0.5 秒那輪現在補跑。wait = true：還沒做完就等（stop）。
func _collect_poll(wait: bool) -> void:
	if _poll_task < 0:
		return
	if not wait and not WorkerThreadPool.is_task_completed(_poll_task):
		return
	WorkerThreadPool.wait_for_task_completion(_poll_task)
	_poll_task = -1
	_poll_mutex.lock()
	var records := _poll_out
	_poll_out = []
	_poll_mutex.unlock()
	if _process_records(records):
		_dirty_fast = false
		state.save()
		stats.emit(snapshot_dict(), _active_sessions())
	if not _running:
		return
	_poll_claude()   # claude -p 新寫入 .jsonl 時馬上同步狀態，不等下一輪 0.5 秒
	if _fast_pending:
		_fast_pending = false
		_fast_round()


## 現在幾個 session 在用（背景在跑時用上次算的）。
func _active_sessions() -> int:
	if watcher != null and _poll_task < 0:
		_sessions = watcher.active_sessions(cfg.active_window_sec, Time.get_unix_time_from_system())
	return _sessions


## 紀錄檔看起來還在忙（claude -p；背景在跑時用上次的值）。
func _watcher_log_busy() -> bool:
	if watcher != null and _poll_task < 0:
		_log_busy = watcher.log_busy()
	return _log_busy


func _exit_tree() -> void:
	if _poll_task >= 0:   # 沒走 stop() 就被拿掉（測試、當掉的路徑）：背景那輪一定要等完，不留著跑
		WorkerThreadPool.wait_for_task_completion(_poll_task)
		_poll_task = -1


## 在跑的子 agent 數變了才寫一行 subagents 事件、發 subagents（小雞；2 秒一輪就夠，子 agent 一跑都是幾十秒起跳）。回放不跑這裡。
func _poll_subagents() -> void:
	if strict_privacy or claude == null:
		return
	var n := claude.subagents_working(int(Time.get_unix_time_from_system() * 1000.0))
	if n == _subagents:
		return
	_subagents = n
	print("[claude] 子 agent %d 個" % n)
	_emit({"event": "subagents", "n": n}, Time.get_unix_time_from_system())
	subagents.emit(n)


func _emit_timer() -> void:
	timer.emit(state.egg_timer_sec, cfg.interval_sec, timer_paused())


## Claude 的總狀態（Windows 的 ~/.claude 加上 WSL 裡活著的）變了才寫一行 claude 事件（ts = 牆上時鐘）、發 claude_state（雞想事情）。
## 任一邊在問你 → waiting，否則任一邊在忙 → busy。回放不跑這裡。
func _poll_claude() -> void:
	if strict_privacy or claude == null:
		return
	claude.poll(int(Time.get_unix_time_from_system() * 1000.0))
	_poll_sessions()
	var s := claude.state
	var w := wsl.state() if wsl != null else "idle"
	var log_b := _watcher_log_busy()
	if s == "waiting" or w == "waiting":
		s = "waiting"
	elif s == "busy" or w == "busy" or log_b:
		s = "busy"
	if s == _claude_all:
		return
	_claude_all = s
	print("[claude] %s" % s)
	_emit({"event": "claude", "state": s}, Time.get_unix_time_from_system())
	claude_state.emit(s)


## 同時在忙／在等你的最上層 session 數（Windows 的狀態檔＋沒有狀態檔的 claude -p＋WSL 裡活著的；子 agent 不算）變了才寫一行
## sessions 事件、發 sessions_changed（大餐牌子）。回放不跑這裡。
func _poll_sessions() -> void:
	var n := claude.parallel_sessions(watcher) + (wsl.session_count() if wsl != null else 0)
	if n == _sessions_n:
		return
	_sessions_n = n
	print("[claude] 同時 %d 個 session" % n)
	_emit({"event": "sessions", "n": n}, Time.get_unix_time_from_system())
	sessions_changed.emit(n)


## 現在同時開的 session 數（最後一次發的）。
func parallel_sessions() -> int:
	return _sessions_n


## WSL 裡的 Claude（WslClaude）：背景檢查、活著的資料夾讀新紀錄，跟主資料夾的紀錄一樣算（存檔留給 2 秒那輪）。
func _poll_wsl() -> void:
	if strict_privacy or wsl == null:
		return
	wsl.tick()
	if _process_records(wsl.poll(int(Time.get_unix_time_from_system() * 1000.0))):
		_dirty_fast = true


## Claude 在忙的 session：它們的紀錄檔每 0.5 秒看一次（不等 2 秒那輪、也不等 30 秒的重掃找新檔），
## 回覆一落地就 tick——雞的燈泡、「噗」跟著回覆走。存檔留給 2 秒那輪。背景那輪在跑時不叫（_fast_round 管）。
func _poll_active() -> void:
	if strict_privacy or claude == null or watcher == null or poll_in_flight() or (claude.state == "idle" and not _watcher_log_busy()):
		return
	var paths := PackedStringArray()
	for sid in claude.active_sids():
		paths.append_array(watcher.track(sid))
	for hp in watcher.hot_paths():
		if not paths.has(hp):
			paths.append(hp)
	if paths.is_empty():
		return
	if _process_records(watcher.poll_paths(paths)):
		_dirty_fast = true


## 窩裡有沒開殼的蛋 = 暫停計時（也就是永遠不會生第二顆）。
func timer_paused() -> bool:
	return state.egg_pending


## 打包版（存檔有封條，SaveSeal）：開過的蛋＋窩裡那顆不會比生過的多。拿舊的 state.json（窩裡還有蛋）
## 配新的 inventory.json（那顆已經開過）就會多出來 = 同一顆蛋想開兩次：窩裡那顆收掉、生蛋數補齊（2026-11-18 防拼裝存檔）。
func _check_egg_books() -> void:
	if not SaveSeal.enabled() or inventory.eggs_opened + int(state.egg_pending) <= state.eggs_total:
		return
	print("[save] 開過 %d 顆＋窩裡 %d 顆，比生過的 %d 顆多：存檔被拼裝過，窩裡那顆不算" % [
		inventory.eggs_opened, int(state.egg_pending), state.eggs_total])
	state.egg_pending = false
	state.egg_item = ""
	state.egg_iid = ""
	state.eggs_total = maxi(state.eggs_total, inventory.eggs_opened)
	state.save()


## 點蛋開殼（M2）：清掉窩裡那顆、把生蛋時就決定好的獎品（state.egg_item）寫進收藏庫，發 egg_opened 後緊接 item_granted；計時恢復。
## 舊存檔的蛋（2026-11-18 以前生的，沒有 egg_item）本機模式當場擲骰。
func open_egg() -> void:
	if not _running or not state.egg_pending:
		return
	var item: Dictionary = prizes.by_id.get(state.egg_item, {})
	if steam == null:
		var owned := inventory.unlocked_pets(prizes)
		if state.egg_item == "":
			item = prizes.roll(_rng, owned)
		elif owned.has(String(item.get("id", ""))):
			item = prizes.roll_rarity(_rng, String(item.rarity), owned)   # 生蛋之後才解鎖了同一隻寵物：同稀有度換一件（2026-12-07）
	state.egg_pending = false
	state.egg_item = ""
	state.egg_iid = ""
	state.save()
	var auto := false
	if not item.is_empty():
		inventory.eggs_opened += 1
		auto = inventory.grant(item, prizes.has_art(item))
	print("[egg] 開殼！倒數恢復 → %s" % _item_desc(item, auto))
	_emit({"event": "egg_opened", "eggs_pending": 0}, Time.get_unix_time_from_system())
	egg_opened.emit()
	if not item.is_empty():
		_grant_event(item, "egg")
	_emit_timer()


## 合成（ids = 玩家放進合成格的 craft_cost 件同稀有度物品 → 1 件高一級）：扣掉、抽一件、發 item_granted；不成發 craft_failed。
## 本機模式當場就有結果；Steam 模式送出 exchange、結果回來才發（Main 先鎖住收藏頁等）。
func craft(ids: Array) -> void:
	if not _running:
		craft_failed.emit("stopped")
		return
	if steam == null:
		var item := inventory.craft(prizes, _rng, ids)
		if item.is_empty():
			craft_failed.emit("rules")
			return
		print("[craft] 合成第 %d 次 → %s" % [inventory.crafted, _item_desc(item, inventory.is_equipped(item.id))])
		_grant_event(item, "craft")
		return
	if not _craft_job.is_empty():
		craft_failed.emit("busy")
		return
	var to := inventory.craft_target(prizes, ids)
	if to == "":
		craft_failed.emit("rules")
		return
	var picks := _pick_instances(ids)
	if picks.is_empty():
		print("[craft] 本機收藏跟 Steam 對不上，重新同步")
		craft_failed.emit("out_of_sync")
		refresh_items(true)
		return
	_craft_job = {"ids": ids.duplicate(), "picks": picks}
	print("[craft] 送 Steam 合成 %d 件 → %s" % [ids.size(), to])
	steam.exchange(prizes.rarity_def(to), picks)


func _grant_event(item: Dictionary, via: String) -> void:
	_emit({"event": "item_granted", "item_id": item.id, "rarity": item.rarity, "via": via}, Time.get_unix_time_from_system())
	item_granted.emit(String(item.id), String(item.rarity), via)


static func _item_desc(item: Dictionary, auto_equipped: bool) -> String:
	if item.is_empty():
		return "（沒有獎品：目錄無效）"
	return "%s「%s」%s" % [item.rarity, item.name, "（自動裝備）" if auto_equipped else ""]


# ---------------------------------------------------------------- 回放（等價／回歸測試）

## 把一份紀錄目錄從頭結算成事件流：baseline 從 0 起算、時間全取紀錄的 timestamp、
## 不碰 state.json / token_samples，不發 start/stop/heartbeat，蛋計時器不走。
## 同一份目錄回放兩次必須逐位元相同（tools/check_replay.sh）。
func replay(dir: String, repo_root: String, out_path: String) -> bool:
	if not DirAccess.dir_exists_absolute(dir):
		push_error("--replay 需要一個目錄：%s" % dir)
		return false
	cfg = GameConfig.new(repo_root.path_join("config.json"))
	if not cfg.valid:
		push_error(cfg.error)
		return false
	state = GameState.new("")
	watcher = UsageWatcher.new(dir)
	watcher.rescan()
	_quiet = true
	if FileAccess.file_exists(out_path):
		DirAccess.remove_absolute(out_path)
	_events_fh = _open_append(out_path)
	var records := watcher.poll(cfg.rescan_interval_sec)
	_process_records(records)
	_close_files()
	var snap := snapshot_dict()
	print("[replay] %d 個檔案、%d 則 assistant 訊息 -> %s" % [watcher.offsets.size(), records.size(), out_path.get_file()])
	print("[replay] 原始 %s tk · 加權 %s tk | 計數 %d 格 · 消風 %d 次 | 本輪 %d（Lv%d·%s）" % [
		PyCompat.commas(state.lifetime_raw_tokens), PyCompat.tokens_str(state.lifetime_tokens),
		state.counts_total, state.deflate_total, current_count(), snap.level, snap.name])
	return true


# ---------------------------------------------------------------- 數值引擎

## 回傳 [加權 token × 10, 原始 token 總量]。計入的欄位以權重表為準。
## falsy 當 0、整數字串可用、其餘跳過。
func _usage_totals(usage: Dictionary) -> Array:
	var w10 := 0
	var raw := 0
	for k in cfg.weights10:
		var v = usage.get(k, 0)
		var n := 0
		if v == null or ((v is String or v is Dictionary or v is Array) and v.is_empty()):
			n = 0
		elif v is float or v is int or v is bool:
			n = int(v)
		elif v is String and v.strip_edges().is_valid_int():
			n = int(v.strip_edges())
		else:
			continue
		w10 += n * cfg.weights10[k]
		raw += n
	return [w10, raw]


func _cycle_x() -> int:
	return PET_DEFLATE_COUNTS * cfg.per_count if pet_only else cfg.X


func _cycle_boundaries() -> Array:
	if not pet_only:
		return cfg.boundaries10
	var x := _cycle_x()
	var out: Array = []
	for r in PET_FATNESS_RATIOS:
		if float(r) > 0.0:
			out.append(int(round(float(r) * float(x))))
	out.append(x)
	return out


func fatness_level(cycle10: int) -> Array:
	var ratio := float(cycle10) / float(_cycle_x())
	var idx := 0
	for i in cfg.fatness_levels.size():
		var min_r: float = float(PET_FATNESS_RATIOS[i]) if (pet_only and i < PET_FATNESS_RATIOS.size()) else float(cfg.fatness_levels[i]["min_ratio"])
		if ratio >= min_r:
			idx = i
	return [idx + 1, String(cfg.fatness_levels[idx]["name"])]


## 本輪計數（0 ~ deflate_counts-1）。
func current_count() -> int:
	return state.cycle_tokens / cfg.per_count


## 消風週期進度（0 ~ 1），給訊號與狀態列用。
func progress() -> float:
	return float(state.cycle_tokens) / float(_cycle_x())


func timer_progress() -> float:
	return clampf(state.egg_timer_sec / cfg.interval_sec, 0.0, 1.0)


## start / stop 快照（schema 3）。
func snapshot_dict() -> Dictionary:
	var lv := fatness_level(state.cycle_tokens)
	return {
		"timer_sec": PyCompat.raw(PyCompat.round4_repr(state.egg_timer_sec)),
		"timer_progress": PyCompat.raw(PyCompat.round4_repr(timer_progress())),
		"count": current_count(),
		"progress": PyCompat.raw(PyCompat.round4_repr(progress())),
		"level": lv[0],
		"name": lv[1],
		"eggs_pending": int(state.egg_pending),
		"deflate_total": state.deflate_total,
		"lifetime_raw_tokens": state.lifetime_raw_tokens,
		"lifetime_tokens": PyCompat.raw(PyCompat.tenths_repr(state.lifetime_tokens)),
	}


## Strict Privacy Mode: token counts Claude Code pushed to OtelReceiver (its own OpenTelemetry metrics). No file is read;
## the record goes through the same _process_records as a log line would (coins, fatness, eggs, stats).
func ingest_otel(usage: Dictionary, model: String = "claude-otel", session: String = "otel") -> void:
	if not _running:
		return
	var now := Time.get_unix_time_from_system()
	var rec := {"ts": now, "ts_us": int(now * 1000000.0), "session": session, "model": model, "usage": usage}
	if _process_records([rec]):
		state.save()
		stats.emit(snapshot_dict(), _active_sessions())


## Strict Privacy Mode's active-session count (UsageWatcher.active_sessions does this from the logs): OTel session ids
## seen within cfg.active_window_sec.
func _otel_active(session: String, ts: float) -> int:
	_otel_seen[session] = ts
	var n := 0
	for sid in _otel_seen.keys():
		var age := ts - float(_otel_seen[sid])
		if age <= cfg.active_window_sec:
			n += 1
		elif age > 86400.0:
			_otel_seen.erase(sid)
	_sessions = maxi(1, n)
	return _sessions


func _on_otel_bind_failed(message: String) -> void:
	otel_error.emit(message)


## 把一輪 poll 的記錄（已依 timestamp 排序）逐筆結算；回傳是否有變動。
func _process_records(records: Array) -> bool:
	var dirty := false
	for rec in records:
		var tot := _usage_totals(rec.usage)
		var w10: int = tot[0]
		var raw: int = tot[1]
		if w10 <= 0 and raw <= 0:
			continue
		var ts: float = rec.ts
		var ts_us: int = rec.ts_us
		var sessions := 1
		if watcher != null:
			watcher.touch(rec.session, ts)
			sessions = watcher.active_sessions(cfg.active_window_sec, ts)
		else:
			sessions = _otel_active(String(rec.session), ts)   # Strict Privacy Mode: OTel session ids, no log files (Pet-Only Mode: always 1)
		state.lifetime_tokens += w10
		state.lifetime_raw_tokens += raw
		state.add_hourly(w10, sessions, ts)
		if not _quiet:
			DailyBurn.add(PET_BOOK if pet_only else "claude", raw, ts)   # 分享胖胖卡上的「今天吃掉」（原始 token，同底欄計數）；回放不算
			if not pet_only:
				Telemetry.record_active_agent("claude")   # Steam stat: Claude is in use (a flag; free after the first)
		dirty = true
		_emit_rec({"event": "tick", "tokens": PyCompat.raw(PyCompat.tenths_repr(w10)), "raw": raw,
			"sessions": sessions, "model": rec.model}, ts, ts_us)
		tick.emit(sessions)
		if _samples_fh != null:
			_append(_samples_fh, PyCompat.json_line({"ts": PyCompat.raw(_ts_text(ts, ts_us)),
				"lifetime": PyCompat.raw(PyCompat.tenths_repr(state.lifetime_tokens)),
				"lifetime_raw": state.lifetime_raw_tokens, "model": rec.model}))
		_ingest(w10 if cfg.weighted else raw * PyCompat.SCALE, sessions, ts, ts_us)
	return dirty


## 一筆進帳當下結算：計數、肥度、消風。跨過肥度分界或 X 時切段，
## 依序發 count -> deflate / fatness -> count …，前端照順序播放就能一級一級變肥再消風。
func _ingest(amount10: int, sessions: int, ts: float, ts_us: int) -> void:
	var prev_lvl: int = fatness_level(state.cycle_tokens)[0]
	var remaining := amount10
	var x := _cycle_x()
	var bounds := _cycle_boundaries()
	while remaining > 0:
		var nxt := -1
		for b in bounds:
			if b > state.cycle_tokens:
				nxt = b
				break
		# 找不到分界 = cycle 已 >= X（config 把門檻調低過）：整筆吃下去，交給下面消風
		var step := remaining if nxt < 0 else mini(remaining, nxt - state.cycle_tokens)
		var before := current_count()
		state.cycle_tokens += step
		remaining -= step

		# --- 計數 ---
		var n := current_count() - before
		if n > 0:
			state.counts_total += n
			if not _quiet:
				print("[count] +%d → %d（活躍 session %d）" % [n, current_count(), sessions])
			_emit_rec({"event": "count", "n": n, "count": current_count(), "sessions": sessions}, ts, ts_us)
			count.emit(n, current_count())

		# --- 消風（滿 X，超額結轉） ---
		while state.cycle_tokens >= x:
			state.cycle_tokens -= x
			state.deflate_total += 1
			if not _quiet:
				print("[deflate] 消風！第 %d 次（結轉 %d 格）" % [state.deflate_total, current_count()])
			_emit_rec({"event": "deflate", "count": current_count(),
				"deflate_total": state.deflate_total}, ts, ts_us)
			deflate.emit(state.deflate_total)

		# --- 肥度 ---
		var lvl: int = fatness_level(state.cycle_tokens)[0]
		if lvl != prev_lvl:
			prev_lvl = lvl
			var snap := snapshot_dict()
			if not _quiet:
				print("[fat] 肥度 -> Lv%d·%s" % [snap.level, snap.name])
			_emit_rec({"event": "fatness", "level": snap.level, "name": snap.name,
				"progress": snap.progress}, ts, ts_us)
			fatness.emit(snap.level, progress())


# ---------------------------------------------------------------- 蛋計時器

## 把單調時鐘的流逝加進蛋計時器；單次增量封頂 poll_interval × 2（睡眠、卡頓不計）。
## 窩裡有蛋沒開殼就不計時（playtime 照算），所以同時最多一顆。滿 interval 就生蛋，超額結轉。回傳是否需要存檔。
func _advance_timer() -> bool:
	var now_msec := Time.get_ticks_msec()
	var elapsed := (now_msec - _last_timer_msec) / 1000.0
	_last_timer_msec = now_msec
	if elapsed <= 0.0:
		return false
	elapsed = minf(elapsed, cfg.poll_interval_sec * 2.0)
	state.playtime_sec += elapsed
	var laid := false
	if not timer_paused():
		state.egg_timer_sec += elapsed
		if state.egg_timer_sec >= cfg.interval_sec:
			if steam == null:
				# 一次只生一顆：生了就暫停，開殼後才繼續（超額結轉）；蛋裡是什麼現在就擲
				# 已經解鎖的寵物不再擲（2026-12-07 David：寵物是解鎖制）
				laid = _lay_egg(String(prizes.roll(_rng, inventory.unlocked_pets(prizes)).get("id", "")), "", state.egg_timer_sec - cfg.interval_sec)
			else:
				# Steam 模式：倒數停在 0，跟 Steam 要；給了才生（_on_dropped），沒給隔一陣子再問
				state.egg_timer_sec = cfg.interval_sec
				_retry_left -= elapsed
				if not _drop_in_flight and _retry_left <= 0.0:
					_drop_in_flight = true
					if _drop_status == "":
						_set_drop_status("due")
					steam.request_drop()
	# 計時器每輪 poll 都在動；每輪都存太勤，改為生蛋時或每 60 秒存一次
	_since_save_sec += elapsed
	if laid or _since_save_sec >= 60.0:
		_since_save_sec = 0.0
		return true
	return false


## 生一顆蛋（裡面是 item_id；Steam 的那件 instance id 是 iid，本機空字串），超額結轉 carry 秒。存檔。
func _lay_egg(item_id: String, iid: String, carry: float) -> bool:
	state.egg_timer_sec = maxf(carry, 0.0)
	state.eggs_total += 1
	state.egg_pending = true
	state.egg_item = item_id
	state.egg_iid = iid
	if not _quiet:
		print("[egg] 生金蛋了！歷史第 %d 顆——開殼前不計時" % state.eggs_total)
	_emit({"event": "egg", "timer_sec": PyCompat.raw(PyCompat.round4_repr(state.egg_timer_sec)),
		"eggs_pending": 1, "eggs_total": state.eggs_total}, Time.get_unix_time_from_system())
	egg.emit()
	state.save()
	return true


# ---------------------------------------------------------------- Steam（2026-11-18，DESIGN §07）

func _steam_start() -> void:
	steam.attach(prizes)
	steam.dropped.connect(_on_dropped)
	steam.drop_empty.connect(_on_drop_empty)
	steam.exchanged.connect(_on_exchanged)
	steam.exchange_failed.connect(_on_exchange_failed)
	steam.synced.connect(_on_synced)
	if state.egg_pending and state.egg_iid == "":
		# 本機版生的蛋（Steam 收藏庫裡沒有那件）：收掉，倒數直接到，馬上跟 Steam 要一顆
		print("[egg] 窩裡是本機版的蛋，換成跟 Steam 要")
		state.egg_pending = false
		state.egg_item = ""
		state.egg_timer_sec = cfg.interval_sec
		state.save()
	if not steam.available:
		_set_drop_status("offline")
	refresh_items(true)


## 收藏庫跟 Steam 對一次（結果 → _on_synced）。force = 不管多久前才對過。
func refresh_items(force := false) -> void:
	if steam == null:
		return
	var now := Time.get_ticks_msec()
	if not force and now - _last_sync_msec < int(SYNC_MIN_GAP_SEC * 1000.0):
		return
	_last_sync_msec = now
	_sync_left = SYNC_EVERY_SEC
	steam.sync()


func _set_drop_status(s: String) -> void:
	if s != _drop_status:
		_drop_status = s
		drop_status.emit(s)


func _on_dropped(prize_id: String, iid: String) -> void:
	_drop_in_flight = false
	_empty_streak = 0
	_set_drop_status("")
	if prize_id == "" or not prizes.by_id.has(prize_id):
		# 目錄裡沒有的 itemdef（Steam 那邊的設定比這一版新）：東西在 Steam 收藏庫，這版畫不出來，這顆不演
		print("[egg] Steam 掉了這一版不認得的物品，這次不生蛋")
		state.egg_timer_sec = 0.0
		state.save()
		_emit_timer()
		return
	var stacks: Dictionary = _owned.get(prize_id, {})
	stacks[iid] = int(stacks.get(iid, 0)) + 1
	_owned[prize_id] = stacks
	_lay_egg(prize_id, iid, 0.0)
	_emit_timer()


func _on_drop_empty(why: String) -> void:
	_drop_in_flight = false
	_empty_streak += 1
	_retry_left = DROP_RETRY_SLOW_SEC if _empty_streak >= DROP_RETRY_SLOW_AFTER else DROP_RETRY_SEC
	_set_drop_status("offline" if why == "offline" else "due")
	if why != "offline" or _empty_streak == 1:
		print("[egg] Steam 這次沒給（%s），%.0f 秒後再問" % [why, _retry_left])


## 合成要用掉的 Steam instance（iid -> 數量）：每個 id 照數量從持有的堆裡拿，窩裡那顆不拿。不夠回空 Dictionary。
func _pick_instances(ids: Array) -> Dictionary:
	var need := {}
	for id in ids:
		need[String(id)] = int(need.get(String(id), 0)) + 1
	var picks := {}
	for id in need:
		var left: int = need[id]
		var stacks: Dictionary = _owned.get(id, {})
		for iid in stacks:
			if left <= 0:
				break
			var free := int(stacks[iid]) - (1 if state.egg_pending and iid == state.egg_iid else 0)
			var take := mini(free, left)
			if take > 0:
				picks[iid] = take
				left -= take
		if left > 0:
			return {}
	return picks


func _on_exchanged(prize_id: String, iid: String) -> void:
	var job := _craft_job
	_craft_job = {}
	var used: Dictionary = job.get("picks", {})
	for pid in _owned:
		var stacks: Dictionary = _owned[pid]
		for u in used:
			if stacks.has(u):
				stacks[u] = int(stacks[u]) - int(used[u])
				if int(stacks[u]) <= 0:
					stacks.erase(u)
	var item: Dictionary = prizes.by_id.get(prize_id, {})
	if item.is_empty() or job.is_empty():
		print("[craft] Steam 合成出這一版不認得的物品，重新同步")
		craft_failed.emit("unknown")
		refresh_items(true)
		return
	var mine: Dictionary = _owned.get(prize_id, {})
	mine[iid] = int(mine.get(iid, 0)) + 1
	_owned[prize_id] = mine
	inventory.apply_craft(job.ids, item, prizes.has_art(item))
	print("[craft] 合成第 %d 次（Steam）→ %s" % [inventory.crafted, _item_desc(item, inventory.is_equipped(item.id))])
	_grant_event(item, "craft")
	refresh_items(true)


func _on_exchange_failed(why: String) -> void:
	_craft_job = {}
	print("[craft] Steam 合成沒成（%s）" % why)
	craft_failed.emit(why)
	if why != "offline":
		refresh_items(true)


## Steam 收藏庫的整份清單：重建 _owned、本機快取的數量（窩裡那顆不算，開殼才加），檢查窩裡那顆還在不在。
## 掉落、合成還在等結果時這份可能半新半舊：不套用，等它們回來後的那次同步。
func _on_synced(owned: Array) -> void:
	if _drop_in_flight or not _craft_job.is_empty():
		return
	_owned = {}
	var counts := {}
	var egg_seen := false
	for row in owned:
		var pid := String(row.prize_id)
		if pid == "":
			continue
		var stacks: Dictionary = _owned.get(pid, {})
		stacks[String(row.iid)] = int(row.qty)
		_owned[pid] = stacks
		var n := int(row.qty)
		if state.egg_pending and String(row.iid) == state.egg_iid:
			egg_seen = true
			n -= 1
			state.egg_item = pid
		counts[pid] = int(counts.get(pid, 0)) + n
	if state.egg_pending and state.egg_iid != "" and not egg_seen:
		print("[egg] 窩裡那顆在 Steam 收藏庫裡找不到了（交易掉了？），不算")
		state.egg_pending = false
		state.egg_item = ""
		state.egg_iid = ""
		state.save()
		egg_revoked.emit()
		_emit_timer()
	if inventory.sync_counts(counts, prizes):
		print("[steam] 收藏庫跟 Steam 對過：%d 件（%d 種）" % [inventory.total_items(), inventory.items.size()])
		inventory_changed.emit()


# ---------------------------------------------------------------- 事件檔

static func _ts_text(ts: float, ts_us: int) -> String:
	return PyCompat.us_repr(ts_us) if ts_us >= 0 else PyCompat.float_repr(ts)


## 進帳類事件（tick/count/fatness/deflate）：ts 取紀錄的 timestamp。
func _emit_rec(ev: Dictionary, ts: float, ts_us: int) -> void:
	_emit(ev, PyCompat.raw(_ts_text(ts, ts_us)))


## 補上 ts 寫一行（start/stop/heartbeat/egg 傳牆上時鐘的 float）。
func _emit(ev: Dictionary, ts_value) -> void:
	ev["ts"] = ts_value
	_append(_events_fh, PyCompat.json_line(ev))
	_last_emit_msec = Time.get_ticks_msec()


## Godot 沒有 append 模式：既有檔用 READ_WRITE 開後 seek_end，之後每行 flush。
static func _open_append(path: String) -> FileAccess:
	var f := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if f == null:
		push_warning("無法寫入 %s" % path)
		return null
	f.seek_end()
	return f


static func _append(f: FileAccess, line: String) -> void:
	if f == null:
		return
	f.store_string(line + "\n")
	f.flush()


func _close_files() -> void:
	for f in [_events_fh, _samples_fh]:
		if f != null:
			f.close()
	_events_fh = null
	_samples_fh = null


## 超過上限就改名為 .1（events.jsonl 與 token_samples.jsonl 於 start 時各做一次）。
static func _rotate(path: String, limit_bytes: int) -> void:
	if UsageWatcher.file_size(path) > limit_bytes:
		var rotated := path + ".1"
		DirAccess.rename_absolute(path, rotated)
		print("[rotate] %s 超過 %s bytes，已輪替為 %s" % [path.get_file(), PyCompat.commas(limit_bytes), rotated.get_file()])
