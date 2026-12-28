#!/usr/bin/env python3
"""Draw the trainer AI's decision charts as PNG images.

    python tools/ai_record/flowcharts.py --out DIR     draw every chart
    python tools/ai_record/flowcharts.py --check       only test that they are current
    python tools/ai_record/flowcharts.py --accept      after re-reading the changed code

The text is written by hand from the source, so three guards keep it honest:
  - every step names the routine it describes, and that label must exist;
  - point values, tier tables and layer lists are read from the source;
  - the AI code (comments removed) has a stored fingerprint. If the code changed,
    drawing stops and names the files. Re-read them, fix the charts, then --accept.

Needs Microsoft Edge or Chrome for the PNGs (headless). No Python packages.
"""
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import html
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
PRINT = Path(__file__).resolve().parent / "data" / "flowchart_source.json"
VERSION = "AI 9"

BATTLE = ROOT / "engine" / "battle"
TRACKED = ["engine/battle/trainer_ai.asm", "constants/ai_constants.asm",
           "engine/battle/init_battle_variables.asm"]


def strip(text):
    return "\n".join(l for l in (re.sub(r";.*$", "", x).strip() for x in text.splitlines()) if l)


def fingerprint():
    files = [ROOT / p for p in TRACKED] + sorted((BATTLE / "ai").glob("*.asm"))
    return {str(p.relative_to(ROOT)).replace("\\", "/"):
            hashlib.sha256(strip(p.read_text(encoding="utf-8")).encode()).hexdigest()[:16] for p in files}


# --- facts read from the source --------------------------------------------
class Source:
    def __init__(self):
        self.asm = {p.name: p.read_text(encoding="utf-8")
                    for p in [*BATTLE.glob("*.asm"), *(BATTLE / "ai").glob("*.asm")]}
        self.labels = set()
        for t in self.asm.values():
            top = None
            for l in t.splitlines():
                m = re.match(r"(\.?)(\w+)(:{1,2}|\s*$|\s*;)", l)
                if not m or l[0] in " \t":
                    continue
                if m[1]:
                    self.labels.add(f"{top}.{m[2]}")
                elif m[3].startswith(":"):
                    top = m[2]
                    self.labels.add(top)
        consts = {}
        for l in strip((ROOT / "constants/ai_constants.asm").read_text(encoding="utf-8")).splitlines():
            m = re.match(r"DEF (\w+)\s+EQU (.+)$", l)
            if m:
                e = m[2].replace("$", "0x")
                e = re.sub(r"%([01]+)", r"0b\1", e)
                try:
                    consts[m[1]] = eval(e, {"__builtins__": {}}, consts)
                except Exception:
                    pass
        self.k = consts

    def table(self, label, columns=9, names=None):
        for t in self.asm.values():
            m = re.search(rf"^{label}:\n(.*?)\tassert", t, re.S | re.M)
            if m:
                rows = [[x.strip() for x in l.strip()[3:].split(",")]
                        for l in strip(m[1]).splitlines() if l.startswith("db ")]
                assert all(len(r) == columns for r in rows), label
                return [[None if x == "B_NONE" else int(self.k.get(x, x)) for x in r] for r in rows]
        raise SystemExit(f"table {label} not found")

    def layers(self):
        t = strip(self.asm["ai_core.asm"].split("AITierLayers:")[1].split("assert")[0]).replace("\\\n", " ")
        rows = [set(re.findall(r"AI_\w+", l)) for l in t.splitlines() if l.startswith("dw")]
        assert len(rows) == 4
        return rows


S = Source()
K = S.k
USED = set()


def pt(name, sign="+"):
    v = K[name]
    return f'<b class="{"up" if sign == "+" else "dn"}">{"+" if sign == "+" else "&minus;"}{v}</b>'


NEVER = '<b class="dn">never</b>'


def src(*labels):
    for l in labels:
        if l not in S.labels:
            raise SystemExit(f"chart cites {l}, which is not a label in engine/battle any more")
        USED.add(l)
    return f'<div class="src">{" &middot; ".join(html.escape(l) for l in labels)}</div>'


# --- building blocks -------------------------------------------------------
def chips(tiers):
    return "".join(f'<span class="chip t{t}">T{t}</span>' for t in tiers)


def row(text, yes=None, *, cite=(), kind="stay", down="no", tiers=None, side="yes", step=False):
    box = f'<div class="box {"step" if step else "ask"}"><div>{chips(tiers) if tiers is not None else ""}{text}</div>{src(*cite) if cite else ""}</div>'
    arm = f'<div class="arm"><i>{side}</i></div><div class="box out {kind}">{yes}</div>' if yes else ""
    return f'<div class="row">{box}{arm}</div>', down


def end(text, kind="stay", cite=()):
    return f'<div class="row"><div class="box out {kind}">{text}{src(*cite) if cite else ""}</div></div>', None


def ladder(title, rows, intro=""):
    out = [f"<section><h2>{title}</h2>" + (f"<p>{intro}</p>" if intro else "")]
    for i, (h, down) in enumerate(rows):
        out.append(h)
        if i < len(rows) - 1:
            out.append(f'<div class="down"><i>{down or ""}</i></div>')
    return "".join(out) + "</section>"


def table(title, head, rows, intro="", widths=None):
    cols = "".join(f'<col style="width:{w}">' for w in widths) if widths else ""
    return (f"<section><h2>{title}</h2>" + (f"<p>{intro}</p>" if intro else "") + f"<table>{cols}<tr>"
            + "".join(f"<th>{h}</th>" for h in head) + "</tr>"
            + "".join("<tr>" + "".join(f"<td>{c}</td>" for c in r) + "</tr>" for r in rows) + "</table></section>")


