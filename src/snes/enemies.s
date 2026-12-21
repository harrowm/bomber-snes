; ============================================================================================================
; The enemies: what stands on the ground, what flies, what they fire, where they come from, and who hits whom.
; ============================================================================================================
SHIP_X = OBJ_BASE + O_X         ; the ship is object 0
SHIP_Y = OBJ_BASE + O_Y
TANK_FIRST_LEVEL = 2            ; tanks shoot from this level
TANK_REACH = 80                 ; a tank shoots up when the ship is no further than this ahead of it
ROCKET_REACH = 52               ; a rocket goes up when the ship is this near
DIVE_REACH = 120                ; a dive-bomber dives when it is this near
AIR_MAX = 6                     ; no more than this in the air at once

; ---- what stands on the ground ---------------------------------------------------------------------------------
; The tank: from level 2 it shoots straight up when the ship is near.
Tank_Update:
    a16
    i16
    lda v_level
    cmp #TANK_FIRST_LEVEL
    bcc @done
    lda OBJ_BASE + O_T,y
    beq @ready
    dec a
    sta OBJ_BASE + O_T,y
    rts
@ready:
    lda v_alive
    beq @done
    lda OBJ_BASE + O_X,y
    sec
    sbc SHIP_X
    cmp #TANK_REACH
    bcs @done                   ; not within reach in front of the ship
    lda #120
    sta OBJ_BASE + O_T,y
    lda #2
    jmp Shell_Fire
@done:
    rts

; The rocket waits; when the ship is near it goes up.
Rocket_Update:
    a16
    i16
    lda v_alive
    beq @done
    lda OBJ_BASE + O_X,y
    sec
    sbc SHIP_X
    bmi @done
    cmp #ROCKET_REACH
    bcs @done
    lda #T_ROCKET_UP
    sta OBJ_BASE + O_TYPE,y
    lda #$FF00
    sta OBJ_BASE + O_VY,y       ; up a pixel a frame
    lda #SND_LAUNCH
    jsr Sound_Start
    ldy v_cur
@done:
    rts

RocketUp_Update:
    a16
    i16
    lda v_pace
    eor #$FFFF
    inc a
    sta OBJ_BASE + O_VX,y       ; back with the ground
    jsr Obj_Move
    ldy v_cur
    lda OBJ_BASE + O_Y,y
    cmp #-SPR_ROCKET_FLYING_H
    bpl @fine
    jmp Obj_Free
@fine:
    rts

; The ack-ack dome turns its barrel and fires into the sky every so often, only at a ship that has not yet passed it.
Dome_Update:
    a16
    i16
    lda OBJ_BASE + O_T,y
    beq @fire
    dec a
    sta OBJ_BASE + O_T,y
    rts
@fire:
    jsr Rand
    lda v_seed
    and #$000F
    sta t0
    asl a
    clc
    adc t0                      ; 3 frames a GS tick: 14 to 29 ticks
    clc
    adc #42
    ldy v_cur
    sta OBJ_BASE + O_T,y
    lda OBJ_BASE + O_X,y
    cmp #256 - 8
    bpl @done                   ; not yet on the screen
    cmp #4
    bmi @done
    cmp SHIP_X
    bmi @done                   ; the ship has flown past: the gun lets it go
    lda v_alive
    beq @done                   ; nothing to shoot at
    lda SHIP_X                  ; the gun aims ahead of the ship: by how far along the spot 48 pixels in front of it is
    clc
    adc #48
    sec
    sbc OBJ_BASE + O_X,y        ; the spot's x minus the gun's
    ldx #0
    cmp #-72
    bmi @aimed
    inx
    cmp #-20
    bmi @aimed
    inx
    cmp #22
    bmi @aimed
    inx
    cmp #74
    bmi @aimed
    inx
@aimed:
    stx t2
    jsr Rand
    lda v_seed
    and #$0007
    bne @true                   ; one in eight a different angle, the next one over: the gunners are not perfect
    lda t2
    inc a
    cmp #5
    bcc @wide
    lda t2
    dec a
