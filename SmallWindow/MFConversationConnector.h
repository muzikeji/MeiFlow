#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@protocol MFConversationConnector <NSObject>

@property (nonatomic, copy, readonly) NSString *bundleIdentifier;
@property (nonatomic, copy, readonly) NSString *protocolVersion;

- (void)recentConversationsWithLimit:(NSUInteger)limit
                           completion:(void (^)(NSArray<NSDictionary<NSString *, id> *> *conversations,
                                                NSError * _Nullable error))completion;
- (void)openConversationIdentifier:(NSString *)conversationIdentifier
                         completion:(void (^)(NSError * _Nullable error))completion;

@end

NS_ASSUME_NONNULL_END
