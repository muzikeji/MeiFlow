#import "MFSystemMiniGestureRecognizer.h"
#import "MFSmallWindowInputPolicy.h"
NS_ASSUME_NONNULL_BEGIN
@interface MFSystemLightweightGestureTarget : MFSystemMiniGestureTarget
@property (nonatomic, assign) CGRect contentFrame;
@property (nonatomic, assign) CGRect whiteBarFrame;
@property (nonatomic, assign) CGPoint whiteBarOutwardNormal;
@property (nonatomic, assign) CGRect backgroundBounds;
// Refine controls with partially occupied layouts, such as the avatar Dock.
@property (nonatomic, copy, nullable) BOOL (^pointExclusionHandler)(CGPoint point);
// 1.0.4-001 "双击窗外关闭小窗": a tap pair in the Background region closes
// (the first tap still yields; the shell defers it for the pair window).
@property (nonatomic, assign) BOOL outsideDoubleTapCloses;
@end
// A different singleton from Mini, with disjoint input regions. Native App
// content, system UI and other floating controls never enter this recognizer.
@interface MFSystemLightweightGestureRecognizer : MFSystemMiniGestureRecognizer
@property (nonatomic, assign, readonly) MFSmallWindowInputRegion latchedRegion;
@property (nonatomic, assign, readonly) CGPoint whiteBarTranslation;
- (CGPoint)whiteBarProjectedVector:(CGPoint)vector;
+ (instancetype)sharedRecognizer;
@end
NS_ASSUME_NONNULL_END
