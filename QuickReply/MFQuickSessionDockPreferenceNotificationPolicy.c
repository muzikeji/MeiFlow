#include "MFQuickSessionDockPreferenceNotificationPolicy.h"

MFQuickSessionDockPreferenceReloadTargets
MFQuickSessionDockPreferenceReloadTargetsForNotification(
    MFQuickSessionDockPreferenceNotification notification
) {
    switch (notification) {
        case MFQuickSessionDockPreferenceNotificationLegacy:
            return MFQuickSessionDockPreferenceReloadDouyin;
        case MFQuickSessionDockPreferenceNotificationPseudonym:
            // Douyin keeps its pin / blacklist by pseudonym too (425).
            return MFQuickSessionDockPreferenceReloadQQ |
                MFQuickSessionDockPreferenceReloadWeChat |
                MFQuickSessionDockPreferenceReloadDouyin;
        case MFQuickSessionDockPreferenceNotificationUnknown:
            return MFQuickSessionDockPreferenceReloadNone;
    }
    return MFQuickSessionDockPreferenceReloadNone;
}
