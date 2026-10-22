#import "../QuickReply/Shared/MFWeChatNotificationServiceIdentity.h"
#import "../QuickReply/Shared/MFNotificationIdentityEnvelope.h"
#import "../QuickReply/Shared/MFNotificationIdentityMaterial.h"

#import <Foundation/Foundation.h>
#import <objc/runtime.h>

#include <string.h>

void MSHookMessageEx(Class targetClass, SEL selector, IMP hook, IMP *original) {
    (void)targetClass;
    (void)selector;
    (void)hook;
    if (original != NULL) {
        *original = NULL;
    }
}

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        fprintf(stderr,
                "MFWeChatNotificationServiceIdentity test failed: %s\n",
                message.UTF8String);
        exit(1);
    }
}

static NSDictionary<NSString *, id> *MFField(
    NSDictionary<NSString *, id> *shape,
    NSString *name
) {
    id value = shape[@"fields"][name];
    return [value isKindOfClass:NSDictionary.class] ? value : @{};
}

static void MFTestExactProcessIdentityGate(void) {
    MFAssert(MFWeChatNotificationServiceProcessIdentityMatches(
                 @"com.tencent.xin.WeChatNotificationServiceExtension",
                 @"WeChatNotificationServiceExtension", @"appex"),
             @"the exact WeChat Notification Service must be admitted");
    MFAssert(!MFWeChatNotificationServiceProcessIdentityMatches(
                 @"com.tencent.xin", @"WeChatNotificationServiceExtension",
                 @"appex"),
             @"the WeChat host app must not enter the extension branch");
    MFAssert(!MFWeChatNotificationServiceProcessIdentityMatches(
                 @"com.tencent.xin.WeChatNotificationServiceExtension",
                 @"WeChat", @"appex"),
             @"a wrong process name must fail closed");
    MFAssert(!MFWeChatNotificationServiceProcessIdentityMatches(
                 @"com.tencent.xin.WeChatNotificationServiceExtension",
                 @"WeChatNotificationServiceExtension", @"app"),
             @"a non-appex bundle must fail closed");
}

static void MFTestKnownFieldShapeIsReadOnlyAndValueFree(void) {
    NSMutableDictionary<NSString *, id> *userInfo = [@{
        @"u": @"wxid-private-identity",
        @"url": @"https://private.example/avatar",
        @"id": @42,
        @"t": @7,
        @"nst": @"private-sync-token",
        @"content": @"PRIVATE-MESSAGE-BODY"
    } mutableCopy];
    NSDictionary<NSString *, id> *before = [userInfo copy];
    NSDictionary<NSString *, id> *shape =
        MFWeChatNotificationServiceUserInfoShape(userInfo);

    NSDictionary<NSString *, id> *username = MFField(shape, @"u");
    NSDictionary<NSString *, id> *URL = MFField(shape, @"url");
    NSDictionary<NSString *, id> *messageID = MFField(shape, @"id");
    MFAssert([shape[@"userInfoIsDictionary"] boolValue] &&
                 [shape[@"topLevelCount"] unsignedIntegerValue] == 6 &&
                 ![shape[@"topLevelOverLimit"] boolValue],
             @"the bounded top-level dictionary shape is incorrect");
    MFAssert([username[@"present"] boolValue] &&
                 [username[@"kind"] isEqualToString:@"string"] &&
                 [username[@"length"] unsignedIntegerValue] == 21 &&
                 ![username[@"empty"] boolValue] &&
                 ![username[@"hasControlCharacters"] boolValue],
             @"the username field must expose only bounded shape metadata");
    MFAssert([URL[@"kind"] isEqualToString:@"string"] &&
                 [messageID[@"kind"] isEqualToString:@"number"],
             @"fixed binary-evidenced fields lost their type shape");
    MFAssert([userInfo isEqualToDictionary:before],
             @"shape inspection must not mutate WeChat userInfo");
    NSString *description = shape.description;
    for (NSString *forbidden in @[
            @"wxid-private-identity", @"private.example",
            @"private-sync-token", @"PRIVATE-MESSAGE-BODY"
        ]) {
        MFAssert([description rangeOfString:forbidden].location == NSNotFound,
                 @"a private value escaped into the shape report");
    }
}