def note(text):
    return f'<div class="note">{text}</div>'


CSS = """
*{box-sizing:border-box} body{margin:0;background:#fff;color:#1c2430;font:17px/1.38 'Segoe UI',Arial,sans-serif}
main{display:inline-block;padding:34px 40px 30px} header h1{margin:0;font-size:32px;line-height:1.15}
header p{margin:8px 0 0;max-width:1180px;color:#445064;font-size:18px} .cols{display:flex;gap:56px;align-items:flex-start}
section{margin-top:26px} h2{font-size:22px;margin:0 0 10px} section>p{margin:0 0 12px;max-width:900px;color:#445064}
.row{display:flex;align-items:center} .row>.box:first-child{align-self:stretch;display:flex;flex-direction:column;justify-content:center} .box{width:430px;padding:11px 14px;border-radius:8px;border:2px solid #1c2430;background:#fff}
.box.step{background:#f1f4f8;border-color:#a9b4c4} .box.out{border:0;color:#1c2430}
.out.act{background:#cfe3fb} .out.stay{background:#e6e9ee} .out.dice{background:#fde7b8} .out.bad{background:#fbd9d3} .out.good{background:#d3eed7}
.arm{width:74px;height:2px;background:#1c2430;position:relative;flex:none} .arm:after{content:'';position:absolute;right:0;top:-5px;border:6px solid transparent;border-left:10px solid #1c2430;border-right:0}
.arm i{position:absolute;top:-24px;left:0;width:60px;text-align:center;font-style:normal;font-weight:600;font-size:15px}
.down{height:32px;width:2px;background:#1c2430;margin-left:214px;position:relative} .down:after{content:'';position:absolute;bottom:0;left:-5px;border:6px solid transparent;border-top:10px solid #1c2430;border-bottom:0}
.down i{position:absolute;left:12px;top:1px;font-style:normal;font-weight:600;font-size:15px}
.src{font:12.5px/1.3 Consolas,monospace;color:#6b7788;margin-top:5px;overflow-wrap:anywhere}
.chip{display:inline-block;font-size:13px;font-weight:700;border-radius:4px;padding:1px 6px;margin:0 4px 0 0;color:#fff} .chip.t0{background:#8b97a8} .chip.t1{background:#4d86c6} .chip.t2{background:#2259a0} .chip.t3{background:#12305f}
.box .chip:last-of-type{margin-right:8px} .cols .note{max-width:790px} .cols section>p{max-width:760px}
table{border-collapse:collapse;font-size:16px;table-layout:auto} th{text-align:left;background:#1c2430;color:#fff;padding:7px 11px;font-weight:600} td{padding:7px 11px;border-bottom:1px solid #d4dae3;vertical-align:top}
td.tier{text-align:center;font-weight:700;color:#fff;border:2px solid #fff;width:92px}
b.up{color:#13713a} b.dn{color:#b0281a} ul{margin:0;padding-left:19px}
.key{display:flex;gap:18px;margin-top:14px;font-size:15px;color:#445064} .key span:before{content:'';display:inline-block;width:14px;height:14px;border-radius:3px;margin-right:6px;vertical-align:-2px;background:var(--c)}
.note{margin-top:22px;max-width:1180px;border-left:5px solid #a9b4c4;padding:4px 0 4px 14px;color:#2f3a4b}
footer{margin-top:26px;font-size:13.5px;color:#6b7788}
"""


KEY = {"act": "#cfe3fb", "stay": "#e6e9ee", "dice": "#fde7b8", "good": "#d3eed7", "bad": "#fbd9d3"}


def page(title, lead, body, key=None):
    """key: what each box colour means on this chart, {kind: words}."""
    if key:
        used = {k for k in KEY if f'box out {k}"' in body}
        assert used == set(key), (title, used)
    keys = '<div class="key">' + "".join(f'<span style="--c:{KEY[k]}">{t}</span>' for k, t in key.items()) + "</div>" if key else ""
    return (f'<!doctype html><meta charset="utf-8"><style>{CSS}</style><main><header><h1>{title}</h1><p>{lead}</p>{keys}</header>{body}'
            f'<footer>Red Rogue, {VERSION}. Drawn from the source by tools/ai_record/flowcharts.py. Small grey names are the routines.</footer></main>')


# --- the charts ------------------------------------------------------------
CHARTS = {}


def chart(name):
    def add(f):
        CHARTS[name] = f
        return f
    return add


ORDER = [("Very Easy", 2), ("Easy", 1), ("Normal", 0), ("Hard", 3), ("Very Hard", 4)]
SHADE = {None: "#c9ced6;color:#1c2430", 0: "#8b97a8", 1: "#4d86c6", 2: "#2259a0", 3: "#12305f"}


def tier_table(title, label, intro, last):
    t = S.table(label)
    head = ["Difficulty"] + [f"Round {i}" for i in range(1, 9)] + [last]
    trs = "".join(f"<tr><td>{n}</td>" + "".join(
        f'<td class="tier" style="background:{SHADE[v]}">{"random" if v is None else f"T{v}"}</td>' for v in t[i]) + "</tr>" for n, i in ORDER)
    return f"<section><h2>{title}</h2><p>{intro}</p><table><tr>{''.join(f'<th>{h}</th>' for h in head)}</tr>{trs}</table></section>"


