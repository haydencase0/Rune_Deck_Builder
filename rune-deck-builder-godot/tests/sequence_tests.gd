class_name SequenceTests
extends RefCounted

static func run() -> Dictionary:
	var log := EventLog.new()
	var resolver := SequenceResolver.new()
	var boards := [
		[RuneDefinitions.catalog()["triplestrike"], {}, {}, {}, {}, {}, {}],
		[{}, {}, {}, {}, {}, {}, {}]
	]
	var resources: Array[Dictionary] = [
		{"health": 100, "mana": 5, "sanity": 50, "life_lost": 0},
		{"health": 100, "mana": 5, "sanity": 50, "life_lost": 0}
	]
	var events := resolver.resolve(boards, resources, log)
	var checks := {}
	checks["14 paired activations"] = events.size() == 14
	checks["first slot applies twice"] = resources[1]["health"] == 94
	var route := resolver.resolution_route()
	checks["route length"] = route.size() == 14
	for index in range(7):
		checks["forward slot %d" % index] = route[index] == {"slot": index, "direction": 1}
		checks["return slot %d" % index] = route[13 - index] == {"slot": index, "direction": -1}
	# The last slots must apply their effects on both passes, not just appear
	# in the route or receive an animation highlight.
	boards = [[{}, {}, {}, {}, {}, {}, RuneDefinitions.catalog()["triplestrike"]], [{}, {}, {}, {}, {}, {}, {}]]
	resources = [{"health": 100, "mana": 5, "sanity": 50, "life_lost": 0}, {"health": 100, "mana": 5, "sanity": 50, "life_lost": 0}]
	events = resolver.resolve(boards, resources, EventLog.new())
	checks["seventh rune applies twice and pays once"] = resources[1]["health"] == 94 and resources[0]["health"] == 97
	checks["seventh rune returns"] = events[7]["effects"][0]["player"] == 0 and events[7]["slot"] == 7 and events[7]["direction"] == -1
	_check_simultaneous(resolver, checks)
	_check_cancel(resolver, checks)
	_check_dodge(resolver, checks)
	var failures: Array[String] = []
	for check in checks:
		if not checks[check]:
			failures.append(check)
	return {
		"name": "sequence_order",
		"passed": failures.is_empty(),
		"details": "mirrored route, simultaneous effects, Cancel precedence, and Dodge on both passes" if failures.is_empty() else ", ".join(failures)
	}

static func _check_simultaneous(resolver: SequenceResolver, checks: Dictionary) -> void:
	var catalog := RuneDefinitions.catalog()
	var step := {"slot": 0, "direction": 1}
	for mirror_player in range(2):
		var boards := [[catalog["poison"]], [catalog["poison"]]]
		boards[mirror_player][0] = catalog["mirror"]
		var resources := _resources(6)
		var event := resolver.resolve_step(step, 1, boards, resources, EventLog.new(), {})
		checks["same-pair drain cannot cause a fizzle for player %d" % mirror_player] = (
			not event["effects"][mirror_player]["fizzled"]
			and resources[mirror_player]["mana"] == -9
			and resources[1 - mirror_player]["mana"] == -24
		)
	var resources := _resources(97)
	var boards := [[catalog["drink"]], [catalog["poison"]]]
	resolver.resolve_step(step, 1, boards, resources, EventLog.new(), {})
	checks["same-pair mana gain and drain net before overflow"] = resources[0]["mana"] == 97 and resources[0]["health"] == 100
	boards = [[catalog["study"]], [catalog["blind"]]]
	resources[0]["sanity"] = 98
	resolver.resolve_step(step, 1, boards, resources, EventLog.new(), {})
	checks["same-pair sanity gain and drain net before cap"] = resources[0]["sanity"] == 100
	boards = [[catalog["vitalshot"]], [catalog["vitalshot"]]]
	resources[0]["health"] = 7
	resources[1]["health"] = 7
	resolver.resolve_step(step, 1, boards, resources, EventLog.new(), {})
	checks["both lethal attacks resolve"] = resources[0]["health"] == -9 and resources[1]["health"] == -9 and DefeatResolver.determine_result(resources)["result"] == "tie"

static func _check_cancel(resolver: SequenceResolver, checks: Dictionary) -> void:
	var catalog := RuneDefinitions.catalog()
	var boards := [[{}, {}, {}, {}, {}, {}, catalog["cancel"]], [{}, {}, {}, {}, {}, {}, catalog["siphon"]]]
	var resources := _resources(6)
	var log := EventLog.new()
	var paid_slots := {}
	var event := resolver.resolve_step({"slot": 6, "direction": 1}, 7, boards, resources, log, paid_slots)
	checks["paid Cancel skips opposing costs and effects"] = (
		event["effects"][1]["cancelled"]
		and not event["effects"][1]["fizzled"]
		and resources[0]["mana"] == 1
		and resources[0]["health"] == 100
		and resources[1] == _resources(6)[1]
		and log.messages()[2].contains("was cancelled")
	)
	event = resolver.resolve_step({"slot": 6, "direction": -1}, 8, boards, resources, log, paid_slots)
	checks["paid Cancel applies again on return"] = (
		not event["effects"][0]["fizzled"]
		and event["effects"][1]["cancelled"]
		and resources[0]["mana"] == 1
		and resources[0]["health"] == 100
		and resources[1] == _resources(6)[1]
	)
	boards[1][6] = catalog["cancel"]
	resources = _resources(6)
	var events := resolver.resolve(boards, resources, log)
	for player in range(2):
		checks["player %d's Cancel counters twice and pays once" % player] = (
			resources[player]["mana"] == 1
			and events[6]["effects"][player]["message"].contains("countered")
			and events[7]["effects"][player]["message"].contains("countered")
		)

static func _check_dodge(resolver: SequenceResolver, checks: Dictionary) -> void:
	var catalog := RuneDefinitions.catalog()
	for defender in range(2):
		var attacker := 1 - defender
		var boards := [[{}, {}, {}, {}, {}, {}, {}], [{}, {}, {}, {}, {}, {}, {}]]
		boards[defender][0] = catalog["dodge"]
		boards[attacker][0] = catalog["vitalshot"]
		var resources := _resources(0)
		resources[defender]["shield"] = 15
		var events := resolver.resolve(boards, resources, EventLog.new())
		checks["Dodge blocks both Vital Shots for player %d" % defender] = (
			resources[defender]["health"] == 97
			and resources[defender]["life_lost"] == 0
			and resources[defender]["shield"] == 15
			and resources[attacker]["health"] == 93
			and events[0]["effects"][defender]["message"].contains("Dodged 9 physical damage")
			and events[13]["effects"][defender]["message"].contains("Dodged 9 physical damage")
		)

	var boards := [[catalog["dodge"], {}, {}, {}, {}, {}, {}], [{}, catalog["vitalshot"], {}, {}, {}, {}, {}]]
	var resources := _resources(0)
	resolver.resolve(boards, resources, EventLog.new())
	checks["Dodge covers only its mirrored slot"] = resources[0]["health"] == 79
	boards[1][0] = catalog["outwit"]
	resources = _resources(0)
	resolver.resolve_step({"slot": 0, "direction": 1}, 1, boards, resources, EventLog.new(), {})
	checks["psychic damage gets through Dodge"] = resources[0]["health"] == 92 and resources[0]["mana"] == -5

static func _resources(mana: int) -> Array[Dictionary]:
	return [
		{"health": 100, "mana": mana, "sanity": 50, "life_lost": 0},
		{"health": 100, "mana": mana, "sanity": 50, "life_lost": 0}
	]
