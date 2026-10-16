#!/bin/sh
# Source test: a QQ / WeChat bulletin published while that App has never
# connected skips the object-graph walk, the identity challenge and the
# unread queue; a connected App keeps the existing queued lookup.
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
python3 - "$MF_ROOT" <<'PY'
import pathlib, sys
r = pathlib.Path(sys.argv[1])
s = (r / 'SmallWindow/Interaction/MFNotificationSmallWindowController.m').read_text()
start = s.index('- (void)observePublishedBulletin:(id)bulletin')
body = s[start:s.index('\n- (', start + 10)]
gate = body.index('hasLiveClientGenerationForBundleIdentifier:sectionIdentifier]')
register = body.index('MFNotificationConversationReferenceResolve(')
queue = body.index('[self.unreadQueue enqueueBundle:')
assert gate < register < queue, 'the client-generation gate runs before the challenge and the queue'
assert 'skipped=no-client-generation' in body[gate:register] and 'return;' in body[gate:register]
transport = (r / 'QuickReply/MFPlatformQuickReplyTransport.m').read_text()
start = transport.index('+ (BOOL)hasLiveClientGenerationForBundleIdentifier:')
predicate = transport[start:transport.index('\n}\n', start)]
assert 'MFPlatformIsUUID(state.generation)' in predicate and 'NSThread.isMainThread' in predicate
print('PASS notification unread gate: no client generation, no challenge or queued lookup; connected Apps unchanged')
PY
