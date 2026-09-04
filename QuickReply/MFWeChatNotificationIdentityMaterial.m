#import "MFWeChatNotificationIdentityMaterial.h"

#import <CommonCrypto/CommonHMAC.h>

#include <errno.h>
#include <stdint.h>
#include <string.h>
#include <sys/stat.h>

NSString * const MFWeChatNotificationIdentityMaterialFileName =
    @"meiflow-wechat-notification-identity-v1.bin";

NSURL *MFWeChatNotificationIdentityAppGroupDirectoryURL(void) {
    return [NSFileManager.defaultManager
        containerURLForSecurityApplicationGroupIdentifier:
            @"group.com.tencent.xin"];
}

static NSUInteger const MFWeChatNotificationIdentityKeyLength = 32;
static NSUInteger const MFWeChatNotificationIdentityMaterialLength = 76;
static const uint8_t MFWeChatNotificationIdentityMaterialMagic[8] = {
    'M', 'F', 'W', 'X', 'N', 'I', 'K', '1'
};
static NSErrorDomain const MFWeChatNotificationIdentityErrorDomain =
    @"com.xcode.meiflow.wechat-notification-identity";

typedef NS_ENUM(NSInteger, MFWeChatNotificationIdentityErrorCode) {
    MFWeChatNotificationIdentityErrorInvalidArgument = 1,
    MFWeChatNotificationIdentityErrorUnsafeFilesystem,
    MFWeChatNotificationIdentityErrorRead,
    MFWeChatNotificationIdentityErrorWrite,
};

@interface MFWeChatNotificationIdentityKeyMaterial ()
@property (nonatomic, copy, readwrite) NSData *key;
@property (nonatomic, copy, readwrite) NSString *keyID;
- (instancetype)initWithKey:(NSData *)key keyID:(NSString *)keyID;
@end

@implementation MFWeChatNotificationIdentityKeyMaterial

- (instancetype)initWithKey:(NSData *)key keyID:(NSString *)keyID {
    self = [super init];
    if (self != nil) {
        _key = [key copy];
        _keyID = [keyID copy];
    }
    return self;
}

@end

static void MFWeChatNotificationIdentitySetError(
    NSError **error,
    MFWeChatNotificationIdentityErrorCode code,
    NSString *description
) {
    if (error != NULL) {
        *error = [NSError errorWithDomain:
            MFWeChatNotificationIdentityErrorDomain
                                     code:code
                                 userInfo:@{
            NSLocalizedDescriptionKey:
                description ?: @"WeChat notification identity failure"
        }];
    }
}

static BOOL MFWeChatNotificationIdentityLstat(
    NSURL *URL,
    struct stat *status
) {
    if (![URL isFileURL] || status == NULL) {
        return NO;
    }
    memset(status, 0, sizeof(*status));
    return lstat(URL.path.fileSystemRepresentation, status) == 0;
}

static BOOL MFWeChatNotificationIdentityDirectorySafe(NSURL *URL) {
    struct stat status = {0};
    return MFWeChatNotificationIdentityLstat(URL, &status) &&
        S_ISDIR(status.st_mode);
}

static BOOL MFWeChatNotificationIdentityMaterialFileSafe(
    NSURL *URL,
    BOOL allowMissing
) {
    struct stat status = {0};
    errno = 0;
    if (!MFWeChatNotificationIdentityLstat(URL, &status)) {
        return allowMissing && errno == ENOENT;
    }
    return S_ISREG(status.st_mode) &&
        (status.st_mode & 0777) == 0600 &&
        status.st_size ==
            (off_t)MFWeChatNotificationIdentityMaterialLength;
}

static BOOL MFWeChatNotificationIdentityValuesValid(
    NSData *key,
    NSString *keyID
) {
    return [key isKindOfClass:NSData.class] &&
        key.length == MFWeChatNotificationIdentityKeyLength &&
        [keyID isKindOfClass:NSString.class] && keyID.length == 36 &&
        [[NSUUID alloc] initWithUUIDString:keyID] != nil;
}

