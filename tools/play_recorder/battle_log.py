"""Turn-by-turn battle log of a recorded session. See README.md.

For every battle turn: the board, the AI's scores and why, what it expected, what the player did,
what the test bot would have done in the player's place, and what happened. Writes battles.jsonl
(everything) and battles.md (readable) into the session folder.

BattleLog attaches to any RedRogueHarness and only reads, so other tools can use it as well.
"""
from __future__ import annotations

import argparse
import json
import sys
import tempfile
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(HERE))
if not any(Path(entry, "ai_telemetry.py").exists() for entry in sys.path):  # a caller may bring another tree's
    sys.path.insert(0, str(ROOT / "tools/pyboy_smoke"))

import benchmark_policies as policies  # noqa: E402
import hit_damage  # noqa: E402
from ai_telemetry import BattleAITelemetry  # noqa: E402
from source_constants import (  # noqa: E402
    names_by_value, parse_map_constants, parse_rgbds_constants, parse_trainer_constants,
)
from text_transcript import TX_END, Transcript, tile_text  # noqa: E402

BOT = "early_switcher"  # the strongest test player: best expected damage, and it switches
CANNOT_MOVE = 0xFF
SCORE_DISABLED = 80
PLAN_SWITCH, PLAN_PLANNED, PLAN_SLOT = 1 << 6, 1 << 5, 0b111
STAGES = ("atk", "def", "spd", "spc", "acc", "eva")
VOLATILE = (  # constants/battle_constants.asm, wPlayerBattleStatus1-3
    {0: "Bide", 1: "thrashing", 4: "charging", 5: "trapping", 6: "out of reach", 7: "confused"},
    {0: "X Accuracy", 1: "Mist", 2: "Focus Energy", 4: "Substitute", 5: "recharging", 6: "Rage", 7: "seeded"},
    {0: "badly poisoned", 1: "Light Screen", 2: "Reflect", 3: "transformed"},
)
DIFFICULTIES = ("NORMAL", "EASY", "VERY EASY", "HARD", "VERY HARD")
RESULTS = {0: "won", 1: "lost", 2: "ended without a winner"}


