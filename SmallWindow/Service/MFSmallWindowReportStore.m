#import "MFSmallWindowReportStore.h"

NSErrorDomain const MFSmallWindowReportStoreErrorDomain =
    @"com.xcode.meiflow.small-window.report-store";

static NSUInteger const MFReportStoreMinimumCurrentBytes = 1024;
static NSUInteger const MFReportStoreMinimumHistoryBytes = 2048;
static NSUInteger const MFReportStoreMaximumStringCharacters = 4096;
static NSUInteger const MFReportStoreMaximumDataBytes = 4096;
static NSUInteger const MFReportStoreMaximumArrayEntries = 256;
static NSUInteger const MFReportStoreMaximumDictionaryEntries = 256;
static NSUInteger const MFReportStoreMaximumDepth = 12;
static void *MFReportStoreQueueSpecificKey = &MFReportStoreQueueSpecificKey;

@interface MFSmallWindowReportStore ()

@property (nonatomic, copy, readwrite) NSString *currentReportPath;
@property (nonatomic, copy, readwrite) NSString *historyReportPath;
@property (nonatomic, assign, readwrite) NSUInteger maximumCurrentBytes;
@property (nonatomic, assign, readwrite) NSUInteger maximumHistoryBytes;
@property (nonatomic, assign, readwrite) NSUInteger maximumHistoryEntries;
@property (nonatomic, strong) dispatch_queue_t storageQueue;
@property (nonatomic, strong, nullable)
    NSMutableArray<NSDictionary<NSString *, id> *> *historyCache;
@property (nonatomic, assign) NSUInteger submittedGeneration;
@property (nonatomic, assign) NSUInteger completedGeneration;
@property (nonatomic, assign) NSUInteger lastFailedGeneration;
@property (nonatomic, assign) NSUInteger currentReportBytes;
@property (nonatomic, assign) NSUInteger historyReportBytes;
@property (nonatomic, assign) NSUInteger truncatedReportCount;
@property (nonatomic, assign) NSUInteger normalizedValueCount;
@property (nonatomic, assign) BOOL latestOperationSucceeded;
@property (nonatomic, strong, nullable) NSDate *lastCurrentWriteAt;
@property (nonatomic, strong, nullable) NSDate *lastHistoryWriteAt;
@property (nonatomic, strong, nullable) NSError *lastError;
@property (nonatomic, copy, nullable) NSString *lastFailedPath;

@end

@implementation MFSmallWindowReportStore

- (instancetype)initWithCurrentReportPath:(NSString *)currentReportPath
                         historyReportPath:(NSString *)historyReportPath
                       maximumCurrentBytes:(NSUInteger)maximumCurrentBytes
                       maximumHistoryBytes:(NSUInteger)maximumHistoryBytes
                     maximumHistoryEntries:(NSUInteger)maximumHistoryEntries {
    self = [super init];
    if (self != nil) {
        _currentReportPath = [currentReportPath copy];
        _historyReportPath = [historyReportPath copy];
        _maximumCurrentBytes = MAX(MFReportStoreMinimumCurrentBytes,
                                   maximumCurrentBytes);
        _maximumHistoryBytes = MAX(MFReportStoreMinimumHistoryBytes,
                                   maximumHistoryBytes);
        _maximumHistoryEntries = MAX((NSUInteger)1,
                                     maximumHistoryEntries);
        _storageQueue = dispatch_queue_create(
            "com.xcode.meiflow.small-window.report-store",
            DISPATCH_QUEUE_SERIAL
        );
        dispatch_queue_set_specific(
            _storageQueue,
            MFReportStoreQueueSpecificKey,
            (__bridge void *)self,
            NULL
        );
        _latestOperationSucceeded = YES;
    }
    return self;
}

static NSString *MFReportStoreTruncatedString(NSString *value,
                                               NSUInteger maximumCharacters,
                                               NSUInteger *normalizationCount) {
    if (value.length <= maximumCharacters) {
        return [value copy];
    }
    if (normalizationCount != NULL) {
        *normalizationCount += 1;
    }
    if (maximumCharacters < 16) {
        return [value substringToIndex:maximumCharacters];
    }
    NSString *suffix = [NSString stringWithFormat:
        @"...<%lu chars omitted>",
        (unsigned long)(value.length - maximumCharacters + 8)];
    NSUInteger prefixLength = maximumCharacters > suffix.length
        ? maximumCharacters - suffix.length : 0;
    return [[value substringToIndex:prefixLength]
        stringByAppendingString:suffix];
}

