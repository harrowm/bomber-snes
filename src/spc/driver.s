    .arch spc700
; ============================================================================================================
; Bomber's sound driver: the SPC700, the DSP's eight voices, a score player and a sound effects player.
;
; Assembled on its own (`.arch spc700`, see the Makefile) to dist/spc.bin, which the 65816 side uploads through the boot ROM's
; protocol (sound.s). The program is written once in this file; the notes, the waves and the effects are data made by
; tools/gen_sound.py, and the pitches of the notes are worked out here by the assembler from a formula.
;
; Voices: 0 lead, 1 harmony, 2 bass, 3 arpeggio, 4 drums, and 5-7 the layers of the sound effects.
; The main CPU sends commands in port 0 (the command, with bit 7 flipped each time so that the same one can be sent twice)
; and port 2 (its parameter). The clock is timer 0 at 121 Hz; a step of the score is a few ticks (the speed of the tune).
; ============================================================================================================
; ---- the SPC700's own registers -------------------------------------------------------------------------------------
CONTROL = $F1
DSPADDR = $F2
DSPDATA = $F3
PORT0 = $F4
PORT1 = $F5
PORT2 = $F6
T0TARGET = $FA
T0OUT = $FD

; ---- the DSP's registers ------------------------------------------------------------------------------------------------
; Per voice (add voice * 16): VOLL 0, VOLR 1, PITCHL 2, PITCHH 3, SRCN 4, ADSR1 5, ADSR2 6, GAIN 7
MVOLL = $0C
MVOLR = $1C
EVOLL = $2C
EVOLR = $3C
KON = $4C
KOF = $5C
FLG = $6C
EFB = $0D
PMON = $2D
NON = $3D
EON = $4D
DIR = $5D
ESA = $6D
EDL = $7D

; ---- direct page: what the driver keeps ----------------------------------------------------------------------------------
cmdlast = $00                   ; the last command byte seen in port 0
param = $01                     ; its parameter (port 2)
chan = $02                      ; the part being worked on
note = $03
konmask = $04                   ; voices to key on at the end of this tick
vbase = $05                     ; the DSP register number of the voice being worked on (voice * 16)
ptr = $06                       ; a pointer (word)
plo = $08
phi = $09
tune = $0A                      ; these three are saved together
tspeed = $0B
tnext = $0C
speed = $0D                     ; ticks a step of the score
stepcnt = $0E                   ; ticks left in the step
playing = $0F                   ; the score is running
chPtrL = $10                    ; the five parts' places in their streams, and steps left on the note (15 bytes together)
chPtrH = $15
chLeft = $1A
saved = $20                     ; where the tune that a jingle breaks into is kept (15 bytes + 3)
key = $40                       ; semitones the key is up
level = $41
mute = $42
kickon = $43                    ; the kick's pitch is falling
kickplo = $44
kickphi = $45
ticks = $46
tmp = $47
; the effect layers, three voices of five to seven:
efSrc = $50
efPL = $53
efPH = $56
efSL = $59
efSH = $5C
efVol = $5F
efStep = $62
efLeft = $65                    ; ticks left (0: the layer is not sounding)
efDelay = $68                   ; ticks before it starts

; ---- start ---------------------------------------------------------------------------------------------------------------------------
    org $0200
Start:
    mov x,#$EF
    mov sp,x
    mov a,#0
    mov x,#$EF
@clear:
    mov $00+x,a
    dec x
    bpl @clear                  ; the direct page is zero
    mov CONTROL,#$30            ; ports cleared, timers off
    ; the DSP: silent and reset while it is set up
macro dsp reg, val
    mov DSPADDR,#reg
    mov DSPDATA,#val
endmacro
    dsp FLG,$E0
    dsp KON,0
    dsp KOF,0
    dsp PMON,0
    dsp NON,0
    dsp DIR,SampleDir >> 8
    dsp MVOLL,$70
    dsp MVOLR,$70
    dsp EVOLL,$26               ; the echo: on the harmony and the arpeggio, as a little room
    dsp EVOLR,$26
    dsp EFB,$40
    dsp EON,$0A
    dsp ESA,$E0
    dsp EDL,2
    dsp $0F,$7F                 ; the echo's filter: no filtering
    dsp $1F,0
    dsp $2F,0
    dsp $3F,0
    dsp $4F,0
    dsp $5F,0
    dsp $6F,0
    dsp $7F,0
    mov x,#0
