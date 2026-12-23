extends SceneTree
## 第一次開遊戲（2026-12-04 上架計畫：10 秒內自己找到 Claude Code、零設定）headless 測試：
##   godot --headless --path godot -s res://tests/test_onboard.gd
## 全部在暫存目錄：CLAUDE_CONFIG_DIR 指到假的 Claude 資料夾、AppConfig 的存檔資料夾指到暫存（同 --data-dir），不碰玩家的 ~/.claude、存檔。
## 不連 Anthropic：憑證都是假的，會送出去的那一步（SessionUsage._send）換成只記下來。
## [1] WakeHint：原因 → 那句話（沒裝 / 沒登入 / 連不上…），英文都有對照
## [2] SessionUsage：沒憑證、過期 → 每秒看憑證檔，一變就重抓（不等 3、6、12… 秒的退避）；連網守 MIN_GAP_SEC；連不上的重試封頂 10 秒、伺服器錯照舊退避
## [3] 真的 Main：沒有 Claude Code → 引擎照常開始（以前直接 failed）、待機畫面寫「沒找到 Claude Code」＋ⓘ；
##     裝好之後換成「登入」；Claude 真的在做事（硬幣）但讀不到 % → 先醒來吃（試玩版 --demo）
## [4] 全新的 Windows 電腦開試玩版（沒有 ~/.claude、~/.codex、Antigravity）：選擇畫面 → 選 Codex → 「還沒找到 Codex」→ 裝好、第一次用 → 醒來；不插券
## 全部通過印 "ALL OK" 並以 0 結束；任一失敗印 FAIL 並以 1 結束。
## 看提示長怎樣：不加 --headless、加 -- --onboard-out=<目錄>，存 wait_none_en/zh.png、wait_none_tip_en/zh.png（ⓘ 說明攤開）、wait_login_en.png。

const SID := "0b0e0a0d-1111-2222-3333-444455556666"

var _fails := 0
var _tmp := ""
var _out := ""   # --onboard-out=：截圖存這裡（要有視窗）；"" = 不截


## SessionUsage，但不真的連網：要送的 token 記下來就好。
class FakeUsage extends SessionUsage:
	var sent: Array = []
	var hints: Array = []

	func _send(token: String) -> void:
		if token == "":
			return
		_last_send_msec = Time.get_ticks_msec()
		sent.append(token)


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


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


