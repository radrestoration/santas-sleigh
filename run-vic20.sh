#!/bin/bash -e
# Runs the VIC-20 version in VICE (xvic). Doesn't build anything: it runs the disc
# found next to this script (a release zip) or in build/ (make vic).
# Tool paths: tools.cfg next to this script, if there (tools.cfg.tmpl).
cd "$(dirname "$0")"
[ -f tools.cfg ] && . ./tools.cfg
XVIC=${XVIC:-xvic}
XVIC=${XVIC/#\~/$HOME}

DISC=
for f in santa-vic.d64 build/santa-vic.d64; do
    [ -f "$f" ] && { DISC="$PWD/$f"; break; }
done
if [ -z "$DISC" ]; then
    echo "no santa-vic.d64 here or in build/ - run make vic"
    exit 1
fi

exec "$XVIC" -ntsc -memory none -autostart "$DISC"
