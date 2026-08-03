#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^NBBridgeEventHandler)(NSDictionary<NSString *, id> *eventDictionary);
typedef BOOL (^NBBridgeClientEligibilityHandler)(void);

@interface NBBridgeTransport : NSObject

+ (BOOL)startServer;
+ (void)publishEventDictionary:(NSDictionary<NSString *, id> *)eventDictionary;
+ (void)startClientWithEligibilityHandler:(NBBridgeClientEligibilityHandler)eligibilityHandler
                             eventHandler:(NBBridgeEventHandler)eventHandler;
+ (void)sendClientDiagnosticDictionary:(NSDictionary<NSString *, id> *)diagnosticDictionary;

@end

NS_ASSUME_NONNULL_END
