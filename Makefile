# Gate: everything that must pass before a commit.
.PHONY: check test unit fmt clippy rom run screenshots
ASM ?= $(shell command -v as65c816 2>/dev/null || echo $(HOME)/as65c816/target/release/as65c816)
SRC := $(wildcard src/snes/*.s) $(wildcard src/snes/*/*.s) $(wildcard src/snes/assets/*.inc)

check: fmt clippy unit test
fmt:
	cargo fmt --check
	$(ASM) fmt --dotless --check $(wildcard src/snes/*.s) $(wildcard src/snes/*/*.s) $(wildcard src/snes/assets/*.inc) src/spc/driver.s tests/fixtures/*.s
clippy:
	cargo clippy --all-targets -- -D warnings
unit:
	@for f in $(wildcard tests/fixtures/*_tests.s); do $(ASM) test $$f || exit 1; done
test:
	cargo test

dist/spc.bin: src/spc/driver.s $(wildcard src/spc/data/*.inc)
	mkdir -p dist
	$(ASM) build src/spc/driver.s --no-project --format bin --symbols dist/spc.sym -o $@

dist/bomber.sfc: $(SRC) dist/spc.bin
	mkdir -p dist
	$(ASM) build src/snes/main.s --no-project --format snes --map lorom --title "BOMBER" --chipset ram-battery --ram-kib 2 --symbols dist/bomber.sym -o $@
rom: dist/bomber.sfc

# Run it in the emulator's window (needs its GUI build)
run: rom
	cd ../snes-rs && cargo run --release -- $(CURDIR)/dist/bomber.sfc

# What the generators write is run through the assembler's formatter, as `make check` expects.
.PHONY: assets
assets:
	python3 tools/gen_assets.py src/snes/assets
	$(ASM) fmt --dotless --force --write src/snes/assets/*.inc
	rm -rf tools/__pycache__

screenshots:
	cargo test --test screens
