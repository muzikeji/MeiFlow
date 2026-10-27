// The shared notification object-graph walker (QuickReply/Shared/
// MFNotificationObjectGraph.h, audit R29), exercised on a small object graph:
// breadth-first order, one visit per object (pointer identity, so a shared
// child and a cycle are visited once), the node cap on the queue, the depth
// gate handed to the visit block, enqueue refusing nil / the node itself / a
// full queue, the stop signal, and the seven child selectors every walk uses.
#import <Foundation/Foundation.h>
#include <assert.h>
#import "QuickReply/Shared/MFNotificationObjectGraph.h"

@interface MFWalkerNode : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, strong) NSMutableArray<MFWalkerNode *> *children;
@end
@implementation MFWalkerNode
+ (instancetype)named:(NSString *)name {
    MFWalkerNode *node = [self new];
    node.name = name;
    node.children = [NSMutableArray array];
    return node;
}
@end

static NSArray<NSString *> *MFWalk(MFWalkerNode *root, NSUInteger maxNodes, NSUInteger maxDepth,
                                   NSUInteger *visitedOut, NSMutableArray<NSString *> *paths,
                                   NSMutableArray<NSNumber *> *depthGates, NSUInteger stopAfter) {
    NSMutableArray<NSString *> *order = [NSMutableArray array];
    NSUInteger visited = MFNotificationObjectGraphWalk(root, maxNodes, maxDepth,
        ^BOOL(id object, NSString *path, NSUInteger depth, BOOL childrenAllowed,
              MFNotificationObjectGraphEnqueue enqueue) {
        MFWalkerNode *node = object;
        [order addObject:node.name];
        [paths addObject:[NSString stringWithFormat:@"%@@%lu", path, (unsigned long)depth]];
        [depthGates addObject:@(childrenAllowed)];
        if (childrenAllowed) {
            for (MFWalkerNode *child in node.children) {
                enqueue(child, [path stringByAppendingFormat:@".%@", child.name]);
            }
        }
        return order.count < stopAfter;
    });
    if (visitedOut) {
        *visitedOut = visited;
    }
    return order;
}

int main(void) {
    @autoreleasepool {
        // root -> a, b; a -> c; b -> c (shared); c -> root (cycle).
        MFWalkerNode *root = [MFWalkerNode named:@"root"];
        MFWalkerNode *a = [MFWalkerNode named:@"a"];
        MFWalkerNode *b = [MFWalkerNode named:@"b"];
        MFWalkerNode *c = [MFWalkerNode named:@"c"];
        [root.children addObjectsFromArray:@[a, b]];
        [a.children addObject:c];
        [b.children addObject:c];
        [c.children addObject:root];

        NSUInteger visited = 0;
        NSMutableArray<NSString *> *paths = [NSMutableArray array];
        NSMutableArray<NSNumber *> *gates = [NSMutableArray array];
        NSArray<NSString *> *order = MFWalk(root, 64, 8, &visited, paths, gates, NSUIntegerMax);
        assert(([order isEqualToArray:@[@"root", @"a", @"b", @"c"]]) && "breadth-first, each object once");
        assert(visited == 4 && "the visited count is the number of objects visited");
        assert(([paths isEqualToArray:@[@"root@0", @"root.a@1", @"root.b@1", @"root.a.c@2"]]) &&
               "the first enqueue of a shared child names its path; the cycle back to root is not revisited");
        assert(([gates isEqualToArray:@[@YES, @YES, @YES, @YES]]) && "below maxDepth children are allowed");

        // The depth gate: at depth == maxDepth the visit block is told not to descend.
        paths = [NSMutableArray array]; gates = [NSMutableArray array];
        order = MFWalk(root, 64, 1, &visited, paths, gates, NSUIntegerMax);
        assert(([order isEqualToArray:@[@"root", @"a", @"b"]]) && visited == 3 && "depth 1 nodes are visited but not expanded");
        assert(([gates isEqualToArray:@[@YES, @NO, @NO]]) && "childrenAllowed is NO once depth reaches maxDepth");

        // The node cap bounds the queue: with maxNodes 2 only root and a are ever queued.
        paths = [NSMutableArray array]; gates = [NSMutableArray array];
        order = MFWalk(root, 2, 8, &visited, paths, gates, NSUIntegerMax);
        assert(([order isEqualToArray:@[@"root", @"a"]]) && visited == 2 && "a full queue refuses further children");

        // The stop signal: returning NO ends the walk after that visit.
        paths = [NSMutableArray array]; gates = [NSMutableArray array];
        order = MFWalk(root, 64, 8, &visited, paths, gates, 2);
        assert(([order isEqualToArray:@[@"root", @"a"]]) && visited == 2 && "a NO from the visit block stops the walk");

        // enqueue refuses nil, the node itself and a full queue; a refused enqueue answers NO.
        __block NSMutableArray<NSNumber *> *answers = [NSMutableArray array];
        visited = MFNotificationObjectGraphWalk(root, 2, 8,
            ^BOOL(id object, NSString *path, NSUInteger depth, BOOL childrenAllowed,
                  MFNotificationObjectGraphEnqueue enqueue) {
            (void)path; (void)depth; (void)childrenAllowed;
            if (object == root) {
                id none = nil;
                [answers addObject:@(enqueue(none, @"nil"))];
                [answers addObject:@(enqueue(object, @"self"))];
                [answers addObject:@(enqueue(a, @"a"))];
                [answers addObject:@(enqueue(b, @"b"))];
            }
            return YES;
        });
        assert(([answers isEqualToArray:@[@NO, @NO, @YES, @NO]]) && visited == 2 &&
               "nil and the node itself are refused; the second child finds the queue full");

        // No root, or no room, is no walk.
        MFWalkerNode *noRoot = nil;
        assert(MFNotificationObjectGraphWalk(noRoot, 8, 8, ^BOOL(id object, NSString *path, NSUInteger depth, BOOL childrenAllowed, MFNotificationObjectGraphEnqueue enqueue) {
            (void)object; (void)path; (void)depth; (void)childrenAllowed; (void)enqueue; return YES; }) == 0);
        assert(MFNotificationObjectGraphWalk(root, 0, 8, ^BOOL(id object, NSString *path, NSUInteger depth, BOOL childrenAllowed, MFNotificationObjectGraphEnqueue enqueue) {
            (void)object; (void)path; (void)depth; (void)childrenAllowed; (void)enqueue; return YES; }) == 0);

        // The seven child selectors every walk follows, in order.
        assert(([MFNotificationObjectGraphChildSelectors() isEqualToArray:@[
            @"notificationRequest", @"request", @"bulletin", @"bulletinRequest",
            @"notificationContent", @"content", @"representedObject"]]) && "the shared child selectors");
    }
    printf("PASS notification object-graph walker: breadth-first once per object, node cap, depth gate, enqueue refusals, stop signal, child selectors\n");
    return 0;
}
