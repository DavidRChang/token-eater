extends SceneTree
## Viral features (2026-12-12) headless test: 1-click pet import, Chonk DNA + Shiny, party dance + milestone quips.
## Everything lives in a temp folder under user:// (fake home, fake data dir), nothing of the player's is touched.
##   godot --headless --path godot -s res://tests/test_viral_features.gd
## Prints "ALL OK" and exits 0 when everything passes; any failure prints FAIL and exits 1.
##  [1] CustomPets.import_file: one PNG, a 4-frame strip, a 9-row sprite sheet (idle frame + walk row), a sheet with
##      uneven gaps, a key-colour background, a .zip with a sheet, a .zip with a ready pack, a ".." zip, a zip bomb,
##      wrong / missing / corrupt files, never overwriting an existing pack
##  [2] PetDna: the Shiny roll (same seed + pet = same answer, about 2%, force flag, unchanged since 12-12); the Share
##      Chonk Card gets the personality + hearts line + SHINY tag in all 4 styles (PetBond itself: test_pet_bond.gd)
##  [3] Hen.click / celebrate: one click pets, a double-click dances, not while asleep; Shiny glints never touch the rig
##  [4] PetQuips: combo ×25 / ×50 / ×100, 3.5 s then gone, 20 s cooldown, long think, Lv4, never during "?" or sleep,
##      off with quips_enabled = false
##  [5] Main: feast quip, "Pet quips" switch saved in window.json with the Shiny seed, Pets tab Import Pet button +
##      Bond strip (personality, hearts, custom-pet personality picker), import through the Dashboard shows up as a card

const ShareCard := preload("res://scripts/ShareCard.gd")

var _fails := 0
var _tmp := ""
var _env := {}
var _check_quiet := true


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


func _rm(dir: String) -> void:
	var da := DirAccess.open(dir)
	if da == null:
		return
	for d in da.get_directories():
		_rm(dir.path_join(d))
	for f in da.get_files():
		da.remove(f)
	DirAccess.remove_absolute(dir)


func _dirs(dir: String) -> Array:
	var da := DirAccess.open(dir)
	var out: Array = Array(da.get_directories()) if da != null else []
	out.sort()
	return out


## A sprite sheet: rows x cols cells of cw x ch px, a filled box in each used cell. frames[r] = how many cells of row r
## are drawn. Cell (r, c) has its own colour (red = row, green = column) so the test can tell which one was cut out.
func _sheet(rows: int, cols: int, cw: int, ch: int, frames: Array, bg := Color(0, 0, 0, 0)) -> Image:
	var img := Image.create_empty(cols * cw, rows * ch, false, Image.FORMAT_RGBA8)
	img.fill(bg)
	for r in rows:
		for c in int(frames[r]):
			img.fill_rect(Rect2i(c * cw + 6 + c % 3, r * ch + 8, cw - 14, ch - 12 - c % 2 * 4), _cell_color(r, c))
	return img


func _cell_color(r: int, c: int) -> Color:
	return Color(0.2 + 0.08 * r, 0.2 + 0.09 * c, 0.9)


## Same colour after a trip through an 8-bit PNG.
func _same(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.01 and absf(a.g - b.g) < 0.01 and absf(a.b - b.b) < 0.01 and absf(a.a - b.a) < 0.01


func _zip(path: String, files: Dictionary) -> void:
	var z := ZIPPacker.new()
	z.open(path)
	for name: String in files:
		z.start_file(name)
		z.write_file(files[name])
		z.close_file()
	z.close()


func _run() -> void:
	_tmp = OS.get_user_data_dir().path_join("test_viral_features")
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
	_test_import()
	_test_dna()
	await _test_dance_and_quips()
	await _test_main()
	for k in _env:
		if String(_env[k]) == "":
			OS.unset_environment(k)
		else:
			OS.set_environment(k, _env[k])
	_rm(_tmp)
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)


# ---------------------------------------------------------------- [1] import

