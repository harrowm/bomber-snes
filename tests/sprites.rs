//! Phase 4: sprites and the ship. The picture on the screen is compared with the art, decoded here from the cartridge's own
//! tables; the ship moves and fires; a bomb falls and bursts on the ground.
use bomber_snes::harness::{Harness, rgb15};

const OBJ: u32 = 0x1000;
const SIZE: u32 = 24;
const B: u16 = 0x8000;
const A: u16 = 0x0080;
const UP: u16 = 0x0800;
const DOWN: u16 = 0x0400;
const LEFT: u16 = 0x0200;
const RIGHT: u16 = 0x0100;
const T_SHIP: u16 = 1;
const T_BULLET: u16 = 2;
const T_BOMB: u16 = 3;
const T_BOOM: u16 = 4;

fn boot() -> Harness {
    let mut h = Harness::boot();
    h.run_frames(14);
    h.set_var("v_quiet", 1); // the sky and the ground are empty: only what the test makes
    h
}

fn field(h: &Harness, slot: u32, offset: u32) -> u16 {
    h.word(OBJ + SIZE * slot + offset)
}
const O_TYPE: u32 = 0;
const O_X: u32 = 2;
const O_Y: u32 = 6;
const O_FR: u32 = 14;

fn of_kind(h: &Harness, kind: u16) -> Vec<u32> {
    (0..32).filter(|&s| field(h, s, O_TYPE) == kind).collect()
}

fn ship(h: &Harness) -> (i32, i32) {
    let s = of_kind(h, T_SHIP)[0];
    (
        field(h, s, O_X) as i16 as i32,
        field(h, s, O_Y) as i16 as i32,
    )
}

/// A frame of the art, decoded from the cartridge: its pixels as rows of palette indices (0 transparent).
fn frame_pixels(h: &Harness, frame: u32) -> Vec<Vec<u8>> {
    let table = h.rom.sym("SpriteFrames");
    let at = 0x02_0000 | u32::from(h.rom.word_at(table + 2 * frame));
    let count = h.rom.word_at(at);
    let sheet = h.rom.sym("SpriteSheet");
    let mut pieces = Vec::new();
    let (mut w, mut hh) = (0i32, 0i32);
    for i in 0..u32::from(count) {
        let e = at + 2 + 6 * i;
        let (dx, dy, t) = (
            h.rom.word_at(e) as i16 as i32,
            h.rom.word_at(e + 2) as i16 as i32,
            u32::from(h.rom.word_at(e + 4)),
        );
        let size = if t & 512 != 0 { 32 } else { 16 };
        pieces.push((dx, dy, t & 511, size));
        w = w.max(dx + size);
        hh = hh.max(dy + size);
    }
    let mut px = vec![vec![0u8; w as usize]; hh as usize];
    for (dx, dy, t, size) in pieces {
        for ty in 0..size / 8 {
            for tx in 0..size / 8 {
                let tile = t + (ty * 16 + tx) as u32;
                let base = sheet + tile * 32;
                for r in 0..8 {
                    for x in 0..8 {
                        let mut v = 0u8;
                        for plane in 0..4u32 {
                            let b = h.rom.at(base + (plane / 2) * 16 + r * 2 + plane % 2);
                            v |= ((b >> (7 - x)) & 1) << plane;
                        }
                        let (xx, yy) = (dx + tx * 8 + x, dy + ty * 8 + r as i32);
                        px[yy as usize][xx as usize] = v;
                    }
                }
            }
        }
    }
    px
}

/// Every opaque pixel of `frame` placed at (x, y) is on the screen in its own colour: how many were, or the first that was not.
fn drawn(h: &Harness, frame: u32, x: i32, y: i32) -> Result<usize, String> {
    let px = frame_pixels(h, frame);
    let mut shown = 0;
    for (r, row) in px.iter().enumerate() {
        for (c, &v) in row.iter().enumerate() {
            let (sx, sy) = (x + c as i32, y + r as i32);
            if v == 0 || !(0..256).contains(&sx) || !(0..224).contains(&sy) {
                continue;
            }
            let want = rgb15(h.c.snes.ppu.cgram.colours[128 + v as usize]);
            if h.pixel(sx as usize, sy as usize) != want {
                return Err(format!("pixel ({c}, {r}) of frame {frame} at ({x}, {y})"));
            }
            shown += 1;
        }
    }
    Ok(shown)
}

