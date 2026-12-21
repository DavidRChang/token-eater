extends SceneTree
## Custom pet packs (CustomPets.gd, 2026-12-12) headless test. Everything lives in a temp folder under user://
## (fake home, fake data dir with custom_pets/), nothing of the player's is touched.
##   godot --headless --path godot -s res://tests/test_custom_pets.gd
## Prints "ALL OK" and exits 0 when everything passes; any failure prints FAIL and exits 1.
##  [1] scan: one-picture pack, 4-frame strip + own nest, lv1..lv4, full rig (walk, subagent babies, home); pet.json fields
##  [2] bad packs are skipped: broken JSON, no art, corrupt / empty / zero-byte PNG, bad anchors, ".." names
##  [3] CoopHen (side window): wears each pack, Lv1-4, own home, walk art, babies, back to the hen
##  [4] Main: equipped custom pet survives save + reload, Pets tab cards with the Custom tag + folder button
##  [5] demo mode lists custom pets too; they are never rolled
##  [6] folder deleted while equipped: Reload at run time and a fresh load both fall back to the default hen

var _fails := 0
var _tmp := ""
var _env := {}


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _init() -> void:
	_run.call_deferred()


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _put(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


## A w x h PNG: transparent, with a filled box, and a red marker column on the box's left edge (to see flips).
func _png(path: String, w: int, h: int, box := Rect2i(), color := Color(0.3, 0.6, 0.9)) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var b := Rect2i(0, 0, w, h) if box.size == Vector2i.ZERO else box
	img.fill_rect(b, color)
	img.fill_rect(Rect2i(b.position, Vector2i(maxi(b.size.x / 8, 1), b.size.y)), Color.RED)
	img.save_png(path)


func _rm(dir: String) -> void:
	var da := DirAccess.open(dir)
	if da == null:
		return
	for d in da.get_directories():
		_rm(dir.path_join(d))
	for f in da.get_files():
		da.remove(f)
	DirAccess.remove_absolute(dir)


func _anchors(broken := false) -> String:
	var levels := {}
	for lv in range(1, 5):
		var a := {"neck": [38, 34], "hat": [40, 14], "eye": [44, 22], "beak": [56, 30], "back": [20, 38], "chest": [46, 42]}
		if broken and lv == 3:
			a.erase("beak")
		levels[str(lv)] = a
	return JSON.stringify({"unit": 64, "levels": levels})


## Red marker on the left or right half of what is drawn in a 256 cell?
func _marker_side(tex: Texture2D) -> String:
	var img := tex.get_image()
	var used := img.get_used_rect()
	var y := used.position.y + used.size.y / 2
	var l := img.get_pixel(used.position.x, y)
	var r := img.get_pixel(used.end.x - 1, y)
	if l.r > 0.9 and l.g < 0.2:
		return "left"
	if r.r > 0.9 and r.g < 0.2:
		return "right"
	return "none"


func _make_packs(root: String) -> void:
	# one picture, pet.json with every field
	_png(root.path_join("blob/pet.png"), 40, 48)
	_put(root.path_join("blob/pet.json"), JSON.stringify({"name": "Blobby", "author": "Ian", "facing": "right", "scale": 1.2}))
	# same picture, no pet.json: defaults (name = folder, facing left)
	_png(root.path_join("blob_left/pet.png"), 40, 48)
	# 4-frame strip + its own home (not the hen's canvas size)
	_png(root.path_join("strip/pet.png"), 256, 64)
	_png(root.path_join("strip/nest.png"), 200, 100, Rect2i(10, 40, 180, 60), Color(0.4, 0.8, 0.4))
	_png(root.path_join("strip/nest_front.png"), 200, 100, Rect2i(10, 70, 180, 30), Color(0.2, 0.6, 0.2))
	# lv1..lv4
	for lv in range(1, 5):
		_png(root.path_join("levels/lv%d.png" % lv), 100, 100, Rect2i(50 - 10 * lv, 100 - 20 * lv, 20 * lv, 20 * lv))
	# full rig + home + walk + subagent babies
	var full := root.path_join("fullrig")
	_put(full.path_join("rig/anchors.json"), _anchors())
	_put(full.path_join("pet.json"), JSON.stringify({"name": "Rigged", "accessories": true}))
	for lv in range(1, 5):
		_png(full.path_join("rig/body_%d.png" % lv), 256, 256, Rect2i(40, 120, 170, 136))
		_png(full.path_join("rig/head_%d.png" % lv), 256, 256, Rect2i(120, 30, 90, 100))
		_png(full.path_join("walk_lv%d.png" % lv), 1024, 256, Rect2i(40, 60, 170, 196))
	_put(full.path_join("walk.json"), JSON.stringify({"cell": 256, "stand_frame": 1, "walk": {
		"1": {"frames": 4, "scale": 1.0}, "2": {"frames": 4, "scale": 1.0}, "3": {"frames": 4, "scale": 0.95}, "4": {"frames": 4, "scale": 0.9}}}))
	for n in CustomPets.SUBAGENT:
		_png(full.path_join(n), 128, 128, Rect2i(20, 20, 80, 100))
	_png(full.path_join("nest.png"), 512, 256, Rect2i(30, 120, 450, 128), Color(0.8, 0.7, 0.3))
	# ---- bad packs
	_png(root.path_join("badjson/pet.png"), 40, 48)
	_put(root.path_join("badjson/pet.json"), "{ \"name\": oops")
	DirAccess.make_dir_recursive_absolute(root.path_join("noart"))
	_put(root.path_join("corrupt/pet.png"), "this is not a png")
	_put(root.path_join("zero/pet.png"), "")
	var blank := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	DirAccess.make_dir_recursive_absolute(root.path_join("blank"))
	blank.save_png(root.path_join("blank/pet.png"))
	_png(root.path_join("missing_lv/lv1.png"), 64, 64)   # lv2..4 missing
	_put(root.path_join("badrig/rig/anchors.json"), _anchors(true))
	for lv in range(1, 5):
		_png(root.path_join("badrig/rig/body_%d.png" % lv), 256, 256)
	_put(root.path_join("nobody/rig/anchors.json"), _anchors())   # anchors but no body pictures
	_png(root.path_join("..evil/pet.png"), 40, 48)                # folder name with ".."
	_png(root.path_join(".hidden/pet.png"), 40, 48)
	# good pack with broken extras: still loads, extras fall back
	_png(root.path_join("extras/pet.png"), 40, 48)
	_put(root.path_join("extras/nest.png"), "nope")
	_put(root.path_join("extras/walk.json"), "[1, 2")
	_png(root.path_join("extras/subagent_stand.png"), 64, 64)    # step / sit missing


func _run() -> void:
	_tmp = OS.get_user_data_dir().path_join("test_custom_pets")
	_rm(_tmp)
	DirAccess.make_dir_recursive_absolute(_tmp)
	for k in ["HOME", "USERPROFILE", "CLAUDE_CONFIG_DIR", "CODEX_HOME", "GROK_HOME", "ANTIGRAVITY_HOME"]:
		_env[k] = OS.get_environment(k)
	var home := _tmp.path_join("home")
	DirAccess.make_dir_recursive_absolute(home)
	OS.set_environment("HOME", home)
	OS.set_environment("USERPROFILE", home)
	OS.set_environment("CLAUDE_CONFIG_DIR", home.path_join(".claude"))
	OS.set_environment("CODEX_HOME", home.path_join(".codex"))
	OS.set_environment("GROK_HOME", home.path_join(".grok"))
	OS.set_environment("ANTIGRAVITY_HOME", home.path_join(".gemini/antigravity"))
	var data := _tmp.path_join("data")
	var root_dir := data.path_join(CustomPets.FOLDER)
	_make_packs(root_dir)
	_test_scan(root_dir)
	_test_bad(root_dir)
	await _test_coop(root_dir)
	await _test_main(data, root_dir)
	for k in _env:
		if String(_env[k]) == "":
			OS.unset_environment(k)
		else:
			OS.set_environment(k, _env[k])
	_rm(_tmp)
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)


