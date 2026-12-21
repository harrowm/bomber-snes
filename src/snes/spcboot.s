; ============================================================================================================
; The upload of the sound driver into the audio chip's RAM through its boot ROM (see sound.s for the protocol).
; ============================================================================================================
SPC_BASE = $0200                ; where the driver is loaded and begins

; The driver is put in the audio chip's RAM. (Called once, with the screen blanked and no interrupts.)
Spc_Boot:
    a16
    i16
@ready:
    lda APUIO0
    cmp #$BBAA
    bne @ready                  ; the boot ROM is waiting
    lda #SPC_BASE
    sta APUIO2                  ; the address to load at
    lda #$01CC
    sta APUIO0                  ; "a block follows" ($CC with a non-zero byte beside it)
@echo:
    lda APUIO0
    and #$00FF
    cmp #$00CC
    bne @echo
    ldx #0                      ; the byte, and
    ldy #0                      ; its counter
@byte:
    lda.l SpcImage,x
    and #$00FF
    xba
    sta t0                      ; the byte in the high half
    tya
    and #$00FF
    ora t0
    sta APUIO0                  ; counter and byte together: the chip takes the byte when it sees the counter
@ack:
    lda APUIO0
    and #$00FF
    sta t1
    tya
    and #$00FF
    cmp t1
    bne @ack
    iny
    inx
    cpx #SpcImageEnd - SpcImage
    bcc @byte
    lda #SPC_BASE
    sta APUIO2                  ; where to run
    tya
    clc
    adc #2
    and #$00FF
    bne @go
    lda #1
@go:
    sta APUIO0                  ; no more data (the byte beside it is 0): run
@started:
    lda APUIO0
    and #$00FF
    cmp #$00A5
    bne @started                ; the driver has set itself up
    stz APUIO0                  ; and is told so
    stz v_sndseq
    rts
