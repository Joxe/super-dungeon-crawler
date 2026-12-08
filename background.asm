; ===========================
; Setup Background
; $01 holds the current row we are drawing (on the game screen, not 1:1 with PPU row).
; $02 holds the current column we are drawing
; ===========================

TextLife:
	; Spells "LIFE"
	.db $15, $12, $0F, $0E
TextMana:
	; Spells "MANA"
	.db $16, $0A, $17, $0A

EMPTY_TILE = $24

LoadBackground:
	lda PPU_STATUS

	lda #$20
	sta PPU_ADDR
	lda #$00
	sta PPU_ADDR

	ldx #224
ClearUILoop:
	lda #EMPTY_TILE
	sta PPU_DATA
	dex
	cpx #0
	bne ClearUILoop

; Draw the UI.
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

; Draw the actual game screen.
	lda #$20
	sta PPU_ADDR
	lda #$E0
	sta PPU_ADDR
	; We cheat a bit and start on column 1 and row 1.
	lda #0
	sta $01
	sta $02

DrawLine:
	; Is this row 1?
	lda #0
	cmp $01
	beq DrawEmpty

	; Is this row 22?
	lda #22
	cmp $01
	beq DrawEmpty

	; Is this column 0?
	lda #0
	cmp $02
	beq DrawEmpty

	; Is this column 31?
	lda #31
	cmp $02
	beq DrawEmpty

	; Is this column 1, if so we should we drawing the right side of the screen.
	lda #1
	cmp $02
	beq DrawLeftSide

	; Is this column 30, if so we should we drawing the right side of the screen.
	lda #30
	cmp $02
	beq DrawRightSide

	lda #1
	cmp $01
	bne DrawBottomRow
	lda #$34
	jmp DrawIncrement
DrawBottomRow:
	lda #21
	cmp $01
	bne DrawEmpty
	lda #$33
	jmp DrawIncrement

DrawLeftSide:
	; Is this Row 1?
	lda #1
	cmp $01
	beq DrawTopLeftCorner
	; Is this row 21?
	lda #21
	cmp $01
	beq DrawBottomLeftCorner
	; It's the left wall
	lda #$32
	jmp DrawIncrement
DrawTopLeftCorner:
	lda #$35
	jmp DrawIncrement
DrawBottomLeftCorner:
	lda #$38
	jmp DrawIncrement

DrawRightSide:
	; Is this row 1?
	lda #1
	cmp $01
	beq DrawTopRightCorner
	; Is this row 21?
	lda #21
	cmp $01
	beq DrawBottomRightCorner
	; It's the right wall
	lda #$30
	jmp DrawIncrement
DrawTopRightCorner:
	lda #$36
	jmp DrawIncrement
DrawBottomRightCorner:
	lda #$37
	jmp DrawIncrement

DrawEmpty:
	lda #EMPTY_TILE
DrawIncrement:
	sta PPU_DATA
; Increments the column and wraps around to the new row if we go past the end of the screen.
	ldx $02
	inx
	cpx #32
	; Do we need to go a new row?
	beq NewRow
	; Else, store the current column and repeat
	stx $02
	jmp DrawLine
NewRow:
	ldx $01
	inx
	; Is the incremented row outside of where we should draw?
	cpx #23
	beq BackgroundDone
	; Otherwise, store the new row in RAM
	stx $01
	; And set the current column to 0
	lda #0
	sta $02
	jmp DrawLine

BackgroundDone:
	; Clear out scratch data.
	lda #0
	sta $01
	sta $02

	; Reset scroll back to the top-left
	lda #$20
	sta PPU_ADDR
	lda #$00
	sta PPU_ADDR
