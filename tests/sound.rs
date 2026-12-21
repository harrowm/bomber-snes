//! Phase 7: the sound. The driver is the SPC700's program (src/spc/driver.s); these tests look at what the emulator's audio chip
//! does: the voices that are sounding, the pitches they are given, the samples that come out, and the driver's own variables.
use bomber_snes::harness::Harness;

const B: u16 = 0x8000;

// the driver's direct page (see driver.s)
const TUNE: usize = 0x0A;
const SPEED: usize = 0x0D;
const PLAYING: usize = 0x0F;
const CH_PTR_L: usize = 0x10;
const CH_PTR_H: usize = 0x15;
const KEY: usize = 0x40;
const LEVEL: usize = 0x41;
const MUTE: usize = 0x42;

const CMD_STOP: u8 = 0x21;
const CMD_LEVEL: u8 = 0x22;
const CMD_MUTE: u8 = 0x23;
const CMD_GAME: u8 = 0x24;

fn ram(h: &Harness, a: usize) -> u8 {
    h.c.snes.apu.io.ram[a]
}

/// The voices that can be heard: an envelope above nothing, and a volume. (A voice goes on running silently when a note ends: the
/// driver sets its volume to 0.)
fn active(h: &Harness) -> [bool; 8] {
    std::array::from_fn(|v| {
        h.c.snes.apu.io.dsp.voices[v].env > 16 && h.c.snes.apu.io.dsp_regs[v * 16] != 0
    })
}

fn pitch(h: &Harness, v: usize) -> u16 {
    let r = &h.c.snes.apu.io.dsp_regs;
    u16::from(r[v * 16 + 2]) | u16::from(r[v * 16 + 3] & 0x3F) << 8
}

fn pitch_of(note: i32) -> u16 {
    (2f64.powf((f64::from(note) - 69.0) / 12.0) * 440.0 * 4.096).round() as u16
}

/// The program at the title, its music started.
fn title() -> Harness {
    let mut h = Harness::boot();
    h.run_frames(40);
    h
}

/// Silence: the music stopped and the tail of whatever was sounding gone.
fn quiet() -> Harness {
    let mut h = title();
    h.sound(CMD_STOP, 0);
    h.run_frames(60);
    h.audio();
    h
}

#[test]
fn the_driver_is_uploaded_whole_and_runs_and_the_title_tune_is_playing() {
    let h = title();
    let image = std::fs::read(env!("CARGO_MANIFEST_DIR").to_owned() + "/dist/spc.bin").unwrap();
    assert!(
        image.len() > 6000,
        "the driver and its data: {} bytes",
        image.len()
    );
    assert_eq!(
        &h.c.snes.apu.io.ram[0x200..0x200 + image.len()],
        &image[..],
        "every byte arrived"
    );
    assert_eq!(ram(&h, PLAYING), 1);
    assert_eq!(ram(&h, TUNE), 0, "the title's tune");
    assert_eq!(ram(&h, SPEED), 13);
}

#[test]
fn the_pitch_table_is_the_formula_for_every_note() {
    let h = title();
    let sym =
        std::fs::read_to_string(env!("CARGO_MANIFEST_DIR").to_owned() + "/dist/spc.sym").unwrap();
    let addr = sym
        .lines()
        .find_map(|l| {
            l.strip_suffix(" PitchTab")
                .and_then(|a| u32::from_str_radix(&a[3..], 16).ok())
        })
        .unwrap() as usize;
    for n in 0..104 {
        let got = u16::from(ram(&h, addr + 2 * n)) | u16::from(ram(&h, addr + 2 * n + 1)) << 8;
        assert_eq!(got, pitch_of(n as i32), "note {n}");
    }
    assert_eq!(pitch_of(69), 1802, "A above middle C: 440 Hz");
}

