#import "MFWeChatStableIdentityProbe.h"

#import <CommonCrypto/CommonDigest.h>
#import <CommonCrypto/CommonHMAC.h>
#import <dlfcn.h>
#import <errno.h>
#import <objc/runtime.h>
#import <stdint.h>
#import <stdlib.h>
#import <string.h>
#import <sys/stat.h>

#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif

NS_ASSUME_NONNULL_BEGIN

static NSString * const MFWeChatStableIdentityProbeBundleIdentifier =
    @"com.tencent.xin";
static NSString * const MFWeChatStableIdentityProbeVersion = @"8.0.75";
static NSString * const MFWeChatStableIdentityProbeBuild = @"8.0.75.33";
static NSString * const MFWeChatStableIdentityProbeContactClassName =
    @"CContact";
static NSString * const MFWeChatStableIdentityProbeBaseClassName =
    @"CBaseContact";
static NSString * const MFWeChatStableIdentityProbeSelectorName =
    @"m_nsUsrName";
static const char * const MFWeChatStableIdentityProbeExpectedTypes =
    "@16@0:8";
static unsigned int const
    MFWeChatStableIdentityProbeExpectedArgumentCount = 2;
// Static IMP 0x100cadd10 in the exact 8.0.75.33 WeChat main executable.
static uintptr_t const
    MFWeChatStableIdentityProbeExpectedImageOffset = 0x00cadd10;
static NSUInteger const MFWeChatStableIdentityDiagnosticKeyLength = 32;
static NSString * const MFWeChatStableIdentityDiagnosticDirectoryName =
    @"MeiFlowQuickReplyDiagnostics";
static NSString * const MFWeChatStableIdentityDiagnosticKeyFileName =
    @"wechat-stable-identity-hmac-v1.key";
static NSString * const MFWeChatStableIdentityDiagnosticKeySourceUnavailable =
    @"unavailable";
static NSString * const MFWeChatStableIdentityDiagnosticKeySourceExisting =
    @"existing";
static NSString * const MFWeChatStableIdentityDiagnosticKeySourceCreated =
    @"created";

typedef id _Nullable (*MFWeChatStableIdentityIMP)(id, SEL);

@interface MFWeChatStableIdentityProbeResult ()
@property (nonatomic, assign, readwrite) BOOL contractMatched;
@property (nonatomic, assign, readwrite) BOOL privateInvocationPerformed;
@property (nonatomic, assign, readwrite) BOOL identifierAccepted;
@property (nonatomic, assign, readwrite) BOOL resultWasNil;
@property (nonatomic, copy, readwrite) NSString *resultClassName;
@property (nonatomic, assign, readwrite)
    MFWeChatStableIdentityLengthBucket lengthBucket;
@property (nonatomic, copy, readwrite, nullable)
    NSString *diagnosticHMACToken;
@property (nonatomic, copy, readwrite) NSString *diagnosticKeySource;
@property (nonatomic, assign, readwrite) BOOL diagnosticKeyAvailable;
@property (nonatomic, assign, readwrite)
    MFWeChatStableIdentityProbeReason reason;
@end

@implementation MFWeChatStableIdentityProbeResult
@end

static MFWeChatStableIdentityProbeResult *
MFWeChatStableIdentityProbeFailure(
    MFWeChatStableIdentityProbeReason reason
) {
    MFWeChatStableIdentityProbeResult *result =
        [MFWeChatStableIdentityProbeResult new];
    result.resultClassName = @"unavailable";
    result.diagnosticKeySource =
        MFWeChatStableIdentityDiagnosticKeySourceUnavailable;
    result.lengthBucket = MFWeChatStableIdentityLengthBucketUnknown;
    result.reason = reason;
    return result;
}

static Method _Nullable MFWeChatStableIdentityProbeDirectMethod(
    Class candidateClass,
    SEL selector
) {
    if (candidateClass == Nil || selector == NULL) {
        return NULL;
    }
    unsigned int methodCount = 0;
    Method *methods = class_copyMethodList(candidateClass, &methodCount);
    Method found = NULL;
    for (unsigned int index = 0; index < methodCount; index += 1) {
        if (method_getName(methods[index]) != selector) {
            continue;
        }
        if (found != NULL) {
            found = NULL;
            break;
        }
        found = methods[index];
    }
    free(methods);
    return found;
}

