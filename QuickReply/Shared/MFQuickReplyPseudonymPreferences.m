#import "MFQuickReplyPseudonymPreferences.h"
#import "../../Runtime/MFConstants.h"

#import "MFQuickReplyLimits.h"
#import "MFQuickReplyPlatform.h"

#include <string.h>

NSString * const MFQuickReplyPseudonymPreferencesChangedNotification =
    @"com.xcode.meiflow.pseudonym-preferences.changed";

static NSString * const MFQuickReplyPseudonymProductionDomain =
    MF_NS(MF_PREFERENCES_DOMAIN);

BOOL MFQuickReplyStablePseudonymIsValid(id value) {
    return [value isKindOfClass:NSData.class] &&
        [(NSData *)value length] == 32;
}

static BOOL MFQuickReplyPseudonymKeyIDIsValid(id value) {
    return [value isKindOfClass:NSString.class] &&
        [(NSString *)value length] == 36 &&
        [[NSUUID alloc] initWithUUIDString:value] != nil;
}

@interface MFQuickReplyPseudonymPreferences ()
@property (nonatomic, copy) NSString *applicationID;
@property (nonatomic, copy) NSString *pseudonymKeyIDKey;
@property (nonatomic, copy) NSString *pinnedPseudonymKey;
@property (nonatomic, copy) NSString *blacklistPseudonymsKey;
@end

MFQuickReplyPseudonymPreferences *
MFQuickReplyPseudonymPreferencesForBundleIdentifier(
    NSString *bundleIdentifier
) {
    switch (MFQuickReplyPlatformFromBundleIdentifier(bundleIdentifier)) {
        case MFQuickReplyPlatformQQ:
            return [MFQuickReplyPseudonymPreferences qqProductionPreferences];
        case MFQuickReplyPlatformWeChat:
            return [MFQuickReplyPseudonymPreferences weChatProductionPreferences];
        case MFQuickReplyPlatformDouyin:
            return [MFQuickReplyPseudonymPreferences douyinProductionPreferences];
        case MFQuickReplyPlatformUnknown:
            break;
    }
    return nil;
}

@implementation MFQuickReplyPseudonymPreferences

- (nullable instancetype)initWithApplicationID:(NSString *)applicationID {
    return [self initWithApplicationID:applicationID
                   preferenceNamespace:@"QQ.v2"];
}

- (nullable instancetype)initWithApplicationID:(NSString *)applicationID
                            preferenceNamespace:(NSString *)preferenceNamespace {
    NSMutableCharacterSet *allowedNamespaceCharacters =
        [NSCharacterSet.alphanumericCharacterSet mutableCopy];
    [allowedNamespaceCharacters addCharactersInString:@".-_"];
    if (![applicationID isKindOfClass:NSString.class] ||
        applicationID.length == 0 || applicationID.length > 255 ||
        [applicationID rangeOfCharacterFromSet:
            NSCharacterSet.controlCharacterSet].location != NSNotFound ||
        ![preferenceNamespace isKindOfClass:NSString.class] ||
        preferenceNamespace.length == 0 || preferenceNamespace.length > 64 ||
        [preferenceNamespace rangeOfCharacterFromSet:
            allowedNamespaceCharacters.invertedSet].location != NSNotFound) {
        return nil;
    }
    self = [super init];
    if (self != nil) {
        _applicationID = [applicationID copy];
        _pseudonymKeyIDKey = [[@"QuickReplyPseudonymKeyID."
            stringByAppendingString:preferenceNamespace] copy];
        _pinnedPseudonymKey =
            [[@"QuickReplyPinnedStableSessionPseudonym."
                stringByAppendingString:preferenceNamespace] copy];
        _blacklistPseudonymsKey =
            [[@"QuickReplyBlacklistedStableSessionPseudonyms."
                stringByAppendingString:preferenceNamespace] copy];
    }
    return self;
}

+ (instancetype)qqProductionPreferences {
    static MFQuickReplyPseudonymPreferences *preferences;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        preferences = [[self alloc]
            initWithApplicationID:MFQuickReplyPseudonymProductionDomain
              preferenceNamespace:@"QQ.v2"];
    });
    return preferences;
}

