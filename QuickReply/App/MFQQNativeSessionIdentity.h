#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Native UID strings are opaque identifiers, not display-length credentials.
// Short group UIDs are valid; use the same value contract for registry keys
// and stable pseudonyms without changing their bytes or identity encoding.
static inline NSData * _Nullable MFQQValidatedNativeUIDData(
        int32_t chatType, id _Nullable peerUID, int64_t peerUIN) {
    if ((chatType != 1 && chatType != 2) || peerUIN <= 0 ||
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
