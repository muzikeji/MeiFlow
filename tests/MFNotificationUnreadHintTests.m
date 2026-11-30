#import <Foundation/Foundation.h>
#import "MFPlatformQuickReplyTransport.h"
#import "MFQuickReplyPlatform.h"
#include <assert.h>
// 2026-11-27: a notification can only suggest that a conversation has unread
// messages. SpringBoard shows the mark at once, but the App owns the unread
// state: the mark stays only if the App confirms it (its inventory or its own
// unread delta), and is withdrawn when the App says nothing for
// MF_NOTIFICATION_UNREAD_HINT_SECONDS. Before this, a mark the App never
// confirmed (the message was read before the App published "unread") stayed
// on the Dock until the user tapped that conversation. The real server units
// run here; only the wire is replaced by direct calls.
@interface MFPlatformQuickReplyTransport (Boundary)
+ (CFDataRef)handleSpringBoardMessageID:(SInt32)messageID data:(CFDataRef)data expectedPlatform:(MFQuickReplyPlatform)platform CF_RETURNS_RETAINED;
@end

static MFQuickReplyPlatform platform;
static NSString *bundle;
static NSTimeInterval const lifetime = MF_NOTIFICATION_UNREAD_HINT_SECONDS;

static NSDictionary *send(SInt32 message, NSDictionary *request) {
    NSData *wire = [NSPropertyListSerialization dataWithPropertyList:request format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
    CFDataRef data = [MFPlatformQuickReplyTransport handleSpringBoardMessageID:message data:(__bridge CFDataRef)wire expectedPlatform:platform];
    assert(data);
    return [NSPropertyListSerialization propertyListWithData:CFBridgingRelease(data) options:0 format:NULL error:nil];
}
static void pump(NSTimeInterval seconds) {
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}
static NSMutableDictionary *hello(void) {
    NSString *name = platform == MFQuickReplyPlatformWeChat ? @"wechat" : platform == MFQuickReplyPlatformQQ ? @"qq" : @"douyin";
    NSString *process = platform == MFQuickReplyPlatformWeChat ? @"WeChat" : platform == MFQuickReplyPlatformQQ ? @"QQ" : @"Aweme";
    NSMutableDictionary *auth = [@{@"protocolVersion": @1, @"op": @"hello", @"platform": name, @"bundleIdentifier": bundle,
        @"processName": process, @"processGeneration": NSUUID.UUID.UUIDString, @"clientNonce": NSUUID.UUID.UUIDString} mutableCopy];
    NSDictionary *reply = send(100, auth);
    assert([reply[@"status"] isEqual:@"ok"]);
    auth[@"serverNonce"] = reply[@"serverNonce"];
    [auth removeObjectForKey:@"processName"];
    return auth;
}
static NSDictionary *item(NSString *record, unsigned char pseudonym, NSUInteger ordinal, BOOL selected, BOOL unread) {
    NSMutableData *stable = [NSMutableData dataWithLength:32];
    ((unsigned char *)stable.mutableBytes)[0] = pseudonym;
    return @{@"clientRecordID": record, @"stableSessionPseudonym": stable, @"ordinal": @(ordinal),
             @"avatarData": [@"avatar" dataUsingEncoding:NSUTF8StringEncoding], @"nickname": @"",
             @"selected": @(selected), @"hasUnread": @(unread), @"activationAvailable": @YES};
}
static NSDictionary *publish(NSDictionary *auth, NSString *keyID, NSUInteger revision, NSArray *items) {
    NSMutableDictionary *publication = [auth mutableCopy];
    publication[@"op"] = @"publish-live-display-v2";
    publication[@"revision"] = @(revision);
    publication[@"pseudonymKeyID"] = keyID;
    publication[@"rebindComplete"] = @YES;
    publication[@"items"] = items;
    NSDictionary *reply = send(105, publication);
    assert([reply[@"status"] isEqual:@"ok"]);
    return reply;
}
// The App's own unread delta (message 104).
static BOOL appDelta(NSDictionary *auth, NSString *handle, BOOL unread) {
    NSMutableDictionary *request = [auth mutableCopy];
    request[@"op"] = @"unread-update";
    request[@"changes"] = @[@{@"opaqueHandle": handle, @"hasUnread": @(unread)}];
    return [send(104, request)[@"status"] isEqual:@"ok"];
}
// A bulletin for `record`: SpringBoard registers the challenge and queues the
// unread lookup, the App fetches it and answers with the matching record.
static void notificationMarksUnread(NSDictionary *auth, NSString *record) {
    NSString *challenge = [MFPlatformQuickReplyTransport registerNotificationIdentityChallengeForBundleIdentifier:bundle
        challengeKey:[NSMutableData dataWithLength:32] candidateTokens:@[[NSMutableData dataWithLength:32]] timeToLive:5];
    assert(challenge.length == 36);
    NSString *requestID = [MFPlatformQuickReplyTransport enqueueNotificationUnreadForBundleIdentifier:bundle
        challengeIdentifier:challenge hasUnread:YES timeToLive:3
        completion:^(__unused NSString *rid, __unused BOOL ack, __unused BOOL ok, __unused NSString *reason) {}];
    assert(requestID.length == 36);
    NSMutableDictionary *fetch = [auth mutableCopy];
    fetch[@"op"] = @"fetch";
    NSDictionary *command = send(102, fetch);
    assert([command[@"commandKind"] isEqual:@"notification-lookup"] && [command[@"requestID"] isEqual:requestID]);
    NSMutableDictionary *ack = [auth mutableCopy];
    ack[@"op"] = @"notification-lookup-ack";
    ack[@"requestID"] = requestID;
    ack[@"clientRecordID"] = record;
    ack[@"reasonCode"] = @"matched";
    assert([send(108, ack)[@"status"] isEqual:@"ok"]);
}
static BOOL shown(NSUInteger index) {
    return [[MFPlatformQuickReplyTransport latestSpringBoardSnapshotForBundleIdentifier:bundle][@"items"][index][@"hasUnread"] boolValue];
}

int main(int argc, const char **argv) { @autoreleasepool {
    assert(argc == 2);
    NSString *mode = @(argv[1]);
    platform = MFQuickReplyPlatformWeChat;
    if ([mode hasPrefix:@"qq-"]) { platform = MFQuickReplyPlatformQQ; mode = [mode substringFromIndex:3]; }
    if ([mode hasPrefix:@"douyin-"]) { platform = MFQuickReplyPlatformDouyin; mode = [mode substringFromIndex:7]; }
    bundle = MFQuickReplyPlatformBundleIdentifier(platform);
    NSMutableDictionary *auth = hello();
    NSString *keyID = NSUUID.UUID.UUIDString, *record = NSUUID.UUID.UUIDString, *other = NSUUID.UUID.UUIDString;
    BOOL open = [mode isEqual:@"open-conversation-not-marked"];
    BOOL staleInventory = [mode isEqual:@"expiry-restores-app-read"];
    NSDictionary *published = publish(auth, keyID, 1, @[item(record, 0, 0, open, staleInventory), item(other, 1, 1, NO, NO)]);
    NSString *handle = published[@"mappings"][0][@"opaqueHandle"];
    __block NSDictionary *delivered = nil;
    __block NSUInteger deliveries = 0;
    id token = [NSNotificationCenter.defaultCenter addObserverForName:MFPlatformQuickReplySnapshotDidChangeNotification
        object:MFPlatformQuickReplyTransport.class queue:nil usingBlock:^(NSNotification *note) {
            delivered = note.userInfo[MFPlatformQuickReplySnapshotUserInfoKey];
            deliveries += 1;
        }];
    if (staleInventory) {
        // Douyin: the inventory still says unread, the App's later delta said read.
        assert(shown(0) && appDelta(auth, handle, NO) && !shown(0));
    }
    assert(!shown(0) && !shown(1));
    notificationMarksUnread(auth, record);

    if (open) {
        assert(!shown(0) && "the conversation that is open in the window is being read: a bulletin for it marks nothing");
        pump(lifetime + 0.3);
        assert(!shown(0));
    } else {
        assert(shown(0) && !shown(1) && [delivered[@"items"][0][@"hasUnread"] boolValue] && "the mark shows at once");
    }

    if ([mode isEqual:@"unconfirmed-expires"]) {
        // The App read the message before it ever published "unread": its
        // inventory is unchanged, so it sends nothing.
        NSUInteger before = deliveries;
        pump(lifetime + 0.3);
        assert(!shown(0) && "a mark the App never confirmed is withdrawn");
        assert(deliveries == before + 1 && ![delivered[@"items"][0][@"hasUnread"] boolValue] && "and the Dock is told once");
    } else if ([mode isEqual:@"confirmed-by-inventory"]) {
        publish(auth, keyID, 2, @[item(record, 0, 0, NO, YES), item(other, 1, 1, NO, NO)]);
        pump(lifetime + 0.3);
        assert(shown(0) && "the App's inventory confirmed the mark: it is the App's unread state now");
        publish(auth, keyID, 3, @[item(record, 0, 0, NO, NO), item(other, 1, 1, NO, NO)]);
        assert(!shown(0) && "and the App's next inventory clears it");
    } else if ([mode isEqual:@"confirmed-by-app-delta"]) {
        assert(appDelta(auth, handle, YES));
        pump(lifetime + 0.3);
        assert(shown(0) && "the App's own delta confirmed the mark");
        assert(appDelta(auth, handle, NO) && !shown(0));
    } else if ([mode isEqual:@"app-read-delta"]) {
        assert(appDelta(auth, handle, NO) && !shown(0));
        NSUInteger before = deliveries;
        pump(lifetime + 0.3);
        assert(!shown(0) && deliveries == before && "nothing is left to withdraw");
    } else if ([mode isEqual:@"renewed-by-next-bulletin"]) {
        pump(lifetime * 0.6);
        notificationMarksUnread(auth, record);
        pump(lifetime * 0.6);
        assert(shown(0) && "a second bulletin for the conversation restarts the wait");
        pump(lifetime * 0.6 + 0.3);
        assert(!shown(0));
    } else if ([mode isEqual:@"inventory-without-it-waits"]) {
        // Another conversation changed; this one still reads as "no unread".
        publish(auth, keyID, 2, @[item(other, 1, 0, NO, YES), item(record, 0, 1, NO, NO)]);
        assert([[MFPlatformQuickReplyTransport latestSpringBoardSnapshotForBundleIdentifier:bundle][@"items"][1][@"hasUnread"] boolValue] &&
               "an inventory that may predate the message does not withdraw the mark early");
        pump(lifetime + 0.3);
        NSArray *items = [MFPlatformQuickReplyTransport latestSpringBoardSnapshotForBundleIdentifier:bundle][@"items"];
        assert(![items[1][@"hasUnread"] boolValue] && [items[0][@"hasUnread"] boolValue] && "only the unconfirmed mark is withdrawn");
    } else if ([mode isEqual:@"selection-does-not-confirm"]) {
        // WeChat: the user opened the conversation inside the window. That is
        // a selection delta, not the App's word on what is unread.
        NSMutableDictionary *selection = [auth mutableCopy];
        selection[@"op"] = @"publish-live-selection-v1";
        selection[@"selectedClientRecordID"] = record;
        assert([send(107, selection)[@"status"] isEqual:@"ok"] && shown(0));
        pump(lifetime + 0.3);
        assert(!shown(0) && "a selection delta confirms nothing: the mark is still withdrawn");
    } else if ([mode isEqual:@"activation-clears"]) {
        NSString *requestID = [MFPlatformQuickReplyTransport enqueueActivationForBundleIdentifier:bundle opaqueHandle:handle timeToLive:2
            completion:^(__unused NSString *rid, __unused BOOL ack, __unused BOOL ok, __unused NSString *reason) {}];
        assert(requestID.length == 36);
        NSMutableDictionary *fetch = [auth mutableCopy];
        fetch[@"op"] = @"fetch";
        assert([send(102, fetch)[@"requestID"] isEqual:requestID]);
        NSMutableDictionary *ack = [auth mutableCopy];
        ack[@"op"] = @"ack";
        ack[@"requestID"] = requestID;
        ack[@"success"] = @YES;
        ack[@"reasonCode"] = @"completed";
        assert([send(103, ack)[@"status"] isEqual:@"ok"] && !shown(0));
        NSUInteger before = deliveries;
        pump(lifetime + 0.3);
        assert(!shown(0) && deliveries == before && "opening the conversation settled the mark");
    } else if (staleInventory) {
        pump(lifetime + 0.3);
        assert(!shown(0) && "withdrawing the mark returns to what the App last said (read), not to its older inventory");
    } else if ([mode isEqual:@"new-process-drops-marks"]) {
        auth = hello();
        published = publish(auth, keyID, 1, @[item(record, 0, 0, NO, NO), item(other, 1, 1, NO, NO)]);
        assert(!shown(0));
        NSUInteger before = deliveries;
        pump(lifetime + 0.3);
        assert(!shown(0) && deliveries == before && "a mark made for the previous process is gone with it");
    } else if (!open) {
        abort();
    }
    NSDictionary *current = [MFPlatformQuickReplyTransport latestSpringBoardSnapshotForBundleIdentifier:bundle];
    assert((delivered == nil || [current isEqual:delivered]) && "the Dock holds the server's snapshot");
    [NSNotificationCenter.defaultCenter removeObserver:token];
    printf("PASS notification unread mark %s\n", argv[1]);
} return 0; }
