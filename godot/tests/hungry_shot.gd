extends SceneTree
## 審圖：「餓了」的泡泡（2026-12-08；HungerNudge）存成 PNG，不用真的等每週額度快重置。要開視窗，不能 --headless：
##   godot --path godot -s res://tests/hungry_shot.gd -- --events=<空的 jsonl> --from-start --no-session --heartbeat=99999 --hungry-out=<目錄> [--lang=en]
## 輸出 speak.png（閒著：對話框）、speak_tip.png（滑鼠移上去的那句）、speak_lv4.png（最胖）、dream.png（睡著：作夢的雲）。背景透明。
## 蓋被子那張：另外跑遊戲加 --bedtime --fake-weekly=60,5。

var _main: Node
var _out := ""


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hungry-out="):
			_out = a.trim_prefix("--hungry-out=")
	if _out == "":
		push_error("需要 --hungry-out=<目錄>")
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
	_main._set_ticket({})   # 玩家真的有免費重置券也不畫
	var now := Time.get_unix_time_from_system()
	_main._on_session_usage(30.0, now + 2.0 * 3600.0)
	_main._on_weekly_usage(SessionUsage.WEEKLY_ALL, 60.0, now + 4.6 * 3600.0)
	await _wait(3.0)
	await _save("speak.png")
	_main.hungry_hover_override = 1
	await _wait(0.3)
	await _save("speak_tip.png")
	_main.hungry_hover_override = -1
	_main._on_session_usage(92.0, now + 2.0 * 3600.0)
	await _wait(9.0)   # 等她變胖演完
	await _save("speak_lv4.png")
	_main.hen.set_nap("limit", true)
	await _wait(4.0)
	await _save("dream.png")
	quit(0)
