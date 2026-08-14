#import "MFQuickReplyPersistentStore.h"

#include <errno.h>
#include <sys/stat.h>

NSErrorDomain const MFQuickReplyPersistentStoreErrorDomain =
    @"com.xcode.meiflow.quick-reply.persistent-store";

NSUInteger const MFQuickReplyPersistentMaximumSessionCount = 32;
NSUInteger const MFQuickReplyPersistentStableIdentifierLength = 64;

static NSInteger const MFQuickReplyPersistentStoreErrorInvalidArgument = 1;
static NSInteger const MFQuickReplyPersistentStoreErrorFilesystem = 2;
static NSInteger const MFQuickReplyPersistentStoreErrorEncoding = 3;
static NSString * const MFQuickReplyPersistentDirectoryName =
    @"MeiFlowQuickReply";
static NSString * const MFQuickReplyPersistentFileName =
    @"sessions-v1.plist";
static NSUInteger const MFQuickReplyPersistentSchemaVersion = 1;

static NSError *MFQuickReplyPersistentError(NSInteger code,
                                             NSString *description) {
    return [NSError errorWithDomain:MFQuickReplyPersistentStoreErrorDomain
                               code:code
                           userInfo:@{
        NSLocalizedDescriptionKey: description ?: @"Persistent store failure."
    }];
}

static BOOL MFQuickReplyPersistentHexIdentifier(NSString *identifier) {
    if (![identifier isKindOfClass:NSString.class] ||
        identifier.length != MFQuickReplyPersistentStableIdentifierLength ||
        [identifier lengthOfBytesUsingEncoding:NSASCIIStringEncoding] !=
            identifier.length) {
        return NO;
    }
    NSData *ascii = [identifier dataUsingEncoding:NSASCIIStringEncoding];
    const unsigned char *bytes = ascii.bytes;
    for (NSUInteger index = 0; index < ascii.length; index += 1) {
        unsigned char byte = bytes[index];
        if (!((byte >= '0' && byte <= '9') ||
              (byte >= 'a' && byte <= 'f'))) {
            return NO;
        }
    }
    return YES;
}

static BOOL MFQuickReplyPersistentInteger(id value, uint64_t *result) {
    if (![value isKindOfClass:NSNumber.class] ||
        CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID()) {
        return NO;
    }
    CFNumberRef number = (__bridge CFNumberRef)value;
    CFNumberType type = CFNumberGetType(number);
    if (type == kCFNumberFloat32Type || type == kCFNumberFloat64Type ||
        type == kCFNumberFloatType || type == kCFNumberDoubleType ||
        type == kCFNumberCGFloatType) {
        return NO;
    }
    int64_t signedValue = 0;
    if (!CFNumberGetValue(number, kCFNumberSInt64Type, &signedValue) ||
        signedValue < 0) {
        return NO;
    }
    if (result != NULL) {
        *result = (uint64_t)signedValue;
    }
    return YES;
}

static BOOL MFQuickReplyPersistentPath(NSString *path,
                                        mode_t type,
                                        mode_t permissions) {
    struct stat status = {0};
    if (path.length == 0 || lstat(path.fileSystemRepresentation, &status) != 0) {
        return NO;
    }
    return (status.st_mode & S_IFMT) == type &&
        (status.st_mode & 0777) == permissions;
}

static BOOL MFQuickReplyPersistentDirectoryContract(NSURL *url) {
    return url != nil && MFQuickReplyPersistentPath(
        url.path, S_IFDIR, 0700);
}

static BOOL MFQuickReplyPersistentFileContract(NSURL *url) {
    return url != nil && MFQuickReplyPersistentPath(
        url.path, S_IFREG, 0600);
}

static BOOL MFQuickReplyPersistentSetNoBackup(NSURL *url) {
    NSError *error = nil;
    BOOL result = [url setResourceValue:@YES
                                 forKey:NSURLIsExcludedFromBackupKey
                                  error:&error];
    return result && error == nil;
}

@interface MFQuickReplyPersistentSession ()
@property (nonatomic, copy, readwrite) NSString *stableIdentifier;
@property (nonatomic, copy, readwrite) NSData *avatarData;
@property (nonatomic, assign, readwrite) uint64_t activationCount;
@property (nonatomic, assign, readwrite) uint64_t firstObservedSequence;
@property (nonatomic, assign, readwrite) uint64_t lastObservedSequence;
@end

@implementation MFQuickReplyPersistentSession

