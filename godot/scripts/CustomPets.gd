class_name CustomPets
extends RefCounted
## Custom pet packs (2026-12-12, Steam Workshop P3 foundation): players drop a folder into <data_dir>/custom_pets/<id>/
## and it shows up in the Pets tab, no code changes. Player guide: docs/CUSTOM_PETS.md.
##
## A pack is plain files outside the game (not imported resources), so everything here loads at run time with
## Image.load_from_file + ImageTexture.create_from_image - never ResourceLoader. scan() reads and checks every pack
## once and keeps the finished textures; the rest of the game only asks this class:
##   rig_data(dir)          HenRig.setup: anchors + body/head textures (simple packs get a rig built from one picture)
##   exists() / load_tex()  Hen.texture_for (nest.png, nest_front.png), HenWalkSwap (walk_lv1..4.png), Chicks (subagent_*.png)
## For res:// paths exists() / load_tex() are ResourceLoader.exists() / load(), so built-in packs behave exactly as before.
##
## Two ways to give art:
##   simple   pet.png (one picture for Lv1-4, or a 4-frame strip when width >= height * 3), or lv1.png .. lv4.png
##   full     rig/anchors.json + rig/body_1..4.png (+ head_*, head_open_* + mouth_*, head_sleep_*, head_over_*, head_over_cheek_*,
##            face_over_*), same layout as the built-in packs
## Either way, optional extras: bedtime.png, nest.png (+ nest_front.png), walk_lv1..4.png + walk.json, subagent_{stand,step,sit}.png.
## Whatever is left out falls back to the hen's (straw nest, window slide instead of walking, chicks).
##
## 1-click import: import_file(path) turns a .png (picture, 4-frame strip, multi-row sprite sheet) or a .zip into a new
## pack folder here, or a bundle .zip with several pack folders into one pack each (see "1-click import" at the end).
## pet.json may also carry incompatible_accessories / personality / color / license (_read_meta_extras).
##
## A bad pack never stops the game: broken JSON, missing / corrupt / empty pictures, unsafe folder names (".." etc.) are
## skipped with one "[custom_pets]" log line each.

const FOLDER := "custom_pets"
const ID_PREFIX := "custom:"       # prize id of a custom pet = ID_PREFIX + folder name
const CELL := 256                  # rig cell (Hen.CELL)
const UNIT := 64.0                 # anchors are written on a 64-unit grid (Hen.UNIT)
const NEST_SIZE := Vector2i(512, 256)        # the hen's nest.png canvas
const NEST_BOX := Rect2i(26, 48, 460, 200)   # where a nest of another size is fitted (bottom centre = the hen's nest bottom)
const NEST_FRONT_ROW := 0.55                 # no nest_front.png: the part of the home's drawing below this fraction is drawn in front of the pet
const SIMPLE_BOX := [172, 196, 220, 244]     # one picture: longest side at Lv1..4, in cell px
const MAX_PACKS := 64
const MAX_SIDE := 4096             # a picture larger than this is skipped
const MAX_PNG_BYTES := 16 * 1024 * 1024
const MAX_JSON_BYTES := 256 * 1024
const MAX_NAME := 40
const SCALE_MIN := 0.25
const SCALE_MAX := 2.0
const MAX_LICENSE := 200                     # pet.json "license": characters kept
const MAX_INCOMPATIBLE := 64                 # pet.json "incompatible_accessories": ids kept
const PNG_MAGIC := [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
const SUBAGENT := ["subagent_stand.png", "subagent_step.png", "subagent_sit.png"]
const ANCHOR_NEED := ["neck", "beak", "hat", "eye"]
const ANCHOR_POINTS := ["neck", "beak", "hat", "eye", "back", "chest"]
const ANCHOR_NUMBERS := ["scale", "seat_dy", "face_scale", "hat_scale", "neck_scale", "face_level"]

static var _packs := {}    # pack dir (absolute, ends with "/") -> pack
static var _roots := {}    # scanned root dir (ends with "/") -> true


## Where players put their packs: <data_dir>/custom_pets (the demo has its own data_dir, so its own folder).
static func root() -> String:
	return AppConfig.data_dir().path_join(FOLDER)


## Make the folder if it is not there yet and return it ("" when it cannot be made).
static func ensure_root(dir := "") -> String:
	var d := root() if dir == "" else dir
	if not DirAccess.dir_exists_absolute(d) and DirAccess.make_dir_recursive_absolute(d) != OK:
		_log("cannot create %s" % d)
		return ""
	return d


## The Pets tab button: make the folder, then open it in the file manager. Returns the folder ("" = could not).
static func open_folder(dir := "") -> String:
	var d := ensure_root(dir)
	if d != "" and DisplayServer.get_name() != "headless":
		OS.shell_open(d)
	return d


## A folder name we accept as a pack id: no path parts ("..", "/", "\\", ":"), no hidden / odd names.
static func valid_id(id: String) -> bool:
	if id == "" or id.length() > 64 or id != id.strip_edges() or id.begins_with(".") or id.ends_with(".") or id.contains(".."):
		return false
	for ch in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|"]:
		if id.contains(ch):
			return false
	for i in id.length():
		if id.unicode_at(i) < 32:
			return false
	return true


## Folder of pack `id` under `dir`, ends with "/"; "" for an unsafe id (never builds a path that leaves `dir`).
static func pack_dir(dir: String, id: String) -> String:
	if not valid_id(id):
		return ""
	return _norm(_norm(dir) + id)


## Read every pack under `dir` (default root()). Returns the good ones, sorted by name; forgets what an earlier scan found.
## Each: {id, item_id, dir, name, author, accessories, facing, scale, mode ("simple" / "rig"), nest, walk, subagent,
## incompatible_accessories, personality, color, license}.
static func scan(dir := "") -> Array:
	_packs = {}
	_roots = {}
	var base := _norm(root() if dir == "" else dir)
	_roots[base] = true
	var out: Array = []
	if not DirAccess.dir_exists_absolute(base):
		return out
	var da := DirAccess.open(base)
	if da == null:
		_log("cannot read %s" % base)
		return out
	var names: Array = Array(da.get_directories())
	names.sort()
	for n in names:
		var id := String(n)
		if out.size() >= MAX_PACKS:
			_log("more than %d packs, the rest are skipped" % MAX_PACKS)
			break
		var pdir := pack_dir(base, id)
		if pdir == "":
			_log("skip \"%s\": folder name not allowed" % id)
			continue
		var pack := _read_pack(id, pdir)
		if pack.is_empty():
			continue
		_packs[pdir] = pack
		out.append(pack)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return String(a.name).naturalnocasecmp_to(String(b.name)) < 0 if String(a.name) != String(b.name) else String(a.id) < String(b.id))
	if not out.is_empty():
		_log("%d pack(s) loaded from %s: %s" % [out.size(), base, ", ".join(out.map(func(p: Dictionary) -> String: return String(p.id)))])
	return out


## Packs found by the last scan.
static func packs() -> Array:
	return _packs.values()


## Is this path inside a scanned custom pets folder (whether or not the pack loaded)?
static func is_custom(path: String) -> bool:
	if path == "" or path.begins_with("res://"):
		return false
	for r in _roots:
		if path.begins_with(String(r)):
			return true
	return false