@wide:
    sta t2
@true:
    ldy v_cur
    lda t2
    clc
    adc #SPR_DOME
    sta OBJ_BASE + O_FR,y
    lda t2
    jmp Shell_Fire
@done:
    rts

; A shell leaves the dome or tank at v_cur in direction A (0..4) and climbs for as long as it takes to reach the ship's height.
Shell_Fire:
    a16
    i16
    asl a
    asl a
    sta t5                      ; where its speeds are in ShellVectors
    ldx v_cur
    lda OBJ_BASE + O_X,x
    clc
    adc #SPR_DOME_W / 2 - SPR_SHELL_W / 2
    sta t6
    lda OBJ_BASE + O_Y,x
    clc
    adc #4                      ; from the pivot of the barrel
    sta t7
    lda #T_SHELL
    jsr Obj_New
    bcs @none
    lda t6
    sta OBJ_BASE + O_X,y
    lda t7
    sta OBJ_BASE + O_Y,y
    ldx t5
    lda ShellVectors,x
    sta OBJ_BASE + O_VX,y
    lda ShellVectors + 2,x
    sta OBJ_BASE + O_VY,y
    lda t7
    sec
    sbc SHIP_Y                  ; the lines it has to climb
    bpl @up
    lda #0
@up:
    sta t0
    lsr a
    clc
    adc t0                      ; at two thirds of a pixel a frame
    cmp #24
    bcs @long
    lda #24
@long:
    cmp #120
    bcc @frames
    lda #120
@frames:
    sta OBJ_BASE + O_T,y
    lda #SND_SHELL
    jsr Sound_Start
@none:
    ldy v_cur
    rts

; A shell rises to the height of the ship, then hangs there drifting back with the ground for a few seconds: flak to fly round.
Shell_Update:
    a16
    i16
    jsr Obj_Move
    ldy v_cur
    lda OBJ_BASE + O_T,y
    dec a
    sta OBJ_BASE + O_T,y
    beq @turn
    lda OBJ_BASE + O_Y,y
    cmp #PLAY_TOP
    bpl @fine
    jmp Obj_Free                ; off the top
@fine:
    rts
@turn:
    lda #T_BURST
    sta OBJ_BASE + O_TYPE,y
    lda #1
    sta OBJ_BASE + O_B,y        ; hanging
    lda OBJ_BASE + O_X,y
    sec
    sbc #(SPR_BURST_W - SPR_SHELL_W) / 2
    sta OBJ_BASE + O_X,y        ; (the cloud is bigger than the shell, centred on it)
    lda OBJ_BASE + O_Y,y
    sec
    sbc #(SPR_BURST_H - SPR_SHELL_H) / 2
    sta OBJ_BASE + O_Y,y
    lda #0
    sta OBJ_BASE + O_VY,y
    lda v_pace
    eor #$FFFF
    inc a
    sta OBJ_BASE + O_VX,y       ; back with the ground
    jsr Rand
    ldy v_cur
    lda v_seed
    and #$007F
    clc
    adc #150                    ; it hangs 150 to 277 frames
    sta OBJ_BASE + O_T,y
    lda #SPR_BURST + 2
    sta OBJ_BASE + O_FR,y       ; one picture, still
    rts

Burst_Update:
    a16
    i16
    jsr Obj_Move
    ldy v_cur
    lda OBJ_BASE + O_T,y
    dec a
    sta OBJ_BASE + O_T,y
    beq @gone
    cmp #24
    bcs @steady
    lda #SPR_BURST + 3
    sta OBJ_BASE + O_FR,y       ; it breaks up in its last frames
@steady:
    lda OBJ_BASE + O_X,y
    cmp #-40
    bpl @fine
@gone:
    jmp Obj_Free
@fine:
    rts

