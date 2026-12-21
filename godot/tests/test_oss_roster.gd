extends SceneTree
## Verifies the Open-Source Edition invariants:
##   1. Only the 4 free pets exist (built-in Hen + Capybara + Mini Dragon + Corgi)
##   2. Zero Steamworks lock / zero Wishlist banner
##   3. Strict Privacy Local OTel mode flags parse cleanly

var _fails := 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok " + msg)
	else:
		_fails += 1
		print("FAIL " + msg)


func _init() -> void:
	var cfg := AppConfig.new()
	AppConfig.apply_args(cfg, PackedStringArray(["--strict-privacy", "--otel-port=14319"]), "")
	_check(cfg.strict_privacy == true, "--strict-privacy flag parsed")
	_check(cfg.otel_port == 14319, "--otel-port flag parsed")
	_check(not cfg.use_steam(), "use_steam() is false in OSS edition")
	_check(not cfg.steam_wanted(), "steam_wanted() is false in OSS edition")
	_check(not SteamItems.relaunch_through_steam(), "relaunch_through_steam() is false (zero Steam DRM)")
	_check(not Wishlist.shown(), "Wishlist.shown() is false (no Steam banner)")

	var prizes := PrizeTable.new(ProjectSettings.globalize_path("res://../prizes.json"))
	_check(prizes.valid, "prizes.json loads cleanly")
	var pets := []
	for it in prizes.items:
		if PrizeTable.is_pet(it):
			pets.append(it.id)
	_check(pets == ["char_capybara", "char_dragon", "char_corgi"], "exactly 3 unlockable free pets + built-in Hen (%s)" % str(pets))

	# Confirm paid pet art dirs do not exist in OSS repo
	for paid in ["pony", "bunny", "inkbox", "sheep", "duck", "bot", "axolotl", "eggtart", "ian_hen"]:
		var d := ProjectSettings.globalize_path("res://assets/sprites/characters/" + paid)
		_check(not DirAccess.dir_exists_absolute(d), "paid pet dir absent: " + paid)

	if _fails == 0:
		print("ALL OK")
	quit(0 if _fails == 0 else 1)
