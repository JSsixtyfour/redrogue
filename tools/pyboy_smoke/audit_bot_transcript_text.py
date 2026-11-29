#!/usr/bin/env python3
"""Lint the text a plain bot run actually shows. REPORT ONLY.

The strong bot plays NEW GAME seeds with a Transcript on the message box
(text_transcript.py), and every box it showed is checked for the faults a
player notices and a source scan cannot see, because they come from what the
game assembled at run time:

  punctuation  a box that ends without end punctuation
  article      "A" before a name starting with a vowel ("A ODDISH")
  doubled      a doubled word ("the the")
  same-intro   two people on one map opening with the same line
  prize-order  a prize line printed before that battle's "defeated ..." line

A finding is a line to read, not a proven bug. The exit status is 0 with or
without findings; 1 means the lint itself did not work (no text was captured,
or a run crashed).

Usage:
    python3 tools/pyboy_smoke/audit_bot_transcript_text.py [--seeds 1-6]
        [--frames 200000] [--report PATH]
"""
from __future__ import annotations

import argparse
import re
import sys
from dataclasses import dataclass
from pathlib import Path

import autoplay
from text_transcript import Transcript

# What a finished box may end with.
END_MARKS = tuple(".!?…:'\"”’)-♂♀")
VOWEL_NAME = re.compile(r"\b[Aa] (?=[AEIOU][A-Z]{2,})")
DOUBLED = re.compile(r"\b([A-Za-zé']{2,}) \1(?![\w'])", re.IGNORECASE)
DOUBLED_ON_PURPOSE = {"ha", "he", "ho", "heh", "hee", "no", "yes", "hey", "now", "bye", "very"}
DEFEATED = re.compile(r"\bdefeated .+!")
PRIZE = re.compile(r"^(Received |It came with |Sent to |\S+ received )")


@dataclass
class Box:
    map: str
    text: str = ""
    talk: int = 0  # which conversation or battle printed it
    speaker: int | None = None  # the sprite slot talked to, None otherwise
    battle: int = 0  # 0 outside a battle's text
    first: bool = False  # the conversation's first box
    seed: int = 0


@dataclass
class Finding:
    rule: str
    map: str
    text: str
    seed: int = 0


def check_line(text: str) -> list[str]:
    """The rules one box's text breaks on its own."""
    rules = []
    if text and not text.endswith(END_MARKS):
        rules.append("punctuation")
    if VOWEL_NAME.search(text):
        rules.append("article")
    if any(match.group(1).lower() not in DOUBLED_ON_PURPOSE for match in DOUBLED.finditer(text)):
        rules.append("doubled")
    return rules


def check(boxes: list[Box]) -> list[Finding]:
    findings = [Finding(rule, box.map, box.text, box.seed) for box in boxes for rule in check_line(box.text)]
    # Two speakers, one opening line, on one map.
    intros: dict[tuple[int, str, str], int] = {}
    for box in boxes:
        if box.first and box.speaker is not None:
            key = (box.seed, box.map, box.text)
            if intros.setdefault(key, box.speaker) != box.speaker:
                findings.append(Finding("same-intro", box.map, box.text, box.seed))
    # A prize line, then the victory it was the prize for.
    prizes: dict[tuple[int, int], list[Box]] = {}
    for box in boxes:
        if not box.battle:
            continue
        key = (box.seed, box.battle)
        if PRIZE.search(box.text):
            prizes.setdefault(key, []).append(box)
        elif DEFEATED.search(box.text):
            findings += [Finding("prize-order", b.map, f"{b.text}  (then: {box.text})", b.seed)
                         for b in prizes.pop(key, [])]
    return findings


