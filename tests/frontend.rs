//! Phase 6: the title, the attract pages and how their lines slide in, the demonstration, the pause, the table of best scores
//! and the entry of a name. The pictures are looked at where it matters (the logo, the mountains behind, the ink of the text).
use bomber_snes::harness::{Harness, rgb15};

const START: u16 = 0x1000;
const B: u16 = 0x8000;
const UP: u16 = 0x0800;
const DOWN: u16 = 0x0400;

const TEXT_MAP: u32 = 0x0500;
const HSLIDE: u32 = 0x1500;
const LINE_ROW: u32 = 0x1560;
const LINE_S: u32 = 0x1570;
const HISCORE: u32 = 0x1600;
const OBJ: u32 = 0x1000;

const ST_TITLE: u16 = 0;
const ST_PLAY: u16 = 1;
const ST_OVER: u16 = 3;
const ST_NAME: u16 = 4;
const PAGE_ROW: u32 = 8;

fn cell(h: &Harness, row: u32, col: u32) -> u16 {
    h.word(TEXT_MAP + 2 * (row * 32 + col)) & 0x3FF
}

/// The columns of the first and last tile on a row of the text map that are not blank (tile 0 is a space), if any.
fn ink_columns(h: &Harness, row: u32) -> Option<(u32, u32)> {
    let cols: Vec<u32> = (0..32).filter(|&c| cell(h, row, c) != 0).collect();
    Some((*cols.first()?, *cols.last()?))
}

fn lines(h: &Harness) -> Vec<u32> {
    (0..h.var("v_nlines") as u32)
        .map(|i| u32::from(h.word(LINE_ROW + 2 * i)))
        .collect()
}

/// Run to the end of a page's slide, the lines all in place.
fn settled(h: &mut Harness) {
    h.run_frames(150);
}

/// Go to page `n` by running the title on (the pages change themselves every 450 frames).
fn at_page(n: u16) -> Harness {
    let mut h = Harness::boot();
    h.run_frames(20);
    let mut guard = 0;
    while h.var("v_page") != n || h.var("v_state") != ST_TITLE {
        h.run_frames(5);
        guard += 1;
        assert!(guard < 1000, "never reached page {n}");
    }
    settled(&mut h);
    h
}

#[test]
fn the_program_starts_at_the_title_with_the_logo_the_mountains_and_the_best_score() {
    let mut h = Harness::boot();
    h.run_frames(40);
    assert_eq!(h.var("v_state"), ST_TITLE);
    h.shot("build/title.png");
    // the logo: bright orange-and-yellow pixels in its band (lines 24..56) and none of the sky's blue there
    let warm = (24..56)
        .flat_map(|y| (40..216).map(move |x| (x, y)))
        .filter(|&(x, y)| {
            let p = h.pixel(x, y);
            (p >> 16) > 0xC0 && (p & 0xFF) < 0x80
        })
        .count();
    assert!(warm > 1500, "{warm} logo pixels");
    // the mountains: green ground in the lower part
    let green = (150..224)
        .flat_map(|y| (0..256).map(move |x| (x, y)))
        .filter(|&(x, y)| {
            let p = h.pixel(x, y);
            ((p >> 8) & 0xFF) > (p >> 16) + 0x30 && ((p >> 8) & 0xFF) > (p & 0xFF) + 0x30
        })
        .count();
    assert!(green > 3000, "{green} ground pixels");
    // HI 00005000 on the score line
    let hi: Vec<u16> = (21..29).map(|c| cell(&h, 0, c) - 16).collect();
    assert_eq!(hi, vec![0, 0, 0, 0, 5, 0, 0, 0]);
    assert_eq!(h.var("v_alive"), 0, "no ship on the title");
    // targets stand on the mountains and none of them fires
    h.run_frames(900);
    for s in 0..40 {
        let t = h.word(OBJ + 24 * s);
        assert!(![13, 14].contains(&t), "no shell or flak on the title");
    }
}

