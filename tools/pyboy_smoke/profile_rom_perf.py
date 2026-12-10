"""ROM performance baseline: one fixture, every measurement the plan's Phase 1 asks for.

Run through WSL, e.g.
    python3 tools/pyboy_smoke/profile_rom_perf.py --rom-root <tree> --output <dir> \
        --fixture route1 --seed 3 [--cgb]

Fixtures (all reached through real game entry paths):
  lobby_crowded   lobby, every service offered, checkpoint gate, follower, crowded counter
  lobby_sparse    lobby entrance, no follower
  route1 / gym    an ordinary stage through door 1 (enter_stage_door1)
  cave / forest / facility / cemetery   a wild area preloaded and entered by the game
  menus           lobby: START -> POKEMON and START -> ITEM, open to input-ready, repeated

Per fixture:
  * warp: frames and clocks from WarpFound2 to the first JoypadOverworld after
    EnterMap (player-visible load; see reference_load_time_measurement), stage fixtures only.
  * budget: frame clocks, VBlank clocks, and idle clocks (CPU halted in DelayFrame,
    VBlank subtracted) per frame. Idle is the CPU headroom.
  * routines: inclusive clocks per call with VBlank subtracted, calls per frame.
  * dispatch: profile_bank_dispatch.DispatchCounter totals and top callers.
  * access: executions of every instruction that addresses the Phase 3 HRAM
    candidates, found by disassembly and checked against the source site count.
Idle and walking windows are reported separately. --seed ticks that many extra
frames in the lobby before the stage is entered (or the window starts), which
moves the RNG and so the layout, trainers and NPC movement.

Wild-area fixtures also report two phases (added 2026-12-10, follow-up plan
section 2), with the meters attached BEFORE the preload instead of after stage
entry:
  * preload: ProcPreloadAssignedWildArea's entry to ProcGenerationEndDoubleSpeed
    (the generator runs in the lobby, hidden behind lobby frames);
  * warp: WarpFound2 to the first JoypadOverworld after EnterMap.
Each phase gives total clocks and frames, VBlank clocks (interrupt), halted
clocks (explicit waits), mainline clocks (the rest), dispatches split by
context (main/vblank), and inclusive clocks per call of the generator routines
in PHASE_ROUTINES. Call counts above 1 for a top-level generator are retries.
--pin-rng writes a CMWC state derived from its value at the preload's entry, so
two builds start generation from the same RNG state. VBlank also calls Random
every frame, so a build whose timing differs can still interleave differently:
the "hashes" block (layout, objects, items, RNG after preload and after warp)
says whether two runs did the same work. Compare only runs whose hashes match.
--tm-inventory writes sTMBitfield before the stage is chosen (the Debug 2
fixture owns every TM and HM, which is not a player's inventory).
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import re
from collections import Counter, defaultdict
from pathlib import Path

from harness import RedRogueHarness
from profile_bank_dispatch import DispatchCounter, lobby_fixture, opcode_length
from source_constants import parse_map_constants

ROOT = Path(__file__).resolve().parents[2]
MAPS = parse_map_constants(ROOT / "constants/map_constants.asm")

ROUTINES = ("VBlank", "PrepareOAMData", "UpdateSound", "TrackPlayTime", "RedrawRowOrColumn",
            "GBCEnhancedRedrawRowOrColumn", "AutoBgMapTransfer", "VBlankCopyBgMap", "VBlankCopy",
            "_UpdateSprites", "UpdateNPCSprite", "CheckSpriteAvailability", "IsObjectHidden",
            "GetCurMapStageClass", "FollowerUpdate", "JoypadOverworld", "RunMapScript",
            "LoadMapData", "DisplayStartMenu", "DisplayPartyMenu", "DisplayListMenuID",
            "HandleMenuInput_")

# Phase 3 candidates: variable -> instruction sites in the source (all `ld a,[x]`,
# `ld [x],a` or `ld hl,x`). The disassembly must find exactly this many.
# Generator entry points and hotspots timed inside the preload and warp phases
# (labels missing from a build are skipped).
PHASE_ROUTINES = ("PCPreloadCave", "CaveDeepLobbyReset", "PFPreloadForest", "PFacPreload",
                  "CemDeepGenerateMaps", "PCFinalizeCave", "CaveDeepAfterFinalize", "PFinalizeForest",
                  "FGArmForestWarp", "ForestDeepAfterFinalize", "PFacFinalize",
                  "FacilityDeepAfterFinalize", "CemDeepFinalizeMap", "PCAutotilePass",
                  "OptionalFacilityFindSpot", "OptionalEncounterPlaceFacility", "PFacPadBlockValid",
                  "HasTMHM", "LoadMapData", "LoadTilesetHeader", "LoadMapHeader",
                  "InitMapSprites", "RunMapScript")

# sTMBitfield patterns (7 bytes = TM01-TM50 then HM01-HM05, bit 0 of byte 0 is
# TM01). "fixture" leaves the Debug 2 fill ($FF x 7) alone.
TM_INVENTORIES = {
    "empty": [0x00] * 7,
    "early": [0x11, 0x00, 0x40, 0x00, 0x00, 0x00, 0x00],
    "late": [0xFF, 0xDF, 0xFF, 0x7F, 0xFF, 0xF7, 0x5F],
    "all": [0xFF] * 7,
}
BALL_ITEMS = {"cave": ("sProcCaveBallItems", 4), "forest": ("sProcForestBallItems", 4),
              "facility": ("sProcFacilityBallItems", 4), "cemetery": ("sProcCemeteryItem", 4)}

ACCESS_VARS = ("wCurSpriteMovement2", "wStageClassCacheMap", "wStageClassCache",
               "wVBlankSavedROMBank", "wDisableVBlankWYUpdate")


def summary(values):
    if not values:
        return {}
    ordered = sorted(values)
    return {"n": len(values), "mean": round(sum(values) / len(values), 1),
            "median": ordered[len(ordered) // 2], "p95": ordered[math.ceil(len(ordered) * .95) - 1],
            "min": ordered[0], "max": ordered[-1]}


class RoutineTimer:
    """Inclusive clocks per call, closed at the real return (SP matched), VBlank subtracted."""

    def __init__(self, h, labels, rom):
        self.h, self.labels, self.rom = h, [l for l in labels if l in h.symbols._symbols], rom
        self.pending = defaultdict(list)
        self.returns = set()
        self.records = defaultdict(list)
        self.vblank = 0
        self._vblank_start = None
        self.enabled = False
        # Calls whose return address holds a direct call/jp into another hooked
        # routine: closed at that routine's entry instead of by a return hook.
        self.chained = defaultdict(list)
        self.unsafe_returns = Counter()
        for name in self.labels:
            h.register_hook(name, lambda _, name=name: self.enter(name))
        if "VBlank" not in self.labels:
            h.register_hook("VBlank", lambda _: self.enter("VBlank"))

    def set_reti(self, addr):
        # VBlank is an interrupt: its "return address" is whatever PC it
        # interrupted. A PyBoy hook placed there can refire forever (measured
        # 2026-12-09: ~400k hits/s at SetCurBank's ret with the LCD off, the
        # frame never ending), so VBlank is closed at its reti instead.
        self.h._register_at((0, addr), self._vblank_exit)

    def _vblank_exit(self, _):
        if self._vblank_start is None:
            return
        start, self._vblank_start = self._vblank_start, None
        elapsed = self.h.cycle_count() - start
        self.vblank += elapsed
        if self.enabled:
            self.records["VBlank"].append(elapsed)

    def enter(self, name):
        h = self.h
        if name == "VBlank":
            self._vblank_start = h.cycle_count()
            return
        sp = h.pyboy.register_file.SP
        now = h.cycle_count()
        here = h.symbols.get(name)
        here = (0 if here[1] < 0x4000 else here[0], here[1])
        # Close calls that returned onto the `call`/`jp` that brought us here.
        waiting = self.chained.get(here)
        if waiting:
            keep = []
            for item in waiting:
                name0, ret_sp, start, vstart, transfer, cost = item
                if ret_sp == sp + (2 if transfer == "call" else 0):
                    self._record(name0, now - cost - start, vstart)
                else:
                    keep.append(item)
            self.chained[here] = keep
        addr = h.pyboy.memory[sp] | h.pyboy.memory[sp + 1] << 8
        key = (0 if addr < 0x4000 else h.read8("hLoadedROMBank"), addr)
        # PyBoy 2.7 can re-fire a hook forever when the instruction run while
        # stepping off another hook lands straight on a hook (measured
        # 2026-12-09: VBlank's `call AutoBgMapTransfer / call VBlankCopyBgMap`
        # wedged a cemetery run with ~186k hits/s at VBlankCopyBgMap). Never
        # put a return hook where its instruction can land on a hook.
        op = self._byte(key, 0)
        hooked = self.h._hook_callbacks
        if op in (0xCD, 0xC3):
            target = self._byte(key, 1) | self._byte(key, 2) << 8
            tkey = (0 if target < 0x4000 else key[0], target)
            if tkey in hooked:
                transfer, cost = ("call", 24) if op == 0xCD else ("jp", 16)
                self.chained[tkey].append((name, sp + 2, now, self.vblank, transfer, cost))
                return
        nxt = (key[0], key[1] + opcode_length(op))
        nxt = (0 if nxt[1] < 0x4000 else key[0], nxt[1])
        branch = None
        if op in (0x18, 0x20, 0x28, 0x30, 0x38):  # jr / jr cc
            rel = self._byte(key, 1)
            branch = key[1] + 2 + (rel - 256 if rel > 127 else rel)
        elif op in (0xC2, 0xCA, 0xD2, 0xDA, 0xC4, 0xCC, 0xD4, 0xDC, 0xCD, 0xC3):
            branch = self._byte(key, 1) | self._byte(key, 2) << 8
        lands = branch is not None and (0 if branch < 0x4000 else key[0], branch) in hooked
        if (op in (0xC9, 0xD9, 0xE9) or op & 0xC7 == 0xC7 or op in (0xC0, 0xC8, 0xD0, 0xD8)
                or nxt in hooked or lands):
            self.unsafe_returns[name] += 1
            return
        self.pending[key].append((name, sp + 2, now, self.vblank))
        if key not in self.returns:
            self.returns.add(key)
            h._register_at(key, lambda _, key=key: self.leave(key))

    def _byte(self, key, offset):
        bank, addr = key
        addr += offset
        index = addr if addr < 0x4000 else bank * 0x4000 + addr - 0x4000
        return self.rom[index]

    def _record(self, name, elapsed, vstart):
        own = elapsed - (self.vblank - vstart)
        if self.enabled:
            self.records[name].append(own)

    def leave(self, key):
        stack = self.pending[key]
        sp = self.h.pyboy.register_file.SP
        while stack and stack[-1][1] == sp:
            name, _, start, vstart = stack.pop()
            self._record(name, self.h.cycle_count() - start, vstart)

    def reset(self):
        self.records = defaultdict(list)

    def report(self, frames):
        out = {name: summary(v) | {"per_frame": round(len(v) / max(frames, 1), 2),
                                    "clocks_per_frame": round(sum(v) / max(frames, 1))}
               for name, v in sorted(self.records.items(), key=lambda kv: -sum(kv[1]))}
        for name, count in self.unsafe_returns.items():
            out.setdefault(name, {})["untimed_calls_unsafe_return"] = count
        return out


class FrameBudget:
    """Frame length, VBlank time and halted (idle) time per frame."""

    def __init__(self, h):
        self.h = h
        self.enabled = False
        self.vblank_total = 0
        self._vstart = None
        self._halt = None
        self.reset()
        h.register_hook("VBlank", self._venter)
        # Not a hook on the halt itself: PyBoy refires a hook on `halt` every 4
        # clocks while halted (measured: 264,753 hits in 60 frames). DelayFrame's
        # entry is 20 clocks (ld a, d8 + ldh) before its halt.
        h.register_hook("DelayFrame", self._halt_enter)
        self.samples = []  # (halt clock, vblank clock) pairs for a sanity check

    def set_reti(self, addr):
        self.h._register_at((0, addr), self._vexit)

    def reset(self):
        self.frame_starts, self.vblank_lengths, self.idle = [], [], []
        self._idle_this_frame = 0

    def _venter(self, _):
        now = self.h.cycle_count()
        # The VBlank interrupt ends DelayFrame's halt: the CPU sat idle from the
        # halt to here. Only VBlank fires in the overworld (measured), so no other
        # interrupt splits the halt.
        if self._halt is not None:
            self._idle_this_frame += now - self._halt
            if self.enabled and len(self.samples) < 20:
                self.samples.append((self._halt, now))
            self._halt = None
        if self.enabled:
            self.frame_starts.append(now)
            self.idle.append(self._idle_this_frame)
        self._idle_this_frame = 0
        self._vstart = now

    def _vexit(self, _):
        if self._vstart is not None:
            length = self.h.cycle_count() - self._vstart
            self.vblank_total += length
            if self.enabled:
                self.vblank_lengths.append(length)
            self._vstart = None

    def _halt_enter(self, _):
        self._halt = self.h.cycle_count() + 20

    def report(self):
        lengths = [b - a for a, b in zip(self.frame_starts, self.frame_starts[1:])]
        frame = summary(lengths)
        idle = self.idle[1:]  # the first entry is a partial frame
        return {"frames": max(len(self.frame_starts) - 1, 0), "frame_clocks": frame,
                "vblank_clocks": summary(self.vblank_lengths), "idle_clocks": summary(idle),
                "idle_zero_frames": sum(1 for x in idle if x <= 0),
                "halt_to_vblank_samples": [b - a for a, b in self.samples]}


def find_access_sites(rom: bytes, symbols, variables):
    """{var: [(bank, addr, kind, routine)]} by decoding from every global label."""
    targets = {symbols.address(v): v for v in variables}
    found = defaultdict(list)
    for bank, entries in symbols._by_bank.items():
        if bank > 0x7F:
            continue
        lo, hi = (0x0000, 0x4000) if bank == 0 else (0x4000, 0x8000)
        globals_ = sorted((a, l) for a, l in entries if "." not in l and lo <= a < hi)
        base = 0 if bank == 0 else bank * 0x4000 - 0x4000
        for index, (start, label) in enumerate(globals_):
            end = globals_[index + 1][0] if index + 1 < len(globals_) else hi
            pc = start
            while pc < end:
                off = base + pc
                if off + 2 >= len(rom):
                    break
                op = rom[off]
                # Two-byte LDH patterns also occur in compressed graphics.
                # Only decode them in the three owners, then check source counts.
                if op in (0xF0, 0xE0) and label in (
                        "UpdateNPCSprite", "GetCurMapStageClass", "ComputeCurMapStageClass"):
                    operand = 0xFF00 | rom[off + 1]
                    if operand in targets:
                        kind = "read" if op == 0xF0 else "write"
                        found[targets[operand]].append((bank, pc, kind, symbols.nearest(bank, pc)))
                elif op in (0xFA, 0xEA, 0x21):
                    operand = rom[off + 1] | rom[off + 2] << 8
                    if operand in targets:
                        kind = {0xFA: "read", 0xEA: "write", 0x21: "ld hl"}[op]
                        found[targets[operand]].append((bank, pc, kind, symbols.nearest(bank, pc)))
                pc += opcode_length(op)
    return found


def source_access_sites(root: Path, variable: str) -> int:
    pattern = re.compile(r"^\s*ldh?\s+(a\s*,\s*\[\s*%s\s*\]|\[\s*%s\s*\]\s*,\s*a|hl\s*,\s*%s\b)" %
                         (variable, variable, variable))
    count = 0
    for folder in ("home", "engine", "custom_functions", "audio", "data", "scripts", "crysaudio"):
        for path in (root / folder).rglob("*.asm"):
            count += sum(1 for line in path.read_text(encoding="utf-8", errors="replace").splitlines()
                         if pattern.match(line))
    return count


class AccessCounter:
    def __init__(self, h, rom, root):
        self.h = h
        self.enabled = False
        self.counts = Counter()
        variables = tuple("h" + v[1:] if "h" + v[1:] in h.symbols._symbols else v
                          for v in ACCESS_VARS)
        self.sites = find_access_sites(rom, h.symbols, variables)
        self.check = {}
        for var in variables:
            expected = source_access_sites(root, var)
            sites = self.sites.get(var, [])
            ok = len(sites) == expected
            self.check[var] = {"found": len(sites), "source": expected, "hooked": ok,
                               "sites": [f"{b:02x}:{a:04x} {k} {r}" for b, a, k, r in sites]}
            if ok:
                for bank, addr, kind, routine in sites:
                    key = (var, kind, routine)
                    h._register_at((bank, addr), lambda _, key=key: self._hit(key))

    def _hit(self, key):
        if self.enabled:
            self.counts[key] += 1

    def reset(self):
        self.counts = Counter()

    def report(self, frames):
        by_var = defaultdict(dict)
        for (var, kind, routine), n in self.counts.items():
            by_var[var][f"{kind} {routine}"] = {"count": n, "per_frame": round(n / max(frames, 1), 2)}
        return dict(by_var)


def make_meters(h, rom, args):
    extra = tuple(x for x in args.extra_routines.split(",") if x)
    timer = RoutineTimer(h, ROUTINES + PHASE_ROUTINES + extra, rom)
    budget = FrameBudget(h)
    dispatch = DispatchCounter(h, rom)
    reti = next(a for a in range(*h.symbols.routine_range("VBlank")[1:]) if rom[a] == 0xD9)
    budget.set_reti(reti)
    timer.set_reti(reti)
    access = AccessCounter(h, rom, args.rom_root)
    return timer, budget, dispatch, access


def step(h, direction, limit=60):
    """One tile; False if blocked or interrupted (battle, text)."""
    before = (h.read8("wXCoord"), h.read8("wYCoord"))
    start = h.pyboy.frame_count
    h.pyboy.button_press(direction)
    moved = False
    for _ in range(limit):
        h.tick()
        if (h.read8("wXCoord"), h.read8("wYCoord")) != before:
            moved = True
            break
    h.pyboy.button_release(direction)
    if not moved:
        return None
    for _ in range(120):
        if h.read8("wWalkCounter") == 0:
            break
        h.tick()
    return h.pyboy.frame_count - start


def in_battle(h):
    return h.read8("hIsInBattle") != 0


def pick_patrol(h):
    """A back-and-forth pair that works from here; restores the position."""
    for a, b in (("right", "left"), ("left", "right"), ("down", "up"), ("up", "down")):
        here = (h.read8("wXCoord"), h.read8("wYCoord"))
        if step(h, a) is None or in_battle(h):
            continue
        if step(h, b) is not None and (h.read8("wXCoord"), h.read8("wYCoord")) == here:
            return a, b
    return None


class Warp:
    def __init__(self, h):
        self.h = h
        self.start = None
        self.entered = False
        self.result = None
        h.register_hook("WarpFound2", self._start)
        h.register_hook("EnterMap", self._enter)
        h.register_hook("JoypadOverworld", self._joypad)

    def _start(self, _):
        if self.result is None:
            self.start = (self.h.pyboy.frame_count, self.h.cycle_count())
            self.entered = False

    def _enter(self, _):
        if self.start:
            self.entered = True

    def _joypad(self, _):
        if self.start and self.entered and self.result is None:
            f, c = self.start
            self.result = {"frames": self.h.pyboy.frame_count - f, "clocks": self.h.cycle_count() - c}


def sha(values) -> str:
    return hashlib.sha1(bytes(values)).hexdigest()[:12]


def rng_state(h):
    return h.read_bytes("wRandomTable", 10) + [h.read8("hRandomAdd"), h.read8("hRandomSub")]


def pin_rng(h, value):
    """A legal CMWC state from `value`: index 1..8, carry < 253, any q bytes."""
    import random
    r = random.Random(value)
    h.write8("wRandomIndex", 1 + r.randrange(8))
    h.write8("wRandomCarry", r.randrange(253))
    base = h.address("wRandomQ")
    for i in range(8):
        h.pyboy.memory[base + i] = r.randrange(256)
    h.write8("hRandomAdd", r.randrange(256))
    h.write8("hRandomSub", r.randrange(256))


class Phases:
    """Preload and warp windows over the shared meters (see the module docstring)."""

    def __init__(self, h, timer, budget, dispatch, pin):
        self.h, self.timer, self.budget, self.dispatch, self.pin = h, timer, budget, dispatch, pin
        self.extra = set(timer.labels) - set(ROUTINES)
        self.active = None
        self.entered = False
        self.results = {}
        self.hashes = {}
        h.register_hook("ProcPreloadAssignedWildArea", self._preload)
        h.register_hook("ProcGenerationEndDoubleSpeed", self._gen_end)
        h.register_hook("WarpFound2", self._warp)
        h.register_hook("EnterMap", self._enter)
        h.register_hook("JoypadOverworld", self._joypad)

    def _start(self, name):
        for m in (self.timer, self.budget, self.dispatch):
            m.reset()
            m.enabled = True
        self.active = name
        self.start = (self.h.pyboy.frame_count, self.h.cycle_count(), self.budget.vblank_total)

    def _stop(self):
        name, self.active = self.active, None
        for m in (self.timer, self.budget, self.dispatch):
            m.enabled = False
        f0, c0, v0 = self.start
        clocks = self.h.cycle_count() - c0
        frames = self.h.pyboy.frame_count - f0
        vblank = self.budget.vblank_total - v0
        halted = sum(self.budget.idle)
        disp = self.dispatch.report(20)
        self.results[name] = {
            "clocks": clocks, "frames": frames, "vblank_clocks": vblank, "halted_clocks": halted,
            "mainline_clocks": clocks - vblank - halted,
            "dispatch_by_kind": disp["by_kind"], "dispatch_top": disp["top_by_overhead"],
            "routines": {k: v for k, v in self.timer.report(max(frames, 1)).items()
                         if k in PHASE_ROUTINES or k in self.extra},
        }
        self.hashes[f"rng_after_{name}"] = sha(rng_state(self.h))

    def _preload(self, _):
        if "preload" in self.results or self.active:
            return
        if self.pin is not None:
            pin_rng(self.h, self.pin)
        self.hashes["rng_before_preload"] = sha(rng_state(self.h))
        self._start("preload")

    def _gen_end(self, _):
        if self.active == "preload":
            self._stop()

    def _warp(self, _):
        if "warp" not in self.results and self.active is None and "preload" in self.results:
            self.entered = False
            self._start("warp")

    def _enter(self, _):
        if self.active == "warp":
            self.entered = True

    def _joypad(self, _):
        if self.active == "warp" and self.entered:
            self._stop()

    def layout_hashes(self, fx):
        h = self.h
        objects = []
        s1, s2 = h.address("wSpriteStateData1"), h.address("wSpriteStateData2")
        for slot in range(16):
            objects += [h.pyboy.memory[s1 + slot * 16], h.pyboy.memory[s2 + slot * 16 + 4],
                        h.pyboy.memory[s2 + slot * 16 + 5]]
        label, n = BALL_ITEMS[fx]
        items = h.read_sram_bytes(label, n, h.symbols.get(label)[0])
        self.hashes.update(layout=sha(h.read_bytes("wOverworldMap", 1300)), objects=sha(objects),
                           items=sha(items), item_ids=items)


def run(args):
    rom = (args.rom_root / "pokeblue_debug.gbc").read_bytes()
    h = RedRogueHarness(args.rom_root, args.output, cgb_mode=args.cgb)
    out = {"rom_sha256": hashlib.sha256(rom).hexdigest(), "mode": "CGB" if args.cgb else "DMG",
           "fixture": args.fixture, "seed": args.seed}
    out["harness_sha1"] = hashlib.sha1(Path(__file__).read_bytes()).hexdigest()[:12]
    out["sym_sha1"] = hashlib.sha1((args.rom_root / "pokeblue_debug.sym").read_bytes()).hexdigest()[:12]
    out["args"] = {"pin_rng": args.pin_rng, "tm_inventory": args.tm_inventory, "frames": args.frames}
    try:
        warp = phases = meters = None
        fx = args.fixture
        if fx.startswith("lobby") or fx == "menus":
            ns = argparse.Namespace(follower=fx == "lobby_crowded", checkpoint=fx == "lobby_crowded",
                                    crowded=fx == "lobby_crowded",
                                    spot="crowded_counter" if fx == "lobby_crowded" else "entrance")
            lobby_fixture(h, ns)
            h.tick(args.seed)
        elif fx in ("cave", "forest", "facility", "cemetery"):
            h.boot_to_lobby(encounter_kind=4, wild_type=fx)
            if args.tm_inventory != "fixture":
                label = "sTMBitfield"
                bank = h.symbols.get(label)[0]
                h.write_sram_bytes(label, TM_INVENTORIES[args.tm_inventory], bank)
                out["tm_inventory"] = {"name": args.tm_inventory, "sram_bank": bank,
                                       "readback": h.read_sram_bytes(label, 7, bank)}
            h.tick(60 + args.seed)
            # The lobby rolls the stage event with Random, so any cycle change
            # re-rolls it; an armed Burglar's arrival text then stalls the
            # fixture (measured 2026-12-09). Pin "no event" for every build.
            h.write8("wStageEvent", 0)
            warp = Warp(h)
            meters = make_meters(h, rom, args)
            phases = Phases(h, meters[0], meters[1], meters[2], args.pin_rng)
            map_id = {"cave": "PROCEDURAL_CAVE_1", "forest": "PROCEDURAL_FOREST",
                      "facility": "PROCEDURAL_FACILITY", "cemetery": "PROCEDURAL_CEMETERY_1"}[fx]
            h.preload_and_enter_wild_area(MAPS[map_id], fx)
        else:
            h.boot_to_lobby()
            h.tick(60 + args.seed)
            warp = Warp(h)
            map_id = {"route1": "ROUTE_1", "gym": "CERULEAN_GYM"}[fx]
            h.enter_stage_door1(MAPS[map_id], description=fx)
        if warp:
            out["warp"] = warp.result
        if phases:
            phases.layout_hashes(fx)
            out["phases"] = phases.results
            out["hashes"] = phases.hashes
        out["map"] = h.read8("hCurMap")
        out["xy"] = (h.read8("wXCoord"), h.read8("wYCoord"))
        h.wait_until(lambda: not in_battle(h), "no battle", 600)

        if meters is None:
            meters = make_meters(h, rom, args)
        timer, budget, dispatch, access = meters
        out["access_check"] = access.check

        def window(name, action):
            for m in meters:
                m.reset()
                m.enabled = True
            extra = action()
            for m in meters:
                m.enabled = False
            b = budget.report()
            frames = max(b["frames"], 1)
            out[name] = {"budget": b, "routines": timer.report(frames), "dispatch": dispatch.report(15),
                         "access": access.report(frames)} | (extra or {})

        if fx == "menus":
            def menus():
                res = {}
                # START menu: POKEMON is item 1, ITEM is item 2. The menu remembers its
                # cursor, so set the remembered item instead of pressing down (relative
                # presses drifted onto SAVE/OPTION and hung the run).
                for menu, item, handler in (("party", 1, "StartMenu_Pokemon"), ("bag", 2, "StartMenu_Item")):
                    opens = []
                    entered = h.hook_flag(handler)
                    for _ in range(args.trials):
                        h.write8("wBattleAndStartSavedMenuItem", item)
                        h.tap("start", 2)
                        h.wait_until(lambda: h.read8("hJoyIgnore") == 0, "start menu", 120)
                        h.tick(20)
                        ready = {"f": None}
                        f0 = h.pyboy.frame_count

                        def mark(_):
                            if ready["f"] is None and h.pyboy.frame_count - f0 > 2:
                                ready["f"] = h.pyboy.frame_count - f0
                        h.register_hook("HandleMenuInput_", mark)
                        h.tap("a", 2)
                        for _ in range(300):
                            h.tick()
                            if ready["f"] is not None:
                                break
                        h.unregister_hook("HandleMenuInput_", mark)
                        opens.append(ready["f"])
                        for _ in range(4):
                            h.tap("b", 2)
                            h.tick(30)
                    h.unhook_flag(handler, entered)
                    res[menu] = summary([x for x in opens if x is not None]) | {
                        "all": opens, "handler_entries": entered["count"]}
                return {"open_to_input_frames": res}
            window("menus", menus)
        else:
            window("idle", lambda: h.tick(args.frames))
            patrol = pick_patrol(h)
            out["patrol"] = patrol

            def walking():
                tiles, interrupted = [], None
                f0 = h.pyboy.frame_count
                while patrol and h.pyboy.frame_count - f0 < args.frames:
                    for d in patrol:
                        t = step(h, d)
                        if t is None or in_battle(h):
                            interrupted = f"{d} at {h.read8('wXCoord')},{h.read8('wYCoord')}"
                            break
                        tiles.append(t)
                    if interrupted:
                        break
                return {"frames_per_tile": summary(tiles), "interrupted": interrupted}
            if patrol:
                window("walking", walking)
        assert not h.hook_errors, h.hook_errors[:2]
    finally:
        h.close()
    return out


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--rom-root", type=Path, default=ROOT)
    p.add_argument("--output", type=Path, required=True)
    p.add_argument("--fixture", required=True,
                   choices=("lobby_crowded", "lobby_sparse", "route1", "gym", "cave", "forest",
                            "facility", "cemetery", "menus"))
    p.add_argument("--seed", type=int, default=0)
    p.add_argument("--cgb", action="store_true")
    p.add_argument("--frames", type=int, default=600, help="frames per idle/walking window")
    p.add_argument("--trials", type=int, default=10, help="menu opens per menu")
    p.add_argument("--pin-rng", type=int, default=None,
                   help="wild areas: CMWC state derived from this value at the preload's entry")
    p.add_argument("--tm-inventory", default="fixture", choices=("fixture",) + tuple(TM_INVENTORIES),
                   help="wild areas: sTMBitfield before the stage is chosen")
    p.add_argument("--tag", default="", help="suffix for the output file name")
    p.add_argument("--extra-routines", default="",
                   help="comma-separated labels to time inside the phases as well")
    args = p.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    out = run(args)
    name = f"{args.fixture}_{'cgb' if args.cgb else 'dmg'}_s{args.seed}{args.tag}"
    (args.output / f"{name}.json").write_text(json.dumps(out, indent=1, default=list) + "\n")
    b = out.get("idle", out.get("menus", {})).get("budget", {})
    ph = {k: (v["mainline_clocks"], v["frames"]) for k, v in out.get("phases", {}).items()}
    print(name, "phases", ph, "hashes", {k: v for k, v in out.get("hashes", {}).items() if k != "item_ids"})
    print(name, "warp", out.get("warp"), "idle", b.get("idle_clocks", {}).get("mean"),
          "frame", b.get("frame_clocks", {}).get("mean"),
          "access_ok", all(v["hooked"] for v in out["access_check"].values()))


if __name__ == "__main__":
    main()
