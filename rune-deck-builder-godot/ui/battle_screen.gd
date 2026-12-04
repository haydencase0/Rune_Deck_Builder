extends Control

const INK := Color("#eee4d1")
const MUTED := Color("#aaa08f")
const DIM := Color("#766f64")
const BRASS := Color("#c2a16d")
const FELT := Color("#171b1c")
const DEEP := Color("#0d1011")
const HEALTH := Color("#bd7169")
const MANA := Color("#749db7")
const SANITY := Color("#a18db8")
const SHIELD := Color("#91aaa0")
const ACTIVATION_PAUSE_SECONDS := 1.0
const COMPUTER_STRATEGY_NAMES := {
	ComputerPlayer.Strategy.FIRST_AVAILABLE: "First available",
	ComputerPlayer.Strategy.SLOT_BONUSES: "Slot bonuses",
	ComputerPlayer.Strategy.FAMILY_BONUSES: "Family bonuses",
	ComputerPlayer.Strategy.DAMAGE: "Damage",
}
const COMBO_REWARDS := {
	"body": ["+10 Mana", "+8 Sanity"],
	"soul": ["+8 Sanity", "10 Physical Damage"],
	"mind": ["+7 Life", "Steal Up to 10 Mana"],
	"generic": ["+%d Shield" % PlacementBonuses.SHIELD_AMOUNT, "+5 Life, +5 Mana, +4 Sanity"],
}

var game_state: GameState
var status_label: Label
var event_label: RichTextLabel
var event_detail: RichTextLabel
var event_log_dialog: AcceptDialog
var shown_events := ""
var hand_row: HBoxContainer
var battle_row: HBoxContainer
var opponent_hand_label: Label
var opponent_model_label: Label
var opponent_fan: HBoxContainer
var hand_title: Label
var reroll_label: Label
var footer_label: Label
var round_label: Label
var action_button: Button
var phase_labels: Array[Label] = []
var active_activation: Dictionary = {}
var choosing := false

func _ready() -> void:
	game_state = GameState.new(1842)
	game_state.start_match()
	_build_ui()
	_refresh_view()

func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = Color("#0a0b0d")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	add_child(margin)

	var desk := PanelContainer.new()
	desk.add_theme_stylebox_override("panel", _box(Color("#171b1c"), Color("#8f7048"), 2, 16))
	margin.add_child(desk)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 6)
	desk.add_child(content)
	content.add_child(_top_bar())
	content.add_child(_phase_banner())
	content.add_child(_opponent_hand())
	content.add_child(_battle_area())
	content.add_child(_status_line())
	content.add_child(_player_area())
	content.add_child(_footer())

func _top_bar() -> Control:
	var bar := HBoxContainer.new()
	bar.custom_minimum_size.y = 32
	bar.add_theme_constant_override("separation", 18)
	var brand := VBoxContainer.new()
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	brand.add_child(_label("◉  THE MIRROR ARCHIVE", 16, BRASS))
	brand.add_child(_label("LOCAL RULES PROTOTYPE  ·  SEED %d" % game_state.match_seed, 9, DIM))
	bar.add_child(brand)
	round_label = _label("", 10, MUTED)
	round_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bar.add_child(round_label)
	var opponent_controls := HBoxContainer.new()
	opponent_controls.alignment = BoxContainer.ALIGNMENT_END
	opponent_controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var strategy := OptionButton.new()
	strategy.name = "ComputerStrategy"
	for id in COMPUTER_STRATEGY_NAMES:
		strategy.add_item("CPU: " + COMPUTER_STRATEGY_NAMES[id], id)
	strategy.add_theme_font_size_override("font_size", 11)
	strategy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	strategy.item_selected.connect(func(index: int) -> void:
		if not game_state.computer.set_strategy(strategy.get_item_id(index)):
			strategy.select(0)
			game_state.computer.set_strategy(ComputerPlayer.Strategy.FIRST_AVAILABLE)
			status_label.text = "PLACEMENT MODEL UNAVAILABLE"
		opponent_model_label.text = _opponent_model_text()
	)
	opponent_controls.add_child(strategy)
	bar.add_child(opponent_controls)
	return bar