class BattleLog:
    """Hooks a harness and collects one record per finished battle in `battles`. `on_battle(record)` is
    called as each one ends."""

    def __init__(self, harness, root: Path = ROOT, on_battle=None):
        self.h = harness
        self.on_battle = on_battle
        self.rules = policies.load_rules(root)
        self.types: dict[int, str] = {}
        for name, value in self.rules.types.items():
            self.types.setdefault(value, name)
        constants = lambda name: parse_rgbds_constants(root / "constants" / name)
        self.moves = names_by_value(constants("move_constants.asm"))
        self.species = names_by_value(constants("pokemon_constants.asm"))
        self.items = names_by_value(constants("item_constants.asm"))
        self.trainers = names_by_value(parse_trainer_constants(root / "constants/trainer_constants.asm"))
        self.maps = names_by_value(parse_map_constants(root / "constants/map_constants.asm"))
        self.telemetry = BattleAITelemetry(harness, root)
        self.transcript = Transcript()
        self.transcript.install(harness)
        self.battles: list[dict] = []
        self.errors: list[str] = []
        self.battle: dict | None = None
        self.turn: dict | None = None
        self.kept_text = ""
        for label, callback in (
            ("MainInBattleLoop", self._battle_start),
            ("MainInBattleLoop.mainLoopPlayerAlive", self._turn_start),
            # Not MainInBattleLoop.battleMenu: that address is only `call DisplayBattleMenu`, and hooks on
            # an instruction and on the one that runs right after it upset PyBoy (test_battle_log.py).
            ("DisplayBattleMenu", self._menu),
            ("MainInBattleLoop.selectEnemyMove", self._player_committed),
            ("AICommitEnemyTurn.done", self._ai_committed),
            ("ApplyDamageToEnemyPokemon", lambda: self._hit("player")),
            ("ApplyDamageToPlayerPokemon", lambda: self._hit("ai")),
            ("HandlePlayerBlackOut", self._blackout),
            ("EndOfBattle", self._battle_end),
        ):
            harness.register_hook(label, self._guarded(callback))

    def _guarded(self, callback):
        def run(_context) -> None:
            try:
                callback()
            except Exception as error:  # a raising hook would disturb the run it is only watching
                self.errors.append(f"frame {self.h.pyboy.frame_count}: {error!r}")
        return run

    # ------------------------------------------------------------------ reading the game

    def word(self, label: str, offset: int = 0) -> int:
        high, low = self.h.read_bytes(label, 2, offset)
        return high << 8 | low

    def text(self, label: str, length: int = 11) -> str:
        raw = self.h.read_bytes(label, length)
        return tile_text(raw[:raw.index(TX_END)] if TX_END in raw else raw)

    def move(self, number: int) -> str:
        return self.moves.get(number, str(number)) if number else "-"

    @staticmethod
    def status(value: int) -> str:
        if value & 7:
            return f"SLP{value & 7}"
        return " ".join(name for bit, name in ((3, "PSN"), (4, "BRN"), (5, "FRZ"), (6, "PAR")) if value >> bit & 1)

    def side(self, prefix: str, mon: policies.Mon, foe: policies.Mon) -> dict:
        """One active Pokemon. prefix: "Player" or "Enemy"."""
        label = "wBattleMon" if prefix == "Player" else "wEnemyMon"
        effects = [name for number, names in enumerate(VOLATILE, 1)
                   for bit, name in names.items()
                   if self.h.read8(f"w{prefix}BattleStatus{number}") >> bit & 1]
        def hit(number: int) -> tuple[int, int]:
            if prefix == "Player":
                return hit_damage.player_range(self.h, self.rules, number, mon, foe)
            return hit_damage.damage_range(self.rules, number, mon, foe)

        return {
            "name": self.text(f"{label}Nick"), "species": self.species.get(self.h.read8(f"{label}Species")),
            "types": [self.types.get(number, str(number)) for number in dict.fromkeys(mon.types)],
            "level": mon.level, "hp": mon.hp, "max_hp": mon.max_hp, "speed": mon.speed,
            "status": self.status(mon.status), "effects": effects,
            "stages": {name: value - policies.STAT_NEUTRAL for name, value in zip(STAGES, mon.stat_mods)
                       if value != policies.STAT_NEUTRAL},
            # Shares of the target's HP now, neither of them what the AI computed. pct: the test bots'
            # score (accuracy in, self-KO and two-turn moves marked down). hit: the lowest and highest
            # real damage of a hit.
            "moves": [{"move": self.move(number), "pp": pp & 0x3F, "pct": round(
                100 * policies.expected_damage(self.rules, number, mon, foe) / max(1, foe.hp)),
                "hit": hit_damage.percent(hit(number), foe.hp)}
                for number, pp in zip(mon.moves, mon.pp) if number],
        }

    def party(self, side: str) -> list[dict]:
        first = "wPartyMon1" if side == "player" else "wEnemyMon1"
        stride = self.h.address(first.replace("1", "2")) - self.h.address(first)
        count = min(6, self.h.read8("wPartyCount" if side == "player" else "wEnemyPartyCount"))
        return [{"species": self.species.get(self.h.read8(f"{first}Species", slot * stride)),
                 "level": self.h.read8(f"{first}Level", slot * stride),
                 "hp": self.word(f"{first}HP", slot * stride), "max_hp": self.word(f"{first}MaxHP", slot * stride),
                 "status": self.status(self.h.read8(f"{first}Status", slot * stride)),
                 "moves": [self.move(m) for m in self.h.read_bytes(f"{first}Moves", 4, slot * stride) if m]}
                for slot in range(count)]

    def flush_text(self) -> list[str]:
        """The message box lines since the last call. A box still up is not reported twice."""
        lines = self.transcript.lines()
        if lines and lines[0] == self.kept_text:
            lines = lines[1:]
        del self.transcript.entries[:-1]
        self.kept_text = " ".join(self.transcript.entries[-1]) if self.transcript.entries else ""
        return [line for line in lines if line]

    # ------------------------------------------------------------------ hooks

    def _battle_start(self) -> None:
        if self.battle is not None:
            return
        h = self.h
        trainer = bool(h.read8("wIsTrainerBattle"))
        opponent = (f"{self.trainers.get(h.read8('wCurOpponent'))} #{h.read8('wTrainerNo')}" if trainer
                    else f"wild {self.text('wEnemyMonNick')}")
        self.telemetry.begin_battle(opponent)
        difficulty = h.read8("wOptions2") & 7
        self.battle = {
            "frame": h.pyboy.frame_count, "trainer": trainer, "opponent": opponent, "map": self.maps.get(h.read8("hCurMap")),
            "battle_count": h.read8("wBattleCount"),
            "difficulty": DIFFICULTIES[difficulty] if difficulty < len(DIFFICULTIES) else difficulty,
            "player_party": self.party("player"), "enemy_party": self.party("enemy") if trainer else [],
            "intro": self.flush_text(), "turns": [], "blackout": False,
        }
        self.turn = None
        self.bot_switched = False

    def close_turn(self) -> None:
        if self.turn is not None:
            self.turn["text"] = self.flush_text()
            self.battle["turns"].append(self.turn)
            self.turn = None

    def _turn_start(self) -> None:
        self.close_turn()
        state = policies.read_state(self.h)
        if not state.enemy.hp or self.battle is None:
            return  # this label also runs on the way to a faint
        self.state = state
        self.scored_from = len(self.telemetry.decisions)
        foes = self.party("enemy") if self.battle["trainer"] else []
        self.turn = {
            "frame": self.h.pyboy.frame_count, "you": self.side("Player", state.player, state.enemy),
            "foe": self.side("Enemy", state.enemy, state.player),
            "you_slot": state.active_slot, "foe_slot": self.h.read8("wEnemyMonPartyPos"),
            "you_alive": sum(mon.hp > 0 for mon in state.party),
            "foe_alive": sum(mon["hp"] > 0 for mon in foes) if self.battle["trainer"] else 1,
            "foe_party": [{key: mon[key] for key in ("hp", "status")} for mon in foes],
            "menu": False, "hits": [],
        }

    def _menu(self) -> None:
        """Just before the player's menu: the AI has planned, the player has not chosen."""
        if self.turn is None or self.turn["menu"]:
            return
        self.turn["menu"] = True
        self.turn["bot"] = self.bot_choice()
        plan = self.h.read8("wAITurnPlan")
        if plan & PLAN_PLANNED and plan & PLAN_SWITCH:
            self.turn["planned_switch"] = (plan & PLAN_SLOT) - 1
        largest = self.word("wAIPlayerKOMaxDamage")
        if largest & 0x8000:
            self.turn["feared_hit"] = {"damage": largest & 0x1FFF, "at_least": bool(largest & 0x4000),
                                       "ko": self.h.read8("wAIPlayerKOCache") == 2}

    def bot_choice(self) -> str:
        target = policies.choose_switch(self.rules, self.state, BOT, self.bot_switched)
        if target is not None:
            return f"switch to {self.party('player')[target]['species']}"
        return self.move(self.state.player.moves[policies.choose_slot(self.rules, self.state, BOT)])

    def _player_committed(self) -> None:
        if self.turn is None or "you_did" in self.turn:
            return
        h, turn = self.h, self.turn
        slot, move = h.read8("wPlayerMonNumber"), h.read8("wPlayerSelectedMove")
        turn["free_choice"] = False
        self.bot_switched = False
        if slot != turn["you_slot"]:
            turn["you_did"] = f"switch to {self.species.get(h.read8('wBattleMonSpecies'))}"
            turn["free_choice"] = self.bot_switched = True
        elif not turn["menu"]:
            turn["you_did"] = f"(locked in) {self.move(move)}"
        elif h.read8("wActionResultOrTookBattleTurn"):
            turn["you_did"] = f"item {self.items.get(h.read8('wCurItem'))}"
        elif self.state.player.status & policies.SLP_MASK:
            turn["you_did"] = "(asleep)"
        elif move == CANNOT_MOVE:
            turn["you_did"] = "(trapped)"
        else:
            turn["you_did"] = self.move(move)
            turn["free_choice"] = True

    def _ai_committed(self) -> None:
        if self.turn is None:
            return
        h, turn = self.h, self.turn
        slot = h.read8("wEnemyMonPartyPos")
        if h.pyboy.register_file.F & 0x10:  # carry: the trainer spent the turn on a switch or an item
            turn["ai_did"] = (f"switch to {self.species.get(h.read8('wEnemyMonSpecies'))}"
                              if slot != turn["foe_slot"] else "trainer action")
        else:
            move = h.read8("wEnemySelectedMove")
            turn["ai_did"] = "(cannot move)" if move == CANNOT_MOVE else self.move(move)
            if self.battle["trainer"] and len(self.telemetry.decisions) == self.scored_from:
                # It chose nothing this turn, so the selected move is an old one.
                state = turn["foe"]["status"]
                turn["ai_did"] = ("(asleep)" if state.startswith("SLP") else "(frozen)" if state == "FRZ"
                                  else f"(locked in) {turn['ai_did']}")
        if len(self.telemetry.decisions) > self.scored_from:
            scored = self.telemetry.decisions[-1]
            turn["ai_tier"] = scored["tier"]
            turn["ai_scores"] = [
                {"move": self.move(move), "score": None if score >= SCORE_DISABLED else score,
                 "why": {part["layer"]: part["delta"][number] for part in scored["layer_trace"]
                         if part["delta"][number]}}
                for number, (move, score) in enumerate(zip(scored["moves"], scored["scores"])) if move]

    def _hit(self, by: str) -> None:
        damage = self.word("wDamage")
        if self.turn is None or not damage:
            return
        self.turn["hits"].append({
            "by": by, "move": self.move(self.h.read8("wPlayerMoveNum" if by == "player" else "wEnemyMoveNum")),
            "damage": damage, "hp_before": self.word("wEnemyMonHP" if by == "player" else "wBattleMonHP"),
            "crit": self.h.read8("wCriticalHitOrOHKO") == 1})

    def _blackout(self) -> None:
        if self.battle is not None:
            self.battle["blackout"] = True

    def _battle_end(self) -> None:
        if self.battle is None:
            return
        self.close_turn()
        battle, self.battle = self.battle, None
        result = 1 if battle["blackout"] else self.h.read8("wBattleResult")
        battle.update(result=RESULTS.get(result, result), end_frame=self.h.pyboy.frame_count)
        battle["player_hp_after"] = [mon["hp"] for mon in self.party("player")]
        record = self.telemetry.end_battle(result)
        if record:
            battle["tier"], battle["flags"] = record["tier"], record["flags"]
            battle["setup"] = [{key: item[key] for key in ("name", "outcome", "faster")} for item in record["setup"]]
        self.battles.append(battle)
        if self.on_battle:
            self.on_battle(battle)


