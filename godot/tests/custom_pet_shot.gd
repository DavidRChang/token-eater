extends SceneTree
## Visual check for custom pet packs (CustomPets.gd, 2026-12-12): makes two sample packs in <data-dir>/custom_pets/,
## boots the real Main off-screen, wears each one and saves every level as a PNG, then saves the Pets tab.
## Needs a window (not --headless):
##   godot --path godot -s res://tests/custom_pet_shot.gd -- --events=<empty jsonl> --from-start --no-session
##       --heartbeat=99999 --mute --data-dir=<temp folder> --shot-out=<folder>
## Sample packs: "duckling" = one picture (the duck's baby art copied out as pet.png), "slime" = a 4-frame pixel strip
## with its own nest.png (a tiny code-drawn placeholder, only for this check).
## Saves <pack>_lv{1..4}.png (main window, with the home) and pets_tab.png. The player's save is not touched (--data-dir).

var _main: Node
var _out := ""


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot-out="):
			_out = a.trim_prefix("--shot-out=")
	if _out == "" or AppConfig.data_dir() == AppConfig.repo_root():
		push_error("needs --shot-out=<folder> and --data-dir=<temp folder>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	_make_packs(AppConfig.data_dir().path_join(CustomPets.FOLDER))
	_main = load("res://scenes/Main.tscn").instantiate()
	get_root().add_child(_main)
	_run.call_deferred()


func _make_packs(root_dir: String) -> void:
	var duck := root_dir.path_join("duckling")
	DirAccess.make_dir_recursive_absolute(duck)
	(load("res://assets/sprites/characters/duck/subagent_sit.png") as Texture2D).get_image().save_png(duck.path_join("pet.png"))
	var f := FileAccess.open(duck.path_join("pet.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"name": "Duckling", "author": "sample", "facing": "left"}))
	f.close()
	var slime := root_dir.path_join("slime")
	DirAccess.make_dir_recursive_absolute(slime)
	var strip := Image.create_empty(128, 32, false, Image.FORMAT_RGBA8)
	var ink := Color("#2B1B17")
	for i in 4:
		var w := 14 + i * 5
		var h := 12 + i * 4
		var x := i * 32 + (32 - w) / 2
		strip.fill_rect(Rect2i(x - 1, 31 - h, w + 2, h + 1), ink)
		strip.fill_rect(Rect2i(x, 32 - h, w, h - 1), Color("#6fd08c"))
		strip.fill_rect(Rect2i(x + 2, 32 - h + 1, w / 3, 2), Color("#c9f5d4"))
		strip.fill_rect(Rect2i(x + 3, 32 - h + 5, 2, 3), ink)   # eye (the strip faces left)
	strip.save_png(slime.path_join("pet.png"))
	var nest := Image.create_empty(128, 64, false, Image.FORMAT_RGBA8)
	nest.fill_rect(Rect2i(8, 40, 112, 22), ink)
	nest.fill_rect(Rect2i(10, 42, 108, 18), Color("#7a5cc4"))
	nest.fill_rect(Rect2i(10, 42, 108, 4), Color("#a58be6"))
	nest.save_png(slime.path_join("nest.png"))


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _offscreen() -> void:
	_main._parked = false
	var right := 0
	for s in DisplayServer.get_screen_count():
		right = maxi(right, DisplayServer.screen_get_position(s).x + DisplayServer.screen_get_size(s).x)
	DisplayServer.window_set_position(Vector2i(right + 200, 0))


func _save(tag: String) -> void:
	if _main._ticket_prop != null:
		_main._ticket_prop.visible = false
	await RenderingServer.frame_post_draw
	var img := get_root().get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	img.save_png(_out.path_join("%s.png" % tag))
	print("[shot] %s.png (%dx%d)" % [tag, img.get_width(), img.get_height()])


func _run() -> void:
	current_scene = _main
	_offscreen()
	await _wait(4.0)
	_offscreen()
	var inv: Inventory = _main.source.inventory
	var prizes: PrizeTable = _main.source.prizes
	print("[shot] custom pets: %s" % [prizes.custom_pets.map(func(it: Dictionary) -> String: return String(it.id))])
	var ok := prizes.custom_pets.size() == 2
	for id in ["duckling", "slime"]:
		var item: Dictionary = prizes.by_id.get(CustomPets.ID_PREFIX + id, {})
		if item.is_empty() or not inv.equip("character", item, _main._main_key()):
			print("FAIL cannot wear " + id)
			ok = false
			continue
		_main._apply_equipment("none")
		ok = ok and CustomPets.is_custom(_main.hen.character_dir())
		for lv in range(1, 5):
			_main.hen.on_snapshot(lv, 0.0)
			await _wait(0.8)
			await _save("%s_lv%d" % [id, lv])
	_main.hen.on_snapshot(2, 0.0)
	_main._open_dashboard()
	await _wait(0.5)
	_main._dash._set_tab(Dashboard.TAB_PETS)
	await _wait(0.8)
	await RenderingServer.frame_post_draw
	_main._dash.get_texture().get_image().save_png(_out.path_join("pets_tab.png"))
	print("[shot] pets_tab.png")
	print("ALL OK" if ok else "FAIL")
	quit(0 if ok else 1)
