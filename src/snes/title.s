; ============================================================================================================
; The front end: the title with its scrolling mountains and five attract pages whose lines slide in from the right, the
; demonstration played by a pilot, the high scores and the entry of a name, the pause and the fades between screens.
;
; The sliding is done by the picture processor: BG3 (the text) is 64 tiles wide with only the left half used, and an HDMA table
; gives every row of text its own horizontal scroll. A page is written into the text map once, at its place; a line then comes
; in by its scroll going from 256 pixels (the empty right half is shown) down to 0. No text is rewritten while it moves.
; ============================================================================================================
PAGES = 5
PAGE_FRAMES = 450               ; 7.5 seconds a page
SLIDE_SPEED = 6                 ; pixels a frame
SLIDE_STAGGER = 8               ; frames between the lines starting
DEMO_AFTER = 2250               ; the whole round of pages (37.5 s), then the demonstration
DEMO_FRAMES = 1800              ; and it lasts 30 seconds at most
DEMO_HIGH = 56                  ; the demonstration's pilot keeps the ship in a band of the sky, with room to dodge up and down
DEMO_LOW = 80
TITLE_PACE = 96                 ; the mountains of the title go by at 0.4 of the game's pace
NAME_REPEAT = 15                ; frames before up and down repeat
PAGE_ROW = 8                    ; the first row of text below the logo

; ---- the title ------------------------------------------------------------------------------------------------------------
; The title screen, from a fade: the mountains going by with targets on them, the logo and the first page.
Title_Enter:
    a16
    i16
    jsr Objs_Clear
    jsr Text_Clear
    jsr Hud_Labels_Title
    jsr Logo_Show
    stz v_level
    jsr Level_Set
    lda #TITLE_PACE
    sta v_pace
    lda #TITLE_TOP
    sta v_tlo                   ; low hills from now on: the pages' icons are above them
    lda #SND_TITLE
    jsr Sound_Start
    stz v_alive                 ; no ship: nothing on the ground takes aim
    stz v_demo
    stz v_pause
    stz v_hudfull
    stz v_idlet
    stz v_page
    lda v_hi_lo
    ora v_hi_hi
    bne @have
    jsr Hs_Top
@have:
    lda #1
    sta v_hud
    jsr Page_Build
    lda #ST_TITLE
    sta v_state
    rts

Tick_Title:
    a16
    i16
    jsr Ground_Scroll
    jsr Objs_Update
    jsr Slide_Tick
    inc v_pt
    inc v_idlet
    lda v_padnew
    and #PAD_START | PAD_B | PAD_A | PAD_Y
    beq @idle
    fade_to Game_New
    rts
@idle:
    lda v_idlet
    cmp #DEMO_AFTER
    bcc @page
    fade_to Demo_Start
    rts
@page:
    lda v_pt
    cmp #PAGE_FRAMES
    bcc @done
    fade_to Page_Next
@done:
    rts

; The next page (called when the screen has faded out).
Page_Next:
    a16
    i16
    lda v_page
    inc a
    cmp #PAGES
    bcc @set
    lda #0
@set:
    sta v_page
    jsr Page_Build
    lda #ST_TITLE
    sta v_state
    rts

; The screen is fading out: the world goes on, and when it is dark the job is done and the screen comes back.
Tick_Fade:
    a16
    i16
    jsr Ground_Scroll
    jsr Objs_Update
    lda v_fade
    bne @wait
    ldx #0
    jsr (v_fadejob,x)
    lda #15
    sta v_bright
@wait:
    rts

; ---- the pages --------------------------------------------------------------------------------------------------------------
Page_Build:
    a16
    i16
    ; the rows of the page are blank, and no icon is left
    ldx #PAGE_ROW * 64
@blank:
    stz TEXT_MAP,x
    inx
    inx
    cpx #2048
    bcc @blank
    ldy #0
@icons:
    lda OBJ_BASE + O_TYPE,y
    cmp #T_ICON
    bne @not
    lda #T_NONE
    sta OBJ_BASE + O_TYPE,y