func _phase_banner() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(Color("#111516"), Color("#3e4140"), 1, 5))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(row)
	for phase in ["REROLL", "PLACE", "RESOLVE", "OUTCOME"]:
		var label := _label(phase, 9, DIM)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.custom_minimum_size = Vector2(100, 22)
		row.add_child(label)
		phase_labels.append(label)
	_update_phase_labels()
	return panel

func _opponent_hand() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(Color("#101415"), Color("#353a3a"), 1, 5))
	var contents := HBoxContainer.new()
	contents.add_theme_constant_override("separation", 18)
	panel.add_child(contents)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	contents.add_child(row)
	opponent_hand_label = _label("", 9, MUTED)
	opponent_hand_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(opponent_hand_label)
	opponent_fan = HBoxContainer.new()
	opponent_fan.alignment = BoxContainer.ALIGNMENT_CENTER
	opponent_fan.add_theme_constant_override("separation", -3)
	row.add_child(opponent_fan)
	opponent_model_label = _label(_opponent_model_text(), 10, BRASS)
	opponent_model_label.name = "OpponentModel"
	opponent_model_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	contents.add_child(opponent_model_label)
	return panel

func _refresh_opponent_hand() -> void:
	opponent_model_label.text = _opponent_model_text()
	var count := game_state.hands[1].hand_count()
	var revealed := game_state.round_rules.revealed[0]
	opponent_hand_label.text = "ENEMY HAND  ·  %d RUNES%s" % [count, "  ·  SCRY" if revealed else ""]
	_clear_children(opponent_fan)
	for rune in game_state.hands[1].slots:
		if rune.is_empty():
			continue
		var card := Label.new()
		card.text = rune["name"] if revealed else "✦"
		card.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		card.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		card.custom_minimum_size = Vector2(26, 22)
		card.add_theme_font_size_override("font_size", 10 if revealed else 12)
		card.add_theme_color_override("font_color", Color("#9b6b63"))
		card.add_theme_stylebox_override("normal", _box(_rune_color(rune) if revealed else Color("#542d42"), Color("#8f7048"), 1, 5))
		if revealed:
			card.add_theme_color_override("font_color", INK)
			card.tooltip_text = rune["text"]
		opponent_fan.add_child(card)

func _battle_area() -> Control:
	battle_row = HBoxContainer.new()
	battle_row.add_theme_constant_override("separation", 13)
	battle_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return battle_row

func _refresh_battle_area() -> void:
	_clear_children(battle_row)
	battle_row.add_child(_player_lane(0, false))
	battle_row.add_child(_mirror_spine())
	battle_row.add_child(_player_lane(1, true))

func _player_lane(player_index: int, opponent: bool) -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _box(Color("#111617"), Color("#4b5555") if opponent else Color("#536b78"), 1, 5))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	var head := HBoxContainer.new()
	var name := _label("COMPUTER" if opponent else "YOUR KEEPER", 14, INK)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name)
	var conditions := _conditions(player_index)
	if not conditions.is_empty():
		head.add_child(_label(conditions, 9, MUTED))
	head.add_child(_label("%d / 7 PLACED" % _placed_count(player_index), 9, DIM))
	column.add_child(head)
	column.add_child(_resources(player_index))
	column.add_child(_board(player_index, opponent))
	column.add_child(_combos(player_index, opponent))
	return panel

func _opponent_model_text() -> String:
	return "CPU · " + COMPUTER_STRATEGY_NAMES[game_state.computer.get_strategy()]

