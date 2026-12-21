extends SceneTree
## 「自動繼續 Claude」與額度用完的母雞（2026-11-16 Daniel）headless 測試：全部在暫存目錄，不碰玩家的 ~/.claude、window.json。
##   godot --headless --path godot -s res://tests/test_autocontinue.gd
## 全部通過印 "ALL OK" 並以 0 結束；任一失敗印 FAIL 並以 1 結束。

var _fails := 0

const SID_A := "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"
const SID_B := "11111111-2222-3333-4444-555555555555"
const SID_C := "99999999-8888-7777-6666-555555555555"


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


## 原樣讀（Godot 解 UTF-8 會吃掉 BOM：自己補回來，才比得出 BOM 有沒有被改掉）。
func _read(path: String) -> String:
	var b := FileAccess.get_file_as_bytes(path)
	var bom := b.size() >= 3 and b[0] == 0xEF and b[1] == 0xBB and b[2] == 0xBF
	return ("﻿" if bom else "") + b.get_string_from_utf8()


func _init() -> void:
	var tmp := OS.get_user_data_dir().path_join("test_autocontinue")
	if DirAccess.dir_exists_absolute(tmp):
		OS.move_to_trash(tmp)
	DirAccess.make_dir_recursive_absolute(tmp)
	_test_settings(tmp)
	_test_limit_state()
	_test_interrupted()
	_test_pick_reopen()
	_test_launch()
	_test_claude_search()
	_test_retry_status()
	_test_mac_probe()
	_test_clock()
	_test_status_fields(tmp)
	_test_reopen_flow(tmp)
	if _fails == 0:
		print("ALL OK")
		quit(0)
	else:
		print("%d FAIL" % _fails)
		quit(1)


## [1] Claude 的 settings.json：只有 false 才改、只改那個字、先備份；關掉時只改回我們改過的。
func _test_settings(tmp: String) -> void:
	print("[1] ClaudeSettings：autoContinueAtUsageLimit")
	_check(ClaudeSettings.state_of("{}") == "missing", "沒寫：missing（= 預設開著）")
	_check(ClaudeSettings.state_of("{\"autoContinueAtUsageLimit\": false}") == "false", "false")
	_check(ClaudeSettings.state_of("{\"autoContinueAtUsageLimit\":true}") == "true", "true（沒空白也認）")
	var raw := "{\r\n  \"model\": \"opus\",\r\n  \"cleanupPeriodDays\": 30,\r\n  \"autoContinueAtUsageLimit\" :  false,\r\n  \"x\": 1.50\r\n}\r\n"
	var flipped := ClaudeSettings.flip_text(raw, true)
	_check(flipped == raw.replace(":  false", ":  true"), "flip_text 只換那個字（CRLF、空白、30、1.50 都不動）")
	_check(ClaudeSettings.flip_text(flipped, true) == "", "已經是 true：不換")
	_check(ClaudeSettings.flip_text("{\"autoContinueAtUsageLimit\": false, \"a\": {\"autoContinueAtUsageLimit\": false}}", true) == "", "出現兩次：不碰")

	var claude := tmp.path_join("claude")
	var data := tmp.path_join("data")
	DirAccess.make_dir_recursive_absolute(data)
	var path := ClaudeSettings.settings_path(claude)
	var r := ClaudeSettings.enable(claude, data)
	_check(not r.flipped and r.error == "" and not FileAccess.file_exists(path), "沒有 settings.json：不建、不改")
	_write(path, "{\n  \"theme\": \"dark\"\n}\n")
	r = ClaudeSettings.enable(claude, data)
	_check(not r.flipped and r.error == "" and _read(path) == "{\n  \"theme\": \"dark\"\n}\n", "沒有這個鍵：一個字都不寫")
	_check(not FileAccess.file_exists(data.path_join(ClaudeSettings.BACKUP)), "也沒有備份")
	_write(path, "{ \"theme\": \"dark\", ")
	r = ClaudeSettings.enable(claude, data)
	_check(not r.flipped and r.error != "", "壞掉的 JSON：不改、回原因（%s）" % r.error)
	_write(path, "\uFEFF" + raw)
	r = ClaudeSettings.enable(claude, data)
	_check(r.flipped and r.error == "", "false → 改了")
	_check(_read(path) == "\uFEFF" + flipped, "改完的檔：只差那個字（BOM 還在）")
	_check(_read(data.path_join(ClaudeSettings.BACKUP)) == "\uFEFF" + raw, "備份是改之前的原檔")
	_check(ClaudeSettings.restore(claude) and _read(path) == "\uFEFF" + raw, "restore：換回 false，跟原檔一模一樣")
	_check(not ClaudeSettings.restore(claude), "已經是 false：restore 不動")
	_write(path, "{\"autoContinueAtUsageLimit\": 0}")
	r = ClaudeSettings.enable(claude, data)
	_check(not r.flipped and _read(path) == "{\"autoContinueAtUsageLimit\": 0}", "值是 0（不是布林）：不碰")