class Collector:
    """The boxes of one run, with where and who."""

    def __init__(self, seed: int = 0):
        self.seed = seed
        self.boxes: list[Box] = []
        self.transcript = Transcript(on_line=self.on_line)
        self.current = Box(map="(intro)", seed=seed)  # until the first conversation
        self.open = 0  # entries of the transcript already boxed
        self.talk = self.battle = 0

    def start(self, map_name: str, speaker: int | None = None, battle: bool = False) -> None:
        """A conversation or a battle begins: its text never merges with what
        came before."""
        self.talk += 1
        if battle:
            self.battle += 1
        self.current = Box(map=map_name, talk=self.talk, speaker=speaker,
                           battle=self.battle if battle else 0, first=True, seed=self.seed)
        self.transcript.clear()
        self.open = 0

    def on_line(self, line: str) -> None:
        if len(self.transcript.entries) > self.open:
            self.open = len(self.transcript.entries)
            first = self.current.first and self.open == 1
            self.boxes.append(Box(**{**vars(self.current), "first": first}))
        self.boxes[-1].text = line


def collect(seed: int, frames: int) -> tuple[list[Box], str]:
    """One NEW GAME run of the strong bot; (boxes, traceback or "")."""
    collector = Collector(seed)
    plain = autoplay.AutoplayAgent

    class Listening(plain):
        def __init__(self, harness, **options):
            super().__init__(harness, **options)
            collector.transcript.install(harness)
            harness.register_hook("DisplayTextID", self.on_talk)
            harness.register_hook("InitBattle", lambda _c: collector.start(
                self.map_name(harness.read8("hCurMap")), battle=True))

        def on_talk(self, _context) -> None:
            text = self.h.read8("hTextID")
            sprite = self.sprites().get(text)
            if sprite is not None and sprite["picture"] == self.sprite_poke_ball:
                sprite = None  # item balls share their lines by design
            collector.start(self.map_name(self.h.read8("hCurMap")), speaker=text if sprite else None)

    autoplay.AutoplayAgent = Listening
    try:
        data = autoplay.play(seed, new_game=True, runs=1, max_frames=frames, player="strong",
                             difficulty="HARD")
    finally:
        autoplay.AutoplayAgent = plain
    traceback = data.get("traceback") or ""
    if data.get("outcome") == "crashed" and not traceback:
        traceback = f"autoplay outcome crashed: {data.get('detail') or 'no detail'}"
    return collector.boxes, traceback


def report(findings: list[Finding], seeds: list[int], boxes: int) -> str:
    seen: dict[tuple[str, str], list[Finding]] = {}
    for finding in findings:
        seen.setdefault((finding.rule, finding.text), []).append(finding)
    lines = ["# Bot transcript text lint", "",
             f"NEW GAME seeds {', '.join(map(str, seeds))}: {boxes} text boxes, {len(seen)} distinct findings.",
             "A finding is a line to read, not a proven bug."]
    for rule in sorted({rule for rule, _ in seen}):
        lines += ["", f"## {rule}", "", "| Line | Map | Times | First seed |", "|---|---|---|---|"]
        for (found, text), hits in sorted(seen.items()):
            if found == rule:
                cell = text.replace("|", "\\|")
                lines.append(f"| {cell} | {hits[0].map} | {len(hits)} | {hits[0].seed} |")
    return "\n".join(lines) + "\n"


def parse_seeds(text: str) -> list[int]:
    seeds: list[int] = []
    for part in text.split(","):
        low, _, high = part.partition("-")
        seeds += range(int(low), int(high or low) + 1)
    return seeds


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--seeds", default="1-6")
    parser.add_argument("--frames", type=int, default=200_000, help="per seed")
    parser.add_argument("--report", type=Path, default=autoplay.ARTIFACTS / "bot_transcript_text.md")
    args = parser.parse_args()

    seeds, boxes, failures = parse_seeds(args.seeds), [], []
    for seed in seeds:
        found, traceback = collect(seed, args.frames)
        print(f"seed {seed}: {len(found)} boxes", flush=True)
        if not found:
            failures.append(f"seed {seed} captured no text")
        if traceback:
            failures.append(f"seed {seed} crashed: {traceback.strip().splitlines()[-1]}")
        boxes += found
    text = report(check(boxes), seeds, len(boxes))
    args.report.parent.mkdir(parents=True, exist_ok=True)
    args.report.write_text(text, encoding="utf-8")
    sys.stdout.reconfigure(errors="replace")
    print(text)
    print(f"report: {args.report}")
    for failure in failures:
        print(f"FAIL: {failure}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
