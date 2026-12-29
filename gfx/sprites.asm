; Every overworld sprite the player can be assigned by PlayerAppearanceTable
; (data/player/appearance.asm) lives here, together with
; RedBikeSprite. Reason: LoadPlayerSpriteGraphicsCommon (home/overworld.asm) copies
; the walking and bike sheets with a single hardcoded `BANK(RedSprite)`.
; Keeping all of them in one section makes that constant correct for every
; player appearance, so only the *pointer* has to vary at runtime and the HOME
; routine needs no bank plumbing.
; These sheets are still ordinary NPC sprites too — SpriteSheetPointerTable emits
; `db BANK(\1)` per entry, so NPC use of them re-resolves automatically.
; ADDING A NEW PLAYER APPEARANCE: its sprite must be moved into this section.
SECTION "Player Sprites", ROMX

RedSprite::              INCBIN "gfx/sprites/red.2bpp"
RedRunSprite::           INCBIN "gfx/sprites/red_run.2bpp" ; ported from Pokemon Yume
RedBikeSprite::          INCBIN "gfx/sprites/red_bike.2bpp"
SwimmerPlayerSprite::    INCBIN "gfx/sprites/swimmerplayer.2bpp" ; a Swimmer on land: the player and Seafoam 1F (2026-12-29)
GreenSprite::            INCBIN "gfx/sprites/green.2bpp" ; ported from pret-based Pokemon Yume
GreenRunSprite::         INCBIN "gfx/sprites/green_run.2bpp" ; ported from Pokemon Yume
	ASSERT BANK(RedRunSprite) == BANK(RedSprite)
	ASSERT BANK(GreenRunSprite) == BANK(RedSprite)
BeautySprite::           INCBIN "gfx/sprites/beauty.2bpp"
BlackBeltSprite::        INCBIN "gfx/sprites/black_belt.2bpp" ; Koga's sheet until 2026-12-17
ChannelerSprite::        INCBIN "gfx/sprites/channeler.2bpp"
CooltrainerFSprite::     INCBIN "gfx/sprites/cooltrainer_f.2bpp"
CooltrainerMSprite::     INCBIN "gfx/sprites/cooltrainer_m.2bpp"
FisherSprite::           INCBIN "gfx/sprites/fisher.2bpp"
GamblerSprite::          INCBIN "gfx/sprites/gambler.2bpp"
GentlemanSprite::        INCBIN "gfx/sprites/gentleman.2bpp"
HikerSprite::            INCBIN "gfx/sprites/hiker.2bpp"
RockerSprite::           INCBIN "gfx/sprites/rocker.2bpp"
RocketSprite::           INCBIN "gfx/sprites/rocket.2bpp"
SailorSprite::           INCBIN "gfx/sprites/sailor.2bpp"
ScientistSprite::        INCBIN "gfx/sprites/scientist.2bpp"
SuperNerdSprite::        INCBIN "gfx/sprites/super_nerd.2bpp"
YoungsterSprite::        INCBIN "gfx/sprites/youngster.2bpp"
LassSprite::             INCBIN "gfx/sprites/lass.2bpp" ; 2026-12-18, was Cooltrainer F's sheet


SECTION "NPC Sprites 1", ROMX

SwimmerSprite::          INCBIN "gfx/sprites/swimmer.2bpp"
SafariZoneWorkerSprite:: INCBIN "gfx/sprites/safari_zone_worker.2bpp"
GymGuideSprite::         INCBIN "gfx/sprites/gym_guide.2bpp"
GrampsSprite::           INCBIN "gfx/sprites/gramps.2bpp"
ClerkSprite::            INCBIN "gfx/sprites/clerk.2bpp"
FishingGuruSprite::      INCBIN "gfx/sprites/fishing_guru.2bpp"
GrannySprite::           INCBIN "gfx/sprites/granny.2bpp"
NurseSprite::            INCBIN "gfx/sprites/nurse.2bpp"
LinkReceptionistSprite:: INCBIN "gfx/sprites/link_receptionist.2bpp"
SilphPresidentSprite::   INCBIN "gfx/sprites/silph_president.2bpp"
SilphWorkerMSprite::     INCBIN "gfx/sprites/silph_worker_m.2bpp"
WardenSprite::           INCBIN "gfx/sprites/warden.2bpp"
CaptainSprite::          INCBIN "gfx/sprites/captain.2bpp"
KogaSprite::             INCBIN "gfx/sprites/koga.2bpp"
GuardSprite::            INCBIN "gfx/sprites/guard.2bpp"
PokeBallSprite::         INCBIN "gfx/sprites/poke_ball.2bpp"
FossilSprite::           INCBIN "gfx/sprites/fossil.2bpp"
BoulderSprite::          INCBIN "gfx/sprites/boulder.2bpp"
PaperSprite::            INCBIN "gfx/sprites/paper.2bpp"
PokedexSprite::          INCBIN "gfx/sprites/pokedex.2bpp"
ClipboardSprite::        INCBIN "gfx/sprites/clipboard.2bpp"
SnorlaxSprite::          INCBIN "gfx/sprites/snorlax.2bpp", 0, 4 tiles ; standing-down frame of the walking sheet (2026-12-17)
OldAmberSprite::         INCBIN "gfx/sprites/old_amber.2bpp"
GamblerAsleepSprite::    INCBIN "gfx/sprites/gambler_asleep.2bpp"


