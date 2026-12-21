extends SceneTree
## Review pictures for the 2026-12-12 viral features, saved as PNGs from the game's own windows (never the desktop).
## Needs a window (not --headless). Use a temp --data-dir so the player's save is not touched:
##   godot --path godot -s res://tests/viral_shot.gd -- --events=<empty jsonl> --from-start --no-session --heartbeat=99999
##       --data-dir=<temp dir with a window.json> --force-shiny --lang=en --viral-out=<dir> [--viral-import=<png or zip>]
## Writes: quip.png (milestone quip bubble above the pet), shiny.png (the glints of a shiny pet), dance.png (party dance: confetti + sparkles),
##         heart_0.png .. heart_10.png (the petting heart in each friendship colour: 0 blue, 2 green, 4 yellow, 6 red, 8 purple, 10 iridium, no star),
##         care_low.png / care_mid.png / care_high.png (the personality line after a pet at 0 / 5 / 9 hearts),
##         heart_up.png (the burst + line when a new heart is reached),
##         pets.png (Pets tab at 7 hearts: personality badge, heart meter, SHINY tag, Import Pet button, the imported pet + its confirmation line),
##         pets_max.png (10 hearts: 10 filled hearts + 10/10, no star), pets_zero.png (0 hearts), pets_custom.png (wearing the imported pet: < > personality picker),
##         card_a.png .. card_d.png (Share Chonk Card with the personality + hearts line + SHINY tag; 7 hearts),
##         card_a_max.png .. card_d_max.png (the same at 10 hearts).
## Friendship lives in memory only here (tail mode never opens pet_bonds.json).

const ShareCard := preload("res://scripts/ShareCard.gd")

var _main: Node
var _out := ""
var _import := ""


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--viral-out="):
			_out = a.trim_prefix("--viral-out=")
		elif a.begins_with("--viral-import="):
			_import = a.trim_prefix("--viral-import=")
	if _out == "":
		push_error("need --viral-out=<dir>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	_main = load("res://scenes/Main.tscn").instantiate()
	get_root().add_child(_main)
	_run.call_deferred()


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _save(img: Image, name: String) -> void:
	img.save_png(_out.path_join(name))
	print("[shot] " + _out.path_join(name))


func _run() -> void:
	await _wait(2.0)
	_main._set_ticket({})
	var now := Time.get_unix_time_from_system()
	_main._on_session_usage(58.0, now + 2.0 * 3600.0)   # wakes her, Lv3
	await _wait(7.0)
	_main.hen.set_claude_state("idle")
	_main.quips().say("combo")
	await _wait(0.5)
	await process_frame
	_save(get_root().get_texture().get_image(), "quip.png")
	_main._fx.shiny_glints(_main.hen.hit_rect())   # (a shiny pet does this by itself about every 2.5 s)
	await _wait(0.45)
	await process_frame
	_save(get_root().get_texture().get_image(), "shiny.png")
	await _wait(4.0)
	_main.hen.celebrate()
	await _wait(0.3)
	await process_frame
	_save(get_root().get_texture().get_image(), "dance.png")
	await _wait(1.5)
	# Friendship hearts (PetBond): the petting heart in each tier colour
	var q: PetQuips = _main.quips()
	for h in [0, 2, 4, 6, 8, 10]:
		PetBond._entry("").pts = h * 100
		q.step(60.0)   # past the cooldown; the line is hidden so only the heart shows
		q._hide()
		_main.cfg.quips_enabled = false
		_main.hen.pet()
		await _wait(0.3)
		await process_frame
		_save(get_root().get_texture().get_image(), "heart_%d.png" % h)
		await _wait(0.8)
	_main.cfg.quips_enabled = true
	# the personality line after a pet, one per heart band
	for band: Array in [["low", 0], ["mid", 500], ["high", 900]]:
		PetBond._entry("").pts = int(band[1])
		q.step(60.0)
		_main.hen.click()
		await _wait(0.35)
		await process_frame
		_save(get_root().get_texture().get_image(), "care_%s.png" % band[0])
		await _wait(1.0)
	# a new heart: 695 + the dress award = 710 -> 7 hearts
	PetBond._entry("").pts = 695
	PetBond._entry("").daily_flags.erase("dress")
	q.step(60.0)
	_main.hen.bond("dress")
	await _wait(0.45)
	await process_frame
	_save(get_root().get_texture().get_image(), "heart_up.png")
	await _wait(1.5)
	_main._open_dashboard()
	await _wait(0.5)
	_main._dash._set_tab(Dashboard.TAB_PETS)
	await _wait(0.4)
	if _import != "":
		_main._dash.import_pet_file(_import)
	await _wait(0.6)
	_save(_main._dash.get_texture().get_image(), "pets.png")
	await _cards("")
	PetBond._entry("").pts = 1000
	_main._dash._build_pets_page()
	await _wait(0.4)
	_save(_main._dash.get_texture().get_image(), "pets_max.png")
	await _cards("_max")
	PetBond._entry("").pts = 0
	_main._dash._build_pets_page()
	await _wait(0.4)
	_save(_main._dash.get_texture().get_image(), "pets_zero.png")
	var customs: Array = _main.source.prizes.custom_pets
	if not customs.is_empty():
		var id := String(customs[0].id)
		_main._on_equip_requested("character", customs[0])
		PetBond._entry(id).pts = 430
		PetBond.set_personality(id, "熱血健身夥伴")
		await _wait(0.6)
		_main._dash._build_pets_page()
		await _wait(0.4)
		_save(_main._dash.get_texture().get_image(), "pets_custom.png")
	quit(0)


func _cards(suffix: String) -> void:
	for style in ShareCard.STYLES:
		var card := ShareCard.new()
		_main.add_child(card)
		var img: Image = await card.render(_main._share_data(), style)
		card.queue_free()
		if img != null:
			_save(img, "card_%s%s.png" % [style, suffix])

