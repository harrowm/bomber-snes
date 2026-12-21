; ============================================================================================================
; Sound: Phase 7 puts the SPC700's driver here. The names the rules use are fixed now.
; ============================================================================================================
SND_NONE = 0
SND_FIRE = 1
SND_BOMB = 2
SND_BOOM = 3
SND_HIT = 4
SND_DEATH = 5
SND_LAUNCH = 6
SND_EXTRA = 7
SND_START = 8
SND_SHELL = 9
SND_OVER = 10

; A = the sound effect to start.
Sound_Start:
    a16
    i16
    rts
