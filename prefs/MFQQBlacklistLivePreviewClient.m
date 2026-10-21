#import "MFQQBlacklistLivePreviewClient.h"

#import "../QuickReply/MFQQBlacklistLivePreview.h"

#import <CoreFoundation/CoreFoundation.h>
#import "../Runtime/MFConstants.h"
#import "../Runtime/MFSandboxProfile.h"

static SInt32 const MFQQBlacklistPreviewMessageID = 106;
static CFIndex const MFQQBlacklistPreviewMaximumRequestBytes = 32 * 1024;
static CFIndex const MFQQBlacklistPreviewMaximumResponseBytes =
    18 * 1024 * 1024;

static NSMutableSet<NSString *> *MFBlacklistPreviewAppliedProfiles;

static NSObject *MFBlacklistPreviewProfileLock(void) {
    static NSObject *lock;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        lock = [NSObject new];
    });
    return lock;
}

static dispatch_queue_t MFQQBlacklistPreviewQueue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        queue = dispatch_queue_create(
            "com.xcode.meiflow.qq-blacklist-preview",
            DISPATCH_QUEUE_SERIAL);
    });
    return queue;
}

// The platform port and the libSandy profile that lets Settings look it up.
// Each profile in layout/Library/libSandy must list com.apple.Preferences.
NSDictionary<NSString *, NSString *> *
MFBlacklistPreviewConfiguration(NSString *bundleIdentifier) {
    static NSDictionary<NSString *, NSDictionary<NSString *, NSString *> *> *table;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        table = @{
            MF_NS(MF_BUNDLE_ID_QQ): @{
                @"port": MF_NS(MF_PORT_QUICK_REPLY_QQ),
                @"profile": MF_NS(MF_SANDBOX_PROFILE_QUICK_REPLY_QQ)
            },
            MF_NS(MF_BUNDLE_ID_WECHAT): @{
                @"port": MF_NS(MF_PORT_QUICK_REPLY_WECHAT),
                @"profile": MF_NS(MF_SANDBOX_PROFILE_QUICK_REPLY_WECHAT)
            },
            MF_NS(MF_BUNDLE_ID_DOUYIN): @{
                @"port": MF_NS(MF_PORT_QUICK_REPLY_DOUYIN),
                @"profile": MF_NS(MF_SANDBOX_PROFILE_QUICK_REPLY_DOUYIN)
            }
        };
    });
    return bundleIdentifier.length > 0 ? table[bundleIdentifier] : nil;
}

static BOOL MFQQBlacklistPreviewEnsureProfile(
    NSString *profileName
) {
    if (profileName.length == 0) {
        return NO;
    }
    @synchronized (MFBlacklistPreviewProfileLock()) {
        if ([MFBlacklistPreviewAppliedProfiles containsObject:profileName]) {
            return YES;
        }
    }
    MFSandboxProfileAttempt attempt;
    BOOL applied = MFSandboxApplyProfile(profileName.UTF8String, &attempt);
    if (applied) {
        @synchronized (MFBlacklistPreviewProfileLock()) {
            if (MFBlacklistPreviewAppliedProfiles == nil) {
                MFBlacklistPreviewAppliedProfiles = [NSMutableSet set];
            }
            [MFBlacklistPreviewAppliedProfiles addObject:profileName];
        }
    }
    NSLog(@"[MeiFlow] blacklist-preview-client event=profile result=%d loaded=%d symbolPresent=%d platformProfile=%@",
          attempt.result, attempt.libraryLoaded, attempt.symbolPresent, profileName);
    return applied;
}

