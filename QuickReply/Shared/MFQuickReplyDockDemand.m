#import "MFQuickReplyDockDemand.h"
#include <notify.h>

// "MFDD" in the high half marks a published value; bit 0 is the demand.
static const uint64_t MFQuickReplyDockDemandSignature = 0x4D46444400000000ULL;
static const uint64_t MFQuickReplyDockDemandSignatureMask = 0xFFFFFFFF00000000ULL;

static const char *MFQuickReplyDockDemandName(MFQuickReplyPlatform platform) {
    switch (platform) {
        case MFQuickReplyPlatformWeChat: return "com.xcode.meiflow.quickreply.wechat.dock-demand";
        case MFQuickReplyPlatformQQ: return "com.xcode.meiflow.quickreply.qq.dock-demand";
        case MFQuickReplyPlatformDouyin: return "com.xcode.meiflow.quickreply.douyin.dock-demand";
        case MFQuickReplyPlatformUnknown: break;
    }
    return NULL;
}

void MFQuickReplyDockDemandPublishForName(const char *name, BOOL active) {
    if (name == NULL) {
        return;
    }
    // notifyd keeps a name's state while a registration exists, so the
    // publisher holds one token per name for the life of the process.
    static NSMutableDictionary<NSString *, NSNumber *> *tokens;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ tokens = [NSMutableDictionary dictionary]; });
    int token = NOTIFY_TOKEN_INVALID;
    @synchronized (tokens) {
        NSString *key = @(name);
        NSNumber *existing = tokens[key];
        if (existing != nil) {
            token = existing.intValue;
        } else if (notify_register_check(name, &token) == NOTIFY_STATUS_OK) {
            tokens[key] = @(token);
        } else {
            return;
        }
    }
    if (notify_set_state(token, MFQuickReplyDockDemandSignature | (active ? 1ULL : 0ULL)) == NOTIFY_STATUS_OK) {
        notify_post(name);
    }
}

BOOL MFQuickReplyDockDemandStateForName(const char *name, BOOL *published) {
    if (published != NULL) {
        *published = NO;
    }
    if (name == NULL) {
        return YES;
    }
    int token = NOTIFY_TOKEN_INVALID;
    if (notify_register_check(name, &token) != NOTIFY_STATUS_OK) {
        return YES;
    }
    uint64_t state = 0;
    uint32_t status = notify_get_state(token, &state);
    notify_cancel(token);
    if (status != NOTIFY_STATUS_OK ||
        (state & MFQuickReplyDockDemandSignatureMask) != MFQuickReplyDockDemandSignature) {
        return YES;
    }
    if (published != NULL) {
        *published = YES;
    }
    return (state & 1ULL) != 0;
}

void MFQuickReplyDockDemandPublish(MFQuickReplyPlatform platform, BOOL active) {
    MFQuickReplyDockDemandPublishForName(MFQuickReplyDockDemandName(platform), active);
}

void MFQuickReplyDockDemandResetAll(void) {
    MFQuickReplyDockDemandPublish(MFQuickReplyPlatformWeChat, NO);
    MFQuickReplyDockDemandPublish(MFQuickReplyPlatformQQ, NO);
    MFQuickReplyDockDemandPublish(MFQuickReplyPlatformDouyin, NO);
}

BOOL MFQuickReplyDockDemandIsActive(MFQuickReplyPlatform platform) {
    return MFQuickReplyDockDemandStateForName(MFQuickReplyDockDemandName(platform), NULL);
}

void MFQuickReplyDockDemandObserve(MFQuickReplyPlatform platform, dispatch_block_t handler) {
    const char *name = MFQuickReplyDockDemandName(platform);
    if (name == NULL || handler == nil) {
        return;
    }
    int token = NOTIFY_TOKEN_INVALID;
    dispatch_block_t handlerCopy = [handler copy];
    notify_register_dispatch(name, &token, dispatch_get_main_queue(), ^(__unused int fired) {
        handlerCopy();
    });
}
