#import "MFQuickSessionDockInteractionPolicy.h"

MFQuickSessionDockInteractionDecision
MFQuickSessionDockInteractionDecisionMake(
    BOOL globalInteractionEnabled,
    BOOL requestPending,
    BOOL activationAvailable,
    BOOL preferenceActionsAvailable
) {
    BOOL idle = globalInteractionEnabled && !requestPending;
    return (MFQuickSessionDockInteractionDecision){
        .activationEnabled = idle && activationAvailable,
        .preferenceActionsEnabled = idle && preferenceActionsAvailable,
    };
}

BOOL MFQuickSessionDockUsesPlatformActivationTransport(
    BOOL liveDisplayChannel,
    BOOL legacyWeChatBundle
) {
    return liveDisplayChannel || !legacyWeChatBundle;
}

BOOL MFQuickSessionDockShouldApplyConfirmedPendingSelection(
    BOOL liveDisplayChannel,
    BOOL hasCompletedObservationSnapshot,
    NSString *pendingHandle,
    NSString *remoteSelectedHandle
) {
    return liveDisplayChannel && hasCompletedObservationSnapshot &&
        pendingHandle.length > 0 && remoteSelectedHandle.length > 0 &&
        [pendingHandle isEqualToString:remoteSelectedHandle];
}

NSString *MFQuickSessionDockSelectionAfterCompletion(
    BOOL liveDisplayChannel,
    BOOL acknowledged,
    BOOL success,
    NSString *targetHandle,
    NSString *latestRemoteHandle,
    BOOL remoteSelectionObservedWhilePending
) {
    if (!acknowledged || !success) {
        return [latestRemoteHandle copy];
    }
    if (liveDisplayChannel && remoteSelectionObservedWhilePending) {
        return [latestRemoteHandle copy];
    }
    return [targetHandle copy];
}
