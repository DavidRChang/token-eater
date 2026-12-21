extends SceneTree
## Shipped-build hardening (2026-12-18 security pass), headless, all in a temp folder (never the player's saves):
##   1. Command-line lockdown: a shipped build sees only PLAYER_ARGS (display / accessibility); every dev / cheat /
##      injection flag the code knows is dropped, and the parser applies none of them. Only AppConfig reads the OS args.
##   2. Steam DRM launch guard (SteamItems.relaunch_through_steam): asks Steam only in a shipped build, with the right
##      app id, quits only when Steam says so, runs before steamInitEx and before the single-copy check.
##   3. SaveSeal v2: seals bound to this machine / this Steam account; another player's file is refused, the player's
##      own file survives Steam being offline or a new PC; v1 files migrate; no downgrade; dev mode untouched.
##   godot --headless --path godot -s res://tests/test_security_hardening.gd
## 全部通過印 "ALL OK" 並以 0 結束；任一失敗印 FAIL 並以 1 結束。

var _fails := 0

## Every dev / cheat / injection flag we know of (the ones AppConfig parses, Main / Sfx dev flags, and names from the
## audit brief that do not exist yet: a shipped build must ignore them all the same).
const DEV_FLAGS := ["--character=dino", "--chicks=3", "--replay=logs", "--replay-out=x.jsonl", "--demo-accounts",
	"--data-dir=C:/elsewhere", "--codex-dir=fake_codex", "--grok-dir=fake_grok", "--antigravity-dir=fake_ag",
	"--steam", "--steam-grant=1002x10", "--demo", "--events=events.jsonl", "--from-start", "--heartbeat=1", "--reset",
	"--hud", "--screenshot=shot.png", "--screenshot-sec=1", "--bedtime", "--juice=level_up:C", "--fake-limit=5",
	"--fake-weekly=60,5", "--fake-reset=2", "--force-shiny", "--no-codex", "--agent-picker", "--starter-picker",
	"--no-session", "--reopen-dry-run", "--reopen-only=abc", "--share-style=b2", "--ab=exp_wishlist_cta:B",
	"--sfx-log", "--second-copy", "--no-steam", "--feed=x", "--claude-dir=x", "--reset-onboarding"]
const PLAYER_FLAGS := ["--lang=ja", "--mute", "--open-panel", "--ui-scale=1.5"]


class FakeSteam extends RefCounted:
	var answer := false
	var calls: Array = []

	func restartAppIfNecessary(app: int) -> bool:
		calls.append(app)
		return answer


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   " + msg)
	else:
		_fails += 1
		print("  FAIL " + msg)


func _initialize() -> void:
	_test_flag_filter()
	_test_parser_lockdown()
	_test_flags_in_code()
	_test_single_reader()
	_test_drm_guard()
	var tmp := OS.get_user_data_dir().path_join("test_security_hardening")
	if DirAccess.dir_exists_absolute(tmp):
		OS.move_to_trash(tmp)
	DirAccess.make_dir_recursive_absolute(tmp)
	_test_seal_scopes(tmp)
	_test_seal_files(tmp)
	_test_seal_legacy(tmp)
	_test_seal_dev(tmp)
	SaveSeal.use_test_key(PackedByteArray())
	SaveSeal.set_account("")
	SaveSeal._machine = null
	SaveSeal.accept_legacy = true
	AppConfig._demo_arg = null
	if _fails == 0:
		print("ALL OK")
		quit(0)
	else:
		print("%d FAIL" % _fails)
		quit(1)


# ---------------------------------------------------------------- 1. command line

