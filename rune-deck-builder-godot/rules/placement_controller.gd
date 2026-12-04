class_name PlacementController
extends RefCounted

const PLAYER_ONE := 0
const PLAYER_TWO := 1

var boards: Array = []
var schedule: Array[Dictionary] = [
	{"player": PLAYER_ONE, "count": 1},
	{"player": PLAYER_TWO, "count": 2},
	{"player": PLAYER_ONE, "count": 2},
	{"player": PLAYER_TWO, "count": 2},
	{"player": PLAYER_ONE, "count": 2},
	{"player": PLAYER_TWO, "count": 2},
	{"player": PLAYER_ONE, "count": 2},
	{"player": PLAYER_TWO, "count": 1}
]
var block_index := 0
var block_remaining := 0
var active_player := -1
var advance_placements := [0, 0]

func reset() -> void:
	boards = [_empty_board(), _empty_board()]
	block_index = 0
	block_remaining = 0
	active_player = -1
	advance_placements = [0, 0]

func start_round() -> void:
	reset()
	_load_block()

func place_rune(player_index: int, hand_index: int, slot_index: int, hands: Array, log: EventLog, interrupt: bool = false, disguise: Dictionary = {}) -> bool:
	if not interrupt and (player_index != active_player or block_remaining <= 0):
		return false
	if player_index < 0 or player_index >= hands.size():
		return false
	if slot_index < 0 or slot_index >= RuneDefinitions.SLOT_COUNT or not boards[player_index][slot_index].is_empty():
		return false
	var rune: Dictionary = hands[player_index].take_rune(hand_index)
	if rune.is_empty():
		return false
	if not disguise.is_empty():
		rune["disguise"] = disguise
	boards[player_index][slot_index] = rune
	var name := RuneDefinitions.display_name(disguise if not disguise.is_empty() else rune)
	log.record("placement", "Player %d placed %s in slot %d." % [player_index + 1, name, slot_index + 1], {"player": player_index, "slot": slot_index})
	if interrupt:
		advance_placements[player_index] += 1
		return true
	block_remaining -= 1
	if block_remaining == 0:
		block_index += 1
		_load_block()
	return true

func is_complete() -> bool:
	return block_index >= schedule.size()

func current_player() -> int:
	return active_player

func next_slot(player: int) -> int:
	for slot in range(boards[player].size()):
		if boards[player][slot].is_empty():
			return slot
	return -1

func _load_block() -> void:
	while block_index < schedule.size():
		active_player = int(schedule[block_index]["player"])
		var count := int(schedule[block_index]["count"])
		var already_placed := mini(count, advance_placements[active_player])
		advance_placements[active_player] -= already_placed
		block_remaining = count - already_placed
		if block_remaining > 0:
			return
		block_index += 1
	active_player = -1
	block_remaining = 0

func _empty_board() -> Array[Dictionary]:
	var board: Array[Dictionary] = []
	for _index in range(7):
		board.append({})
	return board
