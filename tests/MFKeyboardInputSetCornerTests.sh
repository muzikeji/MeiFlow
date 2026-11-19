#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-keyboard-corners.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT/Runtime/MFKeyboardClientRuntime.m" "$MF_TMP" <<'PY'
import sys
from pathlib import Path
src = open(sys.argv[1], encoding='utf-8').read()
out = Path(sys.argv[2])
def part(start, end, keep_end=False):
    a = src.index(start); b = src.index(end, a)
    return src[a:b + (len(end) if keep_end else 0)]
(out / 'slice.m').write_text(part('static void MFKeyboardClientRoundInputHostViews', 'static void MFKeyboardClientPublishFrame'))
# What the intersection hook does with the keyboard window, and the two observers.
(out / 'hook.inc').write_text(part('    UIWindow *keyboardWindow = MFKeyboardClientObjectGetter(', '    if (UIInterfaceOrientationIsLandscape('))
(out / 'observers.inc').write_text(
    part('    MFKeyboardClientDidChangeFrameObserver = [center', '    }];', keep_end=True) + '\n' +
    part('    MFKeyboardClientStateObserver = [center', '    }];', keep_end=True))
PY
cat > "$MF_TMP/test.m" <<'EOM'
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#include <assert.h>
@interface UIView : NSObject
@property (nonatomic) CGRect frame;
@property (nonatomic) BOOL hidden;
@property (nonatomic, strong) CALayer *layer;
@property (nonatomic, copy) NSArray<UIView *> *subviews;
- (CGRect)bounds;
@end
@implementation UIView
- (CGRect)bounds { return (CGRect){CGPointZero, self.frame.size}; }
- (instancetype)init {
    if ((self = [super init])) { _layer = [CALayer layer]; _subviews = @[]; }
    return self;
}
@end
#define MF_TEST_VIEW(Name) @interface Name : UIView @end @implementation Name @end
MF_TEST_VIEW(UIWindow)
MF_TEST_VIEW(UIInputSetContainerView)
MF_TEST_VIEW(UIInputSetHostView)
MF_TEST_VIEW(_UIRemoteKeyboardPlaceholderView)
MF_TEST_VIEW(_UIKBCompatInputView)
MF_TEST_VIEW(TUISystemInputAssistantView)
MF_TEST_VIEW(AWECommentMiniEmoticonPanelView)

static NSHashTable<UIView *> *MFKeyboardClientMaskedInputSets;
static __weak UIWindow *MFKeyboardClientKeyboardWindow;
static BOOL testActive;
static UIWindow *testKeyboardWindow;
static BOOL MFKeyboardClientExternalizationActive(void) { return testActive; }
#include "slice.m"

static void MFKeyboardClientRepublishLastFrameForState(NSDictionary *state) { (void)state; }
static void MFKeyboardClientRememberKeyboardNotification(NSNotification *notification) { (void)notification; }
static id MFKeyboardClientObjectGetter(id object, NSString *selectorName) {
    (void)object;
    assert([selectorName isEqualToString:@"keyboardWindow"]);
    return testKeyboardWindow;
}
static NSString * const MFKeyboardExternalizationStateDidChangeNotification = @"test.keyboard.state";
static NSString * const UIKeyboardDidChangeFrameNotification = @"test.keyboard.frame";
static id MFKeyboardClientStateObserver;
static id MFKeyboardClientDidChangeFrameObserver;
static void HookReadsTheKeyboardWindow(void) {
    id remoteKeyboards = nil;
#include "hook.inc"
}
static void RegisterObservers(void) {
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
#include "observers.inc"
}
static void Post(NSString *name) {
    [NSNotificationCenter.defaultCenter postNotificationName:name object:nil userInfo:@{}];
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
}
static void StateChanged(BOOL active) {
    testActive = active;
    Post(MFKeyboardExternalizationStateDidChangeNotification);
}

static const CACornerMask MFTestAllCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner |
    kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;

