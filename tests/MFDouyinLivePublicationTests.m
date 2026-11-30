// Douyin on the live display channel (425), against the real
// MFDouyinQuickReplyAdapter+Live.inc and the shared live publication (434)
// with a stand-in transport.
#import <Foundation/Foundation.h>
#import "MFQuickReplyRuntimeStub.h"
#define MFVerboseLog(...) NSLog(__VA_ARGS__)

#import "../QuickReply/App/MFDouyinInventoryCache.h"
#import "../QuickReply/Shared/MFDouyinSessionIdentity.h"
#import "../QuickReply/Shared/MFNotificationIdentityChallenge.h"
#import "../QuickReply/Shared/MFQuickReplyPseudonymKeyMaterial.h"

typedef NS_ENUM(NSUInteger, MFQuickReplyPlatform) {
    MFQuickReplyPlatformUnknown = 0, MFQuickReplyPlatformWeChat, MFQuickReplyPlatformQQ, MFQuickReplyPlatformDouyin,
};
static NSUInteger const MFQuickReplyAvatarByteLimit = 64 * 1024;
typedef void (^MFPlatformQuickReplyClientNotificationIdentityCompletion)(NSString *, NSString *);
typedef void (^MFPlatformQuickReplyClientNotificationIdentityHandler)(
    NSData *, NSArray<NSData *> *, MFPlatformQuickReplyClientNotificationIdentityCompletion);
typedef void (^MFPlatformQuickReplyLiveDisplayCompletion)(BOOL, NSArray<NSDictionary<NSString *, NSString *> *> *, NSString *);

static NSMutableArray<NSDictionary *> *MFJobs;
static MFPlatformQuickReplyClientNotificationIdentityHandler MFHandler;
// 2026-11-25 audit B39: SpringBoard hosts a Dock throughout this fixture.
static BOOL MFQuickReplyDockDemandIsActive(MFQuickReplyPlatform platform) { (void)platform; return YES; }
static BOOL MFObservedApplicationInForeground(void) { return YES; }

@interface MFPlatformQuickReplyTransport : NSObject
@end
@implementation MFPlatformQuickReplyTransport
+ (BOOL)publishLiveDisplayItems:(NSArray *)items pseudonymKeyID:(NSString *)keyID revision:(uint64_t)revision
             inventoryAvailable:(BOOL)available completion:(MFPlatformQuickReplyLiveDisplayCompletion)completion {
    [MFJobs addObject:@{@"items": items, @"keyID": keyID, @"revision": @(revision),
                        @"available": @(available), @"completion": [completion copy]}];
    return YES;
}
+ (BOOL)setClientNotificationIdentityHandler:(MFPlatformQuickReplyClientNotificationIdentityHandler)handler {
    MFHandler = [handler copy];
    return YES;
}
@end

@interface MFPlatformQuickReplySession : NSObject
@property (copy) NSString *identity, *clientRecordID, *opaqueHandle, *nickname;
@property (copy) NSData *avatarData, *stableSessionPseudonym;
@property (copy) NSArray<NSString *> *notificationIdentityCandidates;
@property NSUInteger nativeOrder;
@property uint64_t conversationType, douyinTransferType;
@property int64_t douyinModelType, douyinServiceType;
@property BOOL nativeOrderKnown, unreadStateKnown, hasUnread, unreadPublicationDirty, avatarIsPlaceholder;
@property (copy) NSString *avatarSourceKey;
@property BOOL douyinRouteEligibilityVerified, douyinTransferTypeKnown;
@end
@implementation MFPlatformQuickReplySession @end

