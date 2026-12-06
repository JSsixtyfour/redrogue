; Procedural Facility warp-pad sites (PROCEDURAL_SUBROOMS_PLAN Phase 2).
;
; A warp's ARRIVAL tile is read from ROM (LoadDestinationWarpPosition), so a pad
; can only exist where a warp_event was declared at build time. These are the
; candidate blocks, as (block x, block y) in the 20x20 player area. The pad art
; is block $2F, whose only non-floor quadrant is the bottom-right one, so each
; site's warp tile is (2x+1, 2y+1).
;
; Used by data/maps/objects/ProceduralFacility.asm (one warp_event per site),
; by PFacPlacePads/PFacArmPads, and parsed by
; tools/pyboy_smoke/audit_facility_pad_sites.py, which picked them: greedy over
; 400 layouts (seed state 0x2545F491) under the runtime validity rule. Order
; does not matter to the ROM. The warp_event index of site n is
; FACILITY_FIRST_PAD_WARP + n.
;
; At most MAX_WARP_EVENTS - FACILITY_FIRST_PAD_WARP sites fit; 27 leaves two
; warp slots free for a future floor or chamber door.

DEF FACILITY_FIRST_PAD_WARP EQU 3 ; after the entrance and the two exit tiles
DEF FACILITY_PAD_MIN_DISTANCE EQU 8 ; blocks, Manhattan, between a pair's ends
DEF FACILITY_PAD_BLOCK EQU $2F
DEF FACILITY_PAD_NONE EQU $FF
; DYNAMIC PADS (2026-11-11, FOLLOWUPS #71). Fresh Facilities no longer use the
; sites below: a pad may stand on ANY block passing PFacPadBlockValid in rows
; PFAC_DYN_TOP-18, columns 1-18. A pad is named by its ORDINAL, how many
; FACILITY_PAD_BLOCK blocks come before it in row order on the baked map
; (four premade room pieces draw one $2F each as decor, so the block alone
; does not identify a pad). Ordinal k departs and arrives through warp slot
; FACILITY_FIRST_PAD_WARP + k: PFacArmPads arms the departure, and
; PFacResolveArrival (through the forest grotto's FGResolveArrival seam)
; finds the k-th pad block on arrival, so no ROM arrival record is needed and
; no coordinates are saved. In sProcFacilityGenScratch:
;   byte 0 = FACILITY_PAD_DYN | the pair's first ordinal (0-15), or
;            FACILITY_PAD_DYN_NONE (dynamic, no pair). An older save holds a
;            site index (0-26), FACILITY_PAD_NONE or a ball's block X (< 20).
;   byte 1 = the pair's second ordinal, or FACILITY_PAD_NONE
;   byte 7 = the subroom pad's ordinal (< NUM_FACILITY_PAD_SITES, so every
;            "byte 7 below NUM_FACILITY_PAD_SITES = a subroom pad" test holds)
; The 27 sites and their warp_events stay for Facilities saved before this.
DEF FACILITY_PAD_DYN         EQU $80
DEF FACILITY_PAD_DYN_NONE    EQU $FD
DEF FACILITY_PAD_MAX_ORDINAL EQU 16  ; byte 0's low nibble
DEF FACILITY_PAD_CANDIDATE   EQU $FE ; generation only: a block marked valid
DEF PFAC_DYN_TOP             EQU 3   ; rows 0-2 hold the exit and the boss
; The rolled subroom piece and the pad site leading there, in
; sProcFacilityGenScratch. The pads keep bytes 0-1 and the spinner 2-5.
DEF FACSUB_SCRATCH_PIECE EQU 6
DEF FACSUB_SCRATCH_PAD   EQU 7 ; = PFAC_SUBROOM_PAD (procedural_facility_gen.asm)
; The optional encounter's block in the Facility. These are room 1's W and H, read
; only while generating; OptionalFacilityAssignEncounter runs after all of that.
DEF FACSUB_SCRATCH_MON_X EQU 8
DEF FACSUB_SCRATCH_MON_Y EQU 9
; The Super Nerd's fallback block, in the two scratch bytes above them, and the
; blocks a Facility object may stand on.
DEF FACSUB_FALLBACK     EQU $80
DEF FACSUB_FALLBACK_ROW EQU $40
DEF FACSUB_FALLBACK_TOP EQU 3   ; rows 0-2 hold the exit and the boss, as for pad sites
DEF FACSUB_FALLBACK_MAX EQU 18  ; the block's E/S/SE neighbours stay on the map
; The fixed south entrance block (procedural_facility_gen.asm), and how far from
; it, in blocks (|dx| + dy), the optional encounter may start. A wanderer battles
; a player standing beside it; one started a block above the entrance reached a
; player who had not yet moved (measured 2026-12-06, facility seed 235).
DEF FACILITY_ENTRANCE_BLOCK_X EQU 9
DEF FACILITY_ENTRANCE_BLOCK_Y EQU 19
DEF FACILITY_OPTIONAL_MON_ENTRANCE_ROOM EQU 4
; The Super Nerd's object slot in the Facility, used only when a Facility got no
; subroom pad (custom_functions/facility_subroom.asm, the fallback). The
; objects file ASSERTs it. Named like an object const on purpose: the save
; converter finds a toggle's new-game default by TOGGLE_<object name>.
DEF FACILITY_SUPER_NERD EQU 12
DEF FACILITY_OPTIONAL_MON EQU 13
; The generic route trainer (forest_generic_trainer.asm,
; GENERIC_TRAINER_ALL_AREAS_SPEC.md): the last usable slot (15 is the follower).
DEF FACILITY_GENERIC EQU 14

DEF NUM_FACILITY_PAD_SITES = 0
MACRO pad_site
	DEF FACILITY_PAD_SITE_{d:NUM_FACILITY_PAD_SITES}_X EQU \1
	DEF FACILITY_PAD_SITE_{d:NUM_FACILITY_PAD_SITES}_Y EQU \2
	REDEF NUM_FACILITY_PAD_SITES = NUM_FACILITY_PAD_SITES + 1
ENDM

	pad_site  9, 18
	pad_site  7, 12
	pad_site 15, 15
	pad_site 11, 12
	pad_site  3, 16
	pad_site 17, 15
	pad_site  5, 10
	pad_site 10, 11
	pad_site  5, 12
	pad_site 10, 18
	pad_site 14, 15
	pad_site 11, 18
	pad_site 11, 10
	pad_site  9, 16
	pad_site 16, 13
	pad_site 17, 17
	pad_site  2, 18
	pad_site  8, 12
	pad_site 13, 12
	pad_site 15, 17
	pad_site  8, 16
	pad_site  5, 11
	pad_site 15, 16
	pad_site 16, 14
	pad_site  4, 12
	pad_site  7, 10
	pad_site  3, 18
