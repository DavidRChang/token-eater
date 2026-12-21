class_name CodexUsage
extends Node
## Codex（OpenAI 的 coding agent）用量：第二隻雞的資料來源（2026-11-23 David：Codex 做成第二隻雞，之後換成別的動物）。
## 只讀 Codex 自己寫在本機的 session 紀錄 <codex 目錄>/sessions/YYYY/MM/DD/rollout-*.jsonl：不打任何 OpenAI 端點、
## 不碰 auth.json（零帳號風險）。<codex 目錄> = 環境變數 CODEX_HOME，沒有就 ~/.codex。
## 每行一個 JSON，用到的只有 type = event_msg 的這幾種（2026-11-23 對過 David 的 Codex Desktop 0.147–0.153 紀錄）：
##   token_count：info.total_token_usage.total_tokens = 這個 session 的累計 token（同一個總數會重複發，所以算「比上次多多少」）；
##     rate_limits.primary / secondary = {used_percent, window_minutes, resets_at（unix 秒）}。Plus 是 5 小時（300 分）＋每週（10080 分），
##     Pro 跟有些 Plus 帳號只有每週（David 2026-08–09 的紀錄全部只有每週）。用 API key 的沒有 rate_limits（null）。
##   task_started → 在忙；task_complete、turn_aborted → 閒著。等你核准的對話框不寫進紀錄，所以這隻雞沒有「?」。
## 結束的 session Codex 會壓成 .jsonl.zst（資料庫裡的路徑照舊寫 .jsonl）：開場找「最後一次的額度」時連 .zst 一起看
## （Godot 自己解得開 zstd，frame header 裡有原始大小）；之後只 tail 還在寫的 .jsonl。
## 開場時已經有的檔一律從檔尾開始（之前用掉的 token 不變硬幣）；之後才出現的 session 從頭讀。舊 session 被接著用（resume）
## 是寫回原本日期的資料夾，所以每 FULL_SCAN_SEC 秒整棵 sessions 樹掃一次，平常只看今天、昨天的資料夾。

signal tokens(n: int)                 # 新用掉的 token（各 session 累計數的增量加總）
signal reply                          # 一則回覆落地（有新 token 的 token_count；在 tokens 前面發）：雞的燈泡／噗
signal state_changed(s: String)       # busy / idle（ClaudeStatus 同名狀態，雞的 set_claude_state 直接吃）
signal sessions_changed(n: int)       # 同時在忙的 session 有幾個（_busy 的數目，變了才發，2026-12-17 大餐牌子）
signal limits_changed(short: Dictionary, long: Dictionary, reached: bool)   # {pct（0–100）, resets_at（unix 秒，0 = 不知道）, minutes}；沒有那個額度 = {}

const POLL_SEC := 0.5
const QUICK_SCAN_SEC := 3.0      # 今天、昨天的資料夾：新開的 session
const FULL_SCAN_SEC := 30.0      # 整棵樹：被接著用的舊 session
const START_LOOKBACK := 6        # 開場最多往回看幾個 session 找額度
const TAIL_BYTES := 4 << 20      # 開場／中途發現的舊檔：只讀最後這麼多找累計 token
const MAX_READ := 32 << 20       # 一次 poll 每個檔最多讀這麼多（一行超大就分幾次）
const BUSY_STALE_SEC := 900.0    # 在忙、可是這麼久都沒寫任何東西：當作 Codex 被關掉了（沒寫 task_complete）
const SHORT_MAX_MIN := 1440      # window_minutes 不超過一天的算「短的」（5 小時），其他算每週
const NEW_SLACK_SEC := 5.0       # session_meta 比啟動早這麼一點也算新的（時鐘、寫檔延遲）
const SHORT_LINE := 16384        # event_msg 的行（token_count 約 1 KB）不會比這長
const HOT_SEC := 600.0          # 這麼久內寫過的檔每輪都開來看（修改時間只到秒，最後一筆可能跟上次讀同一秒）

var home := ""
var available := false           # sessions 資料夾在不在
var state := "idle"
var _dir := ""
var _t0 := 0.0                   # 啟動的 unix 秒
var _files := {}                 # path -> {off: int, total: int（-1 = 不知道）}
var _snap := {}                  # 最後一次的 rate_limits（原樣）
var _shown := {}                 # 上次發出去的 limits（比對用）
var _poll := 0.0
var _quick := 0.0
var _full := 0.0
var _last_write := 0.0           # 最後一次讀到新行的 unix 秒
var _busy := {}                  # path -> 那個 session 最後一次寫東西的 unix 秒：task_started 之後、還沒 task_complete／turn_aborted 的
                                 # （2026-12-10：同時開好幾個 Codex session 時，一個做完不能把還在跑的那個也當成閒著）
