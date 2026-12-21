class_name GrokUsage
extends Node
## Grok（xAI 的 coding agent「Grok Build」，指令 grok）用量：一個 Grok 帳號一隻雞（2026-11-26 David：「The game will have Grok
## tracking as a feature… build it now」；羽毛炭黑 = Accounts.FEATHERS.grok）。訊號同 CodexUsage，CoopHen 不用管是哪家。
## 跟 CodexUsage 一樣只讀 Grok 自己寫在本機的檔：不打任何 xAI 端點、不碰 auth.json（登入檔；refresh token 只能用一次，碰了會把 Grok 登出）。
## <grok 目錄> = $GROK_HOME，沒有就 ~/.grok。格式照 xai-org/grok-build 開源碼（2026-09-29 那版）對過：
##   logs/unified.jsonl：Grok 各個程式共用的日誌，每行 {ts（RFC 3339 UTC 毫秒）, src, pid, ver, lvl, sid?, msg, ctx?}，一直都開著；
##     超過 5 MB 就原地砍掉前一半（同一個檔、變小）→ 從頭再讀，ts 不比上次新的跳過。用到兩種 msg：
##     "shell.turn.inference_done"：每呼叫一次模型一行，sid = session；ctx.prompt_tokens（含快取讀取）＋ ctx.completion_tokens
##       = 這次用掉的 token（同 Grok 自己的 totalTokens = input + output）→ 回覆落地（燈泡／噗）＋ 硬幣。
##     "billing: fetched credits config"：Grok 每次送 prompt 前問一次額度（≥ 99% 時還會一直問）。ctx.config.creditUsagePercent（0–100）、
##       ctx.config.currentPeriod {type: USAGE_PERIOD_TYPE_WEEKLY／_MONTHLY, start, end（= 重置時間）}。SuperGrok 這類方案只有這一種額度
##       （每週或每月，沒有 5 小時的）→ 當成 long，雞跟著它胖（同只有每週額度的 Codex 帳號）。用 API key、免費方案的沒有這行 → 沒血條。
##       100% 但開了 on-demand（ctx.onDemandEnabled）或還有預付餘額（config.prepaidBalance.val > 0）：Grok 照樣能用 → 不算用完（不睡）。
##   sessions/<cwd 編碼>/<session id>/events.jsonl（每行 {ts, type, …}）：turn_started → 在忙；permission_requested → 等你核准（「?」）；
##     permission_resolved → 在忙；turn_ended → 閒著。其他種類（tool_started 之類）也算在忙。
##   sessions/<cwd 編碼>/<session id>/usage.json：{session: {totalTokens}} 這個 session 的累計，每一輪結束重寫。備援：日誌沒寫到的
##     （格式改了之類）一輪結束時補成硬幣。只算 summary.json 沒有 parent_session_id 的（子代理的用量 Grok 已經算進母 session）。
##   active_sessions.json：開著的 TUI [{session_id, pid}]（正常關掉就拿掉）：看過它在裡面、後來不在了 = 那個 grok 關了 → 閒著。
##     不看 pid：Godot 的 OS.is_process_running 在 Windows 只認得自己開的程式（別人的 pid 一律 false，2026-11-26 實測）。
## 開場時已經有的東西一律從現在開始算（之前用掉的不變硬幣）：日誌從檔尾開始、額度先用日誌裡最後一次的、每個 session 先看最後一段定狀態。

signal tokens(n: int)                 # 新用掉的 token
signal reply                          # 一則回覆落地（在 tokens 前面發）：雞的燈泡／噗
signal state_changed(s: String)       # busy / waiting / idle（ClaudeStatus 同名狀態）
signal sessions_changed(n: int)       # 同時在忙／在等你的最上層 session 有幾個（變了才發，2026-12-17 大餐牌子；子代理不算）
signal limits_changed(short: Dictionary, long: Dictionary, reached: bool)   # {pct, resets_at（unix 秒，0 = 不知道）, minutes}；沒有 = {}

const POLL_SEC := 0.5
const SCAN_SEC := 2.0            # 列 sessions 資料夾（新開的 session）、看每個 events.jsonl 的修改時間
const HOT_SEC := 600.0           # 這麼久內寫過的 session 每輪都開來讀（修改時間只到秒）
const BUSY_STALE_SEC := 900.0    # 在忙、可是這麼久沒寫任何東西：當作 Grok 被關掉了（沒寫 turn_ended）
const WAIT_STALE_SEC := 7200.0   # 等你核准、不在 active_sessions 裡（headless 之類）：這麼久沒動靜就算了
const WEEK_MIN := 10080
const MONTH_MIN := 43200
const MAX_READ := 32 << 20       # 一次最多讀這麼多（一行超大就分幾次）
const STATE_TAIL := 65536        # 開場：每個 session 看最後這麼多定狀態
const MSG_INFER := "shell.turn.inference_done"
const MSG_BILLING := "billing: fetched credits config"
static var _TS_RE := RegEx.create_from_string("^\\{\\s*\"ts\"\\s*:\\s*\"([^\"]+)\"")
static var _TYPE_RE := RegEx.create_from_string("\"type\"\\s*:\\s*\"([a-z_]+)\"")

