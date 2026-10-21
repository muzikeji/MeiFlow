#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// 1.0.3-001: the in-app user guide, read from prefs/Resources/UserGuide.plist.
// A page carries either flat items or titled sections (the settings list).
@interface MFUserGuidePage : NSObject
@property (nonatomic, readonly, copy) NSString *title;
@property (nonatomic, readonly, copy) NSString *lead;
@property (nonatomic, readonly, copy) NSArray<NSString *> *items;
// Each section: @{ @"title": NSString, @"items": NSArray<NSString *> }.
@property (nonatomic, readonly, copy) NSArray<NSDictionary<NSString *, id> *> *sections;
@end

@interface MFUserGuideModel : NSObject
// nil when the dictionary is malformed: a guide is shown whole or not at all.
+ (nullable instancetype)modelWithDictionary:(nullable NSDictionary *)dictionary;
@property (nonatomic, readonly) NSInteger version;
@property (nonatomic, readonly, copy) NSArray<MFUserGuidePage *> *pages;
// 下一页 on every page but the last, which reads 开始使用; out-of-range
// indices clamp to the last page.
- (NSString *)primaryButtonTitleForPageAtIndex:(NSUInteger)index;
// The card opens by itself once per content version: when the version the
// user last closed is older than this guide's version.
- (BOOL)shouldPresentAutomaticallyAfterSeenVersion:(NSInteger)seenVersion;
@end

NS_ASSUME_NONNULL_END
