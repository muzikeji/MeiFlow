#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Settings side of the custom landscape orb image: pick a jpg / png / gif from
// Photos or Files, normalize it off the main thread, store it for SpringBoard
// (MFLauncherOrbImageStore) and report the result. Keep a strong reference
// until `completion` runs.
@interface MFLauncherOrbImagePicker : NSObject

- (instancetype)initWithPresenter:(UIViewController *)presenter
                       completion:(void (^)(BOOL changed))completion NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

// Shows "从相册选择 / 从文件选择 / 取消" from `sourceView`.
- (void)presentFromSourceView:(nullable UIView *)sourceView;

// Back to the panda, after a confirmation.
- (void)confirmResetFromSourceView:(nullable UIView *)sourceView;

// A small static preview of the current orb image (first frame), or nil.
+ (nullable UIImage *)currentPreviewImage;

@end

NS_ASSUME_NONNULL_END