@chart("1_which_tier")
def c1():
    ceil = [int(K[x]) for x in re.findall(r"db (AI_TIER_\w+)", strip(S.asm["ai_core.asm"].split("AITierCeiling:")[1].split("assert")[0]))]
    caps = ", ".join(f"{n} T{ceil[i]}" for n, i in ORDER)
    return page("1. How clever is this trainer?", "Every trainer battle gets one tier, T0 to T3. It decides which of the other charts apply.",
        tier_table("Start from difficulty and round", "AITierByRound", "The round's leader still counts as this round.", "Elite Four, Champion")
        + ladder("Then add", [
            row("Is it a gym leader?", "One tier higher", cite=["AIResolveTier.notGymLeader"], kind="act", down="then"),
            row("Is it a mini-boss, or Cynthia in the wild area?", "One tier higher", cite=["AIResolveTier.miniBoss"], kind="act", down="then"),
            row("Is it the final trainer of a route or gym?", "One tier higher", cite=["AIResolveTier.notFinalTrainer"], kind="act", down="then"),
            row("Is it the very last trainer (class FINAL_AI)?", "The highest tier this difficulty allows", cite=["AIResolveTier.notFinalAI"], kind="act", down="then"),
            end(f"Never above the difficulty's limit: {caps}", cite=["AITierCeiling"])])
        + tier_table("Wild-area bosses have their own table", "BossAITierByRound", "They pick moves with the AI but never switch. Other wild Pokemon always pick at random.", "After round 8"))


@chart("2_one_turn")
def c2():
    return page("2. One turn, start to finish", "The AI commits to its whole turn before your battle menu opens, so it never sees what you picked.",
        ladder("Before your menu opens", [
            row("Is it the very last trainer (class FINAL_AI)?", "Decides after you have chosen, on the board as it is then", cite=["AIPsychicClasses"]),
            row("Is its move already forced, or can it not act?<br>(asleep, frozen, recharging, mid Fly, Wrap or Thrash, Raging, held by your Wrap)", "Chooses no new move, then goes on to the switch questions", cite=["AIDecideEnemyTurn.locked"]),
            row("Choose a move", "Chart 3", cite=["AIEnemyTrainerChooseMoves"], kind="act", down="", side="see", step=True),
            row("Is it a wild Pokemon, its trainer's last one, or in the middle of a move from last turn?", "Cannot switch. Turn planned", cite=["AIDecideEnemyTurn.moveSettled", "AIActiveMonIsAce"]),
            row("Tier 2 or 3?", "Asks itself whether to switch: chart 5", tiers=[2, 3], cite=["AIDecideEnemyTurn.smartSwitch"], kind="act"),
            row("Tier 0 or 1, and one of these classes?", "Rolls for a switch, a few times per Pokemon at most:<ul><li>Juggler 25%</li><li>Cooltrainer F 25%, only below 1/5 HP</li><li>Agatha, Morty, Karen 8%</li></ul>", tiers=[0, 1], cite=["AILowTierSwitchClasses"], kind="dice"),
            end("Stays in")])
        + ladder("After you have chosen", [
            row("Did it plan a switch?", f"Switches before anyone moves. Tier 2 and 3: the switch counter goes up by {K['AI_SWITCH_STEP']} (chart 6)", cite=["AICommitEnemyTurn"], kind="act"),
            end("Uses the planned move at its place in the turn order. The switch counter goes down by 1", cite=["AICommitEnemyTurn.trainerAI"])]),
        key={"act": "acts, or go to that chart", "stay": "stays, or carries on", "dice": "random roll"})


LAYERS = [
    ("AI_REDUNDANT", "Rule out useless moves", f"{NEVER}: moves that would do nothing right now. Examples: Thunder Wave on a statused, Ground-type or Substitute target, a boost at +6, healing at full HP, a second Reflect, a one-hit KO move while slower", "AILayerRedundant"),
    ("AI_BASIC", "Don't re-status", f"{pt('AI_HEAVY', '-')} for a sleep, poison or paralysis move into a statused Pokemon", "AIMoveChoiceModification1"),
    ("AI_TYPES", "Type chart (attacks only)", f"{NEVER} if immune. From tier 1: super effective {pt('AI_NUDGE')}, resisted {pt('AI_NUDGE', '-')} if it has another useful attack (tier 1: one that is not resisted or immune). Fixed damage, Super Fang, Counter, Metronome and Mirror Move are skipped", "AIMoveChoiceModification3"),
    ("AI_SETUP", "First turn out: set up", f"{pt('AI_STRONG')} for a two-stage boost, Double Team, Minimize or Transform. Swords Dance needs a physical attack; Agility is skipped if already faster", "AIMoveChoiceModification2"),
    ("AI_SMART", "Move by move sense", "Chart 4, left side", "AILayerSmart"),
    ("AI_DAMAGE", "How much would it hurt?", "Chart 4, right side", "AILayerDamage"),
    ("AI_THREAT", "Am I about to be KO'd?", "Chart 4, right side", "AILayerThreat"),
    ("AI_PLAN", "Follow a battle plan", "Chart 8", "AILayerPlan"),
    ("AI_RISKY", "Losing? Gamble", "Chart 4, right side", "AILayerRisky")]


