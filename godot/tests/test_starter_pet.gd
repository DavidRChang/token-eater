extends SceneTree
## Common-tier pets + the first-launch Starter Pet Picker (2026-12-13 David), headless:
##   godot --headless --path godot -s res://tests/test_starter_pet.gd
## Everything runs in a temp folder (HOME / USERPROFILE / CLAUDE_CONFIG_DIR / CODEX_HOME / GROK_HOME / ANTIGRAVITY_HOME
## point at fakes, saves go to a temp --data-dir): the player's own folders and saves are not touched.
## [1] prizes.json: every type = character item is rarity common (steam_def numbers unchanged)
## [2] StarterPicker.eligible: Full Game = every pet with a rig pack; Demo = no "demo": false pets
## [3] Inventory.grant_starter: unlocked for good (save / load, Steam sync), can be worn, never rolled again locally
## [4] StarterPicker window: Hen first + pre-selected, picture + name only - no personality in any of the
##     4 languages, no tooltip, no rarity; one pet per AI agent, one after another ("Next (1/2)" ... "Start with this
##     one"); the last button / closing the window emits {agent: pet}
## [5] AppConfig: new player = must pick; existing window.json without the key = never asked; saved back
## [6] Real Main, first launch: agents -> one starter pet per agent -> each agent's hens come out wearing theirs
##     (not the other agents'); Hen changes nothing;
##     an existing player and a non-interactive run (not the main scene) never get the window
## Prints "ALL OK" and exits 0 when everything passes; FAIL lines and exit 1 otherwise.

const STEAM_DEFS := {"char_capybara": 1034, "char_dragon": 1035, "char_corgi": 1038}   # open-source edition: the free pets
const HEN_DIR := "res://assets/sprites/hen/"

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


func _prizes() -> PrizeTable:
	return PrizeTable.new(AppConfig.repo_root().path_join("prizes.json"))


func _run() -> void:
	_tmp = OS.get_user_data_dir().path_join("test_starter_pet")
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
	_test_catalog()
	_test_eligible()
	_test_inventory()
	_test_window()
	_test_config()
	await _test_main({"claude": "char_capybara"})
	await _test_main({"claude": ""})
	await _test_main({"claude": "char_capybara", "codex": "char_dragon"})
	await _test_main({"claude": "", "antigravity": "char_corgi"})
	await _test_main_existing()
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


# ---------------------------------------------------------------- [1] prizes.json

func _test_catalog() -> void:
	print("[1] prizes.json: every pet is common")
	var prizes := _prizes()
	_check(prizes.valid and prizes.steam_error == "", "prizes.json loads, Steam numbers fine (%s%s)" % [prizes.error, prizes.steam_error])
	var seen := {}
	for it: Dictionary in prizes.items:
		if String(it.get("type", "")) != "character":
			continue
		seen[String(it.id)] = int(it.get("steam_def", 0))
		var want_r := "legendary" if String(it.id) == "char_axolotl" else "common"
		_check(String(it.get("rarity", "")) == want_r, "%s is %s (%s)" % [it.id, want_r, it.get("rarity")])
	_check(seen == STEAM_DEFS, "the free pets keep their steam_def numbers (%s)" % [seen])
	_check(not prizes.by_id.has("char_ian_hen") and not prizes.items.any(func(it: Dictionary) -> bool: return int(it.get("steam_def", 0)) == 1028),
		"Ian's hen is out of the catalog for now (2026-12-13 David; its art stays on disk), and nothing reuses its Steam number 1028")
	for id in ["char_capybara", "char_dragon", "char_corgi"]:
		_check(prizes.by_id[id].get("demo", false) == true, "%s has \"demo\": true (free pet, in the Demo roster)" % id)
	_check(not prizes.by_id.has("char_pony") and not prizes.by_id.has("char_dino"), "open-source edition: no paid pet in the catalogue")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var pets_hit := 0
	for i in 2000:
		if PrizeTable.is_pet(prizes.roll(rng)):
			pets_hit += 1
	_check(pets_hit > 600, "egg roll: pets hatch often (3 free pets in the common tier; %d of 2000)" % pets_hit)


