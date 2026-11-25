#!/bin/sh
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_SHRINK_TMP=$(mktemp -d /private/tmp/mf-shrink-capacity.XXXXXX)
trap 'rm -rf "$MF_SHRINK_TMP"' EXIT HUP INT TERM
python3 - "$MF_PROJECT_DIR" "$MF_SHRINK_TMP" <<'PY'
from pathlib import Path
import sys
root, out = map(Path, sys.argv[1:])
s = (root / 'SmallWindow/Service/MFSmallWindowService+Router.inc').read_text()
a = s.index('- (MFSmallWindowPendingOpenRequest *)fullscreenShrinkPendingRequestForBundleIdentifier:')
b = s.index('\n- (', s.index('- (void)routeFullscreenShrinkBundleIdentifier:', a) + 2)
header = r'''#import <Foundation/Foundation.h>
#import "MFSmallWindowRouterStateStub.h"
#import "MFSmallWindowRequest.h"
#ifndef MFVerboseLog
#define MFVerboseLog(...) NSLog(__VA_ARGS__)
#endif
#include <assert.h>
static BOOL MFSmallWindowPreferenceBool(NSString *key,BOOL fallback){(void)key;return fallback;}
@interface MFKeyboardStateBridge:NSObject
+ (void)requestDismissalForBundleIdentifier:(NSString *)bundle sceneIdentifier:(NSString *)scene reason:(NSString *)reason;
@end
@implementation MFKeyboardStateBridge
+ (void)requestDismissalForBundleIdentifier:(NSString *)bundle sceneIdentifier:(NSString *)scene reason:(NSString *)reason{(void)bundle;(void)scene;(void)reason;}
@end
typedef NSUInteger MFFrontmostApplicationResolutionState;
static const MFFrontmostApplicationResolutionState MFFrontmostApplicationResolutionStateApplication=2;
static MFFrontmostApplicationResolutionState MFResolveFrontmostApplication(NSString **bundle,NSDictionary **details){if(bundle)*bundle=@"fullscreen.C";(void)details;return MFFrontmostApplicationResolutionStateApplication;}
@interface MFSmallWindowInteractiveShrink:NSObject
@property(nonatomic,copy) NSString *bundleIdentifier;
@end
@implementation MFSmallWindowInteractiveShrink @end
@interface MFFullscreenShrinkTakeover:NSObject
+ (instancetype)sharedTakeover;
- (void)cancelForBundleIdentifier:(NSString *)bundle reason:(NSString *)reason;
@end
@implementation MFFullscreenShrinkTakeover
+ (instancetype)sharedTakeover{return [self new];}
- (void)cancelForBundleIdentifier:(NSString *)bundle reason:(NSString *)reason{(void)bundle;(void)reason;}
@end
static NSUInteger homeCalls, openCalls, demotionCalls;
static BOOL demotionSucceeds = YES, environmentBlocked;
static NSUInteger queued;
static BOOL __attribute__((unused)) MFReturnToHomeScreenWithCompletion(void (^completion)(void), NSDictionary **details) { (void)completion; (void)details; homeCalls++; return YES; }
typedef NSInteger MFSmallWindowMiniAnchorSide;
@interface Presenter : NSObject
- (void)clearPendingMiniAnchorOverride;
@end
@implementation Presenter
- (void)clearPendingMiniAnchorOverride {}
@end
@interface Context : NSObject
@property(nonatomic,strong) Presenter *presenter;
@end
@implementation Context @end
@interface MFSmallWindowSessionRecord : NSObject
@property(nonatomic,copy) NSString *bundleIdentifier;
@end
@implementation MFSmallWindowSessionRecord @end
@interface Registry : NSObject
@property(nonatomic,strong) MFSmallWindowSessionRecord *interactiveRecord;
@property(nonatomic,strong) MFSmallWindowSessionRecord *miniRecord;
@end
@implementation Registry @end
@interface MFSmallWindowService : NSObject
@property(nonatomic,assign) BOOL routerMode;
@property(nonatomic,strong) MFSmallWindowInteractiveShrink *interaction;
@property(nonatomic,assign) BOOL routerTransitionInFlight;
@property(nonatomic,strong) Registry *sessionRegistry;
@property(nonatomic,strong) NSMutableDictionary<NSString *, MFSmallWindowService *> *workersByBundle;
@property(nonatomic,strong) Context *context;
@property(nonatomic,copy) NSString *pendingOpeningDemotedBundleIdentifier;
@property(nonatomic,copy) NSString *pendingInitialMiniBundleIdentifier;
@property(nonatomic,assign) MFSmallWindowMiniAnchorSide pendingInitialMiniAnchorSide;
- (BOOL)enqueueLatestPendingOpenRequest:(MFSmallWindowPendingOpenRequest *)request;
- (BOOL)demoteRecordToMini:(MFSmallWindowSessionRecord *)record error:(NSError **)error;
- (void)routeOpenBundleIdentifier:(NSString *)bundle fromSource:(NSUInteger)source;
@end
MF_ROUTER_STATE_STUB(MFSmallWindowService)
@implementation MFSmallWindowService
- (NSString *)floatingIntentDeferralReason { return (self.routerTransitionInFlight || environmentBlocked) ? @"busy" : @""; }
- (BOOL)enqueueLatestPendingOpenRequest:(MFSmallWindowPendingOpenRequest *)request { (void)request; queued++; return YES; }
- (BOOL)demoteRecordToMini:(MFSmallWindowSessionRecord *)record error:(NSError **)error { (void)record; (void)error; demotionCalls++; return demotionSucceeds; }
- (void)routeOpenBundleIdentifier:(NSString *)bundle fromSource:(NSUInteger)source { (void)bundle; (void)source; openCalls++; }
'''
main = r'''
@end
int main(void) { @autoreleasepool {
    MFSmallWindowService *root = [MFSmallWindowService new]; root.routerMode = YES;
    root.sessionRegistry = [Registry new];
    MFSmallWindowSessionRecord *interactive = [MFSmallWindowSessionRecord new]; interactive.bundleIdentifier = @"floating.A";
    MFSmallWindowSessionRecord *mounted = [MFSmallWindowSessionRecord new]; mounted.bundleIdentifier = @"floating.B";
    root.sessionRegistry.interactiveRecord = interactive;
    root.sessionRegistry.miniRecord = mounted;
    environmentBlocked = YES;
    [root routeFullscreenShrinkBundleIdentifier:@"fullscreen.C" anchorSide:-1];
    assert(queued == 1 && homeCalls == 0 && openCalls == 0 && demotionCalls == 0);
    environmentBlocked = NO;
    [root routeFullscreenShrinkBundleIdentifier:@"fullscreen.C" anchorSide:-1];
    assert(homeCalls==0 && openCalls==1 && demotionCalls==0);
    assert(root.sessionRegistry.interactiveRecord==interactive && root.sessionRegistry.miniRecord==mounted);
    assert([root.pendingInitialMiniBundleIdentifier isEqual:@"fullscreen.C"]);
    root.sessionRegistry.miniRecord=nil;
    [root routeFullscreenShrinkBundleIdentifier:@"fullscreen.C" anchorSide:-1];
    assert(openCalls==2 && demotionCalls==0);
    assert([root.pendingInitialMiniBundleIdentifier isEqual:@"fullscreen.C"]);
    puts("MFSmallWindowShrinkCapacityTests passed");
} }
'''
(out / 'shrink.m').write_text(header + s[a:b] + main)
PY
cc -I "$(dirname -- "$0")/fixtures" -I "$MF_PROJECT_DIR/SmallWindow/Core" -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
    "$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowRequest.m" \
    "$MF_SHRINK_TMP/shrink.m" -o "$MF_SHRINK_TMP/shrink"
"$MF_SHRINK_TMP/shrink"
