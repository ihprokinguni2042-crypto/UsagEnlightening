# Linux desktop

UsagEnlightening includes a full dashboard, a system tray menu, a floating capsule, and a 420 × 460 quick usage window. The Rust CLI reads supported harnesses and owns the usage database. The desktop runs the CLI locally through QProcess and displays the resulting aggregates.

## Build and run

Install CMake 3.21+, a C++17 compiler, and Qt 6.5+ with Widgets, QML, Quick, and Quick Controls. Development builds with CTest also need Qt Test. The CLI requires Rust to build and the `sqlite3` executable at runtime. See [the backend guide](backend.md) for harness support and data storage.

```sh
cargo build
cmake -S . -B build
cmake --build build
./build/UsagEnlightening
```

CMake builds the desktop independently of Cargo. The desktop looks for `usagenlightening` beside its executable, in `target/debug` or `target/release` under the executable directory and its parent, and finally on `PATH`. Use an explicit path for an out-of-tree build:

```sh
./build/UsagEnlightening --backend /path/to/usagenlightening
```

## Quick usage and tray

A left-click on the tray icon or floating capsule opens the quick usage window. Use **Day**, **Week**, or **Month** to see the latest bucket at that resolution. Each row identifies the harness and model. Violet and coral tubes show reported input and output, using the largest reported row as the common scale. Choose **Refresh** to collect recent activity or **Open dashboard** to explore its history and settings. Escape closes the quick usage window.

The capsule shows the latest daily bucket even when the quick window or dashboard displays a different resolution. Its two tracks scale input and output relative to the larger reported count. Drag to move the capsule where the compositor supports interactive window moves.

Use `--tray` to start with the dashboard closed when a tray is available. The tray menu opens quick usage and the dashboard, refreshes, toggles the capsule, and quits. Closing the dashboard keeps collection running while a tray is available. Without a tray, the dashboard opens normally and closing it exits the desktop.

On X11, the quick window opens above the tray icon when space permits, with its position constrained to the screen's available area. It uses the pointer at activation when the tray host supplies no geometry. On Wayland, the compositor chooses the location of the Qt top-level window. Layering, activation, and transparency also depend on compositor support.

## Dashboard and preferences

- **Overview** shows recent usage and statistics for the most recent reported bucket. Switch between harness and model totals. Cached and reasoning counts have their own fields. The token total is reported input plus output.
- **History** lists the returned buckets at the selected resolution. Filter by UTC date, harness, or model. The table scrolls horizontally on narrower windows.
- **Settings** control the accent, glass opacity, capsule visibility, and refresh interval. **Reduce motion** freezes the wallpaper and disables the tube width transitions. Collection runs at launch. **Manual only** disables periodic collection.

Report dates use UTC. Weekly buckets start on Monday and monthly buckets on the first of the month. A dash marks an unavailable count and `≥` marks a subtotal with incomplete coverage. Missing dates appear as gaps. A failed refresh keeps loaded reports visible.

## Data handling

The desktop starts the CLI directly with a fixed argument list. Manual and automatic collection run `refresh`. Changing resolution runs `report day`, `report week`, or `report month`. A refresh updates the capsule, then reloads the selected resolution if needed.

The desktop keeps active reports in memory and uses Qt settings for preferences. Child process diagnostics stay out of the dashboard. Use the CLI directly to troubleshoot collection. The desktop stops a hung backend after 60 seconds and limits one report to 32 MiB of JSON.

## Tests and captures

```sh
ctest --test-dir build --output-on-failure
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software ./build/UsagEnlightening --smoke-test
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software ./build/UsagEnlightening --smoke-test --capture-dir /tmp/usagenlightening-frames
```

The bridge suite covers the report contract, exact integers, incomplete counts, timeline gaps, pair breakdowns, history filtering, process arguments and errors, isolated preferences, and screen-relative placement. The QML smoke test renders all three windows, switches dashboard tabs, and exercises the capsule action. It uses an embedded synthetic report and skips the backend, stored settings, and the tray host. Capture mode saves actual rendered PNGs of the dashboard, capsule, and quick usage window.
