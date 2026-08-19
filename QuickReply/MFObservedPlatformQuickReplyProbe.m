#import "MFObservedPlatformQuickReplyProbe.h"

#import "MFPlatformQuickReplyTransport.h"
#import "MFQuickReplyLimits.h"

#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <string.h>
#include <limits.h>
#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif
#if __has_include(<substrate.h>)
#import <substrate.h>
#else
extern void MSHookMessageEx(Class _class, SEL message, IMP hook, IMP *old);
#endif

static NSString * const MFObservedQQBundle = @"com.tencent.mqq";
static NSString * const MFObservedQQVersion = @"9.3.35";
static NSString * const MFObservedQQBuild = @"9.3.35.609";
static NSString * const MFObservedDouyinBundle =
    @"com.ss.iphone.ugc.Aweme";
static NSString * const MFObservedDouyinVersion = @"39.9.0";
static NSString * const MFObservedDouyinBuild = @"399017";

static NSString * const MFObservedQQServiceClass =
    @"NTKernelAdapter.RecentContactService";
static uint64_t const MFObservedQQListOffset = 146389120;
static uint64_t const MFObservedQQJumpOffset = 146393052;
static NSString * const MFObservedQQRecentControllerClass =
    @"QQRecentController";
static uint64_t const MFObservedQQRecentPushOffset = 226670668;
static NSString * const MFObservedQQControllerOwner =
    @"NTAIOChat.NTAIOChatViewController";
static uint64_t const MFObservedQQContextOffset = 134031840;
static NSString * const MFObservedQQContextClass =
    @"AIOChatParameter.AIOChatContext";
static uint64_t const MFObservedQQChatTypeOffset = 40668300;
static uint64_t const MFObservedQQPeerUIDOffset = 40668380;
static uint64_t const MFObservedQQPeerUINOffset = 40668464;
static NSString * const MFObservedQQRecentContactInfoClass =
    @"QQRecentContactInfo";
static uint64_t const MFObservedQQRecentContactOffset = 237009572;

static NSString * const MFObservedDouyinListController =
    @"AWEIMChatListViewController";
static uint64_t const MFObservedDouyinSelectOffset = 524069020;
static uint64_t const MFObservedDouyinChatListOffset = 524087788;
static uint64_t const MFObservedDouyinViewModelOffset = 524087800;
static NSString * const MFObservedDouyinListViewModelClass =
    @"AWEIMChatListControllerViewModel";
static uint64_t const MFObservedDouyinCellViewModelsOffset = 523856752;
static NSString * const MFObservedDouyinChatModelClass =
    @"AWEIMChatModel";
static uint64_t const MFObservedDouyinSessionIDOffset = 524127672;
static uint64_t const MFObservedDouyinAvatarImageOffset = 524115272;
static uint64_t const MFObservedDouyinConversationOffset = 524127640;
static NSString * const MFObservedDouyinRootController =
    @"AWEIMMessageTabRootViewController";
static NSString * const MFObservedDouyinChatController =
    @"AWEIMMessageBaseViewController";
static NSString * const MFObservedDouyinMessageController =
    @"AWEIMMessageListViewController";
static uint64_t const MFObservedDouyinConversationIDOffset = 513169468;
static uint64_t const MFObservedDouyinShortIDOffset = 513169540;
static NSUInteger const MFObservedMaximumSessions = 512;

typedef void (*MFObservedViewDidAppearIMP)(id, SEL, BOOL);
typedef void (*MFObservedQQJumpIMP)(id, SEL, id, int, id);
typedef void (*MFObservedQQListIMP)(id, SEL, id);
typedef void (*MFObservedQQRecentPushIMP)(id, SEL, id, BOOL);
typedef void (*MFObservedQQCollectionSelectIMP)(id, SEL, id, id);
typedef void (*MFObservedDouyinSelectIMP)(id, SEL, id, id, BOOL);

static MFObservedViewDidAppearIMP MFObservedOriginalViewDidAppear;
static MFObservedQQJumpIMP MFObservedOriginalQQJump;
static MFObservedQQListIMP MFObservedOriginalQQList;
static MFObservedQQRecentPushIMP MFObservedOriginalQQRecentPush;
static MFObservedQQCollectionSelectIMP MFObservedOriginalQQCollectionSelect;
static MFObservedDouyinSelectIMP MFObservedOriginalDouyinSelect;
static BOOL MFObservedQQJumpAdmission;
static BOOL MFObservedQQListAdmission;
static BOOL MFObservedQQRecentPushAdmission;
static BOOL MFObservedQQCollectionSelectAdmission;
static BOOL MFObservedDouyinSelectAdmission;

static void MFObservedViewDidAppearHook(UIViewController *controller,
                                        SEL selector,
                                        BOOL animated);
static void MFObservedQQJumpHook(id service,
                                 SEL selector,
                                 id contact,
                                 int jumpType,
                                 id callback);
static void MFObservedQQListHook(id service, SEL selector, id callback);
static void MFObservedQQRecentPushHook(id controller,
                                       SEL selector,
                                       id destinationController,
                                       BOOL animated);
static void MFObservedQQCollectionSelectHook(id delegate,
                                              SEL selector,
                                              id collectionView,
                                              id indexPath);
static void MFObservedDouyinSelectHook(id controller,
                                       SEL selector,
                                       id tableView,
                                       id indexPath,
                                       BOOL fromAvatar);

@interface MFObservedPlatformSession : NSObject
@property (nonatomic, copy) NSString *identity;
@property (nonatomic, copy) NSString *clientRecordID;
@property (nonatomic, copy) NSString *nickname;
@property (nonatomic, copy) NSData *avatarData;
@property (nonatomic, assign) uint64_t activationCount;
@property (nonatomic, copy, nullable) NSString *opaqueHandle;
@property (nonatomic, weak, nullable) id nativeAnchor;
@property (nonatomic, weak, nullable) id connectorAnchor;
@property (nonatomic, weak, nullable) id listController;
@property (nonatomic, strong, nullable) NSIndexPath *listIndexPath;
@property (nonatomic, copy, nullable) NSString *nativeListIdentity;
@property (nonatomic, assign) int jumpType;
@end
@implementation MFObservedPlatformSession
@end

@interface MFObservedPlatformQuickReplyProbe ()
@property (nonatomic, assign) BOOL started;
@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, copy) NSString *platformIdentifier;
@property (nonatomic, copy) NSString *processGeneration;
@property (nonatomic, strong)
    NSMutableDictionary<NSString *, MFObservedPlatformSession *>
        *sessionsByIdentity;
@property (nonatomic, strong)
    NSMutableDictionary<NSString *, MFObservedPlatformSession *>
        *sessionsByHandle;
@property (nonatomic, copy, nullable) NSString *selectedIdentity;
@property (nonatomic, assign) BOOL publishInFlight;
@property (nonatomic, assign) BOOL publishPending;
@property (nonatomic, weak, nullable) id latestQQService;
@property (nonatomic, weak, nullable) UIViewController
    *latestQQRecentController;
@property (nonatomic, weak, nullable) id pendingQQContact;
@property (nonatomic, weak, nullable) id pendingQQService;
@property (nonatomic, assign) int pendingQQJumpType;
@property (nonatomic, assign) BOOL qqInventoryRequested;
@property (nonatomic, assign) BOOL qqListTopologyEmitted;
@property (nonatomic, copy, nullable) NSData *pendingAvatarData;
@property (nonatomic, weak, nullable) id latestDouyinListController;
@property (nonatomic, strong, nullable) NSIndexPath *pendingDouyinIndexPath;
@property (nonatomic, copy, nullable) NSString *pendingDouyinListIdentity;
@property (nonatomic, assign) BOOL douyinModelDiagnosticEmitted;
@property (nonatomic, assign) BOOL douyinConversationDiagnosticEmitted;

- (void)observeQQRecentPushController:(UIViewController *)controller
                    destinationController:(UIViewController *)destination
                           beforeStackCount:(NSUInteger)beforeStackCount;
- (void)emitQQListTopologyForController:(UIViewController *)controller;
- (void)observeQQCollectionSelection:
            (UICollectionView *)collectionView
                                  indexPath:(NSIndexPath *)indexPath;
- (void)emitDouyinListModelDiagnosticForController:
            (UIViewController *)controller
                                           chatList:(NSArray *)chatList;
- (nullable NSDictionary<NSString *, NSString *> *)
    douyinIdentityValuesFromModel:(id)model;
@end

static const void *MFObservedNormalizedIMP(IMP implementation) {
#if __has_feature(ptrauth_calls)
    return ptrauth_strip((const void *)implementation,
                         ptrauth_key_function_pointer);
#else
    return (const void *)implementation;
#endif
}

static BOOL MFObservedIMPMatches(IMP left, IMP right) {
    return left != NULL && right != NULL &&
        MFObservedNormalizedIMP(left) == MFObservedNormalizedIMP(right);
}

static Method MFObservedDirectMethod(Class cls, SEL selector) {
    if (cls == Nil || selector == NULL) {
        return NULL;
    }
    unsigned int count = 0;
    Method *methods = class_copyMethodList(cls, &count);
    Method result = NULL;
    for (unsigned int index = 0; index < count; index += 1) {
        if (method_getName(methods[index]) == selector) {
            result = methods[index];
            break;
        }
    }
    free(methods);
    return result;
}

static Class MFObservedMethodOwner(Class cls, SEL selector) {
    for (Class current = cls; current != Nil;
         current = class_getSuperclass(current)) {
        if (MFObservedDirectMethod(current, selector) != NULL) {
            return current;
        }
    }
    return Nil;
}

static BOOL MFObservedMethodContract(Class owner,
                                     SEL selector,
                                     const char *types,
                                     NSString *imageName,
                                     uint64_t offset,
                                     IMP *implementation) {
    Method method = MFObservedDirectMethod(owner, selector);
    const char *actualTypes = method == NULL ? NULL :
        method_getTypeEncoding(method);
    IMP actualImplementation = method == NULL ? NULL :
        method_getImplementation(method);
    Dl_info info = {0};
    const void *normalized = actualImplementation == NULL ? NULL :
        MFObservedNormalizedIMP(actualImplementation);
    BOOL located = normalized != NULL && dladdr(normalized, &info) != 0 &&
        info.dli_fname != NULL && info.dli_fbase != NULL &&
        (uintptr_t)normalized >= (uintptr_t)info.dli_fbase;
    NSString *actualImage = located ?
        [[NSString stringWithUTF8String:info.dli_fname]
            lastPathComponent] : @"";
    uint64_t actualOffset = located ?
        (uint64_t)((uintptr_t)normalized - (uintptr_t)info.dli_fbase) : 0;
    BOOL valid = method != NULL && actualTypes != NULL &&
        strcmp(actualTypes, types) == 0 && located &&
        [actualImage isEqualToString:imageName] && actualOffset == offset;
    if (implementation != NULL) {
        *implementation = valid ? actualImplementation : NULL;
    }
    return valid;
}

