#include "MFSmallWindowBootstrapUnderlayPolicy.h"

MFSmallWindowBootstrapUnderlayKind
MFSmallWindowResolveBootstrapUnderlayKind(
    MFSmallWindowBootstrapUnderlayClassificationInputs inputs
) {
    if (!inputs.frontmostResolved || inputs.frontmostIsTarget ||
        inputs.frontmostIsHome == inputs.frontmostIsApplication) {
        return MFSmallWindowBootstrapUnderlayKindUnresolved;
    }
    if (inputs.frontmostIsHome) {
        return MFSmallWindowBootstrapUnderlayKindHome;
    }
    return inputs.applicationIdentityComplete ?
        MFSmallWindowBootstrapUnderlayKindApplication :
        MFSmallWindowBootstrapUnderlayKindUnresolved;
}

MFSmallWindowBootstrapUnderlayDisposition
MFSmallWindowResolveBootstrapUnderlayDisposition(
    MFSmallWindowBootstrapUnderlayDispositionInputs inputs
) {
    if (!inputs.frontmostResolved ||
        inputs.expectedKind ==
            MFSmallWindowBootstrapUnderlayKindUnresolved) {
        return MFSmallWindowBootstrapUnderlayPreserveCurrentOwner;
    }

    unsigned int authorityCount =
        (inputs.frontmostIsHome ? 1U : 0U) +
        (inputs.frontmostIsTarget ? 1U : 0U) +
        (inputs.frontmostIsExpectedApplication ? 1U : 0U);
    if (authorityCount != 1U) {
        return MFSmallWindowBootstrapUnderlayPreserveCurrentOwner;
    }

    if (inputs.expectedKind == MFSmallWindowBootstrapUnderlayKindHome) {
        if (inputs.frontmostIsHome) {
            return MFSmallWindowBootstrapUnderlayAlreadyAuthoritative;
        }
        return inputs.frontmostIsTarget ?
            MFSmallWindowBootstrapUnderlayRequestExpected :
            MFSmallWindowBootstrapUnderlayPreserveCurrentOwner;
    }

    if (inputs.frontmostIsExpectedApplication) {
        return MFSmallWindowBootstrapUnderlayAlreadyAuthoritative;
    }
    return inputs.frontmostIsTarget ?
        MFSmallWindowBootstrapUnderlayRequestExpected :
        MFSmallWindowBootstrapUnderlayPreserveCurrentOwner;
}