@chart("3_choosing_a_move")
def c3():
    tiers = S.layers()
    rows = [row("Every usable move starts level", None, step=True, down="", cite=["AIEnemyTrainerChooseMoves"])]
    for const, name, what, cite in LAYERS:
        rows.append(row(f"<b>{name}</b>", what, tiers=[t for t in range(4) if const in tiers[t]], cite=[cite], step=True, side="", down=""))
    t23 = [2, 3]
    rest = [
        row("<b>Personality</b>", f"Ordinary trainers only. Half have none; the rest are Offense, Control or Defensive for the battle. On each decision a coin flip may give {pt('AI_NUDGE')} to moves they like", tiers=range(4), cite=["AIRunPersonality"], step=True, side="", kind="dice", down=""),
        row("<b>Explosion and Self-Destruct</b>", "Ruled out unless chart 7 allows them", tiers=[1, 2, 3], cite=["AIExplosionTradeVeto"], step=True, side="", kind="bad", down=""),
        row("<b>A sure KO beats everything</b>", "If a move is a reliable KO, every other move ranks below it", tiers=t23, cite=["AIReliableKOWins"], step=True, side="", kind="good", down=""),
        row("<b>No slow setup in danger</b>", "If you could KO it this turn and it has no Substitute: Attack, Special and Speed boosts, Speed drops, Conversion and Transform lose any bonus. Attack boosts, Focus Energy and exposed charges yield to an immediate hit", tiers=t23, cite=["AIDangerSetupYields"], step=True, side="", kind="bad", down=""),
        row("<b>No thawing a frozen target</b>", "If you are frozen with no Substitute, Fire moves that can burn go last, unless one is a sure KO or no other usable attack (Counter does not count) takes 1/8 of your current HP", tiers=t23, cite=["AIThawingMoveYields"], step=True, side="", kind="bad", down=""),
        row("<b>Counter only where it can work</b>", "If nothing you have shown or are guessed to have can be countered, Counter ranks one behind its best other move, unless that is useless too. If you are locked into Thrash, Razor Wind or Skull Bash, move first and it survives the hit, Counter ranks one ahead, unless it has a KO or an attack that takes more", tiers=t23, cite=["AICounterRule"], step=True, side="", kind="act", down=""),
        row("<b>Pick the best score</b>", "Exact ties are drawn at random. One point behind is never picked" if K["AI_NEAR_TIE"] == 0 else "CHECK: AI_NEAR_TIE is no longer 0", tiers=range(4), cite=["AIEnemyTrainerChooseMoves.filterMinimalEntries"], step=True, side="", kind="act")]
    if K["AI_NEAR_TIE"] != 0:
        raise SystemExit("AI_NEAR_TIE changed: rewrite chart 3's last step")
    return page("3. Choosing a move", f"Each step adds or takes away points from each of its four moves; more is better. A tier skips the steps that do not carry its badge. "
        f"(In the code a move starts at {K['AI_SCORE_BASE']} and a favoured move's number goes <i>down</i>.)",
        '<div class="cols">' + ladder("Score the four moves", rows) + ladder("Then the final rules", rest) + "</div>"
        + note("The themed Gambler (class GAMBLER outside a Money Match) uses his own scoring instead of personality and the Explosion rule: one-hit KO moves when fast enough, otherwise speed, traps and sleep.<br>\"Never\" means last place: if all four moves are ruled out, it still has to use one of them."))