## 等牆上時鐘真的過 sec 秒：--fixed-fps 下遊戲時間（Timer）跑得比真的快，憑證檔修改時間（秒）、MIN_GAP_SEC 看的是真的時間。
func _wait_real(sec: float) -> void:
	var until := Time.get_ticks_msec() + int(sec * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame


## 假的憑證（token 不是真的；expires_ms = epoch 毫秒）。
func _creds(token: String, expires_ms: float) -> String:
	return JSON.stringify({"claudeAiOauth": {"accessToken": token, "expiresAt": expires_ms, "subscriptionType": "pro"}})


## 存視窗畫面（有 --onboard-out、不是 headless 才存）。tip = 把 ⓘ 說明攤開來拍（平常要滑鼠滑過去）：Main 這幾幀先停，底邊不動往上長（同 _place_session_wait）。
func _shot(main: Node, name: String, tip := false) -> void:
	if _out == "" or DisplayServer.get_name() == "headless":
		return
	await _wait(0.3)
	if tip:
		main.set_process(false)
		var bottom: float = main._session_wait.get_rect().end.y
		main._wait_tip.visible = true
		await process_frame
		await process_frame
		main._session_wait.reset_size()
		main._session_wait.position.y = bottom - main._session_wait.size.y
	main._session_wait.modulate.a = 1.0
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(_out.path_join(name))
	print("[shot] " + _out.path_join(name))
	main.set_process(true)


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--onboard-out="):
			_out = a.trim_prefix("--onboard-out=")
			DirAccess.make_dir_recursive_absolute(_out)
	_tmp = OS.get_user_data_dir().path_join("test_onboard")
	if DirAccess.dir_exists_absolute(_tmp):
		OS.move_to_trash(_tmp)
	DirAccess.make_dir_recursive_absolute(_tmp)
	_run.call_deferred()


func _run() -> void:
	Lang.apply("en")
	_test_wake_hint()
	await _test_session_usage()
	await _test_main()
	await _test_fresh_demo()
	if _fails == 0:
		print("ALL OK")
		quit(0)
	else:
		print("%d FAIL" % _fails)
		quit(1)


## [1] 原因 → 種類 → 那句話。
func _test_wake_hint() -> void:
	print("[1] WakeHint")
	var none_dir := _tmp.path_join("no_such_claude")
	var has_dir := _tmp.path_join("has_claude")
	DirAccess.make_dir_recursive_absolute(has_dir)
	_check(WakeHint.kind_for("no_login", none_dir) == "none", "沒憑證、也沒有 Claude 資料夾 → 沒找到 Claude Code")
	_check(WakeHint.kind_for("no_login", has_dir) == "no_login", "有 Claude 資料夾、沒憑證 → 登入")
	_check(WakeHint.kind_for("server", has_dir) == "offline" and WakeHint.kind_for("offline", has_dir) == "offline", "伺服器錯、連不上 → 同一句「連不上」")
	_check(WakeHint.kind_for("", has_dir) == "" and WakeHint.kind_for("??", has_dir) == "", "還沒結果、不認得的原因 → 預設那句")
	_check(WakeHint.line("") == "Begin a Claude session to wake up the hen.", "預設那句跟以前一樣（英文），沒有 ⓘ：%s" % WakeHint.line(""))
	_check(WakeHint.tip("") == "", "預設那句沒有說明")
	_check(WakeHint.line("none") == "Claude Code not found. Install it and log in to wake her up." + WakeHint.INFO, "沒找到：%s" % WakeHint.line("none"))
	for kind in WakeHint.LINES:
		for s in WakeHint.LINES[kind]:
			if s != "":
				_check(Lang.t(s) != s, "en.json 有對照：%s" % s)


## [2] SessionUsage 的快速重抓與重試間隔（不連網）。
func _test_session_usage() -> void:
	print("[2] SessionUsage")
	var cdir := _tmp.path_join("claude_su")
	DirAccess.make_dir_recursive_absolute(cdir)
	OS.set_environment("CLAUDE_CONFIG_DIR", cdir)
	var cred := cdir.path_join(".credentials.json")
	var su := FakeUsage.new()
	su.hint.connect(func(k: String) -> void: su.hints.append(k))
	get_root().add_child(su)
	su.start(60.0)
	su._timer.stop()   # 退避的重試先停掉：下面只看「憑證檔一變就重抓」這條路
	_check(su.hints == ["no_login"], "沒有憑證檔 → no_login（%s）" % [su.hints])
	_check(not su._cred_timer.is_stopped(), "開始每秒看憑證檔")
	await _wait_real(0.3)
	_write(cred, _creds("fake-expired", 1000.0))
	var w0 := Time.get_ticks_msec()
	while su.hints.size() < 2 and Time.get_ticks_msec() - w0 < 2500:
		await process_frame
	_check(su.hints.size() == 2 and su.hints[1] == "expired", "憑證檔一出現就重讀（%d ms；以前要等退避 3、6、12… 秒）→ expired：%s" % [Time.get_ticks_msec() - w0, su.hints])
	_check(su.sent.is_empty(), "過期的 token 不送")
	su._timer.stop()
	await _wait_real(1.1)   # 修改時間只到秒：隔一秒再寫
	var future := (Time.get_unix_time_from_system() + 3600.0) * 1000.0
	_write(cred, _creds("fake-fresh", future))
	w0 = Time.get_ticks_msec()
	while su.sent.is_empty() and Time.get_ticks_msec() - w0 < 2500:
		await process_frame
	_check(su.sent == ["fake-fresh"], "Claude Code 換新 token → 馬上送（%d ms）" % (Time.get_ticks_msec() - w0))
	_check(su._cred_timer.is_stopped(), "送出去之後不再看憑證檔")

	# 401（token 被拒）：再看憑證檔，但真的連網要隔 MIN_GAP_SEC
	su._on_done(HTTPRequest.RESULT_SUCCESS, 401, PackedStringArray(), PackedByteArray())
	su._timer.stop()
	_check(su.hints.back() == "expired" and not su._cred_timer.is_stopped(), "401 → expired、重新看憑證檔")
	await _wait_real(1.1)
	_write(cred, _creds("fake-fresh-2", future))
	await _wait_real(1.3)
	_check(su.sent.size() == 1, "剛送過（< %.0f 秒）：憑證檔改了也先不送" % SessionUsage.MIN_GAP_SEC)
	su._last_send_msec -= int(SessionUsage.MIN_GAP_SEC * 1000.0)
	await _wait_real(1.3)
	_check(su.sent.size() == 2 and su.sent[1] == "fake-fresh-2", "隔夠了就送新的那個（%s）" % [su.sent])

	# 重試間隔：連不上（請求沒出這台電腦）封頂 NET_RETRY_MAX；伺服器有回錯照舊加倍到 poll
	su._retry = SessionUsage.RETRY_SEC
	for i in 6:
		su._on_done(HTTPRequest.RESULT_CANT_RESOLVE, 0, PackedStringArray(), PackedByteArray())
	_check(su._retry <= SessionUsage.NET_RETRY_MAX and su.hints.back() == "offline", "連不上：重試間隔封頂 %.0f 秒（%.0f）、原因 offline" % [SessionUsage.NET_RETRY_MAX, su._retry])
	su._retry = SessionUsage.RETRY_SEC
	for i in 6:
		su._on_done(HTTPRequest.RESULT_SUCCESS, 503, PackedStringArray(), PackedByteArray())
	_check(is_equal_approx(su._retry, 60.0) and su.hints.back() == "server", "伺服器錯：照舊加倍到 poll（%.0f）、原因 server" % su._retry)
	su._on_done(HTTPRequest.RESULT_TIMEOUT, 0, PackedStringArray(), PackedByteArray())
	_check(su.hints.back() == "server", "逾時（可能到過伺服器）算 server，不走快速重試")
	su.queue_free()
	await process_frame


## [3] 真的 Main（headless）：沒有 Claude Code → 裝好 → Claude 在做事。試玩版（--demo）照樣這樣走（2026-12-10：Steam 的 Download Demo 是新玩家的第一站）。
func _test_main() -> void:
	print("[3] Main（--demo）")
	AppConfig._demo_arg = true
	var cdir := _tmp.path_join("claude_main")   # 一開始不存在
	OS.set_environment("CLAUDE_CONFIG_DIR", cdir)
	AppConfig._data_arg = _tmp.path_join("data")   # 同 --data-dir：全新玩家
	DirAccess.make_dir_recursive_absolute(AppConfig._data_arg)
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	get_root().add_child(main)
	await _wait(0.5)
	Lang.apply("en")
	main._show_wake_hint()
	_check(AppConfig.demo() and not main.cfg.use_steam(), "試玩版：不走 Steam 收藏庫（蛋、合成走本機）")
	_check(main.cfg.session_usage, "config.json 開著 session %（不然沒有待機畫面）")
	_check(main._session_wait != null and not main.hen.visible, "待機畫面：雞藏著、蓋被子")
	_check(main.engine._running and not main.status_label.visible, "沒有 Claude Code 的資料夾：引擎照常開始（以前 failed、蛋不計時）")
	_check(main._wake_kind == "no_login", "SessionUsage 說沒憑證（%s）" % main._wake_kind)
	_check(main._wait_label.text == WakeHint.line("none"), "那句 = 沒找到 Claude Code：%s" % main._wait_label.text)
	var r: Rect2 = main._session_wait.get_rect()
	_check(main._wait_hint_at(r.get_center()) and not main._wait_hint_at(r.position - Vector2(5, 5)), "滑到提示上才接滑鼠（ⓘ 說明）")
	await _shot(main, "wait_none_en.png")
	await _shot(main, "wait_none_tip_en.png", true)
	Lang.apply("zh")
	main._show_wake_hint()
	await _shot(main, "wait_none_zh.png")
	await _shot(main, "wait_none_tip_zh.png", true)
	Lang.apply("en")
	main._show_wake_hint()

	# 裝好 Claude Code（有資料夾、還沒登入）：下一次重試就換成「登入」（SessionUsage 第一次重試在開始後 3 秒）
	DirAccess.make_dir_recursive_absolute(cdir.path_join("sessions"))
	DirAccess.make_dir_recursive_absolute(cdir.path_join("projects"))
	var w1 := Time.get_ticks_msec()
	while main._wait_label.text != WakeHint.line("no_login") and Time.get_ticks_msec() - w1 < 8000:
		await process_frame
	_check(main._wait_label.text == WakeHint.line("no_login"), "裝好了、還沒登入 → %s" % main._wait_label.text)
	await _shot(main, "wait_login_en.png")

	# Claude 真的在做事（用 API key、WSL…）：硬幣來了就先醒
	var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
	_write(cdir.path_join("sessions/4242.json"), JSON.stringify({"pid": 4242, "sessionId": SID, "status": "busy", "statusUpdatedAt": now_ms}))
	var rec := {"type": "assistant", "sessionId": SID, "requestId": "req-1", "timestamp": Time.get_datetime_string_from_system(true) + ".000Z",
		"message": {"id": "msg-1", "model": "claude-test", "usage": {"input_tokens": 6000, "output_tokens": 5000, "cache_creation_input_tokens": 0, "cache_read_input_tokens": 0}}}
	_write(cdir.path_join("projects/C--proj").path_join(SID + ".jsonl"), JSON.stringify(rec) + "\n")
	var w0 := Time.get_ticks_msec()
	while main._session_wait != null and Time.get_ticks_msec() - w0 < 3000:
		await process_frame
	_check(main._session_wait == null and main.hen.visible, "第一枚硬幣：雞醒來吃（%d ms）" % (Time.get_ticks_msec() - w0))
	_check(main._count_total == 1 and not main._session_live, "底欄照計數（%d）" % main._count_total)
	_check(Onboard.at("coin") >= 0 and Onboard.at("awake") >= 0, "時間線記了 coin、awake")
	_check(main._wait_label == null, "醒了：待機提示收掉（重看資料夾的計時器跟著收）")
	main.engine.stop()
	main.queue_free()
	await process_frame
	AppConfig._data_arg = null
	AppConfig._demo_arg = null


## [4] 全新的 Windows 電腦開試玩版：沒有 ~/.claude、~/.codex、Antigravity（2026-12-10）。
## 選擇畫面先勾「只想養寵物」→ 玩家改選 Codex → Codex 那隻蓋被子寫「還沒找到 Codex」（不是「開 Codex」）→ 裝好、第一次用：那句換掉、
## 第一個 session 從頭算、醒來吃。中間不插 Claude 的免費重置券。家目錄全在暫存，不碰玩家的資料夾。
func _test_fresh_demo() -> void:
	print("[4] 新電腦、試玩版：什麼 AI 都還沒有")
	AppConfig._demo_arg = true
	Lang.apply("en")
	var home := _tmp.path_join("fresh_home")
	DirAccess.make_dir_recursive_absolute(home)
	var claude := home.path_join(".claude")
	var codex := home.path_join(".codex")
	var grok := home.path_join(".grok")
	var ag := home.path_join(".gemini/antigravity")
	var cfg := AppConfig.new()   # window_path 空：不寫檔
	cfg.codex_dir = codex        # 同 --codex-dir：只看這個資料夾
	cfg.antigravity_dir = ag
	cfg.agents_picked = false
	var accts := Accounts.list(cfg, home, claude, codex, grok, ag)
	_check(accts.size() == 1 and accts[0].service == "claude" and accts[0].main, "只列預設的 Claude（資料夾還不在）：%s" % [accts.map(func(a): return a.id)])
	_check(Accounts.services() == ["claude", "codex", "antigravity"], "試玩版的選擇畫面：沒有 Grok Build（%s）" % [Accounts.services()])
	var found := {}
	for s in Accounts.services():
		found[s] = Accounts.found(accts, s)
	_check(not true in found.values(), "一家都還沒找到（%s）" % [found])
	var picker := AgentPicker.new()
	picker.setup(Accounts.services(), found, "", {})
	_check(picker.choice() == {"claude": false, "codex": false, "antigravity": false, AgentPicker.PET_ONLY: true}, "一家都沒找到：先勾「只想養寵物」（%s）" % [picker.choice()])
	var got := {}
	picker.picked.connect(func(c: Dictionary) -> void: got.merge(c))
	picker.pick_for_test({AgentPicker.PET_ONLY: false, "codex": true})
	picker.free()
	_check(got == {"claude": false, "codex": true, "antigravity": false, AgentPicker.PET_ONLY: false}, "改選 Codex、按開始（%s）" % [got])
	for s in Accounts.services():
		cfg.agents[s] = got[s]
	var hens := Accounts.hens(cfg, accts)
	_check(hens.size() == 1 and hens[0].service == "codex" and hens[0].get("placeholder", false) and Accounts.same_dir(String(hens[0].dir), codex),
		"一隻 Codex（佔位的，等 ~/.codex 出現）：%s" % [hens.map(func(a): return a.id)])

	# 等的那句：還沒裝 → 「還沒找到」；Antigravity 同一條規則
	_check(WakeHint.agent_line("codex", codex) == "Codex not found yet. Install it and use it once to wake her.", "還沒裝 Codex：%s" % WakeHint.agent_line("codex", codex))
	_check(WakeHint.agent_line("antigravity", ag).begins_with("Antigravity not found yet"), "還沒裝 Antigravity：%s" % WakeHint.agent_line("antigravity", ag))
	_check(WakeHint.agent_line("codex", "") == WakeHint.agent_line("codex", codex), "沒有資料夾路徑也不當掉（當還沒找到）")
	Lang.apply("zh")
	_check(WakeHint.agent_line("codex", codex) == "還沒找到 Codex：裝好、用一次就醒", "中文：%s" % WakeHint.agent_line("codex", codex))
	Lang.apply("en")

	# 免費重置券：乾淨的電腦（沒有 Claude），我們網站的清單裡就算有一檔也不插
	var now := Time.get_unix_time_from_system()
	var offers := [{"id": "t1", "starts_at": now - 60.0, "ends_at": now + 86400.0, "count": 1, "kind": "full", "plans": []}]
	_check(ResetTicket.choose(true, false, true, false, {}, offers, "", {}, now).is_empty(), "主視窗跟 Codex：不插 Claude 的券")
	_check(ResetTicket.choose(true, false, false, false, {}, offers, "", {}, now).is_empty(), "勾了 Claude 但這台電腦還沒有 Claude：不插")
	_check(ResetTicket.choose(true, true, false, true, {}, offers, "", {}, now).is_empty(), "還在選擇畫面：不插")

	# Codex 那隻：資料夾不在也開得起來，蓋被子寫「還沒找到」
	var coop := CoopHen.new()
	coop.setup(cfg, hens[0])
	get_root().add_child(coop)
	await process_frame
	_check(not coop._awake and coop._wait_label != null and coop._wait_label.text == WakeHint.agent_line("codex", codex), "Codex 那隻蓋被子：%s" % (coop._wait_label.text if coop._wait_label else "?"))
	_check(not coop.usage.available, "CodexUsage 等 sessions/ 出現（不當掉、不報錯）")
	# 裝好、第一次用：Codex 建 sessions/今天/ → 幾秒內那句換成「開 Codex」
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var d := Time.get_date_dict_from_unix_time(int(now) + bias)
	var day := codex.path_join("sessions/%04d/%02d/%02d" % [d.year, d.month, d.day])
	DirAccess.make_dir_recursive_absolute(day)
	var w0 := Time.get_ticks_msec()
	while coop._wait_label != null and coop._wait_label.text != "Start Codex to wake up this hen." and Time.get_ticks_msec() - w0 < int(WakeHint.AGENT_REFRESH_SEC * 1000.0) + 2000:
		await process_frame
	_check(coop._wait_label != null and coop._wait_label.text == "Start Codex to wake up this hen.", "有 sessions/ 了：那句換成「開 Codex」（%d ms）" % (Time.get_ticks_msec() - w0))
	# 第一個 session：從頭算（開遊戲之後才有的），task_started 就醒
	var iso := Time.get_datetime_string_from_unix_time(int(now) + 1) + ".000Z"
	var info := {"total_token_usage": {"total_tokens": 12000}, "last_token_usage": {"total_tokens": 12000}}
	_write(day.path_join("rollout-first.jsonl"), "\n".join([
		JSON.stringify({"timestamp": iso, "type": "session_meta", "payload": {"id": "first", "timestamp": iso}}),
		JSON.stringify({"timestamp": iso, "type": "event_msg", "payload": {"type": "task_started"}}),
		JSON.stringify({"timestamp": iso, "type": "event_msg", "payload": {"type": "token_count", "info": info, "rate_limits": null}})]) + "\n")
	w0 = Time.get_ticks_msec()
	while coop._count_total < 1 and Time.get_ticks_msec() - w0 < 9000:
		await process_frame
	_check(coop._awake and coop.hen.visible and coop._wait == null, "第一個 Codex session：醒來（%d ms）" % (Time.get_ticks_msec() - w0))
	_check(coop._count_total == 1 and coop.usage.state == "busy", "12000 token 從頭算 = 1 枚、Codex 在忙（%d 枚、%s）" % [coop._count_total, coop.usage.state])
	coop.queue_free()
	await process_frame
	AppConfig._demo_arg = null
