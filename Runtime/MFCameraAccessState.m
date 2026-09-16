#import "MFCameraAccessState.h"
#import "MFInterprocessBridgeCore.h"
static NSDictionary *MFCameraPublishedState;
#import <dlfcn.h>
#import <unistd.h>
#import <signal.h>
#import <errno.h>
#include <math.h>
#include <limits.h>

NSString * const MFCameraAccessStatePath=@"/var/mobile/Library/Preferences/com.xcode.meiflow.camera-state.plist";
BOOL MFCameraAccessStateAllows(NSDictionary *state, NSArray<NSString *> *identities, NSDate *now, BOOL ownerAlive) {
    if(!ownerAlive||![state isKindOfClass:NSDictionary.class]||![state[@"version"]isEqual:@1]||![state[@"enabled"]isEqual:@YES])return NO;
    NSArray *entries=state[@"entries"];if(![entries isKindOfClass:NSArray.class]||entries.count>3)return NO;
    for(NSDictionary *entry in entries) {
        if(![entry isKindOfClass:NSDictionary.class])continue;
        NSString *bundle=entry[@"bundle"],*role=entry[@"role"];
        if(![bundle isKindOfClass:NSString.class]||!bundle.length||bundle.length>255)continue;
        BOOL stable=[role isEqual:@"lightweight"]||[role isEqual:@"mini"];
        BOOL opening=[role isEqual:@"opening"];
        NSDate *deadline=entry[@"deadline"];
        if(!stable&&!(opening&&[deadline isKindOfClass:NSDate.class]&&[deadline timeIntervalSinceDate:now]>0&&[deadline timeIntervalSinceDate:now]<=30))continue;
        if([identities containsObject:bundle])return YES;
    }
    return NO;
}
@implementation MFCameraAccessState
+ (void)registerSpringBoardProvider {
    [MFInterprocessBridgeCore setCameraAccessStateProvider:^NSDictionary *{return MFCameraPublishedState;}];
}
+ (void)publishEntries:(NSArray<NSDictionary *> *)entries enabled:(BOOL)enabled {
    NSAssert(NSThread.isMainThread,@"Camera scope publication belongs to SpringBoard main");
    static NSDictionary *last;static NSUInteger generation;
    NSDictionary *scope=@{@"entries":entries ?: @[],@"enabled":@(enabled),@"ownerPID":@(getpid())};
    if([scope isEqual:last])return;
    NSMutableDictionary *state=[scope mutableCopy];state[@"version"]=@1;state[@"generation"]=@(++generation);state[@"publishedAt"]=NSDate.date;
    // Small event-only control record. Publication/revocation finishes before
    // returning to scene lifecycle work; no per-frame or periodic writer.
    MFCameraPublishedState=[state copy];
    BOOL written=[state writeToFile:MFCameraAccessStatePath atomically:YES];
    if(written)last=scope;
    NSLog(@"[MeiFlow] camera-scope-published generation=%lu entries=%lu enabled=%d written=%d",(unsigned long)generation,(unsigned long)entries.count,enabled,written);
}
// Media service and SpringBoard can have different RootHide filesystem views.
// The live state comes from the local server port, not a path.
+ (NSDictionary *)readState {
    NSLog(@"[MeiFlow] camera-transport-stage state-read-entry");
    return [MFInterprocessBridgeCore copyCameraAccessStateForClient];
}
+ (BOOL)ownerIsAlive:(NSDictionary *)state {
    NSNumber *owner=state[@"ownerPID"];NSDate *received=state[@"cameraServerReplyReceivedAt"];
    if(![owner isKindOfClass:NSNumber.class]||owner.doubleValue<=0||owner.doubleValue>INT_MAX||floor(owner.doubleValue)!=owner.doubleValue||![received isKindOfClass:NSDate.class])return NO;
    NSTimeInterval age=-received.timeIntervalSinceNow;
    // Receipt is stamped locally only after a successful current-server reply.
    // It is never persisted or accepted as liveness from a leftover file.
    return isfinite(age)&&age>=0&&age<.5;
}
@end