var _started := false
var _sessions_n := 0             # 上次發的同時在忙的 session 數
var async_start := AppConfig.live_game()   # open-source edition (v0.3.1): start()'s baseline on WorkerThreadPool (tests: synchronous)
var _start_task := -1            # that task (-1 = none / adopted)
var _base: CodexUsage            # the detached copy it fills (_collect_start adopts it)


## <codex 目錄>：CODEX_HOME，沒有就家目錄底下的 .codex。
static func default_home() -> String:
	var h := OS.get_environment("CODEX_HOME")
	if h != "":
		return h
	var user := OS.get_environment("USERPROFILE") if OS.get_name() == "Windows" else OS.get_environment("HOME")
	return user.path_join(".codex") if user != "" else ""


## 這台電腦有沒有 Codex（有 <codex 目錄>/sessions）：設定頁那排、第二隻雞要不要開。
static func detected(h := "") -> bool:
	if h == "":
		h = default_home()
	return h != "" and DirAccess.dir_exists_absolute(h.path_join("sessions"))


## Windows 的路徑：CODEX_HOME 常是反斜線（C:\Users\x\.codex\），USERPROFILE 接 "/.codex" 是混的。統一成正斜線、去掉結尾的斜線，
## _files 的鍵、印出來的路徑才不會一下 \ 一下 /（"C:\x\.codex\" 接 "sessions" 會變成 "C:\x\.codex\/sessions"）。
## 不做 simplify_path：\\wsl$\Ubuntu\… 這種 UNC 開頭的兩個斜線要留著。
static func norm_home(p: String) -> String:
	var n := p.replace("\\", "/")
	while n.length() > 1 and n.ends_with("/") and not n.ends_with(":/"):
		n = n.substr(0, n.length() - 1)
	return n


func start(codex_home: String) -> void:
	home = norm_home(codex_home)
	_dir = home.path_join("sessions")
	available = DirAccess.dir_exists_absolute(_dir)
	_t0 = Time.get_unix_time_from_system()
	_started = true
	if not available:
		print("[codex] 沒有 %s：等 Codex 第一次寫紀錄" % _dir)
		return
	if async_start:   # open-source edition (v0.3.1): a big sessions/ tree is walked and read off the main thread
		_base = CodexUsage.new()
		_base._dir = _dir
		_start_task = WorkerThreadPool.add_task(_baseline_into.bind(_base), false, "CodexUsage.start")
		return
	_baseline_into(self)
	print("[codex] 看 %s：%d 個還在寫的 session、額度 %s" % [_dir, _files.size(), "有" if not _snap.is_empty() else "還沒有"])
	_emit_limits.call_deferred(true)
	if state != "idle":
		state_changed.emit.call_deferred(state)
	_sync_sessions.call_deferred()   # 開場時已經有好幾個在忙：訊號接好之後發


## Open-source edition (v0.3.1): the start-up baseline - walk sessions/, register every .jsonl from its end, read the
## newest sessions' history (rate limits, busy) - into u. Tests: on the main thread (u = self). The game (async_start):
## on WorkerThreadPool into a detached copy nothing else touches until _collect_start adopts it.
static func _baseline_into(u: CodexUsage) -> void:
	var all := u._walk_all()
	all.sort_custom(func(a, b): return a.mtime > b.mtime)   # 新的在前
	for f in all:
		if f.path.ends_with(".jsonl"):
			u._files[f.path] = {"off": _size(f.path), "total": -1}
	u._read_history(all)


## Adopt the background baseline once it is done (wait = true: wait for it). true = the baseline is in place.
func _collect_start(wait: bool) -> bool:
	if _start_task < 0:
		return true
	if not wait and not WorkerThreadPool.is_task_completed(_start_task):
		return false
	WorkerThreadPool.wait_for_task_completion(_start_task)
	_start_task = -1
	_files = _base._files
	_busy = _base._busy
	_snap = _base._snap
	_last_write = _base._last_write
	state = _base.state
	_base.free()
	_base = null
	print("[codex] 看 %s：%d 個還在寫的 session、額度 %s" % [_dir, _files.size(), "有" if not _snap.is_empty() else "還沒有"])
	_emit_limits(true)
	if state != "idle":
		state_changed.emit(state)
	_sync_sessions()
	return true