var home := ""
var available := false           # sessions 資料夾或日誌在不在
var state := "idle"
var _log_path := ""
var _sess_root := ""
var _log_off := 0
var _log_ts := ""                # 讀過的最新 ts
var _log_ts_seen := {}           # ts == _log_ts 的那幾行（hash）：砍檔後重讀時同一毫秒的不重算
var _skip_until := ""            # 砍過檔、重讀中：ts 比這個舊（或一樣且讀過）的跳過；"" = 沒在重讀
var _sessions := {}              # sid -> {dir, off, state, mt, last, usage_mt, seen（usage 已算到的累計）, top（null = 還不知道）}
var _open := {}                  # active_sessions.json 裡現在有的 sid
var _counted := 0                # 從日誌算到的 token（開場後）
var _expected := 0               # usage.json 加起來（開場後的增量）
var _limit := {}                 # 最後一次的額度：{pct, resets_at, minutes, open（100% 了還能用）}
var _shown := {}
var _poll := 0.0
var _scan := 0.0
var _started := false
var _sessions_n := 0             # 上次發的同時開的 session 數


## <grok 目錄>：GROK_HOME，沒有就家目錄底下的 .grok（同 Grok 的 xai-dirs）。
static func default_home() -> String:
	var h := OS.get_environment("GROK_HOME")
	if h != "":
		return h
	var user := OS.get_environment("USERPROFILE") if OS.get_name() == "Windows" else OS.get_environment("HOME")
	return user.path_join(".grok") if user != "" else ""


## 這台電腦有沒有 Grok（有 sessions/ 或日誌）：設定頁那排、Grok 雞要不要開。
static func detected(h := "") -> bool:
	if h == "":
		h = default_home()
	return h != "" and (DirAccess.dir_exists_absolute(h.path_join("sessions")) or FileAccess.file_exists(h.path_join("logs/unified.jsonl")))


func start(grok_home: String) -> void:
	home = grok_home
	_log_path = home.path_join("logs/unified.jsonl")
	_sess_root = home.path_join("sessions")
	available = detected(home)
	_started = true
	for s in _walk():
		_add_session(String(s.sid), String(s.dir), false)
	_read_log_history()
	_read_alive()
	_sync()
	print("[grok] 看 %s：%d 個 session、額度 %s" % [home, _sessions.size(), "有" if not _limit.is_empty() else "還沒有"])
	_emit_limits.call_deferred(true)


func _process(delta: float) -> void:
	if not _started:
		return
	_poll += delta
	_scan += delta
	if _poll < POLL_SEC:
		return
	_poll = 0.0
	if not available:
		available = detected(home)
		if not available:
			return
	if _scan >= SCAN_SEC:
		_scan = 0.0
		scan_now()
	poll_now()


## 讀日誌、在忙的 session 的新行（測試直接叫）。
func poll_now() -> void:
	_read_log()
	var now := Time.get_unix_time_from_system()
	for sid in _sessions:
		var s: Dictionary = _sessions[sid]
		if now - float(s.mt) <= HOT_SEC or now - float(s.last) <= HOT_SEC:
			_read_events(sid)
	_sync()
	_emit_limits(false)


## 新開的 session、每個 events.jsonl 的修改時間、一輪結束的 usage.json、開著的 TUI（測試直接叫）。
func scan_now() -> void:
	for s in _walk():
		if not _sessions.has(s.sid):
			_add_session(String(s.sid), String(s.dir), true)
	for sid in _sessions:
		var s: Dictionary = _sessions[sid]
		var mt := FileAccess.get_modified_time(String(s.dir).path_join("events.jsonl"))
		if mt != int(s.mt):
			s.mt = mt
			_read_events(sid)
		var umt := FileAccess.get_modified_time(String(s.dir).path_join("usage.json"))
		if umt != int(s.usage_mt):
			s.usage_mt = umt
			_settle(sid)
	_read_alive()


