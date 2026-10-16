#include "QuickReply/MFQuickSessionDockPreferenceNotificationPolicy.h"

#include <assert.h>
#include <stdio.h>

int main(void) {
    assert(MFQuickSessionDockPreferenceReloadTargetsForNotification(
               MFQuickSessionDockPreferenceNotificationLegacy) ==
           MFQuickSessionDockPreferenceReloadDouyin);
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
