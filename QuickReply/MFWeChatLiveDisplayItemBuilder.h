#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface MFWeChatLiveDisplayItemBuilder : NSObject

@property (nonatomic, copy, readonly) NSString *pseudonymKeyID;

- (instancetype)init NS_UNAVAILABLE;
- (nullable instancetype)initWithProcessGeneration:(NSString *)processGeneration
                                               key:(NSData *)key
                                             keyID:(NSString *)keyID
    NS_DESIGNATED_INITIALIZER;

- (NSArray<NSDictionary<NSString *, id> *> *)buildItemsFromValues:
    (NSArray<NSDictionary<NSString *, id> *> *)values;
- (nullable NSString *)existingClientRecordIDForInternalUsername:
    (NSString *)internalUsername;

@end

NS_ASSUME_NONNULL_END