## The prizes.json-style item for a pack (PrizeTable.by_id; never in the drop table, no Steam itemdef). pet.json's
## incompatible_accessories / color / personality / license ride along like a built-in pet's prizes.json fields.
static func item_of(pack: Dictionary) -> Dictionary:
	var color := String(pack.get("color", ""))
	return {"id": String(pack.item_id), "name": String(pack.name), "type": "character", "rarity": "", "custom": true,
		"custom_dir": String(pack.dir), "accessories": bool(pack.accessories), "credit": String(pack.author),
		"color": color if color != "" else "#cccccc", "incompatible_accessories": (pack.get("incompatible_accessories", []) as Array).duplicate(),
		"personality": String(pack.get("personality", "")), "license": String(pack.get("license", ""))}


## The personality (a PetBond.PERSONALITIES key) pack `pet_id` ("custom:<id>" or the folder id) asks for in its pet.json.
## "" = none, or no such pack in the last scan. PetBond.personality uses it when the player has not picked one.
static func personality_of(pet_id: String) -> String:
	var id := pet_id.trim_prefix(ID_PREFIX)
	for pack: Dictionary in _packs.values():
		if String(pack.id) == id:
			return String(pack.get("personality", ""))
	return ""


## Pets tab picture: Lv1, cropped to the drawing. null when the pack is gone.
static func thumb(dir: String) -> Texture2D:
	return (_packs.get(_norm(dir), {}) as Dictionary).get("thumb")


## HenRig.setup for a custom pack: {anchors, bodies, heads, heads_open, mouths, heads_sleep}; {} = pack not loaded.
static func rig_data(dir: String) -> Dictionary:
	return (_packs.get(_norm(dir), {}) as Dictionary).get("rig", {})


## Like ResourceLoader.exists(), for both worlds: res:// asks Godot; a custom pack answers from what scan() accepted.
static func exists(path: String) -> bool:
	if not is_custom(path):
		return ResourceLoader.exists(path)
	return _file_tex(path) != null


## Like load() for a texture, for both worlds. null when a custom pack has no such (valid) file.
static func load_tex(path: String) -> Texture2D:
	if not is_custom(path):
		return load(path) as Texture2D
	return _file_tex(path)


## walk.json of a custom pack as scan() checked it ({} = no walk art); HenWalkSwap.load_art.
static func walk_meta(dir: String) -> Dictionary:
	return (_packs.get(_norm(dir), {}) as Dictionary).get("walk_meta", {})


static func _file_tex(path: String) -> Texture2D:
	var cut := path.rfind("/")
	if cut < 0:
		return null
	var pack: Dictionary = _packs.get(path.substr(0, cut + 1), {})
	return (pack.get("files", {}) as Dictionary).get(path.substr(cut + 1))


static func _norm(dir: String) -> String:
	var d := dir.replace("\\", "/")
	return d if d.ends_with("/") else d + "/"


static func _log(msg: String) -> void:
	print("[custom_pets] " + msg)


# ---------------------------------------------------------------- one pack

static func _read_pack(id: String, dir: String) -> Dictionary:
	var meta := _read_meta(id, dir)
	if meta.is_empty():
		return {}
	var has_rig := FileAccess.file_exists(dir + "rig/anchors.json")
	var rig := _read_rig(id, dir, float(meta.scale)) if has_rig else _read_simple(id, dir, String(meta.facing) == "left", float(meta.scale))
	if rig.is_empty():
		return {}
	var pack := {"id": id, "item_id": ID_PREFIX + id, "dir": dir, "name": meta.name, "author": meta.author, "facing": meta.facing,
		"scale": meta.scale, "mode": "rig" if has_rig else "simple", "rig": rig, "files": {}, "walk_meta": {},
		"accessories": bool(meta.get("accessories", has_rig)), "nest": false, "walk": false, "subagent": false,
		"incompatible_accessories": meta.incompatible_accessories, "personality": meta.personality, "color": meta.color, "license": meta.license}
	pack.thumb = _thumb_of(rig)
	_read_nest(pack)
	_read_bedtime(pack)
	_read_walk(pack)
	_read_subagent(pack)
	return pack


## pet.json (optional). {} = broken, skip the pack.
static func _read_meta(id: String, dir: String) -> Dictionary:
	var meta := {"name": id, "author": "", "facing": "left", "scale": 1.0, "incompatible_accessories": [], "personality": "", "color": "", "license": ""}
	var path := dir + "pet.json"
	if not FileAccess.file_exists(path):
		return meta
	var raw: Variant = _read_json(path)
	if not (raw is Dictionary):
		_log("skip \"%s\": pet.json is not valid JSON (expected an object)" % id)
		return {}
	var name: Variant = raw.get("name")
	if name is String and String(name).strip_edges() != "":
		meta.name = _clean_text(String(name))
	var author: Variant = raw.get("author")
	if author is String:
		meta.author = _clean_text(String(author))
	if raw.get("accessories") is bool:
		meta.accessories = bool(raw.accessories)
	var facing: Variant = raw.get("facing")
	if facing is String and String(facing).to_lower() in ["left", "right"]:
		meta.facing = String(facing).to_lower()
	elif facing != null:
		_log("\"%s\": pet.json facing must be \"left\" or \"right\", using \"left\"" % id)
	var sc: Variant = raw.get("scale")
	if sc is float or sc is int:
		if float(sc) > 0.0 and is_finite(float(sc)):
			meta.scale = clampf(float(sc), SCALE_MIN, SCALE_MAX)
		else:
			_log("\"%s\": pet.json scale must be a number above 0, using 1" % id)
	_read_meta_extras(id, raw, meta)
	return meta


## pet.json's optional store / creator fields (open-source edition, 2026-12-21). A wrong value is logged and left out;
## it never skips the pack.
##   incompatible_accessories  accessory ids this pet never wears (HenLook.is_compatible), e.g. ["face_headphones"]
##   personality               one of PetBond.PERSONALITIES: the Chinese key or its English / Japanese / Korean name
##   color                     "#rgb", "#rgba", "#rrggbb" or "#rrggbbaa": the pet's colour on cards (PrizeTable.item_color)
##   license                   a short line on how the art may be used (MAX_LICENSE characters)
static func _read_meta_extras(id: String, raw: Dictionary, meta: Dictionary) -> void:
	var bad: Variant = raw.get("incompatible_accessories")
	if bad is Array:
		var ids: Array = []
		var skipped := 0
		for v in bad:
			if v is String and acc_id_ok(String(v)) and ids.size() < MAX_INCOMPATIBLE:
				if not ids.has(String(v)):
					ids.append(String(v))
			else:
				skipped += 1
		if skipped > 0:
			_log("\"%s\": pet.json incompatible_accessories: %d value(s) ignored (ids look like \"neck_bow\", %d at most)" % [id, skipped, MAX_INCOMPATIBLE])
		meta.incompatible_accessories = ids
	elif bad != null:
		_log("\"%s\": pet.json incompatible_accessories must be a list of accessory ids, ignoring it" % id)
	var who: Variant = raw.get("personality")
	var key := PetBond.personality_from(String(who)) if who is String else ""
	if key != "":
		meta.personality = key
	elif who != null:
		_log("\"%s\": pet.json personality must be one of the 11 personalities (e.g. \"Zen Master\"), using the default" % id)
	var col: Variant = raw.get("color")
	if col is String and color_ok(String(col).strip_edges()):
		meta.color = String(col).strip_edges()
	elif col != null:
		_log("\"%s\": pet.json color must look like \"#f1a851\", ignoring it" % id)
	var lic: Variant = raw.get("license")
	if lic is String:
		meta.license = _clean_text(String(lic), MAX_LICENSE)
	elif lic != null:
		_log("\"%s\": pet.json license must be text, ignoring it" % id)


