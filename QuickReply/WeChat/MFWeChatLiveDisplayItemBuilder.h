#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface MFWeChatLiveDisplayItemBuilder : NSObject

@property (nonatomic, copy, readonly) NSString *pseudonymKeyID;

- (instancetype)init NS_UNAVAILABLE;
- (nullable instancetype)initWithProcessGeneration:(NSString *)processGeneration
                                               key:(NSData *)key
                                             keyID:(NSString *)keyID
    NS_DESIGNATED_INITIALIZER;

/// Complete inventory only. Invalid or partial data returns nil without
/// retiring existing IDs; an explicit empty array retires every current ID.
- (nullable NSArray<NSDictionary<NSString *, id> *> *)buildItemsFromValues:
    (NSArray<NSDictionary<NSString *, id> *> *)values;
/// Use complete native membership separately when some current avatars are
/// unavailable. Only ready display values are returned; native IDs survive
/// temporary asset gaps. Values outside membership reject the whole batch.
- (nullable NSArray<NSDictionary<NSString *, id> *> *)buildItemsFromValues:
    (NSArray<NSDictionary<NSString *, id> *> *)values
    currentNativeSessionKeys:(NSArray<NSString *> *)nativeSessionKeys;
- (nullable NSString *)existingClientRecordIDForInternalUsername:
    (NSString *)internalUsername;

@end

NS_ASSUME_NONNULL_END
