extends SceneTree
## Every pet sleeps under its own quilt + swapping pets while asleep + front-facing accessories (2026-12-14 David:
## "I couldn't swap my pet when it was sleeping"; "the bowtie looks crooked ... the octopus is facing us"), headless:
##   godot --headless --path godot -s res://tests/test_bedtime.gd
## Everything runs in a temp folder (HOME / USERPROFILE / CLAUDE_CONFIG_DIR / CODEX_HOME / GROK_HOME / ANTIGRAVITY_HOME
## point at fakes, saves go to a temp --data-dir): the player's own folders and saves are not touched.
## [1] art: all 10 pets have characters/<dir>/bedtime.png (256 x 256, hem on row BED_BOTTOM like hen_bedtime.png,
##     no chroma-key colour left on the edge)
## [2] real Main with two hens, both asleep (waiting for a session): equip a pet from the Pets tab path
##     (Inventory.equip + _apply_outfit_of) -> the sprite under the quilt changes at once, un-tinted, the home changes,
##     the hen stays hidden; back to the Hen -> hen_bedtime.png with the feather tint again; same for the side window;
##     _apply_all_outfits repaints both
## [3] front-facing accessories: Inkbox (anchors "front_facing": true) wears neck_bow_front.png, centred and not
##     tilted, on every level; the hen and a side-facing pet keep neck_bow.png
## Prints "ALL OK" and exits 0 when everything passes; FAIL lines and exit 1 otherwise.

const PETS := ["pony", "bunny", "inkbox", "sheep", "duck", "capybara", "dragon", "bot", "axolotl", "corgi"]
const GREEN_KEYED := ["inkbox", "axolotl"]   # drawn on #00FF00 (the rest on #FF00FF)
const CHAR_DIR := "res://assets/sprites/characters/"
const HEN_BED := "res://assets/sprites/hen/hen_bedtime.png"
const ACC_DIR := "res://assets/sprites/accessories/"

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
	_run()


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _run() -> void:
	_tmp = OS.get_user_data_dir().path_join("test_bedtime")
	if DirAccess.dir_exists_absolute(_tmp):
		OS.move_to_trash(_tmp)
	DirAccess.make_dir_recursive_absolute(_tmp)
	for k in ["HOME", "USERPROFILE", "CLAUDE_CONFIG_DIR", "CODEX_HOME", "GROK_HOME", "ANTIGRAVITY_HOME"]:
		_env[k] = OS.get_environment(k)
	var home := _tmp.path_join("home")
	DirAccess.make_dir_recursive_absolute(home.path_join(".claude"))
	OS.set_environment("HOME", home)
	OS.set_environment("USERPROFILE", home)
	OS.set_environment("CLAUDE_CONFIG_DIR", home.path_join(".claude"))
	OS.set_environment("CODEX_HOME", home.path_join(".codex"))
	OS.set_environment("GROK_HOME", home.path_join(".grok"))
	OS.set_environment("ANTIGRAVITY_HOME", home.path_join(".gemini/antigravity"))
	AppConfig._demo_arg = false
	_test_art()
	await _test_swap_asleep()
	await _test_front_facing()
	AppConfig._demo_arg = null
	AppConfig._data_arg = null
	Lang.apply("auto")
	for k in _env:
		if String(_env[k]) == "":
			OS.unset_environment(k)
		else:
			OS.set_environment(k, _env[k])
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)


func _bed_path(pet: String) -> String:
	return CHAR_DIR + pet + "/bedtime.png"


func _path_of(tex: Texture2D) -> String:
	return tex.resource_path if tex != null else "<null>"


# ---------------------------------------------------------------- [1] art

