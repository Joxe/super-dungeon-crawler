; ===========================
; NESASM things, I think
; ===========================

	.inesprg 1   ; 1x 16KB PRG code
	.ineschr 1   ; 1x  8KB CHR data
	.inesmap 0   ; mapper 0 = NROM, no bank swapping
	.inesmir 1   ; background mirroring

; ===========================
; Defines
; ===========================

JOYPAD_1_STATE = $10
JOYPAD_2_STATE = $11
PLAYER_XPOS = $12
PLAYER_YPOS = $13
SHOOT_COOLDOWN = $14
; Enemy position is hardcoded for now
ENEMY_XPOS = $15
ENEMY_YPOS = $16
NMI_DONE = $0100

; PPU Registers
PPU_CTRL = $2000
PPU_MASK = $2001
PPU_STATUS = $2002
OAM_ADDR = $2003
PPU_ADDR = $2006
PPU_DATA = $2007
OAM_DMA = $4014

PALETTE_BG_HI = $3F
PALETTE_BG_LO = $00
PALETTE_SPR_HI = $3F
PALETTE_SPR_LO = $10

SPR_ATTR_HI = $02
SPR_ATTR_LO = $00

JOYPAD_1 = $4016
JOYPAD_2 = $4017

BUTTON_A      = 1 << 7
BUTTON_B      = 1 << 6
BUTTON_SELECT = 1 << 5
BUTTON_START  = 1 << 4
BUTTON_UP     = 1 << 3
BUTTON_DOWN   = 1 << 2
BUTTON_LEFT   = 1 << 1
BUTTON_RIGHT  = 1 << 0

; ===========================
; Code start
; ===========================

	.bank 0
	.org $C000
Reset:
	SEI          ; disable IRQs
	CLD          ; disable decimal mode
	LDX #$40
	STX $4017    ; disable APU frame IRQ
	LDX #$FF
	TXS          ; Set up stack
	INX          ; now X = 0
	STX $2000    ; disable NMI
	STX $2001    ; disable rendering
	STX $4010    ; disable DMC IRQs

; First wait for vblank to make sure PPU is ready
VBlankWaitFirst:
	BIT PPU_STATUS
	BPL VBlankWaitFirst

; While we wait, we might as well clear the RAM so it is in a known state. On cold boot the RAM is
; essentially random/hardware specific and on a reset it is left unchanged from the previous run.
ClearMemoryLoop:
	LDA #$00
	STA $0000, x
	STA $0100, x
	STA $0200, x
	STA $0400, x
	STA $0500, x
	STA $0600, x
	STA $0700, x
	LDA #$FE
	STA $0300, x
	INX
	BNE ClearMemoryLoop

; Second wait for vblank, PPU is ready after this
VBlankWaitSecond:
	BIT PPU_STATUS
	BPL VBlankWaitSecond

; ===========================
; The PPU is ready and the program starts here
; ===========================

; Setup PPU to accept palettes.
	lda PPU_STATUS
	lda #PALETTE_BG_HI
	sta PPU_ADDR
	lda #PALETTE_BG_LO
	sta PPU_ADDR
	
; Start loading palettes
	ldx #$00
LoadPalettesLoop:
	lda PaletteData, x
	sta PPU_DATA
	inx
	; 32 loops, the PPU advances the address written to automatically so this fills both palettes.
	cpx #$20
	bne LoadPalettesLoop

; ===========================
; Setup sprites
; ===========================

LoadSprites:
	ldx #$00
LoadSpritesLoop:
	lda Sprites,x
	sta $0200,x
	inx
	cpx #$14
	bne LoadSpritesLoop

	lda $0200
	sta PLAYER_YPOS
	lda $0203
	sta PLAYER_XPOS

; ===========================
; Setup Background
; $01 holds the current row we are drawing (on the game screen, not 1:1 with PPU row).
; $02 holds the current column we are drawing
; ===========================

LoadBackground:
	lda PPU_STATUS
	lda #$20
	sta PPU_ADDR
	lda #$E1
	sta PPU_ADDR
	; We cheat a bit and start on column 1 and row 1.
	lda #1
	sta $01
	sta $02

DrawLine:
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
	lda #$24
	jmp DrawIncrement
DrawBottomRow:
	lda #21
	cmp $01
	bne DrawEmpty
	lda #$23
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
	lda #$22
	jmp DrawIncrement
DrawTopLeftCorner:
	lda #$25
	jmp DrawIncrement
DrawBottomLeftCorner:
	lda #$28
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
	lda #$20
	jmp DrawIncrement
DrawTopRightCorner:
	lda #$26
	jmp DrawIncrement
DrawBottomRightCorner:
	lda #$27
	jmp DrawIncrement

DrawEmpty:
	lda #$00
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
	cpx #22
	beq BackgroundDone
	; Otherwise, store the new row in RAM
	stx $01
	; And set the current column to 0
	lda #0
	sta $02
	jmp DrawLine

