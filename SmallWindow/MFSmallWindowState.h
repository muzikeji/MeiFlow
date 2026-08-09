#ifndef MF_SMALL_WINDOW_STATE_H
#define MF_SMALL_WINDOW_STATE_H

#include <stdbool.h>

typedef enum {
    MFSmallWindowStateClosed = 0,
    MFSmallWindowStateOpening,
    MFSmallWindowStateLightweight,
    MFSmallWindowStateMini,
    MFSmallWindowStateEdgeHidden,
    MFSmallWindowStateClosing
} MFSmallWindowState;

bool MFSmallWindowCanTransition(MFSmallWindowState fromState,
                                MFSmallWindowState toState);

#endif
