#!/usr/bin/env python3
"""The public release's patch check (release audit sign-off, "verified public patch").

Applies a BPS patch offline to a clean base ROM, checks the BPS source, target
and patch CRC32s, and compares the result with the qualified ROM byte for byte:

    python3 tools/release_patch_check.py PATCH.bps CLEAN_RED.gb QUALIFIED_pokered.gbc [--write OUT.gbc]

Exit 0 only when every CRC holds and the patched bytes equal the qualified ROM.
Then boot the --write output (or the qualified ROM, being identical) to finish
the check. The playtest patcher's red patch was found to target the Debug ROM
(release audit, 2026-12-04), which is exactly what this catches.
"""
from __future__ import annotations

import argparse
import hashlib
import sys
import zlib
from pathlib import Path


class PatchError(Exception):
    pass


def _number(data: bytes, pos: int) -> tuple[int, int]:
    value, shift = 0, 1
    while True:
        if pos >= len(data):
            raise PatchError("truncated patch")
        byte = data[pos]
        pos += 1
        value += (byte & 0x7F) * shift
        if byte & 0x80:
            return value, pos
        shift <<= 7
        value += shift


def apply_bps(patch: bytes, source: bytes) -> bytes:
    if patch[:4] != b"BPS1":
        raise PatchError("not a BPS patch")
    footer = patch[-12:]
    src_crc, tgt_crc, patch_crc = (int.from_bytes(footer[i:i + 4], "little") for i in (0, 4, 8))
    if zlib.crc32(patch[:-4]) != patch_crc:
        raise PatchError("patch CRC32 mismatch: the patch file is damaged")
    if zlib.crc32(source) != src_crc:
        raise PatchError(f"base ROM CRC32 {zlib.crc32(source):08x}, the patch expects {src_crc:08x}: wrong base ROM")
    pos = 4
    _src_size, pos = _number(patch, pos)
    tgt_size, pos = _number(patch, pos)
    meta_size, pos = _number(patch, pos)
    pos += meta_size
    end = len(patch) - 12
    out = bytearray()
    src_rel = tgt_rel = 0
    while pos < end:
        n, pos = _number(patch, pos)
        command, length = n & 3, (n >> 2) + 1
        if command == 0:                      # SourceRead
            out += source[len(out):len(out) + length]
        elif command == 1:                    # TargetRead
            out += patch[pos:pos + length]
            pos += length
        else:
            offset, pos = _number(patch, pos)
            offset = (-1 if offset & 1 else 1) * (offset >> 1)
            if command == 2:                  # SourceCopy
                src_rel += offset
                out += source[src_rel:src_rel + length]
                src_rel += length
            else:                             # TargetCopy (may overlap itself)
                tgt_rel += offset
                for _ in range(length):
                    out.append(out[tgt_rel])
                    tgt_rel += 1
    if len(out) != tgt_size:
        raise PatchError(f"target size {len(out)}, the patch says {tgt_size}")
    if zlib.crc32(out) != tgt_crc:
        raise PatchError("target CRC32 mismatch")
    return bytes(out)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("patch", type=Path)
    parser.add_argument("base", type=Path, help="the clean base ROM the public is told to use")
    parser.add_argument("qualified", type=Path, help="the qualified ROM, e.g. the release candidate's pokered.gbc")
    parser.add_argument("--write", type=Path, help="also write the patched bytes here, to boot them")
    args = parser.parse_args()
    try:
        out = apply_bps(args.patch.read_bytes(), args.base.read_bytes())
    except PatchError as error:
        print(f"FAIL: {error}")
        return 1
    want = args.qualified.read_bytes()
    print(f"patched: {len(out)} B, sha256 {hashlib.sha256(out).hexdigest()}")
    print(f"qualified: {len(want)} B, sha256 {hashlib.sha256(want).hexdigest()}")
    if args.write:
        args.write.write_bytes(out)
        print(f"written: {args.write}")
    if out != want:
        diff = sum(a != b for a, b in zip(out, want)) + abs(len(out) - len(want))
        print(f"FAIL: the patched ROM differs from {args.qualified} in {diff} bytes")
        return 1
    print("PASS: the patched ROM is the qualified ROM, byte for byte")
    return 0


if __name__ == "__main__":
    sys.exit(main())
