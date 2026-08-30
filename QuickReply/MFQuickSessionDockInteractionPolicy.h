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
