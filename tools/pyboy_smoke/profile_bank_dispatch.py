"""Count ROM bank dispatches and MBC bank writes by caller and destination.

Run through WSL, e.g.
    python3 tools/pyboy_smoke/profile_bank_dispatch.py --rom-root <tree> --output <dir> [--cgb]

Two independent counts, both host-side hooks (no emulated cycles added):

* Dispatches, each counted once: `rfarcall`/`rfarjp` (rst vectors), `farcall`/
  `farjp`/`callfar` (Bankswitch), `predef` (rst Predef) and the manual helpers
  (BankswitchHome, BankswitchCommon, BankswitchBack, SetCurBank). An rst far
  call reaches Bankswitch by `jp`, and BankswitchHome falls through into
  BankswitchCommon; those inner entries are not counted again. Overhead is the
  dispatch's clocks above a direct `call` (24) or `jp` (16), counted from the
  instruction listings in home/header.asm and home/bankswitch.asm; predef's
  pointer lookup varies, so its entry leg is measured.
* MBC writes: every `ld [rROMB], a` in HOME, found by disassembling each HOME
  routine from the symbol table and checked against the source count, so a
  hook never lands inside data. Each write is attributed to its routine.

Events inside VBlank are reported separately from mainline. Frame = one VBlank.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
from collections import Counter, defaultdict
from pathlib import Path

from harness import RedRogueHarness
from profile_lobby import step, position
from source_constants import parse_map_constants, parse_rgbds_constants

ROOT = Path(__file__).resolve().parents[2]

# Clocks above a direct call (24) / jp (16), from the instruction listings.
# rfarcall: rst 16 + FarCallInline 84 + Bankswitch entry 92 + .Return 60 = 252.
# rfarjp:   rst 16 + FarJumpInline 68 + 92 + 60 = 236.
# farcall:  ld b 8 + ld hl 12 + call 24 + 92 + 60 = 196. farjp: 8+12+16+92+60 = 188.
OVERHEAD = {"rfarcall": 252 - 24, "rfarjp": 236 - 16, "farcall": 196 - 24, "farjp": 188 - 16,
            # call + body + ret, all of it overhead next to a same-bank call.
            "BankswitchHome": 128, "BankswitchCommon": 68, "BankswitchBack": 84,
            "SetCurBank": 68}
PREDEF_RETURN_LEG = 56      # .done: pop af, ldh, ld [rROMB], ret
PREDEF_TAIL_TO_TARGET = 76  # ld a,[wPredefBank] .. jp hl, after GetPredefPointer returns

LEN2 = {0x06, 0x0E, 0x16, 0x1E, 0x26, 0x2E, 0x36, 0x3E, 0xC6, 0xCE, 0xD6, 0xDE, 0xE6,
        0xEE, 0xF6, 0xFE, 0x18, 0x20, 0x28, 0x30, 0x38, 0xE0, 0xF0, 0xE8, 0xF8, 0xCB, 0x10}
LEN3 = {0x01, 0x11, 0x21, 0x31, 0x08, 0xC2, 0xC3, 0xCA, 0xD2, 0xDA, 0xC4, 0xCC, 0xCD,
        0xD4, 0xDC, 0xEA, 0xFA}


def opcode_length(op: int) -> int:
    return 3 if op in LEN3 else 2 if op in LEN2 else 1


def home_mbc_write_sites(rom: bytes, symbols) -> dict[int, str]:
    """Address -> routine for every `ld [$2000], a` decoded from a HOME global label."""
    globals_ = sorted((addr, label) for addr, label in symbols._by_bank.get(0, ())
                      if "." not in label and 0x0100 <= addr < 0x4000)
    sites = {}
    for index, (start, label) in enumerate(globals_):
        end = globals_[index + 1][0] if index + 1 < len(globals_) else 0x4000
        pc = start
        while pc < end:
            op = rom[pc]
            if op == 0xEA and rom[pc + 1] == 0x00 and rom[pc + 2] == 0x20:
                sites[pc] = label
            pc += opcode_length(op)
    for vector in (0x00, 0x08, 0x18, 0x28, 0x38):  # rst code lives below $0100
        pc = vector
        while pc < vector + 8:
            op = rom[pc]
            if op == 0xEA and rom[pc + 1] == 0x00 and rom[pc + 2] == 0x20:
                sites[pc] = symbols.nearest(0, pc) or f"rst{vector:02x}"
            pc += opcode_length(op)
    return sites


def source_home_mbc_writes(root: Path) -> int:
    pattern = re.compile(r"^\s*ld\s+\[\s*rROMB\s*\]\s*,\s*a", re.I)
    count = 0
    for path in list((root / "home").glob("*.asm")) + [root / "home.asm"]:
        if path.exists():
            text = path.read_text(encoding="utf-8", errors="replace")
            # Debug-only rst $38 write is assembled in the debug ROM only, which this tool uses.
            count += sum(1 for line in text.splitlines() if pattern.match(line))
    return count


class DispatchCounter:
    def __init__(self, h: RedRogueHarness, rom: bytes):
        self.h, self.rom = h, rom
        self.sym = h.symbols
        self.enabled = False
        self.in_vblank = False
        self.reset()
        self.pending_rst = None       # (ctx,) rst whose Bankswitch entry is not a new dispatch
        self.pending_home = False
        self.pending_predef = None
        self.vblank_cycles = 0        # cumulative clocks spent inside VBlank
        self._vblank_start = 0
        mem = h.pyboy.memory
        self.mem = mem

        reti = None
        bank, start, end = self.sym.routine_range("VBlank")
        for pc in range(start, end):
            if rom[pc] == 0xD9:
                reti = pc
        assert reti is not None, "VBlank reti not found"
        h._register_at((0, start), self._vblank_enter)
        h._register_at((0, reti), self._vblank_exit)

        h._register_at((0, 0x0008), lambda _: self._rst("rfarcall"))
        h._register_at((0, 0x0018), lambda _: self._rst("rfarjp"))
        h._register_at((0, 0x0028), self._predef)
        # Not Bankswitch's entry: call_routine hooks that raw. +6 is its first
        # `ld [rROMB], a`, after ldh/push af/ld a,b/ldh; b and hl are untouched
        # there and the caller's return address sits under the pushed af.
        bs_bank, bs = self.sym.get("Bankswitch")
        assert rom[bs + 6] == 0xEA and rom[bs + 2] == 0xF5, "Bankswitch layout changed"
        h._register_at((bs_bank, bs + 6), self._bankswitch)
        for name in ("BankswitchHome", "BankswitchCommon", "BankswitchBack", "SetCurBank"):
            h.register_hook(name, lambda _, name=name: self._manual(name))
        pc_bank, pc_cont = self.sym.get("PredefContinue")
        h._register_at((pc_bank, pc_cont + 6), self._predef_pointer_ready)

        self.sites = home_mbc_write_sites(rom, self.sym)
        for addr, routine in self.sites.items():
            h._register_at((0, addr), lambda _, routine=routine: self._mbc(routine))

    def reset(self):
        """Clear the counts (not the hooks) before a new sampling window."""
        self.frames = 0
        self.dispatches = Counter()   # (ctx, kind, caller, dest) -> count
        self.overhead = Counter()     # same key -> clocks
        self.mbc = Counter()          # (ctx, routine) -> writes
        self.per_frame = []           # (dispatches, mbc writes, overhead) per frame, mainline+vblank
        self._frame = [0, 0, 0]

    # --- helpers
    def ctx(self):
        return "vblank" if self.in_vblank else "main"

    def label(self, bank, addr):
        b = 0 if addr < 0x4000 else bank
        return self.sym.nearest(b, addr) or f"{b:02x}:{addr:04x}"

    def caller_bank(self, addr):
        return 0 if addr < 0x4000 else self.mem[0xFFFF & self.h.address("hLoadedROMBank")]

    def ret_addr(self, depth=0):
        sp = self.h.pyboy.register_file.SP + depth
        return self.mem[sp] | self.mem[sp + 1] << 8

    def record(self, kind, caller, dest, clocks):
        if not self.enabled:
            return
        key = (self.ctx(), kind, caller, dest)
        self.dispatches[key] += 1
        self.overhead[key] += clocks
        self._frame[0] += 1
        self._frame[2] += clocks

    # --- hooks
    def _vblank_enter(self, _):
        if self.enabled:
            self.per_frame.append(tuple(self._frame))
            self.frames += 1
        self._frame = [0, 0, 0]
        self.in_vblank = True
        self._vblank_start = self.h.cycle_count()

    def _vblank_exit(self, _):
        self.in_vblank = False
        self.vblank_cycles += self.h.cycle_count() - self._vblank_start

    def _rst(self, kind):
        dba = self.ret_addr()
        site = dba - 1
        bank = self.caller_bank(site)
        dest_bank = self.mem[dba]
        dest = self.mem[dba + 1] | self.mem[dba + 2] << 8
        self.pending_rst = self.ctx()
        self.record(kind, self.label(bank, site), self.label(dest_bank, dest), OVERHEAD[kind])

    def _bankswitch(self, _):
        if self.pending_rst == self.ctx():
            self.pending_rst = None
            return
        rf = self.h.pyboy.register_file
        ret = self.ret_addr(2)
        bs = self.h.address("Bankswitch")
        # hLoadedROMBank already names the target here; the caller's bank is the
        # pushed a (SP+1). Its ROM is still mapped: the MBC write has not run.
        bank = 0 if ret < 0x4000 else self.mem[rf.SP + 1]
        is_call = (ret >= 3 and self._byte(bank, ret - 3) == 0xCD and
                   (self._byte(bank, ret - 2) | self._byte(bank, ret - 1) << 8) == bs)
        kind = "farcall" if is_call else "farjp"
        caller = self.label(bank, ret - 3) if is_call else "(farjp; returns to) " + self.label(bank, ret)
        self.record(kind, caller, self.label(rf.B, rf.HL), OVERHEAD[kind])

    def _byte(self, bank, addr):
        return self.mem[addr]  # the caller's bank is still mapped at the hook

    def _predef(self, _):
        ret = self.ret_addr()
        bank = self.caller_bank(ret)
        self.pending_predef = (self.ctx(), self.label(bank, ret - 1), self.h.pyboy.register_file.A,
                               self.h.cycle_count(), self.vblank_cycles)

    def _predef_pointer_ready(self, _):
        if not self.pending_predef or self.pending_predef[0] != self.ctx():
            return
        ctx, caller, pid, start, vblank_before = self.pending_predef
        self.pending_predef = None
        rf = self.h.pyboy.register_file
        target = self.label(self.h.read8("wPredefBank"), rf.HL)
        # Subtract any VBlank that interrupted the lookup (a mainline predef only).
        interrupted = self.vblank_cycles - vblank_before if ctx == "main" else 0
        entry = self.h.cycle_count() - start - interrupted + 16 + PREDEF_TAIL_TO_TARGET  # + the rst
        self.record("predef", caller, f"{target} (id ${pid:02x})", entry + PREDEF_RETURN_LEG - 24)

    def _manual(self, name):
        if name == "BankswitchCommon" and self.pending_home:
            self.pending_home = False
            return
        self.pending_home = name == "BankswitchHome"
        ret = self.ret_addr()
        bank = self.caller_bank(ret)
        self.record(name, self.label(bank, ret - 3), f"bank ${self.h.pyboy.register_file.A:02x}",
                    OVERHEAD[name])

    def _mbc(self, routine):
        if self.enabled:
            self.mbc[(self.ctx(), routine)] += 1
            self._frame[1] += 1

    # --- report
    def report(self, top=30):
        frames = max(self.frames, 1)
        by_kind = defaultdict(lambda: [0, 0])
        for (ctx, kind, _, _), n in self.dispatches.items():
            by_kind[f"{ctx}/{kind}"][0] += n
        for (ctx, kind, _, _), c in self.overhead.items():
            by_kind[f"{ctx}/{kind}"][1] += c
        pairs = sorted(self.dispatches, key=lambda k: -self.overhead[k])[:top]
        per = self.per_frame or [(0, 0, 0)]
        return {
            "frames": self.frames,
            "by_kind": {k: {"count": n, "per_frame": round(n / frames, 2), "overhead_clocks": c,
                            "overhead_per_frame": round(c / frames, 1)}
                        for k, (n, c) in sorted(by_kind.items(), key=lambda kv: -kv[1][1])},
            "per_frame": {"dispatches_mean": round(sum(p[0] for p in per) / len(per), 2),
                          "dispatches_max": max(p[0] for p in per),
                          "mbc_writes_mean": round(sum(p[1] for p in per) / len(per), 2),
                          "mbc_writes_max": max(p[1] for p in per),
                          "overhead_mean": round(sum(p[2] for p in per) / len(per), 1),
                          "overhead_max": max(p[2] for p in per)},
            "top_by_overhead": [{"ctx": k[0], "kind": k[1], "caller": k[2], "dest": k[3],
                                 "count": self.dispatches[k],
                                 "per_frame": round(self.dispatches[k] / frames, 2),
                                 "overhead_per_frame": round(self.overhead[k] / frames, 1)}
                                for k in pairs],
            "mbc_writes_by_routine": {f"{c}/{r}": {"count": n, "per_frame": round(n / frames, 2)}
                                      for (c, r), n in self.mbc.most_common()},
        }


def lobby_fixture(h, args):
    maps = parse_map_constants(ROOT / "constants/map_constants.asm")

    def options(_):
        value = h.read8("wOptions2")
        h.write8("wOptions2", value & ~8 if args.follower else value | 8)
    h.register_hook("FollowerPrepareMap", options)
    h.boot_to_lobby()
    h.tick(120)
    h.wait_until(lambda: not (h.read8("wFontLoaded") & 1), "lobby text closed", 600)
    if args.crowded:
        toggles = parse_rgbds_constants(ROOT / "constants/toggle_constants.asm")

        def all_services(_):
            for name in ("PSYCHIC", "WITCH", "POKESALESMAN", "TRADENERD", "MOVETUTOR", "RENTAL_OFFICIAL"):
                bit = toggles["TOGGLE_PC_" + name]
                address = h.address("wToggleableObjectFlags") + bit // 8
                h.pyboy.memory[address] &= ~(1 << (bit % 8))
        h.register_hook("IndigoPlateauLobby_Script", all_services)
        h.tick(60)
    if args.checkpoint:
        def eligibility(_):
            h.write8("wBattleCount", 29)
            h.write8("wObtainedBadges", 7)
            h.write8("wWarpedFromWhichMap", maps["REWARD_ROOM"])
        h.register_hook("IndigoPlateauLobby_Script", eligibility)
        h.tick(60)
    step(h, "up")
    route = {"entrance": [],
             "counter": [("up", 3), ("left", 5), ("up", 4), ("down", 4), ("right", 9)],
             "crowded_counter": [("up", 3), ("left", 5), ("up", 4), ("down", 4), ("right", 9), ("left", 3)]}
    for direction, count in route[args.spot]:
        for _ in range(count):
            step(h, direction)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--rom-root", type=Path, default=ROOT)
    parser.add_argument("--cgb", action="store_true")
    parser.add_argument("--follower", action="store_true")
    parser.add_argument("--checkpoint", action="store_true")
    parser.add_argument("--crowded", action="store_true")
    parser.add_argument("--spot", choices=("entrance", "counter", "crowded_counter"), default="crowded_counter")
    parser.add_argument("--idle", type=int, default=300, help="idle frames sampled")
    parser.add_argument("--walk", type=int, default=300, help="minimum walking frames sampled")
    parser.add_argument("--name", default=None)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)

    rom_path = args.rom_root / "pokeblue_debug.gbc"
    rom = rom_path.read_bytes()
    h = RedRogueHarness(args.rom_root, args.output, cgb_mode=args.cgb)
    try:
        lobby_fixture(h, args)
        counter = DispatchCounter(h, rom)
        expected = source_home_mbc_writes(args.rom_root)
        found = len(counter.sites)
        result = {"rom_sha256": hashlib.sha256(rom).hexdigest(), "mode": "CGB" if args.cgb else "DMG",
                  "fixture": vars(args) | {"output": str(args.output), "rom_root": str(args.rom_root)},
                  "xy": position(h), "mbc_sites_found": found, "mbc_sites_in_source": expected}
        counter.enabled = True
        h.tick(args.idle)
        counter.enabled = False
        result["idle"] = counter.report()
        counter.reset()
        start = h.pyboy.frame_count
        counter.enabled = True
        tiles = []
        while h.pyboy.frame_count - start < args.walk:
            tiles.append(step(h, "right"))
            tiles.append(step(h, "left"))
        counter.enabled = False
        result["walking"] = counter.report()
        result["walking"]["frames_per_tile"] = tiles
        assert not h.hook_errors, h.hook_errors
    finally:
        h.close()
    name = args.name or f"{'cgb' if args.cgb else 'dmg'}_{args.spot}_f{int(args.follower)}_c{int(args.checkpoint)}"
    (args.output / f"{name}.json").write_text(json.dumps(result, indent=2) + "\n")
    print(name, "sites", found, "/", expected, "idle/frame", result["idle"]["per_frame"],
          "walk/frame", result["walking"]["per_frame"])


if __name__ == "__main__":
    main()
