//! The program running in `snes-rs`, headless: frames to run, work RAM and the picture processor to look at, pads to press.
use crate::asm::{Rom, build_rom, variables};
use snes_rs::cart::Cartridge;
use snes_rs::machine::Console;
use snes_rs::machine::ppu::Frame;
use std::collections::HashMap;
use std::path::Path;

/// A running console, with the labels of the ROM in it and the names of the program's variables.
pub struct Harness {
    pub c: Console,
    pub rom: Rom,
    vars: HashMap<String, u32>,
    /// The picture of the last whole frame, taken where the frame ended (before the program was run on to its wait).
    shown: Option<Frame>,
}

impl Harness {
    /// Build the program (as `make rom` does) and power it on.
    pub fn boot() -> Self {
        Self::with_defines(&[])
    }

    pub fn with_defines(defines: &[&str]) -> Self {
        let rom = build_rom(defines).unwrap_or_else(|e| panic!("the program does not build:\n{e}"));
        Self::from_rom(rom)
    }

    fn boot_unrun() -> Self {
        Self::with_defines(&[])
    }

    pub fn from_rom(rom: Rom) -> Self {
        let cart = Cartridge::from_image(&rom.bytes).expect("a SNES image");
        Harness {
            c: Console::new(cart),
            rom,
            vars: variables(),
            shown: None,
        }
    }

    /// Run whole frames (a frame is a pass of the beam: 262 lines).
    pub fn run_frames(&mut self, n: u32) {
        for _ in 0..n {
            self.c.run_frame();
        }
        self.shown = Some(self.c.snes.ppu.frame()); // (the picture is of the frame that has just ended, whole)
        self.settle();
    }

    /// Run on until the program's main loop is waiting for the next frame (`v_idle`): a frame's work begins in the vertical blank
    /// and can run on into the picture, and the program's variables are only consistent between two frames' work.
    pub fn settle(&mut self) {
        for _ in 0..3_000_000 {
            if self.var("v_idle") == 1 {
                return;
            }
            self.c.step();
        }
        let pc = self.c.cpu.regs.pc24();
        let near = self.rom.label_before(pc);
        panic!("the main loop did not come back to its wait (at {pc:06X}, after {near})");
    }

    /// A byte of work RAM by its address in bank 0 (the first 8 KiB) or its offset in the 128 KiB.
    pub fn ram(&self, addr: u32) -> u8 {
        self.c.snes.wram[addr as usize & 0x1FFFF]
    }

    pub fn word(&self, addr: u32) -> u16 {
        u16::from(self.ram(addr)) | u16::from(self.ram(addr + 1)) << 8
    }

    pub fn set_word(&mut self, addr: u32, v: u16) {
        self.c.snes.wram[addr as usize & 0x1FFFF] = v as u8;
        self.c.snes.wram[(addr as usize + 1) & 0x1FFFF] = (v >> 8) as u8;
    }

    /// A direct-page variable of the program, by the name in `vars.s`.
    pub fn var(&self, name: &str) -> u16 {
        self.word(self.addr(name))
    }

    pub fn set_var(&mut self, name: &str, v: u16) {
        self.set_word(self.addr(name), v);
    }

    fn addr(&self, name: &str) -> u32 {
        *self
            .vars
            .get(name)
            .unwrap_or_else(|| panic!("no variable {name} in vars.s"))
    }

    /// Hold these buttons (the JOY1 word: B Y Select Start Up Down Left Right A X L R) from the next frame.
    pub fn press(&mut self, buttons: u16) {
        self.c.snes.joypads.pads[0] = buttons;
    }

    /// Send the sound driver a command as the program's sound routine does (the command with bit 7 flipped, the parameter in
    /// port 2), without running anything.
    pub fn sound(&mut self, id: u8, param: u8) {
        let seq = !self.c.snes.apu.io.from_cpu[0] & 0x80;
        self.c.snes.apu.cpu_write(2, param);
        self.c.snes.apu.cpu_write(0, id | seq);
    }

    /// The samples the audio chip has made since the last call: (peak, root mean square) of the left channel.
    pub fn audio(&mut self) -> (u16, f64) {
        let s = std::mem::take(&mut self.c.snes.apu.io.samples);
        let peak = s.iter().map(|&(l, _)| l.unsigned_abs()).max().unwrap_or(0);
        let rms = (s.iter().map(|&(l, _)| f64::from(l).powi(2)).sum::<f64>()
            / s.len().max(1) as f64)
            .sqrt();
        (peak, rms)
    }

    /// The cartridge's battery RAM, as the program has left it.
    pub fn sram(&self) -> Vec<u8> {
        self.c.snes.cart.sram().to_vec()
    }

    /// Power on with this battery RAM in the cartridge (as if the file beside the ROM had been kept).
    pub fn boot_with_sram(sram: &[u8]) -> Self {
        let mut h = Self::boot_unrun();
        h.c.snes.cart.load_sram(sram);
        h
    }

    /// Begin a game as a player does: START on the title, then the screen fades out and the game is made. (Leaves the pad free.)
    pub fn start_game(&mut self) {
        self.run_frames(30); // (the sound driver's upload takes the first dozen frames)
        self.press(0x1000);
        for _ in 0..200 {
            self.run_frames(1);
            if self.var("v_state") == 1 {
                break;
            }
        }
        self.press(0);
        assert_eq!(self.var("v_state"), 1, "the game did not begin");
        self.run_frames(18); // (the screen fades in again in 15)
    }

    /// The picture of the last whole frame (as `run_frames` left it).
    pub fn frame(&self) -> &Frame {
        self.shown.as_ref().expect("no frame has been run yet")
    }

    /// A pixel as 0xRRGGBB.
    pub fn pixel(&self, x: usize, y: usize) -> u32 {
        let f = self.frame();
        f.pixels[y * f.width + x] & 0xFF_FFFF
    }

    /// Write the picture as a PNG.
    pub fn shot(&self, path: impl AsRef<Path>) {
        let f = self.frame();
        if let Some(dir) = path.as_ref().parent() {
            std::fs::create_dir_all(dir).unwrap();
        }
        let file = std::fs::File::create(path).unwrap();
        let mut enc = png::Encoder::new(
            std::io::BufWriter::new(file),
            f.width as u32,
            f.height as u32,
        );
        enc.set_color(png::ColorType::Rgb);
        enc.set_depth(png::BitDepth::Eight);
        let mut w = enc.write_header().unwrap();
        let data: Vec<u8> = f
            .pixels
            .iter()
            .flat_map(|p| [(p >> 16) as u8, (p >> 8) as u8, *p as u8])
            .collect();
        w.write_image_data(&data).unwrap();
    }
}

/// The picture processor's colour (0bbbbbgggggrrrrr) as the 0xRRGGBB the emulator draws.
pub fn rgb15(c: u16) -> u32 {
    let (r, g, b) = (
        u32::from(c & 31),
        u32::from(c >> 5 & 31),
        u32::from(c >> 10 & 31),
    );
    let up = |v: u32| v << 3 | v >> 2;
    up(r) << 16 | up(g) << 8 | up(b)
}