/// What an object is at one frame: its picture and its place.
type Snap = (u32, i32, i32);

fn snap(h: &Harness, slot: u32) -> Snap {
    (
        u32::from(field(h, slot, O_FR)),
        field(h, slot, O_X) as i16 as i32,
        field(h, slot, O_Y) as i16 as i32,
    )
}

/// The picture the emulator hands back after a frame is the one drawn in the frame before it, from the table sent in that frame's
/// blank, which the main loop built in the frame before that: the objects as they stood at the start of the previous call of
/// `run_frames(1)`. So a test keeps the state of one call, and checks it after the next.
fn assert_drawn(h: &Harness, was: Snap, what: &str) -> usize {
    drawn(h, was.0, was.1, was.2).unwrap_or_else(|e| panic!("{what}: {e}"))
}

#[test]
fn the_ship_is_on_the_screen_as_the_art_draws_it() {
    let mut h = boot();
    let s = of_kind(&h, T_SHIP)[0];
    let mut pending = None;
    for _ in 0..10 {
        let was = snap(&h, s);
        h.run_frames(1);
        if let Some(p) = pending {
            let shown = assert_drawn(&h, p, "the ship");
            assert!(shown > 300, "only {shown} pixels of the ship");
        }
        pending = Some(was);
    }
    h.shot("build/ship.png");
}

#[test]
fn the_ship_flame_flickers_through_its_four_frames() {
    let mut h = boot();
    let s = of_kind(&h, T_SHIP)[0];
    let mut seen = std::collections::HashSet::new();
    for _ in 0..12 {
        seen.insert(field(&h, s, O_FR));
        h.run_frames(1);
    }
    assert_eq!(seen.len(), 4, "frames seen: {seen:?}");
}

#[test]
fn the_ship_moves_two_pixels_a_frame_and_stops_at_the_edges() {
    let mut h = boot();
    let (x0, y0) = ship(&h);
    h.press(RIGHT);
    h.run_frames(10);
    assert_eq!(ship(&h), (x0 + 20, y0), "ten frames right");
    h.press(DOWN);
    h.run_frames(10);
    assert_eq!(ship(&h), (x0 + 20, y0 + 20), "and down");
    h.press(LEFT | UP);
    h.run_frames(5);
    assert_eq!(
        ship(&h),
        (x0 + 10, y0 + 10),
        "diagonally at the same speed in each direction"
    );
    h.press(LEFT);
    h.run_frames(200);
    assert_eq!(ship(&h).0, 0, "the left edge");
    h.press(RIGHT);
    h.run_frames(200);
    assert_eq!(
        ship(&h).0,
        256 - 40 - 8,
        "the right edge keeps the whole ship on the screen"
    );
    h.press(UP);
    h.run_frames(200);
    assert_eq!(ship(&h).1, 24, "below the score line");
    // (flying down ends in the ground: see the next test)
}

#[test]
fn the_ship_flies_into_the_ground_and_is_wrecked() {
    let mut h = boot();
    assert_eq!(h.var("v_lives"), 3);
    h.press(DOWN);
    let mut frames = 0;
    while h.var("v_state") == 1 {
        h.run_frames(1);
        frames += 1;
        assert!(frames < 200, "the ship never met the ground");
    }
    assert_eq!(h.var("v_state"), 2, "the wreck");
    assert_eq!(h.var("v_lives"), 2);
    assert_eq!(h.var("v_alive"), 0);
    assert!(of_kind(&h, T_SHIP).is_empty(), "the ship is gone");
    assert_eq!(of_kind(&h, T_BOOM).len(), 1, "and a blast in its place");
}

