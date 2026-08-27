#import <Foundation/Foundation.h>

#import "MFSmallWindowQuickItem.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString * const MFSmallWindowFunctionWeChatScan;

typedef void (^MFSmallWindowQuickItemProviderCompletion)(
    NSArray<MFSmallWindowQuickItem *> *applicationItems,
    NSDictionary<NSString *, id> *details
);

/// SpringBoard-only discovery boundary. All private selectors are verified at
/// runtime before invocation and converted to immutable descriptors off-main.
@interface MFSmallWindowQuickItemProvider : NSObject

@property (nonatomic, copy, readonly)
    NSArray<MFSmallWindowQuickItem *> *applicationItems;
@property (nonatomic, copy, readonly)
    NSArray<MFSmallWindowQuickItem *> *functionItems;
@property (nonatomic, copy, readonly)
    NSDictionary<NSString *, id> *lastDiscoveryDetails;

+ (instancetype)sharedProvider;

/// Reloads current installed launchable Apps every time More opens.
- (void)reloadApplicationsWithCompletion:
    (MFSmallWindowQuickItemProviderCompletion)completion;

- (nullable MFSmallWindowQuickItem *)itemForIdentifier:(NSString *)identifier;

@end

NS_ASSUME_NONNULL_END
