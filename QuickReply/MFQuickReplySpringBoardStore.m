#import "MFQuickReplySpringBoardStore.h"

#include <errno.h>
#include <sys/stat.h>

NSErrorDomain const MFQuickReplySpringBoardStoreErrorDomain =
    @"com.xcode.meiflow.quick-reply.springboard-store";
NSUInteger const MFQuickReplySpringBoardMaximumRecordCount =
    MFQuickReplySessionCountSafetyLimit;

static NSString * const MFQuickReplySpringBoardDirectoryPath =
    @"/private/var/mobile/Library/Application Support/MeiFlowQuickReplySpringBoard";
static NSString * const MFQuickReplySpringBoardFileName = @"sessions-v2.plist";
static NSString * const MFQuickReplyQQSpringBoardFileName =
    @"sessions-qq-v1.plist";
static NSString * const MFQuickReplyDouyinSpringBoardFileName =
    @"sessions-douyin-v1.plist";
static NSUInteger const MFQuickReplySpringBoardSchemaVersion = 4;
static NSUInteger const MFQuickReplySpringBoardMaximumFileBytes =
    18 * 1024 * 1024;
static NSUInteger const MFQuickReplyMaximumInternalUsernameCharacters = 256;
static NSUInteger const MFQuickReplyMaximumInternalUsernameBytes = 512;
static NSUInteger const MFQuickReplyMaximumNicknameCharacters = 256;
static NSUInteger const MFQuickReplyMaximumNicknameBytes = 1024;

typedef NS_ENUM(NSInteger, MFQuickReplySpringBoardStoreErrorCode) {
    MFQuickReplySpringBoardStoreErrorInvalidArgument = 1,
    MFQuickReplySpringBoardStoreErrorFilesystem = 2,
    MFQuickReplySpringBoardStoreErrorEncoding = 3,
};

static NSError *MFQuickReplySpringBoardError(
    MFQuickReplySpringBoardStoreErrorCode code,
    NSString *description
) {
    return [NSError errorWithDomain:MFQuickReplySpringBoardStoreErrorDomain
                               code:code
                           userInfo:@{
        NSLocalizedDescriptionKey: description ?: @"SpringBoard store failure."
    }];
}

