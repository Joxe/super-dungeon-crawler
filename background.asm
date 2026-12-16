; ===========================
; Setup Background
; $01 holds the current row we are drawing (on the game screen, not 1:1 with PPU row).
; $02 holds the current column we are drawing
; ===========================

ROW = $01
COLUMN = $02

; Tile definitions
; The Empty Tile just next to Z in the second pattern memory.
EMPTY_TILE = $24
FLOOR_TILE = $44

TOP_ROW = 0
RIGHT_COLUMN = 30
BOTTOM_ROW = 21
LEFT_COLUMN = 1

OOB_COLUMN = 32
OOB_ROW = 23

LoadBackground:
	lda PPU_STATUS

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

; Draw the actual game screen.
	lda #$20
	sta PPU_ADDR
	lda #$E0
	sta PPU_ADDR

	; Reset the column and row counters.
	lda #0
	sta COLUMN
	sta ROW

; ===========================
; Draws the walls and corners around the play field. We check column first so the order is important,
; otherwise we would draw a row over the entire screen with this setup. There's technically nothing wrong
; by going row first but column first made sense to me. This could potentially be rewritten so we can use
; INX rather than LDX, but the difference is next to nothing (1 byte ROM memory per call, same cycle count).
; ===========================
DrawLoop:
	; Left column of walls
	lda #LEFT_COLUMN
	ldx #1
	cmp COLUMN
	beq DrawSideColumn
	bcs DrawEmpty ; Left of the left wall

	; Right column of walls
	lda #RIGHT_COLUMN
	ldx #3
	cmp COLUMN
	beq DrawSideColumn
	bcc DrawEmpty ; To the right of the right wall

	; Top row of walls (no corners)
	lda #TOP_ROW
	ldx #2
	cmp ROW
	beq DrawSideRow

	; Bottom row of walls (no corners)
	lda #BOTTOM_ROW
	ldx #0
	cmp ROW
	beq DrawSideRow
	bcc DrawEmpty ; Below the bottom wall

	; At this point we know we are within the walls, so draw the floor tile.
	lda #FLOOR_TILE
	jmp DrawIncrement

DrawSideRow:
	lda Walls, x
	jmp DrawIncrement

; ===========================
; Drawing Columns checks the row and loads the correct tile into the A register before jumping to DrawIncrement.
; Empty -> Corner -> Wall -> Corner -> Empty
; ===========================
DrawSideColumn:
	lda #BOTTOM_ROW
	cmp ROW
	bcc DrawEmpty ; Above the corner
	beq DrawBottomCorner

	lda #TOP_ROW
	cmp ROW
	beq DrawTopCorner

	lda Walls, x
	jmp DrawIncrement
DrawTopCorner:
	lda CornerIn, x
	jmp DrawIncrement
DrawBottomCorner:
	dex
	lda CornerIn, x
	jmp DrawIncrement

; ===========================
; Draws the empty tile, falls through to DrawIncrement since this is called at many places in the code.
; ===========================
DrawEmpty:
	lda #EMPTY_TILE

; ===========================
; Pushes the tile in the A register to the PPU and increments the Column ($02). If the column goes past the screen
; width we increment Row ($01) and reset Column back to 0.
; ===========================
DrawIncrement:
	sta PPU_DATA

	; Increments the column and wraps around to the new row if we go past the end of the screen.
	ldx COLUMN
	inx
	cpx #OOB_COLUMN

	; Do we need to go a new row?
	beq NewRow

	; Else, store the current column and repeat
	stx COLUMN
	jmp DrawLoop
NewRow:
	ldx ROW
	inx
	
	; Is the incremented row outside of where we should draw?
	cpx #OOB_ROW
	beq BackgroundDone

	; Otherwise, store the new row in RAM
	stx ROW

	; And set the current column to 0
	lda #0
	sta COLUMN
	jmp DrawLoop

BackgroundDone:
	; Clear out scratch data.
	; TODO: Not sure if this is good practice or not, maybe all functions should take for granted that scratch
	; memory won't be clear and clear it themselves.
	lda #0
	sta COLUMN
	sta ROW

	; Reset scroll back to the top-left
	lda #$20
	sta PPU_ADDR
	lda #$00
	sta PPU_ADDR
