#import "MFSystemMiniGestureRecognizer.h"
// Internal reuse only: the base owns all system registration and assertions.
@interface MFSystemMiniGestureRecognizer (Subclassing)
- (instancetype)initPrivate;
- (BOOL)respectsKeyboardPriority;
- (BOOL)target:(MFSystemMiniGestureTarget *)target admitsPoint:(CGPoint)point;
@property (nonatomic, copy, readonly) MFSystemMiniGestureTargetProvider targetProvider;
- (void)updateForTouch:(UITouch *)touch;
- (MFSystemMiniGestureIntent)releaseIntentForTouch:(UITouch *)touch;
@property (nonatomic, assign, readonly) NSTimeInterval touchStartTimestamp;
@property (nonatomic, assign, readonly) CGFloat maximumDistanceFromStart;
@end
