#import "MFSmallWindowFunctionCatalog.h"
#import "../../Runtime/MFConstants.h"

#include <notify.h>
#include <time.h>

NSString * const MFSmallWindowFunctionWeChatScan = @"wechat.scan";
NSString * const MFSmallWindowFunctionWeChatPay = @"wechat.pay";
NSString * const MFSmallWindowFunctionQQScan = @"qq.scan";
NSString * const MFSmallWindowFunctionQQPay = @"qq.pay";
NSString * const MFSmallWindowFunctionAlipayScan = @"alipay.scan";
NSString * const MFSmallWindowFunctionAlipayPay = @"alipay.pay";

static uint32_t const MFSmallWindowFunctionWeChatGreen = 0x07C160;
static uint32_t const MFSmallWindowFunctionQQRed = 0xEB1923;
static uint32_t const MFSmallWindowFunctionAlipayBlue = 0x1677FF;

@interface MFSmallWindowFunctionSpec ()
@property (nonatomic, copy, readwrite) NSString *functionIdentifier;
@property (nonatomic, copy, readwrite) NSString *displayName;
@property (nonatomic, copy, readwrite) NSString *sectionIdentifier;
@property (nonatomic, copy, readwrite) NSString *systemImageName;
@property (nonatomic, copy, readwrite) NSString *targetBundleIdentifier;
@property (nonatomic, copy, readwrite) NSURL *URL;
@property (nonatomic, assign, readwrite) uint32_t tintRGB;
@property (nonatomic, copy, readwrite, nullable) NSString *inAppShortcutTitle;
@end

@implementation MFSmallWindowFunctionSpec

- (NSString *)inAppShortcutNotificationName {
    return self.inAppShortcutTitle.length == 0 ? nil :
        [@"com.xcode.meiflow.app-shortcut." stringByAppendingString:self.functionIdentifier];
}

- (instancetype)initWithIdentifier:(NSString *)identifier name:(NSString *)name
                           section:(NSString *)section image:(NSString *)image
                            target:(NSString *)target URL:(NSString *)URL
                              tint:(uint32_t)tint {
    return [self initWithIdentifier:identifier name:name section:section image:image
                             target:target URL:URL tint:tint shortcut:nil];
}

- (instancetype)initWithIdentifier:(NSString *)identifier name:(NSString *)name
                           section:(NSString *)section image:(NSString *)image
                            target:(NSString *)target URL:(NSString *)URL
                              tint:(uint32_t)tint shortcut:(NSString *)shortcut {
    self = [super init];
    if (self != nil) {
        _functionIdentifier = [identifier copy];
        _displayName = [name copy];
        _sectionIdentifier = [section copy];
        _systemImageName = [image copy];
        _targetBundleIdentifier = [target copy];
        _URL = [NSURL URLWithString:URL];
        _tintRGB = tint;
        _inAppShortcutTitle = [shortcut copy];
    }
    return self;
}

@end

