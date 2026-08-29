#include <assert.h>
#include <stddef.h>

#include "../SmallWindow/Core/MFSmallWindowColdBootstrapPolicy.h"

static MFSmallWindowColdBootstrapEligibilityInputs MFEligibleInputs(void) {
    return (MFSmallWindowColdBootstrapEligibilityInputs){
        .underlayKind = MFSmallWindowBootstrapUnderlayKindHome,
        .applicationUnderlayIdentityComplete = false,
        .ownerDispositionIsSceneAbsent = true,
        .targetSceneAuthoritativelyAbsent = true,
        .handlesEnumerable = true,
        .enumerationCompleted = true,
        .handleContractFailureCount = 0,
        .targetHandleCount = 0,
        .uniqueIdentityAvailable = false,
        .retainedSessionPresent = false,
        .targetOrientationConstrained = true,
        .targetAspectValue = 2,
        .underlayAspectValue = 1
    };
}

static MFSmallWindowColdIdentityResolutionInputs
MFExactIdentityInputs(void) {
    return (MFSmallWindowColdIdentityResolutionInputs){
        .bundleMatches = true,
        .generationMatches = true,
        .managerGetterTransientNil = false,
        .handlesGetterTransientNil = false,
        .handlesEnumerable = true,
        .enumerationCompleted = true,
        .handleContractFailureCount = 0,
        .targetHandleCount = 1,
        .targetSceneCount = 1,
        .uniqueIdentityComplete = true,
        .candidateSceneMatches = true,
        .retriesRemaining = true
    };
}

static MFSmallWindowColdOwnerCandidateInputs
MFEligibleOwnerCandidateInputs(void) {
    return (MFSmallWindowColdOwnerCandidateInputs){
        .reservationPresent = true,
        .scenePresent = true,
        .presenterPresent = true,
        .presentationViewPresent = true,
        .clientProcessGetterValid = true,
        .clientProcessPresent = true,
        .processBundleGetterValid = true,
        .processBundleMatches = true,
        .sceneIdentifierGetterValid = true,
        .sceneIdentifierMatches = true,
        .targetAspectMatches = true
    };
}

static void MFTestEligibility(void) {
    MFSmallWindowColdBootstrapEligibilityInputs inputs = MFEligibleInputs();
    assert(MFSmallWindowColdBootstrapIsEligible(inputs));

    inputs = MFEligibleInputs();
    inputs.underlayKind = MFSmallWindowBootstrapUnderlayKindUnresolved;
    assert(!MFSmallWindowColdBootstrapIsEligible(inputs));
    inputs = MFEligibleInputs();
    inputs.underlayKind = MFSmallWindowBootstrapUnderlayKindApplication;
    inputs.applicationUnderlayIdentityComplete = true;
    assert(MFSmallWindowColdBootstrapIsEligible(inputs));
    inputs.applicationUnderlayIdentityComplete = false;
    assert(!MFSmallWindowColdBootstrapIsEligible(inputs));
    inputs = MFEligibleInputs();
    inputs.ownerDispositionIsSceneAbsent = false;
    assert(!MFSmallWindowColdBootstrapIsEligible(inputs));
    inputs = MFEligibleInputs();
    inputs.targetSceneAuthoritativelyAbsent = false;
    assert(!MFSmallWindowColdBootstrapIsEligible(inputs));
    inputs = MFEligibleInputs();
    inputs.handlesEnumerable = false;
    assert(!MFSmallWindowColdBootstrapIsEligible(inputs));
    inputs = MFEligibleInputs();
    inputs.enumerationCompleted = false;
    assert(!MFSmallWindowColdBootstrapIsEligible(inputs));
    inputs = MFEligibleInputs();
    inputs.handleContractFailureCount = 1;
    assert(!MFSmallWindowColdBootstrapIsEligible(inputs));
    inputs = MFEligibleInputs();
    inputs.targetHandleCount = 1;
    assert(!MFSmallWindowColdBootstrapIsEligible(inputs));
    inputs = MFEligibleInputs();
    inputs.uniqueIdentityAvailable = true;
    assert(!MFSmallWindowColdBootstrapIsEligible(inputs));
    inputs = MFEligibleInputs();
    inputs.retainedSessionPresent = true;
    assert(!MFSmallWindowColdBootstrapIsEligible(inputs));
    inputs = MFEligibleInputs();
    inputs.targetOrientationConstrained = false;
    assert(!MFSmallWindowColdBootstrapIsEligible(inputs));
    inputs = MFEligibleInputs();
    inputs.targetAspectValue = 1;
    assert(!MFSmallWindowColdBootstrapIsEligible(inputs));
    inputs = MFEligibleInputs();
    inputs.targetAspectValue = 0;
    assert(!MFSmallWindowColdBootstrapIsEligible(inputs));
    inputs = MFEligibleInputs();
    inputs.underlayAspectValue = 0;
    assert(!MFSmallWindowColdBootstrapIsEligible(inputs));
}

