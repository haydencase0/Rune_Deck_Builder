class_name BattleScreenTests
extends RefCounted

static func run(tree: SceneTree) -> Dictionary:
	var scene: PackedScene = load("res://ui/battle_screen.tscn")
	var screen = scene.instantiate()
	tree.root.add_child(screen)
	await tree.process_frame
	var checks := {}
	checks["initial boards"] = _boards_match(screen)
	checks["initial combo requirements and rewards"] = _combos_match(screen)
	checks["readable hand effects"] = _hand_cards_match(screen)
	var model_label := screen.find_child("OpponentModel", true, false) as Label
	var strategy := screen.find_child("ComputerStrategy", true, false) as OptionButton
	var enemy_board := screen.find_child("ComputerBoard", true, false) as Control
	checks["enemy starts with the first-available label"] = model_label.text == "CPU · First available"
	checks["model label sits above the enemy board"] = (
		model_label.get_global_rect().end.y <= enemy_board.get_global_rect().position.y
		and model_label.get_global_rect().position.x >= enemy_board.get_global_rect().position.x
	)
	for index in [1, 2, 3, 0]:
		strategy.select(index)
		strategy.item_selected.emit(index)
		checks["active enemy model is shown for menu item %d" % index] = (
			model_label.text == strategy.get_item_text(index).replace("CPU: ", "CPU · ")
		)
	# Clicking the effect text must still activate the card beneath it.
	var effect: Label = screen.hand_row.get_child(0).get_node("CardMargin/CardFace/Effect")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = effect.get_global_rect().get_center()
	click.global_position = click.position
	click.pressed = true
	tree.root.push_input(click, true)
	var release: InputEventMouseButton = click.duplicate()
	release.pressed = false
	tree.root.push_input(release, true)
	await tree.process_frame
	checks["click through effect text"] = screen.game_state.hands[0].reroll_selection.has(0)
	if screen.game_state.hands[0].reroll_selection.has(0):
		screen.hand_row.get_child(0).pressed.emit()
	for index in range(4):
		screen.hand_row.get_child(index).pressed.emit()
	checks["four redraws selected"] = screen.game_state.hands[0].reroll_selection.size() == 4 and screen.reroll_label.text.ends_with("0") and screen.status_label.text.begins_with("REDRAW LIMIT REACHED")
	for index in range(10):
		checks["redraw button limit %d" % index] = screen.hand_row.get_child(index).disabled == (index >= 4)
	# A programmatic press of a disabled fifth card must also be rejected.
	screen.hand_row.get_child(4).pressed.emit()
	checks["fifth redraw rejected"] = screen.game_state.hands[0].reroll_selection.size() == 4 and not screen.game_state.hands[0].reroll_selection.has(4)
	screen.hand_row.get_child(1).pressed.emit()
	checks["deselect reopens redraw"] = screen.game_state.hands[0].reroll_selection.size() == 3 and not screen.hand_row.get_child(4).disabled and screen.reroll_label.text.ends_with("1")
	screen.hand_row.get_child(8).pressed.emit()
	checks["can swap redraw choice"] = screen.game_state.hands[0].reroll_selection.has(8) and screen.game_state.hands[0].reroll_selection.size() == 4
	var redraw_selection: Array = screen.game_state.hands[0].reroll_selection.duplicate()
	for index in redraw_selection:
		screen.hand_row.get_child(index).pressed.emit()
	checks["zero redraws allowed"] = screen.game_state.hands[0].reroll_selection.is_empty() and not screen.action_button.disabled
	screen.action_button.pressed.emit()
	checks["resolve waits for boards"] = screen.action_button.disabled
	_set_animation_hands(screen)
	for index in range(RuneDefinitions.SLOT_COUNT):
		var button: Button = screen.hand_row.get_child(0)
		button.pressed.emit()
		await tree.process_frame
		checks["visible placements %d" % index] = _boards_match(screen)
		checks["visible combo progress %d" % index] = _combos_match(screen)
		checks["readable hand %d" % index] = _hand_cards_match(screen)
		checks["opponent hand %d" % index] = screen.opponent_fan.get_child_count() == screen.game_state.hands[1].hand_count()
		checks["human hand %d" % index] = screen.hand_row.get_child_count() == screen.game_state.hands[0].hand_count()
		checks["resolve availability %d" % index] = screen.action_button.disabled == (index < RuneDefinitions.SLOT_COUNT - 1)
		checks["placement log %d" % index] = screen.event_label.get_parsed_text().contains("placed")
	checks["opponent mirrored"] = screen.find_child("ComputerBoard", true, false).get_child(0).name == "Slot6"
	screen.action_button.pressed.emit()
	await _wait_for_resolution(screen, tree, checks, "first round", true)
	checks["visible boards after resolution"] = _boards_match(screen)
	checks["outcome"] = screen.game_state.phase == GameState.Phase.OUTCOME and not screen.action_button.disabled and screen.action_button.text.begins_with("NEXT ROUND") and screen.status_label.text.begins_with("OUTCOME")
	checks["refilled hands"] = screen.hand_row.get_child_count() == 10 and screen.opponent_fan.get_child_count() == 10
	checks["resolution log"] = screen.event_label.get_parsed_text().contains("Activation 14: Both boards, slot 1.")
	await _check_event_log(screen, tree, checks)
	checks["outcome input disabled"] = screen.hand_row.get_child(0).disabled
	for player in range(2):
		var resources := screen.find_child("PlayerResources" if player == 0 else "ComputerResources", true, false)
		for resource in ["health", "mana", "sanity", "shield"]:
			var meter := resources.get_node(str(resource).to_upper())
			var caption: Label = meter.get_child(0)
			checks["resource %d %s" % [player, resource]] = caption.text == "%s  %02d" % [str(resource).to_upper(), screen.game_state.resources[player][resource]]
	var resources_after_round: Array = screen.game_state.resources.duplicate(true)
	screen.action_button.pressed.emit()
	await tree.process_frame
	checks["second round reroll"] = screen.game_state.round_number == 2 and screen.game_state.phase == GameState.Phase.REROLL and screen.action_button.text.begins_with("SEAL DRAW") and not screen.action_button.disabled
	checks["round label updated"] = screen.round_label.text.begins_with("ROUND 02")
	checks["cleared boards visible"] = _boards_match(screen) and screen.game_state.placement.boards[0][0].is_empty() and screen.game_state.placement.boards[1][0].is_empty()
	checks["combo progress resets on next round"] = _combos_match(screen)
	checks["resources carried over"] = screen.game_state.resources == resources_after_round
	checks["hand enabled for redraw"] = not screen.hand_row.get_child(0).disabled
	checks["new round redraw counter"] = screen.reroll_label.text.ends_with("4")
	var redraw_button: Button = screen.hand_row.get_child(9)
	redraw_button.pressed.emit()
	checks["redraw selection"] = screen.game_state.hands[0].reroll_selection.has(9)
	screen.action_button.pressed.emit()
	checks["second round redraw resolved"] = screen.game_state.hands[0].reroll_locks[9] and screen.game_state.phase == GameState.Phase.PLACE
	_set_animation_hands(screen)
	for index in range(RuneDefinitions.SLOT_COUNT):
		var button: Button = screen.hand_row.get_child(0)
		button.pressed.emit()
		await tree.process_frame
		checks["second round visible placements %d" % index] = _boards_match(screen)
	checks["second round ready to resolve"] = screen.game_state.placement.is_complete() and not screen.action_button.disabled
	# Give the first pair a payable Cancel and an opponent that could attack.
	var runes := RuneDefinitions.catalog()
	screen.game_state.placement.boards[0][0] = runes["cancel"]
	screen.game_state.placement.boards[1][0] = runes["vitalshot"]
	screen.game_state.resources[0]["mana"] = 6
	screen.game_state.resources[1]["health"] = 100
	screen.action_button.pressed.emit()
	var first_pair: Array = screen.active_activation.get("effects", [])
	checks["Cancel marks the opposing rune as blocked"] = first_pair.size() == 2 and first_pair[1]["cancelled"] and screen.status_label.text.contains("was cancelled")
	checks["new round charges the first slot again"] = screen.game_state.resources[0]["mana"] == 1
	# Exercise the match-ending branch as well as the surviving first round.
	screen.game_state.resources[1]["health"] = -1000
	await _wait_for_resolution(screen, tree, checks, "second round")
	checks["second round resolves"] = screen.game_state.phase == GameState.Phase.OUTCOME and _boards_match(screen)
	checks["match complete"] = screen.action_button.disabled and screen.action_button.text == "MATCH COMPLETE"
	screen.action_button.pressed.emit()
	checks["finished match cannot advance"] = screen.game_state.phase == GameState.Phase.OUTCOME and screen.game_state.round_number == 2
	# Check every catalog description in a full hand and on full boards,
	# including the longest effects and the three-resource Mirror cost.
	var catalog: Array = RuneDefinitions.catalog().values()
	for batch in range(ceili(catalog.size() / 10.0)):
		for index in range(10):
			screen.game_state.hands[0].slots[index] = catalog[(batch * 10 + index) % catalog.size()].duplicate(true)
		for player in range(2):
			for slot in range(RuneDefinitions.SLOT_COUNT):
				screen.game_state.placement.boards[player][slot] = catalog[(batch * 10 + player * 7 + slot) % catalog.size()].duplicate(true)
		screen.call("_refresh_view")
		await tree.process_frame
		await tree.process_frame
		checks["catalog hand layout %d" % batch] = _hand_cards_match(screen)
		checks["catalog board layout %d" % batch] = _boards_match(screen)
		checks["catalog controls layout %d" % batch] = screen.get_global_rect().encloses(screen.action_button.get_global_rect())
		checks["catalog log layout %d" % batch] = screen.get_global_rect().encloses(screen.event_label.get_global_rect())
	await _check_card_choices(screen, tree, checks)
	_check_finisher_placement(screen, checks)
	await _check_imitation_choice(screen, tree, checks)
	await _check_lie_views(screen, tree, checks)
	var failures: Array[String] = []
	for check in checks:
		if not checks[check]:
			failures.append(check)
	screen.queue_free()
	await tree.process_frame
	return {
		"name": "battle_screen",
		"passed": failures.is_empty(),
		"details": "readable cards, live combos, two animated rounds, redraw, and match completion" if failures.is_empty() else ", ".join(failures)
	}