func _test_flag_filter() -> void:
	print("shipped flag filter")
	_check(not AppConfig.shipped() and AppConfig.allow_dev_flag(), "this headless run is a dev run (not shipped): dev flags allowed")
	var shipped := AppConfig.filter_args(DEV_FLAGS + PLAYER_FLAGS, true)
	_check(Array(shipped) == PLAYER_FLAGS, "shipped: only %s survive (%s)" % [PLAYER_FLAGS, shipped])
	for f in DEV_FLAGS:
		_check(not AppConfig._player_arg(f), "shipped ignores %s" % f)
	var dev := AppConfig.filter_args(DEV_FLAGS + PLAYER_FLAGS, false)
	_check(dev.size() == DEV_FLAGS.size() + PLAYER_FLAGS.size(), "dev run: every flag passes (the filter is what blocks them)")
	# look-alikes: the allowlist is exact names / exact "name=" prefixes
	for f in ["--lang", "--muted", "--mute=1", "--open-panel=1", "--ui-scale", "--LANG=en", "-lang=en", "--open-panel--character=x",
			"lang=en", "--steam=1", "--ui_scale=2"]:
		_check(not AppConfig._player_arg(f), "look-alike %s is not a player flag" % f)
	_check(AppConfig.PLAYER_ARGS == ["--lang=", "--mute", "--open-panel", "--ui-scale=", "--strict-privacy", "--otel-port="], "PLAYER_ARGS = display / accessibility + Strict Privacy (open-source edition)")
	_check(AppConfig.ENGINE_ARGS == ["--max-fps", "--fixed-fps"], "ENGINE_ARGS = Godot's own FPS flags only")


## What a shipped build's settings end up as when a player (or a script) passes every flag we know.
func _test_parser_lockdown() -> void:
	print("parser (shipped args -> settings)")
	var c := AppConfig.new()
	var events_before := c.events_path
	AppConfig.apply_args(c, AppConfig.filter_args(DEV_FLAGS + PLAYER_FLAGS, true), "C:/root")
	_check(c.character == "" and not c.use_tailer and c.events_path == events_before, "no --character / --events (no unowned pets, no fake feed)")
	_check(c.replay_dir == "" and not c.reset and not c.steam and c.steam_grant == "", "no --replay / --reset / --steam / --steam-grant")
	_check(c.codex_dir == "" and c.grok_dir == "" and c.antigravity_dir == "" and not c.demo_accounts, "no injected agent folders / fake accounts")
	_check(c.juice.is_empty() and c.fake_limit_sec < 0.0 and c.fake_weekly.is_empty() and c.fake_reset_days < 0.0, "no --juice / --fake-*")
	_check(not c.force_shiny and not c.no_codex and not c.agent_picker and not c.starter_picker and not c.bedtime, "no --force-shiny / pickers / --bedtime")
	_check(c.ab_force.is_empty() and c.share_style == "a" and c.screenshot_path == "" and not c.show_hud, "no --ab / --share-style / --screenshot / --hud")
	_check(c.language_once == "ja" and c.mute_once and c.open_panel and is_equal_approx(c.ui_scale, 1.5), "player flags still work (--lang=ja, --mute, --open-panel, --ui-scale=1.5)")
	# smuggling a dev flag inside an allowed one
	var s := AppConfig.new()
	AppConfig.apply_args(s, AppConfig.filter_args(["--lang=en --character=dino", "--ui-scale=1.5;--steam", "--lang=en\n--reset"], true), "C:/root")
	_check(s.character == "" and not s.steam and not s.reset and s.language_once == "", "dev flags glued onto --lang= / --ui-scale= do nothing")
	# the same flags in a dev run do take effect (proves the filter, not the parser, blocks them)
	var d := AppConfig.new()
	AppConfig.apply_args(d, AppConfig.filter_args(DEV_FLAGS, false), "C:/root")
	_check(d.character == "dino" and d.steam and d.demo_accounts and d.ab_force.get("exp_wishlist_cta") == "B", "dev run: the same flags apply")


## Every "--flag" literal in the game's scripts is either a player / engine flag or blocked when shipped. Catches a new
## dev flag added later without thinking about shipped builds.
func _test_flags_in_code() -> void:
	print("every flag in godot/scripts")
	var re := RegEx.create_from_string("\"(--[a-z0-9][a-z0-9-]*=?)\"")
	var found := {}
	for f in DirAccess.get_files_at("res://scripts"):
		if not f.ends_with(".gd"):
			continue
		for m in re.search_all(FileAccess.get_file_as_string("res://scripts/" + f)):
			found[m.get_string(1)] = f
	var outside := ["--resume", "--path", "--running"]   # arguments we PASS to other programs (claude, godot, wsl.exe)
	var leaks: Array = []
	for flag: String in found:
		if flag in outside or flag in AppConfig.ENGINE_ARGS:
			continue
		var sample := flag + ("x" if flag.ends_with("=") else "")
		if AppConfig._player_arg(sample) != (flag in AppConfig.PLAYER_ARGS):
			leaks.append("%s (%s)" % [flag, found[flag]])
	_check(found.size() >= 40, "found %d flag literals in the scripts" % found.size())
	_check(leaks.is_empty(), "only PLAYER_ARGS pass a shipped build (%s)" % [leaks])


