#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_OWNER="$MF_PROJECT_DIR/SmallWindow/Scene/MFSceneOwnerHandoffController.m"
MF_SERVICE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService.m"
MF_COLD="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowBundleSession+ColdBootstrapHandoff.inc"
MF_WORKSPACE_LAUNCH="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowBundleSession+BootstrapWorkspaceLaunch.inc"
MF_BOOTSTRAP="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowBundleSession+BootstrapHandoff.inc"
MF_CONTEXT="$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowSessionContext.h"
MF_OPEN="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+OpenPipeline.inc"
MF_FAILURE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+OpenFailure.inc"
MF_CLOSE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+Close.inc"
MF_READINESS="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowBundleSession+SurfaceReadiness.inc"
MF_UNDERLAY="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+UnderlayHandoff.inc"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_RUN="$MF_PROJECT_DIR/tests/run.sh"

fail() {
    echo "MFColdBootstrapHandoff185SourceTests failed: $1" >&2
    exit 1
}

require() {
    grep -Fq -- "$2" "$1" || fail "$3"
}

reject() {
    if grep -Fq -- "$2" "$1"; then
        fail "$3"
    fi
}

line_of() {
    grep -n -F -- "$2" "$1" | sed -n '1s/:.*//p'
}

require "$MF_OWNER" '#import "MFSmallWindowColdBootstrapPolicy.h"' "Owner must use the pure candidate admission policy"
require "$MF_OWNER" 'dispatch_block_t assignmentActivation' "warm and cold offers must share one deferred activation block"
require "$MF_OWNER" 'offerAssignmentSourceForReservedScene:exactScene' "the exact reservation must retain first priority"
require "$MF_OWNER" 'pendingColdReservationBundleIdentifier' "Owner must avoid new getters when no cold reservation exists"
require "$MF_OWNER" 'MFSmallWindowColdOwnerCandidateInputs coldCandidateInputs' "private-object facts must be reduced to the pure admission boundary"
require "$MF_OWNER" 'MFSmallWindowColdOwnerCandidateIsEligible(' "the pure policy must authorize a candidate"
require "$MF_OWNER" 'offerAssignmentSourceForColdScene:exactScene' "an admitted candidate must be offered to the Registry"
require "$MF_OWNER" '@"clientProcess"' "candidate identity must read the exact Scene client process"
require "$MF_OWNER" '@"bundleIdentifier"' "candidate identity must read the process bundle"
require "$MF_OWNER" '@"identifier"' "candidate identity must read the Scene identifier"
require "$MF_OWNER" 'cold-bootstrap-candidate-rejected-v185' "same-bundle ABI/aspect rejection must be observable"

exact_line=$(line_of "$MF_OWNER" 'offerAssignmentSourceForReservedScene:exactScene')
pending_line=$(line_of "$MF_OWNER" 'pendingColdReservationBundleIdentifier')
cold_line=$(line_of "$MF_OWNER" 'offerAssignmentSourceForColdScene:exactScene')
if [ -z "$exact_line" ] || [ -z "$pending_line" ] || [ -z "$cold_line" ] ||
   [ "$exact_line" -ge "$pending_line" ] ||
   [ "$pending_line" -ge "$cold_line" ]; then
    fail "exact offer must precede the pending-bundle check and cold offer"
fi

for forbidden in 'CGAffineTransformMakeRotation' 'setInterfaceOrientation:' 'requestGeometryUpdate' 'snapshotViewAfterScreenUpdates:' 'MFOpenApplicationWithSystemWorkspace(' 'MFIOS17SceneSessionProvider'; do
    reject "$MF_OWNER" "$forbidden" "Owner candidate admission must not contain forbidden mutation: $forbidden"
done

