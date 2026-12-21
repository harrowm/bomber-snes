; ============================================================================================================
; The high score table: five entries of a score (two words of BCD) and three letters, in work RAM at HISCORE.
; ============================================================================================================
; The table as it is at the start: five names and scores.
Hs_Init:
    a16
    i16
    ldx #0
@copy:
    lda HsDefaults,x
    sta HISCORE,x
    inx
    inx
    cpx #HS_BYTES
    bcc @copy
    ; fall through
; The best score is at the top of the table.
Hs_Top:
    a16
    i16
    lda HISCORE
    sta v_hi_lo
    lda HISCORE + 2
    sta v_hi_hi
    rts

HsDefaults:
    word $5000, 0, 'M', 'A', 'L'
    word $4000, 0, 'A', 'C', 'E'
    word $3000, 0, 'J', 'E', 'T'
    word $2000, 0, 'Z', 'A', 'P'
    word $1000, 0, 'B', 'O', 'B'

; Where the score would go in the table: X = the entry's byte offset, or HS_BYTES if it does not make the table.
Hs_Rank:
    a16
    i16
    ldx #0
@each:
    cpx #HS_BYTES
    bcs @none
    lda v_score_hi
    cmp HISCORE + 2,x
    bcc @next
    bne @here
    lda v_score_lo
    cmp HISCORE,x
    bcc @next
    beq @next                   ; a tie goes below the one that was there first
@here:
    rts
@next:
    txa
    clc
    adc #HS_ENTRY
    tax
    bra @each
@none:
    rts

; The score and NAMEBUF go into the table at the byte offset X, the ones below move down one place.
Hs_Insert:
    a16
    i16
    stx u0
    ldx #HS_BYTES - HS_ENTRY
@shift:
    cpx u0
    beq @put
    bcc @put
    lda HISCORE - 10,x
    sta HISCORE,x
    lda HISCORE - 8,x
    sta HISCORE + 2,x
    lda HISCORE - 6,x
    sta HISCORE + 4,x
    lda HISCORE - 4,x
    sta HISCORE + 6,x
    lda HISCORE - 2,x
    sta HISCORE + 8,x
    txa
    sec
    sbc #HS_ENTRY
    tax
    bra @shift
@put:
    ldx u0
    lda v_score_lo
    sta HISCORE,x
    lda v_score_hi
    sta HISCORE + 2,x
    lda NAMEBUF
    sta HISCORE + 4,x
    lda NAMEBUF + 2
    sta HISCORE + 6,x
    lda NAMEBUF + 4
    sta HISCORE + 8,x
    jsr Hs_Top
    jmp Hs_Save

; ---- the table in the cartridge's battery RAM (2 KiB at $70:0000): "BM", a check word, the 25 words of the table ----------------
SRAM = $700000
SRAM_SIGNATURE = $4D42          ; 'B', 'M'

; The sum of the table's words, scrambled: the check word.
Hs_Check:
    a16
    i16
    lda #0
    sta u0
    ldx #0
@sum:
    lda HISCORE,x
    clc
    adc u0
    sta u0
    inx
    inx
    cpx #HS_BYTES
    bcc @sum
    lda u0
    eor #$A5A5
    rts

Hs_Save:
    a16
    i16
    lda #SRAM_SIGNATURE
    sta.l SRAM
    jsr Hs_Check
    sta.l SRAM + 2
    ldx #0
@copy:
    lda HISCORE,x
    sta.l SRAM + 4,x
    inx
    inx
    cpx #HS_BYTES
    bcc @copy
    rts

; The saved table, if there is one and it is whole; otherwise the table stays as it is.
Hs_Load:
    a16
    i16
    lda.l SRAM
    cmp #SRAM_SIGNATURE
    bne @none
    ldx #0
    lda #0
    sta u1
@sum:
    lda.l SRAM + 4,x
    clc
    adc u1
    sta u1
    inx
    inx
    cpx #HS_BYTES
    bcc @sum
    lda u1
    eor #$A5A5
    cmp.l SRAM + 2
    bne @none
    ldx #0
@copy:
    lda.l SRAM + 4,x
    sta HISCORE,x
    inx
    inx
    cpx #HS_BYTES
    bcc @copy
    jmp Hs_Top
@none:
    rts
