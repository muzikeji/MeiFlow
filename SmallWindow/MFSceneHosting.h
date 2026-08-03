#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@protocol MFSceneHosting <NSObject>

- (void)prepareSceneForBundleIdentifier:(NSString *)bundleIdentifier
                              completion:(void (^)(NSError * _Nullable error))completion;
- (nullable UIView *)hostViewForBundleIdentifier:(NSString *)bundleIdentifier
                                            error:(NSError **)error;
- (void)activateHostedSceneForBundleIdentifier:(NSString *)bundleIdentifier;
- (void)releaseHostedSceneForBundleIdentifier:(NSString *)bundleIdentifier;

@end

NS_ASSUME_NONNULL_END
