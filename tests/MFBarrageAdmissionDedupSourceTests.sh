#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SRC="$ROOT/Barrage/MFBarrageController.m"
fail() { echo "MFBarrageAdmissionDedupSourceTests failed: $1" >&2; exit 1; }
awk '/MFNotificationEvent \*event = self.queuedEvents.firstObject;/{start=NR}
     /if \(rootView == nil \|\| hostWindow == nil\)/{host=NR}
     /\[self\.queuedEvents removeObjectAtIndex:0\];/{if (NR < host) bad=1}
     END{if (!start || !host || bad) exit 1}' "$SRC" || fail "a fresh event must remain queued until host admission"
awk '/\[self\.recentEventIdentifiers addObject:event.eventIdentifier\]/{dedup=NR}
     /prepareForegroundOverlayView/{host=NR}
     END{if (!dedup || !host || dedup < host) exit 1}' "$SRC" || fail "dedup must be recorded after host admission"
echo "MFBarrageAdmissionDedupSourceTests passed"