func _test_art() -> void:
	print("[1] bedtime art")
	var bottom := int(load("res://scripts/Main.gd").BED_BOTTOM)
	_check(bottom == int(CoopHen.BED_BOTTOM), "Main and CoopHen agree on BED_BOTTOM (%d)" % bottom)
	var ref: Image = (load(HEN_BED) as Texture2D).get_image()
	_check(ref.get_used_rect().end.y == bottom, "hen_bedtime.png: quilt hem on row %d" % bottom)
	for pet: String in PETS:
		if not ResourceLoader.exists(_bed_path(pet)):
			_check(false, "%s: bedtime.png is imported" % pet)
			continue
		var img: Image = (load(_bed_path(pet)) as Texture2D).get_image()
		img.convert(Image.FORMAT_RGBA8)
		var used := img.get_used_rect()
		# the octopus's tentacle curls under the quilt (the nest rim covers it): its hem is still on the same row
		var hem := 0
		for y in range(img.get_height() - 1, -1, -1):
			if img.get_pixel(119, y).a > 0.5:   # 119 = centre of the quilt (tools/bedtime_key.py QUILT_REF_CX)
				hem = y + 1
				break
		var green := GREEN_KEYED.has(pet)
		var fringe := 0
		for y in range(used.position.y, used.end.y):
			for x in range(used.position.x, used.end.x):
				var c := img.get_pixel(x, y)
				if c.a <= 0.0 or c.a >= 0.98:
					continue
				var lean := (c.g - maxf(c.r, c.b)) if green else (minf(c.r, c.b) - c.g)
				if lean > 0.06:
					fringe += 1
		_check(img.get_size() == Vector2i(256, 256) and img.detect_alpha() != Image.ALPHA_NONE, "%s: 256 x 256 with alpha" % pet)
		_check(absi(hem - bottom) <= 1, "%s: quilt hem on row %d (hen: %d)" % [pet, hem, bottom])
		_check(used.position.x > 0 and used.position.y > 0 and used.end.x < 256 and used.end.y < 256, "%s: nothing cut off at the cell edge (%s)" % [pet, used])
		_check(fringe == 0, "%s: no %s fringe on the soft edge (%d px)" % [pet, "green" if green else "magenta", fringe])


# ---------------------------------------------------------------- [2] swap while asleep

func _equip(main: Node, id: String, item_id: String) -> void:   # what Main._on_equip_requested / _on_unequip_requested do
	var inv: Inventory = main.source.inventory
	if item_id == "":
		inv.unequip("character", id)
	else:
		_check(inv.equip("character", main.source.prizes.by_id[item_id], id), "equip %s on %s" % [item_id, id])
	main._apply_outfit_of(id)


