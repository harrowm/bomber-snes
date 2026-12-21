//! The promise of the project: the program is 16-bit only. A, X and Y are 16 bits wide from the `rep #$30` in `Reset` to the
//! end: no `sep`, no `.a8`/`.i8`, no `php`/`plp`, one `rep` and one `xce`. And the registers of the machine are only written
//! as the pairs they are (see `hw.s`): never a store to a register that wants one byte at a time, or two in a fixed order.
use bomber_snes::asm::root;

fn sources() -> Vec<(String, String)> {
    let mut out = vec![];
    for e in std::fs::read_dir(root().join("src/snes")).unwrap() {
        let p = e.unwrap().path();
        if p.extension().is_some_and(|x| x == "s") {
            out.push((
                p.file_name().unwrap().to_string_lossy().into_owned(),
                std::fs::read_to_string(&p).unwrap(),
            ));
        }
    }
    out
}

/// The instructions and directives of a file, comments and labels stripped, each as lower-case words.
fn statements(text: &str) -> Vec<(usize, Vec<String>)> {
    text.lines()
        .enumerate()
        .filter_map(|(n, l)| {
            let code = l.split(';').next().unwrap().trim();
            let code = code.rsplit_once(':').map_or(code, |(_, rest)| rest).trim();
            (!code.is_empty()).then(|| {
                (
                    n + 1,
                    code.split(|c: char| c.is_whitespace() || c == ',')
                        .filter(|w| !w.is_empty())
                        .map(str::to_lowercase)
                        .collect(),
                )
            })
        })
        .collect()
}

#[test]
fn nothing_ever_makes_a_register_8_bits_wide() {
    let (mut reps, mut xces) = (vec![], vec![]);
    for (file, text) in sources() {
        for (n, w) in statements(&text) {
            let op = w[0].trim_start_matches('.');
            assert!(op != "sep", "{file}:{n}: sep");
            assert!(
                op != "a8" && op != "i8",
                "{file}:{n}: {op} declares an 8-bit register"
            );
            assert!(
                !(op == "plp" || op == "php"),
                "{file}:{n}: php/plp can change the widths"
            );
            if op == "rep" {
                reps.push(format!("{file}:{n}: {w:?}"));
            }
            if op == "xce" {
                xces.push(format!("{file}:{n}"));
            }
        }
    }
    // the interrupt handler re-asserts the widths too (an interrupt does not change them, but it costs one instruction to say so)
    assert_eq!(
        reps.len(),
        2,
        "one rep at reset, one in the interrupt: {reps:?}"
    );
    assert!(reps.iter().all(|r| r.contains("#$30")), "{reps:?}");
    assert!(reps[0].contains("main.s"), "{reps:?}");
    assert_eq!(
        xces.len(),
        1,
        "one xce, into native mode at the start: {xces:?}"
    );
}

/// Registers that want a single byte, or two bytes in a fixed order, are never stored to by the program: the sprite table, the
/// colours, the tile data, the scroll registers and the work RAM port are filled by DMA, which writes them as they want.
#[test]
fn registers_that_want_bytes_are_only_filled_by_dma() {
    let denied = [
        "OAMDATA", "CGDATA", "VMDATAL", "VMDATAH", "WMDATA", "BG1HOFS", "BG1VOFS", "BG2HOFS",
        "BG2VOFS", "BG3HOFS", "BG3VOFS", "BG4HOFS", "BG4VOFS",
    ];
    for (file, text) in sources() {
        if file == "hw.s" {
            continue;
        }
        for (n, line) in text.lines().enumerate() {
            let code = line.split(';').next().unwrap();
            let words: Vec<&str> = code
                .split(|c: char| c.is_whitespace() || c == ',')
                .filter(|w| !w.is_empty())
                .collect();
            if let Some(op) = words.first()
                && ["sta", "stz", "stx", "sty"].contains(&op.to_lowercase().as_str())
                && let Some(target) = words.get(1)
            {
                assert!(
                    !denied.iter().any(|d| target.starts_with(d)),
                    "{file}:{}: a store to {target}: use DMA",
                    n + 1
                );
            }
        }
    }
}