static BOOL MFWeChatStableIdentityProbeClassInheritsFromClass(
    Class candidateClass,
    Class baseClass
) {
    for (Class current = candidateClass;
         current != Nil;
         current = class_getSuperclass(current)) {
        if (current == baseClass) {
            return YES;
        }
    }
    return NO;
}

static const void * _Nullable
MFWeChatStableIdentityProbeNormalizedImplementation(
    IMP implementation
) {
    if (implementation == NULL) {
        return NULL;
    }
#if __has_feature(ptrauth_calls)
    return ptrauth_strip((const void *)implementation,
                         ptrauth_key_function_pointer);
#else
    return (const void *)implementation;
#endif
}

static BOOL MFWeChatStableIdentityProbeImplementationContract(
    IMP implementation,
    MFWeChatStableIdentityProbeReason *failureReason
) {
    const void *normalized =
        MFWeChatStableIdentityProbeNormalizedImplementation(implementation);
    Dl_info imageInfo = {0};
    if (normalized == NULL || dladdr(normalized, &imageInfo) == 0 ||
        imageInfo.dli_fname == NULL || imageInfo.dli_fbase == NULL) {
        *failureReason =
            MFWeChatStableIdentityProbeReasonImplementationImageMismatch;
        return NO;
    }
    NSString *path = [NSString stringWithUTF8String:imageInfo.dli_fname];
    if (![path.lastPathComponent isEqualToString:@"WeChat"]) {
        *failureReason =
            MFWeChatStableIdentityProbeReasonImplementationImageMismatch;
        return NO;
    }
    uintptr_t address = (uintptr_t)normalized;
    uintptr_t imageBase = (uintptr_t)imageInfo.dli_fbase;
    if (address < imageBase ||
        address - imageBase !=
            MFWeChatStableIdentityProbeExpectedImageOffset) {
        *failureReason =
            MFWeChatStableIdentityProbeReasonImplementationOffsetMismatch;
        return NO;
    }
    return YES;
}

static NSURL * _Nullable MFWeChatStableIdentityDiagnosticKeyURL(void) {
    NSError *applicationSupportError = nil;
    NSURL *applicationSupportURL = [NSFileManager.defaultManager
        URLForDirectory:NSApplicationSupportDirectory
               inDomain:NSUserDomainMask
      appropriateForURL:nil
                 create:YES
                  error:&applicationSupportError];
    if (applicationSupportURL == nil || applicationSupportError != nil) {
        return nil;
    }
    NSURL *directoryURL = [applicationSupportURL
        URLByAppendingPathComponent:
            MFWeChatStableIdentityDiagnosticDirectoryName
                     isDirectory:YES];
    return [directoryURL
        URLByAppendingPathComponent:
            MFWeChatStableIdentityDiagnosticKeyFileName
                     isDirectory:NO];
}

static BOOL MFWeChatStableIdentityLstatPath(NSString *path,
                                            struct stat *status) {
    if (path.length == 0 || status == NULL) {
        return NO;
    }
    memset(status, 0, sizeof(*status));
    return lstat(path.fileSystemRepresentation, status) == 0;
}

static BOOL MFWeChatStableIdentityDirectoryContract(NSURL *directoryURL) {
    struct stat status = {0};
    return MFWeChatStableIdentityLstatPath(directoryURL.path, &status) &&
        S_ISDIR(status.st_mode) &&
        (status.st_mode & 0777) == 0700;
}

static BOOL MFWeChatStableIdentityKeyFileContract(NSURL *keyURL) {
    struct stat status = {0};
    return MFWeChatStableIdentityLstatPath(keyURL.path, &status) &&
        S_ISREG(status.st_mode) &&
        (status.st_mode & 0777) == 0600 &&
        status.st_size == MFWeChatStableIdentityDiagnosticKeyLength;
}

static BOOL MFWeChatStableIdentityExcludeKeyFromBackup(NSURL *keyURL) {
    NSError *backupError = nil;
    BOOL excluded = [keyURL setResourceValue:@YES
                                      forKey:NSURLIsExcludedFromBackupKey
                                       error:&backupError];
    return excluded && backupError == nil;
}