func _conditions(player: int) -> String:
	var resources: Dictionary = game_state.resources[player]
	var labels := PackedStringArray()
	if player == PlacementController.PLAYER_ONE and game_state.round_rules.disguise_next[player]:
		labels.append("LIE READY")
	if resources.get("bleeding", false):
		labels.append("BLEEDING")
	for key in ["ward", "predict"]:
		if resources.get(key, 0) > 0:
			labels.append("%s %d" % [key.to_upper(), resources[key]])
	var physical := int(resources.get("frost_physical", 0))
	var psychic := int(resources.get("frost_psychic", 0))
	if physical > 0 or psychic > 0:
		labels.append("FROST %d/%d" % [physical, psychic])
	if game_state.phase == GameState.Phase.RESOLVE:
		if game_state.round_rules.burn[player] > 0:
			labels.append("BURN %d" % game_state.round_rules.burn[player])
		if game_state.round_rules.omnipotent[player]:
			labels.append("OMNIPOTENCE")
	return " · ".join(labels)

func _resources(player_index: int) -> Control:
	var row := HBoxContainer.new()
	row.name = "PlayerResources" if player_index == 0 else "ComputerResources"
	row.add_theme_constant_override("separation", 10)
	var resource: Dictionary = game_state.resources[player_index]
	row.add_child(_meter("HEALTH", int(resource["health"]), 100, HEALTH))
	row.add_child(_meter("MANA", int(resource["mana"]), 100, MANA))
	row.add_child(_meter("SANITY", int(resource["sanity"]), 100, SANITY))
	var shield := int(resource.get("shield", 0))
	row.add_child(_meter("SHIELD", shield, maxi(shield, PlacementBonuses.SHIELD_AMOUNT), SHIELD))
	return row

func _meter(title: String, value: int, maximum: int, color: Color) -> Control:
	var box := VBoxContainer.new()
	box.name = title
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var caption := _label("%s  %02d" % [title, value], 8, color)
	box.add_child(caption)
	var bar := ProgressBar.new()
	bar.min_value = 0
	bar.max_value = maximum
	bar.value = clampi(value, 0, maximum)
	bar.show_percentage = false
	bar.custom_minimum_size.y = 6
	bar.add_theme_stylebox_override("background", _box(Color("#080a0b"), Color("#343a39"), 1, 3))
	bar.add_theme_stylebox_override("fill", _box(color, color, 0, 3))
	box.add_child(bar)
	return box

func _board(player_index: int, opponent: bool) -> Control:
	var row := HBoxContainer.new()
	row.name = "ComputerBoard" if opponent else "PlayerBoard"
	row.add_theme_constant_override("separation", 5)
	if opponent:
		row.alignment = BoxContainer.ALIGNMENT_END
	var board := game_state.board_for_viewer(player_index, PlacementController.PLAYER_ONE)
	var resolving_slot := int(active_activation.get("slot", 0)) - 1
	var rune_cancelled := false
	var rune_skipped := false
	for effect in active_activation.get("effects", []):
		if effect["player"] == player_index:
			rune_cancelled = effect["cancelled"]
			rune_skipped = effect.get("skipped", false)
			break
	for display_slot in range(RuneDefinitions.SLOT_COUNT):
		var slot_index := RuneDefinitions.SLOT_COUNT - 1 - display_slot if opponent else display_slot
		var slot := PanelContainer.new()
		slot.name = "Slot%d" % slot_index
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.custom_minimum_size = Vector2(76, 180)
		var rune: Dictionary = board[slot_index] if not board.is_empty() else {}
		var filled := not rune.is_empty()
		var color := _rune_color(rune)
		var resolving: bool = filled and game_state.phase == GameState.Phase.RESOLVE and slot_index == resolving_slot
		var active := resolving and not rune_cancelled and not rune_skipped
		var border := Color("#91744d") if filled else Color("#424847")
		var border_width := 1
		if active:
			color = color.lightened(0.18)
			border = BRASS
			border_width = 3
		elif resolving and rune_cancelled:
			color = color.darkened(0.35)
			border = HEALTH
			border_width = 2
		var style := _box(color, border, border_width, 4)
		style.content_margin_left = 6
		style.content_margin_right = 6
		if active:
			style.shadow_color = Color(BRASS, 0.6)
			style.shadow_size = 8
		slot.add_theme_stylebox_override("panel", style)
		if filled:
			slot.tooltip_text = "%s\n%s" % [rune.get("name", "Rune"), rune.get("text", "")]
			if rune.has("bonus_identity"):
				var identity := RuneDefinitions.bonus_identity(rune)
				slot.tooltip_text += "\n\nCounts as %s (%s) for board bonuses." % [identity["name"], identity["family"].capitalize()]
			if rune.has("constrained_to"):
				slot.tooltip_text += "\n\nFizzled by Constrain."
			var face := _card_face(rune, slot_index, true)
			if not opponent and game_state.phase == GameState.Phase.PLACE and rune.has("disguise"):
				face.add_child(_disguise_overlay(rune["disguise"]))
			slot.add_child(face)
		else:
			var label := _label("%02d\n+" % [slot_index + 1], 12, DIM)
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			slot.add_child(label)
		row.add_child(slot)
	return row

