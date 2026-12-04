class_name RuneDefinitions
extends RefCounted

const SLOT_COUNT := 7
const RULES := {
	"starting_health": 100, "starting_mana": 0, "starting_sanity": 50,
	"hand_size": 10, "rerolls": 4, "bonus_rerolls": 3,
	"mana_limit": 100, "sanity_limit": 100
}
const FINISHERS := ["breakthemirror", "omnipotence", "mastermind"]
const FINISHER_OTHER_RUNES_REQUIRED := 3
const TEST_DECK_COPY_OVERRIDES := {"triplestrike": 3, "oddstrike": 4}
const PLACEMENT_ONLY := ["scry", "constrain", "counsel", "lie"]
const PLACEMENT_EFFECTS := ["boast", "drink", "scry", "constrain", "counsel", "lie"]
const ROWS := [
	["boast", "Boast", "ᛦ", "body", 1, 0, 0, "Gain 5 mana on placement and on each trigger."],
	["inspire", "Inspire", "ᛤ", "body", 1, 0, 0, "Gain 4 sanity."],
	["roar", "Roar", "ᚨ", "body", 3, 0, 0, "Opponent loses 5 mana and 2 sanity."],
	["triplestrike", "Triple Strike", "Ⅲ", "body", 3, 0, 0, "Deal 3 physical damage, or 5 with three of this rune on your board."],
	["oddstrike", "Odd Strike", "∴", "body", 3, 0, 0, "Slots 1, 3, 5. Deal 1 physical damage +2 per earlier Odd Strike trigger on your board this round (max 11)."],
	["riposte", "Riposte", "↶", "body", 3, 0, 0, "Place before the opposing rune to reflect its physical damage if it is Body."],
	["dodge", "Dodge", "ᚴ", "body", 3, 0, 0, "Avoid physical damage from the opposing rune in this slot."],
	["vitalshot", "Vital Shot", "⟐", "body", 7, 0, 0, "Deal 9 physical damage."],
	["blindstrike", "Blind Strike", "ᛪ", "body", 7, 0, 0, "Become a random rune from your board and trigger it. Soul: +5 mana. Mind: +2 sanity."],
	["ultimatum", "Ultimatum", "⚑", "body", 7, 0, 0, "Deal 13 damage if this is the only Ultimatum on either board. Otherwise deal 3."],
	["bloodlet", "Bloodlet", "ᛒ", "body", 13, 0, 0, "Bleed the foe for 7 life each round. If already bleeding, heal 5."],
	["breakthemirror", "Break the Mirror", "✧", "body", 0, 0, 0, "Slot 7 · %d other Body · Once per match. Deal 25 damage and skip the return pass." % FINISHER_OTHER_RUNES_REQUIRED],
	["drink", "Drink", "ᚢ", "soul", 0, 0, 0, "Gain 10 mana on placement and on each trigger."],
	["balance", "Balance", "⚖", "soul", 0, 10, 0, "Gain 7 health and 4 sanity."],
	["siphon", "Siphon", "ᛠ", "soul", 0, 5, 0, "Opponent loses 5 health and 2 sanity."],
	["frostshield", "Frost Shield", "❄", "soul", 0, 5, 0, "Block 5 physical and 4 psychic damage. Gain 10 mana if the mirrored rune hurts you."],
	["cancel", "Cancel", "⊘", "soul", 0, 5, 0, "Stop the mirrored rune for this pass. Its name and family still count."],
	["scry", "Scry", "◉", "soul", 0, 10, 0, "On placement, reveal the opponent's hand through the end of the round."],
	["swap", "Swap", "⇄", "soul", 0, 10, 0, "Exchange this rune with the opposing rune in this slot."],
	["ward", "Ward", "⬡", "soul", 0, 15, 0, "Prevent the next hit you would take."],
	["constrain", "Constrain", "⌑", "soul", 0, 15, 0, "On place, pick a family. Foe's next rune fizzles unless matched or Generic."],
	["burn", "Burn", "ᛲ", "soul", 0, 15, 0, "Deal 1 magic damage each time an opposing rune triggers this round."],
	["chainlightning", "Chain Lightning", "ϟ", "soul", 0, 25, 0, "Deal 2 magic damage per rune in the foe's largest family, counting ties."],
	["omnipotence", "Omnipotence", "✦", "soul", 0, 0, 0, "Slot 7 · %d other Soul · Once per match. Gain 25 mana. Your hits turn magic. Magic hits double." % FINISHER_OTHER_RUNES_REQUIRED],
	["counsel", "Counsel", "ᚾ", "mind", 0, 0, 1, "Gain 10 mana on placement."],
	["mend", "Mend", "ᛗ", "mind", 0, 0, 1, "Restore 7 health."],
	["outwit", "Outwit", "ᛯ", "mind", 0, 0, 2, "Deal 5 psychic damage and drain 5 mana."],
	["calculatedstrike", "Calculated Strike", "⊕", "mind", 0, 0, 2, "Opposing Body: 3 physical damage. Soul: drain 5 mana. Mind: steal 4 sanity."],
	["echo", "Echo", "≪", "mind", 0, 0, 2, "Repeat the last rune effect that triggered on your board."],
	["traumatize", "Traumatize", "⋇", "mind", 0, 0, 2, "Steal sanity equal to the last damage your opponent dealt to you."],
	["investigate", "Investigate", "⌕", "mind", 0, 0, 4, "Draw one extra rune at the start of the next round."],
	["predict", "Predict", "⟡", "mind", 0, 0, 4, "Prevent the next psychic hit from the opponent."],
	["lie", "Lie", "ᛟ", "mind", 0, 0, 4, "Your next rune appears as a random decoy until resolution. Carries into the next round."],
	["imitate", "Imitate", "≋", "mind", 0, 0, 6, "Choose an opposing rune. Become its replica and trigger it. Pay both costs."],
	["negate", "Negate", "±", "mind", 0, 0, 6, "Invert the opposing rune's damage and resource gains or losses."],
	["mastermind", "Mastermind", "◆", "mind", 0, 0, 0, "Slot 7 · %d other Mind · Once per match. Gain 25 sanity. Hit a chosen stat for your lead." % FINISHER_OTHER_RUNES_REQUIRED],
	["bite", "Bite", "ᛋ", "generic", 0, 0, 0, "Deal 1 physical damage and gain 1 health."],
	["bandage", "Bandage", "᛭", "generic", 0, 0, 0, "Restore 7 health."],
	["ponder", "Ponder", "◇", "generic", 0, 0, 0, "Gain 5 mana."],
	["poison", "Poison", "ᛝ", "generic", 0, 0, 0, "Opponent loses 10 mana."],
	["blind", "Blind", "ᚧ", "generic", 0, 0, 0, "Opponent loses 2 sanity."],
	["study", "Study", "ᛈ", "generic", 0, 0, 0, "Gain 4 sanity."],
	["mirror", "Mirror", "◈", "generic", 4, 5, 4, "Copy the opposing rune's effect at triple strength."]
]

