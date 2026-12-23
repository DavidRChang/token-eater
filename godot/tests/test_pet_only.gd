extends SceneTree
## Pet-Only Mode ("I haven't installed an AI agent yet, I just want a cute pet"), headless:
##   godot --headless --path godot -s res://tests/test_pet_only.gd
## Everything lives in a temporary folder: HOME and every agent folder point into it, the save folder is --data-dir.
## [1] AgentPicker: the fifth card only when no agent was found; ticked = the agent cards are unticked and locked
## [2] AppConfig: pet_only is kept in window.json; an old file without it = off
## [3] the real Main, first launch on a computer without agents: nothing is read, nothing asks for an agent, clicks feed her
## [4] growing by clicks: Lv1..Lv4, deflate at 100%
## [5] the next launch, then back to an AI agent in Settings
## Prints "ALL OK" and exits 0 when everything passes, else FAIL lines and exit 1.

const DailyBurn := preload("res://scripts/DailyBurn.gd")
const ShareCard := preload("res://scripts/ShareCard.gd")
const COIN := 10000

var _fails := 0
var _tmp := ""
var _home := ""


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _init() -> void:
	_run()


func _run() -> void:
	_tmp = OS.get_user_data_dir().path_join("test_pet_only")
	if DirAccess.dir_exists_absolute(_tmp):
		OS.move_to_trash(_tmp)
	_home = _tmp.path_join("home")
	DirAccess.make_dir_recursive_absolute(_home)
	var env := {}
	for k: String in ["HOME", "USERPROFILE", "CLAUDE_CONFIG_DIR", "CODEX_HOME", "GROK_HOME", "ANTIGRAVITY_HOME"]:
		env[k] = OS.get_environment(k)
		OS.unset_environment(k)
	OS.set_environment("HOME", _home)
	OS.set_environment("USERPROFILE", _home)
	Lang.apply("en")
	_test_picker()
	_test_config()
	var main := await _test_first_launch()
	await _test_growth(main)
	await _test_back_to_agents(main)
	for k: String in env:
		if env[k] == "":
			OS.unset_environment(k)
		else:
			OS.set_environment(k, env[k])
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


# ---------------------------------------------------------------- [1] the picker

func _test_picker() -> void:
	print("[1] AgentPicker")
	var all := ["claude", "codex", "grok", "antigravity"]
	var pet := AgentPicker.PET_ONLY
	var p := AgentPicker.new()
	p.setup(all, {}, "")
	root.add_child(p)
	var locked := func() -> Array: return all.filter(func(s: String) -> bool: return p._tiles[s].disabled)
	_check(p._tiles.keys() == all + [pet], "no agent on this computer: a fifth card under the four agents")
	_check(p.choice() == {"claude": false, "codex": false, "grok": false, "antigravity": false, pet: true}, "it is ticked from the start, the agents are not")
	_check(locked.call() == all and not p._tiles[pet].disabled and not p._start.disabled, "the four agent cards are locked, Start works")
	p._tiles[pet].pressed.emit()
	_check(locked.call() == [] and p.choice()[pet] == false, "unticked: the agent cards are unlocked")
	_check(p._start.disabled, "nothing ticked: Start is off")
	p._tiles["codex"].pressed.emit()
	_check(p.choice()["codex"] and not p._start.disabled, "an agent can be ticked now")
	p._tiles[pet].pressed.emit()
	_check(p.choice() == {"claude": false, "codex": false, "grok": false, "antigravity": false, pet: true} and locked.call() == all, "ticked again: the agent is unticked and locked")
	var got := []
	p.picked.connect(func(c: Dictionary) -> void: got.append(c))
	p._finish()
	_check(got.size() == 1 and got[0][pet] and not got[0]["claude"], "Start reports Pet-Only")
	p.free()

	var q := AgentPicker.new()
	q.setup(all, {"codex": true}, "")
	_check(not q._tiles.has(pet) and q.choice() == {"claude": false, "codex": true, "grok": false, "antigravity": false}, "an agent was found: no fifth card")
	q.free()
	q = AgentPicker.new()
	q.setup(["claude"], {}, "", {}, false)
	_check(q.choice() == {"claude": true}, "Strict Privacy Mode (it does not look for agents): no fifth card, Claude Code is ticked as before")
	q.free()

	var text := "我還沒裝 AI agent，只想養一隻可愛的寵物"
	_check(Lang.t(text) == "I haven't installed an AI agent yet, I just want a cute pet", "English text")
	for lang: String in ["en", "ja", "ko"]:
		Lang.apply(lang)
		var missing := [text, "挑一隻夥伴", "勾一個 AI agent 就離開純寵物模式", "我"].filter(func(s: String) -> bool: return Lang.t(s) == s)
		_check(missing.is_empty(), "%s: translated %s" % [lang, missing])
	Lang.apply("en")


# ---------------------------------------------------------------- [2] window.json