static NSArray *MFReportStoreBoundedArray(NSArray *values,
                                           NSUInteger maximumEntries,
                                           NSUInteger *droppedCount) {
    if (values.count <= maximumEntries) {
        return [values copy];
    }
    if (droppedCount != NULL) {
        *droppedCount += values.count - maximumEntries;
    }
    if (maximumEntries == 0) {
        return @[];
    }
    if (maximumEntries == 1) {
        return @[values.lastObject ?: [NSNull null]];
    }
    NSMutableArray *bounded = [NSMutableArray arrayWithCapacity:maximumEntries];
    [bounded addObject:values.firstObject ?: [NSNull null]];
    NSRange tailRange = NSMakeRange(values.count - (maximumEntries - 1),
                                    maximumEntries - 1);
    [bounded addObjectsFromArray:[values subarrayWithRange:tailRange]];
    return [bounded copy];
}

static id MFReportStoreNormalizedObject(id value,
                                         NSUInteger depth,
                                         NSUInteger *normalizationCount,
                                         NSUInteger *droppedCount) {
    if (value == nil || value == [NSNull null]) {
        return [NSNull null];
    }
    if (depth >= MFReportStoreMaximumDepth) {
        if (normalizationCount != NULL) {
            *normalizationCount += 1;
        }
        return @"<depth-limit>";
    }
    if ([value isKindOfClass:NSString.class]) {
        return MFReportStoreTruncatedString(
            value,
            MFReportStoreMaximumStringCharacters,
            normalizationCount
        );
    }
    if ([value isKindOfClass:NSNumber.class] ||
        [value isKindOfClass:NSDate.class]) {
        return value;
    }
    if ([value isKindOfClass:NSData.class]) {
        NSData *data = value;
        if (data.length <= MFReportStoreMaximumDataBytes) {
            return [data copy];
        }
        if (normalizationCount != NULL) {
            *normalizationCount += 1;
        }
        return [data subdataWithRange:NSMakeRange(
            data.length - MFReportStoreMaximumDataBytes,
            MFReportStoreMaximumDataBytes
        )];
    }
    if ([value isKindOfClass:NSArray.class]) {
        NSArray *bounded = MFReportStoreBoundedArray(
            value,
            MFReportStoreMaximumArrayEntries,
            droppedCount
        );
        NSMutableArray *result = [NSMutableArray arrayWithCapacity:bounded.count];
        for (id entry in bounded) {
            [result addObject:MFReportStoreNormalizedObject(
                entry,
                depth + 1,
                normalizationCount,
                droppedCount
            ) ?: [NSNull null]];
        }
        return [result copy];
    }
    if ([value isKindOfClass:NSDictionary.class]) {
        NSDictionary *dictionary = value;
        NSArray *keys = [[dictionary allKeys]
            sortedArrayUsingComparator:^NSComparisonResult(id first, id second) {
                return [[first description] compare:[second description]];
            }];
        if (keys.count > MFReportStoreMaximumDictionaryEntries) {
            if (droppedCount != NULL) {
                *droppedCount += keys.count -
                    MFReportStoreMaximumDictionaryEntries;
            }
            keys = [keys subarrayWithRange:NSMakeRange(
                keys.count - MFReportStoreMaximumDictionaryEntries,
                MFReportStoreMaximumDictionaryEntries
            )];
        }
        NSMutableDictionary *result =
            [NSMutableDictionary dictionaryWithCapacity:keys.count];
        for (id key in keys) {
            NSString *stringKey = [key isKindOfClass:NSString.class]
                ? key : [key description];
            if (![key isKindOfClass:NSString.class] &&
                normalizationCount != NULL) {
                *normalizationCount += 1;
            }
            result[MFReportStoreTruncatedString(
                stringKey,
                256,
                normalizationCount
            )] = MFReportStoreNormalizedObject(
                dictionary[key],
                depth + 1,
                normalizationCount,
                droppedCount
            ) ?: [NSNull null];
        }
        return [result copy];
    }
    if (normalizationCount != NULL) {
        *normalizationCount += 1;
    }
    return MFReportStoreTruncatedString(
        [value description] ?: @"<unsupported>",
        MFReportStoreMaximumStringCharacters,
        normalizationCount
    );
}

