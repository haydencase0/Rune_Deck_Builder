extends SceneTree

const CPU := PlacementController.PLAYER_TWO
const OPPONENT := PlacementController.PLAYER_ONE

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 5 and args[0] == "examples":
		quit(_generate(args[1], int(args[2]), int(args[3]), int(args[4])))
	elif args.size() == 3 and args[0] == "benchmark" and int(args[1]) > 0:
		quit(_benchmark(int(args[1]), int(args[2])))
	else:
		push_error("Use examples <path> <hands> <first seed> <rollouts> or benchmark <hands> <first seed>.")
		quit(1)

func _generate(path: String, hands: int, first_seed: int, rollouts: int) -> int:
	if hands < 1 or rollouts < 1:
		return 1
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Could not write damage examples to " + path)
		return 1
	var encoder := PlacementNetwork.new()
	var keys := RuneDefinitions.catalog().keys()
	keys.sort()
	encoder.rune_keys = PackedStringArray(keys)
	file.store_line(JSON.stringify({"rune_keys": keys, "inputs": encoder.damage_input_size()}))
	for index in range(hands):
		var seed_value := first_seed + index
		if not _sample_hand(file, encoder, seed_value, rollouts):
			push_error("Could not complete a training round on seed %d." % seed_value)
			return 1
		if (index + 1) % 100 == 0 or index + 1 == hands:
			print("Simulated alternatives for %d/%d hands." % [index + 1, hands])
	return 0

func _sample_hand(file: FileAccess, encoder: PlacementNetwork, seed_value: int, rollouts: int) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var state := GameState.new(seed_value)
	state.start_match()
	var initial_resources := _starting_resources(state, rng)
	var initial_hands := [
		state.hands[OPPONENT].slots.duplicate(true),
		state.hands[CPU].slots.duplicate(true),
	]
	var enemy_order := _shuffled_indices(rng)
	var prefix: Array[int] = []
	for slot in range(RuneDefinitions.SLOT_COUNT):
		if not _replay_prefix(state, initial_hands, initial_resources, prefix, enemy_order):
			return false
		var candidates: Array[int] = []
		var features: Array[PackedFloat32Array] = []
		var seen := {}
		for index in range(state.hands[CPU].slots.size()):
			var key := RuneDefinitions.key(state.hands[CPU].slots[index])
			if seen.has(key) or not state.can_place_rune(CPU, index, slot):
				continue
			seen[key] = true
			candidates.append(index)
			features.append(encoder.encode_damage(state.hands[CPU], state.placement.boards[CPU], index, slot, {}, state.placement_context(CPU)))
		if candidates.is_empty():
			return false
		if candidates.size() == 1:
			prefix.append(candidates[0])
			continue

		# Give each candidate the same sampled continuation orders for a paired comparison.
		var continuation_orders := []
		for _rollout in range(rollouts):
			continuation_orders.append(_shuffled_indices(rng))
		var scores: Array[float] = []
		var total := 0.0
		var best := 0
		for index in range(candidates.size()):
			var score := 0.0
			for order in continuation_orders:
				if not _replay_prefix(state, initial_hands, initial_resources, prefix, enemy_order):
					return false
				if not state.place_rune(CPU, candidates[index], slot) or not _complete_round(state, order, enemy_order):
					return false
				var own_loss := float(initial_resources[CPU]["health"]) - float(state.resources[CPU]["health"])
				score += float(state.resources[OPPONENT]["life_lost"]) - 0.15 * maxf(0.0, own_loss)
			score /= rollouts
			scores.append(score)
			total += score
			if score > scores[best]:
				best = index
		var mean := total / candidates.size()
		for index in range(candidates.size()):
			_write_example(file, features[index], scores[index] - mean)
		# Occasionally advance a different move so the model also sees imperfect boards.
		prefix.append(candidates[rng.randi_range(0, candidates.size() - 1)] if rng.randf() < 0.15 else candidates[best])
	return true

