#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^MFWeChatSourceRelativeRouteCompletion)(
    BOOL accepted,
    NSString *reasonCode);

@interface MFWeChatSourceRelativeRouter : NSObject

+ (instancetype)sharedRouter;
- (void)setControllerObserverReady:(BOOL)ready;
- (BOOL)isRouteReadyForManagerProxy:(nullable id)managerProxy;
- (void)activateOpaqueHandle:(NSString *)opaqueHandle
           processGeneration:(NSString *)processGeneration
                     contact:(id)targetContact
                managerProxy:(id)managerProxy
                  completion:
    (MFWeChatSourceRelativeRouteCompletion)completion;
- (void)observeViewControllerDidAppear:(id)controller;

@end

NS_ASSUME_NONNULL_END