@not:
    tya
    clc
    adc #OBJ_SIZE
    tay
    cpy #OBJ_COUNT * OBJ_SIZE
    bcc @icons
    stz v_nlines
    stz v_pt
    jsr Slide_Reset
    lda v_dirty
    ora #DIRTY_TEXT
    sta v_dirty
    lda v_page
    asl a
    tax
    jsr (PageTable,x)
    rts

PageTable:
    word Page_Controls & $FFFF
    word Page_Ground & $FFFF
    word Page_Air & $FFFF
    word Page_Scores & $FFFF
    word Page_Credits & $FFFF

Page_Controls:
    a16
    i16
    line_c PAGE_ROW + 1,TxtControls
    line_c PAGE_ROW + 4,TxtKeyMove
    line_c PAGE_ROW + 6,TxtKeyFire
    line_c PAGE_ROW + 8,TxtKeyBomb
    line_c PAGE_ROW + 10,TxtKeyStart
    line_c 24,TxtPress
    rts

Page_Ground:
    a16
    i16
    line_c PAGE_ROW,TxtGround
    line_i PAGE_ROW + 3,SPR_TANK,SPR_TANK_W,SPR_TANK_H,TxtTank,TxtPtsTank
    line_i PAGE_ROW + 6,SPR_FUEL,SPR_FUEL_W,SPR_FUEL_H,TxtFuel,TxtPtsFuel
    line_i PAGE_ROW + 9,SPR_ROCKET_GROUND,SPR_ROCKET_GROUND_W,SPR_ROCKET_GROUND_H,TxtRocket,TxtPtsRocket
    line_i PAGE_ROW + 12,SPR_DOME,SPR_DOME_W,SPR_DOME_H,TxtDome,TxtPtsDome
    line_c 24,TxtPress
    rts

Page_Air:
    a16
    i16
    line_c PAGE_ROW,TxtAir
    line_i PAGE_ROW + 3,SPR_BLIMP,SPR_BLIMP_W,SPR_BLIMP_H,TxtBlimp,TxtPtsBlimp
    line_i PAGE_ROW + 6,SPR_FIGHTER1,SPR_FIGHTER1_W,SPR_FIGHTER1_H,TxtFighter,TxtPtsFighter
    line_i PAGE_ROW + 9,SPR_FIGHTER2,SPR_FIGHTER2_W,SPR_FIGHTER2_H,TxtJet,TxtPtsJet
    line_c 24,TxtPress
    rts

Page_Credits:
    a16
    i16
    line_c PAGE_ROW + 3,TxtCredit1
    line_c PAGE_ROW + 6,TxtCredit2
    line_c 24,TxtPress
    rts

; The five best, one to a line: place, letters, score.
Page_Scores:
    a16
    i16
    line_c PAGE_ROW,TxtBest
    ldx #0
@row:
    stx u5                      ; the table's byte offset
    jsr Hs_Row
    ldx u5
    txa
    clc
    adc #HS_ENTRY
    tax
    cpx #HS_BYTES
    bcc @row
    line_c 24,TxtPress
    rts

; One high score line for the entry at X, on the next line of the page: the line's number is the entry's number.
Hs_Row:
    a16
    i16
    stx u5
    ; the line number = entry number = X / 10, found by counting
    ldy #0
    txa
@div:
    cmp #HS_ENTRY
    bcc @got
    sbc #HS_ENTRY
    iny
    bra @div
