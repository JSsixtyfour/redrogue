"""Cut the power at every step of saving, loading and changing boxes.

save_reload.power_cuts samples a save at its routine boundaries. This captures
the cartridge RAM at every pass of the save's copy loops (4 bytes each) and at
every boundary, and asks of each image what the game would do with it:

- save: until the last byte commits it, an interrupted save must be refused.
  An accepted image must hold exactly the old save or exactly the new one, and
  the header must be invalid for as long as the two are mixed. A
  refused file is by design: there is one save slot, and the header is marked
  invalid before the first byte is replaced.
- load: from power-on to the overworld nothing may change in cartridge RAM
  outside the picture decoder's scratch buffers, so a cut there costs nothing.
- box: ChangeBox moves two boxes in SRAM before the save that records it. An
  accepted image is searched for Pokemon that are gone or present twice. Known
  Gen 1 behaviour, reported and not failed (--strict-box fails it).

"Would accept" is worked out from the header and checksum bytes. To keep that
honest, --boots images spread over the sweep are really booted, and the answer
must agree (and, if loaded, must hold the predicted checkpoint).

    python3 tools/pyboy_smoke/audit_save_power_cuts.py [--cgb] [--boots 12]
"""
from __future__ import annotations

import argparse
import io
import sys
from collections import Counter

import autoplay
import save_reload
from harness import RedRogueHarness

BANK = save_reload.SRAM_BANK_SIZE
BOX_CAPACITY, BOX_MON = 20, 33
STEP_LABELS = ("CopySaveDataAndSum.batch4", "CopySaveDataAndSum.tail", "WriteSaveHeader",
               "CaptureStolenSaveData", "SaveGameData.copyName", "SaveGameData.copyMain",
               "SaveGameData.copySprites", "SaveGameData.copyParty", "SaveGameData.copyBox",
               "SaveGameData.copyMap", "SaveGameData.commit", "StoreSaveChecksum")


def image(h) -> bytes:
    memory = h.pyboy.memory
    # PyBoy refuses a slice that ends on the bank's edge, so the last byte is read alone.
    return b"".join(bytes(memory[bank, 0xA000:0xBFFF]) + bytes([memory[bank, 0xBFFF]])
                    for bank in range(save_reload.SRAM_BANKS))


class Layout:
    def __init__(self, h):
        def at(label):
            bank, address = h.symbols.get(label)
            return bank * BANK + address - 0xA000
        self.header, self.checksum = at("sSaveHeader"), at("sMainDataCheckSum")
        self.data = slice(at("sGameData"), at("sGameDataEnd"))
        # Scratch the picture decoder writes on every load: three sprite buffers.
        self.scratch = slice(at("sSpriteBuffer0"), at("sSpriteBuffer2") + at("sSpriteBuffer1") - at("sSpriteBuffer0"))
        bank, address = h.symbols.get("SaveHeaderBytes")
        self.magic = bytes(h.pyboy.memory[bank, address:address + 8])
        self.boxes = [at(f"sBox{n}") for n in range(1, 13)]
        self.current = at("sCurBoxData")
        self.box_number = at("sMainData") + h.address("wCurrentBoxNum") - h.address("wMainDataStart")

    def accepts(self, sram: bytes) -> bool:
        return (sram[self.header:self.header + 8] == self.magic
                and (~sum(sram[self.data])) & 0xFF == sram[self.checksum])

    def mons(self, sram: bytes) -> Counter:
        """Every boxed Pokemon the loaded save can reach. The live box is
        sCurBoxData, and the SRAM copy at its own number is never read."""
        found = Counter()
        live = sram[self.box_number] & 0x7F
        starts = [self.current] + [start for n, start in enumerate(self.boxes) if n != live]
        for start in starts:
            count = min(sram[start], BOX_CAPACITY)
            for slot in range(count):
                first = start + 2 + BOX_CAPACITY + slot * BOX_MON
                found[sram[first:first + BOX_MON]] += 1
        return found