; ---- what flies ---------------------------------------------------------------------------------------------------
Blimp_Update:
    a16
    i16
    jsr Obj_Move
    ldy v_cur
    lda OBJ_BASE + O_X,y
    cmp #-SPR_BLIMP_W - 4
    bpl @fine
    jmp Obj_Free
@fine:
    rts

; The fighter flies a sine round the line it came in at (O_A).
Fighter1_Update:
    a16
    i16
    lda OBJ_BASE + O_T,y
    inc a
    sta OBJ_BASE + O_T,y
    lsr a
    lsr a
    and #$003F
    asl a
    tax
    lda SineTable,x
    clc
    adc OBJ_BASE + O_A,y
    sta OBJ_BASE + O_Y,y
    jsr Obj_Move                ; (across: it has no vertical speed of its own)
    ldy v_cur
    lda OBJ_BASE + O_X,y
    cmp #-SPR_FIGHTER1_W - 4
    bpl @fine
    jmp Obj_Free
@fine:
    rts

; The dive-bomber: in from the right, then a dive at the ship's height, then away upward.
Fighter2_Update:
    a16
    i16
    lda OBJ_BASE + O_B,y
    bne @diving
    lda OBJ_BASE + O_X,y
    sec
    sbc SHIP_X
    cmp #DIVE_REACH
    bcs @move
    lda #1
    sta OBJ_BASE + O_B,y
    lda SHIP_Y
    cmp OBJ_BASE + O_Y,y
    bcc @up
    lda #$006A
    bra @set_vy
@up:
    lda #$FF96
@set_vy:
    sta OBJ_BASE + O_VY,y
    lda #$FF00
    sta OBJ_BASE + O_VX,y
    bra @move
@diving:
    lda OBJ_BASE + O_X,y
    sec
    sbc SHIP_X
    bpl @move                   ; still ahead of it
    cmp #-24
    bcs @move                   ; (less than 24 behind it)
    lda #$FF55
    sta OBJ_BASE + O_VY,y       ; pull up and away
@move:
    jsr Obj_Move
    ldy v_cur
    lda OBJ_BASE + O_X,y
    cmp #-SPR_FIGHTER2_W - 4
    bmi @gone
    lda OBJ_BASE + O_Y,y
    cmp #PLAY_TOP - 14
    bmi @gone
    cmp #190
    bmi @fine
@gone:
    jmp Obj_Free
@fine:
    rts

; ---- where they come from -----------------------------------------------------------------------------------------
; A shelf of level ground has been made (the column t4 and the next v_trun columns at the height t0): the targets are put on it,
; as far ahead as the shelf is, so they are off the screen when they appear. Nothing is made on the first screens.
Shelf_Made:
    a16
    i16
    bra @begin
@done:
    rts
@begin:
    lda v_quiet
    and #1
    bne @done
    lda t4
    cmp #40
    bcc @done                   ; (the first screens are clear)
    asl a
    asl a
    asl a
    clc
    adc #4
    sta u0                      ; the cursor: a pixel of the world
    lda t4
    clc
    adc v_trun
    asl a
    asl a
    asl a
    sta u1                      ; the shelf's end
@place:
    jsr Level_Row
    jsr Rand
    lda v_seed
    and #$00FF
    cmp LevelTable + Level::ground,x
    bcs @skip                   ; no target at this place
    jsr Rand
    lda v_seed
    xba
    and #$00FF
    cmp LevelTable + Level::tank,x
    bcc @tank
    cmp LevelTable + Level::fuel,x
    bcc @fuel
    cmp LevelTable + Level::rocket,x
    bcc @rocket
    lda #T_DOME
    bra @kind
@tank:
    lda #T_TANK
    bra @kind
@fuel:
    lda #T_FUEL
    bra @kind
@rocket:
    lda #T_ROCKET
