extends SceneTree
## Open-source edition guard rails, headless, everything in a temp folder:
##   [1] free roster only (Hen + Capybara, Mini Dragon, Corgi); no paid pet art, homes or thumbnails; prizes.json clean
##   [2] no Steam / telemetry / A-B / remote feed; own user-data folder + single-copy port; plain export presets
##   [3] --strict-privacy / --otel-port= pass a shipped build's filter; config.json keys; port clamp
##   [4] Strict Privacy Mode end to end: a real Main against a fake HOME full of Claude / Codex / Grok / Antigravity
##       data. Nothing there is read (no watcher, status, WSL, usage endpoint, accounts scan, tickets, jump; a fresh
##       transcript line and a "waiting" session change nothing). Tokens arrive only through local OTel.
##   [5] Default mode never opens the OTel port.
##   [6] v0.3.1 dogfood fixes: start-up baselines off the main thread (Antigravity, Codex), quick quota retries, the
##       starter picker's "Waking up" state, no auto-continue anywhere, "Number of agents", version in the presets.
##   [7] Pet packs: pet.json incompatible_accessories / personality / color / license (good and bad values), HenLook and
##       PetBond honour them, rig front layers in a custom pack, a multi-pet bundle zip imported in one call (all or
##       nothing, folder limits, size cap, path checks).
##   godot --headless --path godot -s res://tests/test_oss_roster.gd

const WinPassthrough := preload("res://scripts/WinPassthrough.gd")   # not a class_name
const FREE_CHARS := ["char_capybara", "char_corgi", "char_dragon"]
const PAID_DIRS := ["axolotl", "bot", "bunny", "duck", "eggtart", "ian_hen", "inkbox", "pony", "sheep"]
const PAID_HOMES := ["bubble_bowl", "charging_pad", "clover", "eggtart_basket", "meadow", "oats", "pond", "tidepool"]
const SID := "0b7c1f6e-2a8d-4c3b-9e51-7a2f3d4c5b6a"
const OTEL_PORT := 14329
const ENV_KEYS := ["HOME", "USERPROFILE", "CLAUDE_CONFIG_DIR", "CODEX_HOME", "GROK_HOME", "ANTIGRAVITY_HOME"]

var _fails := 0
var _tmp := ""
var _env := {}


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok " + msg)
	else:
		_fails += 1
		print("FAIL " + msg)


func _initialize() -> void:
	_tmp = OS.get_user_data_dir().path_join("test_oss_roster")
	_rm(_tmp)
	DirAccess.make_dir_recursive_absolute(_tmp)
	_run.call_deferred()


func _run() -> void:
	_test_roster()
	_test_no_steam()
	_test_flags()
	await _test_strict_runtime()
	await _test_default_no_otel()
	await _test_v031()
	_test_pet_packs()
	AppConfig.test_overrides = {}
	AppConfig._data_arg = null
	_restore_env()
	_rm(_tmp)
	if _fails == 0:
		print("ALL OK")
		quit(0)
	else:
		print("%d FAIL" % _fails)
		quit(1)


# ---------------------------------------------------------------- helpers