@voices:
    mov a,x
    asl a
    asl a
    asl a
    asl a
    mov vbase,a
    mov y,#0
    mov a,#0
    call !WrVoice               ; volume left 0
    mov y,#1
    mov a,#0
    call !WrVoice               ; and right
    inc x
    cmp x,#8
    bne @voices
    dsp FLG,$00                 ; on: no reset, no mute, the echo writes
    mov T0TARGET,#66            ; timer 0: 8 kHz / 66 = 121 Hz
    mov CONTROL,#$01
    mov PORT0,#$A5              ; ready: the main CPU answers by clearing port 0
@wait:
    mov a,PORT0
    bne @wait
    mov cmdlast,a
    mov a,T0OUT                 ; (clear the timer's count)

; ---- the main loop: commands, and a tick each time the timer has counted -----------------------------------------------------------------
Loop:
    call !Poll
    mov a,T0OUT
    beq Loop
    mov ticks,a
@tick:
    call !Tick
    dec ticks
    bne @tick
    bra Loop

; A DSP voice register: A is the value, Y the register within the voice (0-7), vbase the voice's first register.
WrVoice:
    push a
    mov a,y
    clrc
    adc a,vbase
    mov DSPADDR,a
    pop a
    mov DSPDATA,a
    ret

; A voice's volume, both sides, for the voice in vbase.
VoiceVol:
    mov y,#0
    call !WrVoice
    mov y,#1
    jmp !WrVoice

; ---- commands -------------------------------------------------------------------------------------------------------------------------------
; 1-6, 9: effects. 7: the extra ship's jingle (it gives back the tune). 8: the start fanfare (then the game's tune). 10: the game over sting.
; $20: the title tune. $21: stop the music. $22: the level (the parameter). $23: sound on and off. $24: the game's tune.
Poll:
    mov a,PORT0
    cmp a,cmdlast
    bne @new
    ret
@new:
    mov cmdlast,a
    mov param,PORT2
    and a,#$7F
    cmp a,#$20
    bcs @music
    cmp a,#7
    beq @extra
    cmp a,#8
    beq @start
    cmp a,#10
    beq @over
    jmp !Effect_Start
@extra:
    call !Save_Tune
    mov a,#3
    jmp !Tune_Start
@start:
    mov a,#2
    jmp !Tune_Start
@over:
    mov a,#4
    jmp !Tune_Start
@music:
    cmp a,#$20
    beq @title
    cmp a,#$21
    beq @stop
    cmp a,#$22
    beq @level
    cmp a,#$23
    beq @mute
    cmp a,#$24
    beq @game
    ret
@title:
    mov a,#0
    jmp !Tune_Start
@game:
    mov a,#1
    jmp !Tune_Start
@stop:
    jmp !Music_Stop
@level:
    mov a,param
    mov level,a
    lsr a
    lsr a                       ; a step up every four levels
    cmp a,#4
    bcc @capped
    mov a,#3
@capped:
    asl a
    mov key,a                   ; the key: two semitones a step, six at the most
    jmp !Apply_Speed
@mute:
    mov a,mute
    eor a,#1
    mov mute,a
    beq @on
    mov DSPADDR,#FLG
    mov DSPDATA,#$40
    ret
@on:
    mov DSPADDR,#FLG
    mov DSPDATA,#$00
    ret

; ---- a tick ---------------------------------------------------------------------------------------------------------------------------------------
Tick:
    call !Effects_Tick
    call !Kick_Tick
    dec stepcnt
    bne @flush
    mov a,speed
    mov stepcnt,a
    call !Music_Step
@flush:
    mov DSPADDR,#KON            ; the voices to key on, once a tick: the register is written every tick so that it is seen
    mov DSPDATA,konmask
    mov konmask,#0
    ret

