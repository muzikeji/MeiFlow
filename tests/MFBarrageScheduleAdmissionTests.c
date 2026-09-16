#include "../Barrage/MFBarrageGeometry.h"
#include <assert.h>
#include <math.h>
#include <stdio.h>
int main(void) {
    assert(MFBarrageScheduleCanAdmit(0, 40, 1000, 1000, 120, 3));
    assert(MFBarrageScheduleCanAdmit(39, 40, 1000, 1360, 120, 3));
    assert(!MFBarrageScheduleCanAdmit(40, 40, 1000, 1000, 120, 3));
    assert(!MFBarrageScheduleCanAdmit(0, 40, 1000, 1361, 120, 3));
    assert(!MFBarrageScheduleCanAdmit(0, 40, 1000, NAN, 120, 3));
    assert(!MFBarrageScheduleCanAdmit(0, 40, 1000, 1000, 0, 3));
    // Forty simultaneous wide notifications must not queue minutes offscreen.
    double lastStart = 1000;
    size_t admitted = 0;
    for (size_t i = 0; i < 40; i++) {
        double start = admitted == 0 ? 1000 : MFBarrageFollowingStartX(
            1000, lastStart, -200, 300, 300, 0, 120, 120, 28);
        if (MFBarrageScheduleCanAdmit(admitted, 40, 1000, start, 120, 3)) {
            lastStart = start;
            admitted++;
        }
    }
    assert(admitted == 2); // starts at 1000 and 1328; third waits 5.47 sec
    assert(MFBarrageScheduleCanAdmit(0, 40, 1000, 1000, 120, 3));
    puts("MFBarrageScheduleAdmissionTests passed");
}
