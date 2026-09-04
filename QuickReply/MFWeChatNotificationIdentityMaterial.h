#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString * const
    MFWeChatNotificationIdentityMaterialFileName;
FOUNDATION_EXPORT NSURL * _Nullable
MFWeChatNotificationIdentityAppGroupDirectoryURL(void);

@interface MFWeChatNotificationIdentityKeyMaterial : NSObject

@property (nonatomic, copy, readonly) NSData *key;
@property (nonatomic, copy, readonly) NSString *keyID;

- (instancetype)init NS_UNAVAILABLE;

@end


FOUNDATION_EXPORT BOOL MFWeChatMirrorNotificationIdentityMaterial(
    NSData *key,
    NSString *keyID,
    NSURL *directoryURL,
    NSError * _Nullable * _Nullable error
);

FOUNDATION_EXPORT MFWeChatNotificationIdentityKeyMaterial * _Nullable
MFWeChatLoadNotificationIdentityMaterialReadOnly(
    NSURL *directoryURL,
    NSError * _Nullable * _Nullable error
);

FOUNDATION_EXPORT NSData * _Nullable
MFWeChatNotificationUsernamePseudonym(
    NSData *key,
    NSString *internalUsername
);

FOUNDATION_EXPORT NSString * _Nullable
MFWeChatNotificationPseudonymCandidateString(
    NSString *keyID,
    NSData *pseudonym
);

NS_ASSUME_NONNULL_END