- (nullable instancetype)initWithStableIdentifier:(NSString *)stableIdentifier
                                        avatarData:(NSData *)avatarData
                                   activationCount:(uint64_t)activationCount
                               firstObservedSequence:(uint64_t)firstObservedSequence
                                lastObservedSequence:(uint64_t)lastObservedSequence {
    if (!MFQuickReplyPersistentHexIdentifier(stableIdentifier) ||
        ![avatarData isKindOfClass:NSData.class] ||
        avatarData.length > MFQuickReplyAvatarByteLimit ||
        firstObservedSequence == 0 ||
        lastObservedSequence < firstObservedSequence) {
        return nil;
    }
    self = [super init];
    if (self != nil) {
        _stableIdentifier = [stableIdentifier copy];
        _avatarData = [avatarData copy];
        _activationCount = activationCount;
        _firstObservedSequence = firstObservedSequence;
        _lastObservedSequence = lastObservedSequence;
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    (void)zone;
    return self;
}

@end

@interface MFQuickReplyPersistentStore ()
@property (nonatomic, copy, readwrite) NSURL *directoryURL;
@property (nonatomic, copy, readwrite) NSURL *fileURL;
@property (nonatomic, strong)
    NSMutableDictionary<NSString *, MFQuickReplyPersistentSession *> *sessionsByIdentifier;
@end

@implementation MFQuickReplyPersistentStore

+ (instancetype)sharedStore {
    static MFQuickReplyPersistentStore *store;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSError *error = nil;
        NSURL *applicationSupportURL = [NSFileManager.defaultManager
            URLForDirectory:NSApplicationSupportDirectory
                   inDomain:NSUserDomainMask
          appropriateForURL:nil
                     create:YES
                      error:&error];
        NSURL *directoryURL = [applicationSupportURL
            URLByAppendingPathComponent:MFQuickReplyPersistentDirectoryName
                             isDirectory:YES];
        store = [[self alloc] initWithDirectoryURL:directoryURL
                                           fileName:MFQuickReplyPersistentFileName];
    });
    return store ?: [[self alloc] initWithDirectoryURL:
        [NSURL fileURLWithPath:@"/private/var/mobile/Library/Application Support/MeiFlowQuickReply"]
                         fileName:MFQuickReplyPersistentFileName];
}

- (nullable instancetype)initWithDirectoryURL:(NSURL *)directoryURL
                                      fileName:(NSString *)fileName {
    if (![directoryURL isFileURL] || fileName.length == 0 ||
        [fileName containsString:@"/"] ||
        ![fileName isEqualToString:MFQuickReplyPersistentFileName]) {
        return nil;
    }
    self = [super init];
    if (self != nil) {
        _directoryURL = [directoryURL copy];
        _fileURL = [directoryURL URLByAppendingPathComponent:fileName
                                                   isDirectory:NO];
        _sessionsByIdentifier = [NSMutableDictionary dictionary];
        [self loadFromDisk];
    }
    return self;
}

- (void)loadFromDisk {
    // A first launch has no directory/file yet; treat that as an empty store.
    // Existing paths must satisfy the strict mode/type contract before read.
    struct stat directoryStatus = {0};
    BOOL directoryExists = lstat(self.directoryURL.path.fileSystemRepresentation,
                                 &directoryStatus) == 0;
    if (!directoryExists && errno == ENOENT) {
        return;
    }
    if (!MFQuickReplyPersistentDirectoryContract(self.directoryURL) ||
        !MFQuickReplyPersistentFileContract(self.fileURL)) {
        return;
    }
    NSData *data = [NSData dataWithContentsOfURL:self.fileURL
                                         options:NSDataReadingMappedIfSafe
                                           error:nil];
    if (data.length == 0 || data.length > 2 * 1024 * 1024) {
        return;
    }
    id propertyList = [NSPropertyListSerialization
        propertyListWithData:data
                     options:NSPropertyListImmutable
                      format:nil
                       error:nil];
    if (![propertyList isKindOfClass:NSDictionary.class]) {
        return;
    }
    NSDictionary *root = propertyList;
    uint64_t schema = 0;
    NSArray *entries = root[@"entries"];
    if (!MFQuickReplyPersistentInteger(root[@"schema"], &schema) ||
        schema != MFQuickReplyPersistentSchemaVersion ||
        ![entries isKindOfClass:NSArray.class] ||
        entries.count > MFQuickReplyPersistentMaximumSessionCount) {
        return;
    }
    NSMutableDictionary *loaded = [NSMutableDictionary dictionary];
    for (id object in entries) {
        if (![object isKindOfClass:NSDictionary.class]) {
            return;
        }
        NSDictionary *entry = object;
        if (entry.count != 5 || entry[@"stableIdentifier"] == nil ||
            entry[@"avatarData"] == nil || entry[@"activationCount"] == nil ||
            entry[@"firstObservedSequence"] == nil ||
            entry[@"lastObservedSequence"] == nil) {
            return;
        }
        uint64_t activationCount = 0;
        uint64_t firstObservedSequence = 0;
        uint64_t lastObservedSequence = 0;
        NSData *avatarData = entry[@"avatarData"];
        if (![avatarData isKindOfClass:NSData.class] ||
            !MFQuickReplyPersistentInteger(entry[@"activationCount"],
                                            &activationCount) ||
            !MFQuickReplyPersistentInteger(entry[@"firstObservedSequence"],
                                            &firstObservedSequence) ||
            !MFQuickReplyPersistentInteger(entry[@"lastObservedSequence"],
                                            &lastObservedSequence)) {
            return;
        }
        MFQuickReplyPersistentSession *session =
            [[MFQuickReplyPersistentSession alloc]
                initWithStableIdentifier:entry[@"stableIdentifier"]
                             avatarData:avatarData
                        activationCount:activationCount
                    firstObservedSequence:firstObservedSequence
                     lastObservedSequence:lastObservedSequence];
        if (session == nil || loaded[session.stableIdentifier] != nil) {
            return;
        }
        loaded[session.stableIdentifier] = session;
    }
    self.sessionsByIdentifier = loaded;
}

