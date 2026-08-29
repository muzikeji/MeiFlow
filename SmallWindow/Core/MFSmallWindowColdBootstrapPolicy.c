#include "MFSmallWindowColdBootstrapPolicy.h"

static bool MFSmallWindowColdAspectValueIsResolved(int value) {
    return value == 1 || value == 2;
}

bool MFSmallWindowColdBootstrapIsEligible(
    MFSmallWindowColdBootstrapEligibilityInputs inputs
) {
    bool underlayEligible =
        inputs.underlayKind == MFSmallWindowBootstrapUnderlayKindHome ||
        (inputs.underlayKind ==
            MFSmallWindowBootstrapUnderlayKindApplication &&
         inputs.applicationUnderlayIdentityComplete);
    return underlayEligible &&
        inputs.ownerDispositionIsSceneAbsent &&
        inputs.targetSceneAuthoritativelyAbsent &&
        inputs.handlesEnumerable &&
        inputs.enumerationCompleted &&
        inputs.handleContractFailureCount == 0 &&
        inputs.targetHandleCount == 0 &&
        !inputs.uniqueIdentityAvailable &&
        !inputs.retainedSessionPresent &&
        inputs.targetOrientationConstrained &&
        MFSmallWindowColdAspectValueIsResolved(inputs.targetAspectValue) &&
        MFSmallWindowColdAspectValueIsResolved(inputs.underlayAspectValue) &&
        inputs.targetAspectValue != inputs.underlayAspectValue;
}

MFSmallWindowColdIdentityResolutionDisposition
MFSmallWindowClassifyColdIdentityResolution(
    MFSmallWindowColdIdentityResolutionInputs inputs
) {
    if (!inputs.bundleMatches || !inputs.generationMatches ||
        inputs.handleContractFailureCount > 0 ||
        inputs.targetHandleCount > 1 || inputs.targetSceneCount > 1) {
        return MFSmallWindowColdIdentityResolutionReject;
    }

    if (inputs.uniqueIdentityComplete) {
        bool exact = inputs.handlesEnumerable &&
            inputs.enumerationCompleted &&
            inputs.targetHandleCount == 1 &&
            inputs.targetSceneCount == 1 &&
            inputs.candidateSceneMatches;
        return exact ? MFSmallWindowColdIdentityResolutionAccept :
            MFSmallWindowColdIdentityResolutionReject;
    }

    bool transient = inputs.managerGetterTransientNil ||
        inputs.handlesGetterTransientNil ||
        (inputs.handlesEnumerable &&
         (!inputs.enumerationCompleted ||
          inputs.targetHandleCount == 0 ||
          inputs.targetSceneCount == 0));
    if (transient && inputs.retriesRemaining) {
        return MFSmallWindowColdIdentityResolutionRetry;
    }
    return MFSmallWindowColdIdentityResolutionReject;
}

bool MFSmallWindowColdOwnerCandidateIsEligible(
    MFSmallWindowColdOwnerCandidateInputs inputs
) {
    return inputs.reservationPresent &&
        inputs.scenePresent &&
        inputs.presenterPresent &&
        inputs.presentationViewPresent &&
        inputs.clientProcessGetterValid &&
        inputs.clientProcessPresent &&
        inputs.processBundleGetterValid &&
        inputs.processBundleMatches &&
        inputs.sceneIdentifierGetterValid &&
        inputs.sceneIdentifierMatches &&
        inputs.targetAspectMatches;
}
