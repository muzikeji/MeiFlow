#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// These values describe the observation being compared, not a mutable
// SmallWindow state machine.  Callers keep their stage-specific admission,
// owner-transfer, and cleanup rules around this pure identity check.
typedef NS_ENUM(NSUInteger, MFSmallWindowValidationOwner) {
    MFSmallWindowValidationOwnerUnknown = 0,
    MFSmallWindowValidationOwnerFloating,
    MFSmallWindowValidationOwnerWorkspace,
};

typedef NS_ENUM(NSUInteger, MFSmallWindowValidationPhase) {
    MFSmallWindowValidationPhaseUnknown = 0,
    MFSmallWindowValidationPhaseNativeClose,
    MFSmallWindowValidationPhaseExternalHandoff,
    MFSmallWindowValidationPhaseRoleContract,
    MFSmallWindowValidationPhaseWorkspaceRetention,
};

typedef NS_ENUM(NSUInteger, MFSmallWindowValidationFailure) {
    MFSmallWindowValidationFailureNone = 0,
    MFSmallWindowValidationFailureMissingValue,
    MFSmallWindowValidationFailureBundleMismatch,
    MFSmallWindowValidationFailureSceneMismatch,
    MFSmallWindowValidationFailureHandleMismatch,
    MFSmallWindowValidationFailureProcessMismatch,
    MFSmallWindowValidationFailureGenerationMismatch,
    MFSmallWindowValidationFailureOwnerMismatch,
    MFSmallWindowValidationFailurePhaseMismatch,
};

// Immutable input value.  It deliberately contains no object references and
// performs no reads or writes against UIKit/Workspace/native objects.
@interface MFSmallWindowIdentityValue : NSObject

@property (nonatomic, copy, readonly) NSString *bundleIdentifier;
@property (nonatomic, copy, readonly) NSString *sceneToken;
@property (nonatomic, copy, readonly) NSString *handleToken;
@property (nonatomic, copy, readonly) NSString *processToken;
@property (nonatomic, assign, readonly) NSUInteger generation;
@property (nonatomic, assign, readonly) MFSmallWindowValidationOwner owner;
@property (nonatomic, assign, readonly) MFSmallWindowValidationPhase phase;

- (instancetype)initWithBundleIdentifier:(NSString *)bundleIdentifier
                               sceneToken:(NSString *)sceneToken
                              handleToken:(NSString *)handleToken
                             processToken:(NSString *)processToken
                               generation:(NSUInteger)generation
                                    owner:(MFSmallWindowValidationOwner)owner
                                    phase:(MFSmallWindowValidationPhase)phase
    NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

@end

// Structured result: callers may use the aggregate `valid` gate while
// diagnostics and stage-specific policy can inspect every comparison and the
// stable first failure reason.  No error is thrown and no mutation occurs.
@interface MFSmallWindowValidationResult : NSObject

@property (nonatomic, assign, readonly, getter=isValid) BOOL valid;
@property (nonatomic, assign, readonly) MFSmallWindowValidationFailure failureReason;
@property (nonatomic, copy, readonly) NSArray<NSNumber *> *failureReasons;
@property (nonatomic, assign, readonly) BOOL bundleMatches;
@property (nonatomic, assign, readonly) BOOL sceneMatches;
@property (nonatomic, assign, readonly) BOOL handleMatches;
@property (nonatomic, assign, readonly) BOOL processMatches;
@property (nonatomic, assign, readonly) BOOL generationMatches;
@property (nonatomic, assign, readonly) BOOL ownerMatches;
@property (nonatomic, assign, readonly) BOOL phaseMatches;
@property (nonatomic, strong, readonly) MFSmallWindowIdentityValue *expected;
@property (nonatomic, strong, readonly) MFSmallWindowIdentityValue *actual;

@end

FOUNDATION_EXPORT MFSmallWindowValidationResult *
MFSmallWindowValidateIdentity(MFSmallWindowIdentityValue *expected,
                              MFSmallWindowIdentityValue *actual);

NS_ASSUME_NONNULL_END
