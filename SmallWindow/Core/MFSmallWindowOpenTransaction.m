#import "MFSmallWindowOpenTransaction.h"
#import "Runtime/MFLiveObjects.h"

NSString *MFSmallWindowOpenTransactionStateName(
    MFSmallWindowOpenTransactionState state
) {
    switch (state) {
        case MFSmallWindowOpenTransactionStateIdle:
            return @"idle";
        case MFSmallWindowOpenTransactionStatePreparingUnderlay:
            return @"preparing-underlay";
        case MFSmallWindowOpenTransactionStateWaitingWorkspaceRelease:
            return @"waiting-workspace-release";
        case MFSmallWindowOpenTransactionStatePreparingPresenter:
            return @"preparing-presenter";
        case MFSmallWindowOpenTransactionStateWaitingSurface:
            return @"waiting-surface";
        case MFSmallWindowOpenTransactionStateCommitted:
            return @"committed";
        case MFSmallWindowOpenTransactionStateFailed:
            return @"failed";
        case MFSmallWindowOpenTransactionStateCancelled:
            return @"cancelled";
    }
    return @"unknown";
}

NSString *MFSmallWindowOpenBeginDispositionName(
    MFSmallWindowOpenBeginDisposition disposition
) {
    switch (disposition) {
        case MFSmallWindowOpenBeginDispositionStarted:
            return @"started";
        case MFSmallWindowOpenBeginDispositionCoalesced:
            return @"coalesced";
        case MFSmallWindowOpenBeginDispositionRejectedBusy:
            return @"rejected-busy";
        case MFSmallWindowOpenBeginDispositionRejectedCommitted:
            return @"rejected-committed";
        case MFSmallWindowOpenBeginDispositionRejectedInvalid:
            return @"rejected-invalid";
    }
    return @"unknown";
}

static BOOL MFSmallWindowOpenStateIsInFlight(
    MFSmallWindowOpenTransactionState state
) {
    return state == MFSmallWindowOpenTransactionStatePreparingUnderlay ||
        state == MFSmallWindowOpenTransactionStateWaitingWorkspaceRelease ||
        state == MFSmallWindowOpenTransactionStatePreparingPresenter ||
        state == MFSmallWindowOpenTransactionStateWaitingSurface;
}

static BOOL MFSmallWindowOpenStateIsTerminal(
    MFSmallWindowOpenTransactionState state
) {
    return state == MFSmallWindowOpenTransactionStateCommitted ||
        state == MFSmallWindowOpenTransactionStateFailed ||
        state == MFSmallWindowOpenTransactionStateCancelled;
}

static BOOL MFSmallWindowOpenCanAdvance(
    MFSmallWindowOpenTransactionState fromState,
    MFSmallWindowOpenTransactionState toState
) {
    switch (fromState) {
        case MFSmallWindowOpenTransactionStatePreparingUnderlay:
            return toState ==
                    MFSmallWindowOpenTransactionStateWaitingWorkspaceRelease ||
                toState ==
                    MFSmallWindowOpenTransactionStatePreparingPresenter;
        case MFSmallWindowOpenTransactionStateWaitingWorkspaceRelease:
            return toState ==
                MFSmallWindowOpenTransactionStatePreparingPresenter;
        case MFSmallWindowOpenTransactionStatePreparingPresenter:
            return toState == MFSmallWindowOpenTransactionStateWaitingSurface;
        case MFSmallWindowOpenTransactionStateWaitingSurface:
            return toState == MFSmallWindowOpenTransactionStateCommitted;
        case MFSmallWindowOpenTransactionStateIdle:
        case MFSmallWindowOpenTransactionStateCommitted:
        case MFSmallWindowOpenTransactionStateFailed:
        case MFSmallWindowOpenTransactionStateCancelled:
            return NO;
    }
    return NO;
}

@interface MFSmallWindowOpenTransaction ()