static func catalog() -> Dictionary:
	var runes := {}
	for row in ROWS:
		runes[row[0]] = {
			"key": row[0], "id": row[0], "name": row[1], "symbol": row[2], "mark": row[2],
			"family": row[3], "cost": {"health": row[4], "mana": row[5], "sanity": row[6]}, "text": row[7]
		}
	return runes

static func key(rune: Dictionary) -> String:
	return str(rune.get("key", rune.get("id", "")))

static func bonus_identity(rune: Dictionary) -> Dictionary:
	return rune.get("bonus_identity", rune)

static func can_place(rune: Dictionary, board: Array, slot: int, used_finishers: Dictionary = {}) -> bool:
	return placement_issue(rune, board, slot, used_finishers).is_empty()

static func placement_issue(rune: Dictionary, board: Array, slot: int, used_finishers: Dictionary = {}) -> String:
	if rune.is_empty():
		return "This hand slot is empty."
	var rune_key := key(rune)
	if not FINISHERS.has(rune_key):
		return ""
	if used_finishers.has(rune_key):
		return "Already played this match."
	if slot != SLOT_COUNT - 1:
		return "Play this rune in slot 7."
	var family: String = rune["family"]
	var count := PlacementBonuses.count_family(board, family)
	if count < FINISHER_OTHER_RUNES_REQUIRED:
		return "Needs %d other %s runes on your board (%d/%d)." % [
			FINISHER_OTHER_RUNES_REQUIRED, family.capitalize(), count, FINISHER_OTHER_RUNES_REQUIRED
		]
	return ""

static func build_test_deck() -> Array[Dictionary]:
	var deck: Array[Dictionary] = []
	var runes := catalog()
	for rune_key in runes:
		var copies := 1 if FINISHERS.has(rune_key) else int(TEST_DECK_COPY_OVERRIDES.get(rune_key, 2))
		for copy_index in range(copies):
			var rune: Dictionary = runes[rune_key].duplicate(true)
			rune["instance_id"] = "%s_%02d" % [rune_key, copy_index]
			deck.append(rune)
	return deck

static func display_name(rune: Dictionary) -> String:
	return "%s %s" % [str(rune.get("symbol", "")), str(rune.get("name", "Unknown rune"))]

static func can_pay(player: Dictionary, rune: Dictionary) -> bool:
	var cost: Dictionary = rune.get("cost", {})
	var mana_cost := int(cost.get("mana", 0))
	if mana_cost > 0:
		var reserve := 0 if key(rune) == "constrain" else 1
		if int(player.get("mana", 0)) < mana_cost + reserve:
			return false
	return int(player.get("health", 0)) >= int(cost.get("health", 0)) and int(player.get("sanity", 0)) >= int(cost.get("sanity", 0))