static void MFTestShapeRowsAreCompactAndValueFree(void) {
    NSArray<NSString *> *rows = MFWeChatNotificationServiceShapeLogRows(
        MFWeChatNotificationServiceUserInfoShape(@{
            @"u": @"wxid-private-identity",
            @"url": @"https://private.example/avatar",
            @"id": @42,
            @"t": @7,
            @"nst": @"private-sync-token"
        }));
    MFAssert(rows.count == 6,
             @"one overall and five present fixed-field rows are required");
    BOOL sawUsername = NO;
    for (NSString *row in rows) {
        MFAssert(row.length > 0 &&
                     [row rangeOfCharacterFromSet:
                         NSCharacterSet.newlineCharacterSet].location ==
                         NSNotFound &&
                     [row lengthOfBytesUsingEncoding:NSUTF8StringEncoding] <
                         512,
                 @"every log row must remain compact and single-line");
        MFAssert([row rangeOfString:@"wxid-private-identity"].location ==
                     NSNotFound &&
                     [row rangeOfString:@"private.example"].location ==
                     NSNotFound,
                 @"log rows must not contain identity or URL values");
        sawUsername |= [row containsString:@"field=u "];
    }
    MFAssert(sawUsername,
             @"the fixed username key must be identified without its value");
}

static NSUInteger MFOriginalForwardCount;
static id MFOriginalReceiver;
static SEL MFOriginalSelector;
static id MFOriginalContent;
static id MFOriginalUserInfo;
static id MFOriginalHandler;

static void MFFakeInnerOriginal(id receiver,
                                SEL selector,
                                id content,
                                id userInfo,
                                MFWeChatNotificationServiceContentHandler
                                    handler) {
    MFOriginalForwardCount += 1;
    MFOriginalReceiver = receiver;
    MFOriginalSelector = selector;
    MFOriginalContent = content;
    MFOriginalUserInfo = userInfo;
    MFOriginalHandler = handler;
}

static void MFTestObserverForwardsOriginalArgumentsExactlyOnce(void) {
    NSObject *receiver = [NSObject new];
    NSObject *content = [NSObject new];
    NSDictionary *userInfo = @{@"u": @"wxid-private-identity"};
    MFWeChatNotificationServiceContentHandler handler =
        ^(__unused id result) {};
    SEL selector = NSSelectorFromString(
        @"handleNotificationContent:userInfo:contentHandler:");
    __block NSUInteger observationCount = 0;
    __block NSDictionary<NSString *, id> *observedShape = nil;

    MFOriginalForwardCount = 0;
    MFWeChatNotificationServiceObserveAndForwardInnerInvocation(
        receiver, selector, content, userInfo, handler,
        MFFakeInnerOriginal,
        ^(NSDictionary<NSString *, id> *shape) {
            observationCount += 1;
            observedShape = shape;
        });

    MFAssert(observationCount == 1 && MFOriginalForwardCount == 1,
             @"the observer and original must each run exactly once");
    MFAssert(MFOriginalReceiver == receiver &&
                 MFOriginalSelector == selector &&
                 MFOriginalContent == content &&
                 MFOriginalUserInfo == userInfo &&
                 MFOriginalHandler == handler,
             @"the read-only seam must forward every original argument unchanged");
    MFAssert([MFField(observedShape, @"u")[@"present"] boolValue],
             @"the observer did not receive the bounded username shape");
}

@interface MFFakeWeChatE1Content : NSObject <NSMutableCopying>
@property (nonatomic, copy) NSDictionary<NSString *, id> *userInfo;
@end

@implementation MFFakeWeChatE1Content
- (id)mutableCopyWithZone:(NSZone *)zone {
    MFFakeWeChatE1Content *copy =
        [[MFFakeWeChatE1Content allocWithZone:zone] init];
    copy.userInfo = self.userInfo;
    return copy;
}
@end

