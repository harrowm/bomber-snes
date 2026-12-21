# Bomber (SNES)

A native, 16-bit-only 65C816 game for the Super Nintendo in the dialect of `as65c816`, with the sound driver in SPC700
assembler from the same assembler, tested headless in `snes-rs`. The sibling of the Apple IIgs game in `~/bomber`
(https://github.com/harrowm/bomber), whose rules, art generators and tunes it reuses. `plan.md` is the plan.

- **Never push, tag or release** until the owner has reviewed and says so. Commit locally at the end of each phase after
  `make check`, ending the message with `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`.
- The public name is "Bomber". Credits: "Bomber for the SNES / Malcolm Harrow 2026". The original game's author is not named.
- 16-bit only: one `rep #$30` after reset, no `sep`, no `.a8`/`.i8`, no `php`/`plp` (see `tests/wide.rs`). The PPU is
  programmed by word stores to register pairs and by DMA, never by single-byte writes.
- Tools: assembler `~/as65c816/target/release/as65c816`; emulator library `~/snes-rs` (a path dependency, no GUI);
  Rust: `export PATH="$HOME/.rustup/toolchains/stable-aarch64-apple-darwin/bin:$PATH"`. GS game for reference: `~/bomber`.
- Problems in the sibling tools go in GitHub issues on their repos (harrowm/as65c816, harrowm/snes-rs, harrowm/m65c816):
  generic wording, minimal repro, no personal details. The owner has said to file them freely.
- ROMs and game files other than our own are never committed.