static NSData *MFWeChatNotificationIdentityEncodedMaterial(
    NSData *key,
    NSString *keyID
) {
    if (!MFWeChatNotificationIdentityValuesValid(key, keyID)) {
        return nil;
    }
    NSData *keyIDData = [keyID dataUsingEncoding:NSUTF8StringEncoding];
    if (keyIDData.length != 36) {
        return nil;
    }
    NSMutableData *encoded = [NSMutableData
        dataWithBytes:MFWeChatNotificationIdentityMaterialMagic
               length:sizeof(MFWeChatNotificationIdentityMaterialMagic)];
    [encoded appendData:key];
    [encoded appendData:keyIDData];
    return encoded.length == MFWeChatNotificationIdentityMaterialLength ?
        [encoded copy] : nil;
}

static MFWeChatNotificationIdentityKeyMaterial *
MFWeChatNotificationIdentityDecodeMaterial(NSData *encoded) {
    if (![encoded isKindOfClass:NSData.class] ||
        encoded.length != MFWeChatNotificationIdentityMaterialLength ||
        memcmp(encoded.bytes,
               MFWeChatNotificationIdentityMaterialMagic,
               sizeof(MFWeChatNotificationIdentityMaterialMagic)) != 0) {
        return nil;
    }
    NSData *key = [encoded subdataWithRange:NSMakeRange(
        sizeof(MFWeChatNotificationIdentityMaterialMagic),
        MFWeChatNotificationIdentityKeyLength)];
    NSData *keyIDData = [encoded subdataWithRange:NSMakeRange(40, 36)];
    NSString *keyID = [[NSString alloc]
        initWithData:keyIDData encoding:NSUTF8StringEncoding];
    if (!MFWeChatNotificationIdentityValuesValid(key, keyID)) {
        return nil;
    }
    return [[MFWeChatNotificationIdentityKeyMaterial alloc]
        initWithKey:key keyID:keyID];
}

MFWeChatNotificationIdentityKeyMaterial *
MFWeChatLoadNotificationIdentityMaterialReadOnly(
    NSURL *directoryURL,
    NSError **error
) {
    if (error != NULL) {
        *error = nil;
    }
    if (!MFWeChatNotificationIdentityDirectorySafe(directoryURL)) {
        MFWeChatNotificationIdentitySetError(
            error, MFWeChatNotificationIdentityErrorUnsafeFilesystem,
            @"shared directory contract failed");
        return nil;
    }
    NSURL *materialURL = [directoryURL URLByAppendingPathComponent:
        MFWeChatNotificationIdentityMaterialFileName];
    if (!MFWeChatNotificationIdentityMaterialFileSafe(materialURL, NO)) {
        MFWeChatNotificationIdentitySetError(
            error, MFWeChatNotificationIdentityErrorRead,
            @"shared material file contract failed");
        return nil;
    }
    NSData *encoded = [NSData dataWithContentsOfURL:materialURL
                                            options:0 error:error];
    MFWeChatNotificationIdentityKeyMaterial *material =
        MFWeChatNotificationIdentityDecodeMaterial(encoded);
    if (material == nil && (error == NULL || *error == nil)) {
        MFWeChatNotificationIdentitySetError(
            error, MFWeChatNotificationIdentityErrorRead,
            @"shared material contents are invalid");
    }
    return material;
}

