#import "MFQQNotificationIdentityMaterial.h"

#import <CommonCrypto/CommonHMAC.h>

#include <errno.h>
#include <stdint.h>
#include <string.h>
#include <sys/stat.h>

NSString * const MFQQNotificationIdentityMaterialFileName =
    @"meiflow-qq-notification-identity-v1.bin";

NSURL *MFQQNotificationIdentityAppGroupDirectoryURL(void) {
    return [NSFileManager.defaultManager
        containerURLForSecurityApplicationGroupIdentifier:
            @"group.com.tencent.QQExtension"];
}

static NSUInteger const MFQQNotificationIdentityKeyLength = 32;
static NSUInteger const MFQQNotificationIdentityMaterialLength = 76;
static const uint8_t MFQQNotificationIdentityMaterialMagic[8] = {
    'M', 'F', 'Q', 'Q', 'N', 'I', 'K', '1'
};
static NSErrorDomain const MFQQNotificationIdentityErrorDomain =
    @"com.xcode.meiflow.qq-notification-identity";

typedef NS_ENUM(NSInteger, MFQQNotificationIdentityErrorCode) {
    MFQQNotificationIdentityErrorInvalidArgument = 1,
    MFQQNotificationIdentityErrorUnsafeFilesystem,
    MFQQNotificationIdentityErrorRead,
    MFQQNotificationIdentityErrorWrite,
};

@interface MFQQNotificationIdentityKeyMaterial ()
@property (nonatomic, copy, readwrite) NSData *key;
@property (nonatomic, copy, readwrite) NSString *keyID;
- (instancetype)initWithKey:(NSData *)key keyID:(NSString *)keyID;
@end

@implementation MFQQNotificationIdentityKeyMaterial

- (instancetype)initWithKey:(NSData *)key keyID:(NSString *)keyID {
    self = [super init];
    if (self != nil) {
        _key = [key copy];
        _keyID = [keyID copy];
    }
    return self;
}

@end

static void MFQQNotificationIdentitySetError(
    NSError **error,
    MFQQNotificationIdentityErrorCode code,
    NSString *description
) {
    if (error == NULL) {
        return;
    }
    *error = [NSError errorWithDomain:MFQQNotificationIdentityErrorDomain
                                 code:code
                             userInfo:@{
        NSLocalizedDescriptionKey: description ?: @"QQ notification identity failure"
    }];
}

static BOOL MFQQNotificationIdentityLstat(
    NSURL *URL,
    struct stat *status
) {
    if (![URL isFileURL] || status == NULL) {
        return NO;
    }
    memset(status, 0, sizeof(*status));
    return lstat(URL.path.fileSystemRepresentation, status) == 0;
}

static BOOL MFQQNotificationIdentityDirectorySafe(NSURL *URL) {
    struct stat status = {0};
    return MFQQNotificationIdentityLstat(URL, &status) &&
        S_ISDIR(status.st_mode);
}

static BOOL MFQQNotificationIdentityMaterialFileSafe(
    NSURL *URL,
    BOOL allowMissing
) {
    struct stat status = {0};
    errno = 0;
    if (!MFQQNotificationIdentityLstat(URL, &status)) {
        return allowMissing && errno == ENOENT;
    }
    return S_ISREG(status.st_mode) &&
        (status.st_mode & 0777) == 0600 &&
        status.st_size == (off_t)MFQQNotificationIdentityMaterialLength;
}

static BOOL MFQQNotificationIdentityValuesValid(
    NSData *key,
    NSString *keyID
) {
    return [key isKindOfClass:NSData.class] &&
        key.length == MFQQNotificationIdentityKeyLength &&
        [keyID isKindOfClass:NSString.class] && keyID.length == 36 &&
        [[NSUUID alloc] initWithUUIDString:keyID] != nil;
}

static NSData *MFQQNotificationIdentityEncodedMaterial(
    NSData *key,
    NSString *keyID
) {
    if (!MFQQNotificationIdentityValuesValid(key, keyID)) {
        return nil;
    }
    NSData *keyIDData = [keyID dataUsingEncoding:NSUTF8StringEncoding];
    if (keyIDData.length != 36) {
        return nil;
    }
    NSMutableData *encoded = [NSMutableData
        dataWithBytes:MFQQNotificationIdentityMaterialMagic
               length:sizeof(MFQQNotificationIdentityMaterialMagic)];
    [encoded appendData:key];
    [encoded appendData:keyIDData];
    return encoded.length == MFQQNotificationIdentityMaterialLength ?
        [encoded copy] : nil;
}

static MFQQNotificationIdentityKeyMaterial *
MFQQNotificationIdentityDecodeMaterial(NSData *encoded) {
    if (![encoded isKindOfClass:NSData.class] ||
        encoded.length != MFQQNotificationIdentityMaterialLength ||
        memcmp(encoded.bytes,
               MFQQNotificationIdentityMaterialMagic,
               sizeof(MFQQNotificationIdentityMaterialMagic)) != 0) {
        return nil;
    }
    NSData *key = [encoded subdataWithRange:NSMakeRange(
        sizeof(MFQQNotificationIdentityMaterialMagic),
        MFQQNotificationIdentityKeyLength)];
    NSData *keyIDData = [encoded subdataWithRange:NSMakeRange(40, 36)];
    NSString *keyID = [[NSString alloc]
        initWithData:keyIDData encoding:NSUTF8StringEncoding];
    if (!MFQQNotificationIdentityValuesValid(key, keyID)) {
        return nil;
    }
    return [[MFQQNotificationIdentityKeyMaterial alloc]
        initWithKey:key keyID:keyID];
}