static NSData * _Nullable
MFWeChatStableIdentityLoadOrCreateDiagnosticKey(
    NSString * __autoreleasing _Nullable * _Nullable keySource
) {
    // This is deliberately a host-sandbox diagnostic secret rather than a
    // shared preference or MeiFlow system file: it survives WeChat process
    // restarts for A/B comparison, while remaining unavailable to
    // SpringBoard/UI/IPC and never persisting the contact identifier or token.
    static NSData * _Nullable cachedKey = nil;
    static NSString * _Nullable cachedKeySource = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSURL *keyURL = MFWeChatStableIdentityDiagnosticKeyURL();
        if (keyURL == nil) {
            return;
        }
        NSFileManager *fileManager = NSFileManager.defaultManager;
        NSURL *directoryURL = [keyURL URLByDeletingLastPathComponent];
        struct stat keyStatus = {0};
        errno = 0;
        BOOL keyExists = MFWeChatStableIdentityLstatPath(keyURL.path,
                                                         &keyStatus);
        if (keyExists) {
            cachedKeySource =
                MFWeChatStableIdentityDiagnosticKeySourceExisting;
            if (!MFWeChatStableIdentityDirectoryContract(directoryURL) ||
                !MFWeChatStableIdentityKeyFileContract(keyURL) ||
                !MFWeChatStableIdentityExcludeKeyFromBackup(keyURL)) {
                return;
            }
            NSData *existingKey = [NSData dataWithContentsOfURL:keyURL];
            if (existingKey.length ==
                    MFWeChatStableIdentityDiagnosticKeyLength) {
                cachedKey = existingKey;
            }
            return;
        }
        if (errno != ENOENT) {
            return;
        }
        struct stat directoryStatus = {0};
        errno = 0;
        BOOL directoryExists = MFWeChatStableIdentityLstatPath(
            directoryURL.path,
            &directoryStatus
        );
        if (!directoryExists && errno != ENOENT) {
            return;
        }
        if (!directoryExists) {
            NSError *directoryError = nil;
            BOOL directoryCreated = [fileManager
                createDirectoryAtURL:directoryURL
          withIntermediateDirectories:NO
                           attributes:@{
                    NSFilePosixPermissions: @0700
                }
                                error:&directoryError];
            if (!directoryCreated || directoryError != nil) {
                return;
            }
        }
        if (!MFWeChatStableIdentityDirectoryContract(directoryURL)) {
            return;
        }

        NSMutableData *newKey = [NSMutableData
            dataWithLength:MFWeChatStableIdentityDiagnosticKeyLength];
        arc4random_buf(newKey.mutableBytes, newKey.length);
        NSError *writeError = nil;
        BOOL written = [newKey writeToURL:keyURL
                                  options:(NSDataWritingAtomic |
                      NSDataWritingFileProtectionCompleteUntilFirstUserAuthentication)
                                    error:&writeError];
        if (!written || writeError != nil) {
            return;
        }
        NSError *attributeError = nil;
        BOOL attributesSet = [fileManager
            setAttributes:@{NSFilePosixPermissions: @0600}
             ofItemAtPath:keyURL.path
                    error:&attributeError];
        if (!attributesSet || attributeError != nil) {
            return;
        }
        if (!MFWeChatStableIdentityKeyFileContract(keyURL) ||
            !MFWeChatStableIdentityExcludeKeyFromBackup(keyURL)) {
            return;
        }
        NSData *persistedKey = [NSData dataWithContentsOfURL:keyURL];
        if (persistedKey.length ==
                MFWeChatStableIdentityDiagnosticKeyLength &&
            [persistedKey isEqualToData:newKey]) {
            cachedKey = persistedKey;
            cachedKeySource =
                MFWeChatStableIdentityDiagnosticKeySourceCreated;
        }
    });
    if (keySource != NULL) {
        *keySource = cachedKeySource ?:
            MFWeChatStableIdentityDiagnosticKeySourceUnavailable;
    }
    return cachedKey;
}