@chart("4_points")
def c4():
    N, G, V, P, H, R = (pt(x) for x in ("AI_NUDGE", "AI_STRONG", "AI_VERY_STRONG", "AI_PARALYZE_FLIP", "AI_HEAVY", "AI_KILL"))
    n, g, v, h = (pt(x, "-") for x in ("AI_NUDGE", "AI_STRONG", "AI_VERY_STRONG", "AI_HEAVY"))
    smart = [
        ["Thunder Wave, Stun Spore, Glare", f"You are confused {G}<br>Else you are below 1/4 HP {n}<br>Else it makes the AI move first {P}"],
        ["Sleep moves", f"It also has Dream Eater {G}"],
        ["Dream Eater", f"You are asleep {V}"],
        ["Toxic", f"{G}; below half HP {N}; below 1/4 HP nothing"],
        ["Poison Powder, Poison Gas", f"{N}; below 1/4 HP nothing"],
        ["Confusion moves", f"You are paralyzed {G}; else you are below half HP {n}"],
        ["Recover, Softboiled, Rest", f"Recover or Softboiled, when it is faster and out-heals your best hit {G}<br>Otherwise: below 1/4 HP {G}; 1/4 to 1/2 nothing; above half {g}<br>Rest with a status, below half {G}"],
        ["Reflect, Light Screen", f"Counts how many more actions the screen buys: two or more {G}, one {N}, none 0, fewer {g}"],
        ["Haze", f"Compares what both sides lose: {G}, {N}, 0 or {g}. {V} if it takes a boosted KO away from you"],
        ["Agility / Speed drops", f"Makes the AI move first {G}; it already does {n}"],
        ["Double Team, Minimize", f"{n}; {G} if you are stalled*"],
        ["Substitute", f"Below half HP {h}"],
        ["Wrap and similar", f"You are taking poison, burn or seed damage {G}; you hold it in your own Wrap {n}"],
        ["Fly, Dig", f"{n}; {N} if you are stalled*"],
        ["Solar Beam and other charge moves", f"{g}; 0 if you are stalled*"],
        ["Explosion, Self-Destruct", f"Into a Substitute {h}; at full HP {v}; below 1/4 HP {G}"],
        ["Hyper Beam", f"Cannot KO {n}"],
        ["Super Fang", f"You are below half HP {g}"],
        ["Absorb, Mega Drain, Leech Life", f"It is hurt {N}"],
        ["Recoil moves", f"{n}; {h} if the recoil would KO it without KOing you"],
        ["Side effects", f"30% paralysis {G}, 10% paralysis {N}, one more if it makes the AI move first<br>10% freeze {G}. Burn {N}, or {G} if you attack physically<br>Poison, confusion or stat drop {N}<br>Flinch, only when moving first: 10% {N}, 30% {G}, one more if you are paralyzed<br>Nothing when the hit would KO anyway"],
        ["Any status move", f"Straight after another status move {g} (not healing or Substitute)<br>Accuracy under 75% {n}, under 60% {g}"],
        ["Same move again and again", f"4 times {n}, 5 times {g}, 6 or more {v}"]]
    dmg = [
        ["Reliable KO, and it moves first", pt("AI_KILL_FIRST")],
        ["Reliable KO", R],
        ["KO that needs luck (accuracy, high roll, many hits)", pt("AI_KILL_POSSIBLE")],
        ["Two-turn move that would KO", G],
        ["Takes half or more of your remaining HP", G],
        ["Takes a quarter or more", N],
        ["Quick Attack that is no KO", f"{N} on top"],
        ["The attack with the best expected damage", f"{N} on top. If it has {K['AI_SCARCE_PP']} PP or less, an attack that KOs in as many hits gets it"]]
    threat = [
        ["Boosts, screens, Focus Energy, Substitute", h],
        ["Healing that would not save it", h],
        ["Quick Attack that could KO, when it is slower", G],
        ["Sleep, when it moves first", G],
        ["Paralysis, when it moves first and has no attack worth 40% of your HP", G],
        ["One-hit KO move, when it is slower", f"{N}, but step 1 has already ruled it out"]]
    risky = [
        ["One-hit KO move", G],
        ["Attack that usually lands under half its damage (accuracy)", N],
        ["High critical-hit move", N],
        ["Metronome, if no other move looks good", N]]
    left = table(f"Move by move sense {chips([2, 3])}", ["Move", "Points"], smart, widths=["250px", "560px"]) + src("AILayerSmart", "AISmartCrossCutting") + note("* Stalled: you are asleep, frozen, poisoned or burned, or busy holding it in Wrap." + src("AIPlayerIsStalled"))
    right = (table(f"How much would it hurt? {chips([2, 3])}", ["An attack that...", "Points"], dmg, "Damage is worked out against your real stats and type.", ["430px", "300px"]) + src("AILayerDamage")
             + note(f"The first-turn setup bonus (chart 3) is taken back when the boost costs a turn it cannot afford: it does not shorten the KO, and your best hit would finish the user first. The same check blocks boosts from chart 8. {src('AISetupGate', 'AISetupWithheld')}")
             + table(f"About to be KO'd {chips([3])}", ["Only if you could KO it this turn", "Points"], threat, widths=["430px", "300px"]) + src("AILayerThreat")
             + table(f"Losing? Gamble {chips([3])}", ["Only if you could KO it and it has no sure KO first", "Points"], risky, widths=["430px", "300px"]) + src("AILayerRisky"))
    return page("4. The points in detail", "\"You\" is your active Pokemon. Points from every row that applies are added up.", f'<div class="cols"><div>{left}</div><div>{right}</div></div>')


