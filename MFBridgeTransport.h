#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^MFBridgeEventHandler)(NSDictionary<NSString *, id> *eventDictionary);
typedef BOOL (^MFBridgeClientEligibilityHandler)(void);

@interface MFBridgeTransport : NSObject

+ (BOOL)startServer;
+ (void)publishEventDictionary:(NSDictionary<NSString *, id> *)eventDictionary;
+ (void)startClientWithEligibilityHandler:(MFBridgeClientEligibilityHandler)eligibilityHandler
                             eventHandler:(MFBridgeEventHandler)eventHandler;

@end

NS_ASSUME_NONNULL_END