; ---- the score --------------------------------------------------------------------------------------------------------------------------------------------
; Speed: the tune's, quickened a tick for every four levels, no faster than 3 ticks a step.
Apply_Speed:
    mov a,level
    lsr a
    lsr a
    cmp a,#4
    bcc @adj
    mov a,#3
@adj:
    mov tmp,a
    mov a,tspeed
    setc
    sbc a,tmp
    cmp a,#3
    bcs @set
    mov a,#3
@set:
    mov speed,a
    ret

; Tune A (an index into TuneTable of 16 bytes a tune) begins.
Tune_Start:
    mov tune,a
    asl a
    asl a
    asl a
    asl a
    clrc
    adc a,#TuneTable & $FF
    mov ptr,a
    mov a,#TuneTable >> 8
    adc a,#0
    mov ptr+1,a
    mov x,#0
@part:
    mov a,x
    asl a
    mov y,a
    mov a,(ptr)+y
    mov chPtrL+x,a
    inc y
    mov a,(ptr)+y
    mov chPtrH+x,a
    mov a,#1
    mov chLeft+x,a
    inc x
    cmp x,#5
    bne @part
    mov y,#10
    mov a,(ptr)+y
    mov tspeed,a
    mov y,#12
    mov a,(ptr)+y
    mov tnext,a
    call !Apply_Speed
    mov a,#1
    mov playing,a
    mov stepcnt,a
    ; fall into the instruments
; Each part's wave and envelope, and the drums' envelope.
Setup_Voices:
    mov x,#0
@voice:
    mov a,x
    asl a
    asl a
    asl a
    asl a
    mov vbase,a
    mov a,x
    asl a
    asl a
    mov y,a                     ; the instrument's record: 4 bytes a part
    mov a,Instruments+y
    push y
    mov y,#4
    call !WrVoice               ; the wave
    pop y
    inc y
    mov a,Instruments+y
    push y
    mov y,#5
    call !WrVoice               ; ADSR 1
    pop y
    inc y
    mov a,Instruments+y
    mov y,#6
    call !WrVoice               ; ADSR 2
    inc x
    cmp x,#5
    bne @voice
    ret

Music_Stop:
    mov a,#0
    mov playing,a
    mov x,#0
@quiet:
    mov a,x
    asl a
    asl a
    asl a
    asl a
    mov vbase,a
    mov a,#0
    call !VoiceVol
    inc x
    cmp x,#5
    bne @quiet
    ret

; Where a tune is kept while a jingle plays: the five parts' places and the tune's numbers.
Save_Tune:
    mov x,#14
@part:
    mov a,chPtrL+x
    mov saved+x,a
    dec x
    bpl @part
    mov a,tune
    mov saved+15,a
    mov a,tspeed
    mov saved+16,a
    mov a,tnext
    mov saved+17,a
    ret

Restore_Tune:
    mov x,#14
@part:
    mov a,saved+x
    mov chPtrL+x,a
    dec x
    bpl @part
    mov a,saved+15
    mov tune,a
    mov a,saved+16
    mov tspeed,a
    mov a,saved+17
    mov tnext,a
    call !Apply_Speed
    mov a,#1
    mov playing,a
    jmp !Setup_Voices

; The end of the tune (the first part has come to $FF, and they all end together): again, the next one, the one before, or silence.
Tune_End:
    mov a,tnext
    cmp a,#254
    beq @again
    cmp a,#253
    beq @back
    cmp a,#255
    beq @silence
    call !Tune_Start            ; the next tune is the number in A
    jmp !Music_Step
@again:
    mov a,tune
    call !Tune_Start
    jmp !Music_Step
@back:
    call !Restore_Tune
    jmp !Music_Step
@silence:
    jmp !Music_Stop

; One step of the score: every part whose note has run out takes the next one.
Music_Step:
    mov a,playing
    bne @play
    ret
@play:
    mov x,#0
@part:
    mov chan,x
    dec chLeft+x
    bne @next
    mov a,chPtrL+x
    mov ptr,a
    mov a,chPtrH+x
    mov ptr+1,a
    mov y,#0
    mov a,(ptr)+y               ; the note
    cmp a,#$FF
    bne @event
    jmp !Tune_End
