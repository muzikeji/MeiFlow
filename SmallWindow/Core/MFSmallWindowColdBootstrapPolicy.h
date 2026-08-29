#ifndef MF_SMALL_WINDOW_COLD_BOOTSTRAP_POLICY_H
#define MF_SMALL_WINDOW_COLD_BOOTSTRAP_POLICY_H

#include <stdbool.h>
#include <stddef.h>

#include "MFSmallWindowBootstrapUnderlayPolicy.h"

typedef struct {
    MFSmallWindowBootstrapUnderlayKind underlayKind;
    bool applicationUnderlayIdentityComplete;
    bool ownerDispositionIsSceneAbsent;
    bool targetSceneAuthoritativelyAbsent;
    bool handlesEnumerable;
    bool enumerationCompleted;
    size_t handleContractFailureCount;
    size_t targetHandleCount;
    bool uniqueIdentityAvailable;
    bool retainedSessionPresent;
    bool targetOrientationConstrained;
    int targetAspectValue;
    int underlayAspectValue;
} MFSmallWindowColdBootstrapEligibilityInputs;

bool MFSmallWindowColdBootstrapIsEligible(
    MFSmallWindowColdBootstrapEligibilityInputs inputs
);

typedef enum {
    MFSmallWindowColdIdentityResolutionReject = 0,
    MFSmallWindowColdIdentityResolutionRetry,
    MFSmallWindowColdIdentityResolutionAccept
} MFSmallWindowColdIdentityResolutionDisposition;

typedef struct {
    bool bundleMatches;
    bool generationMatches;
    bool managerGetterTransientNil;
    bool handlesGetterTransientNil;
    bool handlesEnumerable;
    bool enumerationCompleted;
    size_t handleContractFailureCount;
    size_t targetHandleCount;
    size_t targetSceneCount;
    bool uniqueIdentityComplete;
    bool candidateSceneMatches;
    bool retriesRemaining;
} MFSmallWindowColdIdentityResolutionInputs;

MFSmallWindowColdIdentityResolutionDisposition
MFSmallWindowClassifyColdIdentityResolution(
    MFSmallWindowColdIdentityResolutionInputs inputs
);

typedef struct {
    bool reservationPresent;
    bool scenePresent;
    bool presenterPresent;
    bool presentationViewPresent;
    bool clientProcessGetterValid;
    bool clientProcessPresent;
    bool processBundleGetterValid;
    bool processBundleMatches;
    bool sceneIdentifierGetterValid;
    bool sceneIdentifierMatches;
    bool targetAspectMatches;
} MFSmallWindowColdOwnerCandidateInputs;

bool MFSmallWindowColdOwnerCandidateIsEligible(
    MFSmallWindowColdOwnerCandidateInputs inputs
);

#endif
