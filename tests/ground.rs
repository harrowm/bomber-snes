//! Phase 3: the ground. The terrain is made a column at a time ahead of the scroll; its picture must be the surface its heights
//! say, at every pixel, after any distance of scrolling, and the terrain must have the character the design wants.
use bomber_snes::harness::{Harness, rgb15};

const HEIGHTS: u32 = 0x0D00;
const TOP: i32 = 120;
const BOTTOM: i32 = 200;

fn boot() -> Harness {
    let mut h = Harness::boot();
    h.run_frames(12);
    h.set_var("v_quiet", 1); // no targets or aircraft: their pictures would cover the ground the tests look at
    h
}

/// The surface height at the left edge of world column `c`, from the ring.
fn height(h: &Harness, c: i64) -> i32 {
    h.word(HEIGHTS + 2 * c.rem_euclid(64) as u32) as i32
}

/// The line of the first ground pixel in screen column `x`, from the picture (the ground's edge colour comes first). The text
/// of the title is white or black and never the ground's colours.
fn surface_in_picture(h: &Harness, x: usize) -> Option<usize> {
    let edge = rgb15(h.c.snes.ppu.cgram.colours[64 + 2]);
    (100..224).find(|&y| h.pixel(x, y) == edge)
}

/// The surface the heights give at the centre of screen column `x`: a tile cuts its surface through the middle of each pixel.
fn surface_from_heights(h: &Harness, wx: i64, x: usize) -> i32 {
    let world = wx + x as i64;
    let c = world.div_euclid(8);
    let (h0, h1) = (height(h, c) as f64, height(h, c + 1) as f64);
    let f = (world.rem_euclid(8) as f64 + 0.5) / 8.0;
    (h0 + (h1 - h0) * f).floor() as i32
}

/// The picture shows the scroll sent in the last blank, one frame behind the variable while the ground moves, so the scroll is
/// stopped for two frames first (and restarted).
fn check_picture(h: &mut Harness) {
    let pace = h.var("v_pace");
    h.set_var("v_pace", 0);
    h.run_frames(2);
    check_still(h);
    h.set_var("v_pace", pace);
}

fn check_still(h: &Harness) {
    let wx = h.var("v_wx") as i64;
    assert!(wx >= 0);
    let mut worst = 0;
    for x in 0..256 {
        let want = surface_from_heights(h, wx, x);
        let got = surface_in_picture(h, x)
            .unwrap_or_else(|| panic!("no ground in column {x} at wx {wx}"))
            as i32;
        worst = worst.max((got - want).abs());
        assert!(
            (got - want).abs() <= 1,
            "screen column {x}, scroll {wx}: the picture's surface is at {got}, the heights say {want}"
        );
    }
    assert!(worst <= 1);
}

#[test]
fn the_picture_is_the_surface_the_heights_say_before_and_after_scrolling() {
    let mut h = boot();
    check_picture(&mut h);
    h.shot("build/ground0.png");
    for step in 0..6 {
        h.run_frames(97); // an odd number of frames: the scroll stops at every phase of a column
        check_picture(&mut h);
        if step == 3 {
            h.shot("build/ground1.png");
        }
    }
}

#[test]
fn the_ground_is_right_after_the_map_has_wrapped_several_times() {
    let mut h = boot();
    h.set_var("v_pace", 0x00F0);
    for _ in 0..40 {
        h.run_frames(61);
        check_picture(&mut h);
    }
    // 40 * 61 frames at nearly a pixel a frame is over 2300 pixels: four and a half trips round a 512-pixel map
    assert!(h.var("v_wx") > 2200, "scrolled {}", h.var("v_wx"));
}

#[test]
fn the_terrain_is_even_within_its_range_with_gentle_and_steep_slopes_and_level_shelves() {
    let mut h = boot();
    h.set_var("v_pace", 0x00F0);
    let (mut level, mut total, mut steep, mut longest_slope) = (0, 0, 0, 0);
    let mut run = 0;
    let mut last = height(&h, 0);
    let mut seen = std::collections::HashSet::new();
    for _ in 0..200 {
        h.run_frames(30);
        let first = (h.var("v_wx") as i64 / 8) - 28; // columns whose heights are still in the ring (the ring holds 64, the newest is 33 ahead)
        for c in first.max(1)..first + 30 {
            let (a, b) = (height(&h, c), height(&h, c + 1));
            assert!(
                a % 2 == 0 && (TOP..=BOTTOM).contains(&a),
                "height {a} at column {c}"
            );
            assert!((a - b).abs() <= 8, "a slope of {} lines in a column", a - b);
            if seen.insert(c) {
                total += 1;
                if a == b {
                    level += 1;
                    run = 0;
                } else {
                    run += 1;
                    longest_slope = longest_slope.max(run);
                    if (a - b).abs() >= 6 {
                        steep += 1;
                    }
                }
                last = b;
            }
        }
    }
    let _ = last;
    assert!(total > 600, "{total} columns seen");
    let share = level as f64 / total as f64;
    assert!(
        (0.25..0.6).contains(&share),
        "level ground is {:.0}% of the columns",
        share * 100.0
    );
    assert!(steep > total / 15, "{steep} steep columns of {total}");
    assert!(
        longest_slope <= 20,
        "a climb of {longest_slope} columns without a rest"
    );
}

#[test]
fn the_colours_of_the_ground_follow_the_sky() {
    let mut h = boot();
    for sky in 0..8u16 {
        h.set_var("v_sky", sky);
        h.run_frames(3);
        for i in 0..3 {
            let want = h
                .rom
                .word_at(h.rom.sym("GroundPalettes") + 32 * sky as u32 + 2 * i);
            assert_eq!(
                h.c.snes.ppu.cgram.colours[64 + i as usize],
                want,
                "sky {sky}, colour {i}"
            );
        }
    }
}

#[test]
fn scrolling_costs_the_main_loop_little() {
    // The main loop does its work once a frame and then waits: if the ground's work took a whole frame, v_frame would run ahead
    // of the loop. Count loops against frames while the ground makes a column at every step.
    let mut h = boot();
    h.set_var("v_pace", 0x00FF);
    let before = h.var("v_frame");
    h.run_frames(300);
    assert_eq!(h.var("v_frame").wrapping_sub(before), 300);
    assert!(
        h.var("v_wx") >= 290,
        "the scroll lost frames: {}",
        h.var("v_wx")
    );
}