static void MFTestIdentityResolution(void) {
    MFSmallWindowColdIdentityResolutionInputs inputs =
        MFExactIdentityInputs();
    assert(MFSmallWindowClassifyColdIdentityResolution(inputs) ==
           MFSmallWindowColdIdentityResolutionAccept);

    inputs = MFExactIdentityInputs();
    inputs.bundleMatches = false;
    assert(MFSmallWindowClassifyColdIdentityResolution(inputs) ==
           MFSmallWindowColdIdentityResolutionReject);
    inputs = MFExactIdentityInputs();
    inputs.generationMatches = false;
    assert(MFSmallWindowClassifyColdIdentityResolution(inputs) ==
           MFSmallWindowColdIdentityResolutionReject);
    inputs = MFExactIdentityInputs();
    inputs.handleContractFailureCount = 1;
    assert(MFSmallWindowClassifyColdIdentityResolution(inputs) ==
           MFSmallWindowColdIdentityResolutionReject);
    inputs = MFExactIdentityInputs();
    inputs.targetHandleCount = 2;
    assert(MFSmallWindowClassifyColdIdentityResolution(inputs) ==
           MFSmallWindowColdIdentityResolutionReject);
    inputs = MFExactIdentityInputs();
    inputs.targetSceneCount = 2;
    assert(MFSmallWindowClassifyColdIdentityResolution(inputs) ==
           MFSmallWindowColdIdentityResolutionReject);
    inputs = MFExactIdentityInputs();
    inputs.candidateSceneMatches = false;
    assert(MFSmallWindowClassifyColdIdentityResolution(inputs) ==
           MFSmallWindowColdIdentityResolutionReject);

    inputs = MFExactIdentityInputs();
    inputs.uniqueIdentityComplete = false;
    inputs.handlesEnumerable = false;
    inputs.enumerationCompleted = false;
    inputs.targetHandleCount = 0;
    inputs.targetSceneCount = 0;
    inputs.managerGetterTransientNil = true;
    assert(MFSmallWindowClassifyColdIdentityResolution(inputs) ==
           MFSmallWindowColdIdentityResolutionRetry);
    inputs.retriesRemaining = false;
    assert(MFSmallWindowClassifyColdIdentityResolution(inputs) ==
           MFSmallWindowColdIdentityResolutionReject);

    inputs = MFExactIdentityInputs();
    inputs.uniqueIdentityComplete = false;
    inputs.handlesEnumerable = false;
    inputs.enumerationCompleted = false;
    inputs.targetHandleCount = 0;
    inputs.targetSceneCount = 0;
    inputs.handlesGetterTransientNil = true;
    assert(MFSmallWindowClassifyColdIdentityResolution(inputs) ==
           MFSmallWindowColdIdentityResolutionRetry);

    inputs = MFExactIdentityInputs();
    inputs.uniqueIdentityComplete = false;
    inputs.enumerationCompleted = false;
    inputs.targetHandleCount = 0;
    inputs.targetSceneCount = 0;
    assert(MFSmallWindowClassifyColdIdentityResolution(inputs) ==
           MFSmallWindowColdIdentityResolutionRetry);

    inputs = MFExactIdentityInputs();
    inputs.uniqueIdentityComplete = false;
    inputs.targetHandleCount = 0;
    inputs.targetSceneCount = 0;
    assert(MFSmallWindowClassifyColdIdentityResolution(inputs) ==
           MFSmallWindowColdIdentityResolutionRetry);
    inputs.retriesRemaining = false;
    assert(MFSmallWindowClassifyColdIdentityResolution(inputs) ==
           MFSmallWindowColdIdentityResolutionReject);

    inputs = MFExactIdentityInputs();
    inputs.uniqueIdentityComplete = false;
    assert(MFSmallWindowClassifyColdIdentityResolution(inputs) ==
           MFSmallWindowColdIdentityResolutionReject);
}

static void MFTestOwnerCandidate(void) {
    MFSmallWindowColdOwnerCandidateInputs inputs =
        MFEligibleOwnerCandidateInputs();
    assert(MFSmallWindowColdOwnerCandidateIsEligible(inputs));

#define MF_ASSERT_OWNER_FACT_REQUIRED(field) do { \
    inputs = MFEligibleOwnerCandidateInputs(); \
    inputs.field = false; \
    assert(!MFSmallWindowColdOwnerCandidateIsEligible(inputs)); \
} while (0)
    MF_ASSERT_OWNER_FACT_REQUIRED(reservationPresent);
    MF_ASSERT_OWNER_FACT_REQUIRED(scenePresent);
    MF_ASSERT_OWNER_FACT_REQUIRED(presenterPresent);
    MF_ASSERT_OWNER_FACT_REQUIRED(presentationViewPresent);
    MF_ASSERT_OWNER_FACT_REQUIRED(clientProcessGetterValid);
    MF_ASSERT_OWNER_FACT_REQUIRED(clientProcessPresent);
    MF_ASSERT_OWNER_FACT_REQUIRED(processBundleGetterValid);
    MF_ASSERT_OWNER_FACT_REQUIRED(processBundleMatches);
    MF_ASSERT_OWNER_FACT_REQUIRED(sceneIdentifierGetterValid);
    MF_ASSERT_OWNER_FACT_REQUIRED(sceneIdentifierMatches);
    MF_ASSERT_OWNER_FACT_REQUIRED(targetAspectMatches);
#undef MF_ASSERT_OWNER_FACT_REQUIRED
}

int main(void) {
    MFTestEligibility();
    MFTestIdentityResolution();
    MFTestOwnerCandidate();
    return 0;
}
