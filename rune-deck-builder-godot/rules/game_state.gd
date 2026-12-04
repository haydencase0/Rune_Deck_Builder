class_name GameState
extends RefCounted

enum Phase { REROLL, PLACE, RESOLVE, OUTCOME }

const CONSTRAIN_FAMILIES := {"body": "Body", "mind": "Mind", "soul": "Soul"}

var match_seed := 1842
var round_number := 0
var phase: int = Phase.REROLL
var decks: Array[DeckManager] = []
var hands: Array[HandManager] = []
var resources: Array[Dictionary] = []
var placement := PlacementController.new()
var computer := ComputerPlayer.new()
var event_log := EventLog.new()
var last_result: Dictionary = {}
var resolution_route: Array[Dictionary] = []
var resolution_index := 0
var sequence_resolver := SequenceResolver.new()
var round_rules := RuneRound.new()
var _used_finishers: Array[Dictionary] = [{}, {}]
var _paid_rune_slots := {}
var _placed_boards: Array = []

func _init(seed_value: int = 1842) -> void:
	match_seed = seed_value
	decks = [DeckManager.new(match_seed), DeckManager.new(match_seed + 1)]
	hands = [HandManager.new(), HandManager.new()]
	resources = [_new_resources(), _new_resources()]

func start_match() -> void:
	round_number = 1
	_used_finishers = [{}, {}]
	event_log.clear()
	_prepare_round()
	event_log.record("match", "Match started with seed %d." % match_seed)

func start_next_round() -> bool:
	if phase != Phase.OUTCOME or last_result.get("result", "") != "continue":
		return false
	var pending_disguises := round_rules.disguise_next
	round_number += 1
	_prepare_round()
	round_rules.disguise_next = pending_disguises
	return true

func _prepare_round() -> void:
	var extra_draws := round_rules.extra_draws
	var last_damage := round_rules.last_damage
	round_rules = RuneRound.new(match_seed + round_number)
	round_rules.last_damage = last_damage
	placement.reset()
	last_result = {}
	resolution_route.clear()
	resolution_index = 0
	_paid_rune_slots.clear()
	_placed_boards.clear()
	for player_index in range(2):
		hands[player_index].start_round(decks[player_index], event_log, extra_draws[player_index])
	phase = Phase.REROLL
	event_log.record("round", "Round %d started. Select runes to reroll." % round_number)

func confirm_reroll_phase() -> void:
	if phase != Phase.REROLL:
		return
	for player_index in range(2):
		hands[player_index].resolve_reroll(decks[player_index], event_log)
	placement.start_round()
	phase = Phase.PLACE
	event_log.record("phase", "Placement phase started.")

func can_place_rune(player: int, hand_index: int, slot: int) -> bool:
	return placement_issue(player, hand_index, slot).is_empty()

func placement_issue(player: int, hand_index: int, slot: int) -> String:
	if phase != Phase.PLACE or placement.is_complete() or player not in [0, 1]:
		return "Placement is unavailable."
	if round_rules.pending_constrain != -1:
		return "Choose a rune family for Constrain first."
	if slot < 0 or slot >= RuneDefinitions.SLOT_COUNT or not placement.boards[player][slot].is_empty():
		return "This board slot is unavailable."
	if hand_index < 0 or hand_index >= hands[player].slots.size():
		return "This hand slot is unavailable."
	var rune := hands[player].slots[hand_index]
	if player != placement.current_player() and (
		RuneDefinitions.key(rune) != "riposte" or slot != placement.next_slot(1 - player)
	):
		return "Wait for your placement turn."
	return RuneDefinitions.placement_issue(rune, placement.boards[player], slot, _used_finishers[player])