# ---------------------------------------------------------------- [2] who is offered

func _ids(list: Array) -> Array:
	return list.map(func(it: Dictionary) -> String: return String(it.id))


func _test_eligible() -> void:
	print("[2] StarterPicker.eligible")
	AppConfig._demo_arg = false
	var prizes := _prizes()
	var full := _ids(StarterPicker.eligible(prizes))
	_check(full == ["char_capybara", "char_dragon", "char_corgi"],
		"Full Game: all 3 free pets with a rig pack, catalog order (%s)" % [full])
	_check(not full.has("char_dino"), "a pet with no rig pack (dino) is not offered")
	for it: Dictionary in StarterPicker.eligible(prizes):
		_check(PrizeTable.is_pet(it) and prizes.has_art(it) and PrizeTable.character_ready(PrizeTable.character_dir(it)), "%s: thumbnail + rig are there" % it.id)
	AppConfig._demo_arg = true
	prizes = _prizes()
	var demo_list := StarterPicker.eligible(prizes)
	var demo := _ids(demo_list)
	_check(demo == ["char_capybara", "char_dragon", "char_corgi"], "Demo (dev --demo): the free pets are the Demo's pets too (%s)" % [demo])
	for it: Dictionary in demo_list:
		_check(bool(it.get("demo", true)), "Demo: %s is not a \"demo\": false pet" % it.id)
	AppConfig._demo_arg = false
	_check(StarterPicker.eligible(null).is_empty(), "no catalog: nothing to offer (Main skips the window)")
	_check(StarterPicker.columns(12) == 4 and StarterPicker.columns(11) == 4 and StarterPicker.columns(5) == 5 and StarterPicker.columns(6) == 3 and StarterPicker.columns(1) == 1,
		"grid: 12 cards = 4 x 3, 11 cards = 4 + 4 + 3, 5 cards = 1 row, 6 cards = 3 x 2")


# ---------------------------------------------------------------- [3] Inventory

func _test_inventory() -> void:
	print("[3] Inventory.grant_starter")
	var prizes := _prizes()
	var duck: Dictionary = prizes.by_id["char_capybara"]
	var path := _tmp.path_join("inv/inventory.json")
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var inv := Inventory.new(path)
	_check(not inv.is_unlocked("char_capybara"), "new inventory: duck locked")
	_check(not inv.grant_starter(prizes.by_id["hat_party"]) and not inv.grant_starter({}) and inv.starter.is_empty(), "only pets can be a starter")
	_check(inv.grant_starter(duck) and inv.is_unlocked("char_capybara") and inv.count_of("char_capybara") == 1, "duck picked: unlocked")
	_check(not inv.is_new("char_capybara") and inv.total_items() == 0, "not marked NEW, not a counted item")
	_check(inv.equipped.character == "", "granting alone does not change the outfit")
	_check(inv.equip("character", duck) and inv.equipped.character == "char_capybara", "duck can be equipped")
	inv.set_accounts(["claude|a", "codex|b"], "claude|a", prizes)
	_check(inv.equip("character", duck, "codex|b") and inv.outfit_of("codex|b").character == "char_capybara" and inv.outfit_of("claude|a").character == "char_capybara",
		"every hen can wear it (pets are unlocks)")
	_check(inv.unlocked_pets(prizes) == {"char_capybara": true}, "local egg rolls skip the starter pet")
	_check(not inv.can_add_to_craft(prizes, [], "char_capybara"), "a starter pet is not crafting material")
	var back := Inventory.new(path)
	back.load()
	_check(back.starter == {"char_capybara": true} and back.is_unlocked("char_capybara") and back.equipped.character == "char_capybara", "saved and loaded back")
	_check(back.sync_counts({"hat_party": 2}, prizes) and back.is_unlocked("char_capybara") and back.equipped.character == "char_capybara" and back.count_of("hat_party") == 2,
		"Steam sync (duck is not in the Steam inventory): still unlocked, still worn")
	back.grant(duck, true)
	_check(back.items.get("char_capybara") == 1 and back.count_of("char_capybara") == 1, "hatching the same pet later: 1 in items, still just unlocked")
	var old := Inventory.new("")
	old._from_json({"items": {"hat_party": 1}})
	_check(old.starter.is_empty(), "old save without \"starter\": none")