static NSData *MFReportStorePropertyListData(id propertyList,
                                              NSError **error) {
    return [NSPropertyListSerialization
        dataWithPropertyList:propertyList
                      format:NSPropertyListBinaryFormat_v1_0
                     options:0
                       error:error];
}

static void MFReportStoreSetTruncation(
    NSMutableDictionary<NSString *, id> *report,
    NSUInteger originalBytes,
    NSUInteger droppedCount,
    NSString *reason
) {
    report[@"reportStoreTruncation"] = @{
        @"applied": @YES,
        @"reason": reason ?: @"size-limit",
        @"originalSerializedBytes": @(originalBytes),
        @"droppedValueCount": @(droppedCount)
    };
}

static NSArray *MFReportStoreArrayByKeepingFirstAndTail(
    id value,
    NSUInteger maximumEntries,
    NSUInteger *droppedCount
) {
    if (![value isKindOfClass:NSArray.class]) {
        return @[];
    }
    return MFReportStoreBoundedArray(value, maximumEntries, droppedCount);
}

static NSDictionary<NSString *, id> *MFReportStoreMinimalReport(
    NSDictionary<NSString *, id> *report,
    NSUInteger originalBytes,
    NSUInteger maximumBytes,
    NSUInteger *droppedCount,
    NSData **serializedData,
    NSError **error
) {
    NSArray<NSString *> *criticalKeys = @[
        @"schemaVersion", @"packageVersion", @"businessLogicBaseline",
        @"requestIdentifier", @"source", @"targetBundleIdentifier",
        @"startedAt", @"finishedAt", @"status", @"success"
    ];
    NSMutableDictionary<NSString *, id> *minimal =
        [NSMutableDictionary dictionary];
    for (NSString *key in criticalKeys) {
        if (report[key] != nil) {
            minimal[key] = report[key];
        }
    }
    NSUInteger eventDrops = 0;
    NSArray *events = MFReportStoreArrayByKeepingFirstAndTail(
        report[@"events"], 8, &eventDrops
    );
    if (events.count > 0) {
        minimal[@"events"] = events;
    }
    *droppedCount += eventDrops;
    MFReportStoreSetTruncation(minimal,
                               originalBytes,
                               *droppedCount,
                               @"minimal-report");

    NSError *serializationError = nil;
    NSData *data = MFReportStorePropertyListData(minimal,
                                                  &serializationError);
    if (data.length > maximumBytes) {
        [minimal removeObjectForKey:@"events"];
        MFReportStoreSetTruncation(minimal,
                                   originalBytes,
                                   *droppedCount + events.count,
                                   @"metadata-only");
        data = MFReportStorePropertyListData(minimal,
                                              &serializationError);
    }
    if (data.length > maximumBytes) {
        NSString *status = [report[@"status"] isKindOfClass:NSString.class]
            ? report[@"status"] : @"truncated";
        minimal = [@{
            @"status": MFReportStoreTruncatedString(status, 96, NULL),
            @"reportStoreTruncation": @{
                @"applied": @YES,
                @"reason": @"emergency-envelope",
                @"originalSerializedBytes": @(originalBytes)
            }
        } mutableCopy];
        data = MFReportStorePropertyListData(minimal,
                                              &serializationError);
    }
    if (data == nil || data.length > maximumBytes) {
        if (error != NULL) {
            *error = serializationError ?: [NSError
                errorWithDomain:MFSmallWindowReportStoreErrorDomain
                           code:MFSmallWindowReportStoreErrorSerializationFailed
                       userInfo:@{
                           NSLocalizedDescriptionKey:
                               @"Unable to compact report below the byte limit."
                       }];
        }
        return nil;
    }
    if (serializedData != NULL) {
        *serializedData = data;
    }
    return [minimal copy];
}

