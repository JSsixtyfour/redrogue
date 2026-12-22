"""Red Rogue balance model: Monte-Carlo simulation of whole runs, offline.

Every rule here mirrors a named routine in the ROM; the routine is cited next
to the function that copies it. Tables and knobs come from parse.py, never from
literals in this file, so `--set KNOB=VALUE` answers "what if" without a build.

What the player does is a POLICY (Config), not a guess about the ROM: which
optional doors they take, which mon takes the KOs. The player is assumed to win
every battle; how hard that is gets measured separately (Phase 3).

Usage:
  python tools/balance/model.py --runs 2000 --difficulty normal --exp-all 0
  python tools/balance/model.py --set GYM_R5_BASE=35 --set WILD_BUDGET_BASE=14
  python tools/balance/model.py --runs 200 --selfcheck
  python tools/balance/model.py --runs 2000 --witch-exp-start-count 17
"""

from __future__ import annotations

import argparse
import random
import re
import statistics
import sys
from dataclasses import dataclass, field, replace
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import parse  # noqa: E402
from parse import EVOLVE_ITEM, EVOLVE_TRADE, GameData  # noqa: E402

_LEVEL_CAPS = parse.parse_rgbds_constants(parse.ROOT / "constants" / "battle_constants.asm")
# The player's cap (level-ups, rewards, wild-area bosses, gifts) and the enemy
# cap (the level funnel), ENDLESS_MODE_CHECKPOINT_G.md: 235 and 255.
MAX_LEVEL = _LEVEL_CAPS["MAX_LEVEL"]
ENEMY_MAX_LEVEL = _LEVEL_CAPS["ENEMY_MAX_LEVEL"]
DIFFICULTIES = ("normal", "easy", "very_easy", "hard", "very_hard")   # DIFFICULTY_* order
# The LEVELS ladder as the ROM reads it (balance_constants.asm DIFF_*, since 2026-10-09):
# signed enemy-level percent and prize bonus percent per stored setting. HARD is
# the balance baseline (0%), and the model's default difficulty.
_KNOBS = parse.load_knobs()
DIFFICULTY_LEVEL_PCT = {d: _KNOBS[f"DIFF_LEVEL_PCT_{d.upper()}"] for d in DIFFICULTIES}
DIFFICULTY_PRIZE_PCT = {d: _KNOBS[f"DIFF_PRIZE_BONUS_PCT_{d.upper()}"] for d in DIFFICULTIES}
# DifficultyLevelCap (2026-12-05): the most a named setting moves a level,
# |pct| // 10 * DIFF_LEVEL_CAP_PER_10PCT, or DIFF_LEVEL_CAP_UP_PER_10PCT for a
# positive pct (rgbds: |pct| * cap / 10, the same for multiples of 10).
DIFFICULTY_LEVEL_CAP = {
    d: abs(p) * _KNOBS["DIFF_LEVEL_CAP_UP_PER_10PCT" if p > 0 else "DIFF_LEVEL_CAP_PER_10PCT"] // 10
    for d, p in DIFFICULTY_LEVEL_PCT.items()}
GYM_BAND_ROUNDS = 2  # party_specs.asm
KANTO_LEADERS = ("Brock", "Misty", "LtSurge", "Erika", "Koga", "Blaine", "Sabrina", "Giovanni")
KANTO_E4 = ("Lorelei", "Bruno", "Agatha", "Lance")
STAGE_EVENTS = (  # StageEventTrainerTable order; (class, flat pool or banded roster prefix)
    ("JESSIE_JAMES", "JessieJames"),
    ("PSYCHIC_TR", "Psychic"),
    ("BURGLAR", "Burglar"),
    ("NURSE_JOY", "NurseJoy"),
    ("OFFICER_JENNY", "OfficerJenny"),
    ("CYNTHIA", "Cynthia"),          # Time Warp runs only (StageEventRoll); protagonist_battle builds her
)
# Odds-ladder thresholds (engine/pokemon/rarity.asm): a roll b <= POKEBALL_ODDS is
# the pokeball tier, b <= GREATBALL_ODDS greatball, otherwise ultraball.
POKEBALL_ODDS = 0x7F
GREATBALL_ODDS = 0x66 + 0x7F
GROWTH_CURVES = ("GROWTH_MEDIUM_FAST", "GROWTH_MEDIUM_SLOW", "GROWTH_FAST", "GROWTH_SLOW")
PARTY_GEN_MAX_RETRIES = 8
AMULET_COIN_PCT = (10, 15, 20)


def class_name(camel: str) -> str:
    """Record label -> trainer class constant: LtSurge -> LT_SURGE, KogaE4 -> KOGA_E4."""
    out = ""
    for i, ch in enumerate(camel):
        if i and ch.isupper():
            out += "_"
        out += ch.upper()
    return out


def bcd(value: int) -> int:
    """A BCD knob ($3000) as the decimal amount it displays (3000)."""
    return int(f"{value:x}")


# =============================================================================
# Config
# =============================================================================

@dataclass
class Config:
    difficulty: str = "hard"         # the balance baseline; the ROM's new-game default is "normal"
    exp_all: int | str | None = "equal"  # the ROM's EXP Share option: "equal" = on, None/"off" = off;
                                     # 0-3 = the retired key-item tiers;
                                     # "a"/"b"/"c" = the Phase 5 option candidates (exp_share_split)
    exp_boost: bool = True           # False = drop BoostExp's x1.5 (the parity-at-x1.0 lever)
    # Explicit alternative scenario: the permanent witch EXP prize is owned
    # before battles at this wBattleCount or later. None = never acquired.
    witch_exp_start_count: int | None = None
    # What-if over-level EXP penalty: ((gap, shift), ...) checked in order; a
    # recipient whose level exceeds the KO'd mon's by >= gap gets exp >> shift.
    # Levels are read on the recipient's own growth curve. () = off (the ROM today).
    overlevel: tuple[tuple[int, int], ...] = ()
    groups: tuple[str, ...] = ("KANTO",)
    take_wild: float = 0.5           # chance the player picks an optional wild-area door
    take_miniboss: float = 1.0       # chance the player picks the mini-boss door
    fight_stage_event: float = 1.0   # chance the player fights an armed stage event
    # None = measured layouts (data/wild_paths.json). An int = exactly that many
    # encounter rolls per wild area: no deep-floor walking and no `explore`.
    wild_steps: int | None = None
    wild_path: str = "full"          # full: collect every ball, then the boss; beeline: straight to the boss
    # Wild-area extras (added 2026-12-12; before that the model had none of them).
    # Wins on every procedural map, the Forest rest house and both subrooms skip
    # wBattleCount's increment (TrainerBattleVictory), so all of these are extra EXP.
    wild_trainers: float = 1.0       # chance the player fights each optional wild-area trainer
    # Steps walked / the measured path (1.0 = shortest path). 1.5 = the player the
    # level curve is solved for (chosen 2026-12-12: a typical player wanders past
    # the shortest route; the per-trainer budget cut keeps 1.5 vs 2.0 within 0.1).
    explore: float = 1.5
    deep_floors: bool = True         # DeepRampRoll: a deep floor 2 (Cemetery: two more floors)
    # Each trainer present in a wild area lowers its encounter cap: "rom" = the
    # ROM's rule (SetWildAreaBudget); 0 = no cut (the ROM before 2026-12-12);
    # N = by N each; "mons"/"half"/"halfup" = by its party size, or half of it.
    # Never below budget_floor.
    budget_per_trainer: int | str = "rom"
    budget_floor: int = 0
    # Steps a deep floor adds, as a fraction of one more measured floor-1 path of the
    # same type (Cemetery: of its whole 4-floor path). ESTIMATE, not measured: the
    # deep floors have no wild_paths.json entry yet. The encounter cap is shared
    # with floor 1, so this only matters while a visit is under the cap.
    deep_steps: dict = field(default_factory=lambda: {"cave": 1.0, "forest": 0.5,
                                                      "facility": 0.5, "cemetery": 0.5})
    policy: str = "carry"            # carry: the starter takes every KO; rotate: KOs spread
    amulet_coin: int = 0             # 0 = none, 1-3 = tier
    champion: str = "RIVAL3"         # RIVAL3, RED, GREEN, CYNTHIA, or DRAW (see champion_for_run)
    # What the player looks like: "RED" or "GREEN" removes that mini-boss and Champion
    # from every draw (MiniBossIsPlayersDouble). None = anything else.
    appearance: str | None = None
    reward_joins: int = 1            # reward mons that join per stage (bench)
    # The player's starter: "random" = Oak's Lab's roll (rogue_pokemon_randomized_batch,
    # the reward odds ladder), or a GROWTH_* name to pin the starter's curve (what-if).
    starter: str = "random"
    # --- What-ifs for the 2026-10-09 player-feedback pass (defaults = the ROM today) ---
    starter_level: int = 8           # STARTER_LEVEL (balance_constants.asm), 5 until 2026-10-10
    rival_level: int = 8             # the Oak's Lab rival's starter (Rival1Data, STARTER_LEVEL)
    # Rounds (1-8) whose route is skipped: the previous gym's leader is followed by
    # the Reward Room (one reward join) and this round's gym, and wBattleCount gets
    # the ROUTE_BATTLES credit a wild-area exit gives. () = every round has a route.
    # The ROM since 2026-10-10: PAIR_BADGES_A/B + 1 (round_constants.asm), checked
    # against the knobs by --selfcheck.
    skip_rounds: tuple[int, ...] = (4, 7)
    money_mult: float = 1.0          # per-tier prize money multiplier (proposed ladder)
    # Bridge (gift) rooms, two per run (BridgeShouldOccur): the chance the player
    # takes a Pokemon when one of the room's 3 offers is a Pokemon. 0 = never
    # (items/moves/effects instead), which drops bridges out of the level curve.
    bridge_take_mon: float = 1.0
    # Stage-reward luck (Random_Pokemon_Selection on the REWARD_CLASS_STAGE ladder).
    # Player choices, all off by default so the curve's seeded runs are unchanged:
    # the witch's permanent rarity prize owned from this wBattleCount (None = never);
    # the chance the player takes the Fan Club's rarity gift when a bridge room offers
    # it (0 = never, and no RNG is drawn); Rare Scope's tier, equipped (0-3); the Dorm
    # PC reduced-rarity run challenge. Mini-boss stages are simulated, not chosen here.
    reward_prize_start_count: int | None = None
    take_rarity_gift: float = 0.0
    rare_scope: int = 0
    reduced_rarity: bool = False
    # Endless mode (ENDLESS_MODE_CHECKPOINT_D.md): circuits played past the first
    # Champion, and the per-round level rows (EndlessLevelRows, rounds
    # ENDLESS_FIRST_ROUND on, held at the last row; checkpoint G). None = read data/balance/endless_levels.asm.
    endless_depth: int = 0
    endless_rows: tuple[int, ...] | None = None
    # Runtime, set by Simulator.p() for the battle being built: the Endless
    # level bonus RogueApplyTrainerLevelModifiers adds before the difficulty %.
    level_bonus: int = 0


# The 2026-10-09 Phase 0 PROPOSAL, kept for tools/balance/feedback_curves.py's
# what-ifs (difficulty="pct:N" plus money_mult; a "pct:" difficulty gets no ROM
# prize bonus). The ROM ladder is DIFFICULTY_LEVEL_PCT / DIFFICULTY_PRIZE_PCT.
PROPOSED_TIERS = {
    "very_easy": (-30, 1.05 * 1.3),
    "easy": (-20, 1.05 * 1.2),
    "normal": (-10, 1.05 * 1.1),
    "hard": (0, 1.05),
    "very_hard": (10, 1.05),
}


# =============================================================================
# ROM mirrors: levels
# =============================================================================

def apply_difficulty(level: int, difficulty: str, bonus: int = 0) -> int:
    """The level funnel (func_enc_gen.asm): the Endless bonus (EndlessLevelBonus,
    saturating at 255), then RogueApplyDifficulty's level +/- level*|pct|//100
    capped at DIFFICULTY_LEVEL_CAP,
    floor 1, then the 1..ENEMY_MAX_LEVEL clamp it applies on every path. A named setting reads
    DIFFICULTY_LEVEL_PCT; "pct:N" is a what-if."""
    level = min(level + bonus, 255)
    p = int(difficulty[4:]) if difficulty.startswith("pct:") else DIFFICULTY_LEVEL_PCT[difficulty]
    delta = level * abs(p) // 100
    if not difficulty.startswith("pct:"):  # the ROM's cap; "pct:N" what-ifs predate it
        delta = min(delta, DIFFICULTY_LEVEL_CAP[difficulty])
    if p < 0:
        return min(max(1, level - delta), ENEMY_MAX_LEVEL)
    return min(level + delta, ENEMY_MAX_LEVEL)


def evolve_by_level(g: GameData, cfg: Config, species: str, level: int, rng: random.Random) -> str:
    """EvolvePoolMon: exact form lists, uniform branches, and unlock gates."""
    while True:
        origin = g.species[species]
        # The ROM samples uniformly over unlocked EeveeBranches at level 35+.
        if species == "EEVEE" and level >= 35:
            branches = [s for s in g.eevee_branches
                        if not g.species[s].form or g.species[s].form_group in cfg.groups]
            return rng.choice(branches)
        eligible = []
        for method, min_level, target in g.species[species].evos:
            if method in (EVOLVE_ITEM, EVOLVE_TRADE) and level < 35:
                continue
            if level < min_level:
                continue
            destination = g.species[target]
            cls = parse.classify(g.rarity, destination.base_species, cfg.groups)
            if cls is not None and cls[0] not in cfg.groups:
                continue
            # A form's own list carries its form forward ungated; base-list
            # form branches require their form group to be unlocked.
            if (not origin.form and destination.form
                    and destination.form_group not in cfg.groups):
                continue
            eligible.append(target)
        if not eligible:
            return species
        species = eligible[0] if len(eligible) == 1 else rng.choice(eligible)
        if not origin.form and g.species[species].form:
            return species  # base-list exact-form choices finish this call


def scale_trainer_evolution(g: GameData, cfg: Config, species: str, level: int, rng: random.Random) -> str:
    """ScaleTrainer_evolution: use the trainer mon's displayed level directly."""
    return evolve_by_level(g, cfg, species, level, rng)


def rival_starter_evolve(g: GameData, species: str, level: int,
                        cfg: Config, rng: random.Random) -> str:
    """PatchRivalStarterSpecies uses the shared generated evolution path."""
    return evolve_by_level(g, cfg, g.species[species].base_species, level, rng)


# =============================================================================
# ROM mirrors: species rolls
# =============================================================================

