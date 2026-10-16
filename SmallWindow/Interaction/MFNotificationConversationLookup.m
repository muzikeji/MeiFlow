#import "MFNotificationConversationLookup.h"
#import "../../Runtime/MFConstants.h"

#import <objc/message.h>
#import <objc/runtime.h>
#include <stdlib.h>

#import "MFWeChatNotificationIdentityProbe.h"
#import "QuickReply/MFNotificationIdentityChallenge.h"
#import "QuickReply/MFPlatformQuickReplyTransport.h"
#import "QuickReply/MFQQNotificationIdentityEnvelope.h"
#import "QuickReply/MFWeChatNotificationIdentityEnvelope.h"

static NSString *const MFLookupWeChatBundleIdentifier = MF_NS(MF_BUNDLE_ID_WECHAT);
static NSString *const MFLookupQQBundleIdentifier = MF_NS(MF_BUNDLE_ID_QQ);
static NSString *const MFLookupDouyinBundleIdentifier = MF_NS(MF_BUNDLE_ID_DOUYIN);
// A cold WeChat launch reaches window-committed about 7 s after admission and
// its session inventory follows later; the one-time challenge must outlive that
// plus the activation wait (device, 400: expired at 11.6 s, "暂未定位到会话").
static NSTimeInterval const MFNotificationIdentityChallengeTimeToLive = 30.0;

@implementation MFNotificationConversationReference

- (instancetype)initWithKind:(MFNotificationConversationReferenceKind)kind
                    platform:(NSString *)platform
                  identifier:(NSString *)identifier
                     details:(NSDictionary<NSString *, id> *)details {
    self = [super init];
    if (self != nil) {
        _kind = kind;
        _platform = [platform copy] ?: @"";
        _identifier = identifier.length > 0 ? [identifier copy] : nil;
        _details = [details copy] ?: @{};
    }
    return self;
}

@end