@interface Probe : NSObject
@property MFQuickReplyPlatform platform;
@property (strong) MFQuickReplyPseudonymKeyMaterial *douyinPseudonymKeyMaterial;
@property BOOL publishInFlight, unreadDeltaInFlight, publishPending, douyinLiveInventoryKnown, liveDisplayDeferredUntilDockDemand;
@property BOOL douyinInventoryCacheSaveScheduled;
@property (copy) NSURL *cacheDirectory;
@property BOOL liveDisplayHasCompletedPublication, lastCompletedLiveDisplayInventoryAvailable;
@property (copy) NSArray *lastCompletedLiveDisplayItems;
@property uint64_t liveDisplayPublicationRevision, clientConnectionRevision;
@property (copy) NSString *processGeneration, *bundleIdentifier, *selectedIdentity;
@property (strong) NSMutableDictionary<NSString *, MFPlatformQuickReplySession *> *sessionsByIdentity, *sessionsByHandle;
@property (copy) NSArray *rememberedMappings;
- (BOOL)installDouyinNotificationIdentityHandler;
- (void)publishDouyinLiveDisplaySessions;
- (void)restoreDouyinInventoryCache;
- (void)saveDouyinInventoryCacheNow;
@end
MF_RUNTIME_SELF_STUB(Probe)
@implementation Probe
- (void)rememberServerHandleMappings:(NSArray *)mappings { self.rememberedMappings = mappings; }
- (NSURL *)douyinInventoryCacheDirectory { return self.cacheDirectory; }
- (void)publishSessions { [self publishDouyinLiveDisplaySessions]; }
- (MFPlatformQuickReplySession *)upsertIdentity:(NSString *)identity nickname:(NSString *)nickname
                                     avatarData:(NSData *)avatarData realAvatar:(BOOL)realAvatar {
    MFPlatformQuickReplySession *session = self.sessionsByIdentity[identity];
    if (session == nil) {
        session = [MFPlatformQuickReplySession new];
        session.identity = identity;
        session.clientRecordID = NSUUID.UUID.UUIDString;
        self.sessionsByIdentity[identity] = session;
    }
    session.nickname = nickname;
    session.avatarData = avatarData.length > 0 ? avatarData : [@"placeholder" dataUsingEncoding:NSUTF8StringEncoding];
    session.avatarIsPlaceholder = !realAvatar;
    return session;
}
#include "../QuickReply/App/MFDouyinQuickReplyAdapter+Live.inc"
#include "../QuickReply/App/MFQuickReplyLivePublication.inc"
@end

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        fprintf(stderr, "MFDouyinLivePublication test failed: %s\n", message.UTF8String);
        exit(1);
    }
}

static MFPlatformQuickReplySession *MFSession(NSString *conversationID, NSString *shortID, NSUInteger order) {
    MFPlatformQuickReplySession *session = [MFPlatformQuickReplySession new];
    session.identity = [NSString stringWithFormat:@"douyin|%@|%@", conversationID, shortID];
    session.clientRecordID = NSUUID.UUID.UUIDString;
    session.nickname = [@"name-" stringByAppendingString:shortID];
    session.avatarData = [@"avatar" dataUsingEncoding:NSUTF8StringEncoding];
    session.nativeOrder = order;
    session.nativeOrderKnown = YES;
    session.unreadStateKnown = YES;
    session.douyinRouteEligibilityVerified = YES;
    session.douyinTransferTypeKnown = YES;
    return session;
}

static void MFComplete(BOOL accepted) {
    NSDictionary *job = MFJobs.firstObject;
    [MFJobs removeObjectAtIndex:0];
    NSMutableArray *mappings = [NSMutableArray array];
    for (NSDictionary *item in job[@"items"]) {
        [mappings addObject:@{@"clientRecordID": item[@"clientRecordID"], @"opaqueHandle": NSUUID.UUID.UUIDString}];
    }
    MFPlatformQuickReplyLiveDisplayCompletion completion = job[@"completion"];
    completion(accepted, accepted ? mappings : @[], accepted ? @"accepted" : @"rejected");
}

