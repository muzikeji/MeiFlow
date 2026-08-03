#include "MFSmallWindowState.h"

bool MFSmallWindowCanTransition(MFSmallWindowState fromState,
                                MFSmallWindowState toState) {
    switch (fromState) {
        case MFSmallWindowStateClosed:
            return toState == MFSmallWindowStateOpening;
        case MFSmallWindowStateOpening:
            return toState == MFSmallWindowStateInteractive ||
                toState == MFSmallWindowStateClosing;
        case MFSmallWindowStateInteractive:
            return toState == MFSmallWindowStateMinimized ||
                toState == MFSmallWindowStateFullscreen ||
                toState == MFSmallWindowStateClosing;
        case MFSmallWindowStateMinimized:
            return toState == MFSmallWindowStateInteractive ||
                toState == MFSmallWindowStateClosing;
        case MFSmallWindowStateFullscreen:
            return toState == MFSmallWindowStateInteractive ||
                toState == MFSmallWindowStateClosing;
        case MFSmallWindowStateClosing:
            return toState == MFSmallWindowStateClosed;
    }
    return false;
}
