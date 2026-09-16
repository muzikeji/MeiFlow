#include <stdio.h>
#include "../SmallWindow/Geometry/MFSmallWindowDisplayBasisPolicy.h"

static int failures;
#define CHECK(v) do { if (!(v)) { fprintf(stderr, "FAIL %d: %s\n", __LINE__, #v); failures++; } } while (0)

int main(void) {
    MFSmallWindowDisplayBasisPolicyResult portrait =
        MFResolveSmallWindowDisplayBasisPolicy(390, 844, 1);
    CHECK(portrait.valid && portrait.aspect == MFSmallWindowDisplayAspectPortrait);
    MFSmallWindowDisplayBasisPolicyResult landscape =
        MFResolveSmallWindowDisplayBasisPolicy(844, 390, 4);
    CHECK(landscape.valid && landscape.aspect == MFSmallWindowDisplayAspectLandscape);
    MFSmallWindowDisplayBasisPolicyResult mismatch =
        MFResolveSmallWindowDisplayBasisPolicy(390, 844, 4);
    CHECK(!mismatch.valid && !mismatch.aspectMatches);
    MFSmallWindowDisplayBasisPolicyResult invalid =
        MFResolveSmallWindowDisplayBasisPolicy(0, 844, 1);
    CHECK(!invalid.valid);
    return failures == 0 ? 0 : 1;
}
