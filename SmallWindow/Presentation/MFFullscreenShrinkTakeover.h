#import <UIKit/UIKit.h>

@class MFSmallWindowInteractiveShrink;

NS_ASSUME_NONNULL_BEGIN

// Visual owner of a committed Full -> floating gesture, from the intent commit
// until the live window's first frame.
//
// Before the commit SpringBoard's Home gesture moves the app card. Committing
// cancels that gesture and SpringBoard springs its card back to fullscreen.
// The takeover freezes the card's exact pose into a replica above SpringBoard,
// hides the system card so the cancellation spring is never seen, and moves
// the replica on the interaction's grab model until the live window adopts
// the same pose (MFSmallWindowInteractiveShrink performLiveHandover). The
// system card stays hidden until SpringBoard leaves it (Home underlay), and is
// restored on every other ending.
//
// It never touches Scene, presenter or layer ownership; it only snapshots the
// system card and toggles the visibility of the card's container layer.
@interface MFFullscreenShrinkTakeover : NSObject

+ (instancetype)sharedTakeover;

@property (nonatomic, assign, readonly, getter=isActive) BOOL active;
// Whether SpringBoard's Home gesture had already moved the card at the commit.
// Only then is there a gesture end to continue Home from.
@property (nonatomic, assign, readonly) BOOL systemGestureInFlight;

// Builds the replica window and installs the Home-gesture hooks ahead of the
// first gesture, so no one-time setup lands inside a swipe.
- (void)prewarm;

// A pre-commit touch while the candidate is latched: the system card's pose
// now, so the commit knows how it was moving.
- (void)sampleSourceCardView:(UIView *)view;
// Must run before the system Home gesture is cancelled. The interaction must
// have captured `sourceView` and begun its grab.
// `miniAnchorLeft` is the side the gesture lands on; the path's end is
// predicted from it until the live window supplies the exact Mini pose.
- (BOOL)beginWithInteraction:(MFSmallWindowInteractiveShrink *)interaction
                  sourceView:(UIView *)sourceView
                  recognizer:(id)recognizer
                intentSequence:(NSUInteger)intentSequence
                miniAnchorLeft:(BOOL)miniAnchorLeft;
// SpringBoard's Home gesture stays in flight behind the takeover. `release`
// ends it exactly once, on the main queue: after the hand-over it continues
// Home (MFHomeGestureContinuation); on a cancellation the continuation is
// disarmed first, so SpringBoard springs the App back as before. `ended` runs
// once when the takeover finishes.
- (void)adoptSystemGestureWithRelease:(dispatch_block_t)release
                         continuesHome:(BOOL)continuesHome
                                 ended:(nullable dispatch_block_t)ended;
// The interaction started for this exact recognizer intent, if still tracked.
- (nullable MFSmallWindowInteractiveShrink *)interactionForRecognizer:(id)recognizer
                                                        intentSequence:(NSUInteger)intentSequence;
// Re-poses the replica from the grab model now (a touch arrived). Display
// ticks alone stall whenever SpringBoard's main thread is busy.
- (void)refreshReplica;
// Restores the system card and fades the replica. A nil bundle cancels any.
- (void)cancelForBundleIdentifier:(nullable NSString *)bundleIdentifier
                            reason:(NSString *)reason;
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