## [2] 算不算額度用完、重置時間取哪個。
func _test_limit_state() -> void:
	print("[2] AutoContinue.limit_state")
	var now := 1000.0
	var base := {"session_pct": 40.0, "session_until": 2000.0, "weekly_pct": 10.0, "weekly_until": 9000.0,
		"retry": {"waiting": false, "until": 0.0, "gave_up": false}, "fake_from": -1.0, "fake_until": -1.0}
	_check(AutoContinue.limit_state(base, now) == [false, 0.0, false], "都沒滿：沒用完")
	var s := base.duplicate(true)
	s.session_pct = 100.0
	_check(AutoContinue.limit_state(s, now) == [true, 2000.0, false], "session 100%：用完，session 的重置時間")
	s.weekly_pct = 100.0
	_check(AutoContinue.limit_state(s, now) == [true, 9000.0, false], "weekly 也滿：取比較晚的 weekly 重置")
	var w := base.duplicate(true)
	w.session_pct = -1.0
	w.retry = {"waiting": true, "until": 1500.0, "gave_up": true}
	_check(AutoContinue.limit_state(w, now) == [true, 1500.0, true], "讀不到 %（Mac）但 claude-auto-retry 在等：用完、放棄了")
	var f := base.duplicate(true)
	f.session_pct = 100.0
	f.fake_from = 1010.0
	f.fake_until = 1070.0
	_check(AutoContinue.limit_state(f, now)[0] == false, "--fake-limit：還沒到開始時間（真的 100% 也不看）")
	_check(AutoContinue.limit_state(f, 1020.0) == [true, 1070.0, false], "--fake-limit：中間 = 用完")
	_check(AutoContinue.limit_state(f, 1070.0)[0] == false, "--fake-limit：到點就重置")


## [3] 誰算被打斷。
func _test_interrupted() -> void:
	print("[3] AutoContinue.interrupted")
	var now := 5000.0
	var live := [
		{"sid": SID_A, "status": "busy", "kind": "interactive", "cwd": "C:\\work\\game", "entry": "cli"},
		{"sid": SID_B, "status": "idle", "kind": "interactive", "cwd": "C:\\work\\api", "entry": "claude-vscode"},
		{"sid": SID_C, "status": "idle", "kind": "interactive", "cwd": "C:\\work\\old", "entry": "cli"},
		{"sid": "not-a-uuid", "status": "busy", "kind": "interactive", "cwd": "C:\\x", "entry": "cli"},
		{"sid": "22222222-2222-3333-4444-555555555555", "status": "busy", "kind": "print", "cwd": "C:\\x", "entry": "sdk"},
		{"sid": "33333333-2222-3333-4444-555555555555", "status": "busy", "kind": "interactive", "cwd": "C:\\a&calc", "entry": "cli"},
	]
	var busy := {SID_B: now - 120.0, SID_C: now - 3600.0}
	var got := AutoContinue.interrupted(live, busy, now)
	var sids: Array = []
	for g in got:
		sids.append(g.sid)
	_check(sids == [SID_A, SID_B], "在忙的 + 2 分鐘前忙過的；1 小時前的、不像 UUID、-p、資料夾名字有 & 的都不算（%s）" % [sids])
	_check(got[1].cwd == "C:\\work\\api" and got[1].entry == "claude-vscode", "記下資料夾跟從哪開的")


