; ============================================================================================================
; The objects: a table of 40 records (vars.s has their fields), each a kind with a routine that runs every frame and a row in
; KindTable that says what it looks like and what can hurt it. Positions are screen pixels with 8 bits of fraction, speeds are
; 256ths of a pixel a frame. Things that stand on the ground (F_GROUND) keep their place in the world in O_A and are put on the
; screen from it, so they cannot slip against the ground that is scrolled under them.
; ============================================================================================================
SHIP_SPEED = 2                  ; pixels a frame (120 a second)
SHIP_X_MAX = 256 - 40 - 8
SHIP_Y_MIN = PLAY_TOP
SHIP_Y_MAX = 190
BULLET_SPEED = $0500            ; 5 pixels a frame
BULLETS_MAX = 6
FIRE_DELAY = 7
BOMB_DELAY = 20
BOMB_GRAVITY = $000C            ; as the GS game's fall, per frame: a bomb from the ship's height takes about a second
BOMB_FALL_MAX = $0600
BOOM_FRAME_TIME = 3
BLAST_REACH = 24                ; a bomb takes the targets this near its middle, across
SHIP_BOX_X = 5                  ; the ship's box is a little smaller than its picture
SHIP_BOX_Y = 3
SHIP_BOX_W = SPR_SHIP_W - 12
SHIP_BOX_H = SPR_SHIP_H - 6
SCORE_FRAMES = 132              ; the points of a blimp float for this long

; one row of eight words a kind: its first picture, its pictures less one (a mask), its width and height, its points (BCD), its
; flags, its hit points, spare
KindTable:
    word 0, 0, 0, 0, 0, 0, 0, 0
    word SPR_SHIP, 3, SPR_SHIP_W, SPR_SHIP_H, 0, 0, 1, 0
    word SPR_BULLET, 1, SPR_BULLET_W, SPR_BULLET_H, 0, F_SHOT, 1, 0
    word SPR_BOMB, 3, SPR_BOMB_W, SPR_BOMB_H, 0, F_SHOT, 1, 0
    word SPR_BOOM, 7, SPR_BOOM_W, SPR_BOOM_H, 0, 0, 1, 0
    word SPR_TANK, 3, SPR_TANK_W, SPR_TANK_H, $25, F_GROUND | F_BOMB | F_ANIM | F_HURT, 1, 0
    word SPR_FUEL, 3, SPR_FUEL_W, SPR_FUEL_H, $50, F_GROUND | F_BOMB | F_BULLET | F_ANIM, 1, 0
    word SPR_ROCKET_GROUND, 3, SPR_ROCKET_GROUND_W, SPR_ROCKET_GROUND_H, $75, F_GROUND | F_BOMB | F_BULLET | F_ANIM | F_HURT, 1, 0
    word SPR_ROCKET_FLYING, 3, SPR_ROCKET_FLYING_W, SPR_ROCKET_FLYING_H, $75, F_BOMB | F_BULLET | F_ANIM | F_HURT, 1, 0
    word SPR_DOME, 3, SPR_DOME_W, SPR_DOME_H, $100, F_GROUND | F_BOMB | F_HURT, 1, 0
    word SPR_BLIMP, 3, SPR_BLIMP_W, SPR_BLIMP_H, $300, F_BULLET | F_ANIM | F_HURT, 2, 0
    word SPR_FIGHTER1, 3, SPR_FIGHTER1_W, SPR_FIGHTER1_H, $100, F_BULLET | F_ANIM | F_HURT, 1, 0
    word SPR_FIGHTER2, 3, SPR_FIGHTER2_W, SPR_FIGHTER2_H, $125, F_BULLET | F_ANIM | F_HURT, 1, 0
    word SPR_SHELL, 3, SPR_SHELL_W, SPR_SHELL_H, 0, F_HURT | F_ANIM, 1, 0
    word SPR_BURST, 3, SPR_BURST_W, SPR_BURST_H, 0, F_HURT, 1, 0
    word SPR_POINTS, 1, SPR_POINTS_W, SPR_POINTS_H, 0, 0, 1, 0
    word 0, 0, 24, 24, 0, 0, 1, 0  ; an icon of the attract pages
