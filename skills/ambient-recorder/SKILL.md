---
name: ambient-recorder
description: Use when operating ambient-recorder to record audio, configure microphone preferences, inspect inputs, or manage its background service.
author: alexgorbatchev
metadata:
  created_on: 2026-10-01 22:02
  last_modified: 2026-12-16 05:43
  status: current
---

Recording needs macOS 14.2 or later and a microphone; elsewhere only commands that open no capture
work. Audio stays on the Mac unless `output.on_close_command` runs a program that uploads it.

```sh
AGENT=1 ambient-recorder microphone list
AGENT=1 ambient-recorder config init
AGENT=1 ambient-recorder recording start
```

List inputs and their stable `uid:<UID>` selectors, create and edit the TOML, then record once in the
foreground so macOS asks for microphone and system audio recording permission. Ctrl-C or SIGTERM
finalizes the active files. Configuration is read once at startup; restart to apply edits.

## Commands

Groups (`ambient-recorder`, `ambient-recorder config`, `ambient-recorder microphone`,
`ambient-recorder recording`, `ambient-recorder service`) print help. Leaf commands take no
positional arguments; results go to stdout, usage and failures to stderr.

- `ambient-recorder config init` creates the default TOML (0600) and prints `config=<path>`; it
  refuses to replace an existing file.
- `ambient-recorder config print-file` prints the selected config path and a newline without parsing
  it; a missing file exits 1 with empty stdout.
- `ambient-recorder microphone list` lists inputs (name, UID, default status, connection, type,
  maker, model) without opening capture; agent mode prints one key/value line each.
- `ambient-recorder recording start` captures every input channel of the selected microphone and the
  computer's playback into separate mono Ogg Opus files. It holds an exclusive lock on the output
  directory, so only one recorder (foreground or service) can use a directory.
- `ambient-recorder recording print-dir` prints the resolved recording directory.
- `ambient-recorder recording print-file` prints every open source file, one per line (exit 1 if none);
  stale snapshots after a crash are rejected. An open file does not prove audio is arriving.
- `ambient-recorder service print` prints the launchd plist; `ambient-recorder service install`,
  `ambient-recorder service start`, `ambient-recorder service stop`,
  `ambient-recorder service restart`, `ambient-recorder service status` and
  `ambient-recorder service uninstall` manage the LaunchAgent (see below).

Printed paths fold the home directory to `~` (whole segments only); expand it before passing a path
to a tool that does not. Files, plists and subprocess arguments keep absolute paths.

## Flags

Explicit flags override TOML, which overrides built-in defaults.

| Scope | Flag | Type | Default | Behavior |
| :--- | :--- | :--- | :--- | :--- |
| `all` | `--config` | `path` | `""` | TOML path; empty selects `$XDG_CONFIG_HOME/ambient-recorder/config.toml`. A named file must exist for recording, service print and service install. Other service operations use the saved plist. |
| `all` | `--help`, `-h` | `bool` | `false` | Print help. |
| `ambient-recorder` | `--version`, `-v` | `bool` | `false` | Print the raw version and a newline. |
| `ambient-recorder recording start` | `--output` | `path` | `""` | Recording directory; empty inherits `output.dir` or the default. |
| `ambient-recorder recording print-file` | `--output` | `path` | `""` | Directory to inspect; an explicitly empty value fails. |
| `ambient-recorder recording start` | `--bitrate` | `int64` | `32000` | Bits/second per mono file, 6000..128000. |
| `ambient-recorder recording start` | `--complexity` | `int64` | `2` | Opus effort, 0..10. |
| `ambient-recorder recording start` | `--sync-interval` | `duration` | `5s` | Positive interval for syncing audio and logs to disk. |
| `ambient-recorder service print` | `--output` | `path` | `""` | Recording directory pinned in the generated plist. |
| `ambient-recorder service install` | `--output` | `path` | `""` | Recording directory pinned in the installed plist; TOML is unchanged. |
| `ambient-recorder service status` | `--details` | `bool` | `false` | Append native launchctl diagnostics. |

## Environment and exit codes

- `AGENT`: 1, true or yes (trimmed, case-insensitive) selects agent output; `COLUMNS` sets human help
  width.
- `XDG_CONFIG_HOME` (default `$HOME/.config`) and `XDG_DATA_HOME` (default `$HOME/.local/share`;
  recordings go to its `ambient-recorder`) select config and data locations; `HOME` is the fallback.
- `NO_COLOR` (nonempty) or `TERM=dumb` disables human log colors.
- `AMBIENT_RECORDER_SERVICE_SOCKET` is set by generated plists to a private socket the recorder serves
  status on; leave it unset for foreground recording.

