#include <stdio.h>

#include "../SmallWindow/Geometry/MFSmallWindowNativeSurfaceReadiness.h"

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

    // Device evidence: an externally hosted Scene can publish target-native
    // 852x393 window bounds while UIWindowScene.interfaceOrientation still
    // reports portrait. The caller passes the exact active bounds witness;
    // semantic orientation is deliberately not part of this gate.
    MFSmallWindowNativeSurfaceReadiness semanticOrientationLag =
        MFSmallWindowCalculateNativeSurfaceReadiness(
            true, true, true, false, false, false, true);
    CHECK(semanticOrientationLag.ready);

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

    // 2026-11-30 (device, capture C6A4F13D): Settings never runs MeiFlow's App
    // client, so its geometry report never comes; its layers were live 0.3 s
    // after the request and the window stayed hidden until the 12 s timeout.
    // An absent report is replaced by the live native layers; a report from
    // the expected Scene still decides by itself.
    double grace = MF_SMALL_WINDOW_CLIENT_WITNESS_GRACE_SECONDS;
    CHECK(grace > 0.0 && grace < 12.0);
    // No App client in this bundle: nothing to wait for.
    CHECK(MFSmallWindowClientWitnessAbsenceAdmitsNativeLayers(
        true, false, true, true, false, 0.0, grace));
    // An App that may still report gets the grace period first.
    CHECK(!MFSmallWindowClientWitnessAbsenceAdmitsNativeLayers(
        true, false, true, true, true, grace * 0.5, grace));
    CHECK(MFSmallWindowClientWitnessAbsenceAdmitsNativeLayers(
        true, false, true, true, true, grace, grace));
    // A sample from the expected Scene exists: it is the authority, also
    // when it says the window does not have the required aspect yet.
    CHECK(!MFSmallWindowClientWitnessAbsenceAdmitsNativeLayers(
        true, true, true, true, true, grace * 10.0, grace));
    CHECK(!MFSmallWindowClientWitnessAbsenceAdmitsNativeLayers(
        true, true, true, true, false, grace * 10.0, grace));
    // A host with the wrong aspect needs the report for its one refresh.
    CHECK(!MFSmallWindowClientWitnessAbsenceAdmitsNativeLayers(
        true, false, false, true, false, grace * 10.0, grace));
    // Nothing rendered yet: there is nothing to show.
    CHECK(!MFSmallWindowClientWitnessAbsenceAdmitsNativeLayers(
        true, false, true, false, false, grace * 10.0, grace));
    // Unconstrained targets never needed the report.
    CHECK(!MFSmallWindowClientWitnessAbsenceAdmitsNativeLayers(
        false, false, true, true, false, grace * 10.0, grace));
    // An unreadable clock waits.
    CHECK(!MFSmallWindowClientWitnessAbsenceAdmitsNativeLayers(
        true, false, true, true, true, 0.0 / 0.0, grace));
    return failures == 0 ? 0 : 1;
}
