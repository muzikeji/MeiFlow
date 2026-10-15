#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Settings key: the identifier of the latest "restore the landscape default
// horizontal position" request. Settings writes it, then posts the request
// notification.
FOUNDATION_EXPORT NSString * const MFLandscapeHorizontalResetRequestKey;
// SpringBoard key: {requestIdentifier, status, removedCount, reason, at}.
// status is "pending" (a floating window is open; runs once none is),
// "completed", "already-default" or "failed".
FOUNDATION_EXPORT NSString * const MFLandscapeHorizontalResetResultKey;

// SpringBoard runs the landscape horizontal-position reset that Settings asks
// for. A floating window still on screen writes its position back when it
// closes, minimizes or hides, so the reset waits until no floating window
// exists and then removes the keys (MFResetLandscapeHorizontalPosition). The
// request survives a SpringBoard restart through the preferences.
// Main thread only.
@interface MFLandscapeHorizontalResetRequest : NSObject

// The production domain, observing the Settings request notification.
+ (instancetype)sharedRequest;
// Any domain, no observer: tests call -handleRequest themselves.
- (instancetype)initWithDomain:(NSString *)domain NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

// `floatingActive` answers whether any floating small window could still
// write its position back. Adopts a request left pending before a restart.
- (void)startWithFloatingActive:(BOOL (^)(void))floatingActive;
// Reads the latest request from the preferences and runs or defers it.
- (void)handleRequest;
// Runs a pending reset once nothing floats; cheap when nothing is pending.
- (void)runPendingIfIdle;

@property (nonatomic, copy, readonly, nullable) NSString *pendingIdentifier;
// Delay before a reset that became runnable executes, so a closing window's
// last write lands first. Tests set 0.
@property (nonatomic, assign) NSTimeInterval settleDelay;

@end

NS_ASSUME_NONNULL_END
