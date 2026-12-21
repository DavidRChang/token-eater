extends SceneTree
## Cursor-click lag / idle CPU / RAM fixes (Boss handoff 2026-12-17-perf-lag-fix.md) headless tests:
##   1. WinPassthrough: command lines + one shared helper for every window (refcount, double stop, relaunch after the last stop).
##   2. Hen: rig = true never loads the 13 legacy sprite sheets; no rig falls back to the sheets.
##   3. UsageWatcher / TokenEngine / AntigravityUsage / CodexUsage: hot / cold polling + background polling still see every new file and line.
##   4. Main dynamic FPS: 24 when idle, 60 when hovered / dragging / animating / Dashboard open, 1.5 s hold, Engine.max_fps written only on change.
##   5. WslClaude: 60 s between wsl.exe checks with no running distro, 10 s with one; raw wsl.exe bytes decoded without NUL warnings.
## Fake folders live under user://test_perf_lag (never the player's ~/.claude, ~/.gemini, ~/.codex; never real WSL).
##   godot --headless --path godot -s res://tests/test_perf_lag.gd
## Prints "ALL OK" and exits 0 when everything passes; prints FAIL lines and exits 1 otherwise.

const WinPassthrough := preload("res://scripts/WinPassthrough.gd")
const MainScript := preload("res://scripts/Main.gd")

var _fails := 0
var _tmp := ""


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_tmp = OS.get_user_data_dir().path_join("test_perf_lag")
	if DirAccess.dir_exists_absolute(_tmp):
		OS.move_to_trash(_tmp)
	DirAccess.make_dir_recursive_absolute(_tmp)
	_test_passthrough()
	_test_hen_sheets()
	_test_watcher_hot_cold()
	await _test_engine_async()
	await _test_antigravity()
	_test_codex()
	_test_fps()
	_test_wsl()
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)


