class_name AbTest
extends RefCounted
## Deterministic A/B testing with no server (2026-12-18, David: analytics-ready Demo build).
## A player's variant = SHA-256("<experiment>:<user key>") -> first 32 bits -> mod the number of variants. Same player,
## same variant, every launch, on every PC, with nothing sent anywhere. The user key is the Steam ID when Steam is up
## (the Steam build is always started by Steam: SteamItems.relaunch_through_steam), else the player's Shiny seed
## (cfg.dna_seed, window.json), else "local". Exposure / conversion go to Steam stats (Telemetry.record_ab_*); the
## result is read in Steamworks: conversion rate of a variant = its _conv total / its _exp total (Steam/stats_schema.md).
## Adding an experiment: an entry in EXPERIMENTS, the code that shows each variant, record_ab_exposure where the player
## sees it, record_ab_conversion where they act, and its 2 stats per variant in Steamworks (Telemetry.all_stats lists them).
## Dev preview: --ab=exp_wishlist_cta:B (AppConfig.ab_force; dev runs only).

const EXP_WISHLIST_CTA := "exp_wishlist_cta"

const EXPERIMENTS := {
	EXP_WISHLIST_CTA: {
		"variants": ["A", "B"],
		"about": "Demo wishlist strip headline. A (control) = Dashboard.WISHLIST_TITLE \"Enjoying the demo?\"; "
			+ "B = Dashboard.WISHLIST_TITLE_B \"Unlock all %d pets\" (the full game's pet count). Button and sub line are the same.",
		"exposure": "the Collection / Settings panel opened with the wishlist strip on it (Demo only)",
		"conversion": "the player clicked the strip or its Wishlist button",
	},
}


## The variant for this player: SHA-256 of exp_id + ":" + user_key, first 8 hex digits as a number, mod variants.size().
static func bucket(user_key: String, exp_id: String, variants: Array = ["A", "B"]) -> String:
	if variants.is_empty():
		return ""
	var h := (exp_id + ":" + user_key).sha256_text()
	return String(variants[h.substr(0, 8).hex_to_int() % variants.size()])


static func variants(exp_id: String) -> Array:
	return (EXPERIMENTS.get(exp_id, {}) as Dictionary).get("variants", [])


static func has_variant(exp_id: String, variant: String) -> bool:
	return variant in variants(exp_id)


## Who the player is, for bucketing: the Steam ID (GodotSteam getSteamID, 0 = not logged on), else seed, else "local".
static func user_key(steam = null, seed := "") -> String:
	if steam != null and steam.has_method("getSteamID"):
		var id := int(steam.getSteamID())
		if id > 0:
			return str(id)
	return seed if seed != "" else "local"


## This player's variant of a known experiment ("" = no such experiment). forced = AppConfig.ab_force (dev --ab=).
static func variant(exp_id: String, key: String, forced := {}) -> String:
	var vs := variants(exp_id)
	if vs.is_empty():
		return ""
	if forced.has(exp_id) and String(forced[exp_id]) in vs:
		return String(forced[exp_id])
	return bucket(key, exp_id, vs)
