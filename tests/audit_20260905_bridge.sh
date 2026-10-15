#!/bin/sh
# Historical 258 bug witness: current 259 acceptance is tests/run.sh.
# These old assertions intentionally do not describe the corrected behavior.
# Audit reproducer: execute the production publisher and transport on macOS.
# UIKit and the remote-port boundary are fakes; this is not an iOS E2E test.
# Exit 0 means the known dropped-state behavior was reproduced, not fixed.
set -eu
MF_AUDIT_PROJECT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_AUDIT_TMP=$(mktemp -d /private/tmp/mf-audit-bridge-20260905.XXXXXX)
trap 'rm -rf "$MF_AUDIT_TMP"' EXIT HUP INT TERM
mkdir -p "$MF_AUDIT_TMP/UIKit"
cat > "$MF_AUDIT_TMP/UIKit/UIKit.h" <<'HEADER'
#import <Foundation/Foundation.h>
#ifndef MFVerboseLog
#define MFVerboseLog(...) NSLog(__VA_ARGS__)
#endif
#import <CoreGraphics/CoreGraphics.h>
typedef NSInteger UIInterfaceOrientation;
enum { UIInterfaceOrientationUnknown = 0, UIInterfaceOrientationPortrait = 1,
       UIInterfaceOrientationPortraitUpsideDown = 2,
       UIInterfaceOrientationLandscapeRight = 3,
       UIInterfaceOrientationLandscapeLeft = 4 };
enum { UIApplicationStateActive = 0,
       UISceneActivationStateForegroundActive = 0 };
static const CGFloat UIWindowLevelNormal = 0;
@class UIWindow, UIWindowScene;
@interface UIScene : NSObject
@property NSInteger activationState;
@end
@interface UIWindowScene : UIScene
@property(copy) NSArray<UIWindow *> *windows;
@property UIInterfaceOrientation interfaceOrientation;
@property(strong) id auditScene;
- (id)_scene;
@end
@interface UIWindow : NSObject
@property BOOL hidden;
@property CGFloat alpha;
@property(strong) id rootViewController;
@property BOOL keyWindow;
@property CGFloat windowLevel;
@property CGRect bounds;
@property(weak) UIWindowScene *windowScene;
@end
@interface UIApplication : NSObject
+ (instancetype)sharedApplication;
@property NSInteger applicationState;
@property(copy) NSSet<UIScene *> *connectedScenes;
@end
#define UIApplicationDidBecomeActiveNotification @"audit.app.active"
#define UISceneDidActivateNotification @"audit.scene.active"
#define UIWindowDidBecomeKeyNotification @"audit.window.key"
#define UIDeviceOrientationDidChangeNotification @"audit.orientation"
#define UISceneWillDeactivateNotification @"audit.scene.inactive"
#define UISceneDidEnterBackgroundNotification @"audit.scene.background"
#define UIWindowDidResignKeyNotification @"audit.window.resign"
#define UIApplicationWillResignActiveNotification @"audit.app.inactive"
#define UIApplicationDidEnterBackgroundNotification @"audit.app.background"
HEADER
cat > "$MF_AUDIT_TMP/audit.m" <<'SOURCE'
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <dlfcn.h>
#include <assert.h>
static NSUInteger MFAuditRemotePortAttempts;
static CFMessagePortRef MFAuditCreateRemote(CFAllocatorRef allocator,
                                            CFStringRef name) {
    (void)allocator; (void)name;
    MFAuditRemotePortAttempts += 1;
    return NULL;
}
// Only the OS boundary is substituted. All bridge state and queue behavior
// below come from the production implementation, included without edits.
#define CFMessagePortCreateRemote MFAuditCreateRemote
#import "Runtime/MFInterprocessBridgeCore.m"
#undef CFMessagePortCreateRemote
#import "Runtime/MFSceneStateBridge.m"
@interface MFAuditBundle : NSObject
+ (instancetype)mainBundle;
- (NSString *)bundleIdentifier;
@end
@implementation MFAuditBundle
+ (instancetype)mainBundle { static id bundle; if (!bundle) bundle = [self new]; return bundle; }
- (NSString *)bundleIdentifier { return @"com.example.audit"; }
@end
#define NSBundle MFAuditBundle
#import "Barrage/MFAppSceneStatePublisher.m"
#undef NSBundle
@interface MFAuditSceneIdentity : NSObject
- (NSString *)identifier;
@end
@implementation MFAuditSceneIdentity
- (NSString *)identifier { return @"sceneID:com.example.audit-default"; }
@end
@implementation UIScene
@end
@implementation UIWindowScene
- (id)_scene { return self.auditScene; }
@end
@implementation UIWindow
@end
@implementation UIApplication
+ (instancetype)sharedApplication { static id app; if (!app) app = [self new]; return app; }
@end
static void MFAuditDrainStateQueue(void) {
    dispatch_sync(MFBridgeClientStateQueue, ^{});
}
int main(void) {
    @autoreleasepool {
        UIWindowScene *scene = [UIWindowScene new];
        scene.activationState = UISceneActivationStateForegroundActive;
        scene.interfaceOrientation = UIInterfaceOrientationLandscapeLeft;
        scene.auditScene = [MFAuditSceneIdentity new];
        UIWindow *window = [UIWindow new];
        window.alpha = 1;
        window.keyWindow = YES;
        window.rootViewController = [NSObject new];
        window.bounds = CGRectMake(0, 0, 844, 390);
        window.windowScene = scene;
        scene.windows = @[window];
        UIApplication.sharedApplication.applicationState = UIApplicationStateActive;
        UIApplication.sharedApplication.connectedScenes = [NSSet setWithObject:scene];

        // Deterministically force the legal interleaving: keyboard fetch owns
        // the in-flight profile application when the Scene queue runs.
        MFBridgeClientProfileApplying = YES;
        MFAppSceneStatePublish(NO);
        MFAuditDrainStateQueue();
        assert(MFAppSceneStateGeometryGeneration == 1);
        assert(MFAuditRemotePortAttempts == 0);
        MFBridgeClientProfileApplying = NO;
        MFBridgeClientProfileApplied = YES;
        MFAppSceneStatePublish(NO);
        MFAuditDrainStateQueue();
        assert(MFAuditRemotePortAttempts == 0);
        assert(MFAppSceneStateGeometryGeneration == 1);
        puts("REPRODUCED profile-busy: local generation=1, remote attempts=0 after readiness and identical sample");

        // A real geometry change escapes the local de-duplication. The fake
        // port is unavailable once; the identical next sample is suppressed.
        window.bounds = CGRectMake(0, 0, 390, 844);
        scene.interfaceOrientation = UIInterfaceOrientationPortrait;
        MFAppSceneStatePublish(NO);
        MFAuditDrainStateQueue();
        assert(MFAuditRemotePortAttempts == 1);
        assert(MFAppSceneStateGeometryGeneration == 2);
        MFAppSceneStatePublish(NO);
        MFAuditDrainStateQueue();
        assert(MFAuditRemotePortAttempts == 1);
        puts("REPRODUCED no-port: local generation=2, remote attempts remain 1 after identical sample");
        puts("Evidence boundary: production publisher + bridge executed with fake UIKit/port; no device claim.");
    }
    return 0;
}
SOURCE
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics \
    -I "$MF_AUDIT_TMP" -I "$MF_AUDIT_PROJECT" \
    "$MF_AUDIT_TMP/audit.m" -o "$MF_AUDIT_TMP/audit"
"$MF_AUDIT_TMP/audit"
