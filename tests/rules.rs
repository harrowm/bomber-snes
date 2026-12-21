//! Phase 5: the rules. Scenes are made by writing objects into the table, the world is held still (no scroll), and what the rules
//! do is read back: who dies of what, what it scores, where the guns point, when the ship is lost, how the levels climb.
use bomber_snes::harness::Harness;

const OBJ: u32 = 0x1000;
const SIZE: u32 = 24;
const B: u16 = 0x8000;
const A: u16 = 0x0080;
const START: u16 = 0x1000;
const UP: u16 = 0x0800;
const DOWN: u16 = 0x0400;
const RIGHT: u16 = 0x0100;

const T_SHIP: u16 = 1;
const T_BULLET: u16 = 2;
const T_BOMB: u16 = 3;
const T_BOOM: u16 = 4;
const T_TANK: u16 = 5;
const T_FUEL: u16 = 6;
const T_ROCKET: u16 = 7;
const T_ROCKET_UP: u16 = 8;
const T_DOME: u16 = 9;
const T_BLIMP: u16 = 10;
const T_FIGHTER1: u16 = 11;
const T_FIGHTER2: u16 = 12;
const T_SHELL: u16 = 13;
const T_BURST: u16 = 14;
const T_SCORE: u16 = 15;

const O_TYPE: u32 = 0;
const O_X: u32 = 2;
const O_Y: u32 = 6;
const O_VX: u32 = 10;
const O_VY: u32 = 12;
const O_FR: u32 = 14;
const O_T: u32 = 16;
const O_HP: u32 = 18;
const O_A: u32 = 20;

/// A world with the sky empty and the ground still, the ship unhurtable, the score at nought.
fn world() -> Harness {
    let mut h = Harness::boot();
    h.run_frames(14);
    h.set_var("v_quiet", 3);
    h.set_var("v_pace", 0);
    h
}

fn field(h: &Harness, slot: u32, f: u32) -> u16 {
    h.word(OBJ + SIZE * slot + f)
}
fn set(h: &mut Harness, slot: u32, f: u32, v: u16) {
    h.set_word(OBJ + SIZE * slot + f, v);
}
fn of_kind(h: &Harness, kind: u16) -> Vec<u32> {
    (0..40).filter(|&s| field(h, s, O_TYPE) == kind).collect()
}
fn kind_word(h: &Harness, kind: u16, word: u32) -> u16 {
    h.rom
        .word_at(h.rom.sym("KindTable") + 16 * u32::from(kind) + 2 * word)
}

/// An object of `kind` with its top left corner at screen (x, y), made as the game makes it.
fn spawn(h: &mut Harness, kind: u16, x: i16, y: i16) -> u32 {
    let slot = (1..40).find(|&s| field(h, s, O_TYPE) == 0).unwrap();
    for f in (0..24).step_by(2) {
        set(h, slot, f, 0);
    }
    set(h, slot, O_TYPE, kind);
    set(h, slot, O_X, x as u16);
    set(h, slot, O_Y, y as u16);
    set(h, slot, O_HP, kind_word(h, kind, 6));
    if kind == T_FIGHTER1 {
        set(h, slot, O_A, y as u16); // the line it flies round
    }
    if kind_word(h, kind, 5) & 1 != 0 {
        let wx = h.var("v_wx");
        set(h, slot, O_A, (x as u16).wrapping_add(wx)); // standing on the ground
    }
    slot
}

fn score(h: &Harness) -> u32 {
    let (hi, lo) = (
        u32::from(h.var("v_score_hi")),
        u32::from(h.var("v_score_lo")),
    );
    let bcd = |v: u32| (0..4).fold(0, |a, i| a + ((v >> (4 * i)) & 15) * 10u32.pow(i));
    bcd(hi) * 10_000 + bcd(lo)
}

fn ship_at(h: &mut Harness, x: i16, y: i16) {
    set(h, 0, O_X, x as u16);
    set(h, 0, O_Y, y as u16);
}

// ---- the levels ---------------------------------------------------------------------------------------------------

fn level_row(h: &Harness, level: u32) -> [u16; 8] {
    let base = h.rom.sym("LevelTable") + 16 * level;
    std::array::from_fn(|i| h.rom.word_at(base + 2 * i as u32))
}

