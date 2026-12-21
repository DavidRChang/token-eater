class_name UsageWatcher
extends RefCounted
## monitor.py Watcher 的移植：追蹤 ~/.claude/projects/**/*.jsonl 的增量，只回傳啟動後新增的
## assistant usage 記錄。目錄樹每 rescan_interval 秒重掃一次找新檔；每次 poll 只看已知檔案。
## 以 byte 位移讀取；回傳的記錄依紀錄內 timestamp 排序（同 ts 保持檔案登記順序，回放才可重現）。

const SEEN_IDS_MAX := 50000
const LOG_BUSY_STALE_SEC := 120.0   # 無 sessions/<pid>.json（claude -p 等非互動模式）：.jsonl 寫到一半停住超過這麼久就算閒著
## live_poll（2026-12-17 perf-lag-fix：David 的 359 個 .jsonl 每 2 秒全部 stat 一次 = 主執行緒卡 50–110 ms，點擊被吃掉）：
const HOT_SEC := 600.0          # 這麼久內長過（或剛登記）的檔每輪 poll 都看大小
const COLD_SWEEP_SEC := 30.0    # 其他（冷的）檔多久才全部看一次（先看修改時間，變了才看大小）
const FULL_WALK_SEC := 300.0    # rescan 平常只重列修改時間變了的資料夾；這麼久整棵重列一次（保險）

var root: String
var offsets := {}                # path -> byte offset；鍵的插入順序 = 登記順序（同 Python dict）
var session_last_seen := {}      # sessionId -> 最後出現的 ts
var _seen := {}                  # uid -> true
var _seen_ring: Array = []       # 固定大小環狀緩衝，FIFO 淘汰（O(1)）
var _seen_head := 0
var _last_rescan_msec := 0
var _file_state := {}            # path -> {"state": "busy"|"idle", "at": float}（只看啟動後新讀到的行，給 claude -p 補狀態）
## 即時監看（TokenEngine、ClaudeSource 開；預設 false = 每次 poll 全部看、rescan 整棵走：回放、測試逐位元不變）：
##   poll 每輪只看「熱」的檔（HOT_SEC 內長過、剛登記的），冷的檔 COLD_SWEEP_SEC 才一起看；
##   rescan 記住每個資料夾的修改時間跟裡面有什麼，沒變的資料夾不重列（新檔、新資料夾都會改到它所在資料夾的修改時間）。
var live_poll := false
var _hot_until := {}             # path -> 熱到什麼時候（unix 秒）
var _cold_mt := {}               # path -> 上次掃冷檔時看到的修改時間（沒變就不必再看大小）
var _last_sweep_msec := -1       # 上次全部看的時候（-1 = 還沒看過：第一輪全部看）
var _dirs := {}                  # 資料夾 -> {mt, files, dirs}（rescan 的快取）
var _last_full_walk_msec := -1


func _init(r: String) -> void:
	root = r
	_seen_ring.resize(SEEN_IDS_MAX)
	_seen_ring.fill("")


## 掃目錄樹登記未追蹤的檔案。baseline=true：記下目前大小，之前的內容一律不計（L0）；
## 否則為啟動後新建的 session 檔，offset 從 0 起算。
func rescan(baseline: bool = false) -> void:
	var found: Array = []
	if live_poll:
		var now_ms := Time.get_ticks_msec()
		var full := baseline or _last_full_walk_msec < 0 or now_ms - _last_full_walk_msec >= int(FULL_WALK_SEC * 1000.0)
		if full:
			_dirs.clear()   # 整棵重列：拿掉的資料夾不留在快取
			_last_full_walk_msec = now_ms
		_walk_cached(root, found, Time.get_unix_time_from_system(), not full)
	else:
		_walk(root, found)
	# 先濾掉已登記的再排序：新檔子集合的相對順序不變，平常子集合是空的就不用排
	var fresh := found.filter(func(f): return not offsets.has(f))
	fresh.sort_custom(_path_less)
	var now_s := Time.get_unix_time_from_system()
	for f in fresh:
		var size := file_size(f)
		if size < 0:
			continue
		offsets[f] = size if baseline else 0
		if live_poll:
			if not baseline:
				_hot_until[f] = now_s + HOT_SEC   # 開場後才出現的 session：馬上每輪看
			else:
				var mt := float(FileAccess.get_modified_time(f))
				if mt + HOT_SEC > now_s:
					_hot_until[f] = mt + HOT_SEC   # 開場前十分鐘內寫過（還在跑的 session、claude -p）：一樣每輪看
	_last_rescan_msec = Time.get_ticks_msec()


