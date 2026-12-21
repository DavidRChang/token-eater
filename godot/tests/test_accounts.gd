extends SceneTree
## 一個帳號一隻雞（Accounts.gd、ClaudeSource.gd、DemoSource.gd）headless 測試：找資料夾、字母不換、名字、同一個帳號只算一次、
## 別的 Claude 帳號那隻雞的資料（硬幣、想事情、額度）、錄影用的假帳號故事。全部在暫存目錄的假家目錄，不碰玩家的 ~/.claude、~/.codex、~/.grok。
##   godot --headless --path godot -s res://tests/test_accounts.gd
## 全部通過印 "ALL OK" 並以 0 結束；任一失敗印 FAIL 並以 1 結束。

var _fails := 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _init() -> void:
	_run()


func _run() -> void:
	var tmp := OS.get_user_data_dir().path_join("test_accounts")
	if DirAccess.dir_exists_absolute(tmp):
		OS.move_to_trash(tmp)
	DirAccess.make_dir_recursive_absolute(tmp)
	_test_discovery(tmp.path_join("home"))
	_test_list(tmp.path_join("home2"))
	await _test_claude_source(tmp.path_join("src"))
	await _test_claude_coop_wake_hint(tmp.path_join("coop_hint"))
	_test_demo()
	_test_windows_paths(tmp.path_join("win"))
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)