static id View(Class cls, CGRect frame) {
    UIView *view = [cls new];
    view.frame = frame;
    return view;
}
static UIWindow *Window(UIInputSetHostView *host) {
    UIInputSetContainerView *container = View(UIInputSetContainerView.class, CGRectMake(0, 0, 393, 852));
    container.subviews = @[host];
    UIWindow *window = View(UIWindow.class, CGRectMake(0, 0, 393, 852));
    window.subviews = @[container];
    return window;
}
static BOOL Untouched(UIView *view) {
    return view.layer.cornerRadius == 0.0 && view.layer.maskedCorners == MFTestAllCorners && !view.layer.masksToBounds;
}
// The keyboard draws below its own view's bounds (UIKit logged a 241 pt view
// for a 278 pt keyboard), so that view must never clip: the set carries a mask
// that starts under the clear band with rounded top corners and has no bottom.
static UIInputSetHostView *testSet;
static BOOL CarriesTopCorners(UIView *keyboard) {
    CAShapeLayer *mask = (CAShapeLayer *)testSet.layer.mask;
    if (![mask isKindOfClass:CAShapeLayer.class] || mask.path == NULL) return NO;
    CGFloat top = CGRectGetMinY(keyboard.frame), width = CGRectGetWidth(testSet.frame);
    BOOL (^inside)(CGFloat, CGFloat) = ^BOOL(CGFloat px, CGFloat py) {
        return CGPathContainsPoint(mask.path, NULL, CGPointMake(px, py), false);
    };
    return keyboard.layer.cornerRadius == 3.0 && !keyboard.layer.masksToBounds &&
        keyboard.layer.maskedCorners == MFTestAllCorners &&
        inside(width / 2, top + 1) && inside(1, top + 40) && inside(width - 1, top + 40) &&
        inside(width / 2, CGRectGetHeight(testSet.frame) + 500) &&
        !inside(1, top + 1) && !inside(width - 1, top + 1) && !inside(width / 2, top - 1);
}
static BOOL KeyboardUntouched(UIView *keyboard) {
    return testSet.layer.mask == nil && keyboard.layer.cornerRadius == 3.0 && !keyboard.layer.masksToBounds;
}
static BOOL SetRounded(UIView *host) {
    return host.layer.cornerRadius == 28.0 && host.layer.maskedCorners == MFTestAllCorners && host.layer.masksToBounds;
}

