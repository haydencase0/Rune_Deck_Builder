# The Mirror Archive

The Mirror Archive is a rune-based roguelike deck-building game in development. The current Godot project, titled **Rune Roguelike**, focuses on a local battle prototype presented as **The Mirror Archive**: two players arrange seven runes each and resolve their effects along a shared forward-and-return activation route.

Current work includes:

* A catalog of 43 runes across Body, Soul, Mind, and Generic. Each player starts with an 86-rune test deck with four Odd Strikes, three Triple Strikes, and one copy of each finisher.
* Seeded deck shuffling, ten-rune hands, batch rerolls, discard recycling, and hand refills.
* A deterministic rules layer with health, mana, and sanity costs, failed activations when costs cannot be paid, basic rune effects, mana overflow damage, and defeat resolution.
* Seven-slot boards with alternating placement turns and 14 paired activations. Matching slots resolve together from 1 through 7, then from 7 back to 1.
* A computer opponent that keeps its starting hand and automatically places runes using the selected First available, Slot bonuses, Family bonuses, or Damage strategy.
* A mirror-themed Godot interface with resource meters, phase indicators, and an event log, based on the browser [battle wireframe](wireframe.html). Hand and board cards show their names, full effect descriptions, and resource costs directly on their faces, with family colors and wrapped text for readability.
* Animated resolution with a pulsing gold highlight on both active cards and a one-second pause between pairs. Resource meters and the event log update for both players together.
* Smoke tests for deck and hand behavior, activation count and basic damage, seeded match setup, computer placement turns, round transitions, and animated resolution through the interface.

This is an early prototype. You can play successive rounds against the computer through the interface until the match ends. Strategic computer decisions, broader roguelike progression, and several rune effects are still being implemented.

## Instructions for Build and Use

Steps to build and/or run the software:

1. Download or clone this repository and install Godot matching the project's configured version, **4.7**.
2. In Godot's Project Manager, choose **Import** and select `rune-deck-builder-godot/project.godot`.
3. Open the project and press **F5** to run the main battle scene, `ui/battle_screen.tscn`. No separate build step or external packages are required to run it in the editor.

To run the existing smoke tests from the repository root, use the following commands with the Godot executable available as `godot` on your PATH. Substitute your executable's name or path if needed. The first command imports the project and registers its script classes.

```powershell
godot --headless --path rune-deck-builder-godot --editor --import
godot --headless --path rune-deck-builder-godot --script res://tests/test_runner.gd
```

The runner prints individual results and exits with code `0` when all smoke tests pass or `1` when a test fails.

Instructions for using the software:

1. Run the project to start a match with seed `1842`. Each player receives ten runes and starts with 100 health, 0 mana, and 50 sanity.
2. During **REROLL**, select up to four runes in your hand, then click **SEAL DRAW** to replace them and enter placement. **REDRAWS LEFT** shows the remaining choices. At the limit, unselected cards are disabled; click a selected card to deselect it and choose another. You can also keep your entire hand by sealing with no cards selected.
3. During **PLACE**, click a rune in your hand to place it in your next empty slot. The computer automatically takes its turns, following your `1 + 2 + 2 + 2` and its `2 + 2 + 2 + 1` schedule. Both boards show placed runes immediately, and hand counts and turn prompts update after each move.
4. Once both seven-slot boards are full, click **RESOLVE ROUND**. Each matching pair activates together, with a one-second pause before the next pair. Each rune pays once per round, on its first successful activation. An unpaid rune checks its resources at the start of the pair and retries on the return pass if it fizzled or was cancelled. Mana payments during resolution must leave mana above zero. **Cancel** stops the opposing rune for that pass, and two active Cancels counter each other. Controls remain disabled until the outcome appears.
5. If both players survive, click **NEXT ROUND** to clear the boards and return to **REROLL**. Resources, decks, and unplayed runes carry over, both hands are refilled to ten, and reroll selections and locks reset. The round counter advances, and the computer takes its placement turns again after you seal the draw. A win or tie ends the match.

To view the original interface design separately, open `wireframe.html` in a web browser.

### Placement Combos

Each board shows live progress toward its family and slot bonuses. Each combo triggers as soon as you complete its pattern, once per player per round. A single placement can complete both a family and a slot combo.

| Family | Third rune of this family | Matching slots |
| --- | --- | --- |
| Body | Gain 10 mana | **3 and 5** grant 8 sanity |
| Soul | Gain 8 sanity | **4** deals 10 physical damage |
| Mind | Gain 7 life | **1 and 7** steal up to 10 mana from the opponent |
| Generic | Gain 15 shield | **2 and 6** grant 5 life, 5 mana, and 4 sanity |

Shield absorbs damage point for point, including mana overflow, and carries over between rounds until spent. The battle screen shows the remaining shield and logs each combo.

### Rune Timing

- Placement effects such as Scry, Counsel, and Constrain pay their rune cost when placed. Constrain can spend your last 15 mana. Choose Body, Mind, or Soul and reveal it to the opponent. Their next rune fizzles unless it matches the chosen family or is Generic.
- When the computer is about to fill a slot you can mirror with Riposte, select Riposte or press **Continue**. The reaction counts toward your next placement turn.
- Lie makes your next rune appear as a random different rune to the opponent until resolution. An unused disguise carries into the next round. The owner sees the actual rune and an **Opponent sees** label naming the decoy.
- Bloodlet's bleed ticks at the end of each round. Investigate adds a card at the start of the next round. Shields, Ward, and Predict last until spent.
- Imitate pauses resolution until you choose an affordable opposing rune. Its replica still counts as Imitate (Mind) for board bonuses.
- Finishers go in slot 7. Place at least three other runes from the same family first. Each finisher can be played and triggered once per match. Copies use regular rune effects.
- Odd Strike costs 3 health and deals physical damage from slots 1, 3, or 5. Successful triggers on the same board build from 1 to 3, 5, 7, 9, and 11 damage across both passes of the round.

## Development Environment

To recreate the development environment, you need the following software and/or libraries with the specified versions:

* **Godot Engine 4.7**, as recorded in `project.godot`, with the Compatibility renderer. The game uses GDScript and Godot's built-in UI controls; it does not require the .NET edition or third-party libraries.
* **Godot's built-in script editor**, or a text editor of your choice, for editing GDScript and project files.
* **A web browser** to view the standalone HTML/CSS battle wireframe.

The Godot project is organized into `data/` for rune definitions, `rules/` for deterministic game logic independent of UI nodes, `ui/` for the battle screen, and `tests/` for the smoke-test runner and test cases.

## Useful Websites to Learn More

Useful references for continuing development:

* [Godot Project Manager](https://docs.godotengine.org/en/stable/tutorials/editor/project_manager.html) - importing and opening the project.
* [GDScript Reference](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_basics.html) - the language used for game rules and UI scripts.
* [Godot Command Line Tutorial](https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html) - running the project and scripts in headless mode.

## Future Work

The following items I plan to fix, improve, and/or add to this project in the future:

* [x] Add opponent placement automation so a complete round can be played through the interface.
* [x] Refresh board contents, resource meters, hand counts, and turn prompts as the game state changes, and show reroll selections clearly.
* [ ] Improve the computer's rune selection and add reroll decisions.
* [x] Enforce the four-card redraw limit and let players revise their selections before sealing.
* [x] Implement placement effects, mirrored defenses, copying, and slot-7 finishers from the card list.
* [x] Add round transitions that reset boards and rerolls while preserving match resources and decks.
* [ ] Add the broader deck-building and roguelike progression loop.
* [ ] Expand tests for placement validation, resource costs, failed activations, mana overflow, and simultaneous defeat.