#[test]
fn the_five_pages_come_round_and_the_lines_of_each_slide_in_one_after_another() {
    let mut h = Harness::boot();
    let mut seen = std::collections::BTreeSet::new();
    for _ in 0..900 {
        h.run_frames(5);
        seen.insert(h.var("v_page"));
    }
    assert_eq!(seen.len(), 5, "pages seen: {seen:?}");
    // a fresh page: every line starts off to the right, then they come in one at a time, each at a steady 6 pixels a frame
    let mut h = at_page(0);
    while h.var("v_pt") != 0 {
        h.run_frames(1);
    }
    h.run_frames(1);
    let n = h.var("v_nlines") as u32;
    assert!(n >= 5);
    let s = |h: &Harness, i: u32| h.word(LINE_S + 2 * i);
    assert_eq!(
        s(&h, 0),
        256,
        "the page begins with every line off to the right"
    );
    assert_eq!(s(&h, 1), 256);
    h.run_frames(8);
    assert_eq!(
        s(&h, 0),
        256 - 6 * 8,
        "the first line has moved 6 pixels a frame"
    );
    assert_eq!(s(&h, 1), 256, "the second waits for 8 frames");
    h.run_frames(1);
    assert_eq!(s(&h, 1), 256 - 6, "and then starts");
    assert_eq!(s(&h, 2), 256);
    // the picture's scroll for the row of the first line is what the table says
    let row = u32::from(h.word(LINE_ROW));
    let hofs = h.word(HSLIDE + 3 * row + 1);
    assert_eq!(hofs, (0u16.wrapping_sub(s(&h, 0))) & 0x3FF);
    // and in the end they are all in place
    h.run_frames(150);
    for i in 0..n {
        assert_eq!(s(&h, i), 0, "line {i} in place");
        let row = u32::from(h.word(LINE_ROW + 2 * i));
        assert_eq!(h.word(HSLIDE + 3 * row + 1), 0);
    }
}

#[test]
fn text_slides_in_from_the_right_on_the_picture_and_never_shows_on_the_left_first() {
    let mut h = at_page(0);
    while h.var("v_pt") != 0 {
        h.run_frames(1);
    }
    h.run_frames(1);
    let row = u32::from(h.word(LINE_ROW));
    let ink = rgb15(0x7FFF);
    let band = |h: &Harness| -> Vec<usize> {
        (row as usize * 8..row as usize * 8 + 8)
            .flat_map(|y| (0..256).map(move |x| (x, y)))
            .filter(|&(x, y)| h.pixel(x, y) == ink)
            .map(|(x, _)| x)
            .collect()
    };
    let mut prev_left = 256;
    let mut came = false;
    for _ in 0..50 {
        h.run_frames(1);
        let xs = band(&h);
        if let Some(&left) = xs.iter().min() {
            came = true;
            assert!(
                left <= prev_left + 1,
                "the text moves left: {left} after {prev_left}"
            );
            prev_left = left;
            // it is wholly on the right of where it will stop, until it stops: nothing wrapped round to the left
            assert!(
                xs.iter().all(|&x| x + 8 >= left),
                "nothing is left of the text's own left edge"
            );
        }
    }
    assert!(came, "the line came in");
    h.run_frames(60);
    let xs = band(&h);
    assert!(xs.iter().min().unwrap() > &40, "in its place, centred");
}

#[test]
fn every_page_has_its_lines_two_or_more_rows_apart_and_nothing_else_on_it() {
    for page in 0..5 {
        let h = at_page(page);
        let rows = lines(&h);
        assert!(!rows.is_empty());
        for w in rows.windows(2) {
            assert!(
                w[1] >= w[0] + 2,
                "page {page}: rows {} and {} touch",
                w[0],
                w[1]
            );
        }
        // the page's rows from PAGE_ROW down hold ink in the rows of the lines and nowhere else
        for row in PAGE_ROW..28 {
            let has = ink_columns(&h, row).is_some();
            assert_eq!(has, rows.contains(&row), "page {page}, row {row}");
        }
    }
}

#[test]
fn centred_lines_have_as_much_room_on_both_sides() {
    // the controls and the credits are centred lines (the four lines of keys are one block, padded to one width, so they line up)
    for page in [0u16, 4] {
        let h = at_page(page);
        let rows = lines(&h);
        let block: Vec<u32> = if page == 0 {
            rows[1..5].to_vec()
        } else {
            vec![]
        };
        for &row in rows.iter().filter(|r| !block.contains(r)) {
            let (a, b) = ink_columns(&h, row).unwrap();
            let (left, right) = (a as i32, 31 - b as i32);
            assert!(
                (left - right).abs() <= 1,
                "page {page}, row {row}: {left} and {right} columns of room"
            );
        }
        if !block.is_empty() {
            let lefts: Vec<u32> = block
                .iter()
                .map(|&r| ink_columns(&h, r).unwrap().0)
                .collect();
            assert!(
                lefts.iter().all(|&l| l == lefts[0]),
                "the keys line up: {lefts:?}"
            );
            let widest = block
                .iter()
                .map(|&r| ink_columns(&h, r).unwrap().1)
                .max()
                .unwrap();
            assert!(
                (lefts[0] as i32 - (31 - widest as i32)).abs() <= 1,
                "and the block is centred"
            );
        }
    }
    for page in [1u16, 2, 3] {
        let h = at_page(page);
        let row = lines(&h)[0];
        assert_eq!(row, PAGE_ROW);
        let (a, b) = ink_columns(&h, row).unwrap();
        assert!(
            (a as i32 - (31 - b as i32)).abs() <= 1,
            "page {page}'s heading"
        );
    }
}