static BOOL MFObservedDouyinModelMethodIsRelevant(NSString *selectorName) {
    NSString *lower = selectorName.lowercaseString;
    if (lower.length == 0 || lower.length > 180) {
        return NO;
    }
    for (NSString *token in @[
            @"conversation", @"short", @"chat", @"session",
            @"identifier", @"identity", @"avatar", @"unread",
            @"model", @"viewmodel"
        ]) {
        if ([lower containsString:token]) {
            return YES;
        }
    }
    return NO;
}

static BOOL MFObservedQQListMethodIsRelevant(NSString *selectorName) {
    NSString *lower = selectorName.lowercaseString;
    if (lower.length == 0 || lower.length > 180) {
        return NO;
    }
    for (NSString *token in @[
            @"select", @"item", @"model", @"viewmodel", @"contact",
            @"recent", @"session", @"chat", @"aio", @"avatar",
            @"unread", @"datasource"
        ]) {
        if ([lower containsString:token]) {
            return YES;
        }
    }
    return NO;
}

static void MFObservedEmitQQListMetadata(id object, NSString *role) {
    if (object == nil || role.length == 0) {
        return;
    }
    Class cls = object_getClass(object);
    NSUInteger emitted = 0;
    NSUInteger propertyEmitted = 0;
    NSUInteger inspectedMethodCount = 0;
    NSMutableArray<NSString *> *classChain = [NSMutableArray array];
    Class current = cls;
    for (NSUInteger depth = 0; current != Nil && depth < 6;
         depth += 1, current = class_getSuperclass(current)) {
        NSString *className = NSStringFromClass(current);
        [classChain addObject:className];
        unsigned int count = 0;
        Method *methods = class_copyMethodList(current, &count);
        inspectedMethodCount += count;
        for (unsigned int index = 0; index < count && emitted < 64;
             index += 1) {
            NSString *selectorName = NSStringFromSelector(
                method_getName(methods[index]));
            if (!MFObservedQQListMethodIsRelevant(selectorName)) {
                continue;
            }
            const char *types = method_getTypeEncoding(methods[index]);
            IMP implementation = method_getImplementation(methods[index]);
            const void *normalized = implementation == NULL ? NULL :
                MFObservedNormalizedIMP(implementation);
            Dl_info info = {0};
            BOOL located = normalized != NULL &&
                dladdr(normalized, &info) != 0 &&
                info.dli_fname != NULL && info.dli_fbase != NULL &&
                (uintptr_t)normalized >= (uintptr_t)info.dli_fbase;
            NSString *image = located ?
                [[NSString stringWithUTF8String:info.dli_fname]
                    lastPathComponent] : @"";
            uint64_t offset = located ?
                (uint64_t)((uintptr_t)normalized -
                    (uintptr_t)info.dli_fbase) : 0;
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-list-method role=%@ class=%@ depth=%lu selector=%@ types=%@ arguments=%u image=%@ offsetKnown=%d offset=%llu metadataOnly=1 privateInvocation=0 identityLogged=0 nicknameLogged=0 contentCaptured=0",
                  role,
                  className,
                  (unsigned long)depth,
                  selectorName,
                  types == NULL ? @"" :
                    [NSString stringWithUTF8String:types],
                  method_getNumberOfArguments(methods[index]),
                  image,
                  located,
                  (unsigned long long)offset);
            emitted += 1;
        }
        free(methods);

        unsigned int propertyCount = 0;
        objc_property_t *properties = class_copyPropertyList(
            current, &propertyCount);
        for (unsigned int index = 0;
             index < propertyCount && propertyEmitted < 32; index += 1) {
            const char *name = property_getName(properties[index]);
            NSString *propertyName = name == NULL ? @"" :
                [NSString stringWithUTF8String:name];
            if (!MFObservedQQListMethodIsRelevant(propertyName)) {
                continue;
            }
            const char *attributes = property_getAttributes(properties[index]);
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-list-property role=%@ class=%@ depth=%lu property=%@ attributes=%@ metadataOnly=1 valueRead=0 identityLogged=0 contentCaptured=0",
                  role,
                  className,
                  (unsigned long)depth,
                  propertyName,
                  attributes == NULL ? @"" :
                    [NSString stringWithUTF8String:attributes]);
            propertyEmitted += 1;
        }
        free(properties);
        if (current == UICollectionView.class || current == UIView.class) {
            break;
        }
    }
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-list-method-summary role=%@ class=%@ classChain=%@ inspectedMethods=%lu emitted=%lu propertyEmitted=%lu methodTruncated=%d propertyTruncated=%d metadataOnly=1 identityLogged=0 contentCaptured=0",
          role,
          NSStringFromClass(cls),
          classChain,
          (unsigned long)inspectedMethodCount,
          (unsigned long)emitted,
          (unsigned long)propertyEmitted,
          emitted == 64,
          propertyEmitted == 32);
}

static void MFObservedEmitDouyinModelMetadata(id object, NSString *role) {
    if (object == nil || role.length == 0) {
        return;
    }
    Class cls = object_getClass(object);
    unsigned int count = 0;
    Method *methods = class_copyMethodList(cls, &count);
    NSUInteger emitted = 0;
    for (unsigned int index = 0; index < count && emitted < 24;
         index += 1) {
        SEL selector = method_getName(methods[index]);
        NSString *selectorName = NSStringFromSelector(selector);
        if (!MFObservedDouyinModelMethodIsRelevant(selectorName)) {
            continue;
        }
        const char *types = method_getTypeEncoding(methods[index]);
        IMP implementation = method_getImplementation(methods[index]);
        const void *normalized = implementation == NULL ? NULL :
            MFObservedNormalizedIMP(implementation);
        Dl_info info = {0};
        BOOL located = normalized != NULL && dladdr(normalized, &info) != 0 &&
            info.dli_fname != NULL && info.dli_fbase != NULL &&
            (uintptr_t)normalized >= (uintptr_t)info.dli_fbase;
        NSString *image = located ?
            [[NSString stringWithUTF8String:info.dli_fname]
                lastPathComponent] : @"";
        uint64_t offset = located ?
            (uint64_t)((uintptr_t)normalized -
                (uintptr_t)info.dli_fbase) : 0;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-model-method role=%@ class=%@ selector=%@ types=%@ arguments=%u image=%@ offsetKnown=%d offset=%llu metadataOnly=1 privateInvocation=0 identityLogged=0 nicknameLogged=0 contentCaptured=0",
              role,
              NSStringFromClass(cls),
              selectorName,
              types == NULL ? @"" :
                [NSString stringWithUTF8String:types],
              method_getNumberOfArguments(methods[index]),
              image,
              located,
              (unsigned long long)offset);
        emitted += 1;
    }
    free(methods);
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-model-method-summary role=%@ class=%@ total=%u emitted=%lu truncated=%d metadataOnly=1 identityLogged=0 contentCaptured=0",
          role,
          NSStringFromClass(cls),
          count,
          (unsigned long)emitted,
          emitted == 24);
}

static BOOL MFObservedHostMatches(NSString **bundleIdentifier,
                                  NSString **platformIdentifier) {
    NSString *bundle = NSBundle.mainBundle.bundleIdentifier ?: @"";
    NSDictionary *info = NSBundle.mainBundle.infoDictionary;
    BOOL qq = [bundle isEqualToString:MFObservedQQBundle] &&
        [NSProcessInfo.processInfo.processName isEqualToString:@"QQ"] &&
        [info[@"CFBundleShortVersionString"]
            isEqualToString:MFObservedQQVersion] &&
        [info[@"CFBundleVersion"] isEqualToString:MFObservedQQBuild];
    BOOL douyin = [bundle isEqualToString:MFObservedDouyinBundle] &&
        [NSProcessInfo.processInfo.processName isEqualToString:@"Aweme"] &&
        [info[@"CFBundleShortVersionString"]
            isEqualToString:MFObservedDouyinVersion] &&
        [info[@"CFBundleVersion"] isEqualToString:MFObservedDouyinBuild];
    if (!qq && !douyin) {
        return NO;
    }
    if (bundleIdentifier != NULL) {
        *bundleIdentifier = bundle;
    }
    if (platformIdentifier != NULL) {
        *platformIdentifier = qq ? @"qq" : @"douyin";
    }
    return YES;
}

static BOOL MFObservedIdentityComponent(NSString *value,
                                        NSUInteger minimumLength) {
    return [value isKindOfClass:NSString.class] &&
        value.length >= minimumLength && value.length <= 128 &&
        [value lengthOfBytesUsingEncoding:NSUTF8StringEncoding] <= 256 &&
        [value rangeOfString:@"|"].location == NSNotFound &&
        [value rangeOfCharacterFromSet:
            NSCharacterSet.controlCharacterSet].location == NSNotFound;
}

static NSString *MFObservedStringFromValue(id value) {
    if ([value isKindOfClass:NSString.class]) {
        return value;
    }
    if ([value isKindOfClass:NSNumber.class] &&
        CFGetTypeID((__bridge CFTypeRef)value) != CFBooleanGetTypeID() &&
        !CFNumberIsFloatType((__bridge CFNumberRef)value)) {
        int64_t integer = 0;
        if (CFNumberGetValue((__bridge CFNumberRef)value,
                             kCFNumberSInt64Type,
                             &integer) && integer > 0) {
            return [NSString stringWithFormat:@"%lld", (long long)integer];
        }
    }
    return nil;
}

