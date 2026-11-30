// QQ live publication epochs against the real shared live publication
// (QuickReply/App/MFQuickReplyLivePublication.inc, 434) with a stand-in
// transport; the currency rules are the QQ call site's (checked by
// run_qq_live_publication_epoch.sh).
#import <Foundation/Foundation.h>

typedef void (^MFPlatformQuickReplyLiveDisplayCompletion)(BOOL, NSArray<NSDictionary<NSString *, NSString *> *> *, NSString *);

static NSMutableArray<NSDictionary *> *MFJobs;
static BOOL MFTransportRefuses;
// 2026-11-25 audit B39: the fixture decides whether SpringBoard hosts a Dock.
static BOOL MFDockDemand = YES;
static BOOL MFQuickReplyDockDemandIsActive(NSUInteger platform) { (void)platform; return MFDockDemand; }
// 2026-11-27: and whether the user is in the App itself (anything but Background).
static BOOL MFForeground = YES;
static BOOL MFObservedApplicationInForeground(void) { return MFForeground; }
#define MFVerboseLog(...) ((void)0)

@interface MFPlatformQuickReplyTransport : NSObject
@end
@implementation MFPlatformQuickReplyTransport
+ (BOOL)publishLiveDisplayItems:(NSArray *)items pseudonymKeyID:(NSString *)keyID revision:(uint64_t)revision
             inventoryAvailable:(BOOL)available completion:(MFPlatformQuickReplyLiveDisplayCompletion)completion {
    [MFJobs addObject:@{@"items": items, @"keyID": keyID, @"revision": @(revision),
                        @"available": @(available), @"completion": [completion copy]}];
    return !MFTransportRefuses;
}
@end

@interface MFPlatformQuickReplySession : NSObject
@property (copy) NSString *identity, *clientRecordID, *opaqueHandle;
@property uint64_t qqDisplayInventoryRevision;
@end
@implementation MFPlatformQuickReplySession
@end

@interface Harness : NSObject
@property (copy) NSString *processGeneration, *keyID;
@property uint64_t qqDisplayInventoryRevision, liveDisplayPublicationRevision, clientConnectionRevision;
@property BOOL publishInFlight, publishPending, liveDisplayHasCompletedPublication, liveDisplayDeferredUntilDockDemand;
@property NSUInteger platform;
@property BOOL lastCompletedLiveDisplayInventoryAvailable;
@property (copy) NSArray *lastCompletedLiveDisplayItems, *rememberedMappings;
@property (strong) NSMutableDictionary<NSString *, MFPlatformQuickReplySession *> *sessionsByIdentity, *sessionsByHandle;
@property NSUInteger publishSessionsCalls, rememberCalls;
@end
@implementation Harness
- (void)rememberServerHandleMappings:(NSArray *)mappings { self.rememberedMappings = mappings; self.rememberCalls += 1; }
- (void)publishSessions { self.publishSessionsCalls += 1; }
#include "../QuickReply/App/MFQuickReplyLivePublication.inc"
- (void)submitQQ:(NSArray *)items sessions:(NSDictionary *)sessions available:(BOOL)available {
    uint64_t inventoryRevision = self.qqDisplayInventoryRevision;
    NSString *pseudonymKeyID = [self.keyID copy];
    __weak typeof(self) weakSelf = self;
    [self submitLiveDisplayItems:items
                        sessions:sessions
                  pseudonymKeyID:pseudonymKeyID
              inventoryAvailable:available
                    stillCurrent:^BOOL {
        return [weakSelf.keyID isEqualToString:pseudonymKeyID] &&
            weakSelf.qqDisplayInventoryRevision == inventoryRevision;
    }
             sessionStillCurrent:^BOOL(MFPlatformQuickReplySession *session) {
        return session.qqDisplayInventoryRevision == inventoryRevision;
    }
                       onCurrent:nil
                         settled:^(uint64_t revision, NSUInteger mappingCount,
                                   BOOL accepted, BOOL current, NSString *reason) {
        (void)revision; (void)mappingCount; (void)accepted; (void)current; (void)reason;
    }];
}
@end

static MFPlatformQuickReplyLiveDisplayCompletion MFLastCompletion(void) {
    return MFJobs.lastObject[@"completion"];
}

static BOOL MFFail(const char *message) {
    printf("FAIL %s\n", message);
    return NO;
}

