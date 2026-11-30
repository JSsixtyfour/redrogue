"""Replace an already-imported song with a composer's new version, in place.

    make replace_music MID=path/to/song.mid NAME=SongName [KIT_ASM=path/to/converted-song.asm]
    make replace_music ASM=path/to/song.asm NAME=SongName

The song keeps its file (crysaudio/music/imported/<name>.asm), label
Music_<Name>, song id, Music table row and pinned section, so every caller and
route that played the old version plays the new one. import_music.py only adds
new songs; this is its counterpart for updates. Steps:
  1. converts with import_music.convert_one (the kit's own convert.ps1, only the
     label differs). With KIT_ASM (the bundle's converted-song.asm) it checks the
     result is the same song the composer heard, line for line, ignoring
     comments and the Music_KitPreview label, and stops if it is not
  2. keeps the smaller of that and song_optimize.py's lossless rewrite
  3. writes the file, builds all three ROMs, and checks the section stayed in
     its bank in every map. Sections pinned after it in the same bank may shift
     by the size change (listed); any section that changes bank is a failure
  4. if the song was optimized, proves the rewrite plays the same music: builds a
     kit test ROM of each (tools/music_kit/out/RedRogueMusicTester, from
     `make music_kit`) and runs song_audio_compare.py over 18,000 frames
On any failure the song file is restored (rebuild the ROMs afterwards).

Runs under WSL (needs powershell.exe interop and the repo's rgbds). Build all
three ROMs first: the before-placements are read from their maps.
"""

import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import import_music as im  # noqa: E402
import make_music_kit  # noqa: E402
import song_placement  # noqa: E402

KIT_ENGINE = os.path.join(HERE, "out", "RedRogueMusicTester", "_engine")
KIT_LABEL = "Music_KitPreview"
COMPARE_FRAMES = 18000


def die(msg):
    sys.exit("replace_music: " + msg)


def body(text):
    """Song lines without comments, normalised line ends."""
    return [l for l in text.replace("\r\n", "\n").split("\n") if not l.lstrip().startswith(";")]


def kit_rom(song_text, label, out_gbc, tmp):
    """Build a kit test ROM that plays `song_text` on its title screen."""
    src = os.path.join(tmp, os.path.basename(out_gbc)[:-4] + ".asm")
    with open(src, "w", newline="\n") as f:
        f.write(song_text.replace(label, KIT_LABEL))
    cmd = ["powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File",
           make_music_kit.winpath(os.path.join(KIT_ENGINE, "convert.ps1")), make_music_kit.winpath(src),
           "-NoLaunch", "-NoBundle", "-OutAsm", make_music_kit.winpath(src[:-4] + "_out.asm")]
    p = subprocess.run(cmd, text=True, errors="replace", capture_output=True)
    if p.returncode:
        raise RuntimeError("kit ROM build failed:\n" + p.stdout[-2000:] + p.stderr[-2000:])
    shutil.copy(os.path.join(KIT_ENGINE, "output", "test.gbc"), out_gbc)
    shutil.copy(os.path.join(KIT_ENGINE, "output", "test.map"), out_gbc[:-4] + ".map")


