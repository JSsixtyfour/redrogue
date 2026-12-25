"""Blind review of the trainer AI's choices in a battle log. See README.md.

    ai_review.py next DIR                 show the next turns from the AI's side, without its choice
    ai_review.py pick DIR ID CHOICE WHY   lock in what it should have done
    ai_review.py report DIR               compare the locked picks with the AI's, in review.md

DIR holds the battles.jsonl of battle_log.py. A packet shows only what the AI may fairly know: its own
team, what is visible about the player's active Pokemon, and the moves that Pokemon has shown.
"""
from __future__ import annotations

import argparse
import json
import sys
from collections import Counter
from functools import cache
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import hit_damage  # noqa: E402

SWITCH_TIER = 2  # AIShouldSwitch (ai_switching.asm): lower tiers never choose to switch


def load(directory: Path, name: str) -> list[dict]:
    path = directory / name
    return [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines()] if path.exists() else []


def options(battle: dict, turn: dict) -> list[str]:
    """What the AI could do: its usable moves, then the switches its tier allows."""
    barred = {item["move"] for item in turn.get("ai_scores", []) if item["score"] is None}
    found = [move["move"] for move in turn["foe"]["moves"] if move["pp"] and move["move"] not in barred]
    if battle["trainer"] and battle["tier"] >= SWITCH_TIER:
        found += [f"switch to {mon['species']}" for slot, (mon, now) in
                  enumerate(zip(battle["enemy_party"], turn["foe_party"])) if now["hp"] and slot != turn["foe_slot"]]
    return found


def reviewable(battles: list[dict], tier: int):
    """(id, battle, turn index) for every turn on which the AI had a choice."""
    for number, battle in enumerate(battles, 1):
        if battle.get("tier") is None or battle["tier"] < tier:
            continue
        for index, turn in enumerate(battle["turns"]):
            choices = options(battle, turn)
            if turn.get("ai_did") in choices and len(choices) > 1:
                yield f"{number}.{index + 1}", battle, index


def shown_moves(battle: dict, index: int) -> list[str]:
    """The moves the player's active Pokemon has used earlier in this battle."""
    now = battle["turns"][index]
    known = {move["move"] for move in now["you"]["moves"]}
    used = [turn.get("you_did", "").removeprefix("(locked in) ") for turn in battle["turns"][:index]
            if turn["you_slot"] == now["you_slot"]]
    return [move for move in dict.fromkeys(used) if move in known]


def describe(mon: dict) -> str:
    extra = [mon["status"], *mon["effects"], *(f"{name}{value:+d}" for name, value in mon["stages"].items())]
    extra = [word for word in extra if word]
    return (f"{mon['species']} ({'/'.join(mon['types'])}) L{mon['level']} {mon['hp']}/{mon['max_hp']} HP"
            + (f" [{', '.join(extra)}]" if extra else ""))


@cache
def move_rules():
    return hit_damage.policies.load_rules(Path(__file__).resolve().parents[2])


def hit_text(move: dict, whose: str) -> str:
    """What a hit of this move does. A log made before 2026-12-24 holds only the bots' score: about right."""
    rules = move_rules()
    number = rules.move_ids.get(move["move"])
    if number not in rules.moves:
        return f"{move['pct']}% of {whose} HP now"
    low, high = move["hit"] if "hit" in move else hit_damage.from_score(rules, number, move["pct"])
    if not high:
        return "no damage"
    note = hit_damage.note(rules, number)
    return (f"{'' if 'hit' in move else 'about '}{low}-{high}% of {whose} HP now"
            + (f" {note}" if note.startswith("a hit") else f", {note}" if note else "")
            + f", accuracy {rules.moves[number].accuracy}")


def packet(ident: str, battle: dict, index: int) -> str:
    turn = battle["turns"][index]
    you, foe = turn["you"], turn["foe"]
    faster = "you" if foe["speed"] > you["speed"] else "they" if foe["speed"] < you["speed"] else "equal"
    lines = [f"=== {ident}  {battle['opponent']}, tier {battle['tier']}, turn {index + 1}. You are this opponent."]
    if index:
        lines.append("  Last turn: " + " / ".join(battle["turns"][index - 1]["text"]))
    lines.append(f"  Your active: {describe(foe)}. Faster: {faster}.")
    lines += [f"    {move['move']} ({move['pp']} PP): {hit_text(move, 'their')}" for move in foe["moves"]]
    reserves = [f"{mon['species']} L{mon['level']} {now['hp']}/{mon['max_hp']}"
                + (f" {now['status']}" if now["status"] else "") + f" ({', '.join(mon['moves'])})"
                for slot, (mon, now) in enumerate(zip(battle["enemy_party"], turn["foe_party"]))
                if now["hp"] and slot != turn["foe_slot"]]
    lines.append("  Your reserves: " + ("; ".join(reserves) or "none"))
    lines.append(f"  Their active: {describe(you)}. They have {turn['you_alive']} left.")
    shown = shown_moves(battle, index)
    seen = [f"{move['move']} ({hit_text(move, 'your')})" for move in you["moves"] if move["move"] in shown]
    lines.append("  Moves it has shown: " + (", ".join(seen) or "none"))
    lines.append("  Choices: " + " | ".join(options(battle, turn)))
    return "\n".join(lines)


