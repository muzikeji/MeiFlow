// The SpringBoard barrage pipeline, compiled from its production file against
// stub BulletinBoard headers, a stub bridge that records what is published and
// stub preferences: filtering, composing, coalescing and the tap recall.
#import <Foundation/Foundation.h>
#import <BulletinBoard/BBBulletin.h>
#import <BulletinBoard/BBServer.h>
#include <assert.h>

// The bridge and the preferences are stubbed down to what the pipeline uses.
#pragma clang diagnostic ignored "-Wincomplete-implementation"

#import "Barrage/MFBarrageEventBridge.h"
#import "Barrage/MFBarragePreferences.h"
#import "Barrage/MFBarrageSpringBoardPipeline.h"

@implementation BBBulletin @end

@interface MFTestSectionInfo : NSObject
@property (nonatomic, assign) BOOL previews;
- (BOOL)showsMessagePreview;
- (NSInteger)contentPreviewSetting;
@end
@implementation MFTestSectionInfo
- (BOOL)showsMessagePreview { return self.previews; }
- (NSInteger)contentPreviewSetting { return self.previews ? 0 : 2; }
@end

static _Atomic(BOOL) MFTestPreviewsAllowed = YES;
static dispatch_queue_t MFTestServerQueue;
static const char MFTestServerQueueKey;
@implementation BBServer
- (id)_sectionInfoForSectionID:(NSString *)sectionID effective:(BOOL)effective {
    (void)sectionID; (void)effective;
    assert((MFTestServerQueue == nil || dispatch_get_specific(&MFTestServerQueueKey) != NULL) &&
           "section info is read only on the queue the server published on");
    MFTestSectionInfo *info = [MFTestSectionInfo new];
    info.previews = MFTestPreviewsAllowed;
    return info;
}
@end

static NSMutableArray<NSDictionary *> *MFTestPublished;
static void (^MFTestOpenRequestHandler)(NSDictionary<NSString *, id> *);
@implementation MFBarrageEventBridge
+ (void)publishEvent:(NSDictionary<NSString *, id> *)event {
    @synchronized (MFTestPublished) { [MFTestPublished addObject:event]; }
}
+ (void)setOpenRequestHandler:(void (^)(NSDictionary<NSString *, id> *))handler {
    MFTestOpenRequestHandler = [handler copy];
}
@end

NSNotificationName const MFBarragePreferencesDidReloadNotification = @"test.barrage-preferences.did-reload";
static _Atomic(BOOL) MFTestEnabled = YES;
static _Atomic(BOOL) MFTestWeChatSourceEnabled = YES;
static BOOL MFTestTapOpenEnabled = YES;
static _Atomic(MFBarrageDisplayFormat) MFTestFormat = MFBarrageDisplayFormatFollowSystem;
static _Atomic(NSUInteger) MFTestLimit = 80;
@implementation MFBarragePreferences
+ (instancetype)sharedPreferences {
    static MFBarragePreferences *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [[self alloc] initWithDomain:@"test"]; });
    return shared;
}
- (instancetype)initWithDomain:(NSString *)domain { (void)domain; return [super init]; }
- (BOOL)enabled { return MFTestEnabled; }
- (BOOL)hidesWhenCaptured { return YES; }
- (BOOL)tapOpenEnabled { return MFTestTapOpenEnabled; }
- (MFBarrageDisplayFormat)displayFormat { return MFTestFormat; }
- (NSUInteger)maximumCharacters { return MFTestLimit; }
- (NSUInteger)reloadCount { return 1; }
- (BOOL)sourceEnabledForSectionIdentifier:(NSString *)sectionIdentifier {
    return MFTestWeChatSourceEnabled || ![sectionIdentifier isEqualToString:@"com.tencent.xin"];
}
- (NSDictionary<NSString *, id> *)renderingConfiguration { return @{@"BarrageLaneCount": @1}; }
- (void)reload {}
@end

static NSUInteger MFTestPublishedCount(void) {
    @synchronized (MFTestPublished) { return MFTestPublished.count; }
}

static NSDictionary *MFTestWaitForEvent(NSUInteger index) {
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:6.0];
    while (MFTestPublishedCount() <= index && deadline.timeIntervalSinceNow > 0) {
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
    @synchronized (MFTestPublished) {
        assert(MFTestPublished.count == index + 1 && "expected exactly one deferred publication");
        return MFTestPublished[index];
    }
}

