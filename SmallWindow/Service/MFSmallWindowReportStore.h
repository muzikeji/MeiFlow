#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSErrorDomain const MFSmallWindowReportStoreErrorDomain;

typedef NS_ERROR_ENUM(MFSmallWindowReportStoreErrorDomain,
                      MFSmallWindowReportStoreErrorCode) {
    MFSmallWindowReportStoreErrorInvalidReport = 1,
    MFSmallWindowReportStoreErrorSerializationFailed = 2,
    MFSmallWindowReportStoreErrorWriteFailed = 3,
    MFSmallWindowReportStoreErrorFlushTimedOut = 4,
};

/// Bounded, file-backed storage for production diagnostics.
///
/// `enqueueReport:terminal:` is safe to call from any thread and never performs
/// file I/O on the caller.  Calls are committed in submission order on a
/// private serial queue.  Every report refreshes `currentReportPath`; terminal
/// reports additionally update the bounded history file.
///
/// Reports must be property-list-shaped snapshots.  Nested containers should
/// not be mutated after submission.  The store normalizes unsupported values,
/// caps individual values, and finally compacts high-volume arrays so neither
/// output can grow without bound.
@interface MFSmallWindowReportStore : NSObject

@property (nonatomic, copy, readonly) NSString *currentReportPath;
@property (nonatomic, copy, readonly) NSString *historyReportPath;
@property (nonatomic, assign, readonly) NSUInteger maximumCurrentBytes;
@property (nonatomic, assign, readonly) NSUInteger maximumHistoryBytes;
@property (nonatomic, assign, readonly) NSUInteger maximumHistoryEntries;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithCurrentReportPath:(NSString *)currentReportPath
                         historyReportPath:(NSString *)historyReportPath
                       maximumCurrentBytes:(NSUInteger)maximumCurrentBytes
                       maximumHistoryBytes:(NSUInteger)maximumHistoryBytes
                     maximumHistoryEntries:(NSUInteger)maximumHistoryEntries
    NS_DESIGNATED_INITIALIZER;

- (void)enqueueReport:(NSDictionary<NSString *, id> *)report
              terminal:(BOOL)terminal;

/// Waits only for reports submitted before this call.  Normal production code
/// should not need to call this method; it exists for process-boundary flushes,
/// tests, and explicit diagnostics.  A timeout of zero performs no wait.
- (BOOL)flushWithTimeout:(NSTimeInterval)timeout
                    error:(NSError * _Nullable * _Nullable)error;

/// Returns a thread-safe snapshot containing byte counts, generations,
/// truncation counters, and the last actionable write/serialization error.
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
