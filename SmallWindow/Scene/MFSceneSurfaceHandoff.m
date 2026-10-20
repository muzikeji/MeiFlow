#import "MFSceneSurfaceHandoff.h"
#import "Runtime/MFLiveObjects.h"

#import "MFSceneExecutionLease.h"
#import "MFScenePresentationLease.h"

@interface MFSceneSurfaceHandoff ()
@property (nonatomic, copy, readwrite) NSString *identifier;
@property (nonatomic, copy, readwrite) NSString *transitionIdentifier;
@property (nonatomic, strong, readwrite) MFScenePresentationLease
    *presentationLease;
@property (nonatomic, strong, readwrite) MFSceneExecutionLease
    *executionLease;
@property (nonatomic, assign, readwrite, getter=isClaimed) BOOL claimed;
@property (nonatomic, assign, readwrite, getter=isClosed) BOOL closed;
@property (nonatomic, assign, readwrite) BOOL sourceOwnerReleaseObserved;
@end

@implementation MFSceneSurfaceHandoff
MF_LIVE_OBJECTS_TRACK(MFSceneSurfaceHandoff)

- (instancetype)initWithTransitionIdentifier:(NSString *)transitionIdentifier
                            presentationLease:
                                (MFScenePresentationLease *)presentationLease
                               executionLease:
                                (MFSceneExecutionLease *)executionLease {
    NSParameterAssert(presentationLease != nil);
    NSParameterAssert(executionLease != nil);
    self = [super init];
    if (self != nil) {
        _identifier = NSUUID.UUID.UUIDString;
        _transitionIdentifier = [transitionIdentifier copy] ?: @"";
        _presentationLease = presentationLease;
        _executionLease = executionLease;
    }
    return self;
}

- (BOOL)claimForScene:(id)scene {
    NSAssert(NSThread.isMainThread,
             @"Scene Surface handoffs are main-thread serialized.");
    if (self.claimed || self.closed || scene == nil ||
        scene != self.presentationLease.scene ||
        scene != self.executionLease.scene ||
        !self.presentationLease.active || !self.executionLease.active) {
        return NO;
    }
    self.claimed = YES;
    return YES;
}

- (BOOL)observeSourceOwnerReleaseForScene:(id)scene {
    NSAssert(NSThread.isMainThread,
             @"Scene Surface handoffs are main-thread serialized.");
    if (self.closed || scene == nil ||
        scene != self.presentationLease.scene ||
        scene != self.executionLease.scene) {
        return NO;
    }
    self.sourceOwnerReleaseObserved = YES;
    return YES;
}

- (void)closeWithReason:(NSString *)reason
             completion:(void (^)(NSError * _Nullable))completion {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self closeWithReason:reason completion:completion];
        });
        return;
    }
    if (self.closed) {
        if (completion != nil) completion(nil);
        return;
    }
    self.closed = YES;
    BOOL workspaceTransfer=[reason isEqualToString:@"workspace-committed-floating-release"];
    BOOL executionEnded=NO;
    if (!workspaceTransfer) executionEnded=[self.executionLease invalidateWithReason:
        reason ?: @"scene-surface-handoff-close"];
    NSError *presentationError = nil;
    BOOL presentationEnded = [self.presentationLease
        invalidateWithError:&presentationError];
    if (workspaceTransfer) executionEnded=[self.executionLease invalidateWithReason:reason];
    NSError *error = presentationError;
    if (!executionEnded && error == nil) {
        error = [NSError errorWithDomain:
            @"com.xcode.meiflow.scene-surface-handoff"
            code:1
            userInfo:@{NSLocalizedDescriptionKey:
                @"The Scene execution lease could not be released."}];
    }
    if (!presentationEnded && error == nil) {
        error = [NSError errorWithDomain:
            @"com.xcode.meiflow.scene-surface-handoff"
            code:2
            userInfo:@{NSLocalizedDescriptionKey:
                @"The Scene presentation lease could not be released."}];
    }
    if (completion != nil) completion(error);
}

- (NSDictionary<NSString *,id> *)diagnosticSnapshot {
    return @{
        @"identifier": self.identifier ?: @"",
        @"transitionIdentifier": self.transitionIdentifier ?: @"",
        @"claimed": @(self.claimed),
        @"closed": @(self.closed),
        @"sourceOwnerReleaseObserved": @(
            self.sourceOwnerReleaseObserved),
        @"presentationLease":
            [self.presentationLease diagnosticSnapshot] ?: @{},
        @"executionLease":
            [self.executionLease diagnosticSnapshot] ?: @{}
    };
}

@end
