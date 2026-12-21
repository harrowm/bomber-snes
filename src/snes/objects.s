; ============================================================================================================
; The objects: a table of 32 records (vars.s has their fields), each a kind with a routine that runs every frame, and a frame of
; the art to show. Positions are screen pixels with 8 bits of fraction, speeds are 256ths of a pixel a frame.
; ============================================================================================================
SHIP_SPEED = 2                  ; pixels a frame (120 a second)
SHIP_X_MAX = 256 - 40 - 8
SHIP_Y_MIN = 24                 ; (the score line is above)
SHIP_Y_MAX = 190
BULLET_SPEED = $0600            ; 6 pixels a frame
BULLETS_MAX = 4
FIRE_DELAY = 7
BOMB_DELAY = 20
BOMB_GRAVITY = $000C            ; as the GS game's fall, per frame: a bomb from the ship's height takes about a second
BOMB_FALL_MAX = $0600
BOOM_FRAME_TIME = 3

; A new object of kind A in a free place (cleared); back with Y = its offset and carry clear, or carry set if the table is full.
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

; Every object runs its routine (which is given its offset in Y).
Objs_Update:
    a16
    i16
    ldy #0
@each:
    sty v_cur
    lda OBJ_BASE + O_TYPE,y
    beq @next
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
    lda OBJ_BASE + O_X,y
    sta t0
    lda OBJ_BASE + O_Y,y
    sta t1
    lda OBJ_BASE + O_FR,y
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

UpdateTable:
    word 0
    word Ship_Update & $FFFF
    word Bullet_Update & $FFFF
    word Bomb_Update & $FFFF
    word Boom_Update & $FFFF

; ---- the ship --------------------------------------------------------------------------------------------------------
Game_Init:
    a16
    i16
    lda #T_SHIP
    jsr Obj_New
    lda #24
    sta OBJ_BASE + O_X,y
    lda #90
    sta OBJ_BASE + O_Y,y
    rts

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
    ldy v_cur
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
@done:
    ldy v_cur
    rts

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
    jmp Bomb_Burst
@falling:
    rts

; The bomb at Y bursts on the ground: a blast where it is, and the bomb is gone.
Bomb_Burst:
    a16
    i16
    lda OBJ_BASE + O_X,y
    sta t6
    lda OBJ_BASE + O_Y,y
    sta t7
    jsr Obj_Free
    lda #T_BOOM
    jsr Obj_New
    bcs @none
    lda t6
    sec
    sbc #(SPR_BOOM_W - SPR_BOMB_W) / 2
    sta OBJ_BASE + O_X,y
    lda t7
    sec
    sbc #SPR_BOOM_H - SPR_BOMB_H - 2
    sta OBJ_BASE + O_Y,y
    lda #SPR_BOOM
    sta OBJ_BASE + O_FR,y
@none:
    rts

; A blast sits on the ground, so it goes back with the ground; it runs through its eight pictures and is gone.
Boom_Update:
    a16
    i16
    lda v_pace
    xba
    and #$00FF
    eor #$FFFF
    inc a
    sta OBJ_BASE + O_VX,y       ; minus the ground's speed (in 256ths: the pace is in 65536ths)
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
