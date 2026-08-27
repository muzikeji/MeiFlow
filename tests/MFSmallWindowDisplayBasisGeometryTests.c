#include <math.h>
#include <stdio.h>

#include "../SmallWindow/Geometry/MFSmallWindowDisplayBasisGeometry.h"

static int failures;
#define CHECK(v) do { if (!(v)) { fprintf(stderr, "FAIL %d: %s\n", __LINE__, #v); failures++; } } while (0)

static int near(double first, double second) {
    return fabs(first - second) <= 0.0001;
}

int main(void) {
    MFSmallWindowDisplayBasisGeometry identity =
        MFSmallWindowCalculateDisplayBasisGeometry(
            (MFSmallWindowDisplayPoint){10, 20},
            (MFSmallWindowDisplayPoint){110, 20},
            (MFSmallWindowDisplayPoint){10, 120});
    CHECK(identity.valid && near(identity.a, 1) && near(identity.d, 1));

    MFSmallWindowDisplayBasisGeometry clockwise =
        MFSmallWindowCalculateDisplayBasisGeometry(
            (MFSmallWindowDisplayPoint){0, 0},
            (MFSmallWindowDisplayPoint){0, 100},
            (MFSmallWindowDisplayPoint){-100, 0});
    CHECK(clockwise.valid);
    CHECK(near(clockwise.a, 0) && near(clockwise.b, 1));
    CHECK(near(clockwise.c, -1) && near(clockwise.d, 0));

    MFSmallWindowDisplayBasisGeometry invalid =
        MFSmallWindowCalculateDisplayBasisGeometry(
            (MFSmallWindowDisplayPoint){0, 0},
            (MFSmallWindowDisplayPoint){100, 0},
            (MFSmallWindowDisplayPoint){100, 0});
    CHECK(!invalid.valid);
    return failures == 0 ? 0 : 1;
}
