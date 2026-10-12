#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d /private/tmp/mf-rounded-icons.XXXXXX)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
xcrun --sdk macosx clang -fobjc-arc -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics -framework ImageIO \
    "$ROOT/tools/render_settings_icons.m" -o "$TMP/renderer"
"$TMP/renderer" "$ROOT/prefs/Artwork" "$TMP/icons"
python3 "$ROOT/tests/MFSettingsEntryTests.py"