static id MFObservedInvokeObjectGetter(id receiver,
                                       Class owner,
                                       NSString *selectorName,
                                       NSString *image,
                                       uint64_t offset) {
    IMP implementation = NULL;
    SEL selector = NSSelectorFromString(selectorName);
    if (receiver == nil || owner == Nil ||
        ![receiver isKindOfClass:owner] || !MFObservedMethodContract(
            owner, selector, "@16@0:8", image, offset,
            &implementation)) {
        return nil;
    }
    @try {
        return ((id (*)(id, SEL))(void *)implementation)(receiver, selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static NSString *MFObservedQQIdentityFromController(id controller) {
    Class owner = NSClassFromString(MFObservedQQControllerOwner);
    id context = MFObservedInvokeObjectGetter(
        controller, owner, @"getAIOChatContext", @"QQ",
        MFObservedQQContextOffset);
    Class contextClass = NSClassFromString(MFObservedQQContextClass);
    if (context == nil || contextClass == Nil ||
        object_getClass(context) != contextClass) {
        return nil;
    }
    NSString *peerUID = MFObservedStringFromValue(
        MFObservedInvokeObjectGetter(context, contextClass, @"peerUid",
                                    @"QQ", MFObservedQQPeerUIDOffset));
    NSString *peerUIN = MFObservedStringFromValue(
        MFObservedInvokeObjectGetter(context, contextClass, @"peerUin",
                                    @"QQ", MFObservedQQPeerUINOffset));
    IMP chatTypeImplementation = NULL;
    int chatType = -1;
    if (MFObservedMethodContract(contextClass,
            NSSelectorFromString(@"chatType"), "i16@0:8", @"QQ",
            MFObservedQQChatTypeOffset, &chatTypeImplementation)) {
        @try {
            chatType = ((int (*)(id, SEL))(void *)chatTypeImplementation)(
                context, NSSelectorFromString(@"chatType"));
        } @catch (__unused NSException *exception) {
            chatType = -1;
        }
    }
    if (chatType < 0 || !MFObservedIdentityComponent(peerUID, 8) ||
        !MFObservedIdentityComponent(peerUIN, 8)) {
        return nil;
    }
    return [NSString stringWithFormat:@"qq|%d|%@|%@",
        chatType, peerUID, peerUIN];
}

static id MFObservedDynamicQQObjectGetter(id receiver,
                                          NSArray<NSString *> *selectorNames) {
    if (receiver == nil) {
        return nil;
    }
    for (NSString *selectorName in selectorNames) {
        SEL selector = NSSelectorFromString(selectorName);
        Method method = class_getInstanceMethod([receiver class], selector);
        const char *types = method == NULL ? NULL :
            method_getTypeEncoding(method);
        IMP implementation = method == NULL ? NULL :
            method_getImplementation(method);
        Dl_info info = {0};
        const void *normalized = implementation == NULL ? NULL :
            MFObservedNormalizedIMP(implementation);
        BOOL located = normalized != NULL && dladdr(normalized, &info) != 0 &&
            info.dli_fname != NULL &&
            [[[NSString stringWithUTF8String:info.dli_fname]
                lastPathComponent] isEqualToString:@"QQ"];
        if (types == NULL || strcmp(types, "@16@0:8") != 0 ||
            method_getNumberOfArguments(method) != 2 || !located) {
            continue;
        }
        @try {
            id value = ((id (*)(id, SEL))(void *)implementation)(
                receiver, selector);
            if (value != nil) {
                return value;
            }
        } @catch (__unused NSException *exception) {
        }
    }
    return nil;
}

static BOOL MFObservedDynamicQQIntegerGetter(id receiver,
                                             NSArray<NSString *> *selectorNames,
                                             int *result) {
    if (receiver == nil) {
        return NO;
    }
    for (NSString *selectorName in selectorNames) {
        SEL selector = NSSelectorFromString(selectorName);
        Method method = class_getInstanceMethod([receiver class], selector);
        const char *types = method == NULL ? NULL :
            method_getTypeEncoding(method);
        IMP implementation = method == NULL ? NULL :
            method_getImplementation(method);
        Dl_info info = {0};
        const void *normalized = implementation == NULL ? NULL :
            MFObservedNormalizedIMP(implementation);
        BOOL located = normalized != NULL && dladdr(normalized, &info) != 0 &&
            info.dli_fname != NULL &&
            [[[NSString stringWithUTF8String:info.dli_fname]
                lastPathComponent] isEqualToString:@"QQ"];
        if (types == NULL || method_getNumberOfArguments(method) != 2 ||
            !located || (strcmp(types, "i16@0:8") != 0 &&
                         strcmp(types, "I16@0:8") != 0 &&
                         strcmp(types, "q16@0:8") != 0 &&
                         strcmp(types, "Q16@0:8") != 0)) {
            continue;
        }
        @try {
            int64_t value = 0;
            if (strcmp(types, "i16@0:8") == 0) {
                value = ((int (*)(id, SEL))(void *)implementation)(
                    receiver, selector);
            } else if (strcmp(types, "I16@0:8") == 0) {
                value = ((unsigned int (*)(id, SEL))(void *)implementation)(
                    receiver, selector);
            } else if (strcmp(types, "q16@0:8") == 0) {
                value = ((int64_t (*)(id, SEL))(void *)implementation)(
                    receiver, selector);
            } else {
                uint64_t unsignedValue =
                    ((uint64_t (*)(id, SEL))(void *)implementation)(
                        receiver, selector);
                if (unsignedValue > INT_MAX) {
                    continue;
                }
                value = (int64_t)unsignedValue;
            }
            if (value >= 0 && value <= INT_MAX) {
                if (result != NULL) {
                    *result = (int)value;
                }
                return YES;
            }
        } @catch (__unused NSException *exception) {
        }
    }
    return NO;
}

static NSString *MFObservedQQIdentityFromContact(id contact) {
    NSString *peerUID = MFObservedStringFromValue(
        MFObservedDynamicQQObjectGetter(contact, @[
            @"peerUid", @"peerUID", @"uid", @"contactUid"
        ]));
    NSString *peerUIN = MFObservedStringFromValue(
        MFObservedDynamicQQObjectGetter(contact, @[
            @"peerUin", @"peerUIN", @"uin", @"contactUin"
        ]));
    int chatType = -1;
    BOOL chatTypeKnown = MFObservedDynamicQQIntegerGetter(contact, @[
        @"chatType", @"type", @"contactType"
    ], &chatType);
    if (!chatTypeKnown || !MFObservedIdentityComponent(peerUID, 8) ||
        !MFObservedIdentityComponent(peerUIN, 8)) {
        return nil;
    }
    return [NSString stringWithFormat:@"qq|%d|%@|%@",
        chatType, peerUID, peerUIN];
}

static NSDictionary<NSString *, NSString *> *
MFObservedDouyinIdentityValuesFromController(id controller) {
    Class owner = NSClassFromString(MFObservedDouyinMessageController);
    NSString *conversationID = MFObservedStringFromValue(
        MFObservedInvokeObjectGetter(controller, owner,
            @"msg_conversationID", @"AwemeCore",
            MFObservedDouyinConversationIDOffset));
    NSString *shortID = MFObservedStringFromValue(
        MFObservedInvokeObjectGetter(controller, owner,
            @"msg_conversationShortID", @"AwemeCore",
            MFObservedDouyinShortIDOffset));
    if (!MFObservedIdentityComponent(conversationID, 12) ||
        !MFObservedIdentityComponent(shortID, 12)) {
        return nil;
    }
    return @{ @"conversationID": conversationID, @"shortID": shortID };
}

static NSString *MFObservedDouyinIdentityFromController(id controller) {
    NSDictionary *values =
        MFObservedDouyinIdentityValuesFromController(controller);
    return values == nil ? nil : [NSString stringWithFormat:
        @"douyin|%@|%@", values[@"conversationID"], values[@"shortID"]];
}

static NSString *MFObservedDouyinSessionIDFromModel(id model) {
    Class modelClass = NSClassFromString(MFObservedDouyinChatModelClass);
    NSString *sessionID = MFObservedStringFromValue(
        MFObservedInvokeObjectGetter(
            model, modelClass, @"sessionId", @"AwemeCore",
            MFObservedDouyinSessionIDOffset));
    return MFObservedIdentityComponent(sessionID, 1) ? sessionID : nil;
}

static NSData *MFObservedPlaceholderAvatarData(NSString *platform) {
    CGSize size = CGSizeMake(96.0, 96.0);
    UIGraphicsBeginImageContextWithOptions(size, YES, 1.0);
    UIColor *background = [platform isEqualToString:@"qq"] ?
        [UIColor colorWithRed:0.12 green:0.55 blue:0.96 alpha:1.0] :
        [UIColor colorWithRed:0.08 green:0.08 blue:0.10 alpha:1.0];
    [background setFill];
    UIRectFill((CGRect){CGPointZero, size});
    NSString *text = [platform isEqualToString:@"qq"] ? @"Q" : @"抖";
    NSDictionary *attributes = @{
        NSFontAttributeName: [UIFont boldSystemFontOfSize:48.0],
        NSForegroundColorAttributeName: UIColor.whiteColor
    };
    CGSize textSize = [text sizeWithAttributes:attributes];
    [text drawAtPoint:CGPointMake((size.width - textSize.width) * 0.5,
                                  (size.height - textSize.height) * 0.5)
       withAttributes:attributes];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    NSData *data = image == nil ? nil : UIImagePNGRepresentation(image);
    return data.length > 0 && data.length <= MFQuickReplyAvatarByteLimit ?
        data : nil;
}

static NSData *MFObservedAvatarDataFromView(UIView *rootView,
                                            NSString *platform) {
    if (![rootView isKindOfClass:UIView.class]) {
        return MFObservedPlaceholderAvatarData(platform);
    }
    NSMutableArray<UIView *> *queue =
        [NSMutableArray arrayWithObject:rootView];
    UIImage *bestImage = nil;
    CGFloat bestScore = 0.0;
    for (NSUInteger index = 0; index < queue.count && index < 192;
         index += 1) {
        UIView *view = queue[index];
        if (view.hidden || view.alpha < 0.1 ||
            CGRectIsEmpty(view.bounds)) {
            continue;
        }
        if ([view isKindOfClass:UIImageView.class]) {
            UIImageView *imageView = (UIImageView *)view;
            UIImage *image = imageView.image;
            CGFloat width = CGRectGetWidth(view.bounds);
            CGFloat height = CGRectGetHeight(view.bounds);
            CGFloat ratio = height > 0.0 ? width / height : 0.0;
            BOOL avatarShape = width >= 24.0 && height >= 24.0 &&
                width <= 120.0 && height <= 120.0 &&
                ratio >= 0.72 && ratio <= 1.38 && image.CGImage != NULL;
            CGFloat score = avatarShape ? MIN(width, height) : 0.0;
            if (score > bestScore) {
                bestScore = score;
                bestImage = image;
            }
        }
        if (queue.count < 192) {
            [queue addObjectsFromArray:view.subviews ?: @[]];
        }
    }
    if (bestImage != nil) {
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(96.0, 96.0), YES,
                                                1.0);
        [bestImage drawInRect:CGRectMake(0.0, 0.0, 96.0, 96.0)];
        UIImage *normalized = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        NSData *data = UIImageJPEGRepresentation(normalized, 0.82);
        if (data.length > 0 && data.length <= MFQuickReplyAvatarByteLimit) {
            return data;
        }
    }
    return MFObservedPlaceholderAvatarData(platform);
}

static NSData *MFObservedSelectedQQAvatarData(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) {
            continue;
        }
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            NSMutableArray<UIView *> *queue =
                [NSMutableArray arrayWithObject:window];
            for (NSUInteger index = 0; index < queue.count && index < 256;
                 index += 1) {
                UIView *view = queue[index];
                if ([view isKindOfClass:UICollectionView.class]) {
                    UICollectionView *collection = (UICollectionView *)view;
                    NSIndexPath *selected =
                        collection.indexPathsForSelectedItems.firstObject;
                    UICollectionViewCell *cell = selected == nil ? nil :
                        [collection cellForItemAtIndexPath:selected];
                    if (cell != nil) {
                        return MFObservedAvatarDataFromView(cell, @"qq");
                    }
                }
                if (queue.count < 256) {
                    [queue addObjectsFromArray:view.subviews ?: @[]];
                }
            }
        }
    }
    return MFObservedPlaceholderAvatarData(@"qq");
}

