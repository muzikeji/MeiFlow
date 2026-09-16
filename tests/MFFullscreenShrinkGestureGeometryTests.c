#include "../SmallWindow/Interaction/MFFullscreenShrinkGestureGeometry.h"

#include <assert.h>
#include <math.h>
#include <stdio.h>

int main(void) {
    MFFullscreenShrinkDisplay phone = {393.0, 852.0};

    assert(MFFullscreenShrinkStartIsEligible(
        (MFFullscreenShrinkPoint){196.0, 844.0}, phone, 44.0, 75.0
    ));
    assert(MFFullscreenShrinkStartIsEligible(
        (MFFullscreenShrinkPoint){84.0, 852.0}, phone, 44.0, 75.0
    ));
    assert(!MFFullscreenShrinkStartIsEligible(
        (MFFullscreenShrinkPoint){82.0, 852.0}, phone, 44.0, 75.0
    ));
    assert(!MFFullscreenShrinkStartIsEligible(
        (MFFullscreenShrinkPoint){196.0, 807.0}, phone, 44.0, 75.0
    ));
    assert(MFFullscreenShrinkStartIsEligible(
        (MFFullscreenShrinkPoint){196.0, 380.0},
        (MFFullscreenShrinkDisplay){852.0, 393.0}, 44.0, 75.0
    ));

    MFFullscreenShrinkDisplay wide={852,393};
    assert(MFFullscreenShrinkIntentForMotion((MFFullscreenShrinkPoint){426,385},(MFFullscreenShrinkPoint){180,100},wide)==MFFullscreenShrinkIntentCommitLeft);
    assert(MFFullscreenShrinkIntentForMotion((MFFullscreenShrinkPoint){426,385},(MFFullscreenShrinkPoint){670,100},wide)==MFFullscreenShrinkIntentCommitRight);
    assert(MFFullscreenShrinkIntentForMotion((MFFullscreenShrinkPoint){426,385},(MFFullscreenShrinkPoint){429,100},wide)==MFFullscreenShrinkIntentPending);

    // Ordinary Home: even a long, fast-looking vertical path never commits.
    assert(MFFullscreenShrinkIntentForMotion(
        (MFFullscreenShrinkPoint){196.0, 844.0},
        (MFFullscreenShrinkPoint){198.0, 400.0}, phone
    ) == MFFullscreenShrinkIntentPending);
    assert(MFFullscreenShrinkIntentForMotion(
        (MFFullscreenShrinkPoint){196.0, 844.0},
        (MFFullscreenShrinkPoint){205.0, 650.0}, phone
    ) == MFFullscreenShrinkIntentPending);

    assert(MFFullscreenShrinkIntentForMotion(
        (MFFullscreenShrinkPoint){196.0, 844.0},
        (MFFullscreenShrinkPoint){92.0, 500.0}, phone
    ) == MFFullscreenShrinkIntentCommitLeft);
    assert(MFFullscreenShrinkIntentForMotion(
        (MFFullscreenShrinkPoint){196.0, 844.0},
        (MFFullscreenShrinkPoint){302.0, 500.0}, phone
    ) == MFFullscreenShrinkIntentCommitRight);

    // A short diagonal remains non-owning until the intent is unambiguous.
    assert(MFFullscreenShrinkIntentForMotion(
        (MFFullscreenShrinkPoint){196.0, 844.0},
        (MFFullscreenShrinkPoint){130.0, 730.0}, phone
    ) == MFFullscreenShrinkIntentPending);
    assert(MFFullscreenShrinkIntentForMotion(
        (MFFullscreenShrinkPoint){196.0, 844.0},
        (MFFullscreenShrinkPoint){120.0, 620.0}, phone
    ) == MFFullscreenShrinkIntentPending);
    // A near-side vertical swipe remains ordinary Home.
    assert(MFFullscreenShrinkIntentForMotion(
        (MFFullscreenShrinkPoint){88.0, 844.0},
        (MFFullscreenShrinkPoint){86.0, 500.0}, phone
    ) == MFFullscreenShrinkIntentPending);
    // Device successful trajectories remain valid even with sparse move delivery.
    assert(MFFullscreenShrinkIntentForMotion((MFFullscreenShrinkPoint){184.6667,837.6667},(MFFullscreenShrinkPoint){284.6667,316.3334},phone)==MFFullscreenShrinkIntentCommitRight);
    assert(MFFullscreenShrinkIntentForMotion((MFFullscreenShrinkPoint){220,832.6667},(MFFullscreenShrinkPoint){109,270.3334},phone)==MFFullscreenShrinkIntentCommitLeft);
    assert(MFFullscreenShrinkIntentForMotion((MFFullscreenShrinkPoint){300,840},(MFFullscreenShrinkPoint){302,200},phone)==MFFullscreenShrinkIntentPending);

    assert(MFFullscreenShrinkIntentForMotion(
        (MFFullscreenShrinkPoint){196.0, 844.0},
        (MFFullscreenShrinkPoint){260.0, 830.0}, phone
    ) == MFFullscreenShrinkIntentRejected);
    assert(MFFullscreenShrinkIntentForMotion(
        (MFFullscreenShrinkPoint){196.0, 844.0},
        (MFFullscreenShrinkPoint){196.0, 866.0}, phone
    ) == MFFullscreenShrinkIntentRejected);
    assert(MFFullscreenShrinkIntentForMotion(
        (MFFullscreenShrinkPoint){NAN, 844.0},
        (MFFullscreenShrinkPoint){92.0, 620.0}, phone
    ) == MFFullscreenShrinkIntentRejected);

    puts("MFFullscreenShrinkGestureGeometryTests passed");
    return 0;
}