assert * - KindTable == KINDS * 16, error, "one row of eight words a kind"

UpdateTable:
    word 0
    word Ship_Update & $FFFF
    word Bullet_Update & $FFFF
    word Bomb_Update & $FFFF
    word Boom_Update & $FFFF
    word Tank_Update & $FFFF
    word Nothing_Update & $FFFF  ; fuel
    word Rocket_Update & $FFFF
    word RocketUp_Update & $FFFF
    word Dome_Update & $FFFF
    word Blimp_Update & $FFFF
    word Fighter1_Update & $FFFF
    word Fighter2_Update & $FFFF
    word Shell_Update & $FFFF
    word Burst_Update & $FFFF
    word Score_Update & $FFFF
    word Nothing_Update & $FFFF  ; an icon

Nothing_Update:
    rts

; A new object of kind A in a free place (cleared, with the kind's hit points); back with Y = its offset and carry clear, or carry
; set if the table is full.
Obj_New:
    a16
    i16
    pha
    ldy #0
@look:
    lda OBJ_BASE + O_TYPE,y
    beq @found
    tya
    clc
    adc #OBJ_SIZE
    tay
    cpy #OBJ_COUNT * OBJ_SIZE
    bcc @look
    pla
    sec
    rts
@found:
    phy
    tya
    tax
    lda #0
    ldy #OBJ_SIZE / 2
@clear:
    sta OBJ_BASE,x
    inx
    inx
    dey
    bne @clear
    ply
    pla
    sta OBJ_BASE + O_TYPE,y
    asl a
    asl a
    asl a
    asl a
    tax
    lda KindTable + 12,x
    sta OBJ_BASE + O_HP,y
    lda KindTable,x
    sta OBJ_BASE + O_FR,y       ; the kind's first picture (the guns, which do not animate, are drawn at once: not as frame 0, the ship)
    clc
    rts

; A = a kind: back A = how many objects of it there are.
Obj_Count:
    a16
    i16
    sta t0
    stz t1
    ldy #0
@each:
    lda OBJ_BASE + O_TYPE,y
    cmp t0
    bne @next
    inc t1
@next:
    tya
    clc
    adc #OBJ_SIZE
    tay
    cpy #OBJ_COUNT * OBJ_SIZE
    bcc @each
    lda t1
    rts

; The object at Y moves by its speed: along one axis, `pos` and `frac` its fields, `speed` its velocity.
macro move_axis pos, frac, speed
    lda OBJ_BASE + speed,y
    and #$00FF
    clc
    adc OBJ_BASE + frac,y
    sta t0
    and #$00FF
    sta OBJ_BASE + frac,y       ; the fraction stays in 0..255
    lda t0
    xba
    and #$00FF
    sta t0                      ; and what carried into the pixels is 0 or 1
    lda OBJ_BASE + speed,y
    xba
    and #$00FF
    cmp #$0080
    bcc @plus
    ora #$FF00                  ; the whole pixels of the speed, signed
@plus:
    clc
    adc t0
    clc
    adc OBJ_BASE + pos,y
    sta OBJ_BASE + pos,y
endmacro

Obj_Move:
    a16
    i16
    move_axis O_X,O_XF,O_VX
    move_axis O_Y,O_YF,O_VY
    rts

; The object at Y is gone.
Obj_Free:
    a16
    i16
    lda #T_NONE
    sta OBJ_BASE + O_TYPE,y
    rts

; All the objects of the air and the ship's shots are gone (a new ship starts in a clear sky); the ground's stay.
Objs_ClearAir:
    a16
    i16
    ldy #0
@each:
    lda OBJ_BASE + O_TYPE,y
    cmp #T_ROCKET_UP
    beq @kill
    cmp #T_BLIMP
    bcc @next
    cmp #T_SCORE
    bcs @next
@kill:
    lda #T_NONE
    sta OBJ_BASE + O_TYPE,y
@next:
    tya
    clc
    adc #OBJ_SIZE
    tay
    cpy #OBJ_COUNT * OBJ_SIZE
    bcc @each
    rts

; Every object runs its routine (which is given its offset in Y; a routine that calls another must find it again in v_cur).
Objs_Update:
    a16
    i16
    ldy #0
@each:
    sty v_cur
    lda OBJ_BASE + O_TYPE,y
    beq @next
    asl a
    asl a
    asl a
    asl a
    tax
    lda KindTable + 10,x
    and #F_GROUND
    beq @routine
    lda OBJ_BASE + O_A,y        ; it is where it stands in the world, less how far the world has gone
    sec
    sbc v_wx
    sta OBJ_BASE + O_X,y
    cmp #-64
    bpl @routine
    jsr Obj_Free                ; gone off the left
    bra @next
@routine:
    lda OBJ_BASE + O_TYPE,y
    asl a
    tax
    jsr (UpdateTable,x)
    ldy v_cur
@next:
    tya
    clc
    adc #OBJ_SIZE
    tay
    cpy #OBJ_COUNT * OBJ_SIZE
    bcc @each
    rts

; The sprite table is built from the objects, in the order of the table (the first is on top).
Objs_Draw:
    a16
    i16
    jsr Sprites_Begin
    ldy #0
@each:
    sty v_cur
    lda OBJ_BASE + O_TYPE,y
    beq @next
    asl a
    asl a
    asl a
    asl a
    tax
    lda KindTable + 10,x
    and #F_ANIM
    beq @explicit
    lda v_frame                 ; the pictures go round, a new one every 4 frames
    lsr a
    lsr a
    and KindTable + 2,x
    clc
    adc KindTable,x
    bra @frame
@explicit:
    lda OBJ_BASE + O_FR,y
@frame:
    pha
    lda OBJ_BASE + O_X,y
    sta t0
    lda OBJ_BASE + O_Y,y
    sta t1
    pla
    jsr Sprite_Put
    ldy v_cur
@next:
    tya
    clc
    adc #OBJ_SIZE
    tay
    cpy #OBJ_COUNT * OBJ_SIZE
    bcc @each
    jmp Sprites_End

; ---- the ship -----------------------------------------------------------------------------------------------------
Ship_Update:
    a16
    i16
    lda v_pad
    and #PAD_LEFT
    beq @not_left
    lda OBJ_BASE + O_X,y
    sec
    sbc #SHIP_SPEED
    bpl @left_ok
    lda #0
@left_ok:
    sta OBJ_BASE + O_X,y
@not_left:
    lda v_pad
    and #PAD_RIGHT
    beq @not_right
    lda OBJ_BASE + O_X,y
    clc
    adc #SHIP_SPEED
    cmp #SHIP_X_MAX
    bcc @right_ok
    lda #SHIP_X_MAX
@right_ok:
    sta OBJ_BASE + O_X,y
@not_right:
    lda v_pad
    and #PAD_UP
    beq @not_up
    lda OBJ_BASE + O_Y,y
    sec
    sbc #SHIP_SPEED
    cmp #SHIP_Y_MIN
    bcs @up_ok
    lda #SHIP_Y_MIN
@up_ok:
    sta OBJ_BASE + O_Y,y
@not_up:
    lda v_pad
    and #PAD_DOWN
    beq @not_down
    lda OBJ_BASE + O_Y,y
    clc
    adc #SHIP_SPEED
    cmp #SHIP_Y_MAX
    bcc @down_ok
    lda #SHIP_Y_MAX
@down_ok:
    sta OBJ_BASE + O_Y,y
@not_down:
    lda v_frame
    lsr a
    and #3
    clc
    adc #SPR_SHIP
    sta OBJ_BASE + O_FR,y       ; the flame flickers
    ; the guns: B or Y fire, A or X drop a bomb, and holding the button repeats
    lda v_fire
    beq @can_fire
    dec v_fire
    bra @fired
@can_fire:
    lda v_pad
    and #PAD_B | PAD_Y
    beq @fired
    lda #T_BULLET
    jsr Obj_Count
    cmp #BULLETS_MAX
    bcs @fired
    lda #T_BULLET
    jsr Obj_New
    bcs @fired
    ldx v_cur                   ; the ship
    lda OBJ_BASE + O_X,x
    clc
    adc #SPR_SHIP_W - 4
    sta OBJ_BASE + O_X,y
    lda OBJ_BASE + O_Y,x
    clc
    adc #SPR_SHIP_H / 2 - 1
    sta OBJ_BASE + O_Y,y
    lda #BULLET_SPEED
    sta OBJ_BASE + O_VX,y
    lda #SPR_BULLET
    sta OBJ_BASE + O_FR,y
    lda #FIRE_DELAY
    sta v_fire
    lda #SND_FIRE
    jsr Sound_Start
@fired:
    lda v_bombs
    beq @can_bomb
    dec v_bombs
    ldy v_cur
    rts
@can_bomb:
    ldy v_cur
    lda v_pad
    and #PAD_A | PAD_X
    beq @done
    lda #T_BOMB
    jsr Obj_New
    bcs @done
    ldx v_cur
    lda OBJ_BASE + O_X,x
    clc
    adc #SPR_SHIP_W / 2 - 6
    sta OBJ_BASE + O_X,y
    lda OBJ_BASE + O_Y,x
    clc
    adc #SPR_SHIP_H - 2
    sta OBJ_BASE + O_Y,y
    lda #$0180
    sta OBJ_BASE + O_VX,y       ; it leaves with the ship's forward speed
    lda #SPR_BOMB
    sta OBJ_BASE + O_FR,y
    lda #BOMB_DELAY
    sta v_bombs
    lda #SND_BOMB
    jsr Sound_Start
@done:
    ldy v_cur
    rts

; ---- the ship's shots -----------------------------------------------------------------------------------------------
Bullet_Update:
    a16
    i16
    jsr Obj_Move
    lda v_frame
    and #1
    clc
    adc #SPR_BULLET
    sta OBJ_BASE + O_FR,y
    lda OBJ_BASE + O_X,y
    cmp #256
    bmi @alive
    jmp Obj_Free
@alive:
    clc
    adc v_wx
    adc #SPR_BULLET_W
    jsr Ground_Height           ; the ground where the bullet is
    ldy v_cur
    cmp OBJ_BASE + O_Y,y
    bpl @fine
    jmp Obj_Free                ; into the ground
@fine:
    rts

; The bomb falls: forward at first, then gravity pulls it down; where it meets the ground it bursts.
Bomb_Update:
    a16
    i16
    lda OBJ_BASE + O_VY,y
    clc
    adc #BOMB_GRAVITY
    cmp #BOMB_FALL_MAX
    bcc @speed
    lda #BOMB_FALL_MAX
@speed:
    sta OBJ_BASE + O_VY,y
    jsr Obj_Move
    ldy v_cur
    lda OBJ_BASE + O_T,y
    inc a
    sta OBJ_BASE + O_T,y
    lsr a
    lsr a
    and #3
    clc
    adc #SPR_BOMB
    sta OBJ_BASE + O_FR,y       ; it tumbles
    lda OBJ_BASE + O_X,y
    cmp #256
    bmi @on_screen
    jmp Obj_Free
@on_screen:
    clc
    adc v_wx
    adc #SPR_BOMB_W / 2         ; the world's x under the bomb's middle
    jsr Ground_Height
    ldy v_cur
    sec
    sbc #SPR_BOMB_H             ; the surface, less the bomb's height: the bomb's top when it touches
    cmp OBJ_BASE + O_Y,y
    bpl @falling                ; (the bomb is still above it)
    jmp Blast
@falling:
    rts

; A blast where the bomb at Y is: a boom there, every target that a bomb kills and is near goes, and the bomb is spent.
Blast:
    a16
    i16
    lda OBJ_BASE + O_X,y
    sta u0
    lda OBJ_BASE + O_Y,y
    sta u1
    jsr Obj_Free
    lda #T_BOOM
    jsr Obj_New
    bcs @none
    lda u0
    sec
    sbc #(SPR_BOOM_W - SPR_BOMB_W) / 2
    sta OBJ_BASE + O_X,y
    lda u1
    sec
    sbc #SPR_BOOM_H - SPR_BOMB_H - 2
    sta OBJ_BASE + O_Y,y
    lda #SPR_BOOM
    sta OBJ_BASE + O_FR,y
@none:
    lda #SND_BOOM
    jsr Sound_Start
    ; the targets near: the middle of the blast across
    lda u0
    clc
    adc #SPR_BOMB_W / 2
    sta u0                      ; (Target_Hit uses u2 and up: the middle is kept in u0)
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
    and #F_BOMB
    beq @next
    lda KindTable + 4,x
    lsr a
    clc
    adc OBJ_BASE + O_X,y        ; the target's middle across
    sec
    sbc u0
    bpl @right
    eor #$FFFF
    inc a
@right:
    cmp #BLAST_REACH
    bcs @next
    phy
    jsr Target_Hit
    ply
@next:
    tya
    clc
    adc #OBJ_SIZE
    tay
    cpy #OBJ_COUNT * OBJ_SIZE
    bcc @each
    rts

; The blast sits on the ground, so it goes back with the ground; it runs through its eight pictures and is gone.
Boom_Update:
    a16
    i16
    lda v_pace
    eor #$FFFF
    inc a
    sta OBJ_BASE + O_VX,y       ; minus the ground's speed
    jsr Obj_Move
    ldy v_cur
    lda OBJ_BASE + O_T,y
    inc a
    sta OBJ_BASE + O_T,y
    ldx #0
    sec
@div:
    sbc #BOOM_FRAME_TIME
    bcc @frame
    inx
    bra @div
@frame:
    cpx #SPR_BOOM_FRAMES
    bcc @show
    jmp Obj_Free
@show:
    txa
    clc
    adc #SPR_BOOM
    sta OBJ_BASE + O_FR,y
    rts

; The object at Y has been hit: one hit point off; at none it is destroyed, scores, and leaves a boom.
Target_Hit:
    a16
    i16
    lda OBJ_BASE + O_HP,y
    dec a
    sta OBJ_BASE + O_HP,y
    beq @dead
    lda #SND_HIT                ; hurt, and still there
    jmp Sound_Start
@dead:
    lda OBJ_BASE + O_TYPE,y
    sta u6
    asl a
    asl a
    asl a
    asl a
    tax
    lda KindTable + 8,x         ; its points
    sta u7
    lda KindTable + 4,x
    sta u4                      ; its size
    lda KindTable + 6,x
    sta u5
    lda OBJ_BASE + O_X,y
    sta u2
    lda OBJ_BASE + O_Y,y
    sta u3
    jsr Obj_Free
    lda #T_BOOM
    jsr Obj_New
    bcs @no_boom
    lda u4
    lsr a
    clc
    adc u2
    sec
    sbc #SPR_BOOM_W / 2
    sta OBJ_BASE + O_X,y        ; a blast on its middle
    lda u5
    lsr a
    clc
    adc u3
    sec
    sbc #SPR_BOOM_H / 2
    sta OBJ_BASE + O_Y,y
    lda #SPR_BOOM
    sta OBJ_BASE + O_FR,y
@no_boom:
    lda u6
    cmp #T_BLIMP
    bne @no_float
    lda #T_SCORE                ; a blimp's points float up from the middle of where it was
    jsr Obj_New
    bcs @no_float
    lda u4
    sec
    sbc #SPR_POINTS_W
    lsr a
    clc
    adc u2
    sta OBJ_BASE + O_X,y
    lda u5
    sec
    sbc #SPR_POINTS_H
    lsr a
    clc
    adc u3
    sta OBJ_BASE + O_Y,y
    lda #-$0040
    sta OBJ_BASE + O_VY,y       ; up a line every four frames
    lda #SPR_POINTS
    sta OBJ_BASE + O_FR,y
@no_float:
    lda u7
    beq @no_points
    jsr Score_Add
@no_points:
    lda #SND_BOOM
    jmp Sound_Start

; The points that show where a blimp died: they drift up and flash (eight frames shown, eight hidden) for SCORE_FRAMES.
Score_Update:
    a16
    i16
    jsr Obj_Move
    ldy v_cur
    lda OBJ_BASE + O_T,y
    inc a
    sta OBJ_BASE + O_T,y
    cmp #SCORE_FRAMES
    bcc @show
    jmp Obj_Free
@show:
    lsr a
    lsr a
    lsr a
    and #1                      ; 0 shown, 1 hidden
    clc
    adc #SPR_POINTS
    sta OBJ_BASE + O_FR,y
    rts
