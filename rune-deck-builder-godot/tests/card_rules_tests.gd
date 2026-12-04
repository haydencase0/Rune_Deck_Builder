class_name CardRulesTests
extends RefCounted

static func run() -> Dictionary:
	var checks := {}
	_check_placement(checks)
	_check_lie(checks)
	_check_damage(checks)
	_check_odd_strike(checks)
	_check_replicas(checks)
	_check_finishers(checks)
	var failures: Array[String] = []
	for check in checks:
		if not checks[check]:
			failures.append(check)
	return {
		"name": "card_list_rules", "passed": failures.is_empty(),
		"details": "placement, defenses, copies, lasting effects, and finishers" if failures.is_empty() else ", ".join(failures)
	}

static func _check_placement(checks: Dictionary) -> void:
	var state := _match(["constrain", "scry", "lie", "counsel", "boast", "drink", "bite"],
		["vitalshot", "ponder", "study", "ponder", "study", "ponder", "study"])
	state.resources[0]["mana"] = 35
	checks["Constrain places and pays before requiring a choice"] = (
		state.place_rune(0, 0, 0) and state.resources[0]["mana"] == 20
		and state.constrain_options(0) == {"body": "Body", "mind": "Mind", "soul": "Soul"}
		and state.play_computer_turn() == 0
	)
	checks["only the caster can pick Body, Mind, or Soul"] = (
		not state.choose_constrain_family(1, "mind") and not state.choose_constrain_family(0, "generic")
		and state.choose_constrain_family(0, "mind") and state.can_place_rune(1, 0, 0)
	)
	state.play_computer_turn()
	checks["the computer can place an off-family rune and only its next placement is constrained"] = (
		RuneDefinitions.key(state.placement.boards[1][0]) == "vitalshot"
		and state.placement.boards[1][0].get("constrained_to") == "mind"
		and not state.placement.boards[1][1].has("constrained_to")
		and state.round_rules.constrained_families[1].is_empty()
	)
	state.place_rune(0, 1, 1)
	state.place_rune(0, 2, 2)
	checks["Scry reveals and Lie prepares a disguise"] = state.round_rules.revealed[0] and state.round_rules.disguise_next[0]
	state.play_computer_turn()
	state.place_rune(0, 3, 3)
	checks["disguised Counsel still fires on placement"] = state.placement.boards[0][3].has("disguise") and state.resources[0]["mana"] == 20
	var starting_health := int(state.resources[0]["health"])
	state.place_rune(0, 4, 4)
	checks["Boast pays health and gives mana on placement"] = state.resources[0]["health"] == starting_health - 1 and state.resources[0]["mana"] == 25
	state.play_computer_turn()
	state.place_rune(0, 5, 5)
	state.place_rune(0, 6, 6)
	state.play_computer_turn()
	checks["Drink gives mana immediately"] = state.resources[0]["mana"] == 35
	state.begin_resolution()
	var before_first_pair := state.resources.duplicate(true)
	var first_pair := state.resolve_next_activation()
	checks["off-family rune pays no cost and has no effect"] = (
		first_pair["effects"][1]["fizzled"] and state.resources == before_first_pair
	)
	var last_pair := {}
	while state.has_pending_activations():
		last_pair = state.resolve_next_activation()
	checks["off-family rune still fizzles on return"] = last_pair["effects"][1]["fizzled"]

	for key in ["dodge", "bite", "counsel"]:
		state = _match(["study", key, "study", "study", "bandage", "poison", "blind"],
			["constrain", "ponder", "study", "bite", "bandage", "poison", "blind"])
		state.resources[1]["mana"] = 15
		state.place_rune(0, 0, 0)
		state.play_computer_turn()
		var before_placement := state.resources[0].duplicate(true)
		checks["computer reveals Body or Generic before %s placement" % key] = (
			state.round_rules.constrained_families[0] == "body" and state.resources[1]["mana"] == 0
			and "\n".join(state.event_log.messages()).contains("Player 1's next rune fizzles unless it is Body or Generic.")
		)
		checks["player may choose %s under Constrain" % key] = state.place_rune(0, 1, 1)
		checks["Constrain outcome for %s" % key] = (
			state.placement.boards[0][1].has("constrained_to") == (key == "counsel")
			and state.resources[0] == before_placement and state.round_rules.constrained_families[0].is_empty()
		)

	state = _match(["vitalshot", "ponder", "study", "bite", "bandage", "poison", "blind"],
		["riposte", "ponder", "study", "bite", "bandage", "poison", "blind"])
	checks["Riposte placed before opponent"] = state.place_rune(1, 0, 0) and state.placement.current_player() == 0
	for slot in range(RuneDefinitions.SLOT_COUNT):
		state.place_rune(0, slot, slot)
		state.play_computer_turn()
	checks["Riposte uses one scheduled placement"] = state.placement.is_complete() and state.hands[1].hand_count() == 3
	for resource in state.resources:
		resource["shield"] = 0
	var before := state.resources.duplicate(true)
	state.begin_resolution()
	var event := state.resolve_next_activation()
	checks["Riposte reflects the opposing Body hit"] = (
		state.resources[0]["health"] == before[0]["health"] - 16 and state.resources[1]["health"] == before[1]["health"] - 3
		and event["effects"][1]["message"].contains("Reflected")
	)

