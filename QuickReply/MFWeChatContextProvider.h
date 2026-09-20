#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@class MFWeChatDisplayCapabilityRegistry;

@interface MFWeChatContextProviderResult : NSObject

@property (nonatomic, assign, readonly) BOOL ready;
@property (nonatomic, strong, nullable, readonly) id context;
@property (nonatomic, copy, readonly) NSString *route;
@property (nonatomic, copy, readonly) NSString *selectorName;
@property (nonatomic, copy, readonly) NSString *reason;

@end

FOUNDATION_EXPORT MFWeChatContextProviderResult *
MFWeChatResolveContextProvider(
    MFWeChatDisplayCapabilityRegistry *capabilities
);

NS_ASSUME_NONNULL_END
