; Stores the current flipping. We increase this during the room generation to flip
; the top right, bottom left and bottom right corner appropriately.
; 7  bit  0
; ---- ----
; xxxx xxVH
; |||| |||+ Horizontally Flipped
; |||| ||+- Vertically Flipped
ROOM_FLIP_FLAG = $00

; The rooms are programatically reversed to save ROM space, during that process we need
; to store some progress in RAM.
REVERSE_A_PROGRESS = $01
; During the same reversing process we also need to back up X and Y.
X_BACKUP = $02
Y_BACKUP = $03

; Tiles on the tile sheet.
EMPTY_TILE = $24
FLOOR_TILE = $44

; ===========================
; Reads the currently set ROOM_HEADER and generates the data for the room into ROOM_LAYOUT.
; ===========================

SR_GenerateRoom:
	; Start out with no flips.
	lda #0
	sta ROOM_FLIP_FLAG
GenRoom_GenerateRoomCorner:
	; The X-register is holding the row we are reading *from*.
	ldx #0
	; The Y-register is holding the row we are writing *to*.
	ldy #0
; GenRoom_CheckHorzontalFlip:
	lda #%00000001
	and ROOM_FLIP_FLAG
	; If we are flipping horizontally, add 1 to Y so it writes on the "right side of the screen".
	; Rooms are sequential in memory so this will write to every odd byte.
	; We are checking one flag only, so we can rely on the Zero flag from the AND instruction.
	beq GenRoom_CheckVerticalFlip
	iny

GenRoom_CheckVerticalFlip:
	lda #%00000010
	and ROOM_FLIP_FLAG
	; If we are flipping vertically, add 23 to Y. This is the last row of the background and when flipping
	; vertically we count backwards with the Y-register. If both flips happen, Y is now 24.
	; We are checking one flag only, so we can rely on the Zero flag from the AND instruction.
	beq GenRoom_ApplyFlipping
	tya
	adc #22
	tay

GenRoom_ApplyFlipping:
	; When not horizontal flipping, we simply jump to the point where we load and then write the room.
	lda #%00000001
	and ROOM_FLIP_FLAG
	; We are checking one flag only, so we can rely on the Zero flag from the AND instruction.
	beq GenRoom_LoadAndStoreRoom

	; Otherwise we have have to reverse the byte of the room which is quite annoying, but we save like
	; 200 bytes of ROM space if we do this in code!
	lda FieldQuadrants, x
	
	; We need both X and Y for this, so store them for now. A is what we are working on, X is the index
	; of the loop (should only run 8 times) and Y contains the result while we are working. The reverse
	; A-register is found in A after this loop is done.
	stx X_BACKUP
	sty Y_BACKUP
	ldx #0
	ldy #0
GenRoom_ReverseRegALoop:
	asl a					; Shift A to the left, most significant bit is now in the Carry
	sta REVERSE_A_PROGRESS	; Store the progress in REVERSE_A_PROGRESS
	tya 					; Load the active the result from Y into A
	ror a 					; Rotate the Carry into A
	tay 					; Store the updated result in Y
	lda REVERSE_A_PROGRESS 	; Load the progress from REVERSE_A_PROGRESS, this sets up the A register for the next loop
	; loop if x < 8
	inx
	cpx #8
	bcc GenRoom_ReverseRegALoop
	tya						; Transfer the complete result from Y to A, A is now reversed.

	; Restore X and Y.
	ldx X_BACKUP
	ldy Y_BACKUP

	; With the reversed row in A, we now jump to where we write the room to memory.
	jmp GenRoom_StoreRoom

GenRoom_LoadAndStoreRoom:
	lda FieldQuadrants, x
GenRoom_StoreRoom:
	sta ROOM_LAYOUT, y
	; If we are vertically flipped the Y register goes in reverse.
	lda #%00000010
	and ROOM_FLIP_FLAG
	; We are checking one flag only, so we can rely on the Zero flag from the AND instruction.
	beq GenRoom_IncrementY
	dey
	dey
	jmp GenRoom_CompareRows
GenRoom_IncrementY:
	iny
	iny
GenRoom_CompareRows
	inx
	cpx #6
	; loop if x < 6
	bcc GenRoom_ApplyFlipping

	; Flip status doubles as figuring out if we're done, if both are flipped we are done writing the bottom
	; right corner of the background.
	lda ROOM_FLIP_FLAG
	cmp #3
	; if ROOM_FLIP_FLAG >= 3 we are done
	bcs GenRoom_GenerateDone
	; 00 -> 01 -> 10 -> 11
	inc ROOM_FLIP_FLAG
	jmp GenRoom_GenerateRoomCorner

GenRoom_GenerateDone:

	rts
