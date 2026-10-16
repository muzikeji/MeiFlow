#import "MFQQStableSessionPseudonym.h"
#import "MFQQNativeSessionIdentity.h"

#import <CommonCrypto/CommonDigest.h>
#import <CommonCrypto/CommonHMAC.h>

#include <stdint.h>

static NSUInteger const MFQQPseudonymKeyLength = 32;

static void MFQQPseudonymAppendUInt16(NSMutableData *data, uint16_t value) {
    uint8_t bytes[2] = {
        (uint8_t)(value >> 8),
        (uint8_t)value,
    };
    [data appendBytes:bytes length:sizeof(bytes)];
}

static void MFQQPseudonymAppendUInt32(NSMutableData *data, uint32_t value) {
    uint8_t bytes[4] = {
        (uint8_t)(value >> 24),
        (uint8_t)(value >> 16),
        (uint8_t)(value >> 8),
        (uint8_t)value,
    };
    [data appendBytes:bytes length:sizeof(bytes)];
}

static void MFQQPseudonymAppendUInt64(NSMutableData *data, uint64_t value) {
    uint8_t bytes[8] = {0};
    for (NSUInteger index = 0; index < sizeof(bytes); index += 1) {
        bytes[index] = (uint8_t)(value >> (56 - index * 8));
    }
    [data appendBytes:bytes length:sizeof(bytes)];
}

NSData *MFQQStableSessionPseudonym(NSData *key,
                                   int32_t chatType,
                                   NSString *peerUID,
                                   int64_t peerUIN) {
    NSData *peerUIDData = MFQQValidatedNativeUIDData(chatType, peerUID, peerUIN);
    if (key.length != MFQQPseudonymKeyLength || peerUIDData == nil) {
        return nil;
    }
    static const uint8_t magic[8] = {
        'M', 'F', 'Q', 'Q', 'S', 'S', 'P', '1'
    };
    NSMutableData *message = [NSMutableData dataWithBytes:magic
                                                   length:sizeof(magic)];
    MFQQPseudonymAppendUInt16(message, 1);
    MFQQPseudonymAppendUInt16(message, 3);
    MFQQPseudonymAppendUInt16(message, 1);
    MFQQPseudonymAppendUInt32(message, 4);
    MFQQPseudonymAppendUInt32(message, (uint32_t)chatType);
    MFQQPseudonymAppendUInt16(message, 2);
    MFQQPseudonymAppendUInt32(message, (uint32_t)peerUIDData.length);
    [message appendData:peerUIDData];
    MFQQPseudonymAppendUInt16(message, 3);
    MFQQPseudonymAppendUInt32(message, 8);
    MFQQPseudonymAppendUInt64(message, (uint64_t)peerUIN);

    unsigned char digest[CC_SHA256_DIGEST_LENGTH] = {0};
    CCHmac(kCCHmacAlgSHA256,
           key.bytes, key.length,
           message.bytes, message.length,
           digest);
    return [NSData dataWithBytes:digest length:sizeof(digest)];
}
