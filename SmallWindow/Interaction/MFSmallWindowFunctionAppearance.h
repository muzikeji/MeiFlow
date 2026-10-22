#import <UIKit/UIKit.h>

#import "../../Runtime/MFSmallWindowFunctionCatalog.h"

// Background of a function item's round icon (More panel, quick bar, corner
// fan): the App's color from the catalog, system blue for anything unknown.
static inline UIColor *MFSmallWindowFunctionTintColor(NSString *functionIdentifier) {
    MFSmallWindowFunctionSpec *spec = MFSmallWindowFunctionSpecForIdentifier(functionIdentifier);
    if (spec == nil || spec.tintRGB == 0) return UIColor.systemBlueColor;
    uint32_t rgb = spec.tintRGB;
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0
                           green:((rgb >> 8) & 0xFF) / 255.0
                            blue:(rgb & 0xFF) / 255.0
                           alpha:1.0];
}
