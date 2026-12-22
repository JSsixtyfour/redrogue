; Route and gym trainer level tiers. INCLUDEd in place by
; custom_functions/func_enc_gen.asm: it must stay in that section. GetRandRoster
; reads it with a plain [hl], and GetRewardMonLevel reads it cross-bank through
; BANK(trainer_difficulty_settings). Part of the balance system, see
; constants/balance_constants.asm.

; one 11-byte block per round (round = wBattleCount / ROUND_BATTLES, capped at 8).
; Curve F (2026-10-02, BALANCE_LEVEL_SPIKE.md), then Curve G (10-10) and Plan K
; (2026-11-08), then Curve H (the 2026-12-12 balance check: wild-area trainers
; modelled, Gyms 1-2 raised; BALANCE_EXP_SOURCES_INVENTORY_2026-12-12.md).
; Leader aces 16 21 28 31 37 45 49 57 (Gym 1 15 -> 16 on 2026-12-22).
; Solved with tools/balance/model.py against the ROLLED starter (a random
; species, ~2/3 medium-fast), not a medium-slow one, with EXP Share at 68.75%.
; The targets are gaps (enemy top level - starter level) per round and kind of
; fight, in tools/balance/data/gap_targets.csv; check or re-solve them with
; tools/balance/curve_solver.py. The leader is the hardest trainer of every
; round by gap; the lone wild-area boss sits above the leader, the round's
; intended biggest jump. The player's level tracks enemy level almost 1:1, so
; tune by the gap, not by absolutes.
;
; each 11-byte block:
;   0: level range
;   1: minimum level
;   2-5: normal class counts (pokeball, greatball, ultraball, masterball)
;   6: level bonus for the final route trainer of the round
;      (wBattleCount mod ROUND_BATTLES == FINAL_ROUTE_STEP), making it "somewhat stronger"
;   7-10: class counts for that final route trainer - same total as 2-5,
;      but shifted toward rarer classes
trainer_difficulty_settings:
;round 1 (-> Gym 1, leader ace 16; final trainer 7-8)
; 2026-12-22: L4-6 -> L5-6 (min 4 -> 5, range 3 -> 2, same top level): the L4
; mons were a free space against the L8 starter (BALANCE_ASSESSMENT_2026-12-22.md).
db 0x2  ; level range
db 0x5  ; minimum level
db 0x2  ; pokeball class pokemon
db 0x0  ; greatball class pokemon
db 0x0  ; ultraball class pokemon
db 0x0  ; masterball class pokemon
db 0x2  ; final route trainer level bonus
db 0x1  ; final trainer: pokeball class pokemon
db 0x1  ; final trainer: greatball class pokemon
db 0x0  ; final trainer: ultraball class pokemon
db 0x0  ; final trainer: masterball class pokemon
;round 2 (-> Gym 2, leader ace 21; final trainer 13-16)
db 0x4  ; level range
db 0x9  ; minimum level
db 0x2  ; pokeball class pokemon
db 0x1  ; greatball class pokemon
db 0x0  ; ultraball class pokemon
db 0x0  ; masterball class pokemon
db 0x4  ; final route trainer level bonus
db 0x1  ; final trainer: pokeball class pokemon
db 0x2  ; final trainer: greatball class pokemon
db 0x0  ; final trainer: ultraball class pokemon
db 0x0  ; final trainer: masterball class pokemon
;round 3 (-> Gym 3, leader ace 28; final trainer 20-24)
db 0x5  ; level range
db 0xF  ; minimum level
db 0x3  ; pokeball class pokemon
db 0x1  ; greatball class pokemon
db 0x0  ; ultraball class pokemon
db 0x0  ; masterball class pokemon
db 0x5  ; final route trainer level bonus
db 0x1  ; final trainer: pokeball class pokemon
db 0x3  ; final trainer: greatball class pokemon
db 0x0  ; final trainer: ultraball class pokemon
db 0x0  ; final trainer: masterball class pokemon
;round 4 (-> Gym 4, leader ace 31; final trainer 24-27)
db 0x4  ; level range
db 0x14 ; minimum level
db 0x2  ; pokeball class pokemon
db 0x2  ; greatball class pokemon
db 0x0  ; ultraball class pokemon
db 0x0  ; masterball class pokemon
db 0x4  ; final route trainer level bonus
db 0x1  ; final trainer: pokeball class pokemon
db 0x3  ; final trainer: greatball class pokemon
db 0x0  ; final trainer: ultraball class pokemon
db 0x0  ; final trainer: masterball class pokemon
;round 5 (-> Gym 5, leader ace 37; final trainer 29-32)
db 0x4  ; level range
db 0x18 ; minimum level
db 0x1  ; pokeball class pokemon
db 0x3  ; greatball class pokemon
db 0x1  ; ultraball class pokemon
db 0x0  ; masterball class pokemon
db 0x5  ; final route trainer level bonus
db 0x0  ; final trainer: pokeball class pokemon
db 0x3  ; final trainer: greatball class pokemon
db 0x2  ; final trainer: ultraball class pokemon
db 0x0  ; final trainer: masterball class pokemon
;round 6 (-> Gym 6, leader ace 45; final trainer 37-40)
db 0x4  ; level range
db 0x20 ; minimum level
db 0x1  ; pokeball class pokemon
db 0x2  ; greatball class pokemon
db 0x2  ; ultraball class pokemon
db 0x0  ; masterball class pokemon
db 0x5  ; final route trainer level bonus
db 0x0  ; final trainer: pokeball class pokemon
db 0x2  ; final trainer: greatball class pokemon
db 0x3  ; final trainer: ultraball class pokemon
db 0x0  ; final trainer: masterball class pokemon
;round 7 (-> Gym 7, leader ace 49; final trainer 39-42)
db 0x4  ; level range
db 0x22 ; minimum level
db 0x1  ; pokeball class pokemon
db 0x2  ; greatball class pokemon
db 0x3  ; ultraball class pokemon
db 0x0  ; masterball class pokemon
db 0x5  ; final route trainer level bonus
db 0x0  ; final trainer: pokeball class pokemon
db 0x2  ; final trainer: greatball class pokemon
db 0x3  ; final trainer: ultraball class pokemon
db 0x1  ; final trainer: masterball class pokemon
;round 8 (-> Gym 8, leader ace 57; final trainer 47-50)
db 0x4  ; level range
db 0x2A ; minimum level
db 0x1  ; pokeball class pokemon
db 0x1  ; greatball class pokemon
db 0x3  ; ultraball class pokemon
db 0x1  ; masterball class pokemon
db 0x5  ; final route trainer level bonus
db 0x0  ; final trainer: pokeball class pokemon
db 0x2  ; final trainer: greatball class pokemon
db 0x3  ; final trainer: ultraball class pokemon
db 0x1  ; final trainer: masterball class pokemon
;round 9 (-> Victory Road / Elite Four; final trainer 55-58)
db 0x4  ; level range
db 0x32 ; minimum level
db 0x0  ; pokeball class pokemon
db 0x1  ; greatball class pokemon
db 0x3  ; ultraball class pokemon
db 0x2  ; masterball class pokemon
db 0x5  ; final route trainer level bonus
db 0x0  ; final trainer: pokeball class pokemon
db 0x1  ; final trainer: greatball class pokemon
db 0x3  ; final trainer: ultraball class pokemon
db 0x2  ; final trainer: masterball class pokemon