static BBBulletin *MFTestBulletin(NSString *identifier, NSString *section, NSString *title, NSString *message) {
    BBBulletin *bulletin = [BBBulletin new];
    bulletin.bulletinID = identifier;
    bulletin.sectionID = section;
    bulletin.title = title;
    bulletin.message = message;
    bulletin.date = [NSDate date];
    return bulletin;
}

static void MFTestLoneFollowUp(BBServer *server, NSString *section, BOOL receivedPreview, BOOL latestPreview,
                               MFBarrageDisplayFormat flushFormat, NSUInteger flushLimit, NSString *expectedLine) {
    MFTestFormat = MFBarrageDisplayFormatFollowSystem;
    MFTestLimit = 80;
    MFTestPreviewsAllowed = receivedPreview;
    NSUInteger next = MFTestPublishedCount() + 1;
    BBBulletin *first = MFTestBulletin(@"base", section, @"A", @"first");
    BBBulletin *pending = MFTestBulletin(@"pending", section, @"A", @"01234567890123456789X");
    [MFBarrageSpringBoardPipeline handlePublishedBulletin:first server:server destinations:1];
    [MFBarrageSpringBoardPipeline handlePublishedBulletin:pending server:server destinations:1];
    assert(MFTestPublishedCount() == next && "only the first bulletin publishes immediately");
    pending.message = @"later edit";  // The notification text at receipt is the one to render.
    if (receivedPreview != latestPreview) {
        MFTestPreviewsAllowed = latestPreview;
        BBBulletin *other = MFTestBulletin(@"other-sender", section, @"B", @"unrelated");
        [MFBarrageSpringBoardPipeline handlePublishedBulletin:other server:server destinations:1];
        next++;
        assert(MFTestPublishedCount() == next);
    }
    MFTestFormat = flushFormat;
    MFTestLimit = flushLimit;
    NSDictionary *event = MFTestWaitForEvent(next);
    assert([event[@"sectionIdentifier"] isEqual:section] && [event[@"displayLine"] isEqual:expectedLine] &&
           [event[@"privateLine"] isEqual:MFBarragePrivateLine(event[@"appDisplayName"])] &&
           event[@"title"] == nil && event[@"message"] == nil && "a lone follow-up must honor the flush-time policy");
}

static void MFTestPreviewSwitchedOffWhileWaiting(BBServer *server) {
    MFTestFormat = MFBarrageDisplayFormatFollowSystem;
    MFTestLimit = 80;
    MFTestPreviewsAllowed = YES;
    NSString *section = @"com.tencent.mqq";
    NSUInteger next = MFTestPublishedCount() + 1;
    MFTestServerQueue = dispatch_queue_create("test.bulletin-server", DISPATCH_QUEUE_SERIAL);
    dispatch_queue_set_specific(MFTestServerQueue, &MFTestServerQueueKey, (void *)&MFTestServerQueueKey, NULL);
    dispatch_sync(MFTestServerQueue, ^{
        for (NSString *message in @[@"first", @"waiting"]) {
            [MFBarrageSpringBoardPipeline handlePublishedBulletin:MFTestBulletin(message, section, @"P", message)
                                                           server:server destinations:1];
        }
    });
    assert(MFTestPublishedCount() == next && [MFTestPublished[next - 1][@"displayLine"] isEqual:@"QQ · P：first"]);
    MFTestPreviewsAllowed = NO;
    NSDictionary *event = MFTestWaitForEvent(next);
    assert([event[@"displayLine"] isEqual:@"QQ · 新消息"] && [event[@"privateLine"] isEqual:@"QQ · 新消息"] &&
           "a follow-up must not show content once the App's previews are off");

    section = @"com.ss.iphone.ugc.Aweme";
    next = MFTestPublishedCount() + 1;
    MFTestPreviewsAllowed = YES;
    dispatch_queue_t stalled = dispatch_queue_create("test.bulletin-server.stalled", DISPATCH_QUEUE_SERIAL);
    dispatch_queue_set_specific(stalled, &MFTestServerQueueKey, (void *)&MFTestServerQueueKey, NULL);
    MFTestServerQueue = stalled;
    dispatch_sync(stalled, ^{
        for (NSString *message in @[@"first", @"waiting"]) {
            [MFBarrageSpringBoardPipeline handlePublishedBulletin:MFTestBulletin(message, section, @"T", message)
                                                           server:server destinations:1];
        }
    });
    dispatch_suspend(stalled);
    MFTestPreviewsAllowed = NO;
    assert([MFTestWaitForEvent(next)[@"displayLine"] isEqual:@"抖音 · T：waiting"] &&
           "a server queue that does not answer in time leaves the follow-up on the permission seen at receipt");
    dispatch_resume(stalled);
    dispatch_sync(stalled, ^{});
    assert(MFTestPublishedCount() == next + 1 && "the late answer publishes nothing more");
    MFTestServerQueue = nil;
    MFTestPreviewsAllowed = YES;
}

