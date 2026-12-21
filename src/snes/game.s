; ============================================================================================================
; The flow of the game: a new game, the ship, play, the wreck, game over. (Phase 6 puts the title and the name entry in front.)
; ============================================================================================================
DYING_FRAMES = 150
OVER_WAIT = 90                  ; frames before a press starts a new game
GRACE_FRAMES = 180              ; nothing comes from the air for this long after a new ship starts

; Called by the ground's maker for every column of ground made: the level's length is counted in columns.
Column_Made:
    a16
    i16
    lda v_state
    cmp #ST_PLAY
    bne @done
    inc v_dist
    lda v_dist
    cmp #256                    ; 2048 pixels, eight screens: the next level
    bcc @done
    stz v_dist
    lda v_level
    cmp #LEVELS - 1
    bcs @same
    inc v_level
@same:
    jsr Level_Set
    lda #$0500
    jsr Score_Add               ; (this sets v_hud)
@done:
    rts

Objs_Clear:
    a16
    i16
    ldx #0
@each:
    stz OBJ_BASE,x
    inx
    inx
    cpx #OBJ_COUNT * OBJ_SIZE
    bcc @each
    rts

Text_Clear:
    a16
    i16
    ldx #0
@each:
    stz TEXT_MAP,x
    inx
    inx
    cpx #2048
    bcc @each
    lda v_dirty
    ora #DIRTY_TEXT
    sta v_dirty
    rts

Game_New:
    a16
    i16
    stz v_demo
    stz v_pause
    lda #1
    sta v_hudfull
    jsr Slide_Reset
    jsr Logo_Hide
    jsr Objs_Clear
    stz v_score_lo
    stz v_score_hi
    stz v_bonus
    stz v_level
    stz v_dist
    lda #GROUND_TOP
    sta v_tlo                   ; the real hills
    lda #3
    sta v_lives
    jsr Level_Set
    jsr Text_Clear
    jsr Hud_Labels
    lda #1
    sta v_hud
    jsr Ship_Reset
    lda #ST_PLAY
    sta v_state
    stz v_stimer
    lda #SND_START
    jmp Sound_Start

; A new ship: object 0, at the left, with a clear sky for a while.
Ship_Reset:
    a16
    i16
    ldx #0
@clear:
    stz OBJ_BASE,x
    inx
    inx
    cpx #OBJ_SIZE
    bcc @clear
    lda #T_SHIP
    sta OBJ_BASE + O_TYPE
    lda #1
    sta OBJ_BASE + O_HP
    lda #24
    sta OBJ_BASE + O_X
    lda #90
    sta OBJ_BASE + O_Y
    lda #SPR_SHIP
    sta OBJ_BASE + O_FR
    lda #1
    sta v_alive
    lda #GRACE_FRAMES
    sta v_grace
    stz v_fire
    stz v_bombs
    rts

Game_Tick:
    a16
    i16
    lda v_padnew
    and #PAD_SELECT
    beq @sound_kept
    lda #SND_MUTE
    jsr Sound_Start             ; SELECT: sound off and on
@sound_kept:
    lda v_state
    cmp #ST_PLAY
    beq @pausable
    cmp #ST_DYING
    bne @run
@pausable:
    lda v_demo
    bne @run
    lda v_padnew
    and #PAD_START
    beq @held
    jsr Pause_Toggle
@held:
    lda v_pause
    beq @run
    rts                         ; paused: nothing moves
@run:
    lda v_state
    asl a
    tax
    jmp (StateTable,x)

StateTable:
    word Tick_Title & $FFFF
    word Tick_Play & $FFFF
    word Tick_Dying & $FFFF
    word Tick_Over & $FFFF
    word Tick_Name & $FFFF
    word Tick_Fade & $FFFF

Tick_Play:
    a16
    i16
    lda v_demo
    beq @human
    jsr Demo_Pilot
    bcc @human
    rts                         ; (the demonstration is over: the screen is fading)
@human:
    jsr Ground_Scroll
    jsr Spawn_Air
    jsr Objs_Update
    jsr Shots_Collide
    lda v_quiet
    and #2
    bne @safe                   ; (a ghost ship, for the tests and the demonstration: it cannot be hurt)
    jsr Ship_Collide
    bcs @crash
@safe:
    rts
@crash:
    lda SHIP_X
    sta u0
    lda SHIP_Y
    sta u1
    ldy #0
    jsr Obj_Free                ; the ship is gone (its place may be taken by the wreck's blast)
    lda #T_BOOM
    jsr Obj_New
    bcs @no_boom
    lda u0
    clc
    adc #SPR_SHIP_W / 2 - SPR_BOOM_W / 2
    sta OBJ_BASE + O_X,y
    lda u1
    clc
    adc #SPR_SHIP_H / 2 - SPR_BOOM_H / 2
    sta OBJ_BASE + O_Y,y
    lda #SPR_BOOM
    sta OBJ_BASE + O_FR,y
@no_boom:
    stz v_alive
    dec v_lives
    lda #1
    sta v_hud
    lda #ST_DYING
    sta v_state
    stz v_stimer
    lda v_demo
    beq @mortal
    lda v_lives
    bne @mortal                 ; (the demonstration has three ships, and goes on while it has one)
    fade_to Title_Enter         ; the pilot has crashed for the last time: back to the title
@mortal:
    lda #SND_DEATH
    jmp Sound_Start

Tick_Dying:
    a16
    i16
    jsr Ground_Scroll
    jsr Objs_Update
    lda v_demo
    beq @mortal_time
    inc v_demot                 ; (the demonstration's half minute runs on while the ship is wrecked)
    lda v_demot
    cmp #DEMO_FRAMES
    bcc @mortal_time
    fade_to Title_Enter
    rts
@mortal_time:
    inc v_stimer
    lda v_stimer
    cmp #DYING_FRAMES
    bcc @wreck
    lda v_lives
    beq @over
    bmi @over
    jsr Objs_ClearAir
    jsr Ship_Reset
    lda #ST_PLAY
    sta v_state
    stz v_stimer
@wreck:
    rts
@over:
    lda v_score_hi
    cmp v_hi_hi
    bcc @not_best
    bne @best
    lda v_score_lo
    cmp v_hi_lo
    bcc @not_best
@best:
    lda v_score_hi
    sta v_hi_hi
    lda v_score_lo
    sta v_hi_lo
@not_best:
    lda #1
    sta v_hud
    text 11,12,0,TxtOver
    lda #ST_OVER
    sta v_state
    stz v_stimer
    lda #SND_OVER
    jmp Sound_Start

Tick_Over:
    a16
    i16
    jsr Ground_Scroll
    jsr Objs_Update
    inc v_stimer
    lda v_stimer
    cmp #OVER_WAIT
    bcc @wait
    lda v_padnew
    and #PAD_B | PAD_Y | PAD_A | PAD_START
    beq @wait
    jsr Hs_Rank
    cpx #HS_BYTES
    bcs @no_place
    stx v_rank
    fade_to Name_Enter
    rts
@no_place:
    fade_to Title_Enter
@wait:
    rts

TxtOver:
    byte "GAME OVER", 0
