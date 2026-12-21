//! Phase 1: the picture processor is set up, the sky is a colour for every scan line by HDMA, text is on its own layer, the
//! screen fades.
use bomber_snes::asm::root;
use bomber_snes::harness::{Harness, rgb15};

const SKIES: [&str; 8] = [
    "day", "dawn", "arctic", "storm", "dusk", "violet", "night", "red",
];

fn boot() -> Harness {
    let mut h = Harness::boot();
    h.start_game(); // (clearing memory takes about 3 frames)
    h.set_var("v_quiet", 1);
    h
}

/// The colour the sky's table gives scan line `y`.
fn sky_colour(h: &Harness, sky: &str, y: usize) -> u32 {
    let table = h.rom.sym(&format!("Sky_{sky}"));
    assert_eq!(h.rom.at(table), 0x80 | 112, "a run of 112 lines");
    let at = if y < 112 {
        table + 1 + 2 * y as u32
    } else {
        table + 1 + 224 + 1 + 2 * (y as u32 - 112)
    };
    rgb15(h.rom.word_at(at))
}

fn luma(c: u32) -> f64 {
    let (r, g, b) = (
        (c >> 16 & 255) as f64,
        (c >> 8 & 255) as f64,
        (c & 255) as f64,
    );
    0.3 * r + 0.59 * g + 0.11 * b
}

#[test]
fn every_scan_line_has_its_own_sky_colour_from_the_table() {
    let mut h = boot();
    for (i, sky) in SKIES.iter().enumerate() {
        h.set_var("v_sky", i as u16);
        h.run_frames(3);
        assert_eq!(h.var("v_skyshown"), i as u16);
        // (the ground, from line 120 down, is in front of the sky in places: a pixel there is the sky's or the ground's)
        let ground: Vec<u32> = (1..3)
            .map(|i| rgb15(h.c.snes.ppu.cgram.colours[64 + i]))
            .collect();
        for y in 0..224 {
            for x in if y < 112 { vec![2] } else { (0..256).collect() } {
                let p = h.pixel(x, y);
                assert!(
                    p == sky_colour(&h, sky, y) || (y >= 112 && ground.contains(&p)),
                    "sky {sky}, line {y}, column {x}"
                );
            }
        }
        // and the sky is lighter towards the ground: the average of a band of lines rises from the top to the bottom
        let band = |from: usize| -> f64 {
            (from..from + 14).map(|y| luma(h.pixel(2, y))).sum::<f64>() / 14.0
        };
        let bands: Vec<f64> = (0..8).map(|b| band(b * 14)).collect();
        for w in bands.windows(2) {
            assert!(w[1] >= w[0] - 0.5, "sky {sky} gets lighter: {bands:?}");
        }
        assert!(
            bands[7] > bands[0] + 8.0,
            "sky {sky} has a range: {bands:?}"
        );
    }
}

#[test]
fn the_eight_skies_are_different() {
    let mut h = boot();
    let mut seen = std::collections::BTreeSet::new();
    for i in 0..8 {
        h.set_var("v_sky", i);
        h.run_frames(3);
        seen.insert((h.pixel(2, 10), h.pixel(2, 110), h.pixel(2, 210)));
    }
    assert_eq!(seen.len(), 8);
}

/// The font's tiles as the generator wrote them: 16 bytes each, a row at a time (plane 0 the ink, plane 1 the shadow).
fn font_tiles() -> Vec<[u8; 16]> {
    let text = std::fs::read_to_string(root().join("src/snes/assets/font.inc")).unwrap();
    text.lines()
        .filter_map(|l| l.trim().strip_prefix("byte "))
        .map(|l| {
            let v: Vec<u8> = l
                .split(',')
                .map(|b| u8::from_str_radix(b.trim().trim_start_matches('$'), 16).unwrap())
                .collect();
            v.try_into().unwrap()
        })
        .collect()
}

#[test]
fn text_is_drawn_as_the_font_says_on_its_own_layer() {
    let mut h = boot();
    h.set_var("v_sky", 0);
    h.set_var("v_quiet", 3);
    // "BOMBER" at column 13, row 12 (written into the text map as the program's text routine would)
    for (n, ch) in "BOMBER".chars().enumerate() {
        h.set_word(
            0x0500 + 2 * (12 * 32 + 13 + n as u32),
            (ch as u16 - 32) | 0x2000,
        );
    }
    h.set_var("v_dirty", 0xFF);
    h.run_frames(3);
    let tiles = font_tiles();
    let (ink, shadow) = (rgb15(0x7FFF), rgb15(0x2000));
    // "BOMBER" at column 13, row 12 (the program's title)
    for (n, ch) in "BOMBER".chars().enumerate() {
        let tile = tiles[ch as usize - 32];
        for row in 0..8 {
            for col in 0..8 {
                let bit = 7 - col;
                let (x, y) = ((13 + n) * 8 + col, 12 * 8 + row);
                let expect = if tile[row * 2] >> bit & 1 == 1 {
                    ink
                } else if tile[row * 2 + 1] >> bit & 1 == 1 {
                    shadow
                } else {
                    sky_colour(&h, "day", y)
                };
                assert_eq!(h.pixel(x, y), expect, "{ch} at row {row}, column {col}");
            }
        }
    }
    h.shot("build/video.png");
}

#[test]
fn the_score_line_is_sent_alone_and_the_rest_of_the_text_when_it_changes() {
    let mut h = boot();
    // a tile of the font ('O' = 79 - 32 = 47) in the first row and in row 5 of the text map, not yet sent
    let o = 47 | 0x2000;
    h.set_word(0x0500 + 2 * 5, o); // row 0, column 5
    h.set_word(0x0500 + 2 * (5 * 32 + 5), o); // row 5, column 5
    h.set_var("v_dirty", 1); // the score line only
    h.run_frames(2);
    let day = |h: &Harness, y| sky_colour(h, "day", y);
    let lit = |h: &Harness, row: usize| -> bool {
        (0..8).any(|r| (40..48).any(|x| h.pixel(x, row * 8 + r) != day(h, row * 8 + r)))
    };
    assert!(lit(&h, 0), "row 0 is sent with the score line");
    assert!(!lit(&h, 5), "row 5 is not");
    h.set_var("v_dirty", 2);
    h.run_frames(2);
    assert!(lit(&h, 5), "all the text is sent when it is asked for");
    assert_eq!(h.var("v_dirty"), 0, "and the request is cleared");
}

#[test]
fn the_screen_fades_out_and_in_a_step_a_frame() {
    let mut h = boot();
    assert_eq!(h.c.snes.ppu.brightness(), 15);
    h.set_var("v_bright", 0);
    h.run_frames(5);
    let mid = h.c.snes.ppu.brightness();
    assert!(mid > 0 && mid < 15, "part way: {mid}");
    h.run_frames(15);
    assert_eq!(h.c.snes.ppu.brightness(), 0);
    assert_eq!(h.pixel(2, 100), 0, "black");
    h.set_var("v_bright", 15);
    h.run_frames(20);
    assert_eq!(h.c.snes.ppu.brightness(), 15);
    assert_ne!(h.pixel(2, 100), 0);
}

#[test]
fn only_the_ships_pieces_are_on_the_screen_at_the_start_and_every_other_sprite_is_below_it() {
    let h = boot();
    let oam = &h.c.snes.ppu.oam.bytes;
    for i in 0..3 {
        assert_ne!(oam[i * 4 + 1], 0xF0, "the ship's piece {i}");
    }
    for i in 3..128 {
        assert_eq!(oam[i * 4 + 1], 0xF0, "sprite {i} is below the screen");
    }
}
