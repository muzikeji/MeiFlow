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
