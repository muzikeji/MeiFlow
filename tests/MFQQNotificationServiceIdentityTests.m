#import "../QuickReply/Extension/MFQQNotificationServiceIdentity.h"
#import "../QuickReply/Shared/MFNotificationIdentityEnvelope.h"
#import "../QuickReply/Shared/MFNotificationIdentityMaterial.h"

#import <Foundation/Foundation.h>
#import <objc/runtime.h>

// The behavior tests exercise only MeiFlow code. Substrate is the external
// integration boundary and is deliberately inert in this macOS test binary.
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
                "MFQQNotificationServiceIdentity test failed: %s\n",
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

@interface MFE1FakeNotificationContent : NSObject <NSMutableCopying>
@property (nonatomic, copy) NSDictionary<NSString *, id> *userInfo;
@end

@implementation MFE1FakeNotificationContent
- (id)mutableCopyWithZone:(NSZone *)zone {
    MFE1FakeNotificationContent *copy =
        [[MFE1FakeNotificationContent allocWithZone:zone] init];
    copy.userInfo = self.userInfo;
    return copy;
}
@end

static NSURL *MFE1TemporaryDirectory(void) {
    NSURL *URL = [NSURL fileURLWithPath:[NSTemporaryDirectory()
        stringByAppendingPathComponent:NSUUID.UUID.UUIDString]
                                 isDirectory:YES];
    BOOL created = [NSFileManager.defaultManager
        createDirectoryAtURL:URL
  withIntermediateDirectories:NO
                   attributes:@{NSFilePosixPermissions: @0700}
                        error:nil];
    MFAssert(created, @"E1a test directory creation failed");
    return URL;
}

static NSData *MFE1Key(void) {
    NSMutableData *key = [NSMutableData dataWithLength:32];
    memset(key.mutableBytes, 0x45, key.length);
    return key;
}

static void MFTestExactProcessIdentityGate(void) {
    MFAssert(MFQQNotificationServiceProcessIdentityMatches(
                 @"com.tencent.mqq.notificationService",
                 @"QQNotificationService",
                 @"appex"),
             @"the exact QQ Notification Service identity must be admitted");
    MFAssert(!MFQQNotificationServiceProcessIdentityMatches(
                 @"com.tencent.mqq", @"QQNotificationService", @"appex"),
             @"the QQ host app must not be admitted as the extension");
    MFAssert(!MFQQNotificationServiceProcessIdentityMatches(
                 @"com.tencent.mqq.notificationService", @"QQ", @"appex"),
             @"a wrong process name must fail closed");
    MFAssert(!MFQQNotificationServiceProcessIdentityMatches(
                 @"com.tencent.mqq.notificationService",
                 @"QQNotificationService", @"app"),
             @"a non-appex bundle must fail closed");
}

static void MFTestMetadataShapeIsReadOnlyAndValueFree(void) {
    NSMutableDictionary<NSString *, id> *payload = [@{
        @"fromUin": @"1234567890",
        @"isGroup": @NO,
        @"msgType": @42,
        @"aps": @{
            @"alert": @{
                @"body": @"PRIVATE-MESSAGE-BODY"
            }
        }
    } mutableCopy];
    NSDictionary<NSString *, id> *before = [payload copy];

    NSDictionary<NSString *, id> *shape =
        MFQQNotificationServiceUserInfoShape(payload);
    NSDictionary<NSString *, id> *fromUin = MFField(shape, @"fromUin");
    NSDictionary<NSString *, id> *isGroup = MFField(shape, @"isGroup");
    NSDictionary<NSString *, id> *msgType = MFField(shape, @"msgType");

    MFAssert([shape[@"userInfoIsDictionary"] boolValue],
             @"a dictionary payload must be recognized");
    MFAssert([shape[@"topLevelCount"] unsignedIntegerValue] == 4,
             @"the top-level count must be reported without payload values");
    MFAssert([fromUin[@"present"] boolValue] &&
                 [fromUin[@"occurrenceCount"] unsignedIntegerValue] == 1,
             @"fromUin presence must be reported");
    MFAssert([fromUin[@"length"] unsignedIntegerValue] == 10 &&
                 [fromUin[@"digitOnly"] boolValue],
             @"fromUin may expose only its length and decimal shape");
    MFAssert([isGroup[@"category"] isEqualToString:@"zero"],
             @"a friend notification must expose a non-identifying group category");
    MFAssert([msgType[@"category"] isEqualToString:@"nonzero"],
             @"message type presence must be classified without its raw value");
    MFAssert([payload isEqualToDictionary:before],
             @"metadata inspection must not mutate userInfo");

    NSString *description = shape.description;
    MFAssert([description rangeOfString:@"1234567890"].location == NSNotFound,
             @"the identity value must not escape into the shape report");
    MFAssert([description rangeOfString:@"PRIVATE-MESSAGE-BODY"].location ==
                 NSNotFound,
             @"notification body text must not escape into the shape report");
}

