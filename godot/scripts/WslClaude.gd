class_name WslClaude
extends RefCounted
## WSL 裡的 Claude Code（2026-11-27 Clawd on Desk 研究：很多 Windows 開發者在 WSL 裡跑 Claude Code，以前雞只看 Windows 的 ~/.claude）。
## 從 Windows 讀 \\wsl.localhost\<distro>\home\<使用者>\.claude（Godot 寫成 //wsl.localhost/...；2026-11-27 實測 projects、sessions 都讀得到）。
## 碰一下已經停掉的 distro 的檔案就會把它開起來（整台 WSL 虛擬機 1–2 GB 記憶體），所以：
##   - 每 RUNNING_SEC 秒在背景執行緒問 wsl.exe 哪些 distro 在跑（-l --running -q，不碰檔案；包一層 cmd 設 WSL_UTF8=1 讓它吐 UTF-8）。
##   - 在跑的才去看它有沒有 Claude 的狀態檔（sessions/<pid>.json，Claude 開著才有；當掉留下來的不算，同 ClaudeStatus）：
##     剛開始跑的那一輪看一次，之後沒有活著的 session 就 DORMANT_SEC 秒才再看一次（比 WSL 閒置關機的時間長：偶爾看一下不會讓它一直醒著）。
##   - 有活著的 session = 活的：TokenEngine 每 0.5 秒看它的狀態、讀那些 session 的紀錄檔（track + poll_paths，不整棵掃 9P）。
##     session 都結束了就最後讀一次、停手（distro 才能自己睡）；distro 不在跑了也馬上停手。
## 第一次看到某個資料夾：背景先記下現有紀錄檔的大小（baseline），之前的不算。不管 WSL 裡登哪個帳號，硬幣都給主視窗那隻（額度看 Windows 那邊的登入）。
## 只有 Windows（TokenEngine.start 才建；回放不建）。

const RUNNING_SEC := 10.0      # 有 distro 在跑：多久問一次 wsl.exe 哪些 distro 在跑
const IDLE_RUNNING_SEC := 60.0 # 一個都沒在跑（裝了 Ubuntu 但停著）：慢慢問（2026-12-17 perf-lag-fix：以前每 10 秒開一次 cmd + wsl.exe）
const DORMANT_SEC := 60.0      # 在跑、可是沒有活著的 Claude：多久再看一次它的狀態檔
const OUT_MAX := 65536         # wsl.exe 的輸出最多收這麼多
const UNC := "//wsl.localhost/%s"

var roots := {}                # .claude 資料夾 → {watcher: UsageWatcher, status: ClaudeStatus, live: bool, distro, paths: PackedStringArray}
var running := PackedStringArray()
var disabled := false          # 沒裝 WSL（wsl.exe 叫不起來、或一個 distro 都沒有）：這次開遊戲都不再問
var _task := -1
var _result := {}              # 背景跑完的結果（_mutex 保護）
var _mutex := Mutex.new()
var _next_run := 0             # 下一次背景檢查（ticks msec）
var _seen_at := {}             # distro → 上次看它狀態檔的 ticks msec
var _first := true             # 還沒確認過有沒有裝 WSL
var _name_re := RegEx.create_from_string("^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$")
var unc := UNC                 # 測試換成暫存資料夾（"<tmp>/%s"）
var lister: Callable           # 測試塞假的「哪些在跑」（args → PackedStringArray）；空的 = 真的問 wsl.exe


## 關遊戲：等背景那輪跑完（TokenEngine.stop）。
func close() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## 每 0.5 秒（TokenEngine）：背景檢查該跑就排、跑完了就套用。
func tick() -> void:
	if disabled:
		return
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_mutex.lock()
		var res := _result
		_result = {}
		_mutex.unlock()
		_apply(res)
	var now := Time.get_ticks_msec()
	if now < _next_run:
		return
	_next_run = now + int(poll_interval() * 1000.0)
	var due := PackedStringArray()
	for d in running:
		if now - int(_seen_at.get(d, -1000000)) >= int(DORMANT_SEC * 1000.0) and not _has_live(d):
			due.append(d)
	var job := {"prev": running.duplicate(), "due": due, "known": roots.keys(), "first": _first}
	_first = false
	_task = WorkerThreadPool.add_task(_bg.bind(job))


## 多久後再問 wsl.exe：有 distro 在跑 RUNNING_SEC，一個都沒在跑 IDLE_RUNNING_SEC（一看到在跑的馬上回到 RUNNING_SEC：_apply）。
func poll_interval() -> float:
	return RUNNING_SEC if not running.is_empty() else IDLE_RUNNING_SEC


