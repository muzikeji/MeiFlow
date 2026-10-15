#import "MFSmallWindowFunctionCatalog.h"

NSString * const MFSmallWindowFunctionWeChatScan = @"wechat.scan";
NSString * const MFSmallWindowFunctionWeChatPay = @"wechat.pay";
NSString * const MFSmallWindowFunctionQQScan = @"qq.scan";
NSString * const MFSmallWindowFunctionQQPay = @"qq.pay";
NSString * const MFSmallWindowFunctionAlipayScan = @"alipay.scan";
NSString * const MFSmallWindowFunctionAlipayPay = @"alipay.pay";

@interface MFSmallWindowFunctionSpec ()
@property (nonatomic, copy, readwrite) NSString *functionIdentifier;
@property (nonatomic, copy, readwrite) NSString *displayName;
@property (nonatomic, copy, readwrite) NSString *sectionIdentifier;
@property (nonatomic, copy, readwrite) NSString *systemImageName;
@property (nonatomic, copy, readwrite) NSString *targetBundleIdentifier;
@property (nonatomic, copy, readwrite) NSURL *URL;
@end

@implementation MFSmallWindowFunctionSpec

- (instancetype)initWithIdentifier:(NSString *)identifier name:(NSString *)name
                           section:(NSString *)section image:(NSString *)image
                            target:(NSString *)target URL:(NSString *)URL {
    self = [super init];
    if (self != nil) {
        _functionIdentifier = [identifier copy];
        _displayName = [name copy];
        _sectionIdentifier = [section copy];
        _systemImageName = [image copy];
        _targetBundleIdentifier = [target copy];
        _URL = [NSURL URLWithString:URL];
    }
    return self;
}

@end

// URL schemes are the Apps' own, community-documented links (no public spec):
// WeChat scan and QQ scan are widely confirmed; WeChat "widget/pay", QQ
// "wallet/open" (the QQ Wallet page) and the Alipay saId pages are verified
// on the device per release (docs/BUSINESS-CONTRACTS §2).
NSArray<MFSmallWindowFunctionSpec *> *MFSmallWindowFunctionSpecs(void) {
    static NSArray<MFSmallWindowFunctionSpec *> *specs;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        specs = @[
            [[MFSmallWindowFunctionSpec alloc] initWithIdentifier:MFSmallWindowFunctionWeChatScan
                name:@"扫一扫" section:@"微信" image:@"qrcode.viewfinder"
                target:@"com.tencent.xin" URL:@"weixin://scanqrcode/"],
            [[MFSmallWindowFunctionSpec alloc] initWithIdentifier:MFSmallWindowFunctionWeChatPay
                name:@"收付款" section:@"微信" image:@"qrcode"
                target:@"com.tencent.xin" URL:@"weixin://widget/pay"],
            [[MFSmallWindowFunctionSpec alloc] initWithIdentifier:MFSmallWindowFunctionQQScan
                name:@"扫一扫" section:@"QQ" image:@"qrcode.viewfinder"
                target:@"com.tencent.mqq" URL:@"mqqapi://qrcode/scan_qrcode?version=1&src_type=app"],
            [[MFSmallWindowFunctionSpec alloc] initWithIdentifier:MFSmallWindowFunctionQQPay
                name:@"收付款" section:@"QQ" image:@"qrcode"
                target:@"com.tencent.mqq" URL:@"mqqapi://wallet/open?src_type=web&viewtype=0&version=1"],
            [[MFSmallWindowFunctionSpec alloc] initWithIdentifier:MFSmallWindowFunctionAlipayScan
                name:@"扫一扫" section:@"支付宝" image:@"qrcode.viewfinder"
                target:@"com.alipay.iphoneclient" URL:@"alipays://platformapi/startapp?saId=10000007"],
            [[MFSmallWindowFunctionSpec alloc] initWithIdentifier:MFSmallWindowFunctionAlipayPay
                name:@"收付款" section:@"支付宝" image:@"qrcode"
                target:@"com.alipay.iphoneclient" URL:@"alipays://platformapi/startapp?saId=20000056"],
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