## Only AppConfig.gd reads the OS command line: everything else asks it (filtered).
func _test_single_reader() -> void:
	print("one reader of the command line")
	var readers: Array = []
	for f in DirAccess.get_files_at("res://scripts"):
		if f.ends_with(".gd") and f != "AppConfig.gd":
			var src := FileAccess.get_file_as_string("res://scripts/" + f)
			if src.contains("get_cmdline_user_args") or src.contains("get_cmdline_args"):
				readers.append(f)
	_check(readers.is_empty(), "no script but AppConfig.gd reads OS.get_cmdline_* (%s)" % [readers])
	var cfg_src := FileAccess.get_file_as_string("res://scripts/AppConfig.gd")
	_check(cfg_src.contains("apply_args(c, cli_args(), root)"), "load_default parses the filtered cli_args()")
	var main_src := FileAccess.get_file_as_string("res://scripts/Main.gd")
	_check(main_src.contains("AppConfig.flag_value(\"--chicks=\")") and main_src.contains("AppConfig.allow_dev_flag()"), "Main --chicks= goes through AppConfig + allow_dev_flag")
	var sfx_src := FileAccess.get_file_as_string("res://scripts/Sfx.gd")
	_check(sfx_src.contains("AppConfig.allow_dev_flag() and AppConfig.has_flag(\"--sfx-log\")"), "Sfx --sfx-log is dev-only")


# ---------------------------------------------------------------- 2. DRM guard

func _test_drm_guard() -> void:
	print("Steam DRM launch guard")
	var s := FakeSteam.new()
	s.answer = true
	_check(not SteamItems.relaunch_needed(s, false, SteamItems.APP_ID) and s.calls.is_empty(), "dev run: Steam is never asked, never quits")
	s.answer = false
	_check(not SteamItems.relaunch_needed(s, true, SteamItems.APP_ID) and s.calls == [SteamItems.APP_ID], "shipped, started by Steam: asks with app %d, keeps running" % SteamItems.APP_ID)
	s.answer = true
	s.calls.clear()
	_check(SteamItems.relaunch_needed(s, true, SteamItems.DEMO_APP_ID) and s.calls == [SteamItems.DEMO_APP_ID], "shipped Demo not started by Steam: quit (Steam relaunches app %d)" % SteamItems.DEMO_APP_ID)
	_check(not SteamItems.relaunch_needed(null, true, SteamItems.APP_ID), "no GodotSteam: no crash, keeps running")
	_check(not SteamItems.relaunch_needed(RefCounted.new(), true, SteamItems.APP_ID), "not GodotSteam (no restartAppIfNecessary): keeps running")
	_check(not SteamItems.relaunch_through_steam(), "this headless test run is never sent to Steam")
	AppConfig._demo_arg = true
	_check(SteamItems.app_id() == SteamItems.DEMO_APP_ID, "the Demo asks for the Demo's app id (5815970)")
	AppConfig._demo_arg = false
	_check(SteamItems.app_id() == SteamItems.APP_ID, "the full game asks for 5574930")
	AppConfig._demo_arg = null
	var src := FileAccess.get_file_as_string("res://scripts/Main.gd")
	var ready := src.find("func _ready() -> void:")
	var guard := src.find("SteamItems.relaunch_through_steam()", ready)
	var single := src.find("if _second_copy():", ready)
	var boot := src.find("SteamItems.boot(", ready)
	var saves := src.find("DailyBurn.open(", ready)
	_check(ready >= 0 and guard > ready and guard < single and guard < boot, "Main._ready: guard first, before the single-copy port and steamInitEx")
	_check(boot > 0 and boot < saves, "Main._ready: Steam (and the seal's account) is up before any save file is opened")
	_check(src.contains("if get_tree().current_scene == self and SteamItems.relaunch_through_steam():"), "only the real main scene (not test / recorder scripts)")
	var steam_src := FileAccess.get_file_as_string("res://scripts/SteamItems.gd")
	_check(steam_src.contains("relaunch_needed(steam, AppConfig.shipped(), app_id())") and steam_src.contains("if not is_shipped or steam == null"),
		"relaunch_through_steam is gated on AppConfig.shipped()")


# ---------------------------------------------------------------- 3. SaveSeal v2