+ (instancetype)weChatProductionPreferences {
    static MFQuickReplyPseudonymPreferences *preferences;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        preferences = [[self alloc]
            initWithApplicationID:MFQuickReplyPseudonymProductionDomain
              preferenceNamespace:@"WeChat.v2"];
    });
    return preferences;
}

+ (instancetype)douyinProductionPreferences {
    static MFQuickReplyPseudonymPreferences *preferences;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        preferences = [[self alloc]
            initWithApplicationID:MFQuickReplyPseudonymProductionDomain
              preferenceNamespace:@"Douyin.v2"];
    });
    return preferences;
}

- (id)copyValueForKey:(NSString *)key {
    CFPropertyListRef value = CFPreferencesCopyAppValue(
        (__bridge CFStringRef)key,
        (__bridge CFStringRef)self.applicationID);
    return CFBridgingRelease(value);
}

- (BOOL)synchronizeAndNotify {
    BOOL synchronized = CFPreferencesAppSynchronize(
        (__bridge CFStringRef)self.applicationID);
    if (!synchronized) {
        return NO;
    }
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(),
        (__bridge CFStringRef)
            MFQuickReplyPseudonymPreferencesChangedNotification,
        NULL, NULL, true);
    return YES;
}

- (nullable NSString *)boundPseudonymKeyID {
    id value = [self copyValueForKey:self.pseudonymKeyIDKey];
    return MFQuickReplyPseudonymKeyIDIsValid(value) ? [value copy] : nil;
}

- (BOOL)bindPseudonymKeyID:(NSString *)keyID {
    if (!MFQuickReplyPseudonymKeyIDIsValid(keyID)) {
        return NO;
    }
    NSString *current = [self boundPseudonymKeyID];
    if ([current isEqualToString:keyID]) {
        return YES;
    }
    CFPreferencesSetAppValue(
        (__bridge CFStringRef)self.pseudonymKeyIDKey,
        (__bridge CFPropertyListRef)keyID,
        (__bridge CFStringRef)self.applicationID);
    CFPreferencesSetAppValue(
        (__bridge CFStringRef)self.pinnedPseudonymKey,
        NULL,
        (__bridge CFStringRef)self.applicationID);
    CFPreferencesSetAppValue(
        (__bridge CFStringRef)self.blacklistPseudonymsKey,
        NULL,
        (__bridge CFStringRef)self.applicationID);
    return [self synchronizeAndNotify];
}

- (BOOL)keyIDMatches:(NSString *)keyID {
    return MFQuickReplyPseudonymKeyIDIsValid(keyID) &&
        [[self boundPseudonymKeyID] isEqualToString:keyID];
}

- (nullable NSData *)pinnedPseudonymForKeyID:(NSString *)keyID {
    if (![self keyIDMatches:keyID]) {
        return nil;
    }
    id value = [self copyValueForKey:self.pinnedPseudonymKey];
    return MFQuickReplyStablePseudonymIsValid(value) ? [value copy] : nil;
}

- (BOOL)togglePinnedPseudonym:(NSData *)pseudonym
                        keyID:(NSString *)keyID
                  pinnedAfter:(BOOL *)pinnedAfter {
    if (!MFQuickReplyStablePseudonymIsValid(pseudonym) ||
        ![self keyIDMatches:keyID]) {
        return NO;
    }
    NSData *current = [self pinnedPseudonymForKeyID:keyID];
    BOOL nextPinned = ![current isEqualToData:pseudonym];
    CFPreferencesSetAppValue(
        (__bridge CFStringRef)self.pinnedPseudonymKey,
        nextPinned ? (__bridge CFPropertyListRef)pseudonym : NULL,
        (__bridge CFStringRef)self.applicationID);
    BOOL accepted = [self synchronizeAndNotify];
    if (accepted && pinnedAfter != NULL) {
        *pinnedAfter = nextPinned;
    }
    return accepted;
}