static BOOL MFRun(void) {
    MFJobs = [NSMutableArray array];
    Harness *harness = [Harness new];
    NSString *recordID = NSUUID.UUID.UUIDString, *handle = NSUUID.UUID.UUIDString;
    harness.processGeneration = NSUUID.UUID.UUIDString;
    harness.keyID = NSUUID.UUID.UUIDString;
    harness.qqDisplayInventoryRevision = 1;
    MFPlatformQuickReplySession *session = [MFPlatformQuickReplySession new];
    session.identity = recordID;
    session.clientRecordID = recordID;
    session.qqDisplayInventoryRevision = 1;
    harness.sessionsByIdentity = [@{recordID: session} mutableCopy];
    harness.sessionsByHandle = [NSMutableDictionary dictionary];
    NSArray *items = @[@{@"clientRecordID": recordID}];
    NSDictionary *sessions = @{recordID: session};
    NSArray *mappings = @[@{@"clientRecordID": recordID, @"opaqueHandle": handle}];

    [harness submitQQ:items sessions:sessions available:YES];
    if (MFJobs.count != 1 || !harness.publishInFlight || [MFJobs[0][@"revision"] unsignedLongLongValue] != 1) {
        return MFFail("QQ first publication was not submitted as revision 1");
    }
    MFPlatformQuickReplyLiveDisplayCompletion first = MFLastCompletion();
    harness.qqDisplayInventoryRevision = 2;
    first(YES, mappings, @"accepted");
    if (harness.sessionsByHandle.count || harness.liveDisplayHasCompletedPublication || harness.publishInFlight) {
        return MFFail("QQ pending unavailable revision skipped or stale handles installed after old acceptance");
    }
    harness.qqDisplayInventoryRevision = 1;
    first(YES, mappings, @"accepted");
    [harness submitQQ:items sessions:sessions available:YES];
    if (harness.sessionsByHandle[handle] != session || ![session.opaqueHandle isEqualToString:handle] ||
        MFJobs.count != 1) {
        return MFFail("QQ current acceptance must install handles and restore unchanged dedup");
    }

    // A connection change forgets completion; the same items go out again.
    harness.liveDisplayHasCompletedPublication = NO;
    [harness submitQQ:items sessions:sessions available:YES];
    MFLastCompletion()(NO, @[], @"transport-exhausted");
    [harness submitQQ:items sessions:sessions available:YES];
    if (MFJobs.count != 3) {
        return MFFail("QQ uncertain failed publication reused old server-state dedup cache");
    }
    harness.clientConnectionRevision += 1;
    [harness.sessionsByHandle removeAllObjects];
    NSUInteger rememberCalls = harness.rememberCalls;
    MFLastCompletion()(YES, mappings, @"accepted");
    if (harness.sessionsByHandle.count || harness.liveDisplayHasCompletedPublication ||
        harness.rememberCalls != rememberCalls) {
        return MFFail("QQ old connection acceptance must not reinstall retired mappings or confirmation");
    }

    // One publication in flight: a newer inventory waits and goes out when
    // the current one settles.
    [harness submitQQ:items sessions:sessions available:YES];
    if (!harness.publishInFlight) {
        return MFFail("QQ resubmission after the connection change did not start");
    }
    harness.publishPending = YES;
    MFLastCompletion()(YES, mappings, @"accepted");
    if (harness.publishSessionsCalls != 1 || harness.publishPending || harness.publishInFlight) {
        return MFFail("QQ pending inventory must publish once the in-flight one settles");
    }

    // The transport settles even a refused submission; until then the
    // publication stays in flight so nothing overlaps it.
    MFTransportRefuses = YES;
    harness.liveDisplayHasCompletedPublication = NO;
    [harness submitQQ:items sessions:sessions available:YES];
    MFTransportRefuses = NO;
    if (!harness.publishInFlight) {
        return MFFail("a refused submission must stay in flight until its completion settles");
    }
    MFLastCompletion()(NO, @[], @"not-started");
    if (harness.publishInFlight || harness.liveDisplayHasCompletedPublication) {
        return MFFail("a settled refusal must release the flight without confirming");
    }

    // Unavailable inventory publishes empty and confirms without handles.
    [harness submitQQ:@[] sessions:@{} available:NO];
    MFLastCompletion()(YES, @[], @"accepted");
    if (!harness.liveDisplayHasCompletedPublication || harness.sessionsByHandle.count ||
        harness.lastCompletedLiveDisplayInventoryAvailable) {
        return MFFail("QQ unavailable inventory must confirm an empty publication");
    }
    [harness submitQQ:@[] sessions:@{} available:NO];
    if (MFJobs.count != 6) {
        return MFFail("QQ unchanged unavailable inventory must be deduplicated");
    }
    // 2026-11-25 audit B39. A complete inventory is confirmed again, then
    // SpringBoard loses its Dock host: a changed inventory is held back, a
    // revocation and a new connection's first publication are not, and a
    // host attaching lets the held inventory out.
    NSString *demandRecord = NSUUID.UUID.UUIDString, *demandHandle = NSUUID.UUID.UUIDString;
    MFPlatformQuickReplySession *demandSession = [MFPlatformQuickReplySession new];
    demandSession.identity = @"demand"; demandSession.clientRecordID = demandRecord;
    demandSession.qqDisplayInventoryRevision = harness.qqDisplayInventoryRevision;
    harness.sessionsByIdentity[@"demand"] = demandSession;
    NSArray *firstItems = @[@{@"clientRecordID": demandRecord, @"ordinal": @0}];
    NSArray *changedItems = @[@{@"clientRecordID": demandRecord, @"ordinal": @0, @"hasUnread": @YES}];
    NSUInteger jobsBefore = MFJobs.count;
    [harness submitQQ:firstItems sessions:@{demandRecord: demandSession} available:YES];
    MFLastCompletion()(YES, @[@{@"clientRecordID": demandRecord, @"opaqueHandle": demandHandle}], @"accepted");
    if (MFJobs.count != jobsBefore + 1 || !harness.liveDisplayHasCompletedPublication ||
        !harness.lastCompletedLiveDisplayInventoryAvailable) {
        return MFFail("the available inventory must be confirmed before the demand scenarios");
    }
    MFDockDemand = NO;
    [harness submitQQ:changedItems sessions:@{demandRecord: demandSession} available:YES];
    if (MFJobs.count != jobsBefore + 1 || !harness.liveDisplayDeferredUntilDockDemand || harness.publishInFlight ||
        !harness.liveDisplayHasCompletedPublication) {
        return MFFail("without a Dock host a changed inventory must be held back, not submitted");
    }
    MFDockDemand = YES;
    [harness submitQQ:changedItems sessions:@{demandRecord: demandSession} available:YES];
    if (MFJobs.count != jobsBefore + 2 || harness.liveDisplayDeferredUntilDockDemand) {
        return MFFail("with a Dock host the held inventory must go out");
    }
    MFLastCompletion()(YES, @[@{@"clientRecordID": demandRecord, @"opaqueHandle": demandHandle}], @"accepted");
    MFDockDemand = NO;
    [harness submitQQ:@[] sessions:@{} available:NO];
    if (MFJobs.count != jobsBefore + 3 || harness.liveDisplayDeferredUntilDockDemand) {
        return MFFail("a revocation must be submitted even without a Dock host");
    }
    MFLastCompletion()(YES, @[], @"accepted");
    [harness submitQQ:firstItems sessions:@{demandRecord: demandSession} available:YES];
    if (MFJobs.count != jobsBefore + 4) {
        return MFFail("after a revocation the next available inventory must be submitted even without a Dock host");
    }
    MFLastCompletion()(YES, @[@{@"clientRecordID": demandRecord, @"opaqueHandle": demandHandle}], @"accepted");
    harness.clientConnectionRevision += 1;
    harness.liveDisplayHasCompletedPublication = NO;   // what clientConnectionDidChange: does
    [harness submitQQ:changedItems sessions:@{demandRecord: demandSession} available:YES];
    if (MFJobs.count != jobsBefore + 5 || harness.liveDisplayDeferredUntilDockDemand) {
        return MFFail("the first publication of a new connection must be submitted even without a Dock host");
    }
    // 2026-11-27: the inventory is held back only while the user is in the App. In
    // the background it goes out without a Dock host, as before 1.0.4-015.
    MFLastCompletion()(YES, @[@{@"clientRecordID": demandRecord, @"opaqueHandle": demandHandle}], @"accepted");
    NSUInteger jobsInBackground = MFJobs.count;
    MFForeground = NO;
    [harness submitQQ:firstItems sessions:@{demandRecord: demandSession} available:YES];
    if (MFJobs.count != jobsInBackground + 1 || harness.liveDisplayDeferredUntilDockDemand) {
        return MFFail("in the background a changed inventory must be submitted without a Dock host");
    }
    MFLastCompletion()(YES, @[@{@"clientRecordID": demandRecord, @"opaqueHandle": demandHandle}], @"accepted");
    MFForeground = YES;
    [harness submitQQ:changedItems sessions:@{demandRecord: demandSession} available:YES];
    if (MFJobs.count != jobsInBackground + 1 || !harness.liveDisplayDeferredUntilDockDemand) {
        return MFFail("in the foreground without a Dock host a changed inventory must still be held back");
    }
    MFForeground = NO;
    [harness submitQQ:changedItems sessions:@{demandRecord: demandSession} available:YES];
    if (MFJobs.count != jobsInBackground + 2 || harness.liveDisplayDeferredUntilDockDemand) {
        return MFFail("leaving the foreground must let the held inventory out");
    }
    MFForeground = YES;
    MFDockDemand = YES;
    puts("QQ live publication epoch tests passed (shared submission + completion + dedup + dock demand + foreground only)");
    return YES;
}

int main(void) {
    @autoreleasepool {
        return MFRun() ? 0 : 1;
    }
}