## An accessory id the way prizes.json writes them: 1-64 characters of a-z, 0-9 and "_" (e.g. "neck_bow").
static func acc_id_ok(s: String) -> bool:
	if s == "" or s.length() > 64:
		return false
	for i in s.length():
		var u := s.unicode_at(i)
		if not ((u >= 97 and u <= 122) or (u >= 48 and u <= 57) or u == 95):
			return false
	return true


## "#rgb", "#rgba", "#rrggbb" or "#rrggbbaa" (hex digits only).
static func color_ok(s: String) -> bool:
	if not s.begins_with("#") or not (s.length() in [4, 5, 7, 9]):
		return false
	for i in range(1, s.length()):
		if not "0123456789abcdefABCDEF".contains(s[i]):
			return false
	return true


static func _clean_text(s: String, max_len := MAX_NAME) -> String:
	var out := ""
	for i in s.length():
		if s.unicode_at(i) >= 32:
			out += s[i]
	return out.strip_edges().left(max_len)


static func _read_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > MAX_JSON_BYTES:
		return null
	var json := JSON.new()   # JSON.parse_string() prints an engine error on bad text; parse() only returns the code
	if json.parse(f.get_as_text()) != OK:
		return null
	return json.data


## One PNG from disk as RGBA8. null (after one log line) when it is missing, not a PNG, too large or empty.
static func _read_image(id: String, path: String, quiet_missing := false) -> Image:
	var file := path.get_file()
	if not FileAccess.file_exists(path):
		if not quiet_missing:
			_log("\"%s\": %s is missing" % [id, file])
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		_log("\"%s\": cannot open %s" % [id, file])
		return null
	var size := f.get_length()
	var head := f.get_buffer(8)
	f.close()
	if size > MAX_PNG_BYTES or head.size() < 8 or Array(head) != PNG_MAGIC:
		_log("\"%s\": %s is not a PNG file we can read" % [id, file])
		return null
	var img := Image.load_from_file(path)
	if img == null or img.is_empty() or img.get_width() <= 0 or img.get_height() <= 0:
		_log("\"%s\": %s is corrupt or empty" % [id, file])
		return null
	if img.get_width() > MAX_SIDE or img.get_height() > MAX_SIDE:
		_log("\"%s\": %s is larger than %d px" % [id, file, MAX_SIDE])
		return null
	if img.is_compressed() and img.decompress() != OK:
		_log("\"%s\": %s cannot be decoded" % [id, file])
		return null
	img.convert(Image.FORMAT_RGBA8)
	return img


static func _tex_of(img: Image) -> Texture2D:
	return ImageTexture.create_from_image(img)


## Small pixel art stays crisp when enlarged; big paintings get a smooth filter.
static func _resized(img: Image, w: int, h: int) -> Image:
	var out := img.duplicate() as Image
	if out.get_width() == w and out.get_height() == h:
		return out
	var pixel := maxi(img.get_width(), img.get_height()) <= 96 and w >= img.get_width()
	out.resize(maxi(w, 1), maxi(h, 1), Image.INTERPOLATE_NEAREST if pixel else Image.INTERPOLATE_LANCZOS)
	return out


# ---------------------------------------------------------------- simple packs: one picture / strip / lv1..4

static func _read_simple(id: String, dir: String, flip: bool, scale: float) -> Dictionary:
	var frames: Array = []   # 4 Images, each cropped to its drawing
	var single := false
	if FileAccess.file_exists(dir + "pet.png"):
		var img := _read_image(id, dir + "pet.png")
		if img == null:
			_log("skip \"%s\": pet.png cannot be used" % id)
			return {}
		if img.get_width() >= img.get_height() * 3:
			var fw := img.get_width() / 4
			for i in 4:
				frames.append(img.get_region(Rect2i(i * fw, 0, fw, img.get_height())))
		else:
			single = true
			for i in 4:
				frames.append(img)
	else:
		for lv in range(1, 5):
			var img := _read_image(id, dir + "lv%d.png" % lv, lv == 1)
			if img == null:
				if lv == 1:
					_log("skip \"%s\": no art found (need pet.png, lv1.png..lv4.png, or rig/anchors.json + rig/body_1..4.png)" % id)
				else:
					_log("skip \"%s\": lv1.png..lv4.png must all be there" % id)
				return {}
			frames.append(img)
	var longest := 1
	for i in 4:
		var used := (frames[i] as Image).get_used_rect()
		if not used.has_area():
			_log("skip \"%s\": the picture for Lv%d is fully transparent" % [id, i + 1])
			return {}
		frames[i] = (frames[i] as Image).get_region(used)
		longest = maxi(longest, maxi(used.size.x, used.size.y))
	var rig := {"anchors": {}, "bodies": {}, "heads": {}, "heads_open": {}, "mouths": {}, "heads_sleep": {}}
	var blank := _tex_of(Image.create_empty(CELL, CELL, false, Image.FORMAT_RGBA8))   # no separate head: the whole pet is the body
	for i in 4:
		var src: Image = frames[i]
		# one picture: it grows level by level; four pictures: keep the sizes the artist drew, biggest one fills the cell
		var k := float(SIMPLE_BOX[i]) / float(maxi(src.get_width(), src.get_height())) if single else float(SIMPLE_BOX[3]) / float(longest)
		var w := clampi(roundi(src.get_width() * k), 1, CELL)
		var h := clampi(roundi(src.get_height() * k), 1, CELL)
		var art := _resized(src, w, h)
		if flip:
			art.flip_x()   # the rig wants art facing right (it is mirrored on screen so the pet faces left)
		var cell := Image.create_empty(CELL, CELL, false, Image.FORMAT_RGBA8)
		var at := Vector2i((CELL - w) / 2, CELL - h)
		cell.blit_rect(art, Rect2i(0, 0, w, h), at)
		rig.bodies[i + 1] = _tex_of(cell)
		rig.heads[i + 1] = blank
		rig.anchors[str(i + 1)] = _auto_anchors(Rect2(at, Vector2(w, h)), scale)
	return rig


## Anchors for a picture with no rig: guessed from where the drawing is (cell px, art facing right).
static func _auto_anchors(box: Rect2, scale: float) -> Dictionary:
	var u := CELL / UNIT
	var x0 := box.position.x / u
	var y0 := box.position.y / u
	var w := box.size.x / u
	var h := box.size.y / u
	var cx := x0 + w / 2.0
	var a := {
		"neck": [cx + w * 0.12, y0 + h * 0.5],
		"hat": [cx + w * 0.12, y0 + h * 0.06],
		"eye": [cx + w * 0.25, y0 + h * 0.3],
		"beak": [x0 + w * 0.98, y0 + h * 0.4],
		"back": [x0 + w * 0.2, y0 + h * 0.5],
		"chest": [cx + w * 0.28, y0 + h * 0.62],
	}
	if not is_equal_approx(scale, 1.0):
		a["scale"] = scale
	return a


# ---------------------------------------------------------------- full rig packs

