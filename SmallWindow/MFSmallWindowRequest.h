#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MFSmallWindowRequestSource) {
    MFSmallWindowRequestSourceBarrage = 0,
    MFSmallWindowRequestSourceNotificationAction,
    MFSmallWindowRequestSourceEdgeGesture,
    MFSmallWindowRequestSourceSettingsTest
};

FOUNDATION_EXPORT NSString *MFSmallWindowRequestSourceName(
    MFSmallWindowRequestSource source
);

@interface MFSmallWindowRequest : NSObject

@property (nonatomic, copy, readonly) NSString *requestIdentifier;
@property (nonatomic, copy, readonly) NSString *bundleIdentifier;
@property (nonatomic, copy, readonly, nullable) NSString *conversationIdentifier;
@property (nonatomic, assign, readonly) MFSmallWindowRequestSource source;
@property (nonatomic, copy, readonly) NSDate *createdAt;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithRequestIdentifier:(NSString *)requestIdentifier
                          bundleIdentifier:(NSString *)bundleIdentifier
                    conversationIdentifier:(nullable NSString *)conversationIdentifier
                                    source:(MFSmallWindowRequestSource)source
                                 createdAt:(NSDate *)createdAt NS_DESIGNATED_INITIALIZER;

- (BOOL)isValid;

@end

NS_ASSUME_NONNULL_END
