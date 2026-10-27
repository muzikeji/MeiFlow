// On the device (audit phase 4, 2026-10-27): the real launcher's Panda
// interaction — a swipe expands the App rail only past the physical
// threshold, a release keeps the state, an outside touch collapses it on
// the next turn, a stale collapse is rejected, a touch while the more panel
// is up or inside a control is ignored, and a cancelled pan restores what
// the pan started from — on real UIKit windows, views and coordinate spaces
// (the Foundation slice of the same name modelled those with stand-ins).
// The display of a process without SpringBoard is never landscape, so the
// launcher's own layout cannot resolve the Panda geometry here: the test
// re-arms the geometry flag after each layout the setter runs, and does not
// assert the rail's on-screen visibility.
#import "MFLauncherDeviceSeams.h"
#include <assert.h>

@interface MFDeviceTestPan : UIPanGestureRecognizer
@property (nonatomic, assign) UIGestureRecognizerState fakeState;
@property (nonatomic, assign) CGPoint fakeTranslation;
@end
@implementation MFDeviceTestPan
- (UIGestureRecognizerState)state { return self.fakeState; }
- (CGPoint)translationInView:(UIView *)view { (void)view; return self.fakeTranslation; }
@end

@interface MFDeviceTestTouch : UITouch
@property (nonatomic, strong) UIWindow *fakeWindow;
@property (nonatomic, strong) UIView *fakeView;
@property (nonatomic, assign) CGPoint point;
@end
@implementation MFDeviceTestTouch
- (UIWindow *)window { return self.fakeWindow; }
- (UIView *)view { return self.fakeView; }
- (CGPoint)locationInView:(UIView *)view { (void)view; return self.point; }
@end

// What a resolved landscape layout would leave behind: the geometry flag and
// a shown rail. The launcher's own layout ran and, unable to resolve the
// geometry in this process, hid the rail.
static void MFDeviceTestRearmGeometry(MFSmallWindowLauncherController *launcher) {
    launcher.pandaGeometryResolved = YES;
    launcher.landscapeRailVisible = launcher.landscapeRailRequestedVisible;
    launcher.landscapeRailView.hidden = !launcher.landscapeRailRequestedVisible;
}