; gym trainers (wBattleCount mod ROUND_BATTLES == FIRST_GYM_STEP..
; FINAL_GYM_TRAINER_STEP): same 11-byte layout as trainer_difficulty_settings,
; but with higher levels that approach the round's gym leader tier. The final
; gym trainer (mod ROUND_BATTLES == FINAL_GYM_TRAINER_STEP), fought right
; before the leader, gets the level bonus + rarer class distribution.
;   0: level range
;   1: minimum level
;   2-5: normal class counts (pokeball, greatball, ultraball, masterball)
;   6: level bonus for the final gym trainer of the round
;   7-10: class counts for that final gym trainer - same total as 2-5,
;      but shifted toward rarer classes
trainer_difficulty_settings_gym:
;round 1 (-> Gym 1, leader ace 15; final trainer 8-11)
db 0x4  ; level range
db 0x6  ; minimum level
db 0x1  ; pokeball class pokemon
db 0x1  ; greatball class pokemon
db 0x0  ; ultraball class pokemon
db 0x0  ; masterball class pokemon
db 0x2  ; final gym trainer level bonus
db 0x0  ; final trainer: pokeball class pokemon
db 0x2  ; final trainer: greatball class pokemon
db 0x0  ; final trainer: ultraball class pokemon
db 0x0  ; final trainer: masterball class pokemon
;round 2 (-> Gym 2, leader ace 21; final trainer 14-17)
db 0x4  ; level range
db 0xC  ; minimum level
db 0x1  ; pokeball class pokemon
db 0x2  ; greatball class pokemon
db 0x0  ; ultraball class pokemon
db 0x0  ; masterball class pokemon
db 0x2  ; final gym trainer level bonus
db 0x1  ; final trainer: pokeball class pokemon
db 0x2  ; final trainer: greatball class pokemon
db 0x0  ; final trainer: ultraball class pokemon
db 0x0  ; final trainer: masterball class pokemon
;round 3 (-> Gym 3, leader ace 28; final trainer 22-26)
db 0x5  ; level range
db 0x13 ; minimum level
db 0x2  ; pokeball class pokemon
db 0x2  ; greatball class pokemon
db 0x0  ; ultraball class pokemon
db 0x0  ; masterball class pokemon
db 0x3  ; final gym trainer level bonus
db 0x1  ; final trainer: pokeball class pokemon
db 0x2  ; final trainer: greatball class pokemon
db 0x1  ; final trainer: ultraball class pokemon
db 0x0  ; final trainer: masterball class pokemon
;round 4 (-> Gym 4, leader ace 31; final trainer 25-29)
db 0x5  ; level range
db 0x16 ; minimum level
db 0x1  ; pokeball class pokemon
db 0x3  ; greatball class pokemon
db 0x0  ; ultraball class pokemon
db 0x0  ; masterball class pokemon
db 0x3  ; final gym trainer level bonus
db 0x0  ; final trainer: pokeball class pokemon
db 0x3  ; final trainer: greatball class pokemon
db 0x1  ; final trainer: ultraball class pokemon
db 0x0  ; final trainer: masterball class pokemon
;round 5 (-> Gym 5, leader ace 37; final trainer 31-34)
db 0x4  ; level range
db 0x1C ; minimum level
db 0x0  ; pokeball class pokemon
db 0x4  ; greatball class pokemon
db 0x1  ; ultraball class pokemon
db 0x0  ; masterball class pokemon
db 0x3  ; final gym trainer level bonus
db 0x0  ; final trainer: pokeball class pokemon
db 0x3  ; final trainer: greatball class pokemon
db 0x2  ; final trainer: ultraball class pokemon
db 0x0  ; final trainer: masterball class pokemon
;round 6 (-> Gym 6, leader ace 45; final trainer 38-41)
db 0x4  ; level range
db 0x23 ; minimum level
db 0x0  ; pokeball class pokemon
db 0x3  ; greatball class pokemon
db 0x2  ; ultraball class pokemon
db 0x0  ; masterball class pokemon
db 0x3  ; final gym trainer level bonus
db 0x0  ; final trainer: pokeball class pokemon
db 0x2  ; final trainer: greatball class pokemon
db 0x2  ; final trainer: ultraball class pokemon
db 0x1  ; final trainer: masterball class pokemon
;round 7 (-> Gym 7, leader ace 49; final trainer 42-45)
db 0x4  ; level range
db 0x27 ; minimum level
db 0x0  ; pokeball class pokemon
db 0x2  ; greatball class pokemon
db 0x3  ; ultraball class pokemon
db 0x1  ; masterball class pokemon
db 0x3  ; final gym trainer level bonus
db 0x0  ; final trainer: pokeball class pokemon
db 0x1  ; final trainer: greatball class pokemon
db 0x4  ; final trainer: ultraball class pokemon
db 0x1  ; final trainer: masterball class pokemon
;round 8 (-> Gym 8, leader ace 57; final trainer 50-53)
db 0x4  ; level range
db 0x2F ; minimum level
db 0x0  ; pokeball class pokemon
db 0x2  ; greatball class pokemon
db 0x3  ; ultraball class pokemon
db 0x1  ; masterball class pokemon
db 0x3  ; final gym trainer level bonus
db 0x0  ; final trainer: pokeball class pokemon
db 0x1  ; final trainer: greatball class pokemon
db 0x3  ; final trainer: ultraball class pokemon
db 0x2  ; final trainer: masterball class pokemon
;round 9 (-> Victory Road / Elite Four; final trainer 56-59)
db 0x4  ; level range
db 0x35 ; minimum level
db 0x0  ; pokeball class pokemon
db 0x1  ; greatball class pokemon
db 0x3  ; ultraball class pokemon
db 0x2  ; masterball class pokemon
db 0x3  ; final gym trainer level bonus
db 0x0  ; final trainer: pokeball class pokemon
db 0x0  ; final trainer: greatball class pokemon
db 0x4  ; final trainer: ultraball class pokemon
db 0x2  ; final trainer: masterball class pokemon
