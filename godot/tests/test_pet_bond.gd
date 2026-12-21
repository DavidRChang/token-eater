extends SceneTree
## Pet Personality + Friendship Hearts (PetBond, 2026-12-13) headless test. Everything lives in a temp folder under
## user://, nothing of the player's is touched.
##   godot --headless --path godot -s res://tests/test_pet_bond.gd
## Prints "ALL OK" and exits 0 when everything passes; any failure prints FAIL and exits 1.
##  [1] personalities: 11 of them, every built-in pet of prizes.json mapped, custom pets pick their own
##  [2] hearts: 100 points a heart, 0..10, 6 colour tiers, 3 dialogue bands
##  [3] earning: each action once a day, eating +1 per 50,000 tokens up to 30 a day, a new day earns again,
##      nothing decays, 1000 is the top
##  [4] save file: round trip, broken values, the custom personality
##  [5] dialogue: 11 personalities x 3 bands x 3 lines, all in EN / JA / KO, picked by personality and hearts
##  [6] on the pet: coloured petting heart, care line, heart-up burst + line, dance / reset / eat / dress, asleep

var _fails := 0
var _tmp := ""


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


func _run() -> void:
	_tmp = OS.get_user_data_dir().path_join("test_pet_bond")
	DirAccess.make_dir_recursive_absolute(_tmp)
	Lang.apply("en")
	_test_personalities()
	_test_hearts()
	_test_earning()
	_test_save()
	_test_dialogue()
	await _test_on_pet()
	PetBond.reset()
	for f in ["pet_bonds.json", "broken.json"]:
		DirAccess.remove_absolute(_tmp.path_join(f))
	DirAccess.remove_absolute(_tmp)
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(0 if _fails == 0 else 1)


func _test_personalities() -> void:
	print("[1] personalities")
	PetBond.reset()
	_check(PetBond.PERSONALITIES.size() == 11 and PetBond.PERSONALITIES.all(func(p: String) -> bool: return PetBond.PERSONALITIES.count(p) == 1), "11 different personalities")
	var want := {"": "Tiger Mom", "hen": "Tiger Mom", "char_dragon": "Tsundere", "char_capybara": "Zen Master", "char_duck": "Anxious Sweetheart",
		"char_corgi": "Hype Cheerleader", "char_bot": "Deadpan Cynic", "char_bunny": "Posh Perfectionist", "char_sheep": "Gentle Softie",
		"char_inkbox": "Mystic Weirdo", "char_axolotl": "Derpy Optimist", "char_pony": "Hype Coach", "char_dino": "Derpy Optimist", "char_ian_hen": "Hype Cheerleader"}
	var wrong: Array = []
	for id: String in want:
		if PetBond.personality_name(id) != String(want[id]):
			wrong.append("%s=%s" % [id, PetBond.personality_name(id)])
	_check(wrong.is_empty(), "every built-in pet has its own personality in English %s" % [wrong])
	var table := PrizeTable.new(AppConfig.repo_root().path_join("prizes.json"))
	var unmapped: Array = table.by_id.values().filter(func(i: Dictionary) -> bool: return String(i.get("type", "")) == "character" and not PetBond.OF_PET.has(String(i.id))).map(func(i: Dictionary) -> String: return String(i.id))
	_check(unmapped.is_empty(), "every character in prizes.json is mapped %s" % [unmapped])
	var used := {}
	for id: String in PetBond.OF_PET:
		used[PetBond.OF_PET[id]] = true
	_check(used.size() == 11 and PetBond.OF_PET.values().all(func(p: String) -> bool: return p in PetBond.PERSONALITIES), "all 11 personalities are used by a built-in pet")
	_check(PetBond.personality("custom:moon_cat") == PetBond.CUSTOM_DEFAULT and PetBond.personality_name("custom:moon_cat") == "Zen Master", "a custom pet starts as Zen Master")
	var all_ok := true
	for p: String in PetBond.PERSONALITIES:
		all_ok = all_ok and PetBond.set_personality("custom:moon_cat", p) and PetBond.personality("custom:moon_cat") == p
	_check(all_ok, "a custom pet can be given any of the 11")
	_check(not PetBond.set_personality("custom:moon_cat", "nope") and PetBond.personality("custom:moon_cat") == PetBond.PERSONALITIES[-1], "an unknown personality is refused")
	_check(not PetBond.set_personality("char_dragon", "亞洲虎媽") and not PetBond.set_personality("", "傲嬌") and PetBond.personality("char_dragon") == "傲嬌" and PetBond.personality("") == "亞洲虎媽",
		"built-in pets keep their personality")
	_check(PetBond.personality("custom:other") == PetBond.CUSTOM_DEFAULT, "another custom pet is not affected")
	for lang in ["en", "ja", "ko"]:
		Lang.apply(lang)
		var missing: Array = PetBond.PERSONALITIES.filter(func(p: String) -> bool: return Lang.t(p).replace(Lang.WJ, "") == p or Lang.t(p).strip_edges() == "")
		_check(missing.is_empty(), "%s: every personality name is translated %s" % [lang, missing])
	Lang.apply("en")


