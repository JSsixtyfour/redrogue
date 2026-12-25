# The release Red ROM and the Debug ROM (built with _BLUE _DEBUG) are the only
# builds. Release Blue was retired on 2026-12-22; retired_blue lists its old
# outputs so `make tidy` still removes them from existing trees.
roms := \
	pokered.gbc \
	pokeblue_debug.gbc
default_roms := $(roms)
patches := \
	pokered.patch

rom_obj := \
	audio.o \
	home.o \
	main.o \
	maps.o \
	ram.o \
	text.o \
	gfx/pics.o \
	gfx/sprites.o \
	gfx/tilesets.o

pokered_obj        := $(rom_obj:.o=_red.o)
pokeblue_debug_obj := $(rom_obj:.o=_blue_debug.o)
# Optional workbench: only main.asm differs; keep its object and ROM separate
# so building this can never leave the tuner in an ordinary debug build.
pokeblue_debug_ball_colors_obj := $(subst main_blue_debug.o,main_blue_debug_ball_colors.o,$(pokeblue_debug_obj))
# The release Red ROM with Palm's three starter key items drawn at random; only
# maps.asm differs (engine/events/random_key_items.asm). Not in the default build.
pokerandom_obj := $(subst maps_red.o,maps_red_random.o,$(pokered_obj))
optional_roms := pokeblue_debug_ball_colors.gbc pokerandom.gbc
pokered_vc_obj     := $(rom_obj:.o=_red_vc.o)
retired_blue := pokeblue.gbc pokeblue.sym pokeblue.map pokeblue_buildid.o \
	pokeblue.patch pokeblue_vc.gbc pokeblue_vc.sym pokeblue_vc.map pokeblue_vc_buildid.o \
	vc/pokeblue.constants.sym $(rom_obj:.o=_blue.o) $(rom_obj:.o=_blue_vc.o)


### Build tools

ifeq (,$(shell command -v sha1sum 2>/dev/null))
SHA1 := shasum
else
SHA1 := sha1sum
endif

RGBDS ?=
RGBASM  ?= $(RGBDS)rgbasm
RGBFIX  ?= $(RGBDS)rgbfix
RGBGFX  ?= $(RGBDS)rgbgfx
RGBLINK ?= $(RGBDS)rgblink

RGBASMFLAGS  ?= -Weverything -Wtruncation=1
RGBLINKFLAGS ?= -Weverything -Wtruncation=1
RGBFIXFLAGS  ?= -Weverything
RGBGFXFLAGS  ?= -Weverything


### Build targets

.SUFFIXES:
.SECONDEXPANSION:
.PRECIOUS:
.SECONDARY:
.PHONY: \
	all \
	all_roms \
	red \
	debug \
	blue_debug \
	ball_colors \
	test_ball_colors \
	randomitem \
	test_randomitem \
	red_vc \
	clean \
	tidy \
	compare \
	smoke \
	integration \
	audit \
	audits_long \
	space \
	ai_scenarios \
	ai_benchmark \
	autoplay \
	compare_builds 	nightly \
	sram_fuzz \
	balance_report \
	release \
	release-skip \
	public_patch \
	public_site \
	save_schema \
	save_converter \
	music_kit \
	import_music \
	replace_music \
	tools

all: $(default_roms)
all_roms: $(roms)
red:        pokered.gbc
debug:      pokeblue_debug.gbc
blue_debug: pokeblue_debug.gbc
ball_colors: pokeblue_debug_ball_colors.gbc
test_ball_colors: pokeblue_debug_ball_colors.gbc
	REDROGUE_BALL_COLORS_ROM=pokeblue_debug_ball_colors python3 tools/pyboy_smoke/test_debug_ball_colors.py
randomitem: pokerandom.gbc
test_randomitem: pokerandom.gbc
	REDROGUE_RANDOM_ITEM_ROM=pokerandom python3 tools/pyboy_smoke/test_random_key_items.py
red_vc:     pokered.patch

clean: tidy
	find gfx \
	     \( -iname '*.1bpp' \
	        -o -iname '*.2bpp' \
	        -o -iname '*.pic' \
	        -o -iname '*.lz' \
	        -o -iname '*.dim' \
	        -o -iname '*.sgb.tilemap' \
	        -o -ipath 'gfx/fullscreen/*.tilemap' \) \
	     -delete

