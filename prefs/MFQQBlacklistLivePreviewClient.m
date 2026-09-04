#import "MFQQBlacklistLivePreviewClient.h"

#import "../QuickReply/MFQQBlacklistLivePreview.h"

#import <CoreFoundation/CoreFoundation.h>
#import <dlfcn.h>

static SInt32 const MFQQBlacklistPreviewMessageID = 106;
static CFIndex const MFQQBlacklistPreviewMaximumRequestBytes = 32 * 1024;
static CFIndex const MFQQBlacklistPreviewMaximumResponseBytes =
    18 * 1024 * 1024;

typedef int (*MFQQBlacklistPreviewApplyProfileFunction)(const char *name);

static void *MFQQBlacklistPreviewLibSandyHandle;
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

static NSArray<NSString *> *MFQQBlacklistPreviewLibSandyCandidates(void) {
    NSMutableArray<NSString *> *paths = [NSMutableArray array];
    Dl_info info = {0};
    if (dladdr((const void *)&MFQQBlacklistPreviewLibSandyCandidates,
               &info) != 0 && info.dli_fname != NULL) {
        NSString *imagePath = [NSString stringWithUTF8String:info.dli_fname];
        NSRange preferencesRange = [imagePath
            rangeOfString:@"/Library/PreferenceBundles/"];
        if (preferencesRange.location != NSNotFound) {
            NSString *rootPrefix = [imagePath
                substringToIndex:preferencesRange.location];
            [paths addObject:[rootPrefix
                stringByAppendingPathComponent:@"usr/lib/libsandy.dylib"]];
        }
        NSString *twoLevelsUp = [[imagePath stringByDeletingLastPathComponent]
            stringByDeletingLastPathComponent];
        [paths addObject:[twoLevelsUp
            stringByAppendingPathComponent:@"libsandy.dylib"]];
    }
    [paths addObject:@"/var/jb/usr/lib/libsandy.dylib"];
    [paths addObject:@"/usr/lib/libsandy.dylib"];
    return paths;
}

static NSDictionary<NSString *, NSString *> *
MFBlacklistPreviewConfiguration(NSString *bundleIdentifier) {
    if ([bundleIdentifier isEqualToString:@"com.tencent.mqq"]) {
        return @{
            @"port": @"com.xcode.meiflow.quickreply.qq.ipc",
            @"profile": @"MeiFlowQuickReplyQQ"
        };
    }
    if ([bundleIdentifier isEqualToString:@"com.tencent.xin"]) {
        return @{
            @"port": @"com.xcode.meiflow.quickreply.wechat.v2.ipc",
            @"profile": @"MeiFlowQuickReplyWeChatV2"
        };
    }
    return nil;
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
    void *handle = MFQQBlacklistPreviewLibSandyHandle;
    if (handle == NULL) {
        for (NSString *path in MFQQBlacklistPreviewLibSandyCandidates()) {
            handle = dlopen(path.fileSystemRepresentation,
                            RTLD_NOW | RTLD_LOCAL);
            if (handle != NULL) {
                break;
            }
        }
    }
    MFQQBlacklistPreviewApplyProfileFunction apply = handle == NULL ? NULL :
        (MFQQBlacklistPreviewApplyProfileFunction)dlsym(
            handle, "libSandy_applyProfile");
    int result = apply == NULL ? -1 :
        apply(profileName.UTF8String);
    BOOL applied = apply != NULL && result == 0;
    if (handle != NULL) {
        MFQQBlacklistPreviewLibSandyHandle = handle;
    }
    if (applied) {
        @synchronized (MFBlacklistPreviewProfileLock()) {
            if (MFBlacklistPreviewAppliedProfiles == nil) {
                MFBlacklistPreviewAppliedProfiles = [NSMutableSet set];
            }
            [MFBlacklistPreviewAppliedProfiles addObject:profileName];
        }
    }
    NSLog(@"[MeiFlow] blacklist-preview-client event=profile result=%d loaded=%d symbolPresent=%d platformProfile=%@",
          result, handle != NULL, apply != NULL, profileName);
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
        @"com.tencent.mqq", pseudonymKeyID, blacklistedPseudonyms, sender);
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
        @"com.tencent.mqq", pseudonymKeyID, blacklistedPseudonyms,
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
