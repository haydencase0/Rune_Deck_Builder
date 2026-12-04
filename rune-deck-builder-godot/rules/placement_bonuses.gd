class_name PlacementBonuses
extends RefCounted

const SHIELD_AMOUNT := 15
const FAMILY_THRESHOLD := 3
const BONUS_SLOTS := {"body": [3, 5], "soul": [4], "mind": [1, 7], "generic": [2, 6]}

static func count_family(board: Array, family: String) -> int:
	var count := 0
	for rune in board:
		if RuneDefinitions.bonus_identity(rune).get("family", "") == family:
			count += 1
	return count

static func count_matching_slots(board: Array, family: String, slots: Array) -> int:
	var count := 0
	for slot in slots:
		if slot <= board.size() and RuneDefinitions.bonus_identity(board[slot - 1]).get("family", "") == family:
			count += 1
	return count

static func apply(player: int, slot_index: int, board: Array, resources: Array[Dictionary], log: EventLog) -> void:
	var family := str(RuneDefinitions.bonus_identity(board[slot_index]).get("family", ""))
	var slots: Array = BONUS_SLOTS.get(family, [])
	if slots.is_empty():
		return
	var own := resources[player]
	if count_family(board, family) == FAMILY_THRESHOLD:
		var reward := _grant_family_bonus(family, own)
		log.record("family_bonus", "Player %d completed the %s family bonus and %s." % [player + 1, family, reward], {"player": player, "family": family})

	# Only a placement in the pattern can complete it, in either slot order.
	if not slots.has(slot_index + 1) or count_matching_slots(board, family, slots) != slots.size():
		return
	var reward := _grant_slot_bonus(family, own, resources[1 - player])
	log.record("slot_bonus", "Player %d completed the %s slot bonus and %s." % [player + 1, family, reward], {"player": player, "family": family, "slots": slots})

static func _grant_family_bonus(family: String, own: Dictionary) -> String:
	match family:
		"body":
			BattleResources.gain_mana(own, 10)
			return "gained 10 mana"
		"soul":
			BattleResources.change_sanity(own, 8)
			return "gained 8 sanity"
		"mind":
			own["health"] += 7
			return "gained 7 life"
		"generic":
			own["shield"] = int(own.get("shield", 0)) + SHIELD_AMOUNT
			return "gained %d shield" % SHIELD_AMOUNT
	return ""

static func _grant_slot_bonus(family: String, own: Dictionary, opponent: Dictionary) -> String:
	match family:
		"body":
			BattleResources.change_sanity(own, 8)
			return "gained 8 sanity"
		"soul":
			var blocked := BattleResources.deal_damage(opponent, 10, "physical")
			if blocked > 0:
				return "dealt %d physical damage (%d blocked)" % [10 - blocked, blocked]
			return "dealt 10 physical damage"
		"mind":
			var stolen := clampi(int(opponent["mana"]), 0, 10)
			opponent["mana"] -= stolen
			BattleResources.gain_mana(own, stolen)
			return "stole %d mana from the opponent" % stolen
		"generic":
			own["health"] += 5
			BattleResources.gain_mana(own, 5)
			BattleResources.change_sanity(own, 4)
			return "gained 5 life, 5 mana, and 4 sanity"
	return ""