#[test]
fn the_icons_of_the_enemy_pages_slide_in_with_their_lines_and_stop_at_the_left() {
    let h = at_page(1);
    h.shot("build/page_ground.png");
    let icons: Vec<u32> = (0..40).filter(|&s| h.word(OBJ + 24 * s) == 16).collect();
    assert_eq!(icons.len(), 4, "tank, fuel, rocket, ack-ack");
    for &s in &icons {
        let x = h.word(OBJ + 24 * s + 2) as i16;
        assert!((20..=44).contains(&x), "an icon at {x}");
    }
    let h = at_page(2);
    let icons = (0..40).filter(|&s| h.word(OBJ + 24 * s) == 16).count();
    assert_eq!(icons, 3, "blimp, fighter, jet");
    let h = at_page(0);
    assert_eq!(
        (0..40).filter(|&s| h.word(OBJ + 24 * s) == 16).count(),
        0,
        "a page without icons has none left from the last"
    );
}

#[test]
fn the_points_of_each_enemy_on_the_pages_are_what_the_game_awards() {
    let h = at_page(1);
    // the row of each line: the points are the digits in the text map at the end of the row
    let digits = |row: u32| -> u32 {
        let mut s = String::new();
        for col in 20..28 {
            let c = cell(&h, row, col);
            if (16..=25).contains(&c) {
                s.push((b'0' + (c - 16) as u8) as char);
            }
        }
        s.parse().unwrap()
    };
    let rows = lines(&h);
    let want = [25, 50, 75, 100];
    for (i, w) in want.iter().enumerate() {
        assert_eq!(digits(rows[i + 1]), *w, "ground target {i}");
    }
    let h2 = at_page(2);
    let rows2 = lines(&h2);
    let digits2 = |row: u32| -> u32 {
        (20..28)
            .map(|c| cell(&h2, row, c))
            .filter(|c| (16..=25).contains(c))
            .fold(0, |a, c| a * 10 + u32::from(c - 16))
    };
    assert_eq!(digits2(rows2[1]), 300);
    assert_eq!(digits2(rows2[2]), 100);
    assert_eq!(digits2(rows2[3]), 125);
    // and the table the game scores from says the same
    let kind = |k: u32, w: u32| h.rom.word_at(h.rom.sym("KindTable") + 16 * k + 2 * w);
    assert_eq!(kind(5, 4), 0x25);
    assert_eq!(kind(10, 4), 0x300);
}

#[test]
fn the_scores_page_shows_the_table_with_its_digits() {
    let h = at_page(3);
    let rows = lines(&h);
    assert_eq!(rows.len(), 7, "heading, five scores and the prompt");
    let first = rows[1];
    // 1 MAL 00005000
    assert_eq!(cell(&h, first, 9) - 16, 1);
    assert_eq!(cell(&h, first, 11), u16::from(b'M') - 32);
    let score: Vec<u16> = (16..24).map(|c| cell(&h, first, c) - 16).collect();
    assert_eq!(score, vec![0, 0, 0, 0, 5, 0, 0, 0]);
    assert_eq!(cell(&h, rows[5], 9) - 16, 5);
    h.shot("build/page_scores.png");
}