func _test_import() -> void:
	print("[1] CustomPets.import_file")
	var src := _tmp.path_join("downloads")
	var root_dir := _tmp.path_join("import_data").path_join(CustomPets.FOLDER)
	DirAccess.make_dir_recursive_absolute(src)

	# one picture
	var cat := Image.create_empty(60, 80, false, Image.FORMAT_RGBA8)
	cat.fill_rect(Rect2i(10, 10, 40, 70), Color(0.9, 0.6, 0.2))
	cat.save_png(src.path_join("My Cat!.png"))
	var r := CustomPets.import_file(src.path_join("My Cat!.png"), root_dir)
	_check(r.ok and r.id == "my_cat" and r.kind == "picture" and r.name == "My Cat!" and not r.walk and r.error == "", "one PNG -> pack \"my_cat\" (%s)" % [r])
	_check(FileAccess.get_file_as_bytes(root_dir.path_join("my_cat/pet.png")) == FileAccess.get_file_as_bytes(src.path_join("My Cat!.png")),
		"pet.png is the picture, byte for byte")
	var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(root_dir.path_join("my_cat/pet.json")))
	_check(meta is Dictionary and meta.get("name") == "My Cat!" and meta.get("facing") == "left" and meta.get("accessories") == false, "pet.json written (name, facing, accessories off)")
	var again := CustomPets.import_file(src.path_join("My Cat!.png"), root_dir)
	_check(again.ok and again.id == "my_cat_2" and FileAccess.file_exists(root_dir.path_join("my_cat/pet.png")), "same file again -> \"my_cat_2\", the first pack is not overwritten")

	# 4-frame strip
	var strip := _sheet(1, 4, 64, 64, [4])
	strip.save_png(src.path_join("strip-pet.png"))
	r = CustomPets.import_file(src.path_join("strip-pet.png"), root_dir)
	_check(r.ok and r.kind == "strip" and r.id == "strip-pet", "4-frame horizontal strip is kept whole (kind %s)" % r.kind)

	# 9 rows x 8 columns, taller than wide: row 0 = idle (4 frames), row 1 = walk (6 frames), a short row, an empty row
	var frames := [4, 6, 3, 8, 0, 5, 2, 8, 1]
	var sheet := _sheet(9, 8, 48, 52, frames)
	sheet.save_png(src.path_join("companion_sheet.png"))
	_check(sheet.get_height() > sheet.get_width() * 1.1, "(the test sheet is taller than wide: %d x %d)" % [sheet.get_width(), sheet.get_height()])
	var grid := CustomPets._find_grid(sheet)
	_check(int(grid.get("rows", 0)) == 9 and int(grid.get("cols", 0)) == 8, "9-row sheet: grid found (%s x %s)" % [grid.get("rows"), grid.get("cols")])
	r = CustomPets.import_file(src.path_join("companion_sheet.png"), root_dir)
	_check(r.ok and r.kind == "sheet" and r.id == "companion_sheet" and r.walk, "9-row sheet -> pack with a walk row (%s)" % [r])
	var pet := Image.load_from_file(root_dir.path_join("companion_sheet/pet.png"))
	_check(pet != null and pet.get_size() == Vector2i(48 - 14, 52 - 12) and _same(pet.get_pixel(5, 5), _cell_color(0, 0)),
		"pet.png = the first idle frame, cropped to its drawing (%s)" % [pet.get_size() if pet != null else Vector2i.ZERO])
	var walk_ok := true
	for lv in range(1, 5):
		var w := Image.load_from_file(root_dir.path_join("companion_sheet/walk_lv%d.png" % lv))
		walk_ok = walk_ok and w != null and w.get_size() == Vector2i(256 * 6, 256)
		if w != null:
			var used := w.get_region(Rect2i(512, 0, 256, 256)).get_used_rect()   # third frame (a full-height one): on the cell floor, centred
			walk_ok = walk_ok and used.end.y == 256 and absi(used.get_center().x - 128) <= 2
			walk_ok = walk_ok and _same(w.get_pixel(512 + 128, 250), _cell_color(1, 2))
			var short := w.get_region(Rect2i(256, 0, 256, 256)).get_used_rect()   # second frame is drawn 4 px shorter: it keeps that gap to the floor
			walk_ok = walk_ok and short.end.y < 256 and short.size.y < used.size.y
	_check(walk_ok, "walk_lv1..4.png: 6 frames of the walk row in 256 px cells, standing on the floor")
	var wj: Variant = JSON.parse_string(FileAccess.get_file_as_string(root_dir.path_join("companion_sheet/walk.json")))
	_check(wj is Dictionary and int(wj.walk["4"].frames) == 6, "walk.json says 6 frames")

	# the same sheet with frames that fill their cells edge to edge (no clear gaps): still found, as a tall 8 x 9 sheet
	var tight := Image.create_empty(8 * 48, 9 * 52, false, Image.FORMAT_RGBA8)
	for row in 9:
		for col in 8:
			tight.fill_rect(Rect2i(col * 48 + 4, row * 52, 40, 52), _cell_color(row, col))   # touches the cell above and below
	var tg := CustomPets._find_grid(tight)
	_check(int(tg.get("rows", 0)) == 9 and int(tg.get("cols", 0)) == 8, "tall sheet whose frames touch the cell edges: read as 9 x 8 (%s x %s)" % [tg.get("rows"), tg.get("cols")])
	# one tall portrait of the same size is NOT a sheet
	var portrait := Image.create_empty(8 * 48, 9 * 52, false, Image.FORMAT_RGBA8)
	portrait.fill_rect(Rect2i(60, 40, 260, 400), Color(0.8, 0.5, 0.3))
	portrait.save_png(src.path_join("portrait.png"))
	r = CustomPets.import_file(src.path_join("portrait.png"), root_dir)
	_check(CustomPets._find_grid(portrait).is_empty() and r.ok and r.kind == "picture", "one tall picture of the same size stays one picture (kind %s)" % r.kind)

	# gaps but no even grid (uneven margins): found by its rows and columns of drawings
	var odd := Image.create_empty(301, 517, false, Image.FORMAT_RGBA8)
	for row in 5:
		for col in 3 if row != 2 else 5:
			odd.fill_rect(Rect2i(7 + col * 57, 11 + row * 101, 40, 70), _cell_color(row, col))
	odd.save_png(src.path_join("odd_sheet.png"))
	r = CustomPets.import_file(src.path_join("odd_sheet.png"), root_dir)
	pet = Image.load_from_file(root_dir.path_join("odd_sheet/pet.png"))
	_check(r.ok and r.kind == "sheet" and r.walk and pet != null and pet.get_size() == Vector2i(40, 70), "sheet with uneven margins: idle frame cut out by its gaps, walk row found (%s)" % [r])

	# opaque magenta background: keyed out
	var keyed := _sheet(4, 4, 40, 40, [4, 4, 4, 4], Color(1, 0, 1, 1))
	keyed.save_png(src.path_join("magenta.png"))
	r = CustomPets.import_file(src.path_join("magenta.png"), root_dir)
	pet = Image.load_from_file(root_dir.path_join("magenta/pet.png"))
	_check(r.ok and r.kind == "sheet" and pet != null and pet.get_size() == Vector2i(26, 28) and _same(pet.get_pixel(0, 0), _cell_color(0, 0)),
		"opaque magenta background is removed before slicing (%s, pet.png %s)" % [r.kind, pet.get_size() if pet != null else Vector2i.ZERO])

	# everything imported so far loads as a pet
	var ids: Array = CustomPets.scan(root_dir).map(func(p: Dictionary) -> String: return String(p.id))
	ids.sort()
	_check(ids == ["companion_sheet", "magenta", "my_cat", "my_cat_2", "odd_sheet", "portrait", "strip-pet"], "all imported packs load (%s)" % [ids])
	var sheet_pack: Dictionary = CustomPets.scan(root_dir).filter(func(p: Dictionary) -> bool: return String(p.id) == "companion_sheet")[0]
	_check(bool(sheet_pack.walk) and sheet_pack.mode == "simple" and sheet_pack.name == "Companion Sheet", "the sheet pack has walk art and a readable name (%s)" % sheet_pack.name)

	# zip with a sprite sheet + other files
	_zip(src.path_join("Space Fox.zip"), {"readme.txt": "hello".to_utf8_buffer(), "art/small.png": cat.save_png_to_buffer(), "art/sheet.png": sheet.save_png_to_buffer()})
	r = CustomPets.import_file(src.path_join("Space Fox.zip"), root_dir)
	pet = Image.load_from_file(root_dir.path_join("space_fox/pet.png"))
	_check(r.ok and r.kind == "sheet" and r.id == "space_fox" and r.walk and pet != null and pet.get_size() == Vector2i(34, 40), "zip with a sprite sheet: the largest PNG is sliced (%s)" % [r])
	_check(_files(root_dir.path_join("space_fox")).size() == 7, "only pet.png, pet.json, walk.json and 4 walk strips are written (%s)" % [_files(root_dir.path_join("space_fox"))])

	# zip that already is a pack (in a sub-folder), with files we do not want
	_zip(src.path_join("download.zip"), {"Robo Pup/pet.json": JSON.stringify({"name": "Robo Pup", "author": "Kit"}).to_utf8_buffer(),
		"Robo Pup/pet.png": cat.save_png_to_buffer(), "Robo Pup/nest.png": cat.save_png_to_buffer(), "Robo Pup/run.exe": "MZ".to_utf8_buffer(),
		"Robo Pup/rig/notes.json": "{}".to_utf8_buffer(), "Robo Pup/deep/er/x.png": cat.save_png_to_buffer(), "other.png": sheet.save_png_to_buffer()})
	r = CustomPets.import_file(src.path_join("download.zip"), root_dir)
	var got := _files(root_dir.path_join("robo_pup"))
	_check(r.ok and r.kind == "pack" and r.id == "robo_pup" and r.name == "Robo Pup", "zip with a ready pack: unpacked under its own name (%s)" % [r])
	_check(got == ["nest.png", "pet.json", "pet.png", "rig/notes.json"], "only .png / .json from the pack root and rig/ are unpacked (%s)" % [got])

	# path traversal
	var before := _dirs(root_dir)
	_zip(src.path_join("evil.zip"), {"pet.png": cat.save_png_to_buffer(), "../evil.png": cat.save_png_to_buffer(), "../../outside/pet.json": "{}".to_utf8_buffer()})
	r = CustomPets.import_file(src.path_join("evil.zip"), root_dir)
	_check(not r.ok and r.error == "unsafe_zip", "zip with \"..\" entries is rejected (%s)" % r.error)
	_check(_dirs(root_dir) == before and not FileAccess.file_exists(root_dir.path_join("../evil.png")) and not FileAccess.file_exists(root_dir.get_base_dir().path_join("evil.png"))
		and not DirAccess.dir_exists_absolute(_tmp.path_join("outside")), "nothing was written: no new pack, nothing outside the folder")
	_zip(src.path_join("abs.zip"), {"C:/Windows/pet.png": cat.save_png_to_buffer()})
	_check(CustomPets.import_file(src.path_join("abs.zip"), root_dir).error == "unsafe_zip", "zip with a drive-letter path is rejected")
	_check(not CustomPets._zip_name_ok("a/../b.png") and not CustomPets._zip_name_ok("/etc/x.png") and not CustomPets._zip_name_ok("a\\b.png") and CustomPets._zip_name_ok("a/b..c.png"),
		"entry name rules: no \"..\" part, no absolute path, no backslash")

	# zip bomb: 51 MB unpacked
	var big := PackedByteArray()
	big.resize(51 * 1024 * 1024)
	_zip(src.path_join("bomb.zip"), {"pet.png": cat.save_png_to_buffer(), "huge.png": big})
	big = PackedByteArray()
	r = CustomPets.import_file(src.path_join("bomb.zip"), root_dir)
	_check(not r.ok and r.error == "too_big" and FileAccess.get_file_as_bytes(src.path_join("bomb.zip")).size() < 1024 * 1024, "zip that unpacks to more than 50 MB is rejected (%s)" % r.error)

	# not importable
	_put(src.path_join("notes.txt"), "hi")
	_put(src.path_join("broken.png"), "this is not a png")
	_put(src.path_join("broken.zip"), "this is not a zip")
	_zip(src.path_join("empty.zip"), {"readme.txt": "hello".to_utf8_buffer()})
	_check(CustomPets.import_file(src.path_join("notes.txt"), root_dir).error == "type" and CustomPets.import_file(src.path_join("nope.png"), root_dir).error == "missing"
		and CustomPets.import_file(src.path_join("broken.png"), root_dir).error == "image" and CustomPets.import_file(src.path_join("broken.zip"), root_dir).error == "unsafe_zip"
		and CustomPets.import_file(src.path_join("empty.zip"), root_dir).error == "no_image", "wrong type, missing file, corrupt PNG, corrupt zip, zip without a picture: each fails with its own reason")
	_check(_dirs(root_dir) == before, "failed imports leave no folder behind")
	for code: String in CustomPets.IMPORT_ERRORS:
		if code not in ["missing", "type", "image", "unsafe_zip", "too_big", "no_image", "write"]:
			_check(false, "unexpected error code %s" % code)
	_check(CustomPets.safe_slug("../../Evil Pet!!.png") == "evil_pet_png" and CustomPets.safe_slug("...") == "pet" and CustomPets.safe_slug("貓咪 01") == "貓咪_01"
		and CustomPets.valid_id(CustomPets.safe_slug("a:b/c\\d*e")), "safe_slug never returns an unsafe folder name")


