#include "MFQuickSessionDockPreferenceNotificationPolicy.h"

MFQuickSessionDockPreferenceReloadTargets
MFQuickSessionDockPreferenceReloadTargetsForNotification(
    MFQuickSessionDockPreferenceNotification notification
) {
    switch (notification) {
        case MFQuickSessionDockPreferenceNotificationLegacy:
            return MFQuickSessionDockPreferenceReloadDouyin;
        case MFQuickSessionDockPreferenceNotificationPseudonym:
            return MFQuickSessionDockPreferenceReloadQQ |
                MFQuickSessionDockPreferenceReloadWeChat;
        case MFQuickSessionDockPreferenceNotificationUnknown:
            return MFQuickSessionDockPreferenceReloadNone;
    }
    return MFQuickSessionDockPreferenceReloadNone;
}
