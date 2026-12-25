"""hit_damage.py against the ROM's own damage routines."""
import random
import sys
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parents[1] / "tools/pyboy_smoke")]

import benchmark_policies as policies  # noqa: E402
import hit_damage  # noqa: E402
from routine_session import isolated_routine_calls  # noqa: E402
from source_constants import parse_rgbds_constants  # noqa: E402
from test_smoke import REPO_ROOT, HarnessTestCase  # noqa: E402

SPECIES = parse_rgbds_constants(REPO_ROOT / "constants/pokemon_constants.asm")
MOVES = ("EXPLOSION", "SELFDESTRUCT", "BODY_SLAM", "EARTHQUAKE", "BONEMERANG", "HYPER_BEAM", "DIG", "FLY",
         "SOLARBEAM", "THUNDERBOLT", "SURF", "PSYCHIC_M", "ICE_BEAM", "SLASH", "PIN_MISSILE", "MEGA_DRAIN")
# An ordinary Pokemon, then the special forms that change damage, then a Marowak that is not one.
ATTACKERS = (("TAUROS", 0), ("MAROWAK", 1), ("PIKACHU", 1), ("FARFETCHD", 1), ("MAROWAK", 0))


class HitDamageTest(HarnessTestCase):
    def setUp(self) -> None:
        super().setUp()
        self.harness.boot_to_lobby()
        self.session = isolated_routine_calls(self.harness)
        self.session.__enter__()
        self.rules = policies.load_rules(REPO_ROOT)

    def tearDown(self) -> None:
        try:
            self.session.__exit__(None, None, None)
        finally:
            self.harness.close()

    def word(self, label: str, value: int | None = None) -> int:
        h = self.harness
        if value is not None:
            h.write8(label, value >> 8)
            h.write8(label, value & 0xFF, offset=1)
        return h.read8(label) << 8 | h.read8(label, 1)

    def board(self, rng: random.Random, species: str, special: int) -> None:
        """Two active Pokemon with random types, levels, stats, stages' results and screens."""
        h, types = self.harness, sorted(set(self.rules.types.values()) & {pair[0] for pair in self.rules.chart})
        for label in ("wBattleMon", "wEnemyMon"):
            for slot in (1, 2):
                h.write8(f"{label}Type{slot}", rng.choice(types))
            for stat in ("Attack", "Defense", "Speed", "Special"):
                self.word(f"{label}{stat}", rng.choice((rng.randint(5, 255), rng.randint(200, 999))))
            h.write8(f"{label}Level", rng.randint(5, 100))
            self.word(f"{label}HP", 300)
            self.word(f"{label}MaxHP", 300)
        for side in ("Player", "Enemy"):
            for stat in ("Attack", "Defense", "Special"):
                self.word(f"w{side}MonUnmodified{stat}", rng.randint(5, 700))
        h.write8("wBattleMonSpecies", SPECIES[species])
        h.write8("wBattleMonCatchRate", special * hit_damage.SPECIAL_FORM)
        # Transformed: the ROM then reads the enemy's unmodified stats instead of rebuilding them from its DVs.
        h.write8("wEnemyBattleStatus3", 1 << 3 | rng.choice((0, 1 << 1, 1 << 2)))

    def rom_damage(self, move_id: int, critical: bool) -> int:
        h, move = self.harness, self.rules.moves[move_id]
        h.write8("hWhoseTurn", 0)
        for label, value in (("Num", move_id), ("Effect", move.effect), ("Power", move.power), ("Type", move.type)):
            h.write8(f"wPlayerMove{label}", value)
        h.write8("wCriticalHitOrOHKO", int(critical))
        h.write8("wMoveMissed", 0)
        h.write8("wDamageMultipliers", 10)
        seen = {}

        def leaving() -> None:
            seen.update((name, getattr(h.pyboy.register_file, name)) for name in "BCDE")

        h.hook_flag("GetDamageVarsForPlayerAttack.done", leaving)
        h.call_routine("GetDamageVarsForPlayerAttack")

        def entering(*_args) -> None:
            for name, value in seen.items():
                setattr(h.pyboy.register_file, name, value)

        h.register_hook("CalculateDamage", entering)
        try:
            h.call_routine("CalculateDamage")
        finally:
            h.unregister_hook("CalculateDamage", entering)
        h.call_routine("AdjustDamageForMoveType")
        return self.word("wDamage")

    def test_the_top_of_the_range_is_the_roms_damage(self) -> None:
        rng = random.Random(7)
        for species, special in ATTACKERS:
            for name in MOVES:
                self.board(rng, species, special)
                move_id = self.rules.move_ids[name]
                state = policies.read_state(self.harness)
                low, high = hit_damage.player_range(self.harness, self.rules, move_id, state.player, state.enemy)
                rom = self.rom_damage(move_id, species == "FARFETCHD" and bool(special))
                # A resisted hit rounds down once in the ROM and once here: never more than 1 apart.
                self.assertAlmostEqual(high, rom, delta=1, msg=(species, special, name, state.player, state.enemy))
                self.assertLessEqual(low, high)

    def test_every_roll_is_inside_the_range(self) -> None:
        rng = random.Random(3)
        self.board(rng, "TAUROS", 0)
        for offset in (1, 2):
            self.harness.write8(f"wEnemyMonType{offset}", self.rules.types["NORMAL"])
        move_id = self.rules.move_ids["BODY_SLAM"]
        state = policies.read_state(self.harness)
        low, high = hit_damage.player_range(self.harness, self.rules, move_id, state.player, state.enemy)
        rom = self.rom_damage(move_id, False)
        rolls = []
        for _ in range(25):
            self.word("wDamage", rom)
            self.harness.call_routine("RandomizeDamage")
            rolls.append(self.word("wDamage"))
        self.assertGreaterEqual(min(rolls), low, rolls)
        self.assertLessEqual(max(rolls), high, rolls)
        self.assertGreater(len(set(rolls)), 1)


if __name__ == "__main__":
    unittest.main()
