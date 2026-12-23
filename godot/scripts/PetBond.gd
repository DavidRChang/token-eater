class_name PetBond
extends RefCounted
## Pet Personality + Friendship Hearts (2026-12-13, David: Stardew Valley style; replaces the random Chonk DNA stats).
##   Personality: every built-in pet has one fixed personality (OF_PET). A custom pet pack ("custom:<id>") starts as
##     its pet.json "personality" (CustomPets.personality_of), else CUSTOM_DEFAULT; the player can pick any of the 11 on
##     the Pets tab (set_personality), and that pick wins.
##   Friendship: 0..MAX_PTS points per pet, PTS_PER_HEART a heart -> 0..10 hearts. Points only go up: nothing decays.
##     award(pet, action)  once per calendar day per pet: greet +15, pet +25, rub +15, dance +15, dress +15, reset +25
##     eat(pet, tokens)    +1 per TOKENS_PER_PT tokens, at most EAT_CAP points a day per pet
##   Colours: 6 tiers (TIER_COLORS) by hearts: 0-1 blue, 2-3 green, 4-5 yellow, 6-7 red, 8-9 purple, 10 iridium (hearts only, no star: David 2026-12-13).
##   Dialogue band (PetQuips): low 0-3, mid 4-7, high 8-10.
## Saved in <data_dir>/pet_bonds.json (sealed in packaged builds, SaveSeal), one entry per pet id:
##   {pts, daily_date, daily_flags: {greet, pet, rub, dance, dress, reset: true, eat: points today}, tok, custom_personality}
## Main calls open(path) in real play; without it (tests, tail mode, recordings) everything stays in memory.
## The Chinese personality names are the translation keys (Lang.gd); English / Japanese / Korean are in godot/i18n/.

const PERSONALITIES := [
	"亞洲虎媽",          # Tiger Mom
	"傲嬌",              # Tsundere
	"佛系溫泉大師",      # Zen Master
	"焦慮暖心小天使",    # Anxious Sweetheart
	"陽光啦啦隊",        # Hype Cheerleader
	"冷面毒舌",          # Deadpan Cynic
	"優雅潔癖貴族",      # Posh Perfectionist
	"溫柔愛睏系",        # Gentle Softie
	"中二神祕怪咖",      # Mystic Weirdo
	"天然呆慢半拍",      # Derpy Optimist
	"熱血健身夥伴",      # Hype Coach
]
const HEN_ID := "hen"                       # the default hen has no prize id
const CUSTOM_PREFIX := "custom:"            # PrizeTable ids of the player's own packs
const CUSTOM_DEFAULT := "佛系溫泉大師"
const OF_PET := {
	"hen": "亞洲虎媽",
	"char_dragon": "傲嬌",
	"char_capybara": "佛系溫泉大師",
	"char_duck": "焦慮暖心小天使",
	"char_corgi": "陽光啦啦隊",
	"char_eggtart": "傲嬌",
	"char_bot": "冷面毒舌",
	"char_bunny": "優雅潔癖貴族",
	"char_sheep": "溫柔愛睏系",
	"char_inkbox": "中二神祕怪咖",
	"char_axolotl": "天然呆慢半拍",
	"char_pony": "熱血健身夥伴",
	"char_dino": "天然呆慢半拍",
	"char_ian_hen": "陽光啦啦隊",
}

const MAX_PTS := 1000
const PTS_PER_HEART := 100
const MAX_HEARTS := 10
const AWARDS := {"greet": 15, "pet": 25, "rub": 15, "dance": 15, "dress": 15, "reset": 25}   # each once a day per pet
const TOKENS_PER_PT := 50000
const EAT_CAP := 30                          # points a day per pet from eating
const TIER_COLORS := [Color("#4A90E2"), Color("#4CAF50"), Color("#F5B82E"), Color("#E84A5F"), Color("#9B59B6"), Color("#D896FF")]
const SAVE_EVERY_SEC := 30.0                 # the token carry alone is written at most this often

static var today_override := ""              # tests: pretend it is this day ("YYYY-MM-DD")
static var _path := ""
static var _pets := {}                       # pet id -> entry
static var _dirty := false
static var _saved_msec := -1000000
static var _aliases := {}                    # lower-case en / ja / ko personality name -> Chinese key (personality_from)


# ---------------------------------------------------------------- file