func _test_hearts() -> void:
	print("[2] hearts, colours, bands")
	_check(PetBond.hearts_of(0) == 0 and PetBond.hearts_of(99) == 0 and PetBond.hearts_of(100) == 1 and PetBond.hearts_of(749) == 7 and PetBond.hearts_of(999) == 9
		and PetBond.hearts_of(1000) == 10 and PetBond.hearts_of(5000) == 10 and PetBond.hearts_of(-5) == 0, "100 points a heart, 0..10")
	var hexes := ["4a90e2", "4a90e2", "4caf50", "4caf50", "f5b82e", "f5b82e", "e84a5f", "e84a5f", "9b59b6", "9b59b6", "d896ff"]
	var ok := true
	for h in 11:
		ok = ok and PetBond.color(h).to_html(false) == hexes[h] and PetBond.tier(h) == h / 2
	_check(ok and PetBond.TIER_COLORS.size() == 6 and not (load("res://scripts/PetBond.gd") as Script).get_script_constant_map().has("STAR_COLOR"), "6 Stardew tiers: blue, green, yellow, red, purple, iridium (hearts only, no star)")
	var bands: Array = range(11).map(func(h: int) -> String: return PetBond.band(h))
	_check(bands == ["low", "low", "low", "low", "mid", "mid", "mid", "mid", "high", "high", "high"], "bands: low 0-3, mid 4-7, high 8-10")
	_check(PetBond.score(7) == "7/10" and PetBond.score(10) == "10/10" and PetBond.score(0) == "0/10", "score reads 7/10")


