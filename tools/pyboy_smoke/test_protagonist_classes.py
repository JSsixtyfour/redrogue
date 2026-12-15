"""Red and Green as trainers: what they are called, look like, sound like, how well they play, and
what beating them pays."""
from routine_session import isolated_routine_calls
from source_constants import parse_rgbds_constants, parse_trainer_class_indexes
from test_smoke import REPO_ROOT, HarnessTestCase

CLASSES = parse_trainer_class_indexes(REPO_ROOT / "constants/trainer_constants.asm")
RAM = parse_rgbds_constants(REPO_ROOT / "constants/ram_constants.asm")
MUSIC = parse_rgbds_constants(REPO_ROOT / "constants/music_constants.asm")
OPP_ID_OFFSET = 160
MINIBOSSES = ("RIVAL_MINIBOSS", "GIOVANNI_MINIBOSS", "KARATE_MINIBOSS", "RED_MINIBOSS", "GREEN_MINIBOSS")
CHAMPIONS = ("RED_CHAMPION", "GREEN_CHAMPION")
# Last mini-boss slot per round on Hard, from the approved table (R1 Debug, R9 the clamp).
ACE = {1: 9, 2: 15, 3: 23, 4: 27, 5: 32, 6: 38, 7: 43, 8: 51, 9: 58}
PIKACHU = {2: 18, 3: 28, 4: 32, 5: 38, 6: 46, 7: 52, 8: 61}


