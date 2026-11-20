#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Native UID strings are opaque identifiers, not display-length credentials.
// Short group UIDs are valid; use the same value contract for registry keys
// and stable pseudonyms without changing their bytes or identity encoding.
// "My Computer", QQ's chat with the user's own devices, is chat type 8. It is
// the one row of the message list besides one-to-one (1) and group (2) chats
// that the Dock carries. It has no account number: its list row reports 0.
static const int32_t MFQQDataLineChatType = 8;

// The chat types the Dock carries and can open.
static inline BOOL MFQQDockChatTypeIsSupported(int32_t chatType) {
    return chatType == 1 || chatType == 2 || chatType == MFQQDataLineChatType;
}

static inline NSData * _Nullable MFQQValidatedNativeUIDData(
        int32_t chatType, id _Nullable peerUID, int64_t peerUIN) {
    BOOL numbered = (chatType == 1 || chatType == 2) && peerUIN > 0;
    BOOL dataLine = chatType == MFQQDataLineChatType && peerUIN == 0;
    if ((!numbered && !dataLine) ||
        ![peerUID isKindOfClass:NSString.class]) return nil;
    NSString *uid = peerUID;
    if (uid.length == 0 || uid.length > 128 ||
        [uid rangeOfString:@"|"].location != NSNotFound ||
        [uid rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet]
            .location != NSNotFound) return nil;
    NSData *bytes = [uid dataUsingEncoding:NSUTF8StringEncoding
                    allowLossyConversion:NO];
    return bytes.length > 0 && bytes.length <= 256 ? bytes : nil;
}

NS_ASSUME_NONNULL_END
