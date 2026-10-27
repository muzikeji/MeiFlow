// On the device (audit phase 4, 2026-10-27): the real launcher rebuilds and
// synchronizes its landscape App rail against a catalog the test controls,
// and refuses taps from buttons that are no longer in the rail. Replaces the
// Foundation slice of the same name. The catalog and the lock state are the
// seams (MFLauncherDeviceSeams.h).
#import "MFLauncherDeviceSeams.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        MFDeviceTestCatalog *catalog = MFDeviceTestCatalog.sharedCatalog;
        MFSmallWindowLauncherController *launcher = [MFSmallWindowLauncherController new];
        launcher.rootView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 393, 852)];
        launcher.landscapeRailScrollView = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 0, 52, 317)];
        [launcher.rootView addSubview:launcher.landscapeRailScrollView];
        UIView *host = [[UIView alloc] initWithFrame:launcher.rootView.bounds];
        MFDeviceTestMorePanel *panel = [[MFDeviceTestMorePanel alloc] initWithHostView:host];
        launcher.morePanelController = panel;
        __block NSUInteger selections = 0;
        __block NSString *lastBundle = nil;
        launcher.launchHandler = ^(NSString *bundleIdentifier, MFSmallWindowRequestSource source,
                                   MFSmallWindowLauncherMiniAnchorSide side, BOOL sideValid) {
            (void)source; (void)side; (void)sideValid;
            selections += 1;
            lastBundle = bundleIdentifier;
        };

        catalog.quickItemIdentifiers = @[@"app:com.test.a", @"app:com.test.b"];
        [launcher rebuildLandscapeRailButtons];
        assert(launcher.landscapeRailButtons.count == 3 && "two Apps and the ellipsis");
        assert(([launcher.landscapeRailItemIdentifiers isEqualToArray:@[@"app:com.test.a", @"app:com.test.b", MFLauncherMoreItemIdentifier]]));
        for (UIButton *button in launcher.landscapeRailButtons) {
            assert(button.superview == launcher.landscapeRailScrollView && "every rail button sits in the rail");
        }
        UIButton *old = launcher.landscapeRailButtons[0];

        // Changes while hidden, including equal-count replacements and reordering.
        catalog.quickItemIdentifiers = @[@"app:com.test.b", @"app:com.test.c"];
        [launcher synchronizeLandscapeRailCatalog];
        assert(([launcher.landscapeRailItemIdentifiers isEqualToArray:@[@"app:com.test.b", @"app:com.test.c", MFLauncherMoreItemIdentifier]]));
        [launcher landscapeRailButtonTapped:old];
        assert(selections == 0 && "a button that left the rail cannot select");
        UIButton *stable = launcher.landscapeRailButtons[0];
        [launcher synchronizeLandscapeRailCatalog];
        assert(launcher.landscapeRailButtons[0] == stable && "an unchanged catalog keeps its buttons");
        [launcher landscapeRailButtonTapped:stable];
        assert(selections == 1 && [lastBundle isEqualToString:@"com.test.b"] && "a rail button launches its App");
        catalog.quickItemIdentifiers = @[@"app:com.test.c", @"app:com.test.b"];
        [launcher synchronizeLandscapeRailCatalog];
        assert([launcher.landscapeRailButtons[0].accessibilityIdentifier isEqualToString:@"app:com.test.c"] && "reordering rebuilds in catalog order");
        UIButton *removed = launcher.landscapeRailButtons[0];
        catalog.quickItemIdentifiers = @[];
        [launcher landscapeRailButtonTapped:removed];
        assert(selections == 1 && "a button whose item left the catalog cannot select, even before the rail is rebuilt");
        [launcher synchronizeLandscapeRailCatalog];
        assert(launcher.landscapeRailButtons.count == 1 && "only the ellipsis remains");
        [launcher landscapeRailButtonTapped:launcher.landscapeRailButtons[0]];
        assert(panel.shows == 1 && selections == 1 && "the ellipsis opens the more panel");
        launcher.hiddenForActiveWindow = YES;
        [launcher landscapeRailButtonTapped:launcher.landscapeRailButtons[0]];
        assert(panel.shows == 1 && "hidden for an active window, the ellipsis opens nothing");
        assert(catalog.reloads > 0 && "the rail reads the catalog fresh");
    }
    puts("PASS launcher rail synchronization (device): hidden change, same-count replacement, order, stable cache, stale tap refusal, ellipsis");
    return 0;
}