@kind:
    sta u2
    asl a
    asl a
    asl a
    asl a
    tax
    lda KindTable + 4,x
    sta u3                      ; its width
    lda KindTable + 6,x
    sta u4                      ; and height
    lda u0
    clc
    adc u3
    adc #4
    cmp u1
    bcs @done                   ; it does not fit on what is left
    lda u2
    jsr Obj_New
    bcs @done
    lda u0
    sta OBJ_BASE + O_A,y        ; its place in the world
    lda t0
    sec
    sbc u4
    clc
    adc #2                      ; standing in the ground a little
    sta OBJ_BASE + O_Y,y
    jsr Rand
    lda v_seed
    and #$003F
    clc
    adc #40
    sta OBJ_BASE + O_T,y        ; (a tank or dome waits a little before it first fires)
    lda u0
    clc
    adc u3
    adc #4
    sta u0
@skip:
    lda u0
    clc
    adc #8
    sta u0
    clc
    adc #12
    cmp u1
    bcc @more
    rts
@more:
    jmp @place

; Something may come from the air: once a frame, by the level's chance, no more than six at a time.
Spawn_Air:
    a16
    i16
    bra @begin
@done:
    rts
@begin:
    lda v_quiet
    and #1
    bne @done
    lda v_grace
    beq @open
    dec v_grace
    rts
@open:
    jsr Level_Row
    jsr Rand
    lda v_seed
    and #$0FFF
    cmp LevelTable + Level::air,x
    bcs @done
    stx t6
    ldy #0
    stz t5
@count:
    lda OBJ_BASE + O_TYPE,y
    cmp #T_ROCKET_UP
    beq @air
    cmp #T_BLIMP
    bcc @not_air
    cmp #T_FIGHTER2 + 1
    bcs @not_air
@air:
    inc t5
@not_air:
    tya
    clc
    adc #OBJ_SIZE
    tay
    cpy #OBJ_COUNT * OBJ_SIZE
    bcc @count
    lda t5
    cmp #AIR_MAX
    bcs @done
    ldx t6
    jsr Rand
    lda v_seed
    xba
    and #$00FF
    cmp LevelTable + Level::blimp,x
    bcc @blimp
    jsr Rand
    lda v_seed
    xba
    and #$00FF
    cmp LevelTable + Level::fighter2,x
    bcc @fighter2
    lda #T_FIGHTER1
    bra @make
@fighter2:
    lda #T_FIGHTER2
    bra @make
@blimp:
    lda #T_BLIMP
@make:
    sta t4
    jsr Obj_New
    bcs @done
    lda #256 + 4
    sta OBJ_BASE + O_X,y
    jsr Rand
    lda v_seed
    and #$003F
    clc
    adc #32                     ; a line between 32 and 95
    sta OBJ_BASE + O_Y,y
    sta OBJ_BASE + O_A,y        ; (the line a fighter flies its sine round)
    lda t4
    cmp #T_BLIMP
    beq @slow
    cmp #T_FIGHTER1
    beq @f1
    lda #$FEAB                  ; the dive-bomber: 2.3 pixels a frame
    bra @set_vx
@f1:
    lda #$FE00                  ; 2 a frame
    bra @set_vx
@slow:
    lda #$FF00                  ; the blimp: 1 a frame
@set_vx:
    sta OBJ_BASE + O_VX,y
    rts

; ---- who hits whom --------------------------------------------------------------------------------------------------
; Do the boxes (u0,u1,u2,u3) and (u4,u5,u6,u7) (x, y, width, height) overlap? Carry set if so.
Rect_Hit:
    a16
    i16
    lda u4
    clc
    adc u6
    sec
    sbc u0
    beq @no
    bmi @no
    lda u0
    clc
    adc u2
    sec
    sbc u4
    beq @no
    bmi @no
    lda u5
    clc
    adc u7
    sec
    sbc u1
    beq @no
    bmi @no
    lda u1
    clc
    adc u3
    sec
    sbc u5
    beq @no
    bmi @no
    sec
    rts
@no:
    clc
    rts

; The ship's shots against the targets: a bullet hurts what a bullet can, a bomb goes off where it hits something it can kill.
Shots_Collide:
    a16
    i16
    ldy #0
