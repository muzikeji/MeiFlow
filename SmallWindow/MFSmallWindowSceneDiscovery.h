#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface MFSmallWindowSceneDiscovery : NSObject

+ (NSDictionary<NSString *, id> *)captureForBundleIdentifiers:(NSArray<NSString *> *)bundleIdentifiers;

+ (nullable id)sceneForBundleIdentifier:(NSString *)bundleIdentifier
                         requiringLayers:(BOOL)requiringLayers;

@end

NS_ASSUME_NONNULL_END