## Files under dir, relative paths, sorted.
func _files(dir: String, pre := "") -> Array:
	var out: Array = []
	var da := DirAccess.open(dir)
	if da == null:
		return out
	for f in da.get_files():
		out.append(pre + f)
	for d in da.get_directories():
		out.append_array(_files(dir.path_join(d), pre + d + "/"))
	out.sort()
	return out


# ---------------------------------------------------------------- [2] Shiny + the card's personality / hearts footer

func _test_dna() -> void:
	print("[2] PetDna (Shiny roll)")
	PetDna.force_shiny = false
	PetBond.reset()
	_check(PetDna.is_shiny("seed-1", "char_duck") == PetDna.is_shiny("seed-1", "char_duck") and PetDna.is_shiny("seed-1", "") == PetDna.is_shiny("seed-1", PetDna.HEN_ID),
		"same seed + pet = same answer; the default hen rolls as \"hen\"")
	var shiny := 0
	var differ := 0
	var n := 4000
	for i in n:
		if PetDna.is_shiny("seed-1", "pet_%d" % i):
			shiny += 1
		if PetDna.is_shiny("seed-1", "pet_%d" % i) != PetDna.is_shiny("seed-2", "pet_%d" % i):
			differ += 1
	_check(shiny > n * 0.01 and shiny < n * 0.035, "Shiny is about 2%% (%d of %d)" % [shiny, n])
	_check(differ > 0, "another player's seed rolls other pets shiny")
	# the roll did not change when the stats were removed (2026-12-13): these were shiny / plain before
	var first_shiny := ""
	for i in 400:
		if PetDna.is_shiny("seed-1", "p%d" % i):
			first_shiny = "p%d" % i
			break
	var b := ("chonk-dna|seed-1|%s" % first_shiny).sha256_buffer()
	_check(first_shiny != "" and (int(b[12]) * 256 + int(b[13])) % 50 == 0, "the roll is still bytes 12-13 of sha256(\"chonk-dna|seed|pet\") %% 50 (%s)" % first_shiny)
	var plain := ""
	for i in 200:
		if not PetDna.is_shiny("seed-1", "p%d" % i):
			plain = "p%d" % i
			break
	PetDna.force_shiny = true
	_check(PetDna.is_shiny("seed-1", plain), "force_shiny: every pet is shiny")
	PetDna.force_shiny = false
	_check(not PetDna.is_shiny("seed-1", plain), "and off again")
	_check(PetDna.new_seed() != PetDna.new_seed() and PetDna.new_seed().length() == 16, "new_seed gives a fresh 16-character seed")
	for lang in ["en", "ja", "ko"]:
		Lang.apply(lang)
		_check(Lang.t(PetDna.SHINY_NAME) != PetDna.SHINY_NAME, "%s: SHINY is translated" % lang)
	Lang.apply("en")

	print("    Share Chonk Card")
	var card := ShareCard.new()
	get_root().add_child(card)
	var data := {"agent": "claude", "look": {"dir": "res://assets/sprites/hen/", "level": 3, "acc": {}, "tint": Color.WHITE}, "name": ShareCard.HEN_NAME,
		"feather": Color.WHITE, "decos": [], "ratio": 0.6, "bands": [0.0, 0.25, 0.5, 0.8], "tokens": 1234567, "combo": 120, "tokens_per": 10000,
		"date": "2026-12-12", "time": "10:24"}
	var bond := {"personality": "亞洲虎媽", "hearts": 7, "shiny": true}
	_check(ShareCard.bond_text(bond) == "Tiger Mom ·" and PetBond.score(7) == "7/10", "card line: \"Tiger Mom · [heart] 7/10\"")
	for style in ShareCard.STYLES:
		var texts := _card_texts(card, data, style)
		var with_bond := data.duplicate()
		with_bond["bond"] = bond
		var texts2 := _card_texts(card, with_bond, style)
		_check(not texts.has("Tiger Mom ·") and texts2.has("Tiger Mom ·") and texts2.has("7/10") and texts2.has("SHINY") and not texts.has("SHINY"),
			"style %s: personality + hearts + SHINY tag are on the card when the data has bond" % style.to_upper())
		with_bond["bond"] = {"personality": "傲嬌", "hearts": 10, "shiny": false}
		var texts3 := _card_texts(card, with_bond, style)
		_check(texts3.has("Tsundere ·") and texts3.has("10/10") and not texts3.has("SHINY"), "style %s: no SHINY tag for a normal pet" % style.to_upper())
	# The card names the pet that is on it (2026-12-12 clip review: a Capybara's passport said "Golden Egg Hen")
	var table := PrizeTable.new(AppConfig.repo_root().path_join("prizes.json"))
	_check(ShareCard.pet_name(table, "") == ShareCard.HEN_NAME and ShareCard.pet_name(table, "char_gone") == ShareCard.HEN_NAME and ShareCard.pet_name(null, "char_duck") == ShareCard.HEN_NAME,
		"card name: the default hen (nothing equipped, or an id the table lost) is the Golden Egg Hen")
	_check(ShareCard.pet_name(table, "char_capybara") == String(table.by_id["char_capybara"].name) and Lang.t(ShareCard.pet_name(table, "char_capybara")) == "Capybara",
		"card name: a Capybara is a Capybara (%s)" % Lang.t(ShareCard.pet_name(table, "char_capybara")))
	var capy := data.duplicate()
	capy["name"] = ShareCard.pet_name(table, "char_capybara")
	for style in ["a", "d"]:   # the two styles that print a name
		var hen_texts := _card_texts(card, data, style)
		var capy_texts := _card_texts(card, capy, style)
		_check(hen_texts.has("Golden Egg Hen") and capy_texts.has("Capybara") and not capy_texts.has("Golden Egg Hen"),
			"style %s: the Capybara's card says Capybara, not Golden Egg Hen" % style.to_upper())
	_check(String(ShareCard.AGENTS.grok.name) == "Grok Build" and _card_texts(card, {"agent": "grok", "look": data.look, "decos": []}, "a").has(Lang.t("餵食：%s") % "Grok Build"),
		"a Grok hen's card says Grok Build (the product name), not bare Grok")
	card.queue_free()


