#import "MFQQStableSessionPseudonym.h"

#import <CommonCrypto/CommonDigest.h>
#import <CommonCrypto/CommonHMAC.h>

#include <errno.h>
#include <stdint.h>
#include <string.h>
#include <sys/stat.h>

static NSUInteger const MFQQPseudonymKeyLength = 32;
static NSString * const MFQQPseudonymDirectoryName =
    @"MeiFlowQuickReplyIdentity";
static NSString * const MFQQPseudonymMaterialFileName =
    @"qq-pseudonym-material-v1.bin";
static NSUInteger const MFQQPseudonymMaterialLength = 76;
static const uint8_t MFQQPseudonymMaterialMagic[8] = {
    'M', 'F', 'Q', 'Q', 'K', 'E', 'Y', '1'
};
static NSErrorDomain const MFQQPseudonymErrorDomain =
    @"com.xcode.meiflow.qq-pseudonym";

typedef NS_ENUM(NSInteger, MFQQPseudonymErrorCode) {
    MFQQPseudonymErrorInvalidArgument = 1,
    MFQQPseudonymErrorUnsafeFilesystem,
    MFQQPseudonymErrorRead,
    MFQQPseudonymErrorWrite,
};

static void MFQQPseudonymSetError(NSError **error,
                                  MFQQPseudonymErrorCode code,
                                  NSString *description) {
    if (error == NULL) {
        return;
    }
    *error = [NSError errorWithDomain:MFQQPseudonymErrorDomain
                                 code:code
                             userInfo:@{
        NSLocalizedDescriptionKey: description ?: @"QQ pseudonym failure"
    }];
}

static BOOL MFQQPseudonymLstat(NSURL *url, struct stat *status) {
    if (![url isFileURL] || status == NULL) {
        return NO;
    }
    memset(status, 0, sizeof(*status));
    return lstat(url.path.fileSystemRepresentation, status) == 0;
}

static BOOL MFQQPseudonymDirectoryContract(NSURL *url) {
    struct stat status = {0};
    return MFQQPseudonymLstat(url, &status) && S_ISDIR(status.st_mode) &&
        (status.st_mode & 0777) == 0700;
}

static BOOL MFQQPseudonymRegularFileContract(NSURL *url,
                                             off_t expectedSize) {
    struct stat status = {0};
    return MFQQPseudonymLstat(url, &status) && S_ISREG(status.st_mode) &&
        (status.st_mode & 0777) == 0600 &&
        status.st_size == expectedSize;
}

static BOOL MFQQPseudonymExcludeFromBackup(NSURL *url) {
    NSError *error = nil;
    BOOL result = [url setResourceValue:@YES
                                 forKey:NSURLIsExcludedFromBackupKey
                                  error:&error];
    return result && error == nil;
}

static BOOL MFQQPseudonymPathIsUnsafe(NSURL *url) {
    struct stat status = {0};
    if (!MFQQPseudonymLstat(url, &status)) {
        return errno != ENOENT;
    }
    return !S_ISREG(status.st_mode) || (status.st_mode & 0777) != 0600;
}

@interface MFQQPseudonymKeyMaterial ()
@property (nonatomic, copy, readwrite) NSData *key;
@property (nonatomic, copy, readwrite) NSString *keyID;
@end

@implementation MFQQPseudonymKeyMaterial

+ (nullable instancetype)materialWithKey:(NSData *)key
                                   keyID:(NSString *)keyID {
    if (key.length != MFQQPseudonymKeyLength ||
        [[NSUUID alloc] initWithUUIDString:keyID] == nil) {
        return nil;
    }
    MFQQPseudonymKeyMaterial *material = [self new];
    material.key = key;
    material.keyID = keyID;
    return material;
}