static func _read_rig(id: String, dir: String, scale: float) -> Dictionary:
	var raw: Variant = _read_json(dir + "rig/anchors.json")
	if not (raw is Dictionary) or not (raw.get("levels") is Dictionary):
		_log("skip \"%s\": rig/anchors.json is not valid (expected {\"levels\": {\"1\": {...} .. \"4\": {...}}})" % id)
		return {}
	var rig := {"anchors": {}, "bodies": {}, "heads": {}, "heads_open": {}, "mouths": {}, "heads_sleep": {},
		"heads_over": {}, "heads_over_cheek": {}, "faces_over": {}}
	var blank: Texture2D = null
	for lv in range(1, 5):
		var a := _clean_anchors(raw.levels.get(str(lv)))
		if a.is_empty():
			_log("skip \"%s\": rig/anchors.json level %d needs neck, beak, hat and eye as [x, y]" % [id, lv])
			return {}
		if not is_equal_approx(scale, 1.0):
			a["scale"] = float(a.get("scale", 1.0)) * scale
		rig.anchors[str(lv)] = a
		var body := _rig_image(id, dir + "rig/body_%d.png" % lv, false)
		if body == null:
			_log("skip \"%s\": rig/body_1.png..body_4.png must all be there" % id)
			return {}
		rig.bodies[lv] = _tex_of(body)
		var head := _rig_image(id, dir + "rig/head_%d.png" % lv, true)
		if head != null:
			rig.heads[lv] = _tex_of(head)
		else:
			if blank == null:
				blank = _tex_of(Image.create_empty(CELL, CELL, false, Image.FORMAT_RGBA8))
			rig.heads[lv] = blank
		var open := _rig_image(id, dir + "rig/head_open_%d.png" % lv, true)
		var mouth := _rig_image(id, dir + "rig/mouth_%d.png" % lv, true)
		if open != null and mouth != null:
			rig.heads_open[lv] = _tex_of(open)
			rig.mouths[lv] = _tex_of(mouth)
		var sleep := _rig_image(id, dir + "rig/head_sleep_%d.png" % lv, true)
		if sleep != null:
			rig.heads_sleep[lv] = _tex_of(sleep)
		# in front of the hat / face item (pony's near ear, bunny's ears, axolotl's gills): HenRig._heads_over ...
		for layer in [["head_over_%d.png", "heads_over"], ["head_over_cheek_%d.png", "heads_over_cheek"], ["face_over_%d.png", "faces_over"]]:
			var over := _rig_image(id, dir + "rig/" + String(layer[0]) % lv, true)
			if over != null:
				rig[layer[1]][lv] = _tex_of(over)
	return rig


## A rig picture must be a square cell; other square sizes are resized to 256.
static func _rig_image(id: String, path: String, optional: bool) -> Image:
	var img := _read_image(id, path, optional)
	if img == null:
		return null
	if img.get_width() != img.get_height():
		_log("\"%s\": rig/%s must be square (256 x 256)" % [id, path.get_file()])
		return null
	return _resized(img, CELL, CELL)


