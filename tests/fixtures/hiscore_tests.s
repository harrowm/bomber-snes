; Unit tests of the high score table on the assembler's own CPU model: where a score ranks, how a new entry pushes the others
; down, and what the top of the table does to the HI score. (An `expect` is checked when its test ends.)
include "../../src/snes/hw.s"
include "../../src/snes/vars.s"

    org $8000

    test "the table starts with five entries, best first, and HI is the best"
    rep #$30
    jsr Hs_Init
    expect mem16, HISCORE, $5000
    expect mem16, HISCORE + 4, 'M'
    expect mem16, HISCORE + 34, 'Z'
    expect mem16, v_hi_lo, $5000
    expect mem16, v_hi_hi, 0
    endtest

    test "a score of 6,000 takes first place"
    rep #$30
    jsr Hs_Init
    stz v_score_hi
    lda #$6000
    sta v_score_lo
    jsr Hs_Rank
    expect x, 0
    endtest

    test "a score of 3,500 takes third place: the byte offset is 20"
    rep #$30
    jsr Hs_Init
    stz v_score_hi
    lda #$3500
    sta v_score_lo
    jsr Hs_Rank
    expect x, 20
    endtest

    test "a score equal to an entry goes below it"
    rep #$30
    jsr Hs_Init
    stz v_score_hi
    lda #$3000
    sta v_score_lo
    jsr Hs_Rank
    expect x, 30
    endtest

    test "a score of 1,000 or less does not make the table"
    rep #$30
    jsr Hs_Init
    stz v_score_hi
    lda #$1000
    sta v_score_lo
    jsr Hs_Rank
    expect x, HS_BYTES
    endtest

    test "a score over 9,999 outranks one below it: the high word counts first"
    rep #$30
    jsr Hs_Init
    lda #1
    sta v_score_hi
    lda #$0100
    sta v_score_lo
    jsr Hs_Rank
    expect x, 0
    endtest

    test "inserting at third place moves the third and fourth down, and the last falls off"
    rep #$30
    jsr Hs_Init
    stz v_score_hi
    lda #$3500
    sta v_score_lo
    lda #'X'
    sta NAMEBUF
    lda #'Y'
    sta NAMEBUF + 2
    lda #'Z'
    sta NAMEBUF + 4
    ldx #20
    jsr Hs_Insert
    expect mem16, HISCORE + 20, $3500
    expect mem16, HISCORE + 24, 'X'
    expect mem16, HISCORE + 30, $3000
    expect mem16, HISCORE + 34, 'J'
    expect mem16, HISCORE + 40, $2000
    expect mem16, HISCORE + 44, 'Z'
    expect mem16, HISCORE + 10, $4000
    endtest

    test "inserting at the top changes HI"
    rep #$30
    jsr Hs_Init
    stz v_score_hi
    lda #$9999
    sta v_score_lo
    lda #'A'
    sta NAMEBUF
    sta NAMEBUF + 2
    sta NAMEBUF + 4
    ldx #0
    jsr Hs_Insert
    expect mem16, v_hi_lo, $9999
    endtest

    test "a saved table comes back, and one with a wrong check word does not"
    rep #$30
    jsr Hs_Init
    stz v_score_hi
    lda #$3500
    sta v_score_lo
    lda #'X'
    sta NAMEBUF
    sta NAMEBUF + 2
    sta NAMEBUF + 4
    ldx #20
    jsr Hs_Insert               ; (which saves)
    jsr Hs_Init                 ; the defaults again, then what was saved
    jsr Hs_Load
    expect mem16, HISCORE + 20, $3500
    expect mem16, HISCORE + 24, 'X'
    endtest

    test "a damaged save leaves the defaults"
    rep #$30
    jsr Hs_Init
    stz v_score_hi
    lda #$3500
    sta v_score_lo
    lda #'X'
    sta NAMEBUF
    ldx #20
    jsr Hs_Insert
    lda #$1234
    sta.l SRAM + 8              ; a word of the saved table is damaged
    jsr Hs_Init
    jsr Hs_Load
    expect mem16, HISCORE + 20, $3000
    endtest

    org $9000
include "../../src/snes/hiscore.s"

; Ranking and inserting are small enough to do in the frame in which the game ends.
assert cycles_max(Hs_Rank) <= 700, error, "ranking a score"
assert cycles_max(Hs_Insert) <= 800, error, "making room in the table"
