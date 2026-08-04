#import "MFSmallWindowRuntimeProbe.h"

#import "MFSmallWindowRuntimeCapabilities.h"

@implementation MFSmallWindowRuntimeProbe

+ (void)runOnce {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                     (int64_t)(3.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            MFSmallWindowRuntimeCapabilities *capabilities =
                [MFSmallWindowRuntimeCapabilities captureCurrentRuntime];
            NSDictionary<NSString *, id> *report =
                [capabilities propertyListRepresentation];
            NSLog(@"[MeiFlow] small-window probe mode=read-only os=%@ strategy=%@ sceneManager=%@ appLookup=%@ hostLayer=%@ runningBoard=%@",
                  NSProcessInfo.processInfo.operatingSystemVersionString,
                  report[@"strategy"],
                  report[@"hasSceneManagerPath"],
                  report[@"hasApplicationLookupPath"],
                  report[@"hasSceneLayerHostPath"],
                  report[@"hasRunningBoardAssertionSymbols"]);

            NSDictionary<NSString *, NSDictionary<NSString *, id> *> *symbols =
                report[@"symbols"];
            for (NSString *className in [symbols.allKeys
                sortedArrayUsingSelector:@selector(compare:)]) {
                NSDictionary<NSString *, id> *classReport = symbols[className];
                NSDictionary<NSString *, NSDictionary<NSString *, id> *> *selectors =
                    classReport[@"selectors"];
                NSMutableArray<NSString *> *availableSelectors = [NSMutableArray array];
                for (NSString *selectorName in [selectors.allKeys
                    sortedArrayUsingSelector:@selector(compare:)]) {
                    NSDictionary<NSString *, id> *selectorReport = selectors[selectorName];
                    if ([selectorReport[@"available"] boolValue]) {
                        NSString *types = selectorReport[@"types"];
                        [availableSelectors addObject:[NSString stringWithFormat:@"%@[%@]",
                                                                                 selectorName,
                                                                                 types ?: @""]];
                    }
                }
                NSLog(@"[MeiFlow] small-window probe class=%@ available=%@ selectors=%@",
                      className,
                      classReport[@"available"],
                      [availableSelectors componentsJoinedByString:@","]);
            }
            NSLog(@"[MeiFlow] small-window probe complete action=none");
        });
    });
}

@end