## One level of anchors.json with only values HenRig can use; {} when a needed point is missing or malformed.
static func _clean_anchors(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var a: Dictionary = (raw as Dictionary).duplicate(true)
	for key in ANCHOR_POINTS:
		if not a.has(key):
			continue
		var p: Variant = a[key]
		var ok: bool = p is Array and (p as Array).size() >= 2 and _is_num(p[0]) and _is_num(p[1])
		if ok:
			a[key] = [float(p[0]), float(p[1])]
		else:
			a.erase(key)
	for key in ANCHOR_NEED:
		if not a.has(key):
			return {}
	for key in ANCHOR_NUMBERS:
		if a.has(key) and not _is_num(a[key]):
			a.erase(key)
	var e: Variant = a.get("ellipse")   # optional, for HenRig.head_box / _place_blush
	if not (e is Array and e.size() == 4 and e.all(_is_num)):
		a.erase("ellipse")
	var ch: Variant = a.get("cheeks")
	if not (ch is Array and ch.size() <= 2 and ch.all(func(p: Variant) -> bool: return p is Array and p.size() == 2 and p.all(_is_num))):
		a.erase("cheeks")
	if a.has("scale"):
		a["scale"] = clampf(float(a["scale"]), SCALE_MIN, SCALE_MAX * 2.0)
	if a.has("face_level"):
		a["face_level"] = clampi(int(a["face_level"]), 1, 4)
	return a


static func _is_num(v: Variant) -> bool:
	return (v is float or v is int) and is_finite(float(v))


## Lv1 body with the head on top, cropped to the drawing.
static func _thumb_of(rig: Dictionary) -> Texture2D:
	var out := (rig.bodies[1] as Texture2D).get_image()
	var head := (rig.heads[1] as Texture2D).get_image()
	out.blend_rect(head, Rect2i(Vector2i.ZERO, head.get_size()), Vector2i.ZERO)
	var used := out.get_used_rect()
	return _tex_of(out.get_region(used) if used.has_area() else out)


# ---------------------------------------------------------------- extras: home, walk, subagent babies

## bedtime.png: the pet tucked in under its quilt, shown while it waits for a session (Hen.bedtime_texture). Same layout as
## the hen's hen_bedtime.png: a square cell (resized to 256), facing right, the quilt's hem on row 202 of 256.
## Without it the pet sleeps under the hen's quilt picture.
static func _read_bedtime(pack: Dictionary) -> void:
	var id := String(pack.id)
	var img := _read_image(id, String(pack.dir) + "bedtime.png", true)
	if img == null:
		return
	if img.get_width() != img.get_height() or not img.get_used_rect().has_area():
		_log("\"%s\": bedtime.png must be a square picture (256 x 256) with something drawn in it, ignoring it" % id)
		return
	pack.files["bedtime.png"] = _tex_of(_resized(img, CELL, CELL))


## nest.png (+ nest_front.png). The hen's nest canvas is 512 x 256; a picture of another size is fitted where the nest sits.
static func _read_nest(pack: Dictionary) -> void:
	var id := String(pack.id)
	var dir := String(pack.dir)
	var img := _read_image(id, dir + "nest.png", true)
	if img == null:
		return
	var used := img.get_used_rect()
	if not used.has_area():
		_log("\"%s\": nest.png is fully transparent, using the default nest" % id)
		return
	var front := _read_image(id, dir + "nest_front.png", true)
	if front != null and front.get_size() != img.get_size():
		_log("\"%s\": nest_front.png must be the same size as nest.png, ignoring it" % id)
		front = null
	if img.get_size() == NEST_SIZE:
		pack.files["nest.png"] = _tex_of(img)
		if front != null:
			pack.files["nest_front.png"] = _tex_of(front)
	else:
		var k := minf(float(NEST_BOX.size.x) / used.size.x, float(NEST_BOX.size.y) / used.size.y)
		var w := maxi(roundi(used.size.x * k), 1)
		var h := maxi(roundi(used.size.y * k), 1)
		var at := Vector2i(NEST_BOX.position.x + (NEST_BOX.size.x - w) / 2, NEST_BOX.end.y - h)
		for pair in [["nest.png", img], ["nest_front.png", front]]:
			if pair[1] == null:
				continue
			var canvas := Image.create_empty(NEST_SIZE.x, NEST_SIZE.y, false, Image.FORMAT_RGBA8)
			canvas.blit_rect(_resized((pair[1] as Image).get_region(used), w, h), Rect2i(0, 0, w, h), at)   # same crop for both, so they stay lined up
			pack.files[pair[0]] = _tex_of(canvas)
	if not pack.files.has("nest_front.png"):
		# no front given: the lower part of the home goes in front of the pet, so it sits in it (otherwise Hen.texture_for
		# would fall back to the straw nest's front and draw straw over this home)
		var whole := (pack.files["nest.png"] as Texture2D).get_image()
		var box := whole.get_used_rect()
		var cut := box.position.y + roundi(box.size.y * NEST_FRONT_ROW)
		var lower := Image.create_empty(NEST_SIZE.x, NEST_SIZE.y, false, Image.FORMAT_RGBA8)
		lower.blit_rect(whole, Rect2i(0, cut, NEST_SIZE.x, NEST_SIZE.y - cut), Vector2i(0, cut))
		pack.files["nest_front.png"] = _tex_of(lower)
	pack.nest = true


## walk_lv1..4.png + walk.json (same as tools/hen_walk.py --character writes): 256 px cells in a row, art facing right.
static func _read_walk(pack: Dictionary) -> void:
	var id := String(pack.id)
	var dir := String(pack.dir)
	if not FileAccess.file_exists(dir + "walk.json"):
		return
	var raw: Variant = _read_json(dir + "walk.json")
	if not (raw is Dictionary) or not (raw.get("walk") is Dictionary):
		_log("\"%s\": walk.json is not valid, the pet will slide instead of walking" % id)
		return
	var meta := {"stand_frame": maxi(int(raw.stand_frame), 0) if _is_num(raw.get("stand_frame")) else 1, "walk": {}}
	var texs := {}
	for lv in range(1, 5):
		var m: Variant = raw.walk.get(str(lv))
		var img := _read_image(id, dir + "walk_lv%d.png" % lv)
		var frames := int(m.get("frames", 4)) if m is Dictionary and _is_num(m.get("frames", 4)) else 0
		if img == null or frames < 1 or frames > 16 or img.get_height() != CELL or img.get_width() != CELL * frames:
			_log("\"%s\": walk_lv%d.png must be %d-px cells in one row matching walk.json frames; the pet will slide instead of walking" % [id, lv, CELL])
			return
		var sc := float(m.get("scale", 1.0)) if _is_num(m.get("scale", 1.0)) else 1.0
		meta.walk[str(lv)] = {"frames": frames, "scale": clampf(sc, SCALE_MIN, SCALE_MAX * 2.0) * float(pack.scale)}
		texs["walk_lv%d.png" % lv] = _tex_of(img)
	pack.files.merge(texs)
	pack.walk_meta = meta
	pack.walk = true


## subagent_stand / step / sit.png: all three or none (Chicks scales them by height, so any size works).
static func _read_subagent(pack: Dictionary) -> void:
	var id := String(pack.id)
	var dir := String(pack.dir)
	var any := false
	for n in SUBAGENT:
		any = any or FileAccess.file_exists(dir + String(n))
	if not any:
		return
	var texs := {}
	for n in SUBAGENT:
		var img := _read_image(id, dir + String(n))
		if img == null or not img.get_used_rect().has_area():
			_log("\"%s\": subagent_stand.png, subagent_step.png and subagent_sit.png must all be there; using the default chicks" % id)
			return
		texs[String(n)] = _tex_of(img)
	pack.files.merge(texs)
	pack.subagent = true


# ---------------------------------------------------------------- 1-click import (.png / .zip), 2026-12-12
# Pets tab "Import Pet" (Dashboard) and tests call import_file(): one picture, a 4-frame strip, a multi-row sprite sheet
# or a zip becomes a new pack folder under the custom pets root. Nothing outside that folder is written, an existing
# pack is never overwritten (the new folder gets _2, _3 ...), and the caller rescans afterwards (Main.reload_custom_pets).
#   .png  single picture / 4-frame strip  -> copied as pet.png
#         sprite sheet (4+ rows, 2+ columns) -> the first frame of the first row becomes pet.png; the first later row
#         with 4+ frames becomes walk_lv1..4.png + walk.json
#   .zip  with pet.json / pet.png / rig/anchors.json inside -> that pack is unpacked (only .png / .json, root and rig/)
#         several pack folders side by side (a bundle, e.g. a store's 8-pet bundle) -> each becomes a pack, in one go
#         anything else -> the largest .png inside is imported like a .png
# Zips are read with Godot's ZIPReader. Before anything is unpacked the zip's own file list is checked: a name with
# "..", an absolute path or a drive letter, more than IMPORT_MAX_BYTES unpacked in total (a bundle: that much per pack,
# IMPORT_MAX_BUNDLE_BYTES at most) or more than IMPORT_MAX_PACKS pack folders, rejects the whole zip.

const IMPORT_MAX_BYTES := 50 * 1024 * 1024   # unpacked size of everything in a zip
const IMPORT_MAX_ENTRIES := 2000
const IMPORT_MAX_PACKS := 16                       # pack folders in one bundle zip
const IMPORT_MAX_BUNDLE_BYTES := 150 * 1024 * 1024  # a bundle may unpack IMPORT_MAX_BYTES per pack, at most this in total
const IMPORT_KEY_MAX_PX := 2048 * 2048       # a solid key-colour background is only removed on pictures up to this size
const GRID_MIN_ROWS := 4
const GRID_MIN_COLS := 2
const GRID_MAX := 16                         # most rows / columns we look for
const GRID_MIN_CELL := 8                     # px
const WALK_MIN_FRAMES := 4
const WALK_MAX_FRAMES := 8
const TALL_SHEET := Vector2i(8, 9)           # columns x rows of the usual tall companion sheet (when its cells have no clear gaps)
## import_file error codes -> what the Pets tab says (Chinese = translation key)
const IMPORT_ERRORS := {
	"missing": "匯入失敗：找不到檔案",
	"type": "匯入失敗：只收 .png 或 .zip",
	"image": "匯入失敗：圖片讀不了",
	"unsafe_zip": "匯入失敗：ZIP 不安全",
	"too_big": "匯入失敗：ZIP 太大",
	"no_image": "匯入失敗：ZIP 裡沒有圖片",
	"write": "匯入失敗：寫不進資料夾",
}


## Import one .png or .zip as a new custom pet under `custom_root` ("" = root()).
## Returns {ok, id, dir, name, kind ("picture" / "strip" / "sheet" / "pack" / "bundle"), walk, error ("" or an IMPORT_ERRORS key),
## packs ([{id, dir, name}] for every pack made: one, or each pack of a bundle; then id / dir = the first, name = all names)}.
static func import_file(src_path: String, custom_root := "") -> Dictionary:
	var res := {"ok": false, "id": "", "dir": "", "name": "", "kind": "", "walk": false, "error": "", "packs": []}
	var src := src_path.replace("\\", "/")
	if src == "" or not FileAccess.file_exists(src):
		return _import_fail(res, "missing", src)
	var ext := src.get_extension().to_lower()
	if ext != "png" and ext != "zip":
		return _import_fail(res, "type", src)
	var base := ensure_root(custom_root)
	if base == "":
		return _import_fail(res, "write", src)
	base = _norm(base)
	var stem := src.get_file().get_basename()
	if ext == "png":
		var img := _read_image("import", src)
		if img == null:
			return _import_fail(res, "image", src)
		return _import_image(res, img, stem, base, src)
	return _import_zip(res, src, stem, base)


## A folder name made from any file name: ASCII letters / digits / - / _ (lower case), other scripts' letters kept,
## everything else becomes "_". Never empty, never unsafe (valid_id).
static func safe_slug(name: String) -> String:
	var out := ""
	for i in name.length():
		var u := name.unicode_at(i)
		var ch := name[i]
		if (u >= 48 and u <= 57) or (u >= 97 and u <= 122) or ch == "-" or ch == "_":
			out += ch
		elif u >= 65 and u <= 90:
			out += ch.to_lower()
		elif u >= 0x80 and ch.strip_edges() != "":
			out += ch
		elif not out.ends_with("_"):
			out += "_"
	out = out.left(40)
	while out.begins_with("_") or out.begins_with("-"):
		out = out.substr(1)
	while out.ends_with("_") or out.ends_with("-"):
		out = out.left(out.length() - 1)
	return out if valid_id(out) else "pet"


static func _import_fail(res: Dictionary, code: String, src: String) -> Dictionary:
	res.error = code
	_log("import failed (%s): %s" % [code, src.get_file()])
	return res


## A new, empty pack folder for `stem` under `base`: <slug>, or <slug>_2, _3 ... when taken. "" = cannot be made.
static func _new_pack_dir(base: String, stem: String) -> String:
	var slug := safe_slug(stem)
	var id := slug
	var n := 2
	while DirAccess.dir_exists_absolute(base + id) or FileAccess.file_exists(base + id):
		id = "%s_%d" % [slug.left(36), n]
		n += 1
		if n > 999:
			return ""
	if DirAccess.make_dir_recursive_absolute(base + id) != OK:
		return ""
	return base + id + "/"


static func _pretty_name(stem: String) -> String:
	var s := _clean_text(stem.replace("_", " ").replace("-", " "))
	return s.capitalize() if s != "" and s == s.to_lower() else (s if s != "" else "Pet")


static func _write_bytes(path: String, bytes: PackedByteArray) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(bytes)
	f.close()
	return true


static func _remove_dir(dir: String) -> void:
	var da := DirAccess.open(dir)
	if da == null:
		return
	for d in da.get_directories():
		_remove_dir(dir.path_join(d))
	for f in da.get_files():
		da.remove(f)
	DirAccess.remove_absolute(dir)


## One decoded picture -> a new pack: sprite sheet (sliced), or copied as it is (single picture / 4-frame strip).
## `src` = the PNG on disk when there is one (copied byte for byte if we did not change the picture).
static func _import_image(res: Dictionary, img: Image, stem: String, base: String, src := "") -> Dictionary:
	var keyed := _key_background(img)
	if not img.get_used_rect().has_area():
		return _import_fail(res, "image", stem)
	var grid := _find_grid(img)
	var dir := _new_pack_dir(base, stem)
	if dir == "":
		return _import_fail(res, "write", stem)
	var ok := true
	var meta := {"name": _pretty_name(stem), "facing": "left", "scale": 1.0, "accessories": false}
	if grid.is_empty():
		res.kind = "strip" if img.get_width() >= img.get_height() * 3 else "picture"
		if src != "" and not keyed:
			ok = _write_bytes(dir + "pet.png", FileAccess.get_file_as_bytes(src))
		else:
			ok = img.save_png(dir + "pet.png") == OK
	else:
		res.kind = "sheet"
		var idle := Rect2i()
		var idle_row := -1
		for r in int(grid.rows):
			var cells := _row_cells(img, grid, r)
			if not cells.is_empty():
				idle = cells[0]
				idle_row = r
				break
		if idle_row < 0:
			_remove_dir(dir)
			return _import_fail(res, "image", stem)
		var pet := img.get_region(idle)
		pet = pet.get_region(pet.get_used_rect())
		ok = pet.save_png(dir + "pet.png") == OK
		for r in range(idle_row + 1, int(grid.rows)):
			var cells := _row_cells(img, grid, r)
			if cells.size() >= WALK_MIN_FRAMES:
				res.walk = ok and _write_walk(img, cells.slice(0, WALK_MAX_FRAMES), maxi(pet.get_width(), pet.get_height()), dir)
				break
		_log("import: %s is a sprite sheet (%d rows x %d columns): idle frame -> pet.png%s" % [stem, int(grid.rows), int(grid.cols),
			", walk row -> walk_lv1..4.png" if res.walk else ""])
	ok = ok and _write_bytes(dir + "pet.json", (JSON.stringify(meta, "  ", false) + "\n").to_utf8_buffer())
	if not ok:
		_remove_dir(dir)
		return _import_fail(res, "write", stem)
	return _import_done(res, dir, String(meta.name))


static func _import_done(res: Dictionary, dir: String, name: String) -> Dictionary:
	res.ok = true
	res.dir = dir
	res.id = dir.trim_suffix("/").get_file()
	res.name = name
	res.packs = [{"id": res.id, "dir": dir, "name": name}]
	_log("imported \"%s\" (%s) -> %s" % [res.id, res.kind, dir])
	return res


## A picture with no transparency whose four corners are one strong key colour (magenta, green screen ...): that colour
## becomes transparent. Returns true when the picture was changed. Plain white / black / pastel backgrounds are left alone
## (the pet itself may use those colours).
static func _key_background(img: Image) -> bool:
	var w := img.get_width()
	var h := img.get_height()
	if w * h > IMPORT_KEY_MAX_PX or img.detect_alpha() != Image.ALPHA_NONE:
		return false
	var key := img.get_pixel(0, 0)
	if key.s < 0.8 or key.v < 0.8:
		return false
	for p in [Vector2i(w - 1, 0), Vector2i(0, h - 1), Vector2i(w - 1, h - 1)]:
		if not _near(img.get_pixelv(p), key):
			return false
	var data := img.get_data()
	var kr := int(round(key.r * 255.0))
	var kg := int(round(key.g * 255.0))
	var kb := int(round(key.b * 255.0))
	var i := 0
	var n := data.size()
	while i < n:
		if absi(data[i] - kr) <= 24 and absi(data[i + 1] - kg) <= 24 and absi(data[i + 2] - kb) <= 24:
			data[i + 3] = 0
		i += 4
	img.set_data(w, h, false, Image.FORMAT_RGBA8, data)
	return true


static func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.1 and absf(a.g - b.g) < 0.1 and absf(a.b - b.b) < 0.1


## Is this a sprite sheet with GRID_MIN_ROWS+ rows and GRID_MIN_COLS+ columns? {} = no (treat it as one picture / a strip).
## {rows, cols, ys: [[y, h] per row], xs: [[x, w] per column] or [] = find the frames of a row by their gaps}.
##  1. even grid: the most rows / columns (up to GRID_MAX) that divide the picture evenly with every inner grid line empty
##  2. bands: rows of drawings separated by empty lines, about the same height; frames in a row separated by empty columns
##  3. a tall sheet (height > width * 1.1) that divides into TALL_SHEET cells of a sensible shape, even without clear gaps
static func _find_grid(img: Image) -> Dictionary:
	var w := img.get_width()
	var h := img.get_height()
	var rows := _even_split(img, h, true)
	var cols := _even_split(img, w, false)
	if rows >= GRID_MIN_ROWS and cols >= GRID_MIN_COLS:
		return _even_grid(w, h, rows, cols)
	var bands := _bands(img, Rect2i(0, 0, w, h), true)
	if bands.size() >= GRID_MIN_ROWS and bands.size() <= GRID_MAX * 2:
		var hs: Array = bands.map(func(b: Array) -> int: return int(b[1]))
		hs.sort()
		var mid := float(hs[hs.size() / 2])
		if float(hs[-1]) <= mid * 2.5 and float(hs[0]) >= mid * 0.3:
			var first := _bands(img, Rect2i(0, int(bands[0][0]), w, int(bands[0][1])), false)
			if first.size() >= GRID_MIN_COLS:
				return {"rows": bands.size(), "cols": first.size(), "ys": bands, "xs": []}
	if h > w * 1.1 and w % TALL_SHEET.x == 0 and h % TALL_SHEET.y == 0:
		var shape := float(w / TALL_SHEET.x) / float(h / TALL_SHEET.y)
		if shape >= 0.75 and shape <= 1.34 and _corners_clear(img, TALL_SHEET.y, TALL_SHEET.x) >= 0.9:
			return _even_grid(w, h, TALL_SHEET.y, TALL_SHEET.x)
	return {}


## How many of the inner crossings of a rows x cols grid are empty (3 x 3 px each), 0..1. Frames of a real sheet may
## touch their cell edges but leave the cell corners free; one big tall picture covers the crossings in its middle.
static func _corners_clear(img: Image, rows: int, cols: int) -> float:
	var clear := 0
	for r in range(1, rows):
		for c in range(1, cols):
			if img.get_region(Rect2i(c * img.get_width() / cols - 1, r * img.get_height() / rows - 1, 3, 3)).is_invisible():
				clear += 1
	return float(clear) / float(maxi((rows - 1) * (cols - 1), 1))


static func _even_grid(w: int, h: int, rows: int, cols: int) -> Dictionary:
	var ys: Array = []
	var xs: Array = []
	for r in rows:
		ys.append([r * h / rows, h / rows])
	for c in cols:
		xs.append([c * w / cols, w / cols])
	return {"rows": rows, "cols": cols, "ys": ys, "xs": xs}


## The largest n (2..GRID_MAX) that divides `length` evenly with all n - 1 inner lines (2 px each) fully transparent; 1 = none.
static func _even_split(img: Image, length: int, horizontal_lines: bool) -> int:
	var w := img.get_width()
	var h := img.get_height()
	for n in range(GRID_MAX, 1, -1):
		if length % n != 0 or length / n < GRID_MIN_CELL:
			continue
		var clear := true
		for k in range(1, n):
			var at := k * length / n
			var line := Rect2i(0, at - 1, w, 2) if horizontal_lines else Rect2i(at - 1, 0, 2, h)
			if not img.get_region(line).is_invisible():
				clear = false
				break
		if clear:
			return n
	return 1


## Runs of non-empty rows (rows = true) or columns inside `area`: [[start, length], ...] in picture px. Runs under 3 px
## (stray dots) are dropped.
static func _bands(img: Image, area: Rect2i, rows: bool) -> Array:
	var out: Array = []
	var n := area.size.y if rows else area.size.x
	var start := -1
	for i in n + 1:
		var filled := false
		if i < n:
			var line := Rect2i(area.position.x, area.position.y + i, area.size.x, 1) if rows else Rect2i(area.position.x + i, area.position.y, 1, area.size.y)
			filled = not img.get_region(line).is_invisible()
		if filled and start < 0:
			start = i
		elif not filled and start >= 0:
			if i - start >= 3:
				out.append([(area.position.y if rows else area.position.x) + start, i - start])
			start = -1
	return out


## The non-empty frames of row `r`, left to right, in picture px.
static func _row_cells(img: Image, grid: Dictionary, r: int) -> Array:
	var y := int(grid.ys[r][0])
	var h := int(grid.ys[r][1])
	var out: Array = []
	if (grid.xs as Array).is_empty():
		for b: Array in _bands(img, Rect2i(0, y, img.get_width(), h), false):
			out.append(Rect2i(int(b[0]), y, int(b[1]), h))
	else:
		for x: Array in grid.xs:
			var cell := Rect2i(int(x[0]), y, int(x[1]), h)
			if not img.get_region(cell).is_invisible():
				out.append(cell)
	return out


## walk_lv1..4.png + walk.json from the frames of one sheet row. The frames keep the size they have next to the idle
## frame (`idle_side` = its longest side, which is SIMPLE_BOX px at each level), are centred in 256 px cells and stand
## on the cell's bottom edge. false = could not be written (the pet then slides instead of walking).
static func _write_walk(img: Image, cells: Array, idle_side: int, dir: String) -> bool:
	var frames: Array = []
	var top := 1 << 30
	var bottom := 0
	var widest := 1
	for c: Rect2i in cells:
		var f := img.get_region(c)
		var used := f.get_used_rect()
		if not used.has_area():
			return false
		top = mini(top, used.position.y)
		bottom = maxi(bottom, used.end.y)
		widest = maxi(widest, used.size.x)
		frames.append([f, used])
	var tall := bottom - top   # one shared height: a bobbing walk keeps its bob
	if tall <= 0:
		return false
	var walk := {}
	for lv in range(1, 5):
		var k := minf(float(SIMPLE_BOX[lv - 1]) / float(maxi(idle_side, 1)), minf(float(CELL) / float(widest), float(CELL) / float(tall)))
		var strip := Image.create_empty(CELL * frames.size(), CELL, false, Image.FORMAT_RGBA8)
		for i in frames.size():
			var f: Image = frames[i][0]
			var used: Rect2i = frames[i][1]
			var cut := f.get_region(Rect2i(used.position.x, top, used.size.x, mini(tall, f.get_height() - top)))
			var fw := clampi(roundi(cut.get_width() * k), 1, CELL)
			var fh := clampi(roundi(cut.get_height() * k), 1, CELL)
			var art := _resized(cut, fw, fh)
			strip.blit_rect(art, Rect2i(0, 0, fw, fh), Vector2i(i * CELL + (CELL - fw) / 2, CELL - fh))
		if strip.save_png(dir + "walk_lv%d.png" % lv) != OK:
			return false
		walk[str(lv)] = {"frames": frames.size(), "scale": 1.0}
	return _write_bytes(dir + "walk.json", (JSON.stringify({"stand_frame": 0, "walk": walk}, "  ", false) + "\n").to_utf8_buffer())


# ---------------------------------------------------------------- zip

static func _import_zip(res: Dictionary, src: String, stem: String, base: String) -> Dictionary:
	var entries: Variant = _zip_entries(src)
	if entries == null:
		return _import_fail(res, "unsafe_zip", src)
	var total := 0
	for name: String in entries:
		if not _zip_name_ok(name):
			_log("import: zip entry not allowed: %s" % name.c_escape().left(80))
			return _import_fail(res, "unsafe_zip", src)
		total += int(entries[name])
	var roots := _pack_roots((entries as Dictionary).keys())
	if roots.size() > IMPORT_MAX_PACKS or total > _import_cap(roots.size()) or (entries as Dictionary).size() > IMPORT_MAX_ENTRIES:
		return _import_fail(res, "too_big", src)
	var zip := ZIPReader.new()
	if zip.open(src) != OK:
		return _import_fail(res, "unsafe_zip", src)
	for f in zip.get_files():
		if not (entries as Dictionary).has(String(f)):   # the reader sees a file the zip's own list does not: do not trust it
			zip.close()
			return _import_fail(res, "unsafe_zip", src)
	var names: Array = (entries as Dictionary).keys()
	# Token Eater packs inside? One pack folder (the shortest path holding pet.json / pet.png / rig/anchors.json) is unpacked
	# as before; several side by side are a bundle and each becomes its own pack (open-source edition, 2026-12-21)
	if roots.size() == 1:
		var only := String(roots[0])
		var out := _unpack_pack(res, zip, entries, only, only.trim_suffix("/").get_file() if only != "" else stem, base)
		zip.close()
		return out
	if roots.size() > 1:
		var bundle := _unpack_bundle(res, zip, entries, roots, base)
		zip.close()
		return bundle
	# no pack: the largest picture in the zip is the pet
	var best := ""
	for name: String in names:
		if name.get_extension().to_lower() == "png" and int(entries[name]) <= MAX_PNG_BYTES and (best == "" or int(entries[name]) > int(entries[best])):
			best = name
	if best == "":
		zip.close()
		return _import_fail(res, "no_image", src)
	var bytes := zip.read_file(best)
	zip.close()
	var img := _image_of(bytes)
	if img == null:
		return _import_fail(res, "image", src)
	return _import_image(res, img, stem, base)


## Pack folders inside a zip: every folder holding pet.json / pet.png / rig/anchors.json ("" = the zip's root), minus
## folders inside another one (a pack's own sub-folders belong to it). Sorted. One = a pack, more = a bundle.
static func _pack_roots(names: Array) -> Array:
	var found := {}
	for name: String in names:
		for mark in ["pet.json", "pet.png", "rig/anchors.json"]:
			if name == mark or name.ends_with("/" + mark):
				found[name.left(name.length() - String(mark).length())] = true
	var roots: Array = found.keys()
	roots.sort()
	var out: Array = []
	for r: String in roots:
		if not roots.any(func(o: String) -> bool: return o != r and r.begins_with(o)):
			out.append(r)
	return out


## Most bytes a zip with `packs` pack folders may unpack to: IMPORT_MAX_BYTES per pack (one for a zip with no pack),
## never more than IMPORT_MAX_BUNDLE_BYTES.
static func _import_cap(packs: int) -> int:
	return mini(IMPORT_MAX_BYTES * maxi(packs, 1), IMPORT_MAX_BUNDLE_BYTES)


## A bundle: every pack folder becomes its own pack, all in this one import. All or nothing: when one cannot be written
## the packs made so far are removed again. res: id / dir = the first pack, name = all names ("A, B, C"), packs = each.
static func _unpack_bundle(res: Dictionary, zip: ZIPReader, entries: Dictionary, roots: Array, base: String) -> Dictionary:
	var made: Array = []
	for r: String in roots:
		var one := res.duplicate(true)
		_unpack_pack(one, zip, entries, r, r.trim_suffix("/").get_file(), base)
		if not bool(one.ok):
			for m: Dictionary in made:
				_remove_dir(String(m.dir))
			return _import_fail(res, String(one.error), "bundle folder " + r.c_escape().left(60))
		made.append(one)
	res.ok = true
	res.kind = "bundle"
	res.id = made[0].id
	res.dir = made[0].dir
	res.name = ", ".join(made.map(func(m: Dictionary) -> String: return String(m.name)))
	res.walk = made.any(func(m: Dictionary) -> bool: return bool(m.walk))
	res.packs = made.map(func(m: Dictionary) -> Dictionary: return (m.packs as Array)[0])
	_log("imported a bundle of %d pets: %s" % [made.size(), ", ".join(made.map(func(m: Dictionary) -> String: return String(m.id)))])
	return res


## Copy a pack out of the zip: only .png / .json, only in the pack's root and its rig/ folder.
static func _unpack_pack(res: Dictionary, zip: ZIPReader, entries: Dictionary, pack_root: String, stem: String, base: String) -> Dictionary:
	var dir := _new_pack_dir(base, stem)
	if dir == "":
		return _import_fail(res, "write", stem)
	var wrote := 0
	for name: String in entries:
		if not name.begins_with(pack_root) or name.ends_with("/"):
			continue
		var rel := name.substr(pack_root.length())
		var parts := rel.split("/")
		var ext := rel.get_extension().to_lower()
		if (ext != "png" and ext != "json") or parts.size() > 2 or (parts.size() == 2 and parts[0] != "rig") or not valid_id(parts[-1]):
			continue
		if int(entries[name]) > (MAX_PNG_BYTES if ext == "png" else MAX_JSON_BYTES):
			continue
		if parts.size() == 2:
			DirAccess.make_dir_recursive_absolute(dir + "rig")
		if not _write_bytes(dir + rel, zip.read_file(name)):
			_remove_dir(dir)
			return _import_fail(res, "write", stem)
		wrote += 1
	if wrote == 0:
		_remove_dir(dir)
		return _import_fail(res, "no_image", stem)
	res.kind = "pack"
	res.walk = FileAccess.file_exists(dir + "walk.json")
	var meta := _read_meta(dir.trim_suffix("/").get_file(), dir)
	return _import_done(res, dir, String(meta.get("name", stem)))


static func _image_of(bytes: PackedByteArray) -> Image:
	if bytes.size() < 8 or bytes.size() > MAX_PNG_BYTES or Array(bytes.slice(0, 8)) != PNG_MAGIC:
		return null
	var img := Image.new()
	if img.load_png_from_buffer(bytes) != OK or img.is_empty() or img.get_width() > MAX_SIDE or img.get_height() > MAX_SIDE:
		return null
	img.convert(Image.FORMAT_RGBA8)
	return img


## A zip entry name we accept: relative, no ".." part, no drive letter, no control characters.
static func _zip_name_ok(name: String) -> bool:
	if name == "" or name.length() > 240 or name.begins_with("/") or name.contains("\\") or name.contains(":"):
		return false
	for i in name.length():
		if name.unicode_at(i) < 32:
			return false
	for part in name.split("/"):
		if part == ".." or part == ".":
			return false
	return true


## The zip's own file list (central directory): {entry name: unpacked size in bytes}. null = not a zip we can check
## (damaged, zip64, encrypted list).
static func _zip_entries(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var size := f.get_length()
	if size < 22:
		return null
	var tail_len := mini(size, 65557)
	f.seek(size - tail_len)
	var tail := f.get_buffer(tail_len)
	var at := -1
	for i in range(tail_len - 22, -1, -1):
		if tail[i] == 0x50 and tail[i + 1] == 0x4B and tail[i + 2] == 0x05 and tail[i + 3] == 0x06:
			at = i
			break
	if at < 0:
		return null
	var count := tail.decode_u16(at + 10)
	var cd_size := tail.decode_u32(at + 12)
	var cd_at := tail.decode_u32(at + 16)
	if count == 0xFFFF or cd_at == 0xFFFFFFFF or cd_size == 0xFFFFFFFF or cd_at + cd_size > size or cd_size > 8 * 1024 * 1024:
		return null
	f.seek(cd_at)
	var cd := f.get_buffer(cd_size)
	var out := {}
	var p := 0
	for n in count:
		if p + 46 > cd.size() or cd[p] != 0x50 or cd[p + 1] != 0x4B or cd[p + 2] != 0x01 or cd[p + 3] != 0x02:
			return null
		var unpacked := cd.decode_u32(p + 24)
		var name_len := cd.decode_u16(p + 28)
		var extra_len := cd.decode_u16(p + 30)
		var note_len := cd.decode_u16(p + 32)
		if unpacked == 0xFFFFFFFF or p + 46 + name_len > cd.size():
			return null
		out[cd.slice(p + 46, p + 46 + name_len).get_string_from_utf8()] = unpacked
		p += 46 + name_len + extra_len + note_len
	return out
