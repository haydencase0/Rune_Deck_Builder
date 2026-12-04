class_name BattleResources
extends RefCounted

## Returns the damage prevented by the target's defenses.
static func deal_damage(target: Dictionary, amount: int, kind: String) -> int:
	var damage := int(mitigate_damage(target, amount, kind)["damage"])
	target["health"] = int(target.get("health", 0)) - damage
	target["life_lost"] = int(target.get("life_lost", 0)) + damage
	return amount - damage

static func gain_mana(resource: Dictionary, amount: int) -> void:
	var total := int(resource.get("mana", 0)) + amount
	resource["mana"] = mini(RuneDefinitions.RULES.mana_limit, total)
	var overflow := maxi(0, total - RuneDefinitions.RULES.mana_limit)
	if overflow > 0:
		resource["health"] = int(resource.get("health", 0)) - int(mitigate_damage(resource, overflow, "overflow")["damage"])

static func change_sanity(resource: Dictionary, amount: int) -> void:
	resource["sanity"] = clampi(int(resource.get("sanity", 0)) + amount, 0, RuneDefinitions.RULES.sanity_limit)

static func pay(resource: Dictionary, cost: Dictionary) -> void:
	resource["health"] = int(resource.get("health", 0)) - int(cost.get("health", 0))
	resource["mana"] = int(resource.get("mana", 0)) - int(cost.get("mana", 0))
	change_sanity(resource, -int(cost.get("sanity", 0)))

static func mitigate_damage(resource: Dictionary, amount: int, kind: String) -> Dictionary:
	if kind in ["psychic", "sanity_hit"] and int(resource.get("predict", 0)) > 0:
		resource["predict"] -= 1
		return {"damage": 0, "predict": amount}
	if int(resource.get("ward", 0)) > 0:
		resource["ward"] -= 1
		return {"damage": 0, "ward": amount}
	if kind in ["mana_hit", "sanity_hit"]:
		return {"damage": amount}
	var barrier := "frost_" + kind
	var frost_blocked := mini(amount, int(resource.get(barrier, 0)))
	if frost_blocked > 0:
		resource[barrier] -= frost_blocked
	var shield_blocked := _absorb_shield(resource, amount - frost_blocked)
	return {"damage": amount - frost_blocked - shield_blocked, "frost": frost_blocked, "shield": shield_blocked}

static func _absorb_shield(resource: Dictionary, amount: int) -> int:
	var shield := int(resource.get("shield", 0))
	var blocked := mini(shield, amount)
	if blocked > 0:
		resource["shield"] = shield - blocked
	return blocked
