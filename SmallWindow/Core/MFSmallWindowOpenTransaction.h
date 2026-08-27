#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MFSmallWindowOpenTransactionState) {
    MFSmallWindowOpenTransactionStateIdle = 0,
    MFSmallWindowOpenTransactionStatePreparingUnderlay,
    MFSmallWindowOpenTransactionStateWaitingWorkspaceRelease,
    MFSmallWindowOpenTransactionStatePreparingPresenter,
    MFSmallWindowOpenTransactionStateWaitingSurface,
    MFSmallWindowOpenTransactionStateCommitted,
    MFSmallWindowOpenTransactionStateFailed,
    MFSmallWindowOpenTransactionStateCancelled
};

typedef NS_ENUM(NSUInteger, MFSmallWindowOpenBeginDisposition) {
    MFSmallWindowOpenBeginDispositionStarted = 0,
    MFSmallWindowOpenBeginDispositionCoalesced,
    MFSmallWindowOpenBeginDispositionRejectedBusy,
    MFSmallWindowOpenBeginDispositionRejectedCommitted,
    MFSmallWindowOpenBeginDispositionRejectedInvalid
};

FOUNDATION_EXPORT NSString *MFSmallWindowOpenTransactionStateName(
    MFSmallWindowOpenTransactionState state
);
FOUNDATION_EXPORT NSString *MFSmallWindowOpenBeginDispositionName(
    MFSmallWindowOpenBeginDisposition disposition
);

// Owns the single open transaction admitted by a SmallWindow service.  The
// gesture commit boundary calls begin... exactly once; retries are either
// coalesced with that token or rejected without advancing its generation.
// This type deliberately contains no UIKit or private-framework dependency so
// its state and cleanup contract can be tested on macOS.
@interface MFSmallWindowOpenTransaction : NSObject

@property (nonatomic, assign, readonly) MFSmallWindowOpenTransactionState state;
@property (nonatomic, copy, readonly) NSString *token;
@property (nonatomic, assign, readonly) NSUInteger generation;
@property (nonatomic, copy, readonly) NSString *bundleIdentifier;
@property (nonatomic, copy, readonly) NSString *expectedSceneIdentifier;
@property (nonatomic, copy, readonly) NSString *expectedSceneToken;
@property (nonatomic, copy, readonly) NSString *expectedHandleToken;
@property (nonatomic, copy, readonly) NSString *expectedClientProcessToken;
@property (nonatomic, strong, readonly, nullable) NSDate *startedAt;
@property (nonatomic, strong, readonly, nullable) NSDate *deadline;
@property (nonatomic, strong, readonly, nullable) NSDate *finishedAt;
@property (nonatomic, copy, readonly) NSString *terminalReason;
@property (nonatomic, assign, readonly) NSUInteger coalescedRequestCount;
@property (nonatomic, assign, readonly) NSUInteger rejectedRequestCount;
@property (nonatomic, assign, readonly) MFSmallWindowOpenBeginDisposition
    lastBeginDisposition;

@property (nonatomic, assign, readonly, getter=isInFlight) BOOL inFlight;
@property (nonatomic, assign, readonly, getter=isTerminal) BOOL terminal;
// YES for Idle and every terminal path which has no visible floating owner.
// Committed intentionally stays locked until resetToIdle is called by close.
@property (nonatomic, assign, readonly) BOOL launcherShouldUnlock;

- (instancetype)init;
- (instancetype)initWithInitialGeneration:(NSUInteger)initialGeneration
    NS_DESIGNATED_INITIALIZER;

- (MFSmallWindowOpenBeginDisposition)
    beginWithBundleIdentifier:(NSString *)bundleIdentifier
      expectedSceneIdentifier:(NSString *)expectedSceneIdentifier
           expectedSceneToken:(NSString *)expectedSceneToken
          expectedHandleToken:(NSString *)expectedHandleToken
   expectedClientProcessToken:(NSString *)expectedClientProcessToken
                       atDate:(NSDate *)date
                      timeout:(NSTimeInterval)timeout;

// Only forward non-terminal edges in the documented state graph are accepted.
- (BOOL)advanceToState:(MFSmallWindowOpenTransactionState)state
                atDate:(NSDate *)date;
// A normal Workspace cold launch creates the authoritative Scene only after
// the user request is admitted. Bind that one identity exactly once before
// Workspace release; later replacement or rebinding is rejected.
- (BOOL)bindExpectedSceneIdentifier:(NSString *)sceneIdentifier
                         sceneToken:(NSString *)sceneToken
                        handleToken:(NSString *)handleToken
                 clientProcessToken:(NSString *)clientProcessToken;
- (BOOL)markCommittedAtDate:(NSDate *)date;
- (BOOL)markFailedWithReason:(NSString *)reason atDate:(NSDate *)date;
- (BOOL)markCancelledWithReason:(NSString *)reason atDate:(NSDate *)date;
- (BOOL)failIfExpiredAtDate:(NSDate *)date;

// A committed transaction may reset only after its floating owner is closed.
// Failed and cancelled transactions may either reset explicitly or be replaced
// by the next valid begin request.
- (BOOL)resetToIdle;

- (NSDictionary<NSString *, id> *)diagnosticSnapshotAtDate:(NSDate *)date;

@end

NS_ASSUME_NONNULL_END
