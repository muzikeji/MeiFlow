#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Geometry adapter between MeiFlow's shell and UIKit's native presentation
// view. The system view keeps its own transform. When UIKit publishes an exact
// quarter-turn display transform during landscape-App -> portrait-Home
// handoff, a nested wrapper composes its inverse so the final Surface is
// upright without mutating the system view.
@interface MFSceneSurfaceContainerView : UIView

@property (nonatomic, strong, readonly) UIView *presentationView;
@property (nonatomic, assign, readonly)
    BOOL orientationNormalizationSupported;
@property (nonatomic, assign, readonly)
    BOOL orientationNormalizationApplied;
@property (nonatomic, assign, readonly) CGAffineTransform
    presentationTransform;
@property (nonatomic, assign, readonly) CGAffineTransform
    orientationNormalizationTransform;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithFrame:(CGRect)frame NS_UNAVAILABLE;
- (nullable instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
- (instancetype)initWithPresentationView:(UIView *)presentationView;

@end

NS_ASSUME_NONNULL_END