func _exit_tree() -> void:
	if _start_task >= 0:   # never leave the start-up task running
		WorkerThreadPool.wait_for_task_completion(_start_task)
		_start_task = -1
	if _base != null:
		_base.free()
		_base = null


func _process(delta: float) -> void:
	if not _started:
		return
	if not _collect_start(false):
		return   # baseline still loading in the background
	_poll += delta
	_quick += delta
	_full += delta
	if _poll < POLL_SEC:
		return
	_poll = 0.0
	if not available:
		available = DirAccess.dir_exists_absolute(_dir)
		if not available:
			return
	var full := false
	if _full >= FULL_SCAN_SEC:
		_full = 0.0
		_quick = 0.0
		full = true
		_register(_walk_all())
	elif _quick >= QUICK_SCAN_SEC:
		_quick = 0.0
		_register(_walk_recent())
	poll_live(full)


## 讀所有檔的新行（測試直接叫）。最近 HOT_SEC 內寫過的每輪都開來看；其他的只看修改時間，變了才開
## （舊版 Codex 不壓縮，sessions 裡可能有幾百個 .jsonl）。
func poll_now() -> void:
	_collect_start(true)
	poll_live(true)


## 0.5 秒那輪（_process）：只看熱的檔——HOT_SEC 內寫過的、在忙的 session、剛登記還沒看過的；
## 冷的檔（舊 session 被接著用）等 FULL_SCAN_SEC 那輪（all = true）才看修改時間（2026-12-17 perf-lag-fix：以前每 0.5 秒全部 stat）。
func poll_live(all: bool) -> void:
	var now := Time.get_unix_time_from_system()
	for path in _files.keys():
		var f: Dictionary = _files[path]
		if not all and not is_hot(f, now) and not _busy.has(path):
			continue
		var mt := FileAccess.get_modified_time(path)
		if mt == int(f.get("mt", -1)) and now - float(mt) > HOT_SEC:
			continue
		f.mt = mt
		_read_new(path)
	# 在忙、可是那個 session 這麼久都沒寫任何東西：當作那個 Codex 被關掉了（沒寫 task_complete）。每個 session 各算各的
	for p in _busy.keys():
		if now - float(_busy[p]) > BUSY_STALE_SEC:
			_busy.erase(p)
	_sync_state()
	_emit_limits(false)


## 這個檔算熱的：還沒看過修改時間（剛登記）、或 HOT_SEC 內寫過。
static func is_hot(f: Dictionary, now: float) -> bool:
	return not f.has("mt") or now - float(f.mt) <= HOT_SEC


## 現在的兩個額度（重置時間過了的那個當 0%）：{short, long, reached}。
func limits() -> Dictionary:
	var now := Time.get_unix_time_from_system()
	var short := {}
	var long := {}
	for k in ["primary", "secondary"]:
		var w = _snap.get(k)
		if not (w is Dictionary) or not _is_num(w.get("used_percent")):
			continue   # 沒有、null、寫壞的（字串、物件）都跳過：float(物件) 在 Godot 4 會丟錯
		var minutes := int(w.get("window_minutes")) if _is_num(w.get("window_minutes")) else 0
		var resets := float(w.get("resets_at")) if _is_num(w.get("resets_at")) else 0.0
		var pct := clampf(float(w.used_percent), 0.0, 100.0)
		if resets > 0.0 and now >= resets:
			pct = 0.0   # 重置過了：Codex 還沒寫新的一筆（沒在用）也知道是 0
			resets = 0.0
		var d := {"pct": pct, "resets_at": resets, "minutes": minutes}
		if minutes > 0 and minutes <= SHORT_MAX_MIN and short.is_empty():
			short = d
		elif long.is_empty():
			long = d
		elif short.is_empty():
			short = d
	var reached := (not short.is_empty() and float(short.pct) >= 99.95) or (not long.is_empty() and float(long.pct) >= 99.95)
	return {"short": short, "long": long, "reached": reached}


