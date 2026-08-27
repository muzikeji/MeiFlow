#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// App-process keyboard bridge used by the Logos hook forwarding layer. It
// owns notification observers, target-Scene matching, physical reference
// bounds, and bounded diagnostics; it never owns a SpringBoard keyboard view.
@interface MFKeyboardClientRuntime : NSObject

+ (void)startForBundleIdentifier:(NSString *)bundleIdentifier;
+ (CGSize)keyboardScreenReferenceSizeUsingOriginal:(CGSize)original;
+ (void)observeReferenceBoundsForScene:(UIWindowScene *)scene
                               original:(CGRect)original;
+ (CGFloat)intersectionHeightForRemoteKeyboards:(id)remoteKeyboards
                                     windowScene:(UIWindowScene *)windowScene
                                        original:(CGFloat)original;

@end

NS_ASSUME_NONNULL_END
