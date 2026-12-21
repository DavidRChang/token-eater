class_name AbTest
extends RefCounted
## Open-source edition: no experiments. Everyone sees variant "A"; nothing is bucketed, recorded or sent.

const EXP_WISHLIST_CTA := "exp_wishlist_cta"
const EXPERIMENTS := {EXP_WISHLIST_CTA: ["A"]}


static func bucket(_user_key: String, _exp_id: String, variants: Array = ["A"]) -> String:
	return String(variants[0]) if not variants.is_empty() else "A"


static func variants(exp_id: String) -> Array:
	return EXPERIMENTS.get(exp_id, ["A"])


static func has_variant(exp_id: String, variant: String) -> bool:
	return variant in variants(exp_id)


static func user_key(_steam = null, _seed := "") -> String:
	return "local"


static func variant(_exp_id: String, _key: String, _forced := {}) -> String:
	return "A"
