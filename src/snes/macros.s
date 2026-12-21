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
    lda #(src) & $FFFF
    sta A1T + chan * $10
    lda #^(src)
    sta A1B + chan * $10        ; the bank, and (overwritten next) the length's low byte
    lda #len
    sta DAS + chan * $10
    lda v_hdma
    ora #1 << chan
    sta MDMAEN                  ; MDMAEN and HDMAEN at once: this channel goes, the HDMA ones stay as they are
endmacro

; Send `len` bytes at the 24-bit address `src` to video RAM at the word address `vaddr` (VMAIN is $80: the address steps after the
; high byte of a word, as a DMA of words wants).
macro vram_dma vaddr, src, len
    lda #$0080
    sta VMAIN                   ; VMAIN, and VMADDL (set next)
    lda #vaddr
    sta VMADDL                  ; VMADDL and VMADDH
    dma_run 0,DMA_2REG | (VMDATAL & $FF) << 8,src,len
endmacro

; Send `len` bytes at `src` to colours from number `first` on (the colour data port takes two bytes a colour).
macro cgram_dma first, src, len
    lda #first << 8
    sta CGADD_PAIR              ; (the pair $2120 + CGADD: nothing is written to the data port)
    dma_run 0,DMA_2WR | (CGDATA & $FF) << 8,src,len
endmacro

; Write the text `label` (zero ended, in bank 0) at column x, row y of the text layer, in text palette `pal` (0..7).
macro text x, y, pal, label
    lda #TEXT_MAP + (y * 32 + x) * 2
    sta t0
    lda #pal << 10 | $2000      ; the palette; the priority bit (the text is above the ground)
    sta t1
    ldx #label
    jsr Text_String
endmacro

; ---- the front end's ----
; The screen fades out, and then the routine is run (see Tick_Fade).
macro fade_to job
    lda #job & $FFFF
    sta v_fadejob
    stz v_bright
    lda #ST_FADE
    sta v_state
endmacro

macro line_c row, label
    lda #row
    ldx #label
    jsr Line_C
endmacro

; An icon, a name and the points: the icon is centred on x = 40, on the row.
macro line_i row, frame, w, h, name, points
    lda #row
    sta u0
    lda #frame
    sta u1
    lda #40 - (w) / 2
    sta u2
    lda #(row) * 8 + 4 - (h) / 2
    sta u3
    lda #points
    sta u4
    ldx #name
    jsr Line_I
endmacro
