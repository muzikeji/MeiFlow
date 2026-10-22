#include "MFQuickSessionDockPreferenceNotificationPolicy.h"

MFQuickSessionDockPreferenceReloadTargets
MFQuickSessionDockPreferenceReloadTargetsForNotification(
    MFQuickSessionDockPreferenceNotification notification
) {
    switch (notification) {
        case MFQuickSessionDockPreferenceNotificationPseudonym:
            // All three keep their pin / blacklist by pseudonym (Douyin 425).
            return MFQuickSessionDockPreferenceReloadQQ |
                MFQuickSessionDockPreferenceReloadWeChat |
                MFQuickSessionDockPreferenceReloadDouyin;
        case MFQuickSessionDockPreferenceNotificationUnknown:
            return MFQuickSessionDockPreferenceReloadNone;
    }
    return MFQuickSessionDockPreferenceReloadNone;
}