class ProtagonistClassTest(HarnessTestCase):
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

    def prize(self, name, level):
        """Money (as an int) for beating `name` whose last mon is `level`."""
        h = self.harness
        h.write8("wTrainerClass", CLASSES[name])
        h.call_routine("GetTrainerInformation")
        h.write8("wCurEnemyLevel", level)
        digits = h.call_routine("ComputeTrainerPrize", capture=lambda _: list(h.read_bytes("wAmountMoneyWon", 3)))
        self.assertEqual(h.read8("wCurEnemyLevel"), level, "the battle level must not change")
        return int("".join(f"{b:02x}" for b in digits))

    def modified(self, level):
        h = self.harness
        h.write8("wCurEnemyLevel", level)
        h.call_routine("RogueApplyTrainerLevelModifiers")
        return h.read8("wCurEnemyLevel")

    def test_all_five_mini_bosses_pay_the_same(self):
        h = self.harness
        checked = 0
        for difficulty in ("VERY_EASY", "EASY", "NORMAL", "HARD", "VERY_HARD"):
            h.set_difficulty(difficulty)
            for witch in (0, RAM["CHALLENGE_INCREASED_LEVELS"]):
                h.write8("wWitchChallenge", witch)
                h.write8("wRogueFlagsBitfield", (1 << RAM["BIT_WITCH_ACCEPTED"]) if witch else 0)
                for tier in PIKACHU:
                    h.write8("wBattleCount", (tier - 1) * 8 + 4)
                    level, pikachu = self.modified(ACE[tier]), self.modified(PIKACHU[tier])
                    self.assertGreater(pikachu, level)
                    pays = {name: self.prize(name, pikachu if name == "RED_MINIBOSS" else level)
                            for name in MINIBOSSES}
                    self.assertEqual(len(set(pays.values())), 1, (difficulty, witch, tier, pays))
                    self.assertGreaterEqual(min(pays.values()), 150 * level)
                    checked += 1
        self.assertEqual(checked, 5 * 2 * len(PIKACHU))

    def test_exact_prizes(self):
        h = self.harness
        h.write8("wBattleCount", 7 * 8 + 4)
        for name in MINIBOSSES:
            self.assertEqual(self.prize(name, 61 if name == "RED_MINIBOSS" else 51), 8550, name)
        # Victory Road: round 9, the Rival's own ace.
        h.write8("wBattleCount", 8 * 8 + 4)
        self.assertEqual(self.prize("RIVAL_MINIBOSS", 58), 150 * (58 + 58 * 13 // 100))
        # A Champion pays for the level he really fields, Red's 75 included.
        for name, level in (("RIVAL3", 65), ("RED_CHAMPION", 75), ("GREEN_CHAMPION", 65)):
            self.assertEqual(self.prize(name, level), 300 * (level + level * 13 // 100), name)

    def test_names_are_literal(self):
        h = self.harness
        # RED and GREEN in the game's text, whatever the player and the rival chose
        text = {"RED": [0x91, 0x84, 0x83, 0x50], "GREEN": [0x86, 0x91, 0x84, 0x84, 0x8D, 0x50]}
        for offset, byte in enumerate([0x80, 0x50]):
            h.write8("wPlayerName", byte, offset)
            h.write8("wRivalName", byte, offset)
        for name in ("RED_MINIBOSS", "GREEN_MINIBOSS", *CHAMPIONS):
            h.write8("wTrainerClass", CLASSES[name])
            h.call_routine("GetTrainerName_")
            want = text[name.split("_")[0]]
            self.assertEqual(list(h.read_bytes("wTrainerName", len(want))), want, name)
        # the table's neighbours still line up
        h.write8("wTrainerClass", CLASSES["KARATE_MINIBOSS"])
        h.call_routine("GetTrainerName_")
        self.assertEqual(list(h.read_bytes("wTrainerName", 7)), [0x8A, 0x8E, 0x88, 0x82, 0x87, 0x88, 0x50])

    def test_portraits(self):
        h = self.harness
        for name in ("RED_MINIBOSS", "GREEN_MINIBOSS", *CHAMPIONS):
            h.write8("wTrainerClass", CLASSES[name])
            h.call_routine("GetTrainerInformation")
            lo, hi = h.read_bytes("wTrainerPicPointer", 2)
            label = "RedPicFront" if name.startswith("RED") else "GreenPicFront"
            self.assertEqual((h.read8("wTrainerPicBank"), lo | hi << 8), h.symbols.get(label), name)

    def test_mini_boss_skill_tier_matches_the_rivals(self):
        h = self.harness
        h.write8("wAIDebugTierOverride", 0)

        def tier(name, count):
            h.write8("wAITier", 0)
            h.write8("wBattleCount", count)
            h.write8("wTrainerClass", CLASSES[name])
            h.call_routine("AIResolveTier")
            return h.read8("wAITier") - 1

        for count in (12, 28, 44, 60):
            want = tier("RIVAL_MINIBOSS", count)
            for name in ("GIOVANNI_MINIBOSS", "KARATE_MINIBOSS", "RED_MINIBOSS", "GREEN_MINIBOSS"):
                self.assertEqual(tier(name, count), want, (name, count))
            # the class after the range gets no bump
            self.assertEqual(tier("RED_CHAMPION", count), tier("COOLTRAINER_M", count), count)
        # Hard: 1/2/2/3/3/3/3 over rounds 2-8
        self.assertEqual([tier("RED_MINIBOSS", r * 8 + 4) for r in range(1, 8)], [1, 2, 2, 3, 3, 3, 3])

    def test_music_follows_the_rivals(self):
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

        for count in (12, 28, 44, 60):
            for name in ("RED_MINIBOSS", "GREEN_MINIBOSS"):
                self.assertEqual(battle(name, count), battle("RIVAL_MINIBOSS", count), (name, count))
        for name in CHAMPIONS:
            self.assertEqual(battle(name, 73), MUSIC["MUSIC_FINAL_BATTLE"], name)
        for name in ("RIVAL_MINIBOSS", "RED_MINIBOSS", "GREEN_MINIBOSS"):
            h.write8("wEngagedTrainerClass", OPP_ID_OFFSET + CLASSES[name])
            played.clear()
            h.call_routine("PlayTrainerMusic")
            self.assertEqual([s for s in played if s], [MUSIC["MUSIC_MEET_RIVAL"]], name)