func _emit_limits(force: bool) -> void:
	if _snap.is_empty():
		return
	var l := limits()
	var key := {"s": _round(l.short), "l": _round(l.long), "r": l.reached}
	if not force and key == _shown:
		return
	_shown = key
	limits_changed.emit(l.short, l.long, l.reached)


static func _round(w: Dictionary) -> Array:
	return [] if w.is_empty() else [snappedf(float(w.pct), 0.1), int(w.resets_at), int(w.minutes)]


func _set_state(s: String) -> void:
	if s == state:
		return
	state = s
	state_changed.emit(s)


## 總狀態 = 任何一個 session 在忙就是 busy（共用一隻雞的好幾個 Codex 視窗／分頁）。
func _sync_state() -> void:
	_set_state("busy" if not _busy.is_empty() else "idle")
	_sync_sessions()


func _sync_sessions() -> void:
	var n := _busy.size()
	if n != _sessions_n:
		_sessions_n = n
		sessions_changed.emit(n)


## 現在同時在忙的 session 數（最後一次發的；Codex 一個 rollout 檔一個 session，子 agent 不另外開檔）。
func parallel_sessions() -> int:
	return _sessions_n


# ---------------------------------------------------------------- 讀檔

## 一個檔從 off 讀到最後一個換行；半行留著下次讀。
func _read_new(path: String) -> void:
	var f: Dictionary = _files[path]
	var size := _size(path)
	if size < 0:
		_files.erase(path)   # 檔不見了（壓成 .zst、刪掉）
		if _busy.erase(path):
			_sync_state()   # 那個 session 收掉了：不再算它在忙
		return
	if size < int(f.off):
		f.off = size   # 變小了（重寫）：從新的檔尾開始
		f.total = -1
		return
	if size == int(f.off):
		return
	var fa := FileAccess.open(path, FileAccess.READ)
	if fa == null:
		return
	fa.seek(int(f.off))
	var buf := fa.get_buffer(mini(size - int(f.off), MAX_READ))
	fa.close()
	var nl := buf.rfind(10)
	if nl < 0:
		if buf.size() >= MAX_READ:
			f.off = int(f.off) + buf.size()   # 一行比 MAX_READ 還長：不是我們要的那種行，跳過
		return
	f.off = int(f.off) + nl + 1
	_last_write = Time.get_unix_time_from_system()
	if _busy.has(path):
		_busy[path] = _last_write   # 還在寫：還在忙（BUSY_STALE_SEC 從這裡重算）
	for line in buf.slice(0, nl).get_string_from_utf8().split("\n", false):
		_line(path, line)


## 一行：只看 event_msg。Codex 把 type 寫在 payload 前面，看行首就知道；不在行首的只有不長的行才找（工具輸出那種幾 MB 的行不整行 parse）。
func _line(path: String, line: String) -> void:
	if not line.substr(0, 200).contains("\"event_msg\"") and (line.length() > SHORT_LINE or not line.contains("\"event_msg\"")):
		return
	var o = JSON.parse_string(line)
	if not (o is Dictionary) or o.get("type") != "event_msg" or not (o.get("payload") is Dictionary):
		return
	var p: Dictionary = o.payload
	var kind = p.get("type")
	if not (kind is String):
		return   # 寫壞的行（type 是數字、null）：String(數字) 在 Godot 4 會丟錯，整個函式中斷
	match kind:
		"token_count":
			_token_count(path, p)
		"task_started":
			_busy[path] = Time.get_unix_time_from_system()
			_sync_state()
		"task_complete", "turn_aborted":
			_busy.erase(path)   # 只有這個 session 做完：別的 session 還在跑就照樣忙
			_sync_state()


func _token_count(path: String, p: Dictionary) -> void:
	if has_window(p.get("rate_limits")):
		_snap = p.rate_limits   # primary、secondary 都是 null 的那種不收：不然手上好好的額度會被一筆空的蓋掉
	var info = p.get("info")
	if not (info is Dictionary):
		return
	var total := _total_of(info, "total_token_usage")
	if total < 0:
		return
	var f: Dictionary = _files[path]
	var prev := int(f.total)
	var add := 0
	if prev < 0:
		add = maxi(_total_of(info, "last_token_usage"), 0)   # 不知道上一筆（開場時檔尾沒找到）：只算這一口
	elif total >= prev:
		add = total - prev   # 同一個總數重發 = 0
	else:
		# 累計數變小（2026-12-10）：這個 session 的計數從頭算了（舊版 Codex 接著用 resume 不帶上次的總數、檔被重寫）。
		# 以前停在舊的最大值，要等新的總數超過它才又有硬幣（可能好幾個小時吃不到）；現在以新的總數為準，這一口照 last_token_usage 算。
		add = clampi(_total_of(info, "last_token_usage"), 0, total)
	f.total = total
	if add > 0:
		reply.emit()
		tokens.emit(add)