tidy:
	$(RM) $(roms) \
	      $(roms:.gbc=.sym) \
	      $(roms:.gbc=.map) \
	      $(patches) \
	      $(patches:.patch=_vc.gbc) \
	      $(patches:.patch=_vc.sym) \
	      $(patches:.patch=_vc.map) \
	      $(patches:%.patch=vc/%.constants.sym) \
	      $(pokered_obj) \
	      $(pokered_vc_obj) \
	      $(pokeblue_debug_obj) \
	      $(retired_blue) \
	      $(roms:.gbc=_buildid.o) \
	      $(optional_roms) $(optional_roms:.gbc=.sym) $(optional_roms:.gbc=.map) \
	      $(optional_roms:.gbc=_buildid.o) main_blue_debug_ball_colors.o maps_red_random.o \
	      $(patches:.patch=_vc_buildid.o) \
	      $(depfiles) \
	      rgbdscheck.o
	$(MAKE) clean -C tools/

compare: $(roms) $(patches)
	@$(SHA1) -c roms.sha1

tools:
	$(MAKE) -C tools/

# Runs from a synced copy on WSL's own filesystem, ~1.7x faster than /mnt/c
# (tools/smoke_mirror.py). REDROGUE_SMOKE_MIRROR=0 runs in place. Several tests
# also check the Red ROM, so it is built too.
smoke: pokered.gbc pokeblue_debug.gbc
	python3 tools/smoke_mirror.py $(if $(TEST),--test '$(TEST)')

# The composer's music test kit (tools/music_kit, MUSIC_TEST_KIT_PLAN.md). Needs
# WSL interop (powershell.exe). The kit rebuilds the debug ROM (FIGHT 2); both
# maps feed the import budget.
music_kit: pokered.gbc pokeblue_debug.gbc
	python3 tools/music_kit/make_music_kit.py

# Import the composer's finished song: make import_music MID=song.mid NAME=SongName
# (or ASM=song.asm for a native Crystal-format song)
import_music: pokered.gbc pokeblue_debug.gbc
	python3 tools/music_kit/import_music.py '$(or $(MID),$(ASM))' '$(NAME)'

# Replace an imported song with a new version in place (same id, label, pinned section):
# make replace_music MID=song.mid NAME=SongName [KIT_ASM=bundle/converted-song.asm]
replace_music: pokered.gbc pokeblue_debug.gbc
	python3 tools/music_kit/replace_music.py '$(or $(MID),$(ASM))' '$(NAME)' '$(KIT_ASM)'

integration: pokeblue_debug.gbc
	python3 tools/pyboy_smoke/run_integration.py

# Build, smoke-test and send the debug ROM to the playtest bot (tools/release.py).
# Refuses uncommitted or unpushed work. make release-skip accepts the blank/default
# answers; RELEASE_ARGS=--dry-run does everything but send.
release:
	python3 tools/release.py $(RELEASE_ARGS)

release-skip: override RELEASE_ARGS += --skip-prompts
release-skip: release

# The public release's BPS patches and GitHub Release package (tools/public_patch.py): one patch
# per clean base, each giving the release Red ROM. PUBLIC_ROM: the frozen candidate's pokered.gbc.
# PUBLIC_BASES: clean Red/Blue/Yellow (UE) paths, space-separated (pret/pokered's make red and
# make blue, pret/pokeyellow's make). VERSION: e.g. 1.0.0. PUBLIC_SHA256: the audit's qualified hash.
public_patch:
	python3 tools/public_patch.py --rom '$(PUBLIC_ROM)' $(foreach b,$(PUBLIC_BASES),--base '$(b)') --version '$(VERSION)' \
	$(if $(PUBLIC_SHA256),--expect-sha256 $(PUBLIC_SHA256))

# Add a public package to the play page (patching + save converter): the redrogue-play repo
# beside this one (tools/public_site.py). PACKAGE: builds/public/RedRogue_<version>_<commit>.
# NOTES: the page's "What's new" text. Then commit and push redrogue-play.
public_site:
	python3 tools/public_site.py '$(PACKAGE)' $(if $(PUBLIC_SITE),--site '$(PUBLIC_SITE)') $(if $(NOTES),--notes '$(NOTES)')

