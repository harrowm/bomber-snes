; ============================================================================================================
; The picture processor: its set-up, the sky, the text layer, the fade, and what the interrupt sends it every frame.
; ============================================================================================================

; ---- power-on: every register the program relies on is put to a known state, by word stores to register pairs -----
Ppu_Init:
    a16
    i16
    lda #$0080 | OBSEL_VALUE << 8
    sta INIDISP                 ; forced blank, and the sprites' size and where their tiles are
    stz OAMADDL                 ; the sprite table's address (OAMADDL + OAMADDH), rotation off
    lda #$0009
    sta BGMODE                  ; mode 1 (two 4-bit layers and a 2-bit one), the 2-bit layer on top; no mosaic (MOSAIC = 0)
    lda #VRAM_BG1_MAP >> 8 | 1 | (VRAM_BG2_MAP >> 8) << 8
    sta BG1SC                   ; BG1 64 x 32 tiles ($31), BG2 32 x 32 ($38): BGnSC is the map's address in steps of $400 words, times 4
    lda #VRAM_TEXT_MAP >> 8 | 1
    sta BG3SC                   ; BG3 64 x 32 ($41: the text is in the left half, the right half is empty, for text to slide in from); BG4 unused
    lda #VRAM_BG1_TILES >> 12 | (VRAM_FONT >> 12) << 8
    sta BG12NBA                 ; BG12NBA + BG34NBA: where the tiles are, in steps of $1000 words (BG1, BG2 | BG3, BG4)
    stz W12SEL                  ; windows off: W12SEL + W34SEL
    stz WOBJSEL                 ; WOBJSEL + WH0
    stz WH1                     ; WH1 + WH2
    stz WH3                     ; WH3 + WBGLOG
    lda #$1700
    sta WOBJLOG                 ; WOBJLOG, and TM = the ground (BG1), the logo (BG2), the text (BG3) and the sprites (bit 4)
    stz TS                      ; TS + TMW: nothing on the sub screen
    stz TSW                     ; TSW + CGWSEL
    lda #$E000
    sta CGADSUB                 ; no colour math (CGADSUB), and the fixed colour black (COLDATA, all three channels)
    stz SETINI                  ; normal screen (SETINI + the register after it, which is read only)
    rts