## 現在的額度（重置時間過了當 0%）：{short, long, reached}。Grok 只有一種 → 永遠是 long。
func limits() -> Dictionary:
	if _limit.is_empty():
		return {"short": {}, "long": {}, "reached": false}
	var pct := float(_limit.pct)
	var resets := float(_limit.resets_at)
	if resets > 0.0 and Time.get_unix_time_from_system() >= resets:
		pct = 0.0   # 重置過了：Grok 還沒再問（沒在用）也知道是 0
		resets = 0.0
	var long := {"pct": pct, "resets_at": resets, "minutes": int(_limit.minutes)}
	return {"short": {}, "long": long, "reached": pct >= 99.95 and not bool(_limit.open)}


func _emit_limits(force: bool) -> void:
	if _limit.is_empty():
		return
	var l := limits()
	var w: Dictionary = l.long
	var key := [snappedf(float(w.pct), 0.1), int(w.resets_at), int(w.minutes), l.reached]
	if not force and key == _shown.get("k"):
		return
	_shown = {"k": key}
	limits_changed.emit(l.short, l.long, l.reached)


func _set_state(s: String) -> void:
	if s == state:
		return
	state = s
	state_changed.emit(s)


## 整體狀態＋同時開的 session 數（讀完一輪叫）。
func _sync() -> void:
	_set_state(_aggregate())
	var n := session_count()
	if n != _sessions_n:
		_sessions_n = n
		sessions_changed.emit(n)


## 所有 session 合起來：有一個在等你就是 waiting，有一個在忙就是 busy。太久沒動靜的、程式已經關掉的不算。
func _aggregate() -> String:
	var now := Time.get_unix_time_from_system()
	var out := "idle"
	for sid in _sessions:
		match _session_state(sid, now):
			"waiting":
				return "waiting"
			"busy":
				out = "busy"
	return out


## 一個 session 現在算什麼：太久沒動靜的、程式已經關掉的 = idle。
func _session_state(sid: String, now: float) -> String:
	var s: Dictionary = _sessions[sid]
	var st := String(s.state)
	if st == "idle":
		return "idle"
	if bool(s.get("listed", false)) and not _open.has(sid):
		return "idle"   # 在 active_sessions 裡看過、現在不在了：那個 grok 關了（沒寫 turn_ended）
	var age := now - maxf(float(s.mt), float(s.last))
	if st == "waiting":
		return "waiting" if age <= WAIT_STALE_SEC else "idle"
	return "busy" if age <= BUSY_STALE_SEC else "idle"


## 同時在忙／在等你的最上層 session 有幾個（大餐牌子）。子代理（summary.json 有 parent_session_id）不算——它們的用量、動靜都算母 session 的；
## 還沒有 summary.json（不知道是不是子代理）先當最上層。now = 測試給的時間。
func session_count(now := -1.0) -> int:
	if now < 0.0:
		now = Time.get_unix_time_from_system()
	var n := 0
	for sid in _sessions:
		if _session_state(sid, now) == "idle":
			continue
		_resolve_top(_sessions[sid])
		if _sessions[sid].top != false:
			n += 1
	return n


## 現在同時開的 session 數（最後一次發的）。
func parallel_sessions() -> int:
	return _sessions_n


## 是不是最上層的 session（summary.json 沒有 parent_session_id）：讀到一次就記住；還沒有 summary.json 留 null。
static func _resolve_top(s: Dictionary) -> void:
	if s.top != null:
		return
	var path := String(s.dir).path_join("summary.json")
	if not FileAccess.file_exists(path):
		return
	var sm = JSON.parse_string(FileAccess.get_file_as_string(path))
	if sm is Dictionary:
		s.top = sm.get("parent_session_id") == null


# ---------------------------------------------------------------- 日誌：硬幣、額度

## 開場：整個日誌（最多 5 MB 多）找最後一次的額度，之後從檔尾開始。
func _read_log_history() -> void:
	var fa := FileAccess.open(_log_path, FileAccess.READ)
	if fa == null:
		return
	var buf := fa.get_buffer(fa.get_length())
	fa.close()
	var end := buf.rfind(10)
	if end < 0:
		return
	_log_off = end + 1
	var lines := buf.slice(0, end).get_string_from_utf8().split("\n", false)
	if lines.is_empty():
		return
	_note_ts(lines[lines.size() - 1])
	for i in range(lines.size() - 1, -1, -1):
		if lines[i].contains(MSG_BILLING):
			var d = JSON.parse_string(lines[i])
			if d is Dictionary:
				_billing(d)
				break


