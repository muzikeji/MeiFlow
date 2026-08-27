#import "../SmallWindow/Service/MFSmallWindowReportStore.h"

#import <Foundation/Foundation.h>
#include <assert.h>
#include <stdio.h>

static NSDictionary<NSString *, id> *MFReport(NSString *requestIdentifier,
                                               NSString *status,
                                               BOOL large) {
    NSMutableArray *events = [NSMutableArray array];
    NSUInteger count = large ? 300 : 2;
    NSString *payload = large
        ? [@"x" stringByPaddingToLength:4096
                             withString:@"x"
                        startingAtIndex:0]
        : @"ok";
    for (NSUInteger index = 0; index < count; index += 1) {
        [events addObject:@{
            @"event": [NSString stringWithFormat:@"event-%lu",
                       (unsigned long)index],
            @"details": @{ @"payload": payload }
        }];
    }
    return @{
        @"schemaVersion": @62,
        @"packageVersion": @"test",
        @"requestIdentifier": requestIdentifier,
        @"targetBundleIdentifier": @"com.tencent.xin",
        @"startedAt": [NSDate date],
        @"status": status,
        @"events": events,
        @"surfaceTimelineSamples": events
    };
}

static id MFReadPropertyList(NSString *path) {
    NSData *data = [NSData dataWithContentsOfFile:path];
    assert(data.length > 0);
    NSError *error = nil;
    id propertyList = [NSPropertyListSerialization
        propertyListWithData:data
                     options:NSPropertyListImmutable
                      format:NULL
                       error:&error];
    assert(propertyList != nil);
    assert(error == nil);
    return propertyList;
}

static NSDictionary<NSString *, id> *MFRootIndex(BOOL includesA) {
    NSMutableDictionary<NSString *, id> *entries = [@{
        @"app.b": @{
            @"record": @{
                @"bundleIdentifier": @"app.b",
                @"presentation": @"lightweight"
            },
            @"activeReport": @{
                @"requestIdentifier": @"request-b",
                @"status": @"client-surface-ready",
                @"events": @[]
            }
        }
    } mutableCopy];
    if (includesA) {
        entries[@"app.a"] = @{
            @"record": @{
                @"bundleIdentifier": @"app.a",
                @"presentation": @"mini"
            },
            @"activeReport": @{
                @"requestIdentifier": @"request-a",
                @"status": @"minimized",
                @"events": @[]
            }
        };
    }
    return @{
        @"schemaVersion": @66,
        @"packageVersion": @"0.8.1-test",
        @"reportKind": @"root-active-session-index",
        @"generatedAt": [NSDate date],
        @"status": @"stable",
        @"entryLimit": @8,
        @"includedEntryCount": @(entries.count),
        @"omittedEntryCount": @0,
        @"activeReportsByBundle": [entries copy]
    };
}

