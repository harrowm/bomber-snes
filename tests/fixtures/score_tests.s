; Unit tests of the score on the assembler's own CPU model: decimal addition across the two words, the extra ship at every ten
; thousand, and the digits written for the score line. (An `expect` is checked when its test ends.)
include "../../src/snes/hw.s"
include "../../src/snes/vars.s"
include "../../src/snes/macros.s"
include "../../src/snes/vram.s"

    org $8000

    test "points are added in decimal: 99 and 1 make 100"
    rep #$30
    lda #$0099
    sta v_score_lo
    lda #$0001
    jsr Score_Add
    expect mem16, v_score_lo, $0100
    expect mem16, v_score_hi, 0
    expect mem16, v_hud, 1
    endtest

    test "the carry goes into the next word: 9,990 and 25 make 10,015"
    rep #$30
    lda #$9990
    sta v_score_lo
    lda #$0025
    jsr Score_Add
    expect mem16, v_score_lo, $0015
    expect mem16, v_score_hi, $0001
    endtest

    test "ten thousand brings an extra ship, once, and the next ten thousand another"
    rep #$30
    lda #3
    sta v_lives
    lda #$9990
    sta v_score_lo
    lda #$0025
    jsr Score_Add               ; 10,015: a ship
    lda #$0100
    jsr Score_Add               ; 10,115: nothing
    lda #$9900
    jsr Score_Add               ; 20,015: another
    expect mem16, v_lives, 5
    expect mem16, v_bonus, 2
    endtest

    test "the score stays below an extra ship's mark: no ship for 9,999"
    rep #$30
    lda #3
    sta v_lives
    lda #$9990
    sta v_score_lo
    lda #$0009
    jsr Score_Add
    expect mem16, v_lives, 3
    expect mem16, v_score_lo, $9999
    endtest

    test "a blimp's 300 and a level's 500 are added together with what was there"
    rep #$30
    lda #$0075
    sta v_score_lo
    lda #$0300
    jsr Score_Add
    lda #$0500
    jsr Score_Add
    expect mem16, v_score_lo, $0875
    endtest

    test "a number is split into its tens and ones"
    rep #$30
    lda #47
    jsr Bin_To_Bcd
    expect a, $0047
    endtest

    test "the four digits of a BCD word go to the text map as the font's tiles for 0-9, in the palette given"
    rep #$30
    lda #$2000
    sta t1
    lda #$1957
    ldx #0
    jsr Hud_Digits
    expect mem16, TEXT_MAP, HUD_TILE_0 + 1 | $2000
    expect mem16, TEXT_MAP + 2, HUD_TILE_0 + 9 | $2000
    expect mem16, TEXT_MAP + 4, HUD_TILE_0 + 5 | $2000
    expect mem16, TEXT_MAP + 6, HUD_TILE_0 + 7 | $2000
    expect x, 8
    endtest

    org $9000
include "../../src/snes/score.s"
include "../../src/snes/sound.s"

; (the text routine of the video code, which the score line's labels use and these tests do not run)
Text_String:
    rts

; The score is added the moment a target dies, in the middle of the frame's work.
assert cycles_max(Score_Add) <= 400, error, "adding points"
assert cycles_max(Bin_To_Bcd) <= 400, error, "a number to decimal"