FRAME_CYCLES = 70224


def capture_steps(h, routine, *, labels=STEP_LABELS) -> tuple[list[tuple[str, bytes]], list[int]]:
    """Every (step, cartridge RAM) and the cycle each was taken at."""
    steps: list[tuple[str, bytes]] = [("before", image(h))]
    cycles = [h.cycle_count()]
    hooks = []
    for label in labels:
        def step(_context, name=label):
            steps.append((name, image(h)))
            cycles.append(h.cycle_count())
        hooks.append((label, step))
        h.register_hook(label, step)
    try:
        routine()
    finally:
        for label, step in hooks:
            h.unregister_hook(label, step)
    steps.append(("after", image(h)))
    cycles.append(h.cycle_count())
    if h.hook_errors:
        raise RuntimeError(f"hook errors: {h.hook_errors[:2]}")
    return steps, cycles


def window(h, cycles: list[int], flags: list[bool]) -> str:
    """How long the flagged steps last, first flagged step to the next clear one."""
    hit = [i for i, flag in enumerate(flags) if flag]
    if not hit:
        return "never"
    end = min(hit[-1] + 1, len(cycles) - 1)
    speed = 2 if h.hardware_mode == "CGB" and h.pyboy.memory[0xFF4D] & 0x80 else 1
    return f"{(cycles[end] - cycles[hit[0]]) / FRAME_CYCLES / speed:.1f} frames"


def change_wram(h) -> None:
    """Make the second checkpoint differ from the first in every saved region."""
    for label, size in (("wPlayerMoney", 3),):
        for i, value in enumerate((0x01, 0x23, 0x45)[:size]):
            h.write8(label, value, offset=i)
    h.write8("wPartyMon1HP", h.read8("wPartyMon1HP", 1) ^ 1, offset=1)
    h.write8("wPlayerName", h.read8("wPlayerName") ^ 1)
    fill_box(h, h.address("wBoxDataStart"), tag=0x77, count=3)


def fill_box(h, start: int, *, tag: int, count: int) -> None:
    h.pyboy.memory[start] = count
    for slot in range(BOX_CAPACITY + 1):
        h.pyboy.memory[start + 1 + slot] = 0x99 if slot < count else 0xFF
    for slot in range(count):
        for i in range(BOX_MON):
            h.pyboy.memory[start + 2 + BOX_CAPACITY + slot * BOX_MON + i] = (tag + slot * 7 + i * 3) & 0xFF