// URL schemes are the Apps' own, community-documented links (no public spec):
// WeChat scan / pay, QQ scan and the Alipay saId pages were confirmed on the
// device (419). QQ has no URL for 收付款 ("wallet/open" only brought QQ up):
// mqq:// opens QQ, then QQ's own "收付款" quick action runs in the window.
NSArray<MFSmallWindowFunctionSpec *> *MFSmallWindowFunctionSpecs(void) {
    static NSArray<MFSmallWindowFunctionSpec *> *specs;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        specs = @[
            [[MFSmallWindowFunctionSpec alloc] initWithIdentifier:MFSmallWindowFunctionWeChatScan
                name:@"扫一扫" section:@"微信" image:@"qrcode.viewfinder"
                target:MF_NS(MF_BUNDLE_ID_WECHAT) URL:@"weixin://scanqrcode/" tint:MFSmallWindowFunctionWeChatGreen],
            [[MFSmallWindowFunctionSpec alloc] initWithIdentifier:MFSmallWindowFunctionWeChatPay
                name:@"收付款" section:@"微信" image:@"qrcode"
                target:MF_NS(MF_BUNDLE_ID_WECHAT) URL:@"weixin://widget/pay" tint:MFSmallWindowFunctionWeChatGreen],
            [[MFSmallWindowFunctionSpec alloc] initWithIdentifier:MFSmallWindowFunctionQQScan
                name:@"扫一扫" section:@"QQ" image:@"qrcode.viewfinder"
                target:MF_NS(MF_BUNDLE_ID_QQ) URL:@"mqqapi://qrcode/scan_qrcode?version=1&src_type=app" tint:MFSmallWindowFunctionQQRed],
            [[MFSmallWindowFunctionSpec alloc] initWithIdentifier:MFSmallWindowFunctionQQPay
                name:@"收付款" section:@"QQ" image:@"qrcode"
                target:MF_NS(MF_BUNDLE_ID_QQ) URL:@"mqq://" tint:MFSmallWindowFunctionQQRed
                shortcut:@"收付款"],
            [[MFSmallWindowFunctionSpec alloc] initWithIdentifier:MFSmallWindowFunctionAlipayScan
                name:@"扫一扫" section:@"支付宝" image:@"qrcode.viewfinder"
                target:@"com.alipay.iphoneclient" URL:@"alipays://platformapi/startapp?saId=10000007" tint:MFSmallWindowFunctionAlipayBlue],
            [[MFSmallWindowFunctionSpec alloc] initWithIdentifier:MFSmallWindowFunctionAlipayPay
                name:@"收付款" section:@"支付宝" image:@"qrcode"
                target:@"com.alipay.iphoneclient" URL:@"alipays://platformapi/startapp?saId=20000056" tint:MFSmallWindowFunctionAlipayBlue],
        ];
    });
    return specs;
}

MFSmallWindowFunctionSpec *MFSmallWindowFunctionSpecForIdentifier(NSString *functionIdentifier) {
    if (functionIdentifier.length == 0) return nil;
    for (MFSmallWindowFunctionSpec *spec in MFSmallWindowFunctionSpecs()) {
        if ([spec.functionIdentifier isEqualToString:functionIdentifier]) return spec;
    }
    return nil;
}

uint64_t MFSmallWindowFunctionRequestClockMilliseconds(void) {
    return clock_gettime_nsec_np(CLOCK_MONOTONIC) / NSEC_PER_MSEC;
}

// One registration per notice for the process lifetime: notify keeps a name's
// state only while someone holds it, and the App may not be observing yet.
static int MFSmallWindowFunctionNoticeToken(NSString *name) {
    static NSMutableDictionary<NSString *, NSNumber *> *tokens;
    @synchronized ([MFSmallWindowFunctionSpec class]) {
        if (tokens == nil) tokens = [NSMutableDictionary dictionary];
        NSNumber *known = tokens[name];
        if (known != nil) return known.intValue;
        int token = NOTIFY_TOKEN_INVALID;
        if (notify_register_check(name.UTF8String, &token) != NOTIFY_STATUS_OK) {
            return NOTIFY_TOKEN_INVALID;
        }
        tokens[name] = @(token);
        return token;
    }
}

void MFSmallWindowFunctionPostInAppShortcutRequest(MFSmallWindowFunctionSpec *spec) {
    NSString *name = spec.inAppShortcutNotificationName;
    if (name.length == 0) return;
    int token = MFSmallWindowFunctionNoticeToken(name);
    if (token != NOTIFY_TOKEN_INVALID) {
        notify_set_state(token, MFSmallWindowFunctionRequestClockMilliseconds());
    }
    notify_post(name.UTF8String);
}

uint64_t MFSmallWindowFunctionInAppShortcutRequestStamp(MFSmallWindowFunctionSpec *spec) {
    NSString *name = spec.inAppShortcutNotificationName;
    int token = name.length == 0 ? NOTIFY_TOKEN_INVALID : MFSmallWindowFunctionNoticeToken(name);
    uint64_t stamp = 0;
    if (token == NOTIFY_TOKEN_INVALID || notify_get_state(token, &stamp) != NOTIFY_STATUS_OK) {
        return 0;
    }
    return stamp;
}