@chart("5_switch_or_stay")
def c5():
    go = "Wants to switch: chart 6"
    a = ladder("A. Every turn", [
        row("Better reserve available? Frozen can switch immediately. With 2+ sleep turns left the reserve must also survive entry.", go, kind="act", cite=["AIShouldSwitch.badlyStatused", "AIShouldSwitch.frozen"]),
        row("Could your best hit KO it this turn?<br>(never while you are asleep, frozen or recharging)", "Go to B", cite=["AIPlayerWouldKO"]),
        row("Did it just come in for a fainted Pokemon, would two of your hits KO it, and does it lose that race?<br>Or are you asleep or recharging, would your next hit KO it, and can it not KO you first with this hit (or the next too, if faster)?<br>(never while you are frozen)", "Leaves at once if a better reserve survives your hit and B4 does not say stay. If not, carries on below", kind="act", cite=["AILookAheadWantsOut"]),
        row("Out of PP, only Struggle left?", "Stays if Struggle is a sure KO. Wants to switch if a better reserve survives. If not, carries on below", kind="act", cite=["AIShouldSwitch.noLookAhead"]),
        row("Held in your Wrap and slower?", "Stays if it has a sure KO. Otherwise wants to switch", kind="act", cite=["AIShouldSwitch.trappedAndSlower"]),
        row("Toxic has built up (2 turns, 1 if also seeded), or its accuracy was lowered, and it has no sure KO?", "Wants to switch if a reserve survives the hit and can hit back. If not, carries on below", kind="act", cite=["AIPushOutTerms"]),
        row("Can none of its usable moves deal damage?<br>(not while you take poison, burn or seed damage, or if it picked a status move that will land)", "Wants to switch if a reserve survives the hit and can hit back. If not, carries on below", kind="act", cite=["AIActiveCanDoNothing"]),
        row("Does it have a super effective attack?<br>(status moves, fixed damage, Counter and one-hit KO moves do not count; Dream Eater only while you sleep)", "Stays", cite=["AIHasSuperEffectiveMove"]),
        row("Has it raised any of its stats?", "Stays, to keep the boost", cite=["AIShouldSwitch.statLoop"]),
        row("Would none of its usable moves take 1/8 of your current HP?<br>(same exceptions as the \"deal damage\" question above)", "Wants to switch if a reserve survives the hit and can hit back. If not, carries on below", kind="act", cite=["AIWalledSwitchTarget"]),
        row("Tier 2?", "Stays", tiers=[2]),
        row("Are you asleep, frozen or recharging?", "Stays", tiers=[3], cite=["AIShouldSwitch.statLoop"]),
        row("Is a reserve immune to everything you are believed to have, and left with over half its HP?", go, kind="act", tiers=[3], cite=["AIFreeSwitchInTarget"]),
        row("Does your first type hit it super effectively?", "75% roll. If it passes and a better reserve survives your hit: wants to switch", kind="dice", tiers=[3], cite=["AIBadMatchupRoll"]),
        end("Stays")])
    b = ladder("B. You could KO it this turn", [
        row("1. Does its chosen move KO first, for sure?<br>(Fly and Dig count when it is faster and nothing that could KO it can hit it while it hides)", "Stays and takes the KO", kind="good", cite=["AIEnemyHasReliableFirstKO"]),
        row(f"2. Is one of its {K['AI_SENDOUT_FALLBACKS'] + 1} best-matched reserves better off, and does it survive your hit?", "Stays, unless it is held in your Wrap and slower: then it switches anyway", side="no", down="yes", cite=["AIReplacementIsBetterAndSurvives"]),
        row("3. Pick again which reserve goes in, by what it can do after taking the hit (chart 6)", None, tiers=[3], step=True, down="", cite=["AIRankVoluntaryTarget"]),
        row("4. Is it below 1/4 HP, or would the reserve lose half its HP or more?", "Stays and falls: the next one then comes in without taking a hit", cite=["AISacrificeBeatsSwitch"]),
        end(go, "act")])
    return page(f"5. Switch or stay {chips([2, 3])}", "Asked top to bottom until something decides. A switch takes your hit on the way in, so most answers are \"stay\".",
        f'<div class="cols">{a}{b}</div>' + note("\"Could KO\" uses the moves it believes you have (chart 9) at full damage, or only the locked move while you are locked into one. \"Better\" means a lower matchup score than its own (chart 6). Every \"wants to switch\" still has to pass the last check in chart 6."),
        key={"act": "wants to switch", "stay": "stays, or go to B", "dice": "random roll", "good": "takes the KO"})


@chart("6_who_comes_in")
def c6():
    if K["AI_SWITCH_COUNT_MAX"] != 6 or K["AI_SWITCH_STEP"] != 2:
        raise SystemExit("switch counter constants changed: rewrite chart 6")
    gate = ladder(f"A chosen switch: last check {chips([2, 3])}", [
        row("Is every better reserve asleep or frozen?", "Stays in. Otherwise those are passed over for the next best", cite=["AISwitchGate"]),
        row("How many switches are still counted?", "<b>None</b>: switches<br><b>One</b>: 1 in 2<br><b>Two</b>: 1 in 4<br><b>Three</b>: stays", kind="dice", side="", down="", cite=["AISwitchGate.roll"]),
        end("Each turn in battle wins back half a switch; a half still counts in full. A free replacement after a KO clears the count", cite=["AISelectSendOut.faintReplacement"])])
    who = ladder("Which one goes in", [
        row("Start of the battle?", "The first one in party order. It has not seen your team", cite=["AISelectSendOut.findFirstLiving"], kind="act"),
        row("A chosen switch?", "The one ranked before your menu. Tier 2: lowest matchup score that survives your hit. Tier 3: best group, then score", cite=["AISelectSendOut.notLead"], kind="act"),
        row("After a KO, tier 0 or 1?", "The lowest matchup score", tiers=[0, 1], cite=["AIRankSendOutCandidates"], kind="act"),
        end("After a KO, tier 2 or 3: the best group (right), then matchup score, then damage", "act", cite=["AIRankPostKOSendOut"])])
    score = table("Matchup score (lower is better)", ["What", "Adds"], [
        ["Your worst believed attack type on it<br>(only the locked move while you are locked into one)", "0 immune, 5, 10 resisted, 20 neutral, 40, 80 super effective"],
        ["Its HP", "below 1/4: 15, below half: 5"],
        ["Its status", "frozen 40; asleep, paralyzed or burned 25; poisoned 10"],
        ["No attack with PP left", "ranked last"]], widths=["290px", "420px"]) + src("AIScoreSendOutMon")
    tiers = table(f"Groups, best first {chips([2, 3])}", ["Group", "Means"], [
        ["1", "Has a sure KO and gets to use it"], ["2", "Survives your best hit comfortably and can hit back"],
        ["3", "Survives it, but only just, and can hit back"], ["4", "Would fall, but attacks first"],
        ["5", "Can attack, but would fall before it does"], ["6", "Asleep, frozen, or nothing useful to do"]],
        "A reserve chosen for a switch must take your hit on the way in first, so it needs more HP for the same group. For those, exact ties are drawn at random.", ["90px", "620px"]) + src("AIPostKOReply")
    return page("6. Who comes in, and the switch counter", "The counter stops back-and-forth switching: each switch makes the next one less likely.",
        f'<div class="cols"><div>{gate}{who}</div><div>{score}{tiers}</div></div>',
        key={"act": "goes in", "stay": "stays, or a note", "dice": "random roll"})