## 活著的資料夾：看狀態、讀紀錄檔（同 TokenEngine 主資料夾的 0.5 秒那輪）。session 都結束了就最後讀一次、停手。回傳新紀錄。
func poll(now_ms: int) -> Array:
	var recs: Array = []
	for dir in roots:
		var r: Dictionary = roots[dir]
		if not r.live:
			continue
		var st: ClaudeStatus = r.status
		st.poll(now_ms)
		var w: UsageWatcher = r.watcher
		var paths := PackedStringArray()
		for s in st.sessions():
			paths.append_array(w.track(String(s.sid)))
		var last: PackedStringArray = r.paths
		for p in last:   # 剛結束的 session：它的檔再讀一次（最後幾行）
			if not paths.has(p):
				paths.append(p)
		recs.append_array(w.poll_paths(paths))
		if st.sessions().is_empty():
			r.live = false
			r.paths = PackedStringArray()
			_seen_at[r.distro] = Time.get_ticks_msec()
			print("[wsl] %s 的 Claude 都關了，先不看（%s）" % [r.distro, dir])
		else:
			r.paths = paths
	if recs.size() > 1:
		recs.sort_custom(UsageWatcher._rec_less)
	return recs


## 活著的資料夾的總狀態：任一個在問你 → waiting，否則任一個在忙 → busy，否則 idle（同 ClaudeStatus）。
func state() -> String:
	var busy := false
	for dir in roots:
		var r: Dictionary = roots[dir]
		if not r.live:
			continue
		var s := String((r.status as ClaudeStatus).state)
		if s == "waiting":
			return "waiting"
		if s == "busy":
			busy = true
	return "busy" if busy else "idle"


## 活著的資料夾裡同時在忙／在等你的 session 有幾個（ClaudeStatus.session_count 加總；大餐牌子，2026-12-17）。
func session_count() -> int:
	var n := 0
	for dir in roots:
		var r: Dictionary = roots[dir]
		if r.live:
			n += (r.status as ClaudeStatus).session_count()
	return n


func _has_live(distro: String) -> bool:
	for dir in roots:
		if roots[dir].distro == distro and roots[dir].live:
			return true
	return false


## 背景執行緒：問 wsl.exe 哪些在跑；剛開始跑的、或 due 的（沒活著的、DORMANT_SEC 到了）才去看它家目錄底下的 .claude。
## 不在 known 的資料夾先做 baseline（UsageWatcher.rescan(true)，9P 慢，不在主執行緒做）。
func _bg(job: Dictionary) -> void:
	var res := {"running": PackedStringArray(), "inspected": PackedStringArray(), "roots": [], "disabled": false}
	var ask := lister if lister.is_valid() else _wsl_lines
	var listed: PackedStringArray = ask.call(["-l", "--running", "-q"])
	if listed.is_empty() and bool(job.first) and (ask.call(["-l", "-q"]) as PackedStringArray).is_empty():
		res.disabled = true   # 第一次就一個 distro 都沒裝（或根本沒有 WSL）：這次開遊戲不再問
	for d in listed:
		if _name_re.search(d) != null:
			res.running.append(d)
	var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
	for d in res.running:
		if job.prev.has(d) and not job.due.has(d):
			continue
		res.inspected.append(d)
		for dir in _claude_dirs(unc % d):
			var st := ClaudeStatus.new(dir)
			st.quiet = true
			st.poll(now_ms)
			var item := {"dir": dir, "distro": d, "live": not st.sessions().is_empty(), "watcher": null}
			if not job.known.has(dir):
				var w := UsageWatcher.new(dir.path_join("projects"))
				w.rescan(true)
				item.watcher = w
			res.roots.append(item)
	_mutex.lock()
	_result = res
	_mutex.unlock()


## 那個 distro（base = 它的根，//wsl.localhost/<名字>）裡的 Claude 資料夾：/home/*/.claude 跟 /root/.claude，裡面有 projects 才算。
static func _claude_dirs(base: String) -> PackedStringArray:
	var out := PackedStringArray()
	var homes := PackedStringArray([base.path_join("root")])
	var h := base.path_join("home")
	if DirAccess.dir_exists_absolute(h):
		for n in DirAccess.get_directories_at(h):
			homes.append(h.path_join(n))
	for home in homes:
		var dir := home.path_join(".claude")
		if DirAccess.dir_exists_absolute(dir.path_join("projects")):
			out.append(dir)
	return out