static UITableView *MFObservedTableViewInView(UIView *rootView) {
    if (![rootView isKindOfClass:UIView.class]) {
        return nil;
    }
    NSMutableArray<UIView *> *queue =
        [NSMutableArray arrayWithObject:rootView];
    for (NSUInteger index = 0; index < queue.count && index < 192;
         index += 1) {
        UIView *view = queue[index];
        if ([view isKindOfClass:UITableView.class]) {
            return (UITableView *)view;
        }
        if (queue.count < 192) {
            [queue addObjectsFromArray:view.subviews ?: @[]];
        }
    }
    return nil;
}

static UICollectionView *MFObservedQQSessionCollectionViewInView(
    UIView *rootView
) {
    if (![rootView isKindOfClass:UIView.class]) {
        return nil;
    }
    NSMutableArray<UIView *> *queue =
        [NSMutableArray arrayWithObject:rootView];
    UICollectionView *fallback = nil;
    for (NSUInteger index = 0; index < queue.count && index < 256;
         index += 1) {
        UIView *view = queue[index];
        if ([view isKindOfClass:UICollectionView.class]) {
            UICollectionView *collection = (UICollectionView *)view;
            fallback = fallback ?: collection;
            for (UICollectionViewCell *cell in collection.visibleCells) {
                if ([NSStringFromClass(cell.class) containsString:
                        @"NTMsgList"]) {
                    return collection;
                }
            }
        }
        if (queue.count < 256) {
            [queue addObjectsFromArray:view.subviews ?: @[]];
        }
    }
    return fallback;
}

static NSArray<UIViewController *> *MFObservedContainedControllers(void) {
    NSMutableArray<UIViewController *> *queue = [NSMutableArray array];
    NSHashTable<UIViewController *> *visited = [NSHashTable
        hashTableWithOptions:NSHashTableObjectPointerPersonality];
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) {
            continue;
        }
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window.rootViewController != nil) {
                [queue addObject:window.rootViewController];
            }
        }
    }
    NSMutableArray<UIViewController *> *result = [NSMutableArray array];
    for (NSUInteger index = 0; index < queue.count && index < 96;
         index += 1) {
        UIViewController *controller = queue[index];
        if ([visited containsObject:controller]) {
            continue;
        }
        [visited addObject:controller];
        [result addObject:controller];
        if (controller.presentedViewController != nil && queue.count < 96) {
            [queue addObject:controller.presentedViewController];
        }
        if ([controller isKindOfClass:UINavigationController.class]) {
            UIViewController *visible =
                ((UINavigationController *)controller).visibleViewController;
            if (visible != nil && queue.count < 96) {
                [queue addObject:visible];
            }
        }
        if ([controller isKindOfClass:UITabBarController.class]) {
            UIViewController *selected =
                ((UITabBarController *)controller).selectedViewController;
            if (selected != nil && queue.count < 96) {
                [queue addObject:selected];
            }
        }
        for (UIViewController *child in controller.childViewControllers) {
            if (queue.count >= 96) {
                break;
            }
            [queue addObject:child];
        }
    }
    return result;
}

static BOOL MFObservedControllerContainsDescendant(
    UIViewController *root,
    UIViewController *target
) {
    if (root == nil || target == nil) {
        return NO;
    }
    NSMutableArray<UIViewController *> *queue =
        [NSMutableArray arrayWithObject:root];
    NSHashTable<UIViewController *> *visited = [NSHashTable
        hashTableWithOptions:NSHashTableObjectPointerPersonality];
    for (NSUInteger index = 0; index < queue.count && index < 64;
         index += 1) {
        UIViewController *controller = queue[index];
        if ([visited containsObject:controller]) {
            continue;
        }
        [visited addObject:controller];
        if (controller == target) {
            return YES;
        }
        for (UIViewController *child in controller.childViewControllers) {
            if (queue.count >= 64) {
                break;
            }
            [queue addObject:child];
        }
    }
    return NO;
}

@implementation MFObservedPlatformQuickReplyProbe

+ (instancetype)sharedProbe {
    static MFObservedPlatformQuickReplyProbe *probe;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        probe = [MFObservedPlatformQuickReplyProbe new];
    });
    return probe;
}

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _processGeneration = NSUUID.UUID.UUIDString;
        _sessionsByIdentity = [NSMutableDictionary dictionary];
        _sessionsByHandle = [NSMutableDictionary dictionary];
    }
    return self;
}

- (void)start {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self start]; });
        return;
    }
    NSString *bundleIdentifier = nil;
    NSString *platformIdentifier = nil;
    if (self.started || !MFObservedHostMatches(
            &bundleIdentifier, &platformIdentifier)) {
        return;
    }
    self.bundleIdentifier = bundleIdentifier;
    self.platformIdentifier = platformIdentifier;
    self.started = YES;
    __weak typeof(self) weakSelf = self;
    BOOL transportStarted = [MFPlatformQuickReplyTransport
        startClientWithProcessGeneration:self.processGeneration
        commandHandler:^(NSString *opaqueHandle,
                         MFPlatformQuickReplyClientAcknowledgement ack) {
            [weakSelf activateOpaqueHandle:opaqueHandle completion:ack];
        }];
    if (!transportStarted) {
        self.started = NO;
        return;
    }
    [self installHooksAttempt:0];
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=started platform=%@ bundle=%@ generationReady=1 exactVersion=1 identityLogged=0",
          self.platformIdentifier, self.bundleIdentifier);
}

- (void)installHooksAttempt:(NSUInteger)attempt {
    if (!self.started || attempt > 8) {
        return;
    }
    Class baseController = UIViewController.class;
    if (MFObservedOriginalViewDidAppear == NULL) {
        MSHookMessageEx(baseController, @selector(viewDidAppear:),
            (IMP)MFObservedViewDidAppearHook,
            (IMP *)&MFObservedOriginalViewDidAppear);
    }
    BOOL complete = NO;
    if ([self.platformIdentifier isEqualToString:@"qq"]) {
        Class serviceClass = NSClassFromString(MFObservedQQServiceClass);
        Class recentControllerClass = NSClassFromString(
            MFObservedQQRecentControllerClass);
        IMP jump = NULL;
        IMP list = NULL;
        IMP recentPush = NULL;
        BOOL jumpContract = MFObservedQQJumpAdmission ||
            MFObservedMethodContract(
                serviceClass,
                NSSelectorFromString(
                    @"jumpToSpecifyRecentContactWithContact:jumpType:callback:"),
                "v36@0:8@16i24@?28", @"QQ",
                MFObservedQQJumpOffset, &jump);
        BOOL listContract = MFObservedQQListAdmission ||
            MFObservedMethodContract(
                serviceClass,
                NSSelectorFromString(@"getRecentContactListWithCb:"),
                "v24@0:8@?16", @"QQ", MFObservedQQListOffset, &list);
        BOOL recentPushContract = MFObservedQQRecentPushAdmission ||
            MFObservedMethodContract(
                recentControllerClass,
                NSSelectorFromString(@"pushViewController:animated:"),
                "v28@0:8@16B24", @"QQ",
                MFObservedQQRecentPushOffset, &recentPush);
        if (jumpContract && MFObservedOriginalQQJump == NULL) {
            MSHookMessageEx(serviceClass,
                NSSelectorFromString(
                    @"jumpToSpecifyRecentContactWithContact:jumpType:callback:"),
                (IMP)MFObservedQQJumpHook,
                (IMP *)&MFObservedOriginalQQJump);
            Method installed = class_getInstanceMethod(serviceClass,
                NSSelectorFromString(
                    @"jumpToSpecifyRecentContactWithContact:jumpType:callback:"));
            MFObservedQQJumpAdmission =
                MFObservedIMPMatches((IMP)MFObservedOriginalQQJump, jump) &&
                installed != NULL && MFObservedIMPMatches(
                                     method_getImplementation(installed),
                                     (IMP)MFObservedQQJumpHook);
        }
        if (listContract && MFObservedOriginalQQList == NULL) {
            MSHookMessageEx(serviceClass,
                NSSelectorFromString(@"getRecentContactListWithCb:"),
                (IMP)MFObservedQQListHook,
                (IMP *)&MFObservedOriginalQQList);
            Method installed = class_getInstanceMethod(serviceClass,
                NSSelectorFromString(@"getRecentContactListWithCb:"));
            MFObservedQQListAdmission =
                MFObservedIMPMatches((IMP)MFObservedOriginalQQList, list) &&
                installed != NULL && MFObservedIMPMatches(
                                     method_getImplementation(installed),
                                     (IMP)MFObservedQQListHook);
        }
        if (recentPushContract &&
            MFObservedOriginalQQRecentPush == NULL) {
            MSHookMessageEx(recentControllerClass,
                NSSelectorFromString(@"pushViewController:animated:"),
                (IMP)MFObservedQQRecentPushHook,
                (IMP *)&MFObservedOriginalQQRecentPush);
            Method installed = class_getInstanceMethod(
                recentControllerClass,
                NSSelectorFromString(@"pushViewController:animated:"));
            MFObservedQQRecentPushAdmission =
                MFObservedIMPMatches(
                    (IMP)MFObservedOriginalQQRecentPush, recentPush) &&
                installed != NULL && MFObservedIMPMatches(
                    method_getImplementation(installed),
                    (IMP)MFObservedQQRecentPushHook);
        }
        complete = jumpContract && listContract && recentPushContract &&
            MFObservedQQJumpAdmission && MFObservedQQListAdmission &&
            MFObservedQQRecentPushAdmission;
    } else {
        Class listClass = NSClassFromString(MFObservedDouyinListController);
        IMP selection = NULL;
        BOOL contract = MFObservedDouyinSelectAdmission ||
            MFObservedMethodContract(
                listClass,
                NSSelectorFromString(
                    @"adapter_tableView:didSelectRowAtIndexPath:isFromAvatar:"),
                "v36@0:8@16@24B32", @"AwemeCore",
                MFObservedDouyinSelectOffset, &selection);
        if (contract && MFObservedOriginalDouyinSelect == NULL) {
            MSHookMessageEx(listClass,
                NSSelectorFromString(
                    @"adapter_tableView:didSelectRowAtIndexPath:isFromAvatar:"),
                (IMP)MFObservedDouyinSelectHook,
                (IMP *)&MFObservedOriginalDouyinSelect);
            Method installed = class_getInstanceMethod(listClass,
                NSSelectorFromString(
                    @"adapter_tableView:didSelectRowAtIndexPath:isFromAvatar:"));
            MFObservedDouyinSelectAdmission =
                MFObservedIMPMatches(
                    (IMP)MFObservedOriginalDouyinSelect, selection) &&
                installed != NULL && MFObservedIMPMatches(
                                     method_getImplementation(installed),
                                     (IMP)MFObservedDouyinSelectHook);
        }
        complete = contract && MFObservedDouyinSelectAdmission;
    }
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=hook-install platform=%@ attempt=%lu complete=%d identityLogged=0",
          self.platformIdentifier, (unsigned long)attempt, complete);
    if (!complete) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
            (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self installHooksAttempt:attempt + 1];
        });
    }
}

