#import <Foundation/Foundation.h>
#include <assert.h>
#include <unistd.h>
#import "../QuickReply/Shared/MFQuickReplyDockDemand.h"
// 2026-11-25 audit B39: the per-platform "a Dock host is attached" state that
// SpringBoard publishes and the platform's App reads. The real unit runs
// against the Mac's notifyd.
int main(void) { @autoreleasepool {
    NSString *unique = [NSString stringWithFormat:@"com.xcode.meiflow.tests.dock-demand.%d.%@", getpid(), NSUUID.UUID.UUIDString];
    BOOL published = YES;
    assert(MFQuickReplyDockDemandStateForName(unique.UTF8String, &published) && !published &&
           "a name nobody published reads as active: the App keeps publishing as before");
    assert(MFQuickReplyDockDemandStateForName(NULL, &published) && !published);
    MFQuickReplyDockDemandPublishForName(unique.UTF8String, NO);
    assert(!MFQuickReplyDockDemandStateForName(unique.UTF8String, &published) && published && "published inactive");
    MFQuickReplyDockDemandPublishForName(unique.UTF8String, YES);
    assert(MFQuickReplyDockDemandStateForName(unique.UTF8String, &published) && published && "published active");
    MFQuickReplyDockDemandPublishForName(unique.UTF8String, NO);
    assert(!MFQuickReplyDockDemandStateForName(unique.UTF8String, NULL));

    // The three platforms are independent; an unknown platform is always active.
    MFQuickReplyDockDemandResetAll();
    assert(!MFQuickReplyDockDemandIsActive(MFQuickReplyPlatformWeChat) && !MFQuickReplyDockDemandIsActive(MFQuickReplyPlatformQQ) &&
           !MFQuickReplyDockDemandIsActive(MFQuickReplyPlatformDouyin) && "SpringBoard start: no Dock is hosted");
    assert(MFQuickReplyDockDemandIsActive(MFQuickReplyPlatformUnknown));
    __block NSUInteger fired = 0;
    MFQuickReplyDockDemandObserve(MFQuickReplyPlatformWeChat, ^{ fired += 1; });
    MFQuickReplyDockDemandPublish(MFQuickReplyPlatformWeChat, YES);
    assert(MFQuickReplyDockDemandIsActive(MFQuickReplyPlatformWeChat) && !MFQuickReplyDockDemandIsActive(MFQuickReplyPlatformQQ));
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:5.0];
    while (fired == 0 && deadline.timeIntervalSinceNow > 0) {
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
    assert(fired >= 1 && "the App's observer runs on the main queue when the state is published");
    MFQuickReplyDockDemandPublish(MFQuickReplyPlatformWeChat, NO);
    assert(!MFQuickReplyDockDemandIsActive(MFQuickReplyPlatformWeChat));
    printf("PASS dock demand: unpublished reads active, publish / read / observe per platform\n");
} return 0; }