## [4] 重置後要重開哪些。
func _test_pick_reopen() -> void:
	print("[4] AutoContinue.pick_reopen")
	var ep := {"started": 100.0, "reset_at": 1000.0, "reopened": [], "sessions": [
		{"sid": SID_A, "cwd": "C:\\a"}, {"sid": SID_B, "cwd": "C:\\b"}, {"sid": SID_C, "cwd": "C:\\c"}]}
	var picks := AutoContinue.pick_reopen(ep, [SID_B], {SID_A: 900.0, SID_B: 500.0, SID_C: 1200.0})
	_check(picks.size() == 1 and picks[0].sid == SID_A, "還開著的（B）、重置後有人寫過紀錄的（C）跳過；A 重開")
	ep.reopened = [SID_A]
	_check(AutoContinue.pick_reopen(ep, [], {}).map(func(s): return s.sid) == [SID_B, SID_C], "重開過的不再開")
	var many := {"reset_at": 10.0, "reopened": [], "sessions": []}
	for i in 5:
		many.sessions.append({"sid": "%08d-0000-0000-0000-000000000000" % i, "cwd": "C:\\x"})
	_check(AutoContinue.pick_reopen(many, [], {}).size() == AutoContinue.MAX_REOPEN, "一趟最多 %d 個" % AutoContinue.MAX_REOPEN)
	many.reopened = ["x", "y"]
	_check(AutoContinue.pick_reopen(many, [], {}).size() == 1, "連同已經重開的算")


## [5] 開終端機的指令、資料夾檢查。
func _test_launch() -> void:
	print("[5] AutoContinue.launch_command / safe_dir")
	var exe := "C:\\Users\\me\\.local\\bin\\claude.exe"
	var wt := "C:\\Users\\me\\AppData\\Local\\Microsoft\\WindowsApps\\wt.exe"
	var c := AutoContinue.launch_command(exe, "C:\\my project", SID_A, wt)
	_check(c[0] == wt and c[1] == ["-d", "C:\\my project", exe, "--resume", SID_A, AutoContinue.PROMPT], "有 Windows Terminal：wt -d <資料夾> claude --resume <id> <提示>")
	c = AutoContinue.launch_command(exe, "C:\\p", SID_A, "")
	_check(c[0] == "cmd.exe" and c[1].slice(0, 5) == ["/c", "start", "Claude (Token Eater)", "/D", "C:\\p"] and c[1][5] == exe, "沒有：cmd /c start \"標題\" /D <資料夾> claude …")
	c = AutoContinue.launch_command("C:\\npm\\claude.cmd", "C:\\p", SID_A, wt)
	_check(c[1].slice(2, 5) == ["cmd.exe", "/c", "C:\\npm\\claude.cmd"], "npm 的 claude.cmd 經 cmd.exe /c")
	_check(not AutoContinue.PROMPT.contains(";") and not AutoContinue.PROMPT.contains("\""), "提示沒有 wt 的分隔符號、沒有引號")
	_check(AutoContinue.safe_dir("C:\\work\\my game", false), "有空白的資料夾可以")
	for bad in ["", "relative\\dir", "C:\\a&b", "C:\\a;b", "C:\\a\"b", "C:\\a%PATH%", "C:\\a|b", "C:\\a^b"]:
		_check(not AutoContinue.safe_dir(bad, false), "不安全／不是絕對路徑：%s" % bad)
	_check(not AutoContinue.safe_dir("C:\\definitely\\not\\here\\te", true), "must_exist：資料夾不在就不行")
	_check(AutoContinue.is_uuid(SID_A) and not AutoContinue.is_uuid("../" + SID_A) and not AutoContinue.is_uuid(SID_A + " x"), "sessionId 要像 UUID")
	_check(AutoContinue.in_dir("C:\\Repo\\build\\t", "c:/repo/build") and AutoContinue.in_dir("c:/repo/build", "C:\\Repo\\build\\"), "--reopen-only：底下、本身都算（不分大小寫、斜線）")
	_check(not AutoContinue.in_dir("C:\\Repo", "C:\\Repo\\build") and not AutoContinue.in_dir("C:\\Repo\\builder", "C:\\Repo\\build"), "上層、名字開頭一樣的隔壁資料夾不算")


