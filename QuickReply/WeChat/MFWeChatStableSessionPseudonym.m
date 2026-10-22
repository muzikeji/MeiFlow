#import "MFWeChatStableSessionPseudonym.h"

#import <CommonCrypto/CommonDigest.h>
#import <CommonCrypto/CommonHMAC.h>

static NSUInteger const MFWeChatPseudonymKeyLength = 32;

static void MFWeChatPseudonymAppendUInt16(NSMutableData *data,
                                           uint16_t value) {
    uint8_t bytes[2] = {(uint8_t)(value >> 8), (uint8_t)value};
    [data appendBytes:bytes length:sizeof(bytes)];
}

static void MFWeChatPseudonymAppendUInt32(NSMutableData *data,
                                           uint32_t value) {
    uint8_t bytes[4] = {
        (uint8_t)(value >> 24), (uint8_t)(value >> 16),
        (uint8_t)(value >> 8), (uint8_t)value
    };
    [data appendBytes:bytes length:sizeof(bytes)];
}

NSData *MFWeChatStableSessionPseudonym(NSData *key,
                                       NSString *internalUsername) {
    NSData *usernameData = [internalUsername
        dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:NO];
    if (key.length != MFWeChatPseudonymKeyLength ||
        ![internalUsername isKindOfClass:NSString.class] ||
        internalUsername.length == 0 || internalUsername.length > 256 ||
        usernameData.length == 0 || usernameData.length > 512 ||
        [internalUsername rangeOfCharacterFromSet:
            NSCharacterSet.controlCharacterSet].location != NSNotFound) {
        return nil;
    }
    static const uint8_t magic[8] = {
        'M', 'F', 'W', 'X', 'S', 'S', 'P', '1'
    };
    NSMutableData *message = [NSMutableData dataWithBytes:magic
                                                   length:sizeof(magic)];
    MFWeChatPseudonymAppendUInt16(message, 1);
    MFWeChatPseudonymAppendUInt16(message, 1);
    MFWeChatPseudonymAppendUInt32(message, (uint32_t)usernameData.length);
    [message appendData:usernameData];
    uint8_t digest[CC_SHA256_DIGEST_LENGTH] = {0};
    CCHmac(kCCHmacAlgSHA256, key.bytes, key.length,
           message.bytes, message.length, digest);
    return [NSData dataWithBytes:digest length:sizeof(digest)];
}
