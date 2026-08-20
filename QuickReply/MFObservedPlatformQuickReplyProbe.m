#import "MFObservedPlatformQuickReplyProbe.h"

#import "MFPlatformQuickReplyTransport.h"
#import "MFQuickReplyLimits.h"

#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <string.h>
#include <limits.h>
#include <math.h>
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

static NSString * const MFObservedQQRecentControllerClass =
    @"QQRecentController";
static uint64_t const MFObservedQQListPartOffset = 2114740;
static NSString * const MFObservedQQListPartClass =
    @"NTMsgList.NTMsgListViewPartDeprecated";
static uint64_t const MFObservedQQListPartViewOffset = 149963280;
static uint64_t const MFObservedQQSessionRawDataOffset = 149965068;
static uint64_t const MFObservedQQSessionIndexMapOffset = 149965516;
static uint64_t const MFObservedQQSessionRawDataMapOffset = 149965284;
static uint64_t const MFObservedQQCommonViewModelOffset = 149962284;
static NSString * const MFObservedQQCurrentContactClass =
    @"OCRecentContactInfo";
static uint64_t const MFObservedQQCurrentIDOffset = 103705188;
static uint64_t const MFObservedQQCurrentContactIDOffset = 103705208;
static uint64_t const MFObservedQQCurrentSortFieldOffset = 103705224;
static uint64_t const MFObservedQQCurrentDiffIdentifierOffset = 144557636;
static uint64_t const MFObservedQQCurrentChatTypeOffset = 103705240;
static uint64_t const MFObservedQQCurrentSessionTypeOffset = 103705684;
static uint64_t const MFObservedQQCurrentPeerUIDOffset = 103705292;
static uint64_t const MFObservedQQCurrentPeerUINOffset = 103705312;
static uint64_t const MFObservedQQCurrentPeerNameOffset = 103705468;
static uint64_t const MFObservedQQCurrentAvatarURLOffset = 103705528;
static uint64_t const MFObservedQQCurrentAvatarPathOffset = 103705548;
static NSString * const MFObservedQQControllerOwner =
    @"NTAIOChat.NTAIOChatViewController";
static uint64_t const MFObservedQQContextOffset = 134031840;
static NSString * const MFObservedQQContextClass =
    @"AIOChatParameter.AIOChatContext";
static uint64_t const MFObservedQQChatTypeOffset = 40668300;
static uint64_t const MFObservedQQPeerUIDOffset = 40668380;
static uint64_t const MFObservedQQPeerUINOffset = 40668464;
static NSString * const MFObservedQQKernelWrapperClass =
    @"_TtC26KernelServiceWrapperModule20KernelServiceWrapper";
static uint64_t const MFObservedQQCurrentWrapperSessionOffset = 122818208;
static NSString * const MFObservedQQWrapperSessionClass =
    @"OCIQQNTWrapperSession";
static uint64_t const MFObservedQQAvatarServiceOffset = 102945424;
static NSString * const MFObservedQQAvatarServiceClass =
    @"OCIKernelAvatarService";
static uint64_t const MFObservedQQAvatarPathOffset = 101702284;
static uint64_t const MFObservedQQGroupAvatarPathOffset = 101702736;
static uint64_t const MFObservedQQConfGroupAvatarPathOffset = 101702856;
static uint64_t const MFObservedQQAvatarPathByUINOffset = 101703944;
static NSString * const MFObservedDouyinListController =
    @"AWEIMChatListViewController";
static uint64_t const MFObservedDouyinSelectOffset = 524069020;
static uint64_t const MFObservedDouyinChatListOffset = 524087788;
static NSString * const MFObservedDouyinChatModelClass =
    @"AWEIMChatModel";
static uint64_t const MFObservedDouyinSessionIDOffset = 524127672;
static uint64_t const MFObservedDouyinAvatarImageOffset = 524115272;
static uint64_t const MFObservedDouyinIsFromIMSDKOffset = 524098428;
static uint64_t const MFObservedDouyinDSAvatarImageOffset = 524138148;
static uint64_t const MFObservedDouyinModelTypeOffset = 524127680;
static uint64_t const MFObservedDouyinServiceTypeOffset = 524127688;
static uint64_t const MFObservedDouyinAvatarForKVOOffset = 524127736;
static uint64_t const MFObservedDouyinPlaceholderKeyOffset = 524089572;
static uint64_t const MFObservedDouyinConversationOffset = 524127640;
static NSString * const MFObservedDouyinConversationClass =
    @"TIMXOConversation";
static uint64_t const MFObservedDouyinConversationIdentifierOffset = 613281684;
static uint64_t const MFObservedDouyinConversationShortIDOffset = 613281840;
static uint64_t const MFObservedDouyinConversationTypeOffset = 613281712;
static uint64_t const MFObservedDouyinConversationSortOrderOffset =
    613282440;
static uint64_t const MFObservedDouyinConversationNameOffset = 613282820;
static uint64_t const MFObservedDouyinConversationIconOffset = 613282876;
static NSString * const MFObservedDouyinCoreFactoryClass =
    @"IESIMCoreServiceFactory";
static uint64_t const MFObservedDouyinCoreFactorySharedOffset = 317802452;
static uint64_t const MFObservedDouyinGlobalChatManagerOffset = 518151516;
static NSString * const MFObservedDouyinGlobalChatManagerClass =
    @"IESIMChatDataManager";
static uint64_t const MFObservedDouyinGlobalChatDictionaryOffset = 518066020;
static NSString * const MFObservedDouyinHighLevelTransferClass =
    @"AWEIMTransferUtility";
static uint64_t const MFObservedDouyinHighLevelTransferOffset = 522714060;
static uint64_t const MFObservedDouyinAvatarURLModelOffset = 524127744;
static NSString * const MFObservedDouyinAvatarCacheManagerClass =
    @"AWEIMAvatarCacheManager";
static uint64_t const MFObservedDouyinAvatarCacheSharedOffset = 521444092;
static uint64_t const MFObservedDouyinAvatarCacheOffset = 521444840;
static NSString * const MFObservedBDImageCacheClass = @"BDImageCache";
static uint64_t const MFObservedBDImageForKeyOffset = 101128800;
static uint64_t const MFObservedDouyinImageMemoryCacheOffset = 524088360;
static NSString * const MFObservedAWEURLModelClass = @"AWEURLModel";
static uint64_t const MFObservedAWEURLModelURLListOffset = 310246684;
static NSString * const MFObservedDouyinRootController =
    @"AWEIMMessageTabRootViewController";
static NSString * const MFObservedDouyinChatController =
    @"AWEIMMessageBaseViewController";
static NSString * const MFObservedDouyinMessageController =
    @"AWEIMMessageListViewController";
static uint64_t const MFObservedDouyinConversationIDOffset = 513169468;
static uint64_t const MFObservedDouyinShortIDOffset = 513169540;
static NSUInteger const MFObservedMaximumSessions = 512;
static NSUInteger const MFObservedMaximumAvatarDownloadBytes = 1024 * 1024;
static NSUInteger const MFObservedMaximumAvatarURLCandidates = 4;
static NSUInteger const MFObservedMaximumConcurrentAvatarLoads = 2;
static NSUInteger const MFObservedDouyinBootstrapMaximumAttempts = 6;
static NSTimeInterval const MFObservedActivationDeadlineSeconds = 2.0;
static NSTimeInterval const MFObservedAvatarRepublishDebounce = 0.75;
static NSTimeInterval const MFObservedAvatarRepublishMaximumLatency = 2.0;

typedef void (*MFObservedViewDidAppearIMP)(id, SEL, BOOL);
typedef void (*MFObservedQQCollectionSelectIMP)(id, SEL, id, id);
typedef void (*MFObservedDouyinSelectIMP)(id, SEL, id, id, BOOL);

static MFObservedViewDidAppearIMP MFObservedOriginalViewDidAppear;
static MFObservedQQCollectionSelectIMP MFObservedOriginalQQCollectionSelect;
static MFObservedDouyinSelectIMP MFObservedOriginalDouyinSelect;
static BOOL MFObservedQQCollectionSelectAdmission;
static BOOL MFObservedDouyinSelectAdmission;