static void MFTestNestedKnownFieldRemainsValueFree(void) {
    NSDictionary<NSString *, id> *shape =
        MFQQNotificationServiceUserInfoShape(@{
            @"custom": @{
                @"fromUIN": @"9988776655",
                @"chatType": @"1"
            }
        });
    NSDictionary<NSString *, id> *fromUIN = MFField(shape, @"fromUIN");
    NSDictionary<NSString *, id> *chatType = MFField(shape, @"chatType");

    MFAssert([fromUIN[@"present"] boolValue] &&
                 [fromUIN[@"minimumDepth"] unsignedIntegerValue] == 1,
             @"known identity keys must be found in a bounded nested dictionary");
    MFAssert([chatType[@"category"] isEqualToString:@"decimal"],
             @"string classification fields must expose shape, not value");
    MFAssert([shape.description rangeOfString:@"9988776655"].location ==
                 NSNotFound,
             @"nested identity values must not escape into the report");
}

static void MFTestShapeLogRowsAreCompactAndValueFree(void) {
    NSDictionary<NSString *, id> *shape =
        MFQQNotificationServiceUserInfoShape(@{
            @"fromUin": @"1234567890",
            @"isGroup": @NO,
            @"msgType": @42,
            @"aps": @{@"alert": @"PRIVATE-MESSAGE-BODY"}
        });
    NSArray<NSString *> *rows =
        MFQQNotificationServiceShapeLogRows(shape);

    MFAssert(rows.count == 4,
             @"one overall row plus three present-field rows are required");
    BOOL sawOverall = NO;
    BOOL sawFromUin = NO;
    BOOL sawIsGroup = NO;
    BOOL sawMsgType = NO;
    for (NSString *row in rows) {
        MFAssert([row isKindOfClass:NSString.class] && row.length > 0,
                 @"every log row must be a nonempty string");
        MFAssert([row rangeOfCharacterFromSet:
                     NSCharacterSet.newlineCharacterSet].location == NSNotFound,
                 @"unified-log metadata rows must never contain newlines");
        MFAssert([row lengthOfBytesUsingEncoding:NSUTF8StringEncoding] < 512,
                 @"each metadata row must remain below the log truncation boundary");
        MFAssert([row rangeOfString:@"1234567890"].location == NSNotFound &&
                     [row rangeOfString:@"PRIVATE-MESSAGE-BODY"].location ==
                         NSNotFound,
                 @"compact log rows must not contain identity or content values");
        sawOverall |= [row hasPrefix:@"scope=overall "];
        sawFromUin |= [row containsString:@"field=fromUin "];
        sawIsGroup |= [row containsString:@"field=isGroup "];
        sawMsgType |= [row containsString:@"field=msgType "];
    }
    MFAssert(sawOverall && sawFromUin && sawIsGroup && sawMsgType,
             @"compact rows must identify only the fixed known field names");
}

static void MFTestWrappedHandlerForwardsOriginalContentOnce(void) {
    NSObject *content = [NSObject new];
    __block NSUInteger observerCount = 0;
    __block NSUInteger forwardCount = 0;
    __block NSUInteger duplicateCount = 0;
    __block id forwardedContent = nil;

    MFQQNotificationServiceContentHandler wrapped =
        MFQQNotificationServiceWrapContentHandler(
            ^(id candidate) {
                forwardCount += 1;
                forwardedContent = candidate;
            },
            ^(id candidate, BOOL willForward) {
                MFAssert(candidate == content,
                         @"the observer must receive the original content pointer");
                observerCount += 1;
                duplicateCount += willForward ? 0 : 1;
            });

    MFAssert(wrapped != nil, @"a nonnil handler must produce a wrapper");
    wrapped(content);
    wrapped(content);

    MFAssert(observerCount == 2,
             @"the probe must observe both original callback attempts");
    MFAssert(duplicateCount == 1,
             @"the second original callback attempt must be classified as duplicate");
    MFAssert(forwardCount == 1,
             @"the system content handler must be forwarded at most once");
    MFAssert(forwardedContent == content,
             @"the forwarded content object must be bit-for-bit the original object");
    MFAssert(MFQQNotificationServiceWrapContentHandler(nil, nil) == nil,
             @"a nil system handler must remain nil");
}

