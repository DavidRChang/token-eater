class_name ClaudeStatus
extends RefCounted
## Claude 現在在不在忙（2026-10-18 David：Claude 在想的時候雞也要「想事情」，Claude 閒著她才發呆）。
## Claude Code 每個執行中的 session 都有一個狀態檔 <claude 目錄>/sessions/<pid>.json，status 欄：
##   busy（在想、在跑工具；背景 agent 還在跑也算）/ waiting（等使用者：權限對話框、問你問題）/ idle。
## 按下 Enter 幾毫秒內變 busy，回覆結束約 2 秒後變 idle；只在狀態轉換時寫。玩家不用設定任何東西（不裝 hook、不改 settings）。
## 只開名字是「數字.json」的檔：同一個資料夾裡的 <pid>.<hash>.key 是密鑰，一律不碰。只用 status / statusUpdatedAt / sessionId，
## 再加 AutoContinue（2026-11-16）要的 cwd / entrypoint / kind / pid：額度用完那時誰在忙、重置後誰的視窗關掉了、要在哪個資料夾重開。
## 好幾個 session 一起開：任一個 waiting → waiting，否則任一個 busy → busy，否則 idle。
## 當掉留下來的檔（行程被硬砍、檔沒清掉）：狀態 30 分鐘沒變、而且那個 session 的紀錄檔（含子 agent）30 分鐘沒寫 → 不算。
## 紀錄檔只看修改時間，不讀內容。舊版 Claude Code 沒有這個資料夾 → 一律 idle（印一次）。
## TokenEngine 每 POLL_SEC 秒 poll 一次；回放（--replay）不建這個，回放輸出不會多出 claude 事件。

const POLL_SEC := 0.5
const STALE_MS := 30 * 60 * 1000       # 狀態這麼久沒變、紀錄也這麼久沒寫 → 當作當掉留下來的
const STALE_CHECK_MS := 60 * 1000      # 上面那個檢查最多一分鐘一次（要掃 projects 底下的資料夾）
const MAX_BYTES := 16384               # 狀態檔正常約 600 bytes：太大的不是它，不讀
const MAX_FILES := 64
const STATES := ["busy", "waiting", "idle"]
const SUB_STALE_MS := 10 * 60 * 1000   # 子 agent 沒寫 finished、紀錄 10 分鐘沒動 = 當掉留下來的，不算（小雞）
const SUB_QUIET_MS := 20 * 1000        # 沒有 meta.json 的（舊版 Claude Code）：紀錄 20 秒內有寫才算在跑

var dir: String           # <claude 目錄>/sessions
var projects: String      # <claude 目錄>/projects（只看檔案修改時間）
var available := false    # 狀態資料夾在不在
var quiet := false        # 不印「看得到／找不到」（WslClaude 每輪都開新的來看，2026-11-27）
var state := "idle"       # 總狀態
var _files := {}          # 檔名 → {status, at（statusUpdatedAt，epoch ms）, sid, cwd, entry（entrypoint）, kind, pid}
var _stale := {}          # 檔名 → {at, stale}：同一個 statusUpdatedAt 判過的結果（狀態一變就重判）
var _next_stale_ms := 0
var _said_missing := false
var _name_re := RegEx.create_from_string("^[0-9]+\\.json$")
var _sid_re := RegEx.create_from_string("^[0-9A-Fa-f-]{36}$")   # sessionId 先驗過才拿去組路徑（擋 "../"）
var _sid_dir := {}        # sessionId → 它的專案資料夾（projects/<p>；子 agent 計數用，找到一次就記住）
var _sub_done := {}       # 已經 finished 的子 agent meta.json 路徑 → true（不再讀）
var _seen_sids := {}      # 狀態檔寫過的 sessionId → true（檔沒了也記著：那個 session 是互動式的，紀錄檔那邊不當成 claude -p 再算一次）


func _init(claude_root: String) -> void:
	dir = claude_root.path_join("sessions")
	projects = claude_root.path_join("projects")