@shot:
    sty v_shot
    lda OBJ_BASE + O_TYPE,y
    cmp #T_BULLET
    beq @bullet
    cmp #T_BOMB
    beq @bomb
    jmp @next_shot
@bullet:
    lda #F_BULLET
    bra @armed
@bomb:
    lda #F_BOMB
@armed:
    sta t5                      ; what the shot kills
    lda OBJ_BASE + O_X,y
    sta u0
    lda OBJ_BASE + O_Y,y
    sta u1
    lda OBJ_BASE + O_TYPE,y
    asl a
    asl a
    asl a
    asl a
    tax
    lda KindTable + 4,x
    sta u2
    lda KindTable + 6,x
    sta u3
    ldy #0
@target:
    lda OBJ_BASE + O_TYPE,y
    beq @next_target
    asl a
    asl a
    asl a
    asl a
    tax
    lda KindTable + 10,x
    and t5
    beq @next_target
    lda OBJ_BASE + O_X,y
    inc a
    sta u4
    lda OBJ_BASE + O_Y,y
    inc a
    sta u5
    lda KindTable + 4,x
    sec
    sbc #2
    sta u6
    lda KindTable + 6,x
    sec
    sbc #2
    sta u7
    jsr Rect_Hit
    bcc @next_target
    ; a hit: a bullet hurts the target and is spent; a bomb goes off
    ldx v_shot
    lda OBJ_BASE + O_TYPE,x
    cmp #T_BOMB
    beq @bomb_hit
    jsr Target_Hit
    ldy v_shot
    jsr Obj_Free
    bra @shot_done
@bomb_hit:
    txy
    jsr Blast
    bra @shot_done
@next_target:
    tya
    clc
    adc #OBJ_SIZE
    tay
    cpy #OBJ_COUNT * OBJ_SIZE
    bcc @target
@shot_done:
@next_shot:
    lda v_shot
    clc
    adc #OBJ_SIZE
    tay
    cpy #OBJ_COUNT * OBJ_SIZE
    bcs @end
    jmp @shot
@end:
    rts

; Is the ship touching the ground or anything that hurts? Carry set if it is.
Ship_Collide:
    a16
    i16
    lda SHIP_X
    clc
    adc v_wx
    sta t4                      ; the ship's x in the world
    lda SHIP_Y
    clc
    adc #SPR_SHIP_H - 2
    sta t5                      ; the ship's lowest line
    lda #6
    sta t6                      ; (Ground_Height uses X: the count is kept here)
@ground:
    ldx t6
    lda t4
    clc
    adc @ground_x - 2,x         ; (a table of x offsets, a word each)
    jsr Ground_Height
    cmp t5
    bmi @hit                    ; the ground is above the ship's bottom
    beq @hit
    dec t6
    dec t6
    bne @ground
    bra @things
@ground_x:
    word 6, 20, 34
@things:
    lda SHIP_X
    clc
    adc #SHIP_BOX_X
    sta u0
    lda SHIP_Y
    clc
    adc #SHIP_BOX_Y
    sta u1
    lda #SHIP_BOX_W
    sta u2
    lda #SHIP_BOX_H
    sta u3
    ldy #0
@each:
    lda OBJ_BASE + O_TYPE,y
    beq @next
    asl a
    asl a
    asl a
    asl a
    tax
    lda KindTable + 10,x
    and #F_HURT
    beq @next
    lda OBJ_BASE + O_X,y
    inc a
    inc a
    sta u4
    lda OBJ_BASE + O_Y,y
    inc a
    inc a
    sta u5
    lda KindTable + 4,x
    sec
    sbc #4
    sta u6
    lda KindTable + 6,x
    sec
    sbc #4
    sta u7
    jsr Rect_Hit
    bcs @hit
@next:
    tya
    clc
    adc #OBJ_SIZE
    tay
    cpy #OBJ_COUNT * OBJ_SIZE
    bcc @each
    clc
    rts
@hit:
    sec
    rts
