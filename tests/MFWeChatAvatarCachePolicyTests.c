#include "QuickReply/WeChat/MFWeChatAvatarCachePolicy.h"

#include <assert.h>
#include <stdio.h>

static MFWeChatAvatarCacheReuseInput MFValidInput(void) {
    return (MFWeChatAvatarCacheReuseInput){
        .entryPresent = true,
        .cachedSourceAlive = true,
        .cachedImageIdentity = 0x1000,
        .currentImageIdentity = 0x1000,
        .cachedCGImageIdentity = 0x2000,
        .currentCGImageIdentity = 0x2000,
        .cachedAvatarByteCount = 4096,
        .maximumAvatarByteCount = 65536,
    };
}

int main(void) {
    MFWeChatAvatarCacheReuseInput input = MFValidInput();
    assert(MFWeChatAvatarCacheCanReuse(input));
    assert(MFWeChatAvatarCacheDecisionMake(input) ==
        MFWeChatAvatarCacheDecisionHitExactImage);

    input = MFValidInput();
    input.cachedSourceAlive = false;
    assert(!MFWeChatAvatarCacheCanReuse(input));
    assert(MFWeChatAvatarCacheDecisionMake(input) ==
        MFWeChatAvatarCacheDecisionMissSourceReleased);

    input = MFValidInput();
    input.currentImageIdentity = 0x1001;
    assert(MFWeChatAvatarCacheCanReuse(input));
    assert(MFWeChatAvatarCacheDecisionMake(input) ==
        MFWeChatAvatarCacheDecisionHitSharedCGImage);

    input = MFValidInput();
    input.currentCGImageIdentity = 0x2001;
    assert(!MFWeChatAvatarCacheCanReuse(input));
    assert(MFWeChatAvatarCacheDecisionMake(input) ==
        MFWeChatAvatarCacheDecisionMissCGImageChanged);

    input = MFValidInput();
    input.cachedAvatarByteCount = 0;
    assert(!MFWeChatAvatarCacheCanReuse(input));
    assert(MFWeChatAvatarCacheDecisionMake(input) ==
        MFWeChatAvatarCacheDecisionMissInvalidData);

    input = MFValidInput();
    input.cachedAvatarByteCount = 65537;
    assert(!MFWeChatAvatarCacheCanReuse(input));
    assert(MFWeChatAvatarCacheDecisionMake(input) ==
        MFWeChatAvatarCacheDecisionMissInvalidData);

    input = MFValidInput();
    input.currentImageIdentity = 0;
    assert(!MFWeChatAvatarCacheCanReuse(input));
    assert(MFWeChatAvatarCacheDecisionMake(input) ==
        MFWeChatAvatarCacheDecisionMissInvalidIdentity);

    input = MFValidInput();
    input.currentCGImageIdentity = 0;
    assert(!MFWeChatAvatarCacheCanReuse(input));
    assert(MFWeChatAvatarCacheDecisionMake(input) ==
        MFWeChatAvatarCacheDecisionMissInvalidIdentity);

    input = MFValidInput();
    input.entryPresent = false;
    assert(!MFWeChatAvatarCacheCanReuse(input));
    assert(MFWeChatAvatarCacheDecisionMake(input) ==
        MFWeChatAvatarCacheDecisionMissNoEntry);

    puts("MFWeChatAvatarCachePolicy tests passed");
    return 0;
}
