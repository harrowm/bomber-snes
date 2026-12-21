; ============================================================================================================
; The ground. BG1 is a 64 x 32 tile map, two screens wide, that the picture processor scrolls sideways: the ground never moves
; in video RAM, the scroll register does, and a new column of tiles is written just ahead of the right edge, over the column that
; has gone off the left (the map wraps every 512 pixels).
;
; The surface is a line of heights, one for the left edge of every 8-pixel column of the world, kept in a ring of 64 words
; (HEIGHTS). A column's tiles are cut from the line between its two heights: the generator's table (ground.inc) gives for the
; heights of the line's ends, measured from the top of a tile, the tile that shows it. A column is 28 tiles, built in COLBUF
; and sent by one DMA with the video RAM address stepping down the column (32 words a tile).
;
; The surface is level ground (a shelf, where things will be put) and then two or three hills, each a few columns of slope of
; 2, 4, 6 or 8 lines a column, mostly turning the other way from the last.
; ============================================================================================================
GROUND_TOP = 120                ; the highest the surface goes (a line number) and the lowest
GROUND_BOTTOM = 200
TITLE_TOP = 152                 ; the title's hills stay below its pages' icons (the lowest of which ends at line 147)
GROUND_AHEAD = 33               ; the world column that must be in the map: the screen's 32, and a partly shown 33rd

Ground_Init:
    a16
    i16
    lda #TITLE_TOP              ; (the program starts at the title)
    sta v_tlo
    lda #GROUND_BOTTOM
    sta v_thi
    lda #176
    sta HEIGHTS                 ; the surface at column 0
    lda #$FFFF
    sta v_gen                   ; no column made yet
    lda #217
    sta v_pace                  ; 0.85 of a pixel a frame: 51 pixels a second
    lda #1
    sta v_hprev
    sta v_seg                   ; one hill to come before the first shelf
    ldy #GROUND_AHEAD + 1       ; the screen's columns, and one more that is partly shown
@fill:
    phy
    jsr Ground_Make
    jsr Ground_Send
    ply
    dey
    bne @fill
    rts

; The ground moves: its position grows by the pace (in 256ths of a pixel a frame), the scroll register will be sent in the
; blank, and a column that is about to come into view is made.
Ground_Scroll:
    a16
    i16
    lda v_pace
    and #$00FF
    clc
    adc v_wxf
    sta t0
    and #$00FF
    sta v_wxf                   ; the fraction of a pixel, in 256ths
    lda t0
    xba
    and #$00FF                  ; what carried over: a whole pixel or not
    sta t0
    lda v_pace
    xba
    and #$00FF                  ; the whole pixels of the pace
    clc
    adc t0
    clc
    adc v_wx
    sta v_wx
    and #511
    sta v_hofs
    lda v_colpend
    bne @done                   ; the last column has not been sent yet
    lda v_wx
    lsr a
    lsr a
    lsr a
    clc
    adc #GROUND_AHEAD
    cmp v_gen
    beq @done
    bcc @done                   ; (the column is made already)
    jsr Ground_Make
@done:
    rts

; The next column of the world is made: the height at its right edge is chosen, its 28 tiles are cut and its place in the map
; is worked out. It waits in COLBUF for Ground_Send.
Ground_Make:
    a16
    i16
    lda v_gen
    inc a
    sta v_gen
    sta t4                      ; the column
    and #63
    asl a
    tax
    lda HEIGHTS,x
    sta t0                      ; its left edge
    lda v_trun
    bne @run
    jsr Ground_Stretch          ; a new stretch of level ground or of hill
@run:
    dec v_trun
    lda t0
    clc
    adc v_tdir
    cmp v_tlo
    bcc @flip                   ; too high: turn round
    cmp v_thi
    beq @store
    bcc @store
@flip:
    lda #0
    sec
    sbc v_tdir
    sta v_tdir
    lda t0
    clc
    adc v_tdir
@store:
    sta t1                      ; its right edge, which is the next column's left
    lda t4
    inc a
    and #63
    asl a
    tax
    lda t1
    sta HEIGHTS,x
    ; the 28 tiles: row r (t5 = 8r lines down): the surface runs from t0 - t5 to t1 - t5 in the tile
    ldy #0
    stz t5
