#import <Foundation/Foundation.h>

#import "MFSmallWindowRequest.h"
#import "MFSmallWindowSessionContext.h"

NS_ASSUME_NONNULL_BEGIN

@interface MFSmallWindowService : NSObject

+ (instancetype)sharedService;
- (void)start;
- (void)openBundleIdentifier:(NSString *)bundleIdentifier
                  fromSource:(MFSmallWindowRequestSource)source;
- (void)shrinkFullscreenBundleIdentifier:(NSString *)bundleIdentifier
                         toMiniAnchorSide:(MFSmallWindowMiniAnchorSide)side;
- (void)closeActiveWindow;

@end

NS_ASSUME_NONNULL_END
