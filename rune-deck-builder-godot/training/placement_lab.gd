extends SceneTree

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 1 and args[0] == "manifest":
		_manifest()
		quit()
	elif args.size() == 3 and args[0] == "benchmark" and int(args[1]) > 0:
		quit(_benchmark(int(args[1]), int(args[2])))
	else:
		push_error("Use manifest or benchmark <number of hands> <first seed>.")
		quit(1)

func _manifest() -> void:
	var deck := []
	for rune in RuneDefinitions.build_test_deck():
		deck.append([PlacementNetwork.FAMILIES.find(rune["family"]), RuneDefinitions.FINISHERS.has(RuneDefinitions.key(rune))])
	print("PLACEMENT_DATA=", JSON.stringify({
		"families": PlacementNetwork.FAMILIES,
		"deck": deck,
		"hand_size": HandManager.HAND_SIZE,
		"slot_count": RuneDefinitions.SLOT_COUNT,
		"bonus_slots": PlacementBonuses.BONUS_SLOTS,
		"family_threshold": PlacementBonuses.FAMILY_THRESHOLD,
		"finisher_requirement": RuneDefinitions.FINISHER_OTHER_RUNES_REQUIRED
	}))

func _benchmark(hands: int, first_seed: int) -> int:
	var report := {}
	for strategy in [ComputerPlayer.Strategy.FIRST_AVAILABLE, ComputerPlayer.Strategy.SLOT_BONUSES, ComputerPlayer.Strategy.FAMILY_BONUSES]:
		var computer := ComputerPlayer.new()
		if not computer.set_strategy(strategy):
			return 1
		var totals := [0, 0, 0]
		for seed_value in range(first_seed, first_seed + hands):
			var hand := HandManager.new()
			hand.refill(DeckManager.new(seed_value))
			var board := []
			for slot in range(RuneDefinitions.SLOT_COUNT):
				board.append({})
			for slot in range(RuneDefinitions.SLOT_COUNT):
				var move := computer.choose_placement(hand, board)
				if move.is_empty() or move["slot_index"] != slot or not RuneDefinitions.can_place(hand.slots[move["hand_index"]], board, slot):
					push_error("Illegal move from strategy %d on seed %d." % [strategy, seed_value])
					return 1
				board[slot] = hand.take_rune(move["hand_index"])
			for family in PlacementBonuses.BONUS_SLOTS:
				var slots: Array = PlacementBonuses.BONUS_SLOTS[family]
				var matched := PlacementBonuses.count_matching_slots(board, family, slots)
				totals[0] += int(matched == slots.size())
				totals[1] += matched
				totals[2] += int(PlacementBonuses.count_family(board, family) >= PlacementBonuses.FAMILY_THRESHOLD)
		report[ComputerPlayer.Strategy.keys()[strategy].to_lower()] = {
			"slot_bonuses": float(totals[0]) / hands,
			"matching_slots": float(totals[1]) / hands,
			"family_bonuses": float(totals[2]) / hands
		}
	print("PLACEMENT_DATA=", JSON.stringify(report))
	return 0