static void MFTestProducerCopiesContentWithPseudonymEnvelope(void) {
    NSURL *directoryURL = MFE1TemporaryDirectory();
    NSString *keyID = @"11111111-2222-3333-4444-555555555555";
    MFAssert(MFMirrorNotificationIdentityMaterial(
                 MFQuickReplyPlatformQQ,
                 MFE1Key(), keyID, directoryURL, nil),
             @"E1a test key mirror failed");

    MFE1FakeNotificationContent *original =
        [MFE1FakeNotificationContent new];
    original.userInfo = @{
        @"aps": @1,
        @"acme": @"9876543210|1756900000|12345"
    };
    NSString *reason = nil;
    MFE1FakeNotificationContent *produced =
        MFQQNotificationServiceContentByAttachingIdentityEnvelope(
            original, directoryURL, 1756900010, &reason);

    MFAssert(produced != nil && produced != original &&
                 [reason isEqualToString:@"attached"],
             @"valid E1a input did not produce a copied content object");
    MFAssert(original.userInfo.count == 2 &&
                 original.userInfo[MFQQNotificationIdentityVersionKey] == nil,
             @"E1a producer mutated the QQ-owned content");
    NSString *candidate =
        MFNotificationPseudonymCandidateFromUserInfo(MFQuickReplyPlatformQQ, produced.userInfo);
    NSData *expectedPseudonym = MFQQNotificationPeerUINPseudonym(
        MFE1Key(), 9876543210ULL);
    MFAssert([candidate isEqualToString:
        MFNotificationPseudonymCandidateString(MFQuickReplyPlatformQQ, keyID, expectedPseudonym)],
        @"extension and main-process pseudonym schemas diverged");
    MFAssert([candidate rangeOfString:@"9876543210"].location == NSNotFound,
             @"the attached envelope leaked the raw peer UIN");

    [NSFileManager.defaultManager removeItemAtURL:directoryURL error:nil];
}

static void MFTestProducerFailureForwardsOriginalContent(void) {
    NSURL *directoryURL = MFE1TemporaryDirectory();
    MFE1FakeNotificationContent *original =
        [MFE1FakeNotificationContent new];
    original.userInfo = @{
        @"acme": @"9876543210|1756900000|12345"
    };
    NSString *reason = nil;
    MFAssert(MFQQNotificationServiceContentByAttachingIdentityEnvelope(
                 original, directoryURL, 1756900010, &reason) == nil &&
                 [reason isEqualToString:@"key-unavailable"],
             @"missing extension key material did not fail closed");

    __block id forwarded = nil;
    MFQQNotificationServiceContentHandler wrapped =
        MFQQNotificationServiceWrapContentHandlerWithTransformer(
            ^(id content) { forwarded = content; },
            nil,
            ^id(id content) {
                return MFQQNotificationServiceContentByAttachingIdentityEnvelope(
                    content, directoryURL, 1756900010, nil);
            });
    wrapped(original);
    MFAssert(forwarded == original,
             @"producer failure must forward the original content unchanged");

    [NSFileManager.defaultManager removeItemAtURL:directoryURL error:nil];
}

int main(void) {
    @autoreleasepool {
        MFTestExactProcessIdentityGate();
        MFTestMetadataShapeIsReadOnlyAndValueFree();
        MFTestNestedKnownFieldRemainsValueFree();
        MFTestShapeLogRowsAreCompactAndValueFree();
        MFTestWrappedHandlerForwardsOriginalContentOnce();
        MFTestProducerCopiesContentWithPseudonymEnvelope();
        MFTestProducerFailureForwardsOriginalContent();
        puts("MFQQNotificationServiceIdentity tests passed");
    }
    return 0;
}