- (void)observeQQJumpWithService:(id)service
                         contact:(id)contact
                        jumpType:(int)jumpType {
    self.latestQQService = service;
    self.pendingQQService = service;
    self.pendingQQContact = contact;
    self.pendingQQJumpType = jumpType;
    self.pendingAvatarData = MFObservedSelectedQQAvatarData();
}

- (void)observeQQListService:(id)service {
    self.latestQQService = service;
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-list-service-hook-invoked receiverExact=%d inventoryAlreadyRequested=%d identityLogged=0 contentCaptured=0",
          object_getClass(service) == NSClassFromString(
              MFObservedQQServiceClass),
          self.qqInventoryRequested);
    if (!self.qqInventoryRequested && MFObservedQQListAdmission &&
        MFObservedOriginalQQList != NULL) {
        self.qqInventoryRequested = YES;
        __weak typeof(self) weakSelf = self;
        __weak id weakService = service;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
            (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            typeof(self) strongSelf = weakSelf;
            id strongService = weakService;
            if (strongSelf == nil || strongService == nil) {
                return;
            }
            id callback = ^(id result) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    [strongSelf observeQQRecentContactResult:result
                                                    service:strongService];
                });
            };
            @try {
                MFObservedOriginalQQList(strongService,
                    NSSelectorFromString(@"getRecentContactListWithCb:"),
                    callback);
            } @catch (__unused NSException *exception) {
                strongSelf.qqInventoryRequested = NO;
            }
        });
    }
}

- (void)observeQQRecentPushController:(UIViewController *)controller
                    destinationController:(UIViewController *)destination
                           beforeStackCount:(NSUInteger)beforeStackCount {
    if (![controller isKindOfClass:NSClassFromString(
            MFObservedQQRecentControllerClass)] ||
        ![destination isKindOfClass:UIViewController.class]) {
        return;
    }
    self.latestQQRecentController = controller;
    __weak UIViewController *weakController = controller;
    __weak UIViewController *weakDestination = destination;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIViewController *strongController = weakController;
        UIViewController *strongDestination = weakDestination;
        UINavigationController *navigation =
            strongController.navigationController ?:
            strongDestination.navigationController;
        NSUInteger afterStackCount = navigation.viewControllers.count;
        BOOL topMatches = navigation.topViewController == strongDestination;
        BOOL identityComplete =
            MFObservedQQIdentityFromController(strongDestination).length > 0;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-native-route-observed destinationClass=%@ beforeStack=%lu afterStack=%lu topMatches=%d identityComplete=%d destinationRetainedByProbe=0 navigationMutatedByProbe=0 identityLogged=0 nicknameLogged=0 contentCaptured=0",
              strongDestination == nil ? @"" :
                  NSStringFromClass(strongDestination.class),
              (unsigned long)beforeStackCount,
              (unsigned long)afterStackCount,
              topMatches,
              identityComplete);
    });
}

- (void)emitQQListTopologyForController:(UIViewController *)controller {
    if (self.qqListTopologyEmitted ||
        ![controller isKindOfClass:UIViewController.class]) {
        return;
    }
    UICollectionView *collection =
        MFObservedQQSessionCollectionViewInView(controller.viewIfLoaded);
    if (collection == nil) {
        return;
    }
    self.qqListTopologyEmitted = YES;
    id delegate = collection.delegate;
    id dataSource = collection.dataSource;
    NSMutableSet<NSString *> *cellClasses = [NSMutableSet set];
    for (UICollectionViewCell *cell in collection.visibleCells) {
        [cellClasses addObject:NSStringFromClass(cell.class)];
    }
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-list-topology collectionClass=%@ delegateClass=%@ dataSourceClass=%@ sections=%ld visibleCells=%lu visibleCellClasses=%@ metadataOnly=1 privateInvocation=0 identityLogged=0 nicknameLogged=0 contentCaptured=0",
          NSStringFromClass(collection.class),
          delegate == nil ? @"" : NSStringFromClass([delegate class]),
          dataSource == nil ? @"" : NSStringFromClass([dataSource class]),
          (long)collection.numberOfSections,
          (unsigned long)collection.visibleCells.count,
          [cellClasses.allObjects sortedArrayUsingSelector:@selector(compare:)]);
    MFObservedEmitQQListMetadata(delegate, @"delegate");
    if (dataSource != delegate) {
        MFObservedEmitQQListMetadata(dataSource, @"data-source");
    }
    if (collection.visibleCells.firstObject != nil) {
        MFObservedEmitQQListMetadata(collection.visibleCells.firstObject,
                                     @"visible-cell-first");
    }

    SEL selectionSelector = NSSelectorFromString(
        @"collectionView:didSelectItemAtIndexPath:");
    Class owner = MFObservedMethodOwner(
        object_getClass(delegate), selectionSelector);
    Method method = owner == Nil ? NULL :
        MFObservedDirectMethod(owner, selectionSelector);
    const char *types = method == NULL ? NULL :
        method_getTypeEncoding(method);
    IMP implementation = method == NULL ? NULL :
        method_getImplementation(method);
    const void *normalized = implementation == NULL ? NULL :
        MFObservedNormalizedIMP(implementation);
    Dl_info info = {0};
    BOOL located = normalized != NULL && dladdr(normalized, &info) != 0 &&
        info.dli_fname != NULL && info.dli_fbase != NULL &&
        (uintptr_t)normalized >= (uintptr_t)info.dli_fbase;
    NSString *image = located ?
        [[NSString stringWithUTF8String:info.dli_fname]
            lastPathComponent] : @"";
    uint64_t offset = located ?
        (uint64_t)((uintptr_t)normalized -
            (uintptr_t)info.dli_fbase) : 0;
    BOOL contract = delegate != nil && owner != Nil && method != NULL &&
        types != NULL && strcmp(types, "v32@0:8@16@24") == 0 &&
        method_getNumberOfArguments(method) == 4 && located &&
        [image isEqualToString:@"QQ"];
    if (contract && MFObservedOriginalQQCollectionSelect == NULL) {
        MSHookMessageEx(owner, selectionSelector,
            (IMP)MFObservedQQCollectionSelectHook,
            (IMP *)&MFObservedOriginalQQCollectionSelect);
        Method installed = class_getInstanceMethod(owner, selectionSelector);
        MFObservedQQCollectionSelectAdmission = MFObservedIMPMatches(
                (IMP)MFObservedOriginalQQCollectionSelect,
                implementation) && installed != NULL &&
            MFObservedIMPMatches(method_getImplementation(installed),
                (IMP)MFObservedQQCollectionSelectHook);
    }
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-list-selection-hook owner=%@ types=%@ image=%@ offsetKnown=%d offset=%llu contract=%d admitted=%d observerOnly=1 navigationMutated=0 identityLogged=0 contentCaptured=0",
          owner == Nil ? @"" : NSStringFromClass(owner),
          types == NULL ? @"" : [NSString stringWithUTF8String:types],
          image,
          located,
          (unsigned long long)offset,
          contract,
          MFObservedQQCollectionSelectAdmission);
}

- (void)observeQQCollectionSelection:
        (UICollectionView *)collectionView
                                  indexPath:(NSIndexPath *)indexPath {
    if (![collectionView isKindOfClass:UICollectionView.class] ||
        ![indexPath isKindOfClass:NSIndexPath.class]) {
        return;
    }
    UICollectionViewCell *cell =
        [collectionView cellForItemAtIndexPath:indexPath];
    self.pendingAvatarData = MFObservedAvatarDataFromView(cell, @"qq");
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-list-selection-observed section=%ld row=%ld cellClass=%@ avatarDataPresent=%d observerOnly=1 navigationMutated=0 identityLogged=0 avatarBytesLogged=0",
          (long)indexPath.section,
          (long)indexPath.item,
          cell == nil ? @"" : NSStringFromClass(cell.class),
          self.pendingAvatarData.length > 0);
}