- (NSArray<MFQuickReplyPersistentSession *> *)sessions {
    @synchronized (self) {
        NSArray *values = self.sessionsByIdentifier.allValues;
        return [[values sortedArrayUsingComparator:^NSComparisonResult(
            MFQuickReplyPersistentSession *left,
            MFQuickReplyPersistentSession *right
        ) {
            if (left.firstObservedSequence < right.firstObservedSequence) {
                return NSOrderedAscending;
            }
            if (left.firstObservedSequence > right.firstObservedSequence) {
                return NSOrderedDescending;
            }
            return [left.stableIdentifier compare:right.stableIdentifier];
        }] copy];
    }
}

- (nullable MFQuickReplyPersistentSession *)sessionForStableIdentifier:
    (NSString *)stableIdentifier {
    if (!MFQuickReplyPersistentHexIdentifier(stableIdentifier)) {
        return nil;
    }
    @synchronized (self) {
        return [self.sessionsByIdentifier[stableIdentifier] copy];
    }
}

- (BOOL)ensureFilesystem:(NSError **)error {
    NSFileManager *fileManager = NSFileManager.defaultManager;
    if (!MFQuickReplyPersistentDirectoryContract(self.directoryURL)) {
        struct stat status = {0};
        BOOL exists = lstat(self.directoryURL.path.fileSystemRepresentation,
                            &status) == 0;
        if (exists || errno != ENOENT) {
            if (error != NULL) {
                *error = MFQuickReplyPersistentError(
                    MFQuickReplyPersistentStoreErrorFilesystem,
                    @"Persistent store directory has an invalid type or mode."
                );
            }
            return NO;
        }
        NSError *createError = nil;
        if (![fileManager createDirectoryAtURL:self.directoryURL
                    withIntermediateDirectories:YES
                                     attributes:@{
            NSFilePosixPermissions: @0700
        }
                                          error:&createError] ||
            createError != nil ||
            !MFQuickReplyPersistentDirectoryContract(self.directoryURL)) {
            if (error != NULL) {
                *error = createError ?: MFQuickReplyPersistentError(
                    MFQuickReplyPersistentStoreErrorFilesystem,
                    @"Unable to create the persistent store directory."
                );
            }
            return NO;
        }
    }
    return YES;
}

