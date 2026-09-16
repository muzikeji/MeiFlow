#include "../SmallWindow/Core/MFSmallWindowState.h"

#include <assert.h>
#include <stdbool.h>
#include <stdio.h>

int main(void) {
    static const MFSmallWindowState states[] = {
        MFSmallWindowStateClosed,
        MFSmallWindowStateOpening,
        MFSmallWindowStateLightweight,
        MFSmallWindowStateMini,
        MFSmallWindowStateEdgeHidden,
        MFSmallWindowStateClosing
    };
    static const bool expected[6][6] = {
        // Closed, Opening, Lightweight, Mini, EdgeHidden, Closing
        {false, true,  false, false, false, false}, // Closed
        {false, false, true,  false, false, true }, // Opening
        {false, false, false, true,  true,  true }, // Lightweight
        {false, false, true,  false, true,  true }, // Mini
        {false, false, true,  true,  false, true }, // EdgeHidden
        {true,  false, true,  true,  true,  false}  // Closing
    };

    for (size_t from = 0; from < 6; from += 1) {
        for (size_t to = 0; to < 6; to += 1) {
            assert(MFSmallWindowCanTransition(states[from], states[to]) ==
                   expected[from][to]);
        }
    }
    assert(!MFSmallWindowCanTransition((MFSmallWindowState)99,
                                       MFSmallWindowStateClosed));
    assert(!MFSmallWindowCanTransition(MFSmallWindowStateClosed,
                                       (MFSmallWindowState)99));
    puts("MFSmallWindowStateTests passed");
    return 0;
}