#[test]
fn firing_sends_bullets_five_pixels_a_frame_at_most_six_at_a_time() {
    let mut h = boot();
    h.press(UP);
    h.run_frames(30); // (up above the title's text, which hides what flies under it)
    h.press(B);
    let mut most = 0;
    let mut last: Option<(u32, i32)> = None;
    let mut pending: Vec<Snap> = vec![];
    for _ in 0..60 {
        let was: Vec<Snap> = of_kind(&h, T_BULLET).iter().map(|&s| snap(&h, s)).collect();
        h.run_frames(1);
        let (sx, _) = ship(&h);
        for &w in &pending {
            if w.1 >= sx + 44 {
                // (a bullet still over the ship's nose is under the ship in the table)
                assert_drawn(&h, w, "a bullet");
            }
        }
        pending = was;
        let bullets = of_kind(&h, T_BULLET);
        most = most.max(bullets.len());
        assert!(bullets.len() <= 6, "{} bullets", bullets.len());
        if let Some(&s) = bullets.first() {
            let x = field(&h, s, O_X) as i16 as i32;
            if let Some((ls, lx)) = last
                && ls == s
            {
                assert_eq!(x - lx, 5, "a bullet flies 5 pixels a frame");
            }
            last = Some((s, x));
        }
    }
    assert_eq!(
        most, 5,
        "five bullets are in the air at the fastest rate of fire"
    );
    h.press(0);
    h.run_frames(50);
    assert!(
        of_kind(&h, T_BULLET).is_empty(),
        "bullets leave the screen and are gone"
    );
}

#[test]
fn bullets_leave_the_nose_of_the_ship_and_the_rate_is_one_in_eight_frames() {
    let mut h = boot();
    let (x, y) = ship(&h);
    h.press(B);
    h.run_frames(1);
    let b = of_kind(&h, T_BULLET);
    assert_eq!(b.len(), 1);
    let (bx, by) = (field(&h, b[0], O_X) as i32, field(&h, b[0], O_Y) as i32);
    assert!(
        (bx - (x + 40)).abs() <= 10 && (by - (y + 8)).abs() <= 2,
        "{bx},{by} for a ship at {x},{y}"
    );
    let mut spawned = 0;
    for _ in 0..80 {
        h.run_frames(1);
        // a bullet's first frame leaves it 5 pixels from where it began
        if of_kind(&h, T_BULLET)
            .iter()
            .any(|&s| field(&h, s, O_X) as i32 == x + 36 + 5)
        {
            spawned += 1;
        }
    }
    assert!(
        (9..=11).contains(&spawned),
        "{spawned} bullets in 80 frames: one in eight"
    );
}