static func _total_of(info: Dictionary, k: String) -> int:
	var u = info.get(k)
	if not (u is Dictionary) or not (u.get("total_tokens") is float or u.get("total_tokens") is int):
		return -1   # 沒有、null、寫壞的（字串之類）都當不知道
	return maxi(int(u.total_tokens), 0)


## rate_limits 那塊至少有一個看得懂的額度（primary／secondary 有數字的 used_percent）。
static func has_window(rl) -> bool:
	if not (rl is Dictionary):
		return false
	for k in ["primary", "secondary"]:
		var w = rl.get(k)
		if w is Dictionary and _is_num(w.get("used_percent")):
			return true
	return false


static func _is_num(v) -> bool:
	return v is float or v is int


# ---------------------------------------------------------------- 開場：往回找

## 新到舊看 START_LOOKBACK 個 session（含 .zst）：最後一次的額度、還在寫的檔的累計 token、Codex 是不是正在忙。
func _read_history(newest_first: Array) -> void:
	var seen := 0
	for f in newest_first:
		if seen >= START_LOOKBACK:
			break
		seen += 1
		var live: bool = f.path.ends_with(".jsonl")
		var text := _read_text(f.path, TAIL_BYTES if live else -1)
		if text == "":
			continue
		if live and _files.has(f.path):
			var last := _last_line_with(text, "\"token_count\"", func(o: Dictionary) -> bool: return o.payload.get("info") is Dictionary)
			if not last.is_empty():
				_files[f.path].total = _total_of(last.payload.info, "total_token_usage")
		# 開場時正在忙的 session（不只最新那個：好幾個 Codex 同時在跑也都算），最近 BUSY_STALE_SEC 內寫過的才算
		if live and _files.has(f.path) and Time.get_unix_time_from_system() - float(f.mtime) < BUSY_STALE_SEC:
			var started := text.rfind("\"task_started\"")
			if started >= 0 and started > maxi(text.rfind("\"task_complete\""), text.rfind("\"turn_aborted\"")):
				_busy[f.path] = float(f.mtime)
		if _snap.is_empty():
			var rl := _last_line_with(text, "\"token_count\"", func(o: Dictionary) -> bool: return has_window(o.payload.get("rate_limits")))
			if not rl.is_empty():
				_snap = rl.payload.rate_limits
	if not _busy.is_empty():
		state = "busy"
	_last_write = Time.get_unix_time_from_system()


## 從後面往前找含 needle、而且 accept 說好的 event_msg 那行（最多看 64 行）。
static func _last_line_with(text: String, needle: String, accept: Callable) -> Dictionary:
	var at := text.length()
	for i in 64:
		var from := at - needle.length()   # rfind 的起點超過「長度 − needle 長度」就直接回 -1（Godot 4.7 實測）
		if from < 0:
			return {}
		var hit := text.rfind(needle, from)
		if hit < 0:
			return {}
		var start := text.rfind("\n", hit) + 1
		var end := text.find("\n", hit)
		if end < 0:
			end = text.length()
		at = start
		var o = JSON.parse_string(text.substr(start, end - start))
		if o is Dictionary and o.get("type") == "event_msg" and o.get("payload") is Dictionary and accept.call(o):
			return o
		if start == 0:
			return {}
	return {}


## 整個檔（.zst 先解開）；tail_bytes > 0：只要最後這麼多（.jsonl 才有用）。
static func _read_text(path: String, tail_bytes := -1) -> String:
	var b := PackedByteArray()
	if path.ends_with(".zst"):
		b = unzstd(FileAccess.get_file_as_bytes(path))
	else:
		var fa := FileAccess.open(path, FileAccess.READ)
		if fa == null:
			return ""
		var size := fa.get_length()
		if tail_bytes > 0 and size > tail_bytes:
			fa.seek(size - tail_bytes)
		b = fa.get_buffer(size - fa.get_position())
		fa.close()
	return b.get_string_from_utf8()