## 是不是狀態檔的名字（只認「數字.json」）。
func is_status_name(n: String) -> bool:
	return _name_re.search(n) != null


## 讀一輪；now_ms = 現在的 epoch 毫秒（測試可以塞假的）。回傳總狀態有沒有變。
func poll(now_ms: int) -> bool:
	var before := state
	if not DirAccess.dir_exists_absolute(dir):
		if not _said_missing and not quiet:
			_said_missing = true
			print("[claude] 找不到 %s（舊版 Claude Code？）：雞不會跟著 Claude 想事情" % dir)
		available = false
		_files.clear()
		_stale.clear()
		state = "idle"
		return state != before
	if not available:
		available = true
		_said_missing = false
		if not quiet:
			print("[claude] 看得到 Claude 的狀態：%s" % dir)
	var seen := {}
	for n in DirAccess.get_files_at(dir):
		if not is_status_name(n):
			continue   # <pid>.<hash>.key 是密鑰：不開
		if seen.size() >= MAX_FILES:
			break
		seen[n] = true
		var st := _read(dir.path_join(n))
		if not st.is_empty():
			_files[n] = st   # 讀不到（寫到一半、壞檔）就沿用上一輪
			if String(st.sid) != "":
				if _seen_sids.size() > 4096:
					_seen_sids.clear()
				_seen_sids[String(st.sid)] = true
	for n in _files.keys():
		if not seen.has(n):   # 行程結束、檔被清掉
			_files.erase(n)
			_stale.erase(n)
	if now_ms >= _next_stale_ms:
		_check_stale(now_ms)
	var busy := false
	var waiting := false
	for n in _files:
		var f: Dictionary = _files[n]
		if f.status == "idle" or _is_stale(n):
			continue
		if f.status == "waiting":
			waiting = true
		else:
			busy = true
	state = "waiting" if waiting else ("busy" if busy else "idle")
	return state != before


## 讀一個狀態檔：開、讀、馬上關（Godot 開檔不帶 FILE_SHARE_DELETE，開著會擋到 Claude 改名／刪檔）。
## 回傳 {status, at, sid, cwd, entry, kind, pid}；空的、太大、寫到一半、欄位不對 → {}。
static func _read(path: String) -> Dictionary:
	var fh := FileAccess.open(path, FileAccess.READ)
	if fh == null:
		return {}
	var n := fh.get_length()
	var bytes := fh.get_buffer(mini(n, MAX_BYTES + 1)) if n > 0 else PackedByteArray()
	fh.close()
	if bytes.is_empty() or bytes.size() > MAX_BYTES:
		return {}
	var text := bytes.get_string_from_utf8()
	if text.begins_with("﻿"):
		text = text.substr(1)
	var json := JSON.new()
	if json.parse(text) != OK:   # 寫到一半：JSON.parse_string 會印錯誤，這裡安靜跳過
		return {}
	var d: Variant = json.data
	if not (d is Dictionary):
		return {}
	var st: Variant = d.get("status")
	if not (st is String) or not STATES.has(st):
		return {}
	var at: Variant = d.get("statusUpdatedAt", d.get("updatedAt", 0))
	var sid: Variant = d.get("sessionId", "")
	var pid: Variant = d.get("pid", 0)
	return {"status": st, "at": int(at) if (at is int or at is float) else 0, "sid": sid if sid is String else "",
		"cwd": _str(d.get("cwd")), "entry": _str(d.get("entrypoint")), "kind": _str(d.get("kind")),
		"pid": int(pid) if (pid is int or pid is float) else 0}


static func _str(v: Variant) -> String:
	return v if v is String else ""


## 現在活著的 session（不含當掉留下來的），AutoContinue 用：[{file, status, at, sid, cwd, entry, kind, pid}]（複本，改了不影響這裡）。
func sessions() -> Array:
	var out: Array = []
	for n in _files:
		if _is_stale(n):
			continue
		var f: Dictionary = _files[n].duplicate()
		f["file"] = n
		out.append(f)
	return out