## Every Label text on a card of this style (built the way ShareCard.render builds it, without drawing).
func _card_texts(card: ShareCard, data: Dictionary, style: String) -> Array:
	var root := Control.new()
	root.size = Vector2(ShareCard.SIZE)
	card.add_child(root)
	card.call("_build_" + style, root, data)
	var out: Array = root.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	card.remove_child(root)
	root.free()
	return out


# ---------------------------------------------------------------- [3] [4] dance, shiny glints, quips

func _test_dance_and_quips() -> void:
	print("[3] Hen.click / celebrate")
	Lang.apply("en")
	var cfg := AppConfig.new()
	var prizes := PrizeTable.new(AppConfig.repo_root().path_join("prizes.json"))
	var coop := CoopHen.new()
	coop.setup(cfg, {"id": "claude|test", "service": "claude", "dir": _tmp.path_join("home/.claude2"), "letter": "B", "order": 1, "label": "Claude B"})
	root.add_child(coop)
	await process_frame
	coop.apply_outfit({}, prizes, "none")
	var hen: Hen = coop.hen
	hen.visible = true
	hen.on_snapshot(1, 0.0)
	await process_frame
	var fx: JuiceFx = hen.fx
	var rest := hen.position
	_check(hen.state == "idle" and hen.is_visible_in_tree() and fx != null, "(the side-window hen is awake and on screen)")
	_check(hen.click(10.0) == "pet" and fx.heart_count() == 1 and fx.party_count == 0 and not hen.dancing(), "one click: petted (a heart), no dance")
	_check(hen.click(10.0 + Hen.DOUBLE_CLICK_SEC - 0.05) == "dance" and hen.dancing() and fx.party_count == 1, "second click within 0.35 s: party dance + confetti burst")
	await _wait(0.25)
	_check(absf(hen.rotation) > 0.001 or hen.position.y < rest.y - 0.5, "she hops and wiggles")
	_check(hen.click(10.5) == "pet" and fx.party_count == 1, "a third click starts over as a single click")
	await _wait(Hen.DANCE_SEC + 0.3)
	_check(not hen.dancing() and is_zero_approx(hen.rotation) and hen.position.distance_to(rest) < 0.5, "after the dance she is back at rest, upright")
	_check(hen.click(20.0) == "pet" and hen.click(20.0 + Hen.DOUBLE_CLICK_SEC + 0.1) == "pet" and fx.party_count == 1, "two slow clicks: two pets, no dance")
	_check(hen.celebrate() and hen.dancing(), "celebrate() can be called directly")
	hen.on_count(1, 1)   # she starts eating: the dance stops, rotation is hers again
	await process_frame
	_check(hen.state != "idle" or not hen.dancing(), "a state change stops the dance")
	hen.set_nap("limit", true)
	await process_frame
	var parties := fx.party_count
	_check(not hen.celebrate() and hen.click(30.0) == "" and hen.click(30.1) == "" and fx.party_count == parties, "asleep: no dance, no pet")
	hen.set_nap("limit", false)
	await _wait(0.2)

	print("    Shiny glints")
	var rig: HenRig = hen._rig
	var rig_mat := rig.material
	var clip_mat := rig._face_clip.material
	var clip_mode := rig._face_clip.clip_children
	var tint := hen.self_modulate
	_check(not hen.is_shiny() and fx.shiny_count == 0, "a normal pet does not glint")
	hen.set_shiny(true)
	await _wait(0.9)
	_check(hen.is_shiny() and fx.shiny_count >= 1, "a shiny pet glints (%d round)" % fx.shiny_count)
	_check(rig.material == rig_mat and rig._face_clip.material == clip_mat and rig._face_clip.clip_children == clip_mode and not rig._face_clip.use_parent_material
		and hen.self_modulate == tint and hen.material == null, "the rig, the face clip mask and the feather tint are untouched")
	coop.apply_outfit({}, prizes, "none")
	_check(hen.is_shiny() == PetDna.is_shiny(cfg.dna_seed, ""), "apply_outfit sets Shiny from the pet's roll")
	PetDna.force_shiny = true
	coop.apply_outfit({"character": "char_corgi"}, prizes, "none")
	_check(hen.is_shiny(), "force_shiny: the worn pet is shiny")
	PetDna.force_shiny = false
	coop.apply_outfit({}, prizes, "none")
	hen.set_shiny(false)

	print("[4] PetQuips")
	var q: PetQuips = coop.quips()
	hen.on_snapshot(1, 0.0)
	hen.set_claude_state("idle")
	await _wait(0.3)
	q.step(60.0)   # the clicks of [3] made her say care lines (PetBond): let that line and its cooldown pass
	_check(q != null and q.mouse_filter == Control.MOUSE_FILTER_IGNORE and not q.showing() and q.text() == "", "the bubble exists, ignores the mouse, starts hidden")
	_check(not q.on_combo(10) and not q.on_combo(24) and not q.showing(), "×10 / ×24: nothing")
	var combo_en: Array = PetQuips.LINES["combo"].map(func(s: String) -> String: return Lang.t(s))
	_check(q.on_combo(25) and q.showing() and q.text() in combo_en and q.text() != "", "×25: a combo line (\"%s\")" % q.text())
	_check(not q.on_combo(50) and not q.say("feast") and q.cooldown_left() > 19.0, "another moment right away: cooldown, nothing new")
	q.step(PetQuips.SHOW_SEC - 0.2)
	_check(q.showing() and q.modulate.a < 1.0, "still up just before 3.5 s, fading")
	q.step(0.3)
	_check(not q.showing() and not q.visible, "gone after 3.5 s")
	q.step(10.0)
	_check(not q.on_combo(50), "13 s later: still cooling down")
	q.step(7.0)
	_check(q.on_combo(50) and q.showing(), "after 20 s: ×50 speaks")
	# "?" must never be covered
	hen.set_claude_state("waiting")
	q.step(0.05)
	_check(not q.showing(), "the agent asks the player: the line is taken down at once")
	q.step(30.0)
	_check(not q.on_combo(100) and not q.say("lv4") and not q.showing(), "while the agent waits for the player: no quips")
	hen.set_claude_state("idle")
	q.step(0.05)
	_check(q.on_combo(100) and q.showing(), "×100 speaks once the player answered")
	q.step(30.0)
	# long think
	hen.set_claude_state("busy")
	q.step(20.0)
	hen.set_claude_state("idle")
	q.step(0.05)
	_check(not q.showing(), "a 20 s task: no line")
	q.step(30.0)
	hen.set_claude_state("busy")
	q.step(PetQuips.LONG_THINK_SEC + 1.0)
	_check(not q.showing(), "(nothing while it is still busy)")
	hen.set_claude_state("idle")
	q.step(0.05)
	var think_en: Array = PetQuips.LINES["think"].map(func(s: String) -> String: return Lang.t(s))
	_check(q.showing() and q.text() in think_en, "busy 46 s then idle: a long-think line (\"%s\")" % q.text())
	q.step(30.0)
	# Lv4
	hen.on_snapshot(4, 0.9)
	q.step(0.05)
	_check(not q.showing(), "shown at Lv4 without growing (launch, wake-up): no line")
	hen.on_snapshot(3, 0.6)
	q.step(30.0)
	hen.on_fatness(4, 0.85)   # she grows on screen: the level-up show plays, then she speaks
	var waited := 0.0
	while waited < 30.0 and (hen.shown_level() < 4 or hen.state in Hen.SHOWS):
		await _wait(0.25)
		waited += 0.25
		if hen.state in Hen.SHOWS:
			_check_quiet = _check_quiet and not q.showing()
	q.step(0.05)
	var lv4_en: Array = PetQuips.LINES["lv4"].map(func(s: String) -> String: return Lang.t(s))
	_check(_check_quiet, "nothing is said during the level-up show")
	_check(q.showing() and q.text() in lv4_en, "grew to Lv4 (show over after %.1f s): a mega-chonk line (\"%s\")" % [waited, q.text()])
	q.step(30.0)
	hen.on_fatness(4, 0.95)
	q.step(0.05)
	_check(not q.showing(), "staying at Lv4 does not repeat it")
	hen.on_snapshot(1, 0.0)
	q.step(30.0)
	# off switch
	cfg.quips_enabled = false
	_check(not q.say("combo") and not q.on_combo(100) and not q.say("feast") and not q.say("lv4") and not q.showing(), "quips_enabled = false: nothing is said")
	cfg.quips_enabled = true
	q.step(30.0)
	# asleep
	hen.set_nap("limit", true)
	await process_frame
	_check(not q.say("combo") and not q.showing(), "asleep: no quips")
	hen.set_nap("limit", false)
	await _wait(0.2)
	_check(q.say("feast") and q.text() in PetQuips.LINES["feast"].map(func(s: String) -> String: return Lang.t(s)), "awake again: a feast line (\"%s\")" % q.text())
	var win := Vector2(coop.size) / coop.content_scale_factor
	_check(Rect2(Vector2.ZERO, win).grow(1.0).encloses(Rect2(q.position, q.size)) and q.position.y + q.size.y <= coop.world.to_global(hen.bubble_point()).y + 1.0 and hen.bubble_point().y >= hen.head_point().y,
		"the bubble sits above her head, inside the window")
	for lang in ["en", "ja", "ko"]:
		Lang.apply(lang)
		var missing: Array = []
		for kind: String in PetQuips.LINES:
			for line: String in PetQuips.LINES[kind]:
				if Lang.t(line).replace(Lang.WJ, "") == line:
					missing.append(line)
		_check(missing.is_empty() and PetQuips.LINES.size() == 4, "%s: every milestone quip is translated %s" % [lang, missing])
	Lang.apply("en")
	coop.queue_free()
	await process_frame