static void MFTestRootIndexAndTerminalHistory(void) {
    NSString *directory = [NSTemporaryDirectory()
        stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSString *current = [directory stringByAppendingPathComponent:
        @"current.plist"];
    NSString *history = [directory stringByAppendingPathComponent:
        @"history.plist"];
    MFSmallWindowReportStore *store = [[MFSmallWindowReportStore alloc]
        initWithCurrentReportPath:current
               historyReportPath:history
             maximumCurrentBytes:256 * 1024
             maximumHistoryBytes:512 * 1024
           maximumHistoryEntries:8];
    NSError *error = nil;
    [store enqueueReport:MFRootIndex(YES) terminal:NO];
    assert([store flushWithTimeout:2.0 error:&error]);
    NSDictionary *currentReport = MFReadPropertyList(current);
    NSDictionary *active = currentReport[@"activeReportsByBundle"];
    assert([currentReport[@"reportKind"] isEqualToString:
        @"root-active-session-index"]);
    assert(active[@"app.a"] != nil && active[@"app.b"] != nil);
    NSDictionary *attributes = [[NSFileManager defaultManager]
        attributesOfItemAtPath:current error:&error];
    assert([attributes[NSFileSize] unsignedIntegerValue] < 256 * 1024);

    NSDictionary *terminalA = @{
        @"schemaVersion": @66,
        @"packageVersion": @"0.8.1-test",
        @"requestIdentifier": @"request-a",
        @"targetBundleIdentifier": @"app.a",
        @"startedAt": [NSDate date],
        @"finishedAt": [NSDate date],
        @"status": @"closed-keepalive",
        @"success": @YES,
        @"events": @[]
    };
    [store enqueueReport:terminalA terminal:YES];
    // Service enqueues the post-removal root index after the terminal worker
    // snapshot. The serial store must leave current global while retaining the
    // worker terminal report in history.
    [store enqueueReport:MFRootIndex(NO) terminal:NO];
    assert([store flushWithTimeout:2.0 error:&error]);
    currentReport = MFReadPropertyList(current);
    active = currentReport[@"activeReportsByBundle"];
    assert([currentReport[@"reportKind"] isEqualToString:
        @"root-active-session-index"]);
    assert(active[@"app.a"] == nil && active[@"app.b"] != nil);
    NSArray *historyReports = MFReadPropertyList(history);
    assert(historyReports.count == 1);
    assert([historyReports.lastObject[@"requestIdentifier"]
        isEqualToString:@"request-a"]);
    assert([historyReports.lastObject[@"status"]
        isEqualToString:@"closed-keepalive"]);
    assert([[NSFileManager defaultManager]
        removeItemAtPath:directory error:&error]);
}

int main(void) {
    @autoreleasepool {
        MFTestRootIndexAndTerminalHistory();
        NSString *directory = [NSTemporaryDirectory()
            stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
        NSString *current = [directory stringByAppendingPathComponent:
            @"current.plist"];
        NSString *history = [directory stringByAppendingPathComponent:
            @"history.plist"];
        MFSmallWindowReportStore *store = [[MFSmallWindowReportStore alloc]
            initWithCurrentReportPath:current
                   historyReportPath:history
                 maximumCurrentBytes:4096
                 maximumHistoryBytes:12288
               maximumHistoryEntries:3];

        [store enqueueReport:MFReport(@"request-1", @"opening", YES)
                       terminal:NO];
        NSError *error = nil;
        assert([store flushWithTimeout:2.0 error:&error]);
        assert(error == nil);
        NSDictionary *currentReport = MFReadPropertyList(current);
        assert([currentReport[@"status"] isEqualToString:@"opening"]);
        assert(currentReport[@"reportStoreTruncation"] != nil);
        NSDictionary *attributes = [[NSFileManager defaultManager]
            attributesOfItemAtPath:current error:&error];
        assert([attributes[NSFileSize] unsignedIntegerValue] <= 4096);

        for (NSUInteger index = 1; index <= 5; index += 1) {
            NSString *identifier = [NSString stringWithFormat:@"request-%lu",
                                    (unsigned long)index];
            [store enqueueReport:MFReport(identifier, @"closed", index == 5)
                           terminal:YES];
        }
        assert([store flushWithTimeout:3.0 error:&error]);
        NSArray *historyReports = MFReadPropertyList(history);
        assert(historyReports.count == 3);
        assert([historyReports.lastObject[@"requestIdentifier"]
            isEqualToString:@"request-5"]);
        attributes = [[NSFileManager defaultManager]
            attributesOfItemAtPath:history error:&error];
        assert([attributes[NSFileSize] unsignedIntegerValue] <= 12288);

        [store enqueueReport:MFReport(@"request-5", @"close-confirmed", NO)
                       terminal:YES];
        assert([store flushWithTimeout:2.0 error:&error]);
        historyReports = MFReadPropertyList(history);
        assert(historyReports.count == 3);
        assert([historyReports.lastObject[@"status"]
            isEqualToString:@"close-confirmed"]);

        NSDictionary *diagnostics = store.diagnosticSnapshot;
        assert([diagnostics[@"completedGeneration"] unsignedIntegerValue] == 7);
        assert([diagnostics[@"pendingWriteCount"] unsignedIntegerValue] == 0);
        assert([diagnostics[@"truncatedReportCount"] unsignedIntegerValue] > 0);
        assert(diagnostics[@"lastError"] == nil);

        NSString *blockingFile = [directory
            stringByAppendingPathComponent:@"not-a-directory"];
        assert([@"block" writeToFile:blockingFile
                            atomically:YES
                              encoding:NSUTF8StringEncoding
                                 error:&error]);
        MFSmallWindowReportStore *failingStore =
            [[MFSmallWindowReportStore alloc]
                initWithCurrentReportPath:[blockingFile
                    stringByAppendingPathComponent:@"current.plist"]
                       historyReportPath:[blockingFile
                    stringByAppendingPathComponent:@"history.plist"]
                     maximumCurrentBytes:4096
                     maximumHistoryBytes:8192
                   maximumHistoryEntries:2];
        [failingStore enqueueReport:MFReport(@"failure", @"opening", NO)
                              terminal:NO];
        error = nil;
        assert(![failingStore flushWithTimeout:2.0 error:&error]);
        assert(error != nil);
        assert(failingStore.diagnosticSnapshot[@"lastError"] != nil);

        assert([[NSFileManager defaultManager]
            removeItemAtPath:blockingFile error:&error]);
        [failingStore enqueueReport:MFReport(@"recovered", @"opening", NO)
                              terminal:NO];
        error = nil;
        assert([failingStore flushWithTimeout:2.0 error:&error]);
        NSDictionary *recoveredDiagnostics =
            failingStore.diagnosticSnapshot;
        assert([recoveredDiagnostics[@"latestOperationSucceeded"] boolValue]);
        assert(recoveredDiagnostics[@"lastError"] != nil);

        assert([[NSFileManager defaultManager]
            removeItemAtPath:directory error:&error]);
    }
    puts("MFSmallWindowReportStoreTests passed");
    return 0;
}
