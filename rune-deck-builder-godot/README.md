# Rune Roguelike — Godot scaffold

This folder is the first Godot 4 project for the Rune Roguelike battle prototype.

The rules layer includes 43 runes and an 86-rune test deck per player. It resolves
placement effects and a shared forward/return route with seven mirrored pairs
per pass. Most mana-spending runes require a positive balance after payment.
Constrain can spend down to zero on placement.
The repository [README](../README.md#rune-timing) covers reactions, ongoing
effects, and slot-7 finishers.

The project is intentionally split into two layers:

- `rules/` contains deterministic match logic and does not depend on UI nodes.
- `ui/` contains the temporary presentation layer that will eventually become the mirror battle screen from `../wireframe.html`.
- `data/` contains the rune catalog and deck composition.
- `tests/` contains smoke tests for deck, sequence, match, computer placement, round transitions, stepped resolution, and animated battle-screen behavior.

Open this folder as a project in Godot 4.7 and run the project. Select up to four redraws,
click **SEAL DRAW**, then click hand runes to place them in your next empty slot.
At the redraw limit, deselect a chosen card to make room for another choice.
`GameState.play_computer_turn()` applies the selected CPU strategy through the
same placement rules as human moves. The computer keeps its starting hand without
rerolls.

Both boards, hand counts, turn prompts, and the event log refresh after moves.
Scroll the log below your hand to review earlier events. Open **Battle Log**
for a larger view with selectable text.
Cards in your hand and on both boards display their full effect descriptions
and resource costs without hovering. Family colors, wrapped text, and larger
card faces keep those details readable while preserving click-to-play input.
Once both boards contain seven runes, click **RESOLVE ROUND** to watch each
mirrored pair activate together with a pulsing gold highlight. A rune pays its
cost on its first successful activation each round. A rune that fizzled or was
cancelled on the forward pass checks its costs again on the return pass. Cancel
stops the opposing rune for that pass, and two active Cancels counter each
other. Resource meters and the event log update together, with a one-second
pause between pairs.
If both players survive, click **NEXT ROUND** to clear
both boards, reset reroll selections and locks, and return to the redraw phase.
Resources, decks, and unplayed runes carry over; hands refill to ten and the
round counter advances. A win or tie ends the match.

The placement schedule is:

```text
Player 1: 1 + 2 + 2 + 2
Player 2: 2 + 2 + 2 + 1
```

## Placement Models

Choose a strategy from the CPU menu on the battle screen.

- **Slot bonuses** prioritizes completing the four slot patterns, with individual
  slot matches as a tiebreaker.
- **Family bonuses** prioritizes earning as many three-of-a-family bonuses as
  possible during a round.
- **Damage** scores individual runes using the boards, the CPU's remaining hand,
  and both players' resources. It sees the opponent's Lie decoys during placement.

To retrain after importing the Godot project, run these commands from this
folder. Use `--godot` with the path to your Godot executable if it is outside
your PATH.

```powershell
python -m pip install numpy scipy scikit-learn
python training/train_placement.py --godot "C:/path/to/godot.exe"
python training/train_placement.py --objective damage --godot "C:/path/to/godot.exe"
godot --headless --path . --script res://training/placement_lab.gd -- benchmark 500 50000
godot --headless --path . --script res://training/damage_lab.gd -- benchmark 500 50000
```

The bonus models learn from an exhaustive placement solver and are tested on
held-out hand compositions. The damage model learns from Godot combat rollouts
that complete and resolve both boards. It favors damage that reaches the opponent
and subtracts 0.15 points for each point of the CPU's net health loss. Its
benchmark pits each strategy against the first-available bot on the same seeded
hands and reports damage dealt, damage taken, and rounds won by knockout.
