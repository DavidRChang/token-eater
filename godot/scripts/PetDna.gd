class_name PetDna
extends RefCounted
## Shiny roll (2026-12-12). Every pet has a 2% chance to be Shiny, rolled from the player's seed + the pet's id: same
## player + same pet = same answer every time (nothing is stored); another player's same pet rolls differently.
## Hen draws small glints around a shiny pet. `force_shiny` = every pet (screenshots, tests).
## 2026-12-13: the random 4 stats + trait title that used to live here were replaced by Personality + Friendship
## Hearts (PetBond.gd). The roll itself is unchanged, so a pet that was Shiny stays Shiny.
## The Chinese string is the translation key (Lang.gd); English / Japanese / Korean are in godot/i18n/.

const SHINY_NAME := "閃亮"       # SHINY
const HEN_ID := "hen"            # the default hen has no prize id
const SHINY_ONE_IN := 50         # 2%
const SHINY_COLOR := Color("#E0A21B")   # the SHINY tag (warm gold, readable on white and on paper)

static var force_shiny := false   # --force-shiny (AppConfig): every pet is shiny


## Is pet `pet_id` ("" = the default hen) Shiny for the player whose seed is `seed_str`?
static func is_shiny(seed_str: String, pet_id: String) -> bool:
	if force_shiny:
		return true
	var id := HEN_ID if pet_id == "" else pet_id
	var b := ("chonk-dna|%s|%s" % [seed_str, id]).sha256_buffer()   # 32 bytes, the same on every machine
	return (int(b[12]) * 256 + int(b[13])) % SHINY_ONE_IN == 0


## A new player seed (AppConfig keeps it in window.json).
static func new_seed() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return "%08x%08x" % [rng.randi(), rng.randi()]


static func shiny_name() -> String:
	return Lang.t(SHINY_NAME)