static func _set_animation_hands(screen: Control) -> void:
	var state: GameState = screen.get("game_state")
	var runes := RuneDefinitions.catalog()
	for player in range(2):
		for slot in range(RuneDefinitions.SLOT_COUNT):
			var key := "bite" if slot % 2 == 0 else "study"
			state.hands[player].slots[slot] = runes[key].duplicate(true)
	screen.call("_refresh_view")

static func _check_card_choices(screen: Control, tree: SceneTree, checks: Dictionary) -> void:
	var state := GameState.new()
	state.start_match()
	state.confirm_reroll_phase()
	screen.set("game_state", state)
	_set_animation_hands(screen)
	var catalog := RuneDefinitions.catalog()
	state.hands[0].slots[0] = catalog["constrain"]
	state.hands[0].slots[1] = catalog["riposte"]
	state.hands[0].slots[2] = catalog["scry"]
	state.hands[1].slots[0] = catalog["vitalshot"]
	state.hands[1].slots[1] = catalog["roar"]
	state.resources[0]["mana"] = 15
	screen.call("_refresh_view")
	screen.call("_on_hand_pressed", 0)
	var choice := screen.get_node_or_null("RuneChoice") as PopupMenu
	checks["Constrain uses exactly 15 mana and opens a family choice"] = (
		choice != null and choice.item_count == 4
		and choice.get_item_text(1) == "Body" and choice.get_item_text(2) == "Mind" and choice.get_item_text(3) == "Soul"
		and RuneDefinitions.key(state.placement.boards[0][0]) == "constrain"
		and state.resources[0]["mana"] == 0
		and state.placement.boards[1][0].is_empty() and screen.get("action_button").disabled
	)
	if choice == null:
		return
	choice.hide()
	await tree.process_frame
	await tree.process_frame
	checks["Constrain keeps placement paused when dismissed"] = choice.visible and state.placement.boards[1][0].is_empty()
	if not choice.visible:
		return
	choice.id_pressed.emit(1)
	choice.hide()
	await tree.process_frame
	checks["selected family makes the computer's off-family rune fizzle"] = (
		RuneDefinitions.key(state.placement.boards[1][0]) == "vitalshot"
		and state.placement.boards[1][0].get("constrained_to") == "mind"
	)
	checks["Riposte pauses computer placement"] = state.placement.current_player() == 1 and not screen.get("action_button").disabled
	screen.call("_on_hand_pressed", 1)
	checks["Riposte can interrupt with a card click"] = RuneDefinitions.key(state.placement.boards[0][1]) == "riposte" and state.placement.boards[0][1].get("riposte_body", false)
	state.resources[0]["mana"] = 11
	screen.call("_on_hand_pressed", 2)
	checks["Scry reveals enemy card names in the interface"] = (
		screen.get("opponent_hand_label").text.contains("SCRY")
		and screen.get("opponent_fan").get_child(0).text != "✦"
	)