const ME := "76561198011112222"
const OTHER := "76561198033334444"
const PC_A := "{11111111-aaaa-4bbb-8ccc-000000000001}"
const PC_B := "{22222222-dddd-4eee-8fff-000000000002}"


func _key() -> PackedByteArray:
	var key := PackedByteArray()
	for i in 32:
		key.append((i * 37 + 11) % 256)
	return key


## Seal {"eggs_total": 3} as (account, machine), then read it back as (account2, machine2).
func _round(acct: String, pc: String, acct2: String, pc2: String, path: String):
	SaveSeal.set_account(acct)
	SaveSeal.use_test_machine(pc)
	var raw := SaveSeal.wrap({"eggs_total": 3})
	SaveSeal.set_account(acct2)
	SaveSeal.use_test_machine(pc2)
	return SaveSeal.unwrap(JSON.parse_string(JSON.stringify(raw)), path)


func _test_seal_scopes(tmp: String) -> void:
	print("SaveSeal v2 scopes")
	SaveSeal.use_test_key(_key())
	var p := tmp.path_join("scope.json")
	FileAccess.open(p, FileAccess.WRITE).store_string("{}")
	SaveSeal.set_account(ME)
	SaveSeal.use_test_machine(PC_A)
	var raw := SaveSeal.wrap({"eggs_total": 3})
	_check(int(raw.get("v", 0)) == 2 and raw.has("seal") and raw.has("acct") and raw.has("data"), "v2 file: data + machine seal + account seal")
	var text := JSON.stringify(raw)
	_check(not text.contains(ME) and not text.contains(PC_A), "neither the Steam ID nor the machine id is written into the file")
	_check(_round(ME, PC_A, ME, PC_A, p) is Dictionary, "same player, same PC: accepted")
	_check(_round(ME, PC_A, OTHER, PC_B, p) == null, "another player's file on another PC (copied inventory): REFUSED")
	_check(FileAccess.file_exists(p + ".rejected"), "refused file kept as .rejected")
	_check(_round(ME, PC_A, ME, PC_B, p) is Dictionary, "same Steam account, new PC (own backup restored): accepted")
	_check(_round(ME, PC_A, "", PC_A, p) is Dictionary, "same PC, Steam offline / not started yet: accepted (machine seal)")
	_check(_round(ME, PC_A, "", PC_B, p) == null, "Steam offline on another PC: refused")
	_check(_round("", PC_A, ME, PC_A, p) is Dictionary, "written while Steam was offline, read with Steam up: accepted")
	_check(_round("", PC_A, ME, PC_B, p) == null, "written offline (no account seal), moved to another PC: refused")
	SaveSeal.set_account("0")
	_check(not SaveSeal.wrap({"a": 1}).has("acct"), "Steam ID 0 (not logged on) = unknown: no account seal")
	SaveSeal.use_test_machine("")
	SaveSeal.set_account("")
	var bare := SaveSeal.wrap({"a": 1})
	_check(SaveSeal.unwrap(bare, p) is Dictionary, "a platform with no device id still seals and reads its own files")

	# forging
	SaveSeal.set_account(ME)
	SaveSeal.use_test_machine(PC_A)
	var mine := SaveSeal.wrap({"eggs_total": 3})
	SaveSeal.set_account(OTHER)
	SaveSeal.use_test_machine(PC_B)
	var theirs := SaveSeal.wrap({"eggs_total": 3})
	var forged := theirs.duplicate()
	forged["acct"] = mine["acct"]   # my account seal glued onto their file (same data) -> would pass; different data must not
	forged["data"] = JSON.stringify({"eggs_total": 99})
	SaveSeal.set_account(ME)
	SaveSeal.use_test_machine(PC_A)
	_check(SaveSeal.unwrap(forged, p) == null, "seals copied onto edited data: refused")
	var stripped := theirs.duplicate()
	stripped.erase("v")
	stripped.erase("acct")
	_check(SaveSeal.unwrap(stripped, p) == null, "their v2 file with \"v\" removed (downgrade to v1 rules): refused")
	for v in [3, "2", null, 1]:
		var bad := mine.duplicate()
		bad["v"] = v
		_check(SaveSeal.unwrap(bad, p) == null, "\"v\": %s -> refused" % [v])
	var no_seal := mine.duplicate()
	no_seal.erase("seal")
	_check(SaveSeal.unwrap(no_seal, p) is Dictionary, "own file, machine seal lost but account seal good: accepted")
	no_seal.erase("acct")
	_check(SaveSeal.unwrap(no_seal, p) == null, "no seal at all: refused")