- (void)observeQQRecentContactResult:(id)result service:(id)service {
    NSArray *contacts = [result isKindOfClass:NSArray.class] ? result : nil;
    if (contacts.count == 0 || contacts.count > MFObservedMaximumSessions) {
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=list-enumeration-rejected platform=qq array=%d count=%lu failClosed=1 identityLogged=0",
              contacts != nil, (unsigned long)contacts.count);
        return;
    }
    Class recentInfoClass = NSClassFromString(
        MFObservedQQRecentContactInfoClass);
    NSUInteger accepted = 0;
    for (id value in contacts) {
        id contact = value;
        if (recentInfoClass != Nil &&
            object_getClass(value) == recentInfoClass) {
            contact = MFObservedInvokeObjectGetter(
                value, recentInfoClass, @"contact", @"QQ",
                MFObservedQQRecentContactOffset);
        } else {
            id nested = MFObservedDynamicQQObjectGetter(value, @[
                @"contact", @"recentContact", @"chatContact"
            ]);
            if (nested != nil) {
                contact = nested;
            }
        }
        NSString *identity = MFObservedQQIdentityFromContact(contact);
        if (identity.length == 0) {
            continue;
        }
        MFObservedPlatformSession *session = [self
            upsertIdentity:identity
            nickname:@""
            avatarData:MFObservedPlaceholderAvatarData(@"qq")];
        session.nativeAnchor = contact;
        session.connectorAnchor = service;
        session.jumpType = 0;
        accepted += 1;
    }
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=list-enumerated platform=qq reported=%lu accepted=%lu identityLogged=0 avatarBytesLogged=0",
          (unsigned long)contacts.count, (unsigned long)accepted);
    if (accepted > 0) {
        [self publishSessions];
    }
}

- (void)observeDouyinSelectionWithController:(id)controller
                                    tableView:(UITableView *)tableView
                                    indexPath:(NSIndexPath *)indexPath {
    self.latestDouyinListController = controller;
    self.pendingDouyinIndexPath = indexPath;
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    self.pendingAvatarData = MFObservedAvatarDataFromView(
        cell, @"douyin");
    self.pendingDouyinListIdentity = nil;
    if (indexPath.section == 0) {
        Class listClass = NSClassFromString(MFObservedDouyinListController);
        NSArray *chatList = MFObservedInvokeObjectGetter(
            controller, listClass, @"chatList", @"AwemeCore",
            MFObservedDouyinChatListOffset);
        if ([chatList isKindOfClass:NSArray.class] &&
            indexPath.row >= 0 &&
            (NSUInteger)indexPath.row < chatList.count) {
            id model = chatList[(NSUInteger)indexPath.row];
            self.pendingDouyinListIdentity =
                MFObservedDouyinSessionIDFromModel(model);
            Class modelClass = NSClassFromString(
                MFObservedDouyinChatModelClass);
            id conversation = MFObservedInvokeObjectGetter(
                model, modelClass, @"conversation", @"AwemeCore",
                MFObservedDouyinConversationOffset);
            if (!self.douyinConversationDiagnosticEmitted &&
                conversation != nil) {
                self.douyinConversationDiagnosticEmitted = YES;
                NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-conversation-topology conversationClass=%@ modelExact=%d sessionIDPresent=%d metadataOnly=1 identityLogged=0 contentCaptured=0",
                      NSStringFromClass([conversation class]),
                      modelClass != Nil &&
                        object_getClass(model) == modelClass,
                      self.pendingDouyinListIdentity.length > 0);
                MFObservedEmitDouyinModelMetadata(
                    conversation, @"conversation-object");
            }
            id avatarImage = MFObservedInvokeObjectGetter(
                model, modelClass, @"avatarImage", @"AwemeCore",
                MFObservedDouyinAvatarImageOffset);
            if ([avatarImage isKindOfClass:UIImage.class]) {
                NSData *encoded = UIImageJPEGRepresentation(avatarImage, 0.82);
                if (encoded.length > 0 &&
                    encoded.length <= MFQuickReplyAvatarByteLimit) {
                    self.pendingAvatarData = encoded;
                }
            }
        }
    }
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-selection-bound rowValid=%d sessionIDPresent=%d modelAvatarPresent=%d identityLogged=0 avatarBytesLogged=0",
          indexPath.section == 0,
          self.pendingDouyinListIdentity.length > 0,
          self.pendingAvatarData.length > 0);
}

- (MFObservedPlatformSession *)upsertIdentity:(NSString *)identity
                                     nickname:(NSString *)nickname
                                   avatarData:(NSData *)avatarData {
    if (identity.length == 0 ||
        self.sessionsByIdentity.count >= MFObservedMaximumSessions) {
        return nil;
    }
    MFObservedPlatformSession *session =
        self.sessionsByIdentity[identity];
    if (session == nil) {
        session = [MFObservedPlatformSession new];
        session.identity = identity;
        session.clientRecordID = NSUUID.UUID.UUIDString;
        session.activationCount = 0;
        self.sessionsByIdentity[identity] = session;
    }
    if (nickname.length > 0 && nickname.length <= 256) {
        session.nickname = nickname;
    } else if (session.nickname == nil) {
        session.nickname = @"";
    }
    if (avatarData.length > 0 &&
        avatarData.length <= MFQuickReplyAvatarByteLimit) {
        session.avatarData = avatarData;
    } else if (session.avatarData == nil) {
        session.avatarData = MFObservedPlaceholderAvatarData(
            self.platformIdentifier);
    }
    return session;
}

- (void)observeControllerDidAppear:(UIViewController *)controller {
    if (!self.started || controller == nil) {
        return;
    }
    NSString *className = NSStringFromClass(controller.class);
    NSString *identity = nil;
    if ([self.platformIdentifier isEqualToString:@"qq"] &&
        [className isEqualToString:MFObservedQQRecentControllerClass]) {
        self.latestQQRecentController = controller;
        [self emitQQListTopologyForController:controller];
        self.selectedIdentity = nil;
        [self publishSessions];
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-list-visible sessionCount=%lu selectedCleared=1 identityLogged=0",
              (unsigned long)self.sessionsByIdentity.count);
        return;
    } else if ([self.platformIdentifier isEqualToString:@"qq"] &&
        ([className hasSuffix:@"C2CAIOChatViewController"] ||
         [className hasSuffix:@"GroupAIOChatViewController"])) {
        identity = MFObservedQQIdentityFromController(controller);
        if (identity.length > 0) {
            MFObservedPlatformSession *session = [self
                upsertIdentity:identity
                nickname:controller.title ?: @""
                avatarData:self.pendingAvatarData ?:
                    MFObservedPlaceholderAvatarData(@"qq")];
            session.nativeAnchor = self.pendingQQContact;
            session.connectorAnchor = self.pendingQQService ?:
                self.latestQQService;
            session.jumpType = self.pendingQQJumpType;
            session.activationCount += 1;
            self.pendingQQContact = nil;
            self.pendingQQService = nil;
            self.pendingAvatarData = nil;
        }
    } else if ([self.platformIdentifier isEqualToString:@"douyin"] &&
               [className isEqualToString:
                    MFObservedDouyinMessageController]) {
        NSDictionary<NSString *, NSString *> *pageValues =
            MFObservedDouyinIdentityValuesFromController(controller);
        identity = pageValues == nil ? nil : [NSString stringWithFormat:
            @"douyin|%@|%@", pageValues[@"conversationID"],
            pageValues[@"shortID"]];
        if (identity.length > 0) {
            NSString *nativeListIdentity =
                self.pendingDouyinListIdentity;
            BOOL exactConversationID = [nativeListIdentity
                isEqualToString:pageValues[@"conversationID"]];
            BOOL exactShortID = [nativeListIdentity
                isEqualToString:pageValues[@"shortID"]];
            BOOL nativeContainsShortID = nativeListIdentity.length > 0 &&
                [nativeListIdentity containsString:pageValues[@"shortID"]];
            BOOL conversationContainsNative =
                nativeListIdentity.length >= 8 &&
                [pageValues[@"conversationID"]
                    containsString:nativeListIdentity];
            BOOL nativeListIdentityValidated = exactConversationID ||
                exactShortID || nativeContainsShortID ||
                conversationContainsNative;
            MFObservedPlatformSession *session = [self
                upsertIdentity:identity
                nickname:controller.title ?: @""
                avatarData:self.pendingAvatarData ?:
                    MFObservedPlaceholderAvatarData(@"douyin")];
            session.listController = self.latestDouyinListController;
            session.listIndexPath = self.pendingDouyinIndexPath;
            session.nativeListIdentity = nativeListIdentityValidated ?
                nativeListIdentity : nil;
            session.activationCount += 1;
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-selection-identity-validated nativePresent=%d nativeLength=%lu conversationLength=%lu shortLength=%lu exactConversationID=%d exactShortID=%d nativeContainsShortID=%d conversationContainsNative=%d accepted=%d identityLogged=0",
                  nativeListIdentity.length > 0,
                  (unsigned long)nativeListIdentity.length,
                  (unsigned long)[pageValues[@"conversationID"] length],
                  (unsigned long)[pageValues[@"shortID"] length],
                  exactConversationID,
                  exactShortID,
                  nativeContainsShortID,
                  conversationContainsNative,
                  nativeListIdentityValidated);
            self.pendingDouyinIndexPath = nil;
            self.pendingDouyinListIdentity = nil;
            self.pendingAvatarData = nil;
        }
    } else if ([self.platformIdentifier isEqualToString:@"douyin"] &&
               [className isEqualToString:
                    MFObservedDouyinListController]) {
        self.latestDouyinListController = controller;
        [self enumerateDouyinListController:controller];
        self.selectedIdentity = nil;
        [self publishSessions];
        return;
    }
    if (identity.length > 0) {
        self.selectedIdentity = identity;
        [self publishSessions];
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=conversation-observed platform=%@ sessionCount=%lu selected=1 nativeAnchor=%d connectorAnchor=%d identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
              self.platformIdentifier,
              (unsigned long)self.sessionsByIdentity.count,
              self.sessionsByIdentity[identity].nativeAnchor != nil ||
                self.sessionsByIdentity[identity].listIndexPath != nil,
              self.sessionsByIdentity[identity].connectorAnchor != nil ||
                self.sessionsByIdentity[identity].listController != nil);
    }
}