@property (nonatomic, assign, readwrite) MFSmallWindowOpenTransactionState state;
@property (nonatomic, copy, readwrite) NSString *token;
@property (nonatomic, assign, readwrite) NSUInteger generation;
@property (nonatomic, copy, readwrite) NSString *bundleIdentifier;
@property (nonatomic, copy, readwrite) NSString *expectedSceneIdentifier;
@property (nonatomic, copy, readwrite) NSString *expectedSceneToken;
@property (nonatomic, copy, readwrite) NSString *expectedHandleToken;
@property (nonatomic, copy, readwrite) NSString *expectedClientProcessToken;
@property (nonatomic, strong, readwrite, nullable) NSDate *startedAt;
@property (nonatomic, strong, readwrite, nullable) NSDate *deadline;
@property (nonatomic, strong, readwrite, nullable) NSDate *finishedAt;
@property (nonatomic, copy, readwrite) NSString *terminalReason;
@property (nonatomic, assign, readwrite) NSUInteger coalescedRequestCount;
@property (nonatomic, assign, readwrite) NSUInteger rejectedRequestCount;
@property (nonatomic, assign, readwrite) MFSmallWindowOpenBeginDisposition
    lastBeginDisposition;
@property (nonatomic, copy) NSDictionary<NSString *, NSDate *>
    *stateEnteredAt;

@end

@implementation MFSmallWindowOpenTransaction
MF_LIVE_OBJECTS_TRACK(MFSmallWindowOpenTransaction)

- (instancetype)init {
    return [self initWithInitialGeneration:0];
}

- (instancetype)initWithInitialGeneration:(NSUInteger)initialGeneration {
    self = [super init];
    if (self != nil) {
        _state = MFSmallWindowOpenTransactionStateIdle;
        _token = @"";
        _generation = initialGeneration;
        _bundleIdentifier = @"";
        _expectedSceneIdentifier = @"";
        _expectedSceneToken = @"";
        _expectedHandleToken = @"";
        _expectedClientProcessToken = @"";
        _terminalReason = @"";
        _lastBeginDisposition =
            MFSmallWindowOpenBeginDispositionRejectedInvalid;
        _stateEnteredAt = @{};
    }
    return self;
}

- (BOOL)isInFlight {
    return MFSmallWindowOpenStateIsInFlight(self.state);
}

- (BOOL)isTerminal {
    return MFSmallWindowOpenStateIsTerminal(self.state);
}

- (BOOL)launcherShouldUnlock {
    return self.state == MFSmallWindowOpenTransactionStateIdle ||
        self.state == MFSmallWindowOpenTransactionStateFailed ||
        self.state == MFSmallWindowOpenTransactionStateCancelled;
}

- (BOOL)requestMatchesBundleIdentifier:(NSString *)bundleIdentifier
               expectedSceneIdentifier:(NSString *)expectedSceneIdentifier
                    expectedSceneToken:(NSString *)expectedSceneToken
                   expectedHandleToken:(NSString *)expectedHandleToken
            expectedClientProcessToken:(NSString *)expectedClientProcessToken {
    return [self.bundleIdentifier isEqualToString:bundleIdentifier] &&
        [self.expectedSceneIdentifier
            isEqualToString:expectedSceneIdentifier] &&
        [self.expectedSceneToken isEqualToString:expectedSceneToken] &&
        [self.expectedHandleToken isEqualToString:expectedHandleToken] &&
        [self.expectedClientProcessToken
            isEqualToString:expectedClientProcessToken];
}

