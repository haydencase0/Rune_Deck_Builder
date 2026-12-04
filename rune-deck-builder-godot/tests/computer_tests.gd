class_name ComputerTests
extends RefCounted

static func run() -> Dictionary:
	var state := GameState.new(1842)
	state.start_match()
	var checks := {}
	checks["no moves outside placement"] = state.play_computer_turn() == 0 and not state.place_rune(0, 0, 0)
	state.confirm_reroll_phase()
	checks["waits for human"] = state.play_computer_turn() == 0 and not state.place_rune(1, 0, 0)
	var expected_computer_counts := [2, 2, 4, 4, 6, 6, 7]
	for index in range(RuneDefinitions.SLOT_COUNT):
		var chosen_rune: Dictionary = state.hands[0].slots[index].duplicate(true)
		var placed := state.place_rune(0, index, index)
		checks["human move %d" % index] = placed and state.placement.boards[0][index] == chosen_rune
		state.play_computer_turn()
		var computer_count := 0
		for rune in state.placement.boards[1]:
			if not rune.is_empty():
				computer_count += 1
		checks["computer batch %d" % index] = computer_count == expected_computer_counts[index]
		checks["hand counts %d" % index] = state.hands[0].hand_count() == 9 - index and state.hands[1].hand_count() == 10 - computer_count
		if index == 0:
			var first_rune: Dictionary = state.placement.boards[0][0].duplicate(true)
			checks["occupied slot rejected"] = not state.place_rune(0, 1, 0) and state.placement.boards[0][0] == first_rune
	checks["placement complete"] = state.placement.is_complete() and state.play_computer_turn() == 0
	var final_boards: Array = state.placement.boards.duplicate(true)
	var repeat := GameState.new(1842)
	repeat.start_match()
	repeat.confirm_reroll_phase()
	for index in range(RuneDefinitions.SLOT_COUNT):
		repeat.place_rune(0, index, index)
		repeat.play_computer_turn()
	checks["repeatable decisions"] = repeat.placement.boards == final_boards
	var result := state.resolve_round()
	checks["round resolves"] = state.phase == GameState.Phase.OUTCOME and result.has("winner") and state.hands[0].hand_count() == 10 and state.hands[1].hand_count() == 10
	checks["no moves after outcome"] = state.play_computer_turn() == 0 and not state.place_rune(0, 7, 0)
	var empty_hand := HandManager.new()
	checks["empty hand stops"] = state.computer.choose_placement(empty_hand, [{}, {}]).is_empty()
	checks["full board stops"] = state.computer.choose_placement(state.hands[1], final_boards[1]).is_empty()
	var blocked := GameState.new(7)
	blocked.start_match()
	blocked.confirm_reroll_phase()
	blocked.place_rune(0, 0, 0)
	blocked.hands[1].slots.clear()
	checks["no legal move stops turn"] = blocked.play_computer_turn() == 0
	_check_trained_strategies(checks)
	_check_damage_strategy(checks)
	var failures: Array[String] = []
	for check in checks:
		if not checks[check]:
			failures.append(check)
	return {
		"name": "computer_placement",
		"passed": failures.is_empty(),
		"details": "legal turns, repeatability, and all three trained placement strategies" if failures.is_empty() else ", ".join(failures)
	}

static func _check_trained_strategies(checks: Dictionary) -> void:
	var catalog := RuneDefinitions.catalog()
	var runes := ["mend", "study", "dodge", "drink", "dodge", "study", "mend", "inspire", "study", "balance"]
	for strategy in [ComputerPlayer.Strategy.SLOT_BONUSES, ComputerPlayer.Strategy.FAMILY_BONUSES]:
		var state := GameState.new()
		state.start_match()
		state.confirm_reroll_phase()
		checks["strategy %d loads its trained model" % strategy] = state.computer.set_strategy(strategy)
		for index in range(runes.size()):
			state.hands[0].slots[index] = catalog["study"].duplicate(true)
			state.hands[1].slots[index] = catalog[runes[index]].duplicate(true)
		for slot in range(RuneDefinitions.SLOT_COUNT):
			state.place_rune(0, slot, slot)
			state.play_computer_turn()
		checks["strategy %d completes legal battle placements" % strategy] = state.placement.is_complete()
		var board: Array = state.placement.boards[1]
		var bonuses := 0
		for family in PlacementBonuses.BONUS_SLOTS:
			if strategy == ComputerPlayer.Strategy.SLOT_BONUSES:
				var slots: Array = PlacementBonuses.BONUS_SLOTS[family]
				bonuses += int(PlacementBonuses.count_matching_slots(board, family, slots) == slots.size())
			else:
				bonuses += int(PlacementBonuses.count_family(board, family) >= PlacementBonuses.FAMILY_THRESHOLD)
		checks["strategy %d completes its target bonuses" % strategy] = bonuses == (4 if strategy == ComputerPlayer.Strategy.SLOT_BONUSES else 2)

static func _check_damage_strategy(checks: Dictionary) -> void:
	var catalog := RuneDefinitions.catalog()
	var runes := ["dodge", "inspire", "roar", "mend", "study", "blind", "boast", "vitalshot", "outwit", "ultimatum"]
	var state := GameState.new()
	state.start_match()
	state.confirm_reroll_phase()
	checks["damage strategy loads its trained model"] = state.computer.set_strategy(ComputerPlayer.Strategy.DAMAGE)
	for index in range(runes.size()):
		state.hands[0].slots[index] = catalog["study"].duplicate(true)
		state.hands[1].slots[index] = catalog[runes[index]].duplicate(true)
	for slot in range(RuneDefinitions.SLOT_COUNT):
		state.place_rune(0, slot, slot)
		state.play_computer_turn()
	checks["damage strategy completes legal battle placements"] = state.placement.is_complete()
	state.resolve_round()
	checks["damage strategy deals damage with attacks available beyond the first seven runes"] = state.resources[0]["life_lost"] >= 36
