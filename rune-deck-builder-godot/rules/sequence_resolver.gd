class_name SequenceResolver
extends RefCounted

const DAMAGE_TYPES := ["physical", "psychic", "magic", "direct", "mana_hit", "sanity_hit"]
const DELTA := {"health": 0, "mana": 0, "sanity": 0}

func resolution_route() -> Array[Dictionary]:
	var route: Array[Dictionary] = []
	for slot in range(RuneDefinitions.SLOT_COUNT):
		route.append({"slot": slot, "direction": 1})
	for slot in range(RuneDefinitions.SLOT_COUNT - 1, -1, -1):
		route.append({"slot": slot, "direction": -1})
	return route

func resolve(boards: Array, resources: Array[Dictionary], log: EventLog) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var paid_slots := {}
	var round_rules := RuneRound.new()
	for step in resolution_route():
		if round_rules.skip_return and step["direction"] < 0:
			break
		events.append(resolve_step(step, events.size() + 1, boards, resources, log, paid_slots, round_rules))
	return events

func resolve_step(step: Dictionary, event_number: int, boards: Array, resources: Array[Dictionary], log: EventLog, paid_slots: Dictionary, round_rules: RuneRound = null) -> Dictionary:
	if round_rules == null:
		round_rules = RuneRound.new()
	var slot := int(step["slot"])
	var runes: Array[Dictionary] = [boards[0][slot], boards[1][slot]]
	var plans: Array[Dictionary] = [{}, {}]
	var costs: Array[Dictionary] = [{}, {}]
	var reasons: Array[String] = ["", ""]
	var skipped: Array[bool] = [false, false]
	var cancels: Array[bool] = [false, false]
	# Prepare both effects and check their costs against the same resources.
	for player in range(2):
		var rune := runes[player]
		if rune.is_empty():
			continue
		var key := RuneDefinitions.key(rune)
		var paid := paid_slots.has(round_rules.original_slot(player, slot))
		if rune.has("constrained_to"):
			reasons[player] = "Constrain allowed %s or Generic." % str(rune["constrained_to"]).capitalize()
		elif RuneDefinitions.PLACEMENT_ONLY.has(key) or (paid and RuneDefinitions.FINISHERS.has(key)):
			skipped[player] = true
		elif not paid and not RuneDefinitions.can_pay(resources[player], rune):
			reasons[player] = _fizzle_reason(resources[player], rune["cost"])
		else:
			var plan := RuneEffects.plan(rune, player, slot, boards, resources, round_rules)
			costs[player] = RuneEffects.combined_cost(rune, plan.get("extra_cost", {}))
			if plan.get("unavailable", false):
				reasons[player] = "no affordable rune to imitate."
			elif not paid and not RuneDefinitions.can_pay(resources[player], {"cost": costs[player]}):
				reasons[player] = _fizzle_reason(resources[player], costs[player])
			else:
				plans[player] = plan
				cancels[player] = bool(plan.get("cancel", false))

	var effects: Array[Dictionary] = []
	var active: Array[bool] = [false, false]
	for player in range(2):
		var rune := runes[player]
		if rune.is_empty():
			continue
		var target := 1 - player
		var name := RuneDefinitions.display_name(rune)
		var effect := {"player": player, "rune_id": rune.get("instance_id", ""), "fizzled": false, "cancelled": false, "skipped": false}
		if skipped[player]:
			effect["skipped"] = true
			effect["message"] = "%s already resolved." % name
		elif cancels[target] and not cancels[player] and not rune.has("constrained_to"):
			effect["cancelled"] = true
			effect["message"] = "Player %d's %s was cancelled." % [player + 1, name]
		elif not reasons[player].is_empty():
			effect["fizzled"] = true
			effect["message"] = "%s fizzled: %s" % [name, reasons[player]]
		else:
			active[player] = true
			var origin := round_rules.original_slot(player, slot)
			if not paid_slots.has(origin):
				BattleResources.pay(resources[player], costs[player])
				paid_slots[origin] = true
			effect["message"] = "Player %d used %s." % [player + 1, name]
			if cancels[player] and cancels[target]:
				effect["message"] = "Player %d's Cancel countered the opposing Cancel." % (player + 1)
			elif cancels[player] and not runes[target].is_empty():
				effect["message"] = "Player %d's Cancel blocked the opposing rune." % (player + 1)
		effects.append(effect)

	var notes := _apply_pair(plans, active, resources, round_rules)
	for effect in effects:
		var player := int(effect["player"])
		effect["message"] += notes[player]
		var replica: Dictionary = plans[player].get("replica", {})
		if active[player] and not replica.is_empty():
			var replacement := replica.duplicate(true)
			for property in ["disguise", "constrained_to", "bonus_identity"]:
				replacement.erase(property)
			var original := runes[player]
			if RuneDefinitions.key(original) == "imitate" or original.has("bonus_identity"):
				var identity := RuneDefinitions.bonus_identity(original)
				replacement["bonus_identity"] = {"key": RuneDefinitions.key(identity), "name": identity["name"], "family": identity["family"]}
			boards[player][slot] = replacement
			effect["message"] += " Became %s." % replica["name"]
	if not runes[0].is_empty() and not runes[1].is_empty() and (
		(active[0] and plans[0].get("swap", false)) or (active[1] and plans[1].get("swap", false))
	):
		var left: Dictionary = boards[0][slot]
		boards[0][slot] = boards[1][slot]
		boards[1][slot] = left
		round_rules.swap_origins(slot)

	var event := {"event": event_number, "slot": slot + 1, "direction": step["direction"], "effects": effects}
	log.record("activation", "Activation %d: Both boards, slot %d." % [event_number, slot + 1], event)
	for effect in effects:
		log.record("effect", effect["message"], effect)
	round_rules.choices.clear()
	return event

