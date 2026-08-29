#import <Foundation/Foundation.h>

#include <stdio.h>

#import "../SmallWindow/Interaction/MFSmallWindowLauncherController.h"

static int failures;

#define MF_ASSERT_TRUE(expression) do {                                      \
    if (!(expression)) {                                                     \
        fprintf(stderr, "FAIL %s:%d: %s\n", __FILE__, __LINE__,            \
                #expression);                                                \
        failures += 1;                                                       \
    }                                                                        \
} while (0)

#define MF_ASSERT_FALSE(expression) MF_ASSERT_TRUE(!(expression))

static BOOL MFAllowsPortraitGesture(
    MFSmallWindowLauncherOrientationDecision decision
) {
    return MFSmallWindowLauncherPortraitCornerGestureAllowed(
        decision,
        YES,  // SmallWindowEnabled
        YES,  // EdgeGestureEnabled
        NO,   // hiddenForActiveWindow
        NO,   // fanMenuVisible
        NO,   // appPanelVisible
        NO    // locked
    );
}

int main(void) {
    @autoreleasepool {
        // The App may publish active=no before SpringBoard commits Home.  That
        // transient has no trustworthy orientation and must fail closed.
        MFSmallWindowLauncherOrientationDecision inactiveApp =
            MFSmallWindowLauncherOrientationDecisionForEvidence(
                MFSmallWindowLauncherOrientationEvidenceUnresolved,
                MFSmallWindowLauncherFrontmostStateApplication,
                NO,
                NO
            );
        MF_ASSERT_FALSE(inactiveApp.resolved);
        MF_ASSERT_FALSE(MFAllowsPortraitGesture(inactiveApp));

        // Once Workspace commits Home, the same missing App bridge is no
        // longer relevant: Home is a SpringBoard-owned portrait route.
        MFSmallWindowLauncherOrientationDecision homeCommit =
            MFSmallWindowLauncherOrientationDecisionForEvidence(
                MFSmallWindowLauncherOrientationEvidenceUnresolved,
                MFSmallWindowLauncherFrontmostStateHome,
                NO,
                NO
            );
        MF_ASSERT_TRUE(homeCommit.resolved);
        MF_ASSERT_FALSE(homeCommit.landscape);
        MF_ASSERT_TRUE(MFAllowsPortraitGesture(homeCommit));

        // During App -> Home commit, a system orientation accessor can lag one
        // transition behind the authoritative front-display owner.  A known
        // Home owner is portrait even when that accessor still says landscape.
        MFSmallWindowLauncherOrientationDecision homeWithStaleLandscape =
            MFSmallWindowLauncherOrientationDecisionForEvidence(
                MFSmallWindowLauncherOrientationEvidenceLandscape,
                MFSmallWindowLauncherFrontmostStateHome,
                NO,
                NO
            );
        MF_ASSERT_TRUE(homeWithStaleLandscape.resolved);
        MF_ASSERT_FALSE(homeWithStaleLandscape.landscape);
        MF_ASSERT_TRUE(MFAllowsPortraitGesture(homeWithStaleLandscape));

        MFSmallWindowLauncherOrientationDecision homeWithConflict =
            MFSmallWindowLauncherOrientationDecisionForEvidence(
                MFSmallWindowLauncherOrientationEvidenceConflict,
                MFSmallWindowLauncherFrontmostStateHome,
                YES,
                YES
            );
        MF_ASSERT_TRUE(homeWithConflict.resolved);
        MF_ASSERT_FALSE(homeWithConflict.landscape);
        MF_ASSERT_TRUE(MFAllowsPortraitGesture(homeWithConflict));

        // Touch-down self-heal is modeled by replacing the stale cached
        // decision with a fresh live Home decision before applying the gates.
        MFSmallWindowLauncherOrientationDecision staleCache = inactiveApp;
        MF_ASSERT_FALSE(MFAllowsPortraitGesture(staleCache));
        MFSmallWindowLauncherOrientationDecision liveTouchDown = homeCommit;
        MF_ASSERT_TRUE(MFAllowsPortraitGesture(liveTouchDown));

        // For a known foreground Application, system-side evidence is
        // authoritative.  A stale portrait bridge can never enable the bottom
        // corners over a real landscape foreground.
        MFSmallWindowLauncherOrientationDecision realLandscape =
            MFSmallWindowLauncherOrientationDecisionForEvidence(
                MFSmallWindowLauncherOrientationEvidenceLandscape,
                MFSmallWindowLauncherFrontmostStateApplication,
                YES,
                NO
            );
        MF_ASSERT_TRUE(realLandscape.resolved);
        MF_ASSERT_TRUE(realLandscape.landscape);
        MF_ASSERT_FALSE(MFAllowsPortraitGesture(realLandscape));

        MFSmallWindowLauncherOrientationDecision systemPortrait =
            MFSmallWindowLauncherOrientationDecisionForEvidence(
                MFSmallWindowLauncherOrientationEvidencePortrait,
                MFSmallWindowLauncherFrontmostStateApplication,
                YES,
                YES
            );
        MF_ASSERT_TRUE(systemPortrait.resolved);
        MF_ASSERT_FALSE(systemPortrait.landscape);
        MF_ASSERT_TRUE(MFAllowsPortraitGesture(systemPortrait));

        MFSmallWindowLauncherOrientationDecision inactiveBridgeWithSystem =
            MFSmallWindowLauncherOrientationDecisionForEvidence(
                MFSmallWindowLauncherOrientationEvidencePortrait,
                MFSmallWindowLauncherFrontmostStateApplication,
                NO,
                YES
            );
        MF_ASSERT_TRUE(inactiveBridgeWithSystem.resolved);
        MF_ASSERT_FALSE(inactiveBridgeWithSystem.landscape);
        MF_ASSERT_TRUE(MFAllowsPortraitGesture(inactiveBridgeWithSystem));

        // A transiently unresolved frontmost owner must not discard verified
        // main-display orientation evidence.
        MFSmallWindowLauncherOrientationDecision systemOnlyPortrait =
            MFSmallWindowLauncherOrientationDecisionForEvidence(
                MFSmallWindowLauncherOrientationEvidencePortrait,
                MFSmallWindowLauncherFrontmostStateUnresolved,
                NO,
                NO
            );
        MF_ASSERT_TRUE(systemOnlyPortrait.resolved);
        MF_ASSERT_FALSE(systemOnlyPortrait.landscape);
        MF_ASSERT_TRUE(MFAllowsPortraitGesture(systemOnlyPortrait));

        // Apple Apps do not run the App-side bridge.  SpringBoard's current
        // display evidence must therefore be sufficient in either direction.
        MFSmallWindowLauncherOrientationDecision applePortrait =
            MFSmallWindowLauncherOrientationDecisionForEvidence(
                MFSmallWindowLauncherOrientationEvidencePortrait,
                MFSmallWindowLauncherFrontmostStateApplication,
                NO,
                NO
            );
        MF_ASSERT_TRUE(applePortrait.resolved);
        MF_ASSERT_FALSE(applePortrait.landscape);
        MF_ASSERT_TRUE(MFAllowsPortraitGesture(applePortrait));

        MFSmallWindowLauncherOrientationDecision appleLandscape =
            MFSmallWindowLauncherOrientationDecisionForEvidence(
                MFSmallWindowLauncherOrientationEvidenceLandscape,
                MFSmallWindowLauncherFrontmostStateApplication,
                NO,
                NO
            );
        MF_ASSERT_TRUE(appleLandscape.resolved);
        MF_ASSERT_TRUE(appleLandscape.landscape);
        MF_ASSERT_FALSE(MFAllowsPortraitGesture(appleLandscape));

        // A bridge remains a valid supplement when SpringBoard cannot resolve
        // system orientation, but only for a known foreground Application.
        MFSmallWindowLauncherOrientationDecision bridgedPortrait =
            MFSmallWindowLauncherOrientationDecisionForEvidence(
                MFSmallWindowLauncherOrientationEvidenceUnresolved,
                MFSmallWindowLauncherFrontmostStateApplication,
                YES,
                NO
            );
        MF_ASSERT_TRUE(bridgedPortrait.resolved);
        MF_ASSERT_FALSE(bridgedPortrait.landscape);
        MF_ASSERT_TRUE(MFAllowsPortraitGesture(bridgedPortrait));

        MFSmallWindowLauncherOrientationDecision bridgedLandscape =
            MFSmallWindowLauncherOrientationDecisionForEvidence(
                MFSmallWindowLauncherOrientationEvidenceUnresolved,
                MFSmallWindowLauncherFrontmostStateApplication,
                YES,
                YES
            );
        MF_ASSERT_TRUE(bridgedLandscape.resolved);
        MF_ASSERT_TRUE(bridgedLandscape.landscape);
        MF_ASSERT_FALSE(MFAllowsPortraitGesture(bridgedLandscape));

        // Conflicting valid SpringBoard getters are different from having no
        // system getter at all.  A bridge must not override that conflict.
        MFSmallWindowLauncherOrientationDecision conflictingSystem =
            MFSmallWindowLauncherOrientationDecisionForEvidence(
                MFSmallWindowLauncherOrientationEvidenceConflict,
                MFSmallWindowLauncherFrontmostStateApplication,
                YES,
                NO
            );
        MF_ASSERT_FALSE(conflictingSystem.resolved);
        MF_ASSERT_FALSE(MFAllowsPortraitGesture(conflictingSystem));

        MFSmallWindowLauncherOrientationDecision invalidSystem =
            MFSmallWindowLauncherOrientationDecisionForEvidence(
                (MFSmallWindowLauncherOrientationEvidence)NSUIntegerMax,
                MFSmallWindowLauncherFrontmostStateApplication,
                NO,
                NO
            );
        MF_ASSERT_FALSE(invalidSystem.resolved);
        MF_ASSERT_FALSE(MFAllowsPortraitGesture(invalidSystem));

        MFSmallWindowLauncherOrientationDecision unresolvedFrontmost =
            MFSmallWindowLauncherOrientationDecisionForEvidence(
                MFSmallWindowLauncherOrientationEvidenceUnresolved,
                MFSmallWindowLauncherFrontmostStateUnresolved,
                YES,
                NO
            );
        MF_ASSERT_FALSE(unresolvedFrontmost.resolved);
        MF_ASSERT_FALSE(MFAllowsPortraitGesture(unresolvedFrontmost));

        // Live orientation refresh must not bypass system/product gates. A
        // MeiFlow backend transition is deliberately not an input-capture gate;
        // the Router queues the selected App intent instead.
        MF_ASSERT_FALSE(MFSmallWindowLauncherPortraitCornerGestureAllowed(
            homeCommit, YES, YES, NO, NO, NO, YES));
        MF_ASSERT_TRUE(MFSmallWindowLauncherPortraitCornerGestureAllowed(
            homeCommit, YES, YES, NO, NO, NO, NO));
        MF_ASSERT_FALSE(MFSmallWindowLauncherPortraitCornerGestureAllowed(
            homeCommit, YES, YES, YES, NO, NO, NO));
        MF_ASSERT_FALSE(MFSmallWindowLauncherPortraitCornerGestureAllowed(
            homeCommit, NO, YES, NO, NO, NO, NO));
        MF_ASSERT_FALSE(MFSmallWindowLauncherPortraitCornerGestureAllowed(
            homeCommit, YES, NO, NO, NO, NO, NO));
        MF_ASSERT_FALSE(MFSmallWindowLauncherPortraitCornerGestureAllowed(
            homeCommit, YES, YES, NO, YES, NO, NO));
        MF_ASSERT_FALSE(MFSmallWindowLauncherPortraitCornerGestureAllowed(
            homeCommit, YES, YES, NO, NO, YES, NO));

        MFSmallWindowLauncherVisualWindowState visual = {0};
        MF_ASSERT_FALSE(MFSmallWindowLauncherVisualWindowShouldBeVisible(visual));

        visual.fanVisible = YES;
        MF_ASSERT_TRUE(MFSmallWindowLauncherVisualWindowShouldBeVisible(visual));

        visual = (MFSmallWindowLauncherVisualWindowState){
            .fanDismissalInFlight = YES
        };
        MF_ASSERT_TRUE(MFSmallWindowLauncherVisualWindowShouldBeVisible(visual));

        visual = (MFSmallWindowLauncherVisualWindowState){
            .morePanelVisible = YES
        };
        MF_ASSERT_TRUE(MFSmallWindowLauncherVisualWindowShouldBeVisible(visual));

        visual = (MFSmallWindowLauncherVisualWindowState){
            .pandaVisible = YES
        };
        MF_ASSERT_TRUE(MFSmallWindowLauncherVisualWindowShouldBeVisible(visual));

        visual = (MFSmallWindowLauncherVisualWindowState){
            .landscapeRailVisible = YES
        };
        MF_ASSERT_TRUE(MFSmallWindowLauncherVisualWindowShouldBeVisible(visual));

        visual.systemOccluded = YES;
        MF_ASSERT_FALSE(MFSmallWindowLauncherVisualWindowShouldBeVisible(visual));
        visual.systemOccluded = NO;
        visual.locked = YES;
        MF_ASSERT_FALSE(MFSmallWindowLauncherVisualWindowShouldBeVisible(visual));
        visual.locked = NO;
        visual.hiddenForActiveWindow = YES;
        MF_ASSERT_FALSE(MFSmallWindowLauncherVisualWindowShouldBeVisible(visual));

        // An animated fan dismissal owns visual visibility until its exact
        // completion. An empty nested hide (More's redundant hide) must not
        // release that ownership, and an older completion cannot release a
        // newer one.
        MFSmallWindowLauncherFanDismissalState dismissal = {0};
        NSUInteger firstDismissal =
            MFSmallWindowLauncherFanDismissalBegin(&dismissal, YES, YES);
        MF_ASSERT_TRUE(firstDismissal != 0);
        MF_ASSERT_TRUE(MFSmallWindowLauncherFanDismissalIsInFlight(
            dismissal));
        MF_ASSERT_TRUE(dismissal.activeGeneration == firstDismissal);

        MF_ASSERT_TRUE(MFSmallWindowLauncherFanDismissalBegin(
            &dismissal, NO, NO) == 0);
        MF_ASSERT_TRUE(dismissal.activeGeneration == firstDismissal);

        NSUInteger secondDismissal =
            MFSmallWindowLauncherFanDismissalBegin(&dismissal, YES, YES);
        MF_ASSERT_TRUE(secondDismissal != 0);
        MF_ASSERT_TRUE(secondDismissal != firstDismissal);
        MF_ASSERT_FALSE(MFSmallWindowLauncherFanDismissalComplete(
            &dismissal, firstDismissal));
        MF_ASSERT_TRUE(dismissal.activeGeneration == secondDismissal);

        MFSmallWindowLauncherFanDismissalInvalidate(&dismissal);
        MF_ASSERT_FALSE(MFSmallWindowLauncherFanDismissalComplete(
            &dismissal, secondDismissal));
        MF_ASSERT_FALSE(MFSmallWindowLauncherFanDismissalIsInFlight(
            dismissal));

        visual = (MFSmallWindowLauncherVisualWindowState){
            .fanVisible = YES,
            .fanDismissalInFlight =
                MFSmallWindowLauncherFanDismissalIsInFlight(dismissal)
        };
        MF_ASSERT_TRUE(MFSmallWindowLauncherVisualWindowShouldBeVisible(visual));
    }

    if (failures != 0) {
        return 1;
    }
    puts("MFSmallWindowLauncherOrientationPolicyTests: PASS");
    return 0;
}
