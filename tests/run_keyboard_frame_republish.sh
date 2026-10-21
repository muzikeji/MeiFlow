#!/bin/sh
# B28 (444): SpringBoard republishes the keyboard externalization target with a
# new generation after every window transition (active=0 on transition start,
# active=1 with generation+2 at the next persist). The carrier drops its frame on
# that identity change and mounts again only from a frame carrying the new
# generation; UIKit posts no keyboard notification for a keyboard that simply
# stayed up, so the App client must republish its last visible keyboard frame
# when the target becomes active for it again.
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-keyboard-republish.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT/Runtime/MFKeyboardClientRuntime.m" "$MF_TMP/slice.m" <<'PY'
import sys
src=open(sys.argv[1],encoding='utf-8').read()
def part(start,end):
    a=src.index(start); b=src.index(end,a); return src[a:b]
out =part('static id MFKeyboardClientObjectGetter','static BOOL MFKeyboardClientExternalizationActive')
out+=part('static NSString *MFKeyboardClientSceneIdentifier','static BOOL MFKeyboardClientTargetsAnotherContext')
out+=part('static BOOL MFKeyboardClientMatchesScene','static void MFKeyboardClientRoundInputHostViews')
out+=part('static void MFKeyboardClientPublishFrame','static void MFKeyboardClientHandleDismissal')
open(sys.argv[2],'w').write(out)
PY
cat > "$MF_TMP/test.m" <<'EOM'
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <assert.h>
#import "Runtime/MFKeyboardStateBridge.h"
#import "Runtime/MFPrivateABI.h"
#define NSLog(...) ((void)0)
#define UIKeyboardWillChangeFrameNotification @"UIKeyboardWillChangeFrameNotification"
#define UIKeyboardDidChangeFrameNotification @"UIKeyboardDidChangeFrameNotification"
#define UIKeyboardDidShowNotification @"UIKeyboardDidShowNotification"
#define UIKeyboardWillHideNotification @"UIKeyboardWillHideNotification"
#define UIKeyboardFrameEndUserInfoKey @"UIKeyboardFrameEndUserInfoKey"
#define UIKeyboardAnimationDurationUserInfoKey @"UIKeyboardAnimationDurationUserInfoKey"
#define UIKeyboardAnimationCurveUserInfoKey @"UIKeyboardAnimationCurveUserInfoKey"
@interface NSValue (MFTestCGRect)
- (CGRect)CGRectValue;
@end
@implementation NSValue (MFTestCGRect)
- (CGRect)CGRectValue { return self.rectValue; }
@end
@interface Identity : NSObject
@property (copy) NSString *value;
- (NSString *)identifier;
@end
@implementation Identity
- (NSString *)identifier { return self.value; }
@end
@implementation UIScene @end
@implementation MFTestCoordinateSpace @end
@implementation UIScreen @end
@implementation UIWindowScene
- (id)_scene { return self.auditScene; }
@end
@implementation UIWindow @end
@implementation UIApplication
+ (instancetype)sharedApplication { static id app; if (!app) app = [self new]; return app; }
@end
static NSDictionary *testState;
static NSMutableArray<NSDictionary *> *published;
@implementation MFKeyboardStateBridge
+ (NSDictionary<NSString *, id> *)latestExternalizationState { return testState; }
+ (void)publishFrame:(NSDictionary<NSString *, id> *)frame { [published addObject:frame]; }
+ (void)publishExternalizationState:(NSDictionary<NSString *, id> *)state { (void)state; }
+ (void)startClientForBundleIdentifier:(NSString *)bundleIdentifier { (void)bundleIdentifier; }
+ (void)refreshClientState {}
+ (void)requestDismissalForActiveTarget {}
+ (void)requestDismissalForBundleIdentifier:(NSString *)b sceneIdentifier:(NSString *)s reason:(NSString *)r { (void)b; (void)s; (void)r; }
@end
NSNotificationName const MFKeyboardExternalizationStateDidChangeNotification = @"test.keyboard.state";
NSNotificationName const MFKeyboardFrameDidChangeNotification = @"test.keyboard.frame";
NSNotificationName const MFKeyboardDismissalRequestedNotification = @"test.keyboard.dismiss";
@interface TestBundle : NSObject
+ (instancetype)mainBundle;
- (NSString *)bundleIdentifier;
@end
@implementation TestBundle
+ (instancetype)mainBundle { static id b; if (!b) b = [self new]; return b; }
- (NSString *)bundleIdentifier { return @"com.example.keyboard"; }
@end
// The slice carries the functions; their file-scope state lives at the top of the runtime.
static NSNotification *MFKeyboardClientLastKeyboardNotification;
static unsigned long long MFKeyboardClientLastPublishedGeneration;
static BOOL MFKeyboardClientHasPublishedGeneration;
#define NSBundle TestBundle
#include "slice.m"
#undef NSBundle
static NSDictionary *State(BOOL active, NSUInteger generation) {
    return @{@"active": @(active), @"bundleIdentifier": active ? @"com.example.keyboard" : @"",
             @"sceneIdentifier": active ? @"scene-A" : @"", @"serverIdentifier": @"server", @"generation": @(generation)};
}
static NSNotification *KeyboardNotification(NSString *name, CGRect frame) {
    return [NSNotification notificationWithName:name object:nil userInfo:@{
        UIKeyboardFrameEndUserInfoKey: [NSValue valueWithRect:frame],
        UIKeyboardAnimationDurationUserInfoKey: @0.25, UIKeyboardAnimationCurveUserInfoKey: @7}];
}
int main(void) { @autoreleasepool {
    published = [NSMutableArray array];
    UIWindowScene *scene = [UIWindowScene new]; Identity *identity = [Identity new]; identity.value = @"scene-A"; scene.auditScene = identity;
    UIScreen *screen = [UIScreen new]; MFTestCoordinateSpace *space = [MFTestCoordinateSpace new]; space.bounds = CGRectMake(0, 0, 393, 852);
    screen.fixedCoordinateSpace = space; screen.bounds = space.bounds; scene.screen = screen;
    UIApplication.sharedApplication.connectedScenes = [NSSet setWithObject:scene];
    // 1. The keyboard comes up while the target is active: the frame is published with generation 1.
    testState = State(YES, 1);
    MFKeyboardClientRememberKeyboardNotification(KeyboardNotification(UIKeyboardDidShowNotification, CGRectMake(0, 500, 393, 352)));
    assert(published.count == 1 && [published[0][@"generation"] isEqual:@1] && [published[0][@"visible"] boolValue]);
    // 2. A transition retires the target (active=0): nothing is published for an inactive target.
    testState = State(NO, 2);
    MFKeyboardClientRepublishLastFrameForState(testState);
    assert(published.count == 1 && "an inactive target gets no frame");
    // 3. The target comes back with generation 3 and no UIKit keyboard notification: the last visible frame is republished with the new generation.
    testState = State(YES, 3);
    MFKeyboardClientRepublishLastFrameForState(testState);
    assert(published.count == 2 && [published[1][@"generation"] isEqual:@3] && [published[1][@"visible"] boolValue] && "the carrier needs a frame carrying the new generation");
    assert([published[1][@"height"] isEqual:@352] && [published[1][@"sceneIdentifier"] isEqualToString:@"scene-A"]);
    // 4. The same generation again is not republished (no duplicate traffic).
    MFKeyboardClientRepublishLastFrameForState(testState);
    assert(published.count == 2 && "a repeated state with the same generation republishes nothing");
    // 5. After the keyboard hid, a new generation republishes nothing visible.
    MFKeyboardClientRememberKeyboardNotification(KeyboardNotification(UIKeyboardWillHideNotification, CGRectMake(0, 852, 393, 352)));
    assert(published.count == 3 && ![published[2][@"visible"] boolValue]);
    testState = State(YES, 4);
    MFKeyboardClientRepublishLastFrameForState(testState);
    assert(published.count == 3 && "a hidden keyboard is not republished");
    puts("PASS keyboard frame republish: a visible keyboard frame is republished once per new active generation, never for an inactive target or a hidden keyboard");
}}
EOM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-function -framework Foundation -framework CoreGraphics -I "$MF_ROOT/tests/fixtures/SceneStateUIKit" -I "$MF_ROOT" -I "$MF_TMP" "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