def audit_save(h, layout, state: bytes, problems: list[str], *, boots: int, cgb: bool) -> None:
    h.load_state(io.BytesIO(state))
    old_regions = save_reload.save_now(h)
    old = image(h)
    h.load_state(io.BytesIO(state))
    change_wram(h)
    save_reload.write_sram(h, old)
    holder = {}
    steps, cycles = capture_steps(h, lambda: holder.update(new=save_reload.save_now(h)))
    new = steps[-1][1]
    old_data, new_data = old[layout.data], new[layout.data]
    if old_data == new_data or not layout.accepts(old) or not layout.accepts(new):
        problems.append("save: fixture is not two different complete saves")
        return
    kinds = Counter()
    verdicts = []
    for index, (name, sram) in enumerate(steps):
        if not layout.accepts(sram):
            verdict = "refused"
        elif sram[layout.data] == old_data:
            verdict = "old"
        elif sram[layout.data] == new_data:
            verdict = "new"
        else:
            verdict = "MIXED"
            problems.append(f"save: step {index} ({name}) accepts a mix of two saves")
        verdicts.append(verdict)
        kinds[verdict] += 1
    print(f"save: {len(steps)} cuts: {dict(kinds)}, refused for "
          f"{window(h, cycles, [v == 'refused' for v in verdicts])}")

    # The same save over an old one that differs in EVERY byte, so any mix shows.
    # That old save is only judged by the header and checksum, never booted.
    h.load_state(io.BytesIO(state))
    change_wram(h)
    other = bytearray(old)
    other[layout.data] = bytes(byte ^ 0xFF for byte in new_data)
    other[layout.checksum] = (~sum(other[layout.data])) & 0xFF
    other = bytes(other)
    save_reload.write_sram(h, other)
    opposite, _ = capture_steps(h, lambda: save_reload.save_now(h))
    final = opposite[-1][1][layout.data]
    distinct = sum(1 for x, y in zip(opposite, opposite[1:]) if x[1] != y[1])
    # The guarantee is the header, not the 8-bit checksum: one mix in 256 passes that by luck.
    mixed = [i for i, (_name, sram) in enumerate(opposite)
             if sram[layout.header:layout.header + 8] == layout.magic
             and sram[layout.data] not in (other[layout.data], final)]
    print(f"save over an opposite save: {len(opposite)} cuts, {distinct} distinct images, {len(mixed)} mixed with a valid header")
    if not layout.accepts(other) or distinct < 800:
        problems.append(f"save: only {distinct} distinct images, the sweep did not follow the copy loop")
    for i in mixed:
        problems.append(f"save: step {i} ({opposite[i][0]}) has a valid header over a mix of two saves")

    # The model against the real boot, spread over the sweep and at both ends.
    picks = sorted({0, 1, len(steps) - 2, len(steps) - 1}
                   | {round(i * (len(steps) - 1) / max(1, boots - 1)) for i in range(boots)}
                   | {i for i, v in enumerate(verdicts) if v == "MIXED"})[:boots + 8]
    agree = 0
    for index in picks:
        boot = save_reload.Reboot(steps[index][1], cgb_mode=cgb)
        try:
            boot.load()
            real = "refused" if boot.status != 2 else save_reload.checkpoint_kind(save_reload.classify(
                h, old_regions, holder["new"], boot.loaded,
                timer_context=(steps[index][1], boot.active_timer_ticks)))
            if boot.h.hook_errors:
                problems.append(f"save: boot {index} hook error {boot.h.hook_errors[:1]}")
            elif real != verdicts[index].lower():
                problems.append(f"save: step {index} ({steps[index][0]}): predicted {verdicts[index]}, booted {real}")
            else:
                agree += 1
        finally:
            boot.close()
    print(f"save: {agree}/{len(picks)} real boots agree with the prediction")


