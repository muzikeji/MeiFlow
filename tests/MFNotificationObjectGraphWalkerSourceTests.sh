#!/bin/sh
# Audit R29 (2026-10-22): the notification object graph is walked by one
# breadth-first walker (QuickReply/Shared/MFNotificationObjectGraph.h). The section
# lookup, the identity candidates and the identity envelope keep their own
# caps, leaf rules and bookkeeping in a visit block and own no queue or
# visited set of their own.
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
fail() { echo "MFNotificationObjectGraphWalkerSourceTests failed: $1" >&2; exit 1; }
require() { grep -Fq -- "$2" "$1" || fail "$3"; }
# The walker itself (once per object, enqueue refusals, depth gate, stop signal)
# is behavior-tested by MFNotificationObjectGraphWalkerTests (2026-10-27).
for f in Notification/MFNotificationSmallWindowController.m Notification/MFNotificationIdentityCandidates.m QuickReply/Shared/MFNotificationIdentityEnvelope.m; do
    require "$MF_PROJECT_DIR/$f" 'MFNotificationObjectGraphWalk(' "$f does not use the shared walker"
    ! grep -q 'NSHashTable \*visited' "$MF_PROJECT_DIR/$f" || fail "$f keeps a visited set of its own"
    ! grep -q 'NSMutableArray<NSDictionary<NSString \*, id> \*> \*queue\|NSMutableArray<id> \*queue' "$MF_PROJECT_DIR/$f" || fail "$f keeps a queue of its own"
done
require "$MF_PROJECT_DIR/Notification/MFNotificationSmallWindowController.m" 'MFNotificationObjectGraphWalk(rootObject, 28, NSUIntegerMax,' 'the section lookup lost its 28-node cap'
require "$MF_PROJECT_DIR/Notification/MFNotificationIdentityCandidates.m" 'MFWeChatNotificationMaximumNodeCount, MFWeChatNotificationMaximumDepth,' 'the candidates lost their caps'
require "$MF_PROJECT_DIR/QuickReply/Shared/MFNotificationIdentityEnvelope.m" 'MFNotificationEnvelopeMaximumNodeCount, MFNotificationEnvelopeMaximumDepth,' 'the envelope lost its caps'
require "$MF_PROJECT_DIR/QuickReply/Shared/MFNotificationIdentityEnvelope.m" 'if (!enqueueChild(child, nil)) {' 'the envelope must mark truncation when the queue is full'
echo 'MFNotificationObjectGraphWalkerSourceTests passed'
