#import "MFCameraAccessState.h"
#import "MFInterprocessBridgeCore.h"
#import "MFConstants.h"
#import "MFVerboseLogging.h"
#include <notify.h>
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
    // After the provider holds the new scope, so a nonzero hint always meets
    // a live reply that grants; a stale nonzero hint only costs a request.
    static int hintToken=NOTIFY_TOKEN_INVALID;static uint32_t hintRegistration=UINT32_MAX;
    if(hintToken==NOTIFY_TOKEN_INVALID)hintRegistration=notify_register_check(MF_NOTIFY_CAMERA_SCOPE_HINT,&hintToken);
    uint32_t hintStatus=hintRegistration==NOTIFY_STATUS_OK ?
        notify_set_state(hintToken,enabled&&entries.count>0 ? (uint64_t)generation : 0) : hintRegistration;
    // The plist is a diagnostic copy (the archive collects it; runtime reads go
    // through IPC) and costs a main-thread atomic write per role change, so it
    // is written only while verbose logging is on (audit B37); the in-memory
    // record and the hint above are published either way.
    BOOL archiveWrite=MFVerboseLoggingEnabled();
    BOOL written=archiveWrite && [state writeToFile:MFCameraAccessStatePath atomically:YES];
    if(written||!archiveWrite)last=scope;
    NSLog(@"[MeiFlow] camera-scope-published generation=%lu entries=%lu enabled=%d archiveWrite=%d written=%d hintStatus=%u",(unsigned long)generation,(unsigned long)entries.count,enabled,archiveWrite,written,hintStatus);
}
// Media service and SpringBoard can have different RootHide filesystem views.
// The live state comes from the local server port, not a path.
+ (BOOL)scopeHintState:(uint64_t *)state {
    static int token=NOTIFY_TOKEN_INVALID;static uint32_t registration=UINT32_MAX;static dispatch_once_t once;
    dispatch_once(&once,^{registration=notify_register_check(MF_NOTIFY_CAMERA_SCOPE_HINT,&token);
        NSLog(@"[MeiFlow] camera-scope-hint registration=%u",registration);});
    uint64_t value=0;
    if(registration!=NOTIFY_STATUS_OK||notify_get_state(token,&value)!=NOTIFY_STATUS_OK)return NO;
    if(state)*state=value;
    return YES;
}
+ (BOOL)scopeMayGrant {
    uint64_t state=0;
    return ![self scopeHintState:&state] || state!=0;
}
+ (BOOL)ownerProcessExists:(NSDictionary *)state {
    NSNumber *owner=state[@"ownerPID"];
    if(![owner isKindOfClass:NSNumber.class]||owner.doubleValue<=0||owner.doubleValue>INT_MAX||floor(owner.doubleValue)!=owner.doubleValue)return NO;
    // kill(pid, 0) checks existence only; EPERM still means the process exists.
    return kill((pid_t)owner.intValue,0)==0||errno==EPERM;
}
+ (NSDictionary *)readState {
    MFVerboseLog(@"[MeiFlow] camera-transport-stage state-read-entry");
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
