#import "../SmallWindow/Interaction/MFSmallWindowFunctionCatalog.h"

#import <Foundation/Foundation.h>
#include <notify.h>

static NSUInteger MFNoticeCount;

static void MFNoticeObserved(__unused CFNotificationCenterRef center, __unused void *observer,
                             __unused CFNotificationName name, __unused const void *object,
                             __unused CFDictionaryRef userInfo) {
    MFNoticeCount += 1;
}

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        fprintf(stderr, "MFSmallWindowFunctionCatalog test failed: %s\n", message.UTF8String);
        exit(1);
    }
}

int main(void) {
    @autoreleasepool {
        NSArray<MFSmallWindowFunctionSpec *> *specs = MFSmallWindowFunctionSpecs();
        NSMutableArray *rows = [NSMutableArray array];
        for (MFSmallWindowFunctionSpec *spec in specs) {
            [rows addObject:[NSString stringWithFormat:@"%@|%@|%@|%@",
                spec.functionIdentifier, spec.sectionIdentifier, spec.displayName, spec.targetBundleIdentifier]];
            MFAssert(spec.URL != nil && spec.URL.scheme.length > 0, @"every function must carry a parsed URL");
            MFAssert(spec.systemImageName.length > 0, @"every function needs a glyph");
        }
        MFAssert([rows isEqualToArray:@[
            @"wechat.scan|微信|扫一扫|com.tencent.xin",
            @"wechat.pay|微信|收付款|com.tencent.xin",
            @"qq.scan|QQ|扫一扫|com.tencent.mqq",
            @"qq.pay|QQ|收付款|com.tencent.mqq",
            @"alipay.scan|支付宝|扫一扫|com.alipay.iphoneclient",
            @"alipay.pay|支付宝|收付款|com.alipay.iphoneclient"]],
            @"six functions in display order with stable identifiers");
        MFAssert([MFSmallWindowFunctionSpecForIdentifier(@"wechat.scan").URL.absoluteString
                     isEqualToString:@"weixin://scanqrcode/"],
                 @"the WeChat scan link stays the verified one");
        MFAssert([MFSmallWindowFunctionSpecForIdentifier(@"alipay.scan").URL.query isEqualToString:@"saId=10000007"] &&
                     [MFSmallWindowFunctionSpecForIdentifier(@"alipay.pay").URL.query isEqualToString:@"saId=20000056"],
                 @"Alipay scan / pay pages");
        MFAssert(MFSmallWindowFunctionSpecForIdentifier(@"wechat.scan").tintRGB == 0x07C160 &&
                     MFSmallWindowFunctionSpecForIdentifier(@"wechat.pay").tintRGB == 0x07C160 &&
                     MFSmallWindowFunctionSpecForIdentifier(@"qq.scan").tintRGB == 0xEB1923 &&
                     MFSmallWindowFunctionSpecForIdentifier(@"qq.pay").tintRGB == 0xEB1923 &&
                     MFSmallWindowFunctionSpecForIdentifier(@"alipay.scan").tintRGB == 0x1677FF &&
                     MFSmallWindowFunctionSpecForIdentifier(@"alipay.pay").tintRGB == 0x1677FF,
                 @"WeChat green, QQ red, Alipay blue");
        MFSmallWindowFunctionSpec *qqPay = MFSmallWindowFunctionSpecForIdentifier(@"qq.pay");
        MFAssert([qqPay.URL.absoluteString isEqualToString:@"mqq://"] &&
                     [qqPay.inAppShortcutTitle isEqualToString:@"收付款"] &&
                     [qqPay.inAppShortcutNotificationName isEqualToString:@"com.xcode.meiflow.app-shortcut.qq.pay"],
                 @"QQ pay opens QQ, then runs its own 收付款 quick action");
        for (MFSmallWindowFunctionSpec *spec in specs) {
            if (spec != qqPay) {
                MFAssert(spec.inAppShortcutTitle == nil && spec.inAppShortcutNotificationName == nil,
                         @"URL functions need no quick action");
            }
        }
        // The request: issue time as notify state (readable by any process,
        // also one that registers later), then the Darwin notice.
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, MFNoticeObserved,
            (__bridge CFStringRef)qqPay.inAppShortcutNotificationName, NULL,
            CFNotificationSuspensionBehaviorDeliverImmediately);
        uint64_t before = MFSmallWindowFunctionRequestClockMilliseconds();
        MFSmallWindowFunctionPostInAppShortcutRequest(qqPay);
        uint64_t after = MFSmallWindowFunctionRequestClockMilliseconds();
        uint64_t stamp = MFSmallWindowFunctionInAppShortcutRequestStamp(qqPay);
        MFAssert(stamp >= before && stamp <= after, @"the request records its issue time");
        int laterToken = NOTIFY_TOKEN_INVALID;
        uint64_t laterState = 0;
        MFAssert(notify_register_check(qqPay.inAppShortcutNotificationName.UTF8String, &laterToken) == NOTIFY_STATUS_OK &&
                     notify_get_state(laterToken, &laterState) == NOTIFY_STATUS_OK && laterState == stamp,
                 @"a registration made after the post reads the same issue time");
        notify_cancel(laterToken);
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
        MFAssert(MFNoticeCount == 1, @"the notice reaches a CF Darwin observer once");
        MFAssert(MFSmallWindowFunctionInAppShortcutRequestStamp(
                     MFSmallWindowFunctionSpecForIdentifier(@"wechat.scan")) == 0,
                 @"URL functions record no request");
        MFSmallWindowFunctionPostInAppShortcutRequest(MFSmallWindowFunctionSpecForIdentifier(@"wechat.scan"));
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
        MFAssert(MFNoticeCount == 1, @"a URL function posts nothing");
        MFAssert(MFSmallWindowFunctionSpecForIdentifier(@"unknown") == nil &&
                     MFSmallWindowFunctionSpecForIdentifier(nil) == nil,
                 @"unknown identifiers resolve to nothing");
        puts("MFSmallWindowFunctionCatalog tests passed");
    }
    return 0;
}
