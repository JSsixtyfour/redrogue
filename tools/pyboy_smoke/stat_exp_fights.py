"""What the player's stat experience is worth in played fights (2026-12-27). A probe, not a test.

Fights come from the balance model (leaders, wild-area bosses, Elite Four, Champion),
played by the type_aware bot with the real AI tier, as in the 2026-12-22 difficulty table.
That table and every earlier one gave the player no stat exp. Arms change only that:

  zero   none (the old tables)
  one arm per tools/balance/stat_exp.py RULES entry, oldest first

Pairing: same teams, player DVs, boot seed and battle RNG seed in every arm. Each party
stat is recomputed from the ROM's own DVs, and the zero case must equal the ROM's stats.

  DIFF=normal python3 stat_exp_fights.py OUT.jsonl FIGHTS_PER_CELL SHARD/SHARDS
  python3 stat_exp_fights.py --summarize OUT*.jsonl
Set PYTHONHASHSEED=0 so every shard builds the same fights. Resumable.
"""
from __future__ import annotations

import collections
import json
import os
import random
import statistics
import sys
import time
from pathlib import Path

import tier_value as tv
import model
import movesets
import parse
import stat_exp

ARMS = ("zero", *(r.name for r in stat_exp.RULES))
CELLS = [("leader", r) for r in range(1, 9)] + [("e4", 9), ("champion", 10)] + \
        [("wild_boss", r) for r in (2, 3, 5, 6, 8)]


def boss_stages(difficulty: str) -> list[tuple[str, ...]]:
    """BossStatStageByRound (init_battle_variables.asm): one row per DIFFICULTY_* value."""
    text = (tv.REPO / "engine/battle/init_battle_variables.asm").read_text(encoding="utf-8")
    names = {"0": (), "S_B": ("best",), "S_BS": ("best", "spe")}
    rows = []
    for line in text.split("BossStatStageByRound:", 1)[1].splitlines():
        code = line.split(";", 1)[0].strip()
        if code.startswith("db "):
            rows.append([names[t.strip()] for t in code[3:].split(",")])
        elif code.startswith("assert"):
            break
    return rows[model.DIFFICULTIES.index(difficulty)]


