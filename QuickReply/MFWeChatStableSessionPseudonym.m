#import "MFWeChatStableSessionPseudonym.h"

#import <CommonCrypto/CommonDigest.h>
#import <CommonCrypto/CommonHMAC.h>

#include <errno.h>
#include <string.h>
#include <sys/stat.h>

static NSUInteger const MFWeChatPseudonymKeyLength = 32;
static NSUInteger const MFWeChatPseudonymMaterialLength = 76;
static NSString * const MFWeChatPseudonymDirectoryName =
    @"MeiFlowQuickReplyIdentity";
static NSString * const MFWeChatPseudonymMaterialFileName =
    @"wechat-pseudonym-material-v1.bin";
static NSString * const MFWeChatPseudonymDefaultsKey =
    @"com.xcode.meiflow.quickreply.wechat.pseudonym-material-v1";
static const uint8_t MFWeChatPseudonymMaterialMagic[8] = {
    'M', 'F', 'W', 'X', 'K', 'E', 'Y', '1'
};
static NSErrorDomain const MFWeChatPseudonymErrorDomain =
    @"com.xcode.meiflow.wechat-pseudonym";

typedef NS_ENUM(NSInteger, MFWeChatPseudonymErrorCode) {
    MFWeChatPseudonymErrorInvalidArgument = 1,
    MFWeChatPseudonymErrorUnsafeFilesystem,
    MFWeChatPseudonymErrorRead,
    MFWeChatPseudonymErrorWrite,
};

static void MFWeChatPseudonymSetError(NSError **error,
                                      MFWeChatPseudonymErrorCode code,
                                      NSString *description) {
    if (error != NULL) {
        *error = [NSError errorWithDomain:MFWeChatPseudonymErrorDomain
                                     code:code
                                 userInfo:@{
            NSLocalizedDescriptionKey:
                description ?: @"WeChat pseudonym failure"
        }];
    }
}

static BOOL MFWeChatPseudonymLstat(NSURL *url, struct stat *status) {
    if (![url isFileURL] || status == NULL) {
        return NO;
    }
    memset(status, 0, sizeof(*status));
    return lstat(url.path.fileSystemRepresentation, status) == 0;
}

static BOOL MFWeChatPseudonymDirectoryContract(NSURL *url) {
    struct stat status = {0};
    return MFWeChatPseudonymLstat(url, &status) &&
        S_ISDIR(status.st_mode) && (status.st_mode & 0777) == 0700;
}

static BOOL MFWeChatPseudonymRegularFileContract(NSURL *url,
                                                  off_t expectedSize) {
    struct stat status = {0};
    return MFWeChatPseudonymLstat(url, &status) &&
        S_ISREG(status.st_mode) && (status.st_mode & 0777) == 0600 &&
        status.st_size == expectedSize;
}

static BOOL MFWeChatPseudonymPathIsUnsafe(NSURL *url) {
    struct stat status = {0};
    if (!MFWeChatPseudonymLstat(url, &status)) {
        return errno != ENOENT;
    }
    return !S_ISREG(status.st_mode) || (status.st_mode & 0777) != 0600;
}

static BOOL MFWeChatPseudonymExcludeFromBackup(NSURL *url) {
    NSError *error = nil;
    BOOL result = [url setResourceValue:@YES
                                 forKey:NSURLIsExcludedFromBackupKey
                                  error:&error];
    return result && error == nil;
}

@interface MFWeChatPseudonymKeyMaterial ()
@property (nonatomic, copy, readwrite) NSData *key;
@property (nonatomic, copy, readwrite) NSString *keyID;
@end

@implementation MFWeChatPseudonymKeyMaterial

+ (nullable instancetype)materialWithKey:(NSData *)key
                                   keyID:(NSString *)keyID {
    if (key.length != MFWeChatPseudonymKeyLength ||
        [[NSUUID alloc] initWithUUIDString:keyID] == nil) {
        return nil;
    }
    MFWeChatPseudonymKeyMaterial *material = [self new];
    material.key = key;
    material.keyID = keyID;
    return material;
}