## 解 zstd（單一 frame、header 有原始大小：Codex 壓的都是這種）；看不懂就回空的。
static func unzstd(b: PackedByteArray) -> PackedByteArray:
	if b.size() < 6 or b.decode_u32(0) != 0xFD2FB528:
		return PackedByteArray()
	var fhd := b[4]
	var pos := 5
	if (fhd & 0x20) == 0:
		pos += 1   # window descriptor（single segment 時沒有）
	pos += [0, 1, 2, 4][fhd & 3]   # dictionary id
	var fcs := 0
	match fhd >> 6:
		0:
			fcs = b[pos] if (fhd & 0x20) != 0 else 0
		1:
			fcs = b.decode_u16(pos) + 256
		2:
			fcs = b.decode_u32(pos)
		3:
			fcs = b.decode_u64(pos)
	if fcs <= 0 or fcs > (512 << 20):
		return PackedByteArray()
	return b.decompress(fcs, FileAccess.COMPRESSION_ZSTD)


# ---------------------------------------------------------------- 找檔

## 新出現的 .jsonl：session_meta 比啟動晚 = 新的 session，從頭讀；不然（舊的被接著用、解壓回來）從檔尾開始。
func _register(found: Array) -> void:
	for f in found:
		if not f.path.ends_with(".jsonl") or _files.has(f.path):
			continue
		var meta_ts := _meta_time(f.path)
		if meta_ts >= _t0 - NEW_SLACK_SEC:
			_files[f.path] = {"off": 0, "total": 0}
			print("[codex] 新的 session：%s" % f.path.get_file())
		else:
			_files[f.path] = {"off": _size(f.path), "total": -1}
			var text := _read_text(f.path, TAIL_BYTES)
			var last := _last_line_with(text, "\"token_count\"", func(o: Dictionary) -> bool: return o.payload.get("info") is Dictionary)
			if not last.is_empty():
				_files[f.path].total = _total_of(last.payload.info, "total_token_usage")
			print("[codex] 接著用的舊 session：%s" % f.path.get_file())


## 檔案第一行（session_meta）的 timestamp（unix 秒）；讀不到回 0（當舊的）。
static func _meta_time(path: String) -> float:
	var fa := FileAccess.open(path, FileAccess.READ)
	if fa == null:
		return 0.0
	var head := fa.get_buffer(mini(fa.get_length(), 4096)).get_string_from_utf8()
	fa.close()
	var m := RegEx.create_from_string("\"timestamp\"\\s*:\\s*\"(\\d{4}-\\d\\d-\\d\\dT\\d\\d:\\d\\d:\\d\\d)").search(head)
	if m == null:
		return 0.0
	return Time.get_unix_time_from_datetime_string(m.get_string(1))


## 今天、昨天的資料夾（Codex 用本地日期；跨午夜、時區都涵蓋到）。
func _walk_recent() -> Array:
	var out: Array = []
	var now := Time.get_unix_time_from_system()
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var days := {}
	for dt in [0, -86400]:
		for b in [bias, 0]:
			var d := Time.get_date_dict_from_unix_time(int(now) + dt + b)
			days["%04d/%02d/%02d" % [d.year, d.month, d.day]] = true
	for day in days:
		_list_files(_dir.path_join(day), out)
	return out


## 整棵 sessions 樹（YYYY/MM/DD 三層）。
func _walk_all() -> Array:
	var out: Array = []
	for y in _subdirs(_dir):
		for m in _subdirs(_dir.path_join(y)):
			for d in _subdirs(_dir.path_join(y).path_join(m)):
				_list_files(_dir.path_join(y).path_join(m).path_join(d), out)
	return out


static func _subdirs(path: String) -> PackedStringArray:
	var da := DirAccess.open(path)
	return da.get_directories() if da != null else PackedStringArray()


static func _list_files(dir: String, out: Array) -> void:
	var da := DirAccess.open(dir)
	if da == null:
		return
	for n in da.get_files():
		if n.begins_with("rollout-") and (n.ends_with(".jsonl") or n.ends_with(".jsonl.zst")):
			var p := dir.path_join(n)
			out.append({"path": p, "mtime": FileAccess.get_modified_time(p)})


static func _size(path: String) -> int:
	var fa := FileAccess.open(path, FileAccess.READ)
	if fa == null:
		return -1
	var n := fa.get_length()
	fa.close()
	return n