def waiting(directory: Path, tier: int) -> list[tuple]:
    """The next unreviewed turn of each battle. One per battle: a later turn gives away the earlier choice."""
    done = {item["id"] for item in load(directory, "reviews.jsonl")}
    following: dict[str, tuple] = {}
    for item in reviewable(load(directory, "battles.jsonl"), tier):
        if item[0] not in done:
            following.setdefault(item[0].split(".")[0], item)
    return list(following.values())


def show_next(args) -> int:
    total = sum(1 for _ in reviewable(load(args.directory, "battles.jsonl"), args.tier))
    print(f"{len(load(args.directory, 'reviews.jsonl'))} reviewed, {total} turns at tier {args.tier} or above.\n")
    print("\n\n".join(packet(*turn) for turn in waiting(args.directory, args.tier)[:args.count])
          or "Nothing left. Run: report")
    return 0


def pick(args) -> int:
    turn = next((turn for turn in waiting(args.directory, 0) if turn[0] == args.id), None)
    if turn is None:
        sys.exit(f"{args.id} is not the next unreviewed turn of a battle")
    choices = options(turn[1], turn[1]["turns"][turn[2]])
    if args.choice not in choices:
        sys.exit(f"{args.choice!r} is not one of {choices}")
    with (args.directory / "reviews.jsonl").open("a", encoding="utf-8") as stream:
        stream.write(json.dumps({"id": args.id, "pick": args.choice, "why": args.why}) + "\n")
    print(f"{args.id}: {args.choice} locked in.")
    return 0


def kind(choice: str, turn: dict) -> str:
    if choice.startswith("switch"):
        return "a switch"
    attack = any(move["move"] == choice and move["pct"] for move in turn["foe"]["moves"])
    return "an attack" if attack else "a move without damage"


def verdict(review: dict, turn: dict) -> str:
    """agree, tie (the AI scored both moves the same, so its random pick decided) or differ."""
    if review["pick"] == turn["ai_did"]:
        return "agree"
    scores = {item["move"]: item["score"] for item in turn.get("ai_scores", [])}
    mine, its = scores.get(review["pick"]), scores.get(turn["ai_did"])
    return "tie" if mine is not None and mine == its else "differ"


def render(battles: list[dict], reviews: list[dict]) -> str:
    turns = {ident: (battle, index) for ident, battle, index in reviewable(battles, 0)}
    tiers: dict[int, Counter] = {}
    groups: dict[tuple, list] = {}
    for review in reviews:
        battle, index = turns[review["id"]]
        turn = battle["turns"][index]
        result = verdict(review, turn)
        tiers.setdefault(battle["tier"], Counter())[result] += 1
        if result == "differ":
            groups.setdefault((kind(turn["ai_did"], turn), kind(review["pick"], turn)), []).append(
                (review, battle, index))
    lines = ["# Blind review of the AI", "",
             "A disagreement is an idea to test with matched replays, not proof that the AI was wrong.", "",
             "| Tier | Turns | Agree | Tied score | Differ |", "|---|---|---|---|---|"]
    lines += [f"| {tier} | {sum(count.values())} | {count['agree']} | {count['tie']} | {count['differ']} |"
              for tier, count in sorted(tiers.items())]
    for (its, mine), items in sorted(groups.items(), key=lambda group: -len(group[1])):
        lines += ["", f"## The AI chose {its}, the reviewer {mine}: {len(items)}"]
        for review, battle, index in items:
            turn = battle["turns"][index]
            scores = []
            for item in turn.get("ai_scores", []):
                why = ", ".join(f"{layer} {delta:+d}" for layer, delta in item["why"].items())
                shown = "barred" if item["score"] is None else item["score"]
                scores.append(f"{item['move']} {shown}" + (f" ({why})" if why else ""))
            lines += ["", f"### {review['id']}: AI {turn['ai_did']}, reviewer {review['pick']}", "",
                      f"- Reviewer: {review['why']}",
                      f"- AI scores (lower is better): {'; '.join(scores) or 'none'}"]
            if fear := turn.get("feared_hit"):
                lines.append(f"- AI feared {'at least ' if fear['at_least'] else ''}{fear['damage']} damage"
                             + (", a KO" if fear["ko"] else ""))
            if turn.get("fear"):
                lines.append(f"- Player feared: {turn['fear']}")
            lines += [f"- Player did {turn.get('you_did')}: {' / '.join(turn['text'])}",
                      f"- For the player this battle was: {battle['result']}.", "",
                      "```", packet(review["id"], battle, index), "```"]
    return "\n".join(lines) + "\n"


def report(args) -> int:
    text = render(load(args.directory, "battles.jsonl"), load(args.directory, "reviews.jsonl"))
    (args.directory / "review.md").write_text(text, encoding="utf-8")
    print(text.partition("\n## ")[0])
    print(f"Wrote {args.directory / 'review.md'}")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(required=True)
    for name, run in (("next", show_next), ("pick", pick), ("report", report)):
        sub = commands.add_parser(name)
        sub.add_argument("directory", type=Path)
        sub.set_defaults(run=run)
        if name == "next":
            sub.add_argument("--count", type=int, default=8)
            sub.add_argument("--tier", type=int, default=SWITCH_TIER, help="lowest AI tier to review")
        if name == "pick":
            for argument in ("id", "choice", "why"):
                sub.add_argument(argument)
    args = parser.parse_args(argv)
    return args.run(args)


if __name__ == "__main__":
    sys.exit(main())