func _test_swap_asleep() -> void:
	print("[2] swap pets while asleep")
	AppConfig._data_arg = _tmp.path_join("main")
	DirAccess.make_dir_recursive_absolute(AppConfig._data_arg)
	var f := FileAccess.open(AppConfig._data_arg.path_join("window.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"zoom": 1.0, "agents": {"claude": true, "codex": true}, "agents_picked": true, "starter_picked": true}))
	f.close()
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	get_root().add_child(main)
	await _wait(0.3)
	current_scene = main   # real play: the other agents get their windows
	main._sync_coops()
	await process_frame
	_check(main._coops.size() == 1, "two hens: the main window + one side window (%d)" % main._coops.size())
	if main._coops.is_empty():
		main.queue_free()
		return
	var coop: CoopHen = main._coops[0]
	if main._bed == null:   # this run's config does not wait for a session: put her to bed like --bedtime
		main.cfg.bedtime = true
		main._begin_session_wait()
	_check(main._bed != null and not main.hen.visible and main._session_wait != null, "main window: asleep under the quilt, hen hidden")
	_check(coop._bed != null and not coop.hen.visible and not coop._awake, "side window: asleep under the quilt, hen hidden")
	if main._bed == null or coop._bed == null:
		main.queue_free()
		return
	var inv: Inventory = main.source.inventory
	var prizes: PrizeTable = main.source.prizes
	for pet: String in PETS:
		inv.grant_starter(prizes.by_id["char_" + pet])
	var mid: String = main._main_key()
	var cid := String(coop.account.id)
	_check(main.hen.character_dir() == "" and _path_of(main._bed.texture) == HEN_BED and main._bed.material is ShaderMaterial,
		"main, the Hen: hen_bedtime.png in her own feather colour")
	_check(coop.hen.character_dir() == "" and _path_of(coop._bed.texture) == HEN_BED and coop._bed.material is ShaderMaterial,
		"side, the Hen: hen_bedtime.png in her own feather colour")
	var bed: Sprite2D = main._bed
	var hen_nest: Texture2D = main.nest.texture

	_equip(main, mid, "char_pony")
	_check(main.hen.character_dir() == CHAR_DIR + "pony/", "main: the pet really changed while asleep")
	_check(main._bed == bed and _path_of(main._bed.texture) == _bed_path("pony"), "main: the pony is under the quilt at once (%s)" % _path_of(main._bed.texture))
	_check(main._bed.material == null, "main: the pony keeps its own colours (no feather tint)")
	_check(not main.hen.visible and main._session_wait != null, "main: still asleep, the awake pet stays hidden")
	_check(main.nest.texture != hen_nest and main.nest.texture == main.hen.texture_for("nest.png"), "main: the home is the pony's")
	_check(coop.hen.character_dir() == "" and _path_of(coop._bed.texture) == HEN_BED, "side: untouched by the main window's swap")

	for pet: String in PETS:   # pet -> pet, every one of them
		_equip(main, mid, "char_" + pet)
		_check(_path_of(main._bed.texture) == _bed_path(pet) and main._bed.material == null and not main.hen.visible,
			"main: swapped to %s while asleep" % pet)
		_check(_path_of(main.hen.bedtime_texture()) == _bed_path(pet) and not main.hen.bedtime_tinted(), "%s sleeps as itself, never tinted" % pet)
	main.hen.set_character(CHAR_DIR + "ian_hen/")   # a pack without its own bedtime.png
	main._refresh_bed()
	_check(main.hen.character_dir() != "" and _path_of(main._bed.texture) == HEN_BED and main._bed.material == null,
		"a pack without bedtime.png: falls back to hen_bedtime.png, un-tinted")

	_equip(main, cid, "char_inkbox")
	_check(coop.hen.character_dir() == CHAR_DIR + "inkbox/" and _path_of(coop._bed.texture) == _bed_path("inkbox"),
		"side: the octopus is under the quilt at once (%s)" % _path_of(coop._bed.texture))
	_check(coop._bed.material == null and not coop.hen.visible and not coop._awake, "side: un-tinted, still asleep")
	_check(coop.nest.texture == coop.hen.texture_for("nest.png"), "side: the home is the octopus's")

	main._apply_brand_colors()   # hens come and go: must not tint a sleeping pet
	_check(main._bed.material == null, "main: _apply_brand_colors leaves a sleeping pet un-tinted")

	_equip(main, mid, "")
	_check(main.hen.character_dir() == "" and _path_of(main._bed.texture) == HEN_BED and main._bed.material is ShaderMaterial,
		"main: back to the Hen -> hen_bedtime.png, feather tint back")
	_check(main.nest.texture == hen_nest and not main.hen.visible, "main: straw nest back, still asleep")
	_equip(main, cid, "")
	_check(_path_of(coop._bed.texture) == HEN_BED and coop._bed.material is ShaderMaterial, "side: back to the Hen, feather tint back")

	# _apply_all_outfits (Steam sync, custom pets reload): the saved outfits changed behind the hens' backs
	inv.equip("character", prizes.by_id["char_duck"], mid)
	inv.equip("character", prizes.by_id["char_corgi"], cid)
	main._apply_all_outfits("none")
	_check(_path_of(main._bed.texture) == _bed_path("duck") and main._bed.material == null, "_apply_all_outfits: main sleeps as the duck")
	_check(_path_of(coop._bed.texture) == _bed_path("corgi") and coop._bed.material == null, "_apply_all_outfits: side sleeps as the corgi")
	_check(not main.hen.visible and not coop.hen.visible, "both still asleep")

	# waking up shows the pet that was swapped in
	var now := Time.get_unix_time_from_system()
	main.cfg.bedtime = false
	main.cfg.session_usage = true
	main._on_session_usage(30.0, now + 3600.0)
	await _wait(0.2)
	_check(main._bed == null and main.hen.character_dir() == CHAR_DIR + "duck/", "main wakes up as the duck (quilt gone)")
	main.engine.stop()
	current_scene = null
	main.queue_free()
	await process_frame
	AppConfig._data_arg = null


# ---------------------------------------------------------------- [3] front-facing accessories

func _neck_sprites(rig: HenRig) -> Array:
	var out: Array = []
	for pivot in rig._neck_acc.get_children():
		if pivot.is_queued_for_deletion():
			continue
		for s in pivot.get_children():
			if s is Sprite2D:
				out.append([pivot, s])
	return out


func _test_front_facing() -> void:
	print("[3] front-facing accessories")
	var cfg := AppConfig.new()
	var prizes := PrizeTable.new(AppConfig.repo_root().path_join("prizes.json"))
	var bow: Dictionary = prizes.by_id["neck_bow"]
	_check(ResourceLoader.exists(ACC_DIR + "neck_bow_front.png"), "neck_bow_front.png is imported")
	var front_tex: Texture2D = load(ACC_DIR + "neck_bow_front.png")
	var side_tex: Texture2D = load(ACC_DIR + "neck_bow.png")
	_check(front_tex.get_size() == side_tex.get_size(), "same canvas as neck_bow.png (%s)" % front_tex.get_size())
	var img := front_tex.get_image()
	img.convert(Image.FORMAT_RGBA8)
	var used := img.get_used_rect()
	_check(absf(used.get_center().x - img.get_width() / 2.0) <= 1.0, "the front bow is centred in its canvas (%s)" % used)
	var green := 0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.0 and c.g - maxf(c.r, c.b) > 0.06:
				green += 1
	_check(green == 0, "no green halo on the front bow (%d px)" % green)
	var placement := HenLook.placement_for(bow, cfg.accessory_dir)
	_check(placement.get("front_facing", {}).get("tex") == front_tex, "HenLook.placement_for carries the front-facing variant")
	for pet: String in ["inkbox", "hen", "pony", "duck"]:
		var rig := HenRig.new()
		get_root().add_child(rig)
		var dir: String = cfg.hen_dir if pet == "hen" else CHAR_DIR + pet + "/"
		if not rig.setup(null, dir, Hen.CELL):
			_check(false, "%s rig loads" % pet)
			continue
		for lv in range(1, 5):
			rig.set_level(lv)
			rig.set_accessory("neck", HenLook.accessory_texture(cfg, "neck", bow), placement)
			await process_frame
			var parts := _neck_sprites(rig)
			var tex: Texture2D = parts[0][1].texture if parts.size() == 1 else null
			if pet == "inkbox":
				var pivot: Node2D = parts[0][0] if parts.size() == 1 else null
				_check(tex == front_tex and pivot != null and is_zero_approx(pivot.rotation) and pivot.position.is_zero_approx(),
					"inkbox Lv%d: front bow, centred on the chest anchor, not tilted" % lv)
			else:
				_check(tex == side_tex, "%s Lv%d: keeps the side-view neck_bow.png" % [pet, lv])
		rig.set_level(1)   # level change with the accessory already on: rebuilt for the new level
		_check(_neck_sprites(rig).size() == 1 and _neck_sprites(rig)[0][1].texture == (front_tex if pet == "inkbox" else side_tex), "%s: right bow after a level change" % pet)
		rig.queue_free()
	# anchors: every level centred on the drawing (the octopus faces us)
	var anchors: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHAR_DIR + "inkbox/rig/anchors.json")).levels
	# the other four front-facing variants (2026-12-14): keyed clean, eyewear registered on the lens midpoint, and on
	# Inkbox none of the side-view artefacts (temple clipped behind the head, chain split into behind / front halves)
	for id: String in ["face_shades", "face_glasses", "face_nerd_glasses", "neck_gold_chain"]:
		var it: Dictionary = prizes.by_id[id]
		var fpath: String = ACC_DIR + id + "_front.png"
		_check(ResourceLoader.exists(fpath) and String(it.get("front_facing", {}).get("image", "")) == id + "_front.png", "%s: front_facing image is imported" % id)
		var ftex: Texture2D = load(fpath)
		var fimg := ftex.get_image()
		fimg.convert(Image.FORMAT_RGBA8)
		var halo := 0
		for y in fimg.get_height():
			for x in fimg.get_width():
				var c := fimg.get_pixel(x, y)
				if c.a > 0.0 and c.g - maxf(c.r, c.b) > 0.06:
					halo += 1
		var fused := fimg.get_used_rect()
		_check(halo == 0 and absf(fused.get_center().x - fimg.get_width() / 2.0) <= 1.0, "%s_front.png: no green halo (%d px), centred in its canvas" % [id, halo])
		if id == "face_glasses":
			var cy := fimg.get_height() / 2
			_check(fimg.get_pixel(fimg.get_width() / 2 - 26, cy).a == 0.0 and fimg.get_pixel(fimg.get_width() / 2 + 26, cy).a == 0.0, "face_glasses_front.png: both lenses are fully transparent")
		var slot := String(it["type"])
		var pl := HenLook.placement_for(it, cfg.accessory_dir)
		var rig := HenRig.new()
		get_root().add_child(rig)
		rig.setup(null, CHAR_DIR + "inkbox/", Hen.CELL)
		for lv in range(1, 5):
			rig.set_level(lv)
			rig.set_accessory(slot, HenLook.accessory_texture(cfg, slot, it), pl)
			await process_frame
			var a: Dictionary = anchors[str(lv)]
			var node: Node2D = rig._face if slot == "face" else rig._neck_acc
			var pivots: Array = node.get_children().filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())
			var behind: Array = rig._face_behind.get_children().filter(func(n: Node) -> bool: return not n.is_queued_for_deletion()) if slot == "face" else []
			var one: bool = pivots.size() == 1 and behind.is_empty() and (pivots[0].get_child(0) as Sprite2D).texture == ftex and pivots[0].z_index == 0
			_check(one, "inkbox Lv%d %s: one front sprite, nothing clipped behind the head or split in two" % [lv, id])
			if not one:
				continue
			var pivot: Node2D = pivots[0]
			if slot == "face":
				var want: Vector2 = (Vector2(a.front_eye[0], a.front_eye[1]) - Vector2(a.eye[0], a.eye[1])) * (Hen.CELL / 64.0)
				_check(pivot.position.distance_to(want) < 0.01 and is_equal_approx(pivot.scale.x, float(a.front_face_scale))
					and is_equal_approx(pivot.rotation, deg_to_rad(float(a.front_face_tilt))),
					"inkbox Lv%d %s: lens midpoint on front_eye, scale %.3f, along the eye line (%.1f deg)" % [lv, id, float(a.front_face_scale), float(a.front_face_tilt)])
			else:
				var fit: Dictionary = a.front_fit[id]
				_check(is_zero_approx(pivot.position.x) and is_zero_approx(pivot.rotation) and is_equal_approx(pivot.scale.x, float(fit.scale)),
					"inkbox Lv%d %s: medallion on the chest anchor's x, hanging straight, scale %.2f" % [lv, id, float(fit.scale)])
		rig.queue_free()
		var hen_rig := HenRig.new()   # everyone else keeps the side-view art
		get_root().add_child(hen_rig)
		hen_rig.setup(null, cfg.hen_dir, Hen.CELL)
		hen_rig.set_level(2)
		hen_rig.set_accessory(slot, HenLook.accessory_texture(cfg, slot, it), pl)
		await process_frame
		var hen_node: Node2D = hen_rig._face if slot == "face" else hen_rig._neck_acc
		var uses_front := false
		for pv in hen_node.get_children():
			if not pv.is_queued_for_deletion() and (pv.get_child(0) as Sprite2D).texture == ftex:
				uses_front = true
		_check(not uses_front, "hen Lv2 %s: keeps the side-view art" % id)
		hen_rig.queue_free()
	for lv in ["1", "2", "3", "4"]:
		var a: Dictionary = anchors[lv]
		_check(bool(a.get("front_facing", false)) and float(a.hat_scale) >= 1.0, "inkbox Lv%s: front_facing, hat_scale %.2f (was 0.85-0.90)" % [lv, float(a.hat_scale)])