## Read the save (broken or badly sealed = start empty); later changes are written back. "" = memory only.
static func open(path: String) -> void:
	_path = path
	_pets = {}
	_dirty = false
	_saved_msec = -1000000
	if path == "" or not FileAccess.file_exists(path):
		return
	var raw = SaveSeal.unwrap(PyCompat.read_json(path), path)
	if not raw is Dictionary:
		return
	for id in raw:
		var src = raw[id]
		if not src is Dictionary or String(id) == "":
			continue
		var e := _blank()
		var p = src.get("pts", 0)
		e.pts = clampi(int(p), 0, MAX_PTS) if (p is float or p is int) else 0
		e.daily_date = String(src.get("daily_date", ""))
		var flags = src.get("daily_flags", {})
		if flags is Dictionary:
			for k in AWARDS:
				if flags.get(k, false) == true:
					e.daily_flags[k] = true
			var eaten = flags.get("eat", 0)
			if eaten is float or eaten is int:
				e.daily_flags["eat"] = clampi(int(eaten), 0, EAT_CAP)
		var tok = src.get("tok", 0)
		e.tok = clampi(int(tok), 0, TOKENS_PER_PT - 1) if (tok is float or tok is int) else 0
		var cp := String(src.get("custom_personality", ""))
		e.custom_personality = cp if cp in PERSONALITIES else ""
		_pets[String(id)] = e


## Write now if something changed (Main calls it on quit). Does nothing without open().
static func flush() -> void:
	if not _dirty or _path == "":
		return
	_saved_msec = Time.get_ticks_msec()
	if PyCompat.write_json_atomic(_path, SaveSeal.wrap(_pets)):
		_dirty = false


## Forget everything in memory and detach from the file (tests).
static func reset() -> void:
	_path = ""
	_pets = {}
	_dirty = false
	today_override = ""


static func today() -> String:
	return today_override if today_override != "" else GameState.hour_key(Time.get_unix_time_from_system()).substr(0, 10)


# ---------------------------------------------------------------- personality

## The save key of a pet: "" (no character equipped) = the default hen.
static func key(pet_id: String) -> String:
	return HEN_ID if pet_id == "" else pet_id


static func is_custom(pet_id: String) -> bool:
	return pet_id.begins_with(CUSTOM_PREFIX)


## The personality (Chinese key) of this pet. Built-in pets: fixed. Custom packs: the player's pick, else the pack's own
## (pet.json "personality", CustomPets.personality_of), else CUSTOM_DEFAULT.
static func personality(pet_id: String) -> String:
	var id := key(pet_id)
	if OF_PET.has(id):
		return OF_PET[id]
	var picked := String((_pets.get(id, {}) as Dictionary).get("custom_personality", ""))
	if picked in PERSONALITIES:
		return picked
	var own := CustomPets.personality_of(id) if is_custom(id) else ""
	return own if own in PERSONALITIES else CUSTOM_DEFAULT


## A personality as a person writes it (pet.json): the Chinese key, or its English / Japanese / Korean name from
## res://i18n/ (any case). "" = not one of the 11.
static func personality_from(name: String) -> String:
	var s := name.strip_edges()
	if s in PERSONALITIES:
		return s
	if _aliases.is_empty():
		for lang: String in Lang.FILES:
			var f := FileAccess.open(Lang.I18N_DIR + lang + ".json", FileAccess.READ)
			var json := JSON.new()
			if f == null or json.parse(f.get_as_text()) != OK or not (json.data is Dictionary):
				continue
			for p: String in PERSONALITIES:
				if (json.data as Dictionary).get(p) is String:
					_aliases[String(json.data[p]).to_lower()] = p
	return String(_aliases.get(s.to_lower(), "")) if s != "" else ""


## Pick the personality of a custom pet. Returns false for built-in pets and unknown personalities.
static func set_personality(pet_id: String, which: String) -> bool:
	if not is_custom(pet_id) or not which in PERSONALITIES:
		return false
	var e := _entry(pet_id)
	if String(e.custom_personality) != which:
		e.custom_personality = which
		_dirty = true
		flush()
	return true


static func personality_name(pet_id: String) -> String:
	return Lang.t(personality(pet_id))


# ---------------------------------------------------------------- hearts

static func pts(pet_id: String) -> int:
	return int((_pets.get(key(pet_id), {}) as Dictionary).get("pts", 0))


static func hearts_of(points: int) -> int:
	return clampi(points, 0, MAX_PTS) / PTS_PER_HEART


static func hearts(pet_id: String) -> int:
	return hearts_of(pts(pet_id))


## 0..5: blue, green, yellow, red, purple, iridium.
static func tier(n_hearts: int) -> int:
	return clampi(n_hearts, 0, MAX_HEARTS) / 2


