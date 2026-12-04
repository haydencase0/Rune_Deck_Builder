class_name PlacementBonusTests
extends RefCounted

static func run() -> Dictionary:
	var checks := {}
	_check_body_and_generic(checks)
	_check_soul_and_mind(checks)
	_check_shield_damage(checks)
	var failures: Array[String] = []
	for check in checks:
		if not checks[check]:
			failures.append(check)
	return {
		"name": "placement_bonuses",
		"passed": failures.is_empty(),
		"details": "all eight bonuses, placement timing, both players, and shield damage" if failures.is_empty() else ", ".join(failures)
	}

static func _check_body_and_generic(checks: Dictionary) -> void:
	var state := _new_state(
		["dodge", "dodge", "dodge", "balance", "dodge", "dodge", "dodge"],
		["bite", "bite", "bite", "balance", "bite", "bite", "bite"]
	)
	var own := state.resources[0]
	var opponent := state.resources[1]
	# Place slot 5 before slot 3 so the pair works in either order.
	checks["body first placement"] = state.place_rune(0, 4, 4)
	checks["placement out of turn gives no bonus"] = not state.place_rune(0, 2, 2) and own["sanity"] == 50
	checks["two generic runes give no shield"] = state.play_computer_turn() == 2 and opponent["shield"] == 0
	checks["two body runes give no mana"] = state.place_rune(0, 1, 1) and own["mana"] == 0
	checks["third body and slot pair stack"] = state.place_rune(0, 2, 2) and own["mana"] == 10 and own["sanity"] == 58
	checks["computer gets generic shield and soul hit"] = state.play_computer_turn() == 2 and opponent["shield"] == 15 and own["health"] == 90 and own["life_lost"] == 10
	checks["shield blocks soul slot damage"] = state.place_rune(0, 3, 3) and opponent["shield"] == 5 and opponent["health"] == 100 and opponent["life_lost"] == 0
	checks["fourth body placement"] = state.place_rune(0, 0, 0)
	checks["generic slot pair grants all three resources"] = state.play_computer_turn() == 2 and opponent["health"] == 105 and opponent["mana"] == 5 and opponent["sanity"] == 54
	checks["six of a family grant one bonus"] = state.place_rune(0, 5, 5) and state.place_rune(0, 6, 6) and state.play_computer_turn() == 1 and own["mana"] == 10 and own["sanity"] == 58 and opponent["shield"] == 5
	var messages := "\n".join(state.event_log.messages())
	checks["bonuses and blocked slot damage logged"] = messages.contains("body family bonus") and messages.contains("body slot bonus") and messages.contains("10 blocked")
	checks["unused shield carries over"] = state.resolve_round().get("result") == "continue" and state.start_next_round() and opponent["shield"] == 5
	state.confirm_reroll_phase()
	var mana_before := int(own["mana"])
	for index in range(3):
		state.hands[0].slots[index] = RuneDefinitions.catalog()["dodge"]
		state.place_rune(0, index, index)
		state.play_computer_turn()
	checks["family bonus can trigger again next round"] = own["mana"] == mana_before + 10

static func _check_soul_and_mind(checks: Dictionary) -> void:
	for starting_mana in [4, 14]:
		var state := _new_state(
			["mend", "balance", "mend", "balance", "dodge", "balance", "mend"],
			["dodge", "balance", "mend", "dodge", "balance", "mend", "study"]
		)
		var own := state.resources[0]
		var opponent := state.resources[1]
		own["sanity"] = 96
		opponent["mana"] = starting_mana
		for index in range(RuneDefinitions.SLOT_COUNT):
			state.place_rune(0, index, index)
			if index == 3:
				checks["soul slot 4 is immediate at %d mana" % starting_mana] = opponent["health"] == 90 and opponent["life_lost"] == 10 and own["sanity"] == 96
			if index == 5:
				checks["third soul rune caps sanity at %d mana" % starting_mana] = own["sanity"] == 100 and own["health"] == 100 and own["mana"] == 0 and opponent["mana"] == starting_mana
			if index == 6:
				var stolen := mini(starting_mana, 10)
				checks["mind family and mana steal at %d mana" % starting_mana] = own["health"] == 107 and own["mana"] == stolen and opponent["mana"] == starting_mana - stolen
			state.play_computer_turn()

static func _check_shield_damage(checks: Dictionary) -> void:
	var state := GameState.new()
	var catalog := RuneDefinitions.catalog()
	var own := state.resources[0]
	var opponent := state.resources[1]
	own["shield"] = 15
	opponent["shield"] = 15
	var boards := [[catalog["vitalshot"]], [{}]]
	var step := {"slot": 0, "direction": 1}
	state.sequence_resolver.resolve_step(step, 1, boards, state.resources, state.event_log, {})
	checks["shield absorbs a whole hit but rune costs still apply"] = opponent["shield"] == 6 and opponent["health"] == 100 and opponent["life_lost"] == 0 and own["health"] == 93 and own["shield"] == 15
	state.sequence_resolver.resolve_step(step, 2, boards, state.resources, state.event_log, {})
	checks["partial shield records only damage taken"] = opponent["shield"] == 0 and opponent["health"] == 97 and opponent["life_lost"] == 3
	own["mana"] = 97
	boards[0][0] = catalog["drink"]
	state.sequence_resolver.resolve_step(step, 3, boards, state.resources, state.event_log, {})
	checks["shield absorbs mana overflow damage"] = own["mana"] == 100 and own["health"] == 86 and own["shield"] == 8

static func _new_state(player_runes: Array, computer_runes: Array) -> GameState:
	var state := GameState.new()
	state.start_match()
	var catalog := RuneDefinitions.catalog()
	for index in range(RuneDefinitions.SLOT_COUNT):
		state.hands[0].slots[index] = catalog[player_runes[index]].duplicate(true)
		state.hands[1].slots[index] = catalog[computer_runes[index]].duplicate(true)
	state.confirm_reroll_phase()
	return state
