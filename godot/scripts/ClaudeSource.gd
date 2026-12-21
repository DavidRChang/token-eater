class_name ClaudeSource
extends Node
## 預設以外的 Claude 帳號那隻雞（CoopHen）的資料（2026-11-25；訊號同 CodexUsage，CoopHen 不用管是哪家）：
##   tokens／reply = 那個資料夾 projects/ 的新紀錄（UsageWatcher；開場前的不算；同主視窗那隻算原始 token：四種 usage 加總）。
##     每 FULL_SEC 秒全部看一次；正在忙的 session 每 POLL_SEC 秒看（同 TokenEngine._poll_active：燈泡、「噗」跟著回覆走）。
##   state_changed = 那個資料夾 sessions/ 的狀態檔（ClaudeStatus）：busy／waiting（「?」）／idle。
##   limits_changed = 用那個資料夾的登入問 /api/oauth/usage（SessionUsage.root）：five_hour = short（管胖瘦）、seven_day = long（Weekly 小血條）。
##     重置時間過了、還沒問到新的：先當 0%（雞醒來），順便催一次。
## 主視窗那隻（預設帳號）不用這個：它走 TokenEngine + Main 的 SessionUsage。

signal tokens(n: int)
signal reply
signal state_changed(s: String)
signal limits_changed(short: Dictionary, long: Dictionary, reached: bool)
signal hint(kind: String)
signal subagents(n: int)
signal sessions_changed(n: int)   # 同時在忙／在等你的最上層 session 有幾個（變了才發，2026-12-17 大餐牌子；子 agent 不算）

const POLL_SEC := 0.5
const FULL_SEC := 2.0
const RESCAN_SEC := 3.0   # 2026-12-10：claude -p 不寫 sessions/<pid>.json，3 秒內就能掃到新開的 .jsonl
const TOKEN_KEYS := ["input_tokens", "output_tokens", "cache_creation_input_tokens", "cache_read_input_tokens"]
const SHORT_MIN := 300      # five_hour
const LONG_MIN := 10080     # seven_day

var dir := ""
var state := "idle"
var _watcher: UsageWatcher
var _status: ClaudeStatus
var _usage: SessionUsage
var _short := {}
var _long := {}
var _hint := ""
var _acc := 0.0
var _full := 0.0
var _started := false
var _emit_queued := false   # 同一個回應先給 weekly 再給 5 小時：併成一次發（不然雞先跟 weekly 定大小、馬上又換）
var _subagents := 0
var _sessions_n := 0


func start(claude_dir: String, poll_sec := 60.0) -> void:
	dir = claude_dir
	_watcher = UsageWatcher.new(dir.path_join("projects"))
	_watcher.live_poll = true   # 2026-12-17 perf-lag-fix：每 2 秒只看熱的檔、3 秒的重掃只重列變了的資料夾（同 TokenEngine）
	_watcher.rescan(true)
	_status = ClaudeStatus.new(dir)
	_usage = SessionUsage.new()
	_usage.root = dir
	_usage.updated.connect(_on_five)
	_usage.weekly_updated.connect(_on_weekly)
	_usage.hint.connect(_on_hint)
	add_child(_usage)
	_usage.start(poll_sec)
	_started = true
	_poll_status.call_deferred()


func _process(delta: float) -> void:
	if not _started:
		return
	_acc += delta
	_full += delta
	if _acc < POLL_SEC:
		return
	_acc = 0.0
	_poll_status()
	_check_resets()
	var recs: Array = []
	var did_full := false
	if _full >= FULL_SEC:
		_full = 0.0
		did_full = true
		recs = _watcher.poll(RESCAN_SEC)
	elif state != "idle":
		var paths := PackedStringArray()
		for sid in _status.active_sids():
			paths.append_array(_watcher.track(sid))
		for hp in _watcher.hot_paths():
			if not paths.has(hp):
				paths.append(hp)
		if not paths.is_empty():
			recs = _watcher.poll_paths(paths)
	take(recs)
	_poll_status()
	if did_full:
		_poll_subagents()


## 新紀錄 → 每則一下 reply（燈泡、啄一下）再給 token（同 CodexUsage 的順序）。
func take(recs: Array) -> void:
	for r in recs:
		var n := raw_tokens(r.usage)
		if n > 0:
			reply.emit()
			tokens.emit(n)


## 一則 usage 的原始 token（同 TokenEngine._usage_totals 的 raw：四種加總，壞掉的欄位當 0）。
static func raw_tokens(usage: Dictionary) -> int:
	var n := 0
	for k in TOKEN_KEYS:
		var v = usage.get(k, 0)
		if v is float or v is int:
			n += int(v)
		elif v is String and v.strip_edges().is_valid_int():
			n += int(v.strip_edges())
	return n


func _poll_status() -> void:
	if _status == null:
		return
	_status.poll(int(Time.get_unix_time_from_system() * 1000.0))
	var s := _status.state
	if s == "idle" and _watcher != null and _watcher.log_busy():
		s = "busy"   # claude -p 不寫 sessions/<pid>.json：看 .jsonl 正在寫也算忙
	if s != state:
		state = s
		state_changed.emit(state)
		if state == "idle" and _subagents != 0:
			_subagents = 0
			subagents.emit(0)
	var n := _status.parallel_sessions(_watcher)
	if n != _sessions_n:
		_sessions_n = n
		sessions_changed.emit(n)


## 現在同時開的 session 數（最後一次發的）。
func parallel_sessions() -> int:
	return _sessions_n


func _poll_subagents() -> void:
	if _status == null:
		return
	var n := _status.subagents_working(int(Time.get_unix_time_from_system() * 1000.0))
	if n == _subagents:
		return
	_subagents = n
	subagents.emit(n)


func _on_hint(kind: String) -> void:
	_hint = kind
	hint.emit(kind)


func _clear_hint() -> void:
	if _hint != "":
		_hint = ""
		hint.emit("")


func _on_five(pct: float, resets_at: float) -> void:
	_clear_hint()
	_short = {"pct": clampf(pct, 0.0, 100.0), "resets_at": resets_at, "minutes": SHORT_MIN}
	_emit_soon()


func _on_weekly(key: String, pct: float, resets_at: float) -> void:
	if key == SessionUsage.WEEKLY_ALL:
		_clear_hint()
		_long = {"pct": clampf(pct, 0.0, 100.0), "resets_at": resets_at, "minutes": LONG_MIN}
		_emit_soon()


## 重置時間過了還沒問到新的：當 0%、催一次（SessionUsage 自己有 10 秒節流）。
func _check_resets() -> void:
	var now := Time.get_unix_time_from_system()
	var changed := false
	for w in [_short, _long]:
		if not w.is_empty() and float(w.resets_at) > 0.0 and now >= float(w.resets_at) and float(w.pct) > 0.0:
			w.pct = 0.0
			w.resets_at = 0.0
			changed = true
	if changed:
		_emit()
		_usage.refresh_now()


func _emit_soon() -> void:
	if not _emit_queued:
		_emit_queued = true
		_emit.call_deferred()


func _emit() -> void:
	_emit_queued = false
	if _short.is_empty() and _long.is_empty():
		return
	var reached := (not _short.is_empty() and float(_short.pct) >= 99.95) or (not _long.is_empty() and float(_long.pct) >= 99.95)
	limits_changed.emit(_short.duplicate(), _long.duplicate(), reached)