@got:
    sty u6                      ; entry number
    tya
    asl a
    clc
    adc #PAGE_ROW + 3           ; its row: two rows a line
    sta u0
    asl a
    asl a
    asl a
    asl a
    asl a
    clc
    adc #9                      ; column 9 of the row
    asl a
    clc
    adc #TEXT_MAP
    tay                         ; the cell
    lda u6
    inc a
    clc
    adc #HUD_TILE_0
    ora #$2000
    sta.w 0,y                   ; the place
    iny
    iny
    iny
    iny                         ; (a column between)
    ldx u5
    lda HISCORE + 4,x
    sec
    sbc #FONT_FIRST
    ora #$2000
    sta.w 0,y
    lda HISCORE + 6,x
    sec
    sbc #FONT_FIRST
    ora #$2000
    sta.w 2,y
    lda HISCORE + 8,x
    sec
    sbc #FONT_FIRST
    ora #$2000
    sta.w 4,y
    tya
    clc
    adc #10                     ; two columns, and the score's eight digits
    tay
    ; the digits through Hud_Digits, which wants the map offset in X
    tya
    sec
    sbc #TEXT_MAP
    sta u7                      ; the offset of the first digit
    lda #$2000
    sta t1
    ldy u5
    lda HISCORE + 2,y
    ldx u7
    jsr Hud_Digits
    ldy u5
    lda HISCORE,y
    jsr Hud_Digits              ; (X went on to the next cell)
    lda u0
    jmp Line_Add

; ---- lines ----------------------------------------------------------------------------------------------------------------
; A centred line: row A, the string at X.
Line_C:
    a16
    i16
    sta u0
    stx u5
    ldy #0
@len:
    lda.w 0,x
    and #$00FF
    beq @got
    inx
    iny
    bra @len
@got:
    sty u6
    lda #32
    sec
    sbc u6
    lsr a                       ; the column that centres it
    sta u6
    lda u0
    asl a
    asl a
    asl a
    asl a
    asl a
    clc
    adc u6
    asl a
    clc
    adc #TEXT_MAP
    sta t0
    lda #$2000
    sta t1
    ldx u5
    jsr Text_String
    lda u0
    jmp Line_Add

; An icon line (u0 = row, u1 = frame, u2 = icon x, u3 = icon y, u4 = points string), the name's string at X.
Line_I:
    a16
    i16
    stx u5
    lda #T_ICON
    jsr Obj_New
    bcs @noicon
    lda u2
    sta OBJ_BASE + O_A,y
    lda u3
    sta OBJ_BASE + O_Y,y
    lda u1
    sta OBJ_BASE + O_FR,y
    lda v_nlines
    sta OBJ_BASE + O_B,y
    lda #256
    sta OBJ_BASE + O_X,y        ; (off the screen: Slide_Tick puts it where it belongs)
@noicon:
    lda u0
    asl a
    asl a
    asl a
    asl a
    asl a
    clc
    adc #9
    asl a
    clc
    adc #TEXT_MAP
    sta t0
    lda #$2000
    sta t1
    ldx u5
    jsr Text_String             ; the name at column 9
    ldx u4
    ldy #0
@len:
    lda.w 0,x
    and #$00FF
    beq @got
    inx
    iny
    bra @len
@got:
    sty u6
    lda #27
    sec
    sbc u6
    sta u6                      ; the points end at column 26
    lda u0
    asl a
    asl a
    asl a
    asl a
    asl a
    clc
    adc u6
    asl a
    clc
    adc #TEXT_MAP
    sta t0
    ldx u4
    jsr Text_String
    lda u0
    ; (on into Line_Add)

; Remember the row of the line just made: the page has up to eight, each slides in on its own.
Line_Add:
    a16
    i16
    pha
    lda v_nlines
    asl a
    tax
    pla
    sta LINE_ROW,x
    inc v_nlines
    rts

; ---- the slide --------------------------------------------------------------------------------------------------------------
; The table: for each of the 28 rows of text, 8 lines with a scroll of 0.
Slide_Reset:
    a16
    i16
    ldx #0
