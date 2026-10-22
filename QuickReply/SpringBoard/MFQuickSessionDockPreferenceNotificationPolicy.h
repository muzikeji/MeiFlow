#ifndef MF_QUICK_SESSION_DOCK_PREFERENCE_NOTIFICATION_POLICY_H
#define MF_QUICK_SESSION_DOCK_PREFERENCE_NOTIFICATION_POLICY_H

#include <stdint.h>

typedef enum {
    MFQuickSessionDockPreferenceNotificationUnknown = 0,
    // 1 was the per-handle Douyin preference notification, retired in 429.
    MFQuickSessionDockPreferenceNotificationPseudonym = 2,
} MFQuickSessionDockPreferenceNotification;

typedef enum {
    MFQuickSessionDockPreferenceReloadNone = 0,
    MFQuickSessionDockPreferenceReloadWeChat = 1U << 0,
    MFQuickSessionDockPreferenceReloadQQ = 1U << 1,
    MFQuickSessionDockPreferenceReloadDouyin = 1U << 2,
} MFQuickSessionDockPreferenceReloadTargets;

MFQuickSessionDockPreferenceReloadTargets
MFQuickSessionDockPreferenceReloadTargetsForNotification(
    MFQuickSessionDockPreferenceNotification notification
);

#endif
