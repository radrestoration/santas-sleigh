#!/bin/bash -e
# Runs the C64 version in VICE (x64sc). Doesn't build anything: it runs the disc
# found next to this script (a release zip) or in build/ (make c64).
# Tool paths: tools.cfg next to this script, if there (tools.cfg.tmpl).
cd "$(dirname "$0")"
[ -f tools.cfg ] && . ./tools.cfg
X64SC=${X64SC:-x64sc}
X64SC=${X64SC/#\~/$HOME}

DISC=
for f in santa.d64 build/santa.d64; do
    [ -f "$f" ] && { DISC="$PWD/$f"; break; }
done
if [ -z "$DISC" ]; then
    echo "no santa.d64 here or in build/ - run make c64"
    exit 1
fi

exec "$X64SC" -ntsc -autostart "$DISC"
