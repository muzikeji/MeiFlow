#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString * const
    MFQuickReplyPseudonymPreferencesChangedNotification;

FOUNDATION_EXPORT BOOL MFQuickReplyStablePseudonymIsValid(id value);

@class MFQuickReplyPseudonymPreferences;
FOUNDATION_EXPORT MFQuickReplyPseudonymPreferences * _Nullable
MFQuickReplyPseudonymPreferencesForBundleIdentifier(
    NSString *bundleIdentifier
);

@interface MFQuickReplyPseudonymPreferences : NSObject

- (instancetype)init NS_UNAVAILABLE;
- (nullable instancetype)initWithApplicationID:(NSString *)applicationID;
- (nullable instancetype)initWithApplicationID:(NSString *)applicationID
                            preferenceNamespace:(NSString *)preferenceNamespace
    NS_DESIGNATED_INITIALIZER;
+ (instancetype)qqProductionPreferences;
+ (instancetype)weChatProductionPreferences;
+ (instancetype)douyinProductionPreferences;

- (nullable NSString *)boundPseudonymKeyID;
- (BOOL)bindPseudonymKeyID:(NSString *)keyID;

- (nullable NSData *)pinnedPseudonymForKeyID:(NSString *)keyID;
- (BOOL)togglePinnedPseudonym:(NSData *)pseudonym
                        keyID:(NSString *)keyID
                  pinnedAfter:(BOOL * _Nullable)pinnedAfter;
- (BOOL)clearPinnedPseudonymForKeyID:(NSString *)keyID;

- (NSSet<NSData *> *)blacklistedPseudonymsForKeyID:(NSString *)keyID;
- (BOOL)addBlacklistedPseudonym:(NSData *)pseudonym
                           keyID:(NSString *)keyID;
- (BOOL)removeBlacklistedPseudonym:(NSData *)pseudonym
                              keyID:(NSString *)keyID;
- (BOOL)clearBlacklistedPseudonymsForKeyID:(NSString *)keyID;

@end

NS_ASSUME_NONNULL_END