func _apply_pair(plans: Array[Dictionary], active: Array[bool], resources: Array[Dictionary], round_rules: RuneRound) -> Array[String]:
	var changes: Array[Dictionary] = [DELTA.duplicate(), DELTA.duplicate()]
	var notes: Array[String] = ["", ""]
	for player in range(2):
		if not active[player]:
			continue
		var plan := plans[player]
		if plan.get("odd_strike", false):
			round_rules.odd_strikes[player] += 1
		var target := 1 - player
		var reverse: bool = active[target] and plans[target].get("negate", false)
		var sign_value := -1 if reverse else 1
		for stat in DELTA:
			changes[player][stat] += sign_value * int(plan.get(stat, 0))
			changes[target][stat] += sign_value * int(plan.get("enemy_" + stat, 0))
		var stolen := mini(int(plan.get("steal_sanity", 0)), int(resources[target]["sanity"]))
		changes[player]["sanity"] += sign_value * stolen
		changes[target]["sanity"] -= sign_value * stolen
		for barrier in ["ward", "predict", "frost_physical", "frost_psychic"]:
			if plan.has(barrier):
				resources[player][barrier] = maxi(0, int(resources[player].get(barrier, 0)) + sign_value * int(plan[barrier]))
		if not reverse:
			if plan.get("bleed", false):
				resources[target]["bleeding"] = true
			round_rules.burn[player] += int(plan.get("burn", 0))
			round_rules.extra_draws[player] += int(plan.get("draw", 0))
			round_rules.omnipotent[player] = round_rules.omnipotent[player] or plan.get("omnipotent", false)
			round_rules.skip_return = round_rules.skip_return or plan.get("break", false)
			if plan.get("break", false):
				notes[player] += " The return pass was skipped."
		round_rules.previous_effects[player] = RuneEffects.repeatable(plan)

	for player in range(2):
		var target := 1 - player
		if active[player]:
			var plan := plans[player]
			var reverse: bool = active[target] and plans[target].get("negate", false)
			for kind in DAMAGE_TYPES:
				var amount := int(plan.get(kind, 0))
				if amount <= 0:
					continue
				if reverse:
					var stat: String = {"mana_hit": "mana", "sanity_hit": "sanity"}.get(kind, "health")
					changes[target][stat] += amount
					continue
				var hit_kind: String = kind
				if round_rules.omnipotent[player]:
					hit_kind = "magic"
					if kind == "magic":
						amount *= 2
				if hit_kind == "physical" and active[target]:
					if plans[target].get("dodge", false):
						notes[target] += " Dodged %d physical damage." % amount
						continue
					if plans[target].get("reflect", false):
						notes[target] += " Reflected %d physical damage." % amount
						_hit(player, amount, hit_kind, changes, resources, notes)
						continue
				var dealt := _hit(target, amount, hit_kind, changes, resources, notes)
				if dealt > 0:
					round_rules.last_damage[target] = dealt
					if active[target] and not plan.get("negate", false):
						changes[target]["mana"] += int(plans[target].get("frost_mana", 0))
		if active[target] and round_rules.burn[player] > 0:
			var damage := round_rules.burn[player] * (2 if round_rules.omnipotent[player] else 1)
			var dealt := _hit(target, damage, "magic", changes, resources, notes)
			if dealt > 0:
				round_rules.last_damage[target] = dealt

	for player in range(2):
		var resource := resources[player]
		var delta := changes[player]
		resource["health"] += int(delta["health"])
		if delta["mana"] != 0:
			BattleResources.gain_mana(resource, int(delta["mana"]))
		if delta["sanity"] != 0:
			BattleResources.change_sanity(resource, int(delta["sanity"]))
	return notes

func _hit(target: int, amount: int, kind: String, changes: Array[Dictionary], resources: Array[Dictionary], notes: Array[String]) -> int:
	var resource := resources[target]
	var result := BattleResources.mitigate_damage(resource, amount, kind)
	if result.has("predict"):
		notes[target] += " Predict prevented %d damage." % amount
	if result.has("ward"):
		notes[target] += " Ward prevented %d damage." % amount
	var frost_blocked := int(result.get("frost", 0))
	if frost_blocked > 0:
		notes[target] += " Frost Shield blocked %d damage." % frost_blocked
	var shield_blocked := int(result.get("shield", 0))
	if shield_blocked > 0:
		notes[target] += " Player %d's shield blocked %d damage." % [target + 1, shield_blocked]
	var damage := int(result["damage"])
	if kind in ["mana_hit", "sanity_hit"]:
		changes[target]["mana" if kind == "mana_hit" else "sanity"] -= damage
		return damage
	changes[target]["health"] -= damage
	resource["life_lost"] = int(resource.get("life_lost", 0)) + damage
	return damage

func _fizzle_reason(resource: Dictionary, cost: Dictionary) -> String:
	var mana_cost := int(cost.get("mana", 0))
	if mana_cost > 0 and int(resource.get("mana", 0)) <= mana_cost:
		return "paying its mana cost would leave mana at zero or below."
	return "its cost could not be paid."
