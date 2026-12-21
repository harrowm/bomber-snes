; ============================================================================================================
; Sprites. The picture processor draws 128 sprites from a table of 4-byte entries (and 32 bytes after them with two more bits for
; each: x's ninth bit and the size). The program builds the table in work RAM (OAM_SHADOW) and the vertical blank sends it all.
;
; A picture (a "frame" of the art) is a list of entries cut by the generator: where each piece is from the picture's top left, and
; its tile in the sheet (assets/sprites.inc). Sprite_Put puts a frame at a place on the screen: every piece that is on the screen
; becomes a table entry, and a piece that is off it takes none, so the table's 128 places go to what can be seen.
;
; An entry's words: x (low 8 bits) and y (the picture shows from the scan line after y, and the first scan line is not shown, so
; it is on the screen's row y), then the tile (bits 0..8, where bit 8 chooses
; the second table of tiles), the palette (bits 9..11) and the priority (bits 12, 13: 2, above the ground and below the text).
; ============================================================================================================
SPR_BANK = $020000              ; the sprites' tables are in bank 2
SPR_PRIORITY = $2000

; Start of a frame: the high bits are cleared (they are set by OR as the entries come) and the table is empty.
Sprites_Begin:
    a16
    i16
    stz v_oam
    ldx #0
@clear:
    stz OAM_SHADOW + 512,x
    inx
    inx
    cpx #32
    bcc @clear
    rts

; End of a frame: whatever the last frame had past this frame's last entry is hidden (put below the screen).
Sprites_End:
    a16
    i16
    ldx v_oam
@hide:
    cpx v_oamprev
    bcs @done
    lda #$F000                  ; x 0, y $F0
    sta OAM_SHADOW,x
    stz OAM_SHADOW + 2,x
    inx
    inx
    inx
    inx
    bra @hide
@done:
    lda v_oam
    sta v_oamprev
    rts

; A = a frame's number, t0 = x and t1 = y of its top left corner on the screen (signed, in pixels).
Sprite_Put:
    a16
    i16
    asl a
    tax
    lda.l SpriteFrames,x        ; where the frame is, in bank 2
    tax
    lda.l SPR_BANK,x            ; how many pieces
    sta t2
    beq @blank                  ; (a blank frame: the flash of the points is off)
    inx
    inx
@piece:
    lda.l SPR_BANK,x
    clc
    adc t0
    sta t3                      ; the piece's x
    lda.l SPR_BANK + 2,x
    clc
    adc t1
    sta t4                      ; and y
    lda.l SPR_BANK + 4,x
    sta t5                      ; its tile, and bit 9 set for a 32 x 32 piece
    phx
    jsr Sprite_Emit
    plx
    inx
    inx
    inx
    inx
    inx
    inx
    dec t2
    bne @piece
@blank:
    rts

; One piece (t3 = x, t4 = y, t5 = tile): into the table if any of it is on the screen and there is room.
Sprite_Emit:
    a16
    i16
    bra @begin
@gone:
    rts                         ; (the branches below reach it from here)
@begin:
    lda t5
    and #512
    beq @small
    lda #32
    bra @sized
@small:
    lda #16
@sized:
    sta t6                      ; its size
    lda t3
    clc
    adc t6
    beq @gone                   ; (it ends at or before the left edge)
    bmi @gone
    lda t3
    cmp #256
    bpl @gone                   ; (it begins at or after the right edge)
    lda t4
    clc
    adc t6
    beq @gone
    bmi @gone
    lda t4
    cmp #224
    bpl @gone
    ldy v_oam
    cpy #512
    bcs @gone                   ; the table is full
    lda t4                      ; (a picture's line y is on the screen's row y: the table's y is the scan line before it,
    and #$00FF                  ;  and the screen's first scan line is not shown)
    xba
    sta t7
    lda t3
    and #$00FF
    ora t7
    sta OAM_SHADOW,y            ; x and y
    lda t5
    and #$01FF
    ora #SPR_PRIORITY
    sta OAM_SHADOW + 2,y        ; the tile, palette 0, priority 2
    ; the two high bits: bit 0 is x's ninth bit (x is negative), bit 1 the size
    stz t7
    lda t3
    bpl @right
    lda #1
    sta t7
@right:
    lda t5
    and #512
    beq @bits
    lda t7
    ora #2
    sta t7
@bits:
    lda t7
    beq @next
    tya
    lsr a
    and #14                     ; the entry's bits sit (number & 7) * 2 places up in a word of the high table
    tax
    lda t7
@shift:
    cpx #0
    beq @put
    asl a
    asl a
    dex
    dex
    bra @shift
@put:
    sta t7
    tya
    lsr a
    lsr a
    lsr a
    lsr a
    and #$FFFE                  ; the word: number / 8, two bytes each
    tax
    lda t7
    ora OAM_SHADOW + 512,x
    sta OAM_SHADOW + 512,x
@next:
    tya
    clc
    adc #4
    sta v_oam
    rts