# The save layout against tools/save_schemas/schema_<SAVE_SCHEMA_ID>.json: fails if a saved
# field moved without a schema bump, or a persisted SRAM label has no policy
# (SAVE_COMPATIBILITY_RUNBOOK.md in Red Rogue Files).
save_schema: pokeblue_debug.gbc
	python3 tools/save_schema.py check

# Build the patch page's save converter (tools/save_compat/build_package.py) and run its Node
# tests. SAVE_FIXTURES=<dir of untagged .sav from saves.py make> adds real-save cases.
save_converter:
	@mkdir -p $(BUILD_DIR)/save_pkg
	RR_SAVE_PACKAGE=$(BUILD_DIR)/save_pkg/$$(python3 tools/save_compat/build_package.py --out $(BUILD_DIR)/save_pkg) \
	$(if $(SAVE_FIXTURES),RR_SAVE_FIXTURES=$(SAVE_FIXTURES)) node --test tools/save_compat/converter/test_engine.js

# Static audits (bank/call/clobber, stack, SRAM, text traps) against the built
# .sym/.map of both ROMs. Fails on any bug-level finding not triaged into
# tools/static_audit/allowlist.txt. INFO=1 also prints info-level findings.
# Also fails when data/trainers/band_pools.asm is not what PARTY_ROSTER.md generates,
# and runs the slow source-only test modules that `make smoke` skips
# (SOURCE_ONLY_MODULES in tools/pyboy_smoke/run_smoke.py).
# Also fails when tools/corpus/moveset_catalog.tsv breaks a set rule, drops a
# coverage cell, or no longer matches movesets.asm (tools/catalog_audit.py).
AUDIT_ROMS ?= $(roms:.gbc=)
audit: $(addsuffix .gbc,$(AUDIT_ROMS))
	python3 tools/gen_party_roster.py --check
	python3 tools/gen_ai_boom_species.py --check
	python3 tools/gen_ai_crit_species.py --check
	python3 tools/gen_ai_guess_learnset.py --check
	python3 tools/gen_evolution_doc.py --check
	python3 tools/catalog_audit.py
	python3 tools/audit_end_battle_text.py
	python3 tools/audit_text_columns.py
	python3 tools/pyboy_smoke/audit_wram_overlaps.py
	python3 tools/static_audit/test_rules.py
	python3 tools/static_audit/run_all.py $(foreach rom,$(AUDIT_ROMS),--rom $(rom)) $(if $(INFO),--info)
	python3 tools/pyboy_smoke/run_smoke.py --source-only

# Per-bank free space (total and largest gap, min across both ROMs) and what moved,
# both relative to the previous `make space` run. SPACE_ARGS passes extra flags, e.g.
# SPACE_ARGS='--all' or SPACE_ARGS='--min-free ROM0=64'.
space: pokered.gbc pokeblue_debug.gbc
	@mkdir -p $(BUILD_DIR)
	python3 tools/space_report.py pokered.map pokeblue_debug.map \
		--compare $(BUILD_DIR)/space_last.json --save $(BUILD_DIR)/space_last.json $(SPACE_ARGS)
	python3 tools/sym_diff.py $(BUILD_DIR)/space_last_debug.sym pokeblue_debug.sym
	cp pokeblue_debug.sym $(BUILD_DIR)/space_last_debug.sym

# Slow standalone regression guards registered in tools/pyboy_smoke/audits.json (not in smoke).
# AUDITS='*cave*' narrows the set.
audits_long: pokeblue_debug.gbc
	python3 tools/pyboy_smoke/run_audits.py $(if $(AUDITS),--only '$(AUDITS)')

ai_scenarios: pokeblue_debug.gbc
	python3 tools/pyboy_smoke/run_ai_scenarios.py

ai_benchmark: pokeblue_debug.gbc
	python3 tools/pyboy_smoke/run_ai_benchmark.py $(BENCHMARK_ARGS)

