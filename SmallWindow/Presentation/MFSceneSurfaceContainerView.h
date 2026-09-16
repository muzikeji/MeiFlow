#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Geometry adapter between MeiFlow's shell and UIKit's native presentation
// view. The system view keeps its own transform. When UIKit publishes an exact
// quarter-turn display transform during landscape-App -> portrait-Home
// handoff, a nested wrapper composes its inverse so the final Surface is
// upright without mutating the system view.
@interface MFSceneSurfaceContainerView : UIView

@property (nonatomic, strong, readonly) UIView *presentationView;
// Optional direction of an already-verified existing Scene. Unknown preserves
// the legacy caller policy; a concrete value keeps layout on this native canvas.
@property (nonatomic, assign) UIInterfaceOrientation nativeContentOrientation;
@property (nonatomic, assign, readonly)
    BOOL orientationNormalizationSupported;
@property (nonatomic, assign, readonly)
    BOOL orientationNormalizationApplied;
@property (nonatomic, assign, readonly) CGAffineTransform
    presentationTransform;
@property (nonatomic, assign, readonly) CGAffineTransform
    orientationNormalizationTransform;
// Window canvas -> Scene is measured in the client; this container applies its
// inverse without changing the native Scene bounds or presentation transform.
@property (nonatomic, copy, readonly, nullable) NSDictionary *contentLayout;
- (BOOL)canApplyContentLayout:(NSDictionary *)layout;
- (BOOL)applyContentLayout:(NSDictionary *)layout;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithFrame:(CGRect)frame NS_UNAVAILABLE;
- (nullable instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
- (instancetype)initWithPresentationView:(UIView *)presentationView;

@end

NS_ASSUME_NONNULL_END