- (void)enumerateDouyinListController:(UIViewController *)controller {
    Class owner = NSClassFromString(MFObservedDouyinListController);
    id chatList = MFObservedInvokeObjectGetter(
        controller, owner, @"chatList", @"AwemeCore",
        MFObservedDouyinChatListOffset);
    if (![chatList isKindOfClass:NSArray.class] ||
        [(NSArray *)chatList count] == 0 ||
        [(NSArray *)chatList count] > MFObservedMaximumSessions) {
        return;
    }
    UITableView *tableView = MFObservedTableViewInView(controller.viewIfLoaded);
    NSUInteger accepted = 0;
    for (NSUInteger index = 0; index < [(NSArray *)chatList count];
         index += 1) {
        id model = chatList[index];
        NSDictionary *values = [self douyinIdentityValuesFromModel:model];
        if (values == nil) {
            continue;
        }
        NSString *identity = [NSString stringWithFormat:@"douyin|%@|%@",
            values[@"conversationID"], values[@"shortID"]];
        NSIndexPath *indexPath = [NSIndexPath indexPathForRow:(NSInteger)index
                                                   inSection:0];
        UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
        MFObservedPlatformSession *session = [self
            upsertIdentity:identity
            nickname:@""
            avatarData:MFObservedAvatarDataFromView(cell, @"douyin")];
        session.nativeAnchor = model;
        session.listController = controller;
        session.listIndexPath = indexPath;
        accepted += 1;
    }
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=list-enumerated platform=douyin reported=%lu accepted=%lu identityLogged=0 avatarBytesLogged=0",
          (unsigned long)[(NSArray *)chatList count],
          (unsigned long)accepted);
    if (accepted == 0 && !self.douyinModelDiagnosticEmitted) {
        self.douyinModelDiagnosticEmitted = YES;
        [self emitDouyinListModelDiagnosticForController:controller
                                                chatList:chatList];
    }
}

- (void)emitDouyinListModelDiagnosticForController:
        (UIViewController *)controller
                                           chatList:(NSArray *)chatList {
    id firstChatModel = chatList.firstObject;
    Class listOwner = NSClassFromString(MFObservedDouyinListController);
    id viewModel = MFObservedInvokeObjectGetter(
        controller, listOwner, @"viewModel", @"AwemeCore",
        MFObservedDouyinViewModelOffset);
    Class viewModelClass = NSClassFromString(
        MFObservedDouyinListViewModelClass);
    id cellViewModels = MFObservedInvokeObjectGetter(
        viewModel, viewModelClass, @"cellViewModels", @"AwemeCore",
        MFObservedDouyinCellViewModelsOffset);
    NSArray *cellArray = [cellViewModels isKindOfClass:NSArray.class] ?
        cellViewModels : nil;
    NSUInteger chatIdentityCandidates = 0;
    NSUInteger cellIdentityCandidates = 0;
    for (id model in chatList) {
        if ([self douyinIdentityValuesFromModel:model] != nil) {
            chatIdentityCandidates += 1;
        }
    }
    for (id model in cellArray ?: @[]) {
        if ([self douyinIdentityValuesFromModel:model] != nil) {
            cellIdentityCandidates += 1;
        }
    }
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-model-topology chatListCount=%lu chatFirstClass=%@ chatIdentityCandidates=%lu viewModelContract=%d viewModelClass=%@ cellViewModelsArray=%d cellViewModelsCount=%lu cellFirstClass=%@ cellIdentityCandidates=%lu metadataOnly=1 identityLogged=0 nicknameLogged=0 contentCaptured=0",
          (unsigned long)chatList.count,
          firstChatModel == nil ? @"" :
            NSStringFromClass([firstChatModel class]),
          (unsigned long)chatIdentityCandidates,
          viewModel != nil && viewModelClass != Nil &&
            object_getClass(viewModel) == viewModelClass,
          viewModel == nil ? @"" : NSStringFromClass([viewModel class]),
          cellArray != nil,
          (unsigned long)cellArray.count,
          cellArray.firstObject == nil ? @"" :
            NSStringFromClass([cellArray.firstObject class]),
          (unsigned long)cellIdentityCandidates);
    MFObservedEmitDouyinModelMetadata(firstChatModel, @"chat-list-first");
    if (cellArray.firstObject != firstChatModel) {
        MFObservedEmitDouyinModelMetadata(cellArray.firstObject,
                                          @"cell-view-model-first");
    }
}

- (NSDictionary<NSString *, NSString *> *)douyinIdentityValuesFromModel:
        (id)model {
    if (model == nil) {
        return nil;
    }
    NSArray<NSString *> *conversationSelectors = @[
        @"conversationID", @"conversationId", @"conversation_id",
        @"conversationIdString"
    ];
    NSArray<NSString *> *shortSelectors = @[
        @"conversationShortID", @"conversationShortId", @"shortID",
        @"shortId"
    ];
    NSString *(^read)(id, NSArray<NSString *> *) =
        ^NSString *(id receiver, NSArray<NSString *> *selectors) {
        for (NSString *selectorName in selectors) {
            Method method = class_getInstanceMethod(
                [receiver class], NSSelectorFromString(selectorName));
            const char *types = method == NULL ? NULL :
                method_getTypeEncoding(method);
            if (types == NULL || strcmp(types, "@16@0:8") != 0 ||
                method_getNumberOfArguments(method) != 2) {
                continue;
            }
            id value = nil;
            @try {
                value = ((id (*)(id, SEL))(void *)
                    method_getImplementation(method))(
                        receiver, NSSelectorFromString(selectorName));
            } @catch (__unused NSException *exception) {
                value = nil;
            }
            NSString *string = MFObservedStringFromValue(value);
            if (MFObservedIdentityComponent(string, 12)) {
                return string;
            }
        }
        return nil;
    };
    NSString *conversationID = read(model, conversationSelectors);
    NSString *shortID = read(model, shortSelectors);
    if (conversationID.length > 0 && shortID.length > 0) {
        return @{ @"conversationID": conversationID, @"shortID": shortID };
    }
    for (NSString *childSelector in @[
            @"conversation", @"conversationInfo", @"conversationModel",
            @"chat", @"chatModel"
        ]) {
        Method method = class_getInstanceMethod(
            [model class], NSSelectorFromString(childSelector));
        const char *types = method == NULL ? NULL :
            method_getTypeEncoding(method);
        if (types == NULL || strcmp(types, "@16@0:8") != 0 ||
            method_getNumberOfArguments(method) != 2) {
            continue;
        }
        id child = nil;
        @try {
            child = ((id (*)(id, SEL))(void *)method_getImplementation(method))(
                model, NSSelectorFromString(childSelector));
        } @catch (__unused NSException *exception) {
            child = nil;
        }
        if (child == nil || child == model) {
            continue;
        }
        conversationID = read(child, conversationSelectors);
        shortID = read(child, shortSelectors);
        if (conversationID.length > 0 && shortID.length > 0) {
            return @{
                @"conversationID": conversationID,
                @"shortID": shortID
            };
        }
    }
    return nil;
}

- (void)publishSessions {
    if (self.publishInFlight) {
        self.publishPending = YES;
        return;
    }
    if (self.sessionsByIdentity.count == 0) {
        return;
    }
    NSArray<MFObservedPlatformSession *> *sessions =
        [self.sessionsByIdentity.allValues
            sortedArrayUsingComparator:^NSComparisonResult(
                MFObservedPlatformSession *left,
                MFObservedPlatformSession *right) {
            if (left.activationCount > right.activationCount) {
                return NSOrderedAscending;
            }
            if (left.activationCount < right.activationCount) {
                return NSOrderedDescending;
            }
            return [left.clientRecordID compare:right.clientRecordID];
        }];
    NSMutableArray *records = [NSMutableArray array];
    for (MFObservedPlatformSession *session in sessions) {
        if (session.avatarData.length == 0) {
            continue;
        }
        [records addObject:@{
            @"clientRecordID": session.clientRecordID,
            @"identity": session.identity,
            @"nickname": session.nickname ?: @"",
            @"avatarData": session.avatarData,
            @"activationCount": @(session.activationCount),
            @"selected": @([session.identity
                isEqualToString:self.selectedIdentity]),
            @"hasUnread": @NO
        }];
    }
    if (records.count == 0) {
        return;
    }
    self.publishInFlight = YES;
    __weak typeof(self) weakSelf = self;
    BOOL accepted = [MFPlatformQuickReplyTransport
        publishClientRecords:records
        completion:^(NSArray<NSDictionary<NSString *, id> *> *mappings) {
            typeof(self) strongSelf = weakSelf;
            if (strongSelf == nil) {
                return;
            }
            BOOL complete = mappings.count == records.count;
            NSMutableDictionary *byRecordID = [NSMutableDictionary dictionary];
            for (NSDictionary *mapping in mappings) {
                NSString *recordID = mapping[@"clientRecordID"];
                if (recordID.length > 0) {
                    byRecordID[recordID] = mapping;
                }
            }
            if (complete) {
                [strongSelf.sessionsByHandle removeAllObjects];
                for (MFObservedPlatformSession *session in
                        strongSelf.sessionsByIdentity.allValues) {
                    NSString *handle =
                        byRecordID[session.clientRecordID][@"opaqueHandle"];
                    if (handle.length != 36) {
                        complete = NO;
                        break;
                    }
                    session.opaqueHandle = handle;
                    strongSelf.sessionsByHandle[handle] = session;
                }
            }
            strongSelf.publishInFlight = NO;
            BOOL republish = strongSelf.publishPending;
            strongSelf.publishPending = NO;
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=publish-completed platform=%@ records=%lu mappings=%lu complete=%d identityLogged=0 avatarBytesLogged=0",
                  strongSelf.platformIdentifier,
                  (unsigned long)records.count,
                  (unsigned long)mappings.count,
                  complete);
            if (republish) {
                [strongSelf publishSessions];
            }
        }];
    if (!accepted) {
        self.publishInFlight = NO;
    }
}