# Soak test: the autoplay agent plays seeded runs from the lobby to the Champion
# in parallel and fails on any stalled, crashed or hung run or any anomaly its
# bug detectors report. AUTOPLAY_ARGS='--seeds 1-64'.
autoplay: pokeblue_debug.gbc
	python3 tools/pyboy_smoke/run_autoplay.py $(AUTOPLAY_ARGS)

# Plays the same seeds from NEW GAME on the debug and Red builds and
# reports failures or anomalies only one build hits, and where each seed's runs
# part ways. COMPARE_ARGS='--seeds 1-32 --runs 2 --vary'.
compare_builds: pokered.gbc pokeblue_debug.gbc
	python3 tools/pyboy_smoke/compare_builds.py $(COMPARE_ARGS)

# Tests one commit (default master) in its own worktree, ../redrogue_nightly, with
# every long-running check, writes a dated report to ../redrogue_nightly_reports
# and lists what got worse since the last one. NIGHTLY_ARGS='--suites smoke,lobby --force'.
nightly:
	python3 tools/pyboy_smoke/nightly.py $(NIGHTLY_ARGS)

# Plays seeds with zeroed, $FF and random save RAM and fails if any plays
# differently (a read of SRAM the game never wrote). SRAM_FUZZ_ARGS='--bisect'.
sram_fuzz: pokeblue_debug.gbc
	python3 tools/pyboy_smoke/sram_fuzz.py $(SRAM_FUZZ_ARGS)

# Random battles full of unusual moves, random input and every detector armed.
# BATTLE_FUZZ_ARGS='--seeds 1-2000 --minutes 20'.
menu_fuzz: pokeblue_debug.gbc
	python3 tools/pyboy_smoke/menu_fuzz.py $(MENU_FUZZ_ARGS)

battle_fuzz: pokeblue_debug.gbc
	python3 tools/pyboy_smoke/battle_fuzz.py $(BATTLE_FUZZ_ARGS)

balance_report:
	python3 tools/balance/model.py --runs 200 --selfcheck
	python3 tools/balance/report.py


RGBASMFLAGS += -Q8 -P includes.asm
# Create a sym/map for debug purposes if `make` run with `DEBUG=1`
ifeq ($(DEBUG),1)
RGBASMFLAGS += -E
endif

$(pokered_obj):        RGBASMFLAGS += -D _RED
$(pokeblue_debug_obj): RGBASMFLAGS += -D _BLUE -D _DEBUG
main_blue_debug_ball_colors.o: RGBASMFLAGS += -D _BLUE -D _DEBUG -D _BALL_COLORS
maps_red_random.o:     RGBASMFLAGS += -D _RED -D _RANDOM_ITEMS
$(pokered_vc_obj):     RGBASMFLAGS += -D _RED -D _RED_VC

%.patch: %_vc.gbc %.gbc vc/%.patch.template
	tools/make_patch $*_vc.sym $^ $@

rgbdscheck.o: rgbdscheck.asm
	$(RGBASM) -o $@ $<

# Cached dependency files are shared by all ROM variants.
depfiles := $(addprefix .deps/,$(rom_obj:.o=.d) includes.d)

# Build tools before dependency files are generated or checked.
ifeq (,$(filter clean tidy tools,$(MAKECMDGOALS)))

$(info $(shell $(MAKE) -C tools))

# GNU make regenerates these includes and restarts before considering objects.
# Each cache tracks the root source and every nested INCLUDE, including removed
# includes. INCBIN assets are object dependencies, without forcing another scan.
.deps/%.d: %.asm tools/scan_includes Makefile
	@mkdir -p $(@D)
	@tools/scan_includes -M $@ $< > $@.tmp && mv $@.tmp $@

include $(depfiles)

preinclude_deps := includes.asm $(includes.asm_deps)
define DEP
$1: $2 $$($2_deps) $(preinclude_deps) | rgbdscheck.o
	$$(RGBASM) $$(RGBASMFLAGS) -o $$@ $$<
endef

# Dependencies for objects (drop _red and _blue from asm file basenames)
$(foreach obj, $(pokered_obj), $(eval $(call DEP,$(obj),$(obj:_red.o=.asm))))
$(foreach obj, $(pokeblue_debug_obj), $(eval $(call DEP,$(obj),$(obj:_blue_debug.o=.asm))))
$(eval $(call DEP,main_blue_debug_ball_colors.o,main.asm))
$(eval $(call DEP,maps_red_random.o,maps.asm))
$(foreach obj, $(pokered_vc_obj), $(eval $(call DEP,$(obj),$(obj:_red_vc.o=.asm))))

