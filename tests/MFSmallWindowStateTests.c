#include "../SmallWindow/MFSmallWindowState.h"

#include <assert.h>
#include <stdio.h>

int main(void) {
    assert(MFSmallWindowCanTransition(MFSmallWindowStateClosed,
                                      MFSmallWindowStateOpening));
    assert(MFSmallWindowCanTransition(MFSmallWindowStateOpening,
                                      MFSmallWindowStateInteractive));
    assert(MFSmallWindowCanTransition(MFSmallWindowStateInteractive,
                                      MFSmallWindowStateMinimized));
    assert(MFSmallWindowCanTransition(MFSmallWindowStateMinimized,
                                      MFSmallWindowStateInteractive));
    assert(MFSmallWindowCanTransition(MFSmallWindowStateInteractive,
                                      MFSmallWindowStateFullscreen));
    assert(MFSmallWindowCanTransition(MFSmallWindowStateFullscreen,
                                      MFSmallWindowStateClosing));
    assert(MFSmallWindowCanTransition(MFSmallWindowStateClosing,
                                      MFSmallWindowStateClosed));

    assert(!MFSmallWindowCanTransition(MFSmallWindowStateClosed,
                                       MFSmallWindowStateInteractive));
    assert(!MFSmallWindowCanTransition(MFSmallWindowStateMinimized,
                                       MFSmallWindowStateFullscreen));
    assert(!MFSmallWindowCanTransition(MFSmallWindowStateClosing,
                                       MFSmallWindowStateInteractive));

    puts("MFSmallWindowStateTests passed");
    return 0;
}