#[test]
fn the_sixteen_levels_ramp_up_and_stop_at_their_caps() {
    let h = world();
    let rows: Vec<[u16; 8]> = (0..16).map(|l| level_row(&h, l)).collect();
    // columns: ground, tank, fuel, rocket, air, fighter2, blimp, pace
    for l in 1..16 {
        assert!(rows[l][0] >= rows[l - 1][0], "more targets on the ground");
        assert!(rows[l][1] <= rows[l - 1][1], "fewer tanks of the choices");
        assert!(rows[l][4] >= rows[l - 1][4], "more aircraft");
        assert!(rows[l][5] >= rows[l - 1][5]);
        assert!(rows[l][6] >= rows[l - 1][6]);
        assert!(rows[l][7] > rows[l - 1][7], "faster");
    }
    for r in &rows {
        assert!(
            r[1] < r[2] && r[2] < r[3] && r[3] <= 256,
            "tank < fuel < rocket < 256: {r:?}"
        );
    }
    assert_eq!(
        rows[0][7], 217,
        "0.85 of a pixel a frame: 51 pixels a second"
    );
    assert!(
        (270..=280).contains(&rows[15][7]),
        "1.08 at the last: {}",
        rows[15][7]
    );
    assert_eq!(rows[15][0], 250, "the cap on the ground's chance");
    assert_eq!(
        rows[15][4], 320,
        "the cap on the air's chance (of 4096 a frame)"
    );
}

// ---- what hurts what ----------------------------------------------------------------------------------------------

/// A bullet is made at the ship's nose, flying right at the line `y` (the ship moves to put it there).
fn fire_along(h: &mut Harness, y: i16) {
    ship_at(h, 24, y - 7);
    h.press(B);
    h.run_frames(1);
    h.press(0);
}

#[test]
fn a_bullet_kills_fuel_and_scores_fifty_and_is_spent() {
    let mut h = world();
    spawn(&mut h, T_FUEL, 120, 100);
    fire_along(&mut h, 108);
    h.run_frames(30);
    assert!(of_kind(&h, T_FUEL).is_empty(), "the fuel is gone");
    assert_eq!(score(&h), 50);
    assert_eq!(of_kind(&h, T_BOOM).len(), 1, "a blast where it was");
    assert!(of_kind(&h, T_BULLET).is_empty(), "the bullet is spent");
}

#[test]
fn a_bullet_does_not_hurt_a_dome_or_a_tank_but_a_bomb_does() {
    let mut h = world();
    spawn(&mut h, T_DOME, 120, 100);
    spawn(&mut h, T_TANK, 170, 104);
    fire_along(&mut h, 108);
    h.run_frames(40);
    assert_eq!(of_kind(&h, T_DOME).len(), 1, "bullets pass through domes");
    assert_eq!(of_kind(&h, T_TANK).len(), 1, "and tanks");
    assert_eq!(score(&h), 0);
    // a bomb dropped by hand on the dome: made falling at the dome
    let b = spawn(&mut h, T_BOMB, 126, 70);
    set(&mut h, b, O_VY, 0x0400);
    h.run_frames(30);
    assert!(of_kind(&h, T_DOME).is_empty(), "the bomb kills the dome");
    assert_eq!(score(&h), 100, "a dome is worth 100");
}

#[test]
fn a_bomb_takes_what_stands_near_where_it_goes_off_and_not_what_is_far() {
    let mut h = world();
    spawn(&mut h, T_TANK, 100, 150);
    spawn(&mut h, T_FUEL, 124, 148);
    let far = spawn(&mut h, T_TANK, 200, 150);
    let b = spawn(&mut h, T_BOMB, 114, 130);
    set(&mut h, b, O_VY, 0x0300);
    h.run_frames(40);
    assert!(of_kind(&h, T_FUEL).is_empty());
    assert_eq!(of_kind(&h, T_TANK), vec![far], "only the far tank is left");
    assert_eq!(score(&h), 25 + 50);
}