## live_poll 的 rescan：每個資料夾先看修改時間（一次 stat），跟快取一樣就沿用上次列的檔、子資料夾（不開資料夾），
## 不一樣才重列。use_cache = false：全部重列、重建快取。修改時間只到秒：這一秒內才改過的不記（同一秒再多一個檔會看不出來），下次照樣重列。
func _walk_cached(dir: String, out: Array, now: float, use_cache: bool) -> void:
	var mt := FileAccess.get_modified_time(dir)   # 不在了回 0（不印錯，2026-12-17 實測）
	var c: Dictionary = _dirs.get(dir, {})
	if use_cache and mt != 0 and not c.is_empty() and int(c.mt) == mt:
		out.append_array(c.files)
		for sub in c.dirs:
			_walk_cached(sub, out, now, true)
		return
	var da := DirAccess.open(dir)
	if da == null:
		_dirs.erase(dir)
		return
	da.include_hidden = true
	var files := PackedStringArray()
	var dirs := PackedStringArray()
	da.list_dir_begin()
	var name := da.get_next()
	while name != "":
		var p := dir.path_join(name)
		if da.current_is_dir():
			dirs.append(p)
		elif name.ends_with(".jsonl"):
			files.append(p)
		name = da.get_next()
	da.list_dir_end()
	_dirs[dir] = {"mt": mt if float(mt) < now - 1.0 else -1, "files": files, "dirs": dirs}
	out.append_array(files)
	for sub in dirs:
		_walk_cached(sub, out, now, use_cache)


func _walk(dir: String, out: Array) -> void:
	var da := DirAccess.open(dir)
	if da == null:
		return
	da.include_hidden = true
	da.list_dir_begin()
	var name := da.get_next()
	while name != "":
		var p := dir.path_join(name)
		if da.current_is_dir():
			_walk(p, out)
		elif name.ends_with(".jsonl"):
			out.append(p)
		name = da.get_next()
	da.list_dir_end()


## pathlib.Path 的排序：逐段比較路徑元件，不是整串字串比較（"a/b" 排在 "a-b/x" 前）。
static func _path_less(a: String, b: String) -> bool:
	var pa := a.split("/")
	var pb := b.split("/")
	var n := mini(pa.size(), pb.size())
	for i in n:
		if pa[i] != pb[i]:
			return pa[i] < pb[i]
	return pa.size() < pb.size()


## 檔案大小（stat，不開檔）；不存在或讀不到回 -1。
static func file_size(p: String) -> int:
	return FileAccess.get_size(p) if FileAccess.file_exists(p) else -1


## 讀所有登記過的檔的新行。live_poll = false（回放、測試）：每個檔都看。live_poll = true（即時監看）：只看熱的檔，
## 冷的檔每 COLD_SWEEP_SEC 才看一次——先比修改時間（一次 stat、不印錯），變了才看大小；長了的檔熱 HOT_SEC。
## TokenEngine 在 WorkerThreadPool 上叫這個（背景執行緒）：這個物件那時只歸背景用，主執行緒等它做完才碰。
func poll(rescan_interval_sec: float) -> Array:
	if Time.get_ticks_msec() - _last_rescan_msec >= int(rescan_interval_sec * 1000.0):
		rescan()
	var sweep := true
	var now_hot := 0.0
	if live_poll:
		var now_ms := Time.get_ticks_msec()
		sweep = _last_sweep_msec < 0 or now_ms - _last_sweep_msec >= int(COLD_SWEEP_SEC * 1000.0)
		if sweep:
			_last_sweep_msec = now_ms
		now_hot = Time.get_unix_time_from_system()
	var records: Array = []
	for f in offsets:
		if live_poll and float(_hot_until.get(f, 0.0)) < now_hot:
			if not sweep:
				continue   # 冷的檔：等下一次全部看
			var mt := FileAccess.get_modified_time(f)
			if mt == int(_cold_mt.get(f, -1)):
				continue   # 冷的檔沒動過（冷 = 十分鐘沒長，修改時間不可能還在同一秒）
			_cold_mt[f] = mt
		var offset: int = offsets[f]
		var size := file_size(f)
		if size < 0:
			continue
		if size <= offset:
			# 縮小 = 被截斷/重寫：視為新基準，不重讀
			offsets[f] = size
			continue
		if live_poll:
			_hot_until[f] = now_hot + HOT_SEC   # 長了：接下來每輪都看
		var fh := FileAccess.open(f, FileAccess.READ)
		if fh == null:
			continue
		fh.seek(offset)
		var chunk := fh.get_buffer(size - offset)
		fh.close()
		# 最後一行可能還沒寫完：只吃到最後一個換行，殘行留到下一輪
		var last_nl := chunk.rfind(10)
		chunk = chunk.slice(0, last_nl + 1)
		offsets[f] = offset + chunk.size()
		if chunk.is_empty():
			continue
		var now := Time.get_unix_time_from_system()
		for line in chunk.get_string_from_utf8().split("\n"):
			_track_line_state(f, line, now)
			var rec := _parse_line(line)
			if not rec.is_empty():
				rec["idx"] = records.size()
				records.append(rec)
	if records.size() > 1:
		records.sort_custom(_rec_less)
	return records


