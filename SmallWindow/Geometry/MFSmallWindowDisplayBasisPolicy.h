#ifndef MF_SMALL_WINDOW_DISPLAY_BASIS_POLICY_H
#define MF_SMALL_WINDOW_DISPLAY_BASIS_POLICY_H

#include <stdbool.h>

enum {
    MFSmallWindowDisplayAspectUnknown = 0,
    MFSmallWindowDisplayAspectPortrait = 1,
    MFSmallWindowDisplayAspectLandscape = 2
};

typedef struct {
    bool valid;
    bool orientationKnown;
    bool aspectMatches;
    int aspect;
} MFSmallWindowDisplayBasisPolicyResult;

// UIKit interface orientation values are 1/2 portrait and 3/4 landscape.
// This pure policy validates only finite, non-square display dimensions and
// the relationship between those dimensions and the supplied orientation.
MFSmallWindowDisplayBasisPolicyResult MFResolveSmallWindowDisplayBasisPolicy(
    double width,
    double height,
    int interfaceOrientation
);

#endif