- (BOOL)douyinResolveCurrentIndexForSession:
        (MFObservedPlatformSession *)session
                                  tableView:(UITableView *)tableView
                                  indexPath:(NSIndexPath **)indexPathOut {
    UIViewController *controller = session.listController ?:
        self.latestDouyinListController;
    Class owner = NSClassFromString(MFObservedDouyinListController);
    id list = MFObservedInvokeObjectGetter(
        controller, owner, @"chatList", @"AwemeCore",
        MFObservedDouyinChatListOffset);
    if (![list isKindOfClass:NSArray.class] ||
        [(NSArray *)list count] > MFObservedMaximumSessions) {
        return NO;
    }
    NSUInteger foundIndex = NSNotFound;
    BOOL usesNativeListIdentity = session.nativeListIdentity.length > 0;
    for (NSUInteger index = 0; index < [(NSArray *)list count]; index += 1) {
        BOOL matched = NO;
        if (usesNativeListIdentity) {
            NSString *candidateSessionID =
                MFObservedDouyinSessionIDFromModel(list[index]);
            matched = [candidateSessionID
                isEqualToString:session.nativeListIdentity];
        } else {
            NSDictionary *values =
                [self douyinIdentityValuesFromModel:list[index]];
            NSString *identity = values == nil ? nil :
                [NSString stringWithFormat:@"douyin|%@|%@",
                    values[@"conversationID"], values[@"shortID"]];
            matched = [identity isEqualToString:session.identity];
        }
        if (matched) {
            if (foundIndex != NSNotFound) {
                return NO;
            }
            foundIndex = index;
            session.nativeAnchor = list[index];
        }
    }
    if (foundIndex == NSNotFound || tableView.numberOfSections != 1 ||
        foundIndex >= (NSUInteger)[tableView numberOfRowsInSection:0]) {
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-row-resolved nativeListIdentity=%d listCount=%lu found=0 tableSections=%ld identityLogged=0",
              usesNativeListIdentity,
              (unsigned long)[(NSArray *)list count],
              (long)tableView.numberOfSections);
        return NO;
    }
    if (indexPathOut != NULL) {
        *indexPathOut = [NSIndexPath indexPathForRow:(NSInteger)foundIndex
                                           inSection:0];
    }
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-row-resolved nativeListIdentity=%d listCount=%lu found=1 tableSections=1 identityLogged=0",
          usesNativeListIdentity,
          (unsigned long)[(NSArray *)list count]);
    return YES;
}

- (void)activateOpaqueHandle:(NSString *)opaqueHandle
                  completion:(MFPlatformQuickReplyClientAcknowledgement)ack {
    MFObservedPlatformSession *session =
        self.sessionsByHandle[opaqueHandle];
    if (session == nil || ack == nil) {
        if (ack != nil) {
            ack(NO, @"unknown-session");
        }
        return;
    }
    if ([self.platformIdentifier isEqualToString:@"qq"]) {
        id service = session.connectorAnchor ?: self.latestQQService;
        id contact = session.nativeAnchor;
        if (service == nil || contact == nil ||
            MFObservedOriginalQQJump == NULL ||
            !MFObservedQQJumpAdmission) {
            ack(NO, @"not-ready");
            return;
        }
        id connectorCallback = ^(__unused id result) {
        };
        @try {
            MFObservedOriginalQQJump(service,
                NSSelectorFromString(
                    @"jumpToSpecifyRecentContactWithContact:jumpType:callback:"),
                contact, session.jumpType, connectorCallback);
        } @catch (__unused NSException *exception) {
            ack(NO, @"native-failed");
            return;
        }
    } else {
        UIViewController *latestListController =
            self.latestDouyinListController;
        UIViewController *storedListController = session.listController;
        UINavigationController *navigation =
            latestListController.navigationController ?:
            storedListController.navigationController;
        NSArray<UIViewController *> *stack = navigation.viewControllers;
        UIViewController *root = stack.firstObject;
        Class rootClass = NSClassFromString(
            MFObservedDouyinRootController);
        Class chatClass = NSClassFromString(
            MFObservedDouyinChatController);
        BOOL rootExact = navigation != nil && rootClass != Nil &&
            object_getClass(root) == rootClass;
        UIViewController *listController = nil;
        if (rootExact && MFObservedControllerContainsDescendant(
                root, latestListController)) {
            listController = latestListController;
        } else if (rootExact && MFObservedControllerContainsDescendant(
                root, storedListController)) {
            listController = storedListController;
        }
        BOOL stackAtRoot = rootExact && stack.count == 1 &&
            navigation.topViewController == root;
        BOOL stackAtChat = rootExact && stack.count == 2 &&
            chatClass != Nil &&
            [navigation.topViewController isKindOfClass:chatClass];
        BOOL connectorReady = MFObservedOriginalDouyinSelect != NULL &&
            MFObservedDouyinSelectAdmission;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-activation-preflight navigationPresent=%d rootExact=%d stackCount=%lu stackAtRoot=%d stackAtChat=%d listContained=%d connectorReady=%d identityLogged=0",
              navigation != nil,
              rootExact,
              (unsigned long)stack.count,
              stackAtRoot,
              stackAtChat,
              listController != nil,
              connectorReady);
        if (navigation == nil || !rootExact || listController == nil ||
            (!stackAtRoot && !stackAtChat) || !connectorReady) {
            ack(NO, @"not-ready");
            return;
        }
        if (stackAtChat) {
            UIViewController *previousTop = navigation.topViewController;
            __block NSArray<UIViewController *> *popped = nil;
            [UIView performWithoutAnimation:^{
                popped = [navigation popToRootViewControllerAnimated:NO];
                [navigation.view layoutIfNeeded];
            }];
            stack = navigation.viewControllers;
            BOOL resetAccepted = stack.count == 1 &&
                stack.firstObject == root &&
                navigation.topViewController == root &&
                [popped containsObject:previousTop] &&
                MFObservedControllerContainsDescendant(root, listController);
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-root-reset attempted=1 poppedCount=%lu accepted=%d identityLogged=0",
                  (unsigned long)popped.count,
                  resetAccepted);
            if (!resetAccepted) {
                ack(NO, @"native-failed");
                return;
            }
        }
        UITableView *tableView = MFObservedTableViewInView(
            listController.viewIfLoaded);
        UIWindow *listWindow = listController.viewIfLoaded.window;
        BOOL listSurfaceReady = listWindow != nil && tableView != nil &&
            tableView.window == listWindow &&
            listWindow.windowScene != nil;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-list-surface-ready ready=%d tablePresent=%d sameWindow=%d identityLogged=0",
              listSurfaceReady,
              tableView != nil,
              tableView != nil && tableView.window == listWindow);
        NSIndexPath *indexPath = nil;
        if (!listSurfaceReady || ![self douyinResolveCurrentIndexForSession:
                session tableView:tableView indexPath:&indexPath]) {
            ack(NO, @"not-ready");
            return;
        }
        @try {
            MFObservedOriginalDouyinSelect(listController,
                NSSelectorFromString(
                    @"adapter_tableView:didSelectRowAtIndexPath:isFromAvatar:"),
                tableView, indexPath, NO);
        } @catch (__unused NSException *exception) {
            ack(NO, @"native-failed");
            return;
        }
    }
    NSString *expectedIdentity = session.identity;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(0.75 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        NSString *settledIdentity = nil;
        for (UIViewController *controller in
                MFObservedContainedControllers()) {
            NSString *candidate =
                [self.platformIdentifier isEqualToString:@"qq"] ?
                    MFObservedQQIdentityFromController(controller) :
                    MFObservedDouyinIdentityFromController(controller);
            if (candidate.length > 0) {
                settledIdentity = candidate;
                break;
            }
        }
        BOOL success = [settledIdentity isEqualToString:expectedIdentity];
        if (success) {
            session.activationCount += 1;
            self.selectedIdentity = expectedIdentity;
            [self publishSessions];
        }
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=activation-settled platform=%@ targetPresent=1 settledIdentityPresent=%d matched=%d identityLogged=0",
              self.platformIdentifier, settledIdentity.length > 0, success);
        ack(success, success ? @"completed" : @"settle-failed");
    });
}

@end

static void MFObservedViewDidAppearHook(UIViewController *controller,
                                        SEL selector,
                                        BOOL animated) {
    if (MFObservedOriginalViewDidAppear != NULL) {
        MFObservedOriginalViewDidAppear(controller, selector, animated);
    }
    [[MFObservedPlatformQuickReplyProbe sharedProbe]
        observeControllerDidAppear:controller];
}

static void MFObservedQQJumpHook(id service,
                                 SEL selector,
                                 id contact,
                                 int jumpType,
                                 id callback) {
    if (MFObservedQQJumpAdmission) {
        [[MFObservedPlatformQuickReplyProbe sharedProbe]
            observeQQJumpWithService:service contact:contact jumpType:jumpType];
    }
    if (MFObservedOriginalQQJump != NULL) {
        MFObservedOriginalQQJump(service, selector, contact, jumpType,
                                 callback);
    }
}

static void MFObservedQQListHook(id service, SEL selector, id callback) {
    if (MFObservedQQListAdmission) {
        [[MFObservedPlatformQuickReplyProbe sharedProbe]
            observeQQListService:service];
    }
    if (MFObservedOriginalQQList != NULL) {
        MFObservedOriginalQQList(service, selector, callback);
    }
}

static void MFObservedQQRecentPushHook(id controller,
                                       SEL selector,
                                       id destinationController,
                                       BOOL animated) {
    NSUInteger beforeStackCount = 0;
    if ([controller isKindOfClass:UIViewController.class]) {
        beforeStackCount = ((UIViewController *)controller)
            .navigationController.viewControllers.count;
    }
    if (MFObservedOriginalQQRecentPush != NULL) {
        MFObservedOriginalQQRecentPush(controller, selector,
                                       destinationController, animated);
    }
    if (MFObservedQQRecentPushAdmission &&
        [controller isKindOfClass:UIViewController.class] &&
        [destinationController isKindOfClass:UIViewController.class]) {
        [[MFObservedPlatformQuickReplyProbe sharedProbe]
            observeQQRecentPushController:controller
            destinationController:destinationController
            beforeStackCount:beforeStackCount];
    }
}

static void MFObservedQQCollectionSelectHook(id delegate,
                                              SEL selector,
                                              id collectionView,
                                              id indexPath) {
    if (MFObservedQQCollectionSelectAdmission &&
        [collectionView isKindOfClass:UICollectionView.class] &&
        [indexPath isKindOfClass:NSIndexPath.class]) {
        [[MFObservedPlatformQuickReplyProbe sharedProbe]
            observeQQCollectionSelection:collectionView
            indexPath:indexPath];
    }
    if (MFObservedOriginalQQCollectionSelect != NULL) {
        MFObservedOriginalQQCollectionSelect(delegate, selector,
                                              collectionView, indexPath);
    }
}

static void MFObservedDouyinSelectHook(id controller,
                                       SEL selector,
                                       id tableView,
                                       id indexPath,
                                       BOOL fromAvatar) {
    if (MFObservedDouyinSelectAdmission &&
        [tableView isKindOfClass:UITableView.class] &&
        [indexPath isKindOfClass:NSIndexPath.class]) {
        [[MFObservedPlatformQuickReplyProbe sharedProbe]
            observeDouyinSelectionWithController:controller
            tableView:tableView
            indexPath:indexPath];
    }
    if (MFObservedOriginalDouyinSelect != NULL) {
        MFObservedOriginalDouyinSelect(controller, selector, tableView,
                                       indexPath, fromAvatar);
    }
}