func place_rune(player: int, hand_index: int, slot: int) -> bool:
	if not can_place_rune(player, hand_index, slot):
		return false
	var interrupt := player != placement.current_player()
	var disguise := {}
	if round_rules.disguise_next[player]:
		var decoys := RuneDefinitions.catalog()
		decoys.erase(RuneDefinitions.key(hands[player].slots[hand_index]))
		var choices := decoys.values()
		disguise = choices[round_rules.rng.randi_range(0, choices.size() - 1)]
	if not placement.place_rune(player, hand_index, slot, hands, event_log, interrupt, disguise):
		return false
	var rune: Dictionary = placement.boards[player][slot]
	var key := RuneDefinitions.key(rune)
	var constrained_family := round_rules.constrained_families[player]
	round_rules.constrained_families[player] = ""
	round_rules.disguise_next[player] = false
	if key == "riposte":
		rune["riposte_ready"] = placement.boards[1 - player][slot].is_empty()
	var opposite: Dictionary = placement.boards[1 - player][slot]
	if RuneDefinitions.key(opposite) == "riposte" and opposite.get("riposte_ready", false):
		opposite["riposte_body"] = rune["family"] == "body"
	if RuneDefinitions.FINISHERS.has(key):
		_used_finishers[player][key] = true
	var effect_log := event_log if disguise.is_empty() else EventLog.new()
	if not constrained_family.is_empty() and rune["family"] not in [constrained_family, "generic"]:
		rune["constrained_to"] = constrained_family
		effect_log.record("effect", "Player %d's %s fizzled. Constrain allowed %s or Generic." % [
			player + 1, rune["name"], constrained_family.capitalize()
		])
	elif RuneDefinitions.PLACEMENT_EFFECTS.has(key):
		_apply_placement_effect(player, slot, rune, effect_log)
	var previous_health := int(resources[1 - player]["health"])
	PlacementBonuses.apply(player, slot, placement.boards[player], resources, effect_log)
	var damage := previous_health - int(resources[1 - player]["health"])
	if damage > 0:
		round_rules.last_damage[1 - player] = damage
	return true

func _apply_placement_effect(player: int, slot: int, rune: Dictionary, log: EventLog) -> void:
	var own := resources[player]
	var key := RuneDefinitions.key(rune)
	var name: String = rune["name"]
	if not RuneDefinitions.can_pay(own, rune):
		log.record("effect", "Player %d's %s fizzled on placement." % [player + 1, name])
		return
	if key == "constrain" and placement.next_slot(1 - player) == -1:
		log.record("effect", "Player %d's %s fizzled because the opponent's board was full." % [player + 1, name])
		return
	BattleResources.pay(own, rune["cost"])
	_paid_rune_slots[Vector2i(player, slot)] = true
	match key:
		"boast": BattleResources.gain_mana(own, 5)
		"drink", "counsel": BattleResources.gain_mana(own, 10)
		"scry": round_rules.revealed[player] = true
		"lie": round_rules.disguise_next[player] = true
		"constrain":
			round_rules.pending_constrain = player
			if player == PlacementController.PLAYER_TWO:
				choose_constrain_family(player, "body")
	log.record("effect", "Player %d resolved %s on placement." % [player + 1, name])

func constrain_options(player: int) -> Dictionary:
	if phase != Phase.PLACE or player not in [0, 1] or round_rules.pending_constrain != player:
		return {}
	return CONSTRAIN_FAMILIES.duplicate()

func choose_constrain_family(player: int, family: String) -> bool:
	if not constrain_options(player).has(family):
		return false
	var opponent := 1 - player
	round_rules.constrained_families[opponent] = family
	round_rules.pending_constrain = -1
	event_log.record("effect", "Player %d's next rune fizzles unless it is %s or Generic." % [
		opponent + 1, CONSTRAIN_FAMILIES[family]
	])
	return true

func riposte_index(player: int) -> int:
	if placement.current_player() != 1 - player:
		return -1
	var slot := placement.next_slot(1 - player)
	for index in range(hands[player].slots.size()):
		if can_place_rune(player, index, slot):
			return index
	return -1

func board_for_viewer(owner: int, viewer: int) -> Array:
	if placement.boards.is_empty():
		return []
	var board: Array = placement.boards[owner]
	if owner == viewer or phase != Phase.PLACE:
		return board
	var visible_board := board.duplicate()
	for slot in range(board.size()):
		visible_board[slot] = board[slot].get("disguise", board[slot])
	return visible_board

func placement_context(player: int) -> Dictionary:
	return {
		"enemy_board": board_for_viewer(1 - player, player),
		"own_resources": resources[player],
		"enemy_resources": resources[1 - player],
		"constrained_family": round_rules.constrained_families[player],
	}

