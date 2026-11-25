#!/bin/sh
# The barrage line is composed in SpringBoard from the display format and the
# App's preview permission; the cached preferences drive the switch, the
# sources and the rendering configuration.
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-barrage-composer.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
cat > "$MF_TMP/test.m" <<'EOF'
#import <Foundation/Foundation.h>
#include <assert.h>
#import "MFBarrageComposer.h"
#import "MFBarragePreferences.h"
#import "MFBarrageCoalescer.h"
static void eq(NSString *a, NSString *b) { if (![a isEqualToString:b]) { NSLog(@"got %@ want %@", a, b); abort(); } }
int main(void) { @autoreleasepool {
    // Formats.
    eq(MFBarrageComposeLine(@"微信", @"张三", @"晚上吃饭吗", MFBarrageDisplayFormatFull, NO, 80), @"微信 · 张三：晚上吃饭吗");
    eq(MFBarrageComposeLine(@"微信", @"张三", @"晚上吃饭吗", MFBarrageDisplayFormatSenderMessage, NO, 80), @"张三：晚上吃饭吗");
    eq(MFBarrageComposeLine(@"微信", @"张三", @"晚上吃饭吗", MFBarrageDisplayFormatMessageOnly, NO, 80), @"晚上吃饭吗");
    eq(MFBarrageComposeLine(@"微信", @"张三", @"晚上吃饭吗", MFBarrageDisplayFormatSenderOnly, NO, 80), @"微信 · 张三");
    eq(MFBarrageComposeLine(@"微信", @"张三", @"晚上吃饭吗", MFBarrageDisplayFormatAppOnly, YES, 80), @"微信 · 新消息");
    // Follow the system: previews allowed -> full, refused -> the App only.
    eq(MFBarrageComposeLine(@"QQ", @"李四", @"收到", MFBarrageDisplayFormatFollowSystem, YES, 80), @"QQ · 李四：收到");
    eq(MFBarrageComposeLine(@"QQ", @"李四", @"收到", MFBarrageDisplayFormatFollowSystem, NO, 80), @"QQ · 新消息");
    // Missing pieces fall back; newlines flatten; truncation keeps composed characters.
    eq(MFBarrageComposeLine(@"抖音", nil, nil, MFBarrageDisplayFormatFull, YES, 80), @"抖音 · 抖音");
    eq(MFBarrageComposeLine(@"抖音", @"", @"第一行\n第二行", MFBarrageDisplayFormatMessageOnly, YES, 80), @"第一行 第二行");
    eq(MFBarrageComposeLine(@"微信", @"张三", @"一二三四五六七八九十", MFBarrageDisplayFormatMessageOnly, YES, 20), @"一二三四五六七八九十");
    eq(MFBarrageComposeLine(@"微信", @"张三", @"一二三四五六七八九十", MFBarrageDisplayFormatMessageOnly, YES, 4), @"一二三四…");
    NSString *cluster = @"\U0001F469\u200D\U0001F4BB";
    NSString *twenty = [cluster stringByAppendingString:@"1234567890123456789"];
    eq(MFBarrageComposeLine(@"App", nil, twenty, MFBarrageDisplayFormatMessageOnly, YES, 20), twenty);
    eq(MFBarrageComposeLine(@"App", nil, [twenty stringByAppendingString:@"X"],
                            MFBarrageDisplayFormatMessageOnly, YES, 20), [twenty stringByAppendingString:@"…"]);
    eq(MFBarrageComposeLine(@"App", nil, @"e\u0301xy", MFBarrageDisplayFormatMessageOnly, YES, 2), @"e\u0301x…");
    eq(MFBarragePrivateLine(@""), @"新消息 · 新消息");
    assert(MFBarrageDisplayFormatFromPreference(nil) == MFBarrageDisplayFormatFollowSystem);
    assert(MFBarrageDisplayFormatFromPreference(@"app-sender-message") == MFBarrageDisplayFormatFull);
    assert(MFBarrageDisplayFormatFromPreference(@"message-only") == MFBarrageDisplayFormatMessageOnly);
    assert(MFBarrageClampedMaximumCharacters(nil) == 80 && MFBarrageClampedMaximumCharacters(@5) == 20 &&
           MFBarrageClampedMaximumCharacters(@999) == 160 && MFBarrageClampedMaximumCharacters(@"abc") == 80);

    // Preferences: defaults, then every key read from the domain, then a reload.
    NSString *domain = [NSString stringWithFormat:@"com.xcode.meiflow.tests.barrage.%d", getpid()];
    CFStringRef cfDomain = (__bridge CFStringRef)domain;
    MFBarragePreferences *preferences = [[MFBarragePreferences alloc] initWithDomain:domain];
    assert(preferences.enabled && preferences.hidesWhenCaptured && preferences.maximumCharacters == 80 &&
           preferences.displayFormat == MFBarrageDisplayFormatFollowSystem &&
           [preferences sourceEnabledForSectionIdentifier:@"com.tencent.xin"] &&
           ![preferences sourceEnabledForSectionIdentifier:@""]);
    assert([preferences.renderingConfiguration[@"BarrageHideWhenCaptured"] boolValue] &&
           preferences.renderingConfiguration[@"BarrageLaneCount"] == nil);
    assert(preferences.tapOpenEnabled && [preferences.renderingConfiguration[@"BarrageTapOpenEnabled"] boolValue] &&
           "tap to open is on by default and the App learns it with each event");
    CFPreferencesSetAppValue(CFSTR("BarrageEnabled"), kCFBooleanFalse, cfDomain);
    CFPreferencesSetAppValue(CFSTR("BarrageHideWhenCaptured"), kCFBooleanFalse, cfDomain);
    CFPreferencesSetAppValue(CFSTR("BarrageTapOpenEnabled"), kCFBooleanFalse, cfDomain);
    CFPreferencesSetAppValue(CFSTR("BarrageDisplayFormat"), CFSTR("sender-only"), cfDomain);
    CFPreferencesSetAppValue(CFSTR("BarrageMaximumCharacters"), (__bridge CFNumberRef)@120, cfDomain);
    CFPreferencesSetAppValue(CFSTR("BarrageLaneCount"), (__bridge CFNumberRef)@3, cfDomain);
    CFPreferencesSetAppValue(CFSTR("BarrageSource.com.tencent.xin"), kCFBooleanFalse, cfDomain);
    CFPreferencesSetAppValue(CFSTR("SmallWindowEnabled"), kCFBooleanFalse, cfDomain);
    CFPreferencesAppSynchronize(cfDomain);
    // Not yet reloaded: the cache answers from before.
    assert(preferences.enabled && preferences.reloadCount == 1);
    __block NSUInteger notices = 0;
    __block BOOL enabledAtNotice = YES;
    id token = [NSNotificationCenter.defaultCenter addObserverForName:MFBarragePreferencesDidReloadNotification object:preferences
        queue:nil usingBlock:^(__unused NSNotification *notice) { notices += 1; enabledAtNotice = preferences.enabled; }];
    [preferences reload];
    [NSNotificationCenter.defaultCenter removeObserver:token];
    assert(notices == 1 && !enabledAtNotice && "the reload notice is posted once the new values are readable");
    assert(!preferences.enabled && !preferences.hidesWhenCaptured && preferences.reloadCount == 2 &&
           preferences.displayFormat == MFBarrageDisplayFormatSenderOnly && preferences.maximumCharacters == 120 &&
           ![preferences sourceEnabledForSectionIdentifier:@"com.tencent.xin"] &&
           [preferences sourceEnabledForSectionIdentifier:@"com.tencent.mqq"]);
    NSDictionary *rendering = preferences.renderingConfiguration;
    assert([rendering[@"BarrageLaneCount"] integerValue] == 3 && [rendering[@"BarrageMaximumCharacters"] integerValue] == 120 &&
           ![rendering[@"BarrageHideWhenCaptured"] boolValue] && rendering[@"BarrageEnabled"] == nil &&
           !preferences.tapOpenEnabled && rendering[@"BarrageTapOpenEnabled"] != nil &&
           ![rendering[@"BarrageTapOpenEnabled"] boolValue] &&
           rendering[@"SmallWindowEnabled"] == nil && rendering[@"BarrageSource.com.tencent.xin"] == nil);
    // 2026-11-25 audit B40: a tap can only open a small window, so with small
    // windows off the App is told not to take taps even though the tap switch
    // is on; SpringBoard's own reading of the tap switch is unchanged.
    CFPreferencesSetAppValue(CFSTR("BarrageTapOpenEnabled"), kCFBooleanTrue, cfDomain);
    CFPreferencesAppSynchronize(cfDomain);
    [preferences reload];
    assert(preferences.tapOpenEnabled && ![preferences.renderingConfiguration[@"BarrageTapOpenEnabled"] boolValue] &&
           preferences.renderingConfiguration[@"SmallWindowEnabled"] == nil &&
           "small windows off: the label does not take the tap from the App");
    CFPreferencesSetAppValue(CFSTR("SmallWindowEnabled"), kCFBooleanTrue, cfDomain);
    CFPreferencesAppSynchronize(cfDomain);
    [preferences reload];
    assert(preferences.tapOpenEnabled && [preferences.renderingConfiguration[@"BarrageTapOpenEnabled"] boolValue] &&
           "small windows on again: the label takes the tap");
    for (NSString *key in @[@"BarrageEnabled", @"BarrageHideWhenCaptured", @"BarrageTapOpenEnabled", @"BarrageDisplayFormat", @"BarrageMaximumCharacters",
                            @"BarrageLaneCount", @"BarrageSource.com.tencent.xin", @"SmallWindowEnabled"]) {
        CFPreferencesSetAppValue((__bridge CFStringRef)key, NULL, cfDomain);
    }
    CFPreferencesAppSynchronize(cfDomain);

    // Summaries.
    eq(MFBarrageComposeSummaryLine(@"微信", @"张三", 3, MFBarrageDisplayFormatFull, YES, 80), @"微信 · 张三 · 3 条新消息");
    eq(MFBarrageComposeSummaryLine(@"微信", @"张三", 3, MFBarrageDisplayFormatFollowSystem, YES, 80), @"微信 · 张三 · 3 条新消息");
    eq(MFBarrageComposeSummaryLine(@"微信", @"张三", 3, MFBarrageDisplayFormatFollowSystem, NO, 80), @"微信 · 3 条新消息");
    eq(MFBarrageComposeSummaryLine(@"微信", @"张三", 2, MFBarrageDisplayFormatSenderMessage, YES, 80), @"张三 · 2 条新消息");
    eq(MFBarrageComposeSummaryLine(@"微信", @"", 5, MFBarrageDisplayFormatFull, YES, 80), @"微信 · 5 条新消息");
    eq(MFBarragePrivateLineWithCount(@"微信", 1), @"微信 · 新消息");
    eq(MFBarragePrivateLineWithCount(@"微信", 4), @"微信 · 4 条新消息");

    // Coalescing: a sender's first publishes, the followers wait for the window.
    NSMutableArray<NSString *> *flushes = [NSMutableArray array];
    MFBarrageCoalescer *coalescer = [[MFBarrageCoalescer alloc] initWithWindow:2.5 maximumSendersPerWindow:4 queue:nil
        flushHandler:^(NSString *section, NSString *sender, NSUInteger count, NSString *title, NSString *message,
                       BOOL previewsAllowed, id payload, NSDate *date) {
            (void)date;
            if (count == 1) { eq(title, sender); eq(message, payload); }
            [flushes addObject:[NSString stringWithFormat:@"%@|%@|%lu|%@|%d", section, sender, (unsigned long)count, payload, previewsAllowed]];
        }];
    NSDate *t0 = [NSDate dateWithTimeIntervalSince1970:1000.0];
#define ADMIT(sec, who, line, s) [coalescer admitSectionIdentifier:sec sender:who title:who message:line previewAllowed:YES payload:line date:[t0 dateByAddingTimeInterval:(s)]]
    assert(ADMIT(@"wx", @"A", @"a1", 0.0));
    assert(![coalescer admitSectionIdentifier:@"wx" sender:@"A" title:@"A" message:@"a2" previewAllowed:NO
                                      payload:@"a2" date:[t0 dateByAddingTimeInterval:0.5]]);
    assert(!ADMIT(@"wx", @"A", @"a3", 1.0));
    assert(ADMIT(@"wx", @"B", @"b1", 0.2));   // another sender is not held back
    assert(ADMIT(@"qq", @"A", @"q1", 0.3));   // nor another App
    assert(coalescer.pendingCount == 2);
    [coalescer flushDueAtDate:[t0 dateByAddingTimeInterval:2.4]];
    assert(flushes.count == 0);
    [coalescer flushDueAtDate:[t0 dateByAddingTimeInterval:2.5]];
    assert(flushes.count == 1 && coalescer.pendingCount == 0);
    eq(flushes[0], @"wx|A|2|a3|0");   // Keep the latest bulletin but never relax a denial inside the batch.
    // The summary counts as a publish: the next follower waits another window; a lone one keeps its own line.
    assert(!ADMIT(@"wx", @"A", @"a4", 2.6));
    [coalescer flushDueAtDate:[t0 dateByAddingTimeInterval:4.9]];
    assert(flushes.count == 1);
    [coalescer flushDueAtDate:[t0 dateByAddingTimeInterval:5.0]];
    assert(flushes.count == 2);
    eq(flushes[1], @"wx|A|1|a4|1");   // The previous window's denial doesn't carry over.
    // Past the window the sender publishes directly again.
    assert(ADMIT(@"wx", @"A", @"a5", 8.0));
    // App cap: the fifth sender inside a window joins the App summary, due when the oldest publish leaves the window.
    assert(ADMIT(@"dy", @"S1", @"1", 100.0) && ADMIT(@"dy", @"S2", @"2", 100.1) &&
           ADMIT(@"dy", @"S3", @"3", 100.2) && ADMIT(@"dy", @"S4", @"4", 100.3));
    assert(!ADMIT(@"dy", @"S5", @"5", 100.4) && !ADMIT(@"dy", @"S6", @"6", 100.5));
    assert(!ADMIT(@"dy", @"S1", @"1b", 100.6));   // a known sender inside its window keeps its own summary
    assert(coalescer.pendingCount == 3);
    [coalescer flushDueAtDate:[t0 dateByAddingTimeInterval:102.49]];
    assert(flushes.count == 2);
    [coalescer flushDueAtDate:[t0 dateByAddingTimeInterval:102.5]];
    assert(flushes.count == 4);
    eq(flushes[2], @"dy||2|6|1");
    eq(flushes[3], @"dy|S1|1|1b|1");
    assert(ADMIT(@"dy", @"S7", @"7", 106.0));   // the burst over, a new sender publishes directly
    assert(ADMIT(@"wx", @"D", @"d1", 200.0) && !ADMIT(@"wx", @"D", @"d2", 200.5) &&
           ADMIT(@"qq", @"D", @"e1", 200.0) && !ADMIT(@"qq", @"D", @"e2", 200.5));
    [coalescer discardPendingForSectionIdentifier:@"wx"];
    assert(coalescer.pendingCount == 1 && !ADMIT(@"wx", @"D", @"d3", 201.0) && "a discard keeps the sender's window");
    [coalescer flushDueAtDate:[t0 dateByAddingTimeInterval:202.5]];
    assert(flushes.count == 6);
    eq(flushes[4], @"qq|D|1|e2|1");
    eq(flushes[5], @"wx|D|1|d3|1");
    assert(!ADMIT(@"wx", @"D", @"d4", 203.0) && !ADMIT(@"qq", @"D", @"e3", 203.0));
    [coalescer discardPendingForSectionIdentifier:nil];
    [coalescer flushDueAtDate:[t0 dateByAddingTimeInterval:205.0]];
    assert(coalescer.pendingCount == 0 && flushes.count == 6 && "discarded notifications never flush");
#undef ADMIT
    dispatch_queue_t queue = dispatch_queue_create("test.barrage.idle", DISPATCH_QUEUE_SERIAL);
    MFBarrageCoalescer *idle = [[MFBarrageCoalescer alloc] initWithWindow:2.5 maximumSendersPerWindow:4 queue:queue
        flushHandler:^(__unused NSString *s, __unused NSString *w, __unused NSUInteger n, __unused NSString *t,
                       __unused NSString *m, __unused BOOL p, __unused id b, __unused NSDate *d) { abort(); }];
    NSDate *start = [NSDate dateWithTimeIntervalSinceNow:-1600];
    dispatch_sync(queue, ^{
        for (int i = 0; i <= 500; i++) {
            NSString *who = [NSString stringWithFormat:@"sender-%d", i];
            assert([idle admitSectionIdentifier:@"wx" sender:who title:who message:nil previewAllowed:YES payload:nil
                                           date:i < 500 ? [start dateByAddingTimeInterval:3 * i] : [NSDate date]]);
        }
    });
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:2];
    NSUInteger retained;
    NSDate *nextSweep;
    do {
        @synchronized (idle) {
            retained = [[idle valueForKey:@"entries"] count];
            nextSweep = [idle valueForKey:@"scheduledFlushDate"];
        }
        if (retained > 1) [NSThread sleepForTimeInterval:0.01];
    } while (retained > 1 && deadline.timeIntervalSinceNow > 0);
    assert(retained == 1 && "a direct-only stream must not retain idle senders indefinitely");
    assert(nextSweep.timeIntervalSinceNow > 50 && "the sender still in use keeps a sweep scheduled");
    puts("PASS barrage composer: formats, follow-system preview, fallbacks, truncation, summaries; cached preferences: defaults, keys, reload and its notice, rendering subset; coalescer: sender window, lone follow-up, App cap, discard, idle release");
} return 0; }
EOF
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -framework CoreFoundation \
    -I "$MF_ROOT/Barrage" -I "$MF_ROOT/Runtime" \
    "$MF_ROOT/Barrage/MFBarrageComposer.m" "$MF_ROOT/Barrage/MFBarragePreferences.m" "$MF_ROOT/Runtime/MFPreferences.m" "$MF_ROOT/Barrage/MFBarrageCoalescer.m" "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
