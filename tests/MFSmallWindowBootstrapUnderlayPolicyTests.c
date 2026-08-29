#include <assert.h>

#include "../SmallWindow/Core/MFSmallWindowBootstrapUnderlayPolicy.h"

static void MFTestUnderlayClassification(void) {
    assert(MFSmallWindowResolveBootstrapUnderlayKind(
        (MFSmallWindowBootstrapUnderlayClassificationInputs){
            .frontmostResolved = true,
            .frontmostIsHome = true
        }) == MFSmallWindowBootstrapUnderlayKindHome);

    assert(MFSmallWindowResolveBootstrapUnderlayKind(
        (MFSmallWindowBootstrapUnderlayClassificationInputs){
            .frontmostResolved = true,
            .frontmostIsApplication = true,
            .applicationIdentityComplete = true
        }) == MFSmallWindowBootstrapUnderlayKindApplication);

    assert(MFSmallWindowResolveBootstrapUnderlayKind(
        (MFSmallWindowBootstrapUnderlayClassificationInputs){
            .frontmostResolved = true,
            .frontmostIsApplication = true,
            .applicationIdentityComplete = false
        }) == MFSmallWindowBootstrapUnderlayKindUnresolved);

    assert(MFSmallWindowResolveBootstrapUnderlayKind(
        (MFSmallWindowBootstrapUnderlayClassificationInputs){
            .frontmostResolved = false
        }) == MFSmallWindowBootstrapUnderlayKindUnresolved);

    assert(MFSmallWindowResolveBootstrapUnderlayKind(
        (MFSmallWindowBootstrapUnderlayClassificationInputs){
            .frontmostResolved = true,
            .frontmostIsApplication = true,
            .frontmostIsTarget = true,
            .applicationIdentityComplete = true
        }) == MFSmallWindowBootstrapUnderlayKindUnresolved);

    assert(MFSmallWindowResolveBootstrapUnderlayKind(
        (MFSmallWindowBootstrapUnderlayClassificationInputs){
            .frontmostResolved = true,
            .frontmostIsHome = true,
            .frontmostIsApplication = true,
            .applicationIdentityComplete = true
        }) == MFSmallWindowBootstrapUnderlayKindUnresolved);
}

static void MFTestHomeRestorationDisposition(void) {
    assert(MFSmallWindowResolveBootstrapUnderlayDisposition(
        (MFSmallWindowBootstrapUnderlayDispositionInputs){
            .expectedKind = MFSmallWindowBootstrapUnderlayKindHome,
            .frontmostResolved = true,
            .frontmostIsHome = true
        }) == MFSmallWindowBootstrapUnderlayAlreadyAuthoritative);

    assert(MFSmallWindowResolveBootstrapUnderlayDisposition(
        (MFSmallWindowBootstrapUnderlayDispositionInputs){
            .expectedKind = MFSmallWindowBootstrapUnderlayKindHome,
            .frontmostResolved = true,
            .frontmostIsTarget = true
        }) == MFSmallWindowBootstrapUnderlayRequestExpected);

    assert(MFSmallWindowResolveBootstrapUnderlayDisposition(
        (MFSmallWindowBootstrapUnderlayDispositionInputs){
            .expectedKind = MFSmallWindowBootstrapUnderlayKindHome,
            .frontmostResolved = true
        }) == MFSmallWindowBootstrapUnderlayPreserveCurrentOwner);
}

static void MFTestApplicationRestorationDisposition(void) {
    assert(MFSmallWindowResolveBootstrapUnderlayDisposition(
        (MFSmallWindowBootstrapUnderlayDispositionInputs){
            .expectedKind = MFSmallWindowBootstrapUnderlayKindApplication,
            .frontmostResolved = true,
            .frontmostIsExpectedApplication = true
        }) == MFSmallWindowBootstrapUnderlayAlreadyAuthoritative);

    assert(MFSmallWindowResolveBootstrapUnderlayDisposition(
        (MFSmallWindowBootstrapUnderlayDispositionInputs){
            .expectedKind = MFSmallWindowBootstrapUnderlayKindApplication,
            .frontmostResolved = true,
            .frontmostIsTarget = true
        }) == MFSmallWindowBootstrapUnderlayRequestExpected);

    // A user-selected Home or third App is a newer owner and must be
    // preserved rather than overwritten by the captured underlay.
    assert(MFSmallWindowResolveBootstrapUnderlayDisposition(
        (MFSmallWindowBootstrapUnderlayDispositionInputs){
            .expectedKind = MFSmallWindowBootstrapUnderlayKindApplication,
            .frontmostResolved = true,
            .frontmostIsHome = true
        }) == MFSmallWindowBootstrapUnderlayPreserveCurrentOwner);

    assert(MFSmallWindowResolveBootstrapUnderlayDisposition(
        (MFSmallWindowBootstrapUnderlayDispositionInputs){
            .expectedKind = MFSmallWindowBootstrapUnderlayKindApplication,
            .frontmostResolved = true
        }) == MFSmallWindowBootstrapUnderlayPreserveCurrentOwner);

    assert(MFSmallWindowResolveBootstrapUnderlayDisposition(
        (MFSmallWindowBootstrapUnderlayDispositionInputs){
            .expectedKind = MFSmallWindowBootstrapUnderlayKindApplication,
            .frontmostResolved = false
        }) == MFSmallWindowBootstrapUnderlayPreserveCurrentOwner);

    assert(MFSmallWindowResolveBootstrapUnderlayDisposition(
        (MFSmallWindowBootstrapUnderlayDispositionInputs){
            .expectedKind = MFSmallWindowBootstrapUnderlayKindUnresolved,
            .frontmostResolved = true,
            .frontmostIsTarget = true
        }) == MFSmallWindowBootstrapUnderlayPreserveCurrentOwner);
}

int main(void) {
    MFTestUnderlayClassification();
    MFTestHomeRestorationDisposition();
    MFTestApplicationRestorationDisposition();
    return 0;
}
