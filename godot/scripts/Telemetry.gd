class_name Telemetry
extends RefCounted
## Open-source edition: no telemetry. Every call is a no-op (the Steam edition sends anonymous Steam stats here).
## Kept as a stub so the rest of the game calls it unchanged. Nothing is recorded, stored or sent.

const EGGS_OPENED := "stat_eggs_opened"
const REACHED_LV4 := "stat_reached_lv4"
const PET_DRESSED := "stat_pet_dressed"
const WISHLIST_CLICKED := "stat_wishlist_clicked"
const BEST_COMBO := "stat_best_combo"


static func bind(_steam) -> void:
	pass


static func api():
	return null


static func active() -> bool:
	return false


static func all_stats() -> Array:
	return []


static func record_starter_pet(_pet_id: String) -> void:
	pass


static func record_active_agent(_service: String) -> void:
	pass


static func record_milestone(_key: String, _value := 1) -> void:
	pass


static func record_ab_exposure(_exp_id: String, _variant: String) -> void:
	pass


static func record_ab_conversion(_exp_id: String, _variant: String) -> void:
	pass


static func flush(_force := false) -> bool:
	return false


static func has_pending() -> bool:
	return false


static func pending() -> Dictionary:
	return {}


static func reset() -> void:
	pass
