; ============================================================================================================
; Bomber for the Super Nintendo. A LoROM cartridge; the 65C816 runs in native mode with A, X and Y 16 bits wide from the
; first instruction after the reset to the last, and only words are stored to the registers (hw.s says how).
;
;   main.s      power-on, the interrupt, the main loop
;   hw.s        the registers      vars.s     the direct page      macros.s   DMA
; ============================================================================================================
include "hw.s"
include "vars.s"
include "macros.s"
include "vram.s"

    org $8000

Reset:
    sei
    clc
    xce                         ; native mode
    rep #$30                    ; the only change of the register widths in the program
    lda #$0080
    sta INIDISP                 ; forced blank (and OBSEL = 0)
    lda #$FF00
    sta NMITIMEN                ; no interrupts, no auto-joypad (and WRIO = $FF, the power-on value)
    stz MDMAEN                  ; no DMA, no HDMA
    stz v_hdma                  ; (the direct page is at 0 after a reset, and DMA reads this word)
    ; work RAM: 128 KiB at WMADD, in two runs of 64 KiB. (Not a subroutine: the stack is in what is being cleared.)
    stz WMADDL                  ; WMADDL + WMADDM
    stz WMADDH                  ; WMADDH + the next register
    dma_run 0,DMA_1REG | DMA_FIXED | (WMDATA & $FF) << 8,ZeroWord,0
    dma_run 0,DMA_1REG | DMA_FIXED | (WMDATA & $FF) << 8,ZeroWord,0
    lda #STACK_TOP
    tcs
    pea 0
    plb
    plb                         ; the data bank is 0, where the registers and the direct page are
    lda #0
    tcd
    lda #$A5C3
    sta v_seed                  ; (a seed of 0 would stay 0: the generator needs any other)
    jsr Spc_Boot
    jsr Video_Init
    jsr Ground_Init
    jsr Hs_Init
    jsr Hs_Load
    jsr Title_Enter
    lda #$0F
    sta v_bright
    lda #$FF81
    sta NMITIMEN                ; NMI on, auto-joypad on
    lda #$000F | OBSEL_VALUE << 8
    sta INIDISP                 ; the screen on, full brightness
    lda #$0F
    sta v_fade

Main_Loop:
@wait:
    lda #1
    sta v_idle
    wai
    stz v_idle
    lda v_frame
    cmp v_done
    beq @wait                   ; (woken by something else)
    sta v_done                  ; this frame's work is begun: if it runs into the next frame, that frame is counted late
    jsr Pad_Read
    jsr Game_Tick
    jsr Objs_Draw
    jsr Hud_Update
    bra Main_Loop

; ---- the vertical-blank interrupt --------------------------------------------------------------------------
Nmi:
    rep #$30
    pha
    phx
    phy
    lda RDNMI                   ; acknowledge (and RDNMI's neighbour, TIMEUP, which nothing uses)
    inc v_frame
    lda v_idle
    bne @in_time
    inc v_late                  ; the main loop is still at work: it took more than a frame
@in_time:
    jsr Vblank_Send
    ply
    plx
    pla
    rti

; Nothing else interrupts: a stray BRK, COP or IRQ comes back.
Stray:
    rti

; ---- the joypad: the auto-read has run in the first lines of the blank ---------------------------------------
Pad_Read:
    lda HVBJOY
    and #$0001
    bne Pad_Read                ; (the auto-read is still going)
    lda v_pad
    sta v_padold
    lda JOY1L
    sta v_pad
    eor v_padold
    and v_pad
    sta v_padnew                ; the buttons that went down
    rts

ZeroWord:
    word 0

include "rng.s"
include "video.s"
include "ground.s"
include "sprites.s"
include "objects.s"
include "enemies.s"
include "game.s"
include "title.s"
include "hiscore.s"
include "levels.s"
include "score.s"
include "sound.s"
include "spcboot.s"

TxtTitle:
    byte "BOMBER", 0

; ---- the program's tables and pictures, in the next bank of the cartridge -----------------------------------------
    org $018000
include "assets/sky.inc"
include "assets/font.inc"
include "assets/palette.inc"
include "assets/ground.inc"
include "assets/logo.inc"

    org $028000                 ; the sprites have a bank to themselves: their sheet is 14 KiB
include "assets/sprites.inc"

    org $038000                 ; and the sound driver, with its waves, tunes and effects, a bank
SpcImage:
    incbin "../../dist/spc.bin"
SpcImageEnd:

; ---- the vectors ----------------------------------------------------------------------------------------------
    org $FFE0
    word 0, 0                   ; (the header's end)
    word Stray                  ; $FFE4 native COP
    word Stray                  ; $FFE6 native BRK
    word Stray                  ; $FFE8 native ABORT
    word Nmi                    ; $FFEA native NMI
    word 0
    word Stray                  ; $FFEE native IRQ
    word 0, 0
    word Stray                  ; $FFF4 emulation COP
    word 0
    word Stray                  ; $FFF8 emulation ABORT
    word Stray                  ; $FFFA emulation NMI
    word Reset                  ; $FFFC emulation RESET
    word Stray                  ; $FFFE emulation IRQ/BRK
