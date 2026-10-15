#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

static inline NSString * _Nullable MFSmallWindowOptionalRequestIdentifier(id _Nullable value) {
    return [value isKindOfClass:NSString.class] && [value length] > 0 ? value : nil;
}

static inline NSString *MFSmallWindowOperationRequestIdentifier(id _Nullable value) {
    return [MFSmallWindowOptionalRequestIdentifier(value) copy] ?: NSUUID.UUID.UUIDString;
}

typedef NS_ENUM(NSUInteger, MFSmallWindowRequestSource) {
    MFSmallWindowRequestSourceBarrage = 0,
    MFSmallWindowRequestSourceNotificationAction,
    MFSmallWindowRequestSourceEdgeGesture,
    MFSmallWindowRequestSourceFloatingOrb,
    MFSmallWindowRequestSourceExternalApplication,
    // The Full -> Mini gesture on a fullscreen App (and its queued replay).
    MFSmallWindowRequestSourceFullscreenShrink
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
