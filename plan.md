# Bomber for the SNES: plan

A Super Nintendo version of Bomber (the Apple IIgs game in `~/bomber`, https://github.com/harrowm/bomber): a Scramble-style
shoot-'em-up in native, **16-bit-only 65C816 assembler** in the dialect of `~/as65c816`, with the audio driver in SPC700
assembler from the same assembler, run and tested headless in `~/snes-rs`. It is also a showcase of those two tools, as the
GS game is a showcase of the assembler and `apple2gs-rs`.

Owner's instructions that stand (from the GS project): commit locally at the end of each phase, after testing, and **never
push, tag or release** until the owner has reviewed and says so. Problems found in `as65c816`, `snes-rs` or `m65c816` go in
GitHub issues on their repos (generic wording, no personal details; the owner has said to file them freely). Keep the owner
posted about every five minutes while working a long stretch.

## 1. What carries over, what is new

`~/bomber` is 6,160 lines of assembler in `src/gs/`. By file:

| GS file | Lines | For the SNES |
|---|---|---|
| `world/objects.s` (kinds, updates, hits, flak, blimps, points) | 1,221 | **copy, then adapt**: the rules stay; coordinates, the draw calls and the ground height lookup change |
| `world/level.s`, `rng.s`, `score.s`, `sfx.s` (tables) | ~260 | **copy** nearly as is (`sfx.s` becomes the SPC700 command table) |
| `world/flow.s` (states, spawning, scrolling, terrain steps) | 723 | **adapt**: the state machine and spawning stay; terrain and scroll are rewritten for tiles |
| `world/screens.s` (title pages, demo pilot, scores, name entry) | 1,008 | **adapt**: page tables, centring and the pilot stay; every draw call changes (text is tiles now) |
| `input.s` | 174 | **rewrite**: the joypad's auto-read replaces the keyboard; far shorter |
| `video.s` (framebuffer sprites, erase/restore, beam chase, terrain painter, text, fades) | 1,422 | **rewrite**: OAM, tilemaps, DMA, HDMA. Much of it (the flicker machinery) disappears |
| `sound.s` (Ensoniq driver) | 704 | **rewrite** as an SPC700 driver plus a 65C816 side that sends commands |
| `system.s`, `game.s`, `fps.s` | ~400 | **rewrite**: power-on, NMI, main loop; no GS/OS, no Esc quit |
| `tools/sprite_art.py`, `gen_music.py`, `png.py`, `gen_assets.py` | | **copy**; `gen_assets.py` gets new exporters (4bpp planar tiles, OAM tables, BRR) |
| `tests/` | | harness rewritten for `snes-rs`; the rules, terrain, front-end and sound tests are **ported** (they read the game's variables by label, so most of the bodies survive) |

Expect roughly a quarter of the code to arrive unchanged, a third to be adapted, and the rest to be new. The new part is
mostly picture and sound, and the picture side is simpler than on the GS (hardware sprites, hardware scroll).

## 2. The machine, and how the game maps onto it

| Thing | GS | SNES |
|---|---|---|
| Screen | 320 x 200, one byte = 2 pixels, drawn by the CPU | 256 x 224 (NTSC; PAL is not supported by `snes-rs`), tiles and sprites drawn by the PPU |
| Sky gradient | a palette per scan line, dithered, set by the CPU | **HDMA** writes backdrop colour 0 every scan line: 8 skies, one table each, no CPU cost |
| Ground | a table of heights repainted at the edge | **BG1 tilemap** (Mode 1, 4bpp), scrolled by a register; a column of tiles is streamed into the map as it comes into view |
| Text, score line | blitted glyphs | **BG3** (2bpp, on top); the score line is a strip of tilemap writes; the sliding attract lines move by BG3 scroll |
| Sprites | mask and ink words, erased and redrawn, beam-chased | **OAM**: 128 entries in a shadow table in WRAM, copied by DMA in vblank. A big sprite is a few 16 x 16 or 32 x 32 entries (a "metasprite") |
| Fades | scaling table over the palette | `INIDISP` brightness (0..15) |
| Sound | Ensoniq, 10 voices, driven from the IRQ | **SPC700** with its own RAM: a driver, BRR samples and a score are uploaded at start; the 65C816 sends commands through ports `$2140-$2143` |
| High scores | session only | cartridge **SRAM** (battery), if `snes-rs` models it (to verify) |
| Speed | 2.8 MHz | 3.58 MHz in fast bank cycles, 2.68 MHz for slow ROM and I/O; 60 Hz frames |

Decisions made (the owner may change them):
1. A **new repo**, `bomber-snes`, with the rules files copied in. Once both games are done, a shared rules core may be
   pulled out; not before.
2. Public name **Bomber**; credits read "Bomber for the SNES / Malcolm Harrow 2026"; the original game's author is not named.
3. **16-bit only**: one `rep #$30` after reset, no `sep`, no `.a8`/`.i8` in the 65C816 code, enforced by `tests/wide.rs`.
   The PPU's registers are the awkward part: a 16-bit store writes a register pair (that suits `VMDATAL/H`, `CGDATA`,
   the scroll registers' write-twice latches need care). An exceptions list, kept short and documented, names the few registers
   where a pair write is wrong. The SPC700 side is 8-bit by nature (a different CPU) and is outside the rule.
4. **LoROM**, 512 KiB to start; FastROM if the budget needs it (verify what `snes-rs` does with the header bit).
5. Pixel art is carried over at 1:1 (a 40-pixel ship on a 256-pixel screen is a little bigger than on the GS). It can be
   redrawn smaller if the sprite budget demands it. The sky palettes and sprite colours are the same 16-colour ramps.
6. The ground is **tile-granular**: columns 8 pixels wide, with a set of slope tiles (rise per column of 0, 1, 2, 4, 6, 8
   lines both ways) so the hills are still rugged and still have level shelves for the targets. A pixel-by-pixel profile is
   not kept.
7. The sky and the tunes keep their character; the music score is shared (`gen_music.py`) and recompiled to the SPC700 driver's format.

## 3. Phases

Every phase ends with: its tests written and passing, `make check` green (format check, lints, `.test` blocks, wide-ness,
the headless tests), notes appended here, and a local commit with the `Co-Authored-By` line. Do not move on until it is.

### Phase 0: skeleton, build, harness
- `git init` done; `CLAUDE.md` (the rules above, plus how to find the tools; cargo is not on PATH:
  `export PATH="$HOME/.rustup/toolchains/stable-aarch64-apple-darwin/bin:$PATH"`), licences (MIT or Apache-2.0, as the GS game),
  `Cargo.toml` depending on `snes-rs` (path `../snes-rs`, library only: `--no-default-features`), `Makefile`, `rustfmt.toml`.
- `src/snes/main.s`: LoROM header via `--format snes --map lorom --title "BOMBER"`, reset vector, `rep #$30`, stack, PPU off,
  clear WRAM/VRAM/OAM/CGRAM, set the backdrop colour, turn the screen on, loop in `wai`.
- `src/lib.rs` + `tests/common`: a `Harness` over `snes_rs::machine::Console`: build the ROM through the assembler (like the GS
  harness does), `run_frames`, read WRAM and registers by label from the `--symbols` file, press pad buttons, write a PNG
  (`snes-rs`'s `examples/shot.rs` is the model).
- Tests: the ROM header and checksum are valid; after 3 frames the screen is the backdrop colour; `tests/wide.rs` finds no `sep`
  and no `.a8`/`.i8`; a `.test` block checks something small (the RNG).
- Done when `make run` shows a coloured screen in `snes-rs` and `make check` passes.

### Phase 1: video bring-up
- A PPU init that writes every register it uses by 16-bit pair stores (exceptions listed), DMA helpers (our own macros or
  `.macpack snes`'s, to be judged on 16-bit friendliness), a font in BG3 tiles, `Text_String` to the tilemap, brightness fades.
- **Sky by HDMA**: the 8 skies from `gen_assets.py` (the four-stop gradients, dithered between neighbouring colours the way the
  GS game does, now one colour per scan line, 224 lines) as HDMA tables, one per scheme; switching a scheme swaps the table.
- Tests: for each of the 8 schemes the first and last scan lines' colours match the generator, the gradient is monotone in
  brightness, the text appears where asked (screenshot compare against rendered expectation), a fade reaches black and full.
- Issues to raise if hit: HDMA to CGRAM behaviours in `snes-rs`, the 16-bit write pair of the scroll registers.

### Phase 2: assets
- `tools/gen_assets.py` exporters: sprites to 4bpp planar tiles in the OAM's tile order, with metasprite tables (which OAM
  entries, offsets, sizes, flips, per frame); the sprite palettes (16 colours x several); the ground tile set (flat, the slopes,
  the fill, the grass edge) in the BG1 palette; the font; the logo (a 144 x 31 picture is BG tiles or sprites: decide by budget).
- A **sprite budget** table: OAM entries per object, and the worst number of sprites and 8-pixel slivers on one scan line for the
  crowded scene (limits: 32 sprites and 34 slivers a line). Choose the object-size pair (16/32 probably). If the ship
  (40 x 16), blimp (48 x 20) or boom (28 x 24) cost too much, redraw them.
- Tests: decode the generated tiles back to pixels and compare them with `sprite_art.py`'s canvases (round trip); every
  metasprite fits the size pair; the budget table's worst line is within the limits.

### Phase 3: ground and scrolling
- BG1 in Mode 1 with a 64 x 32 tilemap and horizontal scroll; every 8 pixels of scroll, one column of 28 tiles is written
  (DMA in vblank). The terrain generator is the GS one made tile-granular: a shelf of 3 columns or more (room for a target),
  then stretches of slope tiles that turn, with limits so the hills stay between the ceiling and the floor.
- A height-at-pixel lookup for the rules (collisions, ground targets standing on shelves, the ship's clearance, the demo
  pilot's look-ahead).
- Scroll pace: 30 pixels a second at level 1 up to 40, by the clock (a frame counter), at 60 Hz.
- Tests: the generated profile has shelves of at least the width of the widest target and slopes of every kind; the map
  column written matches the profile; the vblank DMA stays within its budget (count bytes per frame); a 20-second run holds
  60 frames a second (the harness counts NMIs against frames).

### Phase 4: sprites and the ship
- Shadow OAM in WRAM, a metasprite emitter (`Spr_Draw` becomes "append these entries"), the high-table bits, DMA in vblank,
  a priority order (the ship above the enemies above the flak). Hide unused entries off the bottom of the screen.
- The ship moves on the D-pad, fires with B, bombs with A (or Y); the shot and the bomb are objects.
- Tests: OAM after a frame holds the expected entries; sprites keep to the scan-line limits in the crowded scene; the ship
  stays on screen; a button press makes a shot.

### Phase 5: the rules
- Copy in `objects.s`, `level.s`, `rng.s`, `score.s`; adapt the coordinates (a 256 x 224 screen; objects keep an offset so they
  are never negative off the edges), the draw call, the ground lookup. Bring across: the 15 kinds, targets on shelves, tanks
  that fire up from level 2, rockets that launch, fighters and jets on sine paths, blimps that need two shots and score 300
  with floating points, the ack-ack guns that aim ahead of the ship while it has not passed and leave flak hanging, bombs with
  blast radius, scoring, an extra ship at every 10,000, 16 levels of 8 screens with the sky scheme and pace stepping.
- Tests: port `tests/rules.rs` (blimp two shots and points; bomb blast; ack-ack aim, hang and only while ahead; ground targets
  come in on shelves; touching costs a ship; the scroll pace; the crowd stays within the frame budget) with SNES coordinates.
- A play test (random keys for minutes) never breaks the game: no crash, no stuck object, no overflow of the object table.

### Phase 6: front end
- Title: logo, five attract pages (controls, ground targets with icons, air targets, high scores, credits) whose lines slide
  in from the right (BG3 scroll per line band by HDMA, or sprites for the icons), centred when they stop; the scrolling
  mountains behind; the self-playing demo with a pilot that keeps a course; fades between screens; pause; name entry; game over.
- High scores in SRAM if the emulator keeps it (verify); otherwise session-only, as on the GS.
- Tests: port `tests/frontend.rs` (page gaps, centring, nothing left behind, pilot does not waver and does use the height).

### Phase 7: sound (the largest new piece)
- An **SPC700 driver** written in `as65c816` (`.arch spc700`): upload protocol over ports `$2140-$2143` from the 65C816 (the IPL
  boot), 8 DSP voices, BRR samples, a note and envelope player reading a score, a sound-effect player with voice stealing by
  priority, a command queue (start tune, start effect, stop, mute).
- `tools/gen_brr.py`: the sample set synthesised (square/saw/triangle at a few loop lengths, noise, a kick, a snare, a hat) and
  encoded to BRR; the effects (gun, bomb, explosion, death, launch, hit) as layered voice events; `gen_music.py` retargeted to
  the driver's note format: the 32-bar game tune in four parts and the title march, key up and tempo quicker every four levels,
  the start fanfare and extra-ship jingle that break in and give back.
- Tests: measure what the emulator's DSP does, as the GS sound tests measure the Ensoniq: voices that key on and their pitches
  (`snes-rs` `examples/apudump.rs` is the model), effects end (nothing hangs), a jingle returns to the tune, mute silences,
  the driver's `.test` blocks for the pure parts (note to pitch, envelope steps).

### Phase 8: polish and showcase
- Parallax (a slower BG2 of far hills) if the budget allows; the flicker/sparkle of the sky; screen shake on a death; FPS and
  late-frame counter behind a build flag, as on the GS.
- Assembler showcase: formula-generated tables, `.test` blocks on every pure rule, `.assume` on register widths, cycle budgets as
  `.assert cycles_max(...)` on the per-frame work, `--symbols` for the emulator's debugger, `as65c816 fmt` and the lints.
- SNES showcase: HDMA sky, hardware scroll, 32 sprites a line, the DSP's echo as reverb on the music, mosaic on the fades.
- README (screenshots from `make screenshots`), `docs/architecture.md`, the acknowledgement as in the GS game.

### Phase 9: release candidate (only on the owner's word)
- A clean build of `dist/bomber.sfc`; a run in `snes-rs` from power-on to the demo to game over without a crash; the owner reviews;
  **no push, tag or release until the owner says**.

## 4. Risks and open questions

- **Sprite budget.** 32 sprites and 34 slivers a line is the limit on real hardware; the crowded scene (2 blimps, 6 tanks,
  a ship, flak, fighters) may exceed it. Phase 2's budget table settles it before any rule is ported.
- **Tile-granular ground** changes the feel of the hills; if 8-pixel columns look blocky, finer slope tiles (4-pixel steps via
  more tile variants) or per-frame VRAM uploads of the edge columns are the fallbacks.
- **Vblank budget.** About 2,200 bytes of DMA fit in a vblank (more with forced blank); OAM (544 bytes), one tilemap column
  (56 bytes), BG3 text and HDMA tables share it. Count it in a test.
- **16-bit only and the PPU.** Some registers take two writes in sequence (scroll, Mode 7) or are 8-bit pairs; the exceptions
  list has to stay short and justified.
- **SPC700.** Uploading code and samples works through a fixed handshake with the IPL ROM; `snes-rs` boots with its own IPL
  (a real dump is not committed), so the upload must be the standard one. Audio is verified by measuring the DSP, not by ear.
- **`snes-rs` gaps** (its README): mid-frame HDMA windows and interlace are partial, PAL is absent. Stay out of those.
- **SRAM saving** and **FastROM** depend on what the emulator models: check `docs/verify.md` in `snes-rs` first.
- **Licence and clean room:** nothing from the BBC or TRS-80 originals; the rules, art and sound are the GS game's, which are
  new work. Copying them across is the owner's own code.

## 5. Issues to look for (raise on the tools' repos as they turn up)

- `as65c816`: a 16-bit-only mode (already #37/#41 for the GS); `.macpack snes` macros that assume an 8-bit accumulator
  (a 16-bit variant of `snes_dma` and `snes_vram_address`); a way to give the SPC700 driver's image an address and have the
  65C816 side `incbin` it with its length; `.test` blocks for SPC700 routines if missing.
- `snes-rs`: a headless harness API (peek WRAM by label, scripted pads, PPU and OAM dumps, an NMI counter, DSP voice state)
  so projects do not each write one; SRAM persistence.

## 6. Status

(Phases are logged here as they finish: what was built, what was measured, what was decided.)

### Phase 0 (done)
Skeleton, `make rom` (LoROM, header and checksum by `--format snes`), the harness (`src/harness.rs`: frames, work RAM by the names in `vars.s`, pad, picture, PNG), `tests/boot.rs` (header, boot, frame count, pad), `tests/wide.rs` (16-bit only; no store to a register that wants bytes), the first `.test` fixture. The whole PPU is written by word stores to register pairs and by DMA; `hw.s` lists the pairs. Found: a `.test` ended when the CPU reached `.endtest`'s address, so code placed right after it had to sit at an address of its own (issue as65c816#45, fixed in 0.10.1: the fixtures now include the code straight after the tests). Boot takes about 3 frames (the 128 KiB work RAM clear by DMA).

### Phase 1 (done)
`video.s`: PPU set-up by pairs (mode 1, BG3 text on top), video RAM cleared by DMA, the font (an 8 x 8 tile per character, ink and a shadow, from the GS game's 5 x 7 bitmaps) and the text palettes, scroll registers by DMA (vertical -1: the picture shows a layer a line lower than its rows), sprite table hidden. **The sky** is two HDMA channels (CGADD, then CGDATA twice) running from a table per sky, so each of the 224 lines has its own backdrop colour; 8 skies, walked at 5 bits a channel with a golden-ratio dither between neighbouring colours (tools/gen_assets.py). Text goes to a shadow tile map in work RAM and is sent by DMA in the vertical blank, the score line (128 bytes) and the whole map (2 KiB) on separate dirty bits. The fade is a brightness step a frame. Tests (`tests/video.rs`): every line of every sky equals its table, skies lighter downwards and all different, text matches the font pixel for pixel, dirty bits send only what they say, fades, sprites hidden.

### Phase 2 (done)
`tools/gen_assets.py` now also writes: **sprites.inc**: every frame cut into 16 x 16 cells (empty cells dropped, a 2 x 2 block of used cells made one 32 x 32 sprite), equal blocks shared, laid out on a 16-tile-wide sheet (4 bits a pixel, planar) with each frame as a list of (dx, dy, tile) entries and a per-kind budget (entries, sprites and slivers on the worst line); 61 frames fit 436 of the 512 tiles. **ground.inc**: the ground's tiles cut from a surface line between two heights (even lines, 8-pixel columns): 238 distinct tiles and a 21 x 21 table from (height at the left, height at the right) to the tile, so any slope up to 16 lines in a column and any height has a tile. **logo.inc**: the logo as 27 shared tiles and a 18 x 4 map (it would have eaten 12 sprite blocks of the sheet). `tools/check_assets.py` decodes the generated files again, independently, and compares every pixel with the art (61 frames, 441 ground heights, the logo) and writes `build/sprites_preview.png`. The cartridge is 128 KiB: code in bank 0, tables and font in bank 1, the sprites in bank 2. Video_Init sends it all to video RAM and the palettes. Tests (`tests/assets.rs`): the decode, video RAM and CGRAM equal the ROM's data, the design crowd on one scan line is 34 slivers (the limit) and 32 sprites, 128 sprites for the whole screen, the sheet and tile counts fit.

### Phase 3 (done)
`ground.s`. BG1 is a 64 x 32 map two screens wide; the picture processor scrolls it (BG1HOFS, one 2-byte DMA a blank), and each 8 pixels a column of 28 tiles is made just ahead of the right edge over the one that left (one DMA of 28 words with the video RAM address stepping 32 words: VMAIN $81). The surface is a ring of 64 heights, one per column edge (HEIGHTS); a column's tiles come from the generator's table by the heights of its two ends (a 21 x 21 table, from `ground.inc`). Terrain: a level shelf of 4-7 columns, then 3-4 hills of 2-5 columns at 2, 4, 6 or 8 lines a column (the next one turns the other way three times in four), held between lines 120 and 200. `Ground_Height` (A = world x, back A = the line) interpolates across the column for the rules. The pace is `v_pace` (65536ths of a pixel a frame; $D000 is 50 pixels a second). The ground's palette follows `v_sky`. Cost: a column is 5,300 cycles every 8 pixels; the scroll DMA is 2 bytes; so the ground costs the frame next to nothing (the plan feared the vertical blank's DMA budget: it is a few hundred bytes). Tests: 11 `.test` units (the height at six places, the ring's wrap, the cut column, 300 columns inside bounds and even, the map address) and `tests/ground.rs` (the picture's surface equals the heights' at all 256 columns to within a line after any scroll including four and a half trips round the map, the terrain's character, the ground's colours follow the sky, the scroll loses no frames). Bugs found on the way: VMAIN's step field is 0, 1, 2 for 1, 32, 128 words (so $81, not $82); the generator's seed must not be 0; the first screen of ground takes about 3 frames at boot.

### Phase 4 (done)
`sprites.s`: the sprite table is built in work RAM (`OAM_SHADOW`: 128 entries and the 32 bytes of high bits) and sent whole by one 544-byte DMA in the blank. `Sprite_Put` (A = a frame, t0/t1 = x/y) writes every piece of a picture that is on the screen and none that is off it (a piece that ends at or before an edge, or begins at or after the other, takes no entry; a piece partly past the left edge has x's ninth bit set; a 32 x 32 piece has the size bit); the two high bits go in with 16-bit read-or-write on the right word. `objects.s`: 32 records of 24 bytes (kind, x, y with 8 bits of fraction, speed in 256ths of a pixel, frame, timer, strength), a routine per kind found by `jsr (table,x)`, `Obj_New`/`Obj_Free`/`Obj_Count`/`Obj_Move`. The ship flies at 120 pixels a second on the D-pad, B or Y fires (held: one in 8 frames, 4 at a time), A or X drops a bomb (it leaves at 1.5 pixels a frame, falls by gravity, tumbles in four pictures and bursts where `Ground_Height` says it touched the ground; the blast sits on the ground and goes back with it for its eight pictures). The main loop is `wai`, then once per frame Pad, Ground_Scroll, Objs_Update, Objs_Draw; it counts a frame that began while it was still at work in `v_late` (0 in every test, with all the shots out). Found: the screen's first scan line is not shown, so a picture at row y has OAM y, not y - 1; the emulator hands back the frame drawn in the previous frame, so tests compare the picture with the state two calls back; and the harness now runs on after each frame until the main loop is idle (a frame's work begins in the blank and runs into the picture). Tests: 12 `.test` units for the table (cull on all four sides, ninth bit, size bit, the position of the high bits, never overrun 128 entries, hiding what the last frame had) and `tests/sprites.rs` (the ship is on the screen pixel for pixel as the art, decoded here from the cartridge's own tables; flame, speeds, edges; bullets 6 a frame, 4 at most, 1 in 8, each pixel as the art; the bomb's arc speeds up, its blast sits on the surface, all eight blast pictures are shown and then it is gone; the table hides the unused; the table sent equals the table built; no late frames).

### Phase 5 (done)
The rules run: 15 kinds of object in a 40-slot table with a data-driven `KindTable` (frames, size, points, flags, hit points) and a 16-level
table made by assembler formulas (`levels.s`); scoring in BCD with an extra ship at every 10,000 (`score.s`); ground targets placed on the
shelves as they are made; air traffic by the level's chance (at most six); ack-ack that fires only while the ship has not passed and leaves
hanging flak; two-shot blimps with floating points; wreck, new ship with a clear sky, game over, new game; a new level every 256 columns.
Ground pace is now in 256ths of a pixel (51 px/s at level 1). Found by the tests: a blank sprite frame made `Sprite_Put` loop for ever, and
`Blast` and `Target_Hit` shared a scratch word. `tests/rules.rs` has 24 scene tests, `score_tests.s` 7 unit tests. The harness picture is now
the frame as it ended, before the program is run on to its wait.

### Phase 6 (done)
The front end: a title with the logo (BG2) and scrolling mountains with silent targets; five attract pages (controls, ground targets,
air targets with icons and points, the best scores, credits) of 450 frames each, whose lines slide in from the right one after another
at 6 pixels a frame; fades between screens (INIDISP brightness, a job run when it is dark); the demonstration after a round of pages
(a pilot that holds a course for 0.5-1.5 s, looks 96 pixels ahead at the hills, fires and bombs; any button, a crash or 30 s ends it);
pause on START; a table of five best scores with name entry (up/down with repeat, B to accept) kept in the cartridge's 2 KiB of
battery RAM (signature and check word; a damaged save is ignored). The sliding costs the CPU nothing: BG3 is 64 tiles wide with only
the left half used, and an HDMA channel (channel 3) gives each of the 28 rows of text its own horizontal scroll from a 85-byte table in
work RAM; a page is written once. `tests/frontend.rs` (17 tests), `hiscore_tests.s` (10 unit tests). Found on the way: `jmp (table,x)` at
the end of a routine can't be followed by the assembler's width tracking (`jsr (table,x)` and `rts` can), and macro arguments need
parentheses where they are used in arithmetic.

### Phase 7 (done)
Sound: an SPC700 driver written in `as65c816` (`src/spc/driver.s`, `.arch spc700`, assembled on its own to `dist/spc.bin` and uploaded
at boot through the audio chip's boot ROM, `spcboot.s`); samples (six waves and a noise loop, encoded to BRR), five-part scores (the
GS game's tunes, retargeted: title march, game tune in four parts, start fanfare, extra-ship jingle that gives the tune back where it
was, game over sting) and layered effects (gun, bomb, explosion, hit, ship, rocket, shell: 2-3 voices each, with pitch slides and
volume ramps) come from `tools/gen_sound.py`; the pitch of every note is a formula in the assembler (`pow(2.0, (n-69)/12.0)`). Eight
voices: lead, harmony, bass, arpeggio, drums, and three for effects. The DSP's echo is the room on harmony and arpeggio. Level moves the key
up and quickens the tempo; SELECT mutes. Commands are two port writes (parameter, then the command with bit 7 flipped). 17 tests in
`tests/sound.rs` measure the emulator's DSP: voices sounding, pitches, peaks, nothing left hanging, mute, the jingle's return. Boot is
now half a second (the upload is a handshake a byte). Issue filed: as65c816 #46 (`!label` in SPC700 mode assembled as `$0000`; fixed in 0.10.1, and the driver now writes `call !Label` / `jmp !Label`).

### Phase 8 (done)
README with screenshots (`make screenshots`), `docs/architecture.md`, `assert cycles_max(...)` budgets on the pure routines (random,
score, table). Not done, on purpose: parallax (BG2 is the logo's), screen shake and mosaic fades (the 16-bit rule makes the paired
registers awkward), the FPS counter build flag.

### Phase 9: release candidate
Waiting for the owner's review: nothing has been pushed, tagged or released.