static NSDictionary<NSString *, id> *MFReportStoreCompactReport(
    NSDictionary<NSString *, id> *report,
    NSUInteger maximumBytes,
    NSData **serializedData,
    NSUInteger *normalizationCount,
    NSUInteger *droppedCount,
    BOOL *truncated,
    NSError **error
) {
    NSUInteger normalized = 0;
    NSUInteger dropped = 0;
    id normalizedObject = MFReportStoreNormalizedObject(
        report, 0, &normalized, &dropped
    );
    if (![normalizedObject isKindOfClass:NSDictionary.class]) {
        if (error != NULL) {
            *error = [NSError
                errorWithDomain:MFSmallWindowReportStoreErrorDomain
                           code:MFSmallWindowReportStoreErrorInvalidReport
                       userInfo:@{
                           NSLocalizedDescriptionKey:
                               @"The production report is not a dictionary."
                       }];
        }
        return nil;
    }
    NSMutableDictionary<NSString *, id> *compact =
        [normalizedObject mutableCopy];
    NSError *serializationError = nil;
    NSData *data = MFReportStorePropertyListData(compact,
                                                  &serializationError);
    NSUInteger originalBytes = data.length;
    if (data == nil) {
        if (error != NULL) {
            *error = serializationError;
        }
        return nil;
    }

    static NSUInteger const timelineLimits[] = {64, 32, 16, 8, 0};
    for (NSUInteger index = 0;
         data.length > maximumBytes &&
             index < sizeof(timelineLimits) / sizeof(timelineLimits[0]);
         index += 1) {
        compact[@"surfaceTimelineSamples"] =
            MFReportStoreArrayByKeepingFirstAndTail(
                compact[@"surfaceTimelineSamples"],
                timelineLimits[index],
                &dropped
            );
        MFReportStoreSetTruncation(compact,
                                   originalBytes,
                                   dropped,
                                   @"timeline-trimmed");
        data = MFReportStorePropertyListData(compact,
                                              &serializationError);
    }

    static NSUInteger const eventLimits[] = {96, 64, 32, 16, 8};
    for (NSUInteger index = 0;
         data.length > maximumBytes &&
             index < sizeof(eventLimits) / sizeof(eventLimits[0]);
         index += 1) {
        compact[@"events"] = MFReportStoreArrayByKeepingFirstAndTail(
            compact[@"events"], eventLimits[index], &dropped
        );
        MFReportStoreSetTruncation(compact,
                                   originalBytes,
                                   dropped,
                                   @"events-trimmed");
        data = MFReportStorePropertyListData(compact,
                                              &serializationError);
    }

    if (data.length > maximumBytes) {
        NSDictionary *minimal = MFReportStoreMinimalReport(
            compact,
            originalBytes,
            maximumBytes,
            &dropped,
            &data,
            &serializationError
        );
        if (minimal == nil) {
            if (error != NULL) {
                *error = serializationError;
            }
            return nil;
        }
        compact = [minimal mutableCopy];
    }
    if (serializedData != NULL) {
        *serializedData = data;
    }
    if (normalizationCount != NULL) {
        *normalizationCount = normalized;
    }
    if (droppedCount != NULL) {
        *droppedCount = dropped;
    }
    if (truncated != NULL) {
        *truncated = normalized > 0 || dropped > 0 ||
            compact[@"reportStoreTruncation"] != nil;
    }
    return [compact copy];
}

- (NSError *)storeErrorForPath:(NSString *)path
                     operation:(NSString *)operation
                     underlying:(NSError *)underlying {
    return [NSError errorWithDomain:MFSmallWindowReportStoreErrorDomain
                               code:MFSmallWindowReportStoreErrorWriteFailed
                           userInfo:@{
        NSLocalizedDescriptionKey: [NSString stringWithFormat:
            @"Failed to %@ production report at %@.", operation, path],
        NSFilePathErrorKey: path ?: @"",
        NSUnderlyingErrorKey: underlying ?: [NSNull null]
    }];
}

- (BOOL)writeData:(NSData *)data
            toPath:(NSString *)path
              error:(NSError **)error {
    NSString *directory = [path stringByDeletingLastPathComponent];
    NSError *directoryError = nil;
    if (directory.length > 0 &&
        ![[NSFileManager defaultManager]
            createDirectoryAtPath:directory
      withIntermediateDirectories:YES
                       attributes:nil
                            error:&directoryError]) {
        if (error != NULL) {
            *error = [self storeErrorForPath:path
                                   operation:@"create parent directory for"
                                  underlying:directoryError];
        }
        return NO;
    }
    NSError *writeError = nil;
    BOOL succeeded = [data writeToFile:path
                               options:NSDataWritingAtomic
                                 error:&writeError];
    if (!succeeded && error != NULL) {
        *error = [self storeErrorForPath:path
                               operation:@"atomically write"
                              underlying:writeError];
    }
    return succeeded;
}

