#pragma once
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// The child selectors every walk of a notification object graph follows from
// a bulletin / request / presenter object (audit R29). Three walks share
// them: MFNotificationSectionIdentifierFromObject (section lookup, exactly
// these seven), MFResolveNotificationIdentityEnvelope (adds context and
// userInfo) and the notification identity candidates (adds notification,
// context, defaultAction and userInfo).
static inline NSArray<NSString *> *MFNotificationObjectGraphChildSelectors(void) {
    return @[
        @"notificationRequest", @"request", @"bulletin",
        @"bulletinRequest", @"notificationContent", @"content",
        @"representedObject"
    ];
}

// The walk itself (audit R29, 2026-10-22): breadth-first with a
// pointer-identity visited set, at most `maxNodes` nodes dequeued and queued,
// `childrenAllowed` NO once `depth` reaches `maxDepth`. The visit block owns
// everything else — which children to enqueue (through `enqueue`, which
// answers NO for nil, the node itself or a full queue), which objects are
// leaves, what to record — and returns NO to stop. Returns the visited count.
typedef BOOL (^MFNotificationObjectGraphEnqueue)(id _Nullable child, NSString * _Nullable path);
typedef BOOL (^MFNotificationObjectGraphVisit)(id object, NSString *path, NSUInteger depth,
                                               BOOL childrenAllowed, MFNotificationObjectGraphEnqueue enqueue);
static inline NSUInteger MFNotificationObjectGraphWalk(id _Nullable root, NSUInteger maxNodes, NSUInteger maxDepth,
                                                       MFNotificationObjectGraphVisit visit) {
    if (root == nil || maxNodes == 0) {
        return 0;
    }
    NSMutableArray<NSDictionary<NSString *, id> *> *queue = [NSMutableArray arrayWithObject:@{
        @"object": root, @"path": @"root", @"depth": @0
    }];
    NSHashTable *visited = [NSHashTable hashTableWithOptions:NSHashTableObjectPointerPersonality];
    NSUInteger visitedCount = 0;
    for (NSUInteger index = 0; index < queue.count && index < maxNodes; index += 1) {
        NSDictionary<NSString *, id> *entry = queue[index];
        id object = entry[@"object"];
        NSString *path = entry[@"path"];
        NSUInteger depth = [entry[@"depth"] unsignedIntegerValue];
        if (object == nil || [visited containsObject:object]) {
            continue;
        }
        [visited addObject:object];
        visitedCount += 1;
        MFNotificationObjectGraphEnqueue enqueue = ^BOOL(id child, NSString *childPath) {
            if (child == nil || child == object || queue.count >= maxNodes) {
                return NO;
            }
            [queue addObject:@{@"object": child, @"path": childPath ?: @"", @"depth": @(depth + 1)}];
            return YES;
        };
        if (!visit(object, path, depth, depth < maxDepth, enqueue)) {
            break;
        }
    }
    return visitedCount;
}

NS_ASSUME_NONNULL_END
