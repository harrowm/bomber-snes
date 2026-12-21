//! The pictures for the README: `make screenshots` (this test writes them to docs/img; it also checks each is a real picture).
use bomber_snes::harness::Harness;

fn at_page(n: u16) -> Harness {
    let mut h = Harness::boot();
    h.run_frames(60);
    while h.var("v_page") != n || h.var("v_state") != 0 {
        h.run_frames(5);
    }
    h.run_frames(150);
    h
}

fn varied(h: &Harness) -> bool {
    let mut colours = std::collections::HashSet::new();
    for y in (0..224).step_by(3) {
        for x in (0..256).step_by(3) {
            colours.insert(h.pixel(x, y));
        }
    }
    colours.len() > 20
}

#[test]
fn the_pictures_of_the_readme() {
    for (n, name) in [(0, "controls"), (1, "ground"), (2, "air"), (3, "scores")] {
        let h = at_page(n);
        assert!(varied(&h), "{name}");
        h.shot(format!("docs/img/{name}.png"));
    }
    // a game in flight: some enemies, the ship and the shots
    let mut h = Harness::boot();
    h.start_game();
    h.set_var("v_quiet", 2);
    h.press(0x8080); // fire and bomb
    h.run_frames(500);
    assert!(varied(&h));
    h.shot("docs/img/game.png");
    h.set_var("v_level", 5);
    h.set_var("v_dist", 250);
    h.run_frames(900);
    h.shot("docs/img/game2.png");
}