func _disguise_overlay(disguise: Dictionary) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "DisguiseOverlay"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := _box(DEEP, BRASS, 1, 3)
	style.content_margin_left = 3
	style.content_margin_right = 3
	style.content_margin_top = 1
	style.content_margin_bottom = 1
	panel.add_theme_stylebox_override("panel", style)
	var caption := _label("Opponent sees\n%s" % disguise["name"], 9, BRASS)
	caption.name = "Caption"
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(caption)
	return panel

func _combos(player_index: int, opponent: bool) -> Control:
	var panel := PanelContainer.new()
	panel.name = "ComputerCombos" if opponent else "PlayerCombos"
	panel.add_theme_stylebox_override("panel", _box(Color("#101415"), Color("#353a3a"), 1, 4))
	var grid := GridContainer.new()
	grid.name = "Progress"
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 3)
	panel.add_child(grid)
	grid.add_child(_label("COMBOS", 10, BRASS))
	grid.add_child(_label("FAMILY BONUS", 10, MUTED))
	grid.add_child(_label("SLOT BONUS", 10, MUTED))
	var board := game_state.board_for_viewer(player_index, PlacementController.PLAYER_ONE)
	var target := PlacementBonuses.FAMILY_THRESHOLD
	for family in COMBO_REWARDS:
		var family_name: String = family.capitalize()
		var rewards: Array = COMBO_REWARDS[family]
		var family_count := mini(PlacementBonuses.count_family(board, family), target)
		var slots: Array = PlacementBonuses.BONUS_SLOTS[family]
		var slot_count := PlacementBonuses.count_matching_slots(board, family, slots)
		var slot_numbers := PackedStringArray()
		for slot in slots:
			slot_numbers.append(str(slot))
		var requirement := "%s %s" % ["Slot" if slots.size() == 1 else "Slots", " & ".join(slot_numbers)]
		grid.add_child(_label(family_name, 12, INK))
		var family_progress := _combo_label("%d/%d  ·  %s" % [family_count, target, rewards[0]], family_count == target)
		family_progress.name = family_name + "Family"
		grid.add_child(family_progress)
		var slot_progress := _combo_label("%s  ·  %d/%d  ·  %s" % [requirement, slot_count, slots.size(), rewards[1]], slot_count == slots.size())
		slot_progress.name = family_name + "Slots"
		grid.add_child(slot_progress)
	return panel

func _combo_label(text: String, complete: bool) -> Label:
	var label := _label(text + "  ✓" if complete else text, 12, BRASS if complete else INK)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label

func _mirror_spine() -> Control:
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 58
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 7)
	box.add_child(_label("◇", 18, BRASS))
	var glass := ColorRect.new()
	glass.custom_minimum_size = Vector2(3, 145)
	glass.color = Color("#7898a0")
	glass.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(glass)
	var caption := _label("MIRROR", 8, Color("#9fb5ba"))
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(caption)
	box.add_child(_label("◇", 18, BRASS))
	return box

