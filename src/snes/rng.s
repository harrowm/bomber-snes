; ============================================================================================================
; Random numbers
; ============================================================================================================

Rand:
    a16
    i16
    lda v_seed
    asl a
    asl a
    asl a
    asl a
    asl a
    asl a
    asl a
    eor v_seed
    sta v_seed
    xba
    and #$00FF
    lsr a
    eor v_seed
    sta v_seed
    xba
    and #$FF00
    eor v_seed
    sta v_seed
    rts

assert cycles_max(Rand) <= 90, error, "a random number should cost little: it is asked for a few times a tick"