#ifdef MF_BARRAGE_RECENT_BULLETIN_SECONDS
static void MFTestRecallExpiry(BBServer *server) {
    __weak BBBulletin *kept = nil;
    __block NSUInteger opened = 0;
    [MFBarrageSpringBoardPipeline setOpenHandler:^(id bulletin, NSString *section, BOOL conversationGoal) {
        (void)bulletin; (void)section; (void)conversationGoal;
        opened += 1;
    }];
    NSDictionary *request = @{@"eventIdentifier": @"expiring", @"sectionIdentifier": @"com.tencent.xin"};
    @autoreleasepool {
        BBBulletin *bulletin = MFTestBulletin(@"expiring", @"com.tencent.xin", @"张三", @"你好");
        kept = bulletin;
        [MFBarrageSpringBoardPipeline handlePublishedBulletin:bulletin server:server destinations:1];
        MFTestOpenRequestHandler(request);
    }
    assert(MFTestPublishedCount() == 1 && opened == 1 && kept != nil && "a fresh barrage recalls its bulletin");
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:MF_BARRAGE_RECENT_BULLETIN_SECONDS + 3.0];
    while (kept != nil && deadline.timeIntervalSinceNow > 0) {
        @autoreleasepool { [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]]; }
    }
    assert(kept == nil && "an expired bulletin is released without waiting for another barrage");
    MFTestOpenRequestHandler(request);
    assert(opened == 1 && "an expired barrage opens nothing");
}
#endif

static void MFTestGeneratedIdentifiers(BBServer *server) {
    NSString *section = @"com.tencent.xin";
    BBBulletin *left = MFTestBulletin(nil, section, @"Left", @"left");
    BBBulletin *right = MFTestBulletin(nil, section, @"Right", @"right");
    left.publicationDate = right.publicationDate = [NSDate date];
    MFTestFormat = MFBarrageDisplayFormatMessageOnly;
    NSUInteger start = MFTestPublishedCount();
    for (BBBulletin *item in @[left, right]) {
        [MFBarrageSpringBoardPipeline handlePublishedBulletin:item server:server destinations:1];
    }
    assert(MFTestPublishedCount() == start + 2);
    NSString *firstID = MFTestPublished[start][@"eventIdentifier"];
    assert(![firstID isEqual:MFTestPublished[start + 1][@"eventIdentifier"]] &&
           "distinct bulletins without system IDs must not collide at the same publication time");

    for (BBBulletin *item in @[left, right]) {
        [MFBarrageSpringBoardPipeline handlePublishedBulletin:item server:server destinations:1];
    }
    MFTestWaitForEvent(start + 3);  // Both senders have a summary due in the same window.
    NSMutableSet *identifiers = [NSMutableSet set];
    __block BBBulletin *recalled = nil;
    [MFBarrageSpringBoardPipeline setOpenHandler:^(id bulletin, NSString *source, BOOL conversationGoal) {
        assert([source isEqual:section] && conversationGoal);
        recalled = bulletin;
    }];
    for (NSDictionary *event in [MFTestPublished subarrayWithRange:NSMakeRange(start, 4)]) {
        NSString *identifier = event[@"eventIdentifier"];
        assert(![identifiers containsObject:identifier]);
        [identifiers addObject:identifier];
        recalled = nil;
        MFTestOpenRequestHandler(@{@"eventIdentifier": identifier, @"sectionIdentifier": section});
        assert((recalled == left || recalled == right) && [event[@"displayLine"] isEqual:recalled.message]);
    }
    left.title = @"updated";  // A repeat of the same object, admitted without waiting for its old sender.
    [MFBarrageSpringBoardPipeline handlePublishedBulletin:left server:server destinations:1];
    assert(MFTestPublishedCount() == start + 5 && [MFTestPublished.lastObject[@"eventIdentifier"] isEqual:firstID]);
}

