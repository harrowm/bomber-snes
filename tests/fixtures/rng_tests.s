; Unit tests of the routines that need no machine, run by `as65c816 test` on its own CPU model: the program is 16-bit, so
; every test starts by making the registers 16 bits wide, as Reset does.
include "../../src/snes/vars.s"

    org $8000                   ; (the code goes where the cartridge has it; the variables are in the direct page)

    test "the random number is never zero over a thousand draws"
    rep #$30
    lda #1
    sta v_seed
    stz t0
    ldx #0
@next:
    jsr Rand
    lda v_seed
    bne @ok
    inc t0                      ; a zero would lock the generator
@ok:
    inx
    cpx #1000
    bcc @next
    expect x, 1000
    expect mem16, t0, 0
    endtest

    test "the first draw from seed 1 is the xorshift of it"
    rep #$30
    lda #1
    sta v_seed
    jsr Rand
    expect mem16, v_seed, $8181
    endtest

; The code under test comes after the tests, at an address of its own: a test ends when the CPU reaches its `endtest`, and
; a routine that began at that very address would end the test on the call.
    org $9000
include "../../src/snes/rng.s"

; The random number is a few dozen cycles: the main loop may call it freely.
assert cycles_max(Rand) <= 80, error, "the generator stays cheap"
