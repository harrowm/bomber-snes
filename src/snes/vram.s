; ============================================================================================================
; Where everything is in the picture processor's memory. Video RAM is 32K words, addressed in words.
;
;   $0000-$1FFF  tiles of the ground (BG1, BG2): 4 bits a pixel, 16 words a tile, 512 tiles
;   $2000-$27FF  the text's tiles (BG3): 2 bits a pixel, 8 words a tile, the font from space (tile 0)
;   $3000-$37FF  BG1's tile map (64 x 32 tiles: the ground, which scrolls sideways through it)
;   $3800-$3BFF  BG2's tile map (the far hills)
;   $4000-$43FF  BG3's tile map (32 x 32: the text)
;   $6000-$7FFF  the sprites' tiles: 4 bits a pixel, 512 tiles, names starting at tile 0
;
; Colours (256 of them, 15 bits): 0 is the backdrop, set for every scan line by HDMA (the sky); 1-31 are the text's eight
; palettes of four (BG3: 2 bits a pixel); 64-127 the ground's palettes (BG1, BG2: 4 bits a pixel, 16 a palette); 128-255 the
; sprites' eight palettes of sixteen.
; ============================================================================================================
VRAM_BG1_TILES = $0000
VRAM_FONT = $2000
VRAM_BG1_MAP = $3000
VRAM_BG2_MAP = $3800
VRAM_TEXT_MAP = $4000
VRAM_SPRITES = $6000

OBSEL_VALUE = $63               ; sprites 16 x 16 and 32 x 32, their tiles at VRAM_SPRITES ($6000 = 3 * $2000)