static void MFTestAppLevelTapTargets(BBServer *server) {
    MFTestPreviewsAllowed = YES;
    MFTestFormat = MFBarrageDisplayFormatFollowSystem;
    MFTestLimit = 80;
    NSString *douyin = @"com.ss.iphone.ugc.Aweme", *qq = @"com.tencent.mqq";
    NSUInteger next = MFTestPublishedCount() + 8;
    NSMutableDictionary<NSString *, BBBulletin *> *latest = [NSMutableDictionary dictionary];
    for (NSString *section in @[douyin, qq]) {
        for (NSString *who in @[@"S1", @"S2", @"S3", @"S4", @"S5", @"S6"]) {
            if ([who isEqualToString:@"S6"] && [section isEqualToString:douyin]) continue;
            latest[section] = MFTestBulletin([NSString stringWithFormat:@"%@/cap/%@", section, who], section, who, @"behind the cap");
            [MFBarrageSpringBoardPipeline handlePublishedBulletin:latest[section] server:server destinations:1];
        }
    }
    assert(MFTestPublishedCount() == next && "senders past the App cap wait for the App-level flush");
    NSDictionary *summary = MFTestWaitForEvent(next + 1);
    NSDictionary *lone = MFTestPublished[next];
    assert([lone[@"displayLine"] isEqual:@"抖音 · S5：behind the cap"] && [summary[@"displayLine"] isEqual:@"QQ · 2 条新消息"]);
    __block NSArray *opened = nil;
    [MFBarrageSpringBoardPipeline setOpenHandler:^(id bulletin, NSString *source, BOOL conversationGoal) {
        opened = @[bulletin, source, @(conversationGoal)];
    }];
    MFTestOpenRequestHandler(@{@"eventIdentifier": lone[@"eventIdentifier"], @"sectionIdentifier": douyin});
    assert(opened[0] == latest[douyin] && [opened[2] boolValue] &&
           "a barrage that shows one notification opens that conversation");
    MFTestOpenRequestHandler(@{@"eventIdentifier": summary[@"eventIdentifier"], @"sectionIdentifier": qq});
    assert(opened[0] == latest[qq] && ![opened[2] boolValue] && "an App-level count opens the App only");
}

static void MFTestSetSwitch(_Atomic(BOOL) *flag, BOOL value) {
    *flag = value;
    [NSNotificationCenter.defaultCenter postNotificationName:MFBarragePreferencesDidReloadNotification object:nil];
}

static void MFTestSwitchCycles(BBServer *server) {
    MFTestPreviewsAllowed = YES;
    MFTestFormat = MFBarrageDisplayFormatFollowSystem;
    MFTestLimit = 80;
    NSString *lite = @"com.ss.iphone.ugc.aweme.lite";
    NSUInteger next = MFTestPublishedCount() + 1;
    [MFBarrageSpringBoardPipeline handlePublishedBulletin:MFTestBulletin(@"master-first", lite, @"Master", @"first")
                                                   server:server destinations:1];
    [MFBarrageSpringBoardPipeline handlePublishedBulletin:MFTestBulletin(@"master-old", lite, @"Master", @"before off")
                                                   server:server destinations:1];
    MFTestSetSwitch(&MFTestEnabled, NO);
    MFTestSetSwitch(&MFTestEnabled, YES);
    [MFBarrageSpringBoardPipeline handlePublishedBulletin:MFTestBulletin(@"master-new", lite, @"Master", @"after on")
                                                   server:server destinations:1];
    assert(MFTestPublishedCount() == next && "the sender's window still holds after the switch cycle");
    assert([MFTestWaitForEvent(next)[@"displayLine"] isEqual:@"抖音极速版 · Master：after on"] &&
           "the master switch going off drops what was waiting; what arrives once it is back on publishes");

    next = MFTestPublishedCount() + 2;
    for (NSString *section in @[@"com.tencent.xin", @"com.ss.iphone.ugc.Aweme"]) {
        [MFBarrageSpringBoardPipeline handlePublishedBulletin:MFTestBulletin([section stringByAppendingString:@"/first"], section, @"Source", @"first")
                                                       server:server destinations:1];
        [MFBarrageSpringBoardPipeline handlePublishedBulletin:MFTestBulletin([section stringByAppendingString:@"/old"], section, @"Source", @"waiting")
                                                       server:server destinations:1];
    }
    assert(MFTestPublishedCount() == next);
    MFTestSetSwitch(&MFTestWeChatSourceEnabled, NO);
    MFTestSetSwitch(&MFTestWeChatSourceEnabled, YES);
    assert([MFTestWaitForEvent(next)[@"displayLine"] isEqual:@"抖音 · Source：waiting"] &&
           "a source going off drops its own waiting barrages only");
}

