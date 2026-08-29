#include <assert.h>
#include <stdio.h>

#include "../SmallWindow/Core/MFSmallWindowBootstrapRevealPolicy.h"

static MFSmallWindowBootstrapRevealInputs MFInputs(void) {
    return (MFSmallWindowBootstrapRevealInputs){
        .bootstrapHandoffActive = true,
        .firstClientLayerAvailable = false,
        .sourceReleased = false,
        .displayBasisStable = false,
        .finalDisplayBasisMatches = false,
        .finalPresentationCanvasReady = false,
        .underlayAuthoritative = false,
        .consecutiveFinalReadySamples = 0,
        .hiddenGeometryPrepared = false
    };
}

int main(void) {
    MFSmallWindowBootstrapRevealInputs inputs = MFInputs();

    inputs.bootstrapHandoffActive = false;
    inputs.firstClientLayerAvailable = true;
    assert(MFSmallWindowResolveBootstrapRevealDisposition(inputs) ==
           MFSmallWindowBootstrapRevealDispositionUseDefaultReveal);

    inputs = MFInputs();
    assert(MFSmallWindowResolveBootstrapRevealDisposition(inputs) ==
           MFSmallWindowBootstrapRevealDispositionWaitForClientLayer);

    inputs.firstClientLayerAvailable = true;
    assert(MFSmallWindowResolveBootstrapRevealDisposition(inputs) ==
           MFSmallWindowBootstrapRevealDispositionHoldHidden);

    inputs.sourceReleased = true;
    assert(MFSmallWindowResolveBootstrapRevealDisposition(inputs) ==
           MFSmallWindowBootstrapRevealDispositionHoldHidden);

    inputs.displayBasisStable = true;
    assert(MFSmallWindowResolveBootstrapRevealDisposition(inputs) ==
           MFSmallWindowBootstrapRevealDispositionHoldHidden);

    inputs.finalDisplayBasisMatches = true;
    assert(MFSmallWindowResolveBootstrapRevealDisposition(inputs) ==
           MFSmallWindowBootstrapRevealDispositionHoldHidden);

    inputs.finalPresentationCanvasReady = true;
    assert(MFSmallWindowResolveBootstrapRevealDisposition(inputs) ==
           MFSmallWindowBootstrapRevealDispositionHoldHidden);

    inputs.underlayAuthoritative = true;
    inputs.consecutiveFinalReadySamples = 1;
    assert(MFSmallWindowResolveBootstrapRevealDisposition(inputs) ==
           MFSmallWindowBootstrapRevealDispositionHoldHidden);

    inputs.consecutiveFinalReadySamples = 2;
    assert(MFSmallWindowResolveBootstrapRevealDisposition(inputs) ==
           MFSmallWindowBootstrapRevealDispositionPrepareHiddenGeometry);

    inputs.hiddenGeometryPrepared = true;
    assert(MFSmallWindowResolveBootstrapRevealDisposition(inputs) ==
           MFSmallWindowBootstrapRevealDispositionRevealPrepared);

    puts("MFSmallWindowBootstrapRevealPolicyTests passed");
    return 0;
}