## [6] 找 claude。
func _test_claude_search() -> void:
	print("[6] AutoContinue.pick_claude / newest_extension")
	var exists := func(p: String) -> bool: return p in ["C:/npm/claude.cmd", "C:/u/.local/bin/claude.exe", "C:/vs/claude.exe"]
	_check(AutoContinue.pick_claude(["C:/npm/claude", "C:/npm/claude.cmd", "C:/u/.local/bin/claude.exe"], exists) == "C:\\npm\\claude.cmd", "PATH 上第一個能跑的（沒副檔名的 sh 腳本跳過），換反斜線")
	_check(AutoContinue.pick_claude(["C:/nope/claude.exe", "C:/vs/claude.exe"], exists) == "C:\\vs\\claude.exe", "不存在的跳過")
	_check(AutoContinue.pick_claude(["C:/nope/claude.exe"], exists) == "", "都沒有：空")
	var names := PackedStringArray(["anthropic.claude-code-2.1.99-win32-x64", "anthropic.claude-code-2.1.325-win32-x64", "anthropic.claude-code-2.1.3-win32-x64", "ms-python.python-2025.1.0"])
	_check(AutoContinue.newest_extension(names) == "anthropic.claude-code-2.1.325-win32-x64", "VS Code 擴充：數字比版本（325 > 99 > 3）")
	_check(AutoContinue.newest_extension(PackedStringArray(["ms-python.python-1.0.0"])) == "", "沒有 Claude 擴充：空")


## [7] macOS：claude-auto-retry 的狀態檔。
func _test_retry_status() -> void:
	print("[7] AutoContinue.parse_retry")
	var now := 10000.0
	var items := [
		{"status": "monitoring", "waitUntil": 0, "gaveUp": false, "updatedAt": 9995},
		{"status": "waiting", "waitUntil": 12000, "gaveUp": false, "updatedAt": 9998},
		{"status": "waiting", "waitUntil": 15000, "gaveUp": false, "updatedAt": 9000},   # 舊的（monitor 死了）
		"garbage",
	]
	var r := AutoContinue.parse_retry(items, now)
	_check(r.waiting and r.until == 12000.0 and not r.gave_up, "有一個 pane 在等：waiting、取新鮮的 waitUntil、舊檔不算")
	r = AutoContinue.parse_retry([{"status": "waiting", "waitUntil": 0, "updatedAt": 9999}], now)
	_check(not r.waiting, "waitUntil = 0（沒排）：不算在等")
	r = AutoContinue.parse_retry([{"status": "waiting", "waitUntil": 12000, "gaveUp": true, "updatedAt": 9999}], now)
	_check(r.waiting and r.gave_up, "放棄了：gave_up")
	r = AutoContinue.parse_retry([{"status": 3, "waitUntil": "x", "gaveUp": "yes", "updatedAt": 9999}], now)
	_check(not r.waiting and not r.gave_up, "型別不對的欄位：不當真、不報錯")


## [8] macOS 安裝前的檢查輸出、安裝指令。
func _test_mac_probe() -> void:
	print("[8] AutoRetryMac.parse_probe / install_command")
	var p := AutoRetryMac.parse_probe("Last login: …\nnvm: using v20\nTE_NODE=v20.11.1\nTE_TMUX=tmux 3.4\nTE_BREW=/opt/homebrew/bin/brew\n")
	_check(p.node == 20 and p.tmux and p.brew, "node 20、tmux、brew（.zshrc 的雜訊不影響）")
	p = AutoRetryMac.parse_probe("TE_NODE=\nTE_TMUX=\nTE_BREW=\n")
	_check(p.node == 0 and not p.tmux and not p.brew, "都沒有")
	p = AutoRetryMac.parse_probe("TE_NODE=v16.20.0\nTE_TMUX=\nTE_BREW=/usr/local/bin/brew")
	_check(p.node == 16 and p.node < AutoRetryMac.NODE_MIN and p.brew, "node 16：太舊")
	var cmd := AutoRetryMac.install_command("/bin/zsh", "/Users/me/Library/Application Support/Token Eater/claude-auto-retry", "install")
	_check(cmd == "export SHELL='/bin/zsh'; node '/Users/me/Library/Application Support/Token Eater/claude-auto-retry/bin/cli.js' install 2>&1", "安裝指令：路徑單引號包（有空白）、SHELL 明講")
	_check(FileAccess.file_exists(AutoRetryMac.source_dir().path_join("bin/cli.js")) and FileAccess.file_exists(AutoRetryMac.source_dir().path_join("src/wrapper.sh")), "遊戲附的那份在（%s）" % AutoRetryMac.source_dir())
	var wrapper := FileAccess.get_file_as_string(AutoRetryMac.source_dir().path_join("src/wrapper.sh"))
	_check(not wrapper.contains("\r"), "wrapper.sh 是 LF（CRLF 貼進 .zshrc 會壞；.gitattributes 管）")
	var cli := FileAccess.get_file_as_string(AutoRetryMac.source_dir().path_join("bin/cli.js"))
	_check(not cli.contains("\r"), "cli.js 是 LF")