int main(void) {
    @autoreleasepool {
        MFTestPublished = [NSMutableArray array];
        BBServer *server = [BBServer new];
        NSDate *beforeLoad = [NSDate dateWithTimeIntervalSinceNow:-60];
        [MFBarrageSpringBoardPipeline start];
        assert([MFBarrageSpringBoardPipeline.monitoredSectionIdentifiers containsObject:@"com.tencent.xin"]);
#ifdef MF_BARRAGE_RECENT_BULLETIN_SECONDS
        MFTestRecallExpiry(server);
        NSLog(@"PASS barrage recall expiry: an expired bulletin is released and no longer opens");
        return 0;
#endif

        // Filtering: unmonitored, notification-center only, published before load, source off, master switch off.
        [MFBarrageSpringBoardPipeline handlePublishedBulletin:MFTestBulletin(@"other", @"com.example.app", @"t", @"m")
                                                       server:server destinations:1];
        [MFBarrageSpringBoardPipeline handlePublishedBulletin:MFTestBulletin(@"center", @"com.tencent.xin", @"t", @"m")
                                                       server:server destinations:2];
        BBBulletin *old = MFTestBulletin(@"old", @"com.tencent.xin", @"t", @"m");
        old.publicationDate = beforeLoad;
        [MFBarrageSpringBoardPipeline handlePublishedBulletin:old server:server destinations:1];
        MFTestWeChatSourceEnabled = NO;
        [MFBarrageSpringBoardPipeline handlePublishedBulletin:MFTestBulletin(@"off", @"com.tencent.xin", @"t", @"m")
                                                       server:server destinations:1];
        MFTestWeChatSourceEnabled = YES;
        MFTestEnabled = NO;
        [MFBarrageSpringBoardPipeline handlePublishedBulletin:MFTestBulletin(@"disabled", @"com.tencent.xin", @"t", @"m")
                                                       server:server destinations:1];
        MFTestEnabled = YES;
        assert(MFTestPublishedCount() == 0 && "filtered bulletins publish nothing");

        // One line composed in SpringBoard; the title and message stay here.
        BBBulletin *first = MFTestBulletin(@"first", @"com.tencent.xin", @"张三", @"你好\n世界");
        [MFBarrageSpringBoardPipeline handlePublishedBulletin:first server:server destinations:1];
        assert(MFTestPublishedCount() == 1);
        NSDictionary *event = MFTestPublished[0];
        assert([event[@"eventIdentifier"] isEqual:@"first"] && [event[@"sectionIdentifier"] isEqual:@"com.tencent.xin"]);
        assert([event[@"displayLine"] isEqual:@"微信 · 张三：你好 世界"] && [event[@"privateLine"] isEqual:@"微信 · 新消息"]);
        assert(event[@"title"] == nil && event[@"message"] == nil && [event[@"barrageConfiguration"] isEqual:@{@"BarrageLaneCount": @1}]);

        // The App's "Show Previews" off: follow-system shows the App name only.
        MFTestPreviewsAllowed = NO;
        [MFBarrageSpringBoardPipeline handlePublishedBulletin:MFTestBulletin(@"hidden", @"com.tencent.mqq", @"李四", @"secret")
                                                       server:server destinations:1];
        assert(MFTestPublishedCount() == 2 && [MFTestPublished[1][@"displayLine"] isEqual:@"QQ · 新消息"]);
        MFTestPreviewsAllowed = YES;

        // A burst from one sender is absorbed, then summarized when the window closes.
        BBBulletin *second = MFTestBulletin(@"second", @"com.tencent.xin", @"张三", @"again");
        BBBulletin *third = MFTestBulletin(@"third", @"com.tencent.xin", @"张三", @"and again");
        [MFBarrageSpringBoardPipeline handlePublishedBulletin:second server:server destinations:1];
        [MFBarrageSpringBoardPipeline handlePublishedBulletin:third server:server destinations:1];
        assert(MFTestPublishedCount() == 2 && "a sender's follow-ups wait for the summary");
        NSDictionary *summary = MFTestWaitForEvent(2);
        assert([summary[@"displayLine"] isEqual:@"微信 · 张三 · 2 条新消息"] &&
               [summary[@"privateLine"] isEqual:@"微信 · 2 条新消息"] &&
               [summary[@"eventIdentifier"] hasPrefix:@"com.tencent.xin/summary/"]);

        // A tap recalls the bulletin kept for its barrage, for the same section only.
        __block NSMutableArray *opened = [NSMutableArray array];
        [MFBarrageSpringBoardPipeline setOpenHandler:^(id bulletin, NSString *section, BOOL conversationGoal) {
            [opened addObject:@[bulletin ?: NSNull.null, section, @(conversationGoal)]];
        }];
        assert(MFTestOpenRequestHandler != nil);
        MFTestOpenRequestHandler(@{@"eventIdentifier": @"first", @"sectionIdentifier": @"com.tencent.xin"});
        assert(opened.count == 1 && opened[0][0] == first && [opened[0][1] isEqual:@"com.tencent.xin"] && [opened[0][2] boolValue]);
        MFTestOpenRequestHandler(@{@"eventIdentifier": @"first", @"sectionIdentifier": @"com.tencent.mqq"});
        MFTestOpenRequestHandler(@{@"eventIdentifier": @"unknown", @"sectionIdentifier": @"com.tencent.xin"});
        MFTestOpenRequestHandler(@{@"eventIdentifier": @"second", @"sectionIdentifier": @"com.tencent.xin"});
        assert(opened.count == 1 && "a wrong section, an unknown or an absorbed barrage opens nothing");
        MFTestOpenRequestHandler(@{@"eventIdentifier": summary[@"eventIdentifier"], @"sectionIdentifier": @"com.tencent.xin"});
        assert(opened.count == 2 && opened[1][0] == third && [opened[1][2] boolValue] &&
               "a sender's summary opens that conversation with its latest bulletin");
        // With "tap to open" off, a request still in flight opens nothing.
        MFTestTapOpenEnabled = NO;
        MFTestOpenRequestHandler(@{@"eventIdentifier": @"first", @"sectionIdentifier": @"com.tencent.xin"});
        assert(opened.count == 2 && "a switched-off tap opens nothing");
        MFTestTapOpenEnabled = YES;
        MFTestOpenRequestHandler(@{@"eventIdentifier": @"first", @"sectionIdentifier": @"com.tencent.xin"});
        assert(opened.count == 3 && "switching it back on restores the recall");
        MFTestLoneFollowUp(server, @"com.tencent.mqq", YES, YES, MFBarrageDisplayFormatAppOnly, 80, @"QQ · 新消息");
        MFTestLoneFollowUp(server, @"com.tencent.xin", YES, YES, MFBarrageDisplayFormatMessageOnly, 20, @"01234567890123456789…");
        MFTestLoneFollowUp(server, @"com.ss.iphone.ugc.Aweme", YES, NO, MFBarrageDisplayFormatFollowSystem, 80, @"抖音 · 新消息");
        MFTestLoneFollowUp(server, @"com.ss.iphone.ugc.aweme.lite", NO, YES, MFBarrageDisplayFormatFollowSystem, 80, @"抖音极速版 · 新消息");
        MFTestPreviewSwitchedOffWhileWaiting(server);
        MFTestGeneratedIdentifiers(server);
        MFTestAppLevelTapTargets(server);
        MFTestSwitchCycles(server);
        NSLog(@"PASS barrage SpringBoard pipeline: filtering, composing, burst summary, deferred content policy and preview re-read, distinct and App-level tap targets, tap switch, master and source switch cycles");
    }
    return 0;
}
