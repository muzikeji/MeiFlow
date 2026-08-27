#import <Foundation/Foundation.h>

#import "../SmallWindow/Service/MFSmallWindowEnvironment.h"

#include <assert.h>
#include <stdio.h>

static MFSmallWindowOwnerResolutionDisposition MFClassify(
    MFFrontmostApplicationResolutionState frontmost,
    BOOL frontmostIsTarget,
    MFApplicationSceneHandlesResolutionState handles,
    BOOL exactNil,
    NSUInteger attempt,
    NSUInteger stableSamples,
    BOOL enumerationComplete,
    NSUInteger targetHandleCount,
    BOOL targetForeground,
    BOOL targetSafelyNotForeground
) {
    return MFSmallWindowClassifyOwnerResolution(
        frontmost,
        frontmostIsTarget,
        handles,
        exactNil,
        attempt,
        5,
        stableSamples,
        enumerationComplete,
        targetHandleCount,
        targetForeground,
        targetSafelyNotForeground
    );
}

int main(void) {
    @autoreleasepool {
        assert(MFClassify(
            MFFrontmostApplicationResolutionStateUnresolved, NO,
            MFApplicationSceneHandlesResolutionStateGetterSucceededNil,
            YES, 0, 1, NO, 0, NO, NO
        ) == MFSmallWindowOwnerResolutionDispositionReject);
        assert(MFClassify(
            MFFrontmostApplicationResolutionStateHome, NO,
            MFApplicationSceneHandlesResolutionStateGetterSucceededNil,
            YES, 0, 1, NO, 0, NO, NO
        ) == MFSmallWindowOwnerResolutionDispositionRetry);
        assert(MFClassify(
            MFFrontmostApplicationResolutionStateHome, NO,
            MFApplicationSceneHandlesResolutionStateGetterSucceededNil,
            YES, 5, 6, NO, 0, NO, NO
        ) == MFSmallWindowOwnerResolutionDispositionProviderPending);
        assert(MFClassify(
            MFFrontmostApplicationResolutionStateApplication, NO,
            MFApplicationSceneHandlesResolutionStateGetterSucceededNil,
            YES, 5, 6, NO, 0, NO, NO
        ) == MFSmallWindowOwnerResolutionDispositionProviderPending);

        // A target app already owning WorkspaceFull must never pass through
        // the nil-provider route because doing so could admit a second Scene.
        assert(MFClassify(
            MFFrontmostApplicationResolutionStateApplication, YES,
            MFApplicationSceneHandlesResolutionStateGetterSucceededNil,
            YES, 5, 6, NO, 0, NO, NO
        ) == MFSmallWindowOwnerResolutionDispositionReject);
        assert(MFClassify(
            MFFrontmostApplicationResolutionStateHome, NO,
            MFApplicationSceneHandlesResolutionStateGetterSucceededNil,
            YES, 5, 5, NO, 0, NO, NO
        ) == MFSmallWindowOwnerResolutionDispositionReject);
        assert(MFClassify(
            MFFrontmostApplicationResolutionStateHome, NO,
            MFApplicationSceneHandlesResolutionStateUnavailable,
            NO, 5, 6, NO, 0, NO, NO
        ) == MFSmallWindowOwnerResolutionDispositionReject);

        assert(MFClassify(
            MFFrontmostApplicationResolutionStateApplication, NO,
            MFApplicationSceneHandlesResolutionStateEnumerable,
            NO, 0, 1, YES, 0, NO, NO
        ) == MFSmallWindowOwnerResolutionDispositionSceneAbsent);
        assert(MFClassify(
            MFFrontmostApplicationResolutionStateApplication, NO,
            MFApplicationSceneHandlesResolutionStateEnumerable,
            NO, 0, 1, YES, 1, NO, YES
        ) ==
            MFSmallWindowOwnerResolutionDispositionExistingNotForeground);
        assert(MFClassify(
            MFFrontmostApplicationResolutionStateApplication, YES,
            MFApplicationSceneHandlesResolutionStateEnumerable,
            NO, 0, 1, YES, 1, YES, NO
        ) == MFSmallWindowOwnerResolutionDispositionWorkspaceFull);
        assert(MFClassify(
            MFFrontmostApplicationResolutionStateHome, NO,
            MFApplicationSceneHandlesResolutionStateEnumerable,
            NO, 0, 1, YES, 1, YES, NO
        ) == MFSmallWindowOwnerResolutionDispositionWorkspaceFull);

        // Non-nil but incomplete/non-enumerable evidence remains fail-closed.
        assert(MFClassify(
            MFFrontmostApplicationResolutionStateHome, NO,
            MFApplicationSceneHandlesResolutionStateEnumerable,
            NO, 0, 1, NO, 0, NO, NO
        ) == MFSmallWindowOwnerResolutionDispositionReject);
        assert(MFClassify(
            MFFrontmostApplicationResolutionStateHome, NO,
            MFApplicationSceneHandlesResolutionStateEnumerable,
            NO, 0, 1, YES, 2, NO, NO
        ) == MFSmallWindowOwnerResolutionDispositionReject);
    }
    puts("MFSmallWindowOwnerResolutionTests passed");
    return 0;
}