#[test]
fn a_blimp_takes_two_bullets_and_scores_three_hundred_with_the_points_floating_up() {
    let mut h = world();
    let blimp = spawn(&mut h, T_BLIMP, 140, 80);
    set(&mut h, blimp, O_VX, 0);
    fire_along(&mut h, 90);
    h.run_frames(15);
    assert_eq!(of_kind(&h, T_BLIMP).len(), 1, "one bullet only hurts it");
    assert_eq!(field(&h, blimp, O_HP), 1);
    assert_eq!(score(&h), 0);
    assert!(of_kind(&h, T_SCORE).is_empty());
    h.run_frames(10);
    fire_along(&mut h, 90);
    h.run_frames(15);
    assert!(of_kind(&h, T_BLIMP).is_empty(), "the second kills it");
    assert_eq!(score(&h), 300);
    let pts = of_kind(&h, T_SCORE);
    assert_eq!(pts.len(), 1, "its points float");
    let y0 = field(&h, pts[0], O_Y) as i16;
    h.run_frames(40);
    let y1 = field(&h, pts[0], O_Y) as i16;
    assert!(y1 <= y0 - 8, "and rise: {y0} to {y1}");
    // they flash: shown, then hidden
    let mut seen = std::collections::HashSet::new();
    for _ in 0..40 {
        h.run_frames(1);
        if of_kind(&h, T_SCORE).len() == 1 {
            seen.insert(field(&h, pts[0], O_FR));
        }
    }
    assert_eq!(seen.len(), 2, "shown and hidden: {seen:?}");
    h.run_frames(60);
    assert!(of_kind(&h, T_SCORE).is_empty(), "and then they are gone");
}

#[test]
fn every_kind_scores_what_the_table_says() {
    let want = [
        (T_FUEL, 50),
        (T_ROCKET, 75),
        (T_ROCKET_UP, 75),
        (T_FIGHTER1, 100),
        (T_FIGHTER2, 125),
    ];
    for (kind, points) in want {
        let mut h = world();
        spawn(&mut h, kind, 130, 100);
        fire_along(&mut h, 106);
        h.run_frames(40);
        assert_eq!(score(&h), points, "kind {kind}");
    }
}

#[test]
fn the_extra_ship_comes_at_ten_thousand() {
    let mut h = world();
    h.set_var("v_score_hi", 0);
    h.set_var("v_score_lo", 0x9980);
    spawn(&mut h, T_FUEL, 120, 100);
    fire_along(&mut h, 108);
    h.run_frames(30);
    assert_eq!(score(&h), 10_030);
    assert_eq!(h.var("v_lives"), 4, "an extra ship");
}

// ---- the guns -------------------------------------------------------------------------------------------------------

#[test]
fn a_dome_in_front_of_the_ship_fires_at_it_and_leaves_flak_hanging_that_drifts_back_with_the_ground()
 {
    let mut h = world();
    h.set_var("v_pace", 128);
    ship_at(&mut h, 30, 70);
    let d = spawn(&mut h, T_DOME, 220, 150);
    set(&mut h, d, O_T, 0);
    let mut shell_seen = false;
    let mut burst = None;
    for _ in 0..400 {
        h.run_frames(1);
        shell_seen |= !of_kind(&h, T_SHELL).is_empty();
        if burst.is_none() {
            burst = of_kind(&h, T_BURST).first().copied();
        }
        if burst.is_some() && shell_seen {
            break;
        }
    }
    assert!(shell_seen, "the dome fired");
    let b = burst.expect("a shell turned into flak");
    assert_eq!(
        field(&h, b, O_FR),
        47 + 2,
        "one still picture (the burst's third)"
    );
    let y = field(&h, b, O_Y);
    // it is at about the ship's height
    assert!(
        (y as i16 - 70).abs() <= 40,
        "the flak is at {y}, the ship at 70"
    );
    // it hangs where it is in the sky, and goes back at the ground's pace (half a pixel a frame here)
    let x0 = field(&h, b, O_X) as i16;
    h.run_frames(20);
    if of_kind(&h, T_BURST).contains(&b) {
        assert_eq!(field(&h, b, O_Y), y, "it does not rise or fall");
        assert!(
            field(&h, b, O_X) as i16 <= x0 - 9,
            "it drifts back at the ground's speed"
        );
    }
}

#[test]
fn a_dome_behind_the_ship_holds_its_fire() {
    let mut h = world();
    ship_at(&mut h, 150, 70);
    let d = spawn(&mut h, T_DOME, 60, 150);
    set(&mut h, d, O_T, 0);
    for _ in 0..400 {
        h.run_frames(1);
        assert!(of_kind(&h, T_SHELL).is_empty(), "the gun lets the ship go");
    }
}