static void MFObservedViewDidAppearHook(UIViewController *controller,
                                        SEL selector,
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
@property (nonatomic, assign) BOOL avatarIsPlaceholder;
@property (nonatomic, assign) uint64_t activationCount;
@property (nonatomic, copy, nullable) NSString *opaqueHandle;
@property (nonatomic, weak, nullable) id nativeAnchor;
@property (nonatomic, weak, nullable) id connectorAnchor;
@property (nonatomic, weak, nullable) id listController;
@property (nonatomic, strong, nullable) NSIndexPath *listIndexPath;
@property (nonatomic, copy, nullable) NSString *nativeListIdentity;
@property (nonatomic, assign) NSUInteger nativeOrder;
@property (nonatomic, assign) BOOL nativeOrderKnown;
@property (nonatomic, assign) uint64_t conversationType;
@property (nonatomic, copy) NSArray<NSString *> *avatarURLStrings;
@property (nonatomic, assign) NSUInteger avatarURLAttempt;
@property (nonatomic, assign) BOOL avatarURLsExhausted;
@property (nonatomic, assign) BOOL avatarCacheReal;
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
@property (nonatomic, strong) NSURLSession *avatarSession;
@property (nonatomic, strong)
    NSMutableDictionary<NSString *, NSURLSessionDataTask *> *avatarTasks;
@property (nonatomic, strong)
    NSMutableArray<MFObservedPlatformSession *> *avatarLoadQueue;
@property (nonatomic, strong) NSMutableSet<NSString *> *queuedAvatarIdentities;
@property (nonatomic, assign) NSUInteger activeAvatarLoadCount;
@property (nonatomic, assign) uint64_t avatarLoadGeneration;
@property (nonatomic, assign) BOOL avatarRepublishScheduled;
@property (nonatomic, assign) uint64_t avatarRepublishBatchSequence;
@property (nonatomic, assign) uint64_t avatarRepublishDirtySequence;
@property (nonatomic, strong, nullable) NSDate *avatarRepublishBatchStartedAt;
@property (nonatomic, copy) NSArray<NSDictionary<NSString *, id> *>
    *lastCompletedPublicationRecords;
@property (nonatomic, weak, nullable) UIViewController
    *latestQQRecentController;
@property (nonatomic, weak, nullable) id pendingQQContact;
@property (nonatomic, weak, nullable) id latestQQListPart;
@property (nonatomic, weak, nullable) UICollectionView *latestQQCollection;
@property (nonatomic, assign) BOOL qqListTopologyEmitted;
@property (nonatomic, assign) BOOL qqNativeDiagnosticEmitted;
@property (nonatomic, strong) NSMutableSet<NSString *>
    *qqObservedControllerClasses;
@property (nonatomic, copy, nullable) NSData *pendingAvatarData;
@property (nonatomic, weak, nullable) id latestDouyinListController;
@property (nonatomic, strong, nullable) NSIndexPath *pendingDouyinIndexPath;
@property (nonatomic, copy, nullable) NSString *pendingDouyinListIdentity;
@property (nonatomic, assign) BOOL douyinGlobalBootstrapComplete;
@property (nonatomic, assign) BOOL douyinGlobalBootstrapScheduled;
@property (nonatomic, assign) NSUInteger
    douyinNativeDiagnosticLastReportedCount;
@property (nonatomic, copy, nullable) NSString *pendingActivationIdentity;
@property (nonatomic, copy, nullable)
    MFPlatformQuickReplyClientAcknowledgement pendingActivationAck;
@property (nonatomic, assign) uint64_t pendingActivationSequence;

- (void)emitQQListTopologyForController:(UIViewController *)controller;
- (void)emitQQNativeDiagnosticForPart:(id)part contacts:(NSArray *)contacts;
- (void)emitQQControllerDiagnostic:(UIViewController *)controller;
- (void)emitDouyinNativeDiagnosticForController:
            (UIViewController *)controller
                                         chatList:(NSArray *)chatList;
- (void)observeQQCollectionSelection:
            (UICollectionView *)collectionView
                                  indexPath:(NSIndexPath *)indexPath;
- (nullable NSDictionary<NSString *, id> *)
    douyinIdentityValuesFromModel:(id)model;
- (nullable NSDictionary<NSString *, id> *)
    douyinIdentityValuesFromConversation:(id)conversation
                        expectedSessionID:(nullable NSString *)sessionID;
- (void)scheduleDouyinGlobalBootstrapAttempt:(NSUInteger)attempt;
- (BOOL)refreshDouyinGlobalInventory;
- (BOOL)refreshQQInventoryFromController:(UIViewController *)controller;
- (void)refreshQQInventoryFromController:(UIViewController *)controller
                                 attempt:(NSUInteger)attempt;
- (BOOL)qqListContextFromController:(UIViewController *)controller
                               part:(id _Nullable * _Nullable)partOut
                           contacts:(NSArray * _Nullable * _Nullable)contactsOut
                           indexMap:(NSDictionary * _Nullable * _Nullable)indexMapOut
                         collection:(UICollectionView * _Nullable * _Nullable)collectionOut;
- (nullable NSIndexPath *)qqIndexPathForContact:(id)contact
                                       contacts:(NSArray *)contacts
                                       indexMap:(NSDictionary *)indexMap
                                     collection:(UICollectionView *)collection
                                   mapValueKind:(NSUInteger * _Nullable)mapValueKindOut;
- (MFObservedPlatformSession *)upsertIdentity:(NSString *)identity
                                      nickname:(NSString *)nickname
                                    avatarData:(nullable NSData *)avatarData
                                    realAvatar:(BOOL)realAvatar;
- (void)scheduleAvatarLoadForSession:(MFObservedPlatformSession *)session
                          URLStrings:(nullable NSArray<NSString *> *)URLStrings;
- (void)startAvatarLoadForSession:(MFObservedPlatformSession *)session
                           attempt:(NSUInteger)attempt;
- (void)enqueueAvatarLoadForSession:(MFObservedPlatformSession *)session;
- (void)drainAvatarLoadQueue;
- (void)cancelAvatarLoadsForBackground:(NSNotification *)notification;
- (void)scheduleAvatarRepublish;
- (void)beginPendingActivationForSession:(MFObservedPlatformSession *)session
                              completion:(MFPlatformQuickReplyClientAcknowledgement)ack;
- (void)completePendingActivationWithIdentity:(nullable NSString *)identity;
- (void)finishPendingActivationSuccess:(BOOL)success
                                 reason:(NSString *)reason
                               sequence:(uint64_t)sequence;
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

static NSString *MFObservedNormalizedNickname(id value) {
    if (![value isKindOfClass:NSString.class]) {
        return @"";
    }
    NSString *nickname = value;
    if (nickname.length > 256 ||
        [nickname lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > 1024 ||
        [nickname rangeOfCharacterFromSet:
            NSCharacterSet.controlCharacterSet].location != NSNotFound) {
        return @"";
    }
    return [nickname copy];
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

static id MFObservedInvokeClassObjectGetter(Class ownerClass,
                                            NSString *selectorName,
                                            NSString *image,
                                            uint64_t offset) {
    Class metaClass = object_getClass(ownerClass);
    IMP implementation = NULL;
    SEL selector = NSSelectorFromString(selectorName);
    if (ownerClass == Nil || metaClass == Nil || !MFObservedMethodContract(
            metaClass, selector, "@16@0:8", image, offset,
            &implementation)) {
        return nil;
    }
    @try {
        return ((id (*)(id, SEL))(void *)implementation)(ownerClass,
                                                         selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static BOOL MFObservedInvokeSignedIntegerGetter(id receiver,
                                                Class owner,
                                                NSString *selectorName,
                                                const char *types,
                                                NSString *image,
                                                uint64_t offset,
                                                int64_t *valueOut) {
    IMP implementation = NULL;
    SEL selector = NSSelectorFromString(selectorName);
    if (receiver == nil || owner == Nil || types == NULL ||
        ![receiver isKindOfClass:owner] || !MFObservedMethodContract(
            owner, selector, types, image, offset, &implementation)) {
        return NO;
    }
    @try {
        int64_t value = 0;
        if (strcmp(types, "i16@0:8") == 0) {
            value = ((int (*)(id, SEL))(void *)implementation)(
                receiver, selector);
        } else if (strcmp(types, "q16@0:8") == 0) {
            value = ((int64_t (*)(id, SEL))(void *)implementation)(
                receiver, selector);
        } else {
            return NO;
        }
        if (valueOut != NULL) {
            *valueOut = value;
        }
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

static BOOL MFObservedInvokeUnsignedIntegerGetter(id receiver,
                                                  Class owner,
                                                  NSString *selectorName,
                                                  NSString *image,
                                                  uint64_t offset,
                                                  uint64_t *valueOut) {
    IMP implementation = NULL;
    SEL selector = NSSelectorFromString(selectorName);
    if (receiver == nil || owner == Nil || ![receiver isKindOfClass:owner] ||
        !MFObservedMethodContract(owner, selector, "Q16@0:8", image,
                                  offset, &implementation)) {
        return NO;
    }
    @try {
        uint64_t value = ((uint64_t (*)(id, SEL))(void *)implementation)(
            receiver, selector);
        if (valueOut != NULL) {
            *valueOut = value;
        }
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

static BOOL MFObservedInvokeUnsignedIntegerGetterWithTypes(
    id receiver,
    Class owner,
    NSString *selectorName,
    const char *types,
    NSString *image,
    uint64_t offset,
    uint64_t *valueOut
) {
    IMP implementation = NULL;
    SEL selector = NSSelectorFromString(selectorName);
    if (receiver == nil || owner == Nil || types == NULL ||
        ![receiver isKindOfClass:owner] || !MFObservedMethodContract(
            owner, selector, types, image, offset, &implementation)) {
        return NO;
    }
    @try {
        uint64_t value = 0;
        if (strcmp(types, "I16@0:8") == 0) {
            value = ((unsigned int (*)(id, SEL))(void *)implementation)(
                receiver, selector);
        } else if (strcmp(types, "Q16@0:8") == 0) {
            value = ((uint64_t (*)(id, SEL))(void *)implementation)(
                receiver, selector);
        } else {
            return NO;
        }
        if (valueOut != NULL) {
            *valueOut = value;
        }
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

static BOOL MFObservedInvokeBoolGetter(id receiver,
                                       Class owner,
                                       NSString *selectorName,
                                       NSString *image,
                                       uint64_t offset,
                                       BOOL *valueOut) {
    IMP implementation = NULL;
    SEL selector = NSSelectorFromString(selectorName);
    if (receiver == nil || owner == Nil || ![receiver isKindOfClass:owner] ||
        !MFObservedMethodContract(owner, selector, "B16@0:8", image,
                                  offset, &implementation)) {
        return NO;
    }
    @try {
        BOOL value = ((BOOL (*)(id, SEL))(void *)implementation)(
            receiver, selector);
        if (valueOut != NULL) {
            *valueOut = value;
        }
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

static id MFObservedInvokeObjectGetterWithObject(id receiver,
                                                 Class owner,
                                                 NSString *selectorName,
                                                 NSString *image,
                                                 uint64_t offset,
                                                 id argument) {
    IMP implementation = NULL;
    SEL selector = NSSelectorFromString(selectorName);
    if (receiver == nil || owner == Nil || argument == nil ||
        ![receiver isKindOfClass:owner] || !MFObservedMethodContract(
            owner, selector, "@24@0:8@16", image, offset,
            &implementation)) {
        return nil;
    }
    @try {
        return ((id (*)(id, SEL, id))(void *)implementation)(
            receiver, selector, argument);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static id MFObservedInvokeObjectGetterWithObjectAndInteger(
    id receiver,
    Class owner,
    NSString *selectorName,
    NSString *image,
    uint64_t offset,
    id objectArgument,
    int64_t integerArgument
) {
    IMP implementation = NULL;
    SEL selector = NSSelectorFromString(selectorName);
    if (receiver == nil || owner == Nil || objectArgument == nil ||
        ![receiver isKindOfClass:owner] || !MFObservedMethodContract(
            owner, selector, "@32@0:8@16q24", image, offset,
            &implementation)) {
        return nil;
    }
    @try {
        return ((id (*)(id, SEL, id, int64_t))(void *)implementation)(
            receiver, selector, objectArgument, integerArgument);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static id MFObservedInvokeObjectGetterWithUnsignedAndInteger(
    id receiver,
    Class owner,
    NSString *selectorName,
    NSString *image,
    uint64_t offset,
    uint64_t unsignedArgument,
    int64_t integerArgument
) {
    IMP implementation = NULL;
    SEL selector = NSSelectorFromString(selectorName);
    if (receiver == nil || owner == Nil ||
        ![receiver isKindOfClass:owner] || !MFObservedMethodContract(
            owner, selector, "@32@0:8Q16q24", image, offset,
            &implementation)) {
        return nil;
    }
    @try {
        return ((id (*)(id, SEL, uint64_t, int64_t))(void *)implementation)(
            receiver, selector, unsignedArgument, integerArgument);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static id MFObservedInvokeObjectGetterWithUnsigned(
    id receiver,
    Class owner,
    NSString *selectorName,
    NSString *image,
    uint64_t offset,
    uint64_t unsignedArgument
) {
    IMP implementation = NULL;
    SEL selector = NSSelectorFromString(selectorName);
    if (receiver == nil || owner == Nil ||
        ![receiver isKindOfClass:owner] || !MFObservedMethodContract(
            owner, selector, "@24@0:8Q16", image, offset,
            &implementation)) {
        return nil;
    }
    @try {
        return ((id (*)(id, SEL, uint64_t))(void *)implementation)(
            receiver, selector, unsignedArgument);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static NSString *MFObservedBoundedNumericHistogram(
    NSDictionary<NSNumber *, NSNumber *> *histogram
) {
    if (histogram.count == 0) {
        return @"";
    }
    NSArray<NSNumber *> *keys = [histogram.allKeys
        sortedArrayUsingSelector:@selector(compare:)];
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    for (NSNumber *key in keys) {
        if (parts.count == 24) {
            break;
        }
        [parts addObject:[NSString stringWithFormat:@"%@:%@", key,
            histogram[key]]];
    }
    return [parts componentsJoinedByString:@","];
}

static NSString *MFObservedBoundedClassHistogram(NSArray *values) {
    if (![values isKindOfClass:NSArray.class] || values.count == 0) {
        return @"";
    }
    NSMutableDictionary<NSString *, NSNumber *> *counts =
        [NSMutableDictionary dictionary];
    for (id value in values) {
        NSString *className = value == nil ? @"nil" :
            NSStringFromClass([value class]);
        if (counts[className] == nil && counts.count >= 24) {
            continue;
        }
        counts[className] = @([counts[className] unsignedIntegerValue] + 1);
    }
    NSArray<NSString *> *keys = [counts.allKeys
        sortedArrayUsingSelector:@selector(compare:)];
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    for (NSString *key in keys) {
        [parts addObject:[NSString stringWithFormat:@"%@:%@", key,
            counts[key]]];
    }
    return [parts componentsJoinedByString:@","];
}

static void MFObservedRecordNumericHistogram(
    NSMutableDictionary<NSNumber *, NSNumber *> *histogram,
    int64_t value
) {
    NSNumber *key = @(value);
    if (histogram[key] == nil && histogram.count >= 24) {
        return;
    }
    histogram[key] = @([histogram[key] unsignedIntegerValue] + 1);
}

static BOOL MFObservedNonemptyAbsolutePath(id value) {
    return [value isKindOfClass:NSString.class] && [value length] > 0 &&
        [value length] <= 4096 && [value hasPrefix:@"/"];
}

static BOOL MFObservedClassMatchesExpectedBase(id object,
                                               Class expectedBase,
                                               NSUInteger maximumDepth,
                                               NSUInteger *depthOut) {
    if (object == nil || expectedBase == Nil ||
        ![object isKindOfClass:expectedBase]) {
        return NO;
    }
    Class current = object_getClass(object);
    for (NSUInteger depth = 0;
         current != Nil && depth <= maximumDepth;
         depth += 1, current = class_getSuperclass(current)) {
        if (current == expectedBase) {
            if (depthOut != NULL) {
                *depthOut = depth;
            }
            return YES;
        }
    }
    return NO;
}

static NSString *MFObservedHTTPSURLString(id value) {
    if (![value isKindOfClass:NSString.class] || [value length] == 0 ||
        [value length] > 2048) {
        return nil;
    }
    NSURLComponents *components = [NSURLComponents
        componentsWithString:value];
    if (![[components.scheme lowercaseString] isEqualToString:@"https"] ||
        components.host.length == 0 || components.user.length > 0 ||
        components.password.length > 0) {
        return nil;
    }
    return [value copy];
}

static NSData *MFObservedNormalizedAvatarData(UIImage *image) {
    if (![image isKindOfClass:UIImage.class] || image.CGImage == NULL) {
        return nil;
    }
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(96.0, 96.0), YES,
                                            1.0);
    [image drawInRect:CGRectMake(0.0, 0.0, 96.0, 96.0)];
    UIImage *normalized = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    NSData *data = UIImageJPEGRepresentation(normalized, 0.78);
    return data.length > 0 && data.length <= MFQuickReplyAvatarByteLimit ?
        data : nil;
}

static UIViewController *MFObservedCurrentVisibleController(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] ||
            scene.activationState != UISceneActivationStateForegroundActive) {
            continue;
        }
        UIWindow *candidateWindow = nil;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (!window.hidden && window.alpha > 0.01 &&
                window.windowLevel == UIWindowLevelNormal &&
                (candidateWindow == nil || window.isKeyWindow)) {
                candidateWindow = window;
            }
        }
        UIViewController *controller = candidateWindow.rootViewController;
        for (NSUInteger depth = 0; controller != nil && depth < 16;
             depth += 1) {
            UIViewController *next = controller.presentedViewController;
            if (next == nil &&
                [controller isKindOfClass:UINavigationController.class]) {
                next = ((UINavigationController *)controller)
                    .visibleViewController;
            }
            if (next == nil &&
                [controller isKindOfClass:UITabBarController.class]) {
                next = ((UITabBarController *)controller)
                    .selectedViewController;
            }
            if (next == nil || next == controller) {
                return controller;
            }
            controller = next;
        }
    }
    return nil;
}

static NSData *MFObservedAvatarDataFromLocalPath(NSString *path) {
    if (![path isKindOfClass:NSString.class] || path.length == 0 ||
        path.length > 4096 || ![path hasPrefix:@"/"]) {
        return nil;
    }
    UIImage *image = [UIImage imageWithContentsOfFile:path];
    if (image == nil) {
        return nil;
    }
    return MFObservedNormalizedAvatarData(image);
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

static NSString *MFObservedQQIdentityFromCurrentContact(id contact) {
    Class owner = NSClassFromString(MFObservedQQCurrentContactClass);
    NSString *peerUID = MFObservedStringFromValue(
        MFObservedInvokeObjectGetter(contact, owner, @"peerUid", @"QQ",
                                    MFObservedQQCurrentPeerUIDOffset));
    int64_t peerUIN = 0;
    int64_t chatType = -1;
    BOOL peerUINKnown = MFObservedInvokeSignedIntegerGetter(
        contact, owner, @"peerUin", "q16@0:8", @"QQ",
        MFObservedQQCurrentPeerUINOffset, &peerUIN);
    BOOL chatTypeKnown = MFObservedInvokeSignedIntegerGetter(
        contact, owner, @"chatType", "i16@0:8", @"QQ",
        MFObservedQQCurrentChatTypeOffset, &chatType);
    if (!chatTypeKnown || !peerUINKnown || chatType < 0 ||
        chatType > INT_MAX || peerUIN <= 0 ||
        !MFObservedIdentityComponent(peerUID, 8)) {
        return nil;
    }
    NSString *peerUINString = [NSString stringWithFormat:@"%lld",
        (long long)peerUIN];
    if (!MFObservedIdentityComponent(peerUINString, 8)) {
        return nil;
    }
    return [NSString stringWithFormat:@"qq|%d|%@|%@",
        (int)chatType, peerUID, peerUINString];
}

static NSString *MFObservedQQNicknameFromCurrentContact(id contact) {
    Class owner = NSClassFromString(MFObservedQQCurrentContactClass);
    id value = MFObservedInvokeObjectGetter(
        contact, owner, @"peerName", @"QQ",
        MFObservedQQCurrentPeerNameOffset);
    return MFObservedNormalizedNickname(value);
}

static NSData *MFObservedQQAvatarFromCurrentContact(id contact) {
    Class owner = NSClassFromString(MFObservedQQCurrentContactClass);
    id value = MFObservedInvokeObjectGetter(
        contact, owner, @"avatarPath", @"QQ",
        MFObservedQQCurrentAvatarPathOffset);
    return MFObservedAvatarDataFromLocalPath(value);
}

static NSString *MFObservedQQAvatarURLFromCurrentContact(id contact) {
    Class owner = NSClassFromString(MFObservedQQCurrentContactClass);
    id value = MFObservedInvokeObjectGetter(
        contact, owner, @"avatarUrl", @"QQ",
        MFObservedQQCurrentAvatarURLOffset);
    return MFObservedHTTPSURLString(value);
}

static id MFObservedQQDiffIdentifierFromCurrentContact(id contact) {
    Class owner = NSClassFromString(MFObservedQQCurrentContactClass);
    id value = MFObservedInvokeObjectGetter(
        contact, owner, @"diffIdentifier", @"QQ",
        MFObservedQQCurrentDiffIdentifierOffset);
    return [value conformsToProtocol:@protocol(NSCopying)] ? value : nil;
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

static NSData *MFObservedDouyinAvatarDataFromModel(id model) {
    Class owner = NSClassFromString(MFObservedDouyinChatModelClass);
    id image = MFObservedInvokeObjectGetter(
        model, owner, @"avatarImage", @"AwemeCore",
        MFObservedDouyinAvatarImageOffset);
    if (![image isKindOfClass:UIImage.class]) {
        return nil;
    }
    return MFObservedNormalizedAvatarData(image);
}

static NSArray<NSString *> *MFObservedDouyinAvatarURLsFromValue(id value) {
    Class URLModelClass = NSClassFromString(MFObservedAWEURLModelClass);
    NSString *direct = MFObservedHTTPSURLString(value);
    if (direct.length > 0) {
        return @[direct];
    }
    id URLModel = [value isKindOfClass:URLModelClass] ? value : nil;
    id URLList = MFObservedInvokeObjectGetter(
        URLModel, URLModelClass, @"URLList", @"AwemeCore",
        MFObservedAWEURLModelURLListOffset);
    if (![URLList isKindOfClass:NSArray.class] ||
        [(NSArray *)URLList count] > 16) {
        return nil;
    }
    NSMutableArray<NSString *> *URLs = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (id value in (NSArray *)URLList) {
        NSString *URLString = MFObservedHTTPSURLString(value);
        if (URLString.length > 0 && ![seen containsObject:URLString]) {
            [seen addObject:URLString];
            [URLs addObject:URLString];
        }
    }
    return URLs.count > 0 ? [URLs copy] : nil;
}

static NSArray<NSString *> *MFObservedDouyinAvatarURLsFromModel(id model) {
    Class modelClass = NSClassFromString(MFObservedDouyinChatModelClass);
    id URLModel = MFObservedInvokeObjectGetter(
        model, modelClass, @"avatarURLModel", @"AwemeCore",
        MFObservedDouyinAvatarURLModelOffset);
    return MFObservedDouyinAvatarURLsFromValue(URLModel);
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
    (void)platform;
    if (![rootView isKindOfClass:UIView.class]) {
        return nil;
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
    return MFObservedNormalizedAvatarData(bestImage);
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
        _avatarTasks = [NSMutableDictionary dictionary];
        _avatarLoadQueue = [NSMutableArray array];
        _queuedAvatarIdentities = [NSMutableSet set];
        _qqObservedControllerClasses = [NSMutableSet set];
        _lastCompletedPublicationRecords = @[];
        NSURLSessionConfiguration *configuration =
            [NSURLSessionConfiguration defaultSessionConfiguration];
        configuration.requestCachePolicy =
            NSURLRequestReturnCacheDataElseLoad;
        configuration.timeoutIntervalForRequest = 10.0;
        configuration.timeoutIntervalForResource = 15.0;
        configuration.HTTPMaximumConnectionsPerHost =
            MFObservedMaximumConcurrentAvatarLoads;
        _avatarSession = [NSURLSession
            sessionWithConfiguration:configuration];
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
    [NSNotificationCenter.defaultCenter
        addObserver:self
           selector:@selector(cancelAvatarLoadsForBackground:)
               name:UIApplicationDidEnterBackgroundNotification
             object:nil];
    [self installHooksAttempt:0];
    if ([self.platformIdentifier isEqualToString:@"douyin"]) {
        [self scheduleDouyinGlobalBootstrapAttempt:0];
    }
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
        Class recentControllerClass = NSClassFromString(
            MFObservedQQRecentControllerClass);
        IMP listPartGetter = NULL;
        complete = MFObservedMethodContract(
            recentControllerClass,
            NSSelectorFromString(@"msgListViewPart"),
            "@16@0:8", @"QQ", MFObservedQQListPartOffset,
            &listPartGetter);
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

- (void)emitQQControllerDiagnostic:(UIViewController *)controller {
    if (controller == nil || self.qqObservedControllerClasses.count >= 24) {
        return;
    }
    NSString *className = NSStringFromClass(controller.class);
    NSRange relevant = [className rangeOfString:
        @"AIO|Chat|Recent|Session|Msg"
        options:NSRegularExpressionSearch | NSCaseInsensitiveSearch];
    if (relevant.location == NSNotFound ||
        [self.qqObservedControllerClasses containsObject:className]) {
        return;
    }
    [self.qqObservedControllerClasses addObject:className];
    NSMutableArray<NSString *> *superclasses = [NSMutableArray array];
    for (Class cls = class_getSuperclass(controller.class);
         cls != Nil && superclasses.count < 5;
         cls = class_getSuperclass(cls)) {
        [superclasses addObject:NSStringFromClass(cls)];
    }
    NSLog(@"[MeiFlow] platform-quick-reply-diagnostic event=qq-controller-class class=%@ superclasses=%@ uniqueCount=%lu observerOnly=1 navigationMutated=0 identityLogged=0 nicknameLogged=0 contentCaptured=0",
          className,
          [superclasses componentsJoinedByString:@","],
          (unsigned long)self.qqObservedControllerClasses.count);
}

- (void)emitQQNativeDiagnosticForPart:(id)part contacts:(NSArray *)contacts {
    if (self.qqNativeDiagnosticEmitted || part == nil ||
        ![contacts isKindOfClass:NSArray.class] || contacts.count == 0 ||
        contacts.count > MFObservedMaximumSessions) {
        return;
    }
    self.qqNativeDiagnosticEmitted = YES;
    Class partClass = NSClassFromString(MFObservedQQListPartClass);
    Class contactClass = NSClassFromString(MFObservedQQCurrentContactClass);
    id rawMap = MFObservedInvokeObjectGetter(
        part, partClass, @"sessionRawDataMap", @"QQ",
        MFObservedQQSessionRawDataMapOffset);
    id commonViewModel = MFObservedInvokeObjectGetter(
        part, partClass, @"commonViewModel", @"QQ",
        MFObservedQQCommonViewModelOffset);
    NSArray *rawMapValues = nil;
    @try {
        if ([rawMap isKindOfClass:NSDictionary.class]) {
            rawMapValues = [(NSDictionary *)rawMap allValues];
        } else if ([rawMap isKindOfClass:NSArray.class]) {
            rawMapValues = rawMap;
        }
    } @catch (__unused NSException *exception) {
        rawMapValues = nil;
    }

    Class wrapperClass = NSClassFromString(MFObservedQQKernelWrapperClass);
    id wrapperSession = MFObservedInvokeClassObjectGetter(
        wrapperClass, @"currentActiveWrapperSession", @"QQ",
        MFObservedQQCurrentWrapperSessionOffset);
    Class wrapperSessionClass = NSClassFromString(
        MFObservedQQWrapperSessionClass);
    id avatarService = MFObservedInvokeObjectGetter(
        wrapperSession, wrapperSessionClass, @"getAvatarService", @"QQ",
        MFObservedQQAvatarServiceOffset);
    Class avatarServiceClass = NSClassFromString(
        MFObservedQQAvatarServiceClass);
    BOOL avatarServiceReady = avatarService != nil &&
        [avatarService isKindOfClass:avatarServiceClass];

    NSUInteger contactKindCount = 0;
    NSUInteger IDPresentCount = 0;
    NSUInteger contactIDKnownCount = 0;
    NSUInteger contactIDNonzeroCount = 0;
    NSUInteger sortFieldKnownCount = 0;
    NSUInteger sortFieldNonzeroCount = 0;
    NSUInteger sessionTypeKnownCount = 0;
    NSUInteger chatTypeKnownCount = 0;
    NSUInteger peerUIDPresentCount = 0;
    NSUInteger peerUINKnownCount = 0;
    NSUInteger peerUINPositiveCount = 0;
    NSUInteger productionIdentityCount = 0;
    NSUInteger avatarPathObjectHitCount = 0;
    NSUInteger avatarPathObjectReadableCount = 0;
    NSUInteger avatarPathGroupHitCount = 0;
    NSUInteger avatarPathGroupReadableCount = 0;
    NSUInteger avatarPathConfHitCount = 0;
    NSUInteger avatarPathConfReadableCount = 0;
    NSUInteger avatarPathUINHitCount = 0;
    NSUInteger avatarPathUINReadableCount = 0;
    NSMutableDictionary<NSNumber *, NSNumber *> *sessionTypeHistogram =
        [NSMutableDictionary dictionary];
    NSMutableDictionary<NSNumber *, NSNumber *> *chatTypeHistogram =
        [NSMutableDictionary dictionary];
    NSMutableDictionary<NSNumber *, NSNumber *> *invalidSessionTypeHistogram =
        [NSMutableDictionary dictionary];
    NSMutableDictionary<NSNumber *, NSNumber *> *invalidChatTypeHistogram =
        [NSMutableDictionary dictionary];
    NSMutableArray<NSString *> *invalidIdentityRows =
        [NSMutableArray array];
    NSFileManager *fileManager = NSFileManager.defaultManager;
    for (NSUInteger contactIndex = 0; contactIndex < contacts.count;
         contactIndex += 1) {
        id contact = contacts[contactIndex];
        if (![contact isKindOfClass:contactClass]) {
            continue;
        }
        contactKindCount += 1;
        id identifier = MFObservedInvokeObjectGetter(
            contact, contactClass, @"id", @"QQ",
            MFObservedQQCurrentIDOffset);
        IDPresentCount += MFObservedStringFromValue(identifier).length > 0;
        uint64_t contactID = 0;
        BOOL contactIDKnown = MFObservedInvokeUnsignedIntegerGetterWithTypes(
            contact, contactClass, @"contactId", "Q16@0:8", @"QQ",
            MFObservedQQCurrentContactIDOffset, &contactID);
        contactIDKnownCount += contactIDKnown;
        contactIDNonzeroCount += contactIDKnown && contactID > 0;
        uint64_t sortField = 0;
        BOOL sortFieldKnown = MFObservedInvokeUnsignedIntegerGetterWithTypes(
            contact, contactClass, @"sortField", "Q16@0:8", @"QQ",
            MFObservedQQCurrentSortFieldOffset, &sortField);
        sortFieldKnownCount += sortFieldKnown;
        sortFieldNonzeroCount += sortFieldKnown && sortField > 0;
        uint64_t sessionType = 0;
        BOOL sessionTypeKnown =
            MFObservedInvokeUnsignedIntegerGetterWithTypes(
                contact, contactClass, @"sessionType", "I16@0:8", @"QQ",
                MFObservedQQCurrentSessionTypeOffset, &sessionType);
        sessionTypeKnownCount += sessionTypeKnown;
        if (sessionTypeKnown) {
            MFObservedRecordNumericHistogram(sessionTypeHistogram,
                                              (int64_t)sessionType);
        }
        int64_t chatType = -1;
        BOOL chatTypeKnown = MFObservedInvokeSignedIntegerGetter(
            contact, contactClass, @"chatType", "i16@0:8", @"QQ",
            MFObservedQQCurrentChatTypeOffset, &chatType);
        chatTypeKnownCount += chatTypeKnown;
        if (chatTypeKnown) {
            MFObservedRecordNumericHistogram(chatTypeHistogram, chatType);
        }
        id peerUID = MFObservedInvokeObjectGetter(
            contact, contactClass, @"peerUid", @"QQ",
            MFObservedQQCurrentPeerUIDOffset);
        BOOL peerUIDPresent = MFObservedStringFromValue(peerUID).length > 0;
        peerUIDPresentCount += peerUIDPresent;
        int64_t peerUIN = 0;
        BOOL peerUINKnown = MFObservedInvokeSignedIntegerGetter(
            contact, contactClass, @"peerUin", "q16@0:8", @"QQ",
            MFObservedQQCurrentPeerUINOffset, &peerUIN);
        peerUINKnownCount += peerUINKnown;
        peerUINPositiveCount += peerUINKnown && peerUIN > 0;
        BOOL productionIdentityValid =
            MFObservedQQIdentityFromCurrentContact(contact).length > 0;
        productionIdentityCount += productionIdentityValid;
        if (!productionIdentityValid) {
            if (invalidIdentityRows.count < 24) {
                [invalidIdentityRows addObject:
                    [NSString stringWithFormat:@"%lu",
                        (unsigned long)contactIndex]];
            }
            if (sessionTypeKnown) {
                MFObservedRecordNumericHistogram(
                    invalidSessionTypeHistogram, (int64_t)sessionType);
            }
            if (chatTypeKnown) {
                MFObservedRecordNumericHistogram(
                    invalidChatTypeHistogram, chatType);
            }
        }
        if (!avatarServiceReady) {
            continue;
        }
        id objectPath = peerUIDPresent ?
            MFObservedInvokeObjectGetterWithObjectAndInteger(
                avatarService, avatarServiceClass, @"getAvatarPath:size:",
                @"QQ", MFObservedQQAvatarPathOffset, peerUID, 100) : nil;
        BOOL objectPathHit = MFObservedNonemptyAbsolutePath(objectPath);
        avatarPathObjectHitCount += objectPathHit;
        avatarPathObjectReadableCount += objectPathHit &&
            [fileManager isReadableFileAtPath:objectPath];
        uint64_t unsignedUIN = peerUIN > 0 ? (uint64_t)peerUIN : 0;
        id groupPath = unsignedUIN > 0 ?
            MFObservedInvokeObjectGetterWithUnsignedAndInteger(
                avatarService, avatarServiceClass,
                @"getGroupAvatarPath:size:", @"QQ",
                MFObservedQQGroupAvatarPathOffset, unsignedUIN, 100) : nil;
        BOOL groupPathHit = MFObservedNonemptyAbsolutePath(groupPath);
        avatarPathGroupHitCount += groupPathHit;
        avatarPathGroupReadableCount += groupPathHit &&
            [fileManager isReadableFileAtPath:groupPath];
        id confPath = unsignedUIN > 0 ?
            MFObservedInvokeObjectGetterWithUnsigned(
                avatarService, avatarServiceClass,
                @"getConfGroupAvatarPath:", @"QQ",
                MFObservedQQConfGroupAvatarPathOffset, unsignedUIN) : nil;
        BOOL confPathHit = MFObservedNonemptyAbsolutePath(confPath);
        avatarPathConfHitCount += confPathHit;
        avatarPathConfReadableCount += confPathHit &&
            [fileManager isReadableFileAtPath:confPath];
        id UINPath = unsignedUIN > 0 ?
            MFObservedInvokeObjectGetterWithUnsignedAndInteger(
                avatarService, avatarServiceClass,
                @"getAvatarPathByUin:size:", @"QQ",
                MFObservedQQAvatarPathByUINOffset, unsignedUIN, 100) : nil;
        BOOL UINPathHit = MFObservedNonemptyAbsolutePath(UINPath);
        avatarPathUINHitCount += UINPathHit;
        avatarPathUINReadableCount += UINPathHit &&
            [fileManager isReadableFileAtPath:UINPath];
    }
    NSUInteger rawMapCount = 0;
    if ([rawMap isKindOfClass:NSDictionary.class] ||
        [rawMap isKindOfClass:NSArray.class]) {
        rawMapCount = [rawMap count];
    }
    NSLog(@"[MeiFlow] platform-quick-reply-diagnostic event=qq-native-session-shape rawCount=%lu contactKind=%lu productionIdentity=%lu invalidIdentityRows=%@ idPresent=%lu contactIDKnown=%lu contactIDNonzero=%lu sortFieldKnown=%lu sortFieldNonzero=%lu sessionTypeKnown=%lu sessionTypeHistogram=%@ invalidSessionTypeHistogram=%@ chatTypeKnown=%lu chatTypeHistogram=%@ invalidChatTypeHistogram=%@ peerUIDPresent=%lu peerUINKnown=%lu peerUINPositive=%lu rawMapClass=%@ rawMapCount=%lu rawMapValueClasses=%@ commonViewModelClass=%@ observerOnly=1 identityLogged=0 nicknameLogged=0 contentCaptured=0",
          (unsigned long)contacts.count,
          (unsigned long)contactKindCount,
          (unsigned long)productionIdentityCount,
          [invalidIdentityRows componentsJoinedByString:@","],
          (unsigned long)IDPresentCount,
          (unsigned long)contactIDKnownCount,
          (unsigned long)contactIDNonzeroCount,
          (unsigned long)sortFieldKnownCount,
          (unsigned long)sortFieldNonzeroCount,
          (unsigned long)sessionTypeKnownCount,
          MFObservedBoundedNumericHistogram(sessionTypeHistogram),
          MFObservedBoundedNumericHistogram(invalidSessionTypeHistogram),
          (unsigned long)chatTypeKnownCount,
          MFObservedBoundedNumericHistogram(chatTypeHistogram),
          MFObservedBoundedNumericHistogram(invalidChatTypeHistogram),
          (unsigned long)peerUIDPresentCount,
          (unsigned long)peerUINKnownCount,
          (unsigned long)peerUINPositiveCount,
          rawMap == nil ? @"" : NSStringFromClass([rawMap class]),
          (unsigned long)rawMapCount,
          MFObservedBoundedClassHistogram(rawMapValues),
          commonViewModel == nil ? @"" :
              NSStringFromClass([commonViewModel class]));
    NSLog(@"[MeiFlow] platform-quick-reply-diagnostic event=qq-native-avatar-cache wrapperSessionReady=%d avatarServiceReady=%d queried=%lu objectPathHit=%lu objectPathReadable=%lu groupPathHit=%lu groupPathReadable=%lu confPathHit=%lu confPathReadable=%lu uinPathHit=%lu uinPathReadable=%lu cacheOnly=1 forceDownloadInvoked=0 avatarSize=100 identityLogged=0 avatarPathLogged=0 avatarURLLogged=0 avatarBytesLogged=0",
          wrapperSession != nil,
          avatarServiceReady,
          (unsigned long)contactKindCount,
          (unsigned long)avatarPathObjectHitCount,
          (unsigned long)avatarPathObjectReadableCount,
          (unsigned long)avatarPathGroupHitCount,
          (unsigned long)avatarPathGroupReadableCount,
          (unsigned long)avatarPathConfHitCount,
          (unsigned long)avatarPathConfReadableCount,
          (unsigned long)avatarPathUINHitCount,
          (unsigned long)avatarPathUINReadableCount);
}

- (BOOL)qqListContextFromController:(UIViewController *)controller
                               part:(id *)partOut
                           contacts:(NSArray **)contactsOut
                           indexMap:(NSDictionary **)indexMapOut
                         collection:(UICollectionView **)collectionOut {
    Class controllerClass = NSClassFromString(
        MFObservedQQRecentControllerClass);
    Class partClass = NSClassFromString(MFObservedQQListPartClass);
    id part = MFObservedInvokeObjectGetter(
        controller, controllerClass, @"msgListViewPart", @"QQ",
        MFObservedQQListPartOffset);
    NSArray *contacts = MFObservedInvokeObjectGetter(
        part, partClass, @"sessionRawData", @"QQ",
        MFObservedQQSessionRawDataOffset);
    NSDictionary *indexMap = MFObservedInvokeObjectGetter(
        part, partClass, @"sessionIndexMap", @"QQ",
        MFObservedQQSessionIndexMapOffset);
    id view = MFObservedInvokeObjectGetter(
        part, partClass, @"view", @"QQ",
        MFObservedQQListPartViewOffset);
    UICollectionView *collection =
        [view isKindOfClass:UICollectionView.class] ? view : nil;
    BOOL ready = [controller isKindOfClass:controllerClass] &&
        [part isKindOfClass:partClass] &&
        [contacts isKindOfClass:NSArray.class] && contacts.count > 0 &&
        contacts.count <= MFObservedMaximumSessions &&
        [indexMap isKindOfClass:NSDictionary.class] &&
        indexMap.count > 0 && collection != nil &&
        collection.delegate != nil &&
        (id)collection.dataSource == (id)collection.delegate &&
        MFObservedOriginalQQCollectionSelect != NULL &&
        MFObservedQQCollectionSelectAdmission;
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-list-context ready=%d controllerKind=%d partKind=%d contactsArray=%d rawCount=%lu indexMapDictionary=%d indexMapCount=%lu collectionPresent=%d delegateSame=%d selectionReady=%d identityLogged=0 contentCaptured=0",
          ready,
          [controller isKindOfClass:controllerClass],
          [part isKindOfClass:partClass],
          [contacts isKindOfClass:NSArray.class],
          (unsigned long)contacts.count,
          [indexMap isKindOfClass:NSDictionary.class],
          (unsigned long)indexMap.count,
          collection != nil,
          collection != nil &&
            (id)collection.dataSource == (id)collection.delegate,
          MFObservedOriginalQQCollectionSelect != NULL &&
            MFObservedQQCollectionSelectAdmission);
    if (!ready) {
        return NO;
    }
    self.latestQQListPart = part;
    self.latestQQCollection = collection;
    if (partOut != NULL) {
        *partOut = part;
    }
    if (contactsOut != NULL) {
        *contactsOut = contacts;
    }
    if (indexMapOut != NULL) {
        *indexMapOut = indexMap;
    }
    if (collectionOut != NULL) {
        *collectionOut = collection;
    }
    return YES;
}

- (NSIndexPath *)qqIndexPathForContact:(id)contact
                              contacts:(NSArray *)contacts
                              indexMap:(NSDictionary *)indexMap
                            collection:(UICollectionView *)collection
                          mapValueKind:(NSUInteger *)mapValueKindOut {
    NSString *identity = MFObservedQQIdentityFromCurrentContact(contact);
    id diffIdentifier =
        MFObservedQQDiffIdentifierFromCurrentContact(contact);
    NSArray<NSString *> *identityParts =
        [identity componentsSeparatedByString:@"|"];
    NSMutableArray *keys = [NSMutableArray array];
    if ([contact conformsToProtocol:@protocol(NSCopying)]) {
        [keys addObject:contact];
    }
    if (diffIdentifier != nil) {
        [keys addObject:diffIdentifier];
    }
    if (identityParts.count == 4) {
        [keys addObject:identityParts[2]];
        [keys addObject:identityParts[3]];
    }
    NSIndexPath *resolved = nil;
    NSUInteger resolvedKind = 0;
    for (id key in keys) {
        id mapped = indexMap[key];
        NSIndexPath *candidate = nil;
        NSUInteger candidateKind = 0;
        if ([mapped isKindOfClass:NSIndexPath.class]) {
            candidate = mapped;
            candidateKind = 1;
        } else if ([mapped isKindOfClass:NSNumber.class] &&
                   CFGetTypeID((__bridge CFTypeRef)mapped) !=
                       CFBooleanGetTypeID() &&
                   !CFNumberIsFloatType((__bridge CFNumberRef)mapped)) {
            NSInteger row = [mapped integerValue];
            NSInteger section = NSNotFound;
            for (NSInteger candidateSection = 0;
                 candidateSection < collection.numberOfSections;
                 candidateSection += 1) {
                if ([collection numberOfItemsInSection:candidateSection] ==
                        (NSInteger)contacts.count) {
                    if (section != NSNotFound) {
                        section = NSNotFound;
                        break;
                    }
                    section = candidateSection;
                }
            }
            if (row >= 0 && section != NSNotFound) {
                candidate = [NSIndexPath indexPathForItem:row
                                                inSection:section];
                candidateKind = 2;
            }
        }
        if (candidate == nil || candidate.section < 0 ||
            candidate.item < 0 ||
            candidate.section >= collection.numberOfSections ||
            candidate.item >=
                [collection numberOfItemsInSection:candidate.section]) {
            continue;
        }
        if (resolved != nil && ![resolved isEqual:candidate]) {
            return nil;
        }
        resolved = candidate;
        resolvedKind = candidateKind;
    }
    if (resolved != nil && mapValueKindOut != NULL) {
        *mapValueKindOut = resolvedKind;
    }
    return resolved;
}

- (BOOL)refreshQQInventoryFromController:(UIViewController *)controller {
    id part = nil;
    NSArray *contacts = nil;
    NSDictionary *indexMap = nil;
    UICollectionView *collection = nil;
    if (![self qqListContextFromController:controller
                                      part:&part
                                  contacts:&contacts
                                  indexMap:&indexMap
                                collection:&collection]) {
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-inventory-bound ready=0 rawCount=0 accepted=0 uniqueRowCount=0 indexPathValues=0 numberValues=0 localAvatarCount=0 failClosed=1 identityLogged=0 avatarBytesLogged=0");
        return NO;
    }
    [self emitQQNativeDiagnosticForPart:part contacts:contacts];
    Class contactClass = NSClassFromString(MFObservedQQCurrentContactClass);
    NSMutableArray<NSDictionary *> *candidates = [NSMutableArray array];
    NSMutableSet<NSString *> *identities = [NSMutableSet set];
    NSMutableSet<NSIndexPath *> *rows = [NSMutableSet set];
    NSUInteger indexPathValues = 0;
    NSUInteger numberValues = 0;
    NSUInteger localAvatarCount = 0;
    NSUInteger visibleAvatarCount = 0;
    NSUInteger remoteAvatarCandidateCount = 0;
    NSUInteger unsupportedClassCount = 0;
    NSUInteger invalidIdentityCount = 0;
    NSUInteger invalidRowCount = 0;
    NSUInteger duplicateCount = 0;
    BOOL invalid = NO;
    for (id contact in contacts) {
        if (![contact isKindOfClass:contactClass]) {
            unsupportedClassCount += 1;
            continue;
        }
        NSString *identity =
            MFObservedQQIdentityFromCurrentContact(contact);
        if (identity.length == 0) {
            invalidIdentityCount += 1;
            continue;
        }
        NSUInteger mapValueKind = 0;
        NSIndexPath *indexPath = [self qqIndexPathForContact:contact
                                                   contacts:contacts
                                                   indexMap:indexMap
                                                 collection:collection
                                               mapValueKind:&mapValueKind];
        if (indexPath == nil) {
            invalidRowCount += 1;
            invalid = YES;
            break;
        }
        if ([identities containsObject:identity] ||
            [rows containsObject:indexPath]) {
            duplicateCount += 1;
            invalid = YES;
            break;
        }
        [identities addObject:identity];
        [rows addObject:indexPath];
        indexPathValues += mapValueKind == 1;
        numberValues += mapValueKind == 2;
        NSData *avatarData =
            MFObservedQQAvatarFromCurrentContact(contact);
        BOOL avatarIsReal = avatarData.length > 0;
        if (avatarData.length == 0) {
            UICollectionViewCell *cell =
                [collection cellForItemAtIndexPath:indexPath];
            avatarData = MFObservedAvatarDataFromView(cell, @"qq");
            avatarIsReal = avatarData.length > 0;
            visibleAvatarCount += avatarIsReal;
        } else {
            localAvatarCount += 1;
        }
        NSString *avatarURL =
            MFObservedQQAvatarURLFromCurrentContact(contact);
        remoteAvatarCandidateCount += avatarURL.length > 0;
        [candidates addObject:@{
            @"identity": identity,
            @"nickname": MFObservedQQNicknameFromCurrentContact(contact),
            @"avatarData": avatarData ?: NSNull.null,
            @"avatarIsReal": @(avatarIsReal),
            @"avatarURLs": avatarURL.length > 0 ?
                @[avatarURL] : NSNull.null,
            @"contact": contact,
            @"indexPath": indexPath
        }];
    }
    BOOL complete = !invalid && candidates.count > 0 &&
        candidates.count == identities.count &&
        candidates.count == rows.count;
    if (!complete) {
        [self.sessionsByIdentity removeAllObjects];
        [self.sessionsByHandle removeAllObjects];
    } else {
        NSArray<NSDictionary *> *nativeCandidates =
            [candidates sortedArrayUsingComparator:^NSComparisonResult(
                NSDictionary *left, NSDictionary *right) {
                return [left[@"indexPath"] compare:right[@"indexPath"]];
            }];
        NSUInteger nativeOrder = 0;
        for (NSDictionary *candidate in nativeCandidates) {
            NSString *identity = candidate[@"identity"];
            MFObservedPlatformSession *session = [self
                upsertIdentity:identity
                nickname:candidate[@"nickname"]
                avatarData:[candidate[@"avatarData"]
                    isKindOfClass:NSData.class] ?
                        candidate[@"avatarData"] : nil
                realAvatar:[candidate[@"avatarIsReal"] boolValue]];
            session.nativeAnchor = candidate[@"contact"];
            session.connectorAnchor = part;
            session.listController = controller;
            session.listIndexPath = candidate[@"indexPath"];
            session.nativeOrder = nativeOrder++;
            session.nativeOrderKnown = YES;
            [self scheduleAvatarLoadForSession:session
                                    URLStrings:[candidate[@"avatarURLs"]
                                         isKindOfClass:NSArray.class] ?
                                             candidate[@"avatarURLs"] : nil];
        }
        for (NSString *identity in self.sessionsByIdentity.allKeys.copy) {
            if (![identities containsObject:identity]) {
                [self.sessionsByIdentity removeObjectForKey:identity];
            }
        }
    }
    id firstKey = indexMap.allKeys.firstObject;
    id firstValue = indexMap.allValues.firstObject;
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-inventory-bound ready=%d rawCount=%lu accepted=%lu uniqueRowCount=%lu indexPathValues=%lu numberValues=%lu localAvatarCount=%lu visibleAvatarCount=%lu remoteAvatarCandidateCount=%lu unsupportedClassCount=%lu invalidIdentityCount=%lu invalidRowCount=%lu duplicateCount=%lu mapKeyClass=%@ mapValueClass=%@ failClosed=%d identityLogged=0 avatarBytesLogged=0",
          complete,
          (unsigned long)contacts.count,
          (unsigned long)candidates.count,
          (unsigned long)rows.count,
          (unsigned long)indexPathValues,
          (unsigned long)numberValues,
          (unsigned long)localAvatarCount,
          (unsigned long)visibleAvatarCount,
          (unsigned long)remoteAvatarCandidateCount,
          (unsigned long)unsupportedClassCount,
          (unsigned long)invalidIdentityCount,
          (unsigned long)invalidRowCount,
          (unsigned long)duplicateCount,
          firstKey == nil ? @"" : NSStringFromClass([firstKey class]),
          firstValue == nil ? @"" : NSStringFromClass([firstValue class]),
          !complete);
    return complete;
}

- (void)refreshQQInventoryFromController:(UIViewController *)controller
                                 attempt:(NSUInteger)attempt {
    if (controller == nil || controller != self.latestQQRecentController ||
        controller.viewIfLoaded.window == nil) {
        return;
    }
    BOOL ready = [self refreshQQInventoryFromController:controller];
    if (ready) {
        [self publishSessions];
        return;
    }
    if (attempt >= 3) {
        return;
    }
    __weak typeof(self) weakSelf = self;
    __weak UIViewController *weakController = controller;
    NSTimeInterval delay = 0.25 * (attempt + 1);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf refreshQQInventoryFromController:weakController
                                           attempt:attempt + 1];
    });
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
    self.pendingQQContact = nil;
    UIViewController *controller = self.latestQQRecentController;
    id part = nil;
    NSArray *contacts = nil;
    NSDictionary *indexMap = nil;
    UICollectionView *currentCollection = nil;
    if ([self qqListContextFromController:controller
                                     part:&part
                                 contacts:&contacts
                                 indexMap:&indexMap
                               collection:&currentCollection] &&
        currentCollection == collectionView) {
        for (id contact in contacts) {
            NSIndexPath *candidate = [self qqIndexPathForContact:contact
                                                        contacts:contacts
                                                        indexMap:indexMap
                                                      collection:collectionView
                                                    mapValueKind:NULL];
            if (![candidate isEqual:indexPath]) {
                continue;
            }
            if (self.pendingQQContact != nil) {
                self.pendingQQContact = nil;
                break;
            }
            self.pendingQQContact = contact;
        }
    }
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-list-selection-observed section=%ld row=%ld cellClass=%@ avatarDataPresent=%d contactResolved=%d observerOnly=1 navigationMutated=0 identityLogged=0 avatarBytesLogged=0",
          (long)indexPath.section,
          (long)indexPath.item,
          cell == nil ? @"" : NSStringFromClass(cell.class),
          self.pendingAvatarData.length > 0,
          self.pendingQQContact != nil);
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
            NSData *modelAvatar =
                MFObservedDouyinAvatarDataFromModel(model);
            if (modelAvatar.length > 0) {
                self.pendingAvatarData = modelAvatar;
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
                                   avatarData:(NSData *)avatarData
                                   realAvatar:(BOOL)realAvatar {
    if (identity.length == 0) {
        return nil;
    }
    MFObservedPlatformSession *session =
        self.sessionsByIdentity[identity];
    if (session == nil) {
        if (self.sessionsByIdentity.count >= MFObservedMaximumSessions) {
            return nil;
        }
        session = [MFObservedPlatformSession new];
        session.identity = identity;
        session.clientRecordID = NSUUID.UUID.UUIDString;
        session.activationCount = 0;
        self.sessionsByIdentity[identity] = session;
    }
    NSString *normalizedNickname = MFObservedNormalizedNickname(nickname);
    if (normalizedNickname.length > 0) {
        session.nickname = normalizedNickname;
    } else if (session.nickname == nil) {
        session.nickname = @"";
    }
    if (avatarData.length > 0 &&
        avatarData.length <= MFQuickReplyAvatarByteLimit) {
        if (realAvatar || session.avatarData == nil) {
            session.avatarData = avatarData;
            session.avatarIsPlaceholder = !realAvatar;
        }
    } else if (session.avatarData == nil) {
        session.avatarData = MFObservedPlaceholderAvatarData(
            self.platformIdentifier);
        session.avatarIsPlaceholder = YES;
    }
    return session;
}

- (void)scheduleAvatarLoadForSession:(MFObservedPlatformSession *)session
                          URLStrings:(NSArray<NSString *> *)URLStrings {
    if (session == nil || !session.avatarIsPlaceholder ||
        self.sessionsByIdentity[session.identity] != session) {
        return;
    }
    NSMutableArray<NSString *> *validated = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (id candidate in URLStrings) {
        NSString *URLString = MFObservedHTTPSURLString(candidate);
        if (URLString.length == 0 || [seen containsObject:URLString]) {
            continue;
        }
        [seen addObject:URLString];
        [validated addObject:URLString];
        if (validated.count == MFObservedMaximumAvatarURLCandidates) {
            break;
        }
    }
    if (validated.count == 0) {
        return;
    }
    NSArray<NSString *> *URLs = [validated copy];
    BOOL sameCandidates = [session.avatarURLStrings isEqualToArray:URLs];
    if (sameCandidates &&
        (self.avatarTasks[session.identity] != nil ||
         [self.queuedAvatarIdentities containsObject:session.identity] ||
         session.avatarCacheReal ||
         session.avatarURLsExhausted)) {
        return;
    }
    if (!sameCandidates) {
        [self.avatarTasks[session.identity] cancel];
        [self.queuedAvatarIdentities removeObject:session.identity];
        NSIndexSet *queuedIndexes = [self.avatarLoadQueue
            indexesOfObjectsPassingTest:^BOOL(
                MFObservedPlatformSession *candidate,
                __unused NSUInteger index,
                __unused BOOL *stop) {
                return [candidate.identity isEqualToString:session.identity];
            }];
        [self.avatarLoadQueue removeObjectsAtIndexes:queuedIndexes];
        session.avatarURLStrings = URLs;
        session.avatarURLAttempt = 0;
        session.avatarURLsExhausted = NO;
        session.avatarCacheReal = NO;
    }
    if (session.opaqueHandle.length > 0 && !session.avatarCacheReal) {
        [self enqueueAvatarLoadForSession:session];
    }
}

- (void)enqueueAvatarLoadForSession:(MFObservedPlatformSession *)session {
    if (session == nil || !session.avatarIsPlaceholder ||
        session.avatarCacheReal || session.avatarURLsExhausted ||
        session.avatarURLAttempt >= session.avatarURLStrings.count ||
        self.sessionsByIdentity[session.identity] != session ||
        self.avatarTasks[session.identity] != nil ||
        [self.queuedAvatarIdentities containsObject:session.identity]) {
        return;
    }
    [self.queuedAvatarIdentities addObject:session.identity];
    [self.avatarLoadQueue addObject:session];
    [self drainAvatarLoadQueue];
}

- (void)drainAvatarLoadQueue {
    NSUInteger remainingScans = self.avatarLoadQueue.count;
    while (self.activeAvatarLoadCount <
               MFObservedMaximumConcurrentAvatarLoads &&
           self.avatarLoadQueue.count > 0 && remainingScans > 0) {
        MFObservedPlatformSession *session =
            self.avatarLoadQueue.firstObject;
        [self.avatarLoadQueue removeObjectAtIndex:0];
        [self.queuedAvatarIdentities removeObject:session.identity];
        if (self.avatarTasks[session.identity] != nil) {
            [self.avatarLoadQueue addObject:session];
            [self.queuedAvatarIdentities addObject:session.identity];
            remainingScans -= 1;
            continue;
        }
        [self startAvatarLoadForSession:session
                               attempt:session.avatarURLAttempt];
        remainingScans = self.avatarLoadQueue.count;
    }
}

- (void)startAvatarLoadForSession:(MFObservedPlatformSession *)session
                           attempt:(NSUInteger)attempt {
    if (session == nil || !session.avatarIsPlaceholder ||
        self.sessionsByIdentity[session.identity] != session ||
        attempt >= session.avatarURLStrings.count) {
        return;
    }
    session.avatarURLAttempt = attempt;
    NSString *identity = [session.identity copy];
    NSArray<NSString *> *candidateSnapshot = session.avatarURLStrings;
    NSString *URLString = candidateSnapshot[attempt];
    uint64_t loadGeneration = self.avatarLoadGeneration;
    self.activeAvatarLoadCount += 1;
    __weak typeof(self) weakSelf = self;
    __block NSURLSessionDataTask *task = nil;
    task = [self.avatarSession
        dataTaskWithURL:[NSURL URLWithString:URLString]
        completionHandler:^(NSData *data, NSURLResponse *response,
                            NSError *error) {
            NSHTTPURLResponse *HTTPResponse =
                [response isKindOfClass:NSHTTPURLResponse.class] ?
                    (NSHTTPURLResponse *)response : nil;
            NSString *MIMEType = [HTTPResponse.MIMEType lowercaseString];
            NSString *failureReason = nil;
            if (error != nil) {
                failureReason = error.code == NSURLErrorCancelled ?
                    @"cancelled" : @"transport";
            } else if (HTTPResponse == nil) {
                failureReason = @"response";
            } else if (HTTPResponse.statusCode < 200 ||
                       HTTPResponse.statusCode >= 300) {
                failureReason = @"http-status";
            } else if (MFObservedHTTPSURLString(
                           HTTPResponse.URL.absoluteString).length == 0) {
                failureReason = @"redirect-rejected";
            } else if (![MIMEType hasPrefix:@"image/"]) {
                failureReason = @"mime";
            } else if (data.length == 0) {
                failureReason = @"empty";
            } else if (data.length >
                       MFObservedMaximumAvatarDownloadBytes) {
                failureReason = @"too-large";
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                typeof(self) strongSelf = weakSelf;
                if (strongSelf == nil) {
                    return;
                }
                if (loadGeneration != strongSelf.avatarLoadGeneration) {
                    return;
                }
                if (strongSelf.activeAvatarLoadCount > 0) {
                    strongSelf.activeAvatarLoadCount -= 1;
                }
                if (strongSelf.avatarTasks[identity] == task) {
                    [strongSelf.avatarTasks removeObjectForKey:identity];
                }
                MFObservedPlatformSession *current =
                    strongSelf.sessionsByIdentity[identity];
                if (current == nil) {
                    [strongSelf drainAvatarLoadQueue];
                    return;
                }
                if (current.avatarURLAttempt != attempt ||
                    ![current.avatarURLStrings
                        isEqualToArray:candidateSnapshot]) {
                    [strongSelf drainAvatarLoadQueue];
                    return;
                }
                if (!current.avatarIsPlaceholder || current.avatarCacheReal) {
                    [strongSelf drainAvatarLoadQueue];
                    return;
                }
                NSString *resolvedFailureReason = failureReason;
                NSData *normalized = nil;
                if (resolvedFailureReason == nil) {
                    UIImage *image = [UIImage imageWithData:data];
                    normalized = MFObservedNormalizedAvatarData(image);
                    if (normalized.length == 0) {
                        resolvedFailureReason = @"decode";
                    }
                }
                if (resolvedFailureReason == nil) {
                    current.avatarData = normalized;
                    current.avatarIsPlaceholder = NO;
                    current.avatarURLsExhausted = NO;
                    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-updated platform=%@ sessionCount=%lu source=remote attempt=%lu candidateCount=%lu identityLogged=0 URLLogged=0 avatarBytesLogged=0",
                          strongSelf.platformIdentifier,
                          (unsigned long)strongSelf.sessionsByIdentity.count,
                          (unsigned long)(attempt + 1),
                          (unsigned long)candidateSnapshot.count);
                    [strongSelf scheduleAvatarRepublish];
                    [strongSelf drainAvatarLoadQueue];
                    return;
                }
                NSUInteger nextAttempt = attempt + 1;
                BOOL hasFallback = nextAttempt < candidateSnapshot.count &&
                    ![resolvedFailureReason isEqualToString:@"cancelled"];
                NSLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-load-failed platform=%@ reason=%@ attempt=%lu candidateCount=%lu fallback=%d identityLogged=0 URLLogged=0 avatarBytesLogged=0",
                      strongSelf.platformIdentifier,
                      resolvedFailureReason,
                      (unsigned long)(attempt + 1),
                      (unsigned long)candidateSnapshot.count,
                      hasFallback);
                if (hasFallback) {
                    current.avatarURLAttempt = nextAttempt;
                    [strongSelf enqueueAvatarLoadForSession:current];
                } else {
                    current.avatarURLsExhausted =
                        ![resolvedFailureReason isEqualToString:@"cancelled"];
                }
                [strongSelf drainAvatarLoadQueue];
            });
        }];
    self.avatarTasks[session.identity] = task;
    [task resume];
}

- (void)cancelAvatarLoadsForBackground:(NSNotification *)notification {
    (void)notification;
    self.avatarLoadGeneration += 1;
    for (NSURLSessionDataTask *task in self.avatarTasks.allValues) {
        [task cancel];
    }
    [self.avatarTasks removeAllObjects];
    [self.avatarLoadQueue removeAllObjects];
    [self.queuedAvatarIdentities removeAllObjects];
    self.activeAvatarLoadCount = 0;
    self.avatarRepublishBatchSequence += 1;
    self.avatarRepublishScheduled = NO;
    self.avatarRepublishBatchStartedAt = nil;
    for (MFObservedPlatformSession *session in
            self.sessionsByIdentity.allValues) {
        if (session.avatarIsPlaceholder && !session.avatarCacheReal) {
            session.avatarURLsExhausted = NO;
        }
    }
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-loads-cancelled platform=%@ reason=application-background active=0 queued=0 identityLogged=0 URLLogged=0 avatarBytesLogged=0",
          self.platformIdentifier);
}

- (void)scheduleAvatarRepublish {
    NSDate *now = [NSDate date];
    if (!self.avatarRepublishScheduled) {
        self.avatarRepublishScheduled = YES;
        self.avatarRepublishBatchStartedAt = now;
        self.avatarRepublishBatchSequence += 1;
    }
    self.avatarRepublishDirtySequence += 1;
    uint64_t batchSequence = self.avatarRepublishBatchSequence;
    uint64_t dirtySequence = self.avatarRepublishDirtySequence;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MFObservedAvatarRepublishDebounce * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil ||
            strongSelf.avatarRepublishBatchSequence != batchSequence ||
            !strongSelf.avatarRepublishScheduled) {
            return;
        }
        NSDate *firedAt = [NSDate date];
        NSTimeInterval elapsed = [firedAt timeIntervalSinceDate:
            strongSelf.avatarRepublishBatchStartedAt ?: firedAt];
        BOOL dirtyChanged = strongSelf.avatarRepublishDirtySequence !=
            dirtySequence;
        if (dirtyChanged && elapsed <
                MFObservedAvatarRepublishMaximumLatency) {
            return;
        }
        strongSelf.avatarRepublishScheduled = NO;
        strongSelf.avatarRepublishBatchStartedAt = nil;
        strongSelf.avatarRepublishBatchSequence += 1;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-batch-publish platform=%@ elapsedMilliseconds=%ld dirtySequence=%llu identityLogged=0 avatarBytesLogged=0",
              strongSelf.platformIdentifier,
              (long)llround(elapsed * 1000.0),
              (unsigned long long)strongSelf.avatarRepublishDirtySequence);
        [strongSelf publishSessions];
    });
}

- (void)observeControllerDidAppear:(UIViewController *)controller {
    if (!self.started || controller == nil) {
        return;
    }
    if ([self.platformIdentifier isEqualToString:@"douyin"] &&
        !self.douyinGlobalBootstrapComplete &&
        !self.douyinGlobalBootstrapScheduled) {
        [self scheduleDouyinGlobalBootstrapAttempt:0];
    }
    NSString *className = NSStringFromClass(controller.class);
    if ([self.platformIdentifier isEqualToString:@"qq"]) {
        [self emitQQControllerDiagnostic:controller];
    }
    NSString *identity = nil;
    if ([self.platformIdentifier isEqualToString:@"qq"] &&
        [className isEqualToString:MFObservedQQRecentControllerClass]) {
        self.latestQQRecentController = controller;
        [self emitQQListTopologyForController:controller];
        self.selectedIdentity = nil;
        [self refreshQQInventoryFromController:controller attempt:0];
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-list-visible sessionCount=%lu inventoryScheduled=1 selectedCleared=1 identityLogged=0",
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
                avatarData:self.pendingAvatarData
                realAvatar:self.pendingAvatarData.length > 0];
            if (self.pendingQQContact != nil) {
                session.nativeAnchor = self.pendingQQContact;
                NSString *avatarURL =
                    MFObservedQQAvatarURLFromCurrentContact(
                        self.pendingQQContact);
                [self scheduleAvatarLoadForSession:session
                    URLStrings:avatarURL.length > 0 ? @[avatarURL] : nil];
            }
            if (self.latestQQListPart != nil) {
                session.connectorAnchor = self.latestQQListPart;
            }
            session.listController = self.latestQQRecentController;
            session.activationCount += 1;
            self.pendingQQContact = nil;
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
                avatarData:self.pendingAvatarData
                realAvatar:self.pendingAvatarData.length > 0];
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
        self.selectedIdentity = nil;
        [self enumerateDouyinListController:controller];
        return;
    }
    if (identity.length > 0) {
        self.selectedIdentity = identity;
        [self publishSessions];
        [self completePendingActivationWithIdentity:identity];
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=conversation-observed platform=%@ sessionCount=%lu selected=1 nativeAnchor=%d connectorAnchor=%d identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
              self.platformIdentifier,
              (unsigned long)self.sessionsByIdentity.count,
              self.sessionsByIdentity[identity].nativeAnchor != nil ||
                self.sessionsByIdentity[identity].listIndexPath != nil,
              self.sessionsByIdentity[identity].connectorAnchor != nil ||
                self.sessionsByIdentity[identity].listController != nil);
    }
}

- (void)emitDouyinNativeDiagnosticForController:
            (UIViewController *)controller
                                         chatList:(NSArray *)chatList {
    NSUInteger reported = chatList.count;
    if (reported == 0 || reported > MFObservedMaximumSessions ||
        reported <= self.douyinNativeDiagnosticLastReportedCount) {
        return;
    }
    self.douyinNativeDiagnosticLastReportedCount = reported;
    Class modelClass = NSClassFromString(MFObservedDouyinChatModelClass);
    Class controllerClass = NSClassFromString(MFObservedDouyinListController);
    Class cacheManagerClass = NSClassFromString(
        MFObservedDouyinAvatarCacheManagerClass);
    id cacheManager = MFObservedInvokeClassObjectGetter(
        cacheManagerClass, @"sharedInstance", @"AwemeCore",
        MFObservedDouyinAvatarCacheSharedOffset);
    id imageCache = MFObservedInvokeObjectGetter(
        cacheManager, cacheManagerClass, @"imageCache", @"AwemeCore",
        MFObservedDouyinAvatarCacheOffset);
    Class imageCacheClass = NSClassFromString(MFObservedBDImageCacheClass);
    BOOL imageCacheReady = imageCache != nil &&
        [imageCache isKindOfClass:imageCacheClass];
    id controllerMemoryCache = MFObservedInvokeObjectGetter(
        controller, controllerClass, @"imageMemoryCache", @"AwemeCore",
        MFObservedDouyinImageMemoryCacheOffset);
    BOOL controllerMemoryCacheReady =
        [controllerMemoryCache isKindOfClass:NSCache.class];

    NSUInteger modelKindCount = 0;
    NSUInteger fullConversationCount = 0;
    NSUInteger missingConversationCount = 0;
    NSUInteger fromIMKnownCount = 0;
    NSUInteger fromIMTrueCount = 0;
    NSUInteger fromIMFalseCount = 0;
    NSUInteger fromIMTrueFullCount = 0;
    NSUInteger fromIMTrueMissingCount = 0;
    NSUInteger fromIMFalseFullCount = 0;
    NSUInteger fromIMFalseMissingCount = 0;
    NSUInteger fromIMUnknownFullCount = 0;
    NSUInteger fromIMUnknownMissingCount = 0;
    NSUInteger typeKnownCount = 0;
    NSUInteger serviceTypeKnownCount = 0;
    NSUInteger avatarImageCount = 0;
    NSUInteger dsAvatarImageCount = 0;
    NSUInteger avatarURLCandidateCount = 0;
    NSUInteger avatarForKVOPresentCount = 0;
    NSUInteger placeholderKeyPresentCount = 0;
    NSUInteger cacheMissingModelCount = 0;
    NSUInteger cacheQueryCount = 0;
    NSUInteger nativeImageCacheHitCount = 0;
    NSUInteger controllerMemoryCacheHitCount = 0;
    NSMutableDictionary<NSNumber *, NSNumber *> *typeHistogram =
        [NSMutableDictionary dictionary];
    NSMutableDictionary<NSNumber *, NSNumber *> *serviceTypeHistogram =
        [NSMutableDictionary dictionary];
    NSMutableArray<NSString *> *missingConversationRows =
        [NSMutableArray array];
    for (NSUInteger modelIndex = 0; modelIndex < chatList.count;
         modelIndex += 1) {
        id model = chatList[modelIndex];
        if (![model isKindOfClass:modelClass]) {
            continue;
        }
        modelKindCount += 1;
        NSDictionary *values = [self douyinIdentityValuesFromModel:model];
        BOOL fullConversation = values != nil;
        fullConversationCount += fullConversation;
        missingConversationCount += !fullConversation;
        if (!fullConversation && missingConversationRows.count < 24) {
            [missingConversationRows addObject:
                [NSString stringWithFormat:@"%lu",
                    (unsigned long)modelIndex]];
        }
        BOOL fromIM = NO;
        BOOL fromIMKnown = MFObservedInvokeBoolGetter(
            model, modelClass, @"isFromIMSDK", @"AwemeCore",
            MFObservedDouyinIsFromIMSDKOffset, &fromIM);
        fromIMKnownCount += fromIMKnown;
        fromIMTrueCount += fromIMKnown && fromIM;
        fromIMFalseCount += fromIMKnown && !fromIM;
        fromIMTrueFullCount += fromIMKnown && fromIM && fullConversation;
        fromIMTrueMissingCount += fromIMKnown && fromIM && !fullConversation;
        fromIMFalseFullCount += fromIMKnown && !fromIM && fullConversation;
        fromIMFalseMissingCount += fromIMKnown && !fromIM &&
            !fullConversation;
        fromIMUnknownFullCount += !fromIMKnown && fullConversation;
        fromIMUnknownMissingCount += !fromIMKnown && !fullConversation;
        int64_t modelType = 0;
        BOOL modelTypeKnown = MFObservedInvokeSignedIntegerGetter(
            model, modelClass, @"type", "q16@0:8", @"AwemeCore",
            MFObservedDouyinModelTypeOffset, &modelType);
        typeKnownCount += modelTypeKnown;
        if (modelTypeKnown) {
            MFObservedRecordNumericHistogram(typeHistogram, modelType);
        }
        int64_t serviceType = 0;
        BOOL serviceTypeKnown = MFObservedInvokeSignedIntegerGetter(
            model, modelClass, @"serviceType", "q16@0:8", @"AwemeCore",
            MFObservedDouyinServiceTypeOffset, &serviceType);
        serviceTypeKnownCount += serviceTypeKnown;
        if (serviceTypeKnown) {
            MFObservedRecordNumericHistogram(serviceTypeHistogram,
                                              serviceType);
        }
        id avatarImage = MFObservedInvokeObjectGetter(
            model, modelClass, @"avatarImage", @"AwemeCore",
            MFObservedDouyinAvatarImageOffset);
        id dsAvatarImage = MFObservedInvokeObjectGetter(
            model, modelClass, @"dsAvatarImage", @"AwemeCore",
            MFObservedDouyinDSAvatarImageOffset);
        BOOL hasAvatarImage = [avatarImage isKindOfClass:UIImage.class];
        BOOL hasDSAvatarImage = [dsAvatarImage isKindOfClass:UIImage.class];
        avatarImageCount += hasAvatarImage;
        dsAvatarImageCount += hasDSAvatarImage;
        NSArray<NSString *> *URLStrings =
            MFObservedDouyinAvatarURLsFromModel(model);
        avatarURLCandidateCount += URLStrings.count > 0;
        id avatarForKVO = MFObservedInvokeObjectGetter(
            model, modelClass, @"avatarForKVO", @"AwemeCore",
            MFObservedDouyinAvatarForKVOOffset);
        avatarForKVOPresentCount += avatarForKVO != nil;
        id placeholderKey = MFObservedInvokeObjectGetter(
            model, modelClass, @"keyForPlaceholder", @"AwemeCore",
            MFObservedDouyinPlaceholderKeyOffset);
        BOOL placeholderKeyPresent =
            [placeholderKey isKindOfClass:NSString.class] &&
            [placeholderKey length] > 0 && [placeholderKey length] <= 2048;
        placeholderKeyPresentCount += placeholderKeyPresent;
        if (hasAvatarImage || hasDSAvatarImage) {
            continue;
        }
        cacheMissingModelCount += 1;
        NSMutableArray *candidateKeys = [NSMutableArray array];
        if (placeholderKeyPresent) {
            [candidateKeys addObject:placeholderKey];
        }
        NSString *KVOString = nil;
        if ([avatarForKVO isKindOfClass:NSURL.class]) {
            KVOString = [(NSURL *)avatarForKVO absoluteString];
        } else if ([avatarForKVO isKindOfClass:NSString.class]) {
            KVOString = avatarForKVO;
        }
        if (KVOString.length > 0 && KVOString.length <= 2048) {
            [candidateKeys addObject:KVOString];
        }
        if (URLStrings.firstObject.length > 0) {
            [candidateKeys addObject:URLStrings.firstObject];
        }
        NSString *sessionID = MFObservedDouyinSessionIDFromModel(model);
        if (sessionID.length > 0) {
            [candidateKeys addObject:sessionID];
        }
        NSMutableSet *seenKeys = [NSMutableSet set];
        BOOL nativeCacheHit = NO;
        BOOL controllerCacheHit = NO;
        for (id key in candidateKeys) {
            if (seenKeys.count == 4 || [seenKeys containsObject:key]) {
                continue;
            }
            [seenKeys addObject:key];
            cacheQueryCount += 1;
            if (!nativeCacheHit && imageCacheReady) {
                id cached = MFObservedInvokeObjectGetterWithObject(
                    imageCache, imageCacheClass, @"imageForKey:",
                    @"AwemeCore", MFObservedBDImageForKeyOffset, key);
                nativeCacheHit = cached != nil;
            }
            if (!controllerCacheHit && controllerMemoryCacheReady) {
                @try {
                    controllerCacheHit =
                        [controllerMemoryCache objectForKey:key] != nil;
                } @catch (__unused NSException *exception) {
                    controllerCacheHit = NO;
                }
            }
            if (nativeCacheHit && controllerCacheHit) {
                break;
            }
        }
        nativeImageCacheHitCount += nativeCacheHit;
        controllerMemoryCacheHitCount += controllerCacheHit;
    }
    NSLog(@"[MeiFlow] platform-quick-reply-diagnostic event=douyin-native-session-shape reported=%lu modelKind=%lu fullConversation=%lu missingConversation=%lu missingConversationRows=%@ fromIMKnown=%lu fromIMTrue=%lu fromIMFalse=%lu fromIMTrueFull=%lu fromIMTrueMissing=%lu fromIMFalseFull=%lu fromIMFalseMissing=%lu fromIMUnknownFull=%lu fromIMUnknownMissing=%lu typeKnown=%lu typeHistogram=%@ serviceTypeKnown=%lu serviceTypeHistogram=%@ observerOnly=1 identityLogged=0 nicknameLogged=0 contentCaptured=0",
          (unsigned long)reported,
          (unsigned long)modelKindCount,
          (unsigned long)fullConversationCount,
          (unsigned long)missingConversationCount,
          [missingConversationRows componentsJoinedByString:@","],
          (unsigned long)fromIMKnownCount,
          (unsigned long)fromIMTrueCount,
          (unsigned long)fromIMFalseCount,
          (unsigned long)fromIMTrueFullCount,
          (unsigned long)fromIMTrueMissingCount,
          (unsigned long)fromIMFalseFullCount,
          (unsigned long)fromIMFalseMissingCount,
          (unsigned long)fromIMUnknownFullCount,
          (unsigned long)fromIMUnknownMissingCount,
          (unsigned long)typeKnownCount,
          MFObservedBoundedNumericHistogram(typeHistogram),
          (unsigned long)serviceTypeKnownCount,
          MFObservedBoundedNumericHistogram(serviceTypeHistogram));
    NSLog(@"[MeiFlow] platform-quick-reply-diagnostic event=douyin-native-avatar-cache reported=%lu avatarImage=%lu dsAvatarImage=%lu URLCandidate=%lu avatarForKVOPresent=%lu placeholderKeyPresent=%lu missingModel=%lu nativeCacheReady=%d controllerCacheReady=%d cacheQueries=%lu nativeCacheHit=%lu controllerCacheHit=%lu cacheOnly=1 networkStarted=0 identityLogged=0 avatarPathLogged=0 avatarURLLogged=0 avatarBytesLogged=0",
          (unsigned long)reported,
          (unsigned long)avatarImageCount,
          (unsigned long)dsAvatarImageCount,
          (unsigned long)avatarURLCandidateCount,
          (unsigned long)avatarForKVOPresentCount,
          (unsigned long)placeholderKeyPresentCount,
          (unsigned long)cacheMissingModelCount,
          imageCacheReady,
          controllerMemoryCacheReady,
          (unsigned long)cacheQueryCount,
          (unsigned long)nativeImageCacheHitCount,
          (unsigned long)controllerMemoryCacheHitCount);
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
    [self emitDouyinNativeDiagnosticForController:controller
                                         chatList:chatList];
    UITableView *tableView = MFObservedTableViewInView(controller.viewIfLoaded);
    if (tableView == nil || tableView.numberOfSections != 1 ||
        [tableView numberOfRowsInSection:0] !=
            (NSInteger)[(NSArray *)chatList count]) {
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=list-enumeration-rejected platform=douyin tableShape=0 reported=%lu failClosed=1 identityLogged=0",
              (unsigned long)[(NSArray *)chatList count]);
        return;
    }
    NSUInteger reported = [(NSArray *)chatList count];
    NSUInteger localAvatarCount = 0;
    NSUInteger fullIdentityCount = 0;
    NSUInteger existingSessionIDCount = 0;
    NSUInteger unresolvedCount = 0;
    NSUInteger duplicateCount = 0;
    NSMutableSet<NSString *> *currentIdentities = [NSMutableSet set];
    NSMutableArray<NSDictionary<NSString *, id> *> *candidates =
        [NSMutableArray arrayWithCapacity:reported];
    for (NSUInteger index = 0; index < reported; index += 1) {
        id model = chatList[index];
        NSDictionary *values = [self douyinIdentityValuesFromModel:model];
        NSString *identity = nil;
        MFObservedPlatformSession *existingSession = nil;
        if (values != nil) {
            identity = [NSString stringWithFormat:@"douyin|%@|%@",
                values[@"conversationID"], values[@"shortID"]];
            existingSession = self.sessionsByIdentity[identity];
            fullIdentityCount += 1;
        } else {
            NSString *sessionID = MFObservedDouyinSessionIDFromModel(model);
            NSUInteger matchCount = 0;
            for (MFObservedPlatformSession *session in
                    self.sessionsByIdentity.allValues) {
                if (![session.nativeListIdentity isEqualToString:sessionID]) {
                    continue;
                }
                matchCount += 1;
                existingSession = session;
                if (matchCount > 1) {
                    break;
                }
            }
            if (matchCount == 1) {
                identity = existingSession.identity;
                existingSessionIDCount += 1;
            }
        }
        if (identity.length == 0 ||
            (existingSession == nil && values == nil)) {
            unresolvedCount += 1;
            continue;
        }
        if ([currentIdentities containsObject:identity]) {
            duplicateCount += 1;
            continue;
        }
        [currentIdentities addObject:identity];
        NSIndexPath *indexPath = [NSIndexPath indexPathForRow:(NSInteger)index
                                                   inSection:0];
        UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
        NSData *modelAvatar = MFObservedDouyinAvatarDataFromModel(model);
        localAvatarCount += modelAvatar.length > 0;
        NSData *avatarData = modelAvatar ?:
            MFObservedAvatarDataFromView(cell, @"douyin");
        NSArray<NSString *> *avatarURLs = values[@"avatarURLs"] ?:
            MFObservedDouyinAvatarURLsFromModel(model);
        [candidates addObject:@{
            @"identity": identity,
            @"values": values ?: NSNull.null,
            @"existingSession": existingSession ?: NSNull.null,
            @"model": model,
            @"indexPath": indexPath,
            @"avatarData": avatarData ?: NSNull.null,
            @"avatarURLs": avatarURLs ?: @[]
        }];
    }
    BOOL complete = candidates.count == reported &&
        currentIdentities.count == reported && unresolvedCount == 0 &&
        duplicateCount == 0 && MFObservedOriginalDouyinSelect != NULL &&
        MFObservedDouyinSelectAdmission;
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=list-enumerated platform=douyin reported=%lu accepted=%lu complete=%d fullIdentity=%lu existingSessionID=%lu unresolved=%lu duplicates=%lu modelAvatarCount=%lu exactSessionIdentifier=1 twoPhaseCommit=1 identityLogged=0 avatarBytesLogged=0",
          (unsigned long)reported,
          (unsigned long)candidates.count,
          complete,
          (unsigned long)fullIdentityCount,
          (unsigned long)existingSessionIDCount,
          (unsigned long)unresolvedCount,
          (unsigned long)duplicateCount,
          (unsigned long)localAvatarCount);
    if (!complete) {
        return;
    }
    for (NSDictionary<NSString *, id> *candidate in candidates) {
        NSString *identity = candidate[@"identity"];
        NSDictionary<NSString *, id> *values =
            [candidate[@"values"] isKindOfClass:NSDictionary.class] ?
                candidate[@"values"] : nil;
        MFObservedPlatformSession *session =
            [candidate[@"existingSession"]
                isKindOfClass:MFObservedPlatformSession.class] ?
                    candidate[@"existingSession"] : nil;
        NSData *avatarData =
            [candidate[@"avatarData"] isKindOfClass:NSData.class] ?
                candidate[@"avatarData"] : nil;
        session = session ?: [self
            upsertIdentity:identity
            nickname:values[@"nickname"] ?: @""
            avatarData:avatarData
            realAvatar:avatarData.length > 0];
        if (session == nil) {
            return;
        }
        if (avatarData.length > 0) {
            [self upsertIdentity:identity
                       nickname:values[@"nickname"] ?: session.nickname
                     avatarData:avatarData
                     realAvatar:YES];
        }
        NSIndexPath *indexPath = candidate[@"indexPath"];
        session.nativeAnchor = candidate[@"model"];
        session.listController = controller;
        session.listIndexPath = indexPath;
        session.nativeListIdentity = values[@"sessionID"] ?:
            session.nativeListIdentity;
        session.nativeOrder = (NSUInteger)indexPath.row;
        session.nativeOrderKnown = YES;
        if (values[@"conversationType"] != nil) {
            session.conversationType = [values[@"conversationType"]
                unsignedLongLongValue];
        }
        [self scheduleAvatarLoadForSession:session
                                URLStrings:candidate[@"avatarURLs"]];
    }
    for (NSString *identity in self.sessionsByIdentity.allKeys.copy) {
        if (![currentIdentities containsObject:identity]) {
            [self.sessionsByIdentity removeObjectForKey:identity];
        }
    }
    [self publishSessions];
}

- (NSDictionary<NSString *, id> *)douyinIdentityValuesFromModel:(id)model {
    Class modelClass = NSClassFromString(MFObservedDouyinChatModelClass);
    if (model == nil || modelClass == Nil ||
        ![model isKindOfClass:modelClass]) {
        return nil;
    }
    id conversation = MFObservedInvokeObjectGetter(
        model, modelClass, @"conversation", @"AwemeCore",
        MFObservedDouyinConversationOffset);
    NSString *sessionID = MFObservedDouyinSessionIDFromModel(model);
    NSDictionary<NSString *, id> *conversationValues = [self
        douyinIdentityValuesFromConversation:conversation
                            expectedSessionID:sessionID];
    if (conversationValues == nil) {
        return nil;
    }
    NSMutableDictionary<NSString *, id> *values =
        [conversationValues mutableCopy];
    NSArray<NSString *> *avatarURLs =
        MFObservedDouyinAvatarURLsFromModel(model);
    if (avatarURLs.count > 0) {
        values[@"avatarURLs"] = avatarURLs;
    }
    return [values copy];
}

- (NSDictionary<NSString *, id> *)douyinIdentityValuesFromConversation:
        (id)conversation
                        expectedSessionID:(NSString *)sessionID {
    Class conversationClass = NSClassFromString(
        MFObservedDouyinConversationClass);
    NSUInteger conversationDepth = NSNotFound;
    if (!MFObservedClassMatchesExpectedBase(
            conversation, conversationClass, 3, &conversationDepth)) {
        return nil;
    }
    NSString *conversationID = MFObservedStringFromValue(
        MFObservedInvokeObjectGetter(
            conversation, conversationClass, @"identifier", @"AwemeCore",
            MFObservedDouyinConversationIdentifierOffset));
    NSString *shortID = MFObservedStringFromValue(
        MFObservedInvokeObjectGetter(
            conversation, conversationClass, @"shortID", @"AwemeCore",
            MFObservedDouyinConversationShortIDOffset));
    uint64_t conversationType = 0;
    BOOL conversationTypeKnown = MFObservedInvokeUnsignedIntegerGetter(
        conversation, conversationClass, @"type", @"AwemeCore",
        MFObservedDouyinConversationTypeOffset, &conversationType);
    int64_t sortOrder = 0;
    BOOL sortOrderKnown = MFObservedInvokeSignedIntegerGetter(
        conversation, conversationClass, @"sortOrder", "q16@0:8",
        @"AwemeCore", MFObservedDouyinConversationSortOrderOffset,
        &sortOrder);
    BOOL exactSessionIdentifier = sessionID.length == 0 ||
        [sessionID isEqualToString:conversationID];
    if (!exactSessionIdentifier ||
        !MFObservedIdentityComponent(conversationID, 12) ||
        shortID.length != 19 ||
        !MFObservedIdentityComponent(shortID, 19) ||
        !conversationTypeKnown || conversationType == 0 ||
        !sortOrderKnown ||
        conversationType > UINT32_MAX) {
        return nil;
    }
    NSString *nickname = MFObservedStringFromValue(
        MFObservedInvokeObjectGetter(
            conversation, conversationClass, @"name", @"AwemeCore",
            MFObservedDouyinConversationNameOffset));
    id icon = MFObservedInvokeObjectGetter(
        conversation, conversationClass, @"icon", @"AwemeCore",
        MFObservedDouyinConversationIconOffset);
    NSArray<NSString *> *avatarURLs =
        MFObservedDouyinAvatarURLsFromValue(icon);
    NSMutableDictionary<NSString *, id> *values = [@{
        @"conversationID": conversationID,
        @"shortID": shortID,
        @"sessionID": sessionID.length > 0 ? sessionID : conversationID,
        @"exactSessionIdentifier": @"1",
        @"conversationType": @(conversationType),
        @"sortOrder": @(sortOrder),
        @"nickname": nickname.length <= 256 ? nickname : @"",
        @"conversationDepth": [NSString stringWithFormat:@"%lu",
            (unsigned long)conversationDepth]
    } mutableCopy];
    if (avatarURLs.count > 0) {
        values[@"avatarURLs"] = avatarURLs;
    }
    return [values copy];
}

- (void)scheduleDouyinGlobalBootstrapAttempt:(NSUInteger)attempt {
    if (!self.started ||
        ![self.platformIdentifier isEqualToString:@"douyin"] ||
        self.douyinGlobalBootstrapComplete) {
        return;
    }
    if (attempt == 0) {
        if (self.douyinGlobalBootstrapScheduled) {
            return;
        }
        self.douyinGlobalBootstrapScheduled = YES;
    }
    if (attempt >= MFObservedDouyinBootstrapMaximumAttempts) {
        self.douyinGlobalBootstrapScheduled = NO;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-global-bootstrap attempt=%lu ready=0 exhausted=1 identityLogged=0 nicknameLogged=0 avatarURLLogged=0",
              (unsigned long)attempt);
        return;
    }
    NSTimeInterval delay = attempt == 0 ? 0.0 : 0.2 * attempt;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil ||
            strongSelf.douyinGlobalBootstrapComplete) {
            return;
        }
        [strongSelf refreshDouyinGlobalInventory];
        if (strongSelf.douyinGlobalBootstrapComplete) {
            strongSelf.douyinGlobalBootstrapScheduled = NO;
        } else {
            [strongSelf scheduleDouyinGlobalBootstrapAttempt:attempt + 1];
        }
    });
}

