#include <stdio.h>

#include "../SmallWindow/MFSmallWindowNativeSurfaceReadiness.h"

static int failures;
#define CHECK(v) do { if (!(v)) { fprintf(stderr, "FAIL %d: %s\n", __LINE__, #v); failures++; } } while (0)

int main(void) {
    MFSmallWindowNativeSurfaceReadiness unconstrained =
        MFSmallWindowCalculateNativeSurfaceReadiness(
            false, false, false, false, false, false, true);
    CHECK(unconstrained.ready);

    MFSmallWindowNativeSurfaceReadiness nativeMatch =
        MFSmallWindowCalculateNativeSurfaceReadiness(
            true, true, true, false, false, false, true);
    CHECK(nativeMatch.ready && nativeMatch.nativeLayerGenerationReady);

    MFSmallWindowNativeSurfaceReadiness staleHost =
        MFSmallWindowCalculateNativeSurfaceReadiness(
            true, true, false, false, false, false, true);
    CHECK(!staleHost.ready);

    MFSmallWindowNativeSurfaceReadiness rebindWithoutLayer =
        MFSmallWindowCalculateNativeSurfaceReadiness(
            true, true, true, true, true, false, true);
    CHECK(!rebindWithoutLayer.ready &&
        !rebindWithoutLayer.nativeLayerGenerationReady);

    MFSmallWindowNativeSurfaceReadiness replacement =
        MFSmallWindowCalculateNativeSurfaceReadiness(
            true, true, true, true, true, true, true);
    CHECK(replacement.ready && replacement.nativeLayerGenerationReady);

    MFSmallWindowNativeSurfaceReadiness mappingFailure =
        MFSmallWindowCalculateNativeSurfaceReadiness(
            true, true, true, true, true, true, false);
    CHECK(!mappingFailure.ready);
    return failures == 0 ? 0 : 1;
}
