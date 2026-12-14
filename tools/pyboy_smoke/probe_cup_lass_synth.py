"""Cup Lass strength probe, synthetic late-round states (CUP_LASS_PLAN.md Phase 3b).

The played probe (probe_cup_lass_strength.py) rarely gets a bot past round 3, so
rounds 5 and 6 are judged here from built states instead:

  - levels: the balance model's team (tools/balance/model.py, Hard, one model run
    per sample), each member halfway between its checkpoint level at the previous
    gym and at this round's gym (the wild area sits mid-round);
  - species: a real bot team from the played probe's round-3 states (--species-from,
    the played run's JSONL is not enough: it needs the states, so the species come
    from re-reading those seeds' round-3 parties, saved by --dump-species), each
    evolved by the game's own trainer level rule to its level; padded or trimmed to
    the model team's size;
  - place: a real Facility on Hard with wBattleCount set to that round, the party
    rebuilt with AddPartyMon (real stats, level-up moves, fresh HP).

Then the same three arms as the played probe, from that one state (fight() is
reused). Model-made, not played: say so wherever its numbers are quoted.

    python3 tools/pyboy_smoke/probe_cup_lass_synth.py --rounds 3,5,6 --samples 100 \\
        --species species.json --out /tmp/synth.jsonl
"""
from __future__ import annotations

import argparse
import io
import json
import multiprocessing
import random
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "pyboy_smoke"))
sys.path.insert(0, str(ROOT / "tools" / "balance"))

import model  # noqa: E402
import parse  # noqa: E402
import probe_cup_lass_strength as played  # noqa: E402
from harness import RedRogueHarness  # noqa: E402
from source_constants import parse_rgbds_constants  # noqa: E402

PLAYER_PARTY_DATA = 0x10   # player party (low nybble 0), no naming prompt: _AddPartyMon, as FIGHT 2 adds them
_G = None


def game() -> parse.GameData:
    global _G
    if _G is None:
        _G = parse.load_all()
    return _G