static func _check_finisher_placement(screen: Control, checks: Dictionary) -> void:
	var state := GameState.new()
	state.start_match()
	state.confirm_reroll_phase()
	screen.set("game_state", state)
	var catalog := RuneDefinitions.catalog()
	for player in range(2):
		for index in range(state.hands[player].slots.size()):
			state.hands[player].slots[index] = catalog["study"].duplicate(true)
	state.hands[0].slots[0] = catalog["mend"].duplicate(true)
	state.hands[0].slots[1] = catalog["mend"].duplicate(true)
	state.hands[0].slots[2] = catalog["mend"].duplicate(true)
	state.hands[0].slots[6] = catalog["mastermind"].duplicate(true)
	screen.call("_refresh_view")
	var hand: HBoxContainer = screen.get("hand_row")
	var finisher: Button = hand.get_child(6)
	checks["finisher tooltip explains the slot lock"] = finisher.disabled and finisher.tooltip_text.contains("Play this rune in slot 7.")
	for index in range(6):
		hand.get_child(0).pressed.emit()
	finisher = hand.get_child(0)
	checks["finisher is selectable at slot 7 with three matching runes"] = not finisher.disabled
	finisher.pressed.emit()
	checks["clicking the finisher plays it as the fourth matching rune"] = (
		RuneDefinitions.key(state.placement.boards[0][6]) == "mastermind"
		and PlacementBonuses.count_family(state.placement.boards[0], "mind") == 4
	)