# ---------------------------------------------------------------- [4] the window

## Every text a player could read in this window: Label / Button / RichTextLabel text and every tooltip.
func _texts(root: Node) -> Dictionary:
	var out := {"text": [], "tips": []}
	for n: Node in root.find_children("*", "", true, false):
		var s := ""
		if n is Label or n is Button or n is RichTextLabel or n is LineEdit:
			s = String(n.text)
		if s.strip_edges() != "":
			out.text.append(s)
		if n is Control and String(n.tooltip_text) != "":
			out.tips.append(String(n.tooltip_text))
	return out


func _test_window() -> void:
	print("[4] StarterPicker window")
	for mode in ["full", "demo"]:
		AppConfig._demo_arg = mode == "demo"
		var prizes := _prizes()
		var pets := StarterPicker.eligible(prizes)
		for lang in ["zh", "en", "ja", "ko"]:
			Lang.apply(lang)
			var p := StarterPicker.new()
			p.setup(pets, HEN_DIR, PrizeTable.ACCESSORY_DIR, ["claude", "grok"])
			get_root().add_child(p)
			var tag := "%s / %s" % [mode, lang]
			_check(p.ids() == [""] + _ids(pets), "%s: Hen first, then the eligible pets" % tag)
			for step in 2:
				var who: String = ["Claude", "Grok Build"][step]
				tag = "%s / %s / %s" % [mode, lang, who]
				_check(p.selected() == "", "%s: Hen is pre-selected" % tag)
				var seen := _texts(p)
				var want: Array = [Lang.t("挑一隻吃 %s token 的夥伴") % who, Lang.t("其他夥伴之後也能從金蛋孵出來"),
					Lang.t("就選這隻") if step == 1 else Lang.t("下一步（%d/%d）") % [1, 2], Lang.hen_name()]
				for it: Dictionary in pets:
					want.append(Lang.t("試著從金蛋孵出來吧！") if StarterPicker.is_locked(it) else Lang.t(String(it.name)))
				var got: Array = seen.text.map(func(s: String) -> String: return TranslationServer.translate(s))
				got.sort()
				want.sort()
				_check(got == want, "%s: the only words are the title, the subtitle, the button and the pet names (%s)" % [tag, got])
				_check(seen.text.any(func(s: String) -> bool: return s.contains(who)), "%s: the title names the agent" % tag)
				_check(seen.tips.is_empty(), "%s: no tooltip anywhere (%s)" % [tag, seen.tips])
				var spoiled: Array = []
				for s: String in seen.text + seen.tips:
					for pers in PetBond.PERSONALITIES:
						if s.contains(String(pers)) or s.to_lower().contains(Lang.t(String(pers)).to_lower()):
							spoiled.append(s)
					for r in prizes.rarity_order:
						if s == prizes.rarity_name(String(r)):
							spoiled.append(s)
				_check(spoiled.is_empty(), "%s: no personality (and no rarity tag) on any card (%s)" % [tag, spoiled])
				if lang != "zh":
					_check(Lang.t("挑一隻吃 %s token 的夥伴") != "挑一隻吃 %s token 的夥伴" and Lang.t("就選這隻") != "就選這隻" and Lang.t("下一步（%d/%d）") != "下一步（%d/%d）",
						"%s: the copy is translated" % tag)
				if step == 0:
					p.select(String(pets[0].id))
					p._go.pressed.emit()
			for id in p.ids():
				var pic: TextureRect = (p._cards[id] as Button).find_children("*", "TextureRect", true, false)[0]
				_check(pic.texture != null, "%s: %s has a picture" % [tag, "hen" if id == "" else id]) if lang == "zh" else null
			p.free()
	AppConfig._demo_arg = false
	var hen_names := {"zh": "母雞", "en": "Hen", "ja": "めんどり", "ko": "암탉"}
	for lang in hen_names:
		Lang.apply(lang)
		_check(Lang.hen_name().replace(Lang.WJ, "") == hen_names[lang], "%s: the hen is just \"%s\" (was Default Hen)" % [lang, hen_names[lang]])
	Lang.apply("en")
	_check(Lang.t("挑一隻吃 %s token 的夥伴") % "Claude" == "Choose a pet for eating Claude tokens" and Lang.t("其他夥伴之後也能從金蛋孵出來") == "You can hatch the rest from golden eggs later"
		and Lang.t("試著從金蛋孵出來吧！") == "Try to hatch it from golden eggs!"
		and Lang.t("下一步（%d/%d）") % [1, 2] == "Next (1/2)" and Lang.t("就選這隻") == "Start with this one", "English copy")
	var pets := StarterPicker.eligible(_prizes())
	var got: Array = []
	var p := StarterPicker.new()
	p.setup(pets, HEN_DIR)
	get_root().add_child(p)
	p.picked.connect(func(picks: Dictionary) -> void: got.append(picks))
	_check(p.agents() == ["claude"] and p._title.text == "Choose a pet for eating Claude tokens" and p._go.text == "Start with this one",
		"no agents given: just Claude, one step")
	p._go.pressed.emit()
	p._go.pressed.emit()
	_check(got == [{"claude": ""}], "just pressing the button: Hen, once (%s)" % [got])
	p.free()
	got.clear()
	p = StarterPicker.new()
	p.setup(pets, HEN_DIR, PrizeTable.ACCESSORY_DIR, ["claude", "codex", "antigravity"])
	get_root().add_child(p)
	p.picked.connect(func(picks: Dictionary) -> void: got.append(picks))
	_check(p.agent() == "claude" and p._title.text == "Choose a pet for eating Claude tokens" and p._go.text == "Next (1/3)", "3 agents: Claude first, Next (1/3)")
	(p._cards["char_corgi"] as Button).pressed.emit()
	_check(p.selected() == "char_corgi" and (p._ticks["char_corgi"] as Control).visible and not (p._ticks[""] as Control).visible, "click the corgi: it is the one ticked")
	p.select("char_nope")
	_check(p.selected() == "char_corgi", "an unknown id changes nothing")
	# open-source edition: no legendary (silhouetted) pet ships here
	p._go.pressed.emit()
	_check(got.is_empty() and p.agent() == "codex" and p._title.text == "Choose a pet for eating Codex tokens" and p._go.text == "Next (2/3)",
		"Next: same window, now Codex, nothing emitted yet")
	_check(p.selected() == "" and (p._ticks[""] as Control).visible and not (p._ticks["char_corgi"] as Control).visible, "each agent starts on the Hen again")
	var tl: Label = p._title
	tl.size = Vector2(420, 30)   # headless: nothing is laid out yet; the width it has in the real window (510 wide)
	var size_before := tl.get_theme_font_size("font_size")
	p._go.pressed.emit()   # Codex keeps the Hen
	_check(p.agent() == "antigravity" and p._title.text == "Choose a pet for eating Antigravity tokens" and p._go.text == "Start with this one",
		"last agent: the button is Start with this one")
	var tw := tl.get_theme_font("font").get_string_size(tl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, tl.get_theme_font_size("font_size")).x
	_check(tw <= tl.size.x and tl.get_theme_font_size("font_size") < size_before, "the longer title is shrunk to fit, not cut off (%d px in %d, size %d -> %d)" % [tw, tl.size.x, size_before, tl.get_theme_font_size("font_size")])
	p.select("char_capybara")
	p._go.pressed.emit()
	p._go.pressed.emit()
	_check(got == [{"claude": "char_corgi", "codex": "", "antigravity": "char_capybara"}], "done: one pet per agent, emitted once (%s)" % [got])
	p.free()
	got.clear()
	p = StarterPicker.new()
	p.setup(pets, HEN_DIR, PrizeTable.ACCESSORY_DIR, ["claude", "codex", "antigravity"])
	get_root().add_child(p)
	p.picked.connect(func(picks: Dictionary) -> void: got.append(picks))
	p.select("char_dragon")
	p._go.pressed.emit()
	p.select("char_corgi")
	p.close_requested.emit()
	_check(got == [{"claude": "char_dragon", "codex": "char_corgi", "antigravity": ""}],
		"closing the window early = the selected card for the agent on screen, Hen for the agents not reached (%s)" % [got])
	p.free()
	p = StarterPicker.new()
	p.setup(pets, HEN_DIR, PrizeTable.ACCESSORY_DIR, ["grok"])
	get_root().add_child(p)
	_check(p._title.text == "Choose a pet for eating Grok Build tokens", "Grok is called Grok Build")
	p.free()


