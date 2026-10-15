#import "MFSmallWindowRequestOutcome.h"

NSNotificationName const MFSmallWindowRequestOutcomeDidChangeNotification =
    @"MFSmallWindowRequestOutcomeDidChangeNotification";

@interface MFSmallWindowRequestOutcome ()
@property (nonatomic, assign) MFSmallWindowRequestSource source;
@property (nonatomic, assign, readwrite) BOOL windowCommitted;
@property (nonatomic, assign, readwrite, getter=isTerminal) BOOL terminal;
@property (nonatomic, assign, readwrite, getter=isSuccess) BOOL success;
@property (nonatomic, copy) NSString *stage;
@property (nonatomic, copy) NSString *reason;
@end

@implementation MFSmallWindowRequestOutcome

- (instancetype)initWithRequestIdentifier:(NSString *)requestIdentifier
                        bundleIdentifier:(NSString *)bundleIdentifier
                                    goal:(MFSmallWindowRequestGoal)goal {
    return [self initWithRequestIdentifier:requestIdentifier bundleIdentifier:bundleIdentifier
        goal:goal source:MFSmallWindowRequestSourceNotificationAction];
}

- (instancetype)initWithRequestIdentifier:(NSString *)requestIdentifier
                        bundleIdentifier:(NSString *)bundleIdentifier
                                    goal:(MFSmallWindowRequestGoal)goal
                                  source:(MFSmallWindowRequestSource)source {
    NSParameterAssert(requestIdentifier.length > 0);
    NSParameterAssert(bundleIdentifier.length > 0);
    NSParameterAssert(goal <= MFSmallWindowRequestGoalConversationWindow);
    self = [super init];
    if (self != nil) {
        _requestIdentifier = [requestIdentifier copy];
        _bundleIdentifier = [bundleIdentifier copy];
        _goal = goal;
        _source = source;
        _stage = @"admitted";
        _reason = @"";
    }
    return self;
}

- (BOOL)markWindowCommitted {
    NSAssert(NSThread.isMainThread, @"Request outcomes are main-thread-owned");
    if (self.terminal || self.windowCommitted) return NO;
    self.windowCommitted = YES;
    self.stage = @"window-committed";
    if (self.goal == MFSmallWindowRequestGoalAppWindow) {
        self.terminal = YES;
        self.success = YES;
    }
    return YES;
}

- (BOOL)finishConversationWithSuccess:(BOOL)success reason:(NSString *)reason {
    NSAssert(NSThread.isMainThread, @"Request outcomes are main-thread-owned");
    if (self.terminal || !self.windowCommitted ||
        self.goal != MFSmallWindowRequestGoalConversationWindow) return NO;
    self.terminal = YES;
    self.success = success;
    self.stage = success ? @"conversation-reached" : @"failed";
    self.reason = reason ?: @"";
    return YES;
}

- (BOOL)finishWithReason:(NSString *)reason superseded:(BOOL)superseded {
    NSAssert(NSThread.isMainThread, @"Request outcomes are main-thread-owned");
    if (self.terminal) return NO;
    self.terminal = YES;
    self.success = NO;
    self.stage = superseded ? @"superseded" : @"failed";
    self.reason = reason ?: @"";
    return YES;
}

- (NSDictionary<NSString *, id> *)snapshot {
    return @{
        @"requestIdentifier": self.requestIdentifier,
        @"source": self.source==MFSmallWindowRequestSourceExternalApplication ? @"external-application" :
            (self.source==MFSmallWindowRequestSourceBarrage ? @"barrage" : @"notification-action"),
        @"bundleIdentifier": self.bundleIdentifier,
        @"goal": self.goal == MFSmallWindowRequestGoalConversationWindow ?
            @"conversation-window" : @"app-window",
        @"stage": self.stage,
        @"windowCommitted": @(self.windowCommitted),
        @"terminal": @(self.terminal),
        @"success": @(self.success),
        @"reason": self.reason
    };
}
@end
