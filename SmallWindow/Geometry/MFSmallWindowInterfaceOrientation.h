#ifndef MF_SMALL_WINDOW_INTERFACE_ORIENTATION_H
#define MF_SMALL_WINDOW_INTERFACE_ORIENTATION_H

#import <UIKit/UIKit.h>
#include <math.h>
#include "MFSmallWindowDisplayBasisPolicy.h"

// This validates UIKit interface directions, not UIDeviceOrientation or masks.
// LandscapeRight is 3; LandscapeLeft is 4, so Right is not a range upper bound.
static inline BOOL MFSmallWindowInterfaceOrientationIsValid(NSInteger value) {
    return UIInterfaceOrientationIsPortrait((UIInterfaceOrientation)value) ||
        UIInterfaceOrientationIsLandscape((UIInterfaceOrientation)value);
}


static inline BOOL MFSmallWindowDisplayBasisMatchesOrientation(CGRect bounds, NSInteger orientation) {
    MFSmallWindowDisplayBasisPolicyResult result =
        MFResolveSmallWindowDisplayBasisPolicy(
            bounds.size.width, bounds.size.height, (int)orientation);
    return isfinite(bounds.origin.x) && isfinite(bounds.origin.y) &&
        result.valid;
}
#endif