@row:
    lda t0
    sec
    sbc t5
    jsr Ground_Clamp
    sta t6
    asl a
    asl a
    asl a
    asl a                       ; * 16
    sta t7
    lda t6
    asl a
    asl a                       ; * 4
    clc
    adc t7
    clc
    adc t6                      ; * 21: the table's row
    sta t7
    lda t1
    sec
    sbc t5
    jsr Ground_Clamp
    clc
    adc t7
    asl a
    tax
    lda.l GroundIndex,x
    ora #$1000                  ; the ground's palette, 4
    sta COLBUF,y
    iny
    iny
    lda t5
    clc
    adc #8
    sta t5
    cpy #56
    bcc @row
    ; where the column goes in the map: 32 columns in the first screen, then 32 in the second
    lda t4
    and #31
    sta t6
    lda t4
    and #32
    beq @low
    lda #$0400
@low:
    clc
    adc t6
    adc #VRAM_BG1_MAP
    sta v_colvram
    lda #1
    sta v_colpend
    jmp Column_Made             ; (the game counts its columns)

; A signed height (in lines from a tile's top) -> the table's index: held between GROUND_LO and GROUND_HI, then in steps of 2.
Ground_Clamp:
    a16
    i16
    cmp #GROUND_HI + 1
    bmi @not_high
    lda #GROUND_HI
@not_high:
    cmp #GROUND_LO
    bpl @not_low
    lda #GROUND_LO
@not_low:
    clc
    adc #-GROUND_LO
    lsr a
    rts

; The terrain's next stretch: its slope (v_tdir, lines a column, positive going down) and its length in columns (v_trun).
Ground_Stretch:
    a16
    i16
    lda v_seg
    beq @shelf
    dec v_seg
    jsr Rand
    and #3
    inc a
    asl a                       ; 2, 4, 6 or 8
    sta t2
    jsr Rand
    and #3
    beq @same                   ; one hill in four goes the same way as the last
    lda #0
    sec
    sbc v_hprev
    sta v_hprev
@same:
    lda v_hprev
    bpl @down
    lda #0
    sec
    sbc t2
    bra @set
@down:
    lda t2
@set:
    sta v_tdir
    jsr Rand
    and #3
    clc
    adc #2                      ; 2 to 5 columns
    sta v_trun
    rts
@shelf:
    stz v_tdir
    jsr Rand
    and #3
    clc
    adc #8                      ; 8 to 11 columns of level ground
    sta v_trun
    jsr Rand
    and #1
    clc
    adc #2                      ; then two or three hills
    sta v_seg
    jmp Shelf_Made              ; (the game puts its targets on the shelf)

; The column in COLBUF goes to the map: one DMA of 28 words, video RAM stepping 32 words after each.
Ground_Send:
    a16
    i16
    lda #$0081                  ; VMAIN: the address steps 32 words after a word's high byte (the step is 1, 32 or 128 words: 0, 1, 2)
    sta VMAIN
    lda v_colvram
    sta VMADDL
    dma_run 0,DMA_2REG | (VMDATAL & $FF) << 8,COLBUF,56
    stz v_colpend
    rts

; The surface at any pixel of the world: A = x, back A = the line. The line between the two heights of its column.
Ground_Height:
    a16
    i16
    sta t0
    lsr a
    lsr a
    lsr a
    and #63
    asl a
    tax
    lda HEIGHTS,x
    sta t1                      ; the left edge
    txa
    clc
    adc #2
    and #127
    tax
    lda HEIGHTS,x
    sec
    sbc t1                      ; the rise across the column
    sta t2
    lda t0
    and #7
    tax                         ; how far across it is
    lda #0
    cpx #0
    beq @sum
@mul:
    clc
    adc t2
    dex
    bne @mul
@sum:
    cmp #$8000
    ror a
    cmp #$8000
    ror a
    cmp #$8000
    ror a                       ; / 8, keeping the sign
    clc
    adc t1
    rts

; The colours of the ground follow the sky: the palette of the sky now showing is sent to colours 64-79.
Ground_Palette:
    a16
    i16
    lda v_sky
    cmp v_gpal
    beq @same
    sta v_gpal
    asl a
    asl a
    asl a
    asl a
    asl a                       ; 32 bytes a sky
    clc
    adc #GroundPalettes & $FFFF
    sta A1T
    lda #64 << 8
    sta CGADD_PAIR
    lda #DMA_2WR | (CGDATA & $FF) << 8
    sta DMAP
    lda #^GroundPalettes
    sta A1B
    lda #32
    sta DAS
    lda v_hdma
    ora #1
    sta MDMAEN
@same:
    rts
