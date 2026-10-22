#import "MFDouyinSessionIdentity.h"

#import <CommonCrypto/CommonHMAC.h>

static NSUInteger const MFDouyinThreadLength = 22;
static NSUInteger const MFDouyinShortIDLength = 19;

static BOOL MFDouyinIdentityComponentValid(NSString *value) {
    return [value isKindOfClass:NSString.class] && value.length > 0 && value.length <= 128 &&
        [value rangeOfString:@"|"].location == NSNotFound &&
        [value rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location == NSNotFound;
}

static void MFDouyinAppendField(NSMutableData *message, uint16_t tag, NSString *value) {
    NSData *bytes = [value dataUsingEncoding:NSUTF8StringEncoding];
    uint8_t header[6] = {
        (uint8_t)(tag >> 8), (uint8_t)tag,
        (uint8_t)(bytes.length >> 24), (uint8_t)(bytes.length >> 16),
        (uint8_t)(bytes.length >> 8), (uint8_t)bytes.length,
    };
    [message appendBytes:header length:sizeof(header)];
    [message appendData:bytes];
}

NSData *MFDouyinStableSessionPseudonym(NSData *key, NSString *conversationID, NSString *shortID) {
    if (key.length != 32 || !MFDouyinIdentityComponentValid(conversationID) ||
        !MFDouyinIdentityComponentValid(shortID)) {
        return nil;
    }
    static const uint8_t magic[8] = {'M', 'F', 'D', 'Y', 'S', 'S', 'P', '1'};
    NSMutableData *message = [NSMutableData dataWithBytes:magic length:sizeof(magic)];
    MFDouyinAppendField(message, 1, conversationID);
    MFDouyinAppendField(message, 2, shortID);
    unsigned char digest[CC_SHA256_DIGEST_LENGTH] = {0};
    CCHmac(kCCHmacAlgSHA256, key.bytes, key.length, message.bytes, message.length, digest);
    return [NSData dataWithBytes:digest length:sizeof(digest)];
}

NSArray<NSString *> *MFDouyinNotificationIdentityCandidates(NSString *conversationID, NSString *shortID) {
    if (!MFDouyinIdentityComponentValid(conversationID) || !MFDouyinIdentityComponentValid(shortID)) {
        return @[];
    }
    NSMutableArray<NSString *> *candidates = [NSMutableArray array];
    if (shortID.length == MFDouyinShortIDLength) [candidates addObject:shortID];
    [candidates addObject:[NSString stringWithFormat:@"douyin|%@|%@", conversationID, shortID]];
    return [candidates copy];
}

NSArray<NSString *> *MFDouyinNotificationThreadCandidates(NSString *threadIdentifier) {
    if (![threadIdentifier isKindOfClass:NSString.class] || threadIdentifier.length == 0 ||
        threadIdentifier.length > 512) {
        return @[];
    }
    NSMutableOrderedSet<NSString *> *candidates =
        [NSMutableOrderedSet orderedSetWithObject:threadIdentifier];
    if (threadIdentifier.length == MFDouyinThreadLength) {
        for (NSUInteger start = 0; start + MFDouyinShortIDLength <= MFDouyinThreadLength; start += 1) {
            [candidates addObject:[threadIdentifier substringWithRange:
                NSMakeRange(start, MFDouyinShortIDLength)]];
        }
    }
    return candidates.array;
}
