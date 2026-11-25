#pragma once
// What both halves of the session transport agree on (2026-11-25 audit D24):
// the wire constants (message ids, limits, command kinds, port and Darwin
// names) and the pure validation / encoding helpers. The SpringBoard server is
// MFPlatformQuickReplyTransport.m, the App client is
// MFPlatformQuickReplyTransportClient.m; neither includes the other's state.
#import "MFPlatformQuickReplyTransport.h"
#import "../../Runtime/MFVerboseLogging.h"
#import "../../Runtime/MFConstants.h"
#import "MFQuickReplyLimits.h"
#import "MFQuickReplyPlatform.h"
#import "MFQuickReplyLiveDisplayState.h"
#import "MFQQBlacklistLivePreview.h"
#import "../../Runtime/MFSandboxProfile.h"
#import <CoreFoundation/CoreFoundation.h>
#include <math.h>

static CFStringRef const MFPlatformQuickReplyQQPortName =
    CFSTR(MF_PORT_QUICK_REPLY_QQ);

static CFStringRef const MFPlatformQuickReplyDouyinPortName =
    CFSTR(MF_PORT_QUICK_REPLY_DOUYIN);

static CFStringRef const MFPlatformQuickReplyWeChatPortName =
    CFSTR(MF_PORT_QUICK_REPLY_WECHAT);

static CFStringRef const MFPlatformQuickReplyCommandNotificationName =
    CFSTR("com.xcode.meiflow.platformquickreply.command");

static CFStringRef const MFPlatformQuickReplyServerReadyNotificationName =
    CFSTR("com.xcode.meiflow.platformquickreply.server-ready");

static SInt32 const MFPlatformQuickReplyHelloMessageID = 100;

// 101 carried the plaintext record publication; retired in 429.
static SInt32 const MFPlatformQuickReplyFetchMessageID = 102;

static SInt32 const MFPlatformQuickReplyAckMessageID = 103;

static SInt32 const MFPlatformQuickReplyUnreadMessageID = 104;

static SInt32 const MFPlatformQuickReplyLiveDisplayMessageID = 105;

static SInt32 const MFPlatformQuickReplyLiveSelectionMessageID = 107;

static SInt32 const MFPlatformQuickReplyNotificationLookupAckMessageID = 108;

static NSInteger const MFPlatformQuickReplyProtocolVersion = 1;

static CFIndex const MFPlatformQuickReplyMaximumControlBytes = 32 * 1024;

static CFIndex const MFPlatformQuickReplyMaximumWireBytes = 18 * 1024 * 1024;

static NSUInteger const MFPlatformQuickReplyMaximumNotificationTokens = 24;

static NSString * const MFPlatformCommandKindActivation = @"activation";

static NSString * const MFPlatformCommandKindNotificationLookup =
    @"notification-lookup";

static BOOL MFPlatformIsUUID(id value) {
    return [value isKindOfClass:NSString.class] &&
        [(NSString *)value length] == 36 &&
        [[NSUUID alloc] initWithUUIDString:value] != nil;
}

static BOOL MFPlatformIsBoolean(id value) {
    return value != nil &&
        CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID();
}

static BOOL MFPlatformBoundedString(id value,
                                    BOOL allowEmpty,
                                    NSUInteger maximumCharacters,
                                    NSUInteger maximumBytes) {
    if (![value isKindOfClass:NSString.class]) {
        return NO;
    }
    NSString *string = value;
    return (allowEmpty || string.length > 0) &&
        string.length <= maximumCharacters &&
        [string lengthOfBytesUsingEncoding:NSUTF8StringEncoding] <=
            maximumBytes &&
        [string rangeOfCharacterFromSet:
            NSCharacterSet.controlCharacterSet].location == NSNotFound;
}

static NSDictionary<NSString *, NSString *> *MFPlatformConfigurationForBundle(
    NSString *bundleIdentifier
) {
    MFQuickReplyPlatform platform =
        MFQuickReplyPlatformFromBundleIdentifier(bundleIdentifier);
    if (platform == MFQuickReplyPlatformUnknown) {
        return nil;
    }
    return @{
        @"bundle": MFQuickReplyPlatformBundleIdentifier(platform),
        @"platform": MFQuickReplyPlatformIdentifier(platform),
        @"process": MFQuickReplyPlatformProcessName(platform)
    };
}

