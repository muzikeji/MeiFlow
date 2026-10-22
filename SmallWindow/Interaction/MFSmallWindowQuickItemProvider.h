#import <Foundation/Foundation.h>

#import "../../Runtime/MFSmallWindowFunctionCatalog.h"
#import "MFSmallWindowQuickItem.h"

NS_ASSUME_NONNULL_BEGIN

typedef void (^MFSmallWindowQuickItemProviderCompletion)(
    NSArray<MFSmallWindowQuickItem *> *applicationItems,
    NSDictionary<NSString *, id> *details
);

/// SpringBoard-only discovery boundary. All private selectors are verified at
/// runtime before invocation and converted to immutable descriptors off-main.
@interface MFSmallWindowQuickItemProvider : NSObject

@property (nonatomic, copy, readonly)
    NSArray<MFSmallWindowQuickItem *> *applicationItems;
/// Function items (MFSmallWindowFunctionSpecs) whose target App is installed;
/// all of them until the first App discovery finishes.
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
