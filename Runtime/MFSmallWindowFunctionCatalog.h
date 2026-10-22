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
// Icon background as 0xRRGGBB: WeChat green, QQ red, Alipay blue.
@property (nonatomic, assign, readonly) uint32_t tintRGB;
// When the App has no URL for the page: the title of its own home-screen
// quick action to run inside the window once the URL (which only opens the
// App) has landed. nil for plain URL functions.
@property (nonatomic, copy, readonly, nullable) NSString *inAppShortcutTitle;
// Darwin notice asking the App process to run that quick action.
@property (nonatomic, copy, readonly, nullable) NSString *inAppShortcutNotificationName;
- (instancetype)init NS_UNAVAILABLE;
@end

// In display order: WeChat, QQ, Alipay; scan before pay.
FOUNDATION_EXPORT NSArray<MFSmallWindowFunctionSpec *> *MFSmallWindowFunctionSpecs(void);
FOUNDATION_EXPORT MFSmallWindowFunctionSpec * _Nullable
MFSmallWindowFunctionSpecForIdentifier(NSString * _Nullable functionIdentifier);

// Milliseconds on the system-wide monotonic clock (counts sleep), comparable
// across processes.
FOUNDATION_EXPORT uint64_t MFSmallWindowFunctionRequestClockMilliseconds(void);
// SpringBoard: asks the App to run `spec`'s quick action. Records the issue
// time as the notice's notify state, then posts the notice, so an App process
// that starts observing only after the post still finds the request.
FOUNDATION_EXPORT void MFSmallWindowFunctionPostInAppShortcutRequest(MFSmallWindowFunctionSpec *spec);
// The issue time last recorded for `spec`'s notice; 0 when none or unreadable.
FOUNDATION_EXPORT uint64_t MFSmallWindowFunctionInAppShortcutRequestStamp(MFSmallWindowFunctionSpec *spec);

NS_ASSUME_NONNULL_END