func _rm(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	for d in DirAccess.get_directories_at(path):
		_rm(path.path_join(d))
	DirAccess.remove_absolute(path)


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _append(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.READ_WRITE)
	f.seek_end()
	f.store_string(text)
	f.close()


func _assistant_line(msg_id: String, tokens: int) -> String:
	return JSON.stringify({"type": "assistant", "sessionId": SID, "requestId": "req-" + msg_id,
		"timestamp": Time.get_datetime_string_from_system(true) + ".000Z",
		"message": {"id": msg_id, "model": "claude-test", "usage": {"input_tokens": tokens, "output_tokens": tokens,
			"cache_creation_input_tokens": 0, "cache_read_input_tokens": 0}}}) + "\n"


func _wait(sec: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		await process_frame


func _set_env(home: String) -> void:
	for k in ENV_KEYS:
		_env[k] = OS.get_environment(k)
	OS.set_environment("HOME", home)
	OS.set_environment("USERPROFILE", home)
	OS.set_environment("CLAUDE_CONFIG_DIR", home.path_join(".claude"))
	OS.set_environment("CODEX_HOME", home.path_join(".codex"))
	OS.set_environment("GROK_HOME", home.path_join(".grok"))
	OS.set_environment("ANTIGRAVITY_HOME", home.path_join(".gemini/antigravity"))


func _restore_env() -> void:
	for k in _env:
		if String(_env[k]) == "":
			OS.unset_environment(k)
		else:
			OS.set_environment(k, String(_env[k]))
	_env.clear()


## Every file under root: path -> [size, modified time]. Strict mode must leave the fake home exactly as it was.
func _snapshot(root: String) -> Dictionary:
	var out := {}
	var dir := DirAccess.open(root)
	dir.include_hidden = true   # Linux / macOS: .claude is a hidden folder
	for f in dir.get_files():
		var p := root.path_join(f)
		out[p] = [FileAccess.get_file_as_bytes(p).size(), FileAccess.get_modified_time(p)]
	for d in dir.get_directories():
		out.merge(_snapshot(root.path_join(d)))
	return out


# ---------------------------------------------------------------- [1] roster

func _test_roster() -> void:
	print("[1] free roster only")
	var prizes := PrizeTable.new(AppConfig.repo_root().path_join("prizes.json"))
	_check(prizes.valid, "prizes.json loads (%s)" % prizes.error)
	var chars := []
	for id in prizes.by_id:
		if String(id).begins_with("char_"):
			chars.append(String(id))
	chars.sort()
	_check(chars == FREE_CHARS, "pets in the catalog = Capybara, Corgi, Mini Dragon (+ the built-in Hen): %s" % [chars])
	var raw := FileAccess.get_file_as_string(AppConfig.repo_root().path_join("prizes.json"))
	for d in PAID_DIRS:
		_check(not DirAccess.dir_exists_absolute("res://assets/sprites/characters/" + d), "no paid pet art: characters/%s" % d)
		_check(not FileAccess.file_exists("res://assets/sprites/accessories/char_%s.png" % d), "no paid pet thumbnail: char_%s.png" % d)
		_check(not raw.contains("\"char_%s\"" % d) and not raw.contains("\"%s\":" % d), "prizes.json never names %s" % d)
	for h in PAID_HOMES:
		_check(not DirAccess.dir_exists_absolute("res://assets/sprites/homes/" + h), "no paid home: homes/%s" % h)
	_check(not DirAccess.dir_exists_absolute("res://addons/godotsteam") and not DirAccess.dir_exists_absolute("res://bundle"), "no GodotSteam addon, no bundle/ (save key) in the repo")


# ---------------------------------------------------------------- [2] no Steam / telemetry / feed

func _test_no_steam() -> void:
	print("[2] no Steam, telemetry or remote feed")
	Telemetry.record_milestone(Telemetry.EGGS_OPENED)
	Telemetry.record_active_agent("claude")
	_check(Telemetry.api() == null and not Telemetry.active() and not Telemetry.has_pending(), "Telemetry is a no-op stub")
	_check(Telemetry.flush(true) == false and Telemetry.all_stats().is_empty(), "Telemetry.flush sends nothing")
	_check(AbTest.variant(AbTest.EXP_WISHLIST_CTA, "anyone", {}) == "A" and AbTest.user_key(null, "seed") == "local", "AbTest: everyone is A, no bucketing")
	_check(ResetFeed.URL == "", "ResetFeed has no download URL")
	var src := FileAccess.get_file_as_string("res://scripts/ResetFeed.gd")
	_check(not src.contains("web.app") and not src.contains("https://") and not src.contains("http://"), "ResetFeed.gd names no server")
	_check(not AppConfig.demo() and not Wishlist.shown() and not SteamItems.relaunch_through_steam(), "no demo split, no wishlist banner, no Steam relaunch")
	var c := AppConfig.new()
	_check(not c.use_steam() and not c.steam_wanted(), "never asks for Steamworks")
	_check(not SaveSeal.enabled(), "no save key: plain local saves")
	_check(String(ProjectSettings.get_setting("application/config/custom_user_dir_name")) == "Token Eater Open", "own user-data folder: Token Eater Open (never the Steam build's)")
	_check(SingleCopy.PORT == 47231, "own single-copy port (47231, the Steam build uses 47213)")
	var presets := FileAccess.get_file_as_string("res://export_presets.cfg")
	_check(presets != "" and not presets.contains("encrypt_pck=true") and not presets.contains("encrypt_directory=true"), "export presets: no PCK encryption (vanilla templates)")
	_check(not presets.contains("build/steam") and presets.contains("build/oss"), "export presets: output in build/oss")
	var ps1 := AppConfig.repo_root().path_join("tools/win_passthrough.ps1")
	_check(FileAccess.file_exists(ps1) and WinPassthrough._script_path(AppConfig.repo_root()) != "", "tools/win_passthrough.ps1 ships with the repo")
	_check(WinPassthrough._script_path(_tmp.path_join("nowhere")) == "", "missing helper -> \"\" (warn and run without click-through)")


# ---------------------------------------------------------------- [3] flags + config

func _test_flags() -> void:
	print("[3] --strict-privacy / --otel-port=")
	_check(AppConfig._player_arg("--strict-privacy") and AppConfig._player_arg("--otel-port=5000"), "both are player flags (allowed in shipped builds)")
	var shipped := AppConfig.filter_args(["--strict-privacy", "--otel-port=5000", "--events=x.jsonl", "--reset", "--lang=en"], true)
	_check(Array(shipped) == ["--strict-privacy", "--otel-port=5000", "--lang=en"], "shipped filter keeps them, drops dev flags (%s)" % [shipped])
	var c := AppConfig.new()
	AppConfig.apply_args(c, PackedStringArray(["--strict-privacy", "--otel-port=80"]), AppConfig.repo_root())
	_check(c.strict_privacy and c.otel_port == 1024, "--strict-privacy on; --otel-port=80 -> 1024")
	AppConfig.apply_args(c, PackedStringArray(["--otel-port=99999"]), AppConfig.repo_root())
	_check(c.otel_port == 65535, "--otel-port=99999 -> 65535")
	var d := AppConfig.new()
	AppConfig._apply_privacy_config(d, {"strict_privacy": true, "otel_port": 5555.0})
	_check(d.strict_privacy and d.otel_port == 5555, "config.json strict_privacy / otel_port are read")
	var e := AppConfig.new()
	AppConfig._apply_privacy_config(e, {"strict_privacy": "yes", "otel_port": "x"})
	_check(not e.strict_privacy and e.otel_port == 4318, "wrong types in config.json are ignored")
	var cfg = PyCompat.read_json(AppConfig.repo_root().path_join("config.json"))
	_check(cfg is Dictionary and cfg.get("strict_privacy") == false and int(cfg.get("otel_port", 0)) == 4318, "config.json ships strict_privacy=false, otel_port=4318")
	AppConfig.test_overrides = {"strict_privacy": true}
	var s := AppConfig.load_default()
	_check(s.strict_privacy and not s.session_usage and not s.auto_continue, "strict: no session %% (usage endpoint) and no auto-continue")
	AppConfig.test_overrides = {}


# ---------------------------------------------------------------- [4] strict runtime

func _test_strict_runtime() -> void:
	print("[4] Strict Privacy Mode: real Main, fake home full of agent data")
	var home := _tmp.path_join("home")
	var claude := home.path_join(".claude")
	var log := claude.path_join("projects/C--work").path_join(SID + ".jsonl")
	var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
	_write(log, _assistant_line("msg-0", 50000))
	_write(claude.path_join("sessions/4242.json"), JSON.stringify({"pid": 4242, "sessionId": SID, "status": "waiting", "statusUpdatedAt": now_ms, "cwd": "C:/work"}))
	_write(claude.path_join(".credentials.json"), JSON.stringify({"claudeAiOauth": {"accessToken": "fake-token", "expiresAt": now_ms + 3600000}}))
	_write(home.path_join(".claude.json"), JSON.stringify({"oauthAccount": {"emailAddress": "nobody@example.com"}}))
	_write(home.path_join(".claude2/projects/p/" + SID + ".jsonl"), _assistant_line("msg-x", 7000))
	_write(home.path_join(".codex/sessions/2026/12/20/rollout.jsonl"), "{}\n")
	_write(home.path_join(".grok/sessions/s.json"), "{}")
	_write(home.path_join(".gemini/antigravity/conversations/c.pb"), "x")
	_set_env(home)
	var data := _tmp.path_join("data_strict")
	DirAccess.make_dir_recursive_absolute(data)
	_write(data.path_join("window.json"), JSON.stringify({"agents": {"claude": true, "codex": true, "grok": true, "antigravity": true},
		"agents_picked": true, "starter_picked": true, "auto_continue": true}))
	AppConfig._data_arg = data
	AppConfig.test_overrides = {"strict_privacy": true, "otel_port": OTEL_PORT}
	var before := _snapshot(home)

	var main: Node = load("res://scenes/Main.tscn").instantiate()
	get_root().add_child(main)
	await _wait(0.5)
	var engine: TokenEngine = main.engine
	var start_raw: int = engine.state.lifetime_raw_tokens
	_check(main.cfg.strict_privacy and engine.strict_privacy, "Main + engine are in Strict Privacy Mode")
	_check(engine.watcher == null and engine.claude == null and engine.wsl == null, "no UsageWatcher, ClaudeStatus or WSL")
	_check(engine.otel != null and engine.otel.listening and engine.otel.port == OTEL_PORT, "OtelReceiver listening on 127.0.0.1:%d" % OTEL_PORT)
	_check(main._session == null, "no SessionUsage (no credentials read, no Anthropic request)")
	_check(main._feed == null, "no ResetFeed")
	_check(main._alt == null and main._coops.is_empty(), "no Codex / Grok / Antigravity / second-Claude hens (%d coops)" % main._coops.size())
	_check(main._accounts.size() == 1 and String(main._accounts[0].service) == "claude" and bool(main._accounts[0].main), "accounts = the default Claude only (no folder scan)")
	_check(not main.cfg.auto_continue and main._auto.retry_dir == "", "auto-continue off, no ~/.claude-auto-retry")

	_append(log, _assistant_line("msg-1", 40000))   # a reply lands in the transcript while the game runs
	before[log] = _snapshot(log.get_base_dir())[log]   # the test's own write is the only expected change
	await _wait(3.0)
	_check(engine.state.lifetime_raw_tokens == start_raw, "a new transcript line is NOT counted (%d -> %d)" % [start_raw, engine.state.lifetime_raw_tokens])
	_check(engine._claude_all == "idle", "a \"waiting\" session file is NOT seen (hen state %s)" % engine._claude_all)
	main._jump_to_waiting()
	_check(main._jump_status == null, "\"?\" jump does not read ~/.claude/sessions")
	main._refresh_ticket(true)
	_check(main._ticket_local.is_empty(), "no reset ticket from ~/.claude.json")

	var sent := await _post_otlp(OTEL_PORT, JSON.stringify({"resourceMetrics": [{"scopeMetrics": [{"metrics": [{"name": "claude_code.token.usage",
		"sum": {"aggregationTemporality": 1, "dataPoints": [
			{"asInt": "10000", "attributes": [{"key": "type", "value": {"stringValue": "input"}}, {"key": "model", "value": {"stringValue": "claude-otel-test"}}, {"key": "session.id", "value": {"stringValue": SID}}]},
			{"asInt": "5000", "attributes": [{"key": "type", "value": {"stringValue": "output"}}, {"key": "model", "value": {"stringValue": "claude-otel-test"}}, {"key": "session.id", "value": {"stringValue": SID}}]}]}}]}]}]}))
	var t0 := Time.get_ticks_msec()
	while engine.state.lifetime_raw_tokens == start_raw and Time.get_ticks_msec() - t0 < 3000:
		await process_frame
	_check(sent == 200, "OTLP POST answered 200 (%d)" % sent)
	_check(engine.state.lifetime_raw_tokens == start_raw + 15000, "OTel tokens counted: +15000 (%d)" % (engine.state.lifetime_raw_tokens - start_raw))
	var after := _snapshot(home)
	var changed: Array = []
	for p in before.keys() + after.keys():
		if not changed.has(p) and before.get(p) != after.get(p):
			changed.append(p)
	_check(changed.is_empty(), "the fake home is untouched apart from the test's own transcript line (changed: %s)" % [changed])
	_check(not FileAccess.file_exists(claude.path_join("settings.json")), "~/.claude/settings.json never written")
	engine.stop()
	main.queue_free()
	await process_frame
	await process_frame
	AppConfig.test_overrides = {}
	AppConfig._data_arg = null
	_restore_env()


func _post_otlp(port: int, body: String) -> int:
	var client := StreamPeerTCP.new()
	if client.connect_to_host("127.0.0.1", port) != OK:
		return -1
	var t0 := Time.get_ticks_msec()
	while client.get_status() == StreamPeerTCP.STATUS_CONNECTING and Time.get_ticks_msec() - t0 < 2000:
		client.poll()
		await process_frame
	if client.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return -1
	var b := body.to_utf8_buffer()
	var req := ("POST /v1/metrics HTTP/1.1\r\nHost: 127.0.0.1:%d\r\nContent-Type: application/json\r\nContent-Length: %d\r\n\r\n" % [port, b.size()]).to_utf8_buffer()
	req.append_array(b)
	client.put_data(req)
	var got := PackedByteArray()
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 3000:
		client.poll()
		var n := client.get_available_bytes()
		if n > 0:
			var r: Array = client.get_data(n)
			if int(r[0]) == OK:
				got.append_array(r[1])
		if OtelReceiver.find_header_end(got) >= 0:
			break
		await process_frame
	client.disconnect_from_host()
	var line := got.get_string_from_utf8().get_slice("\r\n", 0)
	return line.get_slice(" ", 1).to_int() if line.begins_with("HTTP/") else -1


# ---------------------------------------------------------------- [5] default mode

func _test_default_no_otel() -> void:
	print("[5] default mode never opens the OTel port")
	var home := _tmp.path_join("home_default")
	DirAccess.make_dir_recursive_absolute(home.path_join(".claude/projects"))
	_set_env(home)
	var data := _tmp.path_join("data_default")
	DirAccess.make_dir_recursive_absolute(data)
	var e := TokenEngine.new()
	get_root().add_child(e)
	e.start(data, false, AppConfig.repo_root())
	_check(not e.strict_privacy and e.otel == null and e.watcher != null, "default mode: log watcher, no OtelReceiver")
	_check(e.get_children().filter(func(n): return n is OtelReceiver).is_empty(), "default mode: no OtelReceiver node under the engine")
	e.stop()
	e.queue_free()
	await process_frame
	_restore_env()


# ---------------------------------------------------------------- [6] v0.3.1

func _wait_until(cond: Callable, sec: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while not bool(cond.call()) and Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		await process_frame
	return bool(cond.call())


func _test_v031() -> void:
	print("[6] v0.3.1: async start-up baselines, quick quota retries, waking picker, no auto-continue, Number of agents")
	_check(not AppConfig.live_game(), "under a test script live_game() is false (tests keep the synchronous start-up)")

	# Antigravity: start() returns at once, the baseline comes back from WorkerThreadPool, nothing is counted twice
	var ag := _tmp.path_join("ag")
	var ag_log := ag.path_join("brain/conv-1").path_join(AntigravityUsage.TRANSCRIPT)
	_write(ag_log, JSON.stringify({"step_index": 0, "type": "PLANNER_RESPONSE", "model": "gemini-test", "input_tokens": 100, "cache_read_tokens": 0, "output_tokens": 20}) + "\n")
	var got: Array = []
	var u := AntigravityUsage.new()
	_check(not u.async_start, "AntigravityUsage.async_start follows live_game() (off here)")
	u.async_start = true
	u.tokens.connect(func(n: int) -> void: got.append(n))
	get_root().add_child(u)
	u.start(ag)
	_check(u._convs.is_empty() and u._start_task >= 0, "async start(): returns at once, brain/ is walked on WorkerThreadPool")
	var adopted: bool = await _wait_until(func(): return u._start_task < 0, 5.0)
	_check(adopted and u._base == null and u._convs.has("conv-1") and int(u._convs["conv-1"].max_step) == 0 and u._model == "gemini-test",
		"baseline adopted on the main thread: the conversation, its last step, the model")
	_check(got.is_empty(), "nothing from before the start is counted (%s)" % [got])
	_append(ag_log, JSON.stringify({"step_index": 1, "type": "PLANNER_RESPONSE", "model": "gemini-test", "input_tokens": 300, "cache_read_tokens": 0, "output_tokens": 30}) + "\n")
	u.poll_now()
	_check(got == [330], "a reply after the start is counted once (%s)" % [got])

	# quota: quick retries until the first % arrives, then the normal pace
	_check(AntigravityUsage.EARLY_POLL_SEC <= 15.0 and AntigravityUsage.EARLY_POLL_SEC < AntigravityUsage.USAGE_POLL_SEC, "quota retries every %.0f s until the first answer" % AntigravityUsage.EARLY_POLL_SEC)
	u.usage_poll_now()
	_check(u._groups.is_empty() and is_equal_approx(u._usage_wait, AntigravityUsage.EARLY_POLL_SEC), "no quota yet: next ask in %.0f s (%.1f)" % [AntigravityUsage.EARLY_POLL_SEC, u._usage_wait])
	u._groups = [{"name": "test"}]
	u.usage_poll_now()
	_check(is_equal_approx(u._usage_wait, AntigravityUsage.USAGE_POLL_SEC), "quota known: back to every %.0f s" % AntigravityUsage.USAGE_POLL_SEC)
	u._groups = []
	u._early = AntigravityUsage.EARLY_POLLS
	u.usage_poll_now()
	_check(is_equal_approx(u._usage_wait, AntigravityUsage.USAGE_POLL_SEC), "after %d quick rounds without an answer: every %.0f s" % [AntigravityUsage.EARLY_POLLS, AntigravityUsage.USAGE_POLL_SEC])
	u.queue_free()

	# Codex: the same background baseline
	var cx := _tmp.path_join("codex")
	var roll := cx.path_join("sessions/2026/12/20/rollout-2026-12-20T00-00-00-test.jsonl")
	_write(roll, JSON.stringify({"type": "session_meta", "payload": {"timestamp": "2026-12-20T00:00:00Z"}}) + "\n")
	var c := CodexUsage.new()
	_check(not c.async_start, "CodexUsage.async_start follows live_game() (off here)")
	c.async_start = true
	get_root().add_child(c)
	c.start(cx)
	_check(c._files.is_empty() and c._start_task >= 0, "Codex async start(): returns at once")
	adopted = await _wait_until(func(): return c._start_task < 0, 5.0)
	_check(adopted and c._base == null and c._files.has(roll) and int(c._files[roll].off) == FileAccess.get_file_as_bytes(roll).size(),
		"Codex baseline adopted: the session is registered from its end")
	c.queue_free()
	await process_frame

	# starter picker: the last pick locks the window and says so
	var p := StarterPicker.new()
	p.setup(StarterPicker.eligible(PrizeTable.new(AppConfig.repo_root().path_join("prizes.json"))), "res://assets/sprites/hen/")
	p.show_waking()
	_check(p._cards.values().all(func(b): return (b as Button).disabled) and p._go.disabled and p._go.text == Lang.t("正在叫醒你的夥伴…"),
		"starter picker: every button off, \"%s\" on the gold one" % p._go.text)
	p.free()

	# auto-continue is gone: nothing can write ~/.claude/settings.json or install claude-auto-retry
	_check(not ResourceLoader.exists("res://scripts/ClaudeSettings.gd") and not ResourceLoader.exists("res://scripts/AutoRetryMac.gd")
		and not ResourceLoader.exists("res://tests/test_autocontinue.gd"), "no ClaudeSettings.gd / AutoRetryMac.gd / test_autocontinue.gd")
	_check(not DirAccess.dir_exists_absolute(AppConfig.repo_root().path_join("third_party")), "no vendored claude-auto-retry (third_party/)")
	var data := _tmp.path_join("data_v031")
	_write(data.path_join("window.json"), JSON.stringify({"auto_continue": true, "auto_flipped": true, "auto_reopen": true}))
	AppConfig._data_arg = data
	var cfg := AppConfig.load_default()
	AppConfig._data_arg = null
	_check(not cfg.strict_privacy and not cfg.auto_continue and not cfg.auto_flipped, "default mode too: an old window.json cannot turn auto-continue on")
	var a := AutoContinue.new()
	var on := AppConfig.new()
	on.auto_continue = true
	on.auto_reopen = true
	a.setup(on, null, data)
	_check(not a._can_reopen() and a.retry_dir == "", "AutoContinue never reopens Claude or reads ~/.claude-auto-retry (even if auto_continue were set)")
	a.free()
	var dash := FileAccess.get_file_as_string("res://scripts/Dashboard.gd")
	_check(not dash.contains("_add_row(list, _build_auto_row())") and dash.contains("_row_title(\"Agent 數量\")"), "Settings: no Auto-continue Claude row; the agents row is \"Agent 數量\"")
	var main_src := FileAccess.get_file_as_string("res://scripts/Main.gd")
	_check(not main_src.contains("_on_auto_continue_toggled") and not main_src.contains("ClaudeSettings.") and not main_src.contains("AutoRetryMac."),
		"Main: no auto-continue handler, no settings.json writer, no claude-auto-retry installer")

	# the exe's version resource follows project.godot
	var ver := String(ProjectSettings.get_setting("application/config/version"))
	var v3 := ver if ver.count(".") == 2 else ver + ".0"
	var presets := FileAccess.get_file_as_string("res://export_presets.cfg")
	_check(presets.contains("application/file_version=\"%s.0\"" % v3) and presets.contains("application/product_version=\"%s.0\"" % v3), "export presets carry the project version (%s)" % v3)

	# "Number of agents" + the new lines in every language (zh = the key itself)
	for want in [["en", "Number of agents", "Waking up your pets…"], ["ja", "エージェント数", "仲間を起こしています…"],
			["ko", "에이전트 수", "친구들을 깨우는 중…"], ["zh", "Agent 數量", "正在叫醒你的夥伴…"]]:
		Lang.apply(String(want[0]))
		_check(Lang.t("Agent 數量").replace(Lang.WJ, "") == want[1] and Lang.t("正在叫醒你的夥伴…").replace(Lang.WJ, "") == want[2], "%s: %s / %s" % want)
	Lang.apply("en")
	_check(Lang.t("母雞") == "Hen" and Lang.t("額度 % 會在你開始用 AI agent 幾分鐘後出現\n在那之前，血條顯示即時吃掉的 token").begins_with("Usage % appears a few minutes"),
		"en: 母雞 = Hen (no more \"Hens\"); the Antigravity usage note")


# ---------------------------------------------------------------- [7] pet packs

func _put_bytes(path: String, bytes: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()


func _zip(path: String, files: Dictionary) -> void:
	var z := ZIPPacker.new()
	z.open(path)
	for name: String in files:
		z.start_file(name)
		z.write_file(files[name])
		z.close_file()
	z.close()


func _subdirs(dir: String) -> Array:
	var out: Array = Array(DirAccess.get_directories_at(dir)) if DirAccess.dir_exists_absolute(dir) else []
	out.sort()
	return out


func _test_pet_packs() -> void:
	print("[7] pet.json store fields, rig front layers, multi-pet bundle import")
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(12, 8, 40, 52), Color(0.9, 0.6, 0.2))
	var png := img.save_png_to_buffer()
	var root := _tmp.path_join("pets_fields").path_join(CustomPets.FOLDER)
	var metas := {
		"moon_cat": {"name": "Moon Cat", "author": "Kit", "accessories": true, "incompatible_accessories": ["face_headphones", "neck_gold_chain", "face_headphones"],
			"personality": "熱血健身夥伴", "color": "#F1A851", "license": "Personal use only (Kit)"},
		"en_dog": {"name": "En Dog", "personality": "  hype COACH ", "color": "#abc"},
		"ja_owl": {"personality": "ツンデレ", "color": "#11223344"},
		"bad_fox": {"name": "Bad Fox", "incompatible_accessories": "face_headphones", "personality": "Grumpy", "color": "orange", "license": 42},
		"mixed": {"incompatible_accessories": ["neck_bow", 7, "../x", "Hat Wizard", "", null], "color": "#12345", "personality": 3},
		"long_lic": {"license": "x".repeat(300) + "\n"},
	}
	for id: String in metas:
		_write(root.path_join(id).path_join("pet.json"), JSON.stringify(metas[id]))
		_put_bytes(root.path_join(id).path_join("pet.png"), png)
	_put_bytes(root.path_join("plain/pet.png"), png)
	var by := {}
	for p: Dictionary in CustomPets.scan(root):
		by[String(p.id)] = p
	_check(by.size() == metas.size() + 1, "every pack loads; a wrong store field never skips a pack (%s)" % [by.keys()])
	var moon := CustomPets.item_of(by["moon_cat"])
	_check(moon.incompatible_accessories == ["face_headphones", "neck_gold_chain"] and moon.personality == "熱血健身夥伴" and moon.color == "#F1A851"
		and moon.license == "Personal use only (Kit)" and moon.credit == "Kit", "moon_cat: fields pass through item_of (duplicate id dropped) (%s)" % [moon])
	_check(not HenLook.is_compatible(moon, "face_headphones") and not HenLook.is_compatible(moon, "neck_gold_chain") and HenLook.is_compatible(moon, "hat_wizard"),
		"HenLook.is_compatible blocks the pack's incompatible accessories, allows the rest")
	_check(PrizeTable.item_color(moon) == Color("#F1A851"), "card colour = pet.json color")
	var en := CustomPets.item_of(by["en_dog"])
	var ja := CustomPets.item_of(by["ja_owl"])
	_check(en.personality == "熱血健身夥伴" and en.color == "#abc" and ja.personality == "傲嬌" and ja.color == "#11223344",
		"personality by its English (any case, padded) or Japanese name; #rgb and #rrggbbaa colours")
	var bad := CustomPets.item_of(by["bad_fox"])
	_check((bad.incompatible_accessories as Array).is_empty() and bad.personality == "" and bad.color == "#cccccc" and bad.license == "",
		"wrong types / unknown personality / non-hex colour: ignored, defaults kept")
	var mixed := CustomPets.item_of(by["mixed"])
	_check(mixed.incompatible_accessories == ["neck_bow"] and mixed.color == "#cccccc" and mixed.personality == "", "only well-formed accessory ids are kept (%s)" % [mixed.incompatible_accessories])
	_check(String(CustomPets.item_of(by["long_lic"]).license) == "x".repeat(CustomPets.MAX_LICENSE), "license: control characters dropped, cut at %d" % CustomPets.MAX_LICENSE)
	var plain := CustomPets.item_of(by["plain"])
	_check((plain.incompatible_accessories as Array).is_empty() and plain.personality == "" and plain.color == "#cccccc" and plain.license == "", "no pet.json: no store fields")
	var prizes := PrizeTable.new(AppConfig.repo_root().path_join("prizes.json"))
	var ids_ok := true
	for id in prizes.by_id:
		ids_ok = ids_ok and CustomPets.acc_id_ok(String(id))
	_check(ids_ok and not CustomPets.acc_id_ok("Neck_Bow") and not CustomPets.acc_id_ok("a/b") and not CustomPets.acc_id_ok(""), "every prizes.json id is a valid accessory id; odd ones are not")
	_check(CustomPets.color_ok("#fff") and CustomPets.color_ok("#FFFFFF80") and not CustomPets.color_ok("fff") and not CustomPets.color_ok("#ggg") and not CustomPets.color_ok("#12345"),
		"color_ok: #rgb / #rgba / #rrggbb / #rrggbbaa only")
	prizes.refresh_custom_pets(null, root)
	_check(not HenLook.is_compatible(prizes.by_id.get("custom:moon_cat", {}), "neck_gold_chain") and prizes.by_id.has("custom:moon_cat"),
		"through PrizeTable.refresh_custom_pets: the catalogue item carries the list too")

	# personality: the player's pick > the pack's pet.json > CUSTOM_DEFAULT; built-in pets stay fixed
	PetBond.reset()
	_check(CustomPets.personality_of("custom:moon_cat") == "熱血健身夥伴" and CustomPets.personality_of("moon_cat") == "熱血健身夥伴" and CustomPets.personality_of("custom:nope") == "",
		"CustomPets.personality_of by prize id or folder id")
	_check(PetBond.personality("custom:moon_cat") == "熱血健身夥伴" and PetBond.personality("custom:ja_owl") == "傲嬌", "PetBond: a pack starts with its own personality")
	_check(PetBond.personality("custom:plain") == PetBond.CUSTOM_DEFAULT and PetBond.personality("custom:bad_fox") == PetBond.CUSTOM_DEFAULT, "no / wrong personality: CUSTOM_DEFAULT")
	_check(PetBond.set_personality("custom:moon_cat", "冷面毒舌") and PetBond.personality("custom:moon_cat") == "冷面毒舌", "the player's pick wins over the pack's")
	_check(PetBond.personality("char_dragon") == "傲嬌" and PetBond.personality("") == "亞洲虎媽", "built-in pets keep their fixed personality")
	_check(PetBond.personality_from("Zen Master") == "佛系溫泉大師" and PetBond.personality_from("열혈 코치") == "熱血健身夥伴" and PetBond.personality_from("傲嬌") == "傲嬌"
		and PetBond.personality_from("Grumpy") == "" and PetBond.personality_from("") == "", "personality_from: Chinese key or en / ja / ko name, nothing else")
	PetBond.reset()

	# rig front layers: the corgi's rig (face_over_1..4) as a custom pack keeps them; HenRig uses them
	var corgi := "res://assets/sprites/characters/corgi/rig/"
	var rig_dir := _tmp.path_join("pets_rig").path_join(CustomPets.FOLDER).path_join("corgi_copy")
	for f in DirAccess.get_files_at(corgi):
		if f.ends_with(".png") or f.ends_with(".json"):
			_put_bytes(rig_dir.path_join("rig").path_join(f), FileAccess.get_file_as_bytes(corgi + f))
	CustomPets.scan(rig_dir.get_base_dir())
	var rd := CustomPets.rig_data(rig_dir)
	_check(not rd.is_empty() and (rd.faces_over as Dictionary).size() == 4 and (rd.heads_over as Dictionary).is_empty(), "custom rig pack: face_over_1..4.png are read (%d)" % (rd.get("faces_over", {}) as Dictionary).size())
	var hr := HenRig.new()
	var set_ok := hr.setup(null, rig_dir + "/", 256)
	_check(set_ok and hr._faces_over.size() == 4 and (rd.anchors["1"] as Dictionary).has("acc_fit") == FileAccess.get_file_as_string(corgi + "anchors.json").contains("acc_fit"),
		"HenRig draws a custom pack's front layers; acc_fit survives in the anchors")
	hr.free()

	# bundle: several pack folders in one zip -> one pack each, in ONE import_file call
	var src := _tmp.path_join("pack_downloads")
	DirAccess.make_dir_recursive_absolute(src)
	var broot := _tmp.path_join("pets_bundle").path_join(CustomPets.FOLDER)
	var files := {"HOW_TO_INSTALL.txt": "drop me on Import Pet".to_utf8_buffer(), "LICENSE.txt": "personal use".to_utf8_buffer()}
	for n: String in ["Pet A", "pet_b", "pet_c"]:
		files[n + "/pet.json"] = JSON.stringify({"name": n.to_upper(), "personality": "Tsundere", "color": "#112233", "incompatible_accessories": ["neck_bow"], "license": "L " + n}).to_utf8_buffer()
		files[n + "/pet.png"] = png
		files[n + "/LICENSE_PERSONAL_USE.txt"] = "x".to_utf8_buffer()
	_zip(src.path_join("Bundle.zip"), files)
	var r := CustomPets.import_file(src.path_join("Bundle.zip"), broot)
	_check(r.ok and r.kind == "bundle" and (r.packs as Array).size() == 3 and r.id == "pet_a" and r.name == "PET A, PET_B, PET_C", "one import_file call -> 3 packs (%s)" % [r])
	_check(_subdirs(broot) == ["pet_a", "pet_b", "pet_c"] and DirAccess.get_files_at(broot.path_join("pet_b")).size() == 2, "one folder per pet; only pet.json + pet.png unpacked")
	var bpacks := CustomPets.scan(broot)
	var kept := bpacks.size() == 3
	for p: Dictionary in bpacks:
		var it := CustomPets.item_of(p)
		kept = kept and it.personality == "傲嬌" and it.color == "#112233" and it.incompatible_accessories == ["neck_bow"] and String(it.license).begins_with("L ")
	_check(kept, "every pet of the bundle keeps its pet.json fields")
	r = CustomPets.import_file(src.path_join("Bundle.zip"), broot)
	_check(r.ok and _subdirs(broot).size() == 6 and "pet_a_2" in _subdirs(broot), "the same bundle again: new folders (_2), nothing overwritten")
	_zip(src.path_join("wrapped.zip"), {"My Bundle/x/pet.png": png, "My Bundle/y/pet.png": png, "My Bundle/readme.txt": "hi".to_utf8_buffer()})
	r = CustomPets.import_file(src.path_join("wrapped.zip"), _tmp.path_join("pets_wrapped"))
	_check(r.ok and r.kind == "bundle" and _subdirs(_tmp.path_join("pets_wrapped")) == ["x", "y"], "a bundle wrapped in one top folder works too")
	_zip(src.path_join("single.zip"), {"solo/pet.json": "{}".to_utf8_buffer(), "solo/pet.png": png, "solo/rig/x.png": png})
	r = CustomPets.import_file(src.path_join("single.zip"), _tmp.path_join("pets_single"))
	_check(r.ok and r.kind == "pack" and (r.packs as Array).size() == 1 and String(r.packs[0].id) == "solo", "a one-pet zip is still a pack (kind pack, packs = [it])")
	_check(CustomPets._pack_roots(["A/pet.json", "A/rig/anchors.json", "A/sub/pet.png", "B/pet.png", "x.txt"]) == ["A/", "B/"]
		and CustomPets._pack_roots(["pet.png", "A/pet.json"]) == [""] and CustomPets._pack_roots(["a.png"]).is_empty(), "pack folders: nested ones belong to their parent; a root pack takes all")

	# all or nothing, limits, path checks
	var froot := _tmp.path_join("pets_fail").path_join(CustomPets.FOLDER)
	var big := "{\"name\": \"" + "x".repeat(CustomPets.MAX_JSON_BYTES) + "\"}"
	_zip(src.path_join("half.zip"), {"a/pet.png": png, "z/pet.json": big.to_utf8_buffer()})
	r = CustomPets.import_file(src.path_join("half.zip"), froot)
	_check(not r.ok and r.error == "no_image" and _subdirs(froot).is_empty(), "one pet of a bundle fails -> the ones already made are removed (%s)" % [_subdirs(froot)])
	var many := {}
	for i in CustomPets.IMPORT_MAX_PACKS + 1:
		many["p%02d/pet.png" % i] = png
	_zip(src.path_join("many.zip"), many)
	r = CustomPets.import_file(src.path_join("many.zip"), froot)
	_check(not r.ok and r.error == "too_big" and _subdirs(froot).is_empty(), "more than %d pets in one zip: rejected, nothing written" % CustomPets.IMPORT_MAX_PACKS)
	_zip(src.path_join("evil_bundle.zip"), {"a/pet.png": png, "b/pet.png": png, "b/../../escape/pet.png": png})
	r = CustomPets.import_file(src.path_join("evil_bundle.zip"), froot)
	_check(not r.ok and r.error == "unsafe_zip" and _subdirs(froot).is_empty() and not DirAccess.dir_exists_absolute(_tmp.path_join("escape")), "a \"..\" entry rejects the whole bundle")
	_check(CustomPets._import_cap(0) == CustomPets.IMPORT_MAX_BYTES and CustomPets._import_cap(1) == CustomPets.IMPORT_MAX_BYTES
		and CustomPets._import_cap(2) == CustomPets.IMPORT_MAX_BYTES * 2 and CustomPets._import_cap(8) == CustomPets.IMPORT_MAX_BUNDLE_BYTES
		and CustomPets.IMPORT_MAX_BYTES == 50 * 1024 * 1024 and CustomPets.IMPORT_MAX_BUNDLE_BYTES == 150 * 1024 * 1024,
		"size cap: 50 MB for one pet, 50 MB per pet in a bundle, 150 MB at most")
