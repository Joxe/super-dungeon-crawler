; ===========================
; NESASM things, I think
; ===========================

	.inesprg 1   ; 1x 16KB PRG code
	.ineschr 1   ; 1x  8KB CHR data
	.inesmap 0   ; mapper 0 = NROM, no bank swapping
	.inesmir 1   ; background mirroring

; ===========================
; Defines
; Bytes $00 to $0F are in-functions scratch memory. If you call JSR expect all data in there to be invalidated
; so make sure that you save any data you want to keep before calling a function. You can of course skip this
; step if you know for sure that the subroutine won't modify the memory values but you take the consequences.
;
; To reduce boilerplate code in every subroutine you are not required to maintain the A, X and Y registers.
; Some might still do that if it makes sense for the subroutine but generally any larger subroutine are free
; to use registers however they want.
; ===========================

JOYPAD_1_STATE = $10
JOYPAD_2_STATE = $11
PLAYER_XPOS = $12
PLAYER_YPOS = $13
SHOOT_COOLDOWN = $14
; Enemy position is hardcoded for now
ENEMY_XPOS = $15
ENEMY_YPOS = $16

	.include "ppu_defines.asm"

; Room header
; Each side of the room has 2 bits for doors. 00 00 00 00
;	00 means no door
;	01 means the right side has a door (clockwise around the room)
;	10 means the left side has a door (clockwise around the room)
;	11 means something, maybe big door? TODO
ROOM_EXITS = $0400

; Holds the upper two corners of a room, one nibble each.
; 	1111 0000 is the layout of the upper left corner
; 	0000 1111 is the layout of the upper right corner
ROOM_CORNERS_UP = $0401

; Holds the lower two corners of a room, one nibble each.
; 	1111 0000 is the layout of the lower left corner
; 	0000 1111 is the layout of the lower right corner
ROOM_CORNERS_DOWN = $0402

; Holds the enemy layout for the room. Most significant nibble is the strength
; of the enemies and the least significant nibble is the amount.
ROOM_ENEMIES = $0403

; ^
; Leave some space for more header stuff.
; v

; The current room layout (the tiles themselves) are loaded into these memory locations.
; Rooms are stored in row order, left to right, top to bottom. Each bit refers to 4 tiles and the background
; generation will use this data to actually create the tiles.
ROOM_LAYOUT = $0410
; |
; V
; 24 bytes until $0427

; The NMI writes a 1 into this memory location when it's done so we know we can move on the next frame.
NMI_DONE = $0500

; Memory locations to poll for controller input.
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
	lda #$00
	sta $0000, x
	sta $0100, x
	sta $0200, x
	sta $0400, x
	sta $0500, x
	sta $0600, x
	sta $0700, x
	; Not sure why this part of memory is set to $FE. This might be for the audio chip?
	; The NES Dev Wiki says 'Variables used by sound player, and possibly other variables'
	; on their typical memory map sample.
	lda #$FE
	sta $0300, x
	inx
	bne ClearMemoryLoop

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

	jsr DrawUserInterface

	; Set up the background, this should probably be moved at some point. We want to know if we *should*
	; update the background and then call this during the game loop.
	jsr DrawBackground

	; Enable NMI, sprites from pattern 0, background from pattern 1
	; 7  bit  0
	; ---- ----
	; VPHB SINN
	; |||| ||||
	; |||| ||++- Base nametable address
	; |||| ||    (0 = $2000; 1 = $2400; 2 = $2800; 3 = $2C00)
	; |||| |+--- VRAM address increment per CPU read/write of PPUDATA
	; |||| |     (0: add 1, going across; 1: add 32, going down)
	; |||| +---- Sprite pattern table address for 8x8 sprites
	; ||||       (0: $0000; 1: $1000; ignored in 8x16 mode)
	; |||+------ Background pattern table address (0: $0000; 1: $1000)
	; ||+------- Sprite size (0: 8x8 pixels; 1: 8x16 pixels – see PPU OAM#Byte 1)
	; |+-------- PPU master/slave select
	; |          (0: read backdrop from EXT pins; 1: output color on EXT pins)
	; +--------- Vblank NMI enable (0: off, 1: on)
	lda #%10010000
	sta PPU_CTRL

	; Enable Sprites, enable background
	; 7  bit  0
	; ---- ----
	; BGRs bMmG
	; |||| ||||
	; |||| |||+- Greyscale (0: normal color, 1: greyscale)
	; |||| ||+-- 1: Show background in leftmost 8 pixels of screen, 0: Hide
	; |||| |+--- 1: Show sprites in leftmost 8 pixels of screen, 0: Hide
	; |||| +---- 1: Enable background rendering
	; |||+------ 1: Enable sprite rendering
	; ||+------- Emphasize red (green on PAL/Dendy)
	; |+-------- Emphasize green (red on PAL/Dendy)
	; +--------- Emphasize blue
	lda #%00011110
	sta PPU_MASK

	; TODO Should be at a good location at some point
	jsr SR_GenerateRoom

; Game Loop
GameLoop:
	lda #0
	sta NMI_DONE

	jsr MovePlayer

WaitForNMI:
	lda #1
	cmp NMI_DONE
	bne WaitForNMI
	; Wait for the next frame to be drawn so we can continue execution
	jmp GameLoop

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
; Update the background by calling 'jsr LoadBackground'
; ===========================

	.include "background.asm"

; ===========================
; Updates the user interface to match the current state of the player.
; ===========================

	.include "user_interface.asm"

	.include "generate_background.asm"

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
	.org $E000
; ===========================

PaletteData:
	; Background palette data
	.db $0F, $3D, $2D, $30, $0F, $35, $36, $37, $0F, $39, $3A, $3B, $0F, $3D, $3E, $0F
	; Sprite palette data
	.db $0F, $17, $30, $39, $0F, $2D, $1C, $22, $0F, $1C, $15, $14, $0F, $02, $38, $3C

TextLife:
	; Spells "LIFE"
	.db $15, $12, $0F, $0E
TextMana:
	; Spells "MANA"
	.db $16, $0A, $17, $0A
CornerOut:
	.db $30, $31, $32, $33
Walls:
	.db $34, $35, $36, $37
CornerIn:
	.db $40, $41, $42, $43

; ===========================
; The various corners of rooms. Each is 6 bytes long so you can refer to them with 'lda FieldQuadrants, x'
; where X is a multiple of 6.
; ===========================

FieldQuadrants:
FieldQuadrant_0:
	.db %11111111
	.db %10000000
	.db %10000000
	.db %10000000
	.db %10000000
	.db %10000000

; ===========================
; Sprites?
; ===========================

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
	.org $0000
; ===========================

	; includes 8KB graphics file
	.incbin "char.chr"