static MFWeChatStableIdentityLengthBucket
MFWeChatStableIdentityLengthBucketForLength(NSUInteger length) {
    if (length == 0) {
        return MFWeChatStableIdentityLengthBucketEmpty;
    }
    if (length <= 16) {
        return MFWeChatStableIdentityLengthBucket1To16;
    }
    if (length <= 32) {
        return MFWeChatStableIdentityLengthBucket17To32;
    }
    if (length <= 64) {
        return MFWeChatStableIdentityLengthBucket33To64;
    }
    if (length <= 128) {
        return MFWeChatStableIdentityLengthBucket65To128;
    }
    return MFWeChatStableIdentityLengthBucket129OrMore;
}

static NSString * _Nullable MFWeChatStableIdentityDiagnosticHMACToken(
    NSString *identifier,
    NSData *key
) {
    NSData *identifierData = [identifier
        dataUsingEncoding:NSUTF8StringEncoding
     allowLossyConversion:NO];
    if (key.length != MFWeChatStableIdentityDiagnosticKeyLength ||
        identifierData == nil) {
        return nil;
    }

    static const uint8_t namespaceBytes[] =
        "meiflow.wechat.stable-identity.diagnostic.v1";
    NSMutableData *message = [NSMutableData
        dataWithBytes:namespaceBytes
               length:sizeof(namespaceBytes)];
    [message appendData:identifierData];

    unsigned char digest[CC_SHA256_DIGEST_LENGTH] = {0};
    CCHmac(kCCHmacAlgSHA256,
           key.bytes,
           key.length,
           message.bytes,
           message.length,
           digest);
    NSMutableString *token = [NSMutableString
        stringWithCapacity:(CC_SHA256_DIGEST_LENGTH * 2)];
    for (NSUInteger index = 0;
         index < CC_SHA256_DIGEST_LENGTH;
         index += 1) {
        [token appendFormat:@"%02x", digest[index]];
    }
    return [token copy];
}

