---
created_on: 2026-10-14 19:05
last_modified: 2026-11-30 13:45
status: current
---

# ambient-recorder

This repository contains the Rust implementation of `ambient-recorder` (the last Go revision is on the `go-legacy` branch): the CLI and its internal `crates/ambient-recorder` package in one Cargo workspace for native capture, recording, private identity and service control.

## Commands

- Prepare dependencies: `just setup`.
- Prepare native codecs: `just native-deps`.
- Build: `just build`, producing `bin/ambient-recorder`.
- Run: `just run <args>` or `just run-ai <args>`.
- Test: `just test`.
- Lint: `just lint`.
- Format check: `just fmt`.
- Complete gate: `just check`.
- Package a verified macOS archive in `dist/`: `just package <version>`.
- Register a signed local build with dotfiles: `just dev-bootstrap [dotfiles-directory]`; its script tests: `just test-bootstrap`.

Development requires Rust 1.98+, Cargo, just, a C compiler, libclang, pkg-config and make. Coverage requires cargo-llvm-cov and LLVM tools. Native codec preparation downloads checksum-verified Opus/libopusenc into `crates/ambient-recorder/.cache/native`. Tests supply controlled PCM and local service subprocesses; they require no microphone access. Preserve system temporary-directory defaults through Cargo wrappers so socket fixtures work from long checkout paths.

## Contracts

- Consult applicable skills before changes. Scope formatting to this package and its workspace members. External libraries resolve from pinned GitHub revisions.
- `skill` prints the fixed install pointer in both modes; the binary never embeds `skills/ambient-recorder/SKILL.md`. Update that skill and its metadata with every command, flag, default, environment, output or side-effect change. Keep the live-tree interface test and generated help alerts complete.
- Keep `config print-file` and `recording print-dir` to one path plus a newline in both modes; `recording print-file` lists every open source file, one per line, and rejects stale snapshots.
- Route every path printed to stdout or stderr through `ambient_recorder::display`, which folds the home directory from `HOME` to `~` on whole segments. Daily diagnostics, command logs, plists, subprocess arguments and live identity keep absolute paths.
- Preserve on-disk and wire formats across releases: source file names, `.recording.current` JSON, `.recording.lock` and segment `flock` ownership, `log.nljson` field names and order, the launchd plist, the private identity endpoint and its JSON. A newer executable must interoperate with a recorder or service file left by an older one.
- Record each microphone channel and playback in separate mono files with a shared timestamp and rotation. Channels appearing mid-segment are padded from the group's start; disappearing channels stay silent until rotation.
- Run `output.on_close_command` serially outside capture, once per nonempty file whose finalization succeeded, with literal arguments and a bounded process group. Shutdown waits for the queue while pulsing the watchdog.
- Config keys match case-insensitively and unknown keys fail. `config.example.toml` documents every setting and must decode to the defaults.
- Parse offline arguments and metadata before resolving paths or configuration. Explicit CLI overrides use Clap value provenance, so parser defaults never overwrite TOML.
- Keep recording on its calling thread; native capture objects are not moved to Tokio's generic blocking pool. Separate Tokio workers service the private identity endpoint.
- Preserve invalid UTF-8 diagnostic bytes while folding valid text spans.
- Mac builds embed `Info.plist`, target macOS 14.2 and ad-hoc sign the final binary. Releases contain only macOS archives named `ambient-recorder_<version>_darwin_<arch>.tar.gz` plus `checksums.txt`. A cross-typecheck does not verify linking, TCC permission identity, capture or launchd runtime behavior.
- Keep reusable audio/service implementation in `crates/ambient-recorder`. Its package coverage gate covers those sources; CLI coverage explicitly reports this package's sources.

## Boundaries

- For executable behavior changes, add or update meaningful behavioral tests and apply the coverage scope and metrics in the `programming` skill. `just coverage` and the internal package's coverage recipe enforce both thresholds. Do not waive existing gates. Keep disposable red/green evidence in `.tmp` and retained reports in ignored `.state`.
- Before running a check, compare its source, test, fixture, configuration, toolchain and embedded-document inputs with the changed files. Skip unchanged-input checks and report why; run checks whose inputs changed or are uncertain. Never bypass hooks, CI or required gates.
- Use controlled audio and local process/socket fixtures by default. Live microphone capture and changes to the user's login service require explicit authorization.
- Never publish releases, tags, packages or production deployments without explicit user authorization.
- Persist standing rules in place; keep progress, test outcomes and handoffs outside this file.