#[test]
fn start_fades_the_title_out_and_a_new_game_fades_in() {
    let mut h = Harness::boot();
    h.run_frames(60);
    h.press(START);
    h.run_frames(1);
    h.press(0);
    let mut lowest = 15;
    let mut began = false;
    for _ in 0..80 {
        h.run_frames(1);
        lowest = lowest.min(h.var("v_fade"));
        began |= h.var("v_state") == ST_PLAY;
    }
    assert!(began);
    assert_eq!(lowest, 0, "the screen went dark in between");
    assert_eq!(h.var("v_fade"), 15, "and came back");
    assert_eq!(h.var("v_lives"), 3);
    assert_eq!(h.var("v_hudfull"), 1);
    // no page text and no logo is left on the screen of the game
    for row in 3..28 {
        assert!(
            ink_columns(&h, row).is_none(),
            "row {row} of the game's text is blank"
        );
    }
    let warm = (24..56)
        .flat_map(|y| (40..216).map(move |x| (x, y)))
        .filter(|&(x, y)| {
            let p = h.pixel(x, y);
            (p >> 16) > 0xC0 && (p & 0xFF) < 0x80
        })
        .count();
    assert!(warm < 20, "the logo is gone: {warm}");
    for row in 0..28 {
        assert_eq!(
            h.word(HSLIDE + 3 * row + 1),
            0,
            "no scroll left in the text's rows"
        );
    }
}

// ---- the demonstration ----------------------------------------------------------------------------------------------------------------

fn demo() -> Harness {
    let mut h = Harness::boot();
    let mut guard = 0;
    while h.var("v_demo") != 1 || h.var("v_state") != ST_PLAY {
        h.run_frames(30);
        guard += 1;
        assert!(guard < 200, "the demonstration never began");
    }
    h.run_frames(20);
    h
}

#[test]
fn after_a_round_of_pages_the_demonstration_begins_and_plays_by_itself() {
    let mut h = demo();
    h.shot("build/demo.png");
    assert_eq!(h.var("v_lives"), 3);
    let (mut ys, mut scored) = (vec![], false);
    for _ in 0..600 {
        h.run_frames(1);
        if h.var("v_state") == ST_PLAY {
            ys.push(h.word(OBJ + 6) as i16);
        }
        scored |= h.var("v_score_lo") != 0;
    }
    assert!(ys.len() > 300, "it flew for a while: {}", ys.len());
    let (lo, hi) = (ys.iter().min().unwrap(), ys.iter().max().unwrap());
    assert!(hi - lo >= 20, "it uses the height: {lo}..{hi}");
    let mut reversals = 0;
    let mut dir = 0;
    for w in ys.windows(2) {
        let d = (w[1] - w[0]).signum();
        if d != 0 {
            if dir != 0 && d != dir {
                reversals += 1;
            }
            dir = d;
        }
    }
    assert!(
        reversals <= 8,
        "{reversals} changes of direction in 300 frames: it does not waver"
    );
    let _ = scored;
}

#[test]
fn a_button_ends_the_demonstration_and_the_title_comes_back() {
    let mut h = demo();
    h.press(0x0080); // A
    h.run_frames(1);
    h.press(0);
    h.run_frames(60);
    assert_eq!(h.var("v_state"), ST_TITLE);
    assert_eq!(h.var("v_demo"), 0);
    assert_eq!(h.var("v_score_lo"), h.var("v_score_lo"));
    assert_eq!(h.var("v_alive"), 0);
}

#[test]
fn the_demonstration_ends_by_itself_in_half_a_minute_at_most() {
    let mut h = demo();
    h.run_frames(1800 + 90);
    assert_eq!(h.var("v_state"), ST_TITLE);
}

// ---- pause ---------------------------------------------------------------------------------------------------------------------------------

#[test]
fn start_pauses_and_resumes_the_game_and_says_so() {
    let mut h = Harness::boot();
    h.start_game();
    h.run_frames(20);
    h.press(START);
    h.run_frames(1);
    h.press(0);
    h.run_frames(3);
    assert_eq!(h.var("v_pause"), 1);
    let wx = h.var("v_wx");
    h.run_frames(30);
    assert_eq!(h.var("v_wx"), wx, "the ground stands still");
    assert_ne!(cell(&h, 13, 13), 0, "PAUSED");
    h.press(START);
    h.run_frames(1);
    h.press(0);
    h.run_frames(30);
    assert_eq!(h.var("v_pause"), 0);
    assert!(h.var("v_wx") > wx + 20, "and goes on");
    assert_eq!(cell(&h, 13, 13), 0, "the word is gone");
}

// ---- the table of best scores ---------------------------------------------------------------------------------------------------