SECTION "NPC Sprites 2", ROMX

BlueSprite::             INCBIN "gfx/sprites/blue.2bpp"
OakSprite::              INCBIN "gfx/sprites/oak.2bpp"
MonsterSprite::          INCBIN "gfx/sprites/monster.2bpp"
LittleGirlSprite::       INCBIN "gfx/sprites/little_girl.2bpp"
BirdSprite::             INCBIN "gfx/sprites/bird.2bpp"
MiddleAgedManSprite::    INCBIN "gfx/sprites/middle_aged_man.2bpp"
GirlSprite::             INCBIN "gfx/sprites/girl.2bpp"
DaisySprite::            INCBIN "gfx/sprites/daisy.2bpp"
BikerSprite::            INCBIN "gfx/sprites/biker.2bpp"
CookSprite::             INCBIN "gfx/sprites/cook.2bpp"
BikeShopClerkSprite::    INCBIN "gfx/sprites/bike_shop_clerk.2bpp"
MrFujiSprite::           INCBIN "gfx/sprites/mr_fuji.2bpp"
GiovanniSprite::         INCBIN "gfx/sprites/giovanni.2bpp"
WaiterSprite::           INCBIN "gfx/sprites/waiter.2bpp"
SilphWorkerFSprite::     INCBIN "gfx/sprites/silph_worker_f.2bpp"
MiddleAgedWomanSprite::  INCBIN "gfx/sprites/middle_aged_woman.2bpp"
BrunetteGirlSprite::     INCBIN "gfx/sprites/brunette_girl.2bpp"
LanceSprite::            INCBIN "gfx/sprites/lance.2bpp"
MomSprite::              INCBIN "gfx/sprites/mom.2bpp"
BaldingGuySprite::       INCBIN "gfx/sprites/balding_guy.2bpp"
LittleBoySprite::        INCBIN "gfx/sprites/little_boy.2bpp"
GameboyKidSprite::       INCBIN "gfx/sprites/gameboy_kid.2bpp"
FairySprite::            INCBIN "gfx/sprites/fairy.2bpp"
AgathaSprite::           INCBIN "gfx/sprites/agatha.2bpp"
BrunoSprite::            INCBIN "gfx/sprites/bruno.2bpp"
LoreleiSprite::          INCBIN "gfx/sprites/lorelei.2bpp"


SECTION "Room Sprites", ROMX

