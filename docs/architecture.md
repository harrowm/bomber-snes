# How Bomber for the SNES fits together

## The frame

The main loop waits (`wai`) for the vertical-blank interrupt; the interrupt (`Nmi` → `Vblank_Send`) does only DMA and register
writes: the fade, the ground's palette and sky table, one new column of ground tiles, the scroll, the 544-byte sprite table, and
whichever of the text map and the logo's rows are dirty. Everything else is the main loop's work for the frame:

```
Pad_Read → Game_Tick (state: title / play / dying / over / name / fade) → Objs_Draw → Hud_Update
```

`Nmi` counts a frame as late (`v_late`) if the loop is still at work when the next one begins; the tests keep it at zero in busy scenes.

## Memory

| | |
|---|---|
| `$0000-$00FF` | direct page: the game's variables (`vars.s`), scratch `t0-t7` and `u0-u7` |
| `$0200` | sprite table shadow (544 bytes) |
| `$0500` | text map (32 × 32 words), sent whole or the first two rows |
| `$0D00` | the terrain's ring of 64 heights, and the column being built |
| `$1000` | the 40 objects (24 bytes each) |
| `$1400-$16FF` | logo map rows, the HDMA table that slides the text, the page's lines, the high scores |
| video RAM | `$0000` ground and logo tiles, `$2000` font, `$3000` ground map, `$3800` logo map, `$4000` text (64 wide), `$6000` sprites |
| cartridge | bank 0 code, bank 1 tables and pictures, bank 2 sprite sheet, bank 3 the sound driver's image |

## The ground

The surface is a ring of heights, one per 8-pixel column, made two ways: level shelves (where targets stand) and hills of slopes of
2, 4, 6 or 8 lines a column. A column's 28 tiles are cut from the heights at its two edges by a table made by the asset generator
(`ground.inc`), built in a buffer and sent by one DMA that steps down the map column. The scroll is `BG1HOFS` in 256ths of a pixel
accumulated in `v_wx/v_wxf`; an object that stands on the ground keeps its world x and has the scroll subtracted.

## The objects

Every thing is a 24-byte record (kind, position, speed, frame, timer, hit points, two private words). `KindTable` (frames, size,
points, flags, hit points) and `UpdateTable` (a routine a kind) are the whole of the behaviour table; bullets, bombs, blasts, the
guns' shells and the flak they leave, the blimp's floating points, and the attract pages' icons are all kinds. Collisions are
rectangle tests of a shot against every target that kind can hurt (`F_BULLET`, `F_BOMB`), and of the ship against what hurts
(`F_HURT`) and the ground's height under three points.

## The front end

`title.s`: the title is the same game world running with no ship; its pages are built by routines that put lines (centred, or an
icon, a name and a score) into the text map and the object table. The slide is a table of 28 entries of (8 lines, a scroll) that the
HDMA channel 3 sends to `BG3HOFS`; `Slide_Tick` recomputes the scroll of each row a frame. Fades set a target brightness and a job to
run when the screen is dark (`Tick_Fade`); the demonstration is the game with `Demo_Pilot` writing the pad.

## The sound

The 65816 sends two port writes per command; the SPC700 driver (`src/spc/driver.s`) polls them in its main loop and keeps time with
timer 0 (121 Hz). See the comments at the top of that file and `sound.s` for the protocol and the command set.
