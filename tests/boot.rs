//! Phase 0: the cartridge builds, has a valid header, boots, shows its backdrop colour and keeps counting frames.
use bomber_snes::asm::build_rom;
use bomber_snes::harness::Harness;

#[test]
fn the_header_is_a_valid_lorom_header() {
    let rom = build_rom(&[]).unwrap().bytes;
    assert!(
        rom.len().is_power_of_two() && rom.len() >= 32 * 1024,
        "size {}",
        rom.len()
    );
    assert_eq!(&rom[0x7FC0..0x7FC6], b"BOMBER");
    assert_eq!(rom[0x7FD5] & 0x0F, 0, "LoROM, slow");
    let (sum, comp) = (
        u16::from_le_bytes([rom[0x7FDE], rom[0x7FDF]]),
        u16::from_le_bytes([rom[0x7FDC], rom[0x7FDD]]),
    );
    assert_eq!(sum ^ comp, 0xFFFF, "the checksum and its complement");
    let real: u32 = rom.iter().map(|&b| u32::from(b)).sum();
    assert_eq!(real as u16, sum, "the checksum is of this image");
    // the reset vector points into the program
    let reset = u16::from_le_bytes([rom[0x7FFC], rom[0x7FFD]]);
    assert_eq!(u32::from(reset), build_rom(&[]).unwrap().sym("Reset"));
}

#[test]
fn it_boots_to_the_backdrop_colour_and_counts_frames() {
    let mut h = Harness::boot();
    h.run_frames(14); // (clearing 128 KiB of work RAM and 64 KiB of video RAM by DMA takes about three frames, and making the first screen of ground three more)
    assert!(
        h.var("v_frame") >= 5,
        "frames counted: {}",
        h.var("v_frame")
    );
    // the backdrop is the sky (a colour for each line, Phase 1): the same all along a line, and not black
    assert_eq!(h.pixel(10, 60), h.pixel(250, 60), "the backdrop");
    assert_ne!(h.pixel(10, 60), 0);
    assert_eq!(h.pixel(250, 220), h.pixel(3, 220));
    let n = h.var("v_frame");
    h.run_frames(60);
    assert_eq!(h.var("v_frame") - n, 60, "one interrupt a frame");
    assert_eq!(h.c.snes.ppu.brightness(), 15);
    assert!(!h.c.snes.ppu.forced_blank());
}

#[test]
fn work_ram_is_cleared_and_the_pad_is_read() {
    let mut h = Harness::boot();
    h.run_frames(14);
    assert_eq!(
        h.var("v_state"),
        1,
        "the game starts itself, until the title comes first (Phase 6)"
    );
    assert_eq!(h.var("v_pad"), 0);
    h.press(0x8100); // B and Right
    h.run_frames(3);
    assert_eq!(h.var("v_pad"), 0x8100, "the pad as the program read it");
    assert_eq!(
        h.var("v_padnew") & 0x8100,
        0,
        "no new press after the first frame"
    );
}