# ---------------------------------------------------------------- [5] AppConfig

func _test_config() -> void:
	print("[5] AppConfig.starter_picked")
	AppConfig._data_arg = _tmp.path_join("cfg_new")
	DirAccess.make_dir_recursive_absolute(AppConfig._data_arg)
	var cfg := AppConfig.load_default()
	_check(not cfg.starter_picked and not cfg.agents_picked, "new player (no window.json): must pick")
	cfg.agents_picked = true
	cfg.save_window()
	cfg = AppConfig.load_default()
	_check(cfg.agents_picked and not cfg.starter_picked, "quit between the two windows: the starter pet is still owed next launch")
	cfg.starter_picked = true
	cfg.save_window()
	_check(AppConfig.load_default().starter_picked, "picked: saved in window.json")
	AppConfig._data_arg = _tmp.path_join("cfg_old")
	DirAccess.make_dir_recursive_absolute(AppConfig._data_arg)
	var f := FileAccess.open(AppConfig._data_arg.path_join("window.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"zoom": 1.0, "agents": {"claude": true}, "agents_picked": true}))
	f.close()
	_check(AppConfig.load_default().starter_picked, "existing player (window.json without the key): never asked")
	AppConfig._data_arg = null


# ---------------------------------------------------------------- [6] real Main

func _test_main(picks: Dictionary) -> void:
	var tag := ", ".join(picks.keys().map(func(k: String) -> String: return "%s=%s" % [k, "hen" if picks[k] == "" else picks[k]]))
	print("[6] Main, first launch, picks %s" % tag)
	AppConfig._data_arg = _tmp.path_join("main_" + tag.replace(", ", "_").replace("=", "-"))
	DirAccess.make_dir_recursive_absolute(AppConfig._data_arg)
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	get_root().add_child(main)
	await _wait(0.3)
	_check(not main.cfg.starter_picked and not main._picking and main._picker == null and main._starter == null,
		"not the main scene (tests, recorders): no window opens, nothing waits")
	current_scene = main   # real play
	_check(main._picker_wanted() and main._starter_wanted(), "real play, new player: both steps wanted")
	main._picking = true
	main._sync_coops()
	main._open_picker(0)
	var choice := {}
	for s in ["claude", "codex", "grok", "antigravity"]:
		choice[s] = picks.has(s)
	main._picker.pick_for_test(choice)
	await process_frame
	_check(main._picker == null and main._starter != null and main._starter.visible and main._picking, "agents picked: the starter window opens, hens still wait")
	_check(main._starter.ids() == [""] + _ids(StarterPicker.eligible(main.source.prizes)) and main._starter.selected() == "", "it lists the Hen (selected) + this build's pets")
	_check(main._starter.agents() == picks.keys() and main._starter_agents() == picks.keys(), "it asks once per ticked agent, in order (%s)" % [main._starter.agents()])
	var saved = PyCompat.read_json(AppConfig._data_arg.path_join("window.json"))
	_check(saved is Dictionary and saved.get("agents_picked") == true and saved.get("starter_picked") == false, "window.json so far: agents done, starter pet owed")
	main._starter.pick_for_test(picks)
	await process_frame
	_check(not main._picking and main._starter == null and main.cfg.starter_picked, "picked: window gone, hens come out")
	var inv: Inventory = main.source.inventory
	var pets := {}
	for s in picks:
		if picks[s] != "":
			pets[picks[s]] = true
	_check(inv.starter == pets, "unlocked as free starters: %s" % [pets.keys()])
	var hens: Array = Accounts.hens(main.cfg, main._accounts)
	_check(hens.map(func(h: Dictionary) -> String: return String(h.service)) == picks.keys(), "one hen per ticked agent")
	for h: Dictionary in hens:
		_check(String(inv.outfit_of(String(h.id)).character) == picks[h.service], "%s wears %s (%s)" % [h.id, "the Hen" if picks[h.service] == "" else picks[h.service], inv.outfit_of(String(h.id)).character])
	var lead: String = picks[String(main._main_acct.service)]
	_check(main.hen.character_dir() == ("" if lead == "" else PrizeTable.character_dir(main.source.prizes.by_id[lead])), "the main window's pet is its own agent's pick (%s)" % main.hen.character_dir())
	for c: CoopHen in main._coops:
		var mine: String = picks[String(c.account.service)]
		_check(c.hen.character_dir() == ("" if mine == "" else PrizeTable.character_dir(main.source.prizes.by_id[mine])), "%s on screen: %s" % [c.account.id, "hen" if mine == "" else mine])
	_check(main._coops.size() == picks.size() - 1, "every other agent has its own window")
	if not pets.is_empty():
		var disk := Inventory.new(AppConfig._data_arg.path_join("inventory.json"))
		disk.load()
		_check(disk.starter == pets and String(disk.outfit_of(String(hens[-1].id)).character) == picks[hens[-1].service], "inventory.json has it")
	saved = PyCompat.read_json(AppConfig._data_arg.path_join("window.json"))
	_check(saved is Dictionary and saved.get("starter_picked") == true, "window.json: starter picked (never asked again)")
	_check(not main._starter_wanted() and not main._picker_wanted(), "same session: neither window is wanted again")
	main.cfg.starter_picker = true
	_check(main._starter_wanted() and main._starter_agents() == picks.keys(), "--starter-picker: wanted again, walks the enabled agents")
	main.cfg.starter_picker = false
	main.engine.stop()
	current_scene = null
	main.queue_free()
	await process_frame
	AppConfig._data_arg = null


func _test_main_existing() -> void:
	print("[6] Main, existing player")
	AppConfig._data_arg = _tmp.path_join("main_old")
	DirAccess.make_dir_recursive_absolute(AppConfig._data_arg)
	var f := FileAccess.open(AppConfig._data_arg.path_join("window.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"agents": {"claude": true}, "agents_picked": true}))
	f.close()
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	get_root().add_child(main)
	await _wait(0.3)
	current_scene = main
	_check(main.cfg.starter_picked and not main._starter_wanted() and not main._picker_wanted() and main._starter == null,
		"finished the first launch before this update: never sent through the picker")
	_check(main.source.inventory.starter.is_empty() and main.source.inventory.equipped.character == "", "their outfit is untouched")
	main.cfg.use_tailer = true
	main.cfg.starter_picked = false
	_check(not main._starter_wanted(), "--tail runs never get the window")
	main.cfg.use_tailer = false
	main.cfg.screenshot_path = "x.png"
	_check(not main._starter_wanted(), "screenshot runs never get the window")
	main.cfg.screenshot_path = ""
	main.cfg.starter_picked = true
	main.engine.stop()
	current_scene = null
	main.queue_free()
	await process_frame
	AppConfig._data_arg = null