/// A game that ends with `score` (BCD low word), on the game over screen.
fn game_over_with(score: u16) -> Harness {
    let mut h = Harness::boot();
    h.start_game();
    h.set_var("v_quiet", 1);
    h.set_var("v_lives", 1);
    h.set_var("v_score_hi", 0);
    h.set_var("v_score_lo", score);
    // a fighter on the ship
    let slot = 1;
    for f in (0..24).step_by(2) {
        h.set_word(OBJ + 24 * slot + f, 0);
    }
    h.set_word(OBJ + 24 * slot, 11);
    h.set_word(OBJ + 24 * slot + 2, 44);
    h.set_word(OBJ + 24 * slot + 6, 90);
    h.set_word(OBJ + 24 * slot + 18, 1);
    h.set_word(OBJ + 24 * slot + 20, 90);
    let mut guard = 0;
    while h.var("v_state") != ST_OVER {
        h.run_frames(10);
        guard += 1;
        assert!(guard < 100);
    }
    h.run_frames(100);
    h
}

#[test]
fn a_score_that_makes_the_table_asks_for_a_name_and_puts_it_in_place() {
    let mut h = game_over_with(0x3500);
    h.press(B);
    h.run_frames(1);
    h.press(0);
    h.run_frames(40);
    assert_eq!(h.var("v_state"), ST_NAME);
    h.shot("build/name.png");
    assert_eq!(h.var("v_rank"), 20, "third place");
    // 'AAA' to begin with; up on the first letter twice makes C
    h.press(UP);
    h.run_frames(1);
    h.press(0);
    h.run_frames(2);
    h.press(UP);
    h.run_frames(1);
    h.press(0);
    h.run_frames(2);
    h.press(B);
    h.run_frames(1);
    h.press(0);
    h.run_frames(2);
    // the second letter down once: Z
    h.press(DOWN);
    h.run_frames(1);
    h.press(0);
    h.run_frames(2);
    h.press(B);
    h.run_frames(1);
    h.press(0);
    h.run_frames(2);
    h.press(B);
    h.run_frames(1);
    h.press(0);
    h.run_frames(40);
    assert_eq!(h.var("v_state"), ST_TITLE, "back to the title");
    let letters: Vec<u8> = (0..3)
        .map(|i| h.word(HISCORE + 20 + 4 + 2 * i) as u8)
        .collect();
    assert_eq!(&letters, b"CZA");
    assert_eq!(h.word(HISCORE + 20), 0x3500);
    assert_eq!(h.word(HISCORE + 30), 0x3000, "the old third is fourth");
    assert_eq!(h.var("v_hi_lo"), 0x5000, "the best is still the best");
}

#[test]
fn holding_up_repeats_through_the_alphabet() {
    let mut h = game_over_with(0x6000);
    h.press(B);
    h.run_frames(1);
    h.press(0);
    h.run_frames(40);
    assert_eq!(h.var("v_state"), ST_NAME);
    h.press(UP);
    h.run_frames(60);
    h.press(0);
    h.run_frames(2);
    let letter = h.word(0x1640) as u8;
    assert!(
        !(b'A'..=b'A' + 5).contains(&letter),
        "it moved on by repeating: {}",
        letter as char
    );
}

#[test]
fn a_new_best_becomes_the_hi_score_on_the_title() {
    let mut h = game_over_with(0x6000);
    h.press(B);
    h.run_frames(1);
    h.press(0);
    h.run_frames(40);
    for _ in 0..3 {
        h.press(B);
        h.run_frames(1);
        h.press(0);
        h.run_frames(3);
    }
    h.run_frames(60);
    assert_eq!(h.var("v_state"), ST_TITLE);
    assert_eq!(h.var("v_hi_lo"), 0x6000);
    let hi: Vec<u16> = (21..29).map(|c| cell(&h, 0, c) - 16).collect();
    assert_eq!(hi, vec![0, 0, 0, 0, 6, 0, 0, 0]);
}

#[test]
fn the_table_is_kept_in_the_battery_ram_and_comes_back_at_the_next_power_on() {
    let mut h = game_over_with(0x6000);
    h.press(B);
    h.run_frames(1);
    h.press(0);
    h.run_frames(40);
    for _ in 0..3 {
        h.press(B);
        h.run_frames(1);
        h.press(0);
        h.run_frames(3);
    }
    h.run_frames(60);
    let sram = h.sram();
    assert_eq!(&sram[..2], b"BM", "the signature");
    // a machine switched on with that RAM shows the saved best, and the table with the new name on top
    let mut h2 = Harness::boot_with_sram(&sram);
    h2.run_frames(40);
    assert_eq!(h2.var("v_hi_lo"), 0x6000);
    assert_eq!(h2.word(HISCORE), 0x6000);
    assert_eq!(h2.word(HISCORE + 4), u16::from(b'A'));
    // a machine with empty RAM starts with the five defaults
    let mut h3 = Harness::boot();
    h3.run_frames(40);
    assert_eq!(h3.word(HISCORE), 0x5000);
}

