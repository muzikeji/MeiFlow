#include "QuickReply/App/MFQQInventoryRefreshPolicy.h"

#include <assert.h>
#include <stdio.h>

int main(void) {
    unsigned int fullReplacements = 0;
    unsigned int providerObservations = 0;
    for (unsigned int index = 0; index < 101; index += 1) {
        MFQQInventoryEvent event = index % 2 == 0 ?
            MFQQInventoryEventNaturalAvatarBind :
            MFQQInventoryEventNaturalAvatarLoad;
        MFQQInventoryRefreshDecision decision =
            MFQQInventoryRefreshDecisionMake(event);
        providerObservations += decision.observeAvatarProvider;
        fullReplacements += decision.scheduleFullReplacement;
    }
    assert(providerObservations == 101);
    assert(fullReplacements == 0);

    MFQQInventoryRefreshDecision recent =
        MFQQInventoryRefreshDecisionMake(
            MFQQInventoryEventRecentContactsChanged);
    assert(!recent.observeAvatarProvider);
    assert(recent.scheduleFullReplacement);

    MFQQInventoryRefreshDecision productionAvatar =
        MFQQInventoryRefreshDecisionMake(
            MFQQInventoryEventProductionAvatarLoad);
    assert(!productionAvatar.observeAvatarProvider);
    assert(!productionAvatar.scheduleFullReplacement);

    MFQQInventoryRefreshDecision unknown =
        MFQQInventoryRefreshDecisionMake(MFQQInventoryEventUnknown);
    assert(!unknown.observeAvatarProvider);
    assert(!unknown.scheduleFullReplacement);

    puts("MFQQInventoryRefreshPolicy tests passed");
    return 0;
}
