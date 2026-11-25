#!/bin/sh
# A notification lookup that the client answered not-found waits for a newer
# inventory revision; an unchanged inventory never produces one and a client
# that re-handshaked may drop the command silently. The server re-issues the
# pending lookup once a second, bounded by the command lifetime.
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
# 2026-11-25 audit D24: the transport is a wire header, a server and a client unit.
T=$(mktemp /private/tmp/mf-transport-text.XXXXXX)
trap 'rm -f "$T"' EXIT HUP INT TERM
sh "$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)/materialize_transport_text.sh" > "$T"
fail() { echo "$1" >&2; exit 1; }
contains() { grep -Fq -- "$1" "$T" || fail "missing: $2"; }
contains 'static NSTimeInterval const MFPlatformNotificationLookupReissueInterval = 1.0;' 'one-second re-issue interval'
contains 'static NSUInteger const MFPlatformNotificationLookupMaximumReissues = 8;' 'bounded number of re-issues'
# The re-issue itself -- the same request about a second later, released from
# waiting for a revision, never after expiry -- is behavior-tested in
# MFQuickReplyTransportBoundaryTests (MFAssertQQLookupReissueBoundary, 2026-10-27);
# only the two constants stay pinned here.
echo "PASS notification lookup re-issue: the interval and the bound are the documented constants"