static func _check_lie(checks: Dictionary) -> void:
	var last_lie := ["study", "study", "study", "study", "study", "study", "lie"]
	var state := _match(last_lie, last_lie)
	for slot in range(RuneDefinitions.SLOT_COUNT):
		state.place_rune(0, slot, slot)
		state.play_computer_turn()
	var outcome := state.resolve_round()
	checks["slot 7 Lie survives resolution for both players"] = (
		outcome["result"] == "continue" and state.round_rules.disguise_next == [true, true]
	)
	checks["both pending disguises carry into the next round"] = (
		state.start_next_round() and state.round_rules.disguise_next == [true, true]
	)
	state.confirm_reroll_phase()
	var catalog := RuneDefinitions.catalog()
	for player in range(2):
		for slot in range(RuneDefinitions.SLOT_COUNT):
			state.hands[player].slots[slot] = catalog["vitalshot" if slot == 0 else "study"].duplicate(true)
	checks["rejected moves leave Lie ready"] = not state.place_rune(0, -1, 0) and state.round_rules.disguise_next == [true, true]
	state.place_rune(0, 0, 0)
	var actual: Dictionary = state.board_for_viewer(0, 0)[0]
	var decoy: Dictionary = state.board_for_viewer(0, 1)[0]
	checks["first placement keeps its rune and shows a different catalog rune to the enemy"] = (
		RuneDefinitions.key(actual) == "vitalshot" and decoy == actual.get("disguise")
		and catalog.has(RuneDefinitions.key(decoy)) and RuneDefinitions.key(decoy) != "vitalshot"
		and state.placement_context(1)["enemy_board"][0] == decoy
	)
	checks["placement log shows the decoy"] = state.event_log.messages()[-1].contains(RuneDefinitions.display_name(decoy))
	state.play_computer_turn()
	checks["each player's disguise affects only their first placement"] = (
		state.round_rules.disguise_next == [false, false] and state.placement.boards[1][0].has("disguise")
		and not state.placement.boards[1][1].has("disguise")
	)
	for slot in range(1, RuneDefinitions.SLOT_COUNT):
		state.place_rune(0, slot, slot)
		state.play_computer_turn()
	for resource in state.resources:
		resource["shield"] = 0
	checks["resolution reveals the actual runes on both sides"] = (
		state.begin_resolution() and RuneDefinitions.key(state.board_for_viewer(0, 1)[0]) == "vitalshot"
		and RuneDefinitions.key(state.board_for_viewer(1, 0)[0]) == "vitalshot"
	)
	state.resolve_next_activation()
	checks["real runes deal damage through their decoys"] = state.resources[0]["life_lost"] == 9 and state.resources[1]["life_lost"] == 9

static func _check_damage(checks: Dictionary) -> void:
	var triple := _resolve(["triplestrike", "triplestrike", "triplestrike"], [])
	checks["three Triple Strikes each deal 5"] = triple["resources"][1]["health"] == 70
	var frost := _resolve(["frostshield"], ["vitalshot"], 6, true)
	checks["Frost Shield absorbs physical damage and rewards a hit"] = (
		frost["resources"][0]["health"] == 96 and frost["resources"][0]["mana"] == 11
		and frost["resources"][0]["frost_psychic"] == 4
	)
	var ward := _resolve(["ward"], ["siphon"], 80, true)
	checks["Ward absorbs a hit"] = ward["resources"][0]["health"] == 100 and ward["resources"][0]["ward"] == 0
	var predict := _resolve(["predict"], ["outwit"], 80, true)
	checks["Predict blocks psychic damage and preserves mana drain"] = predict["resources"][0]["health"] == 100 and predict["resources"][0]["mana"] == 75
	var negate := _resolve(["negate"], ["mend"], 80, true)
	checks["Negate turns healing into health loss"] = negate["resources"][1]["health"] == 93
	negate = _resolve(["negate"], ["vitalshot"], 80, true)
	checks["Negate turns opposing damage into healing"] = negate["resources"][0]["health"] == 109
	var chain := _resolve(["chainlightning"], ["dodge", "roar", "bandage", "study"], 80, true)
	checks["Chain Lightning combines all tied largest families"] = chain["resources"][1]["health"] == 89
	var burn := _resolve(["burn"], ["study", "study"])
	checks["Burn follows opposing triggers"] = burn["resources"][1]["health"] == 95
	var calculated := _resolve(["calculatedstrike", "calculatedstrike", "calculatedstrike"], ["roar", "cancel", "mend"])
	checks["Calculated Strike deals damage against Body and steals sanity from Mind"] = (
		calculated["resources"][1]["sanity"] == 41 and calculated["resources"][1]["health"] == 105
	)
	calculated = _resolve(["calculatedstrike"], ["balance"], 80, true)
	checks["Calculated Strike drains mana against Soul"] = calculated["resources"][1]["mana"] == 65
	var trauma := _resolve(["study", "traumatize"], ["vitalshot"], 80)
	checks["Traumatize steals the last hit's size"] = trauma["resources"][1]["sanity"] == 32