test -f "$MF_COLD" || fail "cold Service lifecycle must live in a dedicated responsibility slice"
test -f "$MF_WORKSPACE_LAUNCH" || fail "warm and cold Bootstrap must share one cancellable Workspace launch slice"
require "$MF_SERVICE" '#import "MFSceneSurfaceColdCandidate.h"' "Service must consume the immutable Registry candidate"
require "$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowBundleSession.m" '#include "MFSmallWindowBundleSession+ColdBootstrapHandoff.inc"' "Service must include the cold lifecycle slice"
require "$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowBundleSession.m" '#include "MFSmallWindowBundleSession+BootstrapWorkspaceLaunch.inc"' "Service must include the shared Workspace issuance slice"
require "$MF_CONTEXT" 'activeOpenUsesColdBootstrapHandoff' "cold route state must be per-bundle"
require "$MF_CONTEXT" 'coldBootstrapReservationIdentifier' "pre-bind reservation ownership must be explicit"
require "$MF_CONTEXT" 'coldBootstrapIdentityResolutionAttempt' "bounded identity stabilization must be observable"
require "$MF_CONTEXT" 'bootstrapWorkspaceIssuanceGate' "queued Workspace launch must have an explicit cancellable gate"
require "$MF_COLD" 'reserveColdHandoffForBundleIdentifier:' "cold consumer must arm by bundle before launch"
require "$MF_COLD" 'cold-bootstrap-reservation-armed-v185' "reservation ordering needs a production marker"
require "$MF_COLD" 'issueBootstrapWorkspaceOpenForBundleIdentifier:' "cold route must enter the shared cancellable Workspace launch"
require "$MF_COLD" 'MFResolveUniqueApplicationSceneIdentity(' "Service must re-resolve authoritative exact identity"
require "$MF_COLD" 'MFSmallWindowClassifyColdIdentityResolution(' "identity retry/reject must use the pure policy"
require "$MF_COLD" 'bindExpectedSceneIdentifier:' "existing OpenTransaction identity must freeze once"
require "$MF_COLD" 'bindColdReservationIdentifier:' "bundle reservation must promote to exact Scene"
require "$MF_COLD" 'bootstrapHandoffReservationIdentifier =' "reservation ownership must transfer to the shared path"
require "$MF_COLD" 'prepareExactBootstrapClaimForBundleIdentifier:' "cold post-bind flow must enter the common exact helper"
require "$MF_BOOTSTRAP" 'prepareExactBootstrapClaimForBundleIdentifier:' "warm flow must expose and use the common exact helper"
require "$MF_COLD" 'cancelColdBootstrapHandoffWithReason:' "pre-bind cleanup must own only the cold reservation"
require "$MF_COLD" 'cancelAnyBootstrapHandoffWithReason:' "all callers need one aggregate cleanup boundary"
require "$MF_COLD" 'coldBootstrapWorkspaceLaunchIssued = attempted && issued' "launch-issued state must not treat a rejected BOOL as accepted"
require "$MF_COLD" 'attempted && (!issued || exception != nil)' "Workspace BOOL rejection or exception must fail immediately after issuance"
# Audit R11: both cancels run the shared reset in the warm slice, which cancels
# the issuance gate before the registry reservation.
require "$MF_COLD" 'resetBootstrapHandoffStateCancellingReservation:' "cold cancellation must run the shared reset, which invalidates a queued launch before its side effect"
require "$MF_BOOTSTRAP" 'cancelBeforeIssuance' "warm cancellation must invalidate a queued launch before its side effect"
require "$MF_WORKSPACE_LAUNCH" 'beginIssuance' "queue block must atomically win issuance before calling Workspace"
require "$MF_WORKSPACE_LAUNCH" 'MFOpenApplicationWithSystemWorkspace(' "only the shared issuance slice may invoke Workspace for Bootstrap"
reject "$MF_COLD" 'dispatch_async(self.context.workspaceOpenQueue' "cold route must not own an uncancellable queue block"
reject "$MF_BOOTSTRAP" 'dispatch_async(self.context.workspaceOpenQueue' "warm route must not own an uncancellable queue block"

reserve_line=$(line_of "$MF_COLD" 'reserveColdHandoffForBundleIdentifier:')
armed_line=$(line_of "$MF_COLD" 'cold-bootstrap-reservation-armed-v185')
launch_line=$(line_of "$MF_COLD" 'issueBootstrapWorkspaceOpenForBundleIdentifier:')
resolve_line=$(line_of "$MF_COLD" 'MFResolveUniqueApplicationSceneIdentity(')
transaction_bind_line=$(line_of "$MF_COLD" 'bindExpectedSceneIdentifier:')
registry_bind_line=$(line_of "$MF_COLD" 'bindColdReservationIdentifier:')
transfer_line=$(line_of "$MF_COLD" 'bootstrapHandoffReservationIdentifier =')
shared_line=$(line_of "$MF_COLD" 'prepareExactBootstrapClaimForBundleIdentifier:')
if [ "$reserve_line" -ge "$armed_line" ] ||
   [ "$armed_line" -ge "$launch_line" ] ||
   [ "$launch_line" -ge "$resolve_line" ] ||
   [ "$resolve_line" -ge "$transaction_bind_line" ] ||
   [ "$transaction_bind_line" -ge "$registry_bind_line" ] ||
   [ "$registry_bind_line" -ge "$transfer_line" ] ||
   [ "$transfer_line" -ge "$shared_line" ]; then
    fail "cold Service ordering must be reserve/log/launch/resolve/transaction-bind/registry-bind/transfer/shared-claim"