static func _check_imitation_choice(screen: Control, tree: SceneTree, checks: Dictionary) -> void:
	var state := GameState.new()
	state.start_match()
	state.confirm_reroll_phase()
	screen.set("game_state", state)
	var catalog := RuneDefinitions.catalog()
	for index in range(state.hands[0].slots.size()):
		state.hands[0].slots[index] = catalog["study"].duplicate(true)
		state.hands[1].slots[index] = catalog["ward"].duplicate(true)
	state.hands[0].slots[0] = catalog["imitate"].duplicate(true)
	state.hands[0].slots[2] = catalog["mend"].duplicate(true)
	state.hands[0].slots[6] = catalog["mend"].duplicate(true)
	state.hands[1].slots[4] = catalog["vitalshot"].duplicate(true)
	for slot in range(RuneDefinitions.SLOT_COUNT):
		state.place_rune(0, slot, slot)
		state.play_computer_turn()
	screen.call("_refresh_view")

	var action: Button = screen.get("action_button")
	action.pressed.emit()
	var menu := screen.get_node_or_null("RuneChoice") as PopupMenu
	checks["Imitate pauses even with one eligible rune"] = (
		menu != null and menu.item_count == 2 and menu.get_item_text(1) == "Slot 5 · Vital Shot"
		and action.disabled and state.resolution_index == 0
	)
	if menu == null:
		return
	menu.hide()
	var original_time_scale := Engine.time_scale
	Engine.time_scale = 10.0
	await tree.create_timer(1.2).timeout
	Engine.time_scale = original_time_scale
	checks["dismissing Imitate's menu leaves the pair paused"] = menu.visible and state.resolution_index == 0
	if not menu.visible:
		return
	menu.id_pressed.emit(0)
	menu.hide()
	checks["selecting an Imitate target resumes the pair"] = (
		state.resolution_index == 1 and RuneDefinitions.key(state.placement.boards[0][0]) == "vitalshot"
	)
	var combos := screen.find_child("PlayerCombos", true, false)
	checks["replica keeps completed Mind bonuses visible"] = (
		combos.get_node("Progress/MindFamily").text.contains("3/3")
		and combos.get_node("Progress/MindSlots").text.contains("2/2")
	)
	await _wait_for_resolution(screen, tree, checks, "Imitate round")