int main(void) {
    @autoreleasepool {
        MFJobs = [NSMutableArray array];
        NSURL *directory = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:
            [@"mf-douyin-live-" stringByAppendingString:NSUUID.UUID.UUIDString]] isDirectory:YES];
        MFQuickReplyPseudonymKeyMaterial *key =
            [MFQuickReplyPseudonymKeyMaterial loadOrCreateNamed:@"douyin" magic:@"MFPSKEY1" inDirectoryURL:directory error:nil];
        Probe *probe = [Probe new];
        probe.platform = MFQuickReplyPlatformDouyin;
        probe.processGeneration = NSUUID.UUID.UUIDString;
        probe.bundleIdentifier = @"com.ss.iphone.ugc.Aweme";
        probe.sessionsByIdentity = [NSMutableDictionary dictionary];
        probe.sessionsByHandle = [NSMutableDictionary dictionary];
        MFPlatformQuickReplySession *first = MFSession(@"0:1:1001:2002", @"7300000000000000001", 0);
        MFPlatformQuickReplySession *second = MFSession(@"0:1:1001:2003", @"7300000000000000002", 1);
        second.avatarIsPlaceholder = YES;
        second.hasUnread = YES;
        MFPlatformQuickReplySession *broken = MFSession(@"x", @"y", 2);
        broken.identity = @"not-a-douyin-identity";
        for (MFPlatformQuickReplySession *session in @[first, second, broken]) {
            probe.sessionsByIdentity[session.identity] = session;
        }
        probe.selectedIdentity = first.identity;

        // Nothing leaves before the key and a committed inventory exist.
        [probe publishDouyinLiveDisplaySessions];
        MFAssert(MFJobs.count == 0, @"no key, no publication");
        probe.douyinPseudonymKeyMaterial = key;
        [probe publishDouyinLiveDisplaySessions];
        MFAssert(MFJobs.count == 0, @"no committed inventory, no publication");
        probe.douyinLiveInventoryKnown = YES;

        // The publication: pseudonyms in native order, never a raw identity.
        [probe publishDouyinLiveDisplaySessions];
        MFAssert(MFJobs.count == 1 && [MFJobs[0][@"available"] boolValue] &&
                     [MFJobs[0][@"keyID"] isEqualToString:key.keyID],
                 @"one complete publication under the Douyin key ID");
        NSArray *items = MFJobs[0][@"items"];
        MFAssert(items.count == 2, @"a session without a Douyin identity is not published");
        MFAssert([items[0][@"clientRecordID"] isEqualToString:first.clientRecordID] &&
                     [items[0][@"ordinal"] unsignedIntValue] == 0 &&
                     [items[0][@"stableSessionPseudonym"] isEqualToData:
                         MFDouyinStableSessionPseudonym(key.key, @"0:1:1001:2002", @"7300000000000000001")] &&
                     [items[0][@"selected"] boolValue] && [items[0][@"activationAvailable"] boolValue],
                 @"the first item carries its keyed pseudonym and selection");
        MFAssert([items[1][@"avatarData"] length] == 0 && [items[1][@"hasUnread"] boolValue],
                 @"a placeholder avatar is sent empty; unread travels with the item");
        NSString *wire = [items description];
        MFAssert([wire rangeOfString:@"douyin|"].location == NSNotFound &&
                     [wire rangeOfString:@"0:1:1001"].location == NSNotFound,
                 @"no raw Douyin identity leaves the process");
        MFAssert([first.notificationIdentityCandidates containsObject:@"7300000000000000001"],
                 @"each published conversation keeps its notification candidates");

        // The answer: handles adopted for exactly the published sessions.
        MFComplete(YES);
        MFAssert(first.opaqueHandle.length == 36 && second.opaqueHandle.length == 36 &&
                     probe.sessionsByHandle.count == 2 && probe.sessionsByHandle[first.opaqueHandle] == first &&
                     probe.liveDisplayHasCompletedPublication && probe.rememberedMappings.count == 2,
                 @"SpringBoard's handles are adopted");
        [probe publishDouyinLiveDisplaySessions];
        MFAssert(MFJobs.count == 0, @"an unchanged inventory is not sent again");

        // A change during a publication waits for it, then publishes.
        first.nickname = @"renamed";
        [probe publishDouyinLiveDisplaySessions];
        MFAssert(MFJobs.count == 1, @"the change publishes");
        second.hasUnread = NO;
        [probe publishDouyinLiveDisplaySessions];
        MFAssert(MFJobs.count == 1 && probe.publishPending, @"a second change waits for the first");
        MFComplete(YES);
        MFAssert(MFJobs.count == 1 && ![MFJobs[0][@"items"][1][@"hasUnread"] boolValue],
                 @"the waiting change publishes right after");
        MFComplete(YES);

        // A conversation that left during the publication: its answer is not adopted.
        NSString *handleBefore = second.opaqueHandle;
        second.nickname = @"leaving";
        [probe publishDouyinLiveDisplaySessions];
        [probe.sessionsByIdentity removeObjectForKey:second.identity];
        MFComplete(YES);
        MFAssert(!probe.liveDisplayHasCompletedPublication && [second.opaqueHandle isEqualToString:handleBefore],
                 @"a superseded answer changes no handle");
        [probe publishDouyinLiveDisplaySessions];
        MFComplete(YES);
        MFAssert(probe.sessionsByHandle.count == 1 && probe.liveDisplayHasCompletedPublication,
                 @"the next publication settles the current inventory");
        // A rejection is not retried in a loop.
        first.nickname = @"rejected";
        [probe publishDouyinLiveDisplaySessions];
        MFComplete(NO);
        MFAssert(MFJobs.count == 0 && !probe.publishInFlight, @"a rejection waits for the next change");

        // Notification challenge: answered inside Douyin from the thread's tokens.
        [probe publishDouyinLiveDisplaySessions];
        MFComplete(YES);
        MFAssert([probe installDouyinNotificationIdentityHandler] && MFHandler != nil, @"the handler installs");
        NSMutableData *challengeKey = [NSMutableData dataWithLength:32];
        arc4random_buf(challengeKey.mutableBytes, challengeKey.length);
        NSMutableArray<NSData *> *tokens = [NSMutableArray array];
        for (NSString *candidate in MFDouyinNotificationThreadCandidates(@"0:07300000000000000001")) {
            [tokens addObject:MFNotificationIdentityChallengeToken(challengeKey, candidate, probe.bundleIdentifier)];
        }
        __block NSString *answer = nil, *answerReason = nil;
        MFHandler(challengeKey, tokens, ^(NSString *recordID, NSString *reason) { answer = recordID; answerReason = reason; });
        MFAssert([answer isEqualToString:first.clientRecordID] && [answerReason isEqualToString:@"matched"],
                 @"the thread names its conversation");
        probe.liveDisplayHasCompletedPublication = NO;
        MFHandler(challengeKey, tokens, ^(NSString *recordID, NSString *reason) { answer = recordID; answerReason = reason; });
        MFAssert(answer == nil && [answerReason isEqualToString:@"not-ready"],
                 @"before a settled publication Douyin answers not-ready");

        // Cold start (426): the last list is saved in Douyin's container and
        // published at once on the next start, routes included.
        first.conversationType = 2;
        first.douyinTransferType = 1;
        first.douyinModelType = 7;
        first.douyinServiceType = 3;
        probe.cacheDirectory = directory;
        [probe saveDouyinInventoryCacheNow];
        NSArray *cached = nil;
        for (NSUInteger attempt = 0; attempt < 200 && cached.count == 0; attempt += 1) {
            [NSThread sleepForTimeInterval:0.01];
            cached = MFDouyinInventoryCacheLoad(directory, key.keyID);
        }
        MFAssert(cached.count == 1 && [cached[0][@"shortID"] isEqualToString:@"7300000000000000001"],
                 @"the current list is saved for the next start");
        Probe *restart = [Probe new];
        restart.platform = MFQuickReplyPlatformDouyin;
        restart.processGeneration = NSUUID.UUID.UUIDString;
        restart.bundleIdentifier = probe.bundleIdentifier;
        restart.sessionsByIdentity = [NSMutableDictionary dictionary];
        restart.sessionsByHandle = [NSMutableDictionary dictionary];
        restart.douyinPseudonymKeyMaterial = key;
        restart.cacheDirectory = directory;
        [MFJobs removeAllObjects];
        [restart restoreDouyinInventoryCache];
        MFPlatformQuickReplySession *restored = restart.sessionsByIdentity[first.identity];
        MFAssert(restored != nil && restart.douyinLiveInventoryKnown && MFJobs.count == 1 &&
                     [MFJobs[0][@"items"] count] == 1 &&
                     [[MFJobs[0][@"items"][0] objectForKey:@"stableSessionPseudonym"]
                         isEqualToData:items[0][@"stableSessionPseudonym"]],
                 @"a cold start publishes the restored list under the same pseudonyms");
        MFAssert(restored.conversationType == 2 && restored.douyinTransferType == 1 &&
                     restored.douyinModelType == 7 && restored.douyinServiceType == 3 &&
                     restored.douyinTransferTypeKnown && restored.douyinRouteEligibilityVerified &&
                     restored.nativeOrder >= 1000000 && [restored.nickname isEqualToString:@"rejected"] &&
                     [[MFJobs[0][@"items"][0] objectForKey:@"activationAvailable"] boolValue],
                 @"restored conversations keep their route, sort after native ones, and can be opened");
        Probe *otherKey = [Probe new];
        otherKey.sessionsByIdentity = [NSMutableDictionary dictionary];
        otherKey.douyinPseudonymKeyMaterial = [MFQuickReplyPseudonymKeyMaterial
            loadOrCreateNamed:@"other" magic:@"MFPSKEY1" inDirectoryURL:directory error:nil];
        otherKey.cacheDirectory = directory;
        [otherKey restoreDouyinInventoryCache];
        MFAssert(otherKey.sessionsByIdentity.count == 0, @"a new key (after a reset) restores nothing");

        [NSFileManager.defaultManager removeItemAtURL:directory error:nil];
        puts("MFDouyinLivePublication tests passed");
    }
    return 0;
}