func _replay_prefix(state: GameState, initial_hands: Array, initial_resources: Array[Dictionary], prefix: Array[int], enemy_order: Array[int]) -> bool:
	state.resources = initial_resources.duplicate(true)
	state.round_rules = RuneRound.new()
	for player in range(2):
		state.hands[player].slots = initial_hands[player].duplicate(true)
	state.start_match()
	state.confirm_reroll_phase()
	var played := 0
	while state.placement.current_player() != CPU or played < prefix.size():
		var player := state.placement.current_player()
		if player == CPU:
			if not state.place_rune(CPU, prefix[played], played):
				return false
			played += 1
		elif not _place_from_order(state, OPPONENT, enemy_order):
			return false
	return true

func _complete_round(state: GameState, cpu_order: Array[int], enemy_order: Array[int]) -> bool:
	while not state.placement.is_complete():
		var player := state.placement.current_player()
		if not _place_from_order(state, player, cpu_order if player == CPU else enemy_order):
			return false
	return state.resolve_round()["result"] != "invalid"

func _place_from_order(state: GameState, player: int, order: Array[int]) -> bool:
	var slot := state.placement.next_slot(player)
	for index in order:
		if state.can_place_rune(player, index, slot):
			return _place(state, player, index, slot)
	return false

func _place(state: GameState, player: int, hand_index: int, slot: int) -> bool:
	if not state.place_rune(player, hand_index, slot):
		return false
	# The simulated human completes the same Constrain prompt as the live UI.
	return state.constrain_options(player).is_empty() or state.choose_constrain_family(player, "body")

func _shuffled_indices(rng: RandomNumberGenerator) -> Array[int]:
	var indices: Array[int] = []
	indices.assign(range(HandManager.HAND_SIZE))
	for index in range(indices.size() - 1, 0, -1):
		var other := rng.randi_range(0, index)
		var value := indices[index]
		indices[index] = indices[other]
		indices[other] = value
	return indices

func _starting_resources(state: GameState, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var resources := state.resources.duplicate(true)
	if state.match_seed % 3 == 0:
		for resource in resources:
			resource["health"] = rng.randi_range(35, 100)
			resource["mana"] = rng.randi_range(0, 60)
			resource["sanity"] = rng.randi_range(10, 65)
			resource["shield"] = 15 if rng.randf() < 0.2 else 0
	return resources

func _write_example(file: FileAccess, features: PackedFloat32Array, score: float) -> void:
	var indices: Array[int] = []
	var values: Array[float] = []
	for index in range(features.size()):
		if features[index] != 0.0:
			indices.append(index)
			values.append(features[index])
	file.store_line(JSON.stringify([score, indices, values], "", false, false))

func _benchmark(hands: int, first_seed: int) -> int:
	var opponent := ComputerPlayer.new()
	var report := {}
	for strategy in ComputerPlayer.Strategy.values():
		var bot := ComputerPlayer.new()
		if not bot.set_strategy(strategy):
			push_error("Could not load strategy %d." % strategy)
			return 1
		var damage := 0
		var damage_taken := 0
		var wins := 0
		for seed_value in range(first_seed, first_seed + hands):
			var state := GameState.new(seed_value)
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_value
			state.start_match()
			state.resources = _starting_resources(state, rng)
			state.confirm_reroll_phase()
			while not state.placement.is_complete():
				var player := state.placement.current_player()
				var move := state.choose_computer_move(player, bot if player == CPU else opponent)
				if move.is_empty() or not _place(state, player, move["hand_index"], move["slot_index"]):
					push_error("Illegal move from strategy %d on seed %d." % [strategy, seed_value])
					return 1
			var outcome := state.resolve_round()
			damage += int(state.resources[OPPONENT]["life_lost"])
			damage_taken += int(state.resources[CPU]["life_lost"])
			wins += int(outcome["winner"] == CPU)
		report[ComputerPlayer.Strategy.keys()[strategy].to_lower()] = {
			"damage": float(damage) / hands,
			"damage_taken": float(damage_taken) / hands,
			"round_wins": wins,
		}
	print("DAMAGE_BENCHMARK=", JSON.stringify(report))
	return 0