static BOOL MFQuickReplySpringBoardReadInteger(id value, uint64_t *result) {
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

static BOOL MFQuickReplySpringBoardIsBoolean(id value) {
    return value != nil &&
        CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID();
}

static BOOL MFQuickReplySpringBoardUUID(id value) {
    return [value isKindOfClass:NSString.class] &&
        [(NSString *)value length] == 36 &&
        [[NSUUID alloc] initWithUUIDString:value] != nil;
}

static BOOL MFQuickReplySpringBoardBoundedString(
    id value,
    BOOL allowEmpty,
    NSUInteger maximumCharacters,
    NSUInteger maximumBytes
) {
    if (![value isKindOfClass:NSString.class]) {
        return NO;
    }
    NSString *string = value;
    if ((!allowEmpty && string.length == 0) ||
        string.length > maximumCharacters ||
        [string lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > maximumBytes) {
        return NO;
    }
    __block BOOL valid = YES;
    [string enumerateSubstringsInRange:NSMakeRange(0, string.length)
                               options:NSStringEnumerationByComposedCharacterSequences
                            usingBlock:^(NSString *substring,
                                         NSRange substringRange,
                                         NSRange enclosingRange,
                                         BOOL *stop) {
        (void)substringRange;
        (void)enclosingRange;
        if ([substring rangeOfCharacterFromSet:
                NSCharacterSet.controlCharacterSet].location != NSNotFound) {
            valid = NO;
            *stop = YES;
        }
    }];
    return valid;
}

static BOOL MFQuickReplySpringBoardInternalUsername(id value) {
    return MFQuickReplySpringBoardBoundedString(
        value,
        NO,
        MFQuickReplyMaximumInternalUsernameCharacters,
        MFQuickReplyMaximumInternalUsernameBytes
    );
}

static BOOL MFQuickReplySpringBoardNickname(id value) {
    return MFQuickReplySpringBoardBoundedString(
        value,
        YES,
        MFQuickReplyMaximumNicknameCharacters,
        MFQuickReplyMaximumNicknameBytes
    );
}

static BOOL MFQuickReplySpringBoardPath(
    NSString *path,
    mode_t type,
    mode_t permissions
) {
    struct stat status = {0};
    return path.length > 0 &&
        lstat(path.fileSystemRepresentation, &status) == 0 &&
        (status.st_mode & S_IFMT) == type &&
        (status.st_mode & 0777) == permissions;
}

static BOOL MFQuickReplySpringBoardDirectoryContract(NSURL *url) {
    return url != nil && MFQuickReplySpringBoardPath(url.path, S_IFDIR, 0700);
}

static BOOL MFQuickReplySpringBoardFileContract(NSURL *url) {
    return url != nil && MFQuickReplySpringBoardPath(url.path, S_IFREG, 0600);
}

static BOOL MFQuickReplySpringBoardSetNoBackup(NSURL *url) {
    NSError *error = nil;
    BOOL result = [url setResourceValue:@YES
                                 forKey:NSURLIsExcludedFromBackupKey
                                  error:&error];
    return result && error == nil;
}

static BOOL MFQuickReplySpringBoardStoreRequiresAvatarVerification(
    NSURL *fileURL
) {
    NSString *name = fileURL.lastPathComponent;
    return [name isEqualToString:MFQuickReplyQQSpringBoardFileName] ||
        [name isEqualToString:MFQuickReplyDouyinSpringBoardFileName];
}

@interface MFQuickReplySpringBoardRecord ()
@property (nonatomic, copy, readwrite) NSString *opaqueHandle;
@property (nonatomic, copy, readwrite) NSString *internalUsername;
@property (nonatomic, copy, readwrite) NSString *nickname;
@property (nonatomic, copy, readwrite) NSData *avatarData;
@property (nonatomic, assign, readwrite) uint64_t activationCount;
@property (nonatomic, assign, readwrite) uint64_t createdOrder;
@property (nonatomic, assign, readwrite) BOOL avatarVerified;
@property (nonatomic, assign, readwrite) BOOL hasUnread;
- (nullable instancetype)initWithOpaqueHandle:(NSString *)opaqueHandle
                             internalUsername:(NSString *)internalUsername
                                     nickname:(NSString *)nickname
                                   avatarData:(NSData *)avatarData
                              activationCount:(uint64_t)activationCount
                                 createdOrder:(uint64_t)createdOrder
                              avatarVerified:(BOOL)avatarVerified
                                    hasUnread:(BOOL)hasUnread;
@end

@implementation MFQuickReplySpringBoardRecord

- (nullable instancetype)initWithOpaqueHandle:(NSString *)opaqueHandle
                             internalUsername:(NSString *)internalUsername
                                     nickname:(NSString *)nickname
                                   avatarData:(NSData *)avatarData
                              activationCount:(uint64_t)activationCount
                                 createdOrder:(uint64_t)createdOrder
                              avatarVerified:(BOOL)avatarVerified
                                    hasUnread:(BOOL)hasUnread {
    if (!MFQuickReplySpringBoardUUID(opaqueHandle) ||
        !MFQuickReplySpringBoardInternalUsername(internalUsername) ||
        !MFQuickReplySpringBoardNickname(nickname) ||
        ![avatarData isKindOfClass:NSData.class] ||
        avatarData.length == 0 ||
        avatarData.length > MFQuickReplyAvatarByteLimit ||
        createdOrder == 0) {
        return nil;
    }
    self = [super init];
    if (self != nil) {
        _opaqueHandle = [opaqueHandle copy];
        _internalUsername = [internalUsername copy];
        _nickname = [nickname copy];
        _avatarData = [avatarData copy];
        _activationCount = activationCount;
        _createdOrder = createdOrder;
        _avatarVerified = avatarVerified;
        _hasUnread = hasUnread;
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    (void)zone;
    return self;
}

@end

@interface MFQuickReplySpringBoardStore ()
@property (nonatomic, copy, readwrite) NSURL *directoryURL;
@property (nonatomic, copy, readwrite) NSURL *fileURL;
@property (nonatomic, strong)
    NSMutableDictionary<NSString *, MFQuickReplySpringBoardRecord *> *recordsByUsername;
@property (nonatomic, assign) uint64_t nextCreatedOrder;
- (nullable NSArray<MFQuickReplySpringBoardRecord *> *)applyValues:
    (NSArray<NSDictionary<NSString *, id> *> *)values
    replacingAll:(BOOL)replacingAll
    preservingOpaqueHandles:(NSSet<NSString *> *)preservingOpaqueHandles
    error:(NSError * _Nullable * _Nullable)error;
@end

@implementation MFQuickReplySpringBoardStore

+ (nullable NSString *)fileNameForPlatformBundleIdentifier:
        (NSString *)bundleIdentifier {
    if ([bundleIdentifier isEqualToString:@"com.tencent.xin"]) {
        return MFQuickReplySpringBoardFileName;
    }
    if ([bundleIdentifier isEqualToString:@"com.tencent.mqq"]) {
        return MFQuickReplyQQSpringBoardFileName;
    }
    if ([bundleIdentifier isEqualToString:
            @"com.ss.iphone.ugc.Aweme"]) {
        return MFQuickReplyDouyinSpringBoardFileName;
    }
    return nil;
}

+ (instancetype)sharedStore {
    static MFQuickReplySpringBoardStore *store;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSURL *directoryURL = [NSURL fileURLWithPath:
            MFQuickReplySpringBoardDirectoryPath isDirectory:YES];
        store = [[self alloc] initWithDirectoryURL:directoryURL
                                          fileName:MFQuickReplySpringBoardFileName];
    });
    return store;
}

+ (nullable instancetype)storeForPlatformBundleIdentifier:
        (NSString *)bundleIdentifier {
    NSString *fileName = [self fileNameForPlatformBundleIdentifier:
        bundleIdentifier];
    if (fileName.length == 0) {
        return nil;
    }
    if ([bundleIdentifier isEqualToString:@"com.tencent.xin"]) {
        return [self sharedStore];
    }
    static NSMutableDictionary<NSString *, MFQuickReplySpringBoardStore *>
        *stores;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        stores = [NSMutableDictionary dictionary];
    });
    @synchronized (stores) {
        MFQuickReplySpringBoardStore *store = stores[bundleIdentifier];
        if (store == nil) {
            NSURL *directoryURL = [NSURL fileURLWithPath:
                MFQuickReplySpringBoardDirectoryPath isDirectory:YES];
            store = [[self alloc] initWithDirectoryURL:directoryURL
                                               fileName:fileName];
            if (store != nil) {
                stores[bundleIdentifier] = store;
            }
        }
        return store;
    }
}

