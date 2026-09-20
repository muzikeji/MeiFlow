#import "MFSmallWindowIdentityValidator.h"

@interface MFSmallWindowIdentityValue ()
@property (nonatomic, copy, readwrite) NSString *bundleIdentifier;
@property (nonatomic, copy, readwrite) NSString *sceneToken;
@property (nonatomic, copy, readwrite) NSString *handleToken;
@property (nonatomic, copy, readwrite) NSString *processToken;
@property (nonatomic, assign, readwrite) NSUInteger generation;
@property (nonatomic, assign, readwrite) MFSmallWindowValidationOwner owner;
@property (nonatomic, assign, readwrite) MFSmallWindowValidationPhase phase;
@end

@implementation MFSmallWindowIdentityValue

- (instancetype)initWithBundleIdentifier:(NSString *)bundleIdentifier
                               sceneToken:(NSString *)sceneToken
                              handleToken:(NSString *)handleToken
                             processToken:(NSString *)processToken
                               generation:(NSUInteger)generation
                                    owner:(MFSmallWindowValidationOwner)owner
                                    phase:(MFSmallWindowValidationPhase)phase {
    self = [super init];
    if (self != nil) {
        _bundleIdentifier = [bundleIdentifier isKindOfClass:NSString.class]
            ? [bundleIdentifier copy] : @"";
        _sceneToken = [sceneToken isKindOfClass:NSString.class]
            ? [sceneToken copy] : @"";
        _handleToken = [handleToken isKindOfClass:NSString.class]
            ? [handleToken copy] : @"";
        _processToken = [processToken isKindOfClass:NSString.class]
            ? [processToken copy] : @"";
        _generation = generation;
        _owner = owner;
        _phase = phase;
    }
    return self;
}

@end

@interface MFSmallWindowValidationResult ()
@property (nonatomic, assign, readwrite, getter=isValid) BOOL valid;
@property (nonatomic, assign, readwrite) MFSmallWindowValidationFailure failureReason;
@property (nonatomic, copy, readwrite) NSArray<NSNumber *> *failureReasons;
@property (nonatomic, assign, readwrite) BOOL bundleMatches;
@property (nonatomic, assign, readwrite) BOOL sceneMatches;
@property (nonatomic, assign, readwrite) BOOL handleMatches;
@property (nonatomic, assign, readwrite) BOOL processMatches;
@property (nonatomic, assign, readwrite) BOOL generationMatches;
@property (nonatomic, assign, readwrite) BOOL ownerMatches;
@property (nonatomic, assign, readwrite) BOOL phaseMatches;
@property (nonatomic, strong, readwrite) MFSmallWindowIdentityValue *expected;
@property (nonatomic, strong, readwrite) MFSmallWindowIdentityValue *actual;
@end

@implementation MFSmallWindowValidationResult
@end

static BOOL MFNonEmptyEqual(NSString *left, NSString *right) {
    return left.length > 0 && right.length > 0 && [left isEqualToString:right];
}

MFSmallWindowValidationResult *
MFSmallWindowValidateIdentity(MFSmallWindowIdentityValue *expected,
                              MFSmallWindowIdentityValue *actual) {
    MFSmallWindowValidationResult *result =
        [MFSmallWindowValidationResult new];
    // A nil value is represented as a zeroed immutable value so the result is
    // still structured and safe to inspect by every consumer.
    MFSmallWindowIdentityValue *empty =
        [[MFSmallWindowIdentityValue alloc]
            initWithBundleIdentifier:@""
                           sceneToken:@""
                          handleToken:@""
                         processToken:@""
                           generation:0
                                owner:MFSmallWindowValidationOwnerUnknown
                                phase:MFSmallWindowValidationPhaseUnknown];
    result.expected = expected ?: empty;
    result.actual = actual ?: empty;

    result.bundleMatches = MFNonEmptyEqual(result.expected.bundleIdentifier,
                                           result.actual.bundleIdentifier);
    result.sceneMatches = MFNonEmptyEqual(result.expected.sceneToken,
                                          result.actual.sceneToken);
    result.handleMatches = MFNonEmptyEqual(result.expected.handleToken,
                                           result.actual.handleToken);
    result.processMatches = MFNonEmptyEqual(result.expected.processToken,
                                            result.actual.processToken);
    // A zero/Unknown expected dimension is an explicit token-only contract.
    // Consumers that require generation/owner/phase pass those dimensions and
    // receive a hard mismatch when the observed value drifts.
    result.generationMatches = result.expected.generation == 0 ||
        result.expected.generation == result.actual.generation;
    result.ownerMatches = result.expected.owner ==
        MFSmallWindowValidationOwnerUnknown ||
        result.expected.owner == result.actual.owner;
    result.phaseMatches = result.expected.phase ==
        MFSmallWindowValidationPhaseUnknown ||
        result.expected.phase == result.actual.phase;

    NSMutableArray<NSNumber *> *failures = [NSMutableArray array];
    if (!result.bundleMatches) {
        [failures addObject:@(MFSmallWindowValidationFailureBundleMismatch)];
    }
    if (!result.sceneMatches) {
        [failures addObject:@(MFSmallWindowValidationFailureSceneMismatch)];
    }
    if (!result.handleMatches) {
        [failures addObject:@(MFSmallWindowValidationFailureHandleMismatch)];
    }
    if (!result.processMatches) {
        [failures addObject:@(MFSmallWindowValidationFailureProcessMismatch)];
    }
    if (!result.generationMatches) {
        [failures addObject:@(MFSmallWindowValidationFailureGenerationMismatch)];
    }
    if (!result.ownerMatches) {
        [failures addObject:@(MFSmallWindowValidationFailureOwnerMismatch)];
    }
    if (!result.phaseMatches) {
        [failures addObject:@(MFSmallWindowValidationFailurePhaseMismatch)];
    }
    BOOL hasMissingValue = result.expected.bundleIdentifier.length == 0 ||
        result.expected.sceneToken.length == 0 ||
        result.expected.handleToken.length == 0 ||
        result.expected.processToken.length == 0 ||
        result.actual.bundleIdentifier.length == 0 ||
        result.actual.sceneToken.length == 0 ||
        result.actual.handleToken.length == 0 ||
        result.actual.processToken.length == 0;
    if (hasMissingValue) {
        [failures insertObject:@(MFSmallWindowValidationFailureMissingValue)
                       atIndex:0];
    }
    result.failureReasons = failures;
    result.failureReason = failures.count > 0 ? failures.firstObject.unsignedIntegerValue :
        MFSmallWindowValidationFailureNone;
    result.valid = failures.count == 0;
    return result;
}
