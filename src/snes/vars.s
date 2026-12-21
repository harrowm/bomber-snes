; ============================================================================================================
; The program's variables: words in the direct page, which is the first page of work RAM (bank 0, $0000-$00FF, mirrored in
; bank $7E). The program's own tables (shadow sprite table, draw lists) follow in work RAM from $0200.
; The tests read these by name: `tests/common` takes the names and addresses from the lines below.
; ============================================================================================================
v_frame = $00                   ; frames counted by the vertical-blank interrupt
v_seed = $02                    ; the random number
v_pad = $04                     ; the buttons held (JOY1: the high byte is B Y Select Start Up Down Left Right, the low A X L R)
v_padnew = $06                  ; the buttons that went down since the last frame
v_padold = $08
v_state = $0A                   ; the game's state
v_nmi = $0C                     ; the screen needs its tables sent (set by the main loop, cleared by the interrupt)
v_bright = $0E                  ; the brightness the screen is fading to, 0 to 15
v_hdma = $12                    ; the HDMA channels that are on, as the HIGH byte of a word (the word goes to MDMAEN + HDMAEN)
v_dirty = $14                   ; what the interrupt must send: DIRTY_ bits
v_sky = $16                     ; the sky (0..7) the HDMA tables are to show
v_skyshown = $18                ; and the one they show
v_fade = $10                    ; and the brightness it is at
v_wx = $30                      ; the world's scroll position in pixels (the ground has moved this far)
v_wxf = $32                     ; and the fraction of a pixel, in 65536ths
v_pace = $34                    ; pixels a frame the ground moves, in 65536ths
v_hofs = $36                    ; BG1's horizontal scroll (wx mod 512), sent every frame
v_gen = $38                     ; the highest world column whose height is made
v_nextcol = $3A                 ; the next world column to put in the tile map
v_tdir = $3C                    ; the terrain's slope now, in lines a column (positive: the ground falls)
v_trun = $3E                    ; columns left in this stretch
v_seg = $40                     ; stretches of hill left before the next level shelf
v_hprev = $42                   ; which way the last hill sloped (+1 falling, -1 rising)
v_colpend = $44                 ; a column of the ground is waiting in COLBUF to be sent
v_colvram = $46                 ; and the video RAM address (in words) of its first tile
v_tlo = $48                     ; the highest and lowest line the ground may take
v_thi = $4A
t0 = $20                        ; scratch
t1 = $22
t2 = $24
t3 = $26
t4 = $28
t5 = $2A
t6 = $2C
t7 = $2E

; what the interrupt sends (v_dirty)
DIRTY_HUD = $0001               ; the first two rows of the text layer (the score line)
DIRTY_TEXT = $0002              ; all of the text layer

STACK_TOP = $1FFF               ; the stack grows down from the end of the first 8 KiB of work RAM
HEIGHTS = $0D00                 ; the ground's height (its surface's line) at every 8th pixel, 64 words in a ring by world column
COLBUF = $0D80                  ; the column of tiles being sent to the map: 28 words
TEXT_MAP = $0500                ; the text layer's tile map, 32 x 32 words, as the program builds it
OAM_SHADOW = $0200              ; the sprite table as the program builds it (544 bytes), sent by DMA every frame

; the buttons (JOY1 as a word: the first byte read is the high one)
PAD_B = $8000
PAD_Y = $4000
PAD_SELECT = $2000
PAD_START = $1000
PAD_UP = $0800
PAD_DOWN = $0400
PAD_LEFT = $0200
PAD_RIGHT = $0100
PAD_A = $0080
PAD_X = $0040
PAD_L = $0020
PAD_R = $0010
v_gpal = $4C                    ; the sky whose ground palette is in colour memory now
