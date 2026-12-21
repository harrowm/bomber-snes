//! Phase 2: the art is cut into tiles and sprites by tools/gen_assets.py; here the cutting is checked (every frame decodes back
//! to the art), that the pictures reach video RAM and the colours, and that the sprites fit the console's limits.
use bomber_snes::asm::root;
use bomber_snes::harness::{Harness, rgb15};
use std::collections::HashMap;

/// The `NAME = number` lines of a generated file.
fn consts(file: &str) -> HashMap<String, i64> {
    let text = std::fs::read_to_string(root().join("src/snes/assets").join(file)).unwrap();
    text.lines()
        .filter_map(|l| {
            let (n, v) = l.split_once(" = ")?;
            Some((
                n.trim().to_string(),
                v.split(';').next()?.trim().parse().ok()?,
            ))
        })
        .collect()
}

#[test]
fn every_frame_the_ground_and_the_logo_decode_back_to_the_art() {
    let out = std::process::Command::new("python3")
        .args(["-I", "tools/check_assets.py"])
        .current_dir(root())
        .output()
        .unwrap();
    assert!(
        out.status.success(),
        "{}{}",
        String::from_utf8_lossy(&out.stdout),
        String::from_utf8_lossy(&out.stderr)
    );
}

fn booted() -> Harness {
    let mut h = Harness::boot();
    h.run_frames(12);
    h
}

#[test]
fn the_sheet_the_tiles_and_the_palettes_reach_the_picture_processor() {
    let h = booted();
    let vram = &h.c.snes.ppu.vram.words;
    let word = |addr: u32| h.rom.word_at(addr);
    let same = |vram_word: usize, label: &str, bytes: usize| {
        let at = h.rom.sym(label);
        for i in 0..bytes / 2 {
            assert_eq!(
                vram[vram_word + i],
                word(at + 2 * i as u32),
                "{label}: word {i}"
            );
        }
    };
    let g = consts("ground.inc");
    let l = consts("logo.inc");
    let s = consts("sprites.inc");
    same(0x6000, "SpriteSheet", s["SHEET_BYTES"] as usize);
    same(0, "GroundTiles", g["GROUND_TILES"] as usize * 32);
    same(
        g["GROUND_TILES"] as usize * 16,
        "LogoTiles",
        l["LOGO_TILES"] as usize * 32,
    );
    let cg = &h.c.snes.ppu.cgram.colours;
    for i in 0..16 {
        let sprite = word(h.rom.sym("SpritePalette") + 2 * i as u32);
        assert_eq!(cg[128 + i], sprite, "sprite palette 0, colour {i}");
        assert_eq!(cg[80 + i], sprite, "the logo's palette, colour {i}");
        assert_eq!(
            cg[64 + i],
            word(h.rom.sym("GroundPalettes") + 2 * i as u32),
            "the ground's palette, colour {i}"
        );
    }
    assert_eq!(rgb15(cg[128]), 0, "sprite colour 0 is transparent");
}

/// The console draws 32 sprites and 34 eight-pixel slivers on a scan line, and holds 128 sprites. The crowd the game is designed
/// for, all on one scan line at its worst, has to fit.
#[test]
fn the_busiest_scan_line_of_the_design_crowd_fits_the_console() {
    let s = consts("sprites.inc");
    let slivers = |k: &str| s[&format!("SPR_{k}_SLIVERS")];
    let line = |k: &str| s[&format!("SPR_{k}_LINE")];
    let entries = |k: &str| s[&format!("SPR_{k}_ENTRIES")];
    // the ship, two blimps, a fighter of each kind, a flying rocket, two bullets and a bomb, all at one height
    let crowd = [
        ("SHIP", 1),
        ("BLIMP", 2),
        ("FIGHTER1", 1),
        ("FIGHTER2", 1),
        ("ROCKET_FLYING", 1),
        ("BULLET", 2),
        ("BOMB", 1),
    ];
    let (sl, n): (i64, i64) = crowd
        .iter()
        .map(|(k, c)| (slivers(k) * c, line(k) * c))
        .fold((0, 0), |a, b| (a.0 + b.0, a.1 + b.1));
    assert!(sl <= 34, "{sl} slivers on one line: the console draws 34");
    assert!(n <= 32, "{n} sprites on one line: the console draws 32");
    // and the sprites of a whole screen: every kind that can be on at once, the most of each
    let screen = [
        ("SHIP", 1),
        ("BLIMP", 2),
        ("FIGHTER1", 2),
        ("FIGHTER2", 2),
        ("ROCKET_FLYING", 3),
        ("ROCKET_GROUND", 3),
        ("TANK", 3),
        ("FUEL", 2),
        ("DOME", 3),
        ("BULLET", 4),
        ("BOMB", 3),
        ("SHELL", 3),
        ("BURST", 3),
        ("BOOM", 3),
        ("POINTS", 1),
    ];
    let total: i64 = screen.iter().map(|(k, c)| entries(k) * c).sum();
    assert!(
        total <= 128,
        "{total} sprites in all: the console holds 128"
    );
}

#[test]
fn the_sprite_sheet_fits_the_two_tile_tables() {
    let s = consts("sprites.inc");
    assert!(
        s["SHEET_TILE_ROWS"] <= 32,
        "{} rows of 16 tiles",
        s["SHEET_TILE_ROWS"]
    );
    let g = consts("ground.inc");
    let l = consts("logo.inc");
    assert!(
        g["GROUND_TILES"] + l["LOGO_TILES"] <= 512,
        "the ground's and the logo's tiles fit in the 512 the layers can name"
    );
}
