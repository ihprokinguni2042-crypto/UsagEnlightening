# UsagEnlightening 0.1.0 · Local verification

## Scope

The adapter SDK covers Codex, Claude Code, Gemini CLI, OpenCode and an opt-in Aider capture path. Deduplicated UTC reports include model, tool, subagent, cache and reasoning counts where available. The desktop provides history, a tray menu, a translucent capsule and a quick view. The optional Plasma widget places the meter on the panel.

**Stack** — Rust, SQLite CLI, Qt Quick, C++17, QML, Plasma 6 and a Python Aider hook.

[Source tree](../) · [Build prerequisites](../README.md) · [Tests](../tests/)

## Build and launch

From this repository root on Linux, with the prerequisites installed:

```sh
cargo build --locked
cmake -S . -B build -DBUILD_TESTING=ON
cmake --build build --parallel 2
./build/UsagEnlightening
```

For the separate Plasma 6 panel meter, follow [the installation guide](plasma.md).

## Verification

Eight Rust tests, three Python tests, two CTest targets and two panel scenarios passed. The separate KPackage smoke test read the expected counters. Formatting, Clippy and desktop QML lint passed.

Synthetic adapter data, duplicate events, SQLite privacy and WAL checks, CLI to Qt reporting, quick view and capsule rendering, Plasma click and aggregation tests, KPackage installation and a plasmawindowed run against isolated local data.

## Known limits

Harness formats change. Aider covers new non-streaming calls through the opt-in hook. Missing counters remain unavailable. Plasma placement and blur depend on the desktop. The installer and applet ran in a separate profile without changing a live panel. No GNOME Shell extension is included.

## Next work

- [ ] Add fixtures for new harness versions and support streamed Aider completions where reliable counters exist.
- [ ] Offer an explicit retention window and per-source controls in the desktop.
- [ ] Add a native GNOME Shell companion and a configurable refresh interval for the Plasma widget. Test bottom, side and floating panel geometry with real compositors.

## Publication status

Local source preview under [GPL-3.0-only](../LICENSE). The source tree includes
[dependency notices](THIRD_PARTY.md), contribution guidance and a CI workflow.
This record describes local testing. Check the Actions tab for hosted CI and
current dependency audit results. Version 0.1.0 is a development preview.