Argument, configuration, fatal startup and cleanup errors exit 1; normal completion or cancellation
exits 0. Capture failures, including missing permissions, are logged and retried while recording
continues. A 90-second watchdog exits 2 for supervisor recovery. Errors start with `[ERROR]`
(human) or `ERR:` (agent). Recording logs INFO/WARN/ERROR to stderr (newline-delimited JSON in agent
mode) and full diagnostics to the daily `log.nljson`.

## Configuration

```toml
[input]
microphones = ["LG Ultra*", "!Virtual*", "*"]

[output]
dir = "recordings"
bitrate = 32000
complexity = 2
sync_interval = "5s"
on_close_command = []
```

Unknown keys and invalid values fail. Relative paths resolve against the working directory and `~`
stays literal, so use absolute paths for background recording.

`input.microphones` lists selectors from highest to lowest priority: exact names, `*` wildcard
patterns (case-sensitive), or `uid:<UID>`. A `!` prefix excludes, overriding every positive match.
`*` tries the macOS default input first; an implicit final `*` keeps unlisted inputs. Higher-priority
inputs are switched to when they appear; an input with no frames for five seconds is deferred for
30 seconds. Switching keeps the current files and can leave a capture gap.

`output.on_close_command` is an executable plus literal arguments, run once per finalized nonempty
file with `{file}` (absolute `.opus` path) and `{stem}` (path without `.opus`) substituted. It runs
serially with the recorder's environment and PATH (a service loads no shell startup files), writes
output to `{stem}.command.log`, is killed after ten minutes, and is never retried. For example, with
DEEPGRAM_API_KEY in the environment:

```toml
[output]
on_close_command = ["deepgram-transcribe", "transcript", "create", "{file}", "--no-trim-silence", "--output", "{stem}.md"]
```

## Recordings

Files are mono 48 kHz Ogg Opus named `YYYY/MM/DD/HH-MM-SS.000000000-<source>.opus` in local time,
with sources `mic-1`, `mic-2`, ... (device channels, not speakers) and `playback`; diagnostics go to
`YYYY/MM/DD/log.nljson`. Groups rotate together each hour. Retention is unlimited. A crash can lose
up to the sync interval of audio; sleep, full disks, missing permissions and downtime leave gaps, so
check the daily log for gaps inside files.

## Background service

Put the executable at its permanent path and grant permissions in a foreground run first. Run service
commands as the logged-in user, never with sudo.

```sh
ambient-recorder service install
ambient-recorder service status --details
ambient-recorder service restart
```

- install writes `~/Library/LaunchAgents/com.alexgorbatchev.ambient-recorder.plist` with the absolute
  executable, config and recording directory, creates a default TOML if absent, and starts recording.
  It refuses an existing plist.
- start and restart refresh the saved executable to the invoked one; restart rereads TOML. Changing
  the recording directory or config path needs uninstall then install.
- stop disables login startup and unloads the job (SIGTERM finalizes files); uninstall also removes
  the plist. Both keep TOML and recordings.
- status reports installed and loaded state, CLI and running versions, plist, recording directory,
  config, current files and microphone, with `paths_source` `live`, `saved` or `unavailable`. Agent
  mode prints one line: `installed=<bool> loaded=<bool> cli_version=... service_version=... plist=...
  output_dir=... config_path=... current_files=... paths_source=... microphone=...`. An unloaded job
  reports `not running`. None of these values prove audio capture is healthy.

The agent runs only in the logged-in GUI session (not during sleep or before login) and restarts
after five seconds when it exits. When it does not record, check macOS Background Items settings,
capture permissions under launchd, and `log.nljson` plus `supervisor.stderr.log` in the output
directory.

## Generated commands

`ambient-recorder skill` prints the Skills CLI install command and skill URL;
`ambient-recorder skill install <dir>` fetches this skill with Git into `<dir>/ambient-recorder`,
refusing an existing one. `ambient-recorder help [command]` prints command help.
`ambient-recorder completion` prints group help; `ambient-recorder completion bash`,
`ambient-recorder completion fish`, `ambient-recorder completion powershell` and
`ambient-recorder completion zsh` print a script.
Each takes `--no-descriptions` (bool, default false) to omit descriptions.

## Contributing fixes

When you verify a bug in this tool or a mismatch between this skill and the tool, fix it in
<https://github.com/alexgorbatchev/ambient-recorder-cli-rust> with a regression test that fails without the fix, and open a
pull request. Use a minimal sanitized reproduction; keep raw logs, transcripts, credentials, private
endpoints and caller data out of the pull request.