#[test]
fn the_title_march_uses_all_five_parts_and_none_of_the_effect_voices() {
    let mut h = title();
    let mut seen = [0u32; 8];
    for _ in 0..1500 {
        h.run_frames(1);
        for (v, a) in active(&h).iter().enumerate() {
            seen[v] += u32::from(*a);
        }
    }
    for (v, s) in seen.iter().enumerate().take(5) {
        assert!(
            *s > 30,
            "voice {v} sounded in only {s} of 1500 frames: {seen:?}"
        );
    }
    assert_eq!(
        &seen[5..],
        &[0, 0, 0],
        "the effect voices are silent: {seen:?}"
    );
}

#[test]
fn the_game_tune_has_all_five_parts_and_the_arpeggio_comes_in_on_the_second_time_round() {
    let mut h = title();
    h.sound(CMD_GAME, 0);
    h.run_frames(5);
    assert_eq!(ram(&h, TUNE), 1);
    // the first eight bars have no arpeggio (a bar is 16 steps of 8 ticks: 1.06 s)
    let mut arp_early = 0;
    for _ in 0..400 {
        h.run_frames(1);
        arp_early += u32::from(active(&h)[3]);
    }
    let mut arp_late = 0;
    for _ in 0..1000 {
        h.run_frames(1);
        arp_late += u32::from(active(&h)[3]);
    }
    assert!(arp_early < 20, "{arp_early}");
    assert!(arp_late > 150, "{arp_late}");
}

#[test]
fn notes_are_the_pitches_of_the_score_and_the_level_moves_the_key_and_the_tempo() {
    let mut h = title();
    h.sound(CMD_GAME, 0);
    h.run_frames(4);
    // the first lead note of the game tune is A4 (MIDI 69)
    assert_eq!(pitch(&h, 0), pitch_of(69));
    assert_eq!(ram(&h, KEY), 0);
    assert_eq!(ram(&h, SPEED), 10);
    // level 8: two steps up, a key two semitones a step, and the tune two ticks a step quicker
    h.sound(CMD_LEVEL, 8);
    h.run_frames(2);
    assert_eq!(ram(&h, LEVEL), 8);
    assert_eq!(ram(&h, KEY), 4);
    assert_eq!(ram(&h, SPEED), 8);
    h.sound(CMD_GAME, 0);
    h.run_frames(4);
    assert_eq!(pitch(&h, 0), pitch_of(69 + 4), "A4 four semitones up");
    // and no further than six semitones and three ticks, however high the level
    h.sound(CMD_LEVEL, 15);
    h.run_frames(2);
    assert_eq!(ram(&h, KEY), 6);
    assert_eq!(ram(&h, SPEED), 7);
}

#[test]
fn the_title_tune_goes_round_and_round() {
    let mut h = title();
    let mut best = 0;
    let mut wraps = 0;
    let mut last = 0u16;
    for _ in 0..2200 {
        h.run_frames(1);
        let p = u16::from(ram(&h, CH_PTR_L)) | u16::from(ram(&h, CH_PTR_H)) << 8;
        if p < last {
            wraps += 1;
        }
        last = p;
        best = best.max(p);
        assert_eq!(ram(&h, PLAYING), 1);
        assert_eq!(ram(&h, TUNE), 0);
    }
    assert!(
        wraps >= 1,
        "the 16 bars (about 28 s) came round at least once in 37 s"
    );
}

// ---- the effects --------------------------------------------------------------------------------------------------------

/// (command, how many layers, the quietest it may be (peak), the longest it may last in frames)
const EFFECTS: [(u8, usize, u16, u32); 7] = [
    (1, 3, 8000, 24),  // fire
    (2, 2, 4000, 30),  // bomb
    (3, 3, 8000, 40),  // explosion
    (4, 3, 8000, 20),  // a hit that does not destroy
    (5, 3, 12000, 60), // the ship
    (6, 2, 6000, 40),  // a rocket going up
    (9, 2, 4000, 16),  // a shell
];

