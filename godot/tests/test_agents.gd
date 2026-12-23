extends SceneTree
## 玩家選用哪幾個 AI（2026-12-04 David：第一次開先選、設定頁每家一個開關，Claude 也可以不要）headless 測試：
##   godot --headless --path godot -s res://tests/test_agents.gd
## 全部在暫存目錄：HOME／USERPROFILE、CLAUDE_CONFIG_DIR、CODEX_HOME、GROK_HOME、ANTIGRAVITY_HOME 都指到假的，存檔資料夾同 --data-dir，不碰玩家的資料夾、存檔。
## [1] Accounts.hens：哪幾隻有雞、誰住主視窗、找不到的那家給佔位的
## [2] AppConfig：新玩家要選、舊玩家不用；agents 存得回來
## [3] AgentPicker：找得到的先勾、一家都沒有就先勾「只想養寵物」（test_pet_only.gd）、一家都不勾不能開始
## [4] 真的 Main，只用 Codex：主視窗那隻跟 Codex（不開 Claude 的 SessionUsage、Claude 的硬幣不算她的），設定頁開回 Claude 再關掉，最後一隻關不掉；
##     Codex Weekly 開關（主視窗那格、旁邊那隻的細條，不用重開）；Claude 的免費重置券（2026-12-06 Boss 交接單 4.1）：只用 Codex、
##     勾了 Claude 但這台沒有 Claude → 不插；找到 Claude 才插；關掉 Claude → 券、氣泡、繞飛、「復原」都收
## [5] 真的 Main，第一次開：選完才放雞；還在選的時候不插券、選完才插
## 全部通過印 "ALL OK" 並以 0 結束；任一失敗印 FAIL 並以 1 結束。

var _fails := 0
var _tmp := ""
var _env := {}


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _init() -> void:
	_run()


func _run() -> void:
	_tmp = OS.get_user_data_dir().path_join("test_agents")
	if DirAccess.dir_exists_absolute(_tmp):
		OS.move_to_trash(_tmp)
	DirAccess.make_dir_recursive_absolute(_tmp)
	for k in ["HOME", "USERPROFILE", "CLAUDE_CONFIG_DIR", "CODEX_HOME", "GROK_HOME", "ANTIGRAVITY_HOME"]:
		_env[k] = OS.get_environment(k)
	var home := _tmp.path_join("home")
	DirAccess.make_dir_recursive_absolute(home)
	OS.set_environment("HOME", home)
	OS.set_environment("USERPROFILE", home)
	OS.set_environment("CLAUDE_CONFIG_DIR", home.path_join(".claude"))   # 一開始不存在：只用 Codex 的玩家
	OS.set_environment("CODEX_HOME", home.path_join(".codex"))
	OS.set_environment("GROK_HOME", home.path_join(".grok"))
	OS.set_environment("ANTIGRAVITY_HOME", home.path_join(".gemini/antigravity"))
	_test_hens()
	_test_config()
	_test_picker()
	await _test_main_codex_only(home)
	await _test_main_first_launch()
	for k in _env:
		if String(_env[k]) == "":
			OS.unset_environment(k)   # 本來沒設的（ANTIGRAVITY_HOME 之類）：拿掉，不要留一個空的
		else:
			OS.set_environment(k, _env[k])
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


# ---------------------------------------------------------------- [1] Accounts.hens