- (BOOL)refreshDouyinGlobalInventory {
    Class factoryClass = NSClassFromString(MFObservedDouyinCoreFactoryClass);
    Class managerClass = NSClassFromString(
        MFObservedDouyinGlobalChatManagerClass);
    Class modelClass = NSClassFromString(MFObservedDouyinChatModelClass);
    Class conversationClass = NSClassFromString(
        MFObservedDouyinConversationClass);
    id factory = MFObservedInvokeClassObjectGetter(
        factoryClass, @"sharedInstance", @"AwemeCore",
        MFObservedDouyinCoreFactorySharedOffset);
    id manager = MFObservedInvokeObjectGetter(
        factory, factoryClass, @"chatDataManager", @"AwemeCore",
        MFObservedDouyinGlobalChatManagerOffset);
    id candidate = MFObservedInvokeObjectGetter(
        manager, managerClass, @"chatDict", @"AwemeCore",
        MFObservedDouyinGlobalChatDictionaryOffset);
    NSDictionary *chatDictionary = nil;
    @try {
        chatDictionary = [candidate isKindOfClass:NSDictionary.class] ?
            [candidate copy] : nil;
    } @catch (__unused NSException *exception) {
        chatDictionary = nil;
    }
    if (chatDictionary.count == 0 ||
        chatDictionary.count > MFObservedMaximumSessions) {
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-global-bootstrap ready=0 rawCount=%lu accepted=0 directConversationCount=0 modelCount=0 rejected=0 exactABI=%d identityLogged=0 nicknameLogged=0 avatarURLLogged=0",
              (unsigned long)chatDictionary.count,
              factory != nil && manager != nil && chatDictionary != nil);
        return NO;
    }
    NSMutableSet<NSString *> *currentIdentities = [NSMutableSet set];
    NSUInteger accepted = 0;
    NSUInteger directConversationCount = 0;
    NSUInteger modelCount = 0;
    NSUInteger rejected = 0;
    NSMutableArray<NSDictionary<NSString *, id> *> *inventoryCandidates =
        [NSMutableArray arrayWithCapacity:chatDictionary.count];
    for (id value in chatDictionary.allValues) {
        NSDictionary<NSString *, id> *values = nil;
        id nativeAnchor = value;
        NSData *avatarData = nil;
        if (MFObservedClassMatchesExpectedBase(
                value, conversationClass, 3, NULL)) {
            directConversationCount += 1;
            values = [self douyinIdentityValuesFromConversation:value
                                              expectedSessionID:nil];
        } else if ([value isKindOfClass:modelClass]) {
            modelCount += 1;
            values = [self douyinIdentityValuesFromModel:value];
            avatarData = MFObservedDouyinAvatarDataFromModel(value);
        }
        NSString *conversationID = values[@"conversationID"];
        NSString *shortID = values[@"shortID"];
        NSString *identity = values == nil ? nil :
            [NSString stringWithFormat:@"douyin|%@|%@",
                conversationID, shortID];
        if (identity.length == 0 ||
            [currentIdentities containsObject:identity]) {
            rejected += 1;
            continue;
        }
        [currentIdentities addObject:identity];
        [inventoryCandidates addObject:@{
            @"identity": identity,
            @"values": values,
            @"nativeAnchor": nativeAnchor,
            @"avatarData": avatarData ?: NSNull.null
        }];
    }
    NSArray<NSDictionary<NSString *, id> *> *nativeCandidates =
        [inventoryCandidates sortedArrayUsingComparator:^NSComparisonResult(
            NSDictionary<NSString *, id> *left,
            NSDictionary<NSString *, id> *right) {
            int64_t leftOrder =
                [left[@"values"][@"sortOrder"] longLongValue];
            int64_t rightOrder =
                [right[@"values"][@"sortOrder"] longLongValue];
            if (leftOrder > rightOrder) {
                return NSOrderedAscending;
            }
            if (leftOrder < rightOrder) {
                return NSOrderedDescending;
            }
            return [left[@"identity"] compare:right[@"identity"]];
        }];
    NSUInteger nativeOrder = 0;
    for (NSDictionary<NSString *, id> *inventoryCandidate in
            nativeCandidates) {
        NSString *identity = inventoryCandidate[@"identity"];
        NSDictionary<NSString *, id> *values =
            inventoryCandidate[@"values"];
        NSData *avatarData =
            [inventoryCandidate[@"avatarData"] isKindOfClass:NSData.class] ?
                inventoryCandidate[@"avatarData"] : nil;
        MFObservedPlatformSession *session = [self
            upsertIdentity:identity
            nickname:values[@"nickname"] ?: @""
            avatarData:avatarData
            realAvatar:avatarData.length > 0];
        if (session == nil) {
            rejected += 1;
            continue;
        }
        session.nativeAnchor = inventoryCandidate[@"nativeAnchor"];
        session.nativeListIdentity = values[@"sessionID"];
        session.nativeOrder = nativeOrder++;
        session.nativeOrderKnown = YES;
        session.conversationType = [values[@"conversationType"]
            unsignedLongLongValue];
        [self scheduleAvatarLoadForSession:session
                                URLStrings:values[@"avatarURLs"]];
        accepted += 1;
    }
    BOOL complete = accepted > 0 && rejected == 0 &&
        accepted == chatDictionary.count;
    if (complete) {
        for (NSString *identity in self.sessionsByIdentity.allKeys.copy) {
            if (![currentIdentities containsObject:identity]) {
                [self.sessionsByIdentity removeObjectForKey:identity];
            }
        }
    }
    self.douyinGlobalBootstrapComplete = complete;
    if (accepted > 0) {
        [self publishSessions];
    }
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-global-bootstrap ready=%d rawCount=%lu accepted=%lu directConversationCount=%lu modelCount=%lu rejected=%lu exactABI=1 identityLogged=0 nicknameLogged=0 avatarURLLogged=0",
          complete,
          (unsigned long)chatDictionary.count,
          (unsigned long)accepted,
          (unsigned long)directConversationCount,
          (unsigned long)modelCount,
          (unsigned long)rejected);
    return complete;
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
            if (left.nativeOrderKnown && !right.nativeOrderKnown) {
                return NSOrderedAscending;
            }
            if (!left.nativeOrderKnown && right.nativeOrderKnown) {
                return NSOrderedDescending;
            }
            if (left.nativeOrder < right.nativeOrder) {
                return NSOrderedAscending;
            }
            if (left.nativeOrder > right.nativeOrder) {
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
            @"hasUnread": @NO,
            @"avatarIsPlaceholder": @(session.avatarIsPlaceholder)
        }];
    }
    if (records.count == 0) {
        return;
    }
    if ([records isEqualToArray:self.lastCompletedPublicationRecords]) {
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
                id avatarCacheReal = mapping[@"avatarCacheReal"];
                if (recordID.length == 0 || avatarCacheReal == nil ||
                    CFGetTypeID((__bridge CFTypeRef)avatarCacheReal) !=
                        CFBooleanGetTypeID()) {
                    complete = NO;
                    continue;
                }
                byRecordID[recordID] = mapping;
            }
            NSUInteger avatarCacheRealCount = 0;
            if (complete) {
                [strongSelf.sessionsByHandle removeAllObjects];
                for (MFObservedPlatformSession *session in
                        strongSelf.sessionsByIdentity.allValues) {
                    NSDictionary *mapping =
                        byRecordID[session.clientRecordID];
                    NSString *handle = mapping[@"opaqueHandle"];
                    if (handle.length != 36) {
                        complete = NO;
                        break;
                    }
                    BOOL avatarCacheReal =
                        [mapping[@"avatarCacheReal"] boolValue];
                    session.opaqueHandle = handle;
                    session.avatarCacheReal = avatarCacheReal;
                    strongSelf.sessionsByHandle[handle] = session;
                    avatarCacheRealCount += avatarCacheReal;
                    if (avatarCacheReal) {
                        [strongSelf.avatarTasks[session.identity] cancel];
                        [strongSelf.queuedAvatarIdentities
                            removeObject:session.identity];
                        NSIndexSet *queuedIndexes =
                            [strongSelf.avatarLoadQueue
                                indexesOfObjectsPassingTest:^BOOL(
                                    MFObservedPlatformSession *candidate,
                                    __unused NSUInteger index,
                                    __unused BOOL *stop) {
                                    return [candidate.identity
                                        isEqualToString:session.identity];
                                }];
                        [strongSelf.avatarLoadQueue
                            removeObjectsAtIndexes:queuedIndexes];
                        session.avatarURLsExhausted = YES;
                    }
                }
            }
            if (complete) {
                strongSelf.lastCompletedPublicationRecords = [records copy];
                for (MFObservedPlatformSession *session in
                        strongSelf.sessionsByIdentity.allValues) {
                    if (session.avatarIsPlaceholder &&
                        !session.avatarCacheReal) {
                        [strongSelf enqueueAvatarLoadForSession:session];
                    }
                }
            }
            strongSelf.publishInFlight = NO;
            BOOL republish = strongSelf.publishPending;
            strongSelf.publishPending = NO;
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=publish-completed platform=%@ records=%lu mappings=%lu complete=%d avatarCacheReal=%lu activeAvatarLoads=%lu queuedAvatarLoads=%lu identityLogged=0 avatarBytesLogged=0",
                  strongSelf.platformIdentifier,
                  (unsigned long)records.count,
                  (unsigned long)mappings.count,
                  complete,
                  (unsigned long)avatarCacheRealCount,
                  (unsigned long)strongSelf.activeAvatarLoadCount,
                  (unsigned long)strongSelf.avatarLoadQueue.count);
            if (republish) {
                [strongSelf publishSessions];
            }
        }];
    if (!accepted) {
        self.publishInFlight = NO;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=publish-rejected platform=%@ records=%lu synchronous=1 identityLogged=0 avatarBytesLogged=0",
              self.platformIdentifier, (unsigned long)records.count);
    }
}