static func _rec_less(a: Dictionary, b: Dictionary) -> bool:
	return a.ts < b.ts or (a.ts == b.ts and a.idx < b.idx)


func _parse_line(line: String) -> Dictionary:
	# 便宜的預篩：沒有 "assistant" 字串的行不可能是 assistant 訊息
	if not line.contains("\"assistant\""):
		return {}
	var obj = JSON.parse_string(line.strip_edges())
	if not (obj is Dictionary) or obj.get("type") != "assistant":
		return {}
	var msg = obj.get("message")
	if not (msg is Dictionary):
		msg = {}
	# 跳過合成訊息（compaction 摘要等，非真實 API 消耗）
	if msg.get("model") == "<synthetic>":
		return {}
	var usage = msg.get("usage")
	if not (usage is Dictionary):
		return {}
	# 同一訊息會以多行寫入（每個 content block 一行、usage 相同）：以 message.id + requestId 去重
	var uid := "%s:%s" % [_py_str(msg.get("id")), _py_str(obj.get("requestId"))]
	if _seen.has(uid):
		return {}
	_remember(uid)
	var session = obj.get("sessionId")
	if session == null or (session is String and session.is_empty()):
		session = "unknown"
	var ts_us := PyCompat.parse_ts_us(obj.get("timestamp"))
	var ts := Time.get_unix_time_from_system() if ts_us < 0 else PyCompat.us_to_float(ts_us)
	return {"usage": usage, "session": str(session), "model": msg.get("model"), "ts": ts, "ts_us": ts_us}


## 沒有 sessions/<pid>.json 時（例如 claude -p 非互動模式）從 .jsonl 推斷是否在忙：
##   user（提問／tool_result）、progress、assistant 帶 tool_use 或 stop_reason 未結束 → busy；
##   assistant 帶 end_turn／stop_sequence／max_tokens（且無 tool_use）、system turn_duration → idle。
func _track_line_state(path: String, line: String, now: float) -> void:
	var s := line.strip_edges()
	if s.is_empty() or not s.begins_with("{"):
		return
	var st := ""
	if s.contains("\"user\"") or s.contains("\"progress\""):
		var obj = JSON.parse_string(s)
		if obj is Dictionary:
			var t := String(obj.get("type", ""))
			if t == "user" or t == "progress":
				st = "busy"
	elif s.contains("\"assistant\""):
		var obj = JSON.parse_string(s)
		if obj is Dictionary and String(obj.get("type", "")) == "assistant":
			var msg = obj.get("message")
			if msg is Dictionary:
				var stop_r = msg.get("stop_reason", "")
				if (stop_r is String and stop_r == "tool_use") or s.contains("\"tool_use\""):
					st = "busy"
				else:
					st = "idle"
	elif s.contains("\"turn_duration\""):
		var obj = JSON.parse_string(s)
		if obj is Dictionary and String(obj.get("type", "")) == "system" and String(obj.get("subtype", "")) == "turn_duration":
			st = "idle"
	if st != "":
		_file_state[path] = {"state": st, "at": now}


## 有沒有任何紀錄檔剛寫了「還在忙」的行（給沒有 sessions/<pid>.json 的 claude -p 用）。
func log_busy(now := -1.0, stale_sec := LOG_BUSY_STALE_SEC) -> bool:
	if _file_state.is_empty():
		return false
	if now < 0.0:
		now = Time.get_unix_time_from_system()
	for p in _file_state:
		var info: Dictionary = _file_state[p]
		if String(info.get("state", "")) == "busy" and now - float(info.get("at", 0.0)) <= stale_sec:
			return true
	return false


## 目前從紀錄檔看起來正在忙的路徑（每 0.5 秒快輪詢用）。
func hot_paths(now := -1.0, stale_sec := LOG_BUSY_STALE_SEC) -> PackedStringArray:
	var out := PackedStringArray()
	if _file_state.is_empty():
		return out
	if now < 0.0:
		now = Time.get_unix_time_from_system()
	for p in _file_state:
		var info: Dictionary = _file_state[p]
		if String(info.get("state", "")) == "busy" and now - float(info.get("at", 0.0)) <= stale_sec:
			out.append(String(p))
	return out