@chart("7_explosion")
def c7():
    return page("7. Explosion and Self-Destruct", "This only decides whether the move is allowed. An allowed one still has to win on points (charts 3 and 4).",
        ladder("May it blow up?", [
            row("Tier 0, or the themed Gambler?", "No rule: allowed", kind="good", tiers=[0], cite=["AIExplosionVetoMask"]),
            row("Are you behind a Substitute?", "Ruled out", kind="bad", cite=["AIExplosionWorthIt"]),
            row("Is it the trainer's last Pokemon, or a wild area's boss?", "Only with a sure KO on your last Pokemon. Otherwise ruled out, because the trainer would lose", kind="bad", cite=["AIEnemyOnLastMon"]),
            row("Tier 1?", "Allowed at half HP or less, otherwise ruled out", tiers=[1], cite=["AIExplosionWorthIt.notOurLast"]),
            row("Is it below 1/4 HP?", "Allowed", kind="good", tiers=[2, 3]),
            row("Could you KO it this turn?", "Allowed", kind="good", tiers=[2, 3], cite=["AIPlayerWouldKO"]),
            row("Is it a sure KO on your last Pokemon?", "Allowed", kind="good", tiers=[2, 3], cite=["AIPlayerOnLastMon"]),
            end("Ruled out", "bad", cite=["AIExplosionTradeVeto"])]),
        key={"good": "allowed", "stay": "depends on HP", "bad": "ruled out"})


@chart("8_battle_plans")
def c8():
    t = S.asm["ai_plans.asm"]
    f = {m[1]: int(m[2]) for m in re.finditer(r"^DEF AI_FITNESS_(\w+)\s+EQU (\d+)", t, re.M)}
    assert len(re.findall(r"^\tai_plan ", t, re.M)) == 15, "plan table changed: rewrite chart 8"
    p3 = pt("AI_VERY_STRONG")
    safe = "you could not KO it this turn"
    rows = [
        ["Sleep first", "Sleep move", "You have no status and no Substitute", f"{f['SLEEP_LEAD']}, +{f['SLEEP_FASTER']} if faster", f"Sleep {p3}"],
        ["Special boosts and healing", "Special boost, heal", f"Special below +6, {safe}", f["AMNESIA_REST"], f"Boost {p3} up to +4; below half HP, heal {p3}"],
        ["Boost behind a Substitute", "Substitute, any boost", "Half HP or more, and a Substitute would survive your best hit", f"{f['SUB_SETUP']}, +{f['SUB_FASTER']} if faster", f"Substitute {p3}, then boost {p3}"],
        ["Stall behind a Substitute", "Substitute, heal or poison", "As above", f"{f['SUB_STALL']}, +{f['SUB_FASTER']} if faster", f"Substitute {p3}, then poison or heal {p3}"],
        ["Poison and outlast", "Poison, heal", f"You have no status and no Substitute, {safe}", f["TOXIC_STALL"], f"Poison {p3}; then heal {p3}*"],
        ["Go out with a bang", "Explosion or Self-Destruct", "No Substitute, and it is below 1/4 HP or you could KO it", f["BOMB_TRADE"], f"Explode {p3} (chart 7 still applies)"],
        ["Special boosts", "Special boost", f"Special below +6, {safe}", f["AMNESIA"], f"Boost {p3} up to +4"],
        ["Paralyze and outlast", "Paralysis, heal", f"You have no status and no Substitute, {safe}", f["CHANSEY_STALL"], f"Paralyze {p3}; then heal {p3}*"],
        ["Outspeed, then trap", "Wrap type, Speed boost", f"Half HP or more, {safe}", f"{f['AGILITY_WRAP']}, +{f['AGILITY_SLOW']} if slower, +{f['TRAP_CHIP_BONUS']} if you take poison, burn or seed damage", f"Speed {p3} until faster (2 tries per target), then trap {p3}"],
        ["Paralyze, then sweep", "Paralysis, any attack", "You have no status and no Substitute", f"{f['PARA_SWEEP']}, +{f['PARA_FASTER']} if it makes the AI move first", f"Paralyze {p3}"],
        ["Trap", "Wrap type", "Faster, 1/4 HP or more", f"{f['WRAP_LOCK']}, +{f['TRAP_CHIP_BONUS']} as above", f"Trap {p3}"],
        ["Attack boosts", "Attack boost", f"Attack below +6, {safe}", f["SWORDS_DANCE"], f"Boost {p3} up to +4"],
        ["Hail Mary", "One-hit KO move", "You could KO it, and it is at least as fast", f["OHKO_FISH"], f"One-hit KO move {pt('AI_STRONG')}"],
        ["Just fight", "Anything", "Always", f["FALLBACK"], "No push"]]
    rules = ladder("Each turn", [
        row(f"Rate every plan its moves allow. The plan already running gets +{K['AI_PLAN_INCUMBENCY']}, so it does not flip back and forth", None, step=True, down="", cite=["AIPlanSelect"]),
        row("Follow the highest. A plan rated 0 cannot run", None, step=True, down="", cite=["AIPlanSelectAndExecute"]),
        row("Does it have a sure KO?", "No push: it takes the KO", kind="good", cite=["AILayerPlan"]),
        row("Is the push a boost it cannot afford?", "No push (the setup check from chart 4)", cite=["AIPlanSlotBoostWithheld"]),
        end("The plan's move gets its points", "act")])
    return page(f"8. Battle plans {chips([3])}", "Tier 3 only. A plan never overrules the points; it just leans on them.",
        table("The plans", ["Plan", "Needs these moves", "And", "Rating", "Pushes"], rows, widths=["190px", "190px", "330px", "270px", "300px"])
        + note("* Once you are poisoned or burned (or paralyzed, for the second plan), the outlast plans push healing while it is below half HP and you could not KO it. Above half HP they do not run.") + rules)


