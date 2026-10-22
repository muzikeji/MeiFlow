#!/bin/sh
# Audit R29 (2026-10-22): the notification object graph is walked by one
# breadth-first walker (QuickReply/MFNotificationObjectGraph.h). The section
# lookup, the identity candidates and the identity envelope keep their own
# caps, leaf rules and bookkeeping in a visit block and own no queue or
# visited set of their own.
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
fail() { echo "MFNotificationObjectGraphWalkerSourceTests failed: $1" >&2; exit 1; }
require() { grep -Fq -- "$2" "$1" || fail "$3"; }
MF_GRAPH="$MF_PROJECT_DIR/QuickReply/MFNotificationObjectGraph.h"
require "$MF_GRAPH" 'static inline NSUInteger MFNotificationObjectGraphWalk(' 'the walker is missing'
require "$MF_GRAPH" 'NSHashTableObjectPointerPersonality' 'the walker must dedupe by pointer identity'
require "$MF_GRAPH" 'if (child == nil || child == object || queue.count >= maxNodes) {' 'enqueue must refuse nil, the node itself and a full queue'
require "$MF_GRAPH" 'if (!visit(object, path, depth, depth < maxDepth, enqueue)) {' 'the depth gate and the stop signal are missing'
for f in SmallWindow/Interaction/MFNotificationSmallWindowController.m SmallWindow/Interaction/MFNotificationIdentityCandidates.m QuickReply/MFNotificationIdentityEnvelope.m; do
    require "$MF_PROJECT_DIR/$f" 'MFNotificationObjectGraphWalk(' "$f does not use the shared walker"
    ! grep -q 'NSHashTable \*visited' "$MF_PROJECT_DIR/$f" || fail "$f keeps a visited set of its own"
    ! grep -q 'NSMutableArray<NSDictionary<NSString \*, id> \*> \*queue\|NSMutableArray<id> \*queue' "$MF_PROJECT_DIR/$f" || fail "$f keeps a queue of its own"
done
require "$MF_PROJECT_DIR/SmallWindow/Interaction/MFNotificationSmallWindowController.m" 'MFNotificationObjectGraphWalk(rootObject, 28, NSUIntegerMax,' 'the section lookup lost its 28-node cap'
require "$MF_PROJECT_DIR/SmallWindow/Interaction/MFNotificationIdentityCandidates.m" 'MFWeChatNotificationMaximumNodeCount, MFWeChatNotificationMaximumDepth,' 'the candidates lost their caps'
require "$MF_PROJECT_DIR/QuickReply/MFNotificationIdentityEnvelope.m" 'MFNotificationEnvelopeMaximumNodeCount, MFNotificationEnvelopeMaximumDepth,' 'the envelope lost its caps'
require "$MF_PROJECT_DIR/QuickReply/MFNotificationIdentityEnvelope.m" 'if (!enqueueChild(child, nil)) {' 'the envelope must mark truncation when the queue is full'
echo 'MFNotificationObjectGraphWalkerSourceTests passed'
