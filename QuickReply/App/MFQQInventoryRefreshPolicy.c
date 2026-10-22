#include "MFQQInventoryRefreshPolicy.h"

MFQQInventoryRefreshDecision MFQQInventoryRefreshDecisionMake(
    MFQQInventoryEvent event
) {
    switch (event) {
        case MFQQInventoryEventRecentContactsChanged:
            return (MFQQInventoryRefreshDecision){
                .observeAvatarProvider = false,
                .scheduleFullReplacement = true,
            };
        case MFQQInventoryEventNaturalAvatarBind:
        case MFQQInventoryEventNaturalAvatarLoad:
            return (MFQQInventoryRefreshDecision){
                .observeAvatarProvider = true,
                .scheduleFullReplacement = false,
            };
        case MFQQInventoryEventProductionAvatarLoad:
        case MFQQInventoryEventUnknown:
            return (MFQQInventoryRefreshDecision){0};
    }
    return (MFQQInventoryRefreshDecision){0};
}