@chart("9_what_it_knows")
def c9():
    return page("9. What it thinks your moves are", "It always sees your Pokemon's species, type, HP and status, like you can see its. Moves it has to learn or guess.",
        ladder("For each of your four move slots", [
            row("Is it the very last trainer (class FINAL_AI), or has your Pokemon used Transform?", "Knows the real move", kind="act", cite=["AIPlayerMovesAreKnown"]),
            row("Has this Pokemon used that move in this battle?", "Knows the real move", kind="act", cite=["AIGetPlayerMoveN.realMove"]),
            row("Is the slot empty?", "Knows it is empty", cite=["AIGetPlayerMoveN.guess"]),
            row("Does your Pokemon have a type with no attack shown yet?", "Assumes the strongest attack of that type the species can have at this level, or by TM (table below)", kind="dice", cite=["AIGuessLearnset"]),
            row("Is it the next unseen slot, and has the species learned a high critical-hit move by this level?", "Assumes that move", kind="dice", cite=["AIGetPlayerMoveN.noTypeGuess"]),
            end("Assumes nothing", cite=["AIGetPlayerMoveN.unknown"])])
        + table("Which TMs it considers", ["Your badges", "TM classes"], [
            [f"0 to {K['AI_GUESS_ULTRA_BADGES'] - 1}", "Poke Ball and Great Ball TMs"], [f"{K['AI_GUESS_ULTRA_BADGES']}", "also Ultra Ball TMs"], [f"{K['AI_GUESS_MASTER_BADGES']} or more", "also Master Ball TMs"]],
            "It never looks at the TMs you own.", ["160px", "330px"])
        + note("Locked into an attack (second turn of Dig, Fly or another charging move, Thrash, Petal Dance, Rage)? Then that attack is your only threat for \"could you KO it?\", switching and send-outs, and a Swift or Quick Attack it knows of does not stop its own sure KO this turn. Burn and screen choices still use all four slots." + src("AIGetPlayerThreatMoveN"))
        + note("Guesses only feed damage questions such as \"could you KO it?\" and whether Counter could work at all. They are never used to copy a specific move."),
        key={"act": "knows", "dice": "assumes", "stay": "nothing there"})


# --- rendering -------------------------------------------------------------
def browser():
    for p in (r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe", r"C:\Program Files\Microsoft\Edge\Application\msedge.exe",
              r"C:\Program Files\Google\Chrome\Application\chrome.exe"):
        if os.path.exists(p):
            return p
    p = shutil.which("microsoft-edge") or shutil.which("google-chrome") or shutil.which("chromium")
    if not p:
        raise SystemExit("no Edge or Chrome found")
    return p


def render(name, doc, out, exe, tmp):
    src_file = Path(tmp) / f"{name}.html"
    probe = "<script>addEventListener('load',()=>{const r=document.querySelector('main').getBoundingClientRect();document.title='SIZE '+Math.ceil(r.width)+' '+Math.ceil(r.height)})</script>"
    src_file.write_text(doc + probe, encoding="utf-8")
    base = [exe, "--headless=new", "--disable-gpu", "--no-first-run", f"--user-data-dir={Path(tmp) / ('profile_' + name)}", "--hide-scrollbars"]
    dom = subprocess.run([*base, "--window-size=2400,1200", "--dump-dom", src_file.as_uri()], capture_output=True, timeout=60).stdout.decode("utf-8", "replace")
    m = re.search(r"SIZE (\d+) (\d+)", dom)
    if not m:
        raise SystemExit(f"{name}: could not measure the page")
    w, h = int(m[1]), int(m[2])
    png = out / f"{name}.png"
    subprocess.run([*base, f"--window-size={w},{h}", "--force-device-scale-factor=1.5", f"--screenshot={png}", src_file.as_uri()], capture_output=True, timeout=60, check=True)
    print(f"{png.name}: {w}x{h}")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--out", type=Path)
    ap.add_argument("--only", help="part of a chart name")
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--accept", action="store_true")
    a = ap.parse_args()
    now = fingerprint()
    docs = {n: f() for n, f in CHARTS.items()}  # also tests every cited label
    if a.accept:
        PRINT.parent.mkdir(exist_ok=True)
        PRINT.write_text(json.dumps({"version": VERSION, "files": now}, indent=1) + "\n", encoding="utf-8", newline="\n")
        print(f"accepted: {len(now)} files as {VERSION}")
        return 0
    old = json.loads(PRINT.read_text(encoding="utf-8"))["files"] if PRINT.exists() else {}
    changed = sorted(f for f in {*now, *old} if now.get(f) != old.get(f))
    if changed:
        print("AI code changed since the charts were last checked. Re-read these, fix the charts, then --accept:")
        print("\n".join("  " + f for f in changed))
        return 1
    print(f"charts match the source ({len(USED)} routines cited)")
    if a.check:
        return 0
    if not a.out:
        ap.error("--out is needed to draw")
    a.out.mkdir(parents=True, exist_ok=True)
    exe = browser()
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmp:
        jobs = [(n, d) for n, d in docs.items() if not a.only or a.only in n]
        with ThreadPoolExecutor(4) as pool:
            list(pool.map(lambda j: render(*j, a.out, exe, tmp), jobs))
    return 0


if __name__ == "__main__":
    sys.exit(main())
