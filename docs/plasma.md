# Plasma 6 panel meter

This optional applet is separate from the desktop's tray icon. It uses the same
Rust CLI and local database. A dashboard process is unnecessary. It needs
Plasma 6, `kpackagetool6`, the Plasma5Support QML module with the executable
data engine, and the SQLite command-line tool. On a system without that module,
use the Qt quick view instead.

## Install and remove

Build both debug executables as shown in the [README](../README.md). From
the repository root, run `./plasma/install.sh` without elevated privileges.
The script creates `~/.local/libexec/usagenlightening` and installs the
applet through KPackage. It refuses to replace an existing binary directory.
It does not edit the panel layout or restart the shell.

1. Right-click your Plasma panel and enter edit mode.
2. Open **Add Widgets**, search for **UsagEnlightening** and drag it onto the panel.
3. Click the capsule. The preferred popup size is 418 × 472 logical pixels.
   Plasma chooses the position and available size. A bottom panel normally opens
   toward the desktop above it. The active theme and compositor affect transparency.

Remove the widget from the panel, then run
`kpackagetool6 --type Plasma/Applet --remove org.usagenlightening.meter`.
Remove just the installed `UsagEnlightening` and `usagenlightening` binaries
from the directory above after checking its contents. Rebuild and reinstall
to update. Removing the applet leaves your local usage history intact.

## Reading the display

On loading, every five minutes and on explicit refresh, the applet runs
the backend's local refresh operation for the selected period. It displays
the latest available UTC bucket. The panel tubes show input and output as
shares of known input plus output. These are recorded volumes, not remaining
subscription quotas. The breakdown uses each group's share of that same total.
A dash means unavailable and ≥ marks a subtotal. A failed refresh retains the
last successful result and displays a warning. Model and harness names are
rendered as plain text and never inserted in shell commands.

The two executable paths are fixed. The period argument is restricted to
`day`, `week` or `month`. The widget does not read raw conversations. See
[usage collection](backend.md) for the adapters and database location.

## Development

```sh
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software qmltestrunner -input plasma/tests
```

The preview in the README uses the production QML components and synthetic
counters from the test fixture. It illustrates placement and is independent
of the user's live shell. The fixture is outside the installable applet.
