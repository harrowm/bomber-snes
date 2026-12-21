; ============================================================================================================
; The score, in decimal (BCD), eight digits in two words; an extra ship at every 10,000; and the score line of the text layer.
; ============================================================================================================
SCORE_ROW = 0                   ; the text layer's row for the score line
HUD_TILE_0 = '0' - 32           ; the font's tile of a digit

; A = points in BCD (up to four digits). The extra ship for every ten thousand.
Score_Add:
    a16
    i16
    sed
    clc
    adc v_score_lo
    sta v_score_lo
    lda v_score_hi
    adc #0
    sta v_score_hi
    cld
    cmp v_bonus
    beq @no_bonus
    bcc @no_bonus
    sta v_bonus
    inc v_lives
    lda #SND_EXTRA
    jsr Sound_Start
@no_bonus:
    lda #1
    sta v_hud
    rts

assert cycles_max(Score_Add) <= 120, error, "scoring happens inside the shot loops"

; The four digits of the BCD word A are written into the text map at X (a word each, in the palette in t1); the next call
; goes on from where this one stopped. Hud_Digits2 writes the two digits of a BCD byte.
Hud_Digits2:
    a16
    i16
    xba
    sta t2
    lda #2
    bra Hud_Digits_n

Hud_Digits:
    a16
    i16
    sta t2
    lda #4
Hud_Digits_n:
    sta t3
@digit:
    lda t2
    lsr a
    lsr a
    lsr a
    lsr a
    lsr a
    lsr a
    lsr a
    lsr a
    lsr a
    lsr a
    lsr a
    lsr a
    and #$000F
    clc
    adc #HUD_TILE_0
    ora t1
    sta TEXT_MAP,x
    inx
    inx
    lda t2
    asl a
    asl a
    asl a
    asl a
    sta t2
    dec t3
    bne @digit
    rts

; The score line: the score and the best, the level and the ships left. Drawn when something changed (v_hud).
Hud_Update:
    a16
    i16
    lda v_hud
    beq @done
    stz v_hud
    lda #$2000
    sta t1                      ; palette 0, in front
    lda v_score_hi
    ldx #(SCORE_ROW * 32 + 7) * 2
    jsr Hud_Digits
    lda v_score_lo
    jsr Hud_Digits
    lda v_hi_hi
    ldx #(SCORE_ROW * 32 + 21) * 2
    jsr Hud_Digits
    lda v_hi_lo
    jsr Hud_Digits
    lda v_hudfull
    beq @mark
    lda v_level
    inc a
    jsr Bin_To_Bcd
    ldx #((SCORE_ROW + 1) * 32 + 7) * 2
    jsr Hud_Digits2
    lda v_lives
    jsr Bin_To_Bcd
    ldx #((SCORE_ROW + 1) * 32 + 24) * 2
    jsr Hud_Digits2
@mark:
    lda v_dirty
    ora #DIRTY_HUD
    sta v_dirty
@done:
    rts

; A (0..99) in binary -> A in BCD (as the four digits' last two: 00nn)
Bin_To_Bcd:
    a16
    i16
    ldx #0
@tens:
    cmp #10
    bcc @ones
    sbc #10
    inx
    bra @tens
@ones:
    sta t4
    txa
    asl a
    asl a
    asl a
    asl a
    ora t4
    rts

; The score line's words, written once when a game starts (the digits are drawn over the places left for them)
Hud_Labels:
    a16
    i16
    text 1,SCORE_ROW,0,TxtScore
    text 18,SCORE_ROW,0,TxtHi
    text 1,SCORE_ROW + 1,0,TxtLevel
    text 18,SCORE_ROW + 1,0,TxtShips
    rts

TxtScore:
    byte "SCORE", 0
TxtHi:
    byte "HI", 0
TxtLevel:
    byte "LEVEL", 0
TxtShips:
    byte "SHIPS", 0