static id MFLookupObject(id object, NSString *selectorName) {
    if (object == nil || selectorName.length == 0) {
        return nil;
    }
    SEL selector = NSSelectorFromString(selectorName);
    Method method = class_getInstanceMethod([object class], selector);
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    if (types == NULL || types[0] != '@' ||
        method_getNumberOfArguments(method) != 2) {
        return nil;
    }
    id (*sendObject)(id, SEL) = (id (*)(id, SEL))(void *)objc_msgSend;
    @try {
        return sendObject(object, selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

NSString *MFNotificationThreadIdentifier(id notificationObject) {
    id request = MFLookupObject(notificationObject, @"notificationRequest");
    id owner = request ?: notificationObject;
    // A pulled banner's NCNotificationRequest names it threadIdentifier; the
    // BBBulletin a barrage or a publication keeps names it threadID.
    id threadIdentifier = MFLookupObject(owner, @"threadIdentifier") ?:
        MFLookupObject(owner, @"threadID");
    if (![threadIdentifier isKindOfClass:NSString.class] ||
        [(NSString *)threadIdentifier length] == 0 ||
        [(NSString *)threadIdentifier length] > 512 ||
        [(NSString *)threadIdentifier lengthOfBytesUsingEncoding:
            NSUTF8StringEncoding] > 1024 ||
        [(NSString *)threadIdentifier rangeOfCharacterFromSet:
            NSCharacterSet.controlCharacterSet].location != NSNotFound) {
        return nil;
    }
    return threadIdentifier;
}

MFNotificationConversationReferenceKind
MFNotificationConversationReferenceKindForBundleIdentifier(NSString *bundleIdentifier) {
    if ([bundleIdentifier isEqualToString:MFLookupWeChatBundleIdentifier] ||
        [bundleIdentifier isEqualToString:MFLookupQQBundleIdentifier]) {
        return MFNotificationConversationReferenceKindChallenge;
    }
    if ([bundleIdentifier isEqualToString:MFLookupDouyinBundleIdentifier]) {
        return MFNotificationConversationReferenceKindOpaqueHandle;
    }
    return MFNotificationConversationReferenceKindNone;
}

// WeChat / QQ: the identity candidates the notification carries become HMAC
// tokens under a fresh key; the App answers the challenge from its inventory.
static MFNotificationConversationReference *MFLookupChallenge(id rootObject, NSString *bundleIdentifier) {
    BOOL qq = [bundleIdentifier isEqualToString:MFLookupQQBundleIdentifier];
    NSString *platform = qq ? @"qq" : @"wechat";
    if (rootObject == nil) {
        return [[MFNotificationConversationReference alloc]
            initWithKind:MFNotificationConversationReferenceKindChallenge
                platform:platform identifier:nil details:@{}];
    }
    NSMutableData *challengeKey = [NSMutableData dataWithLength:32];
    arc4random_buf(challengeKey.mutableBytes, challengeKey.length);
    NSDictionary<NSString *, id> *diagnostic = nil;
    NSArray<NSData *> *candidateTokens = nil;
    NSUInteger envelopeCount = 0;
    NSUInteger validEnvelopeCount = 0;
    BOOL envelopeAmbiguous = NO;
    if (qq) {
        MFQQNotificationIdentityEnvelopeResolution *resolution =
            MFQQResolveNotificationIdentityEnvelope(rootObject);
        envelopeCount = resolution.envelopeCount;
        validEnvelopeCount = resolution.validEnvelopeCount;
        envelopeAmbiguous = resolution.ambiguous;
        NSData *token = resolution.candidate.length > 0 ?
            MFNotificationIdentityChallengeToken(
                challengeKey, resolution.candidate, bundleIdentifier) : nil;
        candidateTokens = token == nil ? @[] : @[token];
        diagnostic = @{
            @"visitedNodeCount": @(resolution.visitedNodeCount),
            @"stringCandidateCount": @0,
            @"URLComponentCandidateCount": @0,
            @"candidateShapes": @[]
        };
        NSLog(@"[MeiFlow] platform-notification-identity event=qq-envelope-resolved envelopeCount=%lu validEnvelopeCount=%lu ambiguous=%d traversalTruncated=%d tokenReady=%d qqEnvelopeRequired=1 genericQQFallback=0 candidateLogged=0 pseudonymLogged=0 keyIDLogged=0 tokenLogged=0 identityLogged=0",
              (unsigned long)resolution.envelopeCount,
              (unsigned long)resolution.validEnvelopeCount,
              resolution.ambiguous,
              resolution.traversalTruncated,
              token != nil);
    } else {
        MFWeChatNotificationIdentityEnvelopeResolution *resolution =
            MFWeChatResolveNotificationIdentityEnvelope(rootObject);
        BOOL wechatEnvelopePresent = resolution.envelopeCount > 0;
        BOOL genericFallback = !wechatEnvelopePresent;
        if (wechatEnvelopePresent) {
            NSData *token = resolution.candidate.length > 0 ?
                MFNotificationIdentityChallengeToken(
                    challengeKey, resolution.candidate,
                    bundleIdentifier) : nil;
            candidateTokens = token == nil ? @[] : @[token];
            diagnostic = @{
                @"visitedNodeCount": @(resolution.visitedNodeCount),
                @"stringCandidateCount": @0,
                @"URLComponentCandidateCount": @0,
                @"candidateShapes": @[]
            };
        } else {
            diagnostic = MFNotificationIdentityChallengeDiagnostic(
                rootObject,
                ^NSArray<NSData *> *(NSString *candidate, NSString *path) {
                    (void)path;
                    NSData *exact = MFNotificationIdentityChallengeToken(
                        challengeKey, candidate, bundleIdentifier);
                    return exact == nil ? @[] : @[exact];
                });
            candidateTokens =
                [diagnostic[@"candidateTokens"]
                    isKindOfClass:NSArray.class] ?
                    diagnostic[@"candidateTokens"] : @[];
        }
        NSLog(@"[MeiFlow] platform-notification-identity event=wechat-envelope-resolved wechatEnvelopePresent=%d envelopeCount=%lu validEnvelopeCount=%lu ambiguous=%d traversalTruncated=%d tokenReady=%d genericFallback=%d candidateLogged=0 pseudonymLogged=0 keyIDLogged=0 tokenLogged=0 identityLogged=0",
              wechatEnvelopePresent,
              (unsigned long)resolution.envelopeCount,
              (unsigned long)resolution.validEnvelopeCount,
              resolution.ambiguous,
              resolution.traversalTruncated,
              candidateTokens.count == 1,
              genericFallback);
    }
    NSString *challengeIdentifier = candidateTokens.count > 0 ?
        [MFPlatformQuickReplyTransport
            registerNotificationIdentityChallengeForBundleIdentifier:
                bundleIdentifier
            challengeKey:challengeKey
            candidateTokens:candidateTokens
            timeToLive:MFNotificationIdentityChallengeTimeToLive] : nil;
    return [[MFNotificationConversationReference alloc]
        initWithKind:MFNotificationConversationReferenceKindChallenge
            platform:platform
          identifier:challengeIdentifier
             details:@{
        @"visitedNodeCount": diagnostic[@"visitedNodeCount"] ?: @0,
        @"stringCandidateCount": diagnostic[@"stringCandidateCount"] ?: @0,
        @"URLComponentCandidateCount":
            diagnostic[@"URLComponentCandidateCount"] ?: @0,
        @"tokenCount": @(candidateTokens.count),
        @"candidateShapes": diagnostic[@"candidateShapes"] ?: @[],
        @"envelopeCount": @(envelopeCount),
        @"validEnvelopeCount": @(validEnvelopeCount),
        @"envelopeAmbiguous": @(envelopeAmbiguous)
    }];
}

// Douyin: the stored conversation whose identity the notification's thread
// carries; otherwise a unique one among the notification's string fields.
static MFNotificationConversationReference *MFLookupDouyinHandle(id rootObject, NSString *bundleIdentifier) {
    NSString *threadIdentifier = MFNotificationThreadIdentifier(rootObject);
    NSString *handle = threadIdentifier.length > 0 ?
        [MFPlatformQuickReplyTransport
            opaqueHandleForNotificationThreadIdentifier:threadIdentifier
            bundleIdentifier:bundleIdentifier] : nil;
    NSDictionary<NSString *, id> *diagnostic = handle.length > 0 || rootObject == nil ? @{} :
        MFWeChatNotificationIdentityDiagnostic(
            rootObject,
            ^NSString *(NSString *candidate) {
                return [MFPlatformQuickReplyTransport
                    opaqueHandleForNotificationIdentityCandidate:candidate
                    bundleIdentifier:bundleIdentifier];
            });
    BOOL fallbackUsed = NO;
    if (handle.length == 0 &&
        [diagnostic[@"matchedOpaqueHandle"] isKindOfClass:NSString.class]) {
        handle = diagnostic[@"matchedOpaqueHandle"];
        fallbackUsed = handle.length > 0;
    }
    return [[MFNotificationConversationReference alloc]
        initWithKind:MFNotificationConversationReferenceKindOpaqueHandle
            platform:@"douyin"
          identifier:handle
             details:@{
        @"threadPresent": @(threadIdentifier.length > 0),
        @"fallbackVisitedNodes": diagnostic[@"visitedNodeCount"] ?: @0,
        @"fallbackUniqueMatches": diagnostic[@"uniqueMatchCount"] ?: @0,
        @"fallbackUsed": @(fallbackUsed)
    }];
}

MFNotificationConversationReference *MFNotificationConversationReferenceResolve(
    id notificationObject,
    NSString *bundleIdentifier
) {
    switch (MFNotificationConversationReferenceKindForBundleIdentifier(bundleIdentifier)) {
        case MFNotificationConversationReferenceKindChallenge:
            return MFLookupChallenge(notificationObject, bundleIdentifier);
        case MFNotificationConversationReferenceKindOpaqueHandle:
            return MFLookupDouyinHandle(notificationObject, bundleIdentifier);
        case MFNotificationConversationReferenceKindNone:
            break;
    }
    return [[MFNotificationConversationReference alloc]
        initWithKind:MFNotificationConversationReferenceKindNone
            platform:@"" identifier:nil details:@{}];
}

void MFNotificationConversationReferenceDiscard(
    MFNotificationConversationReference *reference,
    NSString *bundleIdentifier
) {
    if (reference.kind != MFNotificationConversationReferenceKindChallenge ||
        reference.identifier.length == 0) {
        return;
    }
    [MFPlatformQuickReplyTransport
        discardNotificationIdentityChallenge:reference.identifier
        bundleIdentifier:bundleIdentifier];
}