BOOL MFWeChatMirrorNotificationIdentityMaterial(
    NSData *key,
    NSString *keyID,
    NSURL *directoryURL,
    NSError **error
) {
    if (error != NULL) {
        *error = nil;
    }
    NSData *encoded = MFWeChatNotificationIdentityEncodedMaterial(
        key, keyID);
    if (encoded == nil ||
        !MFWeChatNotificationIdentityDirectorySafe(directoryURL)) {
        MFWeChatNotificationIdentitySetError(
            error, MFWeChatNotificationIdentityErrorInvalidArgument,
            @"mirror arguments are invalid");
        return NO;
    }
    NSURL *materialURL = [directoryURL URLByAppendingPathComponent:
        MFWeChatNotificationIdentityMaterialFileName];
    if (!MFWeChatNotificationIdentityMaterialFileSafe(materialURL, YES)) {
        MFWeChatNotificationIdentitySetError(
            error, MFWeChatNotificationIdentityErrorUnsafeFilesystem,
            @"existing shared material path is unsafe");
        return NO;
    }
    if (MFWeChatNotificationIdentityMaterialFileSafe(materialURL, NO)) {
        NSData *existing = [NSData dataWithContentsOfURL:materialURL];
        if ([existing isEqualToData:encoded]) {
            return YES;
        }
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
            MFWeChatNotificationIdentitySetError(
                error, MFWeChatNotificationIdentityErrorWrite,
                @"shared material write failed");
        }
        return NO;
    }
    NSError *attributeError = nil;
    BOOL modeSet = [NSFileManager.defaultManager
        setAttributes:@{NSFilePosixPermissions: @0600}
         ofItemAtPath:materialURL.path error:&attributeError];
    if (!modeSet || attributeError != nil ||
        !MFWeChatNotificationIdentityMaterialFileSafe(materialURL, NO) ||
        ![[NSData dataWithContentsOfURL:materialURL]
            isEqualToData:encoded]) {
        if (error != NULL) {
            *error = attributeError;
        }
        if (error == NULL || *error == nil) {
            MFWeChatNotificationIdentitySetError(
                error, MFWeChatNotificationIdentityErrorWrite,
                @"shared material validation failed");
        }
        return NO;
    }
    return YES;
}

static void MFWeChatNotificationIdentityAppendUInt16(
    NSMutableData *data,
    uint16_t value
) {
    uint8_t bytes[2] = {
        (uint8_t)(value >> 8), (uint8_t)value
    };
    [data appendBytes:bytes length:sizeof(bytes)];
}

static void MFWeChatNotificationIdentityAppendUInt32(
    NSMutableData *data,
    uint32_t value
) {
    uint8_t bytes[4] = {
        (uint8_t)(value >> 24), (uint8_t)(value >> 16),
        (uint8_t)(value >> 8), (uint8_t)value
    };
    [data appendBytes:bytes length:sizeof(bytes)];
}

NSData *MFWeChatNotificationUsernamePseudonym(
    NSData *key,
    NSString *internalUsername
) {
    NSData *usernameData = [internalUsername
        dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:NO];
    if (![key isKindOfClass:NSData.class] ||
        key.length != MFWeChatNotificationIdentityKeyLength ||
        ![internalUsername isKindOfClass:NSString.class] ||
        internalUsername.length == 0 || internalUsername.length > 256 ||
        usernameData.length == 0 || usernameData.length > 512 ||
        [internalUsername rangeOfCharacterFromSet:
            NSCharacterSet.controlCharacterSet].location != NSNotFound) {
        return nil;
    }
    static const uint8_t magic[8] = {
        'M', 'F', 'W', 'X', 'N', 'P', 'U', '1'
    };
    NSMutableData *message = [NSMutableData
        dataWithBytes:magic length:sizeof(magic)];
    MFWeChatNotificationIdentityAppendUInt16(message, 1);
    MFWeChatNotificationIdentityAppendUInt16(message, 1);
    MFWeChatNotificationIdentityAppendUInt32(
        message, (uint32_t)usernameData.length);
    [message appendData:usernameData];
    uint8_t digest[CC_SHA256_DIGEST_LENGTH] = {0};
    CCHmac(kCCHmacAlgSHA256, key.bytes, key.length,
           message.bytes, message.length, digest);
    return [NSData dataWithBytes:digest length:sizeof(digest)];
}

NSString *MFWeChatNotificationPseudonymCandidateString(
    NSString *keyID,
    NSData *pseudonym
) {
    NSUUID *UUID = [keyID isKindOfClass:NSString.class] ?
        [[NSUUID alloc] initWithUUIDString:keyID] : nil;
    if (UUID == nil || ![pseudonym isKindOfClass:NSData.class] ||
        pseudonym.length != CC_SHA256_DIGEST_LENGTH) {
        return nil;
    }
    NSString *encoded = [pseudonym base64EncodedStringWithOptions:0];
    return encoded.length > 0 ? [NSString stringWithFormat:
        @"wxnp1:%@:%@", UUID.UUIDString, encoded] : nil;
}