#[test]
fn every_effect_is_loud_layered_and_ends() {
    for (id, layers, loud, longest) in EFFECTS {
        let mut h = quiet();
        h.sound(id, 0);
        let (mut peak, mut most) = (0u16, 0usize);
        let mut last_loud = 0;
        for f in 0..120 {
            h.run_frames(1);
            let (p, _) = h.audio();
            peak = peak.max(p);
            if p > 300 {
                last_loud = f;
            }
            most = most.max(active(&h)[5..].iter().filter(|a| **a).count());
        }
        assert!(peak >= loud, "effect {id}: peak {peak}, wanted {loud}");
        assert_eq!(most, layers, "effect {id}: {most} layers at once");
        assert!(
            last_loud <= longest,
            "effect {id} lasted {last_loud} frames, at most {longest}"
        );
        assert!(
            !active(&h).iter().any(|a| *a),
            "effect {id}: a voice is left sounding"
        );
        let (p, _) = h.audio();
        assert!(p < 50, "effect {id}: still {p} after two seconds");
    }
}

#[test]
fn effects_stand_out_from_the_music() {
    let mut h = title();
    h.run_frames(60);
    h.audio();
    h.run_frames(20);
    let (_, music) = h.audio();
    h.sound(3, 0);
    h.run_frames(10);
    let (_, with) = h.audio();
    assert!(
        with > music * 1.5,
        "an explosion over the music: {with:.0} against {music:.0}"
    );
}

#[test]
fn an_effect_takes_its_voices_and_the_music_goes_on() {
    let mut h = title();
    h.sound(1, 0);
    let mut parts = 0u32;
    for _ in 0..8 {
        h.run_frames(1);
        let a = active(&h);
        if a[5] && a[6] && a[7] && (a[0] || a[1] || a[2]) {
            parts += 1;
        }
    }
    assert!(parts >= 1, "the gun and the music sound together");
    assert_eq!(ram(&h, PLAYING), 1);
}

#[test]
fn the_same_effect_twice_in_a_row_sounds_twice() {
    let mut h = quiet();
    h.sound(4, 0);
    h.run_frames(40);
    h.audio();
    h.sound(4, 0);
    h.run_frames(5);
    let (p, _) = h.audio();
    assert!(p > 6000, "the second hit is heard: {p}");
}

// ---- the short tunes ------------------------------------------------------------------------------------------------------

#[test]
fn the_start_fanfare_leads_into_the_game_tune() {
    let mut h = title();
    h.sound(8, 0);
    h.run_frames(4);
    assert_eq!(ram(&h, TUNE), 2, "the fanfare");
    let mut ended = false;
    for _ in 0..400 {
        h.run_frames(1);
        if ram(&h, TUNE) == 1 {
            ended = true;
            break;
        }
    }
    assert!(ended, "then the game's tune");
    assert_eq!(ram(&h, PLAYING), 1);
}

#[test]
fn the_extra_ship_jingle_breaks_in_and_gives_the_tune_back_where_it_was() {
    let mut h = title();
    h.sound(CMD_GAME, 0);
    h.run_frames(200);
    let at = u16::from(ram(&h, CH_PTR_L)) | u16::from(ram(&h, CH_PTR_H)) << 8;
    h.sound(7, 0);
    h.run_frames(4);
    assert_eq!(ram(&h, TUNE), 3, "the jingle");
    let mut back = false;
    for _ in 0..400 {
        h.run_frames(1);
        if ram(&h, TUNE) == 1 {
            back = true;
            break;
        }
    }
    assert!(back, "the game's tune is back");
    let now = u16::from(ram(&h, CH_PTR_L)) | u16::from(ram(&h, CH_PTR_H)) << 8;
    assert!(
        now >= at && now < at + 120,
        "the tune goes on near where it was, not from the start: {at:04x} then {now:04x}"
    );
    assert_eq!(ram(&h, PLAYING), 1);
}