@event:
    mov note,a
    inc y
    mov a,(ptr)+y               ; for this many steps
    mov chLeft+x,a
    mov a,ptr
    clrc
    adc a,#2
    mov chPtrL+x,a
    mov a,ptr+1
    adc a,#0
    mov chPtrH+x,a
    call !Note_On
    mov x,chan
@next:
    inc x
    cmp x,#5
    bne @part
    ret

; The note in `note` begins on the part in `chan`.
Note_On:
    mov a,chan
    asl a
    asl a
    asl a
    asl a
    mov vbase,a
    mov a,chan
    cmp a,#4
    beq @drum
    mov a,note
    bne @sound
    mov a,#0                    ; a rest: the voice is silent
    jmp !VoiceVol
@sound:
    clrc
    adc a,key
    asl a
    mov x,a
    mov a,PitchTab+x
    mov plo,a
    mov a,PitchTab+1+x
    mov phi,a
    mov y,#2
    mov a,plo
    call !WrVoice
    mov y,#3
    mov a,phi
    call !WrVoice
    mov a,chan
    asl a
    asl a
    mov x,a
    mov a,Instruments+3+x       ; the volume: the fourth byte of the part's record
    jmp !PartOn
@drum:
    mov a,note
    bne @hit
    ret
@hit:
    cmp a,#1
    beq @kick
    cmp a,#2
    beq @snare
    ; the hat: noise, high and short
    mov a,#SRC_NOISE
    mov y,#4
    call !WrVoice
    mov a,#$BF
    mov y,#5
    call !WrVoice
    mov a,#$00
    mov y,#2
    call !WrVoice
    mov a,#$30
    mov y,#3
    call !WrVoice
    mov a,#20
    jmp !PartOn
@snare:
    mov a,#SRC_NOISE
    mov y,#4
    call !WrVoice
    mov a,#$DF
    mov y,#5
    call !WrVoice
    mov a,#$00
    mov y,#2
    call !WrVoice
    mov a,#$12
    mov y,#3
    call !WrVoice
    mov a,#36
    jmp !PartOn
@kick:
    mov a,#SRC_SINE
    mov y,#4
    call !WrVoice
    mov a,#$EF
    mov y,#5
    call !WrVoice
    mov a,#$00
    mov kickplo,a
    mov a,#$0A
    mov kickphi,a               ; it starts at $0A00 and falls
    mov kickon,a
    mov y,#2
    mov a,kickplo
    call !WrVoice
    mov y,#3
    mov a,kickphi
    call !WrVoice
    mov a,#50
    ; on into PartOn

; The voice in vbase takes the volume in A and is keyed on at the end of the tick.
PartOn:
    call !VoiceVol
    mov a,chan
    mov x,a
    mov a,Bits+x
    or a,konmask
    mov konmask,a
    ret

; The kick falls in pitch a step a tick, to a low thud.
Kick_Tick:
    mov a,kickon
    bne @fall
    ret
@fall:
    mov a,kickplo
    setc
    sbc a,#$A0
    mov kickplo,a
    mov a,kickphi
    sbc a,#0
    mov kickphi,a
    cmp a,#1
    bcs @write
    mov a,#0
    mov kickon,a
    ret
@write:
    mov a,#$40
    mov vbase,a
    mov y,#2
    mov a,kickplo
    call !WrVoice
    mov y,#3
    mov a,kickphi
    jmp !WrVoice

; ---- the effects ---------------------------------------------------------------------------------------------------------------------------------------
; Effect A (1..) starts its layers, each on its own voice of 5-7, taking over what was sounding there.
Effect_Start:
    dec a
    asl a
    mov x,a
    mov a,EffectTable+x
    mov ptr,a
    mov a,EffectTable+1+x
    mov ptr+1,a
    mov y,#0
@layer:
    mov a,(ptr)+y
    cmp a,#$FF
    bne @take
    ret
