extends SceneTree
## Main.tscn headless benchmark (2026-12-17 perf-lag-fix handoff). Read-only on the player's real agent folders
## (~/.claude/projects, ~/.gemini/antigravity, …): Main runs with its own --data-dir so state / inventory / window.json
## go to a temp folder, never the repo or the player's save.
##   godot --headless --path godot -s res://tests/bench_main.gd -- --data-dir=<empty temp dir> --no-session --mute
##   godot --headless --path godot -s res://tests/bench_main.gd -- --io     (I/O micro-benchmarks only, no Main)
##   add --sec=N to measure N seconds instead of BENCH_SEC (e.g. 40 to see the 30 s cold sweeps)
## Main mode: writes a window.json (Claude + Antigravity, pickers done) into --data-dir if there is none, loads Main.tscn as
## the current scene, waits until it is ready, then measures BENCH_SEC seconds at Engine.max_fps = 60 (the live game's pace):
## frame count, average / max main-thread frame time, frames over 33 / 50 ms, MEMORY_STATIC now + peak. Prints one
## "[bench] …" line per number, then quits through Main._quit (engine.stop waits for its worker tasks).

const BENCH_SEC := 6.0
const WARM_FRAMES := 3   # frames after Main._ready that still finish startup work (first-frame layout, deferred calls)

var _main: Node
var _t0 := 0
var _last := 0
var _frames := 0
var _sum := 0
var _max := 0
var _over33 := 0
var _over50 := 0
var _warm := 0
var _mem_max := 0
var _done := false
var _sec := BENCH_SEC


func _init() -> void:
	if "--io" in OS.get_cmdline_user_args():
		_io.call_deferred()
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sec="):
			_sec = maxf(1.0, float(a.trim_prefix("--sec=")))
	Engine.max_fps = 60
	_prepare_data_dir()
	change_scene_to_file("res://scenes/Main.tscn")


func _prepare_data_dir() -> void:
	var dir := AppConfig.data_dir()
	if dir == AppConfig.repo_root():
		push_error("bench: pass --data-dir=<temp folder> so the run never writes the repo's save")
		quit(2)
		return
	var path := dir.path_join("window.json")
	if FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"zoom": 1.0, "agents": {"claude": true, "codex": false, "grok": false, "antigravity": true},
		"agents_picked": true, "starter_picked": true}))
	f.close()


func _process(_delta: float) -> bool:
	if _done or "--io" in OS.get_cmdline_user_args():
		return false
	if _main == null:
		if current_scene != null and current_scene.is_node_ready():
			_main = current_scene
		return false
	var now := Time.get_ticks_usec()
	if _warm < WARM_FRAMES:
		_warm += 1
		_last = now
		_t0 = now
		return false
	var dt := now - _last
	_last = now
	_frames += 1
	_sum += dt
	_max = maxi(_max, dt)
	if dt > 33000:
		_over33 += 1
	if dt > 50000:
		_over50 += 1
		print("[bench] slow frame at %.2f s: %.1f ms" % [(now - _t0) / 1000000.0, dt / 1000.0])
	_mem_max = maxi(_mem_max, int(Performance.get_monitor(Performance.MEMORY_STATIC)))
	if now - _t0 >= int(_sec * 1000000.0):
		_done = true
		_report()
		if _main.has_method("_quit"):
			_main.call("_quit")
		else:
			quit()
	return false


func _report() -> void:
	print("[bench] seconds=%.2f" % ((_last - _t0) / 1000000.0))
	print("[bench] frames=%d" % _frames)
	print("[bench] frame_avg_ms=%.2f" % (_sum / 1000.0 / maxf(_frames, 1)))
	print("[bench] frame_max_ms=%.2f" % (_max / 1000.0))
	print("[bench] frames_over_33ms=%d" % _over33)
	print("[bench] frames_over_50ms=%d" % _over50)
	print("[bench] memory_static_mb=%.1f" % (Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0))
	print("[bench] memory_static_peak_mb=%.1f" % (_mem_max / 1048576.0))
	print("[bench] memory_static_max_mb=%.1f" % (Performance.get_monitor(Performance.MEMORY_STATIC_MAX) / 1048576.0))


