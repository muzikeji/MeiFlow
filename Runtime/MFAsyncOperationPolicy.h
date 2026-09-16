#ifndef MF_ASYNC_OPERATION_POLICY_H
#define MF_ASYNC_OPERATION_POLICY_H

#include <stdbool.h>
#include <stdint.h>

typedef struct {
    bool valid;
    bool identityMismatch;
    bool generationMismatch;
    bool expired;
} MFAsyncOperationValidation;

// Pure pointer/generation/deadline validation. Callers own all state changes.
MFAsyncOperationValidation MFValidateAsyncOperation(
    const void *currentIdentity,
    const void *expectedIdentity,
    uint64_t currentGeneration,
    uint64_t expectedGeneration,
    double now,
    double deadline
);

#endif