static func _check_event_log(screen: Control, tree: SceneTree, checks: Dictionary) -> void:
	var state: GameState = screen.get("game_state")
	var preview: RichTextLabel = screen.get("event_label")
	var scroll := preview.get_v_scroll_bar()
	checks["battle log follows latest entries"] = scroll.max_value > scroll.page and is_equal_approx(scroll.value, scroll.max_value - scroll.page)

	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.position = preview.get_global_rect().get_center()
	wheel.global_position = wheel.position
	wheel.pressed = true
	tree.root.push_input(wheel, true)
	await tree.process_frame
	var review_position := scroll.value
	checks["mouse wheel browses older battle events"] = review_position < scroll.max_value - scroll.page

	state.event_log.record("test", "Interaction recorded while reviewing [earlier events].")
	screen.call("_refresh_event_log")
	await tree.process_frame
	checks["new events preserve the review position"] = is_equal_approx(scroll.value, review_position)
	scroll.value = scroll.max_value - scroll.page
	state.event_log.record("test", "Interaction recorded after scrolling back to the end.")
	screen.call("_refresh_event_log")
	await tree.process_frame
	checks["battle log resumes following at the bottom"] = is_equal_approx(scroll.value, scroll.max_value - scroll.page)

	var open_log := screen.find_child("OpenBattleLog", true, false) as Button
	var dialog: AcceptDialog = screen.get("event_log_dialog")
	var detail: RichTextLabel = screen.get("event_detail")
	open_log.pressed.emit()
	await tree.process_frame
	var detail_scroll := detail.get_v_scroll_bar()
	checks["expanded log keeps every event and supports copying"] = (
		dialog.visible and detail.selection_enabled and detail_scroll.max_value > detail_scroll.page
		and detail.get_parsed_text() == "\n".join(state.event_log.messages())
	)
	dialog.hide()

static func _wait_for_resolution(screen: Control, tree: SceneTree, checks: Dictionary, prefix: String, verify_timing: bool = false) -> void:
	var state: GameState = screen.get("game_state")
	var started_at := Time.get_ticks_msec()
	var original_time_scale := Engine.time_scale
	var pair_count := state.resolution_route.size()
	var observed := 0
	var elapsed_game_time := 0.0
	var previous_resources: Array = state.resources.duplicate(true)
	checks[prefix + " starts resolving"] = state.phase == GameState.Phase.RESOLVE and state.resolution_index == 1 and state.last_result.is_empty()
	checks[prefix + " cards remain in play"] = state.hands[0].hand_count() == 3 and state.hands[1].hand_count() == 3
	# Even programmatic presses cannot restart resolution or play another rune.
	screen.get("action_button").pressed.emit()
	screen.call("_on_hand_pressed", 7)
	checks[prefix + " duplicate input ignored"] = state.resolution_index == 1 and state.phase == GameState.Phase.RESOLVE
	if not verify_timing:
		Engine.time_scale = 40.0
	while state.phase == GameState.Phase.RESOLVE:
		await tree.process_frame
		elapsed_game_time += tree.root.get_process_delta_time()
		if state.phase != GameState.Phase.RESOLVE:
			break
		if state.resolution_index != observed:
			checks[prefix + " sequential activation %d" % state.resolution_index] = state.resolution_index == observed + 1
			observed = state.resolution_index
			var event: Dictionary = screen.get("active_activation")
			checks[prefix + " paired highlight %d" % observed] = _highlights_match(screen, event) and _boards_match(screen)
			checks[prefix + " locked controls %d" % observed] = screen.get("action_button").disabled and screen.get("hand_row").get_child(0).disabled
			checks[prefix + " live log %d" % observed] = screen.get("event_label").get_parsed_text().contains("Activation %d:" % observed)
			var all_skipped := true
			for effect in event["effects"]:
				checks["%s shows player %d's result at %d" % [prefix, effect["player"], observed]] = screen.get("status_label").text.contains(effect["message"])
				all_skipped = all_skipped and (effect["fizzled"] or effect["cancelled"])
			if observed > 1 and all_skipped:
				checks[prefix + " skipped pair leaves resources unchanged %d" % observed] = state.resources == previous_resources
			for player in range(2):
				var resources := screen.find_child("PlayerResources" if player == 0 else "ComputerResources", true, false)
				var mana_meter := resources.get_node("MANA")
				checks[prefix + " mana meter %d/%d" % [observed, player]] = mana_meter.get_child(0).text == "MANA  %02d" % state.resources[player]["mana"] and mana_meter.get_child(1).value == clampi(int(state.resources[player]["mana"]), 0, 100)
			previous_resources = state.resources.duplicate(true)
			if verify_timing and observed == 2:
				checks["one-second activation interval"] = elapsed_game_time >= 0.95
				# Check the real default delay once, then accelerate the remaining
				# animation so the smoke suite does not wait for two full rounds.
				Engine.time_scale = 40.0
		if Time.get_ticks_msec() - started_at > 10000:
			checks[prefix + " animation timeout"] = false
			break
	Engine.time_scale = original_time_scale
	checks[prefix + " all pairs shown"] = observed == pair_count
	checks[prefix + " highlight cleared"] = screen.get("active_activation").is_empty()
	await tree.process_frame

