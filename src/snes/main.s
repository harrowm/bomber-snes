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
    jsr Ppu_Init
    lda #$0F
    sta v_bright
    lda #$FF81
    sta NMITIMEN                ; NMI on, auto-joypad on
    lda #$000F
    sta INIDISP                 ; the screen on, full brightness (OBSEL = 0)

Main_Loop:
    lda v_frame
    sta t0
@wait:
    wai
    lda v_frame
    cmp t0
    beq @wait
    jsr Pad_Read
    bra Main_Loop

; ---- the vertical-blank interrupt --------------------------------------------------------------------------
Nmi:
    rep #$30
    pha
    phx
    phy
    lda RDNMI                   ; acknowledge (and RDNMI's neighbour, TIMEUP, which nothing uses)
    inc v_frame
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

; The pictures' own set-up comes in Phase 1; for now the screen is the backdrop colour alone.
Ppu_Init:
    lda #$0080
    sta VMAIN                   ; (VMAIN = $80: the address steps after the high byte; VMADDL is set next)
    stz VMADDL
    dma_run 0,DMA_2REG | DMA_FIXED | (VMDATAL & $FF) << 8,ZeroWord,0
    stz CGADD_PAIR              ; colour 0 (the pair $2120 + CGADD: nothing is written to CGDATA)
    dma_run 0,DMA_2WR | (CGDATA & $FF) << 8,Backdrop,2
    stz TM                      ; no layers: the backdrop alone (TM + TS)
    rts

ZeroWord:
    word 0
Backdrop:
    word $5C00                  ; a blue (BGR 15-bit: blue in the top five bits)

include "rng.s"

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