- (BOOL)clearPinnedPseudonymForKeyID:(NSString *)keyID {
    if (![self keyIDMatches:keyID]) {
        return NO;
    }
    CFPreferencesSetAppValue(
        (__bridge CFStringRef)self.pinnedPseudonymKey,
        NULL,
        (__bridge CFStringRef)self.applicationID);
    return [self synchronizeAndNotify];
}

- (NSSet<NSData *> *)blacklistedPseudonymsForKeyID:(NSString *)keyID {
    if (![self keyIDMatches:keyID]) {
        return [NSSet set];
    }
    id value = [self copyValueForKey:self.blacklistPseudonymsKey];
    if (![value isKindOfClass:NSArray.class] ||
        [(NSArray *)value count] > MFQuickReplySessionCountSafetyLimit) {
        return [NSSet set];
    }
    NSMutableSet<NSData *> *result = [NSMutableSet set];
    for (id pseudonym in (NSArray *)value) {
        if (!MFQuickReplyStablePseudonymIsValid(pseudonym) ||
            [result containsObject:pseudonym]) {
            return [NSSet set];
        }
        [result addObject:[pseudonym copy]];
    }
    return [result copy];
}

static NSComparisonResult MFQuickReplyPseudonymCompare(NSData *left,
                                                        NSData *right) {
    int result = memcmp(left.bytes, right.bytes, 32);
    return result < 0 ? NSOrderedAscending :
        (result > 0 ? NSOrderedDescending : NSOrderedSame);
}

- (BOOL)saveBlacklistedPseudonyms:(NSSet<NSData *> *)pseudonyms
                             keyID:(NSString *)keyID {
    if (![self keyIDMatches:keyID] ||
        ![pseudonyms isKindOfClass:NSSet.class] ||
        pseudonyms.count > MFQuickReplySessionCountSafetyLimit) {
        return NO;
    }
    for (id pseudonym in pseudonyms) {
        if (!MFQuickReplyStablePseudonymIsValid(pseudonym)) {
            return NO;
        }
    }
    NSArray<NSData *> *ordered = [pseudonyms.allObjects
        sortedArrayUsingComparator:^NSComparisonResult(
            NSData *left, NSData *right) {
        return MFQuickReplyPseudonymCompare(left, right);
    }];
    CFPreferencesSetAppValue(
        (__bridge CFStringRef)self.blacklistPseudonymsKey,
        (__bridge CFPropertyListRef)ordered,
        (__bridge CFStringRef)self.applicationID);
    return [self synchronizeAndNotify];
}

- (BOOL)addBlacklistedPseudonym:(NSData *)pseudonym
                           keyID:(NSString *)keyID {
    if (!MFQuickReplyStablePseudonymIsValid(pseudonym) ||
        ![self keyIDMatches:keyID]) {
        return NO;
    }
    NSMutableSet<NSData *> *blacklist =
        [[self blacklistedPseudonymsForKeyID:keyID] mutableCopy];
    if ([blacklist containsObject:pseudonym]) {
        return YES;
    }
    if (blacklist.count >= MFQuickReplySessionCountSafetyLimit) {
        return NO;
    }
    [blacklist addObject:pseudonym];
    return [self saveBlacklistedPseudonyms:blacklist keyID:keyID];
}

- (BOOL)removeBlacklistedPseudonym:(NSData *)pseudonym
                              keyID:(NSString *)keyID {
    if (!MFQuickReplyStablePseudonymIsValid(pseudonym) ||
        ![self keyIDMatches:keyID]) {
        return NO;
    }
    NSMutableSet<NSData *> *blacklist =
        [[self blacklistedPseudonymsForKeyID:keyID] mutableCopy];
    [blacklist removeObject:pseudonym];
    return [self saveBlacklistedPseudonyms:blacklist keyID:keyID];
}

- (BOOL)clearBlacklistedPseudonymsForKeyID:(NSString *)keyID {
    return [self saveBlacklistedPseudonyms:[NSSet set] keyID:keyID];
}

@end