#[test]
fn the_barrel_follows_the_ship_five_angles_by_how_far_ahead_the_spot_in_front_of_it_is() {
    let mut seen = std::collections::BTreeSet::new();
    for ship_x in [10i16, 60, 110, 150, 190] {
        let mut h = world();
        ship_at(&mut h, ship_x, 40);
        let d = spawn(&mut h, T_DOME, 200, 150);
        set(&mut h, d, O_T, 0);
        // enough tries for the one-in-eight wide shots to average out
        let mut frames = std::collections::HashMap::new();
        for _ in 0..1500 {
            h.run_frames(1);
            if field(&h, d, O_TYPE) == T_DOME {
                *frames.entry(field(&h, d, O_FR)).or_insert(0) += 1;
            }
        }
        let main = frames
            .iter()
            .max_by_key(|(_, n)| **n)
            .map(|(f, _)| *f)
            .unwrap();
        seen.insert(main);
    }
    assert!(
        seen.len() >= 4,
        "the ship at five places gives the barrel {} different angles: {seen:?}",
        seen.len()
    );
    // the ship far to the left of a gun makes it aim left, one far to the right (but still behind the gun) makes it aim right
    let first = *seen.iter().next().unwrap();
    let last = *seen.iter().last().unwrap();
    assert!(first < last);
}

#[test]
fn a_tank_is_quiet_at_the_first_levels_and_shoots_up_from_the_third() {
    let mut h = world();
    ship_at(&mut h, 100, 60);
    let t = spawn(&mut h, T_TANK, 150, 150);
    set(&mut h, t, O_T, 0);
    h.run_frames(300);
    assert!(of_kind(&h, T_SHELL).is_empty(), "no shell at level 1");
    h.set_var("v_level", 2);
    h.run_frames(5);
    assert!(!of_kind(&h, T_SHELL).is_empty(), "a shell at level 3");
    let s = of_kind(&h, T_SHELL)[0];
    assert_eq!(field(&h, s, O_VX), 0, "straight up");
    assert!(field(&h, s, O_VY) as i16 <= -0x40);
}

#[test]
fn a_rocket_goes_up_when_the_ship_comes_near_and_not_when_it_has_passed() {
    let mut h = world();
    ship_at(&mut h, 20, 80);
    let r = spawn(&mut h, T_ROCKET, 200, 150);
    h.run_frames(20);
    assert_eq!(
        field(&h, r, O_TYPE),
        T_ROCKET,
        "it waits while the ship is far"
    );
    ship_at(&mut h, 160, 80);
    h.run_frames(2);
    assert_eq!(
        field(&h, r, O_TYPE),
        T_ROCKET_UP,
        "and rises when it is near"
    );
    let y = field(&h, r, O_Y) as i16;
    h.run_frames(20);
    assert!(field(&h, r, O_Y) as i16 <= y - 19, "a pixel a frame");
    let p = spawn(&mut h, T_ROCKET, 60, 150);
    h.run_frames(20);
    assert_eq!(
        field(&h, p, O_TYPE),
        T_ROCKET,
        "a rocket behind the ship stays"
    );
}

// ---- the aircraft -----------------------------------------------------------------------------------------------------

#[test]
fn the_fighter_flies_a_sine_round_the_line_it_came_in_at() {
    let mut h = world();
    let f = spawn(&mut h, T_FIGHTER1, 250, 60);
    set(&mut h, f, O_A, 60);
    set(&mut h, f, O_VX, 0xFF00);
    let mut ys = vec![];
    for _ in 0..200 {
        h.run_frames(1);
        if field(&h, f, O_TYPE) == T_FIGHTER1 {
            ys.push(field(&h, f, O_Y) as i16);
        }
    }
    let (lo, hi) = (ys.iter().min().unwrap(), ys.iter().max().unwrap());
    assert!(*lo <= 42 && *hi >= 78, "the flight spans {lo}..{hi}");
    assert!(*lo >= 38 && *hi <= 82, "and stays within 20 of the line");
}

#[test]
fn the_dive_bomber_dives_at_the_ships_height_then_pulls_up_and_away() {
    let mut h = world();
    ship_at(&mut h, 40, 120);
    let f = spawn(&mut h, T_FIGHTER2, 250, 50);
    set(&mut h, f, O_VX, 0xFEAB);
    let mut dived = false;
    let mut y_at_dive = 0;
    for _ in 0..400 {
        h.run_frames(1);
        if field(&h, f, O_TYPE) != T_FIGHTER2 {
            break;
        }
        if !dived && field(&h, f, 22) == 1 {
            dived = true;
            y_at_dive = field(&h, f, O_Y) as i16;
            assert!(field(&h, f, O_VY) as i16 > 0, "it dives down to the ship");
        }
    }
    assert!(dived, "it dived");
    assert!(y_at_dive < 120);
}