static NSDictionary<NSString *, id> *MFQQBlacklistPreviewSend(
    NSString *bundleIdentifier,
    NSDictionary<NSString *, id> *request
) {
    NSDictionary *configuration =
        MFBlacklistPreviewConfiguration(bundleIdentifier);
    if (configuration == nil ||
        !MFQQBlacklistPreviewEnsureProfile(configuration[@"profile"])) {
        return nil;
    }
    NSError *error = nil;
    NSData *payload = [NSPropertyListSerialization
        dataWithPropertyList:request
                      format:NSPropertyListBinaryFormat_v1_0
                     options:0
                       error:&error];
    if (error != nil || payload.length == 0 ||
        payload.length > MFQQBlacklistPreviewMaximumRequestBytes) {
        return nil;
    }
    CFMessagePortRef remote = CFMessagePortCreateRemote(
        kCFAllocatorDefault,
        (__bridge CFStringRef)configuration[@"port"]);
    if (remote == NULL) {
        return nil;
    }
    CFDataRef replyData = NULL;
    SInt32 status = CFMessagePortSendRequest(
        remote, MFQQBlacklistPreviewMessageID,
        (__bridge CFDataRef)payload, 0.50, 2.0,
        kCFRunLoopDefaultMode, &replyData);
    CFRelease(remote);
    if (status != kCFMessagePortSuccess || replyData == NULL ||
        CFDataGetLength(replyData) <= 0 ||
        CFDataGetLength(replyData) >
            MFQQBlacklistPreviewMaximumResponseBytes) {
        if (replyData != NULL) {
            CFRelease(replyData);
        }
        return nil;
    }
    NSData *data = CFBridgingRelease(replyData);
    id response = [NSPropertyListSerialization
        propertyListWithData:data
                     options:NSPropertyListImmutable
                      format:NULL
                       error:NULL];
    return [response isKindOfClass:NSDictionary.class] ? response : nil;
}

NSArray<NSDictionary<NSString *, id> *> *
MFQQBlacklistLivePreviewFetchUsingSender(
    NSString *pseudonymKeyID,
    NSSet<NSData *> *blacklistedPseudonyms,
    MFQQBlacklistLivePreviewSender sender
) {
    return MFQuickReplyBlacklistLivePreviewFetchUsingSender(
        MF_NS(MF_BUNDLE_ID_QQ), pseudonymKeyID, blacklistedPseudonyms, sender);
}

NSArray<NSDictionary<NSString *, id> *> *
MFQuickReplyBlacklistLivePreviewFetchUsingSender(
    NSString *bundleIdentifier,
    NSString *pseudonymKeyID,
    NSSet<NSData *> *blacklistedPseudonyms,
    MFQQBlacklistLivePreviewSender sender
) {
    NSDictionary *request =
        MFQuickReplyBlacklistLivePreviewRequestForBundleIdentifier(
            bundleIdentifier, pseudonymKeyID, blacklistedPseudonyms);
    if (request == nil || sender == nil) {
        return @[];
    }
    return MFQQBlacklistLivePreviewItemsFromResponse(
        sender(request), pseudonymKeyID, blacklistedPseudonyms);
}

void MFQQFetchBlacklistLivePreview(
    NSString *pseudonymKeyID,
    NSSet<NSData *> *blacklistedPseudonyms,
    MFQQBlacklistLivePreviewCompletion completion
) {
    MFQuickReplyFetchBlacklistLivePreview(
        MF_NS(MF_BUNDLE_ID_QQ), pseudonymKeyID, blacklistedPseudonyms,
        completion);
}

void MFQuickReplyFetchBlacklistLivePreview(
    NSString *bundleIdentifier,
    NSString *pseudonymKeyID,
    NSSet<NSData *> *blacklistedPseudonyms,
    MFQQBlacklistLivePreviewCompletion completion
) {
    NSString *bundle = [bundleIdentifier copy];
    NSString *keyID = [pseudonymKeyID copy];
    NSSet<NSData *> *blacklist = [blacklistedPseudonyms copy];
    MFQQBlacklistLivePreviewCompletion completionCopy = [completion copy];
    if (completionCopy == nil) {
        return;
    }
    dispatch_async(MFQQBlacklistPreviewQueue(), ^{
        NSArray *items = MFQuickReplyBlacklistLivePreviewFetchUsingSender(
            bundle, keyID, blacklist,
            ^NSDictionary *(NSDictionary *request) {
                return MFQQBlacklistPreviewSend(bundle, request);
            });
        NSLog(@"[MeiFlow] blacklist-preview-client event=completed bundle=%@ requested=%lu returned=%lu nicknameLogged=0 avatarBytesLogged=0 stablePseudonymLogged=0",
              bundle, (unsigned long)blacklist.count,
              (unsigned long)items.count);
        dispatch_async(dispatch_get_main_queue(), ^{
            completionCopy(items);
        });
    });
}
