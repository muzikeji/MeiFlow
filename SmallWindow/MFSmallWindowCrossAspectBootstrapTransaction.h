#import <Foundation/Foundation.h>

#include "MFSmallWindowOrientationGeometry.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MFSmallWindowCrossAspectBootstrapStage) {
    MFSmallWindowCrossAspectBootstrapStageWaitingTargetWorkspace = 0,
    MFSmallWindowCrossAspectBootstrapStageTargetWorkspaceReady,
    MFSmallWindowCrossAspectBootstrapStageDemotingTargetToFloating,
    MFSmallWindowCrossAspectBootstrapStageFloatingCommitted,
    MFSmallWindowCrossAspectBootstrapStageRestoringSourceUnderlay,
    MFSmallWindowCrossAspectBootstrapStageSourceUnderlayReady,
    MFSmallWindowCrossAspectBootstrapStageCompleted,
    MFSmallWindowCrossAspectBootstrapStageFailed
};

@interface MFSmallWindowCrossAspectBootstrapTransaction : NSObject

@property (nonatomic, assign, readonly) NSUInteger generation;
@property (nonatomic, copy, readonly) NSString *targetBundleIdentifier;
@property (nonatomic, copy, readonly) NSString *sourceUnderlayBundleIdentifier;
@property (nonatomic, assign, readonly) MFSmallWindowOrientationAspect
    targetAspect;
@property (nonatomic, assign, readonly) MFSmallWindowOrientationAspect
    sourceAspect;
@property (nonatomic, assign, readonly)
    MFSmallWindowCrossAspectBootstrapStage stage;
@property (nonatomic, strong, readonly) NSDate *startedAt;
@property (nonatomic, assign, readonly) BOOL targetOpenRequestIssued;
@property (nonatomic, assign, readonly) BOOL targetOpenMethodReturned;
@property (nonatomic, assign, readonly) BOOL targetOpenReportedSuccess;
@property (nonatomic, copy, readonly) NSString *targetOpenExceptionName;
@property (nonatomic, copy, readonly) NSString *targetSceneIdentifier;
@property (nonatomic, copy, readonly) NSString *targetSceneToken;
@property (nonatomic, copy, readonly) NSString *targetHandleToken;
@property (nonatomic, copy, readonly) NSString *targetProcessToken;
@property (nonatomic, assign, readonly) BOOL sourceRestoreRequestIssued;
@property (nonatomic, assign, readonly) BOOL sourceRestoreMethodReturned;
@property (nonatomic, assign, readonly) BOOL sourceRestoreReportedSuccess;
@property (nonatomic, copy, readonly) NSString *sourceRestoreExceptionName;
@property (nonatomic, copy, readonly) NSString *failureReason;
@property (nonatomic, assign, readonly) BOOL restorationRequired;
@property (nonatomic, assign, readonly, getter=isTerminal) BOOL terminal;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithGeneration:(NSUInteger)generation
            targetBundleIdentifier:(NSString *)targetBundleIdentifier
     sourceUnderlayBundleIdentifier:(NSString *)sourceUnderlayBundleIdentifier
                       targetAspect:(MFSmallWindowOrientationAspect)targetAspect
                       sourceAspect:(MFSmallWindowOrientationAspect)sourceAspect
    NS_DESIGNATED_INITIALIZER;
- (BOOL)markTargetOpenRequestIssued;
- (void)markTargetOpenMethodReturned:(BOOL)reportedSuccess
                       exceptionName:(nullable NSString *)exceptionName;
- (BOOL)markTargetWorkspaceReadyWithSceneIdentifier:(NSString *)sceneIdentifier
                                          sceneToken:(NSString *)sceneToken
                                         handleToken:(NSString *)handleToken
                                        processToken:(NSString *)processToken;
- (BOOL)markTargetDemotionStarted;
- (BOOL)markFloatingCommitted;
- (BOOL)markSourceRestoreRequestIssued;
- (void)markSourceRestoreMethodReturned:(BOOL)reportedSuccess
                          exceptionName:(nullable NSString *)exceptionName;
- (BOOL)markSourceUnderlayReady;
- (BOOL)markCompleted;
- (void)markFailedWithReason:(NSString *)reason;
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

FOUNDATION_EXPORT NSString *MFSmallWindowCrossAspectBootstrapStageName(
    MFSmallWindowCrossAspectBootstrapStage stage
);

NS_ASSUME_NONNULL_END