func _status_line() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(Color("#111415"), Color("#805e40"), 1, 4))
	status_label = _label("THE MIRROR OPENS  ·  DRAW TEN RUNES, THEN SHAPE YOUR HAND", 10, MUTED)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.custom_minimum_size.y = 26
	panel.add_child(status_label)
	return panel

func _player_area() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(Color("#121718"), Color("#536b78"), 1, 5))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	var header := HBoxContainer.new()
	hand_title = _label("", 15, INK)
	hand_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(hand_title)
	reroll_label = _label("", 9, MUTED)
	header.add_child(reroll_label)
	column.add_child(header)
	hand_row = HBoxContainer.new()
	hand_row.add_theme_constant_override("separation", 6)
	hand_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hand_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hand_scroll := ScrollContainer.new()
	hand_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	hand_scroll.follow_focus = true
	hand_scroll.add_child(hand_row)
	column.add_child(hand_scroll)
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 12)
	controls.add_child(_event_log_panel())
	action_button = Button.new()
	action_button.text = "SEAL DRAW  ↗"
	action_button.custom_minimum_size = Vector2(145, 30)
	action_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	action_button.add_theme_color_override("font_color", Color("#211c15"))
	action_button.add_theme_stylebox_override("normal", _box(BRASS, Color("#d6b87c"), 1, 3))
	action_button.pressed.connect(_on_action_pressed)
	controls.add_child(action_button)
	column.add_child(controls)
	return panel

func _refresh_hand() -> void:
	if not hand_row: return
	_clear_children(hand_row)
	var placement_slot := _human_placement_slot()
	for index in range(game_state.hands[0].slots.size()):
		var rune: Dictionary = game_state.hands[0].slots[index]
		if rune.is_empty(): continue
		var button := Button.new()
		button.tooltip_text = "%s\n%s" % [rune.get("name", "Rune"), rune.get("text", "")]
		button.custom_minimum_size = Vector2(124, 204)
		button.focus_mode = Control.FOCUS_ALL
		var selected := game_state.phase == GameState.Phase.REROLL and game_state.hands[0].reroll_selection.has(index)
		var color := _rune_color(rune)
		button.add_theme_stylebox_override("normal", _box(color.lightened(0.12) if selected else color, BRASS if selected else Color("#806c4d"), 2 if selected else 1, 4))
		button.add_theme_stylebox_override("hover", _box(color.lightened(0.15), BRASS, 2, 4))
		button.add_theme_stylebox_override("disabled", _box(color.darkened(0.12), Color("#55534b"), 1, 4))
		if game_state.phase == GameState.Phase.REROLL:
			button.disabled = not selected and _rerolls_remaining() == 0
		else:
			var issue := game_state.placement_issue(0, index, placement_slot)
			button.disabled = not issue.is_empty()
			if button.disabled and game_state.phase == GameState.Phase.PLACE and RuneDefinitions.FINISHERS.has(RuneDefinitions.key(rune)):
				button.tooltip_text += "\n\n" + issue
		var margin := MarginContainer.new()
		margin.name = "CardMargin"
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for side in ["left", "right", "top", "bottom"]:
			margin.add_theme_constant_override("margin_" + side, 8)
		margin.add_child(_card_face(rune, index, false))
		button.add_child(margin)
		button.pressed.connect(_on_hand_pressed.bind(index))
		hand_row.add_child(button)