func _pack(packs: Array, id: String) -> Dictionary:
	for p: Dictionary in packs:
		if String(p.id) == id:
			return p
	return {}


func _test_scan(root_dir: String) -> void:
	print("[1] scan: the good packs")
	var packs := CustomPets.scan(root_dir)
	var ids := packs.map(func(p: Dictionary) -> String: return String(p.id))
	ids.sort()
	_check(ids == ["blob", "blob_left", "extras", "fullrig", "levels", "strip"], "6 good packs found, bad ones left out (%s)" % [ids])
	var blob := _pack(packs, "blob")
	_check(not blob.is_empty() and blob.name == "Blobby" and blob.author == "Ian" and blob.facing == "right" and is_equal_approx(blob.scale, 1.2)
		and blob.mode == "simple" and blob.accessories == false and blob.item_id == "custom:blob", "pet.json: name, author, facing, scale read; accessories off by default for a picture pack")
	var left := _pack(packs, "blob_left")
	_check(not left.is_empty() and left.name == "blob_left" and left.facing == "left" and is_equal_approx(left.scale, 1.0), "no pet.json: name = folder, facing left, scale 1")
	if blob.is_empty() or left.is_empty():
		return
	var rig := CustomPets.rig_data(String(blob.dir))
	var ok := rig.size() > 0
	var grow := true
	var last := 0
	for lv in range(1, 5):
		var tex: Texture2D = rig.get("bodies", {}).get(lv)
		ok = ok and tex is ImageTexture and tex.get_size() == Vector2(256, 256) and (rig.anchors as Dictionary).has(str(lv))
		if tex == null:
			continue
		var used := tex.get_image().get_used_rect()
		ok = ok and used.end.y == 256 and absi(used.get_center().x - 128) <= 1   # sits on the cell floor, centred
		grow = grow and used.size.y > last
		last = used.size.y
	_check(ok, "one picture: Lv1-4 bodies are 256 px runtime ImageTextures on the cell floor, anchors for every level")
	_check(grow and last == 244, "one picture: grows Lv1 -> Lv4 (Lv4 fills the cell: %d px)" % last)
	_check(is_equal_approx(float(rig.anchors["1"].get("scale", 1.0)), 1.2), "pet.json scale 1.2 -> rig scale")
	_check(_marker_side(rig.bodies[1]) == "left", "facing right: used as drawn")
	_check(_marker_side(CustomPets.rig_data(String(left.dir)).bodies[1]) == "right", "facing left (default): mirrored to the rig's direction")
	_check(CustomPets.thumb(String(blob.dir)) is ImageTexture, "Pets tab thumbnail made")
	var strip := _pack(packs, "strip")
	var srig := CustomPets.rig_data(String(strip.dir))
	_check(not strip.is_empty() and srig.bodies.size() == 4 and (srig.bodies[1] as Texture2D).get_image().get_used_rect().size.x < 250,
		"4-frame strip (width >= height x 3): cut into 4 levels")
	_check(strip.nest == true and CustomPets.exists(String(strip.dir) + "nest.png") and CustomPets.exists(String(strip.dir) + "nest_front.png")
		and CustomPets.load_tex(String(strip.dir) + "nest.png").get_size() == Vector2(512, 256), "strip pack: own nest + nest_front, fitted to the 512 x 256 nest canvas")
	var nest_used := CustomPets.load_tex(String(strip.dir) + "nest.png").get_image().get_used_rect()
	_check(nest_used.end.y == 248 and absi(nest_used.get_center().x - 256) <= 1, "fitted nest sits where the straw nest sits (%s)" % [nest_used])
	var levels := _pack(packs, "levels")
	var lrig := CustomPets.rig_data(String(levels.dir))
	var h1: int = (lrig.bodies[1] as Texture2D).get_image().get_used_rect().size.y
	var h4: int = (lrig.bodies[4] as Texture2D).get_image().get_used_rect().size.y
	_check(not levels.is_empty() and h4 == 244 and absi(h1 - 61) <= 1, "lv1..lv4.png: the sizes the artist drew are kept (Lv1 %d px, Lv4 %d px)" % [h1, h4])
	var full := _pack(packs, "fullrig")
	var frig := CustomPets.rig_data(String(full.dir))
	_check(not full.is_empty() and full.mode == "rig" and full.accessories == true and full.walk == true and full.subagent == true and full.nest == true
		and frig.heads.size() == 4 and frig.bodies.size() == 4, "full rig pack: rig, home, walk, subagent babies all loaded")
	_check(HenWalkSwap.has_art(String(full.dir), true) and HenWalkSwap.load_art(String(full.dir), true).get("walk", {}).size() == 4,
		"full rig pack: HenWalkSwap finds its walk art")
	_check(not HenWalkSwap.has_art(String(blob.dir), true) and HenWalkSwap.load_art(String(blob.dir), true).is_empty(), "no walk strips: no walk art (window slide)")
	var extras := _pack(packs, "extras")
	_check(not extras.is_empty() and extras.nest == false and extras.walk == false and extras.subagent == false
		and not CustomPets.exists(String(extras.dir) + "nest.png"), "broken extras (nest, walk.json, 1 of 3 babies): pet still loads, extras fall back")
	_check(ResourceLoader.exists("res://assets/sprites/hen/nest.png") and CustomPets.exists("res://assets/sprites/hen/nest.png")
		and CustomPets.load_tex("res://assets/sprites/hen/nest.png") == load("res://assets/sprites/hen/nest.png"), "res:// paths still go through ResourceLoader")