fi

for forbidden in 'MFSmallWindowShellPresenter new' 'MFSmallWindowCoordinator alloc' 'showStartupPlaceholderForBundleIdentifier:' 'MFIOS17SceneSessionProvider' 'CGAffineTransformMakeRotation' 'requestGeometryUpdate' 'snapshotViewAfterScreenUpdates:'; do
    reject "$MF_COLD" "$forbidden" "pre-bind cold slice must not create a visual or forbidden fallback: $forbidden"
done

require "$MF_OPEN" 'MFSmallWindowColdBootstrapEligibilityInputs coldEligibilityInputs' "OpenPipeline must reduce owner evidence to the pure cold policy"
require "$MF_OPEN" '.underlayKind =' "cold route must consume the classified Home/App underlay"
require "$MF_OPEN" '.applicationUnderlayIdentityComplete =' "cold route must require exact App-underlay identity"
require "$MF_OPEN" '.ownerDispositionIsSceneAbsent =' "cold route must require SceneAbsent classification"
require "$MF_OPEN" '.targetSceneAuthoritativelyAbsent =' "cold route must require a complete zero-handle result"
require "$MF_OPEN" '.handleContractFailureCount =' "cold route must reject ABI/contract failures"
require "$MF_OPEN" '.targetHandleCount =' "cold route must consume the exact handle count"
require "$MF_OPEN" '.retainedSessionPresent =' "a retained task must not be reclassified as cold"
require "$MF_OPEN" 'MFSmallWindowColdBootstrapIsEligible(' "route admission must use the pure policy"
require "$MF_OPEN" 'MFSmallWindowOpenRouteCrossAspectColdBootstrapHandoff' "OpenPipeline must recognize the new route"
require "$MF_OPEN" 'usesWarmBootstrapHandoff' "warm and cold entry facts must remain distinct"
require "$MF_OPEN" 'usesColdBootstrapHandoff' "cold entry fact must be explicit"
require "$MF_OPEN" 'usesAnyBootstrapHandoff' "shared lease/reveal behavior must use one aggregate fact"
require "$MF_OPEN" 'workspaceColdLaunchRequired' "reports must identify a real cold Workspace launch"
require "$MF_OPEN" 'beginColdBootstrapHandoffForBundleIdentifier:' "cold route must enter the dedicated pre-bind slice"
require "$MF_OPEN" 'cold-bootstrap-target-acquired-v185' "cold route must identify the shared target-acquired boundary"
require "$MF_UNDERLAY" 'MFSmallWindowResolveBootstrapUnderlayDisposition(' "underlay restoration must revalidate current Workspace authority"
require "$MF_UNDERLAY" 'bootstrap-underlay-unexpected-owner-abort-v186' "a newer App/Home owner must be preserved"
require "$MF_UNDERLAY" 'abortBootstrapUnderlayForBundleIdentifier:' "underlay failures must enter one Coordinator cleanup helper"
require "$MF_UNDERLAY" 'bootstrap-home-post-target-abort-v185' "185 Home abort evidence must remain available through the shared helper"
require "$MF_FAILURE" 'cancelAnyBootstrapHandoffWithReason:' "open failure must clean either reservation owner once"
require "$MF_CLOSE" 'cancelAnyBootstrapHandoffWithReason:' "close must clean either reservation owner once"
require "$MF_READINESS" 'cancelAnyBootstrapHandoffWithReason:' "commit/readiness cleanup must clear cold and warm state"
require "$MF_READINESS" 'cold-bootstrap-floating-committed-v185' "cold success must be distinguishable before shared cleanup"
require "$MF_MAKEFILE" 'SmallWindow/Core/MFSmallWindowColdBootstrapPolicy.c' "production package must link the cold policy"
require "$MF_MAKEFILE" 'SmallWindow/Core/MFSmallWindowWorkspaceIssuanceGate.m' "production package must link the cancellable issuance gate"
require "$MF_MAKEFILE" 'SmallWindow/Scene/MFSceneSurfaceColdCandidate.m' "production package must link the immutable candidate"
require "$MF_RUN" 'MFSmallWindowColdBootstrapPolicyTests.c' "full suite must execute the cold policy behavior test"
require "$MF_RUN" 'MFSmallWindowWorkspaceIssuanceGateTests.m' "full suite must execute the issuance race test"
require "$MF_RUN" 'MFSceneSurfaceColdReservationTests.m' "full suite must execute the Registry behavior test"
require "$MF_RUN" 'MFColdBootstrapHandoff185SourceTests.sh' "full suite must enforce the 185 architecture boundary"
echo "MFColdBootstrapHandoff185SourceTests passed"