func _card_face(rune: Dictionary, index: int, compact: bool) -> VBoxContainer:
	var face := VBoxContainer.new()
	face.name = "CardFace"
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.add_theme_constant_override("separation", 3)
	var heading := HBoxContainer.new()
	heading.name = "Heading"
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_constant_override("separation", 2 if compact else 4)
	var number := _label("%02d" % [index + 1], 9, MUTED)
	number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var family := _label(str(rune.get("family", "generic")).capitalize(), 9 if compact else 11, INK)
	family.name = "Family"
	family.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	family.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	family.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var symbol := _label(str(rune.get("symbol", "◇")), 16, BRASS)
	symbol.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var edge_width := maxf(number.get_minimum_size().x, symbol.get_minimum_size().x)
	number.custom_minimum_size.x = edge_width
	symbol.custom_minimum_size.x = edge_width
	heading.add_child(number)
	heading.add_child(family)
	heading.add_child(symbol)
	face.add_child(heading)
	var title := _label(str(rune.get("name", "Rune")), 12 if compact else 13, INK)
	title.name = "Title"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.custom_minimum_size.y = 24
	face.add_child(title)
	var divider := HSeparator.new()
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.add_child(divider)
	var description := str(rune.get("text", ""))
	var effect_size := 11
	if compact:
		effect_size = 9 if description.length() > 70 else 10
	var effect := _label(description, effect_size, INK)
	effect.name = "Effect"
	effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	effect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	face.add_child(effect)
	var costs: Array[String] = []
	var cost: Dictionary = rune.get("cost", {})
	for resource in ["health", "mana", "sanity"]:
		var amount := int(cost.get(resource, 0))
		if amount > 0:
			costs.append("%d %s" % [amount, str(resource).capitalize()])
	var cost_label := _label("Free" if costs.is_empty() else ("\n" if compact else " · ").join(costs), 10, BRASS)
	cost_label.name = "Cost"
	cost_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	face.add_child(cost_label)
	return face

func _rune_color(rune: Dictionary) -> Color:
	return {"body": Color("#482d31"), "soul": Color("#263b45"), "mind": Color("#3c3047"), "generic": Color("#3d382b")}.get(str(rune.get("family", "generic")), Color("#252a2b"))

func _footer() -> Control:
	footer_label = _label("", 8, DIM)
	footer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return footer_label

func _event_log_panel() -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := _box(Color("#101415"), Color("#353a3a"), 1, 4)
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	panel.add_theme_stylebox_override("panel", style)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	var open_log := Button.new()
	open_log.name = "OpenBattleLog"
	open_log.text = "Battle Log ↗"
	open_log.tooltip_text = "Open the full battle log."
	open_log.pressed.connect(_open_event_log)
	row.add_child(open_log)
	event_label = _event_view(38, 11)
	row.add_child(event_label)

	event_log_dialog = AcceptDialog.new()
	event_log_dialog.title = "Battle Log"
	event_log_dialog.ok_button_text = "Close"
	event_detail = _event_view(390, 14)
	event_detail.custom_minimum_size.x = 780
	event_log_dialog.add_child(event_detail)
	add_child(event_log_dialog)
	return panel

func _event_view(height: int, font_size: int) -> RichTextLabel:
	var view := RichTextLabel.new()
	view.custom_minimum_size.y = height
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	view.scroll_following = true
	view.selection_enabled = true
	view.focus_mode = Control.FOCUS_ALL
	view.add_theme_color_override("default_color", INK)
	view.add_theme_font_size_override("normal_font_size", font_size)
	return view

func _open_event_log() -> void:
	event_log_dialog.popup_centered()
	event_detail.grab_focus()

func _refresh_event_log() -> void:
	var messages := "\n".join(game_state.event_log.messages())
	if messages == shown_events:
		return
	var appended := messages.begins_with(shown_events)
	var text := messages.substr(shown_events.length()) if appended else messages
	for view in [event_label, event_detail]:
		if not appended:
			view.clear()
		view.add_text(text)
	shown_events = messages

func _on_action_pressed() -> void:
	if choosing or game_state.phase == GameState.Phase.RESOLVE:
		return
	if game_state.phase == GameState.Phase.REROLL:
		game_state.confirm_reroll_phase()
	elif game_state.phase == GameState.Phase.PLACE and game_state.placement.current_player() == PlacementController.PLAYER_TWO:
		game_state.play_computer_turn(1)
		_advance_computer_turn()
	elif game_state.phase == GameState.Phase.PLACE and game_state.placement.is_complete():
		await _animate_resolution()
		return
	elif game_state.phase == GameState.Phase.OUTCOME:
		game_state.start_next_round()
	_refresh_view()

