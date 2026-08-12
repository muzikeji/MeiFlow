#import <Foundation/Foundation.h>

#import "MFInProcessConversationRegistry.h"

NS_ASSUME_NONNULL_BEGIN

// Each supported App owns one versioned adapter. The shared registry and
// future Dock consume only this platform-neutral boundary; private classes and
// selectors remain inside the adapter implementation.
@protocol MFConversationPlatformAdapter <NSObject>

@property (nonatomic, copy, readonly) NSString *platformIdentifier;
@property (nonatomic, copy, readonly) NSString *adapterIdentifier;
@property (nonatomic, copy, readonly) NSString *processGenerationIdentifier;
@property (nonatomic, strong, readonly)
    MFInProcessConversationRegistry *conversationRegistry;

- (void)observeNativeConversationObject:
    (id)conversationObject
                                                     navigationContextObject:
    (nullable id)navigationContextObject
                                                                       atDate:
    (NSDate *)date;

@end

NS_ASSUME_NONNULL_END
