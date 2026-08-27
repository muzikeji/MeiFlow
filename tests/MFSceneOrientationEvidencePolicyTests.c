#include <assert.h>

#include "../SmallWindow/Scene/MFSceneOrientationEvidencePolicy.h"

static MFSceneOrientationEvidenceRendezvousInputs MFValidInputs(void) {
    return (MFSceneOrientationEvidenceRendezvousInputs){
        .exactPrepare = true,
        .prepareOnMainThread = true,
        .transitionIdentifierPresent = true,
        .fromHomeScreen = true,
        .toApplication = true,
        .frontmostApplication = true,
        .targetBundlePresent = true,
        .targetLandscapeConstrained = true,
        .displayPortraitAtPrepare = true,
        .duplicateRendezvous = false,
        .intervalSeconds = 0.25
    };
}

int main(void) {
    MFSceneOrientationEvidenceRendezvousInputs inputs = MFValidInputs();
    assert(MFSceneOrientationEvidenceRendezvousAllowed(inputs, 2.0));

    inputs.exactPrepare = false;
    assert(!MFSceneOrientationEvidenceRendezvousAllowed(inputs, 2.0));
    inputs = MFValidInputs();
    inputs.fromHomeScreen = false;
    assert(!MFSceneOrientationEvidenceRendezvousAllowed(inputs, 2.0));
    inputs = MFValidInputs();
    inputs.toApplication = false;
    assert(!MFSceneOrientationEvidenceRendezvousAllowed(inputs, 2.0));
    inputs = MFValidInputs();
    inputs.frontmostApplication = false;
    assert(!MFSceneOrientationEvidenceRendezvousAllowed(inputs, 2.0));
    inputs = MFValidInputs();
    inputs.targetLandscapeConstrained = false;
    assert(!MFSceneOrientationEvidenceRendezvousAllowed(inputs, 2.0));
    inputs = MFValidInputs();
    inputs.displayPortraitAtPrepare = false;
    assert(!MFSceneOrientationEvidenceRendezvousAllowed(inputs, 2.0));
    inputs = MFValidInputs();
    inputs.duplicateRendezvous = true;
    assert(!MFSceneOrientationEvidenceRendezvousAllowed(inputs, 2.0));
    inputs = MFValidInputs();
    inputs.intervalSeconds = -0.01;
    assert(!MFSceneOrientationEvidenceRendezvousAllowed(inputs, 2.0));
    inputs = MFValidInputs();
    inputs.intervalSeconds = 2.01;
    assert(!MFSceneOrientationEvidenceRendezvousAllowed(inputs, 2.0));
    return 0;
}