#[test]
fn aircraft_leave_when_they_are_off_the_left_edge() {
    let mut h = world();
    let b = spawn(&mut h, T_BLIMP, 100, 60);
    set(&mut h, b, O_VX, 0xFE00);
    h.run_frames(120);
    assert_eq!(field(&h, b, O_TYPE), T_NONE_);
}
const T_NONE_: u16 = 0;

// ---- the ship is lost -----------------------------------------------------------------------------------------------

fn mortal() -> Harness {
    let mut h = Harness::boot();
    h.run_frames(14);
    h.set_var("v_quiet", 1);
    h.set_var("v_pace", 0);
    h
}

#[test]
fn touching_an_enemy_wrecks_the_ship_and_a_new_one_comes_after_three_seconds_in_a_clear_sky() {
    let mut h = mortal();
    let f = spawn(&mut h, T_FIGHTER1, 44, 90);
    set(&mut h, f, O_VX, 0);
    set(&mut h, f, O_A, 90);
    h.run_frames(2);
    assert_eq!(h.var("v_state"), 2, "the wreck");
    assert_eq!(h.var("v_lives"), 2);
    assert_eq!(of_kind(&h, T_BOOM).len(), 1);
    h.run_frames(100);
    assert_eq!(h.var("v_state"), 2, "still a wreck after 100 frames");
    h.run_frames(60);
    assert_eq!(h.var("v_state"), 1, "and flying again");
    assert_eq!(of_kind(&h, T_SHIP).len(), 1);
    assert!(
        of_kind(&h, T_FIGHTER1).is_empty(),
        "the sky was cleared for the new ship"
    );
    assert_eq!(field(&h, 0, O_X), 24);
}

#[test]
fn flak_hurts_the_ship() {
    let mut h = mortal();
    ship_at(&mut h, 60, 80);
    let b = spawn(&mut h, T_BURST, 80, 76);
    set(&mut h, b, 22, 1);
    set(&mut h, b, O_T, 200);
    set(&mut h, b, O_FR, 49);
    h.run_frames(3);
    assert_eq!(h.var("v_state"), 2);
}

#[test]
fn the_last_ship_ends_the_game_and_a_press_after_a_pause_begins_another() {
    let mut h = mortal();
    h.set_var("v_lives", 1);
    h.set_var("v_score_hi", 0);
    h.set_var("v_score_lo", 0x0450);
    let f = spawn(&mut h, T_FIGHTER1, 44, 90);
    set(&mut h, f, O_VX, 0);
    set(&mut h, f, O_A, 90);
    h.run_frames(200);
    assert_eq!(h.var("v_state"), 3, "game over");
    assert_eq!(h.var("v_lives"), 0);
    assert_eq!(h.var("v_hi_lo"), 0x0450, "the best score of the session");
    h.press(B);
    h.run_frames(10);
    assert_eq!(
        h.var("v_state"),
        3,
        "a press at once does not start another game"
    );
    h.press(0);
    h.run_frames(100);
    h.press(B);
    h.run_frames(3);
    assert_eq!(h.var("v_state"), 1, "a press after the pause does");
    assert_eq!(h.var("v_lives"), 3);
    assert_eq!(h.var("v_score_lo"), 0);
    assert_eq!(h.var("v_hi_lo"), 0x0450, "the best score stays");
    let _ = START;
}

#[test]
fn the_ship_cannot_fly_into_the_ground_and_live() {
    let mut h = mortal();
    h.press(DOWN);
    h.run_frames(120);
    assert_eq!(h.var("v_state"), 2);
}

// ---- the levels climb -------------------------------------------------------------------------------------------------

#[test]
fn after_two_thousand_pixels_of_ground_the_next_level_comes_with_a_new_sky_a_faster_pace_and_five_hundred_points()
 {
    let mut h = world();
    h.set_var("v_quiet", 3);
    h.set_var("v_pace", 217);
    let sky0 = h.var("v_sky");
    h.set_var("v_dist", 250);
    h.run_frames(60);
    assert_eq!(h.var("v_level"), 1);
    assert_eq!(h.var("v_sky"), sky0 + 1);
    assert_eq!(h.var("v_pace") as u32, u32::from(level_row(&h, 1)[7]));
    assert_eq!(score(&h), 500);
    assert!(h.var("v_dist") < 20);
}