## [9] 提示上的重置時間。
func _test_clock() -> void:
	print("[9] AutoContinue.clock_text")
	var now := Time.get_unix_time_from_system()
	var bias := int(Time.get_time_zone_from_system().get("bias", 0))
	# 找一個本地時間剛好 15:45 的 unix 秒（今天）
	var d := Time.get_datetime_dict_from_unix_time(int(now) + bias * 60)
	var local_midnight := int(now) + bias * 60 - (int(d.hour) * 3600 + int(d.minute) * 60 + int(d.second))
	var t := float(local_midnight + 15 * 3600 + 45 * 60 - bias * 60)
	var n := t - 3600.0
	_check(AutoContinue.clock_text(t, n, "en") == "3:45 PM", "英文：3:45 PM（%s）" % AutoContinue.clock_text(t, n, "en"))
	_check(AutoContinue.clock_text(t, n, "zh") == "15:45", "中文：15:45")
	_check(AutoContinue.clock_text(t - 15.0 * 3600.0, n - 15.0 * 3600.0, "en") == "12:45 AM", "半夜 0:45 = 12:45 AM")
	_check(AutoContinue.clock_text(t, t - 3.0 * 86400.0, "en").split(" ").size() == 3, "三天後（weekly）：前面加星期")
	_check(AutoContinue.clock_text(0.0, n, "en") == "", "不知道：空")
	# 日文、韓文（2026-11-27）：24 小時制，weekly 前面加那個語言的星期
	_check(AutoContinue.clock_text(t, n, "ja") == "15:45" and AutoContinue.clock_text(t, n, "ko") == "15:45", "日文、韓文：15:45")
	var wd := int(Time.get_datetime_dict_from_unix_time(int(t) + bias * 60).weekday)
	var ja_w := AutoContinue.clock_text(t, t - 3.0 * 86400.0, "ja")
	var ko_w := AutoContinue.clock_text(t, t - 3.0 * 86400.0, "ko")
	_check(ja_w == AutoContinue.WEEKDAYS["ja"][wd] + " 15:45" and ja_w.contains("曜"), "日文星期（%s）" % ja_w)
	_check(ko_w == AutoContinue.WEEKDAYS["ko"][wd] + " 15:45" and ko_w.contains("요일"), "韓文星期（%s）" % ko_w)
	_check(AutoContinue.clock_text(t, t - 3.0 * 86400.0, "xx").begins_with("週"), "沒列的語言：用中文的星期")