#[test]
fn a_bomb_falls_in_an_arc_and_bursts_on_the_ground_which_carries_the_blast_away() {
    let mut h = boot();
    h.set_var("v_pace", 0x0080);
    h.press(A);
    h.run_frames(1);
    h.press(0);
    let bombs = of_kind(&h, T_BOMB);
    assert_eq!(bombs.len(), 1, "one bomb");
    let s = bombs[0];
    let (y, mut x) = (field(&h, s, O_Y) as i32, field(&h, s, O_X) as i32);
    let mut ys = vec![y];
    let mut frames = 0;
    let mut pending: Option<Snap> = None;
    while !of_kind(&h, T_BOMB).is_empty() {
        let was = of_kind(&h, T_BOMB).first().map(|&s| snap(&h, s));
        h.run_frames(1);
        let (_, sy) = ship(&h);
        if let Some(w) = pending
            && w.2 > sy + 16
        {
            // (a bomb still under the ship's belly is hidden by it)
            assert_drawn(&h, w, "the bomb");
        }
        pending = was;
        frames += 1;
        if let Some(&s) = of_kind(&h, T_BOMB).first() {
            let (ny, nx) = (field(&h, s, O_Y) as i32, field(&h, s, O_X) as i32);
            assert!(
                nx - x >= 1 && nx - x <= 2,
                "and goes forward 1 to 2 pixels a frame"
            );
            ys.push(ny);
            x = nx;
        }
        assert!(frames < 300, "the bomb never landed");
    }
    assert!(frames > 30, "the fall took {frames} frames");
    // it falls faster and faster: over windows of eight frames the drop never shrinks (a frame's own drop is a fraction of a pixel
    // and rounds either way)
    let drops: Vec<i32> = ys.windows(9).map(|w| w[8] - w[0]).collect();
    for w in drops.windows(8) {
        assert!(w[7] >= w[0] - 1, "the fall slows: {drops:?}");
    }
    assert!(
        drops.last().unwrap() > &(drops[0] + 6),
        "and it speeds up: {drops:?}"
    );
    let booms = of_kind(&h, T_BOOM);
    assert_eq!(booms.len(), 1, "a blast where it landed");
    let (bx, by) = (
        field(&h, booms[0], O_X) as i16 as i32,
        field(&h, booms[0], O_Y) as i32,
    );
    // the blast sits on the ground at the bomb's place
    let world = h.var("v_wx") as i64 + i64::from(bx) + 14;
    let c = world.div_euclid(8);
    let ring = |c: i64| i32::from(h.word(0x0D00 + 2 * c.rem_euclid(64) as u32));
    let surface = ring(c) + (ring(c + 1) - ring(c)) * world.rem_euclid(8) as i32 / 8;
    assert!(
        (by + 24 - surface).abs() <= 6,
        "the blast's foot at {} on a surface at {}",
        by + 24,
        surface
    );
    // the blast moves back with the ground and is gone after eight pictures of three frames
    // the blast moves back with the ground (0.5 a frame here), through its eight pictures of three frames, each as the art draws it
    let boom = booms[0];
    let mut pending: Option<Snap> = None;
    let mut pictures = std::collections::HashSet::new();
    let mut gone = false;
    for _ in 0..40 {
        let was = (of_kind(&h, T_BOOM).first() == Some(&boom)).then(|| snap(&h, boom));
        h.run_frames(1);
        if let Some(p) = pending {
            assert_drawn(&h, p, "the blast");
            pictures.insert(p.0);
        }
        pending = was;
        if was.is_none() {
            gone = true;
            break;
        }
        if pictures.len() == 1 {
            // a few frames in: it has moved back with the ground
            assert!(
                field(&h, boom, O_X) as i16 as i32 <= bx,
                "the blast stays or goes back with the ground"
            );
        }
    }
    assert!(gone, "the blast ends");
    assert_eq!(
        pictures.len(),
        8,
        "every one of the blast's eight pictures was on the screen"
    );
    assert!(of_kind(&h, T_BOOM).is_empty());
}

#[test]
fn the_sprite_table_holds_only_what_is_there_and_hides_the_rest() {
    let mut h = boot();
    h.press(B);
    h.run_frames(20);
    h.press(0);
    h.run_frames(60); // every bullet gone
    let oam = &h.c.snes.ppu.oam.bytes;
    let entries = (h.var("v_oam") / 4) as usize;
    assert_eq!(entries, 3, "the ship is three pieces");
    for i in entries..128 {
        assert_eq!(oam[i * 4 + 1], 0xF0, "entry {i} is below the screen");
    }
}

#[test]
fn the_vertical_blank_sends_the_table_whole() {
    let mut h = boot();
    h.press(B | RIGHT);
    h.run_frames(15);
    // one frame on, the picture processor's table equals the program's table of the frame before
    let before: Vec<u8> = (0..544).map(|i| h.ram(0x0200 + i)).collect();
    h.run_frames(1);
    let oam = &h.c.snes.ppu.oam.bytes;
    let mut same = 0;
    for i in 0..544 {
        if oam[i] == before[i] {
            same += 1;
        }
    }
    assert!(
        same > 520,
        "{same} of 544 bytes agree (they differ only where a flying object moved on)"
    );
}

#[test]
fn the_main_loop_keeps_up_with_the_frames_with_a_full_set_of_shots() {
    let mut h = boot();
    h.press(B | A | RIGHT);
    let (n, wx) = (h.var("v_frame"), h.var("v_wx"));
    h.run_frames(240);
    assert_eq!(h.var("v_frame").wrapping_sub(n), 240);
    // the ground has moved at its pace all along (0.8125 a frame): a frame the main loop lost would show as less scroll
    let moved = h.var("v_wx") - wx;
    assert!(
        moved >= 240 * 13 / 16 - 2,
        "the ground moved {moved} pixels in 240 frames"
    );
}
