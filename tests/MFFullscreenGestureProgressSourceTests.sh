#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SOURCE="$MF_ROOT/SmallWindow/Service/MFSmallWindowService+FullscreenHandoff.inc"
RECOGNIZER="$MF_ROOT/SmallWindow/Interaction/MFFullscreenShrinkGestureRecognizer.m"
rg -n 'displayVelocity' "$SOURCE" >/dev/null
rg -n 'MFSmallWindowInteractiveTrackingProgress' "$SOURCE" >/dev/null
rg -n 'fullscreen-shrink-progress|rawProgress|easedProgress' "$RECOGNIZER" >/dev/null
echo "MFFullscreenGestureProgressSourceTests passed"