func _read_log() -> void:
	var fa := FileAccess.open(_log_path, FileAccess.READ)
	if fa == null:
		return
	var n := fa.get_length()
	if n < _log_off:   # Grok 把檔砍掉前一半了：從頭再讀，舊的跳過
		_log_off = 0
		_skip_until = _log_ts
	if n == _log_off:
		fa.close()
		return
	fa.seek(_log_off)
	var buf := fa.get_buffer(mini(n - _log_off, MAX_READ))
	fa.close()
	var last := buf.rfind(10)
	if last < 0:
		return   # 半行：下次再讀
	_log_off += last + 1
	for line in buf.slice(0, last + 1).get_string_from_utf8().split("\n", false):
		_log_line(line)


func _log_line(line: String) -> void:
	var ts := _ts_of(line)
	if _skip_until != "":
		if ts < _skip_until or (ts == _skip_until and _log_ts_seen.has(line.hash())):
			return
		if ts > _skip_until:
			_skip_until = ""
	_note_ts(line, ts)
	var infer := line.contains(MSG_INFER)
	if not infer and not line.contains(MSG_BILLING):
		return
	var d = JSON.parse_string(line)
	if not (d is Dictionary) or not (d.get("ctx") is Dictionary):
		return
	if infer and String(d.get("msg", "")) == MSG_INFER:
		var c: Dictionary = d.ctx
		var got := _int(c.get("prompt_tokens")) + _int(c.get("completion_tokens"))
		if got > 0:
			_counted += got
			reply.emit()
			tokens.emit(got)
	elif String(d.get("msg", "")) == MSG_BILLING:
		_billing(d)


## 額度那行：ctx {config: {creditUsagePercent, currentPeriod {type, start, end}, prepaidBalance {val}}, onDemandEnabled}。
func _billing(d: Dictionary) -> void:
	var ctx = d.get("ctx")
	if not (ctx is Dictionary) or not (ctx.get("config") is Dictionary):
		return
	var cfg: Dictionary = ctx.config
	var period = cfg.get("currentPeriod")
	if cfg.get("creditUsagePercent") == null and not (period is Dictionary):
		return   # 沒有包含額度的方案（只有預付）：不畫血條
	var pct := clampf(float(cfg.get("creditUsagePercent", 0.0)), 0.0, 100.0)
	var resets := 0.0
	var minutes := WEEK_MIN
	if period is Dictionary:
		resets = iso_to_unix(String(period.get("end", "")))
		var kind := String(period.get("type", ""))
		if kind.ends_with("MONTHLY"):
			minutes = MONTH_MIN
		elif not kind.ends_with("WEEKLY"):
			var start := iso_to_unix(String(period.get("start", "")))
			if start > 0.0 and resets > start:
				minutes = int(round((resets - start) / 60.0))
	var prepaid := 0.0
	var pb = cfg.get("prepaidBalance")
	if pb is Dictionary and pb.get("val") != null:
		prepaid = float(str(pb.val))
	var open := bool(ctx.get("onDemandEnabled", false)) or prepaid > 0.0
	_limit = {"pct": pct, "resets_at": resets, "minutes": minutes, "open": open}


func _note_ts(line: String, ts := "") -> void:
	if ts == "":
		ts = _ts_of(line)
	if ts > _log_ts:
		_log_ts = ts
		_log_ts_seen = {}
	if ts == _log_ts:
		_log_ts_seen[line.hash()] = true


## 每行第一個欄位就是 "ts"（serde 照欄位順序寫、沒空白；冒號前後有空白也認得）；找不到回 ""。
static func _ts_of(line: String) -> String:
	var m := _TS_RE.search(line.substr(0, 64))
	return m.get_string(1) if m != null else ""


## RFC 3339（"2026-12-01T00:00:00Z"、"…:00.123+08:00"）→ unix 秒；看不懂回 0。
static func iso_to_unix(s: String) -> float:
	var m := RegEx.create_from_string("^(\\d{4}-\\d\\d-\\d\\dT\\d\\d:\\d\\d:\\d\\d)(\\.\\d+)?(Z|z|[+-]\\d\\d:?\\d\\d)?$").search(s.strip_edges())
	if m == null:
		return 0.0
	var t := float(Time.get_unix_time_from_datetime_string(m.get_string(1)))   # 當 UTC 算
	if m.get_string(2) != "":
		t += float("0" + m.get_string(2))
	var z := m.get_string(3)
	if z.length() > 1:
		var hm := z.substr(1).replace(":", "")
		var off := int(hm.substr(0, 2)) * 3600 + int(hm.substr(2, 2)) * 60
		t += -off if z.begins_with("+") else off   # +08:00 的 08:00 = UTC 00:00
	return t


