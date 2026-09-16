#include <stdio.h>
#include "../Runtime/MFAsyncOperationPolicy.h"

static int failures;
#define CHECK(v) do { if (!(v)) { fprintf(stderr, "FAIL %d: %s\n", __LINE__, #v); failures++; } } while (0)

int main(void) {
    int owner = 0;
    MFAsyncOperationValidation current = MFValidateAsyncOperation(
        &owner, &owner, 4, 4, 10.0, 20.0);
    CHECK(current.valid && !current.expired);

    MFAsyncOperationValidation stale = MFValidateAsyncOperation(
        &owner, &owner, 3, 4, 10.0, 20.0);
    CHECK(!stale.valid && stale.generationMismatch);

    MFAsyncOperationValidation wrongOwner = MFValidateAsyncOperation(
        &owner, NULL, 4, 4, 10.0, 20.0);
    CHECK(!wrongOwner.valid && wrongOwner.identityMismatch);

    MFAsyncOperationValidation expired = MFValidateAsyncOperation(
        &owner, &owner, 4, 4, 21.0, 20.0);
    CHECK(!expired.valid && expired.expired);
    return failures == 0 ? 0 : 1;
}
