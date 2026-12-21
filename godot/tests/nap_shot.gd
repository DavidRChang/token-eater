extends SceneTree
## 審圖：額度用完的睡覺＋鬧鐘（2026-11-16）存成一串 PNG，不用真的等額度。要開視窗，不能 --headless：
##   godot --path godot -s res://tests/nap_shot.gd -- --events=<空的 jsonl> --from-start --no-session --heartbeat=99999 --nap-out=<目錄> [--lang=en]
## 輸出 nap.png（睡著、鬧鐘、提示）、ring_<毫秒>.png（重置後鬧鐘響、雞醒來的幾格）、awake.png。背景透明。

var _main: Node
var _out := ""


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--nap-out="):
			_out = a.trim_prefix("--nap-out=")
	if _out == "":
		push_error("需要 --nap-out=<目錄>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	_main = load("res://scenes/Main.tscn").instantiate()
	get_root().add_child(_main)
	_run.call_deferred()


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _save(name: String) -> void:
	await process_frame
	get_root().get_texture().get_image().save_png(_out.path_join(name))
	print("[shot] " + _out.path_join(name))


func _run() -> void:
	await _wait(2.0)
	_main._on_limit_nap(true, Time.get_unix_time_from_system() + 2.0 * 3600.0, false)
	await _wait(_main.NAP_DELAY_SEC + 2.5)   # 先等警報那段，雞才打呵欠睡著
	await _save("nap.png")
	_main._on_limit_nap(false, 0.0, false)
	var t := 0.0
	for ms in [100, 250, 400, 600, 900, 1300]:
		await _wait(ms / 1000.0 - t)
		t = ms / 1000.0
		await _save("ring_%04d.png" % ms)
	await _wait(1.5)
	await _save("awake.png")
	quit(0)
