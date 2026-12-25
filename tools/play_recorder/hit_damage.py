"""What one use of a move would really do, for a player or a reviewer to read.

benchmark_policies.expected_damage ranks moves for the test bots: it folds accuracy in, divides
Explosion by 4 and two-turn moves by 2, and knows no special form. Shown as an estimate it misled
(2026-12-24: Explosion read as about an eighth of its real damage). This is the game's own
arithmetic for a hit that lands: GetDamageVarsForPlayerAttack, CalculateDamage,
AdjustDamageForMoveType and RandomizeDamage. The player's bridge gifts and prizes are not counted.
"""
from __future__ import annotations

import sys
from pathlib import Path

if not any(Path(entry, "benchmark_policies.py").exists() for entry in sys.path):  # a caller may bring another tree's
    sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "pyboy_smoke"))

import benchmark_policies as policies  # noqa: E402

DOUBLE_ATTACK, DOUBLE_SPECIAL, ALWAYS_CRIT = 1 << 0, 1 << 1, 1 << 5  # SF_* (func_special_form.asm)
SPECIAL_FORM = 1 << 3  # BIT_SPECIAL_FORM in the catch rate byte
NOTES = {"EXPLODE_EFFECT": "the user faints", "CHARGE_EFFECT": "hits on the 2nd turn",
         "FLY_EFFECT": "hits on the 2nd turn", "HYPER_BEAM_EFFECT": "then recharges",
         "OHKO_EFFECT": "one-hit KO, fails if slower", "ATTACK_TWICE_EFFECT": "a hit, 2 hits",
         "TWINEEDLE_EFFECT": "a hit, 2 hits", "TWO_TO_FIVE_ATTACKS_EFFECT": "a hit, 2 to 5 hits",
         "EFFECT_1E": "a hit, 2 to 5 hits"}


def note(rules: policies.Rules, move_id: int) -> str:
    effect = rules.moves[move_id].effect
    return next((text for name, text in NOTES.items() if rules.effect(name) == effect), "")


def damage_range(rules: policies.Rules, move_id: int, mon: policies.Mon, foe: policies.Mon,
                 caps: int = 0, unmodified: tuple[int, int, int, int] | None = None) -> tuple[int, int]:
    """(lowest, highest) damage of a hit; (0, 0) if the move does none. caps: the attacker's SF_* bits.
    unmodified: the attacker's Attack and Special and the target's Defense and Special without stages,
    which a critical hit uses; needed only for ALWAYS_CRIT."""
    move, e, ids = rules.moves.get(move_id), rules.effect, rules.move_ids
    if move is None:
        return 0, 0
    if move.effect == e("SPECIAL_DAMAGE_EFFECT"):
        if move_id == ids["PSYWAVE"]:
            return 1, max(1, mon.level * 3 // 2 - 1)
        fixed = {ids["SONICBOOM"]: 20, ids["DRAGON_RAGE"]: 40}.get(move_id, mon.level)
        return fixed, fixed
    if move.effect == e("SUPER_FANG_EFFECT"):
        return (max(1, foe.hp // 2),) * 2
    matchup = policies.type_multiplier(rules, move.type, foe)
    if move.effect == e("OHKO_EFFECT"):
        return (foe.hp, foe.hp) if matchup else (0, 0)
    if move.power <= 1 or not matchup:  # no damage of its own, or it depends on the turn (Counter)
        return 0, 0
    if move.effect == e("DREAM_EATER_EFFECT") and not foe.status & policies.SLP_MASK:
        return 0, 0
    physical = move.type < rules.types["FIRE"]
    critical = bool(caps & ALWAYS_CRIT and unmodified)
    if critical:
        attack, defense = (unmodified[0], unmodified[2]) if physical else (unmodified[1], unmodified[3])
    else:
        attack, defense = (mon.attack, foe.defense) if physical else (mon.special, foe.special)
        defense *= 2 if (foe.reflect if physical else foe.light_screen) else 1
    defense = min(defense, 999)
    if caps & (DOUBLE_ATTACK if physical else DOUBLE_SPECIAL):
        attack = min(2 * attack, 1023)
    if attack > 255 or defense > 255:
        attack, defense = attack // 4, defense // 4
    attack, defense = max(1, attack), max(1, defense)
    if move.effect == e("EXPLODE_EFFECT"):
        defense = max(1, defense // 2)
    level = mon.level * (2 if critical else 1)
    damage = min(997, (2 * level // 5 + 2) * move.power * attack // defense // 50) + 2
    if move.type in mon.types:
        damage += damage // 2
    damage = int(damage * matchup)
    return (damage * 217 // 255 if damage > 1 else damage), damage


def form_caps(harness, label: str) -> int:
    """The SF_* bits of the active Pokemon at label (wBattleMon), as GetSpecialFormCaps reads them."""
    if not harness.read8(f"{label}CatchRate") & SPECIAL_FORM:
        return 0
    bank, address = harness.symbols.get("SpecialFormCaps")
    species = harness.read8(f"{label}Species")
    while entry := harness.pyboy.memory[bank, address]:
        if entry == species:
            return harness.pyboy.memory[bank, address + 1]
        address += 2
    return 0


def player_range(harness, rules: policies.Rules, move_id: int, mon: policies.Mon,
                 foe: policies.Mon) -> tuple[int, int]:
    """damage_range for the player's active Pokemon, its special form counted."""
    caps = form_caps(harness, "wBattleMon")
    unmodified = None
    if caps & ALWAYS_CRIT:
        unmodified = tuple(harness.read8(label) << 8 | harness.read8(label, 1) for label in (
            "wPlayerMonUnmodifiedAttack", "wPlayerMonUnmodifiedSpecial",
            "wEnemyMonUnmodifiedDefense", "wEnemyMonUnmodifiedSpecial"))
    return damage_range(rules, move_id, mon, foe, caps, unmodified)


def percent(damage: tuple[int, int], hp: int) -> tuple[int, int]:
    low, high = (round(100 * value / max(1, hp)) for value in damage)
    return low, high


def from_score(rules: policies.Rules, move_id: int, score: int) -> tuple[int, int]:
    """About what a hit does, from the bots' score in a battle log made before 2026-12-24."""
    move, e = rules.moves[move_id], rules.effect
    if move.effect == e("OHKO_EFFECT"):
        return 100, 100  # its score was always 0
    high = score * 100 / max(1, move.accuracy)
    if move.effect == e("EXPLODE_EFFECT"):
        high *= 8  # the score's quarter, and the Defense it did not halve
    elif move.effect in (e("CHARGE_EFFECT"), e("FLY_EFFECT"), e("HYPER_BEAM_EFFECT")):
        high *= 2
    elif move.effect in (e("ATTACK_TWICE_EFFECT"), e("TWINEEDLE_EFFECT")):
        high /= 2
    elif move.effect in (e("TWO_TO_FIVE_ATTACKS_EFFECT"), e("EFFECT_1E")):
        high /= 3
    fixed = move.effect in (e("SPECIAL_DAMAGE_EFFECT"), e("SUPER_FANG_EFFECT"))
    return round(high if fixed else high * 217 / 255), round(high)
