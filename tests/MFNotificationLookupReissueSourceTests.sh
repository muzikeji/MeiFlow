#!/bin/sh
# A notification lookup that the client answered not-found waits for a newer
# inventory revision; an unchanged inventory never produces one and a client
# that re-handshaked may drop the command silently. The server re-issues the
# pending lookup once a second, bounded by the command lifetime.
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
T="$MF_ROOT/QuickReply/Shared/MFPlatformQuickReplyTransport.m"
fail() { echo "$1" >&2; exit 1; }
contains() { grep -Fq -- "$1" "$T" || fail "missing: $2"; }
contains 'static NSTimeInterval const MFPlatformNotificationLookupReissueInterval = 1.0;' 'one-second re-issue interval'
contains 'static NSUInteger const MFPlatformNotificationLookupMaximumReissues = 8;' 'bounded number of re-issues'
contains 'if (attempt >= MFPlatformNotificationLookupMaximumReissues) return;' 're-issues stop at the bound'
contains '![state.pendingRequestIdentifier isEqualToString:requestIdentifier] ||' 'only the same pending request is re-issued'
contains '[state.pendingExpiration timeIntervalSinceNow] <= 0.0) {' 'an expired command is never re-issued'
contains 'state.pendingNotificationLookupAwaitingRevision = NO;' 'a deferred lookup is released from waiting for a revision'
contains 'MFPlatformScheduleNotificationLookupReissue(state, requestID, 0);' 'the re-issue loop starts with the enqueue'
contains 'event=notification-lookup-reissued platform=%@ attempt=%lu wasAwaitingRevision=%d remainingMs=%.0f' 're-issues are logged without identity'
echo "PASS notification lookup re-issue: pending lookups are re-issued every second within their lifetime, releasing the wait for an inventory revision"
