#import "MFSmallWindowCrossAspectBootstrapTransaction.h"

NSString *MFSmallWindowCrossAspectBootstrapStageName(
    MFSmallWindowCrossAspectBootstrapStage stage
) {
    switch (stage) {
        case MFSmallWindowCrossAspectBootstrapStageWaitingTargetWorkspace:
            return @"waiting-target-workspace";
        case MFSmallWindowCrossAspectBootstrapStageTargetWorkspaceReady:
            return @"target-workspace-ready";
        case MFSmallWindowCrossAspectBootstrapStageDemotingTargetToFloating:
            return @"demoting-target-to-floating";
        case MFSmallWindowCrossAspectBootstrapStageFloatingCommitted:
            return @"floating-committed";
        case MFSmallWindowCrossAspectBootstrapStageRestoringSourceUnderlay:
            return @"restoring-source-underlay";
        case MFSmallWindowCrossAspectBootstrapStageSourceUnderlayReady:
            return @"source-underlay-ready";
        case MFSmallWindowCrossAspectBootstrapStageCompleted:
            return @"completed";
        case MFSmallWindowCrossAspectBootstrapStageFailed:
            return @"failed";
    }
    return @"unknown";
}

@interface MFSmallWindowCrossAspectBootstrapTransaction ()

@property (nonatomic, assign, readwrite) NSUInteger generation;
@property (nonatomic, copy, readwrite) NSString *targetBundleIdentifier;
@property (nonatomic, copy, readwrite) NSString
    *sourceUnderlayBundleIdentifier;
@property (nonatomic, assign, readwrite) MFSmallWindowOrientationAspect
    targetAspect;
@property (nonatomic, assign, readwrite) MFSmallWindowOrientationAspect
    sourceAspect;
@property (nonatomic, assign, readwrite)
    MFSmallWindowCrossAspectBootstrapStage stage;
@property (nonatomic, strong, readwrite) NSDate *startedAt;
@property (nonatomic, assign, readwrite) BOOL targetOpenRequestIssued;
@property (nonatomic, assign, readwrite) BOOL targetOpenMethodReturned;
@property (nonatomic, assign, readwrite) BOOL targetOpenReportedSuccess;
@property (nonatomic, copy, readwrite) NSString *targetOpenExceptionName;
@property (nonatomic, copy, readwrite) NSString *targetSceneIdentifier;
@property (nonatomic, copy, readwrite) NSString *targetSceneToken;
@property (nonatomic, copy, readwrite) NSString *targetHandleToken;
@property (nonatomic, copy, readwrite) NSString *targetProcessToken;
@property (nonatomic, assign, readwrite) BOOL sourceRestoreRequestIssued;
@property (nonatomic, assign, readwrite) BOOL sourceRestoreMethodReturned;
@property (nonatomic, assign, readwrite) BOOL sourceRestoreReportedSuccess;
@property (nonatomic, copy, readwrite) NSString *sourceRestoreExceptionName;
@property (nonatomic, copy, readwrite) NSString *failureReason;

@end

@implementation MFSmallWindowCrossAspectBootstrapTransaction

- (instancetype)initWithGeneration:(NSUInteger)generation
            targetBundleIdentifier:(NSString *)targetBundleIdentifier
     sourceUnderlayBundleIdentifier:(NSString *)sourceUnderlayBundleIdentifier
                       targetAspect:(MFSmallWindowOrientationAspect)targetAspect
                       sourceAspect:(MFSmallWindowOrientationAspect)sourceAspect {
    self = [super init];
    if (self != nil) {
        _generation = generation;
        _targetBundleIdentifier = [targetBundleIdentifier copy];
        _sourceUnderlayBundleIdentifier =
            [sourceUnderlayBundleIdentifier copy];
        _targetAspect = targetAspect;
        _sourceAspect = sourceAspect;
        _stage =
            MFSmallWindowCrossAspectBootstrapStageWaitingTargetWorkspace;
        _startedAt = [NSDate date];
        _targetOpenExceptionName = @"";
        _targetSceneIdentifier = @"";
        _targetSceneToken = @"";
        _targetHandleToken = @"";
        _targetProcessToken = @"";
        _sourceRestoreExceptionName = @"";
        _failureReason = @"";
    }
    return self;
}

- (BOOL)restorationRequired {
    return self.sourceUnderlayBundleIdentifier.length > 0 &&
        ![self.sourceUnderlayBundleIdentifier isEqualToString:
            self.targetBundleIdentifier];
}

- (BOOL)isTerminal {
    return self.stage == MFSmallWindowCrossAspectBootstrapStageCompleted ||
        self.stage == MFSmallWindowCrossAspectBootstrapStageFailed;
}

- (BOOL)markTargetOpenRequestIssued {
    if (self.stage !=
            MFSmallWindowCrossAspectBootstrapStageWaitingTargetWorkspace ||
        self.targetOpenRequestIssued) {
        return NO;
    }
    self.targetOpenRequestIssued = YES;
    return YES;
}

- (void)markTargetOpenMethodReturned:(BOOL)reportedSuccess
                       exceptionName:(NSString *)exceptionName {
    self.targetOpenMethodReturned = YES;
    self.targetOpenReportedSuccess = reportedSuccess;
    self.targetOpenExceptionName = exceptionName ?: @"";
}

