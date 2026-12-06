"""Gallery of the title screen with every saved player appearance.

Writes, under builds/title_player_appearance/:
  gallery_dmg.png, gallery_cgb.png   all 32, settled Porygon frame, labelled, 2x
  shots/<mode>_<nn>_<name>.png       each one at native 160x144
  red_baseline_vs_new_<mode>.png     Red on the baseline ROM beside the new ROM
  scroll_<mode>_<name>.png           frames of a mon scrolling past a portrait
  timing.json                        frames from DisplayTitleScreen to the settled title

Usage (WSL, after building): python3 tools/pyboy_smoke/title_appearance_gallery.py
The baseline ROM is builds/title_player_appearance/baseline/pokeblue_debug.{gbc,sym}.
"""

from __future__ import annotations

import json
import shutil
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_title_player_appearance as t  # noqa: E402

OUT = t.REPO_ROOT / "builds" / "title_player_appearance"
BASELINE = OUT / "baseline"
SCALE = 2
LABEL_H = 14
SCROLL_CASES = (25, 1, 14, 18, 27)  # Green, Biker, Juggler, Rocket, Channeler


def appearance_names() -> list[str]:
    import re
    names = []
    for line in (t.REPO_ROOT / "data/player/appearance.asm").read_text(encoding="utf-8").splitlines():
        m = re.match(r"\s*player_appearance\s+\w+,\s*\w+,\s*\w+,\s*\.(\w+)", line)
        if m:
            names.append(m.group(1))
    return names


NAMES = appearance_names()


def settled_shot(sav: bytes | None, cgb: bool, repo: Path | None = None) -> tuple[Image.Image, int]:
    """Screenshot at the first settled title frame (Porygon), and frames from entry to it."""
    boot = t.TitleBoot.__new__(t.TitleBoot)
    boot.tmp = tempfile.TemporaryDirectory()
    ram = None
    if sav is not None:
        ram = Path(boot.tmp.name) / "game.sav"
        ram.write_bytes(sav)
    boot.h = t.RedRogueHarness(repo or t.REPO_ROOT, t.ARTIFACTS, ram_path=ram, cgb_mode=cgb)
    h = boot.h
    marks: dict[str, int] = {}
    entered = h.hook_flag("DisplayTitleScreen", lambda: marks.setdefault("in", h.pyboy.frame_count))
    boot.waiting = h.hook_flag("DisplayTitleScreen.awaitUserInterruptionLoop",
                               lambda: marks.setdefault("settled", h.pyboy.frame_count))
    try:
        for _ in range(400):
            if entered["count"]:
                break
            h.tap("start", 2)
            h.tick(6)
        for _ in range(2000):
            if boot.waiting["count"]:
                break
            h.tick(1, render=True)
        else:
            raise AssertionError("title never settled")
        h.tick(2, render=True)
        return h.pyboy.screen.image.copy().convert("RGB"), marks["settled"] - marks["in"]
    finally:
        h.close()
        boot.tmp.cleanup()


def scroll_frames(sav: bytes, cgb: bool) -> list[Image.Image]:
    boot = t.TitleBoot(sav, cgb=cgb)
    h = boot.h
    try:
        boot.to_title()
        pick = h.hook_flag("TitleScreenPickNewMon")
        h.wait_until(lambda: pick["count"] > 0, "a new title mon", 600)
        shots = []
        for _ in range(12):
            h.tick(4, render=True)
            shots.append(h.pyboy.screen.image.copy().convert("RGB"))
        return shots
    finally:
        boot.close()


def labelled(image: Image.Image, text: str) -> Image.Image:
    big = image.resize((image.width * SCALE, image.height * SCALE), Image.NEAREST)
    cell = Image.new("RGB", (big.width, big.height + LABEL_H), "white")
    cell.paste(big, (0, LABEL_H))
    ImageDraw.Draw(cell).text((2, 1), text, fill="black")
    return cell


def grid(cells: list[Image.Image], columns: int) -> Image.Image:
    w, h = cells[0].size
    rows = (len(cells) + columns - 1) // columns
    sheet = Image.new("RGB", (columns * (w + 4) + 4, rows * (h + 4) + 4), (128, 128, 128))
    for i, cell in enumerate(cells):
        sheet.paste(cell, (4 + (i % columns) * (w + 4), 4 + (i // columns) * (h + 4)))
    return sheet


def baseline_repo() -> Path:
    """A throwaway root holding the baseline ROM under the harness's file names."""
    root = Path(tempfile.mkdtemp())
    for suffix in ("gbc", "sym"):
        shutil.copy(BASELINE / f"pokeblue_debug.{suffix}", root / f"pokeblue_debug.{suffix}")
    return root


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / "shots").mkdir(exist_ok=True)
    timing: dict[str, dict[str, int]] = {}
    for cgb in (False, True):
        mode = "cgb" if cgb else "dmg"
        sav = t.make_base_sav(cgb=cgb)
        cells = []
        timing[mode] = {}
        for index in t.GALLERY_ORDER:
            shot, frames = settled_shot(t.with_appearance(sav, index), cgb)
            shot.save(OUT / "shots" / f"{mode}_{index:02d}_{NAMES[index]}.png")
            cells.append(labelled(shot, f"{index:02d} {NAMES[index]}"))
            timing[mode][NAMES[index]] = frames
        grid(cells, 8).save(OUT / f"gallery_{mode}.png")

        new_red, frames_new = settled_shot(t.with_appearance(sav, 0), cgb)
        old_root = baseline_repo()
        try:
            old_red, frames_old = settled_shot(t.with_appearance(sav, 0), cgb, old_root)
        finally:
            shutil.rmtree(old_root, ignore_errors=True)
        same = list(old_red.getdata()) == list(new_red.getdata())
        grid([labelled(old_red, "baseline Red"), labelled(new_red, "new Red" + (" (identical)" if same else " (DIFFERS)"))], 2) \
            .save(OUT / f"red_baseline_vs_new_{mode}.png")
        timing[mode]["red_baseline"] = frames_old
        timing[mode]["red_new"] = frames_new
        timing[mode]["red_pixels_identical"] = int(same)

        for index in SCROLL_CASES:
            frames = scroll_frames(t.with_appearance(sav, index), cgb)
            grid([labelled(f, f"{NAMES[index]} +{4 * (i + 1)}f") for i, f in enumerate(frames)], 6) \
                .save(OUT / f"scroll_{mode}_{NAMES[index]}.png")
    (OUT / "timing.json").write_text(json.dumps(timing, indent=2), encoding="utf-8")
    print(json.dumps({m: {k: v for k, v in d.items() if k.startswith("red")} for m, d in timing.items()}, indent=2))
    allframes = {m: sorted(set(v for k, v in d.items() if not k.startswith("red"))) for m, d in timing.items()}
    print("settle frames per mode (distinct values):", allframes)


if __name__ == "__main__":
    main()