func _test_config() -> void:
	print("[2] window.json")
	AppConfig._data_arg = _tmp.path_join("data_cfg")
	DirAccess.make_dir_recursive_absolute(AppConfig._data_arg)
	var path: String = AppConfig._data_arg.path_join("window.json")
	PyCompat.write_json_atomic(path, {"agents_picked": true})
	var c := AppConfig.load_default()
	_check(not c.pet_only and c.reads_agents(), "a file from before this mode: off")
	c.pet_only = true
	c.save_window()
	c = AppConfig.load_default()
	_check(c.pet_only and not c.reads_agents(), "saved and read back")
	c.pet_only = false
	c.save_window()
	_check(not AppConfig.load_default().pet_only, "switched off again")
	PyCompat.write_json_atomic(path, {"pet_only": "yes"})
	_check(not AppConfig.load_default().pet_only, "a damaged value = off")


# ---------------------------------------------------------------- [3] first launch

func _new_main() -> Node:
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	get_root().add_child(main)
	await _wait(0.3)
	current_scene = main   # only after its _ready: it must not claim the one-copy port or call a Token Eater that is running
	return main


## A finger on the pet and off again, through Main's own press / release.
func _click(main: Node) -> void:
	main._on_press(main.world.transform * main.hen.hit_rect().get_center())
	main._on_release()


## Claude Code and Codex get installed and used while the game runs. Claude is working on something.
func _install_agents() -> void:
	var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
	DirAccess.make_dir_recursive_absolute(_home.path_join(".claude/sessions"))
	var st := FileAccess.open(_home.path_join(".claude/sessions/4242.json"), FileAccess.WRITE)
	st.store_string(JSON.stringify({"pid": 4242, "sessionId": "s1", "status": "waiting", "statusUpdatedAt": now_ms, "cwd": "/work"}))
	st.close()
	var log := _home.path_join(".claude/projects/demo/s1.jsonl")
	DirAccess.make_dir_recursive_absolute(log.get_base_dir())
	DirAccess.make_dir_recursive_absolute(_home.path_join(".codex/sessions"))
	var f := FileAccess.open(log, FileAccess.WRITE)
	f.store_line(JSON.stringify({"type": "assistant", "timestamp": Time.get_datetime_string_from_unix_time(int(Time.get_unix_time_from_system())) + ".000Z", "sessionId": "s1",
		"requestId": "r1", "message": {"id": "m1", "model": "claude-test", "usage": {"input_tokens": 50000, "output_tokens": 0}}}))
	f.close()


func _test_first_launch() -> Node:
	print("[3] Main: first launch without any agent")
	AppConfig._data_arg = _tmp.path_join("data")
	DirAccess.make_dir_recursive_absolute(AppConfig._data_arg)
	var main := await _new_main()
	main._picking = true
	main._open_picker(0)
	_check(main._picker.choice().get(AgentPicker.PET_ONLY) == true, "the picker suggests Pet-Only")
	main._picker._finish()   # the player only presses Start
	await process_frame
	_check(main._starter != null and main._starter._title.text == "Choose your pet", "the starter pet window names no agent")
	main._starter.pick_for_test("")
	await process_frame
	var engine: TokenEngine = main.engine
	_check(main.cfg.pet_only and engine.pet_only and not main._picking, "Pet-Only Mode is on")
	_check(PyCompat.read_json(AppConfig._data_arg.path_join("window.json")).get("pet_only") == true, "saved in window.json")
	_check(engine.watcher == null and engine.claude == null and engine.wsl == null and engine.otel == null, "no log watcher, no status files, no WSL, no OpenTelemetry")
	_check(main._session == null and main._auto.claude == null and main._coops.is_empty(), "no usage requests, no other pets")
	_check(main._session_wait == null and main._wait_label == null and main._bed == null and main.hen.visible, "she is awake: no \"install / open an agent\" hint")
	_check(main._hen_rows().all(func(r: Dictionary) -> bool: return not r.on and r.get("note", "") != "這台電腦還沒找到"), "Settings: no agent ticked, none reported missing")

	engine.cfg.rescan_interval_sec = 0.2   # a log watcher would find the new files at once
	_install_agents()
	main._refresh_accounts()
	await _wait(2.5)
	_check(engine.current_count() == 0 and engine.state.lifetime_raw_tokens == 0 and main.hen.claude_state() == "idle", "new Claude Code logs and status files are not read")
	_check(main._accounts.size() == 1 and main._coops.is_empty(), "the agent folders are not listed")

	_click(main)
	_check(engine.current_count() == 1 and engine.state.cycle_tokens == COIN * PyCompat.SCALE, "one click: +10,000 tokens, count +1")
	_check(DailyBurn.today(TokenEngine.PET_BOOK) == COIN and DailyBurn.today("claude") == 0, "eaten today: in her own book, not in Claude's")
	for i in 4:
		await _wait(0.12)
		_click(main)
	await _wait(0.1)
	_check(engine.current_count() == 5 and not main.hen.dancing(), "five quick clicks: five coins, no double-click dance")
	var best := 0
	for i in 200:   # she eats about one coin a second
		if main.hen.queue.is_empty() and best > 0:
			break
		best = maxi(best, main._combo.count if main._combo.showing() else 0)
		await _wait(0.05)
	_check(best >= 3, "she eats them as a combo (x%d)" % best)
	_check(main._usage_bar.custom_text == UsageBar.format_tokens_short(5 * COIN), "the bar shows what she ate (%s)" % main._usage_bar.custom_text)
	var at: Vector2 = main.world.transform * main.hen.hit_rect().get_center()
	main._on_press(at)
	main._dragging = true
	main._on_release()
	main._dragging = false
	_check(engine.current_count() == 5, "dragging her is not a click")
	_check(main._share_data().agent == TokenEngine.PET_BOOK and ShareCard.agent_of(main._share_data()).name == "我", "the share card says she is fed by you")
	return main