func _put(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _append(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.READ_WRITE)
	f.seek_end()
	f.store_string(text)
	f.close()


func _claude_line(mid: String, n := 1000) -> String:
	return JSON.stringify({"type": "assistant", "sessionId": "s-" + mid, "requestId": "r-" + mid, "timestamp": "2026-12-17T10:00:00.000Z",
		"message": {"id": mid, "model": "claude-x", "stop_reason": "end_turn", "usage": {"input_tokens": n, "output_tokens": 10}}}) + "\n"


# ---------------------------------------------------------------- 1. WinPassthrough

func _test_passthrough() -> void:
	print("[1] WinPassthrough: one shared helper, per-window set lines")
	_check(WinPassthrough.command_set(111, true) == "set 111 1" and WinPassthrough.command_set(222, false) == "set 222 0", "set <hwnd> 1|0")
	_check(WinPassthrough.command_top(0) == "top" and WinPassthrough.command_top(333) == "top 333", "top / top <hwnd>")
	_check(WinPassthrough.command_focus(42, " my\nproj\t x ") == "focus 42 myproj x", "focus drops control characters (%s)" % WinPassthrough.command_focus(42, " my\nproj\t x "))
	var log_path := _tmp.path_join("pipe.txt")
	var launches := [0]
	var launch := func() -> Dictionary:
		launches[0] += 1
		return {"stdio": FileAccess.open(log_path, FileAccess.WRITE), "pid": -1, "main_hwnd": 111}
	var a = WinPassthrough.new()   # Main
	var b = WinPassthrough.new()   # a CoopHen
	_check(not a.can_raise_quietly() and not a.focus_process(42, "x"), "not started: no helper, nothing sent")
	_check(a._attach(111, launch) and b._attach(222, launch), "both windows attach")
	_check(launches[0] == 1, "second window reuses the running helper (launched %d time(s))" % launches[0])
	_check(int(WinPassthrough.shared_state().refs) == 2 and bool(WinPassthrough.shared_state().running), "refs = 2 (%s)" % [WinPassthrough.shared_state()])
	a.set_passthrough(true)
	b.set_passthrough(false)
	a.raise_window()
	a.raise_window(333)
	_check(b.focus_process(42, "proj"), "focus goes through the shared helper")
	b.reapply()
	a.stop()
	_check(int(WinPassthrough.shared_state().refs) == 1 and bool(WinPassthrough.shared_state().running), "first stop: helper keeps running for the other window")
	a.stop()
	_check(int(WinPassthrough.shared_state().refs) == 1, "a second stop() on the same window does not count twice")
	_check(b.can_raise_quietly() and not a.can_raise_quietly(), "only the still-attached window may raise quietly")
	b.stop()
	_check(int(WinPassthrough.shared_state().refs) == 0 and not bool(WinPassthrough.shared_state().running), "last stop closes the helper")
	var lines := FileAccess.get_file_as_string(log_path).split("\n", false)
	_check(Array(lines) == ["set 111 1", "set 222 0", "top", "top 333", "focus 42 proj", "set 222 0"], "helper got exactly the per-window lines (%s)" % [lines])
	var c = WinPassthrough.new()
	c._attach(444, launch)
	_check(launches[0] == 2 and int(WinPassthrough.shared_state().refs) == 1, "attaching after the last stop launches a fresh helper")
	c.stop()
	var ps1 := FileAccess.get_file_as_string(AppConfig.repo_root().path_join("tools/win_passthrough.ps1"))
	var set_at := ps1.find("$cmd.StartsWith(\"set \")")
	_check(set_at > 0 and set_at < ps1.rfind("else { [ExStyle]::Set($h"), "win_passthrough.ps1 parses \"set <hwnd> <0|1>\" before the legacy 1/0 fallback")


# ---------------------------------------------------------------- 2. Hen sprite sheets

func _make_hen(cfg: AppConfig) -> Hen:
	var h := Hen.new()
	var q := CoinQueue.new()
	q.name = "CoinQueue"
	h.add_child(q)
	root.add_child(h)
	h.setup(cfg)
	return h


func _test_hen_sheets() -> void:
	print("[2] Hen: rig mode skips the 13 legacy sprite sheets")
	var cfg := AppConfig.new()
	var h := _make_hen(cfg)
	_check(h._use_rig, "hen rig loads")
	_check(not h.legacy_frames_loaded(), "rig = true: legacy sheets never loaded")
	_check(Array(h.sprite_frames.get_animation_names()) == ["blank"] and h.sprite_frames.get_frame_count("blank") == 0,
		"rig = true: SpriteFrames is only the empty \"blank\" (%s)" % [h.sprite_frames.get_animation_names()])
	_check(h.animation == "blank" and not h._has("sit") and not h._has("idle"), "rig idles on \"blank\"; _has() is quiet about missing animations")
	_check(h.resting(), "fresh rig hen is resting")
	h.on_count(1, 1)
	_check(not h.resting(), "rig hen has a coin to eat after a count (not resting)")
	h.queue_free()
	var cfg2 := AppConfig.new()
	cfg2.hen_dir = "res://assets/sprites/no_such_hen/"   # no rig/ here → old sprite-sheet path (placeholder sheets)
	var h2 := _make_hen(cfg2)
	_check(not h2._use_rig and h2.legacy_frames_loaded(), "no rig: falls back to the sprite sheets")
	_check(h2._has("idle") and h2._has("eat") and h2.sprite_frames.has_animation("blank"), "fallback frames have idle / eat / blank")
	h2.queue_free()


# ---------------------------------------------------------------- 3. hot / cold + background polling

func _test_watcher_hot_cold() -> void:
	print("[3a] UsageWatcher live_poll: hot files every poll, cold files on the sweep, cached rescan")
	var projects := _tmp.path_join("claude/projects")
	var a := projects.path_join("p1/a.jsonl")
	var b := projects.path_join("p1/b.jsonl")
	_put(a, _claude_line("old-a"))
	_put(b, _claude_line("old-b"))
	OS.delay_msec(1100)   # folder mtimes are whole seconds: let them age so the rescan cache trusts them
	var w := UsageWatcher.new(projects)
	w.live_poll = true
	w.rescan(true)
	_check(w.offsets.size() == 2 and w.hot_count() == 2, "baseline: files written in the last 10 min start hot (%d hot)" % w.hot_count())
	_check(w.poll(3600.0).is_empty(), "first live poll (full sweep): nothing new")
	_append(b, _claude_line("b-live"))
	_check(w.poll(3600.0).size() == 1, "session running at launch: its next line is read on the next poll")
	w._hot_until.clear()   # pretend both files were last written long ago → cold
	var p1: Dictionary = w._dirs.get(projects.path_join("p1"), {})
	_check(not p1.is_empty() and int(p1.mt) > 0, "rescan cached the project folder's mtime (%s)" % [p1.get("mt")])
	_append(a, _claude_line("a1"))
	_check(w.poll(3600.0).is_empty(), "cold file grew: not stat'ed between sweeps")
	w._last_sweep_msec = Time.get_ticks_msec() - int(UsageWatcher.COLD_SWEEP_SEC * 1000.0) - 1
	var recs := w.poll(3600.0)
	_check(recs.size() == 1 and w.hot_count() == 1, "cold sweep finds the new line and marks the file hot (%d recs, %d hot)" % [recs.size(), w.hot_count()])
	_append(a, _claude_line("a2"))
	recs = w.poll(3600.0)
	_check(recs.size() == 1 and String(recs[0].session) == "s-a2", "hot file: next poll reads it right away")
	_put(projects.path_join("p1/c.jsonl"), _claude_line("c1"))   # new session file in a cached folder
	_put(projects.path_join("p2/s9/subagents/agent-1.jsonl"), _claude_line("sub1"))   # new project + nested subagent folder
	w._last_rescan_msec = -1000000
	recs = w.poll(30.0)
	var sessions := recs.map(func(r: Dictionary) -> String: return String(r.session))
	_check(sessions.has("s-c1") and sessions.has("s-sub1"), "cached rescan still finds new files in changed folders (%s)" % [sessions])
	_check(w.offsets.size() == 4, "4 files registered (%d)" % w.offsets.size())
	var plain := UsageWatcher.new(projects)
	plain.rescan(true)
	_append(b, _claude_line("b1"))
	_check(plain.poll(3600.0).size() == 1, "live_poll = false (replay / tests): every poll checks every file")


func _test_engine_async() -> void:
	print("[3b] TokenEngine: watcher.poll on WorkerThreadPool, no 3 s rescan clamp, stop() waits")
	var croot := _tmp.path_join("engine")
	DirAccess.make_dir_recursive_absolute(croot.path_join("projects/p1"))
	DirAccess.make_dir_recursive_absolute(croot.path_join("sessions"))
	var repo := AppConfig.repo_root()
	DirAccess.copy_absolute(repo.path_join("config.json"), croot.path_join("config.json"))
	DirAccess.copy_absolute(repo.path_join("prizes.json"), croot.path_join("prizes.json"))
	var log := croot.path_join("projects/p1/old.jsonl")
	_put(log, _claude_line("e-old"))
	var old_env := OS.get_environment("CLAUDE_CONFIG_DIR")
	OS.set_environment("CLAUDE_CONFIG_DIR", croot)
	var engine := TokenEngine.new()
	root.add_child(engine)
	var ticks := [0]
	engine.tick.connect(func(_s: int) -> void: ticks[0] += 1)
	engine.start(croot, true)
	_check(engine.watcher.live_poll, "engine watcher runs in live_poll mode")
	_check(engine.cfg.rescan_interval_sec >= 30.0, "rescan interval comes from config (%.0f s), not clamped to 3 s" % engine.cfg.rescan_interval_sec)
	_append(log, _claude_line("e1", 30000))
	engine._process(engine.cfg.poll_interval_sec + 0.01)   # the 2 s round: hands the watcher to a worker
	_check(engine.poll_in_flight(), "2 s round started a background poll")
	var t0 := Time.get_ticks_msec()
	while engine.poll_in_flight() and Time.get_ticks_msec() - t0 < 5000:
		await process_frame
		engine._process(0.0)
	_check(not engine.poll_in_flight() and ticks[0] == 1, "background poll result applied on the main thread (ticks %d)" % ticks[0])
	_put(croot.path_join("projects/p1/new.jsonl"), _claude_line("e2", 30000))
	engine._process(engine.cfg.poll_interval_sec + 0.01)
	engine._collect_poll(true)
	_check(ticks[0] == 1, "a brand-new idle file waits for the configured rescan (not every 3 s)")
	engine.watcher._last_rescan_msec = -1000000
	engine._process(engine.cfg.poll_interval_sec + 0.01)
	engine._collect_poll(true)
	_check(ticks[0] == 2, "due rescan (on the worker) finds it (ticks %d)" % ticks[0])
	_append(log, _claude_line("e3", 30000))
	engine._process(engine.cfg.poll_interval_sec + 0.01)
	_check(engine.poll_in_flight(), "another background poll in flight")
	engine.stop()
	_check(not engine.poll_in_flight() and ticks[0] == 3, "stop() waits for the worker and keeps its records (ticks %d)" % ticks[0])
	engine.queue_free()
	OS.set_environment("CLAUDE_CONFIG_DIR", old_env)


func _ag_step(i: int, typ: String, extra := {}) -> String:
	var d := {"step_index": i, "source": "MODEL", "type": typ, "status": "DONE", "created_at": "2026-12-17T10:00:00Z"}
	d.merge(extra)
	return JSON.stringify(d) + "\n"


func _test_antigravity() -> void:
	print("[3c] AntigravityUsage: hot / cold stat on a worker, brain/ only listed when it changed")
	var home := _tmp.path_join("ag")
	var brain := home.path_join("brain")
	var t1 := brain.path_join("c1").path_join(AntigravityUsage.TRANSCRIPT)
	_put(t1, _ag_step(0, "USER_INPUT") + _ag_step(1, "PLANNER_RESPONSE", {"input_tokens": 10, "output_tokens": 5}))
	var ag := AntigravityUsage.new()
	ag.hub_timeout = 0.2
	root.add_child(ag)
	ag.set_process(false)
	var got := []
	ag.tokens.connect(func(n: int) -> void: got.append(n))
	ag.start(home)
	_check(ag._convs.has("c1"), "start: c1 known")
	var c1: Dictionary = ag._convs["c1"]
	var now := Time.get_unix_time_from_system()
	c1.mt = int(now) - 100000   # pretend c1 is days old and idle → cold
	c1.last = 0.0
	c1.state = "idle"
	var job := ag.live_scan_job(false)
	_check(not (job.paths as Dictionary).has("c1"), "cold conversation left out of the 2 s stat")
	_check((ag.live_scan_job(true).paths as Dictionary).has("c1"), "full (30 s) stat includes it")
	_put(brain.path_join("c2").path_join(AntigravityUsage.TRANSCRIPT), _ag_step(0, "USER_INPUT") + _ag_step(1, "PLANNER_RESPONSE", {"input_tokens": 100, "output_tokens": 20}))
	ag._brain_mt = 1   # brain/ "changed" since the last listing
	var res := AntigravityUsage.stat_job(ag.live_scan_job(false))
	_check(bool(res.walked) and (res.cids as PackedStringArray).has("c2"), "brain/ mtime changed → listed, new conversation c2 found")
	ag.apply_scan(res)
	_check(ag._convs.has("c2") and got == [120], "new conversation read from the top on the main thread (tokens %s)" % [got])
	ag._brain_mt = FileAccess.get_modified_time(brain)
	res = AntigravityUsage.stat_job({"brain": brain, "brain_mt": ag._brain_mt, "full": false, "paths": {}, "now": now})
	_check(not bool(res.walked), "brain/ unchanged → not listed again")
	_append(t1, _ag_step(2, "USER_INPUT") + _ag_step(3, "PLANNER_RESPONSE", {"input_tokens": 1000, "output_tokens": 1}))
	job = ag.live_scan_job(true)
	ag._scan_task = WorkerThreadPool.add_task(ag._bg_scan.bind(job))
	var t0 := Time.get_ticks_msec()
	while ag._scan_task >= 0 and Time.get_ticks_msec() - t0 < 5000:
		await process_frame
		ag._collect_scan(false)
	_check(got == [120, 1001], "full stat on a worker: the old conversation's new reply is read (tokens %s)" % [got])
	c1 = ag._convs["c1"]
	_check(AntigravityUsage.is_hot(c1, Time.get_unix_time_from_system()), "it is hot again after the reply")
	ag._scan_task = WorkerThreadPool.add_task(ag._bg_scan.bind(ag.live_scan_job(false)))
	root.remove_child(ag)   # _exit_tree waits for the worker
	_check(ag._scan_task == -1, "_exit_tree waited for the background stat")
	ag.free()


func _test_codex() -> void:
	print("[3d] CodexUsage: 0.5 s polls stat hot files only, cold ones on the 30 s round")
	var home := _tmp.path_join("codex")
	var d := Time.get_date_dict_from_system()
	var dir := home.path_join("sessions/%04d/%02d/%02d" % [d.year, d.month, d.day])
	var path := dir.path_join("rollout-old.jsonl")
	_put(path, JSON.stringify({"type": "session_meta", "payload": {"timestamp": "2026-01-01T00:00:00Z"}}) + "\n")
	var u := CodexUsage.new()
	var got := []
	u.tokens.connect(func(n: int) -> void: got.append(n))
	u.start(home)
	_check(u._files.has(path) and CodexUsage.is_hot(u._files[path], Time.get_unix_time_from_system()), "just-registered file is hot (no mtime seen yet)")
	u.poll_live(false)
	u._files[path].mt = int(Time.get_unix_time_from_system()) - 100000   # pretend it was last written long ago → cold
	var tc := JSON.stringify({"type": "event_msg", "payload": {"type": "token_count",
		"info": {"total_token_usage": {"total_tokens": 1500}, "last_token_usage": {"total_tokens": 1500}}}}) + "\n"
	_append(path, tc)
	u.poll_live(false)
	_check(got.is_empty(), "cold file: not stat'ed by the 0.5 s poll")
	u._busy[path] = Time.get_unix_time_from_system()
	u.poll_live(false)
	_check(got == [1500], "a busy session is always polled (tokens %s)" % [got])
	u._busy.clear()
	u._files[path].mt = int(Time.get_unix_time_from_system()) - 100000
	_append(path, tc.replace("1500", "2500"))
	u.poll_now()
	_check(got == [1500, 1000], "poll_now() (tests / 30 s round) checks every file (tokens %s)" % [got])
	u.free()


# ---------------------------------------------------------------- 4. dynamic FPS

func _test_fps() -> void:
	print("[4] Main dynamic FPS")
	_check(MainScript.desired_fps(false) == 24 and MainScript.desired_fps(true) == 60, "IDLE_FPS 24 / ACTIVE_FPS 60")
	var m = MainScript.new()
	m.fps_hover_override = 0
	_check(not m.fps_active(), "idle: nothing moving, cursor away → not active")
	_check(m.fps_target(false, 0.1) == 24, "idle → 24")
	m.fps_hover_override = 1
	_check(m.fps_active() and m.fps_target(m.fps_active(), 0.1) == 60, "cursor over a pet window → 60")
	m.fps_hover_override = 0
	_check(m.fps_target(false, 1.0) == 60, "1.0 s after the cursor left: still held at 60")
	_check(m.fps_target(false, 0.6) == 24, "after the 1.5 s hold → 24")
	m._dragging = true
	_check(m.fps_active(), "dragging → active")
	m._dragging = false
	m._press_armed = true
	_check(m.fps_active(), "pressed on the pet → active")
	m._press_armed = false
	var cfg := AppConfig.new()
	var h := _make_hen(cfg)
	m.hen = h
	_check(not m.fps_active(), "a resting hen keeps it idle")
	h.state = "eat"
	_check(m.fps_active(), "hen eating (animating) → active")
	h.state = "idle"
	h.queue.feed(3)
	_check(m.fps_active(), "coins still queued → active")
	m.hen = null
	var combo := ComboCounter.new()
	m._combo = combo
	combo.count = 4
	_check(m.fps_active(), "COMBO counter showing → active")
	combo.count = 0
	m._combo = null
	combo.free()
	var dash := Dashboard.new()
	m._dash = dash
	dash.visible = true
	_check(m.fps_active(), "Dashboard open → active")
	dash.visible = false
	_check(not m.fps_active(), "Dashboard closed → idle again")
	m._dash = null
	dash.free()
	var coop := CoopHen.new()
	m._coops = [coop]
	_check(not m.fps_active(), "a hidden, resting CoopHen keeps it idle")
	coop._dragging = true
	_check(m.fps_active(), "dragging another pet's window → active")
	m._coops = []
	coop.free()
	m._fps_live = true
	m._fps_now = 0
	var keep := Engine.max_fps
	m._update_fps(2.0)
	_check(Engine.max_fps == 24 and m._fps_now == 24, "live: Engine.max_fps → 24 (%d)" % Engine.max_fps)
	Engine.max_fps = 7   # anything else writing it: we only write on our own change
	m._update_fps(0.1)
	_check(Engine.max_fps == 7, "unchanged target → Engine.max_fps not rewritten")
	m.fps_hover_override = 1
	m._update_fps(0.1)
	_check(Engine.max_fps == 60, "hover → Engine.max_fps 60")
	Engine.max_fps = keep
	m.free()
	h.queue_free()


# ---------------------------------------------------------------- 5. WslClaude

func _wait_wsl(w: WslClaude) -> void:
	w._next_run = 0
	w.tick()
	while w._task >= 0 and not WorkerThreadPool.is_task_completed(w._task):
		OS.delay_msec(5)
	w.tick()


func _test_wsl() -> void:
	print("[5] WslClaude: idle backoff + raw output decoding")
	var w := WslClaude.new()
	w.unc = _tmp.path_join("wsl/%s")
	var running := [PackedStringArray()]
	w.lister = func(args: Array) -> PackedStringArray: return running[0] if args.has("--running") else PackedStringArray(["Ubuntu"])
	_check(is_equal_approx(w.poll_interval(), WslClaude.IDLE_RUNNING_SEC) and WslClaude.IDLE_RUNNING_SEC == 60.0, "nothing running → 60 s")
	_wait_wsl(w)
	var left := w._next_run - Time.get_ticks_msec()
	_check(not w.disabled and w.running.is_empty() and left > 50000, "installed but stopped: next wsl.exe check in ~60 s (%d ms)" % left)
	running[0] = PackedStringArray(["Ubuntu"])
	_wait_wsl(w)
	left = w._next_run - Time.get_ticks_msec()
	_check(w.running == PackedStringArray(["Ubuntu"]) and left <= 10000 and left > 5000, "a distro is running → back to 10 s right away (%d ms)" % left)
	running[0] = PackedStringArray()
	_wait_wsl(w)
	_check(w.running.is_empty() and w._next_run - Time.get_ticks_msec() > 50000, "stopped again → 60 s")
	w.close()
	var u16 := PackedByteArray([0xFF, 0xFE])
	u16.append_array("Ubuntu\r\nDebian\r\n".to_utf16_buffer())
	_check(WslClaude.parse_lines(u16) == PackedStringArray(["Ubuntu", "Debian"]), "UTF-16LE (with BOM) output decoded (%s)" % [WslClaude.parse_lines(u16)])
	_check(WslClaude.parse_lines("Ubuntu-22.04\r\n\r\n".to_utf8_buffer()) == PackedStringArray(["Ubuntu-22.04"]), "UTF-8 output decoded")
	_check(WslClaude.parse_lines(PackedByteArray()).is_empty(), "empty output → no lines")