#[test]
fn the_game_over_sting_plays_and_then_the_music_stops() {
    let mut h = title();
    h.sound(CMD_GAME, 0);
    h.run_frames(30);
    h.sound(10, 0);
    h.run_frames(4);
    assert_eq!(ram(&h, TUNE), 4);
    h.run_frames(900);
    assert_eq!(ram(&h, PLAYING), 0, "silence");
    h.run_frames(60);
    h.audio();
    h.run_frames(30);
    let (p, _) = h.audio();
    assert!(p < 50, "{p}");
}

#[test]
fn select_mutes_and_unmutes_everything() {
    let mut h = title();
    h.run_frames(30);
    h.audio();
    h.sound(CMD_MUTE, 0);
    h.run_frames(10);
    h.audio();
    h.sound(3, 0); // even an explosion
    h.run_frames(20);
    let (p, _) = h.audio();
    assert_eq!(ram(&h, MUTE), 1);
    assert_eq!(p, 0, "nothing is heard when muted");
    h.sound(CMD_MUTE, 0);
    h.run_frames(30);
    let (p, _) = h.audio();
    assert_eq!(ram(&h, MUTE), 0);
    assert!(p > 3000, "and it is back: {p}");
}

#[test]
fn the_music_alone_does_not_clip_and_has_a_steady_loudness() {
    let mut h = title();
    h.run_frames(20);
    h.audio();
    let mut rms = vec![];
    for _ in 0..20 {
        h.run_frames(30);
        let (p, r) = h.audio();
        assert!(p < 30000, "the music peaks at {p}");
        rms.push(r);
    }
    let (lo, hi) = (
        rms.iter().cloned().fold(f64::MAX, f64::min),
        rms.iter().cloned().fold(0.0, f64::max),
    );
    assert!(
        lo > 3000.0 && hi < 12000.0,
        "loudness between {lo:.0} and {hi:.0}"
    );
}

// ---- the program's use of it ----------------------------------------------------------------------------------------------

#[test]
fn the_game_asks_for_the_title_tune_the_fanfare_the_gun_and_the_level() {
    let mut h = title();
    assert_eq!(ram(&h, TUNE), 0);
    h.start_game();
    h.run_frames(4);
    assert!(
        ram(&h, TUNE) == 2 || ram(&h, TUNE) == 1,
        "the fanfare or the tune after it"
    );
    h.run_frames(500);
    assert_eq!(ram(&h, TUNE), 1);
    assert_eq!(ram(&h, LEVEL), 0);
    // fire: the effect voices sound
    h.set_var("v_quiet", 3);
    h.press(B);
    let mut layers = 0;
    for _ in 0..12 {
        h.run_frames(1);
        layers = layers.max(active(&h)[5..].iter().filter(|a| **a).count());
    }
    h.press(0);
    assert_eq!(layers, 3, "the gun is three layers");
    // the level goes to the driver
    h.set_var("v_level", 5);
    h.set_var("v_dist", 250);
    h.run_frames(60);
    assert_eq!(ram(&h, LEVEL), 6, "the next level reached the driver");
}

#[test]
fn losing_the_ship_sounds_and_game_over_plays_its_sting() {
    let mut h = Harness::boot();
    h.start_game();
    h.run_frames(30);
    h.set_var("v_quiet", 1);
    h.set_var("v_lives", 1);
    h.press(0x0400); // down, into the ground
    let mut death_layers = 0;
    for _ in 0..200 {
        h.run_frames(1);
        death_layers = death_layers.max(active(&h)[5..].iter().filter(|a| **a).count());
        if h.var("v_state") == 3 {
            break;
        }
    }
    assert_eq!(death_layers, 3, "the ship's destruction");
    assert_eq!(h.var("v_state"), 3);
    h.run_frames(4);
    assert_eq!(ram(&h, TUNE), 4, "the game over sting");
}