- (nullable instancetype)initWithDirectoryURL:(NSURL *)directoryURL
                                      fileName:(NSString *)fileName {
    NSSet<NSString *> *allowedFileNames = [NSSet setWithObjects:
        MFQuickReplySpringBoardFileName,
        MFQuickReplyQQSpringBoardFileName,
        MFQuickReplyDouyinSpringBoardFileName,
        nil];
    if (![directoryURL isFileURL] ||
        ![allowedFileNames containsObject:fileName]) {
        return nil;
    }
    self = [super init];
    if (self != nil) {
        _directoryURL = [directoryURL copy];
        _fileURL = [directoryURL URLByAppendingPathComponent:fileName
                                                   isDirectory:NO];
        _recordsByUsername = [NSMutableDictionary dictionary];
        _nextCreatedOrder = 1;
        [self loadFromDisk];
    }
    return self;
}

- (void)loadFromDisk {
    struct stat directoryStatus = {0};
    BOOL directoryExists = lstat(
        self.directoryURL.path.fileSystemRepresentation,
        &directoryStatus
    ) == 0;
    if (!directoryExists && errno == ENOENT) {
        return;
    }
    if (!MFQuickReplySpringBoardDirectoryContract(self.directoryURL) ||
        !MFQuickReplySpringBoardFileContract(self.fileURL)) {
        return;
    }
    NSData *data = [NSData dataWithContentsOfURL:self.fileURL
                                         options:NSDataReadingMappedIfSafe
                                           error:nil];
    if (data.length == 0 ||
        data.length > MFQuickReplySpringBoardMaximumFileBytes) {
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
    uint64_t nextCreatedOrder = 0;
    NSArray *entries = root[@"entries"];
    if (root.count != 3 ||
        !MFQuickReplySpringBoardReadInteger(root[@"schema"], &schema) ||
        (schema != 2 && schema != 3 &&
         schema != MFQuickReplySpringBoardSchemaVersion) ||
        !MFQuickReplySpringBoardReadInteger(
            root[@"nextCreatedOrder"],
            &nextCreatedOrder
        ) || nextCreatedOrder == 0 ||
        ![entries isKindOfClass:NSArray.class] ||
        entries.count > MFQuickReplySpringBoardMaximumRecordCount) {
        return;
    }

    NSMutableDictionary *loaded = [NSMutableDictionary dictionary];
    NSMutableSet<NSString *> *handles = [NSMutableSet set];
    uint64_t highestCreatedOrder = 0;
    for (id object in entries) {
        if (![object isKindOfClass:NSDictionary.class]) {
            return;
        }
        NSDictionary *entry = object;
        BOOL carriesUnreadState = schema >= 3;
        BOOL carriesAvatarVerification =
            schema == MFQuickReplySpringBoardSchemaVersion;
        NSUInteger expectedEntryCount = 6 +
            (carriesUnreadState ? 1 : 0) +
            (carriesAvatarVerification ? 1 : 0);
        if (entry.count != expectedEntryCount ||
            entry[@"opaqueHandle"] == nil ||
            entry[@"internalUsername"] == nil || entry[@"nickname"] == nil ||
            entry[@"avatarData"] == nil || entry[@"activationCount"] == nil ||
            entry[@"createdOrder"] == nil ||
            (carriesUnreadState &&
                !MFQuickReplySpringBoardIsBoolean(entry[@"hasUnread"])) ||
            (carriesAvatarVerification &&
                !MFQuickReplySpringBoardIsBoolean(
                    entry[@"avatarVerified"]))) {
            return;
        }
        uint64_t activationCount = 0;
        uint64_t createdOrder = 0;
        if (!MFQuickReplySpringBoardReadInteger(
                entry[@"activationCount"],
                &activationCount
            ) ||
            !MFQuickReplySpringBoardReadInteger(
                entry[@"createdOrder"],
                &createdOrder
            )) {
            return;
        }
        MFQuickReplySpringBoardRecord *record =
            [[MFQuickReplySpringBoardRecord alloc]
                initWithOpaqueHandle:entry[@"opaqueHandle"]
                internalUsername:entry[@"internalUsername"]
                nickname:entry[@"nickname"]
                avatarData:entry[@"avatarData"]
                activationCount:activationCount
                createdOrder:createdOrder
                avatarVerified:carriesAvatarVerification ?
                    [entry[@"avatarVerified"] boolValue] :
                    !MFQuickReplySpringBoardStoreRequiresAvatarVerification(
                        self.fileURL)
                hasUnread:carriesUnreadState ?
                    [entry[@"hasUnread"] boolValue] : NO];
        if (record == nil || loaded[record.internalUsername] != nil ||
            [handles containsObject:record.opaqueHandle]) {
            return;
        }
        loaded[record.internalUsername] = record;
        [handles addObject:record.opaqueHandle];
        highestCreatedOrder = MAX(highestCreatedOrder, record.createdOrder);
    }
    if (nextCreatedOrder <= highestCreatedOrder) {
        return;
    }
    self.recordsByUsername = loaded;
    self.nextCreatedOrder = nextCreatedOrder;
}

- (NSArray<MFQuickReplySpringBoardRecord *> *)records {
    @synchronized (self) {
        return [[self.recordsByUsername.allValues
            sortedArrayUsingComparator:^NSComparisonResult(
                MFQuickReplySpringBoardRecord *left,
                MFQuickReplySpringBoardRecord *right
            ) {
                if (left.createdOrder < right.createdOrder) {
                    return NSOrderedAscending;
                }
                if (left.createdOrder > right.createdOrder) {
                    return NSOrderedDescending;
                }
                return [left.opaqueHandle compare:right.opaqueHandle];
            }] copy];
    }
}

- (nullable MFQuickReplySpringBoardRecord *)recordForInternalUsername:
    (NSString *)internalUsername {
    if (!MFQuickReplySpringBoardInternalUsername(internalUsername)) {
        return nil;
    }
    @synchronized (self) {
        return [self.recordsByUsername[internalUsername] copy];
    }
}

- (nullable MFQuickReplySpringBoardRecord *)recordForOpaqueHandle:
    (NSString *)opaqueHandle {
    if (!MFQuickReplySpringBoardUUID(opaqueHandle)) {
        return nil;
    }
    @synchronized (self) {
        for (MFQuickReplySpringBoardRecord *record in
                self.recordsByUsername.allValues) {
            if ([record.opaqueHandle isEqualToString:opaqueHandle]) {
                return [record copy];
            }
        }
    }
    return nil;
}

- (BOOL)ensureFilesystem:(NSError **)error {
    if (MFQuickReplySpringBoardDirectoryContract(self.directoryURL)) {
        return YES;
    }
    struct stat status = {0};
    BOOL exists = lstat(self.directoryURL.path.fileSystemRepresentation,
                        &status) == 0;
    if (exists || errno != ENOENT) {
        if (error != NULL) {
            *error = MFQuickReplySpringBoardError(
                MFQuickReplySpringBoardStoreErrorFilesystem,
                @"SpringBoard store directory has an invalid type or mode."
            );
        }
        return NO;
    }
    NSError *createError = nil;
    BOOL created = [NSFileManager.defaultManager
        createDirectoryAtURL:self.directoryURL
        withIntermediateDirectories:YES
        attributes:@{NSFilePosixPermissions: @0700}
        error:&createError];
    if (!created || createError != nil ||
        !MFQuickReplySpringBoardDirectoryContract(self.directoryURL) ||
        !MFQuickReplySpringBoardSetNoBackup(self.directoryURL)) {
        if (error != NULL) {
            *error = createError ?: MFQuickReplySpringBoardError(
                MFQuickReplySpringBoardStoreErrorFilesystem,
                @"Unable to create the SpringBoard store directory."
            );
        }
        return NO;
    }
    return YES;
}

- (BOOL)writeRecords:
    (NSDictionary<NSString *, MFQuickReplySpringBoardRecord *> *)records
    nextCreatedOrder:(uint64_t)nextCreatedOrder
    error:(NSError **)error {
    if (![self ensureFilesystem:error]) {
        return NO;
    }
    NSArray<MFQuickReplySpringBoardRecord *> *ordered =
        [records.allValues sortedArrayUsingComparator:^NSComparisonResult(
            MFQuickReplySpringBoardRecord *left,
            MFQuickReplySpringBoardRecord *right
        ) {
            if (left.createdOrder < right.createdOrder) {
                return NSOrderedAscending;
            }
            if (left.createdOrder > right.createdOrder) {
                return NSOrderedDescending;
            }
            return [left.opaqueHandle compare:right.opaqueHandle];
        }];
    NSMutableArray *entries = [NSMutableArray arrayWithCapacity:ordered.count];
    for (MFQuickReplySpringBoardRecord *record in ordered) {
        [entries addObject:@{
            @"opaqueHandle": record.opaqueHandle,
            @"internalUsername": record.internalUsername,
            @"nickname": record.nickname,
            @"avatarData": record.avatarData,
            @"activationCount": @(record.activationCount),
            @"createdOrder": @(record.createdOrder),
            @"avatarVerified": @(record.avatarVerified),
            @"hasUnread": @(record.hasUnread)
        }];
    }
    NSDictionary *root = @{
        @"schema": @(MFQuickReplySpringBoardSchemaVersion),
        @"nextCreatedOrder": @(nextCreatedOrder),
        @"entries": entries
    };
    NSError *serializationError = nil;
    NSData *data = [NSPropertyListSerialization
        dataWithPropertyList:root
                      format:NSPropertyListBinaryFormat_v1_0
                     options:0
                       error:&serializationError];
    if (serializationError != nil || data.length == 0 ||
        data.length > MFQuickReplySpringBoardMaximumFileBytes) {
        if (error != NULL) {
            *error = serializationError ?: MFQuickReplySpringBoardError(
                MFQuickReplySpringBoardStoreErrorEncoding,
                @"SpringBoard store encoding exceeded its bound."
            );
        }
        return NO;
    }
    NSError *writeError = nil;
    BOOL written = [data writeToURL:self.fileURL
                            options:(NSDataWritingAtomic |
                                NSDataWritingFileProtectionCompleteUntilFirstUserAuthentication)
                              error:&writeError];
    NSError *attributeError = nil;
    if (written) {
        [NSFileManager.defaultManager setAttributes:@{
            NSFilePosixPermissions: @0600
        } ofItemAtPath:self.fileURL.path error:&attributeError];
    }
    if (!written || writeError != nil || attributeError != nil ||
        !MFQuickReplySpringBoardFileContract(self.fileURL) ||
        !MFQuickReplySpringBoardSetNoBackup(self.fileURL)) {
        if (error != NULL) {
            *error = writeError ?: attributeError ?: MFQuickReplySpringBoardError(
                MFQuickReplySpringBoardStoreErrorFilesystem,
                @"Unable to commit the SpringBoard store file."
            );
        }
        return NO;
    }
    return YES;
}

- (nullable MFQuickReplySpringBoardRecord *)upsertInternalUsername:
    (NSString *)internalUsername
    nickname:(NSString *)nickname
    avatarData:(NSData *)avatarData
    activationCount:(uint64_t)activationCount
    error:(NSError **)error {
    NSArray<MFQuickReplySpringBoardRecord *> *records = [self upsertValues:@[@{
        @"internalUsername": internalUsername ?: @"",
        @"nickname": nickname ?: @"",
        @"avatarData": avatarData ?: [NSData data],
        @"activationCount": @(activationCount)
    }] error:error];
    return records.firstObject;
}

- (nullable NSArray<MFQuickReplySpringBoardRecord *> *)upsertValues:
    (NSArray<NSDictionary<NSString *, id> *> *)values
    error:(NSError **)error {
    return [self applyValues:values
                replacingAll:NO
     preservingOpaqueHandles:[NSSet set]
                       error:error];
}

- (nullable NSArray<MFQuickReplySpringBoardRecord *> *)replaceValues:
    (NSArray<NSDictionary<NSString *, id> *> *)values
    error:(NSError **)error {
    return [self replaceValues:values
       preservingOpaqueHandles:[NSSet set]
                         error:error];
}

- (nullable NSArray<MFQuickReplySpringBoardRecord *> *)replaceValues:
    (NSArray<NSDictionary<NSString *, id> *> *)values
    preservingOpaqueHandles:(NSSet<NSString *> *)preservingOpaqueHandles
    error:(NSError **)error {
    return [self applyValues:values
                replacingAll:YES
     preservingOpaqueHandles:preservingOpaqueHandles
                       error:error];
}

- (nullable NSArray<MFQuickReplySpringBoardRecord *> *)applyValues:
    (NSArray<NSDictionary<NSString *, id> *> *)values
    replacingAll:(BOOL)replacingAll
    preservingOpaqueHandles:(NSSet<NSString *> *)preservingOpaqueHandles
    error:(NSError **)error {
    if (![values isKindOfClass:NSArray.class] ||
        values.count == 0 ||
        values.count > MFQuickReplySpringBoardMaximumRecordCount ||
        ![preservingOpaqueHandles isKindOfClass:NSSet.class] ||
        preservingOpaqueHandles.count >
            MFQuickReplySpringBoardMaximumRecordCount) {
        if (error != NULL) {
            *error = MFQuickReplySpringBoardError(
                MFQuickReplySpringBoardStoreErrorInvalidArgument,
                @"SpringBoard record batch is invalid."
            );
        }
        return nil;
    }

    for (id handle in preservingOpaqueHandles) {
        if (!MFQuickReplySpringBoardUUID(handle)) {
            if (error != NULL) {
                *error = MFQuickReplySpringBoardError(
                    MFQuickReplySpringBoardStoreErrorInvalidArgument,
                    @"SpringBoard preserved handle set is invalid."
                );
            }
            return nil;
        }
    }

    NSMutableSet<NSString *> *incomingUsernames = [NSMutableSet set];
    for (id object in values) {
        if (![object isKindOfClass:NSDictionary.class]) {
            if (error != NULL) {
                *error = MFQuickReplySpringBoardError(
                    MFQuickReplySpringBoardStoreErrorInvalidArgument,
                    @"SpringBoard record value is invalid."
                );
            }
            return nil;
        }
        NSDictionary<NSString *, id> *value = object;
        uint64_t ignoredActivationCount = 0;
        NSString *username = value[@"internalUsername"];
        NSData *avatar = value[@"avatarData"];
        BOOL carriesUnreadState = value[@"hasUnread"] != nil ||
            value[@"unreadStateKnown"] != nil;
        BOOL carriesAvatarVerification =
            value[@"avatarVerified"] != nil;
        NSUInteger expectedValueCount = 4 +
            (carriesUnreadState ? 2 : 0) +
            (carriesAvatarVerification ? 1 : 0);
        if (value.count != expectedValueCount ||
            !MFQuickReplySpringBoardInternalUsername(username) ||
            !MFQuickReplySpringBoardNickname(value[@"nickname"]) ||
            ![avatar isKindOfClass:NSData.class] || avatar.length == 0 ||
            avatar.length > MFQuickReplyAvatarByteLimit ||
            !MFQuickReplySpringBoardReadInteger(
                value[@"activationCount"],
                &ignoredActivationCount
            ) ||
            (carriesUnreadState &&
                (!MFQuickReplySpringBoardIsBoolean(value[@"hasUnread"]) ||
                 !MFQuickReplySpringBoardIsBoolean(
                    value[@"unreadStateKnown"]))) ||
            (carriesAvatarVerification &&
                !MFQuickReplySpringBoardIsBoolean(
                    value[@"avatarVerified"])) ||
            [incomingUsernames containsObject:username]) {
            if (error != NULL) {
                *error = MFQuickReplySpringBoardError(
                    MFQuickReplySpringBoardStoreErrorInvalidArgument,
                    @"SpringBoard record value is invalid."
                );
            }
            return nil;
        }
        [incomingUsernames addObject:username];
    }

    @synchronized (self) {
        NSMutableDictionary *candidate = nil;
        if (!replacingAll) {
            candidate = [self.recordsByUsername mutableCopy];
        } else {
            candidate = [NSMutableDictionary dictionary];
            for (MFQuickReplySpringBoardRecord *record in
                    self.recordsByUsername.allValues) {
                if ([preservingOpaqueHandles
                        containsObject:record.opaqueHandle]) {
                    candidate[record.internalUsername] = record;
                }
            }
        }
        uint64_t nextCreatedOrder = self.nextCreatedOrder;
        NSMutableArray<NSString *> *requestedOrder =
            [NSMutableArray arrayWithCapacity:values.count];
        for (NSDictionary<NSString *, id> *value in values) {
            NSString *internalUsername = value[@"internalUsername"];
            MFQuickReplySpringBoardRecord *existing =
                self.recordsByUsername[internalUsername];
            NSString *handle = existing.opaqueHandle ?: NSUUID.UUID.UUIDString;
            uint64_t createdOrder = existing != nil ? existing.createdOrder :
                nextCreatedOrder++;
            uint64_t activationCount = 0;
            MFQuickReplySpringBoardReadInteger(
                value[@"activationCount"],
                &activationCount
            );
            BOOL carriesUnreadState = value[@"hasUnread"] != nil &&
                value[@"unreadStateKnown"] != nil;
            BOOL unreadStateKnown = carriesUnreadState &&
                [value[@"unreadStateKnown"] boolValue];
            BOOL hasUnread = unreadStateKnown ?
                [value[@"hasUnread"] boolValue] : existing.hasUnread;
            BOOL avatarVerified = value[@"avatarVerified"] != nil ?
                [value[@"avatarVerified"] boolValue] :
                (existing != nil ? existing.avatarVerified :
                    !MFQuickReplySpringBoardStoreRequiresAvatarVerification(
                        self.fileURL));
            MFQuickReplySpringBoardRecord *record =
                [[MFQuickReplySpringBoardRecord alloc]
                    initWithOpaqueHandle:handle
                    internalUsername:internalUsername
                    nickname:value[@"nickname"]
                    avatarData:value[@"avatarData"]
                    activationCount:MAX(existing.activationCount,
                                        activationCount)
                    createdOrder:createdOrder
                    avatarVerified:avatarVerified
                    hasUnread:hasUnread];
            if (record == nil) {
                if (error != NULL) {
                    *error = MFQuickReplySpringBoardError(
                        MFQuickReplySpringBoardStoreErrorInvalidArgument,
                        @"SpringBoard record construction failed."
                    );
                }
                return nil;
            }
            candidate[internalUsername] = record;
            [requestedOrder addObject:internalUsername];
        }
        if (replacingAll && candidate.count >
                MFQuickReplySpringBoardMaximumRecordCount) {
            if (error != NULL) {
                *error = MFQuickReplySpringBoardError(
                    MFQuickReplySpringBoardStoreErrorInvalidArgument,
                    @"Preserved records exceed the complete inventory bound."
                );
            }
            return nil;
        }
        if (!replacingAll && candidate.count >
                MFQuickReplySpringBoardMaximumRecordCount) {
            NSArray *evictionOrder = [candidate.allValues
                sortedArrayUsingComparator:^NSComparisonResult(
                    MFQuickReplySpringBoardRecord *left,
                    MFQuickReplySpringBoardRecord *right
                ) {
                    if (left.activationCount < right.activationCount) {
                        return NSOrderedAscending;
                    }
                    if (left.activationCount > right.activationCount) {
                        return NSOrderedDescending;
                    }
                    if (left.createdOrder < right.createdOrder) {
                        return NSOrderedAscending;
                    }
                    if (left.createdOrder > right.createdOrder) {
                        return NSOrderedDescending;
                    }
                    return [left.opaqueHandle compare:right.opaqueHandle];
                }];
            NSUInteger evictionIndex = 0;
            while (candidate.count > MFQuickReplySpringBoardMaximumRecordCount &&
                   evictionIndex < evictionOrder.count) {
                MFQuickReplySpringBoardRecord *victim =
                    evictionOrder[evictionIndex++];
                [candidate removeObjectForKey:victim.internalUsername];
            }
        }
        if (![self writeRecords:candidate
                nextCreatedOrder:nextCreatedOrder
                error:error]) {
            return nil;
        }
        self.recordsByUsername = candidate;
        self.nextCreatedOrder = nextCreatedOrder;
        NSMutableArray<MFQuickReplySpringBoardRecord *> *accepted =
            [NSMutableArray arrayWithCapacity:requestedOrder.count];
        for (NSString *username in requestedOrder) {
            MFQuickReplySpringBoardRecord *record =
                self.recordsByUsername[username];
            if (record != nil) {
                [accepted addObject:[record copy]];
            }
        }
        return [accepted copy];
    }
}

- (BOOL)clearAllRecords:(NSError **)error {
    @synchronized (self) {
        if (![self writeRecords:@{}
                nextCreatedOrder:self.nextCreatedOrder
                error:error]) {
            return NO;
        }
        self.recordsByUsername = [NSMutableDictionary dictionary];
        return YES;
    }
}

- (BOOL)mergeActivationCountsByOpaqueHandle:
    (NSDictionary<NSString *, NSNumber *> *)activationCounts
    error:(NSError **)error {
    if (![activationCounts isKindOfClass:NSDictionary.class] ||
        activationCounts.count > MFQuickReplySpringBoardMaximumRecordCount) {
        if (error != NULL) {
            *error = MFQuickReplySpringBoardError(
                MFQuickReplySpringBoardStoreErrorInvalidArgument,
                @"SpringBoard activity counter batch is invalid."
            );
        }
        return NO;
    }
    for (id handle in activationCounts) {
        uint64_t ignoredCount = 0;
        if (!MFQuickReplySpringBoardUUID(handle) ||
            !MFQuickReplySpringBoardReadInteger(
                activationCounts[handle],
                &ignoredCount
            )) {
            if (error != NULL) {
                *error = MFQuickReplySpringBoardError(
                    MFQuickReplySpringBoardStoreErrorInvalidArgument,
                    @"SpringBoard activity counter value is invalid."
                );
            }
            return NO;
        }
    }

    @synchronized (self) {
        NSMutableDictionary<NSString *, MFQuickReplySpringBoardRecord *>
            *recordsByHandle = [NSMutableDictionary dictionaryWithCapacity:
                self.recordsByUsername.count];
        for (MFQuickReplySpringBoardRecord *record in
                self.recordsByUsername.allValues) {
            recordsByHandle[record.opaqueHandle] = record;
        }
        for (NSString *handle in activationCounts) {
            if (recordsByHandle[handle] == nil) {
                if (error != NULL) {
                    *error = MFQuickReplySpringBoardError(
                        MFQuickReplySpringBoardStoreErrorInvalidArgument,
                        @"SpringBoard activity counter handle is unknown."
                    );
                }
                return NO;
            }
        }

        NSMutableDictionary *candidate = [self.recordsByUsername mutableCopy];
        BOOL changed = NO;
        for (NSString *handle in activationCounts) {
            MFQuickReplySpringBoardRecord *existing = recordsByHandle[handle];
            uint64_t incomingCount = 0;
            MFQuickReplySpringBoardReadInteger(
                activationCounts[handle],
                &incomingCount
            );
            if (incomingCount <= existing.activationCount) {
                continue;
            }
            MFQuickReplySpringBoardRecord *updated =
                [[MFQuickReplySpringBoardRecord alloc]
                    initWithOpaqueHandle:existing.opaqueHandle
                    internalUsername:existing.internalUsername
                    nickname:existing.nickname
                    avatarData:existing.avatarData
                    activationCount:incomingCount
                    createdOrder:existing.createdOrder
                    avatarVerified:existing.avatarVerified
                    hasUnread:existing.hasUnread];
            if (updated == nil) {
                if (error != NULL) {
                    *error = MFQuickReplySpringBoardError(
                        MFQuickReplySpringBoardStoreErrorInvalidArgument,
                        @"SpringBoard activity record construction failed."
                    );
                }
                return NO;
            }
            candidate[updated.internalUsername] = updated;
            changed = YES;
        }
        if (!changed) {
            return YES;
        }
        if (![self writeRecords:candidate
                nextCreatedOrder:self.nextCreatedOrder
                error:error]) {
            return NO;
        }
        self.recordsByUsername = candidate;
        return YES;
    }
}

- (BOOL)setUnreadState:(BOOL)hasUnread
       forOpaqueHandle:(NSString *)opaqueHandle
                 error:(NSError **)error {
    if (!MFQuickReplySpringBoardUUID(opaqueHandle)) {
        if (error != NULL) {
            *error = MFQuickReplySpringBoardError(
                MFQuickReplySpringBoardStoreErrorInvalidArgument,
                @"SpringBoard unread handle is invalid."
            );
        }
        return NO;
    }
    return [self setUnreadStatesByOpaqueHandle:@{
        opaqueHandle: @(hasUnread)
    } error:error];
}

- (BOOL)setUnreadStatesByOpaqueHandle:
        (NSDictionary<NSString *, NSNumber *> *)unreadStates
                                      error:(NSError **)error {
    if (![unreadStates isKindOfClass:NSDictionary.class] ||
        unreadStates.count == 0 ||
        unreadStates.count > MFQuickReplySpringBoardMaximumRecordCount) {
        if (error != NULL) {
            *error = MFQuickReplySpringBoardError(
                MFQuickReplySpringBoardStoreErrorInvalidArgument,
                @"SpringBoard unread batch is invalid."
            );
        }
        return NO;
    }
    for (id handle in unreadStates) {
        id unreadValue = unreadStates[handle];
        if (!MFQuickReplySpringBoardUUID(handle) ||
            !MFQuickReplySpringBoardIsBoolean(unreadValue)) {
            if (error != NULL) {
                *error = MFQuickReplySpringBoardError(
                    MFQuickReplySpringBoardStoreErrorInvalidArgument,
                    @"SpringBoard unread batch entry is invalid."
                );
            }
            return NO;
        }
    }
    @synchronized (self) {
        NSMutableDictionary<NSString *, MFQuickReplySpringBoardRecord *>
            *recordsByHandle = [NSMutableDictionary dictionaryWithCapacity:
                self.recordsByUsername.count];
        for (MFQuickReplySpringBoardRecord *record in
                self.recordsByUsername.allValues) {
            recordsByHandle[record.opaqueHandle] = record;
        }
        for (NSString *handle in unreadStates) {
            if (recordsByHandle[handle] == nil) {
                if (error != NULL) {
                    *error = MFQuickReplySpringBoardError(
                        MFQuickReplySpringBoardStoreErrorInvalidArgument,
                        @"SpringBoard unread batch handle is unknown."
                    );
                }
                return NO;
            }
        }

        NSMutableDictionary *candidate = [self.recordsByUsername mutableCopy];
        BOOL changed = NO;
        for (NSString *handle in unreadStates) {
            MFQuickReplySpringBoardRecord *existing =
                recordsByHandle[handle];
            BOOL hasUnread = [unreadStates[handle] boolValue];
            if (existing.hasUnread == hasUnread) {
                continue;
            }
            MFQuickReplySpringBoardRecord *updated =
                [[MFQuickReplySpringBoardRecord alloc]
                    initWithOpaqueHandle:existing.opaqueHandle
                    internalUsername:existing.internalUsername
                    nickname:existing.nickname
                    avatarData:existing.avatarData
                    activationCount:existing.activationCount
                    createdOrder:existing.createdOrder
                    avatarVerified:existing.avatarVerified
                    hasUnread:hasUnread];
            if (updated == nil) {
                if (error != NULL) {
                    *error = MFQuickReplySpringBoardError(
                        MFQuickReplySpringBoardStoreErrorInvalidArgument,
                        @"SpringBoard unread record construction failed."
                    );
                }
                return NO;
            }
            candidate[updated.internalUsername] = updated;
            changed = YES;
        }
        if (!changed) {
            return YES;
        }
        if (![self writeRecords:candidate
                nextCreatedOrder:self.nextCreatedOrder
                error:error]) {
            return NO;
        }
        self.recordsByUsername = candidate;
        return YES;
    }
}

@end
