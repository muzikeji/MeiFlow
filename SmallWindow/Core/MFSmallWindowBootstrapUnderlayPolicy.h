#ifndef MF_SMALL_WINDOW_BOOTSTRAP_UNDERLAY_POLICY_H
#define MF_SMALL_WINDOW_BOOTSTRAP_UNDERLAY_POLICY_H

#include <stdbool.h>

typedef enum {
    MFSmallWindowBootstrapUnderlayKindUnresolved = 0,
    MFSmallWindowBootstrapUnderlayKindHome,
    MFSmallWindowBootstrapUnderlayKindApplication
} MFSmallWindowBootstrapUnderlayKind;

typedef struct {
    bool frontmostResolved;
    bool frontmostIsHome;
    bool frontmostIsApplication;
    bool frontmostIsTarget;
    bool applicationIdentityComplete;
} MFSmallWindowBootstrapUnderlayClassificationInputs;

MFSmallWindowBootstrapUnderlayKind
MFSmallWindowResolveBootstrapUnderlayKind(
    MFSmallWindowBootstrapUnderlayClassificationInputs inputs
);

typedef enum {
    MFSmallWindowBootstrapUnderlayPreserveCurrentOwner = 0,
    MFSmallWindowBootstrapUnderlayAlreadyAuthoritative,
    MFSmallWindowBootstrapUnderlayRequestExpected
} MFSmallWindowBootstrapUnderlayDisposition;

typedef struct {
    MFSmallWindowBootstrapUnderlayKind expectedKind;
    bool frontmostResolved;
    bool frontmostIsHome;
    bool frontmostIsTarget;
    bool frontmostIsExpectedApplication;
} MFSmallWindowBootstrapUnderlayDispositionInputs;

MFSmallWindowBootstrapUnderlayDisposition
MFSmallWindowResolveBootstrapUnderlayDisposition(
    MFSmallWindowBootstrapUnderlayDispositionInputs inputs
);

#endif