func _test_earning() -> void:
	print("[3] earning")
	PetBond.reset()
	PetBond.today_override = "2026-12-13"
	_check(PetBond.pts("") == 0 and PetBond.hearts("char_duck") == 0, "a new pet starts at 0")
	var r := PetBond.award("", "greet")
	_check(r.gained == 15 and r.pts == 15 and r.hearts == 0 and not r.heart_up and PetBond.pts("hen") == 15, "daily greeting: +15 (\"\" and \"hen\" are the same pet)")
	_check(PetBond.award("", "greet").gained == 0 and PetBond.pts("") == 15, "a second greeting the same day: nothing")
	_check(PetBond.award("", "pet").gained == 25 and PetBond.award("", "pet").gained == 0 and PetBond.pts("") == 40, "petting: +25 once a day")
	_check(PetBond.award("", "dance").gained == 15 and PetBond.award("", "dance").gained == 0, "party dance: +15 once a day")
	_check(PetBond.award("", "dress").gained == 15 and PetBond.award("", "dress").gained == 0, "dressing up: +15 once a day")
	r = PetBond.award("", "reset")
	_check(r.gained == 25 and r.pts == 95 and PetBond.award("", "reset").gained == 0, "getting through a limit reset: +25 once a day")
	_check(PetBond.award("", "nope").gained == 0 and PetBond.pts("") == 95, "an unknown action earns nothing")
	_check(PetBond.eat("", 49999).gained == 0 and PetBond.pts("") == 95, "49,999 tokens: not a point yet")
	r = PetBond.eat("", 1)
	_check(r.gained == 1 and r.pts == 96, "the 50,000th token: +1 (the rest is carried)")
	r = PetBond.eat("", 50000 * 4)
	_check(r.gained == 4 and r.pts == 100 and r.hearts == 1 and r.heart_up, "200,000 more: +4 -> 100 points = the first heart (heart_up)")
	r = PetBond.eat("", 50000 * 100)
	_check(r.gained == 25 and r.pts == 125 and not r.heart_up, "5,000,000 more: only up to the 30-a-day cap (+25)")
	_check(PetBond.eat("", 50000 * 100).gained == 0 and PetBond.pts("") == 125, "after the cap: nothing more today")
	_check(PetBond.pts("char_duck") == 0 and PetBond.award("char_duck", "pet").gained == 25 and PetBond.pts("") == 125, "each pet has its own points and its own daily flags")
	# the next day: every action counts again, and nothing was lost overnight
	PetBond.today_override = "2026-12-14"
	_check(PetBond.pts("") == 125 and PetBond.hearts("") == 1, "a new day: the points are still there")
	_check(PetBond.award("", "greet").gained == 15 and PetBond.award("", "pet").gained == 25 and PetBond.eat("", 50000 * 40).gained == 30, "and every action earns again (eating up to 30)")
	# no decay
	PetBond.today_override = "2027-06-01"
	_check(PetBond.pts("") == 195 and PetBond.pts("char_duck") == 25, "half a year away: no decay")
	_check(PetBond.award("", "greet").pts == 210, "coming back just adds")
	# the top
	var days := 0
	while PetBond.pts("") < PetBond.MAX_PTS and days < 100:
		days += 1
		PetBond.today_override = "2028-01-%02d" % days
		for a: String in PetBond.AWARDS:
			PetBond.award("", a)
		PetBond.eat("", 50000 * 30)
	_check(PetBond.pts("") == 1000 and PetBond.hearts("") == 10 and days >= 6 and days <= 8, "125 points a day at most: 10 hearts after %d more full days" % days)
	PetBond.today_override = "2029-01-01"
	r = PetBond.award("", "pet")
	_check(r.gained == 0 and r.pts == 1000 and r.hearts == 10 and not r.heart_up, "at 10 hearts the points stop at 1000")
	_check(PetBond.tooltip("") == "Tiger Mom · Hearts 10/10", "tooltip line (\"%s\")" % PetBond.tooltip(""))
	_check(PetBond.card("", true) == {"personality": "亞洲虎媽", "hearts": 10, "shiny": true}, "card data: personality, hearts, shiny")