- (void)beginPendingActivationForSession:(MFObservedPlatformSession *)session
                              completion:
        (MFPlatformQuickReplyClientAcknowledgement)ack {
    if (session == nil || ack == nil) {
        return;
    }
    MFPlatformQuickReplyClientAcknowledgement superseded =
        self.pendingActivationAck;
    self.pendingActivationSequence += 1;
    uint64_t sequence = self.pendingActivationSequence;
    self.pendingActivationIdentity = [session.identity copy];
    self.pendingActivationAck = [ack copy];
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=activation-pending platform=%@ deadlineMilliseconds=2000 identityLogged=0",
          self.platformIdentifier);
    if (superseded != nil) {
        superseded(NO, @"superseded");
    }
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf.pendingActivationSequence != sequence) {
            return;
        }
        for (UIViewController *controller in
                MFObservedContainedControllers()) {
            NSString *identity =
                [strongSelf.platformIdentifier isEqualToString:@"qq"] ?
                    MFObservedQQIdentityFromController(controller) :
                    MFObservedDouyinIdentityFromController(controller);
            [strongSelf completePendingActivationWithIdentity:identity];
            if (strongSelf.pendingActivationSequence != sequence ||
                strongSelf.pendingActivationAck == nil) {
                break;
            }
        }
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MFObservedActivationDeadlineSeconds * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil ||
            strongSelf.pendingActivationSequence != sequence ||
            strongSelf.pendingActivationAck == nil) {
            return;
        }
        for (UIViewController *controller in
                MFObservedContainedControllers()) {
            NSString *identity =
                [strongSelf.platformIdentifier isEqualToString:@"qq"] ?
                    MFObservedQQIdentityFromController(controller) :
                    MFObservedDouyinIdentityFromController(controller);
            [strongSelf completePendingActivationWithIdentity:identity];
            if (strongSelf.pendingActivationAck == nil) {
                return;
            }
        }
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=activation-deadline platform=%@ settledIdentityPresent=0 matched=0 identityLogged=0",
              strongSelf.platformIdentifier);
        [strongSelf finishPendingActivationSuccess:NO
                                             reason:@"settle-failed"
                                           sequence:sequence];
    });
}

