extends SceneTree
## Debug: save the first-launch "Choose a pet for eating Claude tokens" window (StarterPicker) as PNGs. Does not touch the
## player's save. Needs a window (not --headless):
##   godot --path godot -s res://tests/starter_picker_shot.gd -- <out dir> [--ui-scale=2]
## Writes, for each language (zh / en / ja / ko):
##   full_<lang>.png  Full Game list, 2 agents (Claude + Antigravity), step 1: Hen selected, "Next (1/2)"
##   demo_<lang>.png  Demo list, same step
## and full_en_picked.png (another pet clicked: gold frame + tick moves), full_en_step2.png (after Next: Antigravity,
## Hen selected again, "Start with this one").

var _out := ""
var _ui := 1.0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else OS.get_user_data_dir()
	DirAccess.make_dir_recursive_absolute(_out)
	for a in args:
		if a.begins_with("--ui-scale="):
			_ui = maxf(float(a.trim_prefix("--ui-scale=")), 1.0)
	_run.call_deferred()


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


func _open(demo: bool) -> StarterPicker:
	AppConfig._demo_arg = demo
	var prizes := PrizeTable.new(AppConfig.repo_root().path_join("prizes.json"))
	var p := StarterPicker.new()
	p.setup(StarterPicker.eligible(prizes), "res://assets/sprites/hen/", PrizeTable.ACCESSORY_DIR, ["claude", "antigravity"])
	get_root().add_child(p)
	p.open_on(0, _ui)
	return p


func _save(win: Window, name: String) -> void:
	var path := _out.path_join(name)
	win.get_texture().get_image().save_png(path)
	print("[shot] %s  %s" % [path, win.size])


func _run() -> void:
	for lang in ["zh", "en", "ja", "ko"]:
		Lang.apply(lang)
		for demo in [false, true]:
			var p := _open(demo)
			await _wait(12)
			_save(p, "%s_%s.png" % ["demo" if demo else "full", lang])
			if lang == "en" and not demo:
				p.select("char_capybara")
				await _wait(6)
				_save(p, "full_en_picked.png")
				p._go.pressed.emit()
				await _wait(6)
				_save(p, "full_en_step2.png")
			p.queue_free()
			await _wait(2)
	AppConfig._demo_arg = null
	quit()
