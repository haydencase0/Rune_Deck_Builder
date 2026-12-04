class_name RuneRound
extends RefCounted

var rng := RandomNumberGenerator.new()
var previous_effects: Array[Dictionary] = [{}, {}]
var odd_strikes: Array[int] = [0, 0]
var last_damage: Array[int] = [0, 0]
var burn: Array[int] = [0, 0]
var omnipotent: Array[bool] = [false, false]
var extra_draws: Array[int] = [0, 0]
var revealed: Array[bool] = [false, false]
var disguise_next: Array[bool] = [false, false]
var pending_constrain := -1
var constrained_families: Array[String] = ["", ""]
var origins := {}
var choices := {}
var skip_return := false

func _init(seed_value: int = 1) -> void:
	rng.seed = seed_value

func original_slot(player: int, slot: int) -> Vector2i:
	var position := Vector2i(player, slot)
	return origins.get(position, position)

func swap_origins(slot: int) -> void:
	var left := original_slot(0, slot)
	origins[Vector2i(0, slot)] = original_slot(1, slot)
	origins[Vector2i(1, slot)] = left