func _test_bad(root_dir: String) -> void:
	print("[2] bad packs are skipped")
	var packs := CustomPets.scan(root_dir)
	for id in ["badjson", "noart", "corrupt", "zero", "blank", "missing_lv", "badrig", "nobody", "..evil", ".hidden"]:
		_check(_pack(packs, id).is_empty() and CustomPets.rig_data(root_dir.path_join(id) + "/").is_empty(), "\"%s\" skipped" % id)
	_check(not CustomPets.valid_id("..") and not CustomPets.valid_id("../up") and not CustomPets.valid_id("a/b") and not CustomPets.valid_id("a\\b")
		and not CustomPets.valid_id("C:evil") and not CustomPets.valid_id("") and not CustomPets.valid_id(".git") and CustomPets.valid_id("My Pet-2_ok")
		and CustomPets.valid_id("小貓"), "folder names: path parts refused, normal names (spaces, unicode) fine")
	_check(CustomPets.pack_dir(root_dir, "../../home") == "" and CustomPets.pack_dir(root_dir, "blob").begins_with(root_dir), "pack_dir never leaves the custom pets folder")
	_check(not CustomPets.exists(root_dir.path_join("blob/../../home/secret.png")) and CustomPets.load_tex(root_dir.path_join("blob/../fullrig/nest.png")) == null,
		"a path with .. in it finds nothing")
	var prizes := PrizeTable.new(AppConfig.repo_root().path_join("prizes.json"))
	var n_items := prizes.items.size()
	var inv := Inventory.new("")
	prizes.refresh_custom_pets(inv, root_dir)
	_check(prizes.custom_pets.size() == 6 and prizes.items.size() == n_items and prizes.by_id.has("custom:blob") and not prizes.by_id.has("custom:../blob"),
		"PrizeTable: 6 custom pets in by_id, the drop catalogue untouched")
	inv.equipped["character"] = "custom:../blob"
	_check(HenLook.char_dir(AppConfig.new(), prizes, inv.equipped) == "", "a saved id with .. in it resolves to the default hen")
	inv.equipped["character"] = ""
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var rolled_custom := false
	for i in 400:
		rolled_custom = rolled_custom or PrizeTable.is_custom(prizes.roll(rng))
	_check(not rolled_custom and prizes.steam_def_of("custom:blob") == 0, "custom pets are never rolled and have no Steam itemdef")
	_check(inv.is_unlocked("custom:blob") and inv.can_wear(prizes.by_id["custom:blob"]) and not inv.can_add_to_craft(prizes, [], "custom:blob")
		and inv.total_items() == 0 and not inv.to_json().items.has("custom:blob"), "Inventory: custom pet is unlocked, wearable, not craftable, not saved as an item")