def roll_tier_species(g: GameData, cfg: Config, tier: int, rng: random.Random,
                      prefer: str | None = None) -> str:
    """RogueRollGroupForTier + RogueRollSpeciesInList: uniform over the union
    of the active groups' base forms at this tier; Kanto pokeball fallback.
    prefer = a group whose count weighs CYNTHIA_WARP_WEIGHT times (wRoguePreferGroup)."""
    if prefer is None:                # the ordinary roll, RNG stream unchanged
        union = [s for grp in cfg.groups
                 for s in parse.base_species_for_tier(g.rarity, grp, tier, cfg.groups)]
        return rng.choice(union or g.rarity["KANTO"][0].base)
    weight = 1 << g.knobs["CYNTHIA_WARP_WEIGHT_SHIFT"]
    lists = [(parse.base_species_for_tier(g.rarity, grp, tier, cfg.groups), weight if grp == prefer else 1)
             for grp in cfg.groups]
    lists = [(lst, w) for lst, w in lists if lst]
    if not lists:
        return rng.choice(g.rarity["KANTO"][0].base)
    lst = rng.choices([lst for lst, _ in lists], weights=[len(lst) * w for lst, w in lists])[0]
    return rng.choice(lst)


def get_rand_mon(g: GameData, cfg: Config, b_class: int, rng: random.Random) -> str:
    """GetRandMon: b = 4 pokeball .. 1 masterball -> tier 4 - b. Base form only."""
    return roll_tier_species(g, cfg, 4 - b_class, rng)


def spread_class(roll: int, bonus: int, widths: list[int]) -> int:
    """RollSpreadClass (home/rarity_class.asm): widths are the cumulative class
    widths below the top class. The bonus cascades: it drains the lowest band
    and splits what it takes evenly over every class above (remainder to the
    top), then whatever is left drains the next band up, and so on."""
    w = [b - a for a, b in zip([0] + widths, widths)]
    left = bonus
    for i in range(len(w)):
        if not left:
            break
        taken = min(left, w[i])
        w[i] -= taken
        left -= taken
        share = taken // (len(w) - i)
        for j in range(i + 1, len(w)):
            w[j] += share
    cum = 0
    for k, width in enumerate(w):
        cum += width
        if roll < cum:
            return k + 1
    return len(w) + 1


WILD_CLASS_WIDTHS = [205, 205 + 38, 205 + 38 + 10]

# Reward-mon ladders (engine/pokemon/random_pokemon_selection.asm): the base table
# (RewardClassWidths), the stage-reward table that opens masterball once any luck
# is live (StageRewardClassWidths), and the reverse cascade (RewardClassWidthsDown).
REWARD_WIDTHS = [POKEBALL_ODDS + 1, GREATBALL_ODDS + 1]
STAGE_REWARD_WIDTHS = REWARD_WIDTHS + [255]
REWARD_DOWN_WIDTHS = [256 - (GREATBALL_ODDS + 1), 256 - (POKEBALL_ODDS + 1)]
# The round ramp (2026-12-22): RewardLadderRow picks the plain and stage tables from
# reward_class_width_rows by run round (0-8); the starter (Oak's Lab) keeps the fixed
# tables above, and so does the reverse cascade. row=None means the fixed tables.
REWARD_ROWS = parse.reward_class_rows()


def reward_widths(row: int | None, stage: bool) -> list[int]:
    if row is None:
        return STAGE_REWARD_WIDTHS if stage else REWARD_WIDTHS
    poke, great = REWARD_ROWS[row]
    return [poke, poke + great] + ([255] if stage else [])
# The two `add 51`s in Random_Pokemon_Selection: the witch's PRIZE_RARITY_POKEMON and
# the Fan Club's BRIDGE_EFFECT_REWARD_RARITY (literals there, pinned by the ROM test).
WITCH_RARITY_BONUS = 51
FAN_CLUB_RARITY_BONUS = 51
RARE_SCOPE_BONUS = tuple(parse._db_after_label("engine/pokemon/random_pokemon_selection.asm",
                                               ".RareScopeBonusTable"))
# RogueRewardTradeRoll: a Random byte under 26 (~10.2%), party of 3 or more.
TRADE_ROLL_ODDS = 26
TRADE_TRIES = 8


def reward_luck(g: GameData, prize: bool = False, fan_club: bool = False, miniboss: bool = False,
                rare_scope: int = 0, reduced: bool = False) -> int:
    """Random_Pokemon_Selection's luck b: each source adds, clamped at 255, in the
    ROM's order (witch prize, Fan Club, mini-boss, Rare Scope); the reduced-rarity
    challenge then subtracts its penalty. Negative = the penalty still owed, which
    rolls the reverse cascade."""
    b = 0
    for add in (WITCH_RARITY_BONUS * prize, FAN_CLUB_RARITY_BONUS * fan_club,
                g.constants["MINIBOSS_POKEMON_RARITY_BONUS"] * miniboss,
                RARE_SCOPE_BONUS[rare_scope - 1] if rare_scope else 0):
        b = min(255, b + add)
    if reduced:
        b -= g.constants["CHALLENGE_REDUCED_RARITY_PENALTY"]
    return b


def reward_class_for_roll(roll: int, luck: int, stage: bool = True, row: int | None = None) -> int:
    """The class (1 pokeball .. 4 masterball) one reward roll gives at this luck."""
    if luck < 0:
        return 4 - spread_class(roll, -luck, REWARD_DOWN_WIDTHS)
    if stage and luck > 0:
        return spread_class(roll, luck, reward_widths(row, True))
    return spread_class(roll, luck, reward_widths(row, False))


def reward_class_odds(luck: int, stage: bool = True, row: int | None = None) -> list[float]:
    """Exact P(class 1..4) for one reward roll, over all 256 rolls."""
    counts = [0] * 4
    for roll in range(256):
        counts[reward_class_for_roll(roll, luck, stage, row) - 1] += 1
    return [c / 256 for c in counts]


def trade_offer_odds(party_classes: list[int]) -> tuple[float, list[float]]:
    """RogueRewardTradeRoll, exactly: (P a trade fills slot 1, P(offered class 1..4) given
    a trade). Up to TRADE_TRIES picks of a random party mon; one of class b (1-3; a
    masterball mon or an unclassified one never trades) is taken with chance b/3, and the
    offer is class b + 1. Debug mode's forced attempt is not modelled."""
    n = len(party_classes)
    if n < 3:
        return 0.0, [0.0] * 4
    take = [0.0] * 4
    for c in party_classes:
        if 1 <= c <= 3:
            take[c] += (1 / n) * (c / 3)          # offered class c + 1 (index c)
    per_try = sum(take)
    if not per_try:
        return 0.0, [0.0] * 4
    p_any = 1 - (1 - per_try) ** TRADE_TRIES
    return TRADE_ROLL_ODDS / 256 * p_any, [t / per_try for t in take]


def pc_roll_mon_class(round_idx: int, bump: int, rng: random.Random, step: int = 8) -> int:
    """PCRollMonClass: 1 pokeball .. 4 masterball, biased by round."""
    bonus = min(round_idx * step + bump, 255)
    return spread_class(rng.randrange(256), bonus, WILD_CLASS_WIDTHS)


def roll_reward_mon(g: GameData, cfg: Config, level: int, rng: random.Random, luck: int = 0,
                    row: int | None = None) -> str:
    """Random_Pokemon_Selection on the stage-reward ladder: pokeball 128/256,
    greatball 102/256, ultraball 26/256 at luck 0, then RogueSelectFromTier. Used by the
    Oak's Lab starter balls and the stage reward offers; luck = reward_luck (the stage
    reward's sources). One draw whatever the luck, the same draw as before luck existed.
    row = the round's reward_class_width_rows row (None = the starter's fixed tables)."""
    cls = reward_class_for_roll(rng.randrange(256), luck, row=row)
    return select_from_tier_evolved(g, cfg, cls, level, rng)


def select_from_tier_evolved(g: GameData, cfg: Config, cls: int, level: int, rng: random.Random) -> str:
    """RogueSelectFromTier: roll a base form at class tier, then EvolveMonByLevel
    (no bias). The ownership re-roll is ignored: it changes which species, not
    the tier, and the model does not track the player's box."""
    return evolve_by_level(g, cfg, roll_tier_species(g, cfg, cls - 1, rng), level, rng)


# =============================================================================
# Battles
# =============================================================================

@dataclass
class Battle:
    kind: str                 # route, route_final, gym_trainer, gym_final, leader, miniboss,
                              # wild, wild_boss, stage_event, victory_road, e4, champion, oak_rival
    count: int                # wBattleCount while it is fought
    mons: list[tuple[str, int]]
    trainer: bool
    money_base: int = 0       # 0 = pays nothing
    # For the moveset mirror (movesets.py), set by the spec builders only:
    # BIT_PSPEC_ACE_LAST (the last slot takes the mix's strongest source), and the
    # round/tier the spec record was built for (0 = a roster, read off count).
    ace_last: bool = False
    spec_round: int = 0
    # A roster's step within its round (GetRunRoundStep's a, after any Money Match
    # override). Taken from the circuit-local count, never from saturated progress.
    step: int | None = None
    # A Money Match bet fight (MoneyMatchHouseTalk): the Forest rest house's and
    # the Cave's Gambler. Its prize is modelled as the ordinary roster prize.
    bet: bool = False
    # The Cup Lass (cup_lass_battle): her own pool and MIX_CUP_LASS.
    cup_lass: bool = False
    # Gambler's Paradise only. A Money Match bet uses the ordinary route mix.
    themed_gambler: bool = False

    # Red's mini-boss pays for the level an ordinary mini-boss ace has in this round
    # (TrainerPrizeLevel), not for his Pikachu above the curve. 0 = the last mon's.
    prize_level: int = 0
    # AIResolveTier's mini-boss bump for a battle whose kind is not a mini-boss kind:
    # Cynthia's wild-area class (CYNTHIA) is a stage event at mini-boss strength
    # and takes +1 tier there (ai_core.asm, .miniBoss). Her Champion class does not.
    miniboss_ai: bool = False

    @property
    def money_level(self) -> int:
        return self.prize_level or self.mons[-1][1]


