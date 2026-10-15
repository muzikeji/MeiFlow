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

static BOOL MFTestPreviewsAllowed = YES;
@implementation BBServer
- (id)_sectionInfoForSectionID:(NSString *)sectionID effective:(BOOL)effective {
    (void)sectionID; (void)effective;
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

static BOOL MFTestSourceEnabled = YES;
static BOOL MFTestTapOpenEnabled = YES;
@implementation MFBarragePreferences
+ (instancetype)sharedPreferences {
    static MFBarragePreferences *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [[self alloc] initWithDomain:@"test"]; });
    return shared;
}
- (instancetype)initWithDomain:(NSString *)domain { (void)domain; return [super init]; }
- (BOOL)enabled { return YES; }
- (BOOL)hidesWhenCaptured { return YES; }
- (BOOL)tapOpenEnabled { return MFTestTapOpenEnabled; }
- (MFBarrageDisplayFormat)displayFormat { return MFBarrageDisplayFormatFollowSystem; }
- (NSUInteger)maximumCharacters { return 80; }
- (NSUInteger)reloadCount { return 1; }
- (BOOL)sourceEnabledForSectionIdentifier:(NSString *)sectionIdentifier { (void)sectionIdentifier; return MFTestSourceEnabled; }
- (NSDictionary<NSString *, id> *)renderingConfiguration { return @{@"BarrageLaneCount": @1}; }
- (void)reload {}
@end

static NSUInteger MFTestPublishedCount(void) {
    @synchronized (MFTestPublished) { return MFTestPublished.count; }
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

int main(void) {
    @autoreleasepool {
        MFTestPublished = [NSMutableArray array];
        BBServer *server = [BBServer new];
        NSDate *beforeLoad = [NSDate dateWithTimeIntervalSinceNow:-60];
        [MFBarrageSpringBoardPipeline start];
        assert([MFBarrageSpringBoardPipeline.monitoredSectionIdentifiers containsObject:@"com.tencent.xin"]);

        // Filtering: unmonitored, notification-center only, published before load, source off.
        [MFBarrageSpringBoardPipeline handlePublishedBulletin:MFTestBulletin(@"other", @"com.example.app", @"t", @"m")
                                                       server:server destinations:1];
        [MFBarrageSpringBoardPipeline handlePublishedBulletin:MFTestBulletin(@"center", @"com.tencent.xin", @"t", @"m")
                                                       server:server destinations:2];
        BBBulletin *old = MFTestBulletin(@"old", @"com.tencent.xin", @"t", @"m");
        old.publicationDate = beforeLoad;
        [MFBarrageSpringBoardPipeline handlePublishedBulletin:old server:server destinations:1];
        MFTestSourceEnabled = NO;
        [MFBarrageSpringBoardPipeline handlePublishedBulletin:MFTestBulletin(@"off", @"com.tencent.xin", @"t", @"m")
                                                       server:server destinations:1];
        MFTestSourceEnabled = YES;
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
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:6.0];
        while (MFTestPublishedCount() < 3 && [deadline timeIntervalSinceNow] > 0) {
            [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        }
        assert(MFTestPublishedCount() == 3);
        NSDictionary *summary = MFTestPublished[2];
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
        NSLog(@"PASS barrage SpringBoard pipeline: filtering, SpringBoard-composed line, preview permission, burst summary, tap recall, tap-open switch");
    }
    return 0;
}