func _test_hens() -> void:
	print("[1] Accounts.hens")
	var cfg := AppConfig.new()
	var claude := {"id": "claude|c", "service": "claude", "dir": _tmp.path_join("hens/claude"), "letter": "A", "order": 0, "main": true, "label": "Claude"}
	var codex := {"id": "codex|x", "service": "codex", "dir": _tmp.path_join("hens/codex"), "letter": "A", "order": 0, "main": false, "label": "Codex"}
	var grok := {"id": "grok|g", "service": "grok", "dir": _tmp.path_join("hens/grok"), "letter": "A", "order": 0, "main": false, "label": "Grok"}
	var all := [claude, codex, grok]
	var ids := func(list: Array) -> Array: return list.map(func(a): return a.id)
	_check(ids.call(Accounts.hens(cfg, all)) == ["claude|c", "codex|x", "grok|g"], "沒選過：找得到的每家都有雞，Claude 住主視窗")
	cfg.agents = {"claude": false}
	_check(ids.call(Accounts.hens(cfg, all)) == ["codex|x", "grok|g"], "Claude 關掉：Codex 住主視窗")
	cfg.agents = {}
	var codex_b := {"id": "codex|y", "service": "codex", "dir": _tmp.path_join("hens/codex_b"), "letter": "B", "order": 1, "main": false, "label": "Codex B"}
	var two := Accounts.hens(cfg, [claude, codex, codex_b])
	_check(ids.call(two) == ["claude|c", "codex|x"] and two[1].label == "Codex", "兩個 Codex 帳號、沒設幾隻：一隻（A），名字就叫 Codex")
	cfg.hen_count = {"codex": 2}
	two = Accounts.hens(cfg, [claude, codex, codex_b])
	_check(ids.call(two) == ["claude|c", "codex|x", "codex|y"] and two[1].label == "Codex A" and two[2].label == "Codex B", "Codex 選 2：A、B 兩隻")
	cfg.hen_count = {"codex": 3}
	var three := Accounts.hens(cfg, [claude, codex, codex_b])
	_check(three.size() == 4 and three[3].get("placeholder", false) and three[3].label == "Codex C" and String(three[3].dir).ends_with(".codex3"),
		"選 3 但只有兩個帳號：第三隻佔位、看 ~/.codex3（%s）" % (three[3].dir if three.size() > 3 else "?"))
	_check(not codex_b.has("placeholder") and codex.label == "Codex", "回傳的是複本：原本的帳號不動")
	cfg.hen_count = {}
	var ag := {"id": "antigravity|a", "service": "antigravity", "dir": _tmp.path_join("hens/ag"), "letter": "A", "order": 0, "main": false, "label": "Antigravity"}
	_check(ids.call(Accounts.hens(cfg, all + [ag])) == ["claude|c", "codex|x", "grok|g", "antigravity|a"], "Antigravity 找得到：排最後、也有雞")
	cfg.agents = {"claude": false, "codex": false, "grok": false}
	var ag_only := Accounts.hens(cfg, all + [ag])
	_check(ids.call(ag_only) == ["antigravity|a"], "只留 Antigravity：她住主視窗")
	cfg.agents = {"codex": false, "grok": false}
	_check(ids.call(Accounts.hens(cfg, all)) == ["claude|c"], "Codex、Grok 整家關掉")
	cfg.agents = {"claude": false, "codex": true}
	var only := Accounts.hens(cfg, [claude])
	_check(only.size() == 1 and only[0].service == "codex" and only[0].get("placeholder", false), "選了 Codex 但還找不到：給一隻佔位的")
	_check(only[0].id == "codex|" + Accounts.norm(cfg.codex_home()), "佔位的 id = 之後真的找到時的 id（%s）" % only[0].id)
	cfg.agents = {"claude": false, "codex": false, "grok": false}
	_check(Accounts.hens(cfg, all).is_empty(), "全部關掉 = 一隻都沒有（Main 退回 Claude、設定頁不讓關）")
	_check(not Accounts.found([claude], "claude"), "Claude 的資料夾不在：找不到")
	DirAccess.make_dir_recursive_absolute(String(claude.dir))
	_check(Accounts.found([claude], "claude") and not Accounts.found([claude], "codex"), "資料夾在：找到了；沒有 Codex 帳號：找不到")
	_check(Accounts.services() == ["claude", "codex", "grok", "antigravity"], "正式版四家都有（Antigravity 12-06 接上）")


# ---------------------------------------------------------------- [2] AppConfig