# ---------------------------------------------------------------- [4] growth

func _test_growth(main: Node) -> void:
	print("[4] growing by clicks")
	var engine: TokenEngine = main.engine
	var per: int = TokenEngine.PET_DEFLATE_COUNTS
	var levels := {}
	var popped := []
	engine.fatness.connect(func(level: int, _p: float) -> void: levels[level] = engine.current_count())
	engine.deflate.connect(func(_n: int) -> void: popped.append(engine.current_count()))
	engine._quiet = true   # not a line in the log for each of the 100 coins
	while engine.current_count() < per - 1 and popped.is_empty():
		engine.feed_coin()
	_check(levels == {2: 25, 3: 50, 4: 75}, "Lv2, Lv3 and Lv4 at 25 / 50 / 75 clicks (got %s)" % [levels])
	_check(popped.is_empty() and engine.fatness_level(engine.state.cycle_tokens)[0] == 4, "%d coins: Lv4, not full yet" % (per - 1))
	engine.feed_coin()
	_check(popped.size() == 1 and engine.current_count() == 0 and engine.fatness_level(engine.state.cycle_tokens)[0] == 1, "coin %d: 100%%, she deflates to Lv1" % per)
	engine._quiet = false
	engine.feed_coin()   # clicked before she has deflated on screen
	main._on_deflated()
	_check(main._count_total == 1, "a coin clicked meanwhile counts for the new round")
	main._count_total = per
	main._show_count(0)
	_check(main._usage_bar.custom_text == UsageBar.format_tokens_short(0), "a full round: the bar starts over, no \"quota used up\" alarm")
	main._count_total = engine.current_count()


# ---------------------------------------------------------------- [5] back to AI agents

func _test_back_to_agents(main: Node) -> void:
	print("[5] the next launch, back to an agent")
	main.engine._quiet = true
	while main.engine.current_count() < 30:
		main.engine.feed_coin()
	main.engine.stop()
	main.free()
	await process_frame
	main = await _new_main()
	var engine: TokenEngine = main.engine
	_check(main.cfg.pet_only and engine.watcher == null and engine.claude == null and main._picker == null, "started in Pet-Only Mode, the picker does not come back")
	_check(engine.current_count() == 30 and main.hen.level == 2 and main._session_wait == null and main.hen.visible, "her coins and Lv2 size are kept, she is awake")
	main._on_hen_toggled("agent:claude", true)
	await process_frame
	_check(not main.cfg.pet_only and not engine.pet_only and main.cfg.agents.get("claude") == true, "ticking Claude Code in Settings leaves Pet-Only Mode")
	_check(engine.watcher != null and engine.claude != null and engine.current_count() == 30, "Claude Code's logs and status are read again, the count carries on")
	_check(main.hen.level == engine.fatness_level(engine.state.cycle_tokens)[0], "her size matches Claude's scale (Lv%d)" % main.hen.level)
	_check(main.hen.claude_state() == "waiting", "a Claude session that is waiting for you shows at once (%s)" % main.hen.claude_state())
	_check(main._session != null and main._wake_kind != "", "Claude's usage is asked for again")
	_check(not PyCompat.read_json(AppConfig._data_arg.path_join("window.json")).get("pet_only", false), "saved")
	_check(main._hen_rows().filter(func(r: Dictionary) -> bool: return r.on).map(func(r: Dictionary) -> String: return r.id) == ["agent:claude"], "Settings: Claude Code is ticked")
	engine.feed_coin()
	main._end_session_wait()
	_click(main)
	_check(engine.current_count() == 30, "a click pets her again, it does not feed her")

	main.cfg.agents["claude"] = false
	main._set_pet_only(true)
	main._wake_kind = ""
	main._on_hen_toggled("agent:codex", true)
	await process_frame
	_check(main._alt != null and String(main._main_acct.service) == "codex" and main._session == null and main._wake_kind == "", "ticking Codex instead: she follows Codex, Claude's login is not looked for")
	main.engine.stop()
	main.free()
