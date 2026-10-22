#import "../QuickReply/WeChat/MFWeChatLocalNotificationIdentityProducer.h"
#import "../QuickReply/Shared/MFNotificationIdentityEnvelope.h"
#import "../QuickReply/Shared/MFNotificationIdentityMaterial.h"

#import <Foundation/Foundation.h>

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
        fprintf(stderr, "MFWeChatLocalNotificationIdentityProducer test failed: %s\n",
                message.UTF8String);
        exit(1);
    }
}

@interface MFFakeLocalContent : NSObject <NSMutableCopying>
@property (nonatomic, copy) NSDictionary<NSString *, id> *userInfo;
@property (nonatomic, copy) NSString *body;
@end

@implementation MFFakeLocalContent
- (id)mutableCopyWithZone:(NSZone *)zone {
    MFFakeLocalContent *copy = [[MFFakeLocalContent allocWithZone:zone] init];
    copy.userInfo = self.userInfo;
    copy.body = self.body;
    return copy;
}
@end

@interface MFFakeLocalRequest : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, strong) id content;
@property (nonatomic, strong) id trigger;
+ (instancetype)requestWithIdentifier:(NSString *)identifier content:(id)content trigger:(id)trigger;
@end

@implementation MFFakeLocalRequest
+ (instancetype)requestWithIdentifier:(NSString *)identifier content:(id)content trigger:(id)trigger {
    MFFakeLocalRequest *request = [self new];
    request.identifier = identifier;
    request.content = content;
    request.trigger = trigger;
    return request;
}
@end

static NSURL *MFMaterialDirectory(NSData *key, NSString *keyID) {
    NSURL *URL = [NSURL fileURLWithPath:[NSTemporaryDirectory()
        stringByAppendingPathComponent:NSUUID.UUID.UUIDString] isDirectory:YES];
    MFAssert([NSFileManager.defaultManager createDirectoryAtURL:URL
                 withIntermediateDirectories:NO
                                  attributes:@{NSFilePosixPermissions: @0700}
                                       error:nil],
             @"temporary directory creation failed");
    MFAssert(MFMirrorNotificationIdentityMaterial(MFQuickReplyPlatformWeChat, key, keyID, URL, nil),
             @"test material mirror failed");
    return URL;
}

static MFFakeLocalRequest *MFRequest(NSDictionary *userInfo) {
    MFFakeLocalContent *content = [MFFakeLocalContent new];
    content.userInfo = userInfo;
    content.body = @"PRIVATE-MESSAGE-BODY";
    return [MFFakeLocalRequest requestWithIdentifier:@"local-request-1"
                                             content:content
                                             trigger:@"trigger-sentinel"];
}

static void MFTestLocalRequestGetsTheExtensionEnvelope(NSURL *directory, NSData *key,
                                                       NSString *keyID) {
    NSString *username = @"wxid_private_identity";
    MFFakeLocalRequest *original = MFRequest(@{@"u": username, @"id": @"17"});
    NSString *reason = nil;
    MFFakeLocalRequest *produced =
        MFWeChatLocalNotificationRequestByAttachingIdentityEnvelope(original, directory, &reason);
    MFAssert(produced != original && [reason isEqualToString:@"attached"],
             @"a local request with a username must be replaced by an enveloped copy");
    MFAssert([produced.identifier isEqualToString:@"local-request-1"] &&
                 [produced.trigger isEqual:@"trigger-sentinel"] &&
                 [[produced.content body] isEqualToString:@"PRIVATE-MESSAGE-BODY"],
             @"identifier, trigger and content fields must be kept");
    MFAssert([[original.content userInfo] count] == 2,
             @"the original request content must stay unchanged");
    NSString *candidate = MFNotificationPseudonymCandidateFromUserInfo(
        MFQuickReplyPlatformWeChat,
        [produced.content userInfo]);
    NSString *expected = MFNotificationPseudonymCandidateString(
        MFQuickReplyPlatformWeChat,
        keyID, MFWeChatNotificationUsernamePseudonym(key, username));
    MFAssert([candidate isEqualToString:expected] &&
                 [candidate rangeOfString:username].location == NSNotFound,
             @"the local envelope must equal the extension and main-process candidate");
    MFAssert([[produced.content userInfo][@"u"] isEqualToString:username],
             @"WeChat's own userInfo fields must stay for its tap handler");

    NSString *again = nil;
    MFAssert(MFWeChatLocalNotificationRequestByAttachingIdentityEnvelope(produced, directory, &again) == produced &&
                 [again isEqualToString:@"already-attached"],
             @"an enveloped request must not get a second envelope");
}

