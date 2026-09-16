#include "MFAsyncOperationPolicy.h"
#include <math.h>
#include <stddef.h>

MFAsyncOperationValidation MFValidateAsyncOperation(
    const void *currentIdentity,
    const void *expectedIdentity,
    uint64_t currentGeneration,
    uint64_t expectedGeneration,
    double now,
    double deadline
) {
    MFAsyncOperationValidation result = {0};
    result.identityMismatch = currentIdentity == NULL ||
        expectedIdentity == NULL || currentIdentity != expectedIdentity;
    result.generationMismatch = currentGeneration != expectedGeneration;
    result.expired = !isfinite(now) || !isfinite(deadline) || now > deadline;
    result.valid = !result.identityMismatch &&
        !result.generationMismatch && !result.expired;
    return result;
}
