class_name Telemetry
extends RefCounted
## Steamworks-native analytics (2026-12-18, David: an analytics-ready Demo build). ZERO third-party SDKs, ZERO network
## calls of our own: every number is a Steamworks user stat (GodotSteam setStatInt / getStatInt / storeStats) and Steam
## carries it with the rest of the player's stats. Nothing else about the player leaves the machine.
## The stat names, types and meaning are in Steam/stats_schema.md (David pastes them into Steamworks > Stats & Achievements,
## for the full app AND the Demo app). A stat Steamworks does not know yet is simply refused by Steam: we keep it pending.
##
## Cost: 0 per frame. Everything is event-driven (a record_* call when something happens). Repeats of a flag / a best that
## did not improve return at once. storeStats() runs at most once per FLUSH_SEC (one one-shot SceneTreeTimer carries the
## rest), or at once on flush(true): the wishlist click and quitting the game.
## Offline / no Steam (dev runs, tests, Steam closed): every call is a safe no-op; records wait in memory in case Steam
## comes up later this run (bind), and are dropped on exit.
##
## Kinds of stat (MILESTONES / STARTER / AGENTS / A/B):
##   flag  0 -> 1 once per Steam account (starter pet, agents used, Lv4, dressed up, A/B exposure / conversion).
##         Ticked "aggregated" in Steamworks, the global total = how many players did it.
##   add   a running count (eggs opened, wishlist clicks): Steam's value + what happened since the last store.
##   max   a best (best combo): never lowered, also not by a lower best from another PC.
## Tests: steam_override = a fake with the same four methods; auto_flush = false (no timers); clock_override (msec).

const FLUSH_SEC := 30.0
const RETRY_LIMIT := 10      # Steam keeps refusing (stats not in Steamworks yet): stop arming retry timers after this many

const FLAG := "flag"
const ADD := "add"
const MAX := "max"

## Starter pet picked on the first launch (StarterPicker; "" = the Hen). Pets not listed here count as "other".
const STARTER := {"": "stat_starter_hen", "char_capybara": "stat_starter_capybara", "char_dragon": "stat_starter_dragon",
	"char_corgi": "stat_starter_corgi"}
const STARTER_OTHER := "stat_starter_other"
## An agent's hen actually ate tokens this run (Accounts.SERVICES).
const AGENTS := {"claude": "stat_agent_claude", "codex": "stat_agent_codex", "antigravity": "stat_agent_antigravity",
	"grok": "stat_agent_grok"}
const EGGS_OPENED := "stat_eggs_opened"
const REACHED_LV4 := "stat_reached_lv4"
const PET_DRESSED := "stat_pet_dressed"
const WISHLIST_CLICKED := "stat_wishlist_clicked"
const BEST_COMBO := "stat_best_combo"
const MILESTONES := {EGGS_OPENED: ADD, REACHED_LV4: FLAG, PET_DRESSED: FLAG, WISHLIST_CLICKED: ADD, BEST_COMBO: MAX}

static var steam_override = null   # tests: fake GodotSteam (setStatInt / getStatInt / storeStats / getSteamID)
static var auto_flush := true      # arm a one-shot timer for a store that had to wait (tests: false)
static var clock_override := -1    # msec; -1 = Time.get_ticks_msec()
static var stores := 0             # storeStats() calls this run (tests, log)

static var _steam = null           # GodotSteam singleton after steamInitEx (Main: bind); null = no Steam this run
static var _seen := {}             # flag / max stat -> highest value recorded this run (repeats stop here)
static var _target := {}              # flag / max stat -> value Steam has not accepted yet
static var _add := {}              # add stat -> increment Steam has not accepted yet
static var _last_try := -1         # msec of the last attempt to store (-1 = never): the FLUSH_SEC debounce
static var _timer_armed := false
static var _fails := 0             # attempts in a row that left something pending


## Main, right after Steam started (SteamItems.boot): the singleton, or null (Steam not there). Quitting: bind(null).
static func bind(steam) -> void:
	_steam = steam
	if steam != null and has_pending():
		flush()


## The Steam to talk to (null = offline: everything is a no-op).
static func api():
	return steam_override if steam_override != null else _steam


static func active() -> bool:
	return api() != null


## Every stat this build can write (Steam/stats_schema.md lists the same; tests check the two agree).
static func all_stats() -> Array:
	var out: Array = []
	out.append_array(STARTER.values())
	out.append(STARTER_OTHER)
	out.append_array(AGENTS.values())
	out.append_array(MILESTONES.keys())
	for exp_id in AbTest.EXPERIMENTS:
		for v in AbTest.variants(exp_id):
			out.append(ab_stat(exp_id, v, "exp"))
			out.append(ab_stat(exp_id, v, "conv"))
	return out


