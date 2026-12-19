; subtracts the amount the player paid from their money
; OUTPUT: carry = 0(success) or 1(fail because there is not enough money)
SubtractAmountPaidFromMoney_::
	ld de, wPlayerMoney
	ld hl, hMoney ; total price of items
	ld c, 3 ; length of money in bytes
	call StringCmp
	ret c
	ld de, wPlayerMoney + 2
	ld hl, hMoney + 2 ; total price of items
	ld c, 3 ; length of money in bytes
	predef SubBCDPredef ; subtract total price from money
	ld a, MONEY_BOX
	ld [wTextBoxID], a
	call DisplayTextBoxID ; redraw money text box
	and a
	ret

; Reject a sale before confirmation if the full quote would not fit.
; Simulate the three packed BCD additions without writing either operand.
CheckSaleProceeds::
	ld hl, wPlayerMoney + 2
	ld de, hMoney + 2
	ld b, 3
	and a
.digitPair
	ld a, [de]
	adc [hl]
	daa
	dec hl
	dec de
	dec b ; preserves carry
	jr nz, .digitPair
	ret nc
	ld hl, .walletFull
	call PrintText
	scf
	ret

.walletFull
	text "You can't hold"
	line "that much money!"
	prompt