; Promoted still-sprite decorations — 12-"tile" walking sheets built from the
; existing 4-tile image. A "12" entry in SpriteSheetPointerTable is consumed
; as TWO 192-byte loads by engine/overworld/map_sprites.asm's
; .loadStillTilePattern path (12 tiles * TILE_SIZE = 192 bytes per load, see
; macros/gfx.asm's `tiles` EQUS), i.e. 384 bytes / 24 raw 8x8 tiles total —
; confirmed against BirdSprite/FairySprite/MonsterSprite/SeelSprite, all real
; 16x96px (384-byte) art despite being single-Pokemon "12" entries. The
; source 4-tile (64-byte) image is repeated SIX times, not three, to supply
; the full 384 bytes; they never animate (STAY), so every repeated frame
; renders identically to the source art.
VoltorbDecoSprite::
	INCBIN "gfx/sprites/poke_ball.2bpp"
	INCBIN "gfx/sprites/poke_ball.2bpp"
	INCBIN "gfx/sprites/poke_ball.2bpp"
	INCBIN "gfx/sprites/poke_ball.2bpp"
	INCBIN "gfx/sprites/poke_ball.2bpp"
	INCBIN "gfx/sprites/poke_ball.2bpp"

OmanyteDecoSprite::
	INCBIN "gfx/sprites/fossil.2bpp"
	INCBIN "gfx/sprites/fossil.2bpp"
	INCBIN "gfx/sprites/fossil.2bpp"
	INCBIN "gfx/sprites/fossil.2bpp"
	INCBIN "gfx/sprites/fossil.2bpp"
	INCBIN "gfx/sprites/fossil.2bpp"

SnorlaxDecoSprite:: ; 16x96 walking sheet since 2026-12-17 (was the 16x16 prop six times); mirrored walk since 2026-12-18
	INCBIN "gfx/sprites/snorlax.2bpp"

; Imported from pret/pokeyellow (gfx/sprites/pikachu.png),
; converted locally with this repo's rgbgfx pipeline (--colors dmg).
PikachuSprite:: ; genuine 16x96px art, 384 bytes / 24 raw tiles — no padding needed
	INCBIN "gfx/sprites/pikachu.2bpp"

ChanseySprite:: ; full walking sheet (2026-12-17); was pokeyellow's 16x48 standing poses
	INCBIN "gfx/sprites/chansey.2bpp"
	ASSERT @ - ChanseySprite == 24 tiles

; Official pret/pokeyellow walking sheets. No map or player appearance uses them.
; NPC SpriteSheetPointerTable carries the source bank for each sheet.
SECTION "Jessie James Sprites", ROMX, BANK[$2C]
JessieSprite:: INCBIN "gfx/sprites/jessie.2bpp"
JamesSprite::  INCBIN "gfx/sprites/james.2bpp"

; Source-faithful pret/pokeyellow sheet: a full 16x96 walking sheet (384 B, 24 tiles),
; exactly what the loader reads for a 12-tile entry. (It was INCBINed twice until
; 2026-11-26; the second copy was never read.)
OfficerJennySprite::
	INCBIN "gfx/sprites/officer_jenny.2bpp"
	ASSERT @ - OfficerJennySprite == 24 tiles

; Species-specific overworld sheets imported from Pokemon Yellow Legacy
; commit 15169d137e2ef778e8765f7f3381acc4093dc169. The three donor half-sheets
; were expanded to the full 16x96 format before conversion.
SECTION "Yellow Legacy Pokemon Sprites", ROMX, BANK[$3E]
DoduoSprite::    INCBIN "gfx/sprites/doduo.2bpp"
PsyduckSprite::  INCBIN "gfx/sprites/psyduck.2bpp"
NidorinoSprite:: INCBIN "gfx/sprites/nidorino.2bpp"
KabutoSprite::   INCBIN "gfx/sprites/kabuto.2bpp"
SpearowSprite::  INCBIN "gfx/sprites/spearow.2bpp"
CuboneSprite::   INCBIN "gfx/sprites/cubone.2bpp"
ArticunoSprite:: INCBIN "gfx/sprites/articuno.2bpp"
ZapdosSprite::   INCBIN "gfx/sprites/zapdos.2bpp"
MoltresSprite::  INCBIN "gfx/sprites/moltres.2bpp"
MewtwoSprite::   INCBIN "gfx/sprites/mewtwo.2bpp"

; Yellow Legacy batch 2 (2026-09-25), from Pokemon_Yellow_Legacy main. The
; walking-range loader reads 384 bytes (sheet, then sheet + $C0 for the walk
; frames). A standing-poses-only 16x48 sheet is stored once and its table row is
; overworld_sprite_stand_only, which makes the loader read the walk frames from
; the sheet's start (2026-11-26; they used to be INCBINed twice). One-pose 16x16
; sheets are still included six times, as the Room Sprites do.
; INCBINs stay literal: the Makefile's dependency scan reads them as text.
FearowSprite::
	INCBIN "gfx/sprites/fearow.2bpp"
	ASSERT @ - FearowSprite == 24 tiles
KangaskhanSprite::
	INCBIN "gfx/sprites/kangaskhan.2bpp"
	ASSERT @ - KangaskhanSprite == 24 tiles
LaprasSprite::
	INCBIN "gfx/sprites/lapras.2bpp"
	ASSERT @ - LaprasSprite == 24 tiles
MachopSprite::
	INCBIN "gfx/sprites/machop.2bpp"
	ASSERT @ - MachopSprite == 24 tiles
MewSprite:: ; no-flip walking sheet (2026-12-17); every Mew form
	INCBIN "gfx/sprites/mew.2bpp"
	ASSERT @ - MewSprite == 24 tiles
NidoranFSprite::
	INCBIN "gfx/sprites/nidoran_f.2bpp"
	ASSERT @ - NidoranFSprite == 24 tiles
PidgeySprite::
	INCBIN "gfx/sprites/pidgey.2bpp"
	ASSERT @ - PidgeySprite == 24 tiles
SlowpokeSprite::
	INCBIN "gfx/sprites/slowpoke.2bpp"
	ASSERT @ - SlowpokeSprite == 24 tiles

VaporeonSprite:: ; standing poses only (overworld_sprite_stand_only)
	INCBIN "gfx/sprites/vaporeon.2bpp"
	ASSERT @ - VaporeonSprite == 12 tiles
BulbasaurSprite:: ; full walking sheet (2026-12-22); also Ivysaur and Venusaur. Was a 16x48 doll
	INCBIN "gfx/sprites/bulbasaur.2bpp"
	ASSERT @ - BulbasaurSprite == 24 tiles
MrMimeSprite:: ; full walking sheet (2026-10-27); also Galarian Mr. Mime and Mr. Rime
	INCBIN "gfx/sprites/mr_mime.2bpp"
	ASSERT @ - MrMimeSprite == 24 tiles
NidoranMSprite:: ; standing poses only (overworld_sprite_stand_only)
	INCBIN "gfx/sprites/nidoran_m.2bpp"
	ASSERT @ - NidoranMSprite == 12 tiles
OddishSprite:: ; full walking sheet (2026-12-22); also Gloom, Vileplume and Bellossom. Was a 16x48 doll
	INCBIN "gfx/sprites/oddish.2bpp"
	ASSERT @ - OddishSprite == 24 tiles
Seel2Sprite:: ; standing poses only (overworld_sprite_stand_only)
	INCBIN "gfx/sprites/seel2.2bpp"
	ASSERT @ - Seel2Sprite == 12 tiles

; Bank $3E is full after the sheets above; the one-pose sheets follow in $37.
SECTION "Yellow Legacy Pokemon Sprites 2", ROMX ; unpinned from $37 2026-11-03 (Player Back Pics needed the room); pinned to $42 in layout.link 2026-12-15
PorygonSprite::
	INCBIN "gfx/sprites/porygon.2bpp"
	ASSERT @ - PorygonSprite == 24 tiles
JolteonSprite:: ; one pose, repeated for all six frames
	INCBIN "gfx/sprites/jolteon.2bpp"
	INCBIN "gfx/sprites/jolteon.2bpp"
	INCBIN "gfx/sprites/jolteon.2bpp"
	INCBIN "gfx/sprites/jolteon.2bpp"
	INCBIN "gfx/sprites/jolteon.2bpp"
	INCBIN "gfx/sprites/jolteon.2bpp"
	ASSERT @ - JolteonSprite == 24 tiles
FlareonSprite:: ; one pose, repeated for all six frames
	INCBIN "gfx/sprites/flareon.2bpp"
	INCBIN "gfx/sprites/flareon.2bpp"
	INCBIN "gfx/sprites/flareon.2bpp"
	INCBIN "gfx/sprites/flareon.2bpp"
	INCBIN "gfx/sprites/flareon.2bpp"
	INCBIN "gfx/sprites/flareon.2bpp"
	ASSERT @ - FlareonSprite == 24 tiles
WigglytuffSprite:: ; one pose, repeated for all six frames
	INCBIN "gfx/sprites/wigglytuff.2bpp"
	INCBIN "gfx/sprites/wigglytuff.2bpp"
	INCBIN "gfx/sprites/wigglytuff.2bpp"
	INCBIN "gfx/sprites/wigglytuff.2bpp"
	INCBIN "gfx/sprites/wigglytuff.2bpp"
	INCBIN "gfx/sprites/wigglytuff.2bpp"
	ASSERT @ - WigglytuffSprite == 24 tiles

; Full walking sheets added 2026-11-03. Floating (unpinned): reached only
; through BANK()-carrying pointers (SpriteSheetPointerTable), so any ROMX bank
; with 1,152 B will do and the pinned sprite banks stay untouched.
SECTION "Pokemon Sprites 3", ROMX
DrowzeeSprite::
	INCBIN "gfx/sprites/drowzee.2bpp"
	ASSERT @ - DrowzeeSprite == 24 tiles
GengarSprite::
	INCBIN "gfx/sprites/gengar.2bpp"
	ASSERT @ - GengarSprite == 24 tiles
ButterfreeSprite::
	INCBIN "gfx/sprites/butterfree.2bpp"
	ASSERT @ - ButterfreeSprite == 24 tiles
HitmonleeSprite::
	INCBIN "gfx/sprites/hitmonlee.2bpp"
	ASSERT @ - HitmonleeSprite == 24 tiles
HitmonchanSprite::
	INCBIN "gfx/sprites/hitmonchan.2bpp"
	ASSERT @ - HitmonchanSprite == 24 tiles
DragoniteSprite::
	INCBIN "gfx/sprites/dragonite.2bpp"
	ASSERT @ - DragoniteSprite == 24 tiles

; Own section (2026-11-27), pinned to $3E in layout.link so no first-fit floater
; moves: reached only through SpriteSheetPointerTable, which carries BANK().
SECTION "Pokemon Sprites 4", ROMX
RaticateSprite:: ; full walking sheet; every Raticate form
	INCBIN "gfx/sprites/raticate.2bpp"
	ASSERT @ - RaticateSprite == 24 tiles
RattataSprite:: ; full walking sheet (2026-11-30); every Rattata form
	INCBIN "gfx/sprites/rattata.2bpp"
	ASSERT @ - RattataSprite == 24 tiles

; Sandshrew line walking sheets (2026-12-07); Charizard and Clefairy joined the same day. $3E had 191 B left, so this is its
; own section, pinned to $41 in layout.link. Reached only through
; SpriteSheetPointerTable, which carries BANK(). Sandshrew's sheet was a
; standing-only 16x48 in "Yellow Legacy Pokemon Sprites" before.
SECTION "Pokemon Sprites 5", ROMX
SandshrewSprite:: ; full walking sheet; every Sandshrew form
	INCBIN "gfx/sprites/sandshrew.2bpp"
	ASSERT @ - SandshrewSprite == 24 tiles
SandslashSprite:: ; full walking sheet; every Sandslash form
	INCBIN "gfx/sprites/sandslash.2bpp"
	ASSERT @ - SandslashSprite == 24 tiles
CharizardSprite:: ; full walking sheet (2026-12-07); every Charizard form
	INCBIN "gfx/sprites/charizard.2bpp"
	ASSERT @ - CharizardSprite == 24 tiles
ClefairySprite:: ; full walking sheet (2026-12-07); every Clefairy form. Was a 16x48 doll in "Yellow Legacy Pokemon Sprites"
	INCBIN "gfx/sprites/clefairy.2bpp"
	ASSERT @ - ClefairySprite == 24 tiles
RaichuSprite:: ; full walking sheet (2026-12-13); every Raichu form
	INCBIN "gfx/sprites/raichu.2bpp"
	ASSERT @ - RaichuSprite == 24 tiles
EeveeSprite:: ; full walking sheet (2026-12-14, Overworlds_Batch1)
	INCBIN "gfx/sprites/eevee.2bpp"
	ASSERT @ - EeveeSprite == 24 tiles
ExeggutorSprite:: ; full walking sheet (2026-12-14, Overworlds_Batch1)
	INCBIN "gfx/sprites/exeggutor.2bpp"
	ASSERT @ - ExeggutorSprite == 24 tiles
GrimerSprite:: ; full walking sheet (2026-12-14, Overworlds_Batch1)
	INCBIN "gfx/sprites/grimer.2bpp"
	ASSERT @ - GrimerSprite == 24 tiles
MukSprite:: ; full walking sheet (2026-12-14, Overworlds_Batch1)
	INCBIN "gfx/sprites/muk.2bpp"
	ASSERT @ - MukSprite == 24 tiles
ScytherSprite:: ; full walking sheet (2026-12-14, Overworlds_Batch1)
	INCBIN "gfx/sprites/scyther.2bpp"
	ASSERT @ - ScytherSprite == 24 tiles
; Generic category walking sheets (2026-12-09): followers, bosses and overworld
; mons whose species has no dedicated sheet, by party icon category.
GenericBugSprite::
	INCBIN "gfx/sprites/generic_bug.2bpp"
	ASSERT @ - GenericBugSprite == 24 tiles
GenericPlantSprite::
	INCBIN "gfx/sprites/generic_plant.2bpp"
	ASSERT @ - GenericPlantSprite == 24 tiles
GenericQuadSprite::
	INCBIN "gfx/sprites/generic_quad.2bpp"
	ASSERT @ - GenericQuadSprite == 24 tiles
GenericQuad2Sprite:: ; canid/feline quadrupeds (2026-12-14)
	INCBIN "gfx/sprites/generic_quad2.2bpp"
	ASSERT @ - GenericQuad2Sprite == 24 tiles
; No-flip walking sheets (2026-12-09): the walk down/up frame is symmetric, so
; PrepareOAMNoFlip draws step 3 unmirrored and the cycle is 1 4 1 4.
DratiniSprite::
	INCBIN "gfx/sprites/dratini.2bpp"
	ASSERT @ - DratiniSprite == 24 tiles
DragonairSprite::
	INCBIN "gfx/sprites/dragonair.2bpp"
	ASSERT @ - DragonairSprite == 24 tiles
MagikarpSprite::
	INCBIN "gfx/sprites/magikarp.2bpp"
	ASSERT @ - MagikarpSprite == 24 tiles

; Overworlds batch 2 (2026-12-15). $41 had 763 B free and these need 1,536, so
; they are pinned to $42 in layout.link. Reached only through
; SpriteSheetPointerTable, which carries BANK().
SECTION "Pokemon Sprites 6", ROMX
GenericBatSprite:: ; Zubat line and Gligar
	INCBIN "gfx/sprites/generic_bat.2bpp"
	ASSERT @ - GenericBatSprite == 24 tiles
GenericSerpentSprite:: ; snake party icon species
	INCBIN "gfx/sprites/generic_serpent.2bpp"
	ASSERT @ - GenericSerpentSprite == 24 tiles
GenericMongooseSprite:: ; bipedal mammals
	INCBIN "gfx/sprites/generic_mongoose.2bpp"
	ASSERT @ - GenericMongooseSprite == 24 tiles
MrMimeBroomSprite:: ; the NPC in Red's House 1F
	INCBIN "gfx/sprites/mr_mime_broom.2bpp"
	ASSERT @ - MrMimeBroomSprite == 24 tiles
HypnoSprite:: ; no-flip walking sheet (2026-12-16)
	INCBIN "gfx/sprites/hypno.2bpp"
	ASSERT @ - HypnoSprite == 24 tiles
LickitungSprite:: ; full walking sheet (2026-12-16)
	INCBIN "gfx/sprites/lickitung.2bpp"
	ASSERT @ - LickitungSprite == 24 tiles
GenericGhostSprite:: ; no-flip walking sheet (2026-12-16): Ghost types without their own sheet
	INCBIN "gfx/sprites/generic_ghost.2bpp"
	ASSERT @ - GenericGhostSprite == 24 tiles
JigglypuffSprite:: ; full walking sheet (2026-12-17); every Jigglypuff form. Was a 16x48 doll in "Yellow Legacy Pokemon Sprites"
	INCBIN "gfx/sprites/jigglypuff.2bpp"
	ASSERT @ - JigglypuffSprite == 24 tiles
ShuckleSprite:: ; no-flip walking sheet (2026-12-17)
	INCBIN "gfx/sprites/shuckle.2bpp"
	ASSERT @ - ShuckleSprite == 24 tiles
KabutopsSprite:: ; full walking sheet (2026-12-18), every form
	INCBIN "gfx/sprites/kabutops.2bpp"
	ASSERT @ - KabutopsSprite == 24 tiles
FossilKabutopsSprite:: ; ghost-variant Kabutops as a follower (2026-12-18)
	INCBIN "gfx/sprites/fossilkabutops.2bpp"
	ASSERT @ - FossilKabutopsSprite == 24 tiles
HaunterSprite:: ; full walking sheet (2026-12-18), every form and as a Cemetery ghost
	INCBIN "gfx/sprites/haunter.2bpp"
	ASSERT @ - HaunterSprite == 24 tiles
DiglettSprite:: ; full walking sheet (2026-12-20), every form
	INCBIN "gfx/sprites/diglett.2bpp"
	ASSERT @ - DiglettSprite == 24 tiles
DugtrioSprite:: ; no-flip walking sheet (2026-12-20), every form
	INCBIN "gfx/sprites/dugtrio.2bpp"
	ASSERT @ - DugtrioSprite == 24 tiles
; Overworld morning batch (2026-12-22). Voltorb and Electrode use these only as
; followers, bosses and optional encounters; every map Voltorb that poses as an
; item (Power Plant, Fuchsia, the facility's fake balls) names SPRITE_POKE_BALL
; in its object_event and never reaches the species lookup.
VoltorbSprite:: ; full walking sheet (2026-12-22), every form
	INCBIN "gfx/sprites/voltorb.2bpp"
	ASSERT @ - VoltorbSprite == 24 tiles
ElectrodeSprite:: ; full walking sheet (2026-12-22), every form
	INCBIN "gfx/sprites/electrode.2bpp"
	ASSERT @ - ElectrodeSprite == 24 tiles
GastlySprite:: ; full walking sheet (2026-12-22), every form (was SPRITE_GENERIC_GHOST)
	INCBIN "gfx/sprites/gastly.2bpp"
	ASSERT @ - GastlySprite == 24 tiles
LugiaSprite:: ; full walking sheet (2026-12-22), every form (was the bird category)
	INCBIN "gfx/sprites/lugia.2bpp"
	ASSERT @ - LugiaSprite == 24 tiles
; Overworlds from the ashes batch (2026-12-22).
MeowthSprite:: ; full walking sheet (2026-12-22), every form. Was a 16x48 doll in "Yellow Legacy Pokemon Sprites"
	INCBIN "gfx/sprites/meowth.2bpp"
	ASSERT @ - MeowthSprite == 24 tiles
MagnemiteSprite:: ; full walking sheet (2026-12-22), every form (was the Poke Ball)
	INCBIN "gfx/sprites/magnemite.2bpp"
	ASSERT @ - MagnemiteSprite == 24 tiles
MagnetonSprite:: ; full walking sheet (2026-12-22), every form, Sandy Shocks included, and Magnezone (was the Poke Ball)
	INCBIN "gfx/sprites/magneton.2bpp"
	ASSERT @ - MagnetonSprite == 24 tiles
ParasectSprite:: ; full walking sheet (2026-12-22), every form
	INCBIN "gfx/sprites/parasect.2bpp"
	ASSERT @ - ParasectSprite == 24 tiles
JynxSprite:: ; full walking sheet (2026-12-22), every form
	INCBIN "gfx/sprites/jynx.2bpp"
	ASSERT @ - JynxSprite == 24 tiles
BellsproutSprite:: ; full walking sheet (2026-12-23), Bellsprout only (was the generic plant)
	INCBIN "gfx/sprites/bellsprout.2bpp"
	ASSERT @ - BellsproutSprite == 24 tiles
PinsirSprite:: ; full walking sheet (2026-12-23), every form
	INCBIN "gfx/sprites/pinsir.2bpp"
	ASSERT @ - PinsirSprite == 24 tiles
PoliwagSprite:: ; full walking sheet (2026-12-23); also Poliwhirl and Politoed, not Poliwrath
	INCBIN "gfx/sprites/poliwag.2bpp"
	ASSERT @ - PoliwagSprite == 24 tiles
CharmanderSprite:: ; full walking sheet (2026-12-24); also Charmeleon. Charizard has its own
	INCBIN "gfx/sprites/charmander.2bpp"
	ASSERT @ - CharmanderSprite == 24 tiles
DelibirdSprite:: ; full walking sheet (2026-12-24); scenery on the cold cave subroom's mountain
	INCBIN "gfx/sprites/delibird.2bpp"
	ASSERT @ - DelibirdSprite == 24 tiles

; "Pokemon Sprites 6" ($42) is full. Pinned to $44 in layout.link. Reached only
; through SpriteSheetPointerTable, which carries BANK().
SECTION "Pokemon Sprites 7", ROMX
SquirtleSprite:: ; full walking sheet (2026-12-26); also Wartortle and Blastoise
	INCBIN "gfx/sprites/squirtle.2bpp"
	ASSERT @ - SquirtleSprite == 24 tiles
PoliwrathSprite:: ; full walking sheet (2026-12-26), every form. Was a 16x48 doll in "Yellow Legacy Pokemon Sprites"
	INCBIN "gfx/sprites/poliwrath.2bpp"
	ASSERT @ - PoliwrathSprite == 24 tiles
MachokeSprite:: ; full walking sheet (2026-12-26); also Machamp. Was a 16x48 doll in "Yellow Legacy Pokemon Sprites"
	INCBIN "gfx/sprites/machoke.2bpp"
	ASSERT @ - MachokeSprite == 24 tiles
PidgeotSprite:: ; full walking sheet (2026-12-26), every form. Was a 16x48 doll in "Yellow Legacy Pokemon Sprites"
	INCBIN "gfx/sprites/pidgeot.2bpp"
	ASSERT @ - PidgeotSprite == 24 tiles
WobbuffetSprite:: ; 2026-12-27; scenery on the plain cave subroom's mountain. Not a walk:
	; the standing half is its idle pose and the walking half its salute, which
	; ShowSpritePose shows from time to time (home/sprite_pose.asm)
	INCBIN "gfx/sprites/wobbuffet.2bpp"
	ASSERT @ - WobbuffetSprite == 24 tiles
KrabbySprite:: ; full walking sheet (2026-12-27), every form. Was the generic monster
	INCBIN "gfx/sprites/krabby.2bpp"
	ASSERT @ - KrabbySprite == 24 tiles
KinglerSprite:: ; full walking sheet (2026-12-27), every form. Was the generic monster
	INCBIN "gfx/sprites/kingler.2bpp"
	ASSERT @ - KinglerSprite == 24 tiles
SeelSprite:: ; left "Player Sprites" 2026-12-29: surfing no longer loads it
	INCBIN "gfx/sprites/seel.2bpp"
	ASSERT @ - SeelSprite == 24 tiles

; Character overworld sheets from Pokemon Crystal (2026-12-17). Pinned to $43 in
; layout.link. Reached only through SpriteSheetPointerTable, which carries BANK().
SECTION "Character Sprites", ROMX
BrockSprite::
	INCBIN "gfx/sprites/brock.2bpp"
	ASSERT @ - BrockSprite == 24 tiles
MistySprite::
	INCBIN "gfx/sprites/misty.2bpp"
	ASSERT @ - MistySprite == 24 tiles
LtSurgeSprite::
	INCBIN "gfx/sprites/lt_surge.2bpp"
	ASSERT @ - LtSurgeSprite == 24 tiles
ErikaSprite::
	INCBIN "gfx/sprites/erika.2bpp"
	ASSERT @ - ErikaSprite == 24 tiles
JanineSprite::
	INCBIN "gfx/sprites/janine.2bpp"
	ASSERT @ - JanineSprite == 24 tiles
SabrinaSprite::
	INCBIN "gfx/sprites/sabrina.2bpp"
	ASSERT @ - SabrinaSprite == 24 tiles
BlaineSprite::
	INCBIN "gfx/sprites/blaine.2bpp"
	ASSERT @ - BlaineSprite == 24 tiles
FalknerSprite::
	INCBIN "gfx/sprites/falkner.2bpp"
	ASSERT @ - FalknerSprite == 24 tiles
BugsySprite::
	INCBIN "gfx/sprites/bugsy.2bpp"
	ASSERT @ - BugsySprite == 24 tiles
WhitneySprite::
	INCBIN "gfx/sprites/whitney.2bpp"
	ASSERT @ - WhitneySprite == 24 tiles
MortySprite::
	INCBIN "gfx/sprites/morty.2bpp"
	ASSERT @ - MortySprite == 24 tiles
ChuckSprite::
	INCBIN "gfx/sprites/chuck.2bpp"
	ASSERT @ - ChuckSprite == 24 tiles
JasmineSprite::
	INCBIN "gfx/sprites/jasmine.2bpp"
	ASSERT @ - JasmineSprite == 24 tiles
PryceSprite::
	INCBIN "gfx/sprites/pryce.2bpp"
	ASSERT @ - PryceSprite == 24 tiles
ClairSprite::
	INCBIN "gfx/sprites/clair.2bpp"
	ASSERT @ - ClairSprite == 24 tiles
WillSprite:: ; standing poses only (overworld_sprite_stand_only)
	INCBIN "gfx/sprites/will.2bpp"
	ASSERT @ - WillSprite == 12 tiles
KarenSprite:: ; standing poses only (overworld_sprite_stand_only)
	INCBIN "gfx/sprites/karen.2bpp"
	ASSERT @ - KarenSprite == 12 tiles
BillSprite::
	INCBIN "gfx/sprites/bill.2bpp"
	ASSERT @ - BillSprite == 24 tiles
CynthiaSprite:: ; 2026-12-19
	INCBIN "gfx/sprites/cynthia.2bpp"
	ASSERT @ - CynthiaSprite == 24 tiles