+ (nullable instancetype)loadOrCreateInDirectoryURL:(NSURL *)directoryURL
                                               error:(NSError **)error {
    if (error != NULL) {
        *error = nil;
    }
    if (![directoryURL isFileURL]) {
        MFQQPseudonymSetError(error, MFQQPseudonymErrorInvalidArgument,
                              @"directory URL is invalid");
        return nil;
    }
    NSFileManager *fileManager = NSFileManager.defaultManager;
    struct stat directoryStatus = {0};
    errno = 0;
    BOOL directoryExists = MFQQPseudonymLstat(directoryURL,
                                              &directoryStatus);
    if (directoryExists &&
        (!S_ISDIR(directoryStatus.st_mode) ||
         (directoryStatus.st_mode & 0777) != 0700)) {
        MFQQPseudonymSetError(error, MFQQPseudonymErrorUnsafeFilesystem,
                              @"key directory contract failed");
        return nil;
    }
    if (!directoryExists) {
        if (errno != ENOENT) {
            MFQQPseudonymSetError(error, MFQQPseudonymErrorUnsafeFilesystem,
                                  @"key directory status failed");
            return nil;
        }
        NSError *createError = nil;
        BOOL created = [fileManager
            createDirectoryAtURL:directoryURL
      withIntermediateDirectories:NO
                       attributes:@{NSFilePosixPermissions: @0700}
                            error:&createError];
        if (!created || createError != nil ||
            !MFQQPseudonymDirectoryContract(directoryURL)) {
            if (error != NULL) {
                *error = createError;
            }
            if (error == NULL || *error == nil) {
                MFQQPseudonymSetError(error, MFQQPseudonymErrorWrite,
                                      @"key directory creation failed");
            }
            return nil;
        }
    }
    if (!MFQQPseudonymDirectoryContract(directoryURL) ||
        !MFQQPseudonymExcludeFromBackup(directoryURL)) {
        MFQQPseudonymSetError(error, MFQQPseudonymErrorUnsafeFilesystem,
                              @"key directory validation failed");
        return nil;
    }

    NSURL *materialURL = [directoryURL
        URLByAppendingPathComponent:MFQQPseudonymMaterialFileName];
    if (MFQQPseudonymPathIsUnsafe(materialURL)) {
        MFQQPseudonymSetError(error, MFQQPseudonymErrorUnsafeFilesystem,
                              @"key material file contract failed");
        return nil;
    }

    BOOL materialValid = MFQQPseudonymRegularFileContract(
        materialURL, (off_t)MFQQPseudonymMaterialLength);
    if (materialValid) {
        NSData *materialData = [NSData dataWithContentsOfURL:materialURL
                                                    options:0
                                                      error:nil];
        BOOL magicValid = materialData.length ==
                MFQQPseudonymMaterialLength &&
            memcmp(materialData.bytes, MFQQPseudonymMaterialMagic,
                   sizeof(MFQQPseudonymMaterialMagic)) == 0;
        NSData *key = magicValid ? [materialData
            subdataWithRange:NSMakeRange(8, MFQQPseudonymKeyLength)] : nil;
        NSData *keyIDData = magicValid ? [materialData
            subdataWithRange:NSMakeRange(40, 36)] : nil;
        NSString *keyID = [[NSString alloc]
            initWithData:keyIDData encoding:NSUTF8StringEncoding];
        MFQQPseudonymKeyMaterial *material =
            [self materialWithKey:key keyID:keyID];
        if (material != nil &&
            MFQQPseudonymExcludeFromBackup(materialURL)) {
            return material;
        }
        MFQQPseudonymSetError(error, MFQQPseudonymErrorRead,
                              @"persisted key material is invalid");
        return nil;
    }

    NSMutableData *newKey = [NSMutableData
        dataWithLength:MFQQPseudonymKeyLength];
    arc4random_buf(newKey.mutableBytes, newKey.length);
    NSString *newKeyID = NSUUID.UUID.UUIDString;
    NSData *newKeyIDData = [newKeyID
        dataUsingEncoding:NSUTF8StringEncoding];
    NSMutableData *materialData = [NSMutableData
        dataWithBytes:MFQQPseudonymMaterialMagic
               length:sizeof(MFQQPseudonymMaterialMagic)];
    [materialData appendData:newKey];
    [materialData appendData:newKeyIDData];
    NSError *writeError = nil;
    BOOL materialWritten = materialData.length ==
            MFQQPseudonymMaterialLength &&
        [materialData writeToURL:materialURL
                         options:(NSDataWritingAtomic |
             NSDataWritingFileProtectionCompleteUntilFirstUserAuthentication)
                           error:&writeError];
    if (!materialWritten || writeError != nil) {
        if (error != NULL) {
            *error = writeError;
        }
        if (error == NULL || *error == nil) {
            MFQQPseudonymSetError(error, MFQQPseudonymErrorWrite,
                                  @"key material write failed");
        }
        return nil;
    }
    NSError *attributeError = nil;
    BOOL materialModeSet = [fileManager
        setAttributes:@{NSFilePosixPermissions: @0600}
         ofItemAtPath:materialURL.path error:&attributeError];
    if (!materialModeSet || attributeError != nil ||
        !MFQQPseudonymRegularFileContract(materialURL,
            (off_t)MFQQPseudonymMaterialLength) ||
        !MFQQPseudonymExcludeFromBackup(materialURL)) {
        if (error != NULL) {
            *error = attributeError;
        }
        if (error == NULL || *error == nil) {
            MFQQPseudonymSetError(error, MFQQPseudonymErrorWrite,
                                  @"key material validation failed");
        }
        return nil;
    }
    return [self materialWithKey:[newKey copy] keyID:newKeyID];
}

+ (nullable instancetype)loadOrCreateForCurrentQQContainer:
        (NSError **)error {
    if (![NSBundle.mainBundle.bundleIdentifier
            isEqualToString:@"com.tencent.mqq"]) {
        MFQQPseudonymSetError(error, MFQQPseudonymErrorInvalidArgument,
                              @"host is not QQ");
        return nil;
    }
    NSError *supportError = nil;
    NSURL *supportURL = [NSFileManager.defaultManager
        URLForDirectory:NSApplicationSupportDirectory
               inDomain:NSUserDomainMask
      appropriateForURL:nil
                 create:YES
                  error:&supportError];
    if (supportURL == nil || supportError != nil) {
        if (error != NULL) {
            *error = supportError;
        }
        return nil;
    }
    NSURL *directoryURL = [supportURL
        URLByAppendingPathComponent:MFQQPseudonymDirectoryName
                     isDirectory:YES];
    return [self loadOrCreateInDirectoryURL:directoryURL error:error];
}

@end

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
    NSData *peerUIDData = [peerUID
        dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:NO];
    if (key.length != MFQQPseudonymKeyLength ||
        (chatType != 1 && chatType != 2) || peerUIN <= 0 ||
        ![peerUID isKindOfClass:NSString.class] || peerUID.length < 8 ||
        peerUID.length > 128 || peerUIDData.length == 0 ||
        peerUIDData.length > 256 ||
        [peerUID rangeOfCharacterFromSet:
            NSCharacterSet.controlCharacterSet].location != NSNotFound) {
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
