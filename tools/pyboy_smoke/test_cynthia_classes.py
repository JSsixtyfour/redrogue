"""Cynthia's two classes as trainers (CYNTHIA_PLAN_2026-12-19.md, phase 1): her name, portrait,
prize base, AI tier, battle and walk-up music. Her wild-area class plays at mini-boss strength
without being a Champion; the range tests that treated every class from RED_CHAMPION up as a
Champion must leave it out."""
from routine_session import isolated_routine_calls
from source_constants import parse_rgbds_constants, parse_trainer_class_indexes
from test_smoke import REPO_ROOT, HarnessTestCase

CLASSES = parse_trainer_class_indexes(REPO_ROOT / "constants/trainer_constants.asm")
MUSIC = parse_rgbds_constants(REPO_ROOT / "constants/music_constants.asm")
OPP_ID_OFFSET = 160
CHARMAP = {c: 0x80 + i for i, c in enumerate("ABCDEFGHIJKLMNOPQRSTUVWXYZ")}


class CynthiaClassTest(HarnessTestCase):
    def setUp(self):
        super().setUp()
        h = self.harness
        h.boot_fight2(seed=1)
        session = isolated_routine_calls(h)
        session.__enter__()
        self.addCleanup(session.__exit__, None, None, None)
        for name in ("wEndlessDepth", "wLinkState", "wGymLeaderNo", "wMoneyMatchState",
                     "wRogueFlagsBitfield", "wWitchChallenge"):
            h.write8(name, 0)
        h.set_difficulty("HARD")

    def test_name_and_portrait(self):
        h = self.harness
        want = [CHARMAP[c] for c in "CYNTHIA"] + [0x50]
        for name in ("CYNTHIA", "CYNTHIA_CHAMPION"):
            h.write8("wTrainerClass", CLASSES[name])
            h.call_routine("GetTrainerName_")
            self.assertEqual(list(h.read_bytes("wTrainerName", len(want))), want, name)
            h.call_routine("GetTrainerInformation")
            lo, hi = h.read_bytes("wTrainerPicPointer", 2)
            self.assertEqual((h.read8("wTrainerPicBank"), lo | hi << 8), h.symbols.get("CynthiaPic"), name)

    def prize(self, name, level):
        h = self.harness
        h.write8("wTrainerClass", CLASSES[name])
        h.call_routine("GetTrainerInformation")
        h.write8("wCurEnemyLevel", level)
        digits = h.call_routine("ComputeTrainerPrize", capture=lambda _: list(h.read_bytes("wAmountMoneyWon", 3)))
        return int("".join(f"{b:02x}" for b in digits))

    def test_prizes(self):
        """Hard pays 13% over the base. Field: a mini-boss's 150, on her own last level; Champion 300."""
        h = self.harness
        h.write8("wBattleCount", 7 * 8 + 4)
        self.assertEqual(self.prize("CYNTHIA", 51), self.prize("GREEN_MINIBOSS", 51))
        self.assertEqual(self.prize("CYNTHIA", 51), 150 * (51 + 51 * 13 // 100))
        self.assertEqual(self.prize("CYNTHIA_CHAMPION", 65), 300 * (65 + 65 * 13 // 100))

    def test_ai_tier(self):
        h = self.harness
        h.write8("wAIDebugTierOverride", 0)

        def tier(name, count):
            h.write8("wAITier", 0)
            h.write8("wBattleCount", count)
            h.write8("wTrainerClass", CLASSES[name])
            h.call_routine("AIResolveTier")
            return h.read8("wAITier") - 1

        for difficulty in ("VERY_EASY", "EASY", "NORMAL", "HARD", "VERY_HARD"):
            h.set_difficulty(difficulty)
            for count in (4, 12, 20, 28, 36, 44, 52, 60, 68):
                where = (difficulty, count)
                self.assertEqual(tier("CYNTHIA", count), tier("RIVAL_MINIBOSS", count), where)
                self.assertEqual(tier("CYNTHIA_CHAMPION", count), tier("COOLTRAINER_M", count), where)
                # the neighbours keep their tiers
                self.assertEqual(tier("RED_CHAMPION", count), tier("COOLTRAINER_M", count), where)
                self.assertEqual(tier("GREEN_MINIBOSS", count), tier("RIVAL_MINIBOSS", count), where)
                self.assertEqual(tier("JESSIE_JAMES", count), tier("COOLTRAINER_M", count), where)

    def test_battle_and_walk_up_music(self):
        h = self.harness
        songs, played = [], []
        h.register_hook("GetBattleMusicSong.done", lambda _: songs.append(h.pyboy.register_file.C))
        h.register_hook("PlayMusic", lambda _: played.append(h.pyboy.register_file.A))
        h.write8("wIsTrainerBattle", 1)
        h.write8("wEnemyPartyCount", 0)

        def battle(name, count):
            h.write8("wCurOpponent", OPP_ID_OFFSET + CLASSES[name])
            h.write8("wBattleCount", count)
            songs.clear()
            h.call_routine("GetBattleMusicSong")
            return songs[-1]

        for count in (20, 44, 73):
            for name in ("CYNTHIA", "CYNTHIA_CHAMPION"):
                self.assertEqual(battle(name, count), MUSIC["MUSIC_CYNTHIA_BATTLE"], (name, count))
        for name in ("RED_CHAMPION", "GREEN_CHAMPION"):
            self.assertEqual(battle(name, 73), MUSIC["MUSIC_FINAL_BATTLE"], name)
        h.write8("wEngagedTrainerClass", OPP_ID_OFFSET + CLASSES["CYNTHIA"])
        played.clear()
        h.call_routine("PlayTrainerMusic")
        self.assertEqual([s for s in played if s], [MUSIC["MUSIC_MEET_FEMALE_TRAINER"]])