func _test_coop(root_dir: String) -> void:
	print("[3] CoopHen (side window)")
	var cfg := AppConfig.new()
	var prizes := PrizeTable.new(AppConfig.repo_root().path_join("prizes.json"))
	prizes.refresh_custom_pets(null, root_dir)
	var coop := CoopHen.new()
	coop.setup(cfg, {"id": "claude|test", "service": "claude", "dir": _tmp.path_join("home/.claude2"), "letter": "B", "order": 1, "label": "Claude B"})
	root.add_child(coop)
	await process_frame
	var hen_nest: Texture2D = coop.nest.texture
	var blob_dir := root_dir.path_join("blob") + "/"
	coop.apply_outfit({"character": "custom:blob"}, prizes, "none")
	_check(coop.hen.character_dir() == blob_dir and coop.hen.has_rig(), "wears the one-picture pet (rig built from pet.png)")
	var ok := true
	for lv in range(1, 5):
		coop.hen.on_snapshot(lv, 0.0)
		await process_frame
		ok = ok and coop.hen.shown_level() == lv and coop.hen._rig.level == lv and coop.hen._rig._body.texture == CustomPets.rig_data(blob_dir).bodies[lv] \
			and coop.hen._rig.body_box(lv).size.y > 100.0
	_check(ok, "renders at Lv1, Lv2, Lv3, Lv4 with that level's picture")
	_check(coop.nest.texture == hen_nest and not coop.hen._walk_ok, "no nest.png / walk strips: straw nest, slides instead of walking")
	_check(coop._chicks.textures().get("stand") == load("res://assets/sprites/hen/chick_stand.png"), "no subagent art: default chicks")
	coop.hen.on_snapshot(1, 0.0)
	var q := coop.hen.queue
	_check(q != null and coop.hen.hit_rect().size.y > 10.0, "hit rect / coin queue alive on the custom rig")
	var strip_dir := root_dir.path_join("strip") + "/"
	coop.apply_outfit({"character": "custom:strip"}, prizes, "none")
	_check(coop.hen.character_dir() == strip_dir and coop.nest.texture == CustomPets.load_tex(strip_dir + "nest.png") and coop.nest.texture != hen_nest
		and coop.nest_front.texture == CustomPets.load_tex(strip_dir + "nest_front.png") and not coop.nest_front.region_enabled, "strip pet: home swapped to its nest.png + nest_front.png")
	var levels_dir := root_dir.path_join("fullrig") + "/"   # nest.png only, no nest_front.png
	var made: Texture2D = CustomPets.load_tex(levels_dir + "nest_front.png")
	_check(made != null and made != load("res://assets/sprites/hen/nest_front.png") and made.get_image().get_used_rect().position.y > 120
		and made.get_image().get_used_rect().end.y == 248, "nest.png without nest_front.png: the front is cut from the pack's own home, not the straw nest")
	var full_dir := root_dir.path_join("fullrig") + "/"
	coop.apply_outfit({"character": "custom:fullrig", "hat": "hat_crown"}, prizes, "none")
	_check(coop.hen.character_dir() == full_dir and coop.hen._walk_ok and coop.nest.texture == CustomPets.load_tex(full_dir + "nest.png")
		and coop._chicks.textures().get("stand") == CustomPets.load_tex(full_dir + "subagent_stand.png"), "full rig pet: own home, walk art, own subagent babies")
	coop.apply_outfit({"character": ""}, prizes, "none")
	_check(coop.hen.character_dir() == "" and coop.nest.texture == hen_nest and coop._chicks.textures().get("stand") == load("res://assets/sprites/hen/chick_stand.png"),
		"back to the default hen: straw nest, chicks")
	coop.apply_outfit({"character": "custom:nope"}, prizes, "none")
	_check(coop.hen.character_dir() == "" and coop.hen.has_rig(), "an id with no folder: default hen")
	coop.queue_free()
	await process_frame


