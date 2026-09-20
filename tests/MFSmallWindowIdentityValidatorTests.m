#import <Foundation/Foundation.h>
#include <assert.h>
#include <stdio.h>

#import "../SmallWindow/Core/MFSmallWindowIdentityValidator.h"

static MFSmallWindowIdentityValue *MFIdentity(NSString *bundle,
                                               NSString *scene,
                                               NSString *handle,
                                               NSString *process,
                                               NSUInteger generation,
                                               MFSmallWindowValidationOwner owner,
                                               MFSmallWindowValidationPhase phase) {
    return [[MFSmallWindowIdentityValue alloc]
        initWithBundleIdentifier:bundle
                       sceneToken:scene
                      handleToken:handle
                     processToken:process
                       generation:generation
                            owner:owner
                            phase:phase];
}

int main(void) {
    @autoreleasepool {
        MFSmallWindowIdentityValue *expected = MFIdentity(
            @"com.example.target", @"scene-1", @"handle-1", @"process-1",
            7, MFSmallWindowValidationOwnerFloating,
            MFSmallWindowValidationPhaseNativeClose);
        MFSmallWindowIdentityValue *actual = MFIdentity(
            @"com.example.target", @"scene-1", @"handle-1", @"process-1",
            7, MFSmallWindowValidationOwnerFloating,
            MFSmallWindowValidationPhaseNativeClose);
        MFSmallWindowValidationResult *result =
            MFSmallWindowValidateIdentity(expected, actual);
        assert(result.valid);
        assert(result.failureReason == MFSmallWindowValidationFailureNone);
        assert(result.bundleMatches && result.sceneMatches &&
               result.handleMatches && result.processMatches &&
               result.generationMatches && result.ownerMatches &&
               result.phaseMatches);

        actual = MFIdentity(@"com.example.other", @"scene-1", @"handle-1",
                            @"process-1", 7,
                            MFSmallWindowValidationOwnerFloating,
                            MFSmallWindowValidationPhaseNativeClose);
        result = MFSmallWindowValidateIdentity(expected, actual);
        assert(!result.valid);
        assert(result.failureReason == MFSmallWindowValidationFailureBundleMismatch);

        actual = MFIdentity(@"com.example.target", @"scene-1", @"handle-1",
                            @"process-1", 8,
                            MFSmallWindowValidationOwnerFloating,
                            MFSmallWindowValidationPhaseNativeClose);
        result = MFSmallWindowValidateIdentity(expected, actual);
        assert(!result.valid);
        assert(result.failureReason == MFSmallWindowValidationFailureGenerationMismatch);

        actual = MFIdentity(@"com.example.target", @"scene-1", @"handle-1",
                            @"process-1", 7,
                            MFSmallWindowValidationOwnerWorkspace,
                            MFSmallWindowValidationPhaseNativeClose);
        result = MFSmallWindowValidateIdentity(expected, actual);
        assert(!result.valid);
        assert(result.failureReason == MFSmallWindowValidationFailureOwnerMismatch);

        actual = MFIdentity(@"com.example.target", @"scene-1", @"handle-1",
                            @"process-1", 7,
                            MFSmallWindowValidationOwnerFloating,
                            MFSmallWindowValidationPhaseExternalHandoff);
        result = MFSmallWindowValidateIdentity(expected, actual);
        assert(!result.valid);
        assert(result.failureReason == MFSmallWindowValidationFailurePhaseMismatch);

        MFSmallWindowIdentityValue *malformed =
            [[MFSmallWindowIdentityValue alloc]
                initWithBundleIdentifier:(id)@42
                               sceneToken:@"scene-1"
                              handleToken:@"handle-1"
                             processToken:@"process-1"
                               generation:7
                                    owner:MFSmallWindowValidationOwnerFloating
                                    phase:MFSmallWindowValidationPhaseNativeClose];
        result = MFSmallWindowValidateIdentity(expected, malformed);
        assert(!result.valid);
        assert(result.failureReason == MFSmallWindowValidationFailureMissingValue);

        // A caller that only has an exact identity tuple can intentionally
        // leave lifecycle dimensions unspecified; the result still reports
        // those dimensions as matching without creating a state transition.
        MFSmallWindowIdentityValue *tokenOnly = MFIdentity(
            @"com.example.target", @"scene-1", @"handle-1", @"process-1",
            0, MFSmallWindowValidationOwnerUnknown,
            MFSmallWindowValidationPhaseUnknown);
        result = MFSmallWindowValidateIdentity(tokenOnly, expected);
        assert(result.valid);
        assert(result.generationMatches && result.ownerMatches &&
               result.phaseMatches);
    }
    puts("MFSmallWindowIdentityValidatorTests passed");
    return 0;
}