- (void)recordFailure:(NSError *)error
                  path:(NSString *)path
            generation:(NSUInteger)generation {
    self.lastError = error;
    self.lastFailedPath = path;
    self.lastFailedGeneration = generation;
    NSLog(@"[MeiFlow] small-window report-store generation=%lu "
           "stage=write-failed path=%@ domain=%@ code=%ld description=%@",
          (unsigned long)generation,
          path,
          error.domain,
          (long)error.code,
          error.localizedDescription);
}

- (void)loadHistoryIfNeeded {
    if (self.historyCache != nil) {
        return;
    }
    self.historyCache = [NSMutableArray array];
    NSDictionary<NSFileAttributeKey, id> *attributes =
        [[NSFileManager defaultManager]
            attributesOfItemAtPath:self.historyReportPath
                             error:nil];
    unsigned long long fileSize = [attributes[NSFileSize]
        unsignedLongLongValue];
    if (fileSize == 0 || fileSize > self.maximumHistoryBytes * 4ULL) {
        return;
    }
    NSData *data = [NSData dataWithContentsOfFile:self.historyReportPath
                                          options:NSDataReadingMappedIfSafe
                                            error:nil];
    if (data.length == 0) {
        return;
    }
    id propertyList = [NSPropertyListSerialization
        propertyListWithData:data
                     options:NSPropertyListImmutable
                      format:NULL
                       error:nil];
    if (![propertyList isKindOfClass:NSArray.class]) {
        return;
    }
    NSArray *entries = propertyList;
    NSUInteger start = entries.count > self.maximumHistoryEntries
        ? entries.count - self.maximumHistoryEntries : 0;
    for (NSUInteger index = start; index < entries.count; index += 1) {
        if ([entries[index] isKindOfClass:NSDictionary.class]) {
            [self.historyCache addObject:entries[index]];
        }
    }
}

- (NSData *)boundedHistoryDataWithError:(NSError **)error {
    NSError *serializationError = nil;
    NSData *data = MFReportStorePropertyListData(self.historyCache,
                                                  &serializationError);
    while (data.length > self.maximumHistoryBytes &&
           self.historyCache.count > 1) {
        [self.historyCache removeObjectAtIndex:0];
        data = MFReportStorePropertyListData(self.historyCache,
                                              &serializationError);
    }
    if (data == nil || data.length > self.maximumHistoryBytes) {
        if (error != NULL) {
            *error = serializationError ?: [NSError
                errorWithDomain:MFSmallWindowReportStoreErrorDomain
                           code:MFSmallWindowReportStoreErrorSerializationFailed
                       userInfo:@{
                           NSLocalizedDescriptionKey:
                               @"Unable to compact report history below the byte limit."
                       }];
        }
        return nil;
    }
    return data;
}

