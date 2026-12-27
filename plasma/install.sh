#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
set -eu
cd "$(dirname "$0")/.."
dest="$HOME/.local/libexec/usagenlightening"
backend=target/debug/usagenlightening
gui=build/UsagEnlightening
for program in kpackagetool6 sqlite3; do
    command -v "$program" >/dev/null || { echo "Missing $program" >&2; exit 1; }
done
for binary in "$backend" "$gui"; do
    test -x "$binary" && test -f "$binary" || { echo "Build $binary first." >&2; exit 1; }
done
if [ -e "$dest" ] || [ -L "$dest" ]; then
    echo "Refusing to overwrite $dest. Move the previous installation first." >&2
    exit 1
fi
umask 077
mkdir -p "$HOME/.local/libexec"
mkdir "$dest"
trap 'rm -f "$dest/usagenlightening" "$dest/UsagEnlightening"; rmdir "$dest"' EXIT
install -m 755 "$backend" "$gui" "$dest/"
kpackagetool6 --type Plasma/Applet --install "$PWD/plasma/package"
trap - EXIT
echo "In Edit Mode, choose Add Widgets, then drag UsagEnlightening to your panel."
