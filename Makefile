# Gate: everything that must pass before a commit.
.PHONY: check test unit fmt clippy rom run
ASM ?= $(shell command -v as65c816 2>/dev/null || echo $(HOME)/as65c816/target/release/as65c816)
SRC := $(wildcard src/snes/*.s) $(wildcard src/snes/*/*.s) $(wildcard src/snes/assets/*.inc)

check: fmt clippy unit test
fmt:
	cargo fmt --all --check
	$(ASM) fmt --dotless --check $(wildcard src/snes/*.s) $(wildcard src/snes/*/*.s) $(wildcard tests/fixtures/*.s)
clippy:
	cargo clippy --all-targets -- -D warnings
unit:
	@for f in $(wildcard tests/fixtures/*_tests.s); do $(ASM) test $$f || exit 1; done
test:
	cargo test

dist/bomber.sfc: $(SRC)
	mkdir -p dist
	$(ASM) build src/snes/main.s --no-project --format snes --map lorom --title "BOMBER" --symbols dist/bomber.sym -o $@
rom: dist/bomber.sfc

# Run it in the emulator's window (needs its GUI build)
run: rom
	cd ../snes-rs && cargo run --release -- $(CURDIR)/dist/bomber.sfc