- (void)persistReport:(NSDictionary<NSString *, id> *)report
              terminal:(BOOL)terminal
            generation:(NSUInteger)generation {
    NSData *currentData = nil;
    NSError *compactionError = nil;
    NSUInteger normalized = 0;
    NSUInteger dropped = 0;
    BOOL truncated = NO;
    NSDictionary<NSString *, id> *compact = MFReportStoreCompactReport(
        report,
        self.maximumCurrentBytes,
        &currentData,
        &normalized,
        &dropped,
        &truncated,
        &compactionError
    );
    self.normalizedValueCount += normalized;
    if (truncated) {
        self.truncatedReportCount += 1;
    }
    BOOL operationSucceeded = compact != nil && currentData != nil;
    if (!operationSucceeded) {
        NSError *error = compactionError ?: [NSError
            errorWithDomain:MFSmallWindowReportStoreErrorDomain
                       code:MFSmallWindowReportStoreErrorSerializationFailed
                   userInfo:@{
                       NSLocalizedDescriptionKey:
                           @"Unable to serialize production report."
                   }];
        [self recordFailure:error
                       path:self.currentReportPath
                 generation:generation];
    } else {
        NSError *writeError = nil;
        if ([self writeData:currentData
                     toPath:self.currentReportPath
                       error:&writeError]) {
            self.currentReportBytes = currentData.length;
            self.lastCurrentWriteAt = [NSDate date];
            if (generation == 1 || terminal || generation % 20 == 0) {
                NSLog(@"[MeiFlow] small-window report-store generation=%lu "
                       "stage=current-write-success bytes=%lu terminal=%@ path=%@",
                      (unsigned long)generation,
                      (unsigned long)currentData.length,
                      terminal ? @"yes" : @"no",
                      self.currentReportPath);
            }
        } else {
            operationSucceeded = NO;
            [self recordFailure:writeError
                           path:self.currentReportPath
                     generation:generation];
        }
    }

    if (terminal && compact != nil) {
        [self loadHistoryIfNeeded];
        // A caller may deliberately configure history smaller than the
        // current-report ceiling.  Re-compact the terminal snapshot before it
        // enters the array so the newest terminal state is never rejected just
        // because one current report cannot fit in the history envelope.
        NSUInteger historyEntryBudget = self.maximumHistoryBytes > 512
            ? self.maximumHistoryBytes - 512 :
                MFReportStoreMinimumCurrentBytes;
        historyEntryBudget = MAX(MFReportStoreMinimumCurrentBytes,
                                 historyEntryBudget);
        if (currentData.length > historyEntryBudget) {
            NSData *historyEntryData = nil;
            NSError *historyCompactionError = nil;
            NSUInteger historyNormalized = 0;
            NSUInteger historyDropped = 0;
            BOOL historyTruncated = NO;
            NSDictionary *historyEntry = MFReportStoreCompactReport(
                compact,
                historyEntryBudget,
                &historyEntryData,
                &historyNormalized,
                &historyDropped,
                &historyTruncated,
                &historyCompactionError
            );
            self.normalizedValueCount += historyNormalized;
            if (historyTruncated) {
                self.truncatedReportCount += 1;
            }
            if (historyEntry != nil) {
                compact = historyEntry;
            } else {
                operationSucceeded = NO;
                [self recordFailure:historyCompactionError
                               path:self.historyReportPath
                         generation:generation];
            }
        }
        NSString *requestIdentifier =
            [compact[@"requestIdentifier"] isKindOfClass:NSString.class]
                ? compact[@"requestIdentifier"] : @"";
        NSDictionary *last = self.historyCache.lastObject;
        NSString *lastRequestIdentifier =
            [last[@"requestIdentifier"] isKindOfClass:NSString.class]
                ? last[@"requestIdentifier"] : @"";
        if (requestIdentifier.length > 0 &&
            [requestIdentifier isEqualToString:lastRequestIdentifier]) {
            [self.historyCache removeLastObject];
        }
        [self.historyCache addObject:compact];
        while (self.historyCache.count > self.maximumHistoryEntries) {
            [self.historyCache removeObjectAtIndex:0];
        }
        NSError *historyError = nil;
        NSData *historyData = [self boundedHistoryDataWithError:&historyError];
        if (historyData != nil &&
            [self writeData:historyData
                     toPath:self.historyReportPath
                       error:&historyError]) {
            self.historyReportBytes = historyData.length;
            self.lastHistoryWriteAt = [NSDate date];
            NSLog(@"[MeiFlow] small-window report-store generation=%lu "
                   "stage=history-write-success bytes=%lu entries=%lu path=%@",
                  (unsigned long)generation,
                  (unsigned long)historyData.length,
                  (unsigned long)self.historyCache.count,
                  self.historyReportPath);
        } else {
            operationSucceeded = NO;
            [self recordFailure:historyError
                           path:self.historyReportPath
                     generation:generation];
        }
    }

    // Keep the most recent failure details after a later recovery so a
    // transient disk/permission failure remains actionable in the report.
    // `latestOperationSucceeded` separately controls flush success.
    self.latestOperationSucceeded = operationSucceeded;
    self.completedGeneration = generation;
}