## I/O micro-benchmarks on the real folders (read-only): the main-thread cost of each periodic scan, before vs after.
func _io() -> void:
	var projects := TokenEngine.claude_projects_dir()
	var w := UsageWatcher.new(projects)
	var t := Time.get_ticks_usec()
	w.rescan(true)
	print("[io] UsageWatcher.rescan(baseline) %d files: %.1f ms" % [w.offsets.size(), (Time.get_ticks_usec() - t) / 1000.0])
	t = Time.get_ticks_usec()
	w.rescan()
	print("[io] UsageWatcher.rescan(): %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	t = Time.get_ticks_usec()
	w.poll(3600.0)
	print("[io] UsageWatcher.poll() full: %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	if "live_poll" in w:   # dynamic: the same script also runs on the pre-fix code (baseline numbers)
		var lw = UsageWatcher.new(w.root)   # like TokenEngine.start: live_poll on before the baseline
		lw.set("live_poll", true)
		t = Time.get_ticks_usec()
		lw.rescan(true)
		print("[io] live UsageWatcher.rescan(baseline): %.1f ms, %d of %d files hot (written < 10 min ago)" % [
			(Time.get_ticks_usec() - t) / 1000.0, lw.call("hot_count"), lw.offsets.size()])
		t = Time.get_ticks_usec()
		lw.poll(3600.0)
		print("[io] live UsageWatcher.poll() cold sweep (every 30 s): %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
		t = Time.get_ticks_usec()
		lw.poll(3600.0)
		print("[io] live UsageWatcher.poll() hot files only (every 2 s): %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
		lw.set("_last_sweep_msec", Time.get_ticks_msec() - 31000)
		t = Time.get_ticks_usec()
		lw.poll(3600.0)
		print("[io] live UsageWatcher.poll() later cold sweep (mtime only): %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
		t = Time.get_ticks_usec()
		lw.rescan()
		print("[io] live UsageWatcher.rescan() dir cache warm (every 30 s): %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	var ag_home := AntigravityUsage.default_home()
	if AntigravityUsage.detected(ag_home):
		var ag := AntigravityUsage.new()
		root.add_child(ag)
		ag.start(ag_home)
		ag.set_process(false)
		t = Time.get_ticks_usec()
		ag.scan_now()
		print("[io] AntigravityUsage.scan_now() %d convs: %.1f ms" % [ag._convs.size(), (Time.get_ticks_usec() - t) / 1000.0])
		t = Time.get_ticks_usec()
		ag.poll_now()
		print("[io] AntigravityUsage.poll_now(): %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
		if ag.has_method("live_scan_job"):
			var job: Dictionary = ag.call("live_scan_job", false)
			t = Time.get_ticks_usec()
			var res: Dictionary = ag.call("stat_job", job)
			print("[io] AntigravityUsage live stat (hot only, worker side) %d paths: %.1f ms" % [(job.paths as Dictionary).size(), (Time.get_ticks_usec() - t) / 1000.0])
			t = Time.get_ticks_usec()
			ag.call("apply_scan", res)
			print("[io] AntigravityUsage.apply_scan() (main thread): %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
		ag.queue_free()
	var cx_home := CodexUsage.default_home()
	if CodexUsage.detected(cx_home):
		var cx := CodexUsage.new()
		root.add_child(cx)
		cx.start(cx_home)
		cx.set_process(false)
		t = Time.get_ticks_usec()
		cx.poll_now()
		print("[io] CodexUsage.poll_now() %d files: %.1f ms" % [cx._files.size(), (Time.get_ticks_usec() - t) / 1000.0])
		if cx.has_method("poll_live"):
			t = Time.get_ticks_usec()
			cx.call("poll_live", false)
			print("[io] CodexUsage.poll_live() hot only: %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
		cx.queue_free()
	await process_frame
	quit()
