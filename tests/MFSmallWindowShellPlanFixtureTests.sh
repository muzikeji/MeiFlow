#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d /private/tmp/mf-shell-plan.XXXXXX)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM

cat > "$TMP/fixture.m" <<'EOF'
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <assert.h>
#import "MFSmallWindowShellGeometryPlan.h"
#import "MFSmallWindowShellInputContractPolicy.h"

static void near(CGFloat a, CGFloat b) { assert(fabs(a - b) < 0.001); }

int main(void) {
    @autoreleasepool {
        MFSmallWindowShellGeometryPlanInput input = {0};
        input.sceneBounds = CGRectMake(0, 0, 393, 852);
        input.displayBounds = input.sceneBounds;
        input.physicalSafeBounds = CGRectMake(0, 47, 393, 771);
        input.safeInsets = (MFSmallWindowGeometryInsets){47, 0, 34, 0};
        input.targetContentSize = CGSizeMake(393, 852);
        input.requestedScale = 0.915;
        input.centerXRatio = 0.515;
        input.centerYRatio = 0.475;
        input.miniCenterYRatio = -1.0;
        input.landscapeWorkspaceActive = NO;
        input.portraitLandscapeCardActive = NO;
        input.miniProfileKey = @"MiniCenterYRatio";

        MFSmallWindowShellGeometryPlan *plan =
            [MFSmallWindowShellGeometryPlan planWithInput:input];
        assert(plan.valid);
        assert(!plan.displayLandscape);
        assert(!plan.targetLandscape);
        assert(plan.miniProfileKey.length > 0);
        near(plan.targetContentSize.width, 393);
        near(plan.contentSize.width, plan.lightweightGeometry.contentSize.width);
        near(plan.shellSize.height, plan.lightweightGeometry.shellSize.height);
        assert(!CGRectIsEmpty(plan.indicatorFrame));
        assert(CGRectGetMinY(plan.indicatorFrame) >=
               CGRectGetMaxY(plan.contentFrame));
        MFSmallWindowLightweightGeometry expectedLightweight =
            MFSmallWindowCalculateLightweightGeometry(
                (MFSmallWindowGeometryRect){0, 0, 393, 852},
                input.safeInsets,
                (MFSmallWindowGeometrySize){393, 852},
                input.requestedScale,
                input.centerXRatio,
                input.centerYRatio);
        assert(expectedLightweight.valid == plan.lightweightGeometry.valid);
        near(expectedLightweight.shellSize.width,
             plan.lightweightGeometry.shellSize.width);
        near(expectedLightweight.shellCenterY,
             plan.lightweightGeometry.shellCenterY);
        MFSmallWindowPresentationGeometry expectedPresentation =
            MFSmallWindowCalculatePresentationGeometry(
                (MFSmallWindowGeometryRect){0, 0, 393, 852},
                (MFSmallWindowGeometryRect){0, 47, 393, 771},
                (MFSmallWindowGeometrySize){393, 852},
                input.requestedScale,
                input.centerXRatio,
                input.centerYRatio,
                input.miniCenterYRatio);
        assert(expectedPresentation.valid == plan.presentationGeometry.valid);
        near(expectedPresentation.miniRoleScale,
             plan.presentationGeometry.miniRoleScale);

        // DirectCold can begin while SpringBoard remains portrait-local even
        // though the physical display and its UIKit basis are already
        // landscape.  The startup plan and the later authoritative landscape
        // plan must resolve to one visual pose; the generic 0.70 portrait
        // preference must not leak into the first visible placeholder.
        MFSmallWindowShellGeometryPlanInput coldInput = input;
        coldInput.sceneBounds = CGRectMake(0, 0, 393, 852);
        coldInput.displayBounds = CGRectMake(0, 0, 852, 393);
        coldInput.physicalSafeBounds = coldInput.displayBounds;
        coldInput.targetContentSize = CGSizeMake(393, 852);
        coldInput.requestedScale = 0.70;
        coldInput.landscapeWorkspaceActive =
            MFSmallWindowShouldUseProvisionalColdLandscapeWorkspace(
                YES, NO, YES, YES, YES);
        MFSmallWindowShellGeometryPlan *coldStartupPlan =
            [MFSmallWindowShellGeometryPlan planWithInput:coldInput];
        assert(coldStartupPlan.valid);
        assert(coldStartupPlan.landscapeWorkspaceActive);
        near(coldStartupPlan.scale, 1.0);

        MFSmallWindowShellGeometryPlanInput settledInput = coldInput;
        settledInput.landscapeWorkspaceActive = YES;
        MFSmallWindowShellGeometryPlan *settledPlan =
            [MFSmallWindowShellGeometryPlan planWithInput:settledInput];
        assert(settledPlan.valid);
        near(coldStartupPlan.contentSize.width,
             settledPlan.contentSize.width);
        near(coldStartupPlan.contentSize.height,
             settledPlan.contentSize.height);
        near(coldStartupPlan.shellSize.width, settledPlan.shellSize.width);
        near(coldStartupPlan.shellSize.height, settledPlan.shellSize.height);
        near(coldStartupPlan.center.x, settledPlan.center.x);
        near(coldStartupPlan.center.y, settledPlan.center.y);
        near(coldStartupPlan.scale, settledPlan.scale);

        MFSmallWindowShellGeometryPlanInput coldLandscapeTarget = coldInput;
        coldLandscapeTarget.sceneBounds = CGRectMake(0, 0, 852, 393);
        coldLandscapeTarget.targetContentSize = CGSizeMake(852, 393);
        coldLandscapeTarget.landscapeWorkspaceActive =
            MFSmallWindowShouldUseProvisionalColdLandscapeWorkspace(
                YES, NO, YES, YES, YES);
        coldLandscapeTarget.portraitLandscapeCardActive =
            !coldLandscapeTarget.landscapeWorkspaceActive;
        MFSmallWindowShellGeometryPlan *coldLandscapeTargetPlan =
            [MFSmallWindowShellGeometryPlan planWithInput:
                coldLandscapeTarget];
        assert(coldLandscapeTargetPlan.valid);
        assert(coldLandscapeTargetPlan.landscapeWorkspaceActive);
        assert(!coldLandscapeTargetPlan.portraitLandscapeCardActive);
        assert(coldLandscapeTargetPlan.targetLandscape);

        MFSmallWindowShellInputFacts *noneFacts =
            [[MFSmallWindowShellInputFacts alloc]
                initWithContract:MFSmallWindowShellInputContractNone
                hostRevealed:NO hostInteractionEnabled:NO
                shellInteractionEnabled:NO miniTargetEmpty:YES
                miniSystemOwnerArmed:NO edgeCapsuleReady:NO
                edgeCapsuleOwnsCenterHit:NO bottomDoubleTapArmed:NO
                bottomDoubleTapOutsideContent:NO
                outsideTouchPassesThrough:YES windowsNeverMadeKey:YES
                switcherVisuallyOccluded:NO
                windowVisualContractSatisfied:YES];
        MFSmallWindowShellInputContractEvaluation *noneEvaluation =
            [MFSmallWindowShellInputContractPolicy evaluateFacts:noneFacts];
        assert(noneEvaluation.satisfied);
        assert(noneEvaluation.failureMask == 0);

        MFSmallWindowShellInputFacts *lightweightFacts =
            [[MFSmallWindowShellInputFacts alloc]
                initWithContract:
                    MFSmallWindowShellInputContractLightweightClientAndShell
                hostRevealed:YES hostInteractionEnabled:YES
                shellInteractionEnabled:YES miniTargetEmpty:YES
                miniSystemOwnerArmed:NO edgeCapsuleReady:NO
                edgeCapsuleOwnsCenterHit:NO bottomDoubleTapArmed:YES
                bottomDoubleTapOutsideContent:YES
                outsideTouchPassesThrough:YES windowsNeverMadeKey:YES
                switcherVisuallyOccluded:NO
                windowVisualContractSatisfied:YES];
        MFSmallWindowShellInputContractEvaluation *lightweightEvaluation =
            [MFSmallWindowShellInputContractPolicy evaluateFacts:
                lightweightFacts];
        assert(lightweightEvaluation.satisfied);
        assert(lightweightEvaluation.failureMask == 0);
        assert(![lightweightEvaluation.diagnostics[@"clientInputSettling"] boolValue]);

        // Growing out of Mini: the shell is interactive, the client is not
        // yet, and that is the satisfied Lightweight contract. A client that
        // is already interactive while settling, or still not interactive
        // once settled, both fail on the host interaction fact.
        MFSmallWindowShellInputFacts *settlingFacts =
            [[MFSmallWindowShellInputFacts alloc]
                initWithContract:
                    MFSmallWindowShellInputContractLightweightClientAndShell
                hostRevealed:YES hostInteractionEnabled:NO
                shellInteractionEnabled:YES miniTargetEmpty:YES
                miniSystemOwnerArmed:NO edgeCapsuleReady:NO
                edgeCapsuleOwnsCenterHit:NO bottomDoubleTapArmed:YES
                bottomDoubleTapOutsideContent:YES
                outsideTouchPassesThrough:YES windowsNeverMadeKey:YES
                switcherVisuallyOccluded:NO
                windowVisualContractSatisfied:YES
                clientInputSettling:YES];
        MFSmallWindowShellInputContractEvaluation *settlingEvaluation =
            [MFSmallWindowShellInputContractPolicy evaluateFacts:settlingFacts];
        assert(settlingEvaluation.satisfied);
        assert([settlingEvaluation.diagnostics[@"clientInputSettling"] boolValue]);
        MFSmallWindowShellInputFacts *leakingFacts =
            [[MFSmallWindowShellInputFacts alloc]
                initWithContract:
                    MFSmallWindowShellInputContractLightweightClientAndShell
                hostRevealed:YES hostInteractionEnabled:YES
                shellInteractionEnabled:YES miniTargetEmpty:YES
                miniSystemOwnerArmed:NO edgeCapsuleReady:NO
                edgeCapsuleOwnsCenterHit:NO bottomDoubleTapArmed:YES
                bottomDoubleTapOutsideContent:YES
                outsideTouchPassesThrough:YES windowsNeverMadeKey:YES
                switcherVisuallyOccluded:NO
                windowVisualContractSatisfied:YES
                clientInputSettling:YES];
        assert(![MFSmallWindowShellInputContractPolicy evaluateFacts:leakingFacts].satisfied);
        assert([MFSmallWindowShellInputContractPolicy evaluateFacts:leakingFacts].failureMask ==
               MFSmallWindowShellInputFailureHostInteraction);
        MFSmallWindowShellInputFacts *deadClientFacts =
            [[MFSmallWindowShellInputFacts alloc]
                initWithContract:
                    MFSmallWindowShellInputContractLightweightClientAndShell
                hostRevealed:YES hostInteractionEnabled:NO
                shellInteractionEnabled:YES miniTargetEmpty:YES
                miniSystemOwnerArmed:NO edgeCapsuleReady:NO
                edgeCapsuleOwnsCenterHit:NO bottomDoubleTapArmed:YES
                bottomDoubleTapOutsideContent:YES
                outsideTouchPassesThrough:YES windowsNeverMadeKey:YES
                switcherVisuallyOccluded:NO
                windowVisualContractSatisfied:YES];
        assert([MFSmallWindowShellInputContractPolicy evaluateFacts:deadClientFacts].failureMask ==
               MFSmallWindowShellInputFailureHostInteraction);

        MFSmallWindowShellInputFacts *miniFacts =
            [[MFSmallWindowShellInputFacts alloc]
                initWithContract:MFSmallWindowShellInputContractMiniShield
                hostRevealed:YES hostInteractionEnabled:NO
                shellInteractionEnabled:NO miniTargetEmpty:YES
                miniSystemOwnerArmed:YES edgeCapsuleReady:NO
                edgeCapsuleOwnsCenterHit:NO bottomDoubleTapArmed:NO
                bottomDoubleTapOutsideContent:NO
                outsideTouchPassesThrough:YES windowsNeverMadeKey:YES
                switcherVisuallyOccluded:NO
                windowVisualContractSatisfied:YES];
        MFSmallWindowShellInputContractEvaluation *miniEvaluation =
            [MFSmallWindowShellInputContractPolicy evaluateFacts:miniFacts];
        assert(miniEvaluation.satisfied);

        MFSmallWindowShellInputFacts *badMiniFacts =
            [[MFSmallWindowShellInputFacts alloc]
                initWithContract:MFSmallWindowShellInputContractMiniShield
                hostRevealed:YES hostInteractionEnabled:NO
                shellInteractionEnabled:NO miniTargetEmpty:YES
                miniSystemOwnerArmed:NO edgeCapsuleReady:NO
                edgeCapsuleOwnsCenterHit:NO bottomDoubleTapArmed:NO
                bottomDoubleTapOutsideContent:NO
                outsideTouchPassesThrough:YES windowsNeverMadeKey:YES
                switcherVisuallyOccluded:NO
                windowVisualContractSatisfied:YES];
        MFSmallWindowShellInputContractEvaluation *badEvaluation =
            [MFSmallWindowShellInputContractPolicy evaluateFacts:badMiniFacts];
        assert(!badEvaluation.satisfied);
        assert(badEvaluation.failureMask ==
               MFSmallWindowShellInputFailureMiniOwner);

        MFSmallWindowShellInputFacts *occludedEdgeFacts =
            [[MFSmallWindowShellInputFacts alloc]
                initWithContract:MFSmallWindowShellInputContractEdgeCapsule
                hostRevealed:YES hostInteractionEnabled:NO
                shellInteractionEnabled:NO miniTargetEmpty:YES
                miniSystemOwnerArmed:NO edgeCapsuleReady:YES
                edgeCapsuleOwnsCenterHit:NO bottomDoubleTapArmed:NO
                bottomDoubleTapOutsideContent:NO
                outsideTouchPassesThrough:YES windowsNeverMadeKey:YES
                switcherVisuallyOccluded:YES
                windowVisualContractSatisfied:YES];
        MFSmallWindowShellInputContractEvaluation *edgeEvaluation =
            [MFSmallWindowShellInputContractPolicy evaluateFacts:
                occludedEdgeFacts];
        assert(edgeEvaluation.satisfied);
        assert([[edgeEvaluation.diagnostics objectForKey:@"contract"]
            isEqualToString:@"edge-capsule"]);
        assert([MFSmallWindowShellInputContractPolicy
            inputContractForPresentationMode:
                MFSmallWindowShellPresentationModeFrozenHandoff
            nativeStartupVisible:NO liveDismissalStarted:NO] ==
            MFSmallWindowShellInputContractPassThrough);
        assert([MFSmallWindowShellInputContractPolicy
            inputContractForPresentationMode:
                MFSmallWindowShellPresentationModeLightweight
            nativeStartupVisible:YES liveDismissalStarted:NO] ==
            MFSmallWindowShellInputContractNone);
        MFSmallWindowShellInputContractEvaluation *nilEvaluation =
            [MFSmallWindowShellInputContractPolicy evaluateFacts:nil];
        assert(!nilEvaluation.satisfied);
        assert(nilEvaluation.failureMask != 0);
        NSLog(@"MFSmallWindowShellPlanFixtureTests passed");
    }
    return 0;
}
EOF

xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror \
    -framework Foundation -framework CoreGraphics \
    -I "$ROOT/SmallWindow/Geometry" \
    "$TMP/fixture.m" \
    "$ROOT/SmallWindow/Geometry/MFSmallWindowShellGeometryPlan.m" \
    "$ROOT/SmallWindow/Geometry/MFSmallWindowShellInputContractPolicy.m" \
    "$ROOT/SmallWindow/Geometry/MFSmallWindowPresentationGeometry.c" \
    "$ROOT/SmallWindow/Geometry/MFSmallWindowLightweightGeometry.c" \
    "$ROOT/SmallWindow/Geometry/MFSmallWindowNativeLandscapeGeometry.c" \
    "$ROOT/SmallWindow/Geometry/MFSmallWindowLandscapeWorkspaceGeometry.c" \
    -o "$TMP/fixture"
"$TMP/fixture"