static func _check_odd_strike(checks: Dictionary) -> void:
	var odd_board := ["oddstrike", "", "oddstrike", "", "oddstrike"]
	var boards := _boards(odd_board, [])
	var resources := _resources(80)
	var resolver := SequenceResolver.new()
	var round_rules := RuneRound.new()
	var log := EventLog.new()
	var paid := {}
	var damage: Array[int] = []
	for step in resolver.resolution_route():
		var before := int(resources[1]["health"])
		resolver.resolve_step(step, damage.size() + 1, boards, resources, log, paid, round_rules)
		damage.append(before - int(resources[1]["health"]))
	checks["Odd Strike deals 1, 3, 5, 7, 9, and 11 damage across both passes"] = (
		damage == [1, 0, 3, 0, 5, 0, 0, 0, 0, 7, 0, 9, 0, 11]
	)
	checks["each Odd Strike pays 3 health once"] = resources[0]["health"] == 91

	var blocked := _resolve(["oddstrike", "oddstrike", "oddstrike", "", "", "", "oddstrike"], ["cancel"])
	checks["cancelled and off-slot Odd Strikes add no damage or progress"] = blocked["resources"][1]["health"] == 96
	var mirrored := _resolve(["oddstrike"], ["oddstrike"])
	checks["Odd Strike progress is tracked separately per board"] = (
		mirrored["resources"][0]["health"] == 93 and mirrored["resources"][1]["health"] == 93
	)

static func _check_replicas(checks: Dictionary) -> void:
	var mirror := _resolve(["mirror"], ["bite"], 80, true)
	checks["Mirror triples both halves of Bite"] = mirror["resources"][0]["health"] == 98 and mirror["resources"][1]["health"] == 98
	var echo := _resolve(["ponder", "echo"], [], 0)
	checks["Echo repeats the last effect without repeating its cost"] = echo["resources"][0]["mana"] == 20 and echo["resources"][0]["sanity"] == 48
	var blind := _resolve(["blindstrike", "balance"], [], 80, true)
	checks["Blind Strike becomes and triggers its board replica"] = (
		RuneDefinitions.key(blind["boards"][0][0]) == "balance" and blind["resources"][0]["health"] == 100
		and blind["resources"][0]["mana"] == 85 and blind["resources"][0]["sanity"] == 54
	)
	var imitate := _resolve(["imitate"], ["bandage", "vitalshot"], 80, true, 1)
	checks["Imitate uses the chosen target and pays both costs"] = (
		RuneDefinitions.key(imitate["boards"][0][0]) == "vitalshot" and imitate["resources"][0]["health"] == 93
		and imitate["resources"][0]["sanity"] == 44 and imitate["resources"][1]["health"] == 98
	)
	var imitating_board: Array = imitate["boards"][0]
	checks["Imitate keeps its family and slot bonus counts"] = (
		PlacementBonuses.count_family(imitating_board, "mind") == 1
		and PlacementBonuses.count_family(imitating_board, "body") == 0
		and PlacementBonuses.count_matching_slots(imitating_board, "mind", [1, 7]) == 1
	)
	var triple := _resolve(["imitate", "triplestrike", "triplestrike"], ["triplestrike"])
	checks["a replica cannot supply a third Triple Strike"] = triple["resources"][1]["health"] == 79
	var swapped := _resolve(["swap"], ["vitalshot"])
	checks["Swap moves the original cost record with each card"] = (
		swapped["resources"][0]["mana"] == 70 and swapped["resources"][1]["mana"] == 80
		and swapped["resources"][0]["health"] == 91 and swapped["resources"][1]["health"] == 84
	)