def model_team_levels(round_number: int, seed: int) -> list[int]:
    """The model's team at this round's midpoint: each member halfway between its
    level at the previous gym's checkpoint and at this round's gym."""
    g = game()
    cfg = model.Config(difficulty="hard")
    run = model.simulate(g, cfg, 1, seed=seed)[0]
    by_rnd = {c.rnd: c.levels for c in run.checkpoints}
    before, after = by_rnd.get(round_number - 1, by_rnd[round_number]), by_rnd[round_number]
    n = len(after)
    before = (before + [after[i] for i in range(len(before), n)])[:n]
    return [max(5, (a + b) // 2) for a, b in zip(before, after)]


def evolve(species: str, level: int) -> str:
    g = game()
    return model.scale_trainer_evolution(g, model.Config(difficulty="hard"), species, level, random.Random(0))


def build_state(round_number: int, team: list[tuple[str, int]]) -> bytes:
    """A real Facility in this round with this party; returns the saved state."""
    species_ids = parse_rgbds_constants(ROOT / "constants/pokemon_constants.asm")
    maps = played.MAPS
    h = RedRogueHarness(ROOT, played.ARTIFACTS)
    try:
        h.boot_to_lobby(battle_count=(round_number - 1) * played.R + 1, encounter_kind=4)
        h.write8("wStageEvent", 0)
        h.set_difficulty("HARD")
        h.preload_and_enter_wild_area(maps["PROCEDURAL_FACILITY"], "facility")
        h.write8("wProcFacilityWildBudget", 0)       # no wild battle in the way
        h.park_before_hijack(idle=True)
        h.write8("wPartyCount", 0)
        h.write8("wPartySpecies", 0xFF)
        for species, level in team:
            # Park again before every call: a call leaves the park point unusable
            # for the next one (harness, call_routine's "Reload ... between calls").
            h.park_before_hijack(idle=True)
            h.write8("wCurPartySpecies", species_ids[species])
            h.write8("wCurEnemyLevel", level)
            h.write8("wMonDataLocation", PLAYER_PARTY_DATA)
            h.write8("wSpawnForm", 0)
            h.call_routine("AddPartyMon", limit=60000)
        if h.read8("wPartyCount") != len(team):
            raise RuntimeError(f"party {h.read8('wPartyCount')} != {len(team)}")
        buf = io.BytesIO()
        h.save_state(buf)
        return buf.getvalue()
    finally:
        h.close()


def run_sample(args) -> list[dict]:
    round_number, sample, pool = args
    rng = random.Random(f"{round_number}/{sample}")
    levels = model_team_levels(round_number, sample)
    base = list(rng.choice(pool))
    while len(base) < len(levels):
        base.append(rng.choice(rng.choice(pool)))
    team = [(evolve(sp, lv), lv) for sp, lv in zip(base, levels)]
    try:
        state = build_state(round_number, team)
    except Exception as e:  # noqa: BLE001 - recorded, not fatal
        return [{"sample": sample, "round": round_number, "arm": arm, "error": f"build: {e}"}
                for arm in played.ARMS]
    # Every state boots the same lobby down the same path, so without a reseed the
    # enemy parties vary only with the rebuild's frame count: the first full run
    # (2026-12-13) drew one Lass party in 57 of 100 round-6 samples. One seed per
    # sample, shared by its three arms.
    rng_seed = (round_number, sample & 0xFF, sample >> 8, 0xC5)
    out = []
    for arm in played.ARMS:
        result = played.fight(state, arm, sample, "HARD", 60_000, rng_seed=rng_seed)
        out.append({"seed": sample, "sample": sample, "round": round_number, "difficulty": "HARD",
                    "synthetic": True, "team": team, **result})
    return out


def dump_one(seed: int) -> list[str]:
    """The bot's team on its first round-3 wild-area entry (played.Collector)."""
    species_ids = parse_rgbds_constants(ROOT / "constants/pokemon_constants.asm")
    names = {v: k for k, v in species_ids.items()}
    h = RedRogueHarness(ROOT, played.ARTIFACTS)
    try:
        played.autoplay.boot_new_game(h, seed, difficulty="HARD")
        agent = played.Collector(h, seed=seed, last_round_index=2, player=played.PLAYER)
        try:
            agent.run(runs=played.RUNS_PER_SEED, max_frames=3_000_000)
        except played.DoneCollecting:
            pass
        if 2 not in agent.states:
            return []
        h.load_state(io.BytesIO(agent.states[2]))
        return [names.get(h.read8("wPartySpecies", offset=i), "?") for i in range(h.read8("wPartyCount"))]
    finally:
        h.close()


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--rounds", default="5,6")
    ap.add_argument("--samples", type=int, default=100)
    ap.add_argument("--species", required=True,
                    help="JSON list of bot teams (lists of species names); written by --dump-species")
    ap.add_argument("--dump-species", metavar="SEEDS",
                    help="instead: play these seeds (e.g. 1-100) to round 3 and write their teams to --species")
    ap.add_argument("--jobs", type=int, default=4)
    ap.add_argument("--out", required=True)
    args = ap.parse_args()
    if args.dump_species:
        seeds = played.parse_seeds(args.dump_species)
        with multiprocessing.Pool(args.jobs) as p:
            teams = [t for t in p.map(dump_one, seeds) if t]
        Path(args.species).write_text(json.dumps(teams))
        print(f"{len(teams)} teams from {len(seeds)} seeds")
        return 0
    pool = [t for t in json.loads(Path(args.species).read_text()) if t]
    jobs = [(int(r), s, pool) for r in args.rounds.split(",") for s in range(1, args.samples + 1)]
    started = time.monotonic()
    with open(args.out, "a", encoding="utf-8") as out, multiprocessing.Pool(args.jobs) as p:
        for n, rows in enumerate(p.imap_unordered(run_sample, jobs), 1):
            for row in rows:
                out.write(json.dumps(row) + "\n")
            out.flush()
            if n % 10 == 0:
                print(f"{n}/{len(jobs)} states ({time.monotonic() - started:.0f}s)", flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