# ---------------------------------------------------------------------- readable log

def describe(mon: dict) -> str:
    extra = [mon["status"], *mon["effects"], *(f"{name}{value:+d}" for name, value in mon["stages"].items())]
    extra = [word for word in extra if word]
    return f"{mon['name']} L{mon['level']} {mon['hp']}/{mon['max_hp']}" + (f" [{', '.join(extra)}]" if extra else "")


def render(battles: list[dict], title: str) -> str:
    free = [t for b in battles if b["trainer"] for t in b["turns"] if t.get("free_choice")]
    same = sum(t["you_did"] == t["bot"] for t in free)
    lines = [f"# Battle log: {title}", "",
             f"{len(battles)} battles, {sum(b['trainer'] for b in battles)} against trainers. "
             f"The test bot would have made the same choice on {same} of {len(free)} free turns against trainers.",
             "", "Percentages are expected damage as a share of the target's current HP. Lower AI scores are better;",
             "the brackets show what moved a score from its start of 20."]
    for number, battle in enumerate(battles, 1):
        tier = f", AI tier {battle['tier']}" if battle.get("tier") is not None else ""
        lines += ["", f"## {number}. {battle['opponent']}: {battle['result']}", "",
                  f"{battle['map']}, battle count {battle['battle_count']}, {battle['difficulty']}{tier}, "
                  f"{len(battle['turns'])} turns. Flags: {', '.join(battle.get('flags', [])) or 'none'}."]
        for name, key in (("Your team", "player_party"), ("Their team", "enemy_party")):
            if battle[key]:
                lines.append(f"- {name}: " + "; ".join(
                    f"{mon['species']} L{mon['level']} ({', '.join(mon['moves'])})" for mon in battle[key]))
        for index, turn in enumerate(battle["turns"], 1):
            order = "you are faster" if turn["you"]["speed"] > turn["foe"]["speed"] else (
                "they are faster" if turn["you"]["speed"] < turn["foe"]["speed"] else "equal speed")
            lines += ["", f"**Turn {index}{' (MARKED)' if turn.get('marked') else ''}.** {describe(turn['you'])} "
                          f"vs {describe(turn['foe'])} ({order}, {turn['you_alive']} v {turn['foe_alive']} left)"]
            if turn.get("ai_scores"):
                share = {move["move"]: move["pct"] for move in turn["foe"]["moves"]}
                scores = []
                for item in turn["ai_scores"]:
                    why = ", ".join(f"{layer} {delta:+d}" for layer, delta in item["why"].items())
                    shown = "barred" if item["score"] is None else item["score"]
                    scores.append(f"{item['move']} {shown}" + (f" ({why})" if why and item["score"] else "")
                                  + f" {share.get(item['move'], 0)}%")
                lines.append("- AI scores: " + "; ".join(scores))
            if "feared_hit" in turn:
                fear = turn["feared_hit"]
                lines.append(f"- AI feared a hit of {'at least ' if fear['at_least'] else ''}{fear['damage']}"
                             + (", a KO" if fear["ko"] else ""))
            if turn.get("fear"):
                lines.append(f"- You feared: {turn['fear']}")
            bot = f" (bot: {turn['bot']})" if turn.get("free_choice") and turn["bot"] != turn["you_did"] else ""
            lines.append(f"- You: **{turn.get('you_did', '?')}**{bot}. AI: **{turn.get('ai_did', '?')}**")
            if turn["hits"]:
                lines.append("- Hits: " + "; ".join(
                    f"{'you' if hit['by'] == 'player' else 'AI'} {hit['move']} {hit['damage']} of {hit['hp_before']}"
                    + (" crit" if hit["crit"] else "") for hit in turn["hits"]))
            if turn["text"]:
                lines.append("- " + " / ".join(turn["text"]))
    return "\n".join(lines) + "\n"


