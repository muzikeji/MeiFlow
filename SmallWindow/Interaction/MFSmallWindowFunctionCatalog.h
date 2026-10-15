#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// The More panel's function items: each opens a target App's page through a
// URL, in a Lightweight window (MFNativeApplicationRouter function open).
// Identifiers persist in the quick-item list; keep them stable.
FOUNDATION_EXPORT NSString * const MFSmallWindowFunctionWeChatScan;   // wechat.scan
FOUNDATION_EXPORT NSString * const MFSmallWindowFunctionWeChatPay;    // wechat.pay
FOUNDATION_EXPORT NSString * const MFSmallWindowFunctionQQScan;       // qq.scan
FOUNDATION_EXPORT NSString * const MFSmallWindowFunctionQQPay;        // qq.pay
FOUNDATION_EXPORT NSString * const MFSmallWindowFunctionAlipayScan;   // alipay.scan
FOUNDATION_EXPORT NSString * const MFSmallWindowFunctionAlipayPay;    // alipay.pay

@interface MFSmallWindowFunctionSpec : NSObject
@property (nonatomic, copy, readonly) NSString *functionIdentifier;
@property (nonatomic, copy, readonly) NSString *displayName;
@property (nonatomic, copy, readonly) NSString *sectionIdentifier;
@property (nonatomic, copy, readonly) NSString *systemImageName;
@property (nonatomic, copy, readonly) NSString *targetBundleIdentifier;
@property (nonatomic, copy, readonly) NSURL *URL;
- (instancetype)init NS_UNAVAILABLE;
@end

// In display order: WeChat, QQ, Alipay; scan before pay.
FOUNDATION_EXPORT NSArray<MFSmallWindowFunctionSpec *> *MFSmallWindowFunctionSpecs(void);
FOUNDATION_EXPORT MFSmallWindowFunctionSpec * _Nullable
MFSmallWindowFunctionSpecForIdentifier(NSString * _Nullable functionIdentifier);

NS_ASSUME_NONNULL_END