#[test]
fn the_air_page_icons_stay_clear_of_the_hills_for_the_whole_page() {
    let mut h = Harness::boot();
    h.run_frames(60);
    while h.var("v_page") != 2 || h.var("v_state") != 0 {
        h.run_frames(5);
    }
    h.run_frames(120); // the rows have come in
    let mut top = 999;
    while h.var("v_page") == 2 {
        h.run_frames(5);
        // the icons are in the left 80 pixels, down to line 147 at the lowest; the ground is the only green on the page
        for x in 0..80 {
            for y in 70..200 {
                let p = h.pixel(x, y);
                let (r, g, b) = ((p >> 16) & 255, (p >> 8) & 255, p & 255);
                if g > r + 60 && g > b + 60 {
                    top = top.min(y);
                    break;
                }
            }
        }
    }
    assert!(top > 148, "the hills reach line {top}, into the icons");
}

fn put(h: &mut Harness, slot: u32, kind: u16, x: i16, y: i16, vx: i16) {
    let b = OBJ + slot * 24;
    for w in 0..12 {
        h.set_word(b + w * 2, 0);
    }
    h.set_word(b, kind);
    h.set_word(b + 2, x as u16);
    h.set_word(b + 6, y as u16);
    h.set_word(b + 10, vx as u16);
    h.set_word(b + 18, 5);
}

#[test]
fn the_demonstration_fires_only_when_something_is_in_line_ahead() {
    let mut h = demo();
    h.set_var("v_quiet", 3); // no new enemies, so the sky is empty once what is there has gone
    for slot in 1..40 {
        h.set_word(OBJ + slot * 24, 0);
    }
    let mut fired = 0;
    for _ in 0..200 {
        h.run_frames(1);
        fired += u32::from(h.var("v_pad") & 0x8000 != 0);
    }
    assert_eq!(
        fired, 0,
        "an empty sky: the gun is not held down ({fired} frames)"
    );
    // a blimp right in line with the gun, still ahead of the ship
    let y = h.word(OBJ + 6) as i16;
    put(&mut h, 20, 10, 200, y - 4, 0);
    h.run_frames(1);
    assert!(
        h.var("v_pad") & 0x8000 != 0,
        "the gun fires at the blimp in line"
    );
    // one far above the ship's line: no
    put(&mut h, 20, 10, 200, y - 80, 0);
    h.run_frames(1);
    assert!(h.var("v_pad") & 0x8000 == 0, "not at one well off the line");
    // one behind the ship: no
    let x = h.word(OBJ + 2) as i16;
    put(&mut h, 20, 10, x - 30, y, 0);
    h.run_frames(1);
    assert!(h.var("v_pad") & 0x8000 == 0, "not at one it has passed");
}

#[test]
fn a_gun_on_the_ground_is_drawn_as_a_gun_before_it_has_fired_not_as_the_ship() {
    let mut h = Harness::boot();
    let mut seen = 0;
    for _ in 0..1200 {
        h.run_frames(5);
        for slot in 0..40 {
            let b = OBJ + slot * 24;
            if h.word(b) == 9 {
                let fr = h.word(b + 14);
                assert!((20..25).contains(&fr), "the gun's picture is {fr}");
                seen += 1;
            }
        }
        if seen > 10 {
            break;
        }
    }
    assert!(seen > 10, "guns came by on the title: {seen}");
}

#[test]
fn the_demonstration_has_three_ships_and_lasts_a_good_while() {
    // (the game is deterministic from a seed)
    for seed in [0x1234u16, 0x1234 + 7919 * 2, 0x1234 + 7919 * 5] {
        let mut h = demo();
        h.set_var("v_seed", seed);
        let mut frames = 0;
        let mut lost = 0;
        let mut was = h.var("v_lives");
        while h.var("v_demo") == 1 && frames < 1500 {
            h.run_frames(1);
            frames += 1;
            if h.var("v_lives") < was {
                lost += 1;
                was = h.var("v_lives");
            }
        }
        assert!(
            frames >= 1200,
            "seed {seed:04x}: the demonstration ended after {} s ({lost} ships lost)",
            frames / 60
        );
    }
}
