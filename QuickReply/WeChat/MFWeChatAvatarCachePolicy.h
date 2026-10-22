#ifndef MFWeChatAvatarCachePolicy_h
#define MFWeChatAvatarCachePolicy_h

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef struct {
    bool entryPresent;
    bool cachedSourceAlive;
    uintptr_t cachedImageIdentity;
    uintptr_t currentImageIdentity;
    uintptr_t cachedCGImageIdentity;
    uintptr_t currentCGImageIdentity;
    size_t cachedAvatarByteCount;
    size_t maximumAvatarByteCount;
} MFWeChatAvatarCacheReuseInput;

typedef enum {
    MFWeChatAvatarCacheDecisionUnknown = 0,
    MFWeChatAvatarCacheDecisionMissNoEntry,
    MFWeChatAvatarCacheDecisionMissSourceReleased,
    MFWeChatAvatarCacheDecisionMissInvalidIdentity,
    MFWeChatAvatarCacheDecisionMissInvalidData,
    MFWeChatAvatarCacheDecisionMissCGImageChanged,
    MFWeChatAvatarCacheDecisionHitExactImage,
    MFWeChatAvatarCacheDecisionHitSharedCGImage,
} MFWeChatAvatarCacheDecision;

MFWeChatAvatarCacheDecision MFWeChatAvatarCacheDecisionMake(
    MFWeChatAvatarCacheReuseInput input
);

bool MFWeChatAvatarCacheCanReuse(
    MFWeChatAvatarCacheReuseInput input
);

#endif
