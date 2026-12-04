class_name ManaTests
extends RefCounted

static func run() -> Dictionary:
	var resolver := SequenceResolver.new()
	var catalog := RuneDefinitions.catalog()
	var checks := {}
	# Mirror spends all three resources, so a failed mana check must prevent
	# every cost as well as the effect. Cover zero, insufficient, and exact mana.
	for mana in [-1, 0, 4, 5]:
		var boards := [[catalog["mirror"], {}, {}, {}, {}, {}, {}], [{}, {}, {}, {}, {}, {}, {}]]
		var resources := _resources(mana)
		var before: Array = resources.duplicate(true)
		var log := EventLog.new()
		var event := resolver.resolve_step({"slot": 0, "direction": 1}, 1, boards, resources, log, {})
		checks["fizzles at mana %d" % mana] = event["effects"][0]["fizzled"] and not RuneDefinitions.can_pay(before[0], catalog["mirror"])
		checks["no costs or effects at mana %d" % mana] = resources == before
		checks["fizzle logged at mana %d" % mana] = log.messages()[1].contains("fizzled")
	var boards := [[catalog["mirror"], {}, {}, {}, {}, {}, {}], [catalog["siphon"], {}, {}, {}, {}, {}, {}]]
	var resources := _resources(6)
	var paid_slots := {}
	var event := resolver.resolve_step({"slot": 0, "direction": 1}, 1, boards, resources, EventLog.new(), paid_slots)
	checks["one mana left succeeds"] = not event["effects"][0]["fizzled"] and resources[0]["mana"] == 1 and resources[0]["health"] == 96 and resources[0]["sanity"] == 46 and resources[1]["health"] == 85
	var after_success: Array = resources.duplicate(true)
	event = resolver.resolve_step({"slot": 0, "direction": -1}, 2, boards, resources, EventLog.new(), paid_slots)
	checks["return activates without charging again at one mana"] = (
		not event["effects"][0]["fizzled"] and resources[0] == after_success[0] and resources[1]["health"] == 70
	)
	for key in ["balance", "siphon"]:
		var cost := int(catalog[key]["cost"]["mana"])
		checks["exact cost rejected for %s" % key] = not RuneDefinitions.can_pay(_resources(cost)[0], catalog[key])
		checks["above cost allowed for %s" % key] = RuneDefinitions.can_pay(_resources(cost + 1)[0], catalog[key])
	checks["Constrain can spend exactly 15 mana"] = RuneDefinitions.can_pay(_resources(15)[0], catalog["constrain"])
	checks["Constrain still needs 15 mana"] = not RuneDefinitions.can_pay(_resources(14)[0], catalog["constrain"])
	for key in ["ponder", "drink", "boast", "vitalshot", "outwit"]:
		boards = [[catalog[key], {}, {}, {}, {}, {}, {}], [{}, {}, {}, {}, {}, {}, {}]]
		resources = _resources(0)
		event = resolver.resolve_step({"slot": 0, "direction": 1}, 1, boards, resources, EventLog.new(), {})
		checks["free rune works at zero mana: %s" % key] = not event["effects"][0]["fizzled"]
		if key == "ponder":
			checks["generate starting mana"] = resources[0]["mana"] == 5
		elif key == "vitalshot":
			checks["health cost works without mana"] = resources[0]["health"] == 93 and resources[1]["health"] == 91
		elif key == "outwit":
			checks["sanity cost works without mana"] = resources[0]["sanity"] == 48 and resources[1]["health"] == 95
	boards = [[{}, {}, {}, {}, {}, {}, catalog["mirror"]], [{}, {}, {}, {}, {}, {}, catalog["mirror"]]]
	resources = _resources(6)
	var events := resolver.resolve(boards, resources, EventLog.new())
	checks["cost is tracked separately for matching slots"] = (
		not events[7]["effects"][0]["fizzled"] and events[7]["effects"][1]["fizzled"]
		and resources[0]["mana"] == 1 and resources[0]["health"] == 96
		and resources[0]["sanity"] == 46 and resources[1]["health"] == 100
	)
	# Ponder acts after Mirror's first attempt and supplies mana for its retry.
	boards = [[{}, {}, {}, {}, {}, catalog["mirror"], catalog["ponder"]], [{}, {}, {}, {}, {}, catalog["siphon"], {}]]
	resources = _resources(5)
	events = resolver.resolve(boards, resources, EventLog.new())
	checks["first-pass fizzle retries and pays on return"] = (
		events[5]["effects"][0]["fizzled"] and not events[8]["effects"][0]["fizzled"]
		and resources[0]["mana"] == 10 and resources[0]["health"] == 96
		and resources[0]["sanity"] == 46 and resources[1]["health"] == 85
	)
	var failures: Array[String] = []
	for check in checks:
		if not checks[check]:
			failures.append(check)
	return {
		"name": "mana_fizzle",
		"passed": failures.is_empty(),
		"details": "mana checks, payments once per rune, and successful return retries" if failures.is_empty() else ", ".join(failures)
	}

static func _resources(mana: int) -> Array[Dictionary]:
	return [
		{"health": 100, "mana": mana, "sanity": 50, "life_lost": 0},
		{"health": 100, "mana": 0, "sanity": 50, "life_lost": 0}
	]