func choose_computer_move(player: int, bot: ComputerPlayer) -> Dictionary:
	return bot.choose_placement(hands[player], placement.boards[player], _used_finishers[player], placement_context(player))

func play_computer_turn(maximum: int = RuneDefinitions.SLOT_COUNT) -> int:
	if phase != Phase.PLACE or round_rules.pending_constrain != -1:
		return 0
	var player := PlacementController.PLAYER_TWO
	var placed := 0
	for _move in range(maximum):
		if placement.is_complete() or placement.current_player() != player:
			break
		var move := choose_computer_move(player, computer)
		if move.is_empty():
			break
		if not place_rune(player, int(move["hand_index"]), int(move["slot_index"])):
			break
		placed += 1
	return placed

func resolve_round() -> Dictionary:
	if not begin_resolution():
		return {"result": "invalid", "reason": "Round is not ready to resolve."}
	while has_pending_activations():
		resolve_next_activation()
	return finish_resolution()

func begin_resolution() -> bool:
	if phase != Phase.PLACE or not placement.is_complete():
		return false
	resolution_route = sequence_resolver.resolution_route()
	_placed_boards = placement.boards.duplicate(true)
	resolution_index = 0
	phase = Phase.RESOLVE
	return true

func has_pending_activations() -> bool:
	return phase == Phase.RESOLVE and resolution_index < resolution_route.size()

func resolution_options(player: int) -> Dictionary:
	if not has_pending_activations():
		return {}
	var slot := int(resolution_route[resolution_index]["slot"])
	var rune: Dictionary = placement.boards[player][slot]
	if rune.is_empty() or rune.has("constrained_to") or not RuneDefinitions.can_pay(resources[player], rune):
		return {}
	if _paid_rune_slots.has(round_rules.original_slot(player, slot)):
		return {}
	match RuneDefinitions.key(rune):
		"mastermind": return {"health": "Body · health", "mana": "Soul · mana", "sanity": "Mind · sanity"}
		"imitate":
			var choices := {}
			for target in RuneEffects.imitation_targets(player, placement.boards, resources, rune):
				choices[target] = "Slot %d · %s" % [target + 1, placement.boards[1 - player][target]["name"]]
			return choices
	return {}

func resolve_next_activation(choice: Variant = null) -> Dictionary:
	if not has_pending_activations():
		return {}
	if choice != null:
		round_rules.choices[0] = choice
	var event := sequence_resolver.resolve_step(
		resolution_route[resolution_index], resolution_index + 1, placement.boards, resources, event_log,
		_paid_rune_slots, round_rules
	)
	resolution_index += 1
	if round_rules.skip_return:
		resolution_route.resize(resolution_index)
	return event

func finish_resolution() -> Dictionary:
	if phase != Phase.RESOLVE or has_pending_activations():
		return {"result": "invalid", "reason": "Activations are not complete."}
	for player in range(2):
		if resources[player].get("bleeding", false):
			resources[player]["health"] -= 7
			resources[player]["life_lost"] += 7
			round_rules.last_damage[player] = 7
			event_log.record("effect", "Player %d lost 7 health to bleeding." % (player + 1))
	last_result = DefeatResolver.determine_result(resources)
	event_log.record("outcome", str(last_result.get("reason", "Round complete.")), last_result)
	_discard_played_runes()
	for player_index in range(2):
		hands[player_index].refill(decks[player_index])
	phase = Phase.OUTCOME
	return last_result

func _discard_played_runes() -> void:
	for player_index in range(2):
		for rune in _placed_boards[player_index]:
			if RuneDefinitions.FINISHERS.has(RuneDefinitions.key(rune)):
				continue
			for property in ["disguise", "constrained_to", "riposte_ready", "riposte_body"]:
				rune.erase(property)
			decks[player_index].discard(rune)

func _new_resources() -> Dictionary:
	return {"health": RuneDefinitions.RULES.starting_health, "mana": RuneDefinitions.RULES.starting_mana, "sanity": RuneDefinitions.RULES.starting_sanity, "life_lost": 0, "shield": 0}