func _mk(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(path)


func _put(path: String, text: String) -> void:
	_mk(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _append(path: String, text: String) -> void:
	_mk(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.READ_WRITE) if FileAccess.file_exists(path) else FileAccess.open(path, FileAccess.WRITE)
	f.seek_end()
	f.store_string(text)
	f.close()


## Windows 的路徑（2026-12-10）：家目錄先看 USERPROFILE（同 Claude Code、Codex）、反斜線／結尾斜線的 CODEX_HOME 跟掃到的同一個資料夾只算一次。
## 環境變數改完會還原。
func _test_windows_paths(root_dir: String) -> void:
	print("windows paths")
	var saved := {}
	for k in ["HOME", "USERPROFILE", "CLAUDE_CONFIG_DIR"]:
		saved[k] = OS.get_environment(k)
	var profile := root_dir.path_join("Users/player")
	var git_home := root_dir.path_join("gitbash_home")   # 有人為了 Git／MSYS 設了別的 HOME
	_mk(profile.path_join(".claude/projects"))
	_mk(profile.path_join(".codex/sessions"))
	_mk(git_home)
	OS.set_environment("USERPROFILE", profile)
	OS.set_environment("HOME", git_home)
	OS.unset_environment("CLAUDE_CONFIG_DIR")
	_check(Accounts.home_dir("Windows") == profile, "Windows：家目錄先看 USERPROFILE（%s）" % Accounts.home_dir("Windows"))
	_check(Accounts.home_dir("macOS") == git_home and Accounts.home_dir("Linux") == git_home, "macOS／Linux：照舊先看 HOME")
	if OS.get_name() == "Windows":
		_check(TokenEngine.claude_dir() == profile.path_join(".claude"), "Windows 設了別的 HOME：照樣找到 %%USERPROFILE%%\\.claude（%s）" % TokenEngine.claude_dir())
		_check(ResetTicket.claude_config_path() == profile.path_join(".claude.json"), "免費重置券看的 .claude.json 也在 USERPROFILE")
		_check(Accounts.claude_dirs()[0] == profile.path_join(".claude"), "預設的 Claude 帳號 = USERPROFILE 那個")
	OS.set_environment("HOME", profile)
	# CODEX_HOME 寫成反斜線、結尾多一個斜線：跟家目錄掃到的 .codex 是同一個 → 只列一次
	var back := profile.path_join(".codex").replace("/", "\\") + "\\"
	var dirs := Accounts.codex_dirs(back, profile)
	_check(dirs.size() == 1, "反斜線的 CODEX_HOME 跟掃到的 .codex 只算一次（%s）" % [dirs])
	var list := Accounts.list(null, profile, profile.path_join(".claude"), back, profile.path_join(".grok"), profile.path_join(".gemini/antigravity"))
	var codex := list.filter(func(a): return a.service == "codex")
	_check(codex.size() == 1 and String(codex[0].id) == "codex|" + Accounts.norm(profile.path_join(".codex")), "帳號 id 用正規化的路徑（%s）" % [codex.map(func(a): return a.id)])
	_check(CodexUsage.norm_home(back) == profile.path_join(".codex").replace("\\", "/"), "CodexUsage.norm_home：反斜線換正斜線、去掉結尾（%s）" % CodexUsage.norm_home(back))
	_check(CodexUsage.norm_home("C:\\") == "C:/" and CodexUsage.norm_home("\\\\wsl$\\Ubuntu\\home\\me\\.codex\\") == "//wsl$/Ubuntu/home/me/.codex", "磁碟根目錄留著斜線、WSL 的 UNC 開頭兩個斜線留著")
	for k in saved:
		if String(saved[k]) == "":
			OS.unset_environment(k)
		else:
			OS.set_environment(k, saved[k])


static func _uuid_json(u: String) -> String:
	return JSON.stringify({"numStartups": 3, "oauthAccount": {"emailAddress": "x@example.com", "accountUuid": u}})


func _test_discovery(home: String) -> void:
	print("discovery")
	_mk(home.path_join(".claude/projects"))
	_put(home.path_join(".claude-work/.credentials.json"), "{}")
	_mk(home.path_join(".claude_2/projects"))
	_mk(home.path_join(".claude-code-router"))          # 別的工具：裡面沒有登入也沒有紀錄
	_mk(home.path_join(".clauderc"))                    # 名字不對
	_mk(home.path_join(".codex/sessions"))
	_mk(home.path_join(".codex-alt/sessions"))
	_mk(home.path_join(".codex-empty"))                 # 沒有 sessions
	var cl := Accounts.claude_dirs(home, home.path_join(".claude"))
	var names := Array(cl).map(func(d): return String(d).get_file())
	_check(names == [".claude", ".claude-work", ".claude_2"], "Claude 資料夾：預設在前、有登入或紀錄的才算（%s）" % str(names))
	var cx := Accounts.codex_dirs(home.path_join(".codex"), home)
	names = Array(cx).map(func(d): return String(d).get_file())
	_check(names == [".codex", ".codex-alt"], "Codex 資料夾：有 sessions 的才算（%s）" % str(names))
	_mk(home.path_join(".grok/sessions"))
	_put(home.path_join(".grok-work/logs/unified.jsonl"), "")   # 還沒開過 session、只有日誌也算
	_mk(home.path_join(".grok-empty"))
	var gx := Accounts.grok_dirs(home.path_join(".grok"), home)
	names = Array(gx).map(func(d): return String(d).get_file())
	_check(names == [".grok", ".grok-work"], "Grok 資料夾：有 sessions 或日誌的才算（%s）" % str(names))
	names = Array(Accounts.grok_dirs(home.path_join(".grok-work"), home, true)).map(func(d): return String(d).get_file())
	_check(names == [".grok-work"], "--grok-dir：只看那個資料夾、不掃家目錄（%s）" % str(names))
	names = Array(Accounts.codex_dirs(home.path_join(".codex-alt"), home, true)).map(func(d): return String(d).get_file())
	_check(names == [".codex-alt"], "--codex-dir：只看那個資料夾、不掃家目錄（%s）" % str(names))
	_check(Accounts.same_dir(home.path_join(".claude") + "/", home.path_join(".claude")), "same_dir 不管結尾斜線")


## Accounts.list，每家的預設資料夾都在假家目錄裡（不然 Antigravity 會看到真的 ~/.gemini/antigravity）。
static func _list(cfg: AppConfig, home: String) -> Array:
	return Accounts.list(cfg, home, home.path_join(".claude"), home.path_join(".codex"), home.path_join(".grok"), home.path_join(".gemini/antigravity"))


static func _labels(list: Array) -> String:
	return ", ".join(list.map(func(a): return "%s%s" % [a.label, "*" if a.main else ""]))


func _test_list(home: String) -> void:
	print("list (letters, names, duplicates)")
	_mk(home.path_join(".claude/projects"))
	_mk(home.path_join(".codex/sessions"))
	var cfg := AppConfig.new()   # window_path 空：不寫檔
	var got := _list(cfg, home)
	_check(_labels(got) == "Claude*, Codex", "一家一個：不帶字母，預設的 Claude 是主視窗那隻（%s）" % _labels(got))
	_mk(home.path_join(".claude-work/projects"))
	_mk(home.path_join(".codex-alt/sessions"))
	got = _list(cfg, home)
	_check(_labels(got) == "Claude A*, Claude B, Codex A, Codex B", "多了同一家的：帶字母（%s）" % _labels(got))
	_mk(home.path_join(".claude-1/projects"))   # 名字排在 .claude-work 前面，可是比較晚出現
	got = _list(cfg, home)
	_check(_labels(got) == "Claude A*, Claude B, Claude C, Codex A, Codex B", "新的拿下一個字母、舊的不換（%s）" % _labels(got))
	_check(got[2].dir.get_file() == ".claude-1", "Claude C 是後來才有的 .claude-1")
	_put(home.path_join(".claude.json"), _uuid_json("u-1"))
	_put(home.path_join(".claude-work/.claude.json"), _uuid_json("u-1"))   # 同一個帳號登在兩個資料夾
	_put(home.path_join(".claude-1/.claude.json"), _uuid_json("u-2"))
	got = _list(cfg, home)
	_check(_labels(got) == "Claude A*, Claude C, Codex A, Codex B", "同一個帳號只算一次：留預設的（%s）" % _labels(got))
	_mk(home.path_join(".grok/sessions"))
	got = _list(cfg, home)
	_check(_labels(got) == "Claude A*, Claude C, Codex A, Codex B, Grok Build", "Grok 排最後、只有一個不帶字母、寫全名 Grok Build（%s）" % _labels(got))
	_check(got[4].service == "grok" and Accounts.feather("grok", int(got[4].order)).to_html(false) == "3a3a42", "Grok 炭黑")
	_mk(home.path_join(".grok-2/sessions"))
	cfg.grok_dir = home.path_join(".grok")   # 開發用 --grok-dir：家目錄的 .grok-2 不算
	got = _list(cfg, home)
	_check(_labels(got) == "Claude A*, Claude C, Codex A, Codex B, Grok Build", "--grok-dir 設了：只有那一隻 Grok（%s）" % _labels(got))
	cfg.grok_dir = ""
	got = _list(cfg, home)
	_check(_labels(got) == "Claude A*, Claude C, Codex A, Codex B, Grok Build A, Grok Build B", "沒設：.grok-2 是第二隻 Grok（%s）" % _labels(got))
	_mk(home.path_join(".gemini/antigravity/brain"))
	got = _list(cfg, home)
	_check(_labels(got) == "Claude A*, Claude C, Codex A, Codex B, Grok Build A, Grok Build B, Antigravity", "Antigravity 排最後、只有一個不帶字母（%s）" % _labels(got))
	_mk(home.path_join(".gemini/antigravity-work/brain"))
	cfg.antigravity_dir = home.path_join(".gemini/antigravity")   # 開發用 --antigravity-dir：.gemini 的 antigravity-work 不算
	got = _list(cfg, home)
	_check(_labels(got).ends_with("Grok Build B, Antigravity"), "--antigravity-dir 設了：只有那一隻（%s）" % _labels(got))
	cfg.antigravity_dir = ""
	got = _list(cfg, home)
	_check(_labels(got).ends_with("Grok Build B, Antigravity A, Antigravity B") and Accounts.feather("antigravity", int(got[-1].order)).to_html(false) == "2dd4bf",
		"沒設：antigravity-work 是第二隻、青綠（%s）" % _labels(got))


func _line(mid: String, sid: String) -> String:
	return JSON.stringify({"type": "assistant", "sessionId": sid, "requestId": "r-" + mid, "timestamp": "2026-11-25T10:00:00.000Z",
		"message": {"id": mid, "model": "claude-x", "usage": {"input_tokens": 100, "output_tokens": 10,
			"cache_creation_input_tokens": 1000, "cache_read_input_tokens": 20000}}}) + "\n"


func _test_claude_source(dir: String) -> void:
	print("ClaudeSource (another Claude account's hen)")
	var sid := "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"
	_append(dir.path_join("projects/p/%s.jsonl" % sid), _line("old", sid))
	_mk(dir.path_join("sessions"))
	var src := ClaudeSource.new()
	var got := {"tokens": [], "replies": 0, "states": [], "limits": [], "hints": []}
	src.tokens.connect(func(n: int) -> void: got.tokens.append(n))
	src.reply.connect(func() -> void: got.replies += 1)
	src.state_changed.connect(func(s: String) -> void: got.states.append(s))
	src.limits_changed.connect(func(a: Dictionary, b: Dictionary, r: bool) -> void: got.limits.append([a, b, r]))
	src.hint.connect(func(k: String) -> void: got.hints.append(k))
	root.add_child(src)
	await process_frame   # 樹跑起來之後才 start（SessionUsage 的計時器要在樹裡）
	src.start(dir, 3600.0)   # 這個假資料夾沒有登入：SessionUsage 讀不到就算了
	_check(got.hints == ["no_login"], "ClaudeSource 轉發 SessionUsage.hint（%s）" % str(got.hints))
	src._process(2.1)
	_check(got.tokens.is_empty(), "開場前的紀錄不算")
	_append(dir.path_join("projects/p/%s.jsonl" % sid), _line("new", sid))
	src._process(2.1)
	_check(got.tokens == [21110], "新的一則：四種 token 加總（%s）" % str(got.tokens))
	_check(got.replies == 1, "一則一下 reply")
	var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
	_put(dir.path_join("sessions/4242.json"), JSON.stringify({"pid": 1, "sessionId": sid, "cwd": "c:\\x", "status": "busy",
		"statusUpdatedAt": now_ms, "updatedAt": now_ms}))
	src._process(0.6)
	_check(got.states == ["busy"], "狀態檔 busy → 想事情（%s）" % str(got.states))
	var now := Time.get_unix_time_from_system()
	src._on_weekly(SessionUsage.WEEKLY_ALL, 40.0, now + 86400.0)
	src._on_five(97.0, now + 3600.0)
	await process_frame
	_check(got.hints.back() == "", "額度進來後清除 hint（%s）" % str(got.hints))
	_check(got.limits.size() == 1, "同一個回應的 weekly、5 小時併成一次（%d）" % got.limits.size())
	var last: Array = got.limits.back() if not got.limits.is_empty() else [{}, {}, false]
	_check(float(last[0].get("pct", -1.0)) == 97.0 and int(last[0].get("minutes", 0)) == 300, "5 小時 = short（管胖瘦）")
	_check(float(last[1].get("pct", -1.0)) == 40.0 and int(last[1].get("minutes", 0)) == 10080, "seven_day = long（Weekly 小血條）")
	_check(not last[2], "97% 還沒用完")
	src._on_five(100.0, now - 1.0)   # 剛好重置過了、還沒問到新的
	await process_frame
	src._process(0.6)
	last = got.limits.back()
	_check(float(last[0].pct) == 0.0 and not last[2], "重置時間過了：當 0%%、雞醒來（%s）" % str(last[0]))
	src.queue_free()
	await process_frame


func _test_claude_coop_wake_hint(dir: String) -> void:
	print("CoopHen Claude wake hint")
	Lang.apply("en")
	_mk(dir.path_join("projects"))
	var cfg := AppConfig.new()
	cfg.session_poll_sec = 3600.0
	var coop := CoopHen.new()
	coop.setup(cfg, {"id": "claude|" + dir, "service": "claude", "dir": dir, "label": "Claude", "order": 0, "main": false})
	root.add_child(coop)
	await process_frame
	_check(not coop._awake and coop.usage is ClaudeSource, "副視窗 Claude 走 ClaudeSource、一開始蓋被子睡覺")
	_check(coop._wake_kind == "no_login", "沒有憑證檔：啟動就收到 no_login（%s）" % coop._wake_kind)
	_check(coop._wait_label != null and coop._wait_label.text == WakeHint.line("no_login"), "待機文字 = 登入 Claude Code（%s）" % (coop._wait_label.text if coop._wait_label else "?"))
	_check(coop._wait_tip != null and coop._wait_tip.text == WakeHint.tip("no_login"), "ⓘ 說明跟著對上 no_login")
	var r: Rect2 = coop._wait.get_rect()
	_check(coop._wait_hint_at(r.get_center()) and not coop._wait_hint_at(r.position - Vector2(5, 5)), "有 ⓘ 說明時滑過待機提示會接滑鼠")

	var su: SessionUsage = coop.usage._usage
	su.hint.emit("expired")
	_check(coop._wait_label.text == WakeHint.line("expired") and coop._wait_tip.text == WakeHint.tip("expired"), "expired → 換成過期提示（%s）" % coop._wait_label.text)
	su.hint.emit("server")
	_check(coop._wait_label.text == WakeHint.line("offline") and coop._wait_tip.text == WakeHint.tip("offline"), "server（429／5xx）→ 連不上、重試中（%s）" % coop._wait_label.text)
	su.hint.emit("offline")
	_check(coop._wait_label.text == WakeHint.line("offline") and coop._wait_tip.text == WakeHint.tip("offline"), "offline → 連不上、重試中（%s）" % coop._wait_label.text)
	su.hint.emit("denied")
	_check(coop._wait_label.text == WakeHint.line("denied") and coop._wait_tip.text == WakeHint.tip("denied"), "denied → 鑰匙圈權限提示（%s）" % coop._wait_label.text)

	var now := Time.get_unix_time_from_system()
	coop.usage._on_five(42.0, now + 3600.0)
	await process_frame
	_check(coop._awake and coop._wake_kind == "" and coop._wait == null and coop._wait_label == null and coop._wait_tip == null, "額度進來：醒來並清除待機提示與 hint")
	su.hint.emit("server")
	_check(coop._wake_kind == "", "醒來後的 hint 不再覆寫 _wake_kind")
	coop.queue_free()
	await process_frame


func _test_demo() -> void:
	print("DemoSource (--demo-accounts story)")
	var accts := DemoSource.accounts()
	_check(accts.map(func(a): return a.label) == ["Claude B", "Claude C", "Codex A", "Codex B", "Grok Build"], "五隻假的（2026-11-26 多一隻 Grok）")
	var hues := accts.map(func(a): return Accounts.feather(a.service, a.order).to_html(false))
	_check(hues == ["f08c2e", "c4502a", "7a73f5", "4a8df0", "3a3a42"], "每隻自己一種橘／藍紫／炭黑（%s）" % str(hues))
	_check(Accounts.feather("claude", 0) == Hen.CLAUDE_ORANGE and Accounts.feather("codex", 0) == Hen.CODEX_PURPLE, "A = logo 色")
	var b := DemoSource.new()
	var c := DemoSource.new()
	var full := [false]
	b.limits_changed.connect(func(s: Dictionary, _l: Dictionary, r: bool) -> void:
		if r:
			full[0] = true)
	var c_tokens := [0]
	c.tokens.connect(func(n: int) -> void: c_tokens[0] += n)
	root.add_child(b)
	root.add_child(c)
	b.start(accts[0])
	c.start(accts[1])
	for i in 12:
		b._process(DemoSource.STEP_SEC)
		c._process(DemoSource.STEP_SEC)
	_check(full[0], "Claude B 吃到 100%（睡著）")
	_check(DemoSource.baton == "demo|claude|C", "換 Claude C 用")
	_check(c_tokens[0] > 0 and c.state == "busy", "Claude C 開始吃")
	b.free()
	c.free()