endif


RGBLINKFLAGS += -d
# Red pads with $$FF like the debug ROM, so a stray jump into unused ROM runs
# `rst $$38` and opens the crash screen instead of sliding through $$00 (nop) into
# whatever code comes next. It also keeps release padding the same as the debug
# ROM that most automated tests play. The VC ROM must match Red: pokered.patch
# is their difference.
pokered.gbc:        RGBLINKFLAGS += -p 0xff
pokeblue_debug.gbc: RGBLINKFLAGS += -p 0xff
pokeblue_debug_ball_colors.gbc: RGBLINKFLAGS += -p 0xff
pokerandom.gbc:     RGBLINKFLAGS += -p 0xff
pokered_vc.gbc:     RGBLINKFLAGS += -p 0xff

# The CGB flag leaves 15 bytes for the cartridge title.
RGBFIXFLAGS += -cjsv -n 0 -k 01 -l 0x33 -m MBC3+RAM+BATTERY -r 03 -t "POKEMONREDROGUE"
pokered.gbc:        RGBFIXFLAGS += -p 0xff
pokeblue_debug.gbc: RGBFIXFLAGS += -p 0xff
pokeblue_debug_ball_colors.gbc: RGBFIXFLAGS += -p 0xff
pokerandom.gbc:     RGBFIXFLAGS += -p 0xff
pokered_vc.gbc:     RGBFIXFLAGS += -p 0xff

# Every linked ROM is also archived to $(BUILD_DIR) as <rom>_<date>_<time>_<git hash>[-dirty].gbc,
# with its matching .sym so BGB auto-loads symbols. The canonical pokered.gbc etc. stay in place
# because the PyBoy harness and make's own up-to-date checks use them. One stamp per make run,
# so ROMs built together share it. BUILD_KEEP=N keeps the newest N per ROM (0 keeps everything).
BUILD_DIR   ?= builds
BUILD_KEEP  ?= 20
#
# The ID is also assembled into both ROMs (buildid.asm) for the crash screen. The debug ROM
# adds the date and shows both on the debug menu, the options screens and Debug 2. That object
# is assembled here rather than by a normal rule so it only changes when a link actually happens.
# Evaluate once, on the first link, and share the result across parallel jobs.
BUILD_TIME  = $(eval BUILD_TIME := $(shell date '+%Y-%m-%d %H %M %S'))$(BUILD_TIME)
BUILD_STAMP = $(word 1,$(BUILD_TIME))_$(word 2,$(BUILD_TIME))$(word 3,$(BUILD_TIME))$(word 4,$(BUILD_TIME))
BUILD_TEXT  = $(word 1,$(BUILD_TIME)) $(word 2,$(BUILD_TIME)):$(word 3,$(BUILD_TIME))
BUILD_ID    = $(eval BUILD_ID := $(shell git rev-parse --short HEAD 2>/dev/null || echo nogit)$(shell git diff --quiet HEAD -- 2>/dev/null || echo -dirty))$(BUILD_ID)

# Without this, the pattern rule below would link a retired variant from no
# objects at all and hand back a broken ROM. Phony, so a leftover file cannot
# answer "up to date" either.
.PHONY: pokeblue.gbc pokeblue_vc.gbc
pokeblue.gbc pokeblue_vc.gbc:
	$(error $@ is retired: Red Rogue builds only pokered.gbc and pokeblue_debug.gbc)

%.gbc: $$(%_obj) layout.link buildid.asm Makefile
	$(RGBASM) $(RGBASMFLAGS) $(if $(findstring _debug,$*),-D _DEBUG) -D 'BUILD_DATE_TEXT=$(BUILD_TEXT)' -D 'BUILD_ID_TEXT=$(BUILD_ID)' -o $*_buildid.o buildid.asm
	$(RGBLINK) $(RGBLINKFLAGS) -l layout.link -m $*.map -n $*.sym -o $@ $(filter %.o,$^) $*_buildid.o
	$(RGBFIX) $(RGBFIXFLAGS) $@
	@mkdir -p $(BUILD_DIR)
	cp $@ $(BUILD_DIR)/$*_$(BUILD_STAMP)_$(BUILD_ID).gbc
	cp $*.sym $(BUILD_DIR)/$*_$(BUILD_STAMP)_$(BUILD_ID).sym
	@if [ $(BUILD_KEEP) -gt 0 ]; then \
		ls -1t $(BUILD_DIR)/$*_2*.gbc | tail -n +$$(( $(BUILD_KEEP) + 1 )) | \
		while read f; do rm -f "$$f" "$${f%.gbc}.sym"; done; \
	fi