int main(void) { @autoreleasepool {
    // The frames are the two input sets UIKit logged on the iPhone 15 Pro (17.1.1).
    // WeChat's chat field: the keyboard fills the set.
    UIInputSetHostView *plain = View(UIInputSetHostView.class, CGRectMake(0, 573.67, 393, 278.33));
    UIView *plainKeyboard = View(_UIKBCompatInputView.class, CGRectMake(0, 0, 393, 278.33));
    UIView *plainAssistant = View(TUISystemInputAssistantView.class, CGRectMake(0, 0, 393, 0));
    plainAssistant.hidden = YES;
    plain.subviews = @[plainKeyboard, plainAssistant];
    MFKeyboardClientRoundInputHostViews(Window(plain));
    assert(SetRounded(plain) && Untouched(plainKeyboard) && Untouched(plainAssistant) &&
           "a set the keyboard fills is rounded as a whole");

    // Douyin's comment field: the keyboard scene keeps a 40 pt placeholder for the
    // accessory row the App's own scene draws; the keyboard starts below it.
    UIInputSetHostView *set = View(UIInputSetHostView.class, CGRectMake(0, 533.67, 393, 318.33));
    UIView *placeholder = View(_UIRemoteKeyboardPlaceholderView.class, CGRectMake(0, 0, 393, 40));
    UIView *keyboard = View(_UIKBCompatInputView.class, CGRectMake(0, 40, 393, 278.33));
    UIView *assistant = View(TUISystemInputAssistantView.class, CGRectMake(0, 40, 393, 0));
    assistant.hidden = YES;
    keyboard.layer.cornerRadius = 3.0;
    set.subviews = @[placeholder, keyboard, assistant];
    testSet = set;
    UIWindow *window = Window(set);
    MFKeyboardClientRoundInputHostViews(window);
    assert(SetRounded(set) && Untouched(placeholder) && Untouched(assistant));
    assert(CarriesTopCorners(keyboard) &&
           "the keyboard below a clear accessory placeholder carries the set's top corners");
    MFKeyboardClientRoundInputHostViews(window);
    assert(CarriesTopCorners(keyboard) && "a second pass changes nothing");

    // No longer shown through the carrier: the keyboard gets its own corners back,
    // so the accessory row and the keyboard are one block again in the App.
    MFKeyboardClientRoundInputHostViews(nil);
    assert(KeyboardUntouched(keyboard) && "nothing of ours stays on the set or the keyboard");
    assert(SetRounded(set));

    // The same field again, then one without an accessory: the placeholder is gone
    // and the keyboard fills the set.
    MFKeyboardClientRoundInputHostViews(window);
    assert(CarriesTopCorners(keyboard));
    keyboard.frame = CGRectMake(0, 0, 393, 278.33);
    set.subviews = @[keyboard, assistant];
    MFKeyboardClientRoundInputHostViews(window);
    assert(KeyboardUntouched(keyboard) && SetRounded(set) &&
           "without the placeholder the set's own corners are the visible ones");

    // Something drawn across the placeholder's band keeps the set's own corners.
    UIInputSetHostView *covered = View(UIInputSetHostView.class, CGRectMake(0, 533.67, 393, 318.33));
    UIView *coveredKeyboard = View(_UIKBCompatInputView.class, CGRectMake(0, 40, 393, 278.33));
    covered.subviews = @[View(_UIRemoteKeyboardPlaceholderView.class, CGRectMake(0, 0, 393, 40)), coveredKeyboard,
                         View(UIView.class, CGRectMake(0, 0, 393, 318.33))];
    MFKeyboardClientRoundInputHostViews(Window(covered));
    assert(SetRounded(covered) && Untouched(coveredKeyboard) && covered.layer.mask == nil);

    // The App scene's own set is the mirror image: the accessory is drawn at the
    // top and the placeholder stands for the keyboard below it.
    UIInputSetHostView *appSet = View(UIInputSetHostView.class, CGRectMake(0, 533.67, 393, 318.33));
    UIView *accessory = View(AWECommentMiniEmoticonPanelView.class, CGRectMake(0, 0, 393, 40));
    appSet.subviews = @[accessory, View(_UIRemoteKeyboardPlaceholderView.class, CGRectMake(0, 40, 393, 278.33))];
    MFKeyboardClientRoundInputHostViews(Window(appSet));
    assert(SetRounded(appSet) && Untouched(accessory) && appSet.layer.mask == nil);

    // The runtime: the intersection hook rounds the keyboard window UIKit names and
    // remembers it; a settled keyboard frame and the externalization state decide
    // from then on.
    RegisterObservers();
    @autoreleasepool {
        testKeyboardWindow = Window(set);
        testActive = YES;
        HookReadsTheKeyboardWindow();
        assert(MFKeyboardClientKeyboardWindow == testKeyboardWindow && SetRounded(set) &&
               KeyboardUntouched(keyboard) && "the hook saw the set before UIKit placed the accessory");
        keyboard.frame = CGRectMake(0, 40, 393, 278.33);
        set.subviews = @[placeholder, keyboard, assistant];
        Post(UIKeyboardDidChangeFrameNotification);
        assert(CarriesTopCorners(keyboard) && "the settled frame is rounded without waiting for another hook call");
        StateChanged(NO);
        assert(KeyboardUntouched(keyboard) &&
               "a target that is no longer active leaves the App's keyboard as UIKit made it");
        StateChanged(YES);
        assert(CarriesTopCorners(keyboard) &&
               "a keyboard that stayed up is rounded again when its target comes back, without a UIKit callback");
        testKeyboardWindow = nil;
    }
    assert(MFKeyboardClientKeyboardWindow == nil && "the keyboard window is not kept alive");
    StateChanged(YES);
    assert(KeyboardUntouched(keyboard) && "without a keyboard window nothing carries the corners");

    puts("PASS keyboard input set corners: a set the keyboard fills is rounded as a whole; below a clear accessory placeholder the set is masked from the keyboard's top with rounded corners and no bottom edge, the keyboard's own layer is never clipped, and the mask goes when the target is retired");
}}
EOM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -framework QuartzCore -framework CoreGraphics \
 "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