def audit_load(h, layout, problems: list[str], *, cgb: bool, stray_write: bool) -> None:
    complete = image(h)
    boot = save_reload.Reboot(complete, cgb_mode=cgb)
    seen = {"frames": 0}
    first: list[tuple[int, list[int]]] = []
    tick = boot.h.tick

    def watched(count=1, *args, **kwargs):
        result = tick(count, *args, **kwargs)
        seen["frames"] += count
        if stray_write and seen["frames"] > 60 and boot.status == 2:
            boot.h.pyboy.memory[1, 0xA000 + 0x700] = 0x5A ^ complete[BANK + 0x700]
        now = image(boot.h)
        if not first and (now[:layout.scratch.start] != complete[:layout.scratch.start]
                          or now[layout.scratch.stop:] != complete[layout.scratch.stop:]):
            first.append((seen["frames"], [i for i, (a, b) in enumerate(zip(complete, now))
                                           if a != b and not layout.scratch.start <= i < layout.scratch.stop]))
        return result

    boot.h.tick = watched
    try:
        boot.load()
        if boot.status != 2 or not boot.overworld:
            problems.append(f"load: the complete save did not reach the overworld (status {boot.status})")
        if first:
            frame, offsets = first[0]
            names = [boot.h.symbols.nearest(o // BANK, 0xA000 + o % BANK) or hex(o) for o in offsets[:6]]
            problems.append(f"load: cartridge RAM changed at frame {frame}: {len(offsets)} bytes, {names}")
        print(f"load: {seen['frames']} frames from power-on to the overworld, "
              f"cartridge RAM outside the picture buffers {'CHANGED' if first else 'unchanged'}")
    finally:
        boot.close()


def audit_box(h, layout, state: bytes, problems: list[str], *, strict: bool) -> None:
    """RentalExchangeBox is ChangeBox's two copies without its menus."""
    h.load_state(io.BytesIO(state))
    h.call_routine("EmptyAllSRAMBoxes")
    h.write8("wCurrentBoxNum", 0x80)  # box 1, boxes already set up
    fill_box(h, h.address("wBoxDataStart"), tag=0x11, count=4)
    sram = bytearray(image(h))
    # Box 5 holds three known Pokemon; its bytes are written straight to SRAM.
    for slot in range(3):
        first = layout.boxes[4] + 2 + BOX_CAPACITY + slot * BOX_MON
        sram[first:first + BOX_MON] = bytes((0x55 + slot * 5 + i * 3) & 0xFF for i in range(BOX_MON))
    sram[layout.boxes[4]:layout.boxes[4] + 5] = bytes((3, 0x99, 0x99, 0x99, 0xFF))
    save_reload.write_sram(h, bytes(sram))
    save_reload.save_now(h)
    want = layout.mons(image(h))
    if sum(want.values()) != 7 or not layout.accepts(image(h)):
        problems.append(f"box: fixture holds {sum(want.values())} Pokemon, expected 7")
        return
    bank, address = h.symbols.get("RentalExchangeBox")

    def target(_context):
        h.pyboy.register_file.E = 4

    def exchange():
        h.pyboy.hook_register(bank, address, target, None)
        try:
            h.call_routine("RentalExchangeBox", limit=60_000)
        finally:
            h.pyboy.hook_deregister(bank, address)
        save_reload.save_now(h)

    steps, cycles = capture_steps(h, exchange, labels=STEP_LABELS + (
        "CopyBoxToOrFromSRAM", "CalcIndividualBoxCheckSums", "GetBoxSRAMLocation", "RentalExchangeBox.done"))
    lost = doubled = accepted = 0
    where = Counter()
    harmful = []
    for name, sram_now in steps:
        harmful.append(False)
        if not layout.accepts(sram_now):
            continue
        accepted += 1
        have = layout.mons(sram_now)
        gone, twice = sum((want - have).values()), sum((have - want).values())
        lost, doubled = max(lost, gone), max(doubled, twice)
        if gone or twice:
            where[name] += 1
            harmful[-1] = True
    if layout.mons(steps[-1][1]) != want:
        problems.append("box: a completed box change lost or duplicated a Pokemon")
    print(f"box: {len(steps)} cuts, {accepted} accepted; worst accepted image loses {lost} "
          f"and duplicates {doubled} of 7 Pokemon, for {window(h, cycles, harmful)} {dict(where)}")
    if strict and (lost or doubled):
        problems.append(f"box: a cut during a box change can lose {lost} and duplicate {doubled} Pokemon")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--cgb", action="store_true")
    parser.add_argument("--boots", type=int, default=12, help="images really booted to check the prediction")
    parser.add_argument("--strict-box", action="store_true")
    parser.add_argument("--stray-write", action="store_true",
                        help="self-check: write one save byte during the load; the audit must fail")
    args = parser.parse_args(argv)
    problems: list[str] = []
    h = RedRogueHarness(autoplay.ROOT, autoplay.ARTIFACTS, rom=autoplay.ROM, cgb_mode=args.cgb)
    try:
        h.boot_to_lobby()
        stream = io.BytesIO()
        h.save_state(stream)
        layout = Layout(h)
        audit_save(h, layout, stream.getvalue(), problems, boots=args.boots, cgb=args.cgb)
        audit_load(h, layout, problems, cgb=args.cgb, stray_write=args.stray_write)
        audit_box(h, layout, stream.getvalue(), problems, strict=args.strict_box)
    finally:
        h.close()
    for problem in problems[:12]:
        print(f"PROBLEM {problem}")
    print(f"{'CGB' if args.cgb else 'DMG'}: {len(problems)} problems")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
