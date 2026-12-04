class_name RuneEffects
extends RefCounted

const NUMERIC := [
	"health", "mana", "sanity", "enemy_health", "enemy_mana", "enemy_sanity",
	"physical", "psychic", "magic", "direct", "steal_sanity", "frost_physical", "frost_psychic",
	"frost_mana", "ward", "predict", "burn", "draw", "mana_hit", "sanity_hit"
]

static func plan(rune: Dictionary, player: int, slot: int, boards: Array, resources: Array[Dictionary], round_rules: RuneRound, trail: Array = []) -> Dictionary:
	var key := RuneDefinitions.key(rune)
	if trail.has(key):
		return {}
	if trail.size() > 0 and RuneDefinitions.FINISHERS.has(key):
		return {}
	var opponent := 1 - player
	var mirrored: Dictionary = boards[opponent][slot]
	match key:
		"boast": return {"mana": 5}
		"drink": return {"mana": 10}
		"inspire", "study": return {"sanity": 4}
		"roar": return {"enemy_mana": -5, "enemy_sanity": -2}
		"triplestrike": return {"physical": 5 if _count_key(boards[player], key) >= 3 else 3}
		"oddstrike":
			if slot in [0, 2, 4]:
				return {"physical": mini(11, 1 + 2 * round_rules.odd_strikes[player]), "odd_strike": true}
			return {}
		"riposte":
			return {"reflect": bool(rune.get("riposte_ready", true)) and rune.get("riposte_body", mirrored.get("family", "") == "body")}
		"dodge": return {"dodge": true}
		"vitalshot": return {"physical": 9}
		"ultimatum":
			return {"physical": 13 if _count_key(boards[0], key) + _count_key(boards[1], key) == 1 else 3}
		"bloodlet":
			return {"health": 5} if resources[opponent].get("bleeding", false) else {"bleed": true}
		"breakthemirror": return {"physical": 25, "break": true}
		"balance": return {"health": 7, "sanity": 4}
		"siphon": return {"direct": 5, "enemy_sanity": -2}
		"frostshield": return {"frost_physical": 5, "frost_psychic": 4, "frost_mana": 10}
		"cancel": return {"cancel": true}
		"swap": return {"swap": not mirrored.is_empty()}
		"ward": return {"ward": 1}
		"burn": return {"burn": 1}
		"chainlightning":
			var counts := {}
			for card in boards[opponent]:
				var family := str(RuneDefinitions.bonus_identity(card).get("family", ""))
				if not family.is_empty():
					counts[family] = int(counts.get(family, 0)) + 1
			var largest := 0
			for count in counts.values():
				largest = maxi(largest, count)
			return {"magic": 2 * largest * counts.values().count(largest)}
		"omnipotence": return {"mana": 25, "omnipotent": true}
		"mend", "bandage": return {"health": 7}
		"outwit": return {"psychic": 5, "enemy_mana": -5}
		"calculatedstrike":
			match mirrored.get("family", ""):
				"body": return {"physical": 3}
				"soul": return {"enemy_mana": -5}
				"mind": return {"steal_sanity": 4}
		"echo": return round_rules.previous_effects[player].duplicate(true)
		"traumatize": return {"steal_sanity": round_rules.last_damage[player]}
		"investigate": return {"draw": 1}
		"predict": return {"predict": 1}
		"negate": return {"negate": true}
		"mastermind":
			var stat := _mastermind_stat(player, resources, round_rules)
			var own := int(resources[player].get(stat, 0)) + (25 if stat == "sanity" else 0)
			if stat == "sanity":
				own = mini(RuneDefinitions.RULES.sanity_limit, own)
			var amount := maxi(0, own - int(resources[opponent].get(stat, 0)))
			return {"sanity": 25, {"health": "physical", "mana": "mana_hit", "sanity": "sanity_hit"}[stat]: amount}
		"bite": return {"physical": 1, "health": 1}
		"ponder": return {"mana": 5}
		"poison": return {"enemy_mana": -10}
		"blind": return {"enemy_sanity": -2}
		"mirror":
			return _scaled(plan(mirrored, player, slot, boards, resources, round_rules, trail + [key]), 3)
		"blindstrike":
			var candidates: Array[Dictionary] = []
			for card in boards[player]:
				if not card.is_empty() and RuneDefinitions.key(card) != key and not RuneDefinitions.FINISHERS.has(RuneDefinitions.key(card)):
					candidates.append(card)
			if candidates.is_empty():
				return {}
			var replica := candidates[round_rules.rng.randi_range(0, candidates.size() - 1)]
			var copied := plan(replica, player, slot, boards, resources, round_rules, trail + [key])
			if replica["family"] == "soul":
				copied["mana"] = int(copied.get("mana", 0)) + 5
			if replica["family"] == "mind":
				copied["sanity"] = int(copied.get("sanity", 0)) + 2
			copied["replica"] = replica
			return copied
		"imitate":
			var targets := imitation_targets(player, boards, resources, rune)
			if targets.is_empty():
				return {"unavailable": true}
			var choice: int = round_rules.choices.get(player, targets[0])
			var replica: Dictionary = boards[opponent][choice if targets.has(choice) else targets[0]]
			var copied := plan(replica, player, slot, boards, resources, round_rules, trail + [key])
			copied["replica"] = replica
			copied["extra_cost"] = replica["cost"]
			return copied
	return {}

static func imitation_targets(player: int, boards: Array, resources: Array[Dictionary], rune: Dictionary) -> Array[int]:
	var targets: Array[int] = []
	for slot in range(boards[1 - player].size()):
		var candidate: Dictionary = boards[1 - player][slot]
		var key := RuneDefinitions.key(candidate)
		if not candidate.is_empty() and key != "imitate" and not RuneDefinitions.FINISHERS.has(key):
			if RuneDefinitions.can_pay(resources[player], {"cost": combined_cost(rune, candidate["cost"])}):
				targets.append(slot)
	return targets

static func combined_cost(rune: Dictionary, extra: Dictionary) -> Dictionary:
	var basic: Dictionary = rune.get("cost", {})
	var total := {}
	for resource in ["health", "mana", "sanity"]:
		total[resource] = int(basic.get(resource, 0)) + int(extra.get(resource, 0))
	return total

static func repeatable(effect: Dictionary) -> Dictionary:
	var result := effect.duplicate(true)
	for key in ["replica", "extra_cost", "unavailable", "break", "omnipotent", "odd_strike"]:
		result.erase(key)
	return result

static func _scaled(effect: Dictionary, multiplier: int) -> Dictionary:
	var result := repeatable(effect)
	for key in NUMERIC:
		if result.has(key):
			result[key] *= multiplier
	return result

static func _count_key(board: Array, key: String) -> int:
	var count := 0
	for rune in board:
		if RuneDefinitions.key(RuneDefinitions.bonus_identity(rune)) == key:
			count += 1
	return count

static func _mastermind_stat(player: int, resources: Array[Dictionary], round_rules: RuneRound) -> String:
	var choice: String = round_rules.choices.get(player, "")
	if choice in ["health", "mana", "sanity"]:
		return choice
	var best := "health"
	var largest := -INF
	for stat in ["health", "mana", "sanity"]:
		var own := int(resources[player].get(stat, 0))
		if stat == "sanity":
			own = mini(RuneDefinitions.RULES.sanity_limit, own + 25)
		var gap := own - int(resources[1 - player].get(stat, 0))
		if gap > largest:
			largest = gap
			best = stat
	return best