- (MFSmallWindowOpenBeginDisposition)
    beginWithBundleIdentifier:(NSString *)bundleIdentifier
      expectedSceneIdentifier:(NSString *)expectedSceneIdentifier
           expectedSceneToken:(NSString *)expectedSceneToken
          expectedHandleToken:(NSString *)expectedHandleToken
   expectedClientProcessToken:(NSString *)expectedClientProcessToken
                       atDate:(NSDate *)date
                      timeout:(NSTimeInterval)timeout {
    NSString *bundle = [bundleIdentifier copy] ?: @"";
    NSString *sceneIdentifier = [expectedSceneIdentifier copy] ?: @"";
    NSString *sceneToken = [expectedSceneToken copy] ?: @"";
    NSString *handleToken = [expectedHandleToken copy] ?: @"";
    NSString *processToken = [expectedClientProcessToken copy] ?: @"";
    if (bundle.length == 0 || date == nil || timeout <= 0.0 ||
        self.generation == NSUIntegerMax) {
        self.lastBeginDisposition =
            MFSmallWindowOpenBeginDispositionRejectedInvalid;
        return self.lastBeginDisposition;
    }

    if (self.isInFlight) {
        BOOL matches = [self requestMatchesBundleIdentifier:bundle
                                   expectedSceneIdentifier:sceneIdentifier
                                        expectedSceneToken:sceneToken
                                       expectedHandleToken:handleToken
                                expectedClientProcessToken:processToken];
        if (matches) {
            self.coalescedRequestCount += 1;
            self.lastBeginDisposition =
                MFSmallWindowOpenBeginDispositionCoalesced;
        } else {
            self.rejectedRequestCount += 1;
            self.lastBeginDisposition =
                MFSmallWindowOpenBeginDispositionRejectedBusy;
        }
        return self.lastBeginDisposition;
    }

    if (self.state == MFSmallWindowOpenTransactionStateCommitted) {
        self.rejectedRequestCount += 1;
        self.lastBeginDisposition =
            MFSmallWindowOpenBeginDispositionRejectedCommitted;
        return self.lastBeginDisposition;
    }

    self.generation += 1;
    self.token = NSUUID.UUID.UUIDString;
    self.bundleIdentifier = bundle;
    self.expectedSceneIdentifier = sceneIdentifier;
    self.expectedSceneToken = sceneToken;
    self.expectedHandleToken = handleToken;
    self.expectedClientProcessToken = processToken;
    self.startedAt = date;
    self.deadline = [date dateByAddingTimeInterval:timeout];
    self.finishedAt = nil;
    self.terminalReason = @"";
    self.coalescedRequestCount = 0;
    self.rejectedRequestCount = 0;
    self.state = MFSmallWindowOpenTransactionStatePreparingUnderlay;
    self.stateEnteredAt = @{
        MFSmallWindowOpenTransactionStateName(self.state): date
    };
    self.lastBeginDisposition = MFSmallWindowOpenBeginDispositionStarted;
    return self.lastBeginDisposition;
}

- (BOOL)advanceToState:(MFSmallWindowOpenTransactionState)state
                atDate:(NSDate *)date {
    if (date == nil || !MFSmallWindowOpenCanAdvance(self.state, state)) {
        return NO;
    }
    self.state = state;
    NSMutableDictionary<NSString *, NSDate *> *timestamps =
        [self.stateEnteredAt mutableCopy];
    timestamps[MFSmallWindowOpenTransactionStateName(state)] = date;
    self.stateEnteredAt = [timestamps copy];
    if (state == MFSmallWindowOpenTransactionStateCommitted) {
        self.finishedAt = date;
        self.terminalReason = @"surface-owner-committed";
    }
    return YES;
}

- (BOOL)bindExpectedSceneIdentifier:(NSString *)sceneIdentifier
                         sceneToken:(NSString *)sceneToken
                        handleToken:(NSString *)handleToken
                 clientProcessToken:(NSString *)clientProcessToken {
    BOOL stateAllowsBinding = self.state ==
            MFSmallWindowOpenTransactionStatePreparingUnderlay ||
        self.state ==
            MFSmallWindowOpenTransactionStateWaitingWorkspaceRelease;
    BOOL identityWasUnbound = self.expectedSceneIdentifier.length == 0 &&
        self.expectedSceneToken.length == 0 &&
        self.expectedHandleToken.length == 0 &&
        self.expectedClientProcessToken.length == 0;
    BOOL identityComplete = sceneIdentifier.length > 0 &&
        sceneToken.length > 0 && handleToken.length > 0 &&
        clientProcessToken.length > 0;
    if (!self.isInFlight || !stateAllowsBinding || !identityWasUnbound ||
        !identityComplete) {
        return NO;
    }
    self.expectedSceneIdentifier = [sceneIdentifier copy];
    self.expectedSceneToken = [sceneToken copy];
    self.expectedHandleToken = [handleToken copy];
    self.expectedClientProcessToken = [clientProcessToken copy];
    return YES;
}

