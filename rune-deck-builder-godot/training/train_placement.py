"""Train a placement network for Godot."""

import argparse
from functools import lru_cache
import json
from pathlib import Path
import random
import shutil
import subprocess
from tempfile import TemporaryDirectory

import numpy as np
from scipy.sparse import csr_matrix
from sklearn.neural_network import MLPRegressor
from threadpoolctl import threadpool_limits


PROJECT = Path(__file__).resolve().parents[1]
EMPTY = -1
OBJECTIVES = ("slot", "family")
HIDDEN_LAYERS = (48, 24)


def read_rules(godot):
    result = subprocess.run(
        [
            godot, "--headless", "--path", str(PROJECT),
            "--log-file", str(PROJECT / ".godot" / "placement-training.log"),
            "--script", "res://training/placement_lab.gd", "--", "manifest",
        ],
        capture_output=True, text=True, encoding="utf-8",
    )
    for line in result.stdout.splitlines():
        if result.returncode == 0 and line.startswith("PLACEMENT_DATA="):
            return json.loads(line.removeprefix("PLACEMENT_DATA="))
    raise SystemExit(
        "Godot could not read the placement rules. Import the project in Godot first.\n"
        + result.stdout + result.stderr
    )


class PlacementProblem:
    def __init__(self, rules):
        self.deck = rules["deck"]
        self.hand_size = rules["hand_size"]
        self.slot_count = rules["slot_count"]
        self.threshold = rules["family_threshold"]
        self.finisher_requirement = rules["finisher_requirement"]
        self.families = rules["families"]
        self.patterns = tuple(
            tuple(slot - 1 for slot in rules["bonus_slots"][family])
            for family in self.families
        )
        self.target_scale = (len(self.families) * (self.slot_count + 1) + self.slot_count,
                             self.slot_count // self.threshold)

    def draw(self, rng):
        cards = [0] * len(self.families)
        finishers = 0
        for family, finisher in rng.sample(self.deck, self.hand_size):
            if finisher:
                finishers |= 1 << family
            else:
                cards[family] += 1
        return (EMPTY,) * self.slot_count, tuple(cards), finishers

    def successors(self, state):
        """Try each distinct legal family in the next empty slot."""
        board, hand, finishers = state
        if EMPTY not in board:
            return []
        slot = board.index(EMPTY)
        children = []
        for family, available in enumerate(hand):
            eligible_finisher = (
                slot == self.slot_count - 1
                and finishers & (1 << family)
                and board.count(family) >= self.finisher_requirement
            )
            if available or eligible_finisher:
                next_board = board[:slot] + (family,) + board[slot + 1:]
                next_hand = hand[:family] + (max(0, available - 1),) + hand[family + 1:]
                children.append((next_board, next_hand, finishers))
        return children

    @lru_cache(maxsize=16384)
    def bonuses(self, board):
        slot_hits = tuple(
            sum(board[slot] == family for slot in slots)
            for family, slots in enumerate(self.patterns)
        )
        slot_bonuses = sum(
            hits == len(slots) for hits, slots in zip(slot_hits, self.patterns)
        )
        family_bonuses = sum(board.count(family) >= self.threshold for family in range(len(self.families)))
        return slot_bonuses, sum(slot_hits), family_bonuses

    @lru_cache(maxsize=250_000)
    def optimal_scores(self, state):
        children = self.successors(state)
        if not children:
            slot_bonuses, matches, family_bonuses = self.bonuses(state[0])
            # Completing a pattern is worth more than all individual matches.
            return slot_bonuses * (self.slot_count + 1) + matches, family_bonuses
        scores = [self.optimal_scores(child) for child in children]
        return max(slot for slot, _ in scores), max(family for _, family in scores)

    def features(self, state):
        board, hand, finishers = state
        family_ids = range(len(self.families))
        values = [float(placed == family) for placed in board for family in family_ids]
        values.extend(board.count(family) / self.slot_count for family in family_ids)
        # A completed board scores the same regardless of its unused hand.
        if EMPTY not in board:
            values.extend([0.0] * (2 * len(self.families)))
        else:
            values.extend(count / self.hand_size for count in hand)
            values.extend(float(bool(finishers & (1 << family))) for family in family_ids)
        return values


def make_examples(problem, hands, rng):
    observations = {}
    for hand in hands:
        # Include mistakes and expert routes so the model can recover during play.
        for objective in (None, 0, 1):
            state = hand
            while children := problem.successors(state):
                scores = [problem.optimal_scores(child) for child in children]
                observations.update(zip(children, scores))
                if objective is not None:
                    best = max(score[objective] for score in scores)
                    children = [
                        child for child, score in zip(children, scores)
                        if score[objective] == best
                    ]
                state = rng.choice(children)
    features = np.asarray([problem.features(state) for state in observations], dtype=np.float32)
    scores = np.asarray(list(observations.values()), dtype=np.float32)
    return features, scores / np.asarray(problem.target_scale, dtype=np.float32)


def evaluate(problem, network, hands, objective):
    totals = np.zeros(3)
    optimal = 0
    for hand in hands:
        state = hand
        while children := problem.successors(state):
            features = np.asarray([problem.features(child) for child in children], dtype=np.float32)
            state = children[int(np.argmax(network.predict(features)))]
        totals += problem.bonuses(state[0])
        optimal += problem.optimal_scores(state)[objective] == problem.optimal_scores(hand)[objective]
    return totals / len(hands), optimal / len(hands)


def packed_floats(values):
    formatted = [format(float(value), ".9g") for value in values]
    rows = [", ".join(formatted[index:index + 16]) for index in range(0, len(formatted), 16)]
    return "PackedFloat32Array(\n" + ",\n".join(rows) + "\n)"


def export_network(network, objective, input_size, rune_keys=()):
    layers = ", ".join(map(str, (input_size, *network.hidden_layer_sizes, 1)))
    weights = np.concatenate([matrix.ravel() for matrix in network.coefs_])
    biases = np.concatenate(network.intercepts_)
    asset = (
        '[gd_resource type="Resource" load_steps=2 format=3]\n\n'
        '[ext_resource type="Script" path="res://rules/placement_network.gd" id="1"]\n\n'
        '[resource]\n'
        'script = ExtResource("1")\n'
        f'layers = PackedInt32Array({layers})\n'
        f'weights = {packed_floats(weights)}\n'
        f'biases = {packed_floats(biases)}\n'
    )
    if rune_keys:
        asset += "rune_keys = PackedStringArray(" + ", ".join(map(json.dumps, rune_keys)) + ")\n"
    path = PROJECT / "data" / f"{objective}_placement.tres"
    path.write_text(asset, encoding="utf-8", newline="\n")


def read_damage_examples(path):
    indices, values, labels = [], [], []
    offsets = [0]
    with path.open(encoding="utf-8") as file:
        schema = json.loads(next(file))
        for line in file:
            score, columns, features = json.loads(line)
            indices.extend(columns)
            values.extend(features)
            offsets.append(len(indices))
            labels.append(score)
    if not labels:
        raise ValueError("The damage simulator produced no training examples.")
    matrix = csr_matrix(
        (np.asarray(values, dtype=np.float32), indices, offsets),
        shape=(len(labels), schema["inputs"]),
    )
    return matrix, np.asarray(labels, dtype=np.float32) / 25, schema["rune_keys"]


def train_damage(args):
    with TemporaryDirectory(prefix="damage-training-", dir=PROJECT / ".godot") as directory:
        path = Path(directory) / "examples.jsonl"
        subprocess.run(
            [
                args.godot, "--headless", "--path", str(PROJECT),
                "--log-file", str(PROJECT / ".godot" / "damage-training.log"),
                "--script", "res://training/damage_lab.gd", "--", "examples",
                str(path), str(args.hands), str(args.seed), str(args.rollouts),
            ],
            check=True,
        )
        fit_damage_model(path, args.epochs, args.seed)


def fit_damage_model(path, epochs, seed):
    features, labels, rune_keys = read_damage_examples(path)
    print(f"Training damage model on {len(labels):,} candidate placements.", flush=True)
    network = MLPRegressor(
        hidden_layer_sizes=(80, 40), max_iter=epochs, batch_size=256,
        learning_rate_init=0.001, alpha=0.05, random_state=seed, tol=1e-5,
        n_iter_no_change=12,
    )
    with threadpool_limits(limits=1):
        network.fit(features, labels)
    export_network(network, "damage", features.shape[1], rune_keys)
    print(f"Exported damage_placement.tres after {network.n_iter_} training epochs.", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=shutil.which("godot") or shutil.which("godot4"))
    parser.add_argument("--objective", choices=("bonuses", "damage"), default="bonuses")
    parser.add_argument("--hands", type=int, default=2400)
    parser.add_argument("--epochs", type=int, help="Defaults to 16 for damage or 100 for bonuses")
    parser.add_argument("--seed", type=int, default=1729)
    parser.add_argument("--rollouts", type=int, default=2, help="Damage simulations per candidate placement")
    args = parser.parse_args()
    if not args.godot:
        parser.error("Provide --godot with the path to your Godot executable.")
    if args.epochs is None:
        args.epochs = 16 if args.objective == "damage" else 100
    if args.hands < 20 or args.epochs < 1:
        parser.error("Use at least 20 hands and one epoch.")
    if args.objective == "damage":
        if args.rollouts < 1:
            parser.error("Use at least one rollout.")
        train_damage(args)
        return

    problem = PlacementProblem(read_rules(args.godot))
    rng = random.Random(args.seed)
    hands = [problem.draw(rng) for _ in range(args.hands)]
    # Hold out whole hand compositions, including finisher availability.
    signatures = list(dict.fromkeys(hands))
    rng.shuffle(signatures)
    held_out = set(signatures[:max(1, len(signatures) // 5)])
    train_hands = [hand for hand in hands if hand not in held_out]
    test_hands = [hand for hand in hands if hand in held_out]
    print(f"Generating expert examples from {len(train_hands)} hands; {len(test_hands)} held out.", flush=True)
    features, labels = make_examples(problem, train_hands, rng)
    print(f"Training on {len(features)} distinct placement states.", flush=True)

    with threadpool_limits(limits=1):
        for index, objective in enumerate(OBJECTIVES):
            network = MLPRegressor(
                hidden_layer_sizes=HIDDEN_LAYERS, max_iter=args.epochs,
                batch_size=256, learning_rate_init=0.003, random_state=args.seed + index,
                tol=1e-5, n_iter_no_change=12,
            )
            network.fit(features, labels[:, index])
            export_network(network, objective, features.shape[1])
            (slot_bonuses, matching_slots, family_bonuses), optimal = evaluate(
                problem, network, test_hands, index
            )
            print(
                f"{objective}: {slot_bonuses:.2f} slot bonuses, {matching_slots:.2f} matching slots, "
                f"{family_bonuses:.2f} family bonuses; {optimal:.1%} matched the expert score.",
                flush=True,
            )


if __name__ == "__main__":
    main()
