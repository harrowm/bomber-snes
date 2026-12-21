; ============================================================================================================
; Sound, the 65816's side: the boot-ROM upload of the SPC700's driver (src/spc/driver.s, assembled on its own), and the commands.
;
; The audio chip has its own CPU, 64 KiB of RAM and a boot ROM that takes a program through the four ports ($2140-$2143):
; it shows $BBAA, takes a start address and a run of bytes, each acknowledged by an echo of its counter, and then a jump. The
; driver then answers $A5 and takes commands in port 0 (a command and a flipping bit, so the same one can be sent twice) and
; port 2 (its parameter). A command is two stores: the parameter first, then the command, so that it is never seen half sent.
; ============================================================================================================
SND_NONE = 0
SND_FIRE = 1
SND_BOMB = 2
SND_BOOM = 3
SND_HIT = 4
SND_DEATH = 5
SND_LAUNCH = 6
SND_EXTRA = 7                   ; the jingle that gives the tune back
SND_START = 8                   ; the fanfare, and then the game's tune
SND_SHELL = 9
SND_OVER = 10
SND_TITLE = $20                 ; the title's tune
SND_STOP = $21
SND_LEVEL = $22                 ; (the level is the parameter)
SND_MUTE = $23                  ; sound on and off
SND_GAME = $24

; A = the sound or the music command (a sound effect to start, or one of the SND_ commands above, without a parameter).
Sound_Start:
    a16
    i16
    ldx #0
; The same with a parameter in X.
Sound_Cmd:
    a16
    i16
    stx APUIO2                  ; (this and the next register: the parameter, and 0)
    ora v_sndseq
    sta APUIO0
    lda v_sndseq
    eor #$0080
    sta v_sndseq                ; the next command has the other value of bit 7
    rts
