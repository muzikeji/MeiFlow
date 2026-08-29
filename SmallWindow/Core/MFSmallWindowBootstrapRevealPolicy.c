#include "MFSmallWindowBootstrapRevealPolicy.h"

MFSmallWindowBootstrapRevealDisposition
MFSmallWindowResolveBootstrapRevealDisposition(
    MFSmallWindowBootstrapRevealInputs inputs
) {
    if (!inputs.bootstrapHandoffActive) {
        return MFSmallWindowBootstrapRevealDispositionUseDefaultReveal;
    }
    if (!inputs.firstClientLayerAvailable) {
        return MFSmallWindowBootstrapRevealDispositionWaitForClientLayer;
    }
    if (!inputs.sourceReleased || !inputs.displayBasisStable ||
        !inputs.finalDisplayBasisMatches ||
        !inputs.finalPresentationCanvasReady ||
        !inputs.underlayAuthoritative ||
        inputs.consecutiveFinalReadySamples < 2) {
        return MFSmallWindowBootstrapRevealDispositionHoldHidden;
    }
    if (!inputs.hiddenGeometryPrepared) {
        return MFSmallWindowBootstrapRevealDispositionPrepareHiddenGeometry;
    }
    return MFSmallWindowBootstrapRevealDispositionRevealPrepared;
}
