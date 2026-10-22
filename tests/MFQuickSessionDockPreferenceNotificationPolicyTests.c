#include "QuickReply/SpringBoard/MFQuickSessionDockPreferenceNotificationPolicy.h"

#include <assert.h>
#include <stdio.h>

int main(void) {
    /* 1 was the per-handle Douyin notification, retired in 429. */
    assert(MFQuickSessionDockPreferenceReloadTargetsForNotification(
               (MFQuickSessionDockPreferenceNotification)1) ==
           MFQuickSessionDockPreferenceReloadNone);
    assert(MFQuickSessionDockPreferenceReloadTargetsForNotification(
               MFQuickSessionDockPreferenceNotificationPseudonym) ==
           (MFQuickSessionDockPreferenceReloadQQ |
            MFQuickSessionDockPreferenceReloadWeChat |
            MFQuickSessionDockPreferenceReloadDouyin));
    assert(MFQuickSessionDockPreferenceReloadTargetsForNotification(
               MFQuickSessionDockPreferenceNotificationUnknown) ==
           MFQuickSessionDockPreferenceReloadNone);
    puts("MFQuickSessionDockPreferenceNotificationPolicy tests passed");
    return 0;
}