static func color(n_hearts: int) -> Color:
	return TIER_COLORS[tier(n_hearts)]


## Dialogue band of PetQuips: "low" 0-3, "mid" 4-7, "high" 8-10.
static func band(n_hearts: int) -> String:
	return "low" if n_hearts <= 3 else ("mid" if n_hearts <= 7 else "high")


## "7/10".
static func score(n_hearts: int) -> String:
	return "%d/%d" % [clampi(n_hearts, 0, MAX_HEARTS), MAX_HEARTS]


## One line for tooltips: "Tiger Mom · 7/10 hearts".
static func tooltip(pet_id: String) -> String:
	return Lang.t("%s · 好感度 %s") % [personality_name(pet_id), score(hearts(pet_id))]


## What the Share Chonk Card footer needs: {personality (Chinese key), hearts, shiny}.
static func card(pet_id: String, shiny: bool) -> Dictionary:
	return {"personality": personality(pet_id), "hearts": hearts(pet_id), "shiny": shiny}


# ---------------------------------------------------------------- earning

## A once-a-day action (AWARDS) happened with this pet. Returns {gained, pts, hearts, heart_up}; gained = 0 when it
## was already counted today (or the pet is at 10 hearts).
static func award(pet_id: String, action: String) -> Dictionary:
	var e := _entry(pet_id)
	var gain := 0
	if AWARDS.has(action) and not bool(e.daily_flags.get(action, false)):
		e.daily_flags[action] = true
		gain = int(AWARDS[action])
		_dirty = true
	var r := _add(e, gain)
	flush()
	return r


## The pet ate `tokens` raw tokens: +1 point per TOKENS_PER_PT, at most EAT_CAP points today. Same result as award().
static func eat(pet_id: String, tokens: int) -> Dictionary:
	var e := _entry(pet_id)
	if tokens <= 0:
		return _add(e, 0)
	var total := int(e.tok) + tokens
	var room := EAT_CAP - int(e.daily_flags.get("eat", 0))
	var gain := mini(total / TOKENS_PER_PT, room)
	e.tok = total % TOKENS_PER_PT if total / TOKENS_PER_PT <= room else 0   # over the cap: the rest is not carried into tomorrow
	if gain > 0:
		e.daily_flags["eat"] = int(e.daily_flags.get("eat", 0)) + gain
	_dirty = true
	var r := _add(e, gain)
	if int(r.gained) > 0 or Time.get_ticks_msec() - _saved_msec >= int(SAVE_EVERY_SEC * 1000.0):
		flush()
	return r


static func _add(e: Dictionary, gain: int) -> Dictionary:
	var before := int(e.pts)
	e.pts = mini(before + maxi(gain, 0), MAX_PTS)
	if int(e.pts) != before:
		_dirty = true
	return {"gained": int(e.pts) - before, "pts": int(e.pts), "hearts": hearts_of(int(e.pts)), "heart_up": hearts_of(int(e.pts)) > hearts_of(before)}


static func _blank() -> Dictionary:
	return {"pts": 0, "daily_date": "", "daily_flags": {}, "tok": 0, "custom_personality": ""}


## This pet's entry, made on first use; a new calendar day clears the daily flags (points stay: no decay).
static func _entry(pet_id: String) -> Dictionary:
	var id := key(pet_id)
	if not _pets.has(id):
		_pets[id] = _blank()
	var e: Dictionary = _pets[id]
	var day := today()
	if String(e.daily_date) != day:
		e.daily_date = day
		e.daily_flags = {}
		_dirty = true
	return e


# ---------------------------------------------------------------- drawing

## A heart about px wide centred on `at`, drawn on `ci` (inside its _draw): flat fill and an optional outline
## (a 10-heart pet is the same heart in iridium: no star). Used by the floating heart (JuiceFx), the Pets tab meter and
## the Share Chonk Card.
static func draw_heart(ci: CanvasItem, at: Vector2, px: float, fill: Color, outline := Color.TRANSPARENT) -> void:
	var pts_ := PackedVector2Array()
	for i in 28:
		var t := TAU * float(i) / 28.0
		var x := 16.0 * pow(sin(t), 3.0)
		var y := -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
		pts_.append(at + Vector2(x, y + 2.0) * px / 32.0)
	ci.draw_colored_polygon(pts_, fill)
	if outline.a > 0.0:
		var ring := pts_.duplicate()
		ring.append(pts_[0])
		ci.draw_polyline(ring, outline, maxf(px * 0.11, 1.5), true)