## [11] 整條走一遍（假的 sessions 資料夾、--reopen-dry-run 只印指令）：在忙的 Claude → 額度用完（記下來、存檔）→ 視窗關掉 →
## 重置 → GRACE 還沒到不動 → 到了重開那一個（真的去找 claude.exe、wt.exe）→ 同一趟不再開第二次。只有 Windows 跑。
func _test_reopen_flow(tmp: String) -> void:
	print("[11] AutoContinue 整條流程（dry run）")
	if OS.get_name() != "Windows":
		print("  skip（重開只有 Windows）")
		return
	var root := tmp.path_join("claude3")
	var sdir := root.path_join("sessions")
	var work := tmp.path_join("work dir")   # 有空白
	var data := tmp.path_join("data3")
	DirAccess.make_dir_recursive_absolute(work)
	DirAccess.make_dir_recursive_absolute(data)
	var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
	_write(sdir.path_join("777.json"), JSON.stringify({"pid": 777, "sessionId": SID_B, "cwd": ProjectSettings.globalize_path(work).replace("/", "\\"),
		"kind": "interactive", "entrypoint": "cli", "status": "busy", "statusUpdatedAt": now_ms}))
	var cs := ClaudeStatus.new(root)
	cs.poll(now_ms)
	var cfg := AppConfig.new()
	cfg.auto_continue = true
	cfg.auto_reopen = true
	cfg.reopen_dry_run = true
	var ac := AutoContinue.new()
	ac.setup(cfg, cs, data)
	var naps: Array = []
	var notes: Array = []
	ac.nap_changed.connect(func(on: bool, _u: float, _g: bool) -> void: naps.append(on))
	ac.note.connect(func(t: String) -> void: notes.append(t))
	var now := Time.get_unix_time_from_system()
	ac._track_busy(now)
	ac.on_session(100.0, now + 3600.0)
	_check(naps == [true] and ac.is_limited(), "100%：nap_changed(true)")
	_check((ac._episode.sessions as Array).size() == 1 and ac._episode.sessions[0].sid == SID_B, "記下在忙的那個")
	_check(FileAccess.file_exists(data.path_join(AutoContinue.STATE_FILE)), "存了 auto_continue.json（遊戲重開不會忘）")
	DirAccess.remove_absolute(sdir.path_join("777.json"))   # 玩家把 Claude 視窗關了
	cs.poll(now_ms + 1000)
	ac.on_session(3.0, now + 18000.0)
	_check(naps == [true, false] and float(ac._episode.reset_at) > 0.0, "重置：nap_changed(false)、記下重置時間")
	ac._check_episode(now + 10.0)
	_check(not bool(ac._episode.done) and notes.is_empty(), "GRACE 還沒到：不動")
	ac._check_episode(now + AutoContinue.GRACE_SEC + 5.0)
	_check(bool(ac._episode.done), "GRACE 到了：處理完")
	var found := AutoContinue.find_claude() != ""
	if found:
		_check(notes.size() == 1 and String(notes[0]).contains("1"), "找得到 claude：dry run 重開了 1 個（%s）" % [notes])
		_check(ac._episode.reopened == [SID_B], "記下重開過")
	else:
		_check(notes.size() == 1, "找不到 claude：給玩家一句說明（%s）" % [notes])
	var again := AutoContinue.new()
	again.setup(cfg, cs, data)
	_check(bool(again._episode.get("done", false)), "從檔案讀回來：這趟已經處理完，不會再開")
	ac.free()
	again.free()


## [10] ClaudeStatus 多記的欄位（cwd、entrypoint、kind、pid）。
func _test_status_fields(tmp: String) -> void:
	print("[10] ClaudeStatus.sessions()")
	var root := tmp.path_join("claude2")
	var sdir := root.path_join("sessions")
	var now := int(Time.get_unix_time_from_system() * 1000.0)
	_write(sdir.path_join("4242.json"), JSON.stringify({"pid": 4242, "sessionId": SID_A, "cwd": "C:\\work\\game", "kind": "interactive",
		"entrypoint": "claude-vscode", "status": "busy", "statusUpdatedAt": now}))
	_write(sdir.path_join("4242.abc.key"), "secret")
	var cs := ClaudeStatus.new(root)
	cs.poll(now)
	var ss := cs.sessions()
	_check(ss.size() == 1, "一個 session（.key 不讀）")
	if ss.size() == 1:
		var s: Dictionary = ss[0]
		_check(s.sid == SID_A and s.cwd == "C:\\work\\game" and s.kind == "interactive" and s.entry == "claude-vscode" and s.pid == 4242 and s.status == "busy",
			"sid、cwd、kind、entrypoint、pid、status 都在")
	_check(cs.last_write_sec(SID_A) == -1.0, "沒有紀錄檔：last_write_sec = -1")
	_write(root.path_join("projects").path_join("c--work-game").path_join(SID_A + ".jsonl"), "{}\n")
	_check(absf(cs.last_write_sec(SID_A) - Time.get_unix_time_from_system()) < 5.0, "有紀錄檔：最後寫入時間（秒）")
