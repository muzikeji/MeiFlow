#import "MFQuickReplyPseudonymKeyMaterial.h"

#include <errno.h>
#include <string.h>
#include <sys/stat.h>

static NSUInteger const MFPseudonymKeyLength = 32;
static NSUInteger const MFPseudonymKeyIDLength = 36;
static NSUInteger const MFPseudonymMagicLength = 8;
static NSUInteger const MFPseudonymMaterialLength = 76;
static NSString * const MFPseudonymDirectoryName = @"MeiFlowQuickReplyIdentity";
static NSErrorDomain const MFPseudonymErrorDomain =
    @"com.xcode.meiflow.quick-reply-pseudonym";

typedef NS_ENUM(NSInteger, MFPseudonymErrorCode) {
    MFPseudonymErrorInvalidArgument = 1,
    MFPseudonymErrorUnsafeFilesystem,
    MFPseudonymErrorRead,
    MFPseudonymErrorWrite,
};

static void MFPseudonymSetError(NSError **error, MFPseudonymErrorCode code,
                                NSString *description) {
    if (error != NULL && *error == nil) {
        *error = [NSError errorWithDomain:MFPseudonymErrorDomain code:code
                                 userInfo:@{NSLocalizedDescriptionKey: description}];
    }
}

static BOOL MFPseudonymLstat(NSURL *url, struct stat *status) {
    memset(status, 0, sizeof(*status));
    return url.isFileURL && lstat(url.path.fileSystemRepresentation, status) == 0;
}

static BOOL MFPseudonymDirectoryContract(NSURL *url) {
    struct stat status;
    return MFPseudonymLstat(url, &status) && S_ISDIR(status.st_mode) &&
        (status.st_mode & 0777) == 0700;
}

static BOOL MFPseudonymFileContract(NSURL *url) {
    struct stat status;
    return MFPseudonymLstat(url, &status) && S_ISREG(status.st_mode) &&
        (status.st_mode & 0777) == 0600 &&
        status.st_size == (off_t)MFPseudonymMaterialLength;
}

// Anything at the path other than a 0600 regular file (a link, a directory,
// a wider mode) is refused rather than replaced.
static BOOL MFPseudonymFilePathUnsafe(NSURL *url) {
    struct stat status;
    errno = 0;
    if (!MFPseudonymLstat(url, &status)) return errno != ENOENT;
    return !S_ISREG(status.st_mode) || (status.st_mode & 0777) != 0600;
}

static BOOL MFPseudonymExcludeFromBackup(NSURL *url) {
    NSError *error = nil;
    return [url setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:&error] &&
        error == nil;
}

static NSData *MFPseudonymMagicData(NSString *magic) {
    NSData *data = [magic isKindOfClass:NSString.class] ?
        [magic dataUsingEncoding:NSASCIIStringEncoding allowLossyConversion:NO] : nil;
    return data.length == MFPseudonymMagicLength ? data : nil;
}

static BOOL MFPseudonymNameValid(NSString *name) {
    NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:
        @"abcdefghijklmnopqrstuvwxyz0123456789"];
    return [name isKindOfClass:NSString.class] && name.length > 0 && name.length <= 16 &&
        [name rangeOfCharacterFromSet:allowed.invertedSet].location == NSNotFound;
}

@interface MFQuickReplyPseudonymKeyMaterial ()
@property (nonatomic, copy, readwrite) NSData *key;
@property (nonatomic, copy, readwrite) NSString *keyID;
@end

@implementation MFQuickReplyPseudonymKeyMaterial

+ (nullable instancetype)materialWithKey:(NSData *)key keyID:(NSString *)keyID {
    if (key.length != MFPseudonymKeyLength || [[NSUUID alloc] initWithUUIDString:keyID] == nil) {
        return nil;
    }
    MFQuickReplyPseudonymKeyMaterial *material = [self new];
    material.key = key;
    material.keyID = keyID;
    return material;
}

+ (nullable instancetype)materialWithRecord:(NSData *)data magic:(NSData *)magic {
    if (![data isKindOfClass:NSData.class] || data.length != MFPseudonymMaterialLength ||
        memcmp(data.bytes, magic.bytes, MFPseudonymMagicLength) != 0) {
        return nil;
    }
    NSString *keyID = [[NSString alloc] initWithData:
        [data subdataWithRange:NSMakeRange(MFPseudonymMagicLength + MFPseudonymKeyLength,
                                           MFPseudonymKeyIDLength)]
                                            encoding:NSUTF8StringEncoding];
    return [self materialWithKey:[data subdataWithRange:NSMakeRange(MFPseudonymMagicLength, MFPseudonymKeyLength)]
                           keyID:keyID];
}

// A fresh key and key ID as one record.
+ (nullable NSData *)newRecordWithMagic:(NSData *)magic
                               material:(MFQuickReplyPseudonymKeyMaterial **)material {
    NSMutableData *key = [NSMutableData dataWithLength:MFPseudonymKeyLength];
    arc4random_buf(key.mutableBytes, key.length);
    NSString *keyID = NSUUID.UUID.UUIDString;
    NSMutableData *data = [magic mutableCopy];
    [data appendData:key];
    [data appendData:[keyID dataUsingEncoding:NSUTF8StringEncoding]];
    *material = data.length == MFPseudonymMaterialLength ?
        [self materialWithKey:[key copy] keyID:keyID] : nil;
    return *material != nil ? [data copy] : nil;
}

+ (nullable instancetype)loadOrCreateNamed:(NSString *)name
                                     magic:(NSString *)magic
                            inDirectoryURL:(NSURL *)directoryURL
                                     error:(NSError **)error {
    return [self loadOrCreateNamed:name magic:magic inDirectoryURL:directoryURL
          migratingFromUserDefaults:nil defaultsKey:nil error:error];
}

