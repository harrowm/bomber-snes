; Unit tests of the ground's routines on the assembler's own CPU model: the height of the surface between two heights, and the
; column of tiles cut from them. (An `expect` is checked when the test ends, so each test makes one call and then states what it
; expects.)
include "../../src/snes/hw.s"
include "../../src/snes/vars.s"
include "../../src/snes/macros.s"
include "../../src/snes/vram.s"

    org $8000

    test "the surface at x = 0 is 100: at the left edge of its column"
    rep #$30
    lda #100
    sta HEIGHTS
    lda #116
    sta HEIGHTS + 2
    lda #100
    sta HEIGHTS + 4
    lda #0
    jsr Ground_Height
    expect a, 100
    endtest

    test "the surface at x = 4 is 108: half way up the climb"
    rep #$30
    lda #100
    sta HEIGHTS
    lda #116
    sta HEIGHTS + 2
    lda #100
    sta HEIGHTS + 4
    lda #4
    jsr Ground_Height
    expect a, 108
    endtest

    test "the surface at x = 7 is 114: seven eighths of the way"
    rep #$30
    lda #100
    sta HEIGHTS
    lda #116
    sta HEIGHTS + 2
    lda #100
    sta HEIGHTS + 4
    lda #7
    jsr Ground_Height
    expect a, 114
    endtest

    test "the surface at x = 8 is 116: at the top, in the next column"
    rep #$30
    lda #100
    sta HEIGHTS
    lda #116
    sta HEIGHTS + 2
    lda #100
    sta HEIGHTS + 4
    lda #8
    jsr Ground_Height
    expect a, 116
    endtest

    test "the surface at x = 12 is 108: half way down the descent"
    rep #$30
    lda #100
    sta HEIGHTS
    lda #116
    sta HEIGHTS + 2
    lda #100
    sta HEIGHTS + 4
    lda #12
    jsr Ground_Height
    expect a, 108
    endtest

    test "the surface at x = 15 is 102: near the end of the descent"
    rep #$30
    lda #100
    sta HEIGHTS
    lda #116
    sta HEIGHTS + 2
    lda #100
    sta HEIGHTS + 4
    lda #15
    jsr Ground_Height
    expect a, 102
    endtest

    test "the last column of the ring runs into the first"
    rep #$30
    lda #90
    sta HEIGHTS + 126
    lda #106
    sta HEIGHTS
    lda #63 * 8 + 4
    jsr Ground_Height
    expect a, 98
    endtest

    test "a position a whole number of trips of the ring on is the same place"
    rep #$30
    lda #90
    sta HEIGHTS + 126
    lda #106
    sta HEIGHTS
    lda #63 * 8 + 4 + 512 * 7
    jsr Ground_Height
    expect a, 98
    endtest

    test "a column is cut: sky above a surface far below, and its address in the map"
    rep #$30
    lda #GROUND_TOP
    sta v_tlo
    lda #GROUND_BOTTOM
    sta v_thi
    lda #$FFFF
    sta v_gen
    lda #176
    sta HEIGHTS
    lda #1
    sta v_seed
    sta v_hprev
    stz v_seg
    jsr Ground_Make
    lda COLBUF                  ; row 0: the surface is at 176, far below: sky, in the ground's palette
    sta t2
    lda COLBUF + 54             ; row 27: below the surface: a tile that is not sky
    and #$03FF
    sta t3
    expect mem16, v_gen, 0
    expect mem16, v_colpend, 1
    expect mem16, v_colvram, VRAM_BG1_MAP
    expect mem16, t2, $1000
    endtest

    test "row 27 of a column of level ground at 176 is all ground and row 21 is all sky, row 22 holds the edge"
    rep #$30
    lda #GROUND_TOP
    sta v_tlo
    lda #GROUND_BOTTOM
    sta v_thi
    lda #$FFFF
    sta v_gen
    lda #176
    sta HEIGHTS
    stz v_seg
    lda #1
    sta v_seed
    sta v_hprev
    jsr Ground_Make
    ; (the first stretch is a shelf, as no hill is due: the right edge is also 176)
    lda COLBUF + 21 * 2
    and #$03FF
    sta t2                      ; row 21 (lines 168..175): above the surface at 176: sky
    lda COLBUF + 22 * 2
    and #$03FF
    sta t3                      ; row 22 holds lines 176..183: the edge row, neither sky nor solid
    lda COLBUF + 23 * 2
    and #$03FF
    sta t4                      ; row 23: all ground
    lda COLBUF + 27 * 2
    and #$03FF
    sta t5
    lda t3
    cmp t5                      ; the edge row's tile is not the solid tile
    beq @same
    lda #1
    sta t6
@same:
    stz t7                      ; 0 when row 23's tile is the solid one, as it must be
    lda t4
    cmp t5
    beq @solid
    lda #1
    sta t7
@solid:
    expect mem16, t2, 0
    expect mem16, t6, 1
    expect mem16, t7, 0
    endtest

    test "the terrain is made over 300 columns inside its bounds and even, and the map address wraps"
    rep #$30
    lda #GROUND_TOP
    sta v_tlo
    lda #GROUND_BOTTOM
    sta v_thi
    lda #$FFFF
    sta v_gen
    lda #176
    sta HEIGHTS
    lda #$1234
    sta v_seed
    lda #1
    sta v_hprev
    sta v_seg
    stz t3                      ; the number of heights out of bounds, or odd
    ldy #0
@col:
    phy
    jsr Ground_Make
    ply
    iny
    cpy #300
    bcc @col
    ldx #0
@check:
    lda HEIGHTS,x
    cmp #GROUND_TOP
    bcs @not_low
    inc t3
@not_low:
    cmp #GROUND_BOTTOM + 1
    bcc @not_high
    inc t3
@not_high:
    and #1
    beq @even
    inc t3
@even:
    inx
    inx
    cpx #128
    bcc @check
    expect mem16, t3, 0
    expect mem16, v_gen, 299
    ; column 299 is 299 & 31 = 11 in the map, in the second screen (299 & 32)
    expect mem16, v_colvram, VRAM_BG1_MAP + $400 + 11
    endtest

    org $9000
include "../../src/snes/rng.s"
include "../../src/snes/ground.s"
include "../../src/snes/assets/ground.inc"

; (the game's two hooks, which the ground calls and these tests do not want)
Shelf_Made:
    rts
Column_Made:
    rts