def build(difficulty: str, per_cell: int) -> list[dict]:
    g, d = parse.load_all(), movesets.load()
    ids = tv.parse_rgbds_constants(tv.REPO / "constants/pokemon_constants.asm")
    mv = tv.parse_rgbds_constants(tv.REPO / "constants/move_constants.asm")
    rng = random.Random(7)
    stages = boss_stages(difficulty)
    per_round = g.knobs["ROUND_BATTLES"]
    want = {c: per_cell for c in CELLS}
    fights: list[dict] = []

    def mon(name, level, moves):
        base = g.species[name].base_species
        return {"species": ids[base], "name": base, "level": level,
                "moves": [mv[m] for m in moves if m and m != "NO_MOVE"][:4]}

    def level_up_moves(name, level):
        return movesets.vanilla_moves(d.mons[(g.species[name].base_species, g.species[name].form)], level)

    class Recorder(stat_exp.StatExpSimulator):
        def before_fight(self, b):
            rnd = {"leader": self.cur_round, "e4": 9, "champion": 10}.get(b.kind, (b.count - 1) // per_round + 1)
            if want.get((b.kind, rnd), 0) <= 0:
                return
            want[(b.kind, rnd)] -= 1
            player = []
            for m in self.members[:6]:
                level = m.level(g)
                name = model.evolve_by_level(g, self.cfg, m.species, level, rng)
                player.append({**mon(name, level, level_up_moves(name, level)),
                               "stat_exp": {"zero": [0] * 5, **{k: list(v) for k, v in m.stat_exp.items()}}})
            sets = movesets.battle_movesets(d, g, self.cfg, b, rng)
            enemy = ([mon(s, lv, level_up_moves(s, lv)) for s, lv in b.mons] if sets is None
                     else [mon(s.species, s.level, s.moves) for s in sets])
            stage = stages[min(max(b.count - 1, 0) // per_round, 8)] if b.kind == "wild_boss" else ()
            fights.append({"id": len(fights), "round": rnd, "kind": b.kind, "player": player, "enemy": enemy,
                           "tier": model.ai_tier(g, b, difficulty), "stage": stage})

    seed = 1
    while any(v > 0 for v in want.values()) and seed < 20000:
        Recorder(g, model.Config(difficulty=difficulty), seed * 100003).simulate()
        seed += 1
    return fights


def calc_stats(base, dvs, exp, level) -> list[int]:
    a, de, sp, sc = dvs[0] >> 4, dvs[0] & 15, dvs[1] >> 4, dvs[1] & 15
    hp = (a & 1) << 3 | (de & 1) << 2 | (sp & 1) << 1 | sc & 1
    return [min(999, ((b + v) * 2 + stat_exp.bonus(e)) * level // 100 + 5 + (level + 5 if i == 0 else 0))
            for i, (b, v, e) in enumerate(zip(base, (hp, a, de, sp, sc), exp))]


def play(m: dict, arm: str, bases: dict, opponent: int, powers) -> dict:
    wild_random = m["tier"] is None           # a wild boss below its first armed round
    tier = m["tier"] or 0
    h = tv.RedRogueHarness(tv.REPO, tv.ARTIFACTS)
    try:
        h.inject_fight2_spec(m["player"], m["enemy"], trainer_class=opponent, ai_tier=tier)
        seed = 41000 + m["id"]
        state = tv.fight2_rng_state(seed + tv.BATTLE_RNG_SALT)
        done = set()
        problems: list = []
        ended: dict = {}

        def word(label, offset=0):
            return h.read8(label, offset) << 8 | h.read8(label, offset + 1)

        def put(label, value, offset=0):
            h.write8(label, value >> 8, offset)
            h.write8(label, value & 255, offset + 1)

        def start(_context):
            if "start" in done:
                return
            done.add("start")
            for i, x in enumerate(m["player"]):
                at = i * tv.PARTY_STRUCT
                dvs = h.read8("wPartyMon1DVs", at), h.read8("wPartyMon1DVs", at + 1)
                rom = [word("wPartyMon1MaxHP", at + 2 * k) for k in range(5)]
                if rom != calc_stats(bases[x["name"]], dvs, [0] * 5, x["level"]):
                    problems.append([x["name"], rom])
                exp = x["stat_exp"][arm]
                stats = calc_stats(bases[x["name"]], dvs, exp, x["level"])
                for k in range(5):
                    put("wPartyMon1MaxHP", stats[k], at + 2 * k)
                    put("wPartyMon1HPExp", exp[k], at + 2 * k)
                put("wPartyMon1HP", stats[0], at)
            h.write8("wAIDebugTierOverride", tier + 1)
            h.write8("wAITier", 0)
            h.write8("hRandomAdd", state[0])
            h.write8("hRandomSub", state[1])
            h.write8("wRandomTable", 1)
            h.write8("wRandomTable", 0, 1)
            for i, v in enumerate(state[2:10]):
                h.write8("wRandomTable", v, 2 + i)
        h.register_hook("InitOpponent", start)

        def boost(_context):
            if "boost" in done or not m["stage"]:
                return
            done.add("boost")

            def up(label, index):
                put(label, min(999, word(label) * 3 // 2))
                h.write8("wEnemyMonStatMods", min(13, h.read8("wEnemyMonStatMods", index) + 1), index)
            for s in m["stage"]:
                if s == "spe":
                    up("wEnemyMonSpeed", 2)
                elif word("wEnemyMonAttack") >= word("wEnemyMonSpecial"):
                    up("wEnemyMonAttack", 0)
                else:
                    up("wEnemyMonSpecial", 3)
        h.register_hook("SelectEnemyMove", boost)
        if wild_random:                       # as tier_value.py's random-move arm
            h.register_hook("ChooseEnemyMove.choose",
                            lambda _c: (h.write8("hIsInBattle", 1), h.write8("wAITier", 0)))
            h.register_hook("ChooseEnemyMove.chooseRandomMove", lambda _c: h.write8("hIsInBattle", 2))

        def read_end(_context):
            if not ended:
                ended["player_hp_left"], ended["player_fainted"] = tv.hp_frac(
                    h, "wPartyMon", h.read8("wPartyCount"), h.read8("wPlayerMonNumber"), "wBattleMonHP")
        h.register_hook("TrainerBattleVictory", read_end)
        h.register_hook("HandlePlayerBlackOut", read_end)
        driver = tv.Fight2Driver(h, tier=tier, player_policy="type_aware", move_powers=powers)
        t0 = time.time()
        driver.boot(seed)
        result = driver.play(5000)
        return {"id": m["id"], "arm": arm, "kind": m["kind"], "round": m["round"], "tier": m["tier"],
                "result": result, "turns": len(driver.turns), "seconds": round(time.time() - t0, 2),
                "stat_exp": round(statistics.mean(v for x in m["player"] for v in x["stat_exp"][arm])),
                "problems": problems, "hook_errors": h.hook_errors[:1], "started": "start" in done, **ended}
    finally:
        h.close()


def summarize(paths: list[str]) -> None:
    rows = [json.loads(line) for p in paths for line in open(p)]
    bad = [r for r in rows if r["problems"] or r["hook_errors"] or not r["started"]]
    print(f"{len(rows)} fights, {len(bad)} with a fixture problem, "
          f"{sum(r['result'] not in ('win', 'loss') for r in rows)} unfinished, "
          f"{statistics.mean(r['seconds'] for r in rows):.2f} s each")
    if bad:
        print("first problem:", bad[0])
    groups: dict = collections.defaultdict(dict)
    for r in rows:
        if r["result"] in ("win", "loss"):
            groups[(r["diff"], r["kind"], r["round"], r["id"])][r["arm"]] = r
    full = {k: v for k, v in groups.items() if len(v) == len(ARMS)}
    before, now = stat_exp.RULES[0].name, stat_exp.CURRENT.name

    def line(name, sets):
        if not sets:
            return
        def pct(arm):
            return 100 * statistics.mean(s[arm]["result"] == "loss" for s in sets)
        # Paired: only fights whose result differs carry information (McNemar).
        diffs = [(s[now]["result"] == "loss") - (s[before]["result"] == "loss") for s in sets]
        se = 100 * statistics.pstdev(diffs) / len(diffs) ** 0.5
        hp = 100 * statistics.mean(s[now].get("player_hp_left", 0) - s[before].get("player_hp_left", 0) for s in sets)
        print(f"| {name} | {len(sets)} | " + " | ".join(f"{pct(a):.0f}%" for a in ARMS)
              + f" | {pct(now) - pct(before):+.1f} (+/-{1.96 * se:.1f}) | {hp:+.1f} |")

    for diff in sorted({k[0] for k in full}, key=("very_easy", "easy", "normal", "hard", "very_hard").index):
        print(f"\n### {diff}: bot loses\n\n| Fight | n | " + " | ".join(ARMS) + " | last - first rule | HP left |")
        print("|---" * (len(ARMS) + 4) + "|")
        for kind, rnd in CELLS:
            line(f"{kind} {rnd}", [v for k, v in full.items() if k[:3] == (diff, kind, rnd)])
        late = {"leader 1-4": lambda k: k[1] == "leader" and k[2] <= 4,
                "leader 5-8": lambda k: k[1] == "leader" and k[2] >= 5,
                "E4 + Champion": lambda k: k[1] in ("e4", "champion"),
                "wild bosses": lambda k: k[1] == "wild_boss", "ALL": lambda k: True}
        for name, test in late.items():
            line(f"**{name}**", [v for k, v in full.items() if k[0] == diff and test(k)])


def main() -> int:
    if sys.argv[1] == "--summarize":
        summarize(sys.argv[2:])
        return 0
    out, per_cell = Path(sys.argv[1]), int(sys.argv[2])
    shard, shards = map(int, sys.argv[3].split("/"))
    difficulty = os.environ.get("DIFF", "hard")
    have = {(r["id"], r["arm"]) for r in map(json.loads, open(out))} if out.exists() else set()
    fights = build(difficulty, per_cell)
    bases = stat_exp.load_base_stats()
    opponent = tv.parse_trainer_constants(tv.REPO / "constants/trainer_constants.asm")["COOLTRAINER_M"]
    powers = __import__("run_ai_benchmark").parse_move_powers(tv.REPO / "data/moves/moves.asm")
    with out.open("a") as f:
        for m in fights:
            if m["id"] % shards != shard:
                continue
            for arm in ARMS:
                if (m["id"], arm) not in have:
                    f.write(json.dumps({"diff": difficulty, **play(m, arm, bases, opponent, powers)}) + "\n")
                    f.flush()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