static func _highlights_match(screen: Control, event: Dictionary) -> bool:
	var expected_borders := {}
	for effect in event["effects"]:
		if not effect.get("skipped", false):
			expected_borders[effect["player"]] = 2 if effect["cancelled"] else 3
	for player in range(2):
		var row := screen.find_child("PlayerBoard" if player == 0 else "ComputerBoard", true, false)
		for slot in row.get_children():
			var style: StyleBoxFlat = slot.get_theme_stylebox("panel")
			var expected := int(expected_borders.get(player, 1)) if slot.name == "Slot%d" % (int(event["slot"]) - 1) else 1
			if style.border_width_left != expected:
				return false
	return true

static func _check_lie_views(screen: Control, tree: SceneTree, checks: Dictionary) -> void:
	var state := GameState.new()
	screen.set("game_state", state)
	state.start_match()
	state.confirm_reroll_phase()
	var runes := RuneDefinitions.catalog()
	for player in range(2):
		state.hands[player].slots[0] = runes["lie"].duplicate(true)
		state.hands[player].slots[1] = runes["oddstrike"].duplicate(true)
	state.place_rune(0, 0, 0)
	state.play_computer_turn()
	state.place_rune(0, 1, 1)
	screen.call("_refresh_view")
	await tree.process_frame
	await tree.process_frame
	var own_board := screen.find_child("PlayerBoard", true, false)
	var enemy_board := screen.find_child("ComputerBoard", true, false)
	var decoy: Dictionary = state.placement.boards[0][1]["disguise"]
	var caption := own_board.get_node_or_null("Slot1/CardFace/DisguiseOverlay/Caption") as Label
	checks["private overlay names the displayed decoy and fits on the card"] = (
		caption != null and caption.text == "Opponent sees\n%s" % decoy["name"]
		and own_board.get_node("Slot1").get_global_rect().encloses(caption.get_global_rect())
	)
	checks["enemy board shows the decoy face and tooltip without a private overlay"] = (
		_boards_match(screen) and enemy_board.get_node("Slot1").tooltip_text.begins_with(state.board_for_viewer(1, 0)[1]["name"])
		and not enemy_board.has_node("Slot1/CardFace/DisguiseOverlay")
	)
	checks["disguised placements fit the battle layout"] = _combos_match(screen) and _hand_cards_match(screen)
	state.phase = GameState.Phase.RESOLVE
	screen.call("_refresh_view")
	await tree.process_frame
	await tree.process_frame
	own_board = screen.find_child("PlayerBoard", true, false)
	checks["resolution removes the Lie overlay and shows actual faces"] = (
		_boards_match(screen) and not own_board.has_node("Slot1/CardFace/DisguiseOverlay")
	)