- (BOOL)markCommittedAtDate:(NSDate *)date {
    return [self advanceToState:MFSmallWindowOpenTransactionStateCommitted
                         atDate:date];
}

- (BOOL)finishWithState:(MFSmallWindowOpenTransactionState)state
                  reason:(NSString *)reason
                  atDate:(NSDate *)date {
    if (!self.isInFlight || date == nil ||
        (state != MFSmallWindowOpenTransactionStateFailed &&
         state != MFSmallWindowOpenTransactionStateCancelled)) {
        return NO;
    }
    self.state = state;
    self.finishedAt = date;
    self.terminalReason = reason.length > 0 ? [reason copy] : @"unknown";
    NSMutableDictionary<NSString *, NSDate *> *timestamps =
        [self.stateEnteredAt mutableCopy];
    timestamps[MFSmallWindowOpenTransactionStateName(state)] = date;
    self.stateEnteredAt = [timestamps copy];
    return YES;
}

- (BOOL)markFailedWithReason:(NSString *)reason atDate:(NSDate *)date {
    return [self finishWithState:MFSmallWindowOpenTransactionStateFailed
                          reason:reason
                          atDate:date];
}

- (BOOL)markCancelledWithReason:(NSString *)reason atDate:(NSDate *)date {
    return [self finishWithState:MFSmallWindowOpenTransactionStateCancelled
                          reason:reason
                          atDate:date];
}

- (BOOL)failIfExpiredAtDate:(NSDate *)date {
    if (!self.isInFlight || self.deadline == nil || date == nil ||
        [date compare:self.deadline] == NSOrderedAscending) {
        return NO;
    }
    return [self markFailedWithReason:@"deadline-expired" atDate:date];
}

- (BOOL)resetToIdle {
    if (!self.isTerminal) {
        return NO;
    }
    self.state = MFSmallWindowOpenTransactionStateIdle;
    self.token = @"";
    self.bundleIdentifier = @"";
    self.expectedSceneIdentifier = @"";
    self.expectedSceneToken = @"";
    self.expectedHandleToken = @"";
    self.expectedClientProcessToken = @"";
    self.startedAt = nil;
    self.deadline = nil;
    self.finishedAt = nil;
    self.terminalReason = @"";
    self.coalescedRequestCount = 0;
    self.rejectedRequestCount = 0;
    self.stateEnteredAt = @{};
    return YES;
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshotAtDate:(NSDate *)date {
    BOOL expired = self.isInFlight && self.deadline != nil && date != nil &&
        [date compare:self.deadline] != NSOrderedAscending;
    NSMutableDictionary<NSString *, id> *snapshot = [@{
        @"token": self.token ?: @"",
        @"generation": @(self.generation),
        @"state": MFSmallWindowOpenTransactionStateName(self.state),
        @"stateValue": @(self.state),
        @"bundleIdentifier": self.bundleIdentifier ?: @"",
        @"expectedSceneIdentifier": self.expectedSceneIdentifier ?: @"",
        @"expectedSceneToken": self.expectedSceneToken ?: @"",
        @"expectedHandleToken": self.expectedHandleToken ?: @"",
        @"expectedClientProcessToken":
            self.expectedClientProcessToken ?: @"",
        @"inFlight": @(self.isInFlight),
        @"terminal": @(self.isTerminal),
        @"launcherShouldUnlock": @(self.launcherShouldUnlock),
        @"deadlineExpired": @(expired),
        @"coalescedRequestCount": @(self.coalescedRequestCount),
        @"rejectedRequestCount": @(self.rejectedRequestCount),
        @"lastBeginDisposition":
            MFSmallWindowOpenBeginDispositionName(self.lastBeginDisposition),
        @"terminalReason": self.terminalReason ?: @"",
        @"stateEnteredAt": self.stateEnteredAt ?: @{}
    } mutableCopy];
    if (self.startedAt != nil) {
        snapshot[@"startedAt"] = self.startedAt;
    }
    if (self.deadline != nil) {
        snapshot[@"deadline"] = self.deadline;
    }
    if (self.finishedAt != nil) {
        snapshot[@"finishedAt"] = self.finishedAt;
    }
    return [snapshot copy];
}

@end