+ (nullable instancetype)materialWithSerializedData:(NSData *)data {
    BOOL valid = [data isKindOfClass:NSData.class] &&
        data.length == MFWeChatPseudonymMaterialLength &&
        memcmp(data.bytes, MFWeChatPseudonymMaterialMagic,
               sizeof(MFWeChatPseudonymMaterialMagic)) == 0;
    if (!valid) {
        return nil;
    }
    NSData *key = [data
        subdataWithRange:NSMakeRange(8, MFWeChatPseudonymKeyLength)];
    NSData *keyIDData = [data subdataWithRange:NSMakeRange(40, 36)];
    NSString *keyID = [[NSString alloc]
        initWithData:keyIDData encoding:NSUTF8StringEncoding];
    return [self materialWithKey:key keyID:keyID];
}

+ (nullable NSData *)newSerializedDataReturningMaterial:
        (MFWeChatPseudonymKeyMaterial * _Nullable * _Nullable)material {
    NSMutableData *newKey = [NSMutableData
        dataWithLength:MFWeChatPseudonymKeyLength];
    arc4random_buf(newKey.mutableBytes, newKey.length);
    NSString *newKeyID = NSUUID.UUID.UUIDString;
    NSMutableData *materialData = [NSMutableData
        dataWithBytes:MFWeChatPseudonymMaterialMagic
               length:sizeof(MFWeChatPseudonymMaterialMagic)];
    [materialData appendData:newKey];
    [materialData appendData:[newKeyID
        dataUsingEncoding:NSUTF8StringEncoding]];
    MFWeChatPseudonymKeyMaterial *newMaterial =
        materialData.length == MFWeChatPseudonymMaterialLength
            ? [self materialWithKey:[newKey copy] keyID:newKeyID]
            : nil;
    if (material != NULL) {
        *material = newMaterial;
    }
    return newMaterial != nil ? [materialData copy] : nil;
}

