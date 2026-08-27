#include "MFSmallWindowState.h"

bool MFSmallWindowCanTransition(MFSmallWindowState fromState,
                                MFSmallWindowState toState) {
    switch (fromState) {
        case MFSmallWindowStateClosed:
            return toState == MFSmallWindowStateOpening;
        case MFSmallWindowStateOpening:
            return toState == MFSmallWindowStateLightweight ||
                toState == MFSmallWindowStateClosing;
        case MFSmallWindowStateLightweight:
            return toState == MFSmallWindowStateMini ||
                toState == MFSmallWindowStateClosing;
        case MFSmallWindowStateMini:
            return toState == MFSmallWindowStateLightweight ||
                toState == MFSmallWindowStateEdgeHidden ||
                toState == MFSmallWindowStateClosing;
        case MFSmallWindowStateEdgeHidden:
            return toState == MFSmallWindowStateMini ||
                toState == MFSmallWindowStateClosing;
        case MFSmallWindowStateClosing:
            // A failed owner release returns to the exact floating mode that
            // initiated the transaction.
            return toState == MFSmallWindowStateClosed ||
                toState == MFSmallWindowStateLightweight ||
                toState == MFSmallWindowStateMini ||
                toState == MFSmallWindowStateEdgeHidden;
    }
    return false;
}