MFWeChatStableIdentityProbeResult *
MFWeChatProbeStableIdentity(id _Nullable conversationObject) {
    if (!NSThread.isMainThread) {
        return MFWeChatStableIdentityProbeFailure(
            MFWeChatStableIdentityProbeReasonWrongExecutionContext);
    }

    NSDictionary<NSString *, id> *info = NSBundle.mainBundle.infoDictionary;
    if (![NSBundle.mainBundle.bundleIdentifier
            isEqualToString:MFWeChatStableIdentityProbeBundleIdentifier] ||
        ![info[@"CFBundleShortVersionString"]
            isEqual:MFWeChatStableIdentityProbeVersion] ||
        ![info[@"CFBundleVersion"]
            isEqual:MFWeChatStableIdentityProbeBuild]) {
        return MFWeChatStableIdentityProbeFailure(
            MFWeChatStableIdentityProbeReasonHostMismatch);
    }

    Class contactClass = NSClassFromString(
        MFWeChatStableIdentityProbeContactClassName);
    Class baseClass = NSClassFromString(
        MFWeChatStableIdentityProbeBaseClassName);
    SEL selector = NSSelectorFromString(
        MFWeChatStableIdentityProbeSelectorName);
    if (contactClass == Nil || baseClass == Nil || selector == NULL) {
        return MFWeChatStableIdentityProbeFailure(
            MFWeChatStableIdentityProbeReasonClassUnavailable);
    }
    if (conversationObject == nil ||
        object_getClass(conversationObject) != contactClass) {
        return MFWeChatStableIdentityProbeFailure(
            MFWeChatStableIdentityProbeReasonReceiverMismatch);
    }
    if (!MFWeChatStableIdentityProbeClassInheritsFromClass(contactClass,
                                                            baseClass)) {
        return MFWeChatStableIdentityProbeFailure(
            MFWeChatStableIdentityProbeReasonInheritanceMismatch);
    }

    Method baseMethod = MFWeChatStableIdentityProbeDirectMethod(baseClass,
                                                                 selector);
    if (baseMethod == NULL) {
        return MFWeChatStableIdentityProbeFailure(
            MFWeChatStableIdentityProbeReasonBaseMethodUnavailable);
    }
    if (MFWeChatStableIdentityProbeDirectMethod(contactClass,
                                                 selector) != NULL) {
        return MFWeChatStableIdentityProbeFailure(
            MFWeChatStableIdentityProbeReasonContactOverridePresent);
    }
    const char *types = method_getTypeEncoding(baseMethod);
    if (types == NULL ||
        strcmp(types, MFWeChatStableIdentityProbeExpectedTypes) != 0) {
        return MFWeChatStableIdentityProbeFailure(
            MFWeChatStableIdentityProbeReasonTypeEncodingMismatch);
    }
    if (method_getNumberOfArguments(baseMethod) !=
            MFWeChatStableIdentityProbeExpectedArgumentCount) {
        return MFWeChatStableIdentityProbeFailure(
            MFWeChatStableIdentityProbeReasonArgumentCountMismatch);
    }

    IMP baseImplementation = method_getImplementation(baseMethod);
    IMP dispatchImplementation = class_getMethodImplementation(contactClass,
                                                                selector);
    if (baseImplementation == NULL || dispatchImplementation == NULL ||
        MFWeChatStableIdentityProbeNormalizedImplementation(
            dispatchImplementation) !=
        MFWeChatStableIdentityProbeNormalizedImplementation(
            baseImplementation)) {
        return MFWeChatStableIdentityProbeFailure(
            MFWeChatStableIdentityProbeReasonImplementationMismatch);
    }
    MFWeChatStableIdentityProbeReason implementationFailure =
        MFWeChatStableIdentityProbeReasonNone;
    if (!MFWeChatStableIdentityProbeImplementationContract(
            dispatchImplementation,
            &implementationFailure)) {
        return MFWeChatStableIdentityProbeFailure(implementationFailure);
    }

    MFWeChatStableIdentityProbeResult *result =
        [MFWeChatStableIdentityProbeResult new];
    result.contractMatched = YES;
    result.resultClassName = @"unavailable";
    result.diagnosticKeySource =
        MFWeChatStableIdentityDiagnosticKeySourceUnavailable;
    result.lengthBucket = MFWeChatStableIdentityLengthBucketUnknown;
    result.privateInvocationPerformed = YES;
    @try {
        id rawValue = ((MFWeChatStableIdentityIMP)(void *)
            dispatchImplementation)(conversationObject, selector);
        result.resultWasNil = rawValue == nil;
        if (rawValue == nil) {
            result.resultClassName = @"nil";
            result.reason = MFWeChatStableIdentityProbeReasonReturnedNil;
            return result;
        }
        Class resultClass = object_getClass(rawValue);
        result.resultClassName = resultClass != Nil ?
            (NSStringFromClass(resultClass) ?: @"unknown") : @"unknown";
        if (![rawValue isKindOfClass:NSString.class]) {
            result.reason =
                MFWeChatStableIdentityProbeReasonReturnedNonString;
            return result;
        }

        NSString *identifier = rawValue;
        result.lengthBucket =
            MFWeChatStableIdentityLengthBucketForLength(identifier.length);
        if (identifier.length == 0) {
            result.reason =
                MFWeChatStableIdentityProbeReasonReturnedEmptyString;
            return result;
        }
        NSData *identifierData = [identifier
            dataUsingEncoding:NSUTF8StringEncoding
         allowLossyConversion:NO];
        if (identifierData == nil) {
            result.reason =
                MFWeChatStableIdentityProbeReasonEncodingUnavailable;
            return result;
        }
        NSString *keySource = nil;
        NSData *diagnosticKey =
            MFWeChatStableIdentityLoadOrCreateDiagnosticKey(&keySource);
        result.diagnosticKeySource = keySource ?:
            MFWeChatStableIdentityDiagnosticKeySourceUnavailable;
        result.diagnosticKeyAvailable = diagnosticKey != nil;
        if (diagnosticKey == nil) {
            result.reason =
                MFWeChatStableIdentityProbeReasonKeyUnavailable;
            return result;
        }
        NSString *token =
            MFWeChatStableIdentityDiagnosticHMACToken(identifier,
                                                       diagnosticKey);
        if (token.length == 0) {
            result.reason =
                MFWeChatStableIdentityProbeReasonEncodingUnavailable;
            return result;
        }
        result.diagnosticHMACToken = token;
        result.identifierAccepted = YES;
        result.reason = MFWeChatStableIdentityProbeReasonNone;
        return result;
    } @catch (__unused NSException *exception) {
        result.reason =
            MFWeChatStableIdentityProbeReasonInvocationException;
        return result;
    }
}

NS_ASSUME_NONNULL_END