func _test_config() -> void:
	print("[2] AppConfig")
	AppConfig._data_arg = _tmp.path_join("cfg_new")
	DirAccess.make_dir_recursive_absolute(AppConfig._data_arg)
	var c := AppConfig.load_default()
	_check(not c.agents_picked and c.agents.is_empty(), "新玩家（沒有 window.json）：還沒選")
	c.agents = {"claude": false, "codex": true}
	c.agents_picked = true
	c.save_window()
	var c2 := AppConfig.load_default()
	_check(c2.agents_picked and c2.agents == {"claude": false, "codex": true}, "存得回來：%s" % str(c2.agents))
	AppConfig._data_arg = _tmp.path_join("cfg_old")
	DirAccess.make_dir_recursive_absolute(AppConfig._data_arg)
	var f := FileAccess.open(AppConfig._data_arg.path_join("window.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"zoom": 1.0, "hens_off": {"codex|x": true}, "hen_count": {"codex": 2, "grok": 9, "nope": 2}}))
	f.close()
	var c3 := AppConfig.load_default()
	_check(c3.agents_picked and c3.agents.is_empty(), "舊玩家（window.json 沒寫）：當作選過、不跳選擇畫面；不是預設資料夾的 hens_off 不管")
	_check(c3.hen_count == {"codex": 2, "grok": 3}, "幾隻讀得回來（超過 3 當 3、不認得的家不要）：%s" % str(c3.hen_count))
	f = FileAccess.open(AppConfig._data_arg.path_join("window.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"hens_off": {"codex|" + Accounts.norm(c3.codex_home()): true}}))
	f.close()
	_check(AppConfig.load_default().agents == {"codex": false}, "舊版把預設的 Codex 那隻關掉：當作 Codex 整家不要")
	AppConfig._data_arg = null


# ---------------------------------------------------------------- [3] AgentPicker

func _test_picker() -> void:
	print("[3] AgentPicker")
	var p := AgentPicker.new()
	p.setup(["claude", "codex", "grok"], {"claude": false, "codex": true, "grok": false}, "")
	root.add_child(p)
	_check(p.choice() == {"claude": false, "codex": true, "grok": false}, "找得到的先勾（只有 Codex）")
	var info: Array = p._tiles["grok"].find_children("*", "Button", true, false).filter(func(n): return n.text == "i")
	var names: Array = p._tiles["grok"].find_children("*", "Label", true, false).map(func(n): return n.text)
	_check(info.size() == 1 and "Grok Build" in names and p._tiles["codex"].find_children("*", "Button", true, false).is_empty(),
		"選擇畫面：Grok 那張寫 Grok Build、旁邊 ⓘ；Codex 沒有")
	var got := []
	p.picked.connect(func(ch: Dictionary) -> void: got.append(ch))
	p.pick_for_test({"codex": false})
	_check(got.is_empty() and p._start.disabled, "一家都不勾：開始鈕不能按、不收")
	p.pick_for_test({"codex": true, "grok": true})
	_check(got.size() == 1 and got[0] == {"claude": false, "codex": true, "grok": true}, "按開始：發選好的")
	p.queue_free()
	var q := AgentPicker.new()
	q.setup(["claude", "codex"], {}, "")
	_check(q.choice() == {"claude": false, "codex": false, AgentPicker.PET_ONLY: true}, "一家都找不到：先勾「只想養寵物」")
	q.free()
	var r := AgentPicker.new()
	r.setup(["claude", "codex"], {"claude": true, "codex": true}, "", {"claude": false})
	_check(r.choice() == {"claude": false, "codex": true}, "選過的照選過的（--agent-picker）")
	r.free()


# ---------------------------------------------------------------- [4] 只用 Codex

static func _day_dir(home: String, unix: float) -> String:
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var d := Time.get_date_dict_from_unix_time(int(unix) + bias)
	return home.path_join("sessions/%04d/%02d/%02d" % [d.year, d.month, d.day])


static func _iso(unix: float) -> String:
	return Time.get_datetime_string_from_unix_time(int(unix)) + ".000Z"


static func _tc(total: int, last: int, limits = null) -> String:
	var info := {"total_token_usage": {"total_tokens": total}, "last_token_usage": {"total_tokens": last}}
	return JSON.stringify({"timestamp": _iso(Time.get_unix_time_from_system()), "type": "event_msg", "payload": {"type": "token_count", "info": info, "rate_limits": limits}})


## 清單（ResetFeed.parse 過的）裡一檔現在有效的全額度券：每個方案都給。
static func _offer() -> Dictionary:
	var now := Time.get_unix_time_from_system()
	return {"id": "test-full", "kind": "full", "count": 1, "starts_at": now - 3600.0, "ends_at": now + 86400.0 * 5.0, "plans": []}


static func _rl(now: float) -> Dictionary:
	return {"limit_id": "codex", "primary": {"used_percent": 55.0, "window_minutes": 300, "resets_at": int(now + 3600)},
		"secondary": {"used_percent": 12.0, "window_minutes": 10080, "resets_at": int(now + 86400 * 3)}}


static func _append(path: String, lines: Array) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f: FileAccess
	if FileAccess.file_exists(path):
		f = FileAccess.open(path, FileAccess.READ_WRITE)
		f.seek_end()
	else:
		f = FileAccess.open(path, FileAccess.WRITE)
	for l in lines:
		f.store_string(String(l) + "\n")
	f.close()


func _until(cond: Callable, sec: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while not cond.call() and Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		await process_frame
	return cond.call()


func _test_main_codex_only(home: String) -> void:
	print("[4] Main：只用 Codex")
	var now := Time.get_unix_time_from_system()
	var codex := home.path_join(".codex")
	var rollout := _day_dir(codex, now).path_join("rollout-t.jsonl")
	_append(rollout, [JSON.stringify({"timestamp": _iso(now - 60), "type": "session_meta", "payload": {"id": "t", "timestamp": _iso(now - 60)}}),
		_tc(1000, 1000, _rl(now))])
	AppConfig._data_arg = _tmp.path_join("data_codex")
	DirAccess.make_dir_recursive_absolute(AppConfig._data_arg)
	var f := FileAccess.open(AppConfig._data_arg.path_join("window.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"agents": {"claude": false, "codex": true}, "agents_picked": true}))
	f.close()
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	get_root().add_child(main)
	await _wait(0.3)
	_check(main._alt == null, "不是主場景（測試、錄影）：主視窗照舊跟 Claude")
	current_scene = main   # 真的在玩
	main.auto_order = false   # 這裡測開關每一家：順序固定照 Accounts.hens（照用量換誰住主視窗在 test_usage_order）
	main._sync_coops()
	_check(main._alt is CodexUsage and main._main_acct.service == "codex", "Claude 關掉：主視窗那隻跟 Codex")
	_check(main._session == null, "不開 Claude 的 SessionUsage（不白打端點）")
	_check(main._coops.is_empty(), "沒有別的雞（Codex 住主視窗）")
	_check(main._usage_bar.title == "Codex", "血條寫「Codex」")
	_check(main._combo.book == main._main_acct.id, "連吃記在 Codex 那本")
	var woke: bool = await _until(func(): return main._session_live, 3.0)
	_check(woke and main.hen.visible and main._session_wait == null, "讀到 Codex 的額度：起床")
	_check(is_equal_approx(main._session_pct, 55.0) and main.hen.level == main.cfg.fatness_level_for(0.55), "胖瘦跟 Codex 5h 55%%（第 %d 級）" % main.hen.level)
	_check(main._box_on(SessionUsage.WEEKLY_ALL) and main._weekly[SessionUsage.WEEKLY_ALL]["box"].visible, "兩個額度都有：底欄多 Weekly 小格（Codex Weekly 預設開）")
	_check(not main._box_on(SessionUsage.WEEKLY_FABLE), "Fable 那格不出")
	var strip_on: int = main._bar_strip()
	main._on_weekly_toggled(AppConfig.WEEKLY_CODEX, false)
	_check(not main._box_on(SessionUsage.WEEKLY_ALL) and not main._weekly[SessionUsage.WEEKLY_ALL]["box"].visible and main._bar_strip() < strip_on,
		"設定頁關掉 Codex Weekly：Weekly 小格馬上收、底部那條變矮（不用重開）")
	main._on_weekly_toggled(SessionUsage.WEEKLY_ALL, true)
	_check(not main._box_on(SessionUsage.WEEKLY_ALL), "勾 Claude 的 Weekly：跟 Codex 的雞無關")
	main._on_weekly_toggled(SessionUsage.WEEKLY_ALL, false)
	main._on_weekly_toggled(AppConfig.WEEKLY_CODEX, true)
	_check(main._box_on(SessionUsage.WEEKLY_ALL) and main._weekly[SessionUsage.WEEKLY_ALL]["box"].visible and main._bar_strip() == strip_on, "打開 Codex Weekly：回來")
	# 免費重置券是 Claude 的：只用 Codex 的玩家看不到（2026-12-06 Boss 交接單 4.1）
	if main._feed != null:
		main._feed.offers_changed.disconnect(main._on_offers)   # 不讓真的清單（下載、附的那份）蓋掉這裡造的
	main._on_offers([_offer()])
	_check(main._ticket.is_empty() and main._ticket_prop == null, "只用 Codex：Claude 的免費重置券不插")
	var before: int = main._count_total
	main._on_engine_count(5, 5)
	_check(main._count_total == before, "Claude 的硬幣不算她的")
	_append(rollout, [_tc(1000 + main.cfg.tokens_per_count * 2, main.cfg.tokens_per_count * 2, _rl(now))])
	var ate: bool = await _until(func(): return main._count_total >= before + 2, 3.0)
	_check(ate, "Codex 用了 2 枚的 token：底欄 +2（%d → %d）" % [before, main._count_total])
	var data: Dictionary = main._share_data()
	_check(data.agent == "codex" and int(data.tokens) >= main.cfg.tokens_per_count * 2, "分享卡：餵食 Codex、今天吃掉 %d" % int(data.tokens))
	main._session_label = main._bar_label(16)   # 氣泡那排（config 沒開 session % 時沒有）
	main._session_shown = -3
	main._update_session_label()
	_check(main._session_label.text.begins_with("Codex 5h"), "氣泡寫「%s」" % main._session_label.text)
	var rows: Array = main._hen_rows()
	_check(rows.map(func(r): return r.id) == ["agent:claude", "agent:codex", "agent:grok", "agent:antigravity"], "設定頁四格：%s" % str(rows.map(func(r): return r.id)))
	_check(not rows[0].on and rows[1].on and not rows[2].on, "開關：Claude 關、Codex 開、Grok 關")
	_check(rows[0].note != "" and rows[1].note == "", "找不到的那家滑過去說一聲")
	_check(rows[2].label == "Grok Build" and rows[2].tip != "" and rows[0].label == "Claude" and rows[0].tip == "",
		"Grok 那格寫 Grok Build、帶 ⓘ（2026-12-08 David：不是 X 上的 Grok）；其他家照舊")
	# 設定頁那排：每家一格勾勾（Antigravity 灰的）、勾著的旁邊「1 ▾」；Claude 關掉時只跟 Claude 有關的那幾排藏起來
	var dash := Dashboard.new()
	root.add_child(dash)
	dash.hen_rows = main._hen_rows()
	_check(dash._hen_btns.size() == 4 and not dash._hen_on["agent:claude"] and dash._hen_on["agent:codex"], "設定頁四格都能勾，勾勾照現在的雞")
	var has_i := func(id: String) -> bool: return dash._hen_btns[id].get_parent().get_children().any(func(n): return n is Button and n.text == "i")
	_check(has_i.call("agent:grok") and not has_i.call("agent:codex"), "設定頁：Grok Build 旁邊有 ⓘ，Codex 沒有")
	_check(rows.size() == 4 and not rows[3].get("soon", false) and rows[3].label == "Antigravity" and not rows[3].on and rows[3].note != "",
		"第四格 Antigravity：能勾（不再是「快來了」），這台沒找到、沒勾")
	_check(dash._count_btns["agent:codex"].visible and not dash._count_btns["agent:grok"].visible and dash._count_btns["agent:codex"].text == "1",
		"勾著的那家旁邊才有「1 ▾」，預設 1")
	var counts := []
	dash.hen_count_changed.connect(func(sv, n): counts.append([sv, n]))
	dash._open_count_menu(dash._count_btns["agent:codex"], "agent:codex")
	var menu_list: VBoxContainer = dash._count_menu.get_child(0).get_child(0)
	menu_list.get_child(1).pressed.emit()
	_check(counts == [["codex", 2]] and dash._count_menu == null and dash._count_btns["agent:codex"].text == "2", "選 2：發 hen_count_changed、收起來")
	dash.set_claude_on(false)
	_check(dash._claude_rows.size() == 3 and dash._claude_rows.all(func(m): return not m.visible), "Claude 關掉：Weekly、Fable、重置券那幾排藏起來（open-source edition v0.3.1: no auto-continue row）")
	_check(not dash._alert_title.text.contains("Claude"), "叫一聲那排拿掉 Claude")
	dash.set_claude_on(true)
	_check(dash._claude_rows.all(func(m): return m.visible), "Claude 開著：那幾排回來")
	var got := []
	dash.hen_toggled.connect(func(id, on): got.append([id, on]))
	dash._hen_btns["agent:grok"].pressed.emit()
	_check(got == [["agent:grok", true]] and dash._hen_on["agent:grok"], "點 Grok 那格：勾起來、發 hen_toggled")
	dash.queue_free()
	# Codex 選 2：這台只有一個 Codex 帳號，第二隻先佔位、在旁邊自己一個視窗
	main._on_hen_count("codex", 2)
	_check(main.cfg.hen_count == {"codex": 2} and main._alt is CodexUsage and main._coops.size() == 1 and main._coops[0].account.get("placeholder", false),
		"Codex 兩隻：主視窗 Codex A、旁邊 Codex B 佔位")
	_check(main._usage_bar.title == "Codex A", "主視窗血條寫「Codex A」（%s）" % main._usage_bar.title)
	main._on_hen_count("codex", 1)
	_check(main._coops.is_empty(), "改回 1：旁邊那隻收掉")

	# 設定頁打開 Claude：Claude 搬回主視窗、Codex 去旁邊
	main._on_hen_toggled("agent:claude", true)
	_check(main._alt == null and main._main_acct.get("main", false), "打開 Claude：主視窗跟回 Claude")
	_check(main._coops.size() == 1 and main._coops[0].account.service == "codex", "Codex 去旁邊自己一個視窗")
	_check(main._session_wait != null and not main.hen.visible, "主視窗那隻蓋被子等 Claude 的第一筆")
	_check(main._count_total == 0 and not main._session_live, "Codex 的 % 跟硬幣數忘掉")
	_check(main._session != null or not (main.cfg.session_usage or main.cfg.any_weekly()), "Claude 的 SessionUsage 開回來")
	# Codex 去旁邊了：設定頁的 Codex Weekly 開關照樣管她的細條（CoopHen.apply_weekly_setting）
	var coop: CoopHen = main._coops[0]
	var met: bool = await _until(func(): return coop._meter, 3.0)
	_check(met and coop._weekly_bar.visible, "旁邊那隻 Codex 讀到兩個額度：Weekly 細條")
	main._on_weekly_toggled(AppConfig.WEEKLY_CODEX, false)
	_check(not coop._weekly_bar.visible, "設定頁關掉 Codex Weekly：旁邊那隻的細條馬上收")
	main._on_weekly_toggled(AppConfig.WEEKLY_CODEX, true)
	_check(coop._weekly_bar.visible, "打開：回來")
	# 免費重置券：Claude 搬回主視窗了，可是這台電腦沒有 Claude（沒有 ~/.claude、~/.claude.json，還沒讀到方案、session %）→ 照樣不插
	main._on_offers([_offer()])
	_check(not main._claude_on_machine() and main._ticket.is_empty(), "勾了 Claude 但這台電腦還沒有 Claude：清單的券不插")
	main._plan = "max"
	_check(main._claude_on_machine(), "讀到 Claude 的方案 = 有 Claude")
	main._plan = ""
	DirAccess.make_dir_recursive_absolute(home.path_join(".claude"))   # 裝了 Claude Code（CLAUDE_CONFIG_DIR）
	main._refresh_ticket()
	_check(main._claude_on_machine() and not main._ticket.is_empty() and main._ticket_prop != null, "找到 Claude 的資料夾：清單的券照常插")
	var flying: bool = main._fly_ticket_around()
	main._toggle_ticket_tip()
	_check(main._ticket_tip != null and main._ticket_tip.visible, "點券：氣泡開著（%s）" % ("券正在繞她飛" if flying else "她不在窩裡，沒飛"))
	# 再關掉 Claude、再關 Codex：最後一隻關不掉
	main._on_hen_toggled("agent:claude", false)
	_check(main._alt is CodexUsage and main._coops.is_empty(), "關掉 Claude：又跟 Codex")
	_check(main._ticket.is_empty() and main._ticket_prop == null and main._ticket_fly_tw == null and (main._ticket_tip == null or not main._ticket_tip.visible),
		"關掉 Claude：窩裡的券、氣泡、繞飛都收乾淨")
	main._on_hen_toggled("agent:claude", true)
	_check(main._alt == null and not main._ticket.is_empty(), "再打開 Claude：券回來")
	main._show_undo_note()
	_check(main._undo_note != null and main._undo_note.visible, "「已標記用掉 · 復原」開著")
	main._on_hen_toggled("agent:claude", false)
	_check(main._alt is CodexUsage and main._ticket.is_empty() and (main._undo_note == null or not main._undo_note.visible) and main._last_used.is_empty(), "關掉 Claude：「復原」也收掉")
	main._on_hen_toggled("agent:codex", false)
	_check(main.cfg.agents.get("codex") == true and main._alt is CodexUsage, "最後一隻關不掉（照舊跟 Codex）")
	var saved = PyCompat.read_json(AppConfig._data_arg.path_join("window.json"))
	_check(saved is Dictionary and saved.get("agents", {}) == {"claude": false, "codex": true}, "寫進 window.json：%s" % str(saved.get("agents") if saved is Dictionary else null))
	main.engine.stop()
	current_scene = null
	main.queue_free()
	await process_frame
	AppConfig._data_arg = null


# ---------------------------------------------------------------- [5] 第一次開

func _test_main_first_launch() -> void:
	print("[5] Main：第一次開")
	AppConfig._data_arg = _tmp.path_join("data_new")
	DirAccess.make_dir_recursive_absolute(AppConfig._data_arg)
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	get_root().add_child(main)
	await _wait(0.3)
	_check(not main.cfg.agents_picked, "新玩家：還沒選")
	current_scene = main
	main._picking = true
	main._sync_coops()
	main._open_picker(0)
	_check(main._picker != null and main._picker.visible, "選擇畫面開著")
	_check(main._coops.is_empty(), "選完之前不放別的雞")
	if main._feed != null:
		main._feed.offers_changed.disconnect(main._on_offers)
	main._on_offers([_offer()])
	_check(main._claude_on_machine() and main._ticket.is_empty() and main._ticket_prop == null, "還在選用哪幾個 AI：這台有 Claude 也先不插券")
	_check(main._picker.choice().get("codex") == true, "這台電腦有 Codex：先勾好（%s）" % str(main._picker.choice()))
	_check(main._picker._tiles.has("antigravity") and main._picker.choice().get("antigravity") == false, "選擇畫面有 Antigravity 那張卡（這台沒找到：沒勾）")
	main._picker.pick_for_test({"claude": true, "codex": true, "grok": false})
	await process_frame
	_check(main._picking and main._picker == null and main._starter != null and main._coops.is_empty(), "選完 AI：換「挑一隻夥伴」那一步（StarterPicker，2026-12-13），雞還不放")
	main._starter.pick_for_test("")   # 預設母雞
	await process_frame
	_check(not main._picking and main._picker == null and main._starter == null, "選完：選擇畫面收掉")
	_check(main.cfg.agents_picked and main.cfg.agents == {"claude": true, "codex": true, "grok": false, "antigravity": false}, "存進設定：%s" % str(main.cfg.agents))
	_check(main._alt == null and main._coops.size() == 1 and main._coops[0].account.service == "codex", "Claude 住主視窗、Codex 在旁邊")
	_check(not main._ticket.is_empty() and main._ticket_prop != null, "選完、有 Claude：券插回窩裡")
	var saved = PyCompat.read_json(AppConfig._data_arg.path_join("window.json"))
	_check(saved is Dictionary and saved.get("agents_picked") == true and saved.get("starter_picked") == true, "window.json：選過了（下次不跳）")
	main.engine.stop()
	current_scene = null
	main.queue_free()
	await process_frame
	AppConfig._data_arg = null