@row:
    lda #8
    sta HSLIDE,x                ; the count (and the scroll's low byte, 0)
    stz HSLIDE + 1,x            ; the scroll
    inx
    inx
    inx
    cpx #28 * 3
    bcc @row
    stz HSLIDE_END              ; the end of the table
    rts

; Every line a step: where it is, and so the scroll of its row and the place of its icon.
Slide_Tick:
    a16
    i16
    ldx #0
@line:
    txa
    lsr a
    cmp v_nlines
    bcs @icons
    asl a
    asl a
    asl a                       ; 8 frames for each line before it
    sta u6
    lda v_pt
    sec
    sbc u6
    bcs @moving
    lda #256                    ; not yet
    bra @store
@moving:
    sta u7
    asl a
    clc
    adc u7                      ; x 3
    asl a                       ; x 6: the pixels it has come
    sta u7
    lda #256
    sec
    sbc u7
    bcs @store
    lda #0                      ; it is in its place
@store:
    sta LINE_S,x
    sta u7
    lda LINE_ROW,x
    sta u6
    asl a
    clc
    adc u6                      ; the row's entry in the table: 3 bytes a row
    tay
    lda #0
    sec
    sbc u7
    and #$03FF
    sta HSLIDE + 1,y
    inx
    inx
    bra @line
@icons:
    ldy #0
@icon:
    lda OBJ_BASE + O_TYPE,y
    cmp #T_ICON
    bne @next
    lda OBJ_BASE + O_B,y
    asl a
    tax
    lda LINE_S,x
    clc
    adc OBJ_BASE + O_A,y
    sta OBJ_BASE + O_X,y
@next:
    tya
    clc
    adc #OBJ_SIZE
    tay
    cpy #OBJ_COUNT * OBJ_SIZE
    bcc @icon
    rts

; ---- the logo -----------------------------------------------------------------------------------------------------------------
Logo_Show:
    a16
    i16
    ldx #0
@clear:
    stz LOGO_SHADOW,x
    inx
    inx
    cpx #256
    bcc @clear
    ldx #0                      ; into LogoMap
    ldy #14                     ; and the shadow: row 0, column 7
@row:
    lda #LOGO_W
    sta u0
@word:
    lda LogoMap,x
    sta LOGO_SHADOW,y
    inx
    inx
    iny
    iny
    dec u0
    bne @word
    tya
    clc
    adc #64 - LOGO_W * 2        ; the next row
    tay
    cpx #LOGO_W * LOGO_H * 2
    bcc @row
    lda v_dirty
    ora #DIRTY_LOGO
    sta v_dirty
    rts

Logo_Hide:
    a16
    i16
    ldx #0
@clear:
    stz LOGO_SHADOW,x
    inx
    inx
    cpx #256
    bcc @clear
    lda v_dirty
    ora #DIRTY_LOGO
    sta v_dirty
    rts

; ---- the demonstration -----------------------------------------------------------------------------------------------------------
Demo_Start:
    a16
    i16
    jsr Game_New
    lda #1
    sta v_demo
    lda #3
    sta v_lives                 ; three ships: it is a show, and the first is lost to the odd flak burst
    stz v_demot
    stz v_pdir
    stz v_ptime
    text 14,3,0,TxtDemo
    lda #1
    sta v_hud
    rts

; The pilot (called each frame of the demonstration, before the ship reads the pad). Carry set if the demonstration is over.
; It holds a course (straight on, up or down) for a second or two at a time, as a person would, and turns early only to keep off the
; ceiling or the hills ahead; it fires all the time and drops a bomb now and again.
Demo_Pilot:
    a16
    i16
    lda v_pad
    and #$FFF0
    beq @free
    fade_to Title_Enter         ; a button: back to the title
    sec
    rts
@free:
    inc v_demot
    lda v_demot
    cmp #DEMO_FRAMES
    bcc @fly
    fade_to Title_Enter
    sec
    rts
@fly:
    ; the highest ground in the next 96 pixels ahead of the ship's nose
    lda #$FFFF
    sta u6                      ; (the lowest line number so far: 0 is the top)
    lda #0
    sta u7
@look:
    lda SHIP_X
    clc
    adc v_wx
    clc
    adc u7
    jsr Ground_Height
    cmp u6
    bcs @not_higher
    sta u6
@not_higher:
    lda u7
    clc
    adc #16
    sta u7
    cmp #96
    bcc @look
    ; every second or two a new height to fly to, somewhere in the middle of the sky where there is room to dodge, and then
    ; the ship holds it (one change of direction at most each time, and none while it is there)
    dec v_ptime
    bpl @have_target
    jsr Rand
    lda v_seed
    and #$001F
    clc
    adc #DEMO_HIGH
    sta v_ptgt
    jsr Rand
    lda v_seed
    and #$003F
    clc
    adc #70
    sta v_ptime                 ; 70 to 133 frames
@have_target:
    jsr Demo_Hunt               ; an aircraft ahead: line the gun up with it
    beq @no_prey
    sta v_ptgt
@no_prey:
    lda u6
    sec
    sbc #48                     ; (the ship's top, 32 lines above the ground ahead at the lowest)
    cmp v_ptgt
    bpl @target_ok
    sta v_ptgt                  ; over a hill: higher
@target_ok:
    lda SHIP_Y
    sec
    sbc v_ptgt
    sta u7
    stz v_pdir
    cmp #3
    bmi @not_below
    lda #1
    sta v_pdir                  ; below the height: up
    bra @steer
@not_below:
    cmp #-2
    bpl @steer
    lda #-1
    sta v_pdir                  ; above it: down
@steer:
    lda v_dodge
    beq @look_out
    dec v_dodge
    lda v_ddir
    sta v_pdir                  ; a dodge, once begun, is flown for a few frames (no thrashing up and down)
    bra @no_threat
@look_out:
    jsr Demo_Dodge              ; anything that would hit the ship: out of its way, over what the course was
    beq @no_threat
    sta v_pdir
    sta v_ddir
    lda #8
    sta v_dodge
@no_threat:
    jsr Demo_Scan               ; the buttons for what is ahead: the gun for aircraft in line, a bomb for ground targets near
    ldx v_pdir
    beq @set
    bmi @down
    ora #PAD_UP
    bra @set
@down:
    ora #PAD_DOWN
@set:
    sta v_pad
    clc
    rts
@courses:
    word 0, 0, 1, -1

; Is anything that kills the ship on its way into it? A = 0 if not, else 1 (go up) or -1 (go down): away from the middle of the
; nearest such thing, the other way if that is the ceiling or the ground (u6 = the highest ground line ahead, u7 = the ship's
; bottom, from the pilot).
Demo_Dodge:
    a16
    i16
    lda #$7FFF
    sta u0                      ; how far ahead the nearest threat is
    stz u1                      ; and which way to go for it
    ldy #OBJ_SIZE
@obj:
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
    ; across: from just behind the ship's tail to 70 pixels past its nose
    lda OBJ_BASE + O_X,y
    sec
    sbc SHIP_X
    sta u2
    cmp #70 + SPR_SHIP_W
    bpl @next
    clc
    adc KindTable + 4,x         ; its right edge, relative to the ship
    cmp #-4
    bmi @next
    ; down: its top against the ship's bottom (and 24 lines of room: the aircraft weave), its bottom against the ship's top
    lda OBJ_BASE + O_Y,y
    sec
    sbc SHIP_Y
    cmp #SPR_SHIP_H + 24
    bpl @next
    clc
    adc KindTable + 6,x
    cmp #-24
    bmi @next
    lda u2
    cmp u0
    bpl @next                   ; (there is a nearer one)
    sta u0
    ; which side of the ship's middle is its middle?
    lda KindTable + 6,x
    lsr a
    clc
    adc OBJ_BASE + O_Y,y
    sec
    sbc SHIP_Y
    sec
    sbc #SPR_SHIP_H / 2
    bmi @above                  ; it is above the ship's middle: down
    lda SHIP_Y                  ; below: up, unless the ship is at the ceiling
    cmp #PLAY_TOP + 14
    bcc @go_down
@go_up:
    lda #1
    sta u1
    bra @next
@above:
    lda u7
    clc
    adc #14
    cmp u6
    bpl @go_up                  ; no room to go down
@go_down:
    lda #-1
    sta u1
@next:
    tya
    clc
    adc #OBJ_SIZE
    tay
    cpy #OBJ_COUNT * OBJ_SIZE
    bcs @done
    jmp @obj
@done:
    lda u1
    rts

; The nearest aircraft (anything a bullet kills that is not on the ground) 40 to 220 pixels ahead: A = the line for the ship's top that
; puts the gun in line with it, or 0 if there is none.
Demo_Hunt:
    a16
    i16
    lda #$7FFF
    sta u0
    stz u1
    ldy #OBJ_SIZE
@obj:
    lda OBJ_BASE + O_TYPE,y
    beq @next
    asl a
    asl a
    asl a
    asl a
    tax
    lda KindTable + 10,x
    and #F_BULLET | F_GROUND
    cmp #F_BULLET
    bne @next                   ; (a bullet kills it and it flies)
    lda OBJ_BASE + O_X,y
    sec
    sbc SHIP_X
    cmp #40
    bmi @next
    cmp #220
    bpl @next
    cmp u0
    bpl @next
    sta u0
    lda KindTable + 6,x
    lsr a
    clc
    adc OBJ_BASE + O_Y,y
    sec
    sbc #SPR_SHIP_H / 2
    cmp #DEMO_HIGH - 12
    bpl @fine
    lda #DEMO_HIGH - 12
@fine:
    sta u1
@next:
    tya
    clc
    adc #OBJ_SIZE
    tay
    cpy #OBJ_COUNT * OBJ_SIZE
    bcc @obj
    lda u1
    rts

; What the pilot of the demonstration has in front of it: A = PAD_B if anything a bullet can kill is ahead and in line with the
; gun (within the height of the target and a little over), PAD_A if a ground target is a bomb's flight ahead.
Demo_Scan:
    a16
    i16
    stz u5
    ldy #OBJ_SIZE               ; (object 0 is the ship)
@obj:
    lda OBJ_BASE + O_TYPE,y
    beq @next
    asl a
    asl a
    asl a
    asl a
    tax
    lda OBJ_BASE + O_X,y
    sec
    sbc SHIP_X
    cmp #16
    bmi @next                   ; level with the ship or behind it
    cmp #210
    bpl @next                   ; not yet in range
    sta u6                      ; how far ahead
    lda KindTable + 10,x
    sta u4                      ; its flags
    and #F_GROUND
    beq @air
    lda u6
    cmp #28
    bmi @air
    cmp #100
    bpl @air
    lda u5
    ora #PAD_A                  ; a bomb: it falls as it flies, so on what is 28 to 100 pixels on
    sta u5
@air:
    lda u4
    and #F_BULLET
    beq @next
    lda KindTable + 6,x
    lsr a
    sta u3                      ; half its height
    clc
    adc OBJ_BASE + O_Y,y        ; its centre line
    sec
    sbc SHIP_Y
    sec
    sbc #SPR_SHIP_H / 2         ; above (negative) or below the ship's centre line
    bpl @abs
    eor #$FFFF
    inc a
@abs:
    sta u2
    lda u3
    clc
    adc #6
    cmp u2
    bmi @next                   ; the shot would pass over or under it
    lda u5
    ora #PAD_B
    sta u5
@next:
    tya
    clc
    adc #OBJ_SIZE
    tay
    cpy #OBJ_COUNT * OBJ_SIZE
    bcc @obj
    lda u5
    rts

; ---- the pause ---------------------------------------------------------------------------------------------------------------------
Pause_Toggle:
    a16
    i16
    lda v_pause
    eor #1
    sta v_pause
    beq @off
    text 13,13,0,TxtPaused
    rts
@off:
    text 13,13,0,TxtBlank6
    rts

; ---- entering a name -------------------------------------------------------------------------------------------------------------------
Name_Enter:
    a16
    i16
    jsr Objs_Clear
    jsr Text_Clear
    jsr Hud_Labels_Title
    jsr Logo_Hide
    jsr Slide_Reset
    stz v_hudfull
    lda #1
    sta v_hud
    lda #'A'
    sta NAMEBUF
    sta NAMEBUF + 2
    sta NAMEBUF + 4
    stz v_npos
    stz v_nrep
    text 9,9,0,TxtNewBest
    text 6,12,0,TxtInitials
    jsr Name_Draw
    lda #ST_NAME
    sta v_state
    rts

Name_Draw:
    a16
    i16
    ldx #0
    ldy #0
@letter:
    lda NAMEBUF,x
    sec
    sbc #FONT_FIRST
    ora #$2000
    sta TEXT_MAP + (16 * 32 + 14) * 2,y
    lda #('-' - FONT_FIRST) | $2000
    cpx v_npos
    bne @mark
    lda #('^' - FONT_FIRST) | $2000
@mark:
    sta TEXT_MAP + (17 * 32 + 14) * 2,y
    inx
    inx
    iny
    iny
    cpx #6
    bcc @letter
    lda v_dirty
    ora #DIRTY_TEXT
    sta v_dirty
    rts

Tick_Name:
    a16
    i16
    jsr Ground_Scroll
    jsr Objs_Update
    lda v_pad
    and #PAD_UP | PAD_DOWN
    bne @held
    stz v_nrep
    bra @buttons
@held:
    inc v_nrep
    lda v_padnew
    and #PAD_UP | PAD_DOWN
    bne @step
    lda v_nrep
    cmp #NAME_REPEAT
    bcc @buttons
    and #3
    bne @buttons
@step:
    lda v_npos
    tax
    lda v_pad
    and #PAD_UP
    beq @down
    lda NAMEBUF,x
    inc a
    cmp #'Z' + 1
    bcc @put
    lda #'A'
    bra @put
@down:
    lda NAMEBUF,x
    dec a
    cmp #'A'
    bcs @put
    lda #'Z'
@put:
    sta NAMEBUF,x
    jsr Name_Draw
@buttons:
    lda v_padnew
    and #PAD_B | PAD_A | PAD_START
    beq @done
    lda v_npos
    inc a
    inc a
    sta v_npos
    cmp #6
    bcc @next
    ldx v_rank
    jsr Hs_Insert
    lda #1
    sta v_hud
    fade_to Title_Enter
    rts
@next:
    stz v_nrep
    jsr Name_Draw
@done:
    rts

; ---- strings ---------------------------------------------------------------------------------------------------------------------------------
TxtControls:
    byte "CONTROLS", 0
TxtKeyMove:
    byte "D-PAD   MOVE THE SHIP", 0
TxtKeyFire:
    byte "B       FIRE         ", 0
TxtKeyBomb:
    byte "A       DROP A BOMB  ", 0
TxtKeyStart:
    byte "START   PAUSE        ", 0
TxtPress:
    byte "PRESS START", 0
TxtGround:
    byte "GROUND TARGETS", 0
TxtAir:
    byte "AIR TARGETS", 0
TxtTank:
    byte "TANK", 0
TxtFuel:
    byte "FUEL", 0
TxtRocket:
    byte "ROCKET", 0
TxtDome:
    byte "ACK ACK", 0
TxtBlimp:
    byte "BLIMP", 0
TxtFighter:
    byte "FIGHTER", 0
TxtJet:
    byte "JET", 0
TxtPtsTank:
    byte "25", 0
TxtPtsFuel:
    byte "50", 0
TxtPtsRocket:
    byte "75", 0
TxtPtsDome:
    byte "100", 0
TxtPtsBlimp:
    byte "300", 0
TxtPtsFighter:
    byte "100", 0
TxtPtsJet:
    byte "125", 0
TxtBest:
    byte "HIGH SCORES", 0
TxtCredit1:
    byte "BOMBER FOR THE SNES", 0
TxtCredit2:
    byte "MALCOLM HARROW 2026", 0
TxtDemo:
    byte "DEMO", 0
TxtPaused:
    byte "PAUSED", 0
TxtBlank6:
    byte "      ", 0
TxtNewBest:
    byte "NEW HIGH SCORE", 0
TxtInitials:
    byte "ENTER YOUR INITIALS", 0

Hud_Labels_Title:
    a16
    i16
    text 1,SCORE_ROW,0,TxtScore
    text 18,SCORE_ROW,0,TxtHi
    rts
