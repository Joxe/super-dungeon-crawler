DrawUserInterface:
	lda #$20
	sta PPU_ADDR
	lda #$00
	sta PPU_ADDR

; Draw the background of the UI area with the empty tile.
	ldx #224 ; The number of tiles to clear.
ClearUILoop:
	lda #EMPTY_TILE
	sta PPU_DATA
	dex
	cpx #0
	bne ClearUILoop

; Draw the UI.
; Put the PPU at the point where we want to draw LIFE.
	lda #$20
	sta PPU_ADDR
	lda #$62
	sta PPU_ADDR

	ldx #0
LifeLoop:
	lda TextLife, x
	sta PPU_DATA
	inx
	cpx #4
	bne LifeLoop

; Put the PPU at the point where we want to draw MANA.
	lda #$20
	sta PPU_ADDR
	lda #$A2
	sta PPU_ADDR

	ldx #0
ManaLoop:
	lda TextMana, x
	sta PPU_DATA
	inx
	cpx #4
	bne ManaLoop

	rts