- (void)enqueueReport:(NSDictionary<NSString *, id> *)report
              terminal:(BOOL)terminal {
    if (![report isKindOfClass:NSDictionary.class]) {
        return;
    }
    NSDictionary<NSString *, id> *snapshot = [report copy];
    __block NSUInteger generation = 0;
    @synchronized (self) {
        self.submittedGeneration += 1;
        generation = self.submittedGeneration;
        if (generation == 1 || terminal || generation % 20 == 0) {
            NSLog(@"[MeiFlow] small-window report-store generation=%lu "
                   "stage=enqueue-accepted terminal=%@",
                  (unsigned long)generation,
                  terminal ? @"yes" : @"no");
        }
        // Generation assignment and queue insertion are one submission
        // operation.  This prevents a concurrent flush marker from overtaking
        // a generation whose caller was descheduled between those two steps.
        dispatch_async(self.storageQueue, ^{
            [self persistReport:snapshot
                       terminal:terminal
                     generation:generation];
        });
    }
}

- (BOOL)flushWithTimeout:(NSTimeInterval)timeout
                    error:(NSError **)error {
    if (dispatch_get_specific(MFReportStoreQueueSpecificKey) ==
        (__bridge void *)self) {
        if (error != NULL) {
            *error = self.latestOperationSucceeded ? nil : self.lastError;
        }
        return self.latestOperationSucceeded;
    }
    dispatch_semaphore_t semaphore = dispatch_semaphore_create(0);
    __block NSError *flushError = nil;
    @synchronized (self) {
        dispatch_async(self.storageQueue, ^{
            flushError = self.latestOperationSucceeded ? nil : self.lastError;
            dispatch_semaphore_signal(semaphore);
        });
    }
    int64_t nanoseconds = timeout <= 0
        ? 0 : (int64_t)(timeout * (NSTimeInterval)NSEC_PER_SEC);
    long waitResult = dispatch_semaphore_wait(
        semaphore,
        dispatch_time(DISPATCH_TIME_NOW, nanoseconds)
    );
    if (waitResult != 0) {
        if (error != NULL) {
            *error = [NSError
                errorWithDomain:MFSmallWindowReportStoreErrorDomain
                           code:MFSmallWindowReportStoreErrorFlushTimedOut
                       userInfo:@{
                           NSLocalizedDescriptionKey:
                               @"Timed out while flushing production reports."
                       }];
        }
        return NO;
    }
    if (error != NULL) {
        *error = flushError;
    }
    return flushError == nil;
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshotOnStorageQueue {
    NSUInteger submitted = 0;
    @synchronized (self) {
        submitted = self.submittedGeneration;
    }
    NSMutableDictionary<NSString *, id> *snapshot = [@{
        @"currentReportPath": self.currentReportPath,
        @"historyReportPath": self.historyReportPath,
        @"maximumCurrentBytes": @(self.maximumCurrentBytes),
        @"maximumHistoryBytes": @(self.maximumHistoryBytes),
        @"maximumHistoryEntries": @(self.maximumHistoryEntries),
        @"submittedGeneration": @(submitted),
        @"completedGeneration": @(self.completedGeneration),
        @"lastFailedGeneration": @(self.lastFailedGeneration),
        @"pendingWriteCount": @(submitted > self.completedGeneration
            ? submitted - self.completedGeneration : 0),
        @"currentReportBytes": @(self.currentReportBytes),
        @"historyReportBytes": @(self.historyReportBytes),
        @"historyEntryCount": @(self.historyCache.count),
        @"truncatedReportCount": @(self.truncatedReportCount),
        @"normalizedValueCount": @(self.normalizedValueCount),
        @"latestOperationSucceeded": @(self.latestOperationSucceeded)
    } mutableCopy];
    if (self.lastCurrentWriteAt != nil) {
        snapshot[@"lastCurrentWriteAt"] = self.lastCurrentWriteAt;
    }
    if (self.lastHistoryWriteAt != nil) {
        snapshot[@"lastHistoryWriteAt"] = self.lastHistoryWriteAt;
    }
    if (self.lastError != nil) {
        snapshot[@"lastError"] = @{
            @"domain": self.lastError.domain ?: @"",
            @"code": @(self.lastError.code),
            @"description": self.lastError.localizedDescription ?: @"",
            @"path": self.lastFailedPath ?: @""
        };
    }
    return [snapshot copy];
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    if (dispatch_get_specific(MFReportStoreQueueSpecificKey) ==
        (__bridge void *)self) {
        return [self diagnosticSnapshotOnStorageQueue];
    }
    __block NSDictionary<NSString *, id> *snapshot = nil;
    dispatch_sync(self.storageQueue, ^{
        snapshot = [self diagnosticSnapshotOnStorageQueue];
    });
    return snapshot ?: @{};
}

@end