## The Steam stat for one variant of an experiment: "stat_exp_<id without exp_>_<variant>_exp|conv",
## e.g. stat_exp_wishlist_cta_b_conv. Conversion rate of B = total of ..._b_conv / total of ..._b_exp.
static func ab_stat(exp_id: String, variant: String, kind: String) -> String:
	return "stat_exp_%s_%s_%s" % [exp_id.trim_prefix("exp_"), variant.to_lower(), kind]


# ---------------------------------------------------------------- what the game records

## First launch: the starter pet picked for an agent ("" = the Hen). A flag: once per Steam account.
static func record_starter_pet(pet_id: String) -> void:
	_flag(String(STARTER.get(pet_id, STARTER_OTHER)))


## An agent's hen ate tokens (service, or an account id "<service>|<folder>"). Called on every bite: cheap after the first.
static func record_active_agent(service: String) -> void:
	var s := service.get_slice("|", 0)
	if AGENTS.has(s):
		_flag(String(AGENTS[s]))


## A funnel milestone (MILESTONES): add = +value, flag = set when value > 0, max = keep the best value.
static func record_milestone(key: String, value := 1) -> void:
	match String(MILESTONES.get(key, "")):
		ADD:
			if value > 0:
				_add[key] = int(_add.get(key, 0)) + value
				flush()
		FLAG:
			if value > 0:
				_flag(key)
		MAX:
			_best(key, value)
		_:
			push_warning("[telemetry] unknown milestone %s" % key)


## The player was shown this variant of the experiment (0/1 per player).
static func record_ab_exposure(exp_id: String, variant: String) -> void:
	if AbTest.has_variant(exp_id, variant):
		_flag(ab_stat(exp_id, variant, "exp"))


## The player did the thing the experiment measures (0/1 per player). Counts as exposed too.
static func record_ab_conversion(exp_id: String, variant: String) -> void:
	if AbTest.has_variant(exp_id, variant):
		_flag(ab_stat(exp_id, variant, "exp"))
		_flag(ab_stat(exp_id, variant, "conv"))


# ---------------------------------------------------------------- storing

## Hand what changed to Steam and storeStats(). Not forced: at most once per FLUSH_SEC (a timer does the rest later).
## Returns true when storeStats ran and Steam took it.
static func flush(force := false) -> bool:
	var steam = api()
	if steam == null or not has_pending():
		return false
	var now := _now()
	var wait := int(FLUSH_SEC * 1000.0) - (now - _last_try)
	if not force and _last_try >= 0 and wait > 0:
		_arm(wait)
		return false
	_last_try = now
	var took := _push(steam)
	var stored := false
	if took > 0:
		stored = bool(steam.storeStats())
		stores += 1
		print("[telemetry] stored %d stat%s with Steam%s" % [took, "" if took == 1 else "s", "" if stored else " (storeStats refused)"])
	if has_pending():   # Steam refused some: stats not loaded yet, or not set up in Steamworks yet
		_fails += 1
		if _fails <= RETRY_LIMIT:
			_arm(int(FLUSH_SEC * 1000.0))
	else:
		_fails = 0
	return stored


static func has_pending() -> bool:
	return not _target.is_empty() or not _add.is_empty()


## What is waiting for Steam (tests, log): {stat: value or +increment}.
static func pending() -> Dictionary:
	var out := _target.duplicate()
	for k in _add:
		out[k] = "+%d" % int(_add[k])
	return out


## Tests: forget everything (static state survives between test cases).
static func reset() -> void:
	steam_override = null
	_steam = null
	auto_flush = true
	clock_override = -1
	stores = 0
	_seen = {}
	_target = {}
	_add = {}
	_last_try = -1
	_timer_armed = false
	_fails = 0


## A store is waiting on the debounce timer (tests).
static func timer_armed() -> bool:
	return _timer_armed


## The one-shot timer ran out (also called by tests instead of waiting 30 s).
static func timer_fired() -> void:
	_timer_armed = false
	flush()


static func _flag(name: String) -> void:
	_best(name, 1)


static func _best(name: String, value: int) -> void:
	if value <= int(_seen.get(name, 0)):
		return
	_seen[name] = value
	_target[name] = value
	flush()


## setStatInt for everything pending; returns how many Steam took. A best is never lowered (Steam may already hold a
## higher one from another PC); a count adds to what Steam has.
static func _push(steam) -> int:
	var took := 0
	for name: String in _target.keys():
		var v := int(_target[name])
		if String(MILESTONES.get(name, FLAG)) == MAX:
			v = maxi(v, int(steam.getStatInt(name)))
		if bool(steam.setStatInt(name, v)):
			_target.erase(name)
			took += 1
	for name: String in _add.keys():
		if bool(steam.setStatInt(name, int(steam.getStatInt(name)) + int(_add[name]))):
			_add.erase(name)
			took += 1
	return took


static func _arm(ms: int) -> void:
	if not auto_flush or _timer_armed:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	_timer_armed = true
	tree.create_timer(maxf(float(ms), 0.0) / 1000.0, true, false, true).timeout.connect(timer_fired)


static func _now() -> int:
	return clock_override if clock_override >= 0 else Time.get_ticks_msec()