## 這個 session 的紀錄檔（含子 agent）最後一次寫入，unix 秒（找不到 = -1）。AutoContinue：重置之後有沒有人接著做過。
func last_write_sec(sid: String) -> float:
	var dirs := DirAccess.get_directories_at(projects) if DirAccess.dir_exists_absolute(projects) else PackedStringArray()
	var ms := _last_write_ms(sid, dirs)
	return -1.0 if ms < 0 else ms / 1000.0


## 現在在跑的子 agent 有幾個（2026-11-27 小雞：Clawd on Desk 的螃蟹 1 個戴耳機、2 個以上耍雜技；我們一個子 agent 一隻小雞）。
## 只看在忙／在等你的 session：projects/<p>/<sid>/subagents/agent-*.jsonl，每個旁邊有 agent-*.meta.json，跑完 Claude Code 寫 "finished": true
## （2026-11-27 實測）。沒 finished、紀錄 SUB_STALE_MS 內有動 = 在跑；沒有 meta.json（舊版）就看紀錄 SUB_QUIET_MS 內有沒有寫。只讀 meta.json（幾百 bytes），
## finished 的記住不再讀；紀錄檔只看修改時間。
func subagents_working(now_ms: int) -> int:
	if state == "idle":
		return 0
	var n := 0
	for name in _files:
		var f: Dictionary = _files[name]
		if f.status == "idle" or _is_stale(name):
			continue
		var sid := String(f.sid)
		var d := _session_dir(sid)
		if d == "":
			continue
		var sub := d.path_join(sid).path_join("subagents")
		if not DirAccess.dir_exists_absolute(sub):
			continue
		for fn in DirAccess.get_files_at(sub):
			if not fn.ends_with(".jsonl"):
				continue
			var meta := sub.path_join(fn.trim_suffix(".jsonl") + ".meta.json")
			if _sub_done.has(meta):
				continue
			var age := now_ms - int(FileAccess.get_modified_time(sub.path_join(fn))) * 1000
			if FileAccess.file_exists(meta):
				if _meta_finished(meta):
					_sub_done[meta] = true
				elif age < SUB_STALE_MS:
					n += 1
			elif age < SUB_QUIET_MS:
				n += 1
	return n


## 子 agent 的 meta.json 寫了 "finished": true 沒（讀不到、壞檔 = 還沒）。
static func _meta_finished(path: String) -> bool:
	var fh := FileAccess.open(path, FileAccess.READ)
	if fh == null:
		return false
	var text := fh.get_buffer(mini(fh.get_length(), MAX_BYTES)).get_string_from_utf8()
	fh.close()
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return false
	return bool((json.data as Dictionary).get("finished", false))


## 這個 session 的專案資料夾（projects/<p>，裡面有 <sid>.jsonl 的那個）；找不到 = ""。找到一次就記住。
func _session_dir(sid: String) -> String:
	if _sid_re.search(sid) == null:
		return ""
	var d: String = _sid_dir.get(sid, "")
	if d != "" and FileAccess.file_exists(d.path_join(sid + ".jsonl")):
		return d
	if not DirAccess.dir_exists_absolute(projects):
		return ""
	for pd in DirAccess.get_directories_at(projects):
		var cand := projects.path_join(pd)
		if FileAccess.file_exists(cand.path_join(sid + ".jsonl")):
			_sid_dir[sid] = cand
			return cand
	return ""


## 現在在忙或在等你的 session（不含當掉留下來的）：TokenEngine 每 0.5 秒看它們的紀錄檔（回覆一落地就 tick）。sessionId 驗過像 UUID 才回傳。
func active_sids() -> PackedStringArray:
	var out := PackedStringArray()
	for n in _files:
		var f: Dictionary = _files[n]
		if f.status == "idle" or _is_stale(n):
			continue
		var sid := String(f.sid)
		if _sid_re.search(sid) != null and not out.has(sid):
			out.append(sid)
	return out