def round_of(g: GameData, count: int) -> int:
    """Round index 0-8: count / ROUND_BATTLES with the ROUND clamped to the last
    authored row (constants/round_constants.asm). count is run progress
    (GetRunProgress), which passes LAST_ROUND_BATTLECOUNT in Endless."""
    k = g.knobs
    return min(count // k["ROUND_BATTLES"], k["LAST_ROUND_BATTLECOUNT"] // k["ROUND_BATTLES"])


def step_of(g: GameData, count: int) -> int:
    """Step within the round: 1..ROUTE_BATTLES stage, then gym trainers, 0 = leader.
    Never clamped: clamping the count first pinned every Endless trainer to the
    last step (the final gym trainer). Identical below LAST_ROUND_BATTLECOUNT."""
    return count % g.knobs["ROUND_BATTLES"]


MINIBOSS_KINDS = ("miniboss", "victory_road")   # RIVAL/GIOVANNI/KARATE_MINIBOSS classes


def ai_tier_raw(g: GameData, progress: int, difficulty: str, leader: bool = False,
                miniboss: bool = False, final: bool = False) -> int | None:
    """AIResolveTier (engine/battle/ai/ai_core.asm) from its inputs: round =
    min((progress - 1) / ROUND_BATTLES, NUM_ROGUE_ROUNDS), progress 0 staying
    round 0; base tier AITierByRound[difficulty][round]; +1 each for a gym leader
    (wGymLeaderNo), a mini-boss class and BIT_ROGUE_FINAL_TRAINER; clamped to
    AITierCeiling[difficulty]. None for a what-if `pct:N` difficulty. FINAL_AI
    (always the ceiling) and the debug override are not modelled."""
    if difficulty not in DIFFICULTIES:
        return None
    d = DIFFICULTIES.index(difficulty)
    rnd = min((progress - 1) // g.knobs["ROUND_BATTLES"] if progress else 0, g.knobs["NUM_ROGUE_ROUNDS"])
    tier = g.ai_tier_rows[d][rnd] + leader + miniboss + final
    return min(tier, g.ai_tier_ceiling[d])


def boss_ai_tier_raw(g: GameData, progress: int, difficulty: str) -> int | None:
    """WildBossAITier (engine/battle/init_battle_variables.asm): the wild-area boss's AI
    tier from BossAITierByRound, AIResolveTier's round arithmetic, no bumps; None = no
    AI (the wild random draw), or a what-if `pct:N` difficulty."""
    if difficulty not in DIFFICULTIES:
        return None
    rnd = min((progress - 1) // g.knobs["ROUND_BATTLES"] if progress else 0, g.knobs["NUM_ROGUE_ROUNDS"])
    return g.boss_ai_rows[DIFFICULTIES.index(difficulty)][rnd]


def ai_tier(g: GameData, battle: "Battle", difficulty: str) -> int | None:
    """The AI tier a battle is fought at, or None for no AI. Wild Pokemon choose moves
    at random (ChooseEnemyMove's wild branch); a wild-area boss uses BossAITierByRound
    since 2026-12-13 (WildBossArmAI), which is None early and on VERY EASY.
    BIT_ROGUE_FINAL_TRAINER: read_trainer_party clears it for every trainer and only
    GetRandRoster sets it, at FINAL_ROUTE_STEP / FINAL_GYM_TRAINER_STEP after the
    Money Match override, so only rosters (battle.step set) can carry it; party-spec
    fights (leaders, mini-bosses, stage events, E4, Champion) never do. The E4 and
    Champion sit in the last round column, already at every difficulty's ceiling."""
    if battle.kind == "wild_boss":
        return boss_ai_tier_raw(g, battle.count, difficulty)
    if not battle.trainer:
        return None
    k = g.knobs
    final = battle.step is not None and battle.step in (k["FINAL_ROUTE_STEP"], k["FINAL_GYM_TRAINER_STEP"])
    return ai_tier_raw(g, battle.count, difficulty, leader=battle.kind == "leader",
                       miniboss=battle.kind in MINIBOSS_KINDS or battle.miniboss_ai, final=final)


def family_reserve(g, occupied):
    reserves = ("FARFETCHD", "TANGELA", "LICKITUNG", "DROWZEE", "KRABBY", "PSYDUCK")
    return next(s for s in reserves if g.families[s] not in occupied)


def roster_battle(g: GameData, cfg: Config, count: int, rng: random.Random,
                  step: int | None = None) -> Battle:
    """GetRandRoster: route-step or gym-trainer-step roster. step overrides the
    count's own step, as wMoneyMatchState's BIT_MONEY_MATCH_ACTIVE does (the
    wild-area residents: MONEY_MATCH_STEP, or FINAL_ROUTE_STEP for a PokeManiac)."""
    k = g.knobs
    idx = round_of(g, count)
    rem = step_of(g, count) if step is None else step
    gym = rem >= k["FIRST_GYM_STEP"]
    block = (g.tables.gym if gym else g.tables.route)[idx]
    final = rem in (k["FINAL_ROUTE_STEP"], k["FINAL_GYM_TRAINER_STEP"])
    base = block.min_level + (block.final_bonus if final else 0)
    counts = block.final_counts if final else block.counts
    # GetRandRosterLoop.maybeShrink: a normal trainer of MIN..FULL-1 mons skips
    # its first (commonest-class) mon half the time.
    size = sum(counts)
    skip = (not final and k["ROSTER_VARY_MIN_SIZE"] <= size < k["ROSTER_FULL_SIZE"]
            and rng.random() < 0.5)
    mons = []
    for class_slot, n in enumerate(counts):          # pokeball first; b = 4 .. 1
        for _ in range(n):
            if skip:
                skip = False
                continue
            occupied = {g.families[m] for m, _ in mons}
            for _retry in range(4 * PARTY_GEN_MAX_RETRIES):
                sp = get_rand_mon(g, cfg, 4 - class_slot, rng)
                lv = apply_difficulty(base + (rng.randrange(block.level_range) if block.level_range else 0),
                                      cfg.difficulty, cfg.level_bonus)
                sp = scale_trainer_evolution(g, cfg, sp, lv, rng)
                if g.families[sp] not in occupied:
                    break
            else:
                sp = family_reserve(g, occupied)
            mons.append((sp, lv))
    kind = (("gym_final" if final else "gym_trainer") if gym else ("route_final" if final else "route"))
    return Battle(kind, count, mons, True, g.knobs["MONEY_BASE_TRAINER"], step=rem)


CUP_LASS_DRAW_TRIES = 16                # custom_functions/cup_lass.asm
_CUP_LASS_POOLS: dict[int, list[str]] | None = None


def cup_lass_pools() -> dict[int, list[str]]:
    """{doc band: [species]} from data/trainers/cup_lass_pools.asm (her own pools,
    generated by tools/gen_party_roster.py)."""
    global _CUP_LASS_POOLS
    if _CUP_LASS_POOLS is None:
        text = (parse.ROOT / "data" / "trainers" / "cup_lass_pools.asm").read_text(encoding="utf-8")
        pools: dict[int, list[str]] = {}
        band = None
        for line in text.splitlines():
            m = re.match(r"CupLassPool(\d+):", line)
            if m:
                band = int(m.group(1))
                pools[band] = []
                first = True
                continue
            m = re.match(r"\s*db\s+(.+)$", line)
            if m and band is not None:
                if first:
                    first = False          # the count
                    continue
                pools[band] += [x.strip() for x in m.group(1).split(",")]
        _CUP_LASS_POOLS = pools
    return _CUP_LASS_POOLS


def cup_lass_rolls(g: GameData, cfg: Config, count: int, rng: random.Random) -> bool:
    """CupLassRollOdds: Normal or harder, a round in CUP_LASS_FIRST_ROUND..LAST_ROUND,
    then CUP_LASS_ODDS of 256 (no Random otherwise)."""
    c = g.constants
    if cfg.difficulty in ("easy", "very_easy"):
        return False
    if not c["CUP_LASS_FIRST_ROUND"] <= round_of(g, count) <= c["CUP_LASS_LAST_ROUND"]:
        return False
    return rng.randrange(256) < c["CUP_LASS_ODDS"]


def cup_lass_battle(g: GameData, cfg: Config, count: int, rng: random.Random) -> Battle:
    """The Cup Lass (custom_functions/cup_lass.asm): GetRandRoster at FINAL_ROUTE_STEP
    (levels and team size of the route's last trainer), species from her band's own
    pool, never evolved, each one a trainer's copy WOULD have evolved at its level
    (RosterEvolvePoolMon: up to CUP_LASS_DRAW_TRIES draws, then the last stands),
    one per family (RosterSpeciesAlreadyUsed).
    Her moves come from MIX_CUP_LASS (movesets.py, cup_lass)."""
    k = g.knobs
    idx = round_of(g, count)
    block = g.tables.route[idx]
    base = block.min_level + block.final_bonus
    pool = cup_lass_pools()[min(max(idx // 2, 1), 2) + 1]   # CupLassBandPools: bands 2-3
    mons: list[tuple[str, int]] = []
    for _ in range(sum(block.final_counts)):
        lv = apply_difficulty(base + (rng.randrange(block.level_range) if block.level_range else 0),
                              cfg.difficulty, cfg.level_bonus)
        occupied = {g.families[m] for m, _ in mons}
        for _retry in range(4 * PARTY_GEN_MAX_RETRIES):
            sp = rng.choice(pool)
            for _try in range(CUP_LASS_DRAW_TRIES - 1):
                if scale_trainer_evolution(g, cfg, sp, lv, rng) != sp:
                    break
                sp = rng.choice(pool)
            if g.families[sp] not in occupied:
                break
        else:
            sp = family_reserve(g, occupied)
        mons.append((sp, lv))
    return Battle("wild_trainer_final", count, mons, True, k["MONEY_BASE_TRAINER"],
                  step=k["FINAL_ROUTE_STEP"], cup_lass=True)


def draw_pool(g: GameData, cfg: Config, pool: str, level: int, used: list[str], allow_uber: bool,
              rng: random.Random, no_rival: str | None = None, keep: bool = False,
              fallback: str | None = None) -> str:
    """Try the active pool, then its off-type backup. Relax soft filters
    after bounded retries, but always keep the reserved families distinct."""
    def eligible_of(name: str) -> list[str]:
        runs = g.pools[name]
        return [s for grp in parse.GROUPS if grp in cfg.groups for s in runs[grp]]

    occupied = {g.families[s] for s in used}
    if no_rival:
        occupied.add(g.families[no_rival])

    def ok(draw: str) -> bool:
        cls = parse.classify(g.rarity, g.species[draw].base_species, cfg.groups)
        return g.families[draw] not in occupied and not (not allow_uber and cls and cls[1] == parse.TIER_UBER)

    eligible = eligible_of(pool)
    if not eligible:
        # PartyGenRollFromPool's .giveUp: the list's first entry, unfiltered. The
        # list is Kanto, Johto, Warp back to back, so that is the first entry of
        # the first non-empty run.
        eligible = [s for grp in parse.GROUPS for s in g.pools[pool][grp]][:1]
    backup = eligible_of(fallback) if fallback else []
    for _slot in range(PARTY_GEN_MAX_RETRIES):
        for _ in range(PARTY_GEN_MAX_RETRIES):
            draw = rng.choice(eligible)
            if ok(draw):
                break
        else:
            for _ in range(PARTY_GEN_MAX_RETRIES if backup else 0):
                d2 = rng.choice(backup)
                if ok(d2):
                    draw = d2
                    break
        if g.families[draw] not in occupied:
            break
    else:
        return family_reserve(g, occupied)
    return draw if keep else scale_trainer_evolution(g, cfg, draw, level, rng)


def spec_battle(g: GameData, cfg: Config, kind: str, count: int, n: int, base: int, step: int, pool: str,
                ace: str | None, allow_uber: bool, money_base: int, rng: random.Random,
                rival_starter: str | None = None) -> Battle:
    """RogueBuildParty: level = base + slot * step (clamped, then modifiers);
    pinned ace is not evolved, except the rival starter placeholder."""
    mons: list[tuple[str, int]] = []
    for slot in range(n):
        lv = apply_difficulty(max(1, min(base + slot * step, ENEMY_MAX_LEVEL)), cfg.difficulty, cfg.level_bonus)
        if slot == n - 1 and ace == "RIVAL_STARTER_PLACEHOLDER":
            sp = rival_starter_evolve(g, rival_starter, lv, cfg, rng)
        elif slot == n - 1 and ace:
            sp = ace
        else:
            used = [m for m, _ in mons]
            if ace and ace != "RIVAL_STARTER_PLACEHOLDER":
                used.append(ace)
            sp = draw_pool(g, cfg, pool, lv, used, allow_uber, rng,
                           no_rival=rival_starter if ace == "RIVAL_STARTER_PLACEHOLDER" else None)
        mons.append((sp, lv))
    return Battle(kind, count, mons, True, money_base, ace_last=ace is not None)


def leader_battle(g: GameData, cfg: Config, leader: parse.LeaderRecord, rnd: int, rng: random.Random) -> Battle:
    """InitGymBattle + gym_round_spec (the banded design), every round and
    variant (no wTrainerNo 1 authored hole since 2026-09-29).

    The ace is drawn first from Ace<band> as written and fielded last; the
    variant's off-type slot, (wTrainerNo - 1) mod 3 capped at n - 2, draws from
    Off<band> (band 2+); every other slot draws from Fod<band> with Off<band> as
    its fallback (PartySpecs PARTY_GEN_OFFTYPE_SLOT)."""
    k = g.knobs
    n, base, step = k[f"GYM_R{rnd}_MONS"], k[f"GYM_R{rnd}_BASE"], k[f"GYM_R{rnd}_STEP"]
    band = (rnd - 1) // GYM_BAND_ROUNDS + 1
    pre = f"POOL_BAND_{leader.name}_"
    off = f"{pre}Off{band}" if band >= 2 else None
    var = rng.randrange(3)
    off_slot = min(var, n - 2) if off and n >= 2 else None
    allow_uber = rnd >= 7 and "ALLOW_UBER" in leader.late_flags
    # PartyGenPreRollAce: the ace is drawn first (party still empty) and the
    # other slots dedupe against it; it is still fielded in the last slot.
    ace_lv = apply_difficulty(max(1, min(base + (n - 1) * step, ENEMY_MAX_LEVEL)), cfg.difficulty, cfg.level_bonus)
    # A round's own AceR<rnd> list wins over the band's (banded_round_spec).
    ace_pool = f"{pre}AceR{rnd}" if f"{pre}AceR{rnd}" in g.pools else f"{pre}Ace{band}"
    ace = draw_pool(g, cfg, ace_pool, ace_lv, [], allow_uber, rng, keep=True)
    mons: list[tuple[str, int]] = []
    for slot in range(n):
        lv = apply_difficulty(max(1, min(base + slot * step, ENEMY_MAX_LEVEL)), cfg.difficulty, cfg.level_bonus)
        used = [m for m, _ in mons] + [ace]
        if slot == n - 1:
            sp = ace
        elif slot == off_slot:
            sp = draw_pool(g, cfg, off, lv, used, allow_uber, rng)
        else:
            sp = draw_pool(g, cfg, f"{pre}Fod{band}", lv, used, allow_uber, rng, fallback=off)
        mons.append((sp, lv))
    return Battle("leader", g.knobs["ROUND_BATTLES"] * rnd, mons, True, g.money[class_name(leader.name)],
                  ace_last=True, spec_round=rnd)


# who -> PARTY_ROSTER.md prefix. KARATE is modelled here for tests but is not rolled by
# the route simulation: he owns a Dojo stage (PLACE_OWN_STAGE), not a route boss slot.
MINIBOSS_PREFIX = {"RIVAL": "RivalMiniBoss", "GIOVANNI": "GiovanniMiniBoss", "KARATE": "KarateMiniBoss"}


def miniboss_battle(g: GameData, cfg: Config, who: str, count: int, rival_starter: str, rng: random.Random,
                    kind: str = "miniboss") -> Battle:
    """miniboss_records (party roster Phase 4): the ROUND's spec, from wBattleCount
    whatever the set number. Tier -> band 1-2/3-4/5-6/7-9 like the wild-area
    trainers. The rival's ace is his starter (pinned, NO_RIVAL_STARTER); the others
    draw Ace<band> first, as written. The variant's off-type slot draws Off<band>
    when the band has one, every other slot Fod<band>. The stage writes set 1-3 at
    random for Giovanni / Karate and set 1 for the rival, which is all the variant
    still moves."""
    if who in ("RED", "GREEN"):
        return protagonist_battle(g, cfg, who, count, rng)
    k = g.knobs
    r = round_of(g, count) + 1
    n, base, step = k[f"MINIBOSS_R{r}_MONS"], k[f"MINIBOSS_R{r}_BASE"], k[f"MINIBOSS_R{r}_STEP"]
    band = min((r - 1) // GYM_BAND_ROUNDS + 1, 4)
    pre = f"POOL_BAND_{MINIBOSS_PREFIX[who]}_"
    off = f"{pre}Off{band}" if f"{pre}Off{band}" in g.pools else None
    var = 0 if who == "RIVAL" else rng.randrange(3)
    off_slot = min(var, n - 2) if off and n >= 2 else None

    def level(slot: int) -> int:
        return apply_difficulty(max(1, min(base + slot * step, ENEMY_MAX_LEVEL)), cfg.difficulty, cfg.level_bonus)

    no_rival = rival_starter if who == "RIVAL" else None
    if who == "RIVAL":
        ace = rival_starter_evolve(g, rival_starter, level(n - 1), cfg, rng)
    else:
        ace = draw_pool(g, cfg, f"{pre}Ace{band}", level(n - 1), [], False, rng, keep=True)
    mons: list[tuple[str, int]] = []
    for slot in range(n):
        lv = level(slot)
        used = [m for m, _ in mons] + [ace]
        if slot == n - 1:
            sp = ace
        elif slot == off_slot:
            sp = draw_pool(g, cfg, off, lv, used, False, rng, no_rival=no_rival)
        else:
            sp = draw_pool(g, cfg, f"{pre}Fod{band}", lv, used, False, rng, no_rival=no_rival, fallback=off)
        mons.append((sp, lv))
    return Battle(kind, count, mons, True, g.money[f"{who}_MINIBOSS"], ace_last=True, spec_round=r)


# --- Red and Green (custom_functions/protagonist_team.asm) -------------------
MINIBOSS_WEIGHTS = {"RIVAL": 3, "GIOVANNI": 3, "KARATE": 1, "RED": 2, "GREEN": 2}   # miniboss.asm
# GreenClasses: rounds 1-9, one row each, weakest first (the Champion uses round 9's).
# 4 = Poke ball class, 3 = Great, 2 = Ultra, 1 = Master (GetRandMon's inverted classes).
GREEN_CLASSES = (
    (3, 3, 0, 0, 0, 0), (4, 3, 2, 0, 0, 0), (4, 3, 3, 2, 0, 0), (3, 3, 3, 3, 0, 0),
    (3, 3, 2, 2, 2, 0), (3, 2, 2, 2, 2, 0), (3, 2, 2, 2, 2, 1), (3, 2, 2, 2, 2, 1),
    (2, 2, 2, 2, 1, 1),
)
# CynthiaClasses: her stage-event field rows (rounds 1-9) and her Champion (round 9's row).
CYNTHIA_CLASSES = (
    (3, 3, 0, 0, 0, 0), (3, 3, 3, 0, 0, 0), (3, 3, 3, 3, 0, 0), (3, 3, 3, 3, 0, 0),
    (3, 3, 2, 2, 2, 0), (3, 2, 2, 2, 2, 0), (3, 2, 2, 2, 2, 1), (3, 2, 2, 2, 2, 1),
    (2, 2, 2, 2, 1, 1),
)
_RED_POOL: list[tuple[int, str, str]] | None = None


def red_pool() -> list[tuple[int, str, str]]:
    """RedPool as (first band 1-4, group, species), one row per species."""
    global _RED_POOL
    if _RED_POOL is None:
        text = (parse.ROOT / "custom_functions" / "protagonist_team.asm").read_text(encoding="utf-8")
        rows = []
        for m in re.finditer(r"^\s*red_pool\s+(\d+),\s*BIT_GROUP_(\w+),\s*([A-Z0-9_, ]+)", text, re.M):
            for sp in m.group(3).split(","):
                rows.append((int(m.group(1)), m.group(2), sp.strip()))
        _RED_POOL = rows
    return _RED_POOL


def pick_miniboss(cfg: Config, defeated: set[str], dojo_seen: bool, rng: random.Random) -> str:
    """MiniBossPickTypeAndStage over the circuit's offers: weighted, never the
    player's double, never one already beaten this circuit, the Dojo once a circuit."""
    eligible = [(who, w) for who, w in MINIBOSS_WEIGHTS.items()
                if who not in defeated and who != cfg.appearance and not (who == "KARATE" and dojo_seen)]
    if not eligible:
        return rng.choice(("RIVAL", "GIOVANNI"))     # the ROM recycles the pool; never hit within 2 wins
    roll = rng.randrange(sum(w for _, w in eligible))
    for who, w in eligible:
        if roll < w:
            return who
        roll -= w
    raise AssertionError


def protagonist_battle(g: GameData, cfg: Config, who: str, count: int, rng: random.Random,
                       champion: bool = False) -> Battle:
    """Red, Green or Cynthia as a mini-boss (Cynthia: her wild-area stage event) or
    the Champion: the ordinary round curve with POOL_PROTAGONIST for species. Red's
    last slot is a Pikachu above the curve, Green and Cynthia draw by rarity class,
    Cynthia with the Time Warp group weighted. One slot per family. NOT modelled: the
    primary-type preference (up to 40 redraws per slot), which changes which species
    show up but not the levels, and Red's Pikachu set tier."""
    k = g.knobs
    if champion:
        n, base, step = k["CHAMPION_R1_MONS"], k["CHAMPION_R1_BASE"], k["CHAMPION_R1_STEP"]
        idx, band = 8, 4
        money, kind = g.money[f"{who}_CHAMPION"], "champion"
    elif who == "CYNTHIA":            # a stage event: the STAGE_EVENT_R curve, a mini-boss's prize
        idx = round_of(g, count)
        n, base, step = (k[f"STAGE_EVENT_R{idx + 1}_MONS"], k[f"STAGE_EVENT_R{idx + 1}_BASE"],
                         k[f"STAGE_EVENT_R{idx + 1}_STEP"])
        band = min(idx // GYM_BAND_ROUNDS + 1, 4)
        money, kind = g.money["CYNTHIA"], "stage_event"
    else:
        idx = round_of(g, count)
        n, base, step = k[f"MINIBOSS_R{idx + 1}_MONS"], k[f"MINIBOSS_R{idx + 1}_BASE"], k[f"MINIBOSS_R{idx + 1}_STEP"]
        band = idx // GYM_BAND_ROUNDS + 1
        money, kind = g.money[f"{who}_MINIBOSS"], "miniboss"
    mons: list[tuple[str, int]] = []
    prize = 0
    for slot in range(n):
        raw = max(1, min(base + slot * step, ENEMY_MAX_LEVEL))
        if who == "GREEN" and slot == 0 and not champion and idx in (1, 2):
            raw -= k["GREEN_OPENER_LEVEL_DROP"]
        lv = apply_difficulty(raw, cfg.difficulty, cfg.level_bonus)
        if who == "RED" and slot == n - 1:
            if champion:
                pika = k["RED_PIKACHU_CHAMPION_LEVEL"]
            else:
                pika = (k["RED_PIKACHU_R3_LEVEL"] if idx == 2
                        else (raw * k["RED_PIKACHU_LEVEL_PCT"] + 50) // 100)
                prize = lv
            mons.append(("PIKACHU", apply_difficulty(max(1, min(pika, ENEMY_MAX_LEVEL)), cfg.difficulty, cfg.level_bonus)))
            continue
        occupied = {g.families[m] for m, _ in mons} | ({g.families["PIKACHU"]} if who == "RED" else set())
        for _try in range(40):
            if who == "RED":
                sp = rng.choice([s for b, grp, s in red_pool() if b <= band and grp in cfg.groups])
            elif who == "CYNTHIA":
                sp = roll_tier_species(g, cfg, 4 - CYNTHIA_CLASSES[idx][slot], rng, prefer="WARP")
            else:
                sp = roll_tier_species(g, cfg, 4 - GREEN_CLASSES[idx][slot], rng)
            sp = scale_trainer_evolution(g, cfg, sp, lv, rng)
            if g.families[sp] not in occupied:
                break
        else:
            sp = family_reserve(g, occupied)
        mons.append((sp, lv))
    return Battle(kind, count, mons, True, money, ace_last=True, spec_round=idx + 1, prize_level=prize,
                  miniboss_ai=who == "CYNTHIA" and not champion)


def champion_for_run(cfg: Config, rng: random.Random) -> str:
    """RIVAL3 / RED / GREEN / CYNTHIA for this circuit. DRAW = RollChampion once the AI is
    beaten: equal odds over everyone but the player's double, plus Cynthia with Time Warp
    (who needs nothing else). Lance and Oak are fixed teams the model does not field, so
    DRAW covers the Rival, Red, Green and Cynthia only."""
    if cfg.champion != "DRAW":
        return cfg.champion
    pool = [w for w in ("RIVAL3", "RED", "GREEN") if w != cfg.appearance]
    if "WARP" in cfg.groups:
        pool.append("CYNTHIA")
    return rng.choice(pool)


def e4_battle(g: GameData, cfg: Config, member: parse.E4Record, count: int, rng: random.Random) -> Battle:
    """InitElite4Battle + e4_member_records (party roster Phase 7a): tier from
    wBattleCount - E4_FIRST_BATTLECOUNT; one band, the ace drawn from Ace1 as
    written every fight, every other slot from Fod1."""
    k = g.knobs
    tier = min(max(count - k["E4_FIRST_BATTLECOUNT"], 0), k["NUM_E4_BATTLES"] - 1) + 1
    base, step = k["E4_BASE_LEVEL"] + tier, k["E4_LEVEL_STEP"]
    pre = f"POOL_BAND_{member.name}_"
    ace_lv = apply_difficulty(max(1, min(base + 5 * step, ENEMY_MAX_LEVEL)), cfg.difficulty, cfg.level_bonus)
    ace = draw_pool(g, cfg, f"{pre}Ace1", ace_lv, [], False, rng, keep=True)
    b = spec_battle(g, cfg, "e4", count, 6, base, step, f"{pre}Fod1", ace, False,
                    g.money[class_name(member.name)], rng)
    b.spec_round = tier
    return b


def stage_event_battle(g: GameData, cfg: Config, count: int, rng: random.Random,
                       pick: str | None = None) -> Battle:
    """StageEventRoll picks a type; stage_event_banded_records builds it.
    pick = a roster prefix to build that character instead of rolling one.
    StageEventRoll's gate: before progress 2 x ROUND_BATTLES (round 3) the two Pokemon
    thieves (types 1-2) are out and Burglar/Joy/Jenny share the same overall chance.
    Cynthia (the last type) is in the pick only with Time Warp active."""
    if pick:
        cls, pool = next(e for e in STAGE_EVENTS if e[1] == pick)
    else:
        types = STAGE_EVENTS if "WARP" in cfg.groups else STAGE_EVENTS[:-1]
        eligible = types if count >= 2 * g.knobs["ROUND_BATTLES"] else types[2:]
        cls, pool = rng.choice(eligible)
    if cls == "CYNTHIA":
        return protagonist_battle(g, cfg, "CYNTHIA", count, rng)
    r = round_of(g, count) + 1
    k = g.knobs
    n, base, step = k[f"STAGE_EVENT_R{r}_MONS"], k[f"STAGE_EVENT_R{r}_BASE"], k[f"STAGE_EVENT_R{r}_STEP"]
    if pool.startswith("POOL_"):
        b = spec_battle(g, cfg, "stage_event", count, n, base, step, pool, None, False, g.money[cls], rng)
        b.spec_round = r
        return b
    # stage_event_banded_records: tier -> band 1-2/3-4/5-6/7-9, Fod<band> on every
    # slot, an Ace<band> draw (as written) in the last slot when the band has one.
    band = min((r - 1) // GYM_BAND_ROUNDS + 1, 4)
    pre = f"POOL_BAND_{pool}_"
    ace_pool = f"{pre}Ace{band}" if f"{pre}Ace{band}" in g.pools else None
    ace = None
    if ace_pool:
        ace_lv = apply_difficulty(max(1, min(base + (n - 1) * step, ENEMY_MAX_LEVEL)), cfg.difficulty, cfg.level_bonus)
        ace = draw_pool(g, cfg, ace_pool, ace_lv, [], False, rng, keep=True)
    b = spec_battle(g, cfg, "stage_event", count, n, base, step, f"{pre}Fod{band}", ace, False,
                    g.money[cls], rng)
    b.spec_round = r
    return b


def wild_battle(g: GameData, cfg: Config, count: int, rng: random.Random) -> Battle:
    """PCRollWildEncounter: PCGetWildLevel (+ the LEVELS setting since 2026-10-09) + class roll."""
    idx = round_of(g, count)
    lv = apply_difficulty(g.tables.wild[idx] + rng.randrange(3), cfg.difficulty, cfg.level_bonus)
    sp = select_from_tier_evolved(g, cfg, pc_roll_mon_class(idx, 0, rng), lv, rng)
    return Battle("wild", count, [(sp, lv)], False)


FACILITY_FAKE_BALLS = 4


def facility_fake_balls(g: GameData, cfg: Config, count: int, rng: random.Random) -> list[Battle]:
    """The facility's four fake item balls (object slots 6-9): each is a wild
    Voltorb, Electrode from an entry wBattleCount of 60, all four at ONE
    PFacFakeWildLevelTable level rolled at generation (the same wild_area_levels
    table plus 0-2). A full clear touches them all, since they look like the
    real balls; they sit outside the encounter budget. The LEVELS setting applies
    at generation (RogueApplyDifficultyE), as on every wild-area mon."""
    lv = apply_difficulty(g.tables.wild[round_of(g, count)] + rng.randrange(3), cfg.difficulty, cfg.level_bonus)
    sp = "VOLTORB" if count < 6 * g.knobs["ROUND_BATTLES"] else "ELECTRODE"
    return [Battle("facility_voltorb", count, [(sp, lv)], False) for _ in range(FACILITY_FAKE_BALLS)]


# Trainer battles whose win skips wBattleCount's increment (TrainerBattleVictory's
# procedural-map list): the stage event and every wild-area resident.
NO_COUNT_KINDS = ("stage_event", "wild_trainer", "wild_trainer_final")


def deep_odds(g: GameData, progress: int) -> int:
    """DeepRampRoll's threshold out of 256 (carry = the random byte is under it)."""
    k = g.knobs
    if progress >= k["DEEP_RAMP_FULL_AT"]:
        return k["DEEP_ODDS_CAP"]
    return k["DEEP_ODDS_BASE"] + k["DEEP_ODDS_STEP"] * progress


def wild_area_trainers(g: GameData, cfg: Config, wtype: str, count: int,
                       rng: random.Random, local_step: int | None = None) -> list[Battle]:
    """The trainers a wild area holds besides its stage event and boss. None of
    them advances wBattleCount (TrainerBattleVictory skips the procedural maps,
    PROCEDURAL_FOREST_REST_HOUSE and both subrooms), and every team is GetRandRoster's
    route block for the current round:
      - the generic route trainer, every area (forest_generic_trainer.asm; always
        placed since the 2026-11-20 fallbacks), at the count's own step;
      - the Cemetery's possessed Channeler (cemetery_channeler.asm), MONEY_MATCH_STEP;
      - the Forest rest house's Money Match Gambler, always home
        (PFRestHouseRollResidents), MONEY_MATCH_STEP;
      - the Cave subroom's resident (CaveSubroomPlaceLadders): Gambler, Super Nerd,
        or PokeManiac (CAVESUB_*_ODDS);
      - the Facility subroom's Super Nerd, or a PokeManiac (FAC_MANIAC_ODDS).
    In her rounds the Cup Lass may have any of those residents' places
    (cup_lass_rolls), except the Cave's Gambler.
    bet marks the two Gambler fights (forest, and the cave roll under
    CAVESUB_GAMBLER_ODDS); Super Nerd, PokeManiac and Channeler pay no bet.
    Under BIT_MONEY_MATCH_ACTIVE a PokeManiac fights at FINAL_ROUTE_STEP (the route
    boss's bonus and rarer classes), everyone else at MONEY_MATCH_STEP. The Gambler's
    bet payout is not modelled (prize money stays the ordinary roster prize)."""
    k, c = g.knobs, g.constants
    mm, final = c["MONEY_MATCH_STEP"], k["FINAL_ROUTE_STEP"]
    def wild(bt: Battle) -> Battle:
        return replace(bt, kind="wild_trainer_final" if bt.kind == "route_final" else "wild_trainer")
    # local_step = wBattleCount's step (GetRunRoundStep); count is progress.
    out = [roster_battle(g, cfg, count, rng, local_step)]
    if wtype in ("cemetery", "forest"):
        # CupLassRollCemetery / CupLassRollForest: the Channeler's or Gambler's place.
        if cup_lass_rolls(g, cfg, count, rng):
            return [wild(out[0]), cup_lass_battle(g, cfg, count, rng)]
        bt = roster_battle(g, cfg, count, rng, mm)
        out.append(replace(bt, bet=wtype == "forest"))
    elif wtype == "cave":
        roll = rng.randrange(256)
        maniac = roll >= c["CAVESUB_GAMBLER_ODDS"] + c["CAVESUB_NERD_ODDS"]
        # CupLassRollCaveResident: the Super Nerd's object (his or the PokeManiac's).
        if roll >= c["CAVESUB_GAMBLER_ODDS"] and cup_lass_rolls(g, cfg, count, rng):
            return [wild(out[0]), cup_lass_battle(g, cfg, count, rng)]
        bt = roster_battle(g, cfg, count, rng, final if maniac else mm)
        out.append(replace(bt, bet=roll < c["CAVESUB_GAMBLER_ODDS"]))
    elif wtype == "facility":
        lass = cup_lass_rolls(g, cfg, count, rng)            # PFacPreload, first
        maniac = rng.randrange(256) < c["FAC_MANIAC_ODDS"]   # FacSubroomGenerate's draw stays
        if lass:
            return [wild(out[0]), cup_lass_battle(g, cfg, count, rng)]
        out.append(roster_battle(g, cfg, count, rng, final if maniac else mm))
    return [wild(bt) for bt in out]


def endless_uber_step(g: GameData, count: int, rng: random.Random) -> bool:
    """EndlessUberStep (custom_functions/endless.asm): after a Master roll, a
    Master | Uber RollSpreadClass with Uber's base width ENDLESS_UBER_BASE and
    bonus ENDLESS_UBER_STEP x s, s = Endless rounds so far. True = Uber."""
    k = g.knobs
    s = count // k["ROUND_BATTLES"] - k["LAST_ROUND_BATTLECOUNT"] // k["ROUND_BATTLES"]
    if s <= 0:
        return False
    bonus = min(255, k["ENDLESS_UBER_STEP"] * s)
    return spread_class(rng.randrange(256), bonus, [256 - k["ENDLESS_UBER_BASE"]]) == 2


def wild_boss_battle(g: GameData, cfg: Config, count: int, rng: random.Random,
                     endless: bool = False) -> Battle:
    """PCRollBoss: PCGetBossLevel (+ the LEVELS setting) + PCRollBossClass, a class
    roll bumped by WILD_BOSS_RARITY_BUMP. In Endless (depth >= 1) the round is NOT
    clamped and a Master roll may become an Uber, drawn from the active groups'
    whole Uber tiers (Random_Boss_Selection_Far / RogueDrawUber; the ROM's
    unowned-only filter is not modelled, like every ownership re-roll here).
    Campaign Master rolls outside the round's cap become Ultra."""
    idx = round_of(g, count)
    # PCGetBossLevel caps at the PLAYER's MAX_LEVEL: the gift keeps the fight's level.
    lv = min(MAX_LEVEL, apply_difficulty(g.tables.wild_boss[idx], cfg.difficulty, cfg.level_bonus))
    bonus_round = count // g.knobs["ROUND_BATTLES"] if endless else idx
    bonus = min(255, bonus_round * g.knobs["WILD_CLASS_ROUND_STEP"] + g.knobs["WILD_BOSS_RARITY_BUMP"])
    roll = rng.randrange(256)
    cls = spread_class(roll, bonus, WILD_CLASS_WIDTHS)
    if not endless and cls == 4 and roll < 256 - g.tables.wild_boss_master_widths[idx]:
        cls = 3
    if endless and cls == 4 and endless_uber_step(g, count, rng):
        ubers = [s for grp in cfg.groups for s in g.rarity[grp][parse.TIER_UBER].all]
        if ubers:
            return Battle("wild_boss", count, [(rng.choice(ubers), lv)], False)
    sp = select_from_tier_evolved(g, cfg, cls, lv, rng)
    return Battle("wild_boss", count, [(sp, lv)], False)


# =============================================================================
# ROM mirrors: EXP, money, levels
# =============================================================================

def exp_for_ko(g: GameData, base_exp: int, level: int, trainer: bool, boost: bool = True,
               witch_boost: bool = False) -> int:
    """GainExperience: base * L / 7, then BoostExp (x1.5, saturating) for a
    trainer battle, or for every battle when WILD_EXP_MATCHES_TRAINER.
    boost=False is the what-if with BoostExp removed. witch_boost mirrors the
    permanent prize's separate floor(EXP/10) addition after the common boost."""
    e = base_exp * level // 7
    if boost and (trainer or g.knobs["WILD_EXP_MATCHES_TRAINER"]):
        e = min(e + e // 2, 0xFFFF)
    # WildExpCut (experience.asm, 2026-12-22): wild battles lose e >> WILD_EXP_CUT_SHIFT
    # after the boost and before the witch's +10%.
    if not trainer and g.knobs.get("WILD_EXP_CUT_SHIFT", 0):
        e -= e >> g.knobs["WILD_EXP_CUT_SHIFT"]
    # WitchBoostExp10Percent runs AFTER BoostExp, with integer division and
    # the same 16-bit saturation. This prize does not depend on trainer ID.
    if witch_boost:
        e = min(e + e // 10, 0xFFFF)
    return e


EXP_SHARE_CANDIDATES = ("equal", "equal625", "equal6875", "equal75", "a", "b", "c")


def exp_share_split(mode: str, base_exp: int, party: int) -> tuple[int, int]:
    """Phase 5 EXP Share candidates: (fighter base, each benched mon's base),
    both fed to exp_for_ko. `party` counts the fighter.
      a: vanilla Gen 1 restored. The value is halved; the fighter takes that
         half, then the whole party (fighter included) splits the other half.
      b: the fighter keeps 100%; each benched mon gets 25%.
      c: the fighter keeps 100%; the bench splits one 50% pool.
      equal: THE ROM'S RULE (chosen 2026-09-28 at 50%, 62.5% on 2026-10-02, 68.75%
         on 2026-10-10 with Curve G): every party mon, the fighter included, gets
         the value halved rounding up plus an eighth plus a sixteenth, once
         (FaintEnemyPokemon .expShare). Same as equal6875.
      equal625: the ROM's rule 2026-10-02..10-09 (half rounding up + an eighth).
      equal75: what-if (2026-10-09): the same rule with a quarter instead of an eighth (75%).
      equal6875: half rounding up + an eighth + a sixteenth (68.75%), the ROM's since 2026-10-10."""
    bench = party - 1
    if mode == "equal625":
        share = base_exp - (base_exp >> 1) + (base_exp >> 3)
        return share, share
    if mode in ("equal", "equal6875"):
        share = base_exp - (base_exp >> 1) + (base_exp >> 3) + (base_exp >> 4)
        return share, share
    if mode == "equal75":
        share = base_exp - (base_exp >> 1) + (base_exp >> 2)
        return share, share
    if mode == "a":
        half = base_exp - (base_exp >> 1)
        each = half // party
        return half + each, each
    if mode == "b":
        return base_exp, base_exp >> 2
    if mode == "c":
        return base_exp, (base_exp >> 1) // bench if bench else 0
    raise ValueError(f"unknown EXP Share candidate {mode!r}")


def exp_all_base(base_exp: int, tier: int) -> int:
    """FaintEnemyPokemon's EXP All reduction: value - value >> (tier + 1); tier 3 = full."""
    return base_exp if tier == 3 else base_exp - (base_exp >> (tier + 1))


SPECIAL_MINIBOSS, SPECIAL_WILD, SPECIAL_MANDATORY, SPECIAL_BOTH_DOORS = 1, 2, 4, 8
SPECIAL_KINDS = SPECIAL_MINIBOSS | SPECIAL_WILD


def special_encounter_policy(badges: int, mb_done: int, wa_done: int, since: int,
                             rng: random.Random, skip_rounds: tuple[int, ...] = (),
                             rnd: int = 0) -> tuple[int, int]:
    """SpecialEncounterPolicy (special_encounter_policy.asm) -> (e, wRoutesSinceSpecial).
    e: bit 0 mini-boss owed, bit 1 wild area owed, bit 2 mandatory, bit 3 both doors.
    Joint quota by half-run: one of each before gym 4, two of each before gym 8,
    COMPLETED encounters only. Mandatory when the combined deficit reaches the
    route slots left in the half (this one included); otherwise the 25/50/75/100%
    escalation (SpecialChanceOccur), which a declined offer does not reset.
    With skip_rounds the slots left are the half's remaining non-skipped rounds,
    the re-basing Phase 4 must give the ROM (today it is half_end - badges)."""
    if badges == 0 or badges >= 8:
        return 0, since
    target, half_end = (1, 4) if badges < 4 else (2, 8)
    e = deficit = 0
    if target - mb_done > 0:
        e |= SPECIAL_MINIBOSS
        deficit += target - mb_done
    if target - wa_done > 0:
        e |= SPECIAL_WILD
        deficit += target - wa_done
    if not e:
        return 0, since
    if skip_rounds:
        remaining = sum(1 for r in range(rnd, half_end + 1) if r not in skip_rounds)
    else:
        remaining = half_end - badges
    if remaining <= deficit:
        e |= SPECIAL_MANDATORY
        if e & SPECIAL_KINDS == SPECIAL_KINDS:
            e |= SPECIAL_BOTH_DOORS
        return e, since
    if since >= 3:
        hit = True
    else:
        since += 1
        hit = rng.randrange(256) < since * 64
    if not hit:
        return 0, since
    if e & SPECIAL_KINDS == SPECIAL_KINDS and rng.randrange(256) < 64:
        e |= SPECIAL_BOTH_DOORS
    return e, since


def money_for(g: GameData, battle: Battle, amulet_tier: int, difficulty: str = "pct:0") -> int:
    """ReadTrainer .FinishUp: base x (level of the last mon + level x pct // 100),
    pct = Amulet Coin % + the LEVELS setting's prize bonus %, added. A "pct:"
    what-if difficulty has no prize bonus (Config.money_mult covers those)."""
    if not battle.money_base:
        return 0
    lv = battle.money_level
    pct = AMULET_COIN_PCT[amulet_tier - 1] if amulet_tier else 0
    pct += 0 if difficulty.startswith("pct:") else g.knobs[f"DIFF_PRIZE_BONUS_PCT_{difficulty.upper()}"]
    lv += lv * pct // 100
    return battle.money_base * lv


def exp_at_level(curve: tuple[int, int, int, int, int], n: int) -> int:
    """CalcExperience: a/b * n^3 + c * n^2 + d * n - e (integer, a*n^3 // b)."""
    a, b, c, d, e = curve
    return a * n ** 3 // b + c * n * n + d * n - e


def level_from_exp(curve: tuple[int, int, int, int, int], exp: int) -> int:
    """CalcLevelFromExperience: the highest d >= 1 with exp(d) <= exp."""
    lv = 1
    while lv < MAX_LEVEL and exp_at_level(curve, lv + 1) <= exp:
        lv += 1
    return lv


def reward_level(g: GameData, count: int, endless: bool = False) -> int:
    """GetRewardMonLevel, stage caller: the gym block of the current round,
    min + range/2, clamped to [REWARD_LEVEL_FLOOR, REWARD_LEVEL_CAP]. Endless
    (depth >= 1) lifts the cap; the bonus and the MAX_LEVEL (player) clamp bound it."""
    block = g.tables.gym[round_of(g, count)]
    lv = max(g.knobs["REWARD_LEVEL_FLOOR"], block.min_level + (block.level_range >> 1))
    return lv if endless else min(lv, g.knobs["REWARD_LEVEL_CAP"])


# =============================================================================
# The run
# =============================================================================

@dataclass
class Member:
    join_level: int
    join_battle: int          # index into the run's battle list
    exp_gained: int = 0
    growth: str = "GROWTH_MEDIUM_SLOW"   # the species' growth rate; levels are read on it
    species: str = ""

    def level(self, g: GameData) -> int:
        rate = g.growth[self.growth]
        return level_from_exp(rate, exp_at_level(rate, self.join_level) + self.exp_gained)


@dataclass
class Checkpoint:
    rnd: int                  # 1-8 gyms, 9 = before the Elite Four, 10 = before the Champion
    label: str
    battle_index: int         # battles fought before this checkpoint
    enemy_ace_level: int
    ace_exp: int
    bench: list[tuple[int, int]]   # (join level, exp gained) for every non-ace member
    money: int
    ace_growth: str = "GROWTH_MEDIUM_SLOW"
    bench_growth: list[str] = field(default_factory=list)
    levels: list[int] = field(default_factory=list)   # every member on its own curve, ace first
    spendable: int = 0        # money minus Elite Four / Champion winnings (see DEAD_MONEY_KINDS)
    ace_join: int = 5         # the starter's level at Oak's Lab


@dataclass
class Run:
    battles: list[Battle] = field(default_factory=list)
    checkpoints: list[Checkpoint] = field(default_factory=list)
    stages: list[str] = field(default_factory=list)
    wild_types: list[str] = field(default_factory=list)   # the type of each wild area entered
    minibosses: list[tuple[int, str]] = field(default_factory=list)   # (circuit, who) per scheduled mini-boss fought
    offers: list[str] = field(default_factory=list)   # special kind offered per lobby visit
    bridges: list[tuple[int, str]] = field(default_factory=list)  # (badges, "mon"/"other") per gift visit
    total_money: int = 0      # every yen the run earns, the Champion's prize included
    spendable_money: int = 0  # the same, minus DEAD_MONEY_KINDS winnings
    # One row per enemy-side battle: (round 1-8, 9 = Victory Road/E4/Champion,
    # kind, enemy top level - the starter's level when the battle starts).
    gaps: list[tuple[int, str, int]] = field(default_factory=list)
    # Parallel to gaps: (round, kind, AI tier), the tier None for a wild battle or
    # a what-if pct difficulty (ai_tier).
    tiers: list[tuple[int, str, int | None]] = field(default_factory=list)
    # One row per stage reward room: (round, stage kind, luck, party classes 1-4 at entry;
    # 0 = a species the rarity tables do not classify). reward_odds.py turns them into odds.
    rewards: list[tuple[int, str, int, list[int]]] = field(default_factory=list)


# Prize money won from here on can't buy anything: the Elite Four and the
# Champion run back to back with no lobby or shop between them, and the run
# ends after the Champion. The economy figures leave it out ("spendable").
DEAD_MONEY_KINDS = ("e4", "champion")


class Simulator:
    def __init__(self, g: GameData, cfg: Config, seed: int):
        self.g, self.cfg, self.rng = g, cfg, random.Random(seed)
        self.run = Run()
        # Oak's Lab: rogue_pokemon_randomized_batch rolls three balls on the reward
        # ladder (evolution checked at GetRewardMonLevel); GivePokemon gives the pick
        # at L5. The rival takes one of the other two (RivalPickStarter picks by type
        # matchup; the model picks at random, which only changes the rival's species).
        balls = [roll_reward_mon(g, cfg, reward_level(g, 0), self.rng) for _ in range(3)]
        pick = self.rng.randrange(3)
        starter = balls[pick]
        growth = cfg.starter if cfg.starter != "random" else g.species[starter].growth
        self.members = [Member(cfg.starter_level, 0, growth=growth, species=starter)]
        self.cur_round = 0        # for Run.gaps: 0 = Oak's Lab, 1-8 rounds, 9 = the finale
        self.money = bcd(g.knobs["START_MONEY"])
        self.dead_money = 0       # winnings from DEAD_MONEY_KINDS battles
        self.rival_starter = g.species[self.rng.choice([b for i, b in enumerate(balls) if i != pick])].base_species
        self.count = 0
        self.ko_turn = 0
        self.bridge_count = 0
        self.fan_club = False     # BRIDGE_EFFECT_REWARD_RARITY taken (wBridgeGlobalEffects)
        self.depth = 0            # Endless circuits completed beyond the first
        self.rows = cfg.endless_rows if cfg.endless_rows is not None else g.endless_rows

    def p(self, count: int | None = None) -> int:
        """GetRunProgress for the battle about to be built, and arm its Endless
        level bonus (EndlessLevelBonus: nothing at depth 0)."""
        k = self.g.knobs
        count = self.count if count is None else count
        span = k["LAST_ROUND_BATTLECOUNT"] + 1
        prog = min(255, count + span * self.depth)
        self.cfg.level_bonus = 0
        if self.depth and self.rows:
            # EndlessLevelBonus reads its OWN round, count + depth * span with no
            # 255 saturation (checkpoint G), and holds the last row past the table.
            row = (count + span * self.depth) // k["ROUND_BATTLES"] - span // k["ROUND_BATTLES"]
            if row >= 0:
                self.cfg.level_bonus = self.rows[min(row, len(self.rows) - 1)]
        return prog

    def roster(self) -> "Battle":
        """GetRandRoster for the next battle: the round from progress (p()), the
        step from the circuit-local count, as GetRunRoundStep splits them. Past
        progress 255 they differ: 255 % ROUND_BATTLES is always the last gym step."""
        prog = self.p()
        return roster_battle(self.g, self.cfg, prog, self.rng, step_of(self.g, self.count))

    # --- bookkeeping ---
    def _penalize(self, m: "Member", exp: int) -> int:
        if not self.cfg.overlevel:
            return exp
        level = m.level(self.g)
        for gap, shift in self.cfg.overlevel:
            if level - self._ko_level >= gap:
                return exp >> shift
        return exp

    def fight(self, battle: Battle) -> None:
        g, cfg = self.g, self.cfg
        self.run.battles.append(battle)
        if battle.mons:
            self.run.gaps.append((self.cur_round, battle.kind,
                                  max(lv for _, lv in battle.mons) - self.members[0].level(g)))
            self.run.tiers.append((self.cur_round, battle.kind, ai_tier(g, battle, cfg.difficulty)))
        for sp, lv in battle.mons:
            base = g.species[sp].base_exp
            if cfg.policy == "rotate":
                fighter = self.ko_turn % len(self.members)
                self.ko_turn += 1
            else:
                fighter = 0
            boost = cfg.exp_boost
            witch_boost = (cfg.witch_exp_start_count is not None
                           and battle.count >= cfg.witch_exp_start_count)
            if cfg.overlevel:
                self._ko_level = lv
            if cfg.exp_all is None or cfg.exp_all == "off":
                m = self.members[fighter]
                m.exp_gained += self._penalize(m, exp_for_ko(g, base, lv, battle.trainer, boost, witch_boost))
            elif cfg.exp_all in EXP_SHARE_CANDIDATES:
                f_base, b_base = exp_share_split(cfg.exp_all, base, len(self.members))
                for i, m in enumerate(self.members):
                    m.exp_gained += self._penalize(m, exp_for_ko(g, f_base if i == fighter else b_base, lv, battle.trainer, boost, witch_boost))
            else:
                share = exp_for_ko(g, exp_all_base(base, cfg.exp_all), lv, battle.trainer, boost, witch_boost)
                f = self.members[fighter]
                f.exp_gained += self._penalize(f, share)      # the fighter's own call
                for m in self.members:                        # then every party mon
                    m.exp_gained += self._penalize(m, share)
        won = money_for(g, battle, cfg.amulet_coin, cfg.difficulty)
        if cfg.money_mult != 1.0:
            won = int(won * cfg.money_mult)
        self.money += won
        if battle.kind in DEAD_MONEY_KINDS:
            self.dead_money += won
        if battle.trainer and battle.kind not in NO_COUNT_KINDS:
            self.count += 1

    def join(self, level: int, luck: int = 0, row: int | None = None) -> None:
        if len(self.members) < 6:
            sp = roll_reward_mon(self.g, self.cfg, level, self.rng, luck, row)
            self.members.append(Member(level, len(self.run.battles), growth=self.g.species[sp].growth, species=sp))

    def join_reward(self, rnd: int, luck: int = 0) -> None:
        """A stage or gift reward of round rnd: GetRewardMonLevel at the round's
        lobby (its own clamp; no cap in Endless), plus the Endless bonus,
        capped at 100. luck = the stage reward room's reward_luck (0 for a gift)."""
        prog = self.p(self.g.knobs["ROUND_BATTLES"] * (rnd - 1) + 1)
        self.join(min(MAX_LEVEL, reward_level(self.g, prog, bool(self.depth)) + self.cfg.level_bonus), luck,
                  round_of(self.g, prog))

    def stage_reward_room(self, rnd: int, kind: str) -> int:
        """A stage's Reward Room (rogue_pokemon_randomized_batch): record its luck and the
        party's classes for reward_odds.py, and return the luck for the joining mon.
        BIT_MINIBOSS_ACTIVE is set from entering a mini-boss stage until the next lobby
        selection, so it covers that stage's room only (a pair's room follows a lobby).
        Draws no RNG."""
        cfg = self.cfg
        prize = cfg.reward_prize_start_count is not None and self.count >= cfg.reward_prize_start_count
        luck = reward_luck(self.g, prize, self.fan_club, kind == "miniboss", cfg.rare_scope, cfg.reduced_rarity)
        classes = []
        for m in self.members:
            c = parse.classify(self.g.rarity, m.species, cfg.groups) if m.species else None
            classes.append(c[1] + 1 if c else 0)
        self.run.rewards.append((rnd, kind, luck, classes))
        return luck

    def bridge_visit(self, rnd: int) -> None:
        """A gym-next lobby visit's gift roll (BridgeRollAndAssign / BridgeShouldOccur):
        one gift before gym 2 or 3, one before gym 5 or 6 (badges 1-2 and 4-5; a
        back-to-back pair's lobby never hosts one); each eligible lobby is 1-in-
        (remaining), the window's last is mandatory. The player enters one of two
        distinct rooms; its giver offers 3 distinct gifts (rogue_gift_randomized_batch;
        eligibility rules not modelled) and a Pokemon joins at GetRewardMonLevel's
        lobby gym-next level, the same as a stage reward of this round."""
        k, rng = self.g.knobs, self.rng
        badges = rnd - 1
        pairs = (k["PAIR_BADGES_A"], k["PAIR_BADGES_B"])
        windows = ((1, pairs[0] - 1), (pairs[0] + 1, pairs[1] - 1))
        if self.bridge_count >= len(windows) or badges in pairs:
            return
        lo, hi = windows[self.bridge_count]
        if badges < lo:
            return
        if badges <= hi and rng.randrange(hi - badges + 1):
            return
        self.bridge_count += 1
        lists = list(self.g.bridge_gifts.values())
        room = rng.sample(range(len(lists)), 2)[rng.randrange(2)]
        offers = rng.sample(lists[room], min(3, len(lists[room])))
        # The Fan Club's reward-rarity gift (a what-if policy; at 0 no RNG is drawn).
        if (self.cfg.take_rarity_gift and "REWARD_RARITY" in offers
                and rng.random() < self.cfg.take_rarity_gift):
            self.fan_club = True
            self.run.bridges.append((badges, "rarity"))
            return
        if any(o in ("MON", "MON_EVOLVE") for o in offers) and rng.random() < self.cfg.bridge_take_mon:
            self.run.bridges.append((badges, "mon"))
            self.join_reward(rnd)
        else:
            self.run.bridges.append((badges, "other"))

    def checkpoint(self, rnd: int, label: str, enemy_ace: int) -> None:
        ace = self.members[0]
        self.run.checkpoints.append(Checkpoint(
            rnd, label, len(self.run.battles), enemy_ace, ace.exp_gained,
            [(m.join_level, m.exp_gained) for m in self.members[1:]], self.money,
            ace.growth, [m.growth for m in self.members[1:]], [m.level(self.g) for m in self.members],
            self.money - self.dead_money, ace.join_level))

    # --- stages ---
    def route(self, miniboss: str | None) -> None:
        n = self.g.knobs["ROUTE_BATTLES"]
        for rem in range(1, n + 1):
            if rem == n and miniboss:
                self.fight(miniboss_battle(self.g, self.cfg, miniboss, self.p(), self.rival_starter, self.rng))
            else:
                self.fight(self.roster())

    def wild_area(self, stage_event: bool, wtype: str) -> None:
        """TryDoWildEncounter: each encounter-rolling step fires when a random
        byte is under the rate; the per-visit budget caps it. Rolling steps
        come from a measured layout of this type (every step indoors, grass
        steps only in the forest)."""
        g, cfg, rng = self.g, self.cfg, self.rng
        k = g.knobs
        budget = min(k["WILD_BUDGET_MAX"], k["WILD_BUDGET_BASE"] + self.p() // k["WILD_BUDGET_DIVISOR"])
        paths = g.wild_paths[wtype][cfg.wild_path]
        # An explicit --wild-steps is literal; deep-floor walking and `explore`
        # apply to measured paths only.
        measured = cfg.wild_steps is None
        rolls = rng.choice(paths) if measured else cfg.wild_steps
        # DeepRampRoll (facility_deep_floor.asm), once per area at preload:
        # (DEEP_ODDS_BASE + DEEP_ODDS_STEP x progress)/256, DEEP_ODDS_CAP from
        # DEEP_RAMP_FULL_AT on. Every type has one (the Cemetery's adds 2b and 3b).
        deep = cfg.deep_floors and rng.randrange(256) < deep_odds(g, self.p())
        if measured:
            if deep:
                rolls += round(rng.choice(paths) * cfg.deep_steps[wtype])
            rolls = round(rolls * cfg.explore)
        # Per-stage rates (WILD_CAVE/FOREST/CEMETERY_ENCOUNTER_RATE, 2026-11-21); the
        # Facility has no own constant and rolls at the WILD_AREA_ENCOUNTER_RATE base.
        # The budget is one per visit, shared by every floor (deep ones included).
        rate = k.get(f"WILD_{wtype.upper()}_ENCOUNTER_RATE", k["WILD_AREA_ENCOUNTER_RATE"])
        encounters = sum(1 for _ in range(rolls) if rng.randrange(256) < rate)
        residents = wild_area_trainers(g, cfg, wtype, self.p(), rng, step_of(g, self.count))
        event = stage_event_battle(g, cfg, self.p(), rng) if stage_event else None
        # Every trainer PRESENT, fought or not, takes encounters off the cap.
        # "rom" = SetWildAreaBudget (wild_area_budget.asm, 2026-12-12): each costs
        # the round's route team size >> WILD_BUDGET_TEAM_SHIFT; the others are
        # what-ifs ("mons" = one per enemy mon, "half"/"halfup" = half its team).
        present = residents + ([event] if event else [])
        if cfg.budget_per_trainer == "rom":
            if "WILD_BUDGET_TEAM_SHIFT" in k:
                team = sum(g.tables.route[round_of(g, self.p())].counts)
                budget -= (team >> k["WILD_BUDGET_TEAM_SHIFT"]) * len(present)
        elif cfg.budget_per_trainer == "mons":
            budget -= sum(len(bt.mons) for bt in present)
        elif cfg.budget_per_trainer == "half":       # half the team, rounded down
            budget -= sum(len(bt.mons) // 2 for bt in present)
        elif cfg.budget_per_trainer == "halfup":     # half the team, rounded up
            budget -= sum((len(bt.mons) + 1) // 2 for bt in present)
        else:
            budget -= int(cfg.budget_per_trainer) * len(present)
        budget = max(cfg.budget_floor, budget)
        for _ in range(min(budget, encounters)):
            self.fight(wild_battle(g, cfg, self.p(), rng))
        if wtype == "facility" and cfg.wild_path == "full":
            for bt in facility_fake_balls(g, cfg, self.p(), rng):
                self.fight(bt)
        for bt in residents:
            if rng.random() < cfg.wild_trainers:
                self.fight(bt)
        if event and rng.random() < cfg.fight_stage_event:
            self.fight(event)
        boss = wild_boss_battle(g, cfg, self.p(), rng, endless=self.depth > 0)
        self.fight(boss)
        self.count += k["WILD_AREA_EXIT_BATTLES"]

    def simulate(self) -> Run:
        g, cfg, rng = self.g, self.cfg, self.rng
        leaders = [r for r in g.leaders if r.name in KANTO_LEADERS] if cfg.groups == ("KANTO",) else list(g.leaders)
        lineup = rng.sample(leaders, 8)

        # Oak's Lab: the rival's starter at 5, pays RIVAL1 money, count -> 1.
        self.fight(Battle("oak_rival", 0, [(self.rival_starter, apply_difficulty(cfg.rival_level, cfg.difficulty))],
                          True, g.money["RIVAL1"]))

        self.types_left = list(parse.WILD_AREA_TYPES)   # WildAreaPickType: no repeats until all four are offered
        self.wtype = None
        self.circuit(lineup)

        # Endless (EndlessContinue, custom_functions/endless.asm): the count goes
        # back to 1 with the team kept; the next lineup excludes this run's gyms
        # (wGymsUsedMask seeded at the first continuation) and the pool recycles
        # when fewer than eight are left (RogueRollGymLineup). Per-circuit quotas
        # (mini-boss, wild area, gifts) restart; the wild-type cycle is kept.
        used = {r.name for r in lineup}
        for depth in range(1, cfg.endless_depth + 1):
            self.depth = depth
            self.count = 1
            self.bridge_count = 0
            fresh = [r for r in leaders if r.name not in used]
            if len(fresh) < 8:
                fresh, used = list(leaders), set()
            lineup = rng.sample(fresh, 8)
            used |= {r.name for r in lineup}
            self.circuit(lineup)

        self.run.total_money = self.money
        self.run.spendable_money = self.money - self.dead_money
        return self.run

    def circuit(self, lineup) -> None:
        """One eight-gym circuit through the Champion. Every builder reads run
        progress (self.p(), GetRunProgress); the Elite Four tier and the
        Champion stay on the circuit-local count, as in the ROM."""
        g, cfg, rng, k = self.g, self.cfg, self.rng, self.g.knobs
        c = g.constants
        tag = f"E{self.depth} " if self.depth else ""
        mb_done = wa_done = since_special = 0   # completed encounters (the ROM counts completions)
        beaten: set[str] = set()          # wMiniBossCount bits: who is beaten this circuit
        dojo_seen = False                 # EVENT_FIGHTING_DOJO_VISITED, once a circuit
        for rnd in range(1, k["NUM_ROGUE_ROUNDS"] + 1):
            self.cur_round = rnd
            badges = rnd - 1
            # InitGymBattle: progress / ROUND_BATTLES, clamped to the last
            # authored leader teams (round 8) past the original circuit.
            leader_rnd = rnd if not self.depth else k["NUM_ROGUE_ROUNDS"]
            if rnd in cfg.skip_rounds:
                # Back-to-back gyms: the previous leader -> Reward Room -> this gym.
                self.run.stages.append("skipped")
                self.run.offers.append("skipped")
                self.count += k["ROUTE_BATTLES"]
                luck = self.stage_reward_room(rnd, "skipped")
                for _ in range(cfg.reward_joins):
                    self.join_reward(rnd, luck)
                self.bridge_visit(rnd)   # never fires on a pair's lobby; kept for symmetry
                for _ in range(k["GYM_TRAINER_BATTLES"]):
                    self.fight(self.roster())
                self.p()
                leader = leader_battle(g, cfg, lineup[rnd - 1], leader_rnd, rng)
                self.checkpoint(rnd, tag + lineup[rnd - 1].name, leader.mons[-1][1])
                self.fight(leader)
                continue
            kind = None
            if self.p() >= c["MINIBOSS_FIRST_BATTLECOUNT"]:
                e, since_special = special_encounter_policy(
                    badges, mb_done, wa_done, since_special, rng, cfg.skip_rounds, rnd)
                mandatory = bool(e & SPECIAL_MANDATORY)
                if e & SPECIAL_BOTH_DOORS:
                    # SpecialEncounterRollAndAssign .doBoth: a boss door and a wild door,
                    # no route; the player picks one.
                    tw, tm = cfg.take_wild, cfg.take_miniboss
                    kind = "wild_forced" if rng.random() < (tw / (tw + tm) if tw + tm else 0.5) else "miniboss_forced"
                elif e & SPECIAL_KINDS:
                    pick_wild = (e & SPECIAL_KINDS) == SPECIAL_WILD or (
                        (e & SPECIAL_KINDS) == SPECIAL_KINDS and rng.randrange(2))
                    if pick_wild:
                        kind = "wild_forced" if mandatory else "wild"
                    else:
                        kind = "miniboss_forced" if mandatory else "miniboss"
                if kind and kind.startswith("wild"):
                    if not self.types_left:
                        self.types_left = list(parse.WILD_AREA_TYPES)   # cycle mask reset, count kept
                    self.wtype = self.types_left.pop(rng.randrange(len(self.types_left)))

            self.run.offers.append(kind or "none")
            stage_event = kind is not None and kind.startswith("wild") and \
                rng.randrange(256) < k["STAGE_EVENT_CHANCE"]
            if kind == "wild_forced" or (kind == "wild" and rng.random() < cfg.take_wild):
                self.run.stages.append("wild")
                self.run.wild_types.append(self.wtype)
                self.wild_area(stage_event, self.wtype)
                wa_done = min(wa_done + 1, 3)          # completion count, bits 3-4 of wWildAreaState
            elif kind == "miniboss_forced" or (kind == "miniboss" and rng.random() < cfg.take_miniboss):
                self.run.stages.append("miniboss")
                who = pick_miniboss(cfg, beaten, dojo_seen, rng)
                dojo_seen = dojo_seen or who == "KARATE"
                beaten.add(who)
                self.run.minibosses.append((self.depth, who))
                self.route(who)
                if mb_done < c["MINIBOSS_MIN_PER_RUN"]:  # RecordMiniBossVictory
                    mb_done += 1
                    since_special = 0
            else:
                self.run.stages.append("route")
                self.route(None)
            luck = self.stage_reward_room(rnd, self.run.stages[-1])
            for _ in range(cfg.reward_joins):
                self.join_reward(rnd, luck)
            self.bridge_visit(rnd)      # the gym-next lobby

            for _ in range(k["GYM_TRAINER_BATTLES"]):
                self.fight(self.roster())
            self.p()
            leader = leader_battle(g, cfg, lineup[rnd - 1], leader_rnd, rng)
            self.checkpoint(rnd, tag + lineup[rnd - 1].name, leader.mons[-1][1])
            self.fight(leader)

        # Victory Road: roster trainers, then the static rival mini-boss.
        self.cur_round = 9
        self.run.stages.append("victory_road")
        for _ in range(k["VICTORY_ROAD_BATTLES"] - 1):
            self.fight(self.roster())
        self.fight(miniboss_battle(g, cfg, "RIVAL", self.p(), self.rival_starter, rng, "victory_road"))

        e4 = [r for r in g.e4 if r.name in KANTO_E4]
        rng.shuffle(e4)
        self.p()
        first = e4_battle(g, cfg, e4[0], self.count, rng)
        self.checkpoint(9, tag + "Elite Four", first.mons[-1][1])
        self.fight(first)
        for member in e4[1:]:
            self.p()
            self.fight(e4_battle(g, cfg, member, self.count, rng))
        self.p()
        who = champion_for_run(cfg, rng)
        if who == "RIVAL3":
            champ = spec_battle(g, cfg, "champion", self.count, 6, k["CHAMPION_BASE_LEVEL"], k["CHAMPION_LEVEL_STEP"], "POOL_BAND_Rival3_Fod1",
                                "RIVAL_STARTER_PLACEHOLDER", False, g.money["RIVAL3"], rng, self.rival_starter)
        else:
            champ = protagonist_battle(g, cfg, who, self.count, rng, champion=True)
        self.final_count = self.count
        self.checkpoint(10, tag + "Champion", champ.mons[-1][1])
        self.fight(champ)


# =============================================================================
# Aggregation
# =============================================================================

def pct(values: list[float], p: float) -> float:
    s = sorted(values)
    return s[min(len(s) - 1, max(0, round(p * (len(s) - 1))))]


def ace_level(g: GameData, curve: str, ace_exp: int, join: int = 5) -> int:
    rate = g.growth[curve]
    return level_from_exp(rate, exp_at_level(rate, join) + ace_exp)


def team_average(g: GameData, curve: str, cp: Checkpoint) -> float:
    rate = g.growth[curve]
    levels = [ace_level(g, curve, cp.ace_exp, cp.ace_join)]
    levels += [level_from_exp(rate, exp_at_level(rate, lv) + gained) for lv, gained in cp.bench]
    return sum(levels) / len(levels)


def summarize(g: GameData, runs: list[Run]) -> list[dict]:
    """One row per checkpoint: enemy ace, player ace per growth curve (mean /
    p10 / p90), gap to the ace - 2 target, cumulative money."""
    rows = []
    for i in range(len(runs[0].checkpoints)):
        cps = [r.checkpoints[i] for r in runs]
        row = {
            "round": cps[0].rnd,
            "label": "Elite Four" if cps[0].rnd == 9 else "Champion" if cps[0].rnd == 10 else f"Gym {cps[0].rnd}",
            "battles": statistics.mean(cp.battle_index for cp in cps),
            "enemy_ace": statistics.mean(cp.enemy_ace_level for cp in cps),
            "money": statistics.mean(cp.money for cp in cps),
            "spendable": statistics.mean(cp.spendable for cp in cps),
        }
        for curve in GROWTH_CURVES:
            lv = [ace_level(g, curve, cp.ace_exp, cp.ace_join) for cp in cps]
            short = curve.removeprefix("GROWTH_").lower()
            row[f"ace_{short}"] = statistics.mean(lv)
            row[f"ace_{short}_p10"] = pct(lv, 0.1)
            row[f"ace_{short}_p90"] = pct(lv, 0.9)
            row[f"team_{short}"] = statistics.mean(team_average(g, curve, cp) for cp in cps)
        row["gap_medium_slow"] = row["ace_medium_slow"] - (row["enemy_ace"] - 2)
        # "rolled": every mon on its own species' growth curve (the real run).
        ace = [cp.levels[0] for cp in cps]
        row["ace_rolled"] = statistics.mean(ace)
        row["ace_rolled_p10"] = pct(ace, 0.1)
        row["ace_rolled_p90"] = pct(ace, 0.9)
        row["team_rolled"] = statistics.mean(statistics.mean(cp.levels) for cp in cps)
        row["team_low_rolled"] = statistics.mean(min(cp.levels) for cp in cps)
        row["gap_rolled"] = row["enemy_ace"] - row["ace_rolled"]
        rows.append(row)
    return rows


def simulate(g: GameData, cfg: Config, n: int, seed: int = 1) -> list[Run]:
    return [Simulator(g, cfg, seed * 100003 + i).simulate() for i in range(n)]


def format_round_table(rows: list[dict], cfg: Config) -> str:
    head = (f"difficulty={cfg.difficulty} exp_all={cfg.exp_all} boost={cfg.exp_boost} policy={cfg.policy} "
            f"take_wild={cfg.take_wild} groups={','.join(cfg.groups)} "
            f"witch_exp_start_count={cfg.witch_exp_start_count}")
    lines = [head,
             "| checkpoint | battles | enemy ace | starter (p10-p90) | team avg | team lowest | enemy ace - starter "
             "| if MedSlow | if MedFast | if Fast | if Slow | spendable money |",
             "|---|---|---|---|---|---|---|---|---|---|---|---|"]
    for r in rows:
        lines.append(
            f"| {r['label']} | {r['battles']:.0f} | {r['enemy_ace']:.1f} "
            f"| {r['ace_rolled']:.1f} ({r['ace_rolled_p10']}-{r['ace_rolled_p90']}) "
            f"| {r['team_rolled']:.1f} | {r['team_low_rolled']:.1f} | {r['gap_rolled']:+.1f} "
            f"| {r['ace_medium_slow']:.1f} | {r['ace_medium_fast']:.1f} | {r['ace_fast']:.1f} | {r['ace_slow']:.1f} "
            f"| {r['spendable']:,.0f} |")
    return "\n".join(lines)


# =============================================================================
# Self-check: hand-computed values the model must reproduce
# =============================================================================

def selfcheck(g: GameData, runs: int) -> list[str]:
    fails: list[str] = []

    def check(name: str, got, want) -> None:
        if got != want:
            fails.append(f"{name}: got {got!r}, want {want!r}")

    # Growth curves against Gen 1's published totals.
    check("MedSlow L5", exp_at_level(g.growth["GROWTH_MEDIUM_SLOW"], 5), 135)
    check("MedSlow L100", exp_at_level(g.growth["GROWTH_MEDIUM_SLOW"], 100), 1059860)
    check("MedFast L100", exp_at_level(g.growth["GROWTH_MEDIUM_FAST"], 100), 1000000)
    check("Fast L100", exp_at_level(g.growth["GROWTH_FAST"], 100), 800000)
    check("Slow L100", exp_at_level(g.growth["GROWTH_SLOW"], 100), 1250000)
    check("level_from_exp MedSlow 135", level_from_exp(g.growth["GROWTH_MEDIUM_SLOW"], 135), 5)
    check("level_from_exp MedSlow 134", level_from_exp(g.growth["GROWTH_MEDIUM_SLOW"], 134), 4)

    # EXP: Pidgey (55) at L3, trainer: 55*3//7 = 23, x1.5 -> 34.
    pidgey = g.species["PIDGEY"].base_exp
    check("Pidgey base exp", pidgey, 55)
    check("EXP Pidgey L3 trainer", exp_for_ko(g, pidgey, 3, True), 34)
    wild = exp_for_ko(g, pidgey, 3, False)
    wild_want = 34 if g.knobs["WILD_EXP_MATCHES_TRAINER"] else 23
    wild_want -= wild_want >> g.knobs.get("WILD_EXP_CUT_SHIFT", 0) if g.knobs.get("WILD_EXP_CUT_SHIFT", 0) else 0
    check("EXP Pidgey L3 wild (knobs)", wild, wild_want)
    check("EXP All tier 0 base 55", exp_all_base(55, 0), 28)
    check("EXP All tier 3 base 55", exp_all_base(55, 3), 55)
    # Candidates on base 120, 6-mon party: a = 60 + 10 / 10; b = 120 / 30; c = 120 / 12.
    check("share a", exp_share_split("a", 120, 6), (70, 10))
    check("share b", exp_share_split("b", 120, 6), (120, 30))
    check("share c", exp_share_split("c", 120, 6), (120, 12))
    check("share c solo", exp_share_split("c", 120, 1), (120, 0))
    check("share equal odd", exp_share_split("equal", 55, 6), (37, 37))   # 28 + 6 + 3
    check("share equal max", exp_share_split("equal", 255, 6), (174, 174))  # 128 + 31 + 15, no overflow
    check("share equal625 odd", exp_share_split("equal625", 55, 6), (34, 34))  # 28 + 6 (before 2026-10-10)

    # Difficulty: RogueApplyDifficulty, the 2026-10-09 ladder with the 2026-12-05
    # cap (2 levels per 10%). L43: every setting is at its cap.
    for diff, want in (("hard", 43), ("normal", 41), ("easy", 39), ("very_easy", 37), ("very_hard", 47)):
        check(f"difficulty {diff}", apply_difficulty(43, diff), want)
    # Below the cap the percent alone applies: L15 -10% = 1, -30% = 4 (cap 6).
    check("difficulty under cap normal", apply_difficulty(15, "normal"), 14)
    check("difficulty under cap very_easy", apply_difficulty(15, "very_easy"), 11)
    check("difficulty floor", apply_difficulty(1, "very_easy"), 1)
    # Enemies are no longer held at 100 (checkpoint G): 95 + 2 passes it, and
    # only ENEMY_MAX_LEVEL stops the level.
    check("difficulty past 100", apply_difficulty(99, "very_hard"), 103)
    check("difficulty under cap very_hard", apply_difficulty(35, "very_hard"), 38)
    check("difficulty cap", apply_difficulty(254, "very_hard"), ENEMY_MAX_LEVEL)  # 254 + 4

    # Money: route trainer base x last level; Amulet Coin tier 3 (+20%).
    b = Battle("route", 1, [("PIDGEY", 4)], True, g.knobs["MONEY_BASE_TRAINER"])
    check("money route L4", money_for(g, b, 0), g.knobs["MONEY_BASE_TRAINER"] * 4)
    b = Battle("route", 1, [("PIDGEY", 10)], True, g.knobs["MONEY_BASE_TRAINER"])
    check("money amulet t3 L10", money_for(g, b, 3), g.knobs["MONEY_BASE_TRAINER"] * 12)
    # Prize bonus: added to the Amulet Coin's percent, both of the level.
    vh, ve = g.knobs["DIFF_PRIZE_BONUS_PCT_VERY_HARD"], g.knobs["DIFF_PRIZE_BONUS_PCT_VERY_EASY"]
    check("money very_hard L10", money_for(g, b, 0, "very_hard"), g.knobs["MONEY_BASE_TRAINER"] * (10 + 10 * vh // 100))
    check("money very_easy amulet t3 L10", money_for(g, b, 3, "very_easy"),
          g.knobs["MONEY_BASE_TRAINER"] * (10 + 10 * (ve + 20) // 100))
    check("wild pays nothing", money_for(g, Battle("wild", 1, [("PIDGEY", 5)], False), 0), 0)
    check("GIOVANNI leader base", g.money["GIOVANNI"], g.knobs["MONEY_BASE_LEADER_GIOVANNI"])
    check("BROCK leader base", g.money["BROCK"], g.knobs["MONEY_BASE_LEADER"])
    check("START_MONEY", bcd(g.knobs["START_MONEY"]), 3000)

    # Reward level: round 1 gym block min + range/2, floored at 5.
    blk = g.tables.gym[0]
    check("reward level r1", reward_level(g, 1),
          max(g.knobs["REWARD_LEVEL_FLOOR"], blk.min_level + blk.level_range // 2))

    # Trainer level evolutions use their ordinary thresholds.
    rng = random.Random(0)
    cfg = Config()
    check("normal L17 Pidgey", scale_trainer_evolution(g, cfg, "PIDGEY", 17, rng), "PIDGEY")
    check("normal L18 Pidgey", scale_trainer_evolution(g, cfg, "PIDGEY", 18, rng), "PIDGEOTTO")
    check("item evo below 35", evolve_by_level(g, cfg, "POLIWHIRL", 34, rng), "POLIWHIRL")
    check("item evo at 35", evolve_by_level(g, cfg, "POLIWHIRL", 35, rng), "POLIWRATH")

    # Measured wild-area layouts: enough of each type to sample from, and a
    # full clear is never shorter than walking straight to the boss.
    for wtype in parse.WILD_AREA_TYPES:
        paths = g.wild_paths[wtype]
        check(f"{wtype} layouts >= 100", len(paths["full"]) >= 100, True)
        check(f"{wtype} full >= beeline", statistics.mean(paths["full"]) >= statistics.mean(paths["beeline"]), True)

    # Structural invariants over a batch of real runs.
    for seed in range(runs):
        sim = Simulator(g, Config(), seed)
        run = sim.simulate()
        k = g.knobs
        check("champion fought at CHAMPION_BATTLECOUNT", sim.final_count, k["CHAMPION_BATTLECOUNT"])
        n_wild = run.stages.count("wild")
        n_event = sum(bt.kind in NO_COUNT_KINDS for bt in run.battles)
        trainer = [bt for bt in run.battles if bt.trainer]
        check("trainer battles", len(trainer),
              1 + k["NUM_ROGUE_ROUNDS"] * k["ROUND_BATTLES"] + k["VICTORY_ROAD_BATTLES"] + k["NUM_E4_BATTLES"] + 1
              - k["ROUTE_BATTLES"] * (n_wild + len(sim.cfg.skip_rounds)) + n_event)
        leaders = [bt for bt in run.battles if bt.kind == "leader"]
        check("leader counts", [bt.count for bt in leaders],
              [k["ROUND_BATTLES"] * r for r in range(1, k["NUM_ROGUE_ROUNDS"] + 1)])
        for r, bt in enumerate(leaders, 1):
            want = g.knobs[f"GYM_R{r}_BASE"] + (g.knobs[f"GYM_R{r}_MONS"] - 1) * g.knobs[f"GYM_R{r}_STEP"]
            check(f"leader r{r} ace level", bt.mons[-1][1], want)
            check(f"leader r{r} size", len(bt.mons), g.knobs[f"GYM_R{r}_MONS"])
        check("e4 counts", [bt.count for bt in run.battles if bt.kind == "e4"],
              list(range(k["E4_FIRST_BATTLECOUNT"], k["CHAMPION_BATTLECOUNT"])))
        check("no specials on route 1", run.offers[0], "none")
        # Nothing between the E4 checkpoint and the Champion is spendable.
        check("champion spendable = e4 money", run.checkpoints[-1].spendable, run.checkpoints[-2].money)
        check("run spendable = e4 money", run.spendable_money, run.checkpoints[-2].money)
        check("wild types never repeat", len(set(run.wild_types)), len(run.wild_types))
        for bt in run.battles:
            if bt.kind in ("route", "route_final", "gym_trainer", "gym_final"):
                idx = round_of(g, bt.count)
                rem = step_of(g, bt.count) if bt.step is None else bt.step
                blk = (g.tables.gym if rem >= k["FIRST_GYM_STEP"] else g.tables.route)[idx]
                lo = blk.min_level + (blk.final_bonus if rem in (k["FINAL_ROUTE_STEP"], k["FINAL_GYM_TRAINER_STEP"]) else 0)
                hi = lo + max(blk.level_range - 1, 0)
                if not all(lo <= lv <= hi for _, lv in bt.mons):
                    fails.append(f"roster levels out of band at count {bt.count}: {bt.mons} vs {lo}-{hi}")
                    break
                final = bt.kind.endswith("final")
                full = sum(blk.final_counts if final else blk.counts)
                varies = not final and k["ROSTER_VARY_MIN_SIZE"] <= full < k["ROSTER_FULL_SIZE"]
                if len(bt.mons) not in ((full - 1, full) if varies else (full,)) or len(bt.mons) < 2:
                    fails.append(f"roster size {len(bt.mons)} at count {bt.count} ({bt.kind}), table size {full}")
                    break
        if fails:
            break

    # Reproducibility: same seed, same run.
    a = simulate(g, Config(), 1, seed=3)[0]
    b2 = simulate(g, Config(), 1, seed=3)[0]
    check("seeded reproducibility", [bt.mons for bt in a.battles], [bt.mons for bt in b2.battles])

    # SpecialEncounterPolicy's joint quota (completions, by half-run) guarantees
    # two of each per run even for a player who declines every optional door,
    # with or without skipped routes (the latter on the Phase 4 re-basing).
    k = g.knobs
    # Bridges: exactly two gift visits per run, in their windows, never on a pair's lobby.
    for run in simulate(g, Config(), runs, seed=13):
        when = [b for b, _ in run.bridges]
        if not (len(when) == 2 and 1 <= when[0] <= k["PAIR_BADGES_A"] - 1
                and k["PAIR_BADGES_A"] + 1 <= when[1] <= k["PAIR_BADGES_B"] - 1):
            fails.append(f"bridge visits at badges {when}")
            break
    import re as _re
    _rival = (parse.ROOT / "data/trainers/parties.asm").read_text(encoding="utf-8")
    _m = _re.search(r"^Rival1Data:.*?db \$FF, (\d+),", _rival, _re.S | _re.M)
    check("Rival1Data's Oak's Lab level = STARTER_LEVEL", int(_m.group(1)) if _m else None, k["STARTER_LEVEL"])
    check("default starter/rival level = STARTER_LEVEL (balance_constants.asm)",
          (Config().starter_level, Config().rival_level), (k["STARTER_LEVEL"],) * 2)
    check("default skip_rounds = the ROM's pairs (round_constants.asm PAIR_BADGES_A/B + 1)",
          Config().skip_rounds, (k["PAIR_BADGES_A"] + 1, k["PAIR_BADGES_B"] + 1))
    for skips in ((), (4, 7)):
        for run in simulate(g, Config(take_wild=0.0, take_miniboss=0.0, skip_rounds=skips), runs, seed=11):
            wild, mini = run.stages.count("wild"), run.stages.count("miniboss")
            if (wild, mini) != (2, 2):
                fails.append(f"skips={skips}: {wild} wild areas, {mini} mini-bosses: {run.offers}")
                break
    return fails


# =============================================================================
# CLI
# =============================================================================

def apply_overrides(g: GameData, sets: list[str]) -> GameData:
    knobs = dict(g.knobs)
    for s in sets:
        key, _, value = s.partition("=")
        if key not in knobs:
            raise SystemExit(f"--set: unknown knob {key!r} (not a DEF in balance_constants.asm)")
        knobs[key] = parse._int(value)
    return replace(g, knobs=knobs)


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--runs", type=int, default=1000)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--difficulty", choices=DIFFICULTIES, default="hard")
    ap.add_argument("--tier", choices=tuple(PROPOSED_TIERS), default=None,
                    help="proposed 2026-10-09 ladder (level %% and money x); overrides --difficulty")
    ap.add_argument("--starter-level", type=int, default=8, help="Oak's Lab starter (and rival) level")
    ap.add_argument("--skip-rounds", default=None, metavar="R,R",
                    help="rounds whose route is skipped (back-to-back gyms via the Reward Room); "
                         "default the ROM's (4,7), 'none' for every round's route")
    ap.add_argument("--exp-all", default="equal",
                    help="equal (the ROM's EXP Share on, 68.75%%), equal625 (before 2026-10-10), off, "
                         "a retired key-item tier 0-3, or candidate a/b/c")
    ap.add_argument("--no-exp-boost", action="store_true", help="drop BoostExp's x1.5")
    ap.add_argument("--witch-exp-start-count", type=int, default=None, metavar="COUNT",
                    help="alternative scenario: own the permanent +10%% witch EXP prize before "
                         "battles at this wBattleCount or later (default: never acquired)")
    ap.add_argument("--round-shape", default=None, metavar="ROUTE,GYM",
                    help="what-if battles per stage and gym trainers per gym, e.g. 4,3")
    ap.add_argument("--policy", choices=("carry", "rotate"), default="carry")
    ap.add_argument("--starter", default="random", choices=("random",) + GROWTH_CURVES,
                    help="random = Oak's Lab's roll; a GROWTH_* name pins the starter's curve")
    ap.add_argument("--take-wild", type=float, default=0.5)
    ap.add_argument("--take-miniboss", type=float, default=1.0)
    ap.add_argument("--wild-steps", type=int, default=None,
                    help="exactly this many encounter-rolling steps per wild area, without --explore "
                         "or deep floors (default: measured layouts)")
    ap.add_argument("--wild-path", choices=("full", "beeline"), default="full")
    ap.add_argument("--wild-trainers", type=float, default=1.0,
                    help="chance the player fights each wild-area trainer (generic, Channeler, "
                         "Money Match, subroom resident); 0 = the model before 2026-12-12")
    ap.add_argument("--explore", type=float, default=Config.explore,
                    help="wild-area steps walked as a multiple of the measured path (not --wild-steps) "
                         "(default 1.5, the curve's player; 1.0 = shortest path)")
    ap.add_argument("--budget-per-trainer", default="rom",
                    help="what-if: each trainer present in a wild area lowers its encounter cap "
                         "by N, or by its party size: 'mons', 'half' (rounded down), 'halfup'; default 'rom' "
                         "(SetWildAreaBudget), 0 = before 2026-12-12")
    ap.add_argument("--budget-floor", type=int, default=0, help="the cap never drops below this")
    ap.add_argument("--no-deep-floors", action="store_true",
                    help="never roll a deep floor (the model before 2026-12-12)")
    ap.add_argument("--amulet-coin", type=int, default=0, choices=(0, 1, 2, 3))
    ap.add_argument("--champion", default="RIVAL3", choices=("RIVAL3", "RED", "GREEN", "CYNTHIA", "DRAW"),
                    help="who the Champion is; DRAW = equal odds over Rival, Red and Green (Lance and Oak not modelled)")
    ap.add_argument("--appearance", default=None, choices=("RED", "GREEN"),
                    help="the player looks like Red or Green: that character is never a mini-boss or Champion")
    ap.add_argument("--groups", default="KANTO", help="comma list: KANTO,JOHTO,WARP")
    ap.add_argument("--endless", type=int, default=0, metavar="DEPTH",
                    help="Endless circuits played past the first Champion")
    ap.add_argument("--set", action="append", default=[], metavar="KNOB=VALUE")
    ap.add_argument("--selfcheck", action="store_true")
    ap.add_argument("--ai-tiers", action="store_true",
                    help="print the AI tier of every kind of fight by round, on all five difficulties")
    ap.add_argument("--trace", action="store_true", help="print one run's battles (seed --seed)")
    args = ap.parse_args(argv)
    if args.witch_exp_start_count is not None and args.witch_exp_start_count < 0:
        ap.error("--witch-exp-start-count must be nonnegative")

    if args.round_shape:
        r, gy = (int(x) for x in args.round_shape.split(","))
        parse.ROUND_OVERRIDES.update(ROUTE_BATTLES=r, GYM_TRAINER_BATTLES=gy)
    g = apply_overrides(parse.load_all(), args.set)
    if args.ai_tiers:
        import curve   # curve imports model; imported here to avoid the cycle
        for d in DIFFICULTIES:
            runs = simulate(g, replace(Config(), difficulty=d), args.runs, args.seed)
            print("\n".join(curve.fmt_ai_tiers(curve.ai_tier_table(runs), f"AI tier, {d.upper()}")))
        return 0
    if args.selfcheck:
        fails = selfcheck(g, args.runs)
        for f in fails:
            print("FAIL", f)
        print(f"selfcheck: {'OK' if not fails else f'{len(fails)} failure(s)'}")
        if fails:
            return 1

    tier_pct, tier_money = PROPOSED_TIERS[args.tier] if args.tier else (None, 1.0)
    cfg = Config(
        difficulty=f"pct:{tier_pct}" if args.tier else args.difficulty,
        money_mult=tier_money,
        starter_level=args.starter_level,
        rival_level=args.starter_level,
        skip_rounds=Config.skip_rounds if args.skip_rounds is None else
        tuple(int(x) for x in args.skip_rounds.split(",") if x.strip() and x.strip() != "none"),
        exp_all=None if args.exp_all == "off" else args.exp_all if args.exp_all in EXP_SHARE_CANDIDATES
        else int(args.exp_all),
        exp_boost=not args.no_exp_boost,
        witch_exp_start_count=args.witch_exp_start_count,
        groups=tuple(x.strip().upper() for x in args.groups.split(",")),
        take_wild=args.take_wild,
        take_miniboss=args.take_miniboss,
        wild_steps=args.wild_steps,
        wild_path=args.wild_path,
        wild_trainers=args.wild_trainers,
        explore=args.explore,
        deep_floors=not args.no_deep_floors,
        budget_per_trainer=args.budget_per_trainer if args.budget_per_trainer in ("rom", "mons", "half", "halfup")
        else int(args.budget_per_trainer),
        budget_floor=args.budget_floor,
        policy=args.policy,
        amulet_coin=args.amulet_coin,
        starter=args.starter,
        endless_depth=args.endless,
        champion=args.champion,
        appearance=args.appearance,
    )
    if args.trace:
        sim = Simulator(g, cfg, args.seed * 100003)
        run = sim.simulate()
        print("stages:", " ".join(run.stages), "| rival starter:", sim.rival_starter)
        for bt in run.battles:
            mons = ", ".join(f"{sp} L{lv}" for sp, lv in bt.mons)
            print(f"  count {bt.count:3d} {bt.kind:12s} money {money_for(g, bt, cfg.amulet_coin, cfg.difficulty):6d}  {mons}")
        return 0
    runs = simulate(g, cfg, args.runs, args.seed)
    print(format_round_table(summarize(g, runs), cfg))
    return 0


if __name__ == "__main__":
    sys.exit(main())