static CFStringRef MFPlatformQuickReplyPortNameForPlatform(
    MFQuickReplyPlatform platform
) {
    switch (platform) {
        case MFQuickReplyPlatformWeChat:
            return MFPlatformQuickReplyWeChatPortName;
        case MFQuickReplyPlatformQQ:
            return MFPlatformQuickReplyQQPortName;
        case MFQuickReplyPlatformDouyin:
            return MFPlatformQuickReplyDouyinPortName;
        case MFQuickReplyPlatformUnknown:
            return NULL;
    }
    return NULL;
}

static BOOL MFPlatformDictionaryHasExactlyKeys(NSDictionary *dictionary,
                                                NSArray<NSString *> *keys) {
    if (![dictionary isKindOfClass:NSDictionary.class] ||
        dictionary.count != keys.count) {
        return NO;
    }
    for (NSString *key in keys) {
        if (dictionary[key] == nil) {
            return NO;
        }
    }
    return YES;
}

static NSArray<NSDictionary<NSString *, id> *> *
MFPlatformNormalizeUnreadChanges(id candidate) {
    if (![candidate isKindOfClass:NSArray.class] ||
        [(NSArray *)candidate count] == 0 ||
        [(NSArray *)candidate count] > MFQuickReplySessionCountSafetyLimit) {
        return nil;
    }
    NSMutableArray *changes = [NSMutableArray array];
    NSMutableSet<NSString *> *handles = [NSMutableSet set];
    for (id object in (NSArray *)candidate) {
        NSDictionary *change = [object isKindOfClass:NSDictionary.class] ?
            object : nil;
        NSString *handle = change[@"opaqueHandle"];
        id unread = change[@"hasUnread"];
        if (!MFPlatformDictionaryHasExactlyKeys(change, @[
                @"opaqueHandle", @"hasUnread"
            ]) || !MFPlatformIsUUID(handle) ||
            !MFPlatformIsBoolean(unread) ||
            [handles containsObject:handle]) {
            return nil;
        }
        [handles addObject:handle];
        [changes addObject:@{
            @"opaqueHandle": [handle copy],
            @"hasUnread": @([unread boolValue])
        }];
    }
    return [changes copy];
}

static BOOL MFPlatformNotificationChallengeValuesValid(
    NSData *challengeKey,
    NSArray<NSData *> *candidateTokens
) {
    if (![challengeKey isKindOfClass:NSData.class] ||
        challengeKey.length != 32 ||
        ![candidateTokens isKindOfClass:NSArray.class] ||
        candidateTokens.count == 0 ||
        candidateTokens.count > MFPlatformQuickReplyMaximumNotificationTokens) {
        return NO;
    }
    NSMutableSet<NSData *> *seen = [NSMutableSet set];
    for (id value in candidateTokens) {
        if (![value isKindOfClass:NSData.class] ||
            [(NSData *)value length] != 32 ||
            [seen containsObject:value]) {
            return NO;
        }
        [seen addObject:[value copy]];
    }
    return YES;
}

static BOOL MFPlatformNotificationLookupReasonValid(id value) {
    if (![value isKindOfClass:NSString.class]) {
        return NO;
    }
    static NSSet<NSString *> *reasons;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        reasons = [NSSet setWithArray:@[
            @"matched", @"not-found", @"ambiguous", @"not-ready",
            @"invalid-challenge", @"invalid-records"
        ]];
    });
    return [reasons containsObject:value];
}

static NSData *MFPlatformEncode(id propertyList, CFIndex limit) {
    NSData *data = [NSPropertyListSerialization
        dataWithPropertyList:propertyList
                      format:NSPropertyListBinaryFormat_v1_0
                     options:0
                       error:NULL];
    return data.length > 0 && data.length <= (NSUInteger)limit ? data : nil;
}
