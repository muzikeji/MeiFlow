#include "MFWeChatAvatarCachePolicy.h"

MFWeChatAvatarCacheDecision MFWeChatAvatarCacheDecisionMake(
    MFWeChatAvatarCacheReuseInput input
) {
    if (!input.entryPresent) {
        return MFWeChatAvatarCacheDecisionMissNoEntry;
    }
    if (!input.cachedSourceAlive) {
        return MFWeChatAvatarCacheDecisionMissSourceReleased;
    }
    if (input.cachedImageIdentity == 0 || input.currentImageIdentity == 0 ||
        input.cachedCGImageIdentity == 0 ||
        input.currentCGImageIdentity == 0) {
        return MFWeChatAvatarCacheDecisionMissInvalidIdentity;
    }
    if (input.cachedAvatarByteCount == 0 ||
        input.maximumAvatarByteCount == 0 ||
        input.cachedAvatarByteCount > input.maximumAvatarByteCount) {
        return MFWeChatAvatarCacheDecisionMissInvalidData;
    }
    if (input.cachedCGImageIdentity != input.currentCGImageIdentity) {
        return MFWeChatAvatarCacheDecisionMissCGImageChanged;
    }
    return input.cachedImageIdentity == input.currentImageIdentity ?
        MFWeChatAvatarCacheDecisionHitExactImage :
        MFWeChatAvatarCacheDecisionHitSharedCGImage;
}

bool MFWeChatAvatarCacheCanReuse(
    MFWeChatAvatarCacheReuseInput input
) {
    MFWeChatAvatarCacheDecision decision =
        MFWeChatAvatarCacheDecisionMake(input);
    return decision == MFWeChatAvatarCacheDecisionHitExactImage ||
        decision == MFWeChatAvatarCacheDecisionHitSharedCGImage;
}