@take:
    mov x,a
    inc y
    mov a,(ptr)+y
    mov efSrc+x,a
    inc y
    mov a,(ptr)+y
    mov efPL+x,a
    inc y
    mov a,(ptr)+y
    mov efPH+x,a
    inc y
    mov a,(ptr)+y
    mov efSL+x,a
    inc y
    mov a,(ptr)+y
    mov efSH+x,a
    inc y
    mov a,(ptr)+y
    mov efVol+x,a
    inc y
    mov a,(ptr)+y
    mov efStep+x,a
    inc y
    mov a,(ptr)+y
    mov efLeft+x,a
    inc y
    mov a,(ptr)+y
    mov efDelay+x,a
    inc y
    inc y
    inc y                       ; (two spare bytes)
    mov a,efDelay+x
    bne @wait
    push y
    call !Layer_On
    pop y
@wait:
    bra @layer

; The layer in X (0-2) begins sounding: wave, volume, pitch, and a key-on at the end of the tick.
Layer_On:
    mov a,x
    clrc
    adc a,#5
    asl a
    asl a
    asl a
    asl a
    mov vbase,a
    mov a,efSrc+x
    mov y,#4
    call !WrVoice
    mov a,#0
    mov y,#5
    call !WrVoice               ; ADSR 1 bit 7 clear: the gain register sets the level
    mov a,#$7F
    mov y,#7
    call !WrVoice
    mov a,efVol+x
    call !VoiceVol
    mov a,efPL+x
    mov y,#2
    call !WrVoice
    mov a,efPH+x
    mov y,#3
    call !WrVoice
    mov a,x
    clrc
    adc a,#5
    mov tmp,a
    mov a,x
    push a
    mov a,tmp
    mov x,a
    mov a,Bits+x
    or a,konmask
    mov konmask,a
    pop a
    mov x,a
    ret

Effects_Tick:
    mov x,#0
@layer:
    mov a,efDelay+x
    beq @sounding
    dec efDelay+x
    bne @next
    call !Layer_On
    bra @next
@sounding:
    mov a,efLeft+x
    beq @next
    mov a,x
    clrc
    adc a,#5
    asl a
    asl a
    asl a
    asl a
    mov vbase,a
    mov a,efPL+x                ; the pitch moves by its slide
    clrc
    adc a,efSL+x
    mov efPL+x,a
    mov a,efPH+x
    adc a,efSH+x
    mov efPH+x,a
    bpl @pitch_ok
    mov a,#0
    mov efPH+x,a
    mov efPL+x,a                ; (not below nothing)
@pitch_ok:
    mov a,efPL+x
    mov y,#2
    call !WrVoice
    mov a,efPH+x
    and a,#$3F
    mov y,#3
    call !WrVoice
    mov a,efVol+x               ; the volume falls
    setc
    sbc a,efStep+x
    bcs @vol
    mov a,#0
@vol:
    mov efVol+x,a
    call !VoiceVol
    dec efLeft+x
    bne @next
    mov a,#0
    call !VoiceVol              ; the end: silence
@next:
    inc x
    cmp x,#3
    bne @layer
    ret

; ---- data ---------------------------------------------------------------------------------------------------------------------------------------------------
; The voice a part uses: one bit of KON each. (Parts 0-4, then effect layers 0-2 are voices 5-7.)
Bits:
    byte 1, 2, 4, 8, 16, 32, 64, 128

; Each part: its wave, ADSR 1, ADSR 2 and volume.
Instruments:
    byte SRC_PULSE50, $DF, $AC, 28  ; the lead
    byte SRC_PULSE25, $DF, $8C, 16  ; the harmony
    byte SRC_TRIANGLE, $FF, $6A, 30  ; the bass: plucked (it dies away to a third of its level), not held
    byte SRC_PULSE50, $BF, $34, 14  ; the arpeggio
    byte SRC_NOISE, $DF, $00, 80  ; the drums (a hit sets its own)

; The pitch of every MIDI note: the frequency of the note in a 32-sample wave, as the DSP counts (4096 is 32 kHz).
PitchTab:
    repeat 104, n
        word round(pow(2.0, (n - 69) / 12.0) * 440.0 * 4.096)
    endrepeat

    org $1000
include "data/samples.inc"
include "data/score.inc"
include "data/effects.inc"
