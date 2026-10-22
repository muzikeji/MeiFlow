#ifndef MFQQInventoryRefreshPolicy_h
#define MFQQInventoryRefreshPolicy_h

#include <stdbool.h>

typedef enum {
    MFQQInventoryEventUnknown = 0,
    MFQQInventoryEventRecentContactsChanged,
    MFQQInventoryEventNaturalAvatarBind,
    MFQQInventoryEventNaturalAvatarLoad,
    MFQQInventoryEventProductionAvatarLoad,
} MFQQInventoryEvent;

typedef struct {
    bool observeAvatarProvider;
    bool scheduleFullReplacement;
} MFQQInventoryRefreshDecision;

MFQQInventoryRefreshDecision MFQQInventoryRefreshDecisionMake(
    MFQQInventoryEvent event
);

#endif
