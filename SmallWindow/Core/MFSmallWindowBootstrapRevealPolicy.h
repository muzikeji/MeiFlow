#ifndef MF_SMALL_WINDOW_BOOTSTRAP_REVEAL_POLICY_H
#define MF_SMALL_WINDOW_BOOTSTRAP_REVEAL_POLICY_H

#include <stdbool.h>

typedef enum {
    MFSmallWindowBootstrapRevealDispositionUseDefaultReveal = 0,
    MFSmallWindowBootstrapRevealDispositionWaitForClientLayer,
    MFSmallWindowBootstrapRevealDispositionHoldHidden,
    MFSmallWindowBootstrapRevealDispositionPrepareHiddenGeometry,
    MFSmallWindowBootstrapRevealDispositionRevealPrepared
} MFSmallWindowBootstrapRevealDisposition;

typedef struct {
    bool bootstrapHandoffActive;
    bool firstClientLayerAvailable;
    bool sourceReleased;
    bool displayBasisStable;
    bool finalDisplayBasisMatches;
    bool finalPresentationCanvasReady;
    bool underlayAuthoritative;
    unsigned int consecutiveFinalReadySamples;
    bool hiddenGeometryPrepared;
} MFSmallWindowBootstrapRevealInputs;

MFSmallWindowBootstrapRevealDisposition
MFSmallWindowResolveBootstrapRevealDisposition(
    MFSmallWindowBootstrapRevealInputs inputs
);

#endif
