#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface MFLaunchRepresentationProvider : NSObject

+ (NSDictionary<NSString *, id> *)launchInterfaceCapabilityMetadata;

- (nullable UIView *)representationViewForBundleIdentifier:
        (NSString *)bundleIdentifier
                                             frame:(CGRect)frame
                                          metadata:
    (NSDictionary<NSString *, id> * _Nullable * _Nullable)metadata;

@end

NS_ASSUME_NONNULL_END