# ---------------------------------------------------------------- [5] Main

func _test_main() -> void:
	print("[5] Main")
	var data := _tmp.path_join("data")
	var root_dir := data.path_join(CustomPets.FOLDER)
	AppConfig._data_arg = data
	_put(data.path_join("window.json"), JSON.stringify({"agents": {"claude": true}, "agents_picked": true, "language": "en"}))
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	get_root().add_child(main)
	await _wait(0.4)
	current_scene = main
	var seed_str := String(main.cfg.dna_seed)
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(data.path_join("window.json")))
	_check(seed_str.length() == 16 and saved is Dictionary and String(saved.get("dna_seed", "")) == seed_str, "a DNA seed is made on first launch and saved in window.json")
	_check(main.cfg.quips_enabled and saved.get("quips_enabled") == true, "Pet quips are on by default")
	var q: PetQuips = main.quips()
	main.hen.set_claude_state("idle")
	q.step(0.01)
	main._on_engine_sessions(2)   # the engine's sessions_changed(2): two parallel Claude sessions
	_check(main._agent_feast.count == 2 and main._feast_badge.count == 2 and not main._feast_badge.showing(), "2 parallel sessions under the quilt: the feast is on, its badge waits for her to wake")
	_check(not main.hen.is_visible_in_tree() and not q.showing(), "still under the quilt (waiting for the first usage %): no quips")
	main._on_engine_sessions(1)
	main._agent_feast.update(main._feast_now() + AgentFeast.DROP_GRACE_SEC + 0.1)
	_check(main._agent_feast.count == 0 and main._feast_badge.count == 0, "down to 1 session + the 5 s grace: the feast ends")
	main._end_session_wait()
	await _wait(0.6)
	main._on_engine_sessions(1)
	_check(not main._feast_badge.showing() and not q.showing(), "one session: no feast badge, no feast quip")
	main._on_engine_sessions(2)
	_check(main._feast_badge.showing() and main._feast_badge.text() == "2× FEAST!", "2 parallel sessions: \"2× FEAST!\" above the main pet (\"%s\")" % main._feast_badge.text())
	_check(q.showing() and q.text() in PetQuips.LINES["feast"].map(func(s: String) -> String: return Lang.t(s)), "feast starts (2 parallel sessions of the main pet's agent): the main pet says a feast line (\"%s\")" % q.text())
	q.step(30.0)
	main._combo.milestone.emit(50, 2, 1.0)
	_check(q.showing() and q.text() in PetQuips.LINES["combo"].map(func(s: String) -> String: return Lang.t(s)), "combo ×50 milestone reaches the quips")
	q.step(30.0)
	main._on_engine_sessions(3)
	_check(main._feast_badge.text() == "3× FEAST!", "a third session: 3× right away")
	main._on_engine_sessions(2)
	_check(main._feast_badge.text() == "3× FEAST!" and main._agent_feast.holding(), "3 -> 2: the badge holds 3× during the grace cooldown")
	main._reset_feed()
	_check(main._agent_feast.count == 0 and main._feast_badge.count == 0, "switching the main pet's feed resets its feast at once")

	print("    Settings + Pets tab")
	main._open_dashboard()
	await process_frame
	var sw := main._dash.find_child("QuipsSwitch", true, false) as Button
	_check(sw != null and sw.button_pressed, "Settings has the \"Pet quips\" switch, on")
	if sw != null:
		sw.button_pressed = false
	saved = JSON.parse_string(FileAccess.get_file_as_string(data.path_join("window.json")))
	_check(not main.cfg.quips_enabled and saved.get("quips_enabled") == false and String(saved.get("dna_seed", "")) == seed_str, "switch off: saved in window.json, seed kept")
	_check(not q.say("combo"), "and the main pet stays quiet")
	var again := AppConfig.load_default()
	_check(not again.quips_enabled and again.dna_seed == seed_str, "next launch reads both back")
	main._dash._set_tab(Dashboard.TAB_PETS)
	await process_frame
	var page: Node = main._dash._pages[Dashboard.TAB_PETS]
	var row := page.find_child("CustomPetsRow", true, false)
	var imp := page.find_child("ImportPet", true, false) as Button
	_check(imp != null and row != null and imp.get_parent() == row and imp.get_index() == 1 and row.get_child(0).name == "OpenCustomPets" and row.get_child(2).name == "ReloadCustomPets"
		and Lang.t(imp.text) == "Import Pet" and not imp.disabled, "\"Import Pet\" sits between \"Open Custom Pets Folder\" and \"Reload\"")
	var strip := page.find_child("BondStrip", true, false)
	var ok := strip != null
	if ok:
		ok = (strip.find_child("BondPersonality", true, false) as Label).text == "Tiger Mom"
		ok = ok and (strip.find_child("BondScore", true, false) as Label).text == PetBond.score(PetBond.hearts(""))
		ok = ok and int(strip.find_child("Hearts", true, false).hearts) == PetBond.hearts("")
		ok = ok and (strip.find_child("BondShiny", true, false) != null) == PetDna.is_shiny(seed_str, "")
		ok = ok and strip.find_child("PersonalityNext", true, false) == null and strip.find_child("Stat_appetite", true, false) == null and strip.find_child("BondMax", true, false) == null
	_check(ok, "Bond strip: the default hen is a Tiger Mom, 10-heart meter + score, SHINY tag only when shiny, no stat bars, no picker, no star / MAX label")
	PetDna.force_shiny = true
	main._dash._build_pets_page()
	_check(page.find_child("BondShiny", true, false) != null, "a shiny pet shows the SHINY tag on the strip")
	PetDna.force_shiny = false
	var cards := page.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.tooltip_text.contains("Tiger Mom"))
	_check(not cards.is_empty(), "pet cards carry personality + hearts in their tooltip")
	# import through the Dashboard
	var png := _tmp.path_join("downloads/Moon Cat.png")
	var img := Image.create_empty(60, 80, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(10, 10, 40, 70), Color(0.5, 0.5, 0.9))
	DirAccess.make_dir_recursive_absolute(png.get_base_dir())
	img.save_png(png)
	var res: Dictionary = main._dash.import_pet_file(png)
	await process_frame
	var prizes: PrizeTable = main.source.prizes
	_check(res.ok and prizes.by_id.has("custom:moon_cat") and FileAccess.file_exists(root_dir.path_join("moon_cat/pet.png")), "import from the Pets tab: the pack is written and Main reloaded it")
	_check(main._dash.import_note() == "Imported: Moon Cat" and (page.find_child("ImportNote", true, false) as Label) != null, "a confirmation line shows under the buttons (\"%s\")" % main._dash.import_note())
	var names := page.find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return l.text == "Moon Cat")
	_check(names.size() == 1, "and the new pet has a card on the Pets tab")
	res = main._dash.import_pet_file(_tmp.path_join("downloads/nope.png"))
	_check(not res.ok and main._dash.import_note() == "Import failed: file not found", "a failed import says why (\"%s\")" % main._dash.import_note())
	main._on_equip_requested("character", prizes.by_id["custom:moon_cat"])
	await process_frame
	_check(main.hen.character_dir() == root_dir.path_join("moon_cat") + "/" and main.hen.has_rig(), "the imported pet can be worn")
	var share: Dictionary = main._share_data()
	_check(share.get("bond", {}) == PetBond.card("custom:moon_cat", PetDna.is_shiny(seed_str, "custom:moon_cat")) and String(share.bond.personality) == PetBond.CUSTOM_DEFAULT,
		"the Share Chonk Card data carries the worn pet's personality + hearts (a custom pet starts as Zen Master)")
	# custom pet: the personality picker on the Pets tab
	main._dash._build_pets_page()
	var next := page.find_child("PersonalityNext", true, false) as Button
	var prev := page.find_child("PersonalityPrev", true, false) as Button
	_check(next != null and prev != null and (page.find_child("BondPersonality", true, false) as Label).text == "Zen Master", "wearing a custom pet: the strip shows Zen Master with < > buttons")
	if next != null:
		next.pressed.emit()
	_check(PetBond.personality("custom:moon_cat") == "焦慮暖心小天使" and (page.find_child("BondPersonality", true, false) as Label).text == "Anxious Sweetheart",
		"> picks the next personality and the strip shows it (%s)" % (page.find_child("BondPersonality", true, false) as Label).text)
	prev = page.find_child("PersonalityPrev", true, false) as Button
	if prev != null:
		prev.pressed.emit()
		(page.find_child("PersonalityPrev", true, false) as Button).pressed.emit()
	_check(PetBond.personality("custom:moon_cat") == "傲嬌" and String(main._share_data().bond.personality) == "傲嬌", "< twice: Tsundere, and the card data follows")
	_check(PetQuips.pool_of("care", "custom:moon_cat") == PetQuips.CARE["傲嬌"]["low"], "and the pet now talks like a Tsundere")
	_check(String(share.get("name", "")) == "Moon Cat", "and the imported pet's own name (\"%s\")" % share.get("name", ""))
	main.source.inventory.items["char_capybara"] = 1
	main._on_equip_requested("character", prizes.by_id["char_capybara"])
	await process_frame
	share = main._share_data()
	_check(Lang.t(String(share.get("name", ""))) == "Capybara", "wearing the Capybara: the card data says Capybara (\"%s\")" % Lang.t(String(share.get("name", ""))))
	main.queue_free()
	await process_frame
	AppConfig._data_arg = null
