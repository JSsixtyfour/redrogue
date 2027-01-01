; custom_functions/credit_award.asm
;
; Awards credits (wPlayerCoins) for run milestones. Three separate farcall
; entry points, not one parameterized routine: farcall clobbers `a` via
; Bankswitch's first instruction, so a caller cannot pass the amount in `a`.
; Each entry point sets its own amount only after the bankswitch has landed.
;
; Every award also gets one bonus credit for each currently active expansion
; group (Johto and Kanto Time Warp). The active-group helper derives unlocks
; and applies the PC toggles, so this follows the live pool configuration.
;
; The amount rides the stack across the Has9990Coins farcall and the
; AddBCDPredef (both clobber a/bc/hl) rather than living in a WRAM byte -
; WRAM0 has no spare bytes. Note the carry from Has9990Coins must be tested
; BEFORE the matching pop, since `pop af` restores flags and would wipe it.
;
; Own SECTION, pinned to $3A in layout.link: moved out of "rogue" ($38) on
; 2026-10-13 to make room for masterball-tier stage rewards. Every caller
; reaches it by farcall, so BANK() resolves wherever it sits. Its one reach
; back into "rogue" (the active-group mask) is a farcall too.

SECTION "Credit Award", ROMX

RogueAwardCredits5::
	ld a, 5                       ; the AI Lair (since 2026-10-10)
	jr RogueAwardCreditsCommon

RogueAwardCredits4::
	ld a, 4                       ; the Champion (since 2026-10-10)
	jr RogueAwardCreditsCommon

RogueAwardCredits1::
	ld a, 1
	jr RogueAwardCreditsCommon

RogueAwardCredits2::
	ld a, 2
	jr RogueAwardCreditsCommon

RogueAwardCredits3::
	ld a, 3

RogueAwardCreditsCommon:
	push af                       ; stash the amount across the farcall
	; skip the award entirely if the balance is already near the BCD cap,
	; reusing the same $9990 ceiling check the old coin-gift NPCs used
	; (scripts/GameCorner.asm Has9990Coins) rather than writing new BCD
	; comparison logic
	farcall Has9990Coins
	jr nc, .atCap                 ; carry clear = balance >= 9990, skip
	pop af
	push af                       ; preserve the base amount across the mask call
	farcall RogueGetActiveGroupMaskFar ; e = currently unlocked AND enabled groups
	ld b, e
	pop af
	bit BIT_GROUP_JOHTO, b
	jr z, .noJohtoBonus
	inc a
.noJohtoBonus
	bit BIT_GROUP_WARP, b
	jr z, .gotAmount
	inc a
.gotAmount
	push af                       ; keep a second copy for the run tally
	ldh [hCoins + 1], a           ; amounts are 1-7 (5 + two group bonuses), so already valid BCD
	xor a
	ldh [hUnusedCoinsByte], a
	ldh [hCoins], a
	ld de, wPlayerCoins + 1
	ld hl, hCoins + 1
	ld c, $2
	predef AddBCDPredef

	pop af
	ld hl, wCreditsEarnedThisRun
	add [hl]
	ret c                         ; an Endless run can earn more than a byte holds: keep the last total
	ld [hl], a
	ret

.atCap
	pop af
	ret