int main(void) {
    @autoreleasepool {
        MFSmallWindowLauncherController *launcher = [MFSmallWindowLauncherController new];
        MFPassThroughWindow *window = [[MFPassThroughWindow alloc] initWithFrame:CGRectMake(0, 0, 393, 852)];
        UIView *rootView = [[UIView alloc] initWithFrame:window.bounds];
        [window addSubview:rootView];
        UIButton *orb = [UIButton buttonWithType:UIButtonTypeCustom];
        orb.frame = CGRectMake(0, 0, 58, 58);
        [rootView addSubview:orb];
        UIView *rail = [[UIView alloc] initWithFrame:CGRectMake(58, 71, 40, 317)];
        [rootView addSubview:rail];
        launcher.window = window;
        launcher.rootView = rootView;
        launcher.pandaOrbButton = orb;
        launcher.landscapeRailView = rail;
        MFDeviceTestMorePanel *panel = [[MFDeviceTestMorePanel alloc] initWithHostView:rootView];
        launcher.morePanelController = panel;
        launcher.orientationRouteResolved = YES;
        launcher.landscapeMode = YES;
        launcher.pandaGeometryResolved = YES;
        launcher.resolvedDisplayOrientation = UIInterfaceOrientationLandscapeLeft;
        __weak MFSmallWindowLauncherController *weakLauncher = launcher;
        __block NSUInteger transitions = 0;
        launcher.appSelectionExpansionHandler = ^(BOOL expanded) {
            weakLauncher.landscapeQuickSessionDockVisible = !expanded;
            transitions += 1;
        };

        // A swipe expands only past the physical threshold; the release keeps it.
        MFDeviceTestPan *pan = [MFDeviceTestPan new];
        pan.fakeState = UIGestureRecognizerStateBegan;
        [launcher handlePandaOrbPan:pan];
        assert(!launcher.appSelectionExpanded && "a touch-down expands nothing");
        pan.fakeState = UIGestureRecognizerStateChanged;
        pan.fakeTranslation = CGPointMake(4, 1);
        [launcher handlePandaOrbPan:pan];
        assert(!launcher.appSelectionExpanded && "4 pt is below the swipe threshold");
        pan.fakeTranslation = CGPointMake(28, 2);
        [launcher handlePandaOrbPan:pan];
        assert(launcher.appSelectionExpanded && transitions == 1 && "an outward swipe expands once");
        MFDeviceTestRearmGeometry(launcher);
        pan.fakeState = UIGestureRecognizerStateEnded;
        [launcher handlePandaOrbPan:pan];
        assert(launcher.appSelectionExpanded && transitions == 1 && "the release keeps the expansion");

        // The outside observer: registered through the system seam, installed once.
        [launcher ensurePandaOutsideObserverInstalled];
        [launcher ensurePandaOutsideObserverInstalled];
        assert(launcher.pandaOutsideObserverRegistered && MFDeviceTestGestureRegistrations == 1 &&
               launcher.pandaOutsideObserver != nil);
        MFLauncherOutsideTouchObserver *observer = launcher.pandaOutsideObserver;
        MFDeviceTestTouch *touch = [MFDeviceTestTouch new];
        touch.fakeWindow = window;
        touch.point = CGPointMake(75, 100);
        assert(![observer gestureRecognizer:observer shouldReceiveTouch:touch] && "the observer never takes the touch");
        MFDeviceTestPumpMainQueue();
        assert(launcher.appSelectionExpanded && "a touch inside the rail keeps the expansion");

        // Native UIKit hit ownership wins over the point: a view inside the rail.
        UIView *button = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 10, 10)];
        [rail addSubview:button];
        touch.fakeView = button;
        touch.point = CGPointMake(500, 300);
        [observer gestureRecognizer:observer shouldReceiveTouch:touch];
        MFDeviceTestPumpMainQueue();
        assert(launcher.appSelectionExpanded && "a touch owned by a rail control keeps the expansion");
        touch.fakeView = nil;

        // A system gesture window placed elsewhere on the display: its point
        // converts through UIKit's coordinate spaces into the launcher window
        // (a window rotated by its scene cannot be made in a process without
        // SpringBoard; a window offset on the display can, and takes the same
        // conversion path).
        UIWindow *foreign = [[UIWindow alloc] initWithFrame:CGRectMake(-10, -60, 393, 852)];
        touch.fakeWindow = foreign;
        touch.point = CGPointMake(84, 150);
        CGPoint converted = CGPointZero;
        MFLauncherPandaTouchRegion region = MFLauncherClassifyPandaTouch(touch, window, @[orb, rail], &converted);
        printf("foreign window touch -> launcher window point %s region=%lu\n", NSStringFromCGPoint(converted).UTF8String, (unsigned long)region);
        assert(region == MFLauncherPandaTouchInside && fabs(converted.x - 74) < 1 && fabs(converted.y - 90) < 1 &&
               "a foreign-window point is converted between the windows' coordinate spaces, then classified");
        [observer gestureRecognizer:observer shouldReceiveTouch:touch];
        MFDeviceTestPumpMainQueue();
        assert(launcher.appSelectionExpanded && "a foreign-window touch inside the rail keeps the expansion");

        // An outside touch collapses on the next turn, not inside the recognizer.
        touch.fakeWindow = window;
        touch.point = CGPointMake(300, 700);
        assert(MFLauncherClassifyPandaTouch(touch, window, @[orb, rail], NULL) == MFLauncherPandaTouchOutside);
        assert(![observer gestureRecognizer:observer shouldReceiveTouch:touch] && ![observer canPreventGestureRecognizer:pan]);
        assert(launcher.appSelectionExpanded && "the collapse waits for the next turn");
        MFDeviceTestPumpMainQueue();
        assert(!launcher.appSelectionExpanded && transitions == 2 && "an outside touch collapses the rail");

        // A collapse queued before a newer intent is stale and ignored.
        [launcher setLandscapeRailRequestedVisible:YES animated:NO reason:@"test"];
        MFDeviceTestRearmGeometry(launcher);
        [observer gestureRecognizer:observer shouldReceiveTouch:touch];
        [launcher setLandscapeRailRequestedVisible:NO animated:NO reason:@"new-intent"];
        [launcher setLandscapeRailRequestedVisible:YES animated:NO reason:@"new-intent"];
        MFDeviceTestRearmGeometry(launcher);
        MFDeviceTestPumpMainQueue();
        assert(launcher.appSelectionExpanded && "a stale collapse does not undo a newer expansion");

        // While the more panel is up, outside touches are the panel's business.
        panel.fakeVisible = YES;
        [observer gestureRecognizer:observer shouldReceiveTouch:touch];
        MFDeviceTestPumpMainQueue();
        assert(launcher.appSelectionExpanded && "the panel owns outside touches");
        panel.fakeVisible = NO;

        // A cancelled pan restores the state the pan started from, in physical
        // terms: with the root rotated a quarter turn, the view translation
        // that is an outward swipe on the display runs along the view's y axis.
        [launcher setLandscapeRailRequestedVisible:NO animated:NO reason:@"rotate"];
        MFDeviceTestRearmGeometry(launcher);
        rail.transform = CGAffineTransformIdentity;
        rootView.transform = CGAffineTransformMakeRotation(M_PI_2);
        pan.fakeState = UIGestureRecognizerStateBegan;
        pan.fakeTranslation = CGPointZero;
        [launcher handlePandaOrbPan:pan];
        pan.fakeState = UIGestureRecognizerStateChanged;
        pan.fakeTranslation = CGPointMake(2, -28);
        [launcher handlePandaOrbPan:pan];
        assert(launcher.appSelectionExpanded && "the swipe direction is read on the display, not the view");
        MFDeviceTestRearmGeometry(launcher);
        pan.fakeState = UIGestureRecognizerStateCancelled;
        [launcher handlePandaOrbPan:pan];
        assert(!launcher.appSelectionExpanded && "a cancelled pan restores the collapsed start state");

        // Locked, the pan is inert.
        MFDeviceTestLockResolution = MFSystemLockStateResolutionLocked;
        MFDeviceTestRearmGeometry(launcher);
        pan.fakeState = UIGestureRecognizerStateBegan;
        [launcher handlePandaOrbPan:pan];
        pan.fakeState = UIGestureRecognizerStateChanged;
        pan.fakeTranslation = CGPointMake(2, -28);
        [launcher handlePandaOrbPan:pan];
        assert(!launcher.appSelectionExpanded && "a locked SpringBoard ignores the Panda pan");
        MFDeviceTestLockResolution = MFSystemLockStateResolutionUnlocked;
    }
    puts("PASS launcher panda interaction (device): swipe threshold, physical direction, stable release, passive outside collapse on the next turn, stale rejection, panel ownership, cancel restore, lock");
    return 0;
}