def write(battles: list[dict], directory: Path, title: str) -> None:
    (directory / "battles.jsonl").write_text(
        "".join(json.dumps(battle, separators=(",", ":")) + "\n" for battle in battles), encoding="utf-8")
    (directory / "battles.md").write_text(render(battles, title), encoding="utf-8")


def place_marks(battles: list[dict], marks: list[list]) -> int:
    """Flag the turn each marked moment fell in. Returns how many were outside a battle."""
    outside = 0
    for frame, *_ in marks:
        turns = [turn for battle in battles if battle["frame"] <= frame <= battle["end_frame"]
                 for turn in battle["turns"] if turn["frame"] <= frame]
        if turns:
            turns[-1]["marked"] = True
        else:
            outside += 1
    return outside


def log_session(directory: Path) -> tuple[str, bool]:
    import replay
    from harness import RedRogueHarness

    session = replay.load(directory)
    with tempfile.TemporaryDirectory() as artifacts:
        harness = RedRogueHarness(session["rom"].parent, Path(artifacts), ram_path=directory / "start.sav",
                                  cgb_mode=session["info"]["cgb"], rom=session["rom"].stem, startup_sensitivity=None)
        # The harness simplifies some areas for its fixtures. A recording needs the game as it was.
        for area in ("cave", "forest", "facility", "cemetery"):
            name = f"allow_deep_{area}_floor"
            assert hasattr(harness, name), name
            setattr(harness, name, True)
        log = BattleLog(harness)
        differs: list[int] = []

        def on_check(frame: int, recorded: str, replayed: str) -> bool:
            if recorded != replayed:
                differs.append(frame)
            return not differs

        replay.drive(harness.pyboy, session, on_check)
        harness.close()
    if differs:
        return f"{directory.name}: the replay differs by frame {differs[0]}, so no log was written", False
    outside = place_marks(log.battles, session["marks"])
    write(log.battles, directory, directory.name)
    errors = log.errors + log.telemetry.errors + harness.hook_errors
    text = f"{directory.name}: {len(log.battles)} battles, {sum(len(b['turns']) for b in log.battles)} turns"
    text += f", {len(session['marks'])} marks ({outside} outside battles)" if session["marks"] else ""
    text += ", one battle unfinished" if log.battle else ""
    text += "".join(f"\n  ERROR {error}" for error in errors[:5])
    return text, not errors


def main() -> int:
    import core

    parser = argparse.ArgumentParser(description="Write a turn-by-turn battle log for recorded sessions.")
    parser.add_argument("sessions", type=Path, nargs="*", help="session folders (default: all)")
    parser.add_argument("--jobs", type=int, default=4)
    args = parser.parse_args()
    sessions = args.sessions or sorted(path.parent for path in core.HOME.glob("sessions/*/session.json"))
    if not sessions:
        print("No sessions found.")
        return 1
    with ProcessPoolExecutor(min(args.jobs, len(sessions))) as pool:
        results = list(pool.map(log_session, sessions))
    for text, _ in results:
        print(text)
    return 0 if all(ok for _, ok in results) else 1


if __name__ == "__main__":
    sys.exit(main())