## 同時在忙／在等你的最上層 session 有幾個（2026-12-17 大餐牌子「N× 大餐！」：一個 agent 同時開好幾個 session）。
## 一個 <pid>.json 一個；當掉留下來的不算；兩個狀態檔寫同一個 sessionId 只算一個。子 agent 沒有自己的狀態檔，本來就不在裡面（那是小雞）。
func session_count() -> int:
	var n := 0
	var sids := {}
	for name in _files:
		var f: Dictionary = _files[name]
		if f.status == "idle" or _is_stale(name):
			continue
		var sid := String(f.sid)
		if sid != "":
			if sids.has(sid):
				continue
			sids[sid] = true
		n += 1
	return n


## 有沒有狀態檔寫過這個 sessionId（不管它現在忙不忙、檔還在不在）：有的話那個 session 歸狀態檔管，紀錄檔那邊不再算一次
## （做到一半把視窗關掉：狀態檔沒了、紀錄檔最後一行還像在忙，不能當成多一個 claude -p）。
func has_sid(sid: String) -> bool:
	return sid != "" and _seen_sids.has(sid)


## session_count() 再加上沒有狀態檔的（claude -p 不寫 sessions/<pid>.json）：watcher 看到正在忙的紀錄檔 projects/<p>/<sid>.jsonl，
## 一個檔一個 session。子 agent 的紀錄（…/<sid>/subagents/agent-*.jsonl）不算；sid 已經有狀態檔的不算（不重複算）。
func parallel_sessions(watcher: UsageWatcher = null, now := -1.0) -> int:
	var n := session_count()
	if watcher == null:
		return n
	var extra := {}
	for hp in watcher.hot_paths(now):
		var p := String(hp).replace("\\", "/")
		if p.contains("/subagents/"):
			continue
		var sid := p.get_file().get_basename()
		if has_sid(sid):
			continue
		extra[sid] = true
	return n + extra.size()


func _is_stale(n: String) -> bool:
	var c: Dictionary = _stale.get(n, {})
	return not c.is_empty() and bool(c.stale) and int(c.at) == int(_files[n].at)


## 狀態 STALE_MS 沒變的 busy／waiting：看那個 session 的紀錄檔最近有沒有寫（只看修改時間）。結果改變時才印。
func _check_stale(now_ms: int) -> void:
	_next_stale_ms = now_ms + STALE_CHECK_MS
	var dirs := PackedStringArray()
	var listed := false
	for n in _files:
		var f: Dictionary = _files[n]
		if f.status == "idle" or now_ms - int(f.at) < STALE_MS:
			_stale.erase(n)
			continue
		if not listed:
			listed = true
			if DirAccess.dir_exists_absolute(projects):
				dirs = DirAccess.get_directories_at(projects)
		var last := _last_write_ms(String(f.sid), dirs)
		var stale := last < 0 or now_ms - last >= STALE_MS
		var c: Dictionary = _stale.get(n, {})
		if c.is_empty() or bool(c.stale) != stale:
			if stale:
				print("[claude] %s：%s %d 分鐘沒變、紀錄也沒在寫，當作已經結束（當掉留下來的？）" % [n, f.status, (now_ms - int(f.at)) / 60000])
			elif not c.is_empty():
				print("[claude] %s：紀錄又在寫了，照算" % n)
		_stale[n] = {"at": f.at, "stale": stale}


## 這個 session 的紀錄檔（projects/*/<sid>.jsonl 跟 projects/*/<sid>/subagents/*.jsonl）最後一次寫入（epoch ms；找不到 = -1）。
func _last_write_ms(sid: String, dirs: PackedStringArray) -> int:
	if _sid_re.search(sid) == null:
		return -1
	var last := -1
	for d in dirs:
		var base := projects.path_join(d)
		var main := base.path_join(sid + ".jsonl")
		if FileAccess.file_exists(main):
			last = maxi(last, int(FileAccess.get_modified_time(main)) * 1000)
		var sub := base.path_join(sid).path_join("subagents")
		if DirAccess.dir_exists_absolute(sub):
			for f in DirAccess.get_files_at(sub):
				if f.ends_with(".jsonl"):
					last = maxi(last, int(FileAccess.get_modified_time(sub.path_join(f))) * 1000)
	return last