## 記住 uid；滿了就淘汰最舊的一筆（同 OrderedDict.popitem(last=False)）。
func _remember(uid: String) -> void:
	var old: String = _seen_ring[_seen_head]
	if old != "":
		_seen.erase(old)
	_seen_ring[_seen_head] = uid
	_seen[uid] = true
	_seen_head = (_seen_head + 1) % SEEN_IDS_MAX


static func _py_str(v) -> String:
	return "None" if v == null else str(v)


## 結算到這則記錄時才更新 session 最後出現時間（不在解析時做）。
func touch(session: String, ts: float) -> void:
	session_last_seen[session] = maxf(session_last_seen.get(session, 0.0), ts)


func active_sessions(window_sec: float, now: float) -> int:
	var cutoff := now - window_sec
	var n := 0
	for s in session_last_seen:
		var t: float = session_last_seen[s]
		if cutoff <= t and t <= now:
			n += 1
	return n


# ---------------------------------------------------------------- Claude 在忙的 session（2026-10-19：雞的燈泡、「噗」跟著回覆走）

var _sid_dirs := {}   # sessionId → 它所在的專案資料夾（track 找到一次就記住）


## Claude 正在忙的 session（ClaudeStatus.active_sids）：找出它的紀錄檔 projects/*/<sid>.jsonl 與子 agent 的 <sid>/subagents/*.jsonl，
## 還沒登記的從頭讀（啟動時的 baseline 已經登記了當時所有的檔，沒登記的一定是之後才建的）。回傳這些檔的路徑——
## 跟 _walk 一樣用 path_join 組，才對得上 offsets 的鍵。新開的 session、/clear 不用等 rescan_interval 秒的重掃。
func track(sid: String) -> PackedStringArray:
	var out := PackedStringArray()
	var d: String = _sid_dirs.get(sid, "")
	if d == "" or not FileAccess.file_exists(d.path_join(sid + ".jsonl")):
		d = ""
		if DirAccess.dir_exists_absolute(root):
			for pd in DirAccess.get_directories_at(root):
				var cand := root.path_join(pd)
				if FileAccess.file_exists(cand.path_join(sid + ".jsonl")):
					d = cand
					break
		if d == "":
			return out
		_sid_dirs[sid] = d
	out.append(d.path_join(sid + ".jsonl"))
	var sub := d.path_join(sid).path_join("subagents")
	if DirAccess.dir_exists_absolute(sub):
		for f in DirAccess.get_files_at(sub):
			if f.ends_with(".jsonl"):
				out.append(sub.path_join(f))
	for p in out:
		if not offsets.has(p) and file_size(p) >= 0:
			offsets[p] = 0
			if live_poll:
				_hot_until[p] = Time.get_unix_time_from_system() + HOT_SEC
	return out


## 只讀這幾個檔的新內容（Claude 在忙的 session，TokenEngine 每 0.5 秒）：跟 poll() 一樣的讀法、一樣去重，依 timestamp 排序。
## poll() 一個字都不動（回放要逐位元相同），這裡另寫一份。
func poll_paths(paths: PackedStringArray) -> Array:
	var records: Array = []
	for f in paths:
		if not offsets.has(f):
			continue
		var offset: int = offsets[f]
		var size := file_size(f)
		if size < 0:
			continue
		if size <= offset:
			offsets[f] = size
			continue
		if live_poll:
			_hot_until[f] = Time.get_unix_time_from_system() + HOT_SEC
		var fh := FileAccess.open(f, FileAccess.READ)
		if fh == null:
			continue
		fh.seek(offset)
		var chunk := fh.get_buffer(size - offset)
		fh.close()
		var last_nl := chunk.rfind(10)
		chunk = chunk.slice(0, last_nl + 1)
		offsets[f] = offset + chunk.size()
		if chunk.is_empty():
			continue
		var now := Time.get_unix_time_from_system()
		for line in chunk.get_string_from_utf8().split("\n"):
			_track_line_state(f, line, now)
			var rec := _parse_line(line)
			if not rec.is_empty():
				rec["idx"] = records.size()
				records.append(rec)
	if records.size() > 1:
		records.sort_custom(_rec_less)
	return records


## 現在算熱的檔有幾個（測試、除錯用）。
func hot_count(now := -1.0) -> int:
	if now < 0.0:
		now = Time.get_unix_time_from_system()
	var n := 0
	for f in _hot_until:
		if float(_hot_until[f]) >= now:
			n += 1
	return n
