#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
PRESENTER="$MF_ROOT/SmallWindow/Presentation/MFSmallWindowShellPresenter.m"
HANDOFF="$MF_ROOT/SmallWindow/Service/MFSmallWindowService+FullscreenHandoff.inc"
TRANS="$MF_ROOT/SmallWindow/Scene/MFWorkspaceHandoffTransaction.m"
VISUAL="$MF_ROOT/SmallWindow/Presentation/MFSmallWindowVisualTransition.m"
LIFECYCLE="$MF_ROOT/SmallWindow/Service/MFSmallWindowService+Lifecycle.inc"

# Fullscreen must preserve the curved content card and must not detach the
# floating host until a visible target surface is ready after owner adoption.
if rg -n '(^|[[:space:]])(source|target)\.cornerRadius[[:space:]]*=[[:space:]]*0' "$PRESENTER"; then
  echo "fullscreen corner radius must not be forced to zero" >&2
  exit 1
fi
rg -n 'presentationReadiness|targetSurfaceReady|layerCount' "$HANDOFF" >/dev/null
rg -n 'closeAfterWorkspaceCommitWithCompletion' "$HANDOFF" >/dev/null
rg -n 'lightweight-progress|displayVelocity|trackingProgress|easedProgress' "$PRESENTER" >/dev/null
rg -n 'initialVelocity|settleToProgress:.*initialVelocity' "$PRESENTER" "$HANDOFF" "$TRANS" "$VISUAL" >/dev/null
rg -n 'releaseVelocity' "$PRESENTER" "$LIFECYCLE" >/dev/null
echo "MFFullscreenVisualHandoffSourceTests passed"
