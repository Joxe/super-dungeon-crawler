; Stores the current flipping
; 7  bit  0
; ---- ----
; xxxx xxVH
; |||| |||+ Horizontally Flipped
; |||| ||+- Vertically Flipped
ROOM_FLIP_FLAG = $00

REVERSE_A_PROGRESS = $01
X_BACKUP = $02
Y_BACKUP = $03

; Tiles on the tile sheet.
EMPTY_TILE = $24
FLOOR_TILE = $44

; ===========================
; Reads the Room Header and generates the data for the room into ROOM_LAYOUT.
; ===========================

SR_GenBG:
	; Start out with no flips.
	lda #0
	sta ROOM_FLIP_FLAG
GenBG_LoadRoomByte:
	; The X-register is holding the row we are reading *from*.
	ldx #0
	; The Y-register is holding the row we are writing *to*.
	ldy #0
; GenBG_CheckHorzontalFlip
	lda #%00000001
	and ROOM_FLIP_FLAG
	; If we are flipping horizontally, add 1 to Y so it writes on the "right side of the screen".
	; Rooms are sequential in memory so this will write to every odd byte.
	beq GenBG_CheckVerticalFlip
	iny

GenBG_CheckVerticalFlip:
	lda #%00000010
	and ROOM_FLIP_FLAG
	; If we are flipping vertically, add 23 to Y. This is the last row of the background and when flipping
	; vertically we count backwards with the Y-register. If both flips happen, Y is now 24.
	beq GenBG_LoadAndStoreRoom
	tya
	adc #22
	tay

	; When not horizontal flipping, we simply jump to the point where we load and then write the room.
	; To my knowledge we have to check an additional time since we have to always check both above.
	lda #%00000001
	and ROOM_FLIP_FLAG
	bne GenBG_LoadAndStoreRoom

	; Otherwise we have have to reverse the byte of the room which is quite annoying, but we save like
	; 200 bytes of ROM space if we do this in code!
	lda FieldQuadrants, x
	inc $450
	
	; We need both X and Y for this, so store them for now. A is what we are working on, X is the index
	; of the loop (should only run 8 times) and Y contains the result while we are working. The reverse
	; A-register is found in A after this loop is done.
	stx X_BACKUP
	sty Y_BACKUP
	ldx #0
	ldy #0
GenBG_ReverseRegALoop:
	inc $451
	asl a					; Shift A to the left, most significant bit is now in the Carry
	sta $430, x
	sta REVERSE_A_PROGRESS	; Store the progress in REVERSE_A_PROGRESS
	tya 					; Load the active the result from Y into A
	ror a 					; Rotate the Carry into A
	sta $440, x
	tay 					; Store the updated result in Y
	lda REVERSE_A_PROGRESS 	; Load the progress from REVERSE_A_PROGRESS, this sets up the A register for the next loop
	; branch if x < 8
	inx
	cpx #8
	bcc GenBG_ReverseRegALoop

	; Restore X and Y.
	ldx X_BACKUP
	ldy Y_BACKUP

	; With the reversed row in A, we now jump to where we write the room to memory.
	jmp GenBG_StoreRoom

GenBG_LoadAndStoreRoom:
	lda FieldQuadrants, x
GenBG_StoreRoom:
	sta ROOM_LAYOUT, y
	; If we are vertically flipped the Y register goes in reverse.
	lda #%00000010
	and ROOM_FLIP_FLAG
	bne GenBG_DecrementY
	iny
	iny
	jmp GenBG_CompareRows
GenBG_DecrementY:
	dey
	dey
GenBG_CompareRows
	; branch if x < 7
	inx
	cpx #6
	bcc GenBG_LoadAndStoreRoom

	; Flip status doubles as figuring out if we're done, if both are flipped we are done writing the bottom
	; right corner of the background.
	lda ROOM_FLIP_FLAG
	cmp #3
	bcs GenBG_RoomLoadDone

	; Are we currently horizontally flipped?
	lda #%00000001
	and ROOM_FLIP_FLAG
	beq GenBG_FlipHorizontal

	; Shift the flip bit left, this means that the second bit will be set and we now flip vertically.
	asl ROOM_FLIP_FLAG
	jmp GenBG_LoadRoomByte
GenBG_FlipHorizontal:
	inc ROOM_FLIP_FLAG
	jmp GenBG_LoadRoomByte
GenBG_RoomLoadDone:

	rts
