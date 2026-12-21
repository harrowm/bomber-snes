//! Drives the `as65c816` command-line assembler to build the cartridge image.
//!
//! The binary is found through `$AS65C816`, else `as65c816` on the path, else the sibling checkout built in release mode
//! (`../as65c816/target/release/as65c816`). Building is by subprocess so the tests exercise exactly what the Makefile does.
use std::collections::HashMap;
use std::path::{Path, PathBuf};
use std::process::Command;

/// Where the assembler binary is.
pub fn assembler() -> PathBuf {
    if let Some(p) = std::env::var_os("AS65C816") {
        return p.into();
    }
    let on_path = std::env::var_os("PATH")
        .into_iter()
        .flat_map(|paths| std::env::split_paths(&paths).collect::<Vec<_>>())
        .map(|dir| dir.join("as65c816"))
        .find(|candidate| candidate.is_file());
    if let Some(found) = on_path {
        return found;
    }
    let sibling = root().join("../as65c816/target/release/as65c816");
    if sibling.exists() {
        return sibling;
    }
    "as65c816".into()
}

/// The root of this repository.
pub fn root() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR"))
}

/// A built cartridge: its image and its labels.
#[derive(Debug, Clone)]
pub struct Rom {
    pub bytes: Vec<u8>,
    pub symbols: HashMap<String, u32>,
}

impl Rom {
    /// The nearest label at or before an address, with how far past it: for messages about where the program was.
    pub fn label_before(&self, addr: u32) -> String {
        self.symbols
            .iter()
            .filter(|(_, a)| **a <= addr && **a >> 16 == addr >> 16)
            .max_by_key(|(_, a)| **a)
            .map_or("?".into(), |(n, a)| format!("{n}+{}", addr - a))
    }

    /// The address of a label (24 bits: bank and offset), e.g. `Reset` or `Main_Loop@wait`.
    pub fn sym(&self, name: &str) -> u32 {
        *self
            .symbols
            .get(name)
            .unwrap_or_else(|| panic!("no symbol {name}"))
    }
}

impl Rom {
    /// The byte the cartridge holds at a 24-bit LoROM address (bank, then an address of $8000 or more).
    pub fn at(&self, addr: u32) -> u8 {
        let (bank, off) = (addr >> 16 & 0x7F, addr & 0x7FFF);
        self.bytes[(bank * 0x8000 + off) as usize]
    }

    pub fn word_at(&self, addr: u32) -> u16 {
        u16::from(self.at(addr)) | u16::from(self.at(addr + 1)) << 8
    }
}

/// Build `src/snes/main.s` as a LoROM cartridge. `defines` are `-D NAME` options (a build flag such as `FPS_HUD`).
pub fn build_rom(defines: &[&str]) -> Result<Rom, String> {
    build_rom_from(&root().join("src/snes/main.s"), defines)
}

/// The same for any source file, e.g. a test fixture with its own `.org` lines.
pub fn build_rom_from(source: &Path, defines: &[&str]) -> Result<Rom, String> {
    build_spc()?;
    static N: std::sync::atomic::AtomicUsize = std::sync::atomic::AtomicUsize::new(0);
    let n = N.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
    let stem = source.file_stem().and_then(|s| s.to_str()).unwrap_or("out");
    let out =
        std::env::temp_dir().join(format!("bomber-snes-{}-{n}-{stem}.sfc", std::process::id()));
    let sym = out.with_extension("sym");
    let result = Command::new(assembler())
        .arg("build")
        .arg(source)
        .args([
            "--no-project",
            "--format",
            "snes",
            "--map",
            "lorom",
            "--title",
            "BOMBER",
            "--chipset",
            "ram-battery",
            "--ram-kib",
            "2",
        ])
        .args(defines.iter().flat_map(|d| ["-D", *d]))
        .arg("--symbols")
        .arg(&sym)
        .arg("-o")
        .arg(&out)
        .output()
        .map_err(|e| format!("cannot run the assembler: {e}"))?;
    if !result.status.success() {
        return Err(String::from_utf8_lossy(&result.stderr).into_owned());
    }
    let bytes = std::fs::read(&out).map_err(|e| e.to_string())?;
    let text = std::fs::read_to_string(&sym).map_err(|e| e.to_string())?;
    let mut symbols = HashMap::new();
    for line in text.lines() {
        if let Some((addr, name)) = line.split_once(' ')
            && let Some((bank, off)) = addr.split_once(':')
            && let (Ok(b), Ok(o)) = (u32::from_str_radix(bank, 16), u32::from_str_radix(off, 16))
        {
            symbols.insert(name.to_string(), b << 16 | o);
        }
    }
    let _ = std::fs::remove_file(&out);
    let _ = std::fs::remove_file(&sym);
    Ok(Rom { bytes, symbols })
}

/// The program's variables: the `name = $XX` lines of `src/snes/vars.s`, so the tests need no table of their own.
pub fn variables() -> HashMap<String, u32> {
    let text = std::fs::read_to_string(root().join("src/snes/vars.s")).expect("vars.s");
    let mut out = HashMap::new();
    for line in text.lines() {
        let code = line.split(';').next().unwrap_or("");
        if let Some((name, value)) = code.split_once('=')
            && let Some(hex) = value.trim().strip_prefix('$')
            && let Ok(v) = u32::from_str_radix(hex, 16)
        {
            out.insert(name.trim().to_string(), v);
        }
    }
    out
}

/// Assemble the sound driver (`src/spc/driver.s`, for the SPC700) to `dist/spc.bin`, which the cartridge includes. Built to a
/// private name and renamed, so that a test running beside this one never reads a half-written file.
pub fn build_spc() -> Result<(), String> {
    static N: std::sync::atomic::AtomicUsize = std::sync::atomic::AtomicUsize::new(0);
    let n = N.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
    let dist = root().join("dist");
    std::fs::create_dir_all(&dist).map_err(|e| e.to_string())?;
    let tmp = dist.join(format!("spc-{}-{n}.bin", std::process::id()));
    let sym = dist.join(format!("spc-{}-{n}.sym", std::process::id()));
    let result = Command::new(assembler())
        .arg("build")
        .arg(root().join("src/spc/driver.s"))
        .args(["--no-project", "--format", "bin", "--symbols"])
        .arg(&sym)
        .arg("-o")
        .arg(&tmp)
        .output()
        .map_err(|e| e.to_string())?;
    if !result.status.success() {
        return Err(String::from_utf8_lossy(&result.stderr).into_owned());
    }
    std::fs::rename(&tmp, dist.join("spc.bin")).map_err(|e| e.to_string())?;
    std::fs::rename(&sym, dist.join("spc.sym")).map_err(|e| e.to_string())?;
    Ok(())
}