def main():
    args = [a for a in sys.argv[1:]]
    if len(args) not in (2, 3) or not args[0] or not args[1]:
        die("usage: make replace_music MID=song.mid NAME=SongName [KIT_ASM=converted-song.asm]")
    src, name = os.path.abspath(args[0]), args[1]
    kit_asm = os.path.abspath(args[2]) if len(args) == 3 and args[2] else None
    os.chdir(REPO)
    label = "Music_" + name
    song_rel = "%s/%s.asm" % (im.IMPORT_DIR, name.lower())
    section = "Song " + name
    for path in (src, song_rel) + ((kit_asm,) if kit_asm else ()):
        if not os.path.isfile(path):
            die("no such file: %s" % path)
    if os.path.splitext(src)[1].lower() not in (".mid", ".midi", ".asm"):
        die("expected a .mid or .asm file, got %s" % src)
    if ('"%s"' % section) not in open("audio.asm").read():
        die("no SECTION %r in audio.asm; is %s a new song? Use make import_music" % (section, name))
    maps = [m for m in im.MAPS if os.path.exists(m)]
    if len(maps) != len(im.MAPS):
        die("need all three maps (make red blue blue_debug): missing %s" % [m for m in im.MAPS if m not in maps])
    before = {m: song_placement.placements(m) for m in maps}
    for m in maps:
        if section not in before[m]:
            die("%s has no section %r; rebuild the ROMs" % (m, section))

    old_text = open(song_rel).read()
    old_size = im.song_size(song_rel)

    # 1. convert, and check against what the composer heard
    text = im.convert_one(src, label)
    if kit_asm:
        kit = open(kit_asm).read().replace(KIT_LABEL, label)
        if body(kit) != body(text):
            die("the converted song differs from %s (the composer's kit build). The kit and this tree's "
                "converter disagree; don't import until that is understood." % kit_asm)
        print("replace_music: converted song matches the composer's kit build line for line")

    # 2. optimize
    tmp_all = os.path.join(im.HERE, "output", "import_%s_all.asm" % name.lower())
    with open(tmp_all, "w", newline="\n") as f:
        f.write(text)
    converted_text, converted_size = text, im.song_size(tmp_all)
    text, size = im.optimized(text, converted_size, tmp_all)
    print("replace_music: %s was %d B, now %d B (%+d)" % (label, old_size, size, size - old_size))

    # 3. write, build, check placement
    with open(song_rel, "w", newline="\n") as f:
        f.write(text)
    try:
        print("replace_music: building all ROMs")
        p = subprocess.run(["make", "pokered.gbc", "pokeblue.gbc", "pokeblue_debug.gbc"], text=True, capture_output=True)
        if p.returncode:
            raise RuntimeError(p.stdout[-3000:] + p.stderr[-3000:])
        for m in maps:
            after = song_placement.placements(m)
            was, now = before[m][section], after.get(section)
            print("  %s: %r bank $%02X $%04X -> %s" % (m, section, was[0], was[1],
                                                      now and "bank $%02X $%04X" % now))
            if not now or now[0] != was[0]:
                raise RuntimeError("%s: %r changed bank" % (m, section))
            for mv_name, mv_was, mv_now in song_placement.unchanged_except(before[m], after, {section}):
                if mv_now is None or mv_now[0] != mv_was[0]:
                    raise RuntimeError("%s: %r changed bank (%s -> %s)" % (m, mv_name, mv_was, mv_now))
                print("    shifted in bank $%02X: %r $%04X -> $%04X" % (mv_was[0], mv_name, mv_was[1], mv_now[1]))

        # 4. the optimized rewrite must play the same music as the converted song
        if text is not converted_text:
            if not os.path.isfile(os.path.join(KIT_ENGINE, "convert.ps1")):
                raise RuntimeError("no kit at %s to prove the optimized song (run make music_kit)" % KIT_ENGINE)
            with tempfile.TemporaryDirectory(dir=os.path.join(im.HERE, "output")) as tmp:
                a, b = os.path.join(tmp, "converted.gbc"), os.path.join(tmp, "optimized.gbc")
                kit_rom(converted_text, label, a, tmp)
                kit_rom(text, label, b, tmp)
                p = subprocess.run([sys.executable, os.path.join(HERE, "song_audio_compare.py"), a, b,
                                    "--frames", str(COMPARE_FRAMES)], text=True, capture_output=True)
                print(p.stdout, end="")
                if p.returncode:
                    raise RuntimeError("optimized song does not play the same music:\n" + p.stdout + p.stderr)
    except BaseException as e:
        with open(song_rel, "w", newline="\n") as f:
            f.write(old_text)
        die("replace failed, %s restored (rebuild with make red blue blue_debug):\n%s" % (song_rel, e))

    print("replace_music: done. %s %d -> %d B; section stayed in its bank in all three ROMs." % (label, old_size, size))
    print("  ROM_BIBLE.md: measure the bank's free space with `make space` (or the map's EMPTY line) and")
    print("  write the dated entry; then: make smoke TEST='*crysaudio*' / '*battle_music*' / '*debug_sound_test*'")


if __name__ == "__main__":
    main()
