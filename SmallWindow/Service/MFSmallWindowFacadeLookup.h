#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@class MFSmallWindowRouter;

/// Dictionary-shaped compatibility view for legacy `.inc` slices.
/// It stores no bundle map; reads and mutations are projected to the Router's
/// canonical typed Worker registry.
@interface MFSmallWindowFacadeLookup : NSMutableDictionary

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithRouter:(nullable MFSmallWindowRouter *)router
    NS_DESIGNATED_INITIALIZER;

@end

NS_ASSUME_NONNULL_END
