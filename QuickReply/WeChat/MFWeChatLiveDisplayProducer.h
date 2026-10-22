#import <Foundation/Foundation.h>

@class MFWeChatDisplayCapabilityRegistry;

NS_ASSUME_NONNULL_BEGIN

@interface MFWeChatLiveDisplayProducer : NSObject

+ (instancetype)sharedProducer;
@property (nonatomic, copy, readonly) NSString *processGeneration;

- (BOOL)start;
/// Publishes native membership immediately. Returns YES only when every exact
/// member also has a real avatar and the display projection was submitted;
/// NO keeps the caller's existing bounded inventory round alive.
- (BOOL)publishInventoryCandidates:
    (NSArray<NSDictionary<NSString *, id> *> *)candidates
                         capabilities:
    (MFWeChatDisplayCapabilityRegistry *)capabilities
                    routeManagerProxy:(nullable id)routeManagerProxy;
/// Hide stale inventory on an unavailable native read without clearing preferences.
- (void)invalidateInventory;
- (void)observeViewControllerDidAppear:(id)controller;

@end

NS_ASSUME_NONNULL_END
