mod ambient_recorder 'crates/ambient-recorder/justfile'

default:
    @just --list

# Prepare development dependencies
setup:
    rustup component add clippy rustfmt llvm-tools-preview
    command -v cargo-llvm-cov >/dev/null || cargo install --locked cargo-llvm-cov
    just native-deps
    cargo fetch --locked

native-deps:
    just ambient_recorder native-deps

build:
    bash scripts/cargo.sh build --package ambient-recorder-cli --release --bin ambient-recorder
    mkdir -p bin
    cp target/release/ambient-recorder bin/ambient-recorder
    if test "$(uname -s)" = Darwin; then codesign --force --sign - bin/ambient-recorder && codesign --verify --strict bin/ambient-recorder; fi

# Build, sign, verify and package the native macOS architecture as a release archive.
package version: build
    bash scripts/package-release.sh "{{ version }}"

# Build, sign, and register an ambient-recorder development override.
dev-bootstrap $dotfiles_dir=(env("HOME") / ".dotfiles"):
    base="$(git describe --tags --abbrev=0 --match 'v[0-9]*' 2>/dev/null || echo v0.0.0)" && revision="$(git rev-parse --short HEAD)" && RECORDER_VERSION="999.0.0-dev--${base#v}+$revision" just build
    bun run scripts/devBootstrap.ts

test-bootstrap:
    bun test ./scripts/devBootstrap.test.ts

[private]
_test:
    bash scripts/cargo.sh test --package ambient-recorder-cli --all-targets

[private]
_lint:
    bash scripts/cargo.sh clippy --package ambient-recorder-cli --all-targets -- -D warnings

[private]
_fmt:
    cargo fmt --package ambient-recorder-cli -- --check

# Report this CLI package separately from its internal crate.
coverage:
    mkdir -p .tmp
    bash scripts/cargo.sh llvm-cov --package ambient-recorder-cli --exclude-from-report ambient-recorder --all-targets --fail-under-lines 90 --fail-under-functions 90 --json --output-path .tmp/coverage-final.json

check: _fmt _lint _test coverage
    just ambient_recorder check

run *args:
    bash scripts/cargo.sh run --package ambient-recorder-cli --bin ambient-recorder -- {{ args }}

run-ai *args:
    AGENT=1 bash scripts/cargo.sh run --package ambient-recorder-cli --bin ambient-recorder -- {{ args }}

test: _test
    just ambient_recorder test

lint: _lint
    just ambient_recorder lint

fmt: _fmt
    just ambient_recorder fmt-check

# Remove ignored, reinstallable outputs and expired scratch files
clean:
    #!/bin/sh
    set -eu
    git config --no-includes --file .cleanup --list >/dev/null
    targets=$(git config --no-includes --file .cleanup --get-all clean.path) || test "$?" -eq 1
    printf '%s\n' "$targets" | while IFS= read -r target; do
        case "$target" in
            '') continue ;;
            /*|../*|*/../*|*/..|..|.|./*|*/./*) exit 1 ;;
            */) [ -d "$target" ] && [ ! -L "${target%/}" ] || continue ;;
            *) [ -f "$target" ] && [ ! -L "$target" ] || continue ;;
        esac
        git --literal-pathspecs clean -fdX -- "$target"
    done
    if [ -d .tmp ] && [ ! -L .tmp ] && git check-ignore -q -- .tmp/; then
        find .tmp -xdev -mindepth 1 -maxdepth 1 -type f -mtime +0 -ctime +0 \
            -exec git --literal-pathspecs clean -fX -- {} +
    fi
