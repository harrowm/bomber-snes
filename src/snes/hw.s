; ============================================================================================================
; The Super Nintendo's registers, by name. Every one of them is a byte, and this program only writes words: a 16-bit store
; to a register is two bus writes, to it and to the address after it. So the program treats the registers as PAIRS, and a
; pair is written by one `sta`. The pairs this program uses (the low register first) and what each does:
;
;   $2100 INIDISP + $2101 OBSEL        screen on and brightness; sprite size and where the sprite tiles are
;   $2102 OAMADDL + $2103 OAMADDH      the sprite table's address (and the priority-rotation bit)
;   $2105 BGMODE  + $2106 MOSAIC       the screen mode; the mosaic
;   $2107 BG1SC   + $2108 BG2SC        where the tile maps are (two at a time)
;   $2109 BG3SC   + $210A BG4SC
;   $210B BG12NBA + $210C BG34NBA      where the tiles (characters) are
;   $2115 VMAIN   + $2116 VMADDL       the VRAM's step (the high byte is overwritten at once by the address pair)
;   $2116 VMADDL  + $2117 VMADDH       the VRAM address, a word
;   $2120 (unused) + $2121 CGADD      the colour number to write next, in the high byte. (Never CGADD + CGDATA: a byte to CGDATA
;                                      is half a colour, and would shift every colour DMA writes after it)
;   $2123 W12SEL  + $2124 W34SEL       window masks
;   $2125 WOBJSEL + $2126 WH0          ...
;   $212C TM      + $212D TS           which layers are on the main screen and the sub screen
;   $212E TMW     + $212F TSW
;   $2130 CGWSEL  + $2131 CGADSUB      colour math
;   $2132 COLDATA + $2133 SETINI       fixed colour; interlace, overscan
;   $4200 NMITIMEN + $4201 WRIO
;   $420B MDMAEN  + $420C HDMAEN       start DMA channels; enable HDMA channels (both at once)
;
; What cannot be written a byte at a time is written by DMA: the sprite table ($2104), the colours ($2122, which wants
; two writes per colour), the tile data ($2118/9), and the scroll registers ($210D-$2114, which want two writes each in
; the right order). A DMA unit can be set to write a register twice, or a pair, and takes its bytes from memory.
; ============================================================================================================

; ---- the picture processor ----------------------------------------------------------------------------
INIDISP = $2100
OBSEL = $2101
OAMADDL = $2102
OAMADDH = $2103
OAMDATA = $2104
BGMODE = $2105
MOSAIC = $2106
BG1SC = $2107
BG2SC = $2108
BG3SC = $2109
BG4SC = $210A
BG12NBA = $210B
BG34NBA = $210C
BG1HOFS = $210D
BG1VOFS = $210E
BG2HOFS = $210F
BG2VOFS = $2110
BG3HOFS = $2111
BG3VOFS = $2112
BG4HOFS = $2113
BG4VOFS = $2114
VMAIN = $2115
VMADDL = $2116
VMADDH = $2117
VMDATAL = $2118
VMDATAH = $2119
M7SEL = $211A
CGADD_PAIR = $2120              ; (the register before CGADD, which does nothing: write a word here, the colour number in its high byte)
CGADD = $2121
CGDATA = $2122
W12SEL = $2123
W34SEL = $2124
WOBJSEL = $2125
WH0 = $2126
WH1 = $2127
WH2 = $2128
WH3 = $2129
WBGLOG = $212A
WOBJLOG = $212B
TM = $212C
TS = $212D
TMW = $212E
TSW = $212F
CGWSEL = $2130
CGADSUB = $2131
COLDATA = $2132
SETINI = $2133

; ---- the sound processor's four ports and the work RAM port ---------------------------------------------
APUIO0 = $2140
APUIO1 = $2141
APUIO2 = $2142
APUIO3 = $2143
WMDATA = $2180
WMADDL = $2181
WMADDM = $2182
WMADDH = $2183

; ---- the CPU's own ---------------------------------------------------------------------------------------
NMITIMEN = $4200
WRIO = $4201
WRMPYA = $4202
WRMPYB = $4203
WRDIVL = $4204
WRDIVH = $4205
WRDIVB = $4206
HTIMEL = $4207
HTIMEH = $4208
VTIMEL = $4209
VTIMEH = $420A
MDMAEN = $420B
HDMAEN = $420C
MEMSEL = $420D
RDNMI = $4210
TIMEUP = $4211
HVBJOY = $4212
RDIO = $4213
RDDIVL = $4214
RDDIVH = $4215
RDMPYL = $4216
RDMPYH = $4217
JOY1L = $4218
JOY1H = $4219
JOY2L = $421A
JOY2H = $421B

; ---- the DMA channels: channel n is at $4300 + $10 * n --------------------------------------------------
DMAP = $4300                    ; mode (the low byte); the B-bus register is the next byte, BBAD
BBAD = $4301
A1T = $4302                     ; the A-bus address, a word, and its bank in A1B at $4304
A1B = $4304
DAS = $4305                     ; the length, a word (for HDMA, the indirect table's address)
DASB = $4307
A2A = $4308
NTRL = $430A

; DMA modes (the low bits of DMAP): how the B-bus register is written
DMA_1REG = $00                  ; one byte to one register (the sprite table)
DMA_2REG = $01                  ; two bytes to a pair (VRAM data)
DMA_2WR = $02                   ; two bytes to the same register (colours, scroll registers)
DMA_PAIRS = $03                 ; four bytes: register, register, register+1, register+1
DMA_TO_PPU = $00                ; direction: memory to the picture processor
DMA_FIXED = $08                 ; the A-bus address does not move (to fill)