func _on_hand_pressed(index: int) -> void:
	if choosing or game_state.phase == GameState.Phase.RESOLVE:
		return
	if game_state.phase == GameState.Phase.REROLL:
		game_state.hands[0].select_for_reroll(index)
	elif game_state.phase == GameState.Phase.PLACE:
		var slot := _human_placement_slot()
		if not game_state.can_place_rune(0, index, slot):
			return
		if game_state.placement.current_player() == PlacementController.PLAYER_ONE:
			var reaction := game_state.riposte_index(1)
			if reaction != -1:
				game_state.place_rune(1, reaction, slot)
		if game_state.place_rune(0, index, slot):
			var options := game_state.constrain_options(0)
			if not options.is_empty():
				_refresh_view()
				var family: String = await _choose_option("Choose a rune family", options, true)
				game_state.choose_constrain_family(0, family)
			_advance_computer_turn()
	_refresh_view()

func _human_placement_slot() -> int:
	return game_state.placement.next_slot(game_state.placement.current_player()) if game_state.phase == GameState.Phase.PLACE and not game_state.placement.is_complete() else -1

func _advance_computer_turn() -> void:
	while game_state.placement.current_player() == PlacementController.PLAYER_TWO and game_state.riposte_index(0) == -1:
		if game_state.play_computer_turn(1) == 0:
			break

func _choose_option(title: String, options: Dictionary, require_selection: bool = false) -> Variant:
	choosing = true
	if event_log_dialog.visible:
		await event_log_dialog.visibility_changed
		await get_tree().process_frame
	var menu := PopupMenu.new()
	menu.name = "RuneChoice"
	var keys := options.keys()
	var selection: Array = [null if require_selection else keys[0]]
	menu.add_separator(title)
	for index in range(keys.size()):
		menu.add_item(options[keys[index]], index)
	menu.id_pressed.connect(func(id: int) -> void: selection[0] = keys[id])
	add_child(menu)
	while true:
		menu.popup_centered()
		await menu.popup_hide
		if selection[0] != null:
			break
		await get_tree().process_frame
	menu.queue_free()
	choosing = false
	return selection[0]

func _animate_resolution() -> void:
	if not game_state.begin_resolution():
		return
	while game_state.has_pending_activations():
		var options := game_state.resolution_options(0)
		var choice: Variant = null
		if not options.is_empty():
			var imitating := typeof(options.keys()[0]) == TYPE_INT
			var prompt := "Choose a rune to imitate" if imitating else "Choose a resource to damage"
			_refresh_view()
			status_label.text = prompt
			choice = await _choose_option(prompt, options, imitating)
		active_activation = game_state.resolve_next_activation(choice)
		_refresh_view()
		_pulse_active_cards()
		await get_tree().create_timer(ACTIVATION_PAUSE_SECONDS).timeout
		if not is_inside_tree():
			return
	active_activation = {}
	game_state.finish_resolution()
	_refresh_view()