; ---- everything that is put in video RAM and the colours before the screen comes on ------------------------------
Video_Init:
    a16
    i16
    jsr Ppu_Init
    ; clear video RAM: 64 KiB of zero words (tile 0 of the font is a space, so a cleared text map is blank)
    lda #$0080
    sta VMAIN
    stz VMADDL
    dma_run 0,DMA_2REG | DMA_FIXED | (VMDATAL & $FF) << 8,ZeroWord,0
    ; the font, and the text's palettes (colour 1 up: colour 0 is the backdrop)
    vram_dma VRAM_FONT,Font,FONT_COUNT * 16
    cgram_dma 1,TextPalette + 2,62
    ; the pictures: the sprites' sheet, the ground's tiles and the logo's after them, and their palettes
    vram_dma VRAM_SPRITES,SpriteSheet,SHEET_BYTES
    vram_dma VRAM_BG1_TILES,GroundTiles,GROUND_TILES * 32
    vram_dma VRAM_BG1_TILES + GROUND_TILES * 16,LogoTiles,LOGO_TILES * 32
    cgram_dma 128,SpritePalette,32  ; sprite palette 0
    cgram_dma 80,SpritePalette,32  ; BG palette 5: the logo's colours are the game's
    cgram_dma 64,GroundPalettes,32  ; BG palette 4: the ground (the first sky's)
    jsr Scroll_Init
    jsr Oam_Init
    jsr Sky_Init
    stz v_dirty
    lda #DIRTY_TEXT
    sta v_dirty
    rts

; The scroll registers (two writes each, the low byte first) are set by DMA that writes each register twice: horizontal 0, and
; vertical -1, because the picture shows a layer one line further down than its tile rows say (so that row 12 of the map is at
; line 96, as it should be).
Scroll_Init:
    a16
    i16
    ldx #DMA_2WR | (BG1HOFS & $FF) << 8
    ldy #ScrollInit & $FFFF
@reg:
    stx DMAP                    ; DMAP + BBAD
    sty A1T
    lda #^ScrollInit
    sta A1B
    lda #2
    sta DAS
    lda v_hdma
    ora #1
    sta MDMAEN
    iny
    iny
    txa
    clc
    adc #$0100                  ; the next register
    tax
    cpx #DMA_2WR | ((BG4VOFS + 1) & $FF) << 8
    bcc @reg
    rts

ScrollInit:
    repeat 4
        word 0, $FFFF
    endrepeat

; The sprite table: every sprite is put off the bottom of the screen (line $F0), small, and then it is sent.
Oam_Init:
    a16
    i16
    ldx #0
    lda #$F000                  ; x 0, y $F0
@each:
    sta OAM_SHADOW,x
    inx
    inx
    stz OAM_SHADOW,x            ; tile 0, no flips, palette 0 (and this word's own neighbour is next)
    inx
    inx
    lda #$F000
    cpx #128 * 4
    bcc @each
    ; the 32 bytes after the 128 entries (the high bits: x's ninth bit and the size) are 0: work RAM was cleared
    stz OAMADDL
    dma_run 0,DMA_1REG | (OAMDATA & $FF) << 8,OAM_SHADOW,544
    rts

; ---- the sky: HDMA gives every scan line its own colour 0, from a table per sky ----------------------------------------
; Two channels run every frame: channel 1 writes colour number 0 into CGADD at the start of every line, channel 2 then writes
; that line's colour (two bytes) to CGDATA. The table for the sky is in ROM; changing the sky is changing channel 2's address.
Sky_Init:
    a16
    i16
    lda #DMA_1REG | (CGADD & $FF) << 8
    sta DMAP + $10              ; channel 1: one byte a line to CGADD
    lda #SkyIndexTable & $FFFF
    sta A1T + $10
    lda #^SkyIndexTable
    sta A1B + $10
    lda #DMA_2WR | (CGDATA & $FF) << 8
    sta DMAP + $20              ; channel 2: two bytes a line to CGDATA
    lda #DMA_2WR | (BG3HOFS & $FF) << 8
    sta DMAP + $30              ; channel 3: two bytes a band of 8 lines to BG3's horizontal scroll (the table is in work RAM)
    lda #HSLIDE
    sta A1T + $30
    stz A1B + $30
    lda #$0E00
    sta v_hdma                  ; HDMA on for channels 1, 2 and 3 (the mask is the high byte)
    lda #$FFFF
    sta v_skyshown              ; (not yet any)
    stz v_sky
    jmp Sky_Update

; If the sky has been changed, channel 2 is pointed at its table. (Called with the screen blanked or in the vertical blank.)
Sky_Update:
    a16
    i16
    lda v_sky
    cmp v_skyshown
    beq @same
    sta v_skyshown
    asl a
    tax
    lda.l SkyTables,x
    sta A1T + $20
    lda #^SkyTables
    sta A1B + $20
@same:
    rts

; ---- the text layer -------------------------------------------------------------------------------------------------
; Text_String: the zero-ended string at X (in bank 0) is written into the text map at the address in t0, with t1 added to
; every tile number (the palette and priority). The layer is sent in the next vertical blank.
Text_String:
    a16
    i16
    ldy t0
@next:
    lda.w 0,x
    and #$00FF
    beq @done
    sec
    sbc #FONT_FIRST
    clc
    adc t1
    sta.w 0,y
    inx
    iny
    iny
    bra @next
@done:
    lda v_dirty
    ora #DIRTY_TEXT
    sta v_dirty
    rts

; ---- the fade: the brightness of the screen moves a step a frame towards v_bright (0..15) ------------------------------
Fade_Step:
    a16
    i16
    lda v_fade
    cmp v_bright
    beq @there
    bcc @up
    dec a
    bra @set
@up:
    inc a
@set:
    sta v_fade
@there:
    lda v_fade
    ora #OBSEL_VALUE << 8
    sta INIDISP                 ; the brightness (and OBSEL, which is kept)
    rts

; ---- the vertical blank: what is sent to the picture processor every frame -------------------------------------------
; The budget is about 2,200 bytes a frame; the sprite table (544) is sent every frame, the text layer (2,048) only when it has changed.
Vblank_Send:
    a16
    i16
    jsr Fade_Step
    jsr Ground_Palette
    jsr Sky_Update
    lda v_colpend
    beq @nocol
    jsr Ground_Send
@nocol:
    dma_run 0,DMA_2WR | (BG1HOFS & $FF) << 8,v_hofs,2
    stz OAMADDL                 ; OAMADDL + OAMADDH: from the first sprite
    dma_run 0,DMA_1REG | (OAMDATA & $FF) << 8,OAM_SHADOW,544
    lda v_dirty
    and #DIRTY_LOGO
    beq @nologo
    eor v_dirty
    sta v_dirty                 ; (that bit off)
    vram_dma VRAM_BG2_MAP + 3 * 32,LOGO_SHADOW,256
@nologo:
    lda v_dirty
    and #DIRTY_TEXT
    beq @hud
    lda v_dirty
    and #$FFFF - (DIRTY_HUD | DIRTY_TEXT)
    sta v_dirty                 ; (the whole layer goes, the score line with it)
    vram_dma VRAM_TEXT_MAP,TEXT_MAP,2048
    rts
@hud:
    lda v_dirty
    and #DIRTY_HUD
    beq @none
    eor v_dirty
    sta v_dirty
    vram_dma VRAM_TEXT_MAP,TEXT_MAP,128
@none:
    rts
