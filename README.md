# UsagEnlightening

**0.1.0 · GPL-3.0-only · local development preview**

Review local coding-agent activity by date, harness and model. The floating capsule and the tray open a translucent quick view. Select **Open dashboard** for history and settings. The tray is optional. Reports come from local files and remain available offline.

## Build and run on Linux

Use a current stable Rust toolchain, CMake 3.21+, a C++17 compiler, Ninja, Qt 6.8+ development files with Quick, Controls, Dialogs, Widgets and Test, plus the SQLite 3 command-line shell with JSON output and safe mode. Run from this repository's root.

```sh
cargo build --locked
cmake -S . -B build -DBUILD_TESTING=ON
cmake --build build --parallel 2
./build/UsagEnlightening
```

The desktop launches this project's Rust executable directly. Keep both components in the layout above or install them side by side.

## Add the Plasma 6 panel meter

After the build above, run `./plasma/install.sh` as your desktop user. Open
the panel's **Edit Mode → Add Widgets**, search for **UsagEnlightening** and
place it on the panel. Click the meter to switch between daily, weekly and
monthly usage, or group by model. Plasma anchors the popup to the panel edge.
See [installation, privacy and removal](docs/plasma.md).

![Plasma panel and popup rendering with synthetic counters](docs/panel.png)

## Read a report

The desktop refreshes on launch. To check an isolated empty workspace first, run:

```sh
sandbox=$(mktemp -d)
HOME="$sandbox" USAGENLIGHTENING_DB="$sandbox/test.sqlite3" USAGENLIGHTENING_HOME="$sandbox" ./target/debug/usagenlightening refresh
```

Run `./target/debug/usagenlightening report week` to query the normal local database. Pick `day`, `week` or `month` for UTC buckets. A dash means unavailable. A lower bound indicates partial coverage. Input and output are reported separately from cached and reasoning counters. The charts do not estimate cost or add those counters a second time.

Supported sources include Codex, Claude Code, Gemini CLI, OpenCode and opt-in Aider analytics. Formats and available counters differ. The local database contains usage metadata and should be treated as private.

[Adapter and storage reference](docs/backend.md) · [Dashboard, tray and desktop support](docs/desktop.md)

## Verify

```sh
cargo test --locked
cargo fmt --all -- --check
cargo clippy --locked --all-targets -- -D warnings
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software ctest --test-dir build --output-on-failure
```

See [CI](.github/workflows/ci.yml) for the clean build and dependency checks.

## Project information

[Roadmap](ROADMAP.md) · [Changes](CHANGELOG.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [Community](CODE_OF_CONDUCT.md)

SPDX-License-Identifier: GPL-3.0-only

The project is distributed under the [full GPL-3.0-only license](LICENSE). See [third-party notices](docs/THIRD_PARTY.md) for dependency terms.
