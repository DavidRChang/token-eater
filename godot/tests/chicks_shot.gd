extends SceneTree
## 審圖：開 Main（tail 模式＋空的事件檔，不讀真的用量），叫 N 隻小雞跑進來，坐好後存主視窗的 PNG（2026-11-27）。要開視窗：
##   godot --path godot -s res://tests/chicks_shot.gd -- --events=<空的 jsonl> --from-start --no-session --heartbeat=99999 --mute --chicks-shot=<png> [--chicks=3]
var _main: Node
var _out := ""

func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--chicks-shot="):
			_out = a.trim_prefix("--chicks-shot=")
	_main = load("res://scenes/Main.tscn").instantiate()
	get_root().add_child(_main)
	_run.call_deferred()

func _run() -> void:
	current_scene = _main
	if _main._chicks.count() == 0 and _main._chicks._want == 0:
		_main._chicks.set_count(3)
	await create_timer(4.0).timeout
	var img := get_root().get_texture().get_image()
	img.save_png(_out)
	print("[chicks_shot] %d 隻 → %s" % [_main._chicks.count(), _out])
	quit()