### Misc file-specific graphics rules

gfx/battle/move_anim_0.2bpp: tools/gfx += --trim-whitespace
gfx/battle/move_anim_1.2bpp: tools/gfx += --trim-whitespace

gfx/intro/blue_jigglypuff_1.2bpp: RGBGFXFLAGS += --columns
gfx/intro/blue_jigglypuff_2.2bpp: RGBGFXFLAGS += --columns
gfx/intro/blue_jigglypuff_3.2bpp: RGBGFXFLAGS += --columns
gfx/intro/red_nidorino_1.2bpp: RGBGFXFLAGS += --columns
gfx/intro/red_nidorino_2.2bpp: RGBGFXFLAGS += --columns
gfx/intro/red_nidorino_3.2bpp: RGBGFXFLAGS += --columns
gfx/intro/gengar.2bpp: RGBGFXFLAGS += --columns
gfx/intro/gengar.2bpp: tools/gfx += --remove-duplicates --preserve=0x19,0x76

gfx/credits/the_end.2bpp: tools/gfx += --interleave --png=$<

gfx/slots/red_slots_1.2bpp: tools/gfx += --trim-whitespace
gfx/slots/blue_slots_1.2bpp: tools/gfx += --trim-whitespace

gfx/tilesets/%.2bpp: tools/gfx += --trim-whitespace
gfx/tilesets/reds_house.2bpp: tools/gfx += --preserve=0x48
gfx/tilesets/dorm.2bpp: tools/gfx += --preserve=0x78

gfx/trade/game_boy.2bpp: tools/gfx += --remove-duplicates

# Full-screen pictures: all frames of one picture are stacked in one PNG, so
# they share one deduplicated tile set, and rgbgfx writes the tilemap (one
# 20x18 screen per frame) beside the tiles.
gfx/fullscreen/%.2bpp: RGBGFXFLAGS += --unique-tiles --tilemap $(@:.2bpp=.tilemap)
gfx/fullscreen/%.tilemap: gfx/fullscreen/%.2bpp ;

### Catch-all graphics rules

%.2bpp: %.png
	$(RGBGFX) --colors dmg $(RGBGFXFLAGS) -o $@ $<
	$(if $(tools/gfx),\
		tools/gfx $(tools/gfx) -o $@ $@ || $$($(RM) $@ && false))

%.1bpp: %.png
	$(RGBGFX) --colors dmg $(RGBGFXFLAGS) --depth 1 -o $@ $<
	$(if $(tools/gfx),\
		tools/gfx $(tools/gfx) --depth 1 -o $@ $@ || $$($(RM) $@ && false))

%.pic: %.2bpp
	tools/pkmncompress $< $@

# LZ-compressed pics: pokecrystal's lz3 format (tools/lzcompress.c), decoded by
# Decompress. Compressed from COLUMN-major 2bpp, the tile order the decoder's
# plane split relies on. %.dim is the 1-byte sprite size (width << 4 | height)
# that a .pic used to carry as its first byte. See SPRITE_DECOMPRESSION_PLAN.md.
%.col.2bpp: %.png
	$(RGBGFX) --colors dmg $(RGBGFXFLAGS) --columns -o $@ $<

%.lz: %.col.2bpp
	tools/lzcompress $< $@

%.dim: %.png
	tools/picdims $< $@

%.sgb.tilemap: %.tilemap
	tools/trim_sgb_tilemap $< $@


### File extensions that are never generated and should be manually created

%.asm: ;
%.inc: ;
%.png: ;
%.pal: ;
%.bin: ;
%.blk: ;
%.bst: ;
%.rle: ;
