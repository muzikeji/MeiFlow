#include "../Barrage/MFBarrageGeometry.h"

#include <assert.h>
#include <math.h>
#include <stdio.h>

static void assert_near(double actual, double expected) {
    assert(fabs(actual - expected) < 0.0001);
}

int main(void) {
    const double baseStartX = 1000.0;
    const double previousStartX = 1100.0;
    const double previousEndX = -200.0;
    const double speed = 120.0;
    const double spacing = 28.0;

    assert_near(MFBarrageFollowingStartX(baseStartX,
                                         previousStartX,
                                         previousEndX,
                                         200.0,
                                         160.0,
                                         0.0,
                                         speed,
                                         speed,
                                         spacing),
                1308.0);

    assert_near(MFBarrageFollowingStartX(baseStartX,
                                         previousStartX,
                                         previousEndX,
                                         200.0,
                                         160.0,
                                         1.0,
                                         speed,
                                         speed,
                                         spacing),
                1188.0);

    assert_near(MFBarrageFollowingStartX(baseStartX,
                                         previousStartX,
                                         previousEndX,
                                         200.0,
                                         160.0,
                                         4.0,
                                         speed,
                                         speed,
                                         spacing),
                baseStartX);

    assert_near(MFBarrageFollowingStartX(baseStartX,
                                         previousStartX,
                                         previousEndX,
                                         600.0,
                                         120.0,
                                         0.5,
                                         speed,
                                         speed,
                                         spacing),
                1428.0);

    assert_near(MFBarrageFollowingStartX(baseStartX,
                                         previousStartX,
                                         previousEndX,
                                         200.0,
                                         160.0,
                                         0.0,
                                         speed,
                                         180.0,
                                         spacing),
                1958.0);

    const double laneStarts[] = {1308.0, 1000.0, 1188.0};
    assert(MFBarrageLaneWithEarliestStart(laneStarts, 3) == 1);
    const double tiedLaneStarts[] = {1000.0, 1000.0, 1000.0};
    assert(MFBarrageLaneWithEarliestStart(tiedLaneStarts, 3) == 0);
    assert(MFBarrageLaneWithEarliestStart(NULL, 0) == 0);

    puts("MFBarrageGeometryTests passed");
    return 0;
}
