#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d /private/tmp/mf-spacing.XXXXXX)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
cc -Wall -Wextra -Werror "$ROOT/SmallWindow/Geometry/MFSmallWindowPresentationGeometry.c" \
    "$ROOT/SmallWindow/Geometry/MFSmallWindowStartupRoleGeometry.c" \
    "$ROOT/tests/MFSmallWindowLandscapeLayoutTests.c" -o "$TMP/spacing"
"$TMP/spacing"
cc -Wall -Wextra -Werror "$ROOT/SmallWindow/Geometry/MFSmallWindowPresentationGeometry.c" \
    "$ROOT/tests/MFSmallWindowPresentationGeometryTests.c" -o "$TMP/presentation"
"$TMP/presentation"
cc -Wall -Wextra -Werror "$ROOT/SmallWindow/Geometry/MFSmallWindowPresentationGeometry.c" \
    "$ROOT/SmallWindow/Geometry/MFSmallWindowLandscapeWorkspaceGeometry.c" \
    "$ROOT/tests/MFSmallWindowLandscapeWorkspaceGeometryTests.c" -o "$TMP/workspace"
"$TMP/workspace"