static void MFTestRequestsWithoutMaterialOrUsernamePassThrough(NSURL *directory) {
    NSString *reason = nil;
    MFFakeLocalRequest *noUsername = MFRequest(@{@"id": @"17"});
    MFAssert(MFWeChatLocalNotificationRequestByAttachingIdentityEnvelope(noUsername, directory, &reason) == noUsername &&
                 [reason isEqualToString:@"no-username"],
             @"a request without a username must be added unchanged");
    MFFakeLocalRequest *emptyUsername = MFRequest(@{@"u": @""});
    MFAssert(MFWeChatLocalNotificationRequestByAttachingIdentityEnvelope(emptyUsername, directory, &reason) == emptyUsername &&
                 [reason isEqualToString:@"no-username"],
             @"an empty username must be added unchanged");
    MFFakeLocalRequest *noMaterial = MFRequest(@{@"u": @"wxid_private_identity"});
    MFAssert(MFWeChatLocalNotificationRequestByAttachingIdentityEnvelope(noMaterial, nil, &reason) == noMaterial &&
                 [reason isEqualToString:@"material-unavailable"],
             @"a missing material directory must add the request unchanged");
    NSURL *empty = [NSURL fileURLWithPath:[NSTemporaryDirectory()
        stringByAppendingPathComponent:NSUUID.UUID.UUIDString] isDirectory:YES];
    MFAssert(MFWeChatLocalNotificationRequestByAttachingIdentityEnvelope(noMaterial, empty, &reason) == noMaterial &&
                 [reason isEqualToString:@"material-unavailable"],
             @"material not yet mirrored must add the request unchanged");
    id notARequest = @"not-a-request";
    MFAssert(MFWeChatLocalNotificationRequestByAttachingIdentityEnvelope(notARequest, directory, &reason) == notARequest &&
                 [reason isEqualToString:@"no-content"],
             @"an unexpected object must pass through");
}

static void MFTestKeyNamesAreBoundedAndValueFree(void) {
    NSMutableDictionary *userInfo = [NSMutableDictionary dictionary];
    userInfo[@"u"] = @"wxid_private_identity";
    userInfo[@"nst"] = @"x";
    userInfo[@"has space"] = @1;
    userInfo[@"a-very-long-key-name-that-goes-past-thirty-two"] = @1;
    NSArray<NSString *> *names = MFWeChatLocalNotificationUserInfoKeyNames(userInfo);
    MFAssert([names isEqualToArray:@[@"?", @"?", @"nst", @"u"]],
             @"key names must be sorted with unsafe names masked");
    for (NSUInteger index = 0; index < 30; index += 1) {
        userInfo[[NSString stringWithFormat:@"k%02lu", (unsigned long)index]] = @1;
    }
    MFAssert(MFWeChatLocalNotificationUserInfoKeyNames(userInfo).count == 16,
             @"key names must be capped at 16");
    MFAssert(MFWeChatLocalNotificationUserInfoKeyNames(@"x").count == 0,
             @"a non-dictionary has no key names");
}

int main(void) {
    @autoreleasepool {
        NSMutableData *key = [NSMutableData dataWithLength:32];
        memset(key.mutableBytes, 0x5a, key.length);
        NSString *keyID = @"11111111-2222-3333-4444-555555555555";
        NSURL *directory = MFMaterialDirectory(key, keyID);
        MFTestLocalRequestGetsTheExtensionEnvelope(directory, key, keyID);
        MFTestRequestsWithoutMaterialOrUsernamePassThrough(directory);
        MFTestKeyNamesAreBoundedAndValueFree();
        [NSFileManager.defaultManager removeItemAtURL:directory error:nil];
        puts("MFWeChatLocalNotificationIdentityProducer tests passed");
    }
    return 0;
}