+ (nullable instancetype)loadOrCreateInDirectoryURL:(NSURL *)directoryURL
                                               error:(NSError **)error {
    if (error != NULL) {
        *error = nil;
    }
    if (![directoryURL isFileURL]) {
        MFWeChatPseudonymSetError(error,
            MFWeChatPseudonymErrorInvalidArgument,
            @"directory URL is invalid");
        return nil;
    }
    NSFileManager *fileManager = NSFileManager.defaultManager;
    struct stat directoryStatus = {0};
    errno = 0;
    BOOL directoryExists = MFWeChatPseudonymLstat(
        directoryURL, &directoryStatus);
    if (directoryExists &&
        (!S_ISDIR(directoryStatus.st_mode) ||
         (directoryStatus.st_mode & 0777) != 0700)) {
        MFWeChatPseudonymSetError(error,
            MFWeChatPseudonymErrorUnsafeFilesystem,
            @"key directory contract failed");
        return nil;
    }
    if (!directoryExists) {
        if (errno != ENOENT) {
            MFWeChatPseudonymSetError(error,
                MFWeChatPseudonymErrorUnsafeFilesystem,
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
            !MFWeChatPseudonymDirectoryContract(directoryURL)) {
            if (error != NULL) {
                *error = createError;
            }
            return nil;
        }
    }
    if (!MFWeChatPseudonymDirectoryContract(directoryURL) ||
        !MFWeChatPseudonymExcludeFromBackup(directoryURL)) {
        MFWeChatPseudonymSetError(error,
            MFWeChatPseudonymErrorUnsafeFilesystem,
            @"key directory validation failed");
        return nil;
    }

    NSURL *materialURL = [directoryURL
        URLByAppendingPathComponent:MFWeChatPseudonymMaterialFileName];
    if (MFWeChatPseudonymPathIsUnsafe(materialURL)) {
        MFWeChatPseudonymSetError(error,
            MFWeChatPseudonymErrorUnsafeFilesystem,
            @"key material file contract failed");
        return nil;
    }
    if (MFWeChatPseudonymRegularFileContract(
            materialURL, (off_t)MFWeChatPseudonymMaterialLength)) {
        NSData *data = [NSData dataWithContentsOfURL:materialURL
                                             options:0 error:nil];
        MFWeChatPseudonymKeyMaterial *material =
            [self materialWithSerializedData:data];
        if (material != nil &&
            MFWeChatPseudonymExcludeFromBackup(materialURL)) {
            return material;
        }
        MFWeChatPseudonymSetError(error, MFWeChatPseudonymErrorRead,
            @"persisted key material is invalid");
        return nil;
    }

    MFWeChatPseudonymKeyMaterial *newMaterial = nil;
    NSData *materialData = [self
        newSerializedDataReturningMaterial:&newMaterial];
    NSError *writeError = nil;
    BOOL written = materialData != nil &&
        [materialData writeToURL:materialURL
                         options:(NSDataWritingAtomic |
             NSDataWritingFileProtectionCompleteUntilFirstUserAuthentication)
                           error:&writeError];
    if (!written || writeError != nil) {
        if (error != NULL) {
            *error = writeError;
        }
        return nil;
    }
    NSError *attributeError = nil;
    BOOL modeSet = [fileManager
        setAttributes:@{NSFilePosixPermissions: @0600}
         ofItemAtPath:materialURL.path error:&attributeError];
    if (!modeSet || attributeError != nil ||
        !MFWeChatPseudonymRegularFileContract(
            materialURL, (off_t)MFWeChatPseudonymMaterialLength) ||
        !MFWeChatPseudonymExcludeFromBackup(materialURL)) {
        if (error != NULL) {
            *error = attributeError;
        }
        return nil;
    }
    return newMaterial;
}

+ (nullable instancetype)loadOrCreateInUserDefaults:(NSUserDefaults *)defaults
                                               error:(NSError **)error {
    if (error != NULL) {
        *error = nil;
    }
    if (![defaults isKindOfClass:NSUserDefaults.class]) {
        MFWeChatPseudonymSetError(error,
            MFWeChatPseudonymErrorInvalidArgument,
            @"defaults store is invalid");
        return nil;
    }
    @synchronized (defaults) {
        id storedValue = [defaults objectForKey:MFWeChatPseudonymDefaultsKey];
        if (storedValue != nil) {
            MFWeChatPseudonymKeyMaterial *storedMaterial =
                [storedValue isKindOfClass:NSData.class]
                    ? [self materialWithSerializedData:storedValue]
                    : nil;
            if (storedMaterial != nil) {
                return storedMaterial;
            }
            MFWeChatPseudonymSetError(error, MFWeChatPseudonymErrorRead,
                @"persisted defaults material is invalid");
            return nil;
        }

        MFWeChatPseudonymKeyMaterial *newMaterial = nil;
        NSData *materialData = [self
            newSerializedDataReturningMaterial:&newMaterial];
        if (materialData == nil || newMaterial == nil) {
            MFWeChatPseudonymSetError(error, MFWeChatPseudonymErrorWrite,
                @"defaults material creation failed");
            return nil;
        }
        [defaults setObject:materialData forKey:MFWeChatPseudonymDefaultsKey];
        BOOL synchronized = [defaults synchronize];
        id committedValue = [defaults objectForKey:MFWeChatPseudonymDefaultsKey];
        MFWeChatPseudonymKeyMaterial *committedMaterial =
            [committedValue isKindOfClass:NSData.class]
                ? [self materialWithSerializedData:committedValue]
                : nil;
        if (!synchronized || committedMaterial == nil ||
            ![committedMaterial.key isEqualToData:newMaterial.key] ||
            ![committedMaterial.keyID isEqualToString:newMaterial.keyID]) {
            MFWeChatPseudonymSetError(error, MFWeChatPseudonymErrorWrite,
                @"defaults material commit failed");
            return nil;
        }
        return committedMaterial;
    }
}

+ (nullable instancetype)loadOrCreateForCurrentWeChatContainer:
        (NSError **)error {
    if (![NSBundle.mainBundle.bundleIdentifier
            isEqualToString:@"com.tencent.xin"]) {
        MFWeChatPseudonymSetError(error,
            MFWeChatPseudonymErrorInvalidArgument,
            @"host is not WeChat");
        return nil;
    }
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    BOOL existed = [defaults objectForKey:MFWeChatPseudonymDefaultsKey] != nil;
    MFWeChatPseudonymKeyMaterial *material =
        [self loadOrCreateInUserDefaults:defaults error:error];
    NSLog(@"[MeiFlow] wechat-pseudonym-material event=%@ storage=host-standard-defaults ready=%d identityLogged=0 contentCaptured=0",
          existed ? @"loaded" : @"created", material != nil);
    return material;
}

@end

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