func _pulse_active_cards() -> void:
	for effect in active_activation["effects"]:
		if effect["cancelled"] or effect.get("skipped", false):
			continue
		var board_name := "PlayerBoard" if int(effect["player"]) == 0 else "ComputerBoard"
		var board := battle_row.find_child(board_name, true, false)
		var slot: PanelContainer = board.get_node("Slot%d" % (int(active_activation["slot"]) - 1))
		var style: StyleBoxFlat = slot.get_theme_stylebox("panel")
		var pulse := slot.create_tween()
		pulse.tween_property(style, "shadow_size", 18, 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		pulse.tween_property(style, "shadow_size", 8, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _refresh_view() -> void:
	_refresh_battle_area()
	_refresh_hand()
	_refresh_opponent_hand()
	round_label.text = "ROUND %02d   —   ◇" % game_state.round_number
	hand_title.text = "YOUR HAND  ·  %d RUNES" % game_state.hands[0].hand_count()
	reroll_label.text = "REDRAWS LEFT  %d" % _rerolls_remaining() if game_state.phase == GameState.Phase.REROLL else ""
	footer_label.text = "DECK %d  ·  DISCARD %d     |     PAIRED ACTIVATIONS  ·  1 2 3 4 5 6 7  ·  RETURN 7 6 5 4 3 2 1" % [game_state.decks[0].cards_remaining(), game_state.decks[0].discard_pile.size()]
	_refresh_event_log()
	_update_phase_labels()
	match game_state.phase:
		GameState.Phase.REROLL:
			if _rerolls_remaining() == 0:
				status_label.text = "REDRAW LIMIT REACHED  ·  UNSELECT A CARD TO CHANGE YOUR PICKS, OR SEAL DRAW"
			else:
				status_label.text = "ROUND %02d  ·  SELECT UP TO %d CARDS TO REDRAW, THEN SEAL YOUR DRAW" % [game_state.round_number, HandManager.REROLL_LIMIT]
			action_button.text = "SEAL DRAW  ↗"
			action_button.disabled = false
		GameState.Phase.PLACE:
			var complete := game_state.placement.is_complete()
			var choosing_constrain := game_state.round_rules.pending_constrain == PlacementController.PLAYER_ONE
			if choosing_constrain:
				status_label.text = "CONSTRAIN  ·  CHOOSE BODY, MIND, OR SOUL"
			elif complete:
				status_label.text = "BOARDS COMPLETE  ·  RESOLVE THE ROUND"
			elif game_state.placement.current_player() == PlacementController.PLAYER_TWO:
				status_label.text = "COMPUTER TURN  ·  PLACE RIPOSTE OR CONTINUE"
			else:
				status_label.text = "YOUR TURN  ·  PLACE %d RUNE(S)" % game_state.placement.block_remaining
			var constrained_family := game_state.round_rules.constrained_families[0]
			if not choosing_constrain and not complete and not constrained_family.is_empty():
				status_label.text += "  ·  CONSTRAIN: %s OR GENERIC TO AVOID FIZZLING" % constrained_family.to_upper()
			var computer_turn := game_state.placement.current_player() == PlacementController.PLAYER_TWO
			action_button.text = "CONTINUE  ↗" if computer_turn else "RESOLVE ROUND  ↗"
			action_button.disabled = choosing_constrain or (not complete and not computer_turn)
		GameState.Phase.RESOLVE:
			var direction := "FORWARD" if int(active_activation.get("direction", 1)) == 1 else "RETURN"
			var messages := PackedStringArray()
			for effect in active_activation.get("effects", []):
				messages.append(effect["message"])
			status_label.text = "%s %02d/%02d  ·  SLOT %02d  ·  %s" % [direction, game_state.resolution_index, game_state.resolution_route.size(), int(active_activation.get("slot", 0)), "  ·  ".join(messages)]
			action_button.text = "RESOLVING..."
			action_button.disabled = true
		GameState.Phase.OUTCOME:
			status_label.text = "OUTCOME  ·  " + str(game_state.last_result.get("reason", "ROUND COMPLETE"))
			var can_continue: bool = game_state.last_result.get("result", "") == "continue"
			action_button.text = "NEXT ROUND  ↗" if can_continue else "MATCH COMPLETE"
			action_button.disabled = not can_continue

func _clear_children(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

func _update_phase_labels() -> void:
	var current: String = ["REROLL", "PLACE", "RESOLVE", "OUTCOME"][game_state.phase]
	for label in phase_labels:
		label.add_theme_color_override("font_color", BRASS if label.text == current else DIM)

func _placed_count(player_index: int) -> int:
	if game_state.placement.boards.is_empty(): return 0
	var count := 0
	for rune in game_state.placement.boards[player_index]:
		if not rune.is_empty(): count += 1
	return count

func _rerolls_remaining() -> int:
	return game_state.hands[0].rerolls_remaining()

func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label

func _box(fill: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 7
	style.content_margin_bottom = 7
	return style