static func _check_finishers(checks: Dictionary) -> void:
	var state := _match(["dodge", "dodge", "dodge", "study", "bandage", "investigate", "breakthemirror"],
		["bite", "study", "bandage", "study", "bite", "study", "bandage"])
	checks["finisher requires slot 7 and three other matching runes"] = (
		not state.can_place_rune(0, 6, 0) and not state.can_place_rune(0, 6, 6)
	)
	for slot in range(RuneDefinitions.SLOT_COUNT):
		state.place_rune(0, slot, slot)
		state.play_computer_turn()
	var outcome := state.resolve_round()
	checks["Break the Mirror stops both return passes and is spent"] = (
		state.resolution_index == 7 and state.round_rules.skip_return and state.decks[0].discard_pile.size() == 6
	)
	checks["Investigate adds a card at the next round start"] = outcome["result"] == "continue" and state.start_next_round() and state.hands[0].hand_count() == 11

	var catalog := RuneDefinitions.catalog()
	for finisher in RuneDefinitions.FINISHERS:
		var rune: Dictionary = catalog[finisher]
		var family: String = rune["family"]
		var board := [{"family": family}, {"family": family}, {}, {}, {}, {}, {}]
		checks["%s requires a third %s rune" % [finisher, family]] = not RuneDefinitions.can_place(rune, board, 6)
		board[2] = {"family": family}
		checks["%s unlocks with three other matching runes" % finisher] = RuneDefinitions.can_place(rune, board, 6)
		checks["%s is locked outside slot 7 or after use" % finisher] = (
			not RuneDefinitions.can_place(rune, board, 5)
			and not RuneDefinitions.can_place(rune, board, 6, {finisher: true})
		)
	var resolver := SequenceResolver.new()
	var boards := _boards(["dodge", "roar", "balance", "balance", "bandage", "study", "omnipotence"],
		["dodge", "roar", "balance", "balance", "bandage", "", ""])
	boards[0][5] = catalog["chainlightning"]
	var round_rules := RuneRound.new()
	var resources := _resources(50)
	var paid := {}
	resolver.resolve_step({"slot": 6, "direction": 1}, 7, boards, resources, EventLog.new(), paid, round_rules)
	resolver.resolve_step({"slot": 5, "direction": -1}, 9, boards, resources, EventLog.new(), paid, round_rules)
	checks["Omnipotence gains mana and doubles magic"] = resources[0]["mana"] == 50 and resources[1]["health"] == 84
	var mastermind := _resolve(["", "", "", "", "", "", "mastermind"], [], 80, true, "sanity", 6)
	checks["Mastermind gains sanity before calculating the chosen difference"] = (
		mastermind["resources"][0]["sanity"] == 75 and mastermind["resources"][1]["sanity"] == 25
	)
	state = _match(["bloodlet", "study", "bandage", "study", "bandage", "study", "bandage"],
		["study", "blind", "study", "ponder", "study", "blind", "study"])
	for slot in range(RuneDefinitions.SLOT_COUNT):
		state.place_rune(0, slot, slot)
		state.play_computer_turn()
	state.resolve_round()
	checks["Bloodlet marks a permanent bleed and ticks at round end"] = state.resources[1].get("bleeding", false) and state.resources[1]["life_lost"] == 7
	checks["bleeding persists into the next round"] = state.start_next_round() and state.resources[1].get("bleeding", false)

static func _match(left: Array, right: Array) -> GameState:
	var state := GameState.new()
	state.start_match()
	state.confirm_reroll_phase()
	var boards := _boards(left, right)
	for player in range(2):
		for slot in range(RuneDefinitions.SLOT_COUNT):
			state.hands[player].slots[slot] = boards[player][slot]
	return state

static func _resolve(left: Array, right: Array, mana: int = 80, one_step: bool = false, choice: Variant = null, slot: int = 0) -> Dictionary:
	var boards := _boards(left, right)
	var resources := _resources(mana)
	var resolver := SequenceResolver.new()
	if one_step:
		var round_rules := RuneRound.new()
		if choice != null:
			round_rules.choices[0] = choice
		resolver.resolve_step({"slot": slot, "direction": 1}, 1, boards, resources, EventLog.new(), {}, round_rules)
	else:
		resolver.resolve(boards, resources, EventLog.new())
	return {"boards": boards, "resources": resources}

static func _boards(left: Array, right: Array) -> Array:
	var catalog := RuneDefinitions.catalog()
	var boards := [[], []]
	for keys in [left, right]:
		var player := 0 if boards[0].is_empty() else 1
		for slot in range(RuneDefinitions.SLOT_COUNT):
			boards[player].append(catalog.get(keys[slot], {}).duplicate(true) if slot < keys.size() else {})
	return boards

static func _resources(mana: int) -> Array[Dictionary]:
	return [
		{"health": 100, "mana": mana, "sanity": 50, "life_lost": 0},
		{"health": 100, "mana": mana, "sanity": 50, "life_lost": 0}
	]