func _test_main(data: String, root_dir: String) -> void:
	print("[4] Main: equipped custom pet survives save + reload")
	AppConfig._data_arg = data
	_put(data.path_join("window.json"), JSON.stringify({"agents": {"claude": true}, "agents_picked": true}))
	# a save written by an earlier run: the main hen wears the strip pet
	var seed_inv := Inventory.new(data.path_join("inventory.json"))
	seed_inv.equipped["character"] = "custom:strip"
	seed_inv.save()
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	get_root().add_child(main)
	await _wait(0.4)
	current_scene = main
	var strip_dir := root_dir.path_join("strip") + "/"
	var inv: Inventory = main.source.inventory
	var prizes: PrizeTable = main.source.prizes
	_check(prizes.custom_pets.size() == 6 and prizes.custom_root() == root_dir, "Main found the 6 packs in <data_dir>/custom_pets")
	_check(String(inv.outfit_of(main._main_key()).get("character", "")) == "custom:strip" and main.hen.character_dir() == strip_dir and main.hen.has_rig(),
		"loaded save: main hen is the custom pet")
	_check(main.nest.texture == CustomPets.load_tex(strip_dir + "nest.png"), "main window home = the pack's nest.png")
	var ok := true
	for lv in range(1, 5):
		main.hen.on_snapshot(lv, 0.0)
		await process_frame
		ok = ok and main.hen._rig.level == lv and main.hen._rig._body.texture == CustomPets.rig_data(strip_dir).bodies[lv]
	_check(ok, "main hen renders Lv1-4 of the strip")
	main.hen.on_snapshot(1, 0.0)
	# switch pets through the same path the Pets tab uses, then read the save back
	main._on_equip_requested("character", prizes.by_id["custom:blob"])
	var blob_dir := root_dir.path_join("blob") + "/"
	var disk := Inventory.new(data.path_join("inventory.json"))
	disk.load()
	_check(main.hen.character_dir() == blob_dir and "custom:blob" in [String(disk.equipped.get("character", ""))] + disk.equipped_by.values().map(func(e): return String(e.get("character", ""))),
		"Pets tab click: switched to the other custom pet and saved")

	print("    Pets tab")
	main._open_dashboard()
	await process_frame
	main._dash._set_tab(Dashboard.TAB_PETS)
	await process_frame
	var page: Node = main._dash._pages[Dashboard.TAB_PETS]
	var tags := page.find_children("RarityTag", "Label", true, false).filter(func(l: Label) -> bool: return l.text == Lang.t("自訂"))
	_check(tags.size() == 6, "6 custom cards carry the Custom tag (%d)" % tags.size())
	var open_btn := page.find_child("OpenCustomPets", true, false) as Button
	var reload_btn := page.find_child("ReloadCustomPets", true, false) as Button
	_check(open_btn != null and reload_btn != null and not open_btn.disabled, "\"Open Custom Pets Folder\" + \"Reload\" buttons are on the Pets tab")
	var fresh := _tmp.path_join("fresh_data").path_join(CustomPets.FOLDER)
	_check(not DirAccess.dir_exists_absolute(fresh) and CustomPets.open_folder(fresh) == fresh and DirAccess.dir_exists_absolute(fresh),
		"open_folder creates the folder when it is missing")
	_check(main._dash._pet_unlocked(prizes.by_id["custom:blob"]) and main._dash._pet_items().filter(func(it: Dictionary) -> bool: return PrizeTable.is_custom(it)).is_empty(),
		"custom pets are unlocked and stay out of the \"Unlocked N / M\" count")

	print("[5] demo mode")
	AppConfig._demo_arg = true
	var demo_prizes := PrizeTable.new(AppConfig.repo_root().path_join("prizes.json"))
	var demo_inv := Inventory.new("")
	demo_prizes.refresh_custom_pets(demo_inv, root_dir)
	_check(demo_prizes.custom_pets.size() == 6 and demo_inv.is_unlocked("custom:fullrig") and PrizeTable.in_demo(demo_prizes.by_id["custom:fullrig"]),
		"demo: custom pets load and are usable too")
	AppConfig._demo_arg = false

	print("[6] folder deleted while equipped")
	_rm(root_dir.path_join("blob"))
	main._dash.custom_pets_reload_requested.emit()
	await process_frame
	_check(main.hen.character_dir() == "" and main.hen.has_rig() and String(inv.outfit_of(main._main_key()).get("character", "")) == "",
		"Reload at run time: main hen is the default hen again")
	_check(prizes.custom_pets.size() == 5 and not prizes.by_id.has("custom:blob") and not inv.is_unlocked("custom:blob"), "the deleted pack is gone from the list")
	_check(main.nest.texture == load("res://assets/sprites/hen/nest.png"), "straw nest is back")
	# the same thing at start-up: a save that still names a pack whose folder is gone
	var p2 := data.path_join("inventory_gone.json")
	var old := Inventory.new(p2)
	old.set_accounts(["claude|a", "claude|b"], "claude|a")
	old.equipped["character"] = "custom:blob"
	old.equipped_by["claude|b"] = Inventory._empty_equipped()
	old.equipped_by["claude|b"]["character"] = "custom:blob"
	old.equipped_by["claude|b"]["hat"] = "hat_crown"
	old.items["hat_crown"] = 1
	old.save()
	var again := Inventory.new(p2)
	again.load()
	var prizes2 := PrizeTable.new(AppConfig.repo_root().path_join("prizes.json"))
	var changed := prizes2.refresh_custom_pets(again, root_dir)
	_check(changed and String(again.outfit_of("claude|a").get("character", "x")) == "" and String(again.outfit_of("claude|b").get("character", "x")) == ""
		and String(again.outfit_of("claude|b").get("hat", "")) == "hat_crown", "fresh load: both hens fall back to the default hen, the rest of the outfit stays")
	var saved := Inventory.new(p2)
	saved.load()
	_check(String(saved.equipped.get("character", "x")) == "" and HenLook.char_dir(AppConfig.new(), prizes2, saved.equipped) == "", "and the save file is cleaned up")
	main._dash.close()
	main.queue_free()
	await _wait(0.2)
