#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MFFullscreenShrinkTargetSide) {
    MFFullscreenShrinkTargetSideNone = 0,
    MFFullscreenShrinkTargetSideLeft,
    MFFullscreenShrinkTargetSideRight
};

// Returning nil rejects the touch before this recognizer joins competition.
// The returned bundle is latched and revalidated by the launcher on commit.
typedef NSString * _Nullable (^MFFullscreenShrinkTargetBundleProvider)(void);
typedef void (^MFFullscreenShrinkInteractionHandler)(
    NSString *event,
    NSDictionary<NSString *, id> *details
);
@class MFFullscreenShrinkGestureRecognizer;
// Runs once per intent, after the target side is latched and immediately
// before the system-gesture assertion cancels SpringBoard's Home gesture: the
// last moment the system card still sits exactly under the finger. Returning
// YES defers that assertion until acquireDeferredSystemGestureAssertion, so
// SpringBoard's gesture keeps drawing the Home screen behind the takeover.
typedef BOOL (^MFFullscreenShrinkIntentWillCommitHandler)(
    MFFullscreenShrinkGestureRecognizer *gesture
);

// Direct Fullscreen -> Mini recognizer in physical display coordinates. Unlike the bottom-corner launcher
// recognizer, this object deliberately remains Possible without a system-
// gesture assertion while the path could still be an ordinary Home swipe. It
// takes ownership only after a conservative diagonal classifier has selected
// an unambiguous top-left or top-right target.
@interface MFFullscreenShrinkGestureRecognizer
    : UIGestureRecognizer <UIGestureRecognizerDelegate>

@property (nonatomic, assign, readonly) NSUInteger intentSequence;
@property (nonatomic, copy, nullable) MFFullscreenShrinkTargetBundleProvider
    targetBundleProvider;
@property (nonatomic, copy, nullable) MFFullscreenShrinkInteractionHandler
    interactionEventHandler;
@property (nonatomic, copy, nullable) MFFullscreenShrinkIntentWillCommitHandler
    intentWillCommitHandler;
// Runs on every touch of a latched candidate before its intent commits. The
// recognizer stays Possible until then, so its action cannot carry this.
@property (nonatomic, copy, nullable) void (^candidateSampleHandler)(
    MFFullscreenShrinkGestureRecognizer *gesture);
@property (nonatomic, copy, readonly) NSString *latchedBundleIdentifier;
@property (nonatomic, assign, readonly) MFFullscreenShrinkTargetSide
    targetSide;
@property (nonatomic, assign, readonly) CGPoint displayStartPoint;
@property (nonatomic, assign, readonly) CGPoint displayPoint;
@property (nonatomic, assign, readonly) CGPoint displayTranslation;
@property (nonatomic, assign, readonly) CGPoint displayVelocity;
@property (nonatomic, assign, readonly) CGRect displayBounds;
@property (nonatomic, assign, readonly) BOOL candidateActive;
@property (nonatomic, assign, readonly) BOOL intentCommitted;
@property (nonatomic, assign, readonly) BOOL assertionActive;

- (instancetype)initWithTarget:(nullable id)target
                         action:(nullable SEL)action
               bottomBandHeight:(CGFloat)bottomBandHeight
           excludedCornerRadius:(CGFloat)excludedCornerRadius
    NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithTarget:(nullable id)target
                         action:(nullable SEL)action;
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

@property (nonatomic, assign, readonly) BOOL systemGestureAssertionDeferred;
// Takes the deferred assertion while the committed touch is still down. A
// touch that already ended needs none: SpringBoard ended its gesture itself.
- (void)acquireDeferredSystemGestureAssertion;

- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
