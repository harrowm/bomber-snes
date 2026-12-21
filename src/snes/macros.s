; ============================================================================================================
; Macros shared by the whole program. The program is 16-bit only: A, X and Y are 16 bits wide from the reset to the end, and
; nothing here changes that. Every register store is a word store to a register PAIR (see hw.s).
; ============================================================================================================

; DMA channel `chan` runs once: `modebbad` is the mode in its low byte and the B-bus register (the low byte of $21xx) in its
; high byte; the data is `len` bytes at the 24-bit address `src`; `len` 0 means 65,536. The transfer happens before the next
; instruction, and the CPU is held for its length. (HDMA is not started or stopped by this: HDMAEN's byte is rewritten as
; `hdma`, the mask of the HDMA channels that are on, kept by the caller in v_hdma.)
macro dma_run chan, modebbad, src, len
    lda #modebbad
    sta DMAP + chan * $10       ; DMAP and BBAD
    lda #src & $FFFF
    sta A1T + chan * $10
    lda #(^src)
    sta A1B + chan * $10        ; the bank, and (overwritten next) the length's low byte
    lda #len
    sta DAS + chan * $10
    lda v_hdma
    ora #1 << chan
    sta MDMAEN                  ; MDMAEN and HDMAEN at once: this channel goes, the HDMA ones stay as they are
endmacro
