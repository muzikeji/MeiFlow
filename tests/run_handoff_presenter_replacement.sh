#!/bin/sh
# Presenter replacement after a fullscreen -> Mini hand-over (B26, 442).
# The keep-alive close commits the exact Scene to system background (that is
# its contract: the window closes, the App task survives). A presenter swap
# in a landed window must not do that: the Scene stays foreground while only
# the floating presentation and execution leases are released, or the App
# receives a background/foreground cycle under the frozen snapshot (device,
# 2026-10-19: WeChat's scan view froze after Mini -> lightweight).
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-presenter-replacement.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/slice.m" "$MF_TMP/phase.h" <<'PY'
import re,sys
root,out,phase=sys.argv[1:]
src=open(root+'/SmallWindow/Scene/MFSceneSurfaceHandoffSession.m',encoding='utf-8').read()
a=src.index('- (void)preserveApplicationTaskWithCompletion:')
b=src.index('- (void)relinquishFloatingPresenterAfterWorkspaceCommitWithCompletion:',a)
c=src.index('- (void)closeWithCompletion:(MFHostedSceneSessionCloseCompletion)completion {')
d=src.index('\n@end',c)
open(out,'w').write(src[a:b]+'\n'+src[c:d]+'\n')
hdr=open(root+'/SmallWindow/Scene/MFHostedSceneSession.h',encoding='utf-8').read()
m=re.search(r'typedef NS_ENUM\(NSUInteger, MFHostedSceneSessionPhase\) \{.*?\};',hdr,re.S)
open(phase,'w').write(m.group(0)+'\ntypedef void (^MFHostedSceneSessionCloseCompletion)(NSError * _Nullable error);\n')
PY
cat > "$MF_TMP/test.m" <<'EOM'
#import <Foundation/Foundation.h>
#include <assert.h>
#include "phase.h"
typedef NSUInteger MFScenePreservationDisposition;
enum { MFScenePreservationDispositionFailed = 0, MFScenePreservationDispositionBackgrounded, MFScenePreservationDispositionWorkspaceRetained };
@interface MFScenePreservationResult : NSObject
@property (nonatomic) MFScenePreservationDisposition disposition;
+ (instancetype)resultWithDisposition:(MFScenePreservationDisposition)disposition scene:(id)scene handle:(id)handle clientProcess:(id)process;
@end
@implementation MFScenePreservationResult
+ (instancetype)resultWithDisposition:(MFScenePreservationDisposition)disposition scene:(id)scene handle:(id)handle clientProcess:(id)process {
    (void)scene; (void)handle; (void)process; MFScenePreservationResult *r = [self new]; r.disposition = disposition; return r;
}
@end
static NSUInteger hostRemovals;
@interface MFFakeHostView : NSObject
- (void)removeFromSuperview;
@end
@implementation MFFakeHostView
- (void)removeFromSuperview { hostRemovals++; }
@end
static NSMutableArray<NSString *> *closeReasons;
@interface MFSceneSurfaceHandoff : NSObject
@property (nonatomic) BOOL closed;
- (void)closeWithReason:(NSString *)reason completion:(void (^)(NSError *))completion;
@end
@implementation MFSceneSurfaceHandoff
- (void)closeWithReason:(NSString *)reason completion:(void (^)(NSError *))completion { [closeReasons addObject:reason]; self.closed = YES; completion(nil); }
@end
static NSUInteger forgotten;
@interface MFSceneOwnerHandoffController : NSObject
+ (instancetype)sharedController;
- (void)forgetClosedHandoff:(MFSceneSurfaceHandoff *)handoff;
@end
@implementation MFSceneOwnerHandoffController
+ (instancetype)sharedController { static MFSceneOwnerHandoffController *c; if (!c) c = [self new]; return c; }
- (void)forgetClosedHandoff:(MFSceneSurfaceHandoff *)handoff { (void)handoff; forgotten++; }
@end
static NSUInteger backgroundTransitions;
void MFSceneSystemBackgroundTransitionPerform(id scene, id handle, id process, NSTimeInterval timeout, void (^completion)(NSDictionary<NSString *, id> *, NSError *)) {
    (void)scene; (void)handle; (void)process; (void)timeout; backgroundTransitions++;
    completion(@{@"systemBackgroundReadback": @YES, @"systemLifecycleReadback": @YES, @"exactIdentityPreserved": @YES, @"route": @"fake"}, nil);
}
@interface MFSceneSurfaceHandoffSession : NSObject
@property (nonatomic, strong) MFScenePreservationResult *preservationResult;
@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, assign) MFHostedSceneSessionPhase phase;
@property (nonatomic, strong) MFFakeHostView *hostView;
@property (nonatomic, strong) id scene;
@property (nonatomic, strong) id sceneHandle;
@property (nonatomic, strong) id clientProcess;
@property (nonatomic, strong) id application;
@property (nonatomic, strong) MFSceneSurfaceHandoff *handoff;
@property (nonatomic, copy) NSDictionary<NSString *, id> *backgroundTransitionDetails;
- (void)preserveApplicationTaskWithCompletion:(MFHostedSceneSessionCloseCompletion)completion;
- (void)releasePresenterForReplacementWithCompletion:(MFHostedSceneSessionCloseCompletion)completion;
- (void)closeWithCompletion:(MFHostedSceneSessionCloseCompletion)completion;
@end
@implementation MFSceneSurfaceHandoffSession
#include "slice.m"
@end
static MFSceneSurfaceHandoffSession *ReadySession(void) {
    MFSceneSurfaceHandoffSession *s = [MFSceneSurfaceHandoffSession new];
    s.phase = MFHostedSceneSessionPhaseReady; s.bundleIdentifier = @"com.tencent.xin";
    s.scene = [NSObject new]; s.sceneHandle = [NSObject new]; s.clientProcess = [NSObject new];
    s.handoff = [MFSceneSurfaceHandoff new]; s.hostView = [MFFakeHostView new];
    return s;
}
int main(void) { @autoreleasepool {
    closeReasons = [NSMutableArray array];
    // 1. The keep-alive close (window closes, App task survives) still commits the Scene to background.
    MFSceneSurfaceHandoffSession *keepAlive = ReadySession();
    __block NSError *keepAliveError = nil; __block BOOL keepAliveDone = NO;
    [keepAlive preserveApplicationTaskWithCompletion:^(NSError *error) { keepAliveError = error; keepAliveDone = YES; }];
    assert(keepAliveDone && keepAliveError == nil);
    assert([closeReasons.lastObject isEqualToString:@"keepalive-close-v166"] && backgroundTransitions == 1);
    assert(keepAlive.phase == MFHostedSceneSessionPhaseBackgrounded && keepAlive.preservationResult.disposition == MFScenePreservationDispositionBackgrounded);
    assert(hostRemovals == 1 && "the keep-alive close detaches its host");
    // 2. A presenter replacement releases the leases but never backgrounds the Scene.
    MFSceneSurfaceHandoffSession *replaced = ReadySession();
    id scene = replaced.scene, handle = replaced.sceneHandle, process = replaced.clientProcess;
    __block NSError *replaceError = nil; __block BOOL replaceDone = NO;
    [replaced releasePresenterForReplacementWithCompletion:^(NSError *error) { replaceError = error; replaceDone = YES; }];
    assert(replaceDone && replaceError == nil && "the replacement close completes without error");
    assert(backgroundTransitions == 1 && "a presenter replacement performs no system background transition");
    assert([closeReasons.lastObject isEqualToString:@"presenter-replacement-v442"] && replaced.handoff.closed && forgotten == 2);
    assert(replaced.phase == MFHostedSceneSessionPhaseClosed && replaced.hostView == nil && replaced.preservationResult == nil);
    assert(hostRemovals == 1 && "446: the replacement close leaves the old host mounted for the shell to swap in one transaction");
    assert(replaced.scene == scene && replaced.sceneHandle == handle && replaced.clientProcess == process && "the exact Scene identity stays readable for the identity check");
    // 3. Only a ready session can be replaced; a closing or closed one reports an error.
    MFSceneSurfaceHandoffSession *closed = ReadySession(); closed.phase = MFHostedSceneSessionPhaseClosing;
    __block NSError *closedError = nil;
    [closed releasePresenterForReplacementWithCompletion:^(NSError *error) { closedError = error; }];
    assert(closedError != nil && backgroundTransitions == 1 && closeReasons.count == 2);
    // 4. closeWithCompletion: on a replaced session is a no-op success.
    __block NSError *finalError = [NSError errorWithDomain:@"x" code:1 userInfo:nil]; __block BOOL finalDone = NO;
    [replaced closeWithCompletion:^(NSError *error) { finalError = error; finalDone = YES; }];
    assert(finalDone && finalError == nil && closeReasons.count == 2);
    puts("PASS presenter replacement: keep-alive close backgrounds the Scene; replacement close releases the presenter, keeps the Scene foreground and identity, rejects non-ready sessions");
}}
EOM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-function -framework Foundation -I "$MF_TMP" "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