## The real save files: inventory / state / pet bonds copied from another player are refused end to end.
func _test_seal_files(tmp: String) -> void:
	print("save files copied between players")
	SaveSeal.use_test_key(_key())
	SaveSeal.set_account(OTHER)
	SaveSeal.use_test_machine(PC_B)
	var inv_p := tmp.path_join("inventory.json")
	var inv := Inventory.new(inv_p)
	inv.items = {"crown": 1, "samurai": 1}
	inv.eggs_opened = 40
	inv.save()
	var st_p := tmp.path_join("state.json")
	var st := GameState.new(st_p)
	st.eggs_total = 40
	st.save()
	var bond_p := tmp.path_join("pet_bonds.json")
	PetBond.reset()
	PetBond.open(bond_p)
	PetBond.award(PetBond.HEN_ID, "pet")
	PetBond.flush()
	var bond_written := FileAccess.file_exists(bond_p)
	# the copy lands on my PC, my Steam account
	SaveSeal.set_account(ME)
	SaveSeal.use_test_machine(PC_A)
	for p in [inv_p + ".bak", st_p + ".bak"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	var back := Inventory.new(inv_p)
	back.load()
	_check(back.items.is_empty() and back.eggs_opened == 0, "another player's inventory.json: refused (empty collection, %s)" % [back.items])
	var st2 := GameState.new(st_p)
	st2.load()
	_check(st2.eggs_total == 0, "another player's state.json: refused (%d eggs)" % st2.eggs_total)
	_check(bond_written and SaveSeal.unwrap(PyCompat.read_json(bond_p), bond_p) == null, "another player's pet_bonds.json: refused")
	# and my own files on my machine still load
	var mine := Inventory.new(tmp.path_join("mine.json"))
	mine.items = {"crown": 1}
	mine.save()
	var mine2 := Inventory.new(tmp.path_join("mine.json"))
	mine2.load()
	_check(mine2.count_of("crown") == 1, "my own inventory.json: loads")
	PetBond.reset()


## v1 files (builds up to 2026-12-17): accepted during the migration, rewritten as v2 on the next save.
func _test_seal_legacy(tmp: String) -> void:
	print("v1 -> v2 migration")
	SaveSeal.use_test_key(_key())
	SaveSeal.set_account(ME)
	SaveSeal.use_test_machine(PC_A)
	var p := tmp.path_join("legacy_state.json")
	var text := JSON.stringify({"eggs_total": 7})
	var v1 := {"data": text, "seal": SaveSeal._mac(text)}   # exactly what the old builds wrote
	FileAccess.open(p, FileAccess.WRITE).store_string(JSON.stringify(v1))
	SaveSeal.accept_legacy = true
	var s := GameState.new(p)
	s.load()
	_check(s.eggs_total == 7, "v1 save from the old build loads (no progress lost on update)")
	s.save()
	var now = JSON.parse_string(FileAccess.get_file_as_string(p))
	_check(now is Dictionary and int(now.get("v", 0)) == 2 and now.has("acct"), "next save rewrites it as v2 (scoped)")
	var tampered := v1.duplicate()
	tampered["data"] = JSON.stringify({"eggs_total": 70})
	_check(SaveSeal.unwrap(tampered, p) == null, "v1 with edited data: still refused")
	SaveSeal.accept_legacy = false
	_check(SaveSeal.unwrap(v1, p) == null, "accept_legacy off (a later build): v1 refused")
	SaveSeal.accept_legacy = true


## Dev / tests without a key: plain JSON, exactly as before (test_saveseal.gd's dev case).
func _test_seal_dev(tmp: String) -> void:
	print("dev mode (no key)")
	SaveSeal.use_test_key(PackedByteArray())
	SaveSeal.set_account(ME)
	_check(not SaveSeal.enabled(), "no key: seal off")
	var obj := {"eggs_total": 2}
	_check(SaveSeal.wrap(obj) == obj, "wrap = the same dictionary (plain JSON on disk)")
	_check(SaveSeal.unwrap({"eggs_total": 5}, tmp.path_join("x.json")) == {"eggs_total": 5}, "unwrap = as read (no checks)")
