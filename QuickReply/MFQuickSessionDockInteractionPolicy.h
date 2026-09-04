#import <Foundation/Foundation.h>

typedef struct {
    BOOL activationEnabled;
    BOOL preferenceActionsEnabled;
} MFQuickSessionDockInteractionDecision;

FOUNDATION_EXPORT MFQuickSessionDockInteractionDecision
MFQuickSessionDockInteractionDecisionMake(
    BOOL globalInteractionEnabled,
    BOOL requestPending,
    BOOL activationAvailable,
    BOOL preferenceActionsAvailable
);

FOUNDATION_EXPORT BOOL MFQuickSessionDockUsesPlatformActivationTransport(
    BOOL liveDisplayChannel,
    BOOL legacyWeChatBundle
);

FOUNDATION_EXPORT BOOL
MFQuickSessionDockShouldApplyConfirmedPendingSelection(
    BOOL liveDisplayChannel,
    BOOL hasCompletedObservationSnapshot,
    NSString * _Nullable pendingHandle,
    NSString * _Nullable remoteSelectedHandle
);

FOUNDATION_EXPORT NSString * _Nullable MFQuickSessionDockNextPinnedHandle(
    NSString * _Nullable currentPinnedHandle,
    NSString * _Nonnull requestedHandle
);

FOUNDATION_EXPORT NSString * _Nullable
MFQuickSessionDockSelectionAfterCompletion(
    BOOL liveDisplayChannel,
    BOOL acknowledged,
    BOOL success,
    NSString * _Nullable targetHandle,
    NSString * _Nullable latestRemoteHandle,
    BOOL remoteSelectionObservedWhilePending
);