static func _boards_match(screen: Control) -> bool:
	var state: GameState = screen.get("game_state")
	for player in range(2):
		var row := screen.find_child("PlayerBoard" if player == 0 else "ComputerBoard", true, false)
		if row == null or row.get_child_count() != RuneDefinitions.SLOT_COUNT:
			return false
		var board := state.board_for_viewer(player, 0)
		for slot_index in range(RuneDefinitions.SLOT_COUNT):
			var slot := row.get_node("Slot%d" % slot_index)
			if not slot.is_visible_in_tree() or not screen.get_global_rect().encloses(slot.get_global_rect()):
				return false
			var rune: Dictionary = board[slot_index] if not board.is_empty() else {}
			if rune.is_empty():
				var label: Label = slot.get_child(0)
				if not label.text.contains("+"):
					return false
			else:
				var face: VBoxContainer = slot.get_node("CardFace")
				if not _face_matches(face, rune, slot.get_global_rect()):
					return false
	return true

static func _combos_match(screen: Control) -> bool:
	var state: GameState = screen.get("game_state")
	var descriptions := {
		"body": ["Slots 3 & 5", "+10 Mana", "+8 Sanity"],
		"soul": ["Slot 4", "+8 Sanity", "10 Physical Damage"],
		"mind": ["Slots 1 & 7", "+7 Life", "Steal Up to 10 Mana"],
		"generic": ["Slots 2 & 6", "+15 Shield", "+5 Life, +5 Mana, +4 Sanity"],
	}
	for player in range(2):
		var panel := screen.find_child("PlayerCombos" if player == 0 else "ComputerCombos", true, false) as Control
		if panel == null or not panel.is_visible_in_tree() or not screen.get_global_rect().encloses(panel.get_global_rect()):
			return false
		var board := state.board_for_viewer(player, 0)
		for family in descriptions:
			var description: Array = descriptions[family]
			var family_count := mini(PlacementBonuses.count_family(board, family), 3)
			var slots: Array = PlacementBonuses.BONUS_SLOTS[family]
			var slot_count := PlacementBonuses.count_matching_slots(board, family, slots)
			var family_label := panel.get_node_or_null("Progress/%sFamily" % family.capitalize()) as Label
			var slot_label := panel.get_node_or_null("Progress/%sSlots" % family.capitalize()) as Label
			if family_label == null or slot_label == null:
				return false
			var expected_family := "%d/3  ·  %s%s" % [family_count, description[1], "  ✓" if family_count == 3 else ""]
			var expected_slots := "%s  ·  %d/%d  ·  %s%s" % [description[0], slot_count, slots.size(), description[2], "  ✓" if slot_count == slots.size() else ""]
			if family_label.text != expected_family or slot_label.text != expected_slots:
				return false
	return true

static func _hand_cards_match(screen: Control) -> bool:
	var state: GameState = screen.get("game_state")
	var hand: HBoxContainer = screen.get("hand_row")
	var card_index := 0
	for rune in state.hands[0].slots:
		if rune.is_empty():
			continue
		var button: Button = hand.get_child(card_index)
		var face: VBoxContainer = button.get_node("CardMargin/CardFace")
		if not screen.get_global_rect().encloses(button.get_global_rect()) or not _face_matches(face, rune, button.get_global_rect()):
			return false
		card_index += 1
	return card_index == hand.get_child_count()

static func _face_matches(face: VBoxContainer, rune: Dictionary, card_rect: Rect2) -> bool:
	var family: Label = face.get_node("Heading/Family")
	var title: Label = face.get_node("Title")
	var effect: Label = face.get_node("Effect")
	var cost: Label = face.get_node("Cost")
	var face_rect := face.get_global_rect()
	var family_rect := family.get_global_rect()
	return (
		family.text == str(rune["family"]).capitalize()
		and family.is_visible_in_tree()
		and face_rect.encloses(family_rect)
		and absf(family_rect.get_center().x - face_rect.get_center().x) <= 1.0
		and family_rect.end.y <= title.get_global_rect().position.y
		and title.text == str(rune["name"])
		and effect.text == str(rune["text"])
		and effect.is_visible_in_tree()
		and not cost.text.is_empty()
		and card_rect.encloses(face_rect)
		and card_rect.encloses(effect.get_global_rect())
		and card_rect.encloses(cost.get_global_rect())
		and effect.size.y >= effect.get_minimum_size().y
	)