MFQQNotificationIdentityKeyMaterial *
MFQQLoadNotificationIdentityMaterialReadOnly(
    NSURL *directoryURL,
    NSError **error
) {
    if (error != NULL) {
        *error = nil;
    }
    if (!MFQQNotificationIdentityDirectorySafe(directoryURL)) {
        MFQQNotificationIdentitySetError(
            error, MFQQNotificationIdentityErrorUnsafeFilesystem,
            @"shared directory contract failed");
        return nil;
    }
    NSURL *materialURL = [directoryURL URLByAppendingPathComponent:
        MFQQNotificationIdentityMaterialFileName];
    if (!MFQQNotificationIdentityMaterialFileSafe(materialURL, NO)) {
        MFQQNotificationIdentitySetError(
            error, MFQQNotificationIdentityErrorRead,
            @"shared material file contract failed");
        return nil;
    }
    NSData *encoded = [NSData dataWithContentsOfURL:materialURL
                                            options:0
                                              error:error];
    MFQQNotificationIdentityKeyMaterial *material =
        MFQQNotificationIdentityDecodeMaterial(encoded);
    if (material == nil && (error == NULL || *error == nil)) {
        MFQQNotificationIdentitySetError(
            error, MFQQNotificationIdentityErrorRead,
            @"shared material contents are invalid");
    }
    return material;
}

BOOL MFQQMirrorNotificationIdentityMaterial(
    NSData *key,
    NSString *keyID,
    NSURL *directoryURL,
    NSError **error
) {
    if (error != NULL) {
        *error = nil;
    }
    NSData *encoded = MFQQNotificationIdentityEncodedMaterial(key, keyID);
    if (encoded == nil ||
        !MFQQNotificationIdentityDirectorySafe(directoryURL)) {
        MFQQNotificationIdentitySetError(
            error, MFQQNotificationIdentityErrorInvalidArgument,
            @"mirror arguments are invalid");
        return NO;
    }
    NSURL *materialURL = [directoryURL URLByAppendingPathComponent:
        MFQQNotificationIdentityMaterialFileName];
    if (!MFQQNotificationIdentityMaterialFileSafe(materialURL, YES)) {
        MFQQNotificationIdentitySetError(
            error, MFQQNotificationIdentityErrorUnsafeFilesystem,
            @"existing shared material path is unsafe");
        return NO;
    }

    if (MFQQNotificationIdentityMaterialFileSafe(materialURL, NO)) {
        NSData *existing = [NSData dataWithContentsOfURL:materialURL
                                                options:0
                                                  error:nil];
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
            MFQQNotificationIdentitySetError(
                error, MFQQNotificationIdentityErrorWrite,
                @"shared material write failed");
        }
        return NO;
    }
    NSError *attributeError = nil;
    BOOL modeSet = [NSFileManager.defaultManager
        setAttributes:@{NSFilePosixPermissions: @0600}
         ofItemAtPath:materialURL.path
                error:&attributeError];
    if (!modeSet || attributeError != nil ||
        !MFQQNotificationIdentityMaterialFileSafe(materialURL, NO) ||
        ![[NSData dataWithContentsOfURL:materialURL]
            isEqualToData:encoded]) {
        if (error != NULL) {
            *error = attributeError;
        }
        if (error == NULL || *error == nil) {
            MFQQNotificationIdentitySetError(
                error, MFQQNotificationIdentityErrorWrite,
                @"shared material validation failed");
        }
        return NO;
    }
    return YES;
}

static void MFQQNotificationIdentityAppendUInt16(
    NSMutableData *data,
    uint16_t value
) {
    uint8_t bytes[2] = {
        (uint8_t)(value >> 8),
        (uint8_t)value,
    };
    [data appendBytes:bytes length:sizeof(bytes)];
}

static void MFQQNotificationIdentityAppendUInt32(
    NSMutableData *data,
    uint32_t value
) {
    uint8_t bytes[4] = {
        (uint8_t)(value >> 24),
        (uint8_t)(value >> 16),
        (uint8_t)(value >> 8),
        (uint8_t)value,
    };
    [data appendBytes:bytes length:sizeof(bytes)];
}

static void MFQQNotificationIdentityAppendUInt64(
    NSMutableData *data,
    uint64_t value
) {
    uint8_t bytes[8] = {0};
    for (NSUInteger index = 0; index < sizeof(bytes); index += 1) {
        bytes[index] = (uint8_t)(value >> (56 - index * 8));
    }
    [data appendBytes:bytes length:sizeof(bytes)];
}

NSData *MFQQNotificationPeerUINPseudonym(NSData *key, uint64_t peerUIN) {
    if (![key isKindOfClass:NSData.class] ||
        key.length != MFQQNotificationIdentityKeyLength || peerUIN == 0) {
        return nil;
    }
    static const uint8_t magic[8] = {
        'M', 'F', 'Q', 'Q', 'N', 'P', 'U', '1'
    };
    NSMutableData *message = [NSMutableData
        dataWithBytes:magic length:sizeof(magic)];
    MFQQNotificationIdentityAppendUInt16(message, 1);
    MFQQNotificationIdentityAppendUInt16(message, 1);
    MFQQNotificationIdentityAppendUInt32(message, 8);
    MFQQNotificationIdentityAppendUInt64(message, peerUIN);

    uint8_t digest[CC_SHA256_DIGEST_LENGTH] = {0};
    CCHmac(kCCHmacAlgSHA256,
           key.bytes, key.length,
           message.bytes, message.length,
           digest);
    return [NSData dataWithBytes:digest length:sizeof(digest)];
}

NSString *MFQQNotificationPseudonymCandidateString(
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
    if (encoded.length == 0) {
        return nil;
    }
    return [NSString stringWithFormat:@"qqp1:%@:%@",
        UUID.UUIDString, encoded];
}
