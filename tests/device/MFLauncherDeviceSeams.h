// Seams for the launcher's on-device tests (audit phase 4, 2026-10-27).
//
// A device test compiles SmallWindow/Interaction/MFSmallWindowLauncherController.m
// into its own file. The three names below are redirected to test
// implementations before that import (their real headers are imported first,
// so only the calls inside the unit change): the App catalog the rail reads
// (the phone's own preferences must not decide a test), the lock state the
// taps and pans check (the phone may be locked while the suite runs), and the
// system-wide gesture registration (a SpringBoard service).
#import <UIKit/UIKit.h>
#import "SmallWindow/Interaction/MFSmallWindowAppCatalog.h"
#import "SmallWindow/System/MFSmallWindowSystemAdaptation.h"
#import "Runtime/MFSystemLockState.h"

@interface MFDeviceTestCatalog : NSObject
@property (nonatomic, copy) NSArray<NSString *> *quickItemIdentifiers;
@property (nonatomic, copy) NSArray<NSString *> *quickBundleIdentifiers;
@property (nonatomic, assign) NSUInteger revision;
@property (nonatomic, assign) NSUInteger reloads;
+ (instancetype)sharedCatalog;
- (void)reload;
@end
@implementation MFDeviceTestCatalog
+ (instancetype)sharedCatalog {
    static MFDeviceTestCatalog *catalog;
    if (catalog == nil) {
        catalog = [MFDeviceTestCatalog new];
        catalog.quickItemIdentifiers = @[];
        catalog.quickBundleIdentifiers = @[];
    }
    return catalog;
}
- (void)reload { self.reloads += 1; }
@end

static MFSystemLockStateResolution MFDeviceTestLockResolution = MFSystemLockStateResolutionUnlocked;
__attribute__((unused)) static MFSystemLockStateResolution MFDeviceTestLockState(NSString *__autoreleasing *route) {
    if (route) *route = @"device-test";
    return MFDeviceTestLockResolution;
}

static NSUInteger MFDeviceTestGestureRegistrations;
__attribute__((unused)) static BOOL MFDeviceTestRegisterGesture(UIGestureRecognizer *gestureRecognizer, NSDictionary<NSString *, id> *__autoreleasing *details) {
    (void)gestureRecognizer;
    MFDeviceTestGestureRegistrations += 1;
    if (details) *details = @{@"registeredBy": @"device-test"};
    return YES;
}

#define MFSmallWindowAppCatalog MFDeviceTestCatalog
#define MFResolveSystemLockState MFDeviceTestLockState
#define MFRegisterSystemGlobalGestureRecognizer MFDeviceTestRegisterGesture
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wnullability-completeness"
#import "SmallWindow/Interaction/MFSmallWindowLauncherController.m"
#pragma clang diagnostic pop
#undef MFSmallWindowAppCatalog
#undef MFResolveSystemLockState
#undef MFRegisterSystemGlobalGestureRecognizer

// The more panel's presentation is the one collaborator call that would put a
// panel on screen; the subclass counts it and answers a visibility the test sets.
@interface MFDeviceTestMorePanel : MFSmallWindowMorePanelController
@property (nonatomic, assign) NSUInteger shows;
@property (nonatomic, assign) BOOL fakeVisible;
@end
@implementation MFDeviceTestMorePanel
- (void)showAnimated:(BOOL)animated { (void)animated; self.shows += 1; }
- (BOOL)isVisible { return self.fakeVisible; }
@end

// The main queue drains only while the main run loop runs.
__attribute__((unused)) static void MFDeviceTestPumpMainQueue(void) {
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
}
