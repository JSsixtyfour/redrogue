# Play recorder

Play Red Rogue in a normal window and keep a recording that can be played again exactly, with any
tracking attached afterwards. It exists to study how people really fight the trainer AI.

A recording is the ROM, the save it started from and every button press with its frame number (a few
KB, plus one copy of each ROM). PyBoy is deterministic, so that is the whole session.

## Setup (Windows, once)

    python -m venv %USERPROFILE%\redrogue_recordings\venv
    %USERPROFILE%\redrogue_recordings\venv\Scripts\python -m pip install pyboy==2.7.0

Keep the version the same as the smoke harness's PyBoy, or replays may not match.

## Play

    %USERPROFILE%\redrogue_recordings\venv\Scripts\python tools\play_recorder\record.py

It plays `pokered.gbc` from the repository. Close the window to stop.

| Key | Does |
|---|---|
| Arrows, S, A, Enter, Shift | D-pad, A, B, Start, Select (BGB's defaults) |
| Numpad + or Space (hold) | Fast forward, up to 10x |
| F1 | Mark this moment, to look at later |
| P | Pause |
| F11 | Full screen |

Keys can be changed in `redrogue_recordings\keys.json`. A controller works too: right shoulder is fast
forward, left shoulder marks a moment.

Options: `--rom FILE` (needs its `.sym` beside it), `--dmg`, `--import-save FILE` (a copy of a 32 KB
`.sav`), `--new-save`, `--scale N`, `--volume N`.

There are no save states and no rewind: a recording has to be one unbroken line of play. The game's
own SAVE works and carries over to the next session. Each ROM name has one save, in
`redrogue_recordings\saves`; the `.sav` files next to the ROMs are never touched.

## Check and replay

    python tools/play_recorder/replay.py [SESSION ...]

This plays sessions again without a window and compares RAM every 600 frames. It says so if a
recording and its replay differ. Never analyse a session that does not match.

To attach tracking, build the emulator with `RedRogueHarness` from the session's `roms` folder and pass
it to `replay.drive`. The harness changes the game by default, so give it `startup_sensitivity=None` and
set all four `allow_deep_*_floor` flags to `True`.

## Battle log

    python tools/play_recorder/battle_log.py [SESSION ...]

This replays sessions with the AI tracking attached and writes two files into each session folder:
`battles.md` to read and `battles.jsonl` with everything. Each turn has the board, the AI's score for
every move and the reasons, the hit it feared, what the player did, what the test bot would have done
instead, the hits, and the text on screen. Turns marked with F1 say MARKED. A session whose replay does
not match gets no log.

Names and move data come from the current source, so log a session before the move or species lists change.
`BattleLog(harness, root)` attaches to any `RedRogueHarness`, so bot runs can use it too.

It must never change the game it watches. PyBoy steps one instruction past a hook, so a hook on an
instruction and another on the one that runs next can make the second fire early. `test_battle_log.py`
checks that no two of its hooks are placed that way.

## Blind review

    python tools/play_recorder/ai_review.py next DIR
    python tools/play_recorder/ai_review.py pick DIR ID "CHOICE" "WHY"
    python tools/play_recorder/ai_review.py report DIR

`DIR` is any folder with a `battles.jsonl`. `next` shows turns from the AI's side: its team, what is
visible about the opposing Pokemon, and the moves that Pokemon has already shown. It never shows what the
AI chose. `pick` locks in what it should have done, and `report` writes `review.md`, which lists every
disagreement with the AI's scores. A battle's turns come in order, because each one gives away the choice
before it. A disagreement is an idea to test, not proof.

## Tests

    python -m unittest discover -s tools/play_recorder

They need `pokered.gbc`, `pokeblue_debug.gbc` and the environment above. No window opens.

## Damage shown for a move

`hit_damage.py` gives the lowest and highest damage of a hit, by the game's own arithmetic (special forms counted,
bridge gifts not). `test_hit_damage.py` checks it against the ROM. In `battles.jsonl` it is `hit`; `pct` is the test
bots' ranking score, which marks self-KO and two-turn moves down, so do not read it as damage. A log without `hit`
is converted for the review, and those numbers say "about".