static NSURL *MFE1TemporaryDirectory(void) {
    NSURL *URL = [NSURL fileURLWithPath:[NSTemporaryDirectory()
        stringByAppendingPathComponent:NSUUID.UUID.UUIDString]
                                 isDirectory:YES];
    MFAssert([NSFileManager.defaultManager
        createDirectoryAtURL:URL
  withIntermediateDirectories:NO
                   attributes:@{NSFilePosixPermissions: @0700}
                        error:nil],
        @"E1a temporary directory creation failed");
    return URL;
}

static NSData *MFE1Key(void) {
    NSMutableData *key = [NSMutableData dataWithLength:32];
    memset(key.mutableBytes, 0x71, key.length);
    return key;
}

static void MFTestProducerCopiesFinalContentAndWrapperForwardsOnce(void) {
    NSURL *directoryURL = MFE1TemporaryDirectory();
    NSString *keyID = @"11111111-2222-3333-4444-555555555555";
    MFAssert(MFMirrorNotificationIdentityMaterial(
                 MFQuickReplyPlatformWeChat,
                 MFE1Key(), keyID, directoryURL, nil),
             @"E1a test material mirror failed");
    MFFakeWeChatE1Content *original = [MFFakeWeChatE1Content new];
    original.userInfo = @{
        @"aps": @1,
        @"content": @"PRIVATE-MESSAGE-BODY"
    };
    NSString *username = @"wxid_private_identity";
    NSString *reason = nil;
    MFFakeWeChatE1Content *produced =
        MFWeChatNotificationServiceContentByAttachingIdentityEnvelope(
            original, username, directoryURL, &reason);
    MFAssert(produced != nil && produced != original &&
                 [reason isEqualToString:@"attached"] &&
                 original.userInfo.count == 2 &&
                 produced.userInfo.count == 5,
             @"valid E1a input did not produce an isolated content copy");
    NSString *candidate =
        MFNotificationPseudonymCandidateFromUserInfo(
            MFQuickReplyPlatformWeChat,
            produced.userInfo);
    NSData *expected = MFWeChatNotificationUsernamePseudonym(
        MFE1Key(), username);
    MFAssert([candidate isEqualToString:
                 MFNotificationPseudonymCandidateString(
                     MFQuickReplyPlatformWeChat,
                     keyID, expected)] &&
                 [candidate rangeOfString:username].location == NSNotFound,
             @"extension and main-process candidate schemas diverged or leaked username");

    __block NSUInteger forwarded = 0;
    __block id forwardedContent = nil;
    MFWeChatNotificationServiceContentHandler wrapped =
        MFWeChatNotificationServiceWrapContentHandlerWithTransformer(
            ^(id content) {
                forwarded += 1;
                forwardedContent = content;
            }, ^id(id content) {
                return MFWeChatNotificationServiceContentByAttachingIdentityEnvelope(
                    content, username, directoryURL, nil);
            });
    wrapped(original);
    wrapped(original);
    MFAssert(forwarded == 1 && forwardedContent != original &&
                 [MFNotificationPseudonymCandidateFromUserInfo(
                    MFQuickReplyPlatformWeChat,
                    [forwardedContent userInfo]) length] > 0,
             @"the transformed final content was not forwarded exactly once");
    [NSFileManager.defaultManager removeItemAtURL:directoryURL error:nil];
}

int main(void) {
    @autoreleasepool {
        MFTestExactProcessIdentityGate();
        MFTestKnownFieldShapeIsReadOnlyAndValueFree();
        MFTestShapeRowsAreCompactAndValueFree();
        MFTestObserverForwardsOriginalArgumentsExactlyOnce();
        MFTestProducerCopiesFinalContentAndWrapperForwardsOnce();
        puts("MFWeChatNotificationServiceIdentity tests passed");
    }
    return 0;
}
