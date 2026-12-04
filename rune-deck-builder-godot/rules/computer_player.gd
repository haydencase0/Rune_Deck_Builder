class_name ComputerPlayer
extends RefCounted

enum Strategy { FIRST_AVAILABLE, SLOT_BONUSES, FAMILY_BONUSES, DAMAGE }

const MODEL_PATHS := {
	Strategy.SLOT_BONUSES: "res://data/slot_placement.tres",
	Strategy.FAMILY_BONUSES: "res://data/family_placement.tres",
	Strategy.DAMAGE: "res://data/damage_placement.tres"
}

var _network: PlacementNetwork
var _strategy: int = Strategy.FIRST_AVAILABLE

func get_strategy() -> int:
	return _strategy

func set_strategy(strategy: int) -> bool:
	if strategy == Strategy.FIRST_AVAILABLE:
		_network = null
		_strategy = strategy
		return true
	var model_path: String = MODEL_PATHS.get(strategy, "")
	if model_path.is_empty() or not ResourceLoader.exists(model_path):
		return false
	var model := load(model_path) as PlacementNetwork
	if model == null:
		return false
	if strategy == Strategy.DAMAGE and (model.rune_keys.is_empty() or model.layers.is_empty() or model.layers[0] != model.damage_input_size()):
		return false
	_network = model
	_strategy = strategy
	return true

## Chooses a repeatable move without changing the hand or board.
func choose_placement(hand: HandManager, board: Array, used_finishers: Dictionary = {}, context: Dictionary = {}) -> Dictionary:
	for slot_index in range(board.size()):
		if not board[slot_index].is_empty():
			continue
		var hand_index := _choose_rune(hand, board, slot_index, used_finishers, context)
		if hand_index != -1:
			return {"hand_index": hand_index, "slot_index": slot_index}
		return {}
	return {}

func _choose_rune(hand: HandManager, board: Array, slot: int, used_finishers: Dictionary, context: Dictionary) -> int:
	var best_index := -1
	var best_score := -INF
	var best_is_finisher := false
	var scores := {}
	for index in range(hand.slots.size()):
		var rune := hand.slots[index]
		if not RuneDefinitions.can_place(rune, board, slot, used_finishers):
			continue
		var key := RuneDefinitions.key(rune)
		var finisher := RuneDefinitions.FINISHERS.has(key)
		if _network == null and (finisher or slot < RuneDefinitions.SLOT_COUNT - 1):
			return index
		var score := 0.0
		if _network != null:
			var by_rune := _strategy == Strategy.DAMAGE
			var score_key: String = key if by_rune else rune["family"]
			if not scores.has(score_key):
				var features := _network.encode_damage(hand, board, index, slot, used_finishers, context) if by_rune else PlacementNetwork.encode(hand, board, index, slot, used_finishers)
				scores[score_key] = _network.score(features)
			score = float(scores[score_key])
		if score > best_score or (score == best_score and finisher and not best_is_finisher):
			best_index = index
			best_score = score
			best_is_finisher = finisher
	return best_index