- (BOOL)writeSessions:(NSDictionary<NSString *, MFQuickReplyPersistentSession *> *)sessions
                error:(NSError **)error {
    if (![self ensureFilesystem:error]) {
        return NO;
    }
    NSArray<MFQuickReplyPersistentSession *> *ordered =
        [[sessions.allValues sortedArrayUsingComparator:^NSComparisonResult(
            MFQuickReplyPersistentSession *left,
            MFQuickReplyPersistentSession *right
        ) {
            if (left.firstObservedSequence < right.firstObservedSequence) {
                return NSOrderedAscending;
            }
            if (left.firstObservedSequence > right.firstObservedSequence) {
                return NSOrderedDescending;
            }
            return [left.stableIdentifier compare:right.stableIdentifier];
        }] copy];
    NSMutableArray *entries = [NSMutableArray arrayWithCapacity:ordered.count];
    for (MFQuickReplyPersistentSession *session in ordered) {
        [entries addObject:@{
            @"stableIdentifier": session.stableIdentifier,
            @"avatarData": session.avatarData ?: [NSData data],
            @"activationCount": @(session.activationCount),
            @"firstObservedSequence": @(session.firstObservedSequence),
            @"lastObservedSequence": @(session.lastObservedSequence)
        }];
    }
    NSDictionary *root = @{
        @"schema": @(MFQuickReplyPersistentSchemaVersion),
        @"entries": entries
    };
    NSError *serializationError = nil;
    NSData *data = [NSPropertyListSerialization
        dataWithPropertyList:root
                      format:NSPropertyListBinaryFormat_v1_0
                     options:0
                       error:&serializationError];
    if (serializationError != nil || data.length == 0 ||
        data.length > 2 * 1024 * 1024) {
        if (error != NULL) {
            *error = serializationError ?: MFQuickReplyPersistentError(
                MFQuickReplyPersistentStoreErrorEncoding,
                @"Persistent store encoding exceeded its bound."
            );
        }
        return NO;
    }
    NSError *writeError = nil;
    BOOL written = [data writeToURL:self.fileURL
                            options:(NSDataWritingAtomic |
                                NSDataWritingFileProtectionCompleteUntilFirstUserAuthentication)
                              error:&writeError];
    if (!written || writeError != nil ||
        !MFQuickReplyPersistentFileContract(self.fileURL) ||
        !MFQuickReplyPersistentSetNoBackup(self.fileURL)) {
        // Atomic writes may leave a correctly formed file with an unexpected
        // mode on unusual filesystems; force the contract before accepting it.
        NSError *attributeError = nil;
        [NSFileManager.defaultManager setAttributes:@{
            NSFilePosixPermissions: @0600
        } ofItemAtPath:self.fileURL.path error:&attributeError];
        if (written && attributeError == nil &&
            MFQuickReplyPersistentFileContract(self.fileURL) &&
            MFQuickReplyPersistentSetNoBackup(self.fileURL)) {
            return YES;
        }
        if (error != NULL) {
            *error = writeError ?: attributeError ?: MFQuickReplyPersistentError(
                MFQuickReplyPersistentStoreErrorFilesystem,
                @"Unable to commit the persistent store file."
            );
        }
        return NO;
    }
    return YES;
}

- (BOOL)upsertSession:(MFQuickReplyPersistentSession *)session
                error:(NSError **)error {
    if (session == nil || !MFQuickReplyPersistentHexIdentifier(
            session.stableIdentifier) ||
        session.avatarData.length > MFQuickReplyAvatarByteLimit ||
        session.firstObservedSequence == 0 ||
        session.lastObservedSequence < session.firstObservedSequence) {
        if (error != NULL) {
            *error = MFQuickReplyPersistentError(
                MFQuickReplyPersistentStoreErrorInvalidArgument,
                @"Persistent session value is invalid."
            );
        }
        return NO;
    }
    @synchronized (self) {
        NSMutableDictionary *candidate = [self.sessionsByIdentifier mutableCopy];
        candidate[session.stableIdentifier] = [session copy];
        if (candidate.count > MFQuickReplyPersistentMaximumSessionCount) {
            NSArray *ordered = [candidate.allValues sortedArrayUsingComparator:^NSComparisonResult(
                MFQuickReplyPersistentSession *left,
                MFQuickReplyPersistentSession *right
            ) {
                if (left.activationCount < right.activationCount) {
                    return NSOrderedAscending;
                }
                if (left.activationCount > right.activationCount) {
                    return NSOrderedDescending;
                }
                if (left.lastObservedSequence < right.lastObservedSequence) {
                    return NSOrderedAscending;
                }
                if (left.lastObservedSequence > right.lastObservedSequence) {
                    return NSOrderedDescending;
                }
                return [left.stableIdentifier compare:right.stableIdentifier];
            }];
            while (candidate.count > MFQuickReplyPersistentMaximumSessionCount) {
                MFQuickReplyPersistentSession *evicted = ordered.firstObject;
                if (evicted == nil) {
                    break;
                }
                [candidate removeObjectForKey:evicted.stableIdentifier];
                ordered = [ordered subarrayWithRange:NSMakeRange(1,
                                                                  ordered.count - 1)];
            }
        }
        if (![self writeSessions:candidate error:error]) {
            return NO;
        }
        self.sessionsByIdentifier = candidate;
    }
    return YES;
}

@end
