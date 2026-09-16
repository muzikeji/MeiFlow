#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MFSystemMiniGestureIntent) {
    MFSystemMiniGestureIntentNone = 0,
    MFSystemMiniGestureIntentRestoreLightweight,
    MFSystemMiniGestureIntentSettleLeft,
    MFSystemMiniGestureIntentSettleRight,
    MFSystemMiniGestureIntentHideLeft,
    MFSystemMiniGestureIntentHideRight,
    MFSystemMiniGestureIntentClose,
    MFSystemMiniGestureIntentYieldToWorkspace,
    MFSystemMiniGestureIntentMinimizeLightweight,
    MFSystemMiniGestureIntentFullscreen
};

// All frames, exclusions, points and vectors use UIScreen.coordinateSpace.
// One per-admission physical-display snapshot. The provider is evaluated both by the
// stable-input contract and at touch-down so an in-flight CoreAnimation frame
// is latched instead of a stale model-layer frame.
@interface MFSystemMiniGestureTarget : NSObject

@property (nonatomic, copy, readonly) NSString *identity;
// Other explicitly owned controls take priority, including a separate Edge.
@property (nonatomic, copy) NSArray<NSValue *> *excludedRects;
@property (nonatomic, assign, readonly) NSUInteger generation;
@property (nonatomic, assign, readonly) CGRect visualFrame;
@property (nonatomic, assign, readonly) CGRect displayBounds;
// A live Mini transition can start outside the display when restoring Edge.
// Reserve its owner while hit testing still uses only the actual visualFrame.
@property (nonatomic, assign) BOOL allowsOffscreenTransition;
@property (nonatomic, assign, readonly, getter=isAnchoredLeft) BOOL anchoredLeft;
@property (nonatomic, assign, readonly, getter=isAnchoredAtTop)
    BOOL anchoredAtTop;

- (instancetype)initWithIdentity:(NSString *)identity
                       generation:(NSUInteger)generation
                      visualFrame:(CGRect)visualFrame
                    displayBounds:(CGRect)displayBounds
                     anchoredLeft:(BOOL)anchoredLeft
                     anchoredAtTop:(BOOL)anchoredAtTop NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

@end

@class MFSystemMiniGestureRecognizer;

typedef MFSystemMiniGestureTarget * _Nullable
    (^MFSystemMiniGestureTargetProvider)(void);
typedef void (^MFSystemMiniGestureInteractionHandler)(
    MFSystemMiniGestureRecognizer *recognizer
);
typedef void (^MFSystemMiniGestureEventHandler)(
    NSString *event,
    NSDictionary<NSString *, id> *details
);

// The process-wide, system-registered owner for Mini input. It is deliberately
// one continuous recognizer: a Mini touch can never race a local tap and pan
// recognizer for ownership of the hosted App surface.
@interface MFSystemMiniGestureRecognizer
    : UIGestureRecognizer <UIGestureRecognizerDelegate>

@property (nonatomic, copy, readonly) NSString *latchedTargetIdentity;
@property (nonatomic, assign, readonly) NSUInteger latchedTargetGeneration;
@property (nonatomic, assign, readonly) CGRect latchedVisualFrame;
@property (nonatomic, assign, readonly) CGRect latchedDisplayBounds;
@property (nonatomic, assign, readonly, getter=isLatchedAnchoredLeft)
    BOOL latchedAnchoredLeft;
@property (nonatomic, assign, readonly, getter=isLatchedAnchoredAtTop)
    BOOL latchedAnchoredAtTop;
@property (nonatomic, assign, readonly) CGPoint displayStartPoint;
@property (nonatomic, assign, readonly) CGPoint displayPoint;
@property (nonatomic, assign, readonly) CGPoint displayTranslation;
@property (nonatomic, assign, readonly) CGPoint displayVelocity;
@property (nonatomic, assign, readonly) MFSystemMiniGestureIntent
    terminalIntent;
@property (nonatomic, assign, readonly) BOOL trackingGestureActive;
@property (nonatomic, assign, readonly) BOOL systemRegistrationAvailable;
@property (nonatomic, assign, readonly) BOOL assertionContractAvailable;
@property (nonatomic, assign, readonly) BOOL lockContractAvailable;
@property (nonatomic, assign, readonly) BOOL assertionActive;
@property (nonatomic, copy, nullable) MFSystemMiniGestureEventHandler
    eventHandler;

+ (instancetype)sharedRecognizer;
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithTarget:(nullable id)target
                         action:(nullable SEL)action NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

// Registration and the already-verified SBSystemGestureManager assertion ABI
// must both succeed. Registration is issued at most once after success; a
// failed assertion probe may be retried by a later Mini publication.
- (BOOL)ensureSystemRegistrationWithDetails:
    (NSDictionary<NSString *, id> * _Nullable * _Nullable)details;

// Publishing replaces the previous exact owner. If a different target or
// generation arrives during a gesture, the old interaction is cancelled
// before ownership changes.
- (BOOL)publishTargetIdentity:(NSString *)identity
                   generation:(NSUInteger)generation
               targetProvider:(MFSystemMiniGestureTargetProvider)targetProvider
           interactionHandler:(MFSystemMiniGestureInteractionHandler)handler;

// An old Presenter may not withdraw a newer role-exchange owner.
- (void)withdrawTargetIdentity:(NSString *)identity
                    generation:(NSUInteger)generation;

- (BOOL)isArmedForTargetIdentity:(NSString *)identity
                      generation:(NSUInteger)generation;
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