func _test_save() -> void:
	print("[4] save file")
	var path := _tmp.path_join("pet_bonds.json")
	DirAccess.remove_absolute(path)
	PetBond.reset()
	PetBond.open(path)
	PetBond.today_override = "2026-12-13"
	PetBond.award("", "greet")
	PetBond.award("char_dragon", "pet")
	PetBond.eat("char_dragon", 50000 * 3 + 1234)
	PetBond.set_personality("custom:moon_cat", "冷面毒舌")
	PetBond.flush()
	var saved: Variant = SaveSeal.unwrap(PyCompat.read_json(path), path)
	_check(saved is Dictionary and int(saved.hen.pts) == 15 and String(saved.hen.daily_date) == "2026-12-13" and saved.hen.daily_flags.get("greet") == true
		and int(saved.char_dragon.pts) == 28 and int(saved.char_dragon.daily_flags.eat) == 3 and int(saved.char_dragon.tok) == 1234
		and String(saved["custom:moon_cat"].custom_personality) == "冷面毒舌", "pet_bonds.json holds {pts, daily_date, daily_flags, tok, custom_personality} per pet")
	PetBond.reset()
	_check(PetBond.pts("") == 0 and PetBond.personality("custom:moon_cat") == PetBond.CUSTOM_DEFAULT, "(memory cleared)")
	PetBond.open(path)
	PetBond.today_override = "2026-12-13"
	_check(PetBond.pts("") == 15 and PetBond.pts("char_dragon") == 28 and PetBond.personality("custom:moon_cat") == "冷面毒舌", "read back: points and the custom personality")
	_check(PetBond.award("", "greet").gained == 0 and PetBond.award("char_dragon", "pet").gained == 0 and PetBond.eat("char_dragon", 50000 - 1234).gained == 1,
		"read back: today's flags and the token carry too")
	PetBond.today_override = "2026-12-14"
	_check(PetBond.award("", "greet").gained == 15, "the next day after a restart: greeting counts again")
	# broken values are cleaned on load
	var bad := _tmp.path_join("broken.json")
	PyCompat.write_json_atomic(bad, SaveSeal.wrap({"hen": {"pts": 99999, "daily_flags": "x", "tok": -4}, "char_duck": {"pts": -20, "custom_personality": "nope"},
		"char_bot": "text", "custom:x": {"pts": "many", "custom_personality": "傲嬌"}}))
	PetBond.reset()
	PetBond.open(bad)
	_check(PetBond.pts("") == 1000 and PetBond.pts("char_duck") == 0 and PetBond.pts("char_bot") == 0 and PetBond.pts("custom:x") == 0 and PetBond.personality("custom:x") == "傲嬌",
		"a damaged file: points clamped to 0..1000, bad entries dropped, good parts kept")
	PetBond.reset()
	PetBond.open(_tmp.path_join("missing.json"))
	_check(PetBond.pts("") == 0, "no file yet: start at 0")
	PetBond.reset()


func _test_dialogue() -> void:
	print("[5] dialogue")
	var shape := PetQuips.CARE.size() == 11
	var all_lines: Array = []
	for p: String in PetBond.PERSONALITIES:
		shape = shape and PetQuips.CARE.has(p)
		for band in ["low", "mid", "high"]:
			var pool := PetQuips.care_lines(p, band)
			shape = shape and pool.size() >= 3
			all_lines.append_array(pool)
	var uniq := {}
	for l: String in all_lines:
		uniq[l] = true
	_check(shape and all_lines.size() >= 99 and uniq.size() == all_lines.size(), "11 personalities x 3 bands x 3 lines, all different (%d lines)" % all_lines.size())
	for lang in ["en", "ja", "ko"]:
		Lang.apply(lang)
		var missing: Array = all_lines.filter(func(l: String) -> bool: return Lang.t(l).replace(Lang.WJ, "") == l or Lang.t(l).strip_edges() == "")
		var longest := 0
		for l: String in all_lines:
			longest = maxi(longest, Lang.t(l).length())
		_check(missing.is_empty(), "%s: every personality line is translated %s" % [lang, missing])
		_check(longest <= 48, "%s: lines are short enough for the bubble (longest %d characters)" % [lang, longest])
	Lang.apply("en")
	PetBond.reset()
	PetBond.today_override = "2026-12-13"
	_check(PetQuips.pool_of("care", "") == PetQuips.CARE["亞洲虎媽"]["low"] and Lang.t(PetQuips.pool_of("care", "")[0]) == "The neighbor's dev already shipped.",
		"Tiger Mom at 0 hearts compares you to the neighbor's dev")
	PetBond._entry("").pts = 450
	_check(PetQuips.pool_of("care", "") == PetQuips.CARE["亞洲虎媽"]["mid"] and Lang.t(PetQuips.pool_of("care", "")[0]) == "Drink water. Coffee is not water.", "Tiger Mom at 4 hearts nags about water and posture")
	PetBond._entry("").pts = 800
	_check(PetQuips.pool_of("heart_up", "") == PetQuips.CARE["亞洲虎媽"]["high"] and Lang.t(PetQuips.pool_of("care", "")[1]) == "Mom is proud of you. Now go to sleep.", "Tiger Mom at 8 hearts is secretly proud and sends you to bed")
	_check("別以為丟幾枚金幣我就會理你。" in PetQuips.pool_of("care", "char_dragon"), "Tsundere at 0 hearts guards its gold")
	PetBond._entry("char_dragon").pts = 700
	_check("才、才不是在等你上線。" in PetQuips.pool_of("care", "char_dragon"), "Tsundere at 7 hearts was NOT waiting for you")
	PetBond._entry("char_dragon").pts = 1000
	_check("笨蛋，金幣借你靠五分鐘。" in PetQuips.pool_of("care", "char_dragon"), "Tsundere at 10 hearts lends you its gold")
	_check(PetQuips.pool_of("care", "char_capybara") == PetQuips.CARE["佛系溫泉大師"]["low"] and PetQuips.pool_of("care", "char_inkbox") == PetQuips.CARE["中二神祕怪咖"]["low"]
		and "水星說：今晚別部署。" in PetQuips.pool_of("care", "char_inkbox"), "other pets speak their own personality (Mercury says don't deploy tonight)")
	PetBond.set_personality("custom:moon_cat", "熱血健身夥伴")
	_check(PetQuips.pool_of("care", "custom:moon_cat") == PetQuips.CARE["熱血健身夥伴"]["low"], "a custom pet speaks the personality the player picked")
	_check(PetQuips.pool_of("combo") == PetQuips.LINES["combo"] and "RIP 我的 5 小時額度。" in PetQuips.pool_of("combo", "char_dragon") and PetQuips.pool_of("nope").is_empty(),
		"milestone pools are unchanged (RIP 5-hour limit)")
	PetBond.reset()