## 跑 wsl.exe、回傳非空的每一行（前後空白拿掉）。叫不起來、沒正常結束 = 空的。
## 不要再 replace(String.chr(0), "")：String.chr(0) 自己就會印「Unexpected NUL character」（每 10 秒兩行，12-04 抓到）。
## wsl.exe 預設吐 UTF-16（Godot 當 UTF-8 解會一直印警告），WSL_UTF8=1 才吐 UTF-8；OS.set_environment 傳不到子行程（2026-11-27 實測），
## 所以包一層 cmd 在裡面設。args 只有我們自己寫死的旗標。
## 2026-12-17 perf-lag-fix：OS.execute 會先把輸出當 UTF-8 轉成字串（有 \0 就印警告，我們攔不到）；改用 execute_with_pipe 拿原始位元組，
## 自己解（parse_lines：有 \0 = UTF-16LE）。在背景執行緒跑（_bg），讀到管線關掉為止。
static func _wsl_lines(args: Array) -> PackedStringArray:
	var p := OS.execute_with_pipe("cmd.exe", PackedStringArray(["/d", "/c", "set WSL_UTF8=1&& wsl.exe " + " ".join(args)]), true)
	if p.is_empty():
		return PackedStringArray()
	var io: FileAccess = p.stdio
	var raw := PackedByteArray()
	while raw.size() < OUT_MAX:
		var chunk := io.get_buffer(4096)
		if chunk.is_empty():
			break   # 管線關了（wsl.exe、cmd 都結束了）
		raw.append_array(chunk)
	io.close()
	if p.get("stderr") is FileAccess:
		(p.stderr as FileAccess).close()
	var pid := int(p.pid)
	var waited := 0
	while OS.is_process_running(pid) and waited < 5000:
		OS.delay_msec(10)
		waited += 10
	if OS.is_process_running(pid):
		OS.kill(pid)
		return PackedStringArray()
	if OS.get_process_exit_code(pid) != 0:
		return PackedStringArray()
	return parse_lines(raw)


## wsl.exe 的原始輸出 → 非空的每一行（前後空白、\r 拿掉）。WSL_UTF8=1 有生效 = UTF-8；沒生效（舊版 wsl.exe、某些錯誤訊息）= UTF-16LE
## （ASCII 字後面都跟一個 0，可能有 BOM）：有 0 就照 UTF-16 解，不交給 Godot 當 UTF-8 解（才不會印「Unicode parsing error」）。
static func parse_lines(raw: PackedByteArray) -> PackedStringArray:
	var lines := PackedStringArray()
	if raw.is_empty():
		return lines
	var text := ""
	if raw.has(0):
		var b := raw
		if b.size() >= 2 and b[0] == 0xFF and b[1] == 0xFE:
			b = b.slice(2)
		if b.size() % 2 == 1:
			b = b.slice(0, b.size() - 1)
		text = b.get_string_from_utf16()
	else:
		text = raw.get_string_from_utf8()
	for l in text.split("\n"):
		var s := l.strip_edges()
		if s != "":
			lines.append(s)
	return lines


## 主執行緒：套用背景結果。不在跑的 distro 馬上停手（再碰它的檔案會把它開起來）。
func _apply(res: Dictionary) -> void:
	if res.is_empty():
		return
	if bool(res.get("disabled", false)):
		disabled = true
		print("[wsl] 這台沒有 WSL distro，不看 WSL")
		return
	var now_run: PackedStringArray = res.running
	for d in now_run:
		if not running.has(d):
			print("[wsl] %s 在跑" % d)
	for d in running:
		if not now_run.has(d):
			print("[wsl] %s 停了" % d)
	running = now_run
	_next_run = Time.get_ticks_msec() + int(poll_interval() * 1000.0)   # 有在跑的：10 秒後再問；都停了：60 秒
	var t := Time.get_ticks_msec()
	for d in res.inspected:
		_seen_at[d] = t
	var found := {}
	for item in res.roots:
		var dir := String(item.dir)
		found[dir] = true
		if not roots.has(dir):
			if item.watcher == null:
				continue   # 背景開始時已知、現在被拿掉了（極少）：下一輪再說
			roots[dir] = {"watcher": item.watcher, "status": null, "live": false, "distro": item.distro, "paths": PackedStringArray()}
			print("[wsl] 看得到 %s（之前的紀錄不算）" % dir)
		var r: Dictionary = roots[dir]
		if bool(item.live) and not r.live:
			var st := ClaudeStatus.new(dir)
			st.quiet = true
			r.status = st
			r.live = true
			print("[wsl] %s 有 Claude 開著：雞跟著吃" % dir)
	for dir in roots.keys():
		var r: Dictionary = roots[dir]
		if not running.has(String(r.distro)):
			r.live = false
		elif res.inspected.has(r.distro) and not found.has(dir):
			roots.erase(dir)
