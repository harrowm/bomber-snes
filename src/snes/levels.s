; ============================================================================================================
; The levels: how much of what comes, worked out by the assembler from a few formulas. One row of eight words a level, 16 levels.
; Each column is a plain ramp up the levels with a cap.
;   ground:   the chance (of 256) that a place on a level shelf has a target on it
;   tank, fuel, rocket: the thresholds (of 256) the choice of target is made against; what is left over is a dome
;   air:      the chance (of 4096) in each frame that something comes from the air
;   fighter2: the chance (of 256) that an aircraft is the diving kind
;   blimp:    the chance (of 256) that it is a blimp
;   pace:     how far the ground moves in a frame, in 256ths of a pixel (51 pixels a second at first, 65 at the end)
; ============================================================================================================
struct Level
    ground:   word
    tank:     word
    fuel:     word
    rocket:   word
    air:      word
    fighter2: word
    blimp:    word
    pace:     word
endstruct

LEVEL_SIZE = 16
LEVELS = 16

LevelTable:
    repeat LEVELS, L
        word min(190 + 4 * L, 250)      ; ground
        word max(100 - 5 * L, 40)       ; tank: below this
        word max(150 - 7 * L, 70)       ; fuel: below this
        word max(190 - 4 * L, 130)      ; rocket: below this, otherwise a dome
        word min(100 + 19 * L, 320)     ; air
        word min(40 + 12 * L, 180)      ; fighter2
        word min(20 + 4 * L, 70)        ; blimp
        word 217 + 4 * L        ; pace: 0.85 pixel a frame (in 256ths), to 1.08
    endrepeat
assert * - LevelTable == LEVELS * LEVEL_SIZE, error, "sixteen levels of eight words"

; The fighters' flight: a sine of 64 steps, -20..+20 lines
SineTable:
    repeat 64, k
        word round(20 * sin(tau * k / 64))
    endrepeat
assert * - SineTable == 128, error, "64 steps of a word"

; The five directions an ack-ack shell may leave in (a pixel speed a frame in 256ths, across and up): up and left, up, up and
; right, and two steeper ones. (A third of what the GS game's are: its tick was three frames.)
ShellVectors:
    word $FF55, $FF55
    word $FFAB, $FF55
    word $0000, $FF55
    word $0055, $FF55
    word $00AB, $FF55

; X = the row of the level's table (the level times 16)
Level_Row:
    a16
    i16
    lda v_level
    asl a
    asl a
    asl a
    asl a
    tax
    rts

; A new level begins: a new sky, and the pace of the ground
Level_Set:
    a16
    i16
    lda v_level
    and #7
    sta v_sky                   ; the eight skies take it in turns
    jsr Level_Row
    lda LevelTable + Level::pace,x
    sta v_pace
    ldx v_level
    lda #SND_LEVEL
    jmp Sound_Cmd               ; (the driver moves the key up and quickens the tune)