- (BOOL)markTargetWorkspaceReadyWithSceneIdentifier:(NSString *)sceneIdentifier
                                          sceneToken:(NSString *)sceneToken
                                         handleToken:(NSString *)handleToken
                                        processToken:(NSString *)processToken {
    if (self.stage !=
            MFSmallWindowCrossAspectBootstrapStageWaitingTargetWorkspace ||
        !self.targetOpenRequestIssued || sceneIdentifier.length == 0 ||
        sceneToken.length == 0 || handleToken.length == 0 ||
        processToken.length == 0) {
        return NO;
    }
    self.targetSceneIdentifier = sceneIdentifier;
    self.targetSceneToken = sceneToken;
    self.targetHandleToken = handleToken;
    self.targetProcessToken = processToken;
    self.stage = MFSmallWindowCrossAspectBootstrapStageTargetWorkspaceReady;
    return YES;
}

- (BOOL)markTargetDemotionStarted {
    if (self.stage !=
            MFSmallWindowCrossAspectBootstrapStageTargetWorkspaceReady) {
        return NO;
    }
    self.stage =
        MFSmallWindowCrossAspectBootstrapStageDemotingTargetToFloating;
    return YES;
}

- (BOOL)markFloatingCommitted {
    if (self.stage !=
            MFSmallWindowCrossAspectBootstrapStageDemotingTargetToFloating) {
        return NO;
    }
    self.stage = MFSmallWindowCrossAspectBootstrapStageFloatingCommitted;
    return YES;
}

- (BOOL)markSourceRestoreRequestIssued {
    if (self.stage !=
            MFSmallWindowCrossAspectBootstrapStageFloatingCommitted ||
        !self.restorationRequired || self.sourceRestoreRequestIssued) {
        return NO;
    }
    self.sourceRestoreRequestIssued = YES;
    self.stage =
        MFSmallWindowCrossAspectBootstrapStageRestoringSourceUnderlay;
    return YES;
}

- (void)markSourceRestoreMethodReturned:(BOOL)reportedSuccess
                          exceptionName:(NSString *)exceptionName {
    self.sourceRestoreMethodReturned = YES;
    self.sourceRestoreReportedSuccess = reportedSuccess;
    self.sourceRestoreExceptionName = exceptionName ?: @"";
}

- (BOOL)markSourceUnderlayReady {
    if (self.stage !=
            MFSmallWindowCrossAspectBootstrapStageRestoringSourceUnderlay ||
        !self.sourceRestoreRequestIssued) {
        return NO;
    }
    self.stage = MFSmallWindowCrossAspectBootstrapStageSourceUnderlayReady;
    return YES;
}

- (BOOL)markCompleted {
    BOOL canCompleteWithoutRestore = self.stage ==
            MFSmallWindowCrossAspectBootstrapStageFloatingCommitted &&
        !self.restorationRequired;
    BOOL canCompleteAfterRestore = self.stage ==
        MFSmallWindowCrossAspectBootstrapStageSourceUnderlayReady;
    if (!canCompleteWithoutRestore && !canCompleteAfterRestore) {
        return NO;
    }
    self.stage = MFSmallWindowCrossAspectBootstrapStageCompleted;
    return YES;
}

- (void)markFailedWithReason:(NSString *)reason {
    if (self.isTerminal) {
        return;
    }
    self.failureReason = reason ?: @"unknown";
    self.stage = MFSmallWindowCrossAspectBootstrapStageFailed;
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    return @{
        @"generation": @(self.generation),
        @"stage": MFSmallWindowCrossAspectBootstrapStageName(self.stage),
        @"targetBundleIdentifier": self.targetBundleIdentifier ?: @"",
        @"sourceUnderlayBundleIdentifier":
            self.sourceUnderlayBundleIdentifier ?: @"",
        @"targetAspect": @(self.targetAspect),
        @"sourceAspect": @(self.sourceAspect),
        @"startedAt": self.startedAt ?: [NSDate dateWithTimeIntervalSince1970:0],
        @"targetOpenRequestIssued": @(self.targetOpenRequestIssued),
        @"targetOpenMethodReturned": @(self.targetOpenMethodReturned),
        @"targetOpenReportedSuccess": @(self.targetOpenReportedSuccess),
        @"targetOpenExceptionName": self.targetOpenExceptionName ?: @"",
        @"targetSceneIdentifier": self.targetSceneIdentifier ?: @"",
        @"targetSceneToken": self.targetSceneToken ?: @"",
        @"targetHandleToken": self.targetHandleToken ?: @"",
        @"targetProcessToken": self.targetProcessToken ?: @"",
        @"restorationRequired": @(self.restorationRequired),
        @"sourceRestoreRequestIssued": @(self.sourceRestoreRequestIssued),
        @"sourceRestoreMethodReturned": @(self.sourceRestoreMethodReturned),
        @"sourceRestoreReportedSuccess": @(self.sourceRestoreReportedSuccess),
        @"sourceRestoreExceptionName": self.sourceRestoreExceptionName ?: @"",
        @"failureReason": self.failureReason ?: @"",
        @"terminal": @(self.isTerminal)
    };
}

@end
