#import <Foundation/Foundation.h>

@class MFWeChatDisplayCapabilityRegistry;

NS_ASSUME_NONNULL_BEGIN

@interface MFWeChatLiveDisplayProducer : NSObject

+ (instancetype)sharedProducer;
@property (nonatomic, copy, readonly) NSString *processGeneration;

- (BOOL)start;
- (void)publishInventoryCandidates:
    (NSArray<NSDictionary<NSString *, id> *> *)candidates
                         capabilities:
    (MFWeChatDisplayCapabilityRegistry *)capabilities
                    routeManagerProxy:(nullable id)routeManagerProxy;
/// Hide stale inventory on an unavailable native read without clearing preferences.
- (void)invalidateInventory;
- (void)observeViewControllerDidAppear:(id)controller;

@end

NS_ASSUME_NONNULL_END