+ (nullable instancetype)loadOrCreateNamed:(NSString *)name
                                     magic:(NSString *)magic
                            inDirectoryURL:(NSURL *)directoryURL
                 migratingFromUserDefaults:(NSUserDefaults *)defaults
                               defaultsKey:(NSString *)defaultsKey
                                     error:(NSError **)error {
    if (error != NULL) *error = nil;
    NSData *magicData = MFPseudonymMagicData(magic);
    if (!MFPseudonymNameValid(name) || magicData == nil || !directoryURL.isFileURL) {
        MFPseudonymSetError(error, MFPseudonymErrorInvalidArgument, @"name, magic or directory is invalid");
        return nil;
    }
    struct stat directoryStatus;
    errno = 0;
    if (MFPseudonymLstat(directoryURL, &directoryStatus)) {
        if (!MFPseudonymDirectoryContract(directoryURL)) {
            MFPseudonymSetError(error, MFPseudonymErrorUnsafeFilesystem, @"key directory contract failed");
            return nil;
        }
    } else if (errno != ENOENT ||
               ![NSFileManager.defaultManager createDirectoryAtURL:directoryURL
                                       withIntermediateDirectories:NO
                                                        attributes:@{NSFilePosixPermissions: @0700}
                                                             error:error] ||
               !MFPseudonymDirectoryContract(directoryURL)) {
        MFPseudonymSetError(error, MFPseudonymErrorWrite, @"key directory creation failed");
        return nil;
    }
    if (!MFPseudonymExcludeFromBackup(directoryURL)) {
        MFPseudonymSetError(error, MFPseudonymErrorUnsafeFilesystem, @"key directory validation failed");
        return nil;
    }

    NSURL *materialURL = [directoryURL URLByAppendingPathComponent:
        [name stringByAppendingString:@"-pseudonym-material-v1.bin"]];
    if (MFPseudonymFilePathUnsafe(materialURL)) {
        MFPseudonymSetError(error, MFPseudonymErrorUnsafeFilesystem, @"key material file contract failed");
        return nil;
    }
    BOOL legacyPresent = defaults != nil && defaultsKey.length > 0 &&
        [defaults objectForKey:defaultsKey] != nil;
    if (MFPseudonymFileContract(materialURL)) {
        NSData *data = [NSData dataWithContentsOfURL:materialURL options:0 error:nil];
        MFQuickReplyPseudonymKeyMaterial *material = [self materialWithRecord:data magic:magicData];
        if (material != nil && MFPseudonymExcludeFromBackup(materialURL)) {
            if (legacyPresent) {
                [defaults removeObjectForKey:defaultsKey];
                [defaults synchronize];
            }
            return material;
        }
        MFPseudonymSetError(error, MFPseudonymErrorRead, @"persisted key material is invalid");
        return nil;
    }

    // No file yet: a legacy defaults record moves in unchanged (B22); only
    // without one is a fresh key created.
    MFQuickReplyPseudonymKeyMaterial *created = nil;
    NSData *data = nil;
    if (legacyPresent) {
        id stored = [defaults objectForKey:defaultsKey];
        created = [self materialWithRecord:stored magic:magicData];
        if (created == nil) {
            MFPseudonymSetError(error, MFPseudonymErrorRead, @"legacy defaults material is invalid");
            return nil;
        }
        data = [stored copy];
    } else {
        data = [self newRecordWithMagic:magicData material:&created];
    }
    if (data == nil ||
        ![data writeToURL:materialURL
                  options:(NSDataWritingAtomic |
                           NSDataWritingFileProtectionCompleteUntilFirstUserAuthentication)
                    error:error] ||
        ![NSFileManager.defaultManager setAttributes:@{NSFilePosixPermissions: @0600}
                                        ofItemAtPath:materialURL.path error:error] ||
        !MFPseudonymFileContract(materialURL) || !MFPseudonymExcludeFromBackup(materialURL)) {
        MFPseudonymSetError(error, MFPseudonymErrorWrite, @"key material write failed");
        return nil;
    }
    if (legacyPresent) {
        [defaults removeObjectForKey:defaultsKey];
        [defaults synchronize];
    }
    return created;
}

+ (nullable instancetype)loadOrCreateNamedInCurrentContainer:(NSString *)name
                                                       magic:(NSString *)magic
                                                       error:(NSError **)error {
    return [self loadOrCreateNamedInCurrentContainer:name magic:magic
                           migratingFromUserDefaults:nil defaultsKey:nil error:error];
}

+ (nullable instancetype)loadOrCreateNamedInCurrentContainer:(NSString *)name
                                                       magic:(NSString *)magic
                                   migratingFromUserDefaults:(NSUserDefaults *)defaults
                                                 defaultsKey:(NSString *)defaultsKey
                                                       error:(NSError **)error {
    NSURL *supportURL = [NSFileManager.defaultManager URLForDirectory:NSApplicationSupportDirectory
                                                             inDomain:NSUserDomainMask
                                                    appropriateForURL:nil
                                                               create:YES
                                                                error:error];
    if (supportURL == nil) {
        MFPseudonymSetError(error, MFPseudonymErrorInvalidArgument, @"application support is unavailable");
        return nil;
    }
    return [self loadOrCreateNamed:name
                             magic:magic
                    inDirectoryURL:[supportURL URLByAppendingPathComponent:MFPseudonymDirectoryName
                                                               isDirectory:YES]
         migratingFromUserDefaults:defaults
                       defaultsKey:defaultsKey
                             error:error];
}

@end
