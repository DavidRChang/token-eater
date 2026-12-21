extends SceneTree
## 審圖：免費重置券（2026-11-20）存成一串 PNG，不用真的有券、真的用完額度。要開視窗，不能 --headless：
##   godot --path godot -s res://tests/ticket_shot.gd -- --events=<空的 jsonl> --from-start --no-session --heartbeat=99999 --fake-reset=2 --ticket-out=<目錄> [--lang=en]
## 輸出（背景透明）：nest_lv1..4.png（窩裡那張）、fly_lv1..4_00..NN.png（繞她飛一圈，每 FLY_STEP 秒一張）、tip.png（點券的氣泡）、
## nap_show.png（額度用完：券繞她飛、她打呵欠）、nap.png（睡著、鬧鐘、提示多一句）、nap_tip.png（睡著時點提示開的氣泡）。
const FLY_STEP := 0.1

var _main: Node
var _out := ""


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ticket-out="):
			_out = a.trim_prefix("--ticket-out=")
	if _out == "":
		push_error("需要 --ticket-out=<目錄>")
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
	_main._ticket_next_fly = 1e12   # 自己排：不要讓 10 分鐘一圈在中間插進來
	await _wait(2.0)
	for lv in range(1, 5):
		_main.hen.on_snapshot(lv, 0.5)
		await _wait(0.8)
		await _save("nest_lv%d.png" % lv)
		if not _main._fly_ticket_around():
			print("[shot] Lv%d 券飛不起來（她不在窩裡？）" % lv)
			continue
		var i := 0
		while _main._ticket_fly_tw != null:
			await _save("fly_lv%d_%02d.png" % [lv, i])
			i += 1
			await _wait(FLY_STEP)
		await _wait(0.5)
	_main.hen.on_snapshot(2, 0.5)
	await _wait(0.8)
	_main._toggle_ticket_tip()
	await _wait(0.3)
	await _save("tip.png")
	_main._close_ticket_tip()
	_main._on_limit_nap(true, Time.get_unix_time_from_system() + 2.0 * 3600.0, false)
	await _wait(_main.NAP_DELAY_SEC + _main.TICKET_ORBIT_SEC * 0.45)
	await _save("nap_show.png")
	await _wait(_main.TICKET_ORBIT_SEC + 3.0)
	await _save("nap.png")
	_main._toggle_ticket_tip()
	await _wait(0.3)
	await _save("nap_tip.png")
	quit(0)
