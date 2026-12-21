; Unit tests of the sprite table's routines on the assembler's own CPU model. A piece of a picture that is on the screen takes
; an entry, one that is not takes none, and the two high bits (x's ninth, the size) land in the right place of the high table.
; (An `expect` is checked when its test ends, so each test makes its calls and then says what it expects.)
include "../../src/snes/hw.s"
include "../../src/snes/vars.s"

    org $8000

    test "a ship at (10, 20) is three entries, 16 apart"
    rep #$30
    jsr Sprites_Begin
    lda #10
    sta t0
    lda #20
    sta t1
    lda #SPR_SHIP
    jsr Sprite_Put

    expect mem16, v_oam, 12
    expect mem16, OAM_SHADOW, $140A
    expect mem16, OAM_SHADOW + 4, $141A
    expect mem16, OAM_SHADOW + 8, $142A
    expect mem16, OAM_SHADOW + 512, 0
    endtest

    test "a ship wholly off the left takes no entry"
    rep #$30
    jsr Sprites_Begin
    lda #-50
    sta t0
    lda #20
    sta t1
    lda #SPR_SHIP
    jsr Sprite_Put

    expect mem16, v_oam, 0
    endtest

    test "a ship with its last piece just on the left edge takes one entry with x's ninth bit set"
    rep #$30
    jsr Sprites_Begin
    lda #-40
    sta t0
    lda #20
    sta t1
    lda #SPR_SHIP
    jsr Sprite_Put

    expect mem16, v_oam, 4
    expect mem16, OAM_SHADOW, $14F8
    expect mem16, OAM_SHADOW + 512, 1
    endtest

    test "a ship at the right edge takes only the piece that shows"
    rep #$30
    jsr Sprites_Begin
    lda #250
    sta t0
    lda #20
    sta t1
    lda #SPR_SHIP
    jsr Sprite_Put

    expect mem16, v_oam, 4
    expect mem16, OAM_SHADOW, $14FA
    endtest

    test "a ship wholly off the right takes none"
    rep #$30
    jsr Sprites_Begin
    lda #256
    sta t0
    lda #20
    sta t1
    lda #SPR_SHIP
    jsr Sprite_Put

    expect mem16, v_oam, 0
    endtest

    test "a ship on the bottom line takes its entries and one below takes none"
    rep #$30
    jsr Sprites_Begin
    lda #10
    sta t0
    lda #223
    sta t1
    lda #SPR_SHIP
    jsr Sprite_Put
    lda v_oam
    sta t7
    lda #10
    sta t0
    lda #224
    sta t1
    lda #SPR_SHIP
    jsr Sprite_Put

    expect mem16, t7, 12
    expect mem16, v_oam, 12
    endtest

    test "a ship half above the top has y wrapping round: -15 is $F0 once the line below is allowed for"
    rep #$30
    jsr Sprites_Begin
    lda #10
    sta t0
    lda #-15
    sta t1
    lda #SPR_SHIP
    jsr Sprite_Put

    expect mem16, v_oam, 12
    expect mem16, OAM_SHADOW, $F10A
    endtest

    test "a ship wholly above the top takes none"
    rep #$30
    jsr Sprites_Begin
    lda #10
    sta t0
    lda #-16
    sta t1
    lda #SPR_SHIP
    jsr Sprite_Put

    expect mem16, v_oam, 0
    endtest

    test "a blast is one 32 x 32 piece: the size bit is set"
    rep #$30
    jsr Sprites_Begin
    lda #100
    sta t0
    lda #100
    sta t1
    lda #SPR_BOOM
    jsr Sprite_Put

    expect mem16, v_oam, 4
    expect mem16, OAM_SHADOW + 512, 2
    endtest

    test "a second piece's bits sit two places up: the entry number's low three bits times two"
    rep #$30
    jsr Sprites_Begin
    lda #-40
    sta t0
    lda #20
    sta t1
    lda #SPR_SHIP
    jsr Sprite_Put
    lda #3
    sta t0
    lda #3
    sta t1
    lda #SPR_BOOM
    jsr Sprite_Put

    expect mem16, v_oam, 8
    expect mem16, OAM_SHADOW + 512, 1 | 2 << 2
    endtest

    test "the table is never overrun: a crowd of blimps stops at 128 entries and the high table's end is untouched"
    rep #$30
    jsr Sprites_Begin
    lda #$5555
    sta OAM_SHADOW + 544
    ldy #0
@blimp:
    phy
    lda #20
    sta t0
    lda #40
    sta t1
    lda #SPR_BLIMP
    jsr Sprite_Put
    ply
    iny
    cpy #40
    bcc @blimp
    expect mem16, v_oam, 512
    expect mem16, OAM_SHADOW + 544, $5555
    endtest

    test "what the last frame had past this frame's end is hidden, and what was before is left"
    rep #$30
    lda #$1111
    sta OAM_SHADOW
    sta OAM_SHADOW + 4
    sta OAM_SHADOW + 8
    sta OAM_SHADOW + 12
    lda #16
    sta v_oamprev
    lda #4
    sta v_oam
    jsr Sprites_End
    expect mem16, OAM_SHADOW, $1111
    expect mem16, OAM_SHADOW + 4, $F000
    expect mem16, OAM_SHADOW + 12, $F000
    expect mem16, v_oamprev, 4
    endtest

    org $9000
include "../../src/snes/sprites.s"

    org $028000
include "../../src/snes/assets/sprites.inc"
