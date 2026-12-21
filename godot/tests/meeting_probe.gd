extends SceneTree
## 會議模式實機檢查（2026-11-27）：開 Main（tail 模式＋空的事件檔，不讀真的用量），藏起來 → 視窗在畫面外、有小圖示、音效停；
## 時間到 → 放回原處、小圖示拿掉。要開視窗（不能 --headless）：
##   godot --path godot -s res://tests/meeting_probe.gd -- --events=<空的 jsonl> --from-start --no-session --heartbeat=99999 --mute
var _main: Node
var _fails := 0

func _check(cond: bool, msg: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + msg)
	if not cond:
		_fails += 1

func _init() -> void:
	_main = load("res://scenes/Main.tscn").instantiate()
	get_root().add_child(_main)
	_run.call_deferred()

func _run() -> void:
	current_scene = _main
	await create_timer(1.6).timeout
	var before := DisplayServer.window_get_position()
	_main._start_meeting(30)
	await create_timer(0.4).timeout
	_check(DisplayServer.window_get_position().x < -10000, "藏起來：視窗在畫面外（%s）" % DisplayServer.window_get_position())
	_check(_main._meeting_tray != null and _main._meeting_tray.is_inside_tree(), "有小圖示（%s）" % (_main._meeting_tray.tooltip if _main._meeting_tray else ""))
	_check(Sfx.hush, "音效停")
	_main._meeting_until = Time.get_unix_time_from_system() - 1.0
	await create_timer(0.3).timeout
	_check(DisplayServer.window_get_position() == before, "時間到：放回原處（%s → %s）" % [before, DisplayServer.window_get_position()])
	_check(_main._meeting_tray == null and not Sfx.hush, "小圖示拿掉、音效恢復")
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)
