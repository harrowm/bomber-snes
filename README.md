# Bomber for the SNES

A Scramble-style side-scrolling shooter for the Super Nintendo: fly over hills, bomb the tanks, fuel and rockets, shoot the
fighters and blimps, and keep out of the flak the ack-ack guns leave hanging in the sky.

![the game](docs/img/game2.png)

It is written entirely in 65C816 assembler for [`as65c816`](https://github.com/harrowm/as65c816), with the sound driver in
SPC700 assembler from the same assembler, and is tested headless in the [`snes-rs`](https://github.com/harrowm/snes-rs) emulator.
It is the sibling of [Bomber for the Apple IIgs](https://github.com/harrowm/bomber).

**Controls:** D-pad moves the ship, **B** fires, **A** drops a bomb, **START** pauses (or begins), **SELECT** turns the sound
off and on. Scoring: tank 25, fuel 50, rocket 75, ack-ack 100, fighter 100, jet 125, blimp 300 (two shots); an extra ship at every
10,000 points. The five best scores are kept in the cartridge's battery RAM.

| | | |
|---|---|---|
| ![controls](docs/img/controls.png) | ![ground targets](docs/img/ground.png) | ![air targets](docs/img/air.png) |

## Building and running

```
make rom          # dist/bomber.sfc (128 KiB LoROM, 2 KiB battery RAM)
make check        # format, lints, the assembler's unit tests, and every integration test
make screenshots  # the pictures above, from the running game
make run          # the emulator's window (needs snes-rs's GUI build)
```

You need `as65c816` (`~/as65c816` or on the path) and, for the tests, Rust and a checkout of `snes-rs` beside this directory.

## What it shows off

* **A 16-bit-only program.** One `rep #$30` at reset (one more in the interrupt handler), no `sep`, no 8-bit modes. The picture
  processor's paired registers are written by word stores and by DMA; `tests/wide.rs` enforces it.
* **Hardware used as it was meant.** The sky is HDMA on the backdrop colour, one colour per scan line, from eight tables made by
  formulas; the ground is a 64-tile BG1 map scrolled by one DMA a frame with a column of new tiles cut from a ring of heights;
  the text on the attract pages **slides in on its own**, row by row, by an HDMA table that gives each of the 28 text rows its own
  horizontal scroll (BG3 is 64 tiles wide with only the left half used): a page is written once and no text moves on the CPU.
  Fades use the brightness register, sprites are 128 OAM entries built in a RAM shadow and sent every vertical blank.
* **A sound driver in the assembler.** `src/spc/driver.s` is the SPC700's program: eight DSP voices, a score player (five parts,
  with the key and tempo rising with the level), a layered effects player, and the DSP's echo as the room on the harmony. It is
  assembled on its own and uploaded through the boot ROM's handshake. The pitch of every note comes from a formula in the
  assembler, `pow(2.0, (n - 69) / 12.0) * 440.0 * 4.096`, and the samples, tunes and effects come from `tools/gen_sound.py`.
* **The assembler's own tests.** `tests/fixtures/*_tests.s` are `test` / `expect` blocks run by the assembler's CPU model (the score's
  decimal arithmetic, the random numbers, the terrain's heights, sprite positions, the high score table, and its battery RAM save), with
  `assert cycles_max(...)` budgets on the small routines.
* **Data from formulas.** The 16 levels (how many targets, how fast, how many aircraft) are rows of `min()`/`max()` formulas in
  `levels.s`; the fighter's sine, the shell vectors and the pitch table are computed at assembly time.

## How the rules were tested

`tests/*.rs` build the ROM, run it in `snes-rs` and look at what it does: the ground picture against the heights table after
scrolling; every sprite on the screen where the object table says; what a bullet or a bomb kills and scores; the blimp that takes two
shots and floats its points; ack-ack that fires only while the ship has not passed; the pilot of the demonstration holding its course;
the lines of every attract page at least two rows apart, centred, and sliding at six pixels a frame; the voices the DSP is playing,
the pitches written to them, and that no effect is left hanging.

See [`docs/architecture.md`](docs/architecture.md) for how it fits together and `plan.md` for the plan and its phases.

## Credits and licence

Bomber for the SNES, Malcolm Harrow 2026. Apache-2.0 or MIT, at your option. Apple, Nintendo and the console's name are not
involved: the game is not affiliated with or endorsed by anyone, and no part of any other game's code, graphics, text or sound is in it.