BackgroundDone:
	; Reset scroll back to the top-left
	lda #$20
	sta PPU_ADDR
	lda #$00
	sta PPU_ADDR

	; Enable NMI, sprites from pattern 0, background from pattern 1
	lda #%10000000
	sta PPU_CTRL

	; Enable Sprites, enable background
	lda #%00011110
	sta PPU_MASK

; Game Loop
GameLoop:
	lda #0
	sta NMI_DONE

	jsr MovePlayer
	jsr Shoot

Forever:
	lda #1
	cmp NMI_DONE
	beq GameLoop
	; Wait for the next frame to be drawn so we can continue execution
	jmp Forever

; ===========================
; Moves the player sprite around the screen, very basic in its implementation and doesn't
; handle multiple directions being pressed at once (it applies all held directions).
; Invalidates registers A, X and Y.
; ===========================

MovePlayer:
	ldx PLAYER_XPOS
	ldy PLAYER_YPOS
; Check Right
	lda JOYPAD_1_STATE
	and #BUTTON_RIGHT
	beq MoveCheckLeft
	inx
MoveCheckLeft:
	lda JOYPAD_1_STATE
	and #BUTTON_LEFT
	beq MoveCheckUp
	dex
MoveCheckUp:
	lda JOYPAD_1_STATE
	and #BUTTON_UP
	beq MoveCheckDown
	dey
MoveCheckDown:
	lda JOYPAD_1_STATE
	and #BUTTON_DOWN
	beq MoveCheckReturn
	iny
MoveCheckReturn:
	sty PLAYER_YPOS
	sty $0200
	stx PLAYER_XPOS
	stx $0203
	rts

; ===========================
; Shoot
; ===========================

Shoot:
	lda JOYPAD_1_STATE
	and #BUTTON_B
	beq DoShoot
	rts
DoShoot:
	rts

; ===========================
; Controller polling subroutine
; Controller(s) are read by setting $4016 to 1 and then to 0 to latch the input. Then we read
; the bits one-by-one to see what the controller state is. The state of the controller is
; stored in JOYPAD_1_STATE and JOYPAD_2_STATE which other parts of the code can use to check 
; controller state without polling.
; ===========================

PollControllers:
	lda #$01
	sta JOYPAD_1
	; Store 1 in the state, this will be the signal for the BCC to stop the loop.
	sta JOYPAD_1_STATE
	sta JOYPAD_2_STATE
	lda #$00
	sta JOYPAD_1

PollJoypad1Loop:
	; We read controller input one bit at a time, so at most we have a 00000001 here.
	lda JOYPAD_1
	; Logical Shift Right puts that bit into the carry so if carry is set, button was down.
	lsr a
	; Rotate Left will take the carry bit and shift it into the state variable.
	rol JOYPAD_1_STATE
	bcc PollJoypad1Loop

PollJoypad2Loop:
	lda JOYPAD_2
	lsr a
	rol JOYPAD_2_STATE
	bcc PollJoypad2Loop

	; Return from PollControllers
	rts

; ===========================
; Non-maskable Interrupt
; ===========================

NMI:
	; Push registers onto the stack so they are left unchanged during the NMI.
	pha
	txa
	pha
	tya
	pha

	; Load Sprites
	lda #$00
	sta OAM_ADDR
	lda #$02
	sta OAM_DMA

	jsr PollControllers

	; Store a 1 in NMI_DONE so the main loop know we are done with this frame.
	lda #1
	sta NMI_DONE

	; Pull the registers from the stack, reverse order from the push at the start.
	pla
	tay
	pla
	tax
	pla

	; Return from NMI
	rti

; ===========================
; Data
; ===========================

; ===========================
	.bank 1
	.org $E000     ; first of the three vectors starts here
; ===========================

PaletteData:
	; Background palette data
	.db $0F, $2D, $00, $0F, $0F, $35, $36, $37, $0F, $39, $3A, $3B, $0F, $3D, $3E, $0F
	; Sprite palette data
	.db $0F, $17, $30, $39, $0F, $2D, $1C, $22, $0F, $1C, $15, $14, $0F, $02, $38, $3C

Sprites:
PlayerSprite:
	.db $80, $01, $00, $80
EnemySprites:
	.db $90, $02, %00000001, $90
	.db $90, $02, %01000001, $98
	.db $98, $12, %00000001, $90
	.db $98, $12, %01000001, $98

BackgroundTiles:
	.db $20, $21, $22, $23, $24, $25

	; The 6502 expects these vectors at the end of the adressable memory.
	.org $FFFA
	; when an NMI happens (once per frame if enabled) the processor will jump to the label NMI:
	.dw NMI
	; when the processor first turns on or is reset, it will jump to the label Reset:
	.dw Reset
	; external interrupt IRQ is not used in this tutorial
	.dw 0

; ===========================
	.bank 2
; ===========================
	.org $0000
	; includes 8KB graphics file
	.incbin "char.chr"