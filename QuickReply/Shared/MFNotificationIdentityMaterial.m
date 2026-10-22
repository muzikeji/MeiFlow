#import "MFNotificationIdentityMaterial.h"

#import <CommonCrypto/CommonHMAC.h>

#include <errno.h>
#include <stdint.h>
#include <string.h>
#include <sys/stat.h>

static NSUInteger const MFNotificationIdentityKeyLength = 32;
static NSUInteger const MFNotificationIdentityMagicLength = 8;
static NSUInteger const MFNotificationIdentityMaterialLength = 76;

typedef NS_ENUM(NSInteger, MFNotificationIdentityErrorCode) {
    MFNotificationIdentityErrorInvalidArgument = 1,
    MFNotificationIdentityErrorUnsafeFilesystem,
    MFNotificationIdentityErrorRead,
    MFNotificationIdentityErrorWrite,
};

// What the two platforms have always written; nothing here may change
// without migrating the extension-side readers.
static NSDictionary<NSString *, NSString *> *MFNotificationIdentityFormat(
    MFQuickReplyPlatform platform
) {
    switch (platform) {
        case MFQuickReplyPlatformQQ:
            return @{
                @"appGroup": @"group.com.tencent.QQExtension",
                @"fileName": @"meiflow-qq-notification-identity-v1.bin",
                @"magic": @"MFQQNIK1",
                @"errorDomain": @"com.xcode.meiflow.qq-notification-identity",
                @"candidatePrefix": @"qqp1",
                @"name": @"QQ"
            };
        case MFQuickReplyPlatformWeChat:
            return @{
                @"appGroup": @"group.com.tencent.xin",
                @"fileName": @"meiflow-wechat-notification-identity-v1.bin",
                @"magic": @"MFWXNIK1",
                @"errorDomain": @"com.xcode.meiflow.wechat-notification-identity",
                @"candidatePrefix": @"wxnp1",
                @"name": @"WeChat"
            };
        case MFQuickReplyPlatformDouyin:
        case MFQuickReplyPlatformUnknown:
            return nil;
    }
    return nil;
}

NSString *MFNotificationIdentityMaterialFileName(MFQuickReplyPlatform platform) {
    return MFNotificationIdentityFormat(platform)[@"fileName"];
}

NSURL *MFNotificationIdentityAppGroupDirectoryURL(MFQuickReplyPlatform platform) {
    NSString *group = MFNotificationIdentityFormat(platform)[@"appGroup"];
    return group == nil ? nil : [NSFileManager.defaultManager
        containerURLForSecurityApplicationGroupIdentifier:group];
}

@interface MFNotificationIdentityKeyMaterial ()
@property (nonatomic, copy, readwrite) NSData *key;
@property (nonatomic, copy, readwrite) NSString *keyID;
- (instancetype)initWithKey:(NSData *)key keyID:(NSString *)keyID;
@end

@implementation MFNotificationIdentityKeyMaterial

- (instancetype)initWithKey:(NSData *)key keyID:(NSString *)keyID {
    self = [super init];
    if (self != nil) {
        _key = [key copy];
        _keyID = [keyID copy];
    }
    return self;
}

@end

static void MFNotificationIdentitySetError(
    NSError **error,
    NSDictionary<NSString *, NSString *> *format,
    MFNotificationIdentityErrorCode code,
    NSString *description
) {
    if (error == NULL) {
        return;
    }
    NSString *domain = format[@"errorDomain"] ?: @"com.xcode.meiflow.notification-identity";
    *error = [NSError errorWithDomain:domain
                                 code:code
                             userInfo:@{
        NSLocalizedDescriptionKey: description ?: [NSString stringWithFormat:
            @"%@ notification identity failure", format[@"name"] ?: @"Platform"]
    }];
}

static BOOL MFNotificationIdentityLstat(NSURL *URL, struct stat *status) {
    if (![URL isFileURL] || status == NULL) {
        return NO;
    }
    memset(status, 0, sizeof(*status));
    return lstat(URL.path.fileSystemRepresentation, status) == 0;
}

static BOOL MFNotificationIdentityDirectorySafe(NSURL *URL) {
    struct stat status = {0};
    return MFNotificationIdentityLstat(URL, &status) && S_ISDIR(status.st_mode);
}

static BOOL MFNotificationIdentityMaterialFileSafe(NSURL *URL, BOOL allowMissing) {
    struct stat status = {0};
    errno = 0;
    if (!MFNotificationIdentityLstat(URL, &status)) {
        return allowMissing && errno == ENOENT;
    }
    return S_ISREG(status.st_mode) &&
        (status.st_mode & 0777) == 0600 &&
        status.st_size == (off_t)MFNotificationIdentityMaterialLength;
}

static BOOL MFNotificationIdentityValuesValid(NSData *key, NSString *keyID) {
    return [key isKindOfClass:NSData.class] &&
        key.length == MFNotificationIdentityKeyLength &&
        [keyID isKindOfClass:NSString.class] && keyID.length == 36 &&
        [[NSUUID alloc] initWithUUIDString:keyID] != nil;
}

static NSData *MFNotificationIdentityMagic(NSDictionary<NSString *, NSString *> *format) {
    NSData *magic = [format[@"magic"] dataUsingEncoding:NSASCIIStringEncoding];
    return magic.length == MFNotificationIdentityMagicLength ? magic : nil;
}

static NSData *MFNotificationIdentityEncodedMaterial(
    NSDictionary<NSString *, NSString *> *format,
    NSData *key,
    NSString *keyID
) {
    NSData *magic = MFNotificationIdentityMagic(format);
    NSData *keyIDData = [keyID isKindOfClass:NSString.class] ?
        [keyID dataUsingEncoding:NSUTF8StringEncoding] : nil;
    if (magic == nil || !MFNotificationIdentityValuesValid(key, keyID) ||
        keyIDData.length != 36) {
        return nil;
    }
    NSMutableData *encoded = [magic mutableCopy];
    [encoded appendData:key];
    [encoded appendData:keyIDData];
    return encoded.length == MFNotificationIdentityMaterialLength ? [encoded copy] : nil;
}

static MFNotificationIdentityKeyMaterial *MFNotificationIdentityDecodeMaterial(
    NSDictionary<NSString *, NSString *> *format,
    NSData *encoded
) {
    NSData *magic = MFNotificationIdentityMagic(format);
    if (magic == nil || ![encoded isKindOfClass:NSData.class] ||
        encoded.length != MFNotificationIdentityMaterialLength ||
        memcmp(encoded.bytes, magic.bytes, MFNotificationIdentityMagicLength) != 0) {
        return nil;
    }
    NSData *key = [encoded subdataWithRange:NSMakeRange(
        MFNotificationIdentityMagicLength, MFNotificationIdentityKeyLength)];
    NSData *keyIDData = [encoded subdataWithRange:NSMakeRange(40, 36)];
    NSString *keyID = [[NSString alloc] initWithData:keyIDData encoding:NSUTF8StringEncoding];
    if (!MFNotificationIdentityValuesValid(key, keyID)) {
        return nil;
    }
    return [[MFNotificationIdentityKeyMaterial alloc] initWithKey:key keyID:keyID];
}

MFNotificationIdentityKeyMaterial *MFLoadNotificationIdentityMaterialReadOnly(
    MFQuickReplyPlatform platform,
    NSURL *directoryURL,
    NSError **error
) {
    if (error != NULL) {
        *error = nil;
    }
    NSDictionary<NSString *, NSString *> *format = MFNotificationIdentityFormat(platform);
    if (format == nil) {
        MFNotificationIdentitySetError(error, format,
            MFNotificationIdentityErrorInvalidArgument, @"platform has no notification identity");
        return nil;
    }
    if (!MFNotificationIdentityDirectorySafe(directoryURL)) {
        MFNotificationIdentitySetError(error, format,
            MFNotificationIdentityErrorUnsafeFilesystem, @"shared directory contract failed");
        return nil;
    }
    NSURL *materialURL = [directoryURL URLByAppendingPathComponent:format[@"fileName"]];
    if (!MFNotificationIdentityMaterialFileSafe(materialURL, NO)) {
        MFNotificationIdentitySetError(error, format,
            MFNotificationIdentityErrorRead, @"shared material file contract failed");
        return nil;
    }
    NSData *encoded = [NSData dataWithContentsOfURL:materialURL options:0 error:error];
    MFNotificationIdentityKeyMaterial *material =
        MFNotificationIdentityDecodeMaterial(format, encoded);
    if (material == nil && (error == NULL || *error == nil)) {
        MFNotificationIdentitySetError(error, format,
            MFNotificationIdentityErrorRead, @"shared material contents are invalid");
    }
    return material;
}

BOOL MFMirrorNotificationIdentityMaterial(
    MFQuickReplyPlatform platform,
    NSData *key,
    NSString *keyID,
    NSURL *directoryURL,
    NSError **error
) {
    if (error != NULL) {
        *error = nil;
    }
    NSDictionary<NSString *, NSString *> *format = MFNotificationIdentityFormat(platform);
    NSData *encoded = format == nil ? nil :
        MFNotificationIdentityEncodedMaterial(format, key, keyID);
    if (encoded == nil || !MFNotificationIdentityDirectorySafe(directoryURL)) {
        MFNotificationIdentitySetError(error, format,
            MFNotificationIdentityErrorInvalidArgument, @"mirror arguments are invalid");
        return NO;
    }
    NSURL *materialURL = [directoryURL URLByAppendingPathComponent:format[@"fileName"]];
    if (!MFNotificationIdentityMaterialFileSafe(materialURL, YES)) {
        MFNotificationIdentitySetError(error, format,
            MFNotificationIdentityErrorUnsafeFilesystem, @"existing shared material path is unsafe");
        return NO;
    }
    if (MFNotificationIdentityMaterialFileSafe(materialURL, NO) &&
        [[NSData dataWithContentsOfURL:materialURL options:0 error:nil] isEqualToData:encoded]) {
        return YES;
    }

    NSError *writeError = nil;
    BOOL written = [encoded writeToURL:materialURL
                               options:(NSDataWritingAtomic |
                   NSDataWritingFileProtectionCompleteUntilFirstUserAuthentication)
                                 error:&writeError];
    if (!written || writeError != nil) {
        if (error != NULL) {
            *error = writeError;
        }
        if (error == NULL || *error == nil) {
            MFNotificationIdentitySetError(error, format,
                MFNotificationIdentityErrorWrite, @"shared material write failed");
        }
        return NO;
    }
    NSError *attributeError = nil;
    BOOL modeSet = [NSFileManager.defaultManager
        setAttributes:@{NSFilePosixPermissions: @0600}
         ofItemAtPath:materialURL.path
                error:&attributeError];
    if (!modeSet || attributeError != nil ||
        !MFNotificationIdentityMaterialFileSafe(materialURL, NO) ||
        ![[NSData dataWithContentsOfURL:materialURL] isEqualToData:encoded]) {
        if (error != NULL) {
            *error = attributeError;
        }
        if (error == NULL || *error == nil) {
            MFNotificationIdentitySetError(error, format,
                MFNotificationIdentityErrorWrite, @"shared material validation failed");
        }
        return NO;
    }
    return YES;
}

NSString *MFNotificationPseudonymCandidateString(
    MFQuickReplyPlatform platform,
    NSString *keyID,
    NSData *pseudonym
) {
    NSString *prefix = MFNotificationIdentityFormat(platform)[@"candidatePrefix"];
    NSUUID *UUID = [keyID isKindOfClass:NSString.class] ?
        [[NSUUID alloc] initWithUUIDString:keyID] : nil;
    if (prefix == nil || UUID == nil || ![pseudonym isKindOfClass:NSData.class] ||
        pseudonym.length != CC_SHA256_DIGEST_LENGTH) {
        return nil;
    }
    NSString *encoded = [pseudonym base64EncodedStringWithOptions:0];
    return encoded.length > 0 ?
        [NSString stringWithFormat:@"%@:%@:%@", prefix, UUID.UUIDString, encoded] : nil;
}

static void MFNotificationIdentityAppendUInt16(NSMutableData *data, uint16_t value) {
    uint8_t bytes[2] = {(uint8_t)(value >> 8), (uint8_t)value};
    [data appendBytes:bytes length:sizeof(bytes)];
}

static void MFNotificationIdentityAppendUInt32(NSMutableData *data, uint32_t value) {
    uint8_t bytes[4] = {
        (uint8_t)(value >> 24), (uint8_t)(value >> 16),
        (uint8_t)(value >> 8), (uint8_t)value
    };
    [data appendBytes:bytes length:sizeof(bytes)];
}

static void MFNotificationIdentityAppendUInt64(NSMutableData *data, uint64_t value) {
    uint8_t bytes[8] = {0};
    for (NSUInteger index = 0; index < sizeof(bytes); index += 1) {
        bytes[index] = (uint8_t)(value >> (56 - index * 8));
    }
    [data appendBytes:bytes length:sizeof(bytes)];
}

// magic (8) + version 1 + one field (id 1, length, value), HMAC-SHA256.
static NSData *MFNotificationIdentityFieldHMAC(NSData *key, const char magic[8],
                                               NSData *fieldValue) {
    NSMutableData *message = [NSMutableData dataWithBytes:magic length:8];
    MFNotificationIdentityAppendUInt16(message, 1);
    MFNotificationIdentityAppendUInt16(message, 1);
    MFNotificationIdentityAppendUInt32(message, (uint32_t)fieldValue.length);
    [message appendData:fieldValue];
    uint8_t digest[CC_SHA256_DIGEST_LENGTH] = {0};
    CCHmac(kCCHmacAlgSHA256, key.bytes, key.length,
           message.bytes, message.length, digest);
    return [NSData dataWithBytes:digest length:sizeof(digest)];
}

NSData *MFQQNotificationPeerUINPseudonym(NSData *key, uint64_t peerUIN) {
    if (![key isKindOfClass:NSData.class] ||
        key.length != MFNotificationIdentityKeyLength || peerUIN == 0) {
        return nil;
    }
    NSMutableData *value = [NSMutableData data];
    MFNotificationIdentityAppendUInt64(value, peerUIN);
    return MFNotificationIdentityFieldHMAC(key, "MFQQNPU1", value);
}

NSData *MFWeChatNotificationUsernamePseudonym(NSData *key, NSString *internalUsername) {
    NSData *usernameData = [internalUsername isKindOfClass:NSString.class] ?
        [internalUsername dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:NO] : nil;
    if (![key isKindOfClass:NSData.class] ||
        key.length != MFNotificationIdentityKeyLength ||
        ![internalUsername isKindOfClass:NSString.class] ||
        internalUsername.length == 0 || internalUsername.length > 256 ||
        usernameData.length == 0 || usernameData.length > 512 ||
        [internalUsername rangeOfCharacterFromSet:
            NSCharacterSet.controlCharacterSet].location != NSNotFound) {
        return nil;
    }
    return MFNotificationIdentityFieldHMAC(key, "MFWXNPU1", usernameData);
}
