#include "MFSceneOrientationEvidencePolicy.h"

#include <math.h>

bool MFSceneOrientationEvidenceRendezvousAllowed(
    MFSceneOrientationEvidenceRendezvousInputs inputs,
    double maximumIntervalSeconds
) {
    return inputs.exactPrepare && inputs.prepareOnMainThread &&
        inputs.transitionIdentifierPresent && inputs.fromHomeScreen &&
        inputs.toApplication && inputs.frontmostApplication &&
        inputs.targetBundlePresent && inputs.targetLandscapeConstrained &&
        inputs.displayPortraitAtPrepare && !inputs.duplicateRendezvous &&
        isfinite(inputs.intervalSeconds) && inputs.intervalSeconds >= 0.0 &&
        isfinite(maximumIntervalSeconds) && maximumIntervalSeconds > 0.0 &&
        inputs.intervalSeconds <= maximumIntervalSeconds;
}