- (void)completePendingActivationWithIdentity:(NSString *)identity {
    if (self.pendingActivationAck == nil || identity.length == 0 ||
        ![identity isEqualToString:self.pendingActivationIdentity]) {
        return;
    }
    [self finishPendingActivationSuccess:YES
                                  reason:@"completed"
                                sequence:self.pendingActivationSequence];
}

- (void)finishPendingActivationSuccess:(BOOL)success
                                 reason:(NSString *)reason
                               sequence:(uint64_t)sequence {
    if (sequence != self.pendingActivationSequence ||
        self.pendingActivationAck == nil) {
        return;
    }
    NSString *identity = self.pendingActivationIdentity;
    MFPlatformQuickReplyClientAcknowledgement ack =
        self.pendingActivationAck;
    self.pendingActivationIdentity = nil;
    self.pendingActivationAck = nil;
    if (success) {
        MFObservedPlatformSession *session =
            self.sessionsByIdentity[identity];
        session.activationCount += 1;
        self.selectedIdentity = identity;
        [self publishSessions];
    }
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=activation-settled platform=%@ targetPresent=1 settledIdentityPresent=%d matched=%d identityLogged=0 reason=%@",
          self.platformIdentifier, success, success, reason);
    ack(success, reason);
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
    NSUInteger nativeListIdentityMatches = 0;
    if (usesNativeListIdentity) {
        for (MFObservedPlatformSession *candidate in
                self.sessionsByIdentity.allValues) {
            nativeListIdentityMatches += [candidate.nativeListIdentity
                isEqualToString:session.nativeListIdentity];
        }
    }
    BOOL matchedFullIdentity = NO;
    BOOL matchedExistingSessionID = NO;
    for (NSUInteger index = 0; index < [(NSArray *)list count]; index += 1) {
        NSDictionary *values =
            [self douyinIdentityValuesFromModel:list[index]];
        NSString *candidateIdentity = values == nil ? nil :
            [NSString stringWithFormat:@"douyin|%@|%@",
                values[@"conversationID"], values[@"shortID"]];
        BOOL fullIdentityMatched = [candidateIdentity
            isEqualToString:session.identity];
        BOOL existingSessionIDMatched = NO;
        if (values == nil && usesNativeListIdentity &&
            nativeListIdentityMatches == 1) {
            NSString *candidateSessionID =
                MFObservedDouyinSessionIDFromModel(list[index]);
            existingSessionIDMatched = [candidateSessionID
                isEqualToString:session.nativeListIdentity];
        }
        BOOL matched = fullIdentityMatched || existingSessionIDMatched;
        if (matched) {
            if (foundIndex != NSNotFound) {
                return NO;
            }
            foundIndex = index;
            session.nativeAnchor = list[index];
            matchedFullIdentity = fullIdentityMatched;
            matchedExistingSessionID = existingSessionIDMatched;
        }
    }
    if (foundIndex == NSNotFound || tableView.numberOfSections != 1 ||
        foundIndex >= (NSUInteger)[tableView numberOfRowsInSection:0]) {
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-row-resolved nativeListIdentity=%d nativeListIdentityUnique=%d listCount=%lu found=0 fullIdentity=0 existingSessionID=0 tableSections=%ld identityLogged=0",
              usesNativeListIdentity,
              nativeListIdentityMatches == 1,
              (unsigned long)[(NSArray *)list count],
              (long)tableView.numberOfSections);
        return NO;
    }
    if (indexPathOut != NULL) {
        *indexPathOut = [NSIndexPath indexPathForRow:(NSInteger)foundIndex
                                           inSection:0];
    }
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-row-resolved nativeListIdentity=%d nativeListIdentityUnique=%d listCount=%lu found=1 fullIdentity=%d existingSessionID=%d tableSections=1 identityLogged=0",
          usesNativeListIdentity,
          nativeListIdentityMatches == 1,
          (unsigned long)[(NSArray *)list count],
          matchedFullIdentity,
          matchedExistingSessionID);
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
        UIViewController *listController =
            self.latestQQRecentController ?: session.listController;
        UINavigationController *navigation =
            listController.navigationController;
        NSArray<UIViewController *> *stack = navigation.viewControllers;
        UIViewController *root = stack.firstObject;
        Class listClass = NSClassFromString(
            MFObservedQQRecentControllerClass);
        Class chatClass = NSClassFromString(MFObservedQQControllerOwner);
        BOOL rootMatched = navigation != nil && listClass != Nil &&
            root == listController &&
            [root isKindOfClass:listClass];
        BOOL stackAtRoot = rootMatched && stack.count == 1 &&
            navigation.topViewController == root;
        BOOL stackAtChat = rootMatched && stack.count == 2 &&
            chatClass != Nil &&
            [navigation.topViewController isKindOfClass:chatClass];
        BOOL connectorReady = MFObservedOriginalQQCollectionSelect != NULL &&
            MFObservedQQCollectionSelectAdmission;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-activation-preflight navigationPresent=%d rootMatched=%d stackCount=%lu stackAtRoot=%d stackAtChat=%d connectorReady=%d identityLogged=0",
              navigation != nil,
              rootMatched,
              (unsigned long)stack.count,
              stackAtRoot,
              stackAtChat,
              connectorReady);
        if (!rootMatched || (!stackAtRoot && !stackAtChat) ||
            !connectorReady) {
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
                [popped containsObject:previousTop];
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-root-reset attempted=1 poppedCount=%lu accepted=%d identityLogged=0",
                  (unsigned long)popped.count,
                  resetAccepted);
            if (!resetAccepted) {
                ack(NO, @"native-failed");
                return;
            }
        } else {
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-root-reset attempted=0 poppedCount=0 accepted=1 identityLogged=0");
        }
        id part = nil;
        NSArray *contacts = nil;
        NSDictionary *indexMap = nil;
        UICollectionView *collection = nil;
        if (![self qqListContextFromController:listController
                                          part:&part
                                      contacts:&contacts
                                      indexMap:&indexMap
                                    collection:&collection]) {
            ack(NO, @"not-ready");
            return;
        }
        id targetContact = nil;
        NSIndexPath *targetIndexPath = nil;
        NSUInteger matchCount = 0;
        NSUInteger mapValueKind = 0;
        for (id contact in contacts) {
            NSString *identity =
                MFObservedQQIdentityFromCurrentContact(contact);
            if (![identity isEqualToString:session.identity]) {
                continue;
            }
            NSIndexPath *candidate = [self qqIndexPathForContact:contact
                                                        contacts:contacts
                                                        indexMap:indexMap
                                                      collection:collection
                                                    mapValueKind:&mapValueKind];
            if (candidate == nil) {
                continue;
            }
            matchCount += 1;
            targetContact = contact;
            targetIndexPath = candidate;
        }
        UIWindow *listWindow = listController.viewIfLoaded.window;
        BOOL surfaceReady = matchCount == 1 && targetContact != nil &&
            targetIndexPath != nil && collection.window != nil &&
            collection.window == listWindow &&
            listWindow.windowScene != nil;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-row-resolved rawCount=%lu matchCount=%lu found=%d mapValueKind=%lu surfaceReady=%d identityLogged=0",
              (unsigned long)contacts.count,
              (unsigned long)matchCount,
              targetIndexPath != nil,
              (unsigned long)mapValueKind,
              surfaceReady);
        if (!surfaceReady) {
            ack(NO, @"not-ready");
            return;
        }
        session.nativeAnchor = targetContact;
        session.connectorAnchor = part;
        session.listController = listController;
        session.listIndexPath = targetIndexPath;
        id delegate = collection.delegate;
        @try {
            MFObservedOriginalQQCollectionSelect(delegate,
                NSSelectorFromString(
                    @"collectionView:didSelectItemAtIndexPath:"),
                collection, targetIndexPath);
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
        NSUInteger rootRuntimeDepth = NSNotFound;
        BOOL rootBaseMatched = navigation != nil &&
            MFObservedClassMatchesExpectedBase(
                root, rootClass, 3, &rootRuntimeDepth);
        UIViewController *listController = nil;
        if (rootBaseMatched && MFObservedControllerContainsDescendant(
                root, latestListController)) {
            listController = latestListController;
        } else if (rootBaseMatched && MFObservedControllerContainsDescendant(
                root, storedListController)) {
            listController = storedListController;
        }
        BOOL stackAtRoot = rootBaseMatched && stack.count == 1 &&
            navigation.topViewController == root;
        BOOL stackAtChat = rootBaseMatched && stack.count == 2 &&
            chatClass != Nil &&
            [navigation.topViewController isKindOfClass:chatClass];
        BOOL connectorReady = MFObservedOriginalDouyinSelect != NULL &&
            MFObservedDouyinSelectAdmission;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-activation-preflight navigationPresent=%d rootBaseMatched=%d rootRuntimeDepth=%lu stackCount=%lu stackAtRoot=%d stackAtChat=%d listContained=%d connectorReady=%d identityLogged=0",
              navigation != nil,
              rootBaseMatched,
              (unsigned long)rootRuntimeDepth,
              (unsigned long)stack.count,
              stackAtRoot,
              stackAtChat,
              listController != nil,
              connectorReady);
        BOOL listRouteReady = navigation != nil && rootBaseMatched &&
            listController != nil && (stackAtRoot || stackAtChat) &&
            connectorReady;
        if (listRouteReady && stackAtChat) {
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
                listRouteReady = NO;
            }
        }
        BOOL routed = NO;
        if (listRouteReady) {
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
            if (listSurfaceReady &&
                [self douyinResolveCurrentIndexForSession:session
                                                tableView:tableView
                                                indexPath:&indexPath]) {
                BOOL rowMaterialized =
                    [tableView cellForRowAtIndexPath:indexPath] != nil;
                NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-list-route-admission rowMaterialized=%d fallbackToHighLevel=%d identityLogged=0",
                      rowMaterialized,
                      !rowMaterialized);
                if (!rowMaterialized) {
                    indexPath = nil;
                }
            }
            if (indexPath != nil) {
                @try {
                    MFObservedOriginalDouyinSelect(listController,
                        NSSelectorFromString(
                            @"adapter_tableView:didSelectRowAtIndexPath:isFromAvatar:"),
                        tableView, indexPath, NO);
                    routed = YES;
                    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-route-invoked route=list-selection identityLogged=0");
                } @catch (__unused NSException *exception) {
                    ack(NO, @"native-failed");
                    return;
                }
            }
        }
        if (!routed) {
            NSArray<NSString *> *identityParts =
                [session.identity componentsSeparatedByString:@"|"];
            NSString *conversationID = identityParts.count == 3 ?
                identityParts[1] : nil;
            UIViewController *fromController =
                MFObservedCurrentVisibleController();
            Class transferClass = NSClassFromString(
                MFObservedDouyinHighLevelTransferClass);
            Class transferMetaClass = object_getClass(transferClass);
            SEL transferSelector = NSSelectorFromString(
                @"transferToMessageVCWithConversationID:conversationType:fromVC:extension:completion:");
            IMP transferImplementation = NULL;
            BOOL transferReady =
                MFObservedIdentityComponent(conversationID, 12) &&
                session.conversationType > 0 &&
                session.conversationType <= UINT32_MAX &&
                fromController != nil && transferClass != Nil &&
                transferMetaClass != Nil && MFObservedMethodContract(
                    transferMetaClass, transferSelector,
                    "v56@0:8@16Q24@32@40@?48", @"AwemeCore",
                    MFObservedDouyinHighLevelTransferOffset,
                    &transferImplementation);
            Class modelClass = NSClassFromString(
                MFObservedDouyinChatModelClass);
            id routeModel = [session.nativeAnchor
                isKindOfClass:modelClass] ? session.nativeAnchor : nil;
            BOOL routeFromIM = NO;
            BOOL routeFromIMKnown = MFObservedInvokeBoolGetter(
                routeModel, modelClass, @"isFromIMSDK", @"AwemeCore",
                MFObservedDouyinIsFromIMSDKOffset, &routeFromIM);
            int64_t routeModelType = 0;
            BOOL routeModelTypeKnown = MFObservedInvokeSignedIntegerGetter(
                routeModel, modelClass, @"type", "q16@0:8", @"AwemeCore",
                MFObservedDouyinModelTypeOffset, &routeModelType);
            int64_t routeServiceType = 0;
            BOOL routeServiceTypeKnown =
                MFObservedInvokeSignedIntegerGetter(
                    routeModel, modelClass, @"serviceType", "q16@0:8",
                    @"AwemeCore", MFObservedDouyinServiceTypeOffset,
                    &routeServiceType);
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-high-level-preflight ready=%d conversationTypeKnown=%d fromControllerPresent=%d route=high-level-transfer routeModelPresent=%d fromIMKnown=%d fromIM=%d modelTypeKnown=%d modelType=%lld serviceTypeKnown=%d serviceType=%lld identityLogged=0",
                  transferReady, session.conversationType > 0,
                  fromController != nil,
                  routeModel != nil,
                  routeFromIMKnown,
                  routeFromIM,
                  routeModelTypeKnown,
                  (long long)routeModelType,
                  routeServiceTypeKnown,
                  (long long)routeServiceType);
            if (!transferReady) {
                ack(NO, @"not-ready");
                return;
            }
            void (^routeCompletion)(id) = ^(id firstArgument) {
                BOOL errorObject = [firstArgument isKindOfClass:NSError.class];
                NSError *error = errorObject ? firstArgument : nil;
                NSLog(@"[MeiFlow] platform-quick-reply-diagnostic event=douyin-high-level-completion firstArgumentPresent=%d firstArgumentClass=%@ isNSError=%d errorCode=%lld errorDomainPresent=%d errorDescriptionLogged=0 errorDomainLogged=0 identityLogged=0 contentCaptured=0",
                      firstArgument != nil,
                      firstArgument == nil ? @"" :
                          NSStringFromClass([firstArgument class]),
                      errorObject,
                      (long long)error.code,
                      error.domain.length > 0);
            };
            @try {
                ((void (*)(id, SEL, id, uint64_t, id, id, id))(void *)
                    transferImplementation)(
                        transferClass, transferSelector, conversationID,
                        session.conversationType, fromController, nil,
                        routeCompletion);
                routed = YES;
                NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-route-invoked route=high-level-transfer nativeOrderKnown=%d nativeOrder=%lu avatarPlaceholder=%d completionAttached=1 identityLogged=0",
                      session.nativeOrderKnown,
                      (unsigned long)session.nativeOrder,
                      session.avatarIsPlaceholder);
            } @catch (__unused NSException *exception) {
                ack(NO, @"native-failed");
                return;
            }
        }
    }
    [self beginPendingActivationForSession:session completion:ack];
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