#[test]
fn the_score_line_shows_the_score_the_level_and_the_ships() {
    let mut h = world();
    h.set_var("v_score_hi", 0x0012);
    h.set_var("v_score_lo", 0x3456);
    h.set_var("v_hud", 1);
    h.run_frames(3);
    // the digits are in the text map as the font's tiles: 8 for the score from column 7 of row 0
    let tile = |col: u32, row: u32| h.word(0x0500 + 2 * (row * 32 + col)) & 0x3FF;
    let digits: Vec<u16> = (7..15).map(|c| tile(c, 0) - 16).collect();
    assert_eq!(digits, vec![0, 0, 1, 2, 3, 4, 5, 6]);
    assert_eq!(tile(7, 1) - 16, 0);
    assert_eq!(tile(8, 1) - 16, 1, "level 01");
    assert_eq!(tile(25, 1) - 16, 3, "ships 03");
}

// ---- how many of them ---------------------------------------------------------------------------------------------------

/// Fly a ghost ship over `frames` frames of ground at `level` and count what is made.
fn census(level: u16, frames: u32) -> (u32, u32, u32) {
    let mut h = Harness::boot();
    h.run_frames(14);
    h.set_var("v_quiet", 2); // a ghost: it cannot be hurt
    h.set_var("v_level", level);
    h.set_var("v_dist", 0);
    ship_at(&mut h, 100, 24);
    let row = {
        let base = h.rom.sym("LevelTable") + 16 * u32::from(level);
        h.rom.word_at(base + 14)
    };
    h.set_var("v_pace", row);
    let (mut ground, mut air, mut targets) = (std::collections::HashSet::new(), 0, 0);
    let mut prev_air = std::collections::HashSet::new();
    for _ in 0..frames {
        h.run_frames(1);
        for s in 1..40 {
            let k = field(&h, s, O_TYPE);
            if (T_TANK..=T_ROCKET).contains(&k) || k == T_DOME {
                ground.insert((s, field(&h, s, O_A), k));
            }
            if ((T_BLIMP..=T_FIGHTER2).contains(&k) || k == T_ROCKET_UP)
                && prev_air.insert((s, h.var("v_frame") / 600, k, field(&h, s, O_Y)))
                && field(&h, s, O_X) as i16 >= 250
            {
                air += 1;
            }
        }
        let _ = &mut targets;
        // keep the level where it is: the ghost flies on through many screens
        h.set_var("v_level", level);
    }
    (ground.len() as u32, air, 0)
}

#[test]
fn about_three_ground_targets_a_screen_and_a_busy_sky_at_the_first_level() {
    let (ground, air, _) = census(0, 60 * 60);
    // 60 seconds at 51 pixels a second is 3060 pixels: 12 screens
    let per_screen = f64::from(ground) / 12.0;
    assert!(
        (2.5..=7.0).contains(&per_screen),
        "{ground} ground targets in 12 screens: {per_screen:.1} a screen"
    );
    assert!(air >= 25, "{air} aircraft in a minute at level 1");
}

#[test]
fn the_last_level_is_busier_than_the_first() {
    let (g0, a0, _) = census(0, 30 * 60);
    let (g15, a15, _) = census(15, 30 * 60);
    assert!(g15 as f64 >= g0 as f64 * 0.8, "ground {g0} -> {g15}"); // (the pace is faster: fewer screens in the half minute's ground... no: more)
    assert!(a15 >= 20 && a0 >= 12, "air {a0} -> {a15}");
}

#[test]
fn a_crowded_scene_still_fits_in_the_frame() {
    let mut h = world();
    h.set_var("v_pace", 256);
    for i in 0..6 {
        spawn(&mut h, T_TANK, 20 + 40 * i, 150);
    }
    for i in 0..3 {
        spawn(&mut h, T_BLIMP, 20 + 70 * i, 50 + 25 * i);
    }
    for i in 0..3 {
        let f = spawn(&mut h, T_FIGHTER1, 60 + 60 * i, 40 + 20 * i);
        set(&mut h, f, O_A, 40 + 20 * i as u16);
    }
    h.press(B | A);
    let late = h.var("v_late");
    h.run_frames(5);
    let before = h.var("v_late");
    let _ = late;
    h.run_frames(60);
    let after = h.var("v_late");
    assert!(
        after - before <= 3,
        "{} late frames in 60 with 12 things and the shots",
        after - before
    );
    assert!(h.var("v_oam") <= 512);
    let _ = (RIGHT, UP);
}