static func _int(v) -> int:
	return int(v) if (v is int or v is float) else 0


# ---------------------------------------------------------------- session：狀態、usage.json 備援

## sessions/<cwd 編碼>/<session id>/ 兩層資料夾。
func _walk() -> Array:
	var out := []
	if not DirAccess.dir_exists_absolute(_sess_root):
		return out
	for cwd in DirAccess.get_directories_at(_sess_root):
		var cdir := _sess_root.path_join(cwd)
		for sid in DirAccess.get_directories_at(cdir):
			out.append({"sid": sid, "dir": cdir.path_join(sid)})
	return out


## is_new = 開場後才出現的 session：從頭讀、累計從 0 算；開場時就有的從檔尾、累計從現在的算，狀態看最後一段。
func _add_session(sid: String, dir: String, is_new: bool) -> void:
	var ev := dir.path_join("events.jsonl")
	var s := {"dir": dir, "off": 0, "state": "idle", "mt": FileAccess.get_modified_time(ev), "last": 0.0,
		"usage_mt": FileAccess.get_modified_time(dir.path_join("usage.json")), "seen": 0, "top": null}
	if not is_new:
		s.seen = maxi(_usage_total(dir), 0)
		var fa := FileAccess.open(ev, FileAccess.READ)
		if fa != null:
			var n := fa.get_length()
			fa.seek(maxi(n - STATE_TAIL, 0))
			for line in fa.get_buffer(mini(n, STATE_TAIL)).get_string_from_utf8().split("\n", false):
				s.state = _next_state(String(s.state), line)
			s.off = n
			fa.close()
	_sessions[sid] = s
	if is_new:
		_read_events(sid)
		_settle(sid)


func _read_events(sid: String) -> void:
	var s: Dictionary = _sessions[sid]
	var fa := FileAccess.open(String(s.dir).path_join("events.jsonl"), FileAccess.READ)
	if fa == null:
		return
	var n := fa.get_length()
	if n < int(s.off):
		s.off = 0
	if n == int(s.off):
		fa.close()
		return
	fa.seek(int(s.off))
	var buf := fa.get_buffer(mini(n - int(s.off), MAX_READ))
	fa.close()
	var last := buf.rfind(10)
	if last < 0:
		return
	s.off = int(s.off) + last + 1
	s.last = Time.get_unix_time_from_system()
	var ended := false
	for line in buf.slice(0, last + 1).get_string_from_utf8().split("\n", false):
		s.state = _next_state(String(s.state), line)
		ended = ended or s.state == "idle"
	if ended:
		_settle(sid)


static func _next_state(cur: String, line: String) -> String:
	var m := _TYPE_RE.search(line)
	if m == null:
		return cur
	match m.get_string(1):
		"turn_ended":
			return "idle"
		"permission_requested":
			return "waiting"
		"turn_started", "permission_resolved", "tool_started", "tool_completed", "first_token", "loop_started", "phase_changed":
			return "busy"
	return cur


## 一輪結束：usage.json 的累計比日誌算到的多（日誌沒寫到）就補成硬幣。只算最上層的 session（子代理的 Grok 已經算進母 session）。
func _settle(sid: String) -> void:
	var s: Dictionary = _sessions[sid]
	_resolve_top(s)
	if s.top == null:
		return   # 還沒有 summary.json：不知道是不是子代理，先不算
	if not bool(s.top):
		return
	var t := _usage_total(String(s.dir))
	if t <= int(s.seen):
		return
	_expected += t - int(s.seen)
	s.seen = t
	if _expected > _counted:
		var extra := _expected - _counted
		_counted = _expected
		reply.emit()
		tokens.emit(extra)


## usage.json 的 session.totalTokens；沒有／讀不懂回 -1。
static func _usage_total(dir: String) -> int:
	var path := dir.path_join("usage.json")
	if not FileAccess.file_exists(path):
		return -1
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (d is Dictionary) or not (d.get("session") is Dictionary):
		return -1
	return _int(d.session.get("totalTokens"))


## active_sessions.json [{session_id, pid, …}]：現在開著哪些；在裡面的 session 記下「看過」（之後不在 = 關了）。
## 檔案讀不到（Grok 正在改寫）就不動，免得把開著的當成關了。
func _read_alive() -> void:
	var path := home.path_join("active_sessions.json")
	if not FileAccess.file_exists(path):
		_open = {}
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (d is Array):
		return
	_open = {}
	for e in d:
		if e is Dictionary and e.get("session_id") != null:
			var sid := String(e.session_id)
			_open[sid] = true
			if _sessions.has(sid):
				_sessions[sid].listed = true