func _test_on_pet() -> void:
	print("[6] on the pet")
	PetBond.reset()
	PetBond.today_override = "2026-12-13"
	var cfg := AppConfig.new()
	var prizes := PrizeTable.new(AppConfig.repo_root().path_join("prizes.json"))
	var coop := CoopHen.new()
	coop.setup(cfg, {"id": "claude|bond", "service": "claude", "dir": _tmp.path_join("home/.claude2"), "letter": "B", "order": 1, "label": "Claude B"})
	root.add_child(coop)
	await process_frame
	coop.apply_outfit({}, prizes, "none")
	var hen: Hen = coop.hen
	var fx: JuiceFx = hen.fx
	var q: PetQuips = coop.quips()
	hen.visible = true
	hen.on_snapshot(1, 0.0)
	hen.set_claude_state("idle")
	await process_frame
	_check(hen.bond_pet == "hen" and PetBond.pts("") == 15, "wearing the outfit greets the pet: +15 on the first day")
	coop.apply_outfit({}, prizes, "none")
	_check(PetBond.pts("") == 15, "applying it again the same day adds nothing")
	# petting: blue heart, care line
	_check(hen.click(10.0) == "pet" and PetBond.pts("") == 40 and fx.heart_count() == 1, "first pet of the day: +25 and a heart")
	var heart: Node2D = fx.get_children().filter(func(c: Node) -> bool: return c is JuiceFx.Heart)[0]
	_check(int(heart.hearts) == 0 and PetBond.color(int(heart.hearts)) == PetBond.TIER_COLORS[0], "the floating heart is blue at 0 hearts")
	_check(q.showing() and q.text() in PetQuips.CARE["亞洲虎媽"]["low"].map(func(s: String) -> String: return Lang.t(s)), "she says a Tiger Mom line (\"%s\")" % q.text())
	q.step(5.0)
	await _wait(0.2)
	_check(hen.click(20.0) == "pet" and PetBond.pts("") == 40 and not q.showing(), "petting again: a heart, no points, no second line inside the cooldown")
	q.step(PetQuips.COOLDOWN_SEC)
	await _wait(0.2)
	_check(hen.click(60.0) == "pet" and q.showing(), "after the cooldown a pet gets a line again")
	q.step(30.0)
	# dance
	_check(hen.click(70.0) == "pet" and hen.click(70.2) == "dance" and PetBond.pts("") == 55, "party dance: +15")
	_check(hen.click(80.0) == "pet" and hen.click(80.2) == "dance" and PetBond.pts("") == 55, "a second dance the same day: no points")
	await _wait(Hen.DANCE_SEC + 0.3)
	q.step(30.0)
	# heart-up: 55 -> dress 70 -> eat 30 -> 100
	_check(int(hen.bond("dress").gained) == 15 and PetBond.pts("") == 70 and fx.heart_up_count == 0, "dressing up: +15, no burst yet")
	hen.bond_eat(50000 * 29)
	_check(PetBond.pts("") == 99 and fx.heart_up_count == 0, "eating 1,450,000 tokens: +29 (99 points)")
	var ups: Array = []
	hen.heart_up.connect(func(n: int) -> void: ups.append(n))
	hen.bond_eat(50000)
	await process_frame
	await process_frame
	_check(PetBond.hearts("") == 1 and fx.heart_up_count == 1 and ups == [1], "the 100th point: a heart burst and heart_up(1)")
	_check(q.showing() and q.text() in PetQuips.CARE["亞洲虎媽"]["low"].map(func(s: String) -> String: return Lang.t(s)), "and she says a line at once (\"%s\")" % q.text())
	var burst: Array = fx.get_children().filter(func(c: Node) -> bool: return c is JuiceFx.Heart and int(c.hearts) == 1)
	_check(burst.size() >= 7, "the burst is %d hearts in the pet's colour" % burst.size())
	q.step(30.0)
	# colour follows the tier; iridium at 10 (no star)
	var colours := true
	for h in [2, 4, 6, 8, 10]:
		PetBond._entry("").pts = h * 100
		await _wait(0.15)
		hen.pet()
		var last: Node2D = fx.get_children().filter(func(c: Node) -> bool: return c is JuiceFx.Heart)[-1]
		colours = colours and int(last.hearts) == h and PetBond.color(int(last.hearts)) == PetBond.TIER_COLORS[h / 2]
	_check(colours, "the petting heart is green, yellow, red, purple, then iridium at 2 / 4 / 6 / 8 / 10 hearts")
	# a limit reset while she cannot show it: the burst waits
	PetBond._entry("").pts = 280
	PetBond.today_override = "2026-12-14"
	hen.set_nap("limit", true)
	await process_frame
	hen.bond("greet")
	hen.bond("reset")
	await _wait(0.2)
	_check(PetBond.pts("") == 320 and fx.heart_up_count == 1 and ups == [1], "asleep at the limit: +25 for the reset is counted, the burst waits")
	hen.set_nap("limit", false)
	var waited := 0.0
	while waited < 6.0 and fx.heart_up_count < 2:
		await _wait(0.1)
		waited += 0.1
	_check(fx.heart_up_count == 2 and ups == [1, 3], "awake again: the burst plays and heart_up(3) fires")
	# switching pets
	PetBond.today_override = "2026-12-15"
	PetDna.force_shiny = false
	coop.apply_outfit({"character": "char_corgi"}, prizes, "none")
	_check(hen.bond_pet == "char_corgi" and PetBond.pts("char_corgi") == 15 and PetBond.pts("") == 320, "wearing the Corgi: its own friendship, greeted today")
	q.step(60.0)
	await _wait(0.2)
	hen.on_snapshot(1, 0.0)
	hen.set_claude_state("idle")
	await _wait(0.2)
	if hen.click(100.0) == "pet":
		_check(q.showing() and q.text() in PetQuips.CARE["陽光啦啦隊"]["low"].map(func(s: String) -> String: return Lang.t(s)), "the Corgi cheers out loud (\"%s\")" % q.text())
	else:
		_check(false, "the Corgi could not be petted (state %s)" % hen.state)
	# the Settings switch
	q.step(60.0)
	cfg.quips_enabled = false
	await _wait(0.2)
	_check(hen.click(200.0) == "pet" and not q.showing() and not q.say("heart_up", true), "Pet quips off: hearts still float, nothing is said")
	cfg.quips_enabled = true
	var before := PetBond.pts("char_corgi")
	hen.on_deflate(0)   # a limit reset deflates her: that is the "reset" award
	_check(PetBond.pts("char_corgi") == before + 25, "a deflate (limit reset) gives the once-a-day +25")
	hen.on_deflate(0)
	_check(PetBond.pts("char_corgi") == before + 25, "a second one the same day does not")
	coop.queue_free()

	await process_frame
	PetBond.reset()
