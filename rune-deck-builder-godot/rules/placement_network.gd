class_name PlacementNetwork
extends Resource

const FAMILIES := ["body", "soul", "mind", "generic"]

@export var layers: PackedInt32Array
@export var weights: PackedFloat32Array
@export var biases: PackedFloat32Array
@export var rune_keys: PackedStringArray

var _rune_indices := {}

## Predicts the best completed-board score after a candidate placement.
func score(features: PackedFloat32Array) -> float:
	var inputs := features
	var weight_offset := 0
	var bias_offset := 0
	for layer in range(1, layers.size()):
		var width := layers[layer]
		var output := biases.slice(bias_offset, bias_offset + width)
		for input_index in range(inputs.size()):
			if inputs[input_index] == 0.0:
				continue
			var offset := weight_offset + input_index * width
			for neuron in range(width):
				output[neuron] += inputs[input_index] * weights[offset + neuron]
		if layer < layers.size() - 1:
			for neuron in range(width):
				output[neuron] = maxf(0, output[neuron])
		weight_offset += inputs.size() * width
		bias_offset += width
		inputs = output
	return inputs[0]

static func encode(hand: HandManager, board: Array, hand_index: int, slot: int, used_finishers: Dictionary) -> PackedFloat32Array:
	var family_count := FAMILIES.size()
	var features := PackedFloat32Array()
	features.resize(RuneDefinitions.SLOT_COUNT * family_count + 3 * family_count)
	var board_counts := RuneDefinitions.SLOT_COUNT * family_count
	var hand_counts := board_counts + family_count
	var finishers := hand_counts + family_count
	var placed := 0
	for index in range(board.size()):
		var rune: Dictionary = hand.slots[hand_index] if index == slot else board[index]
		var family := FAMILIES.find(RuneDefinitions.bonus_identity(rune).get("family", ""))
		if family != -1:
			placed += 1
			features[index * family_count + family] = 1.0
			features[board_counts + family] += 1.0 / RuneDefinitions.SLOT_COUNT
	# A full board's bonuses depend only on the runes that were placed.
	if placed == RuneDefinitions.SLOT_COUNT:
		return features
	for index in range(hand.slots.size()):
		if index == hand_index:
			continue
		var rune := hand.slots[index]
		var family := FAMILIES.find(rune.get("family", ""))
		var key := RuneDefinitions.key(rune)
		if family == -1:
			continue
		if RuneDefinitions.FINISHERS.has(key):
			if not used_finishers.has(key):
				features[finishers + family] = 1.0
		else:
			features[hand_counts + family] += 1.0 / HandManager.HAND_SIZE
	return features

func damage_input_size() -> int:
	var card_count := rune_keys.size()
	return 2 * RuneDefinitions.SLOT_COUNT * (card_count + 2) + 2 * card_count + RuneDefinitions.SLOT_COUNT + 11

func encode_damage(hand: HandManager, board: Array, hand_index: int, slot: int, used_finishers: Dictionary, context: Dictionary) -> PackedFloat32Array:
	if _rune_indices.is_empty():
		for index in range(rune_keys.size()):
			_rune_indices[rune_keys[index]] = index
	var card_count := rune_keys.size()
	var slot_width := card_count + 2 # The old hidden-card flag stays reserved in exported networks.
	var features := PackedFloat32Array()
	features.resize(damage_input_size())

	var offset := 0
	var enemy_board: Array = context.get("enemy_board", [])
	for side in [board, enemy_board]:
		for index in range(side.size()):
			var rune: Dictionary = side[index]
			var position := offset + index * slot_width
			var card := int(_rune_indices.get(RuneDefinitions.key(rune), -1))
			if card >= 0:
				features[position + card] = 1.0
			if rune.has("constrained_to"):
				features[position + card_count + 1] = 1.0
		offset += RuneDefinitions.SLOT_COUNT * slot_width

	var candidate := hand.slots[hand_index]
	var candidate_card := int(_rune_indices.get(RuneDefinitions.key(candidate), -1))
	if candidate_card >= 0:
		features[offset + candidate_card] = 1.0
	offset += card_count
	for index in range(hand.slots.size()):
		if index == hand_index:
			continue
		var key := RuneDefinitions.key(hand.slots[index])
		if _rune_indices.has(key) and not used_finishers.has(key):
			features[offset + int(_rune_indices[key])] += 0.5
	offset += card_count
	features[offset + slot] = 1.0
	offset += RuneDefinitions.SLOT_COUNT

	var constraint: String = context.get("constrained_family", "")
	if not constraint.is_empty() and candidate.get("family", "") not in [constraint, "generic"]:
		features[offset] = 1.0
	offset += 1
	for side in ["own_resources", "enemy_resources"]:
		var resource: Dictionary = context.get(side, {})
		for stat in ["health", "mana", "sanity", "shield"]:
			features[offset] = float(resource.get(stat, 0)) / (15.0 if stat == "shield" else 100.0)
			offset += 1
		features[offset] = float(resource.get("bleeding", false))
		offset += 1
	return features
