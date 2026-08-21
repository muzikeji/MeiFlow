#import "MFObservedPlatformQuickReplyProbe.h"

#import "MFPlatformQuickReplyTransport.h"
#import "MFQuickReplyLimits.h"
#import "MFGlobalDockActivationCoordinator.h"

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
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
static NSString * const MFObservedQQCurrentContactClass =
    @"OCRecentContactInfo";
static uint64_t const MFObservedQQCurrentIDOffset = 103705188;
static uint64_t const MFObservedQQCurrentContactIDOffset = 103705208;
static uint64_t const MFObservedQQCurrentDiffIdentifierOffset = 144557636;
static uint64_t const MFObservedQQCurrentChatTypeOffset = 103705240;
static uint64_t const MFObservedQQCurrentSessionTypeOffset = 103705684;
static uint64_t const MFObservedQQCurrentPeerUIDOffset = 103705292;
static uint64_t const MFObservedQQCurrentPeerUINOffset = 103705312;
static uint64_t const MFObservedQQCurrentPeerNameOffset = 103705468;
static uint64_t const MFObservedQQCurrentAvatarURLOffset = 103705528;
static uint64_t const MFObservedQQCurrentAvatarPathOffset = 103705548;
// QQ 9.3.35.609 global recent-contact service. Candidate 105 only invokes
// the class/session/service getters and the synchronous read-only list getter;
// the two jump methods are contract-checked but never called.
static NSString * const MFObservedQQKernelWrapperClass =
    @"QZNTKernelServiceWrapper";
static uint64_t const MFObservedQQCurrentWrapperSessionOffset = 0xF1C7AA4;
static NSString * const MFObservedQQWrapperSessionClass =
    @"OCIQQNTWrapperSession";
static uint64_t const MFObservedQQRecentServiceOffset = 0x622D110;
static NSString * const MFObservedQQRecentServiceClass =
    @"OCIKernelRecentContactService";
static uint64_t const MFObservedQQRecentAddListenerOffset = 0x619B438;
static NSString * const MFObservedQQRecentListenerProtocol =
    @"OCIKernelRecentContactListener";
static uint64_t const MFObservedQQUnreadCountOffset = 0x62E6CF0;
static NSString * const MFObservedQQProAvatarViewClass =
    @"_TtC9ProAvatar13ProAvatarView";
static NSString * const MFObservedQQProAvatarServiceClass =
    @"_TtC9ProAvatar16ProAvatarService";
static uint64_t const MFObservedQQProAvatarListBindOffset = 157191448;
static uint64_t const MFObservedQQProAvatarLoadOffset = 157186724;
static uint64_t const MFObservedQQProAvatarGetImageOffset = 157187592;
static uint64_t const MFObservedQQProAvatarMemoryOffset = 157156384;
static uint64_t const MFObservedQQProAvatarAsyncLoadOffset = 157161168;
static uint64_t const MFObservedQQProAvatarPathOffset = 157169508;
static NSString * const MFObservedQQControllerOwner =
    @"NTAIOChat.NTAIOChatViewController";
static NSString * const MFObservedQQDataLineController =
    @"DataLineAIOChat.DataLineAIOChatViewController";
static uint64_t const MFObservedQQContextOffset = 134031840;
static NSString * const MFObservedQQContextClass =
    @"AIOChatParameter.AIOChatContext";
static uint64_t const MFObservedQQChatTypeOffset = 40668300;
static uint64_t const MFObservedQQPeerUIDOffset = 40668380;
static uint64_t const MFObservedQQPeerUINOffset = 40668464;
static NSString * const MFObservedDouyinListController =
    @"AWEIMChatListViewController";
static NSString * const MFObservedDouyinListCellClass =
    @"AWEIMChatListCommonCell";
static uint64_t const MFObservedDouyinListCellAvatarContainerOffset =
    523838148;
static uint64_t const MFObservedDouyinSelectOffset = 524069020;
static uint64_t const MFObservedDouyinChatListOffset = 524087788;
static NSString * const MFObservedDouyinChatModelClass =
    @"AWEIMChatModel";
static uint64_t const MFObservedDouyinSessionIDOffset = 524127672;
static uint64_t const MFObservedDouyinAvatarImageOffset = 524115272;
static uint64_t const MFObservedDouyinAvatarOffset = 524117960;
static uint64_t const MFObservedDouyinIsFromIMSDKOffset = 524098428;
static uint64_t const MFObservedDouyinDSAvatarImageOffset = 524138148;
static uint64_t const MFObservedDouyinModelTypeOffset = 524127680;
static uint64_t const MFObservedDouyinServiceTypeOffset = 524127688;
static uint64_t const MFObservedDouyinAvatarForKVOOffset = 524127736;
static uint64_t const MFObservedDouyinUnreadCountOffset = 524127776;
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
static uint64_t const MFObservedDouyinSecondaryAvatarURLModelOffset =
    524127752;
static uint64_t const MFObservedDouyinAvatarIconURLModelOffset = 524127760;
static uint64_t const MFObservedDouyinCustomizedAvatarBlockOffset =
    524090444;
static NSString * const MFObservedDouyinAvatarUtilityClass =
    @"AWEIMAvatarUtility";
static uint64_t const MFObservedDouyinAvatarUtilitySharedOffset = 521445168;
static uint64_t const MFObservedDouyinAvatarUtilityLoadOffset = 521445284;
static NSString * const MFObservedDouyinAvatarCacheManagerClass =
    @"AWEIMAvatarCacheManager";
static uint64_t const MFObservedDouyinAvatarPlaceholderOffset = 521443972;
static uint64_t const MFObservedDouyinAvatarCancelOffset = 521466820;
static uint64_t const MFObservedDouyinListSetChatListOffset = 524033260;
static uint64_t const MFObservedDouyinChatsUpdatedLegacyOffset = 518008152;
static uint64_t const MFObservedDouyinChatsUpdatedOffset = 518009592;
static uint64_t const MFObservedDouyinLoadSessionsOffset = 517997384;
static uint64_t const MFObservedDouyinDidLoadAllOffset = 518020480;
static NSString * const MFObservedDouyinBaseDataControllerClass =
    @"AWEIMBaseDataController";
static uint64_t const MFObservedDouyinBaseDataControllerSharedOffset = 523502468;
static uint64_t const MFObservedDouyinBaseCreateChildrenOffset = 523504180;
static uint64_t const MFObservedDouyinBaseSetupIMDataOffset = 523504856;
static uint64_t const MFObservedDouyinBaseHasMoreChatOffset = 523508256;
static uint64_t const MFObservedDouyinBaseLoadRemainingOffset = 523508328;
static uint64_t const MFObservedDouyinBaseChatArrayOffset = 523512756;
static uint64_t const MFObservedDouyinBaseChatDictionaryOffset = 523512828;
static uint64_t const MFObservedDouyinBaseFinishedFirstPageOffset = 523513008;
static uint64_t const MFObservedDouyinBaseChatDataControllerOffset = 523513056;
static NSString * const MFObservedDouyinRefactorDataControllerClass =
    @"AWEIMRefactorChatDataController";
static uint64_t const MFObservedDouyinRefactorLoadOffset = 524492500;
static uint64_t const MFObservedDouyinRefactorHasMoreOffset = 524494032;
static uint64_t const MFObservedDouyinRefactorHasMoreRemoteOffset =
    524494096;
static uint64_t const MFObservedDouyinRefactorChatCountOffset = 524494160;
static uint64_t const MFObservedDouyinRefactorChatDataManagerOffset =
    524527556;
static uint64_t const MFObservedDouyinRefactorConfigOffset = 524527636;
static NSString * const MFObservedDouyinConversationUtilClass =
    @"AWEIMCoreConversationUtil";
static uint64_t const MFObservedDouyinConvertChatModelOffset = 521608152;
static NSString * const MFObservedIESIMURLModelClass = @"IESIMURLModel";
static uint64_t const MFObservedIESIMURLModelURLListOffset = 523465648;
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
static NSUInteger const MFObservedQQAvatarDiagnosticMaximumEvents = 128;
static NSUInteger const MFObservedDouyinBootstrapMaximumAttempts = 10;
static NSTimeInterval const MFObservedActivationDeadlineSeconds = 2.0;
static NSTimeInterval const MFObservedAvatarRepublishDebounce = 0.75;
static NSTimeInterval const MFObservedAvatarRepublishMaximumLatency = 2.0;
static NSTimeInterval const MFObservedDouyinNativeAvatarTimeout = 12.0;
static NSTimeInterval const MFObservedQQNativeAvatarTimeout = 6.0;
static NSTimeInterval const MFObservedDouyinListRefreshDebounce = 0.12;
static NSTimeInterval const MFObservedUnreadDiagnosticDebounce = 0.18;
static NSUInteger const MFObservedDouyinFullInventoryMaximumPages = 16;
static NSTimeInterval const MFObservedDouyinFullInventoryPageTimeout = 8.0;
static NSTimeInterval const MFObservedDouyinFullInventoryTotalTimeout = 60.0;

typedef void (*MFObservedViewDidAppearIMP)(id, SEL, BOOL);
typedef void (*MFObservedQQCollectionSelectIMP)(id, SEL, id, id);
typedef void (*MFObservedQQAvatarListBindIMP)(id, SEL, id, int);
typedef void (*MFObservedQQAvatarLoadIMP)(id, SEL, id, int64_t, int64_t,
                                          int64_t, int64_t, id);
typedef void (*MFObservedDouyinSelectIMP)(id, SEL, id, id, BOOL);
typedef void (*MFObservedObjectEventIMP)(id, SEL, id);
typedef void (*MFObservedTwoObjectEventIMP)(id, SEL, id, id);

static MFObservedViewDidAppearIMP MFObservedOriginalViewDidAppear;
static MFObservedQQCollectionSelectIMP MFObservedOriginalQQCollectionSelect;
static MFObservedQQAvatarListBindIMP MFObservedOriginalQQAvatarListBind;
static MFObservedQQAvatarLoadIMP MFObservedOriginalQQAvatarLoad;
static IMP MFObservedQQAvatarGetImageImplementation;
static MFObservedDouyinSelectIMP MFObservedOriginalDouyinSelect;
static MFObservedObjectEventIMP MFObservedOriginalDouyinListSetChatList;
static MFObservedObjectEventIMP MFObservedOriginalDouyinChatsUpdatedLegacy;
static MFObservedObjectEventIMP MFObservedOriginalDouyinChatsUpdated;
static MFObservedTwoObjectEventIMP MFObservedOriginalDouyinDidLoadAll;
static BOOL MFObservedQQCollectionSelectAdmission;
static BOOL MFObservedQQAvatarListBindAdmission;
static BOOL MFObservedQQAvatarLoadAdmission;
static BOOL MFObservedQQAvatarGetImageAdmission;
static BOOL MFObservedDouyinSelectAdmission;
static BOOL MFObservedDouyinListUpdateAdmission;
static BOOL MFObservedDouyinChatsUpdatedLegacyAdmission;
static BOOL MFObservedDouyinChatsUpdatedAdmission;
static BOOL MFObservedDouyinDidLoadAllAdmission;

static void MFObservedViewDidAppearHook(UIViewController *controller,
                                        SEL selector,
                                        BOOL animated);
static void MFObservedQQCollectionSelectHook(id delegate,
                                              SEL selector,
                                              id collectionView,
                                              id indexPath);
static void MFObservedQQAvatarListBindHook(id view,
                                           SEL selector,
                                           id peerUIN,
                                           int chatType);
static void MFObservedQQAvatarLoadHook(id view,
                                       SEL selector,
                                       id identity,
                                       int64_t type,
                                       int64_t sceneID,
                                       int64_t size,
                                       int64_t shape,
                                       id parameter);
static void MFObservedDouyinSelectHook(id controller,
                                       SEL selector,
                                       id tableView,
                                       id indexPath,
                                       BOOL fromAvatar);
static void MFObservedDouyinListSetChatListHook(id controller,
                                                SEL selector,
                                                id chatList);
static void MFObservedDouyinChatsUpdatedHook(id manager,
                                             SEL selector,
                                             id chats);
static void MFObservedDouyinChatsUpdatedLegacyHook(id manager,
                                                   SEL selector,
                                                   id chats);
static void MFObservedDouyinDidLoadAllHook(id manager,
                                           SEL selector,
                                           id dataSource,
                                           id conversations);
static BOOL MFObservedMethodContract(Class owner,
                                     SEL selector,
                                     const char *types,
                                     NSString *imageName,
                                     uint64_t offset,
                                     IMP *implementation);

typedef void (^MFObservedAvatarCaptureHandler)(UIImage *image);
static const void *MFObservedAvatarCaptureHandlerKey =
    &MFObservedAvatarCaptureHandlerKey;
static const void *MFObservedQQAvatarBindingContextKey =
    &MFObservedQQAvatarBindingContextKey;

typedef struct {
    BOOL direct;
    BOOL primary;
    BOOL secondary;
    BOOL icon;
    BOOL customizedBlock;
} MFObservedDouyinAvatarSources;

static void MFObservedAvatarCaptureSetImage(id view,
                                            SEL selector,
                                            UIImage *image) {
    struct objc_super superInfo = {
        .receiver = view,
        .super_class = class_getSuperclass(object_getClass(view))
    };
    ((void (*)(struct objc_super *, SEL, id))(void *)objc_msgSendSuper)(
        &superInfo, selector, image);
    MFObservedAvatarCaptureHandler handler = objc_getAssociatedObject(
        view, MFObservedAvatarCaptureHandlerKey);
    if (handler != nil && [image isKindOfClass:UIImage.class] &&
        image.CGImage != NULL) {
        handler(image);
    }
}

static Class MFObservedDouyinAvatarCaptureViewClass(void) {
    static Class captureClass;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class baseClass = NSClassFromString(@"AWEIMCacheableImageView");
        if (baseClass == Nil ||
            ![baseClass isSubclassOfClass:UIImageView.class]) {
            return;
        }
        captureClass = objc_allocateClassPair(
            baseClass, "MFObservedDouyinAvatarCaptureView", 0);
        Method setter = class_getInstanceMethod(
            baseClass, @selector(setImage:));
        const char *types = setter == NULL ? NULL :
            method_getTypeEncoding(setter);
        if (captureClass == Nil || types == NULL ||
            strcmp(types, "v24@0:8@16") != 0 ||
            !class_addMethod(captureClass, @selector(setImage:),
                (IMP)MFObservedAvatarCaptureSetImage, types)) {
            if (captureClass != Nil) {
                objc_disposeClassPair(captureClass);
            }
            captureClass = Nil;
            return;
        }
        objc_registerClassPair(captureClass);
    });
    return captureClass;
}

static void MFObservedCancelDouyinAvatarCaptureView(UIImageView *view) {
    Class owner = NSClassFromString(@"AWEIMCacheableImageView");
    SEL selector = NSSelectorFromString(@"im_cancelImageLoad");
    IMP implementation = NULL;
    if (view == nil || !MFObservedMethodContract(
            owner, selector, "v16@0:8", @"AwemeCore",
            MFObservedDouyinAvatarCancelOffset, &implementation) ||
        ![view isKindOfClass:owner]) {
        return;
    }
    @try {
        ((void (*)(id, SEL))(void *)implementation)(view, selector);
    } @catch (__unused NSException *exception) {
    }
}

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
@property (nonatomic, copy, nullable) NSString *qqAvatarPeerUIN;
@property (nonatomic, assign) int qqAvatarChatType;
@property (nonatomic, assign) BOOL qqAvatarBindingKnown;
@property (nonatomic, copy, nullable) NSString *qqAvatarProviderIdentity;
@property (nonatomic, assign) int64_t qqAvatarProviderType;
@property (nonatomic, assign) int64_t qqAvatarProviderSize;
@property (nonatomic, assign) int64_t qqAvatarProviderShape;
@property (nonatomic, assign) BOOL qqAvatarProviderKnown;
@property (nonatomic, assign) BOOL douyinExactCellAvatarRequired;
@property (nonatomic, assign) BOOL douyinRouteEligibilityVerified;
@property (nonatomic, assign) BOOL douyinTransferTypeKnown;
@property (nonatomic, assign) uint64_t douyinTransferType;
@property (nonatomic, assign) int64_t douyinModelType;
@property (nonatomic, assign) int64_t douyinServiceType;
@property (nonatomic, assign) BOOL unreadStateKnown;
@property (nonatomic, assign) BOOL hasUnread;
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
    NSMutableDictionary<NSString *, UIView *>
        *nativeAvatarCaptureViews;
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
@property (nonatomic, assign) NSUInteger qqAvatarDiagnosticBindCount;
@property (nonatomic, assign) NSUInteger qqAvatarDiagnosticLoadCount;
@property (nonatomic, strong) NSMutableSet<NSString *>
    *qqAvatarDiagnosticBindSignatures;
@property (nonatomic, strong) NSMutableSet<NSString *>
    *qqAvatarDiagnosticLoadSignatures;
@property (nonatomic, strong)
    NSMutableDictionary<NSString *, NSDictionary<NSString *, id> *>
        *qqObservedAvatarProvidersByBinding;
@property (nonatomic, strong) NSMutableSet<NSString *>
    *activeQQAvatarIdentities;
@property (nonatomic, strong, nullable) id qqDiagnosticRecentService;
@property (nonatomic, strong, nullable) id qqDiagnosticRecentListener;
@property (nonatomic, assign) uint64_t qqDiagnosticRecentListenerToken;
@property (nonatomic, assign) BOOL qqDiagnosticRecentListenerRegistered;
@property (nonatomic, assign) BOOL unreadDiagnosticScheduled;
@property (nonatomic, assign) NSUInteger unreadDiagnosticSourceEventCount;
@property (nonatomic, copy) NSString *unreadDiagnosticLastSource;
@property (nonatomic, assign) BOOL unreadDeltaInFlight;
@property (nonatomic, assign) BOOL unreadDeltaPending;
@property (nonatomic, copy, nullable) NSData *pendingAvatarData;
@property (nonatomic, weak, nullable) id latestDouyinListController;
@property (nonatomic, strong, nullable) NSIndexPath *pendingDouyinIndexPath;
@property (nonatomic, copy, nullable) NSString *pendingDouyinListIdentity;
@property (nonatomic, assign) BOOL douyinGlobalBootstrapComplete;
@property (nonatomic, assign) BOOL douyinGlobalBootstrapScheduled;
@property (nonatomic, assign) BOOL douyinLoadSessionsInvoked;
@property (nonatomic, assign) BOOL douyinListRefreshScheduled;
@property (nonatomic, assign) NSUInteger douyinListRefreshEventCount;
@property (nonatomic, assign) BOOL douyinFullInventoryLoadStarted;
@property (nonatomic, assign) BOOL douyinFullInventoryLoadFinished;
@property (nonatomic, assign) BOOL douyinFullInventoryLoadSucceeded;
@property (nonatomic, assign) uint64_t douyinFullInventoryLoadSequence;
@property (nonatomic, assign) uint64_t douyinVisibleSelectionSequence;
@property (nonatomic, assign) BOOL douyinDockSelectionInFlight;
@property (nonatomic, weak, nullable)
    UIViewController *douyinReturnOriginController;
@property (nonatomic, weak, nullable)
    UIViewController *douyinLastDockDestinationController;
@property (nonatomic, weak, nullable)
    UIViewController *douyinLastTransferSourceController;
@property (nonatomic, weak, nullable)
    UIViewController *pendingDouyinTransferSourceController;
@property (nonatomic, weak, nullable)
    UIViewController *pendingDouyinPreviousDestinationController;
@property (nonatomic, weak, nullable)
    UIViewController *pendingDouyinSettledController;
@property (nonatomic, weak, nullable)
    UINavigationController *pendingDouyinSourceNavigation;
@property (nonatomic, assign) NSUInteger pendingDouyinSourceStackCount;
@property (nonatomic, assign) BOOL pendingDouyinReturnDiagnostic;
@property (nonatomic, assign) uint64_t douyinReturnDiagnosticSequence;
@property (nonatomic, weak, nullable)
    UINavigationController *pendingDouyinCompactionNavigation;
@property (nonatomic, weak, nullable)
    UIViewController *pendingDouyinCompactionOrigin;
@property (nonatomic, weak, nullable)
    UIViewController *pendingDouyinCompactionPreviousDestination;
@property (nonatomic, weak, nullable)
    UIViewController *pendingDouyinCompactionDestination;
@property (nonatomic, assign) NSUInteger pendingDouyinCompactionStackCount;
@property (nonatomic, assign) uint64_t pendingDouyinCompactionSequence;
@property (nonatomic, assign) BOOL pendingDouyinCompactionEnqueued;
@property (nonatomic, copy) NSArray<NSDictionary<NSString *, id> *>
    *lastDouyinInventoryStructure;
@property (nonatomic, copy, nullable) NSString *pendingActivationIdentity;
@property (nonatomic, copy, nullable)
    MFPlatformQuickReplyClientAcknowledgement pendingActivationAck;
@property (nonatomic, assign) uint64_t pendingActivationSequence;
@property (nonatomic, weak, nullable)
    UINavigationController *pendingGlobalDockNavigation;

- (void)emitQQListTopologyForController:(UIViewController *)controller;
- (void)registerQQUnreadListenerIfPossible;
- (void)noteQQRecentContactDiagnosticEvent:(NSString *)source
                            argumentPresent:(BOOL)argumentPresent;
- (void)scheduleUnreadDiagnosticForSource:(NSString *)source;
- (void)drainUnreadDiagnostic;
- (void)publishUnreadChanges:
    (NSArray<NSDictionary<NSString *, id> *> *)changes
                    stateByIdentity:
    (NSDictionary<NSString *, NSNumber *> *)stateByIdentity;
- (void)observeQQCollectionSelection:
            (UICollectionView *)collectionView
                                  indexPath:(NSIndexPath *)indexPath;
- (BOOL)observeQQAvatarListBindForView:(id)view
                                peerUIN:(id)peerUIN
                               chatType:(int)chatType;
- (BOOL)observeQQAvatarLoadForView:(id)view
                           identity:(id)identity
                               type:(int64_t)type
                            sceneID:(int64_t)sceneID
                               size:(int64_t)size
                              shape:(int64_t)shape
                          parameter:(id)parameter;
- (nullable NSDictionary<NSString *, id> *)
    douyinIdentityValuesFromModel:(id)model;
- (nullable NSDictionary<NSString *, id> *)
    douyinIdentityValuesFromConversation:(id)conversation
                        expectedSessionID:(nullable NSString *)sessionID;
- (void)scheduleDouyinGlobalBootstrapAttempt:(NSUInteger)attempt;
- (BOOL)refreshDouyinGlobalInventory;
- (BOOL)startDouyinFullInventoryLoadIfPossible;
- (BOOL)commitDouyinFullInventoryFromBaseController:(id)baseController
                           expectedConversationCount:
                               (NSUInteger)expectedConversationCount;
- (nullable id)douyinRouteModelForSession:
            (MFObservedPlatformSession *)session
                                      converted:(BOOL *)convertedOut;
- (void)observeDouyinListDidUpdate:(id)controller;
- (void)observeDouyinChatsDidUpdate:(id)manager source:(NSString *)source;
- (void)scheduleDouyinVisibleSelectionReconcile;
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
- (void)startQQNativeAvatarLoadForSession:
            (MFObservedPlatformSession *)session;
- (void)startDouyinNativeAvatarLoadForSession:
            (MFObservedPlatformSession *)session
                                         attempt:(NSUInteger)attempt;
- (void)startDouyinExactCellAvatarLoadForSession:
            (MFObservedPlatformSession *)session;
- (void)enqueueAvatarLoadForSession:(MFObservedPlatformSession *)session;
- (void)drainAvatarLoadQueue;
- (void)cancelAvatarLoadsForBackground:(NSNotification *)notification;
- (void)scheduleAvatarRepublish;
- (void)beginPendingActivationForSession:(MFObservedPlatformSession *)session
                              completion:
        (MFPlatformQuickReplyClientAcknowledgement)ack
                       navigationSurface:
        (nullable UINavigationController *)navigationSurface;
- (void)completePendingActivationWithIdentity:(nullable NSString *)identity
                                    controller:
        (nullable UIViewController *)controller;
- (void)finishPendingActivationSuccess:(BOOL)success
                                 reason:(NSString *)reason
                               sequence:(uint64_t)sequence;
- (void)emitDouyinReturnSurfaceForController:
    (UIViewController *)controller;
- (void)finishDouyinReturnTransactionForSuccess:(BOOL)success;
- (void)scheduleDouyinCompactionForAppearedController:
    (UIViewController *)controller;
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

static void MFObservedQQRecentListChanged(id listener,
                                          SEL selector,
                                          id first,
                                          id second,
                                          id third) {
    (void)listener;
    (void)selector;
    [[MFObservedPlatformQuickReplyProbe sharedProbe]
        noteQQRecentContactDiagnosticEvent:@"list-changed"
                            argumentPresent:first != nil || second != nil ||
                                third != nil];
}

static void MFObservedQQRecentListChangedV2(id listener,
                                            SEL selector,
                                            id first,
                                            unsigned int sequence) {
    (void)listener;
    (void)selector;
    (void)sequence;
    [[MFObservedPlatformQuickReplyProbe sharedProbe]
        noteQQRecentContactDiagnosticEvent:@"list-changed-v2"
                            argumentPresent:first != nil];
}

static void MFObservedQQRecentNotification(id listener,
                                           SEL selector,
                                           id first,
                                           id second,
                                           unsigned int sequence) {
    (void)listener;
    (void)selector;
    (void)sequence;
    [[MFObservedPlatformQuickReplyProbe sharedProbe]
        noteQQRecentContactDiagnosticEvent:@"notification"
                            argumentPresent:first != nil || second != nil];
}

static void MFObservedQQUnreadCountUpdate(id listener,
                                          SEL selector,
                                          id unreadCount) {
    (void)listener;
    (void)selector;
    [[MFObservedPlatformQuickReplyProbe sharedProbe]
        noteQQRecentContactDiagnosticEvent:@"unread-count"
                            argumentPresent:unreadCount != nil];
}

static void MFObservedQQDeletedContacts(id listener,
                                        SEL selector,
                                        id contacts) {
    (void)listener;
    (void)selector;
    [[MFObservedPlatformQuickReplyProbe sharedProbe]
        noteQQRecentContactDiagnosticEvent:@"contacts-deleted"
                            argumentPresent:contacts != nil];
}

static Class MFObservedQQDiagnosticListenerClass(void) {
    static Class listenerClass;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        listenerClass = NSClassFromString(
            @"MFObservedQQRecentContactDiagnosticListener");
        if (listenerClass != Nil) {
            return;
        }
        listenerClass = objc_allocateClassPair(
            NSObject.class,
            "MFObservedQQRecentContactDiagnosticListener",
            0);
        if (listenerClass == Nil ||
            !class_addMethod(listenerClass,
                NSSelectorFromString(
                    @"onRecentContactListChanged:changedList:extraData:"),
                (IMP)MFObservedQQRecentListChanged,
                "v40@0:8@16@24@32") ||
            !class_addMethod(listenerClass,
                NSSelectorFromString(@"onRecentContactListChangedVer2:seq:"),
                (IMP)MFObservedQQRecentListChangedV2,
                "v28@0:8@16I24") ||
            !class_addMethod(listenerClass,
                NSSelectorFromString(
                    @"onRecentContactNotification:commonInfo:seq:"),
                (IMP)MFObservedQQRecentNotification,
                "v36@0:8@16@24I32") ||
            !class_addMethod(listenerClass,
                NSSelectorFromString(@"onMsgUnreadCountUpdate:"),
                (IMP)MFObservedQQUnreadCountUpdate,
                "v24@0:8@16") ||
            !class_addMethod(listenerClass,
                NSSelectorFromString(@"onDeletedContactsNotify:"),
                (IMP)MFObservedQQDeletedContacts,
                "v24@0:8@16")) {
            if (listenerClass != Nil) {
                objc_disposeClassPair(listenerClass);
            }
            listenerClass = Nil;
            return;
        }
        Protocol *protocol = NSProtocolFromString(
            MFObservedQQRecentListenerProtocol);
        if (protocol != nil) {
            class_addProtocol(listenerClass, protocol);
        }
        objc_registerClassPair(listenerClass);
    });
    return listenerClass;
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

static UIImage *MFObservedQQShownImageForView(id view) {
    Class avatarViewClass = NSClassFromString(
        MFObservedQQProAvatarViewClass);
    if (!MFObservedQQAvatarGetImageAdmission ||
        MFObservedQQAvatarGetImageImplementation == NULL ||
        ![view isKindOfClass:avatarViewClass]) {
        return nil;
    }
    @try {
        id image = ((id (*)(id, SEL))(void *)
            MFObservedQQAvatarGetImageImplementation)(
                view, NSSelectorFromString(@"getShowedImage"));
        return [image isKindOfClass:UIImage.class] ? image : nil;
    } @catch (__unused NSException *exception) {
        return nil;
    }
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

static id MFObservedInvokeBlockGetter(id receiver,
                                      Class owner,
                                      NSString *selectorName,
                                      NSString *image,
                                      uint64_t offset) {
    IMP implementation = NULL;
    SEL selector = NSSelectorFromString(selectorName);
    if (receiver == nil || owner == Nil ||
        ![receiver isKindOfClass:owner] || !MFObservedMethodContract(
            owner, selector, "@?16@0:8", image, offset,
            &implementation)) {
        return nil;
    }
    @try {
        return ((id (*)(id, SEL))(void *)implementation)(receiver,
                                                         selector);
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

static BOOL MFObservedAvatarImageHasVisualDetail(UIImage *image) {
    if (![image isKindOfClass:UIImage.class] || image.CGImage == NULL) {
        return NO;
    }
    enum { sampleSide = 12, bytesPerPixel = 4 };
    unsigned char pixels[sampleSide * sampleSide * bytesPerPixel] = {0};
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    if (colorSpace == NULL) {
        return NO;
    }
    CGContextRef context = CGBitmapContextCreate(
        pixels, sampleSide, sampleSide, 8,
        sampleSide * bytesPerPixel, colorSpace,
        kCGBitmapByteOrder32Big | kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(colorSpace);
    if (context == NULL) {
        return NO;
    }
    CGContextSetInterpolationQuality(context, kCGInterpolationLow);
    CGContextDrawImage(context, CGRectMake(0.0, 0.0, sampleSide,
                                            sampleSide), image.CGImage);
    CGContextRelease(context);

    unsigned char minimum[3] = {255, 255, 255};
    unsigned char maximum[3] = {0, 0, 0};
    NSUInteger nearWhite = 0;
    NSUInteger nearBlack = 0;
    NSUInteger pixelCount = sampleSide * sampleSide;
    for (NSUInteger index = 0; index < pixelCount; index += 1) {
        unsigned char *pixel = &pixels[index * bytesPerPixel];
        for (NSUInteger channel = 0; channel < 3; channel += 1) {
            minimum[channel] = MIN(minimum[channel], pixel[channel]);
            maximum[channel] = MAX(maximum[channel], pixel[channel]);
        }
        nearWhite += pixel[0] >= 248 && pixel[1] >= 248 &&
            pixel[2] >= 248;
        nearBlack += pixel[0] <= 7 && pixel[1] <= 7 && pixel[2] <= 7;
    }
    NSUInteger largestChannelRange = 0;
    for (NSUInteger channel = 0; channel < 3; channel += 1) {
        largestChannelRange = MAX(largestChannelRange,
            (NSUInteger)(maximum[channel] - minimum[channel]));
    }
    BOOL nearlyUniform = largestChannelRange < 18;
    BOOL almostEntirelyWhite = nearWhite * 100 >= pixelCount * 96;
    BOOL almostEntirelyBlack = nearBlack * 100 >= pixelCount * 96;
    return !nearlyUniform && !almostEntirelyWhite &&
        !almostEntirelyBlack;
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
    if (!MFObservedAvatarImageHasVisualDetail(normalized)) {
        return nil;
    }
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
    if (chatTypeKnown && peerUINKnown && chatType >= 0 &&
        chatType <= INT_MAX && peerUIN > 0 &&
        MFObservedIdentityComponent(peerUID, 8)) {
        NSString *peerUINString = [NSString stringWithFormat:@"%lld",
            (long long)peerUIN];
        if (MFObservedIdentityComponent(peerUINString, 8)) {
            return [NSString stringWithFormat:@"qq|%d|%@|%@",
                (int)chatType, peerUID, peerUINString];
        }
    }
    uint64_t sessionType = 0;
    uint64_t contactID = 0;
    NSString *nativeIdentifier = MFObservedStringFromValue(
        MFObservedInvokeObjectGetter(
            contact, owner, @"id", @"QQ", MFObservedQQCurrentIDOffset));
    BOOL sessionTypeKnown = MFObservedInvokeUnsignedIntegerGetterWithTypes(
        contact, owner, @"sessionType", "I16@0:8", @"QQ",
        MFObservedQQCurrentSessionTypeOffset, &sessionType);
    BOOL contactIDKnown = MFObservedInvokeUnsignedIntegerGetterWithTypes(
        contact, owner, @"contactId", "Q16@0:8", @"QQ",
        MFObservedQQCurrentContactIDOffset, &contactID);
    BOOL dataLine = chatTypeKnown && chatType == 8 && sessionTypeKnown &&
        sessionType == 10 && contactIDKnown && contactID > 0 &&
        MFObservedIdentityComponent(nativeIdentifier, 1);
    return dataLine ? [NSString stringWithFormat:
        @"qq-special|dataline|%llu|%llu|%@",
        (unsigned long long)sessionType,
        (unsigned long long)contactID,
        nativeIdentifier] : nil;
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

static BOOL MFObservedQQAvatarBindingFromCurrentContact(
    id contact,
    NSString **peerUINOut,
    int *chatTypeOut
) {
    Class owner = NSClassFromString(MFObservedQQCurrentContactClass);
    int64_t peerUIN = 0;
    int64_t chatType = -1;
    BOOL peerKnown = MFObservedInvokeSignedIntegerGetter(
        contact, owner, @"peerUin", "q16@0:8", @"QQ",
        MFObservedQQCurrentPeerUINOffset, &peerUIN);
    BOOL chatTypeKnown = MFObservedInvokeSignedIntegerGetter(
        contact, owner, @"chatType", "i16@0:8", @"QQ",
        MFObservedQQCurrentChatTypeOffset, &chatType);
    if (!peerKnown || !chatTypeKnown || peerUIN < 0 || chatType < 0 ||
        chatType > INT_MAX) {
        return NO;
    }
    NSString *peer = [NSString stringWithFormat:@"%lld",
        (long long)peerUIN];
    if (peer.length == 0 || peer.length > 32) {
        return NO;
    }
    if (peerUINOut != NULL) {
        *peerUINOut = peer;
    }
    if (chatTypeOut != NULL) {
        *chatTypeOut = (int)chatType;
    }
    return YES;
}

static id MFObservedQQDiffIdentifierFromCurrentContact(id contact) {
    Class owner = NSClassFromString(MFObservedQQCurrentContactClass);
    id value = MFObservedInvokeObjectGetter(
        contact, owner, @"diffIdentifier", @"QQ",
        MFObservedQQCurrentDiffIdentifierOffset);
    return [value conformsToProtocol:@protocol(NSCopying)] ? value : nil;
}

static NSDictionary<NSString *, id> *
MFObservedQQAvatarIdentitySourcesForBinding(
    id recentController,
    NSString *boundPeer,
    int chatType,
    NSUInteger *matchCountOut
) {
    Class controllerClass = NSClassFromString(
        MFObservedQQRecentControllerClass);
    Class partClass = NSClassFromString(MFObservedQQListPartClass);
    Class contactClass = NSClassFromString(MFObservedQQCurrentContactClass);
    id part = MFObservedInvokeObjectGetter(
        recentController, controllerClass, @"msgListViewPart", @"QQ",
        MFObservedQQListPartOffset);
    NSArray *contacts = MFObservedInvokeObjectGetter(
        part, partClass, @"sessionRawData", @"QQ",
        MFObservedQQSessionRawDataOffset);
    if (![contacts isKindOfClass:NSArray.class] ||
        contacts.count > MFObservedMaximumSessions ||
        boundPeer.length == 0) {
        if (matchCountOut != NULL) {
            *matchCountOut = 0;
        }
        return nil;
    }
    id matchedContact = nil;
    NSUInteger matchCount = 0;
    for (id contact in contacts) {
        int64_t candidateChatType = 0;
        uint64_t peerUIN = 0;
        BOOL chatTypeKnown = MFObservedInvokeSignedIntegerGetter(
            contact, contactClass, @"chatType", "i16@0:8", @"QQ",
            MFObservedQQCurrentChatTypeOffset, &candidateChatType);
        BOOL peerUINKnown = MFObservedInvokeUnsignedIntegerGetter(
            contact, contactClass, @"peerUin", @"QQ",
            MFObservedQQCurrentPeerUINOffset, &peerUIN);
        NSString *candidatePeer = peerUINKnown ?
            [NSString stringWithFormat:@"%llu",
                (unsigned long long)peerUIN] : nil;
        if (!chatTypeKnown || candidateChatType != chatType ||
            ![candidatePeer isEqualToString:boundPeer]) {
            continue;
        }
        matchCount += 1;
        matchedContact = contact;
    }
    if (matchCountOut != NULL) {
        *matchCountOut = matchCount;
    }
    if (matchCount != 1 || matchedContact == nil) {
        return nil;
    }

    NSString *peerUID = MFObservedStringFromValue(
        MFObservedInvokeObjectGetter(
            matchedContact, contactClass, @"peerUid", @"QQ",
            MFObservedQQCurrentPeerUIDOffset));
    uint64_t peerUIN = 0;
    BOOL peerUINKnown = MFObservedInvokeUnsignedIntegerGetter(
        matchedContact, contactClass, @"peerUin", @"QQ",
        MFObservedQQCurrentPeerUINOffset, &peerUIN);
    NSString *peerUINString = peerUINKnown ?
        [NSString stringWithFormat:@"%llu", (unsigned long long)peerUIN] :
        nil;
    NSString *nativeIdentifier = MFObservedStringFromValue(
        MFObservedInvokeObjectGetter(
            matchedContact, contactClass, @"id", @"QQ",
            MFObservedQQCurrentIDOffset));
    uint64_t contactID = 0;
    BOOL contactIDKnown = MFObservedInvokeUnsignedIntegerGetterWithTypes(
        matchedContact, contactClass, @"contactId", "Q16@0:8", @"QQ",
        MFObservedQQCurrentContactIDOffset, &contactID);
    NSString *contactIDString = contactIDKnown ?
        [NSString stringWithFormat:@"%llu",
            (unsigned long long)contactID] : nil;
    NSString *diffIdentifier = MFObservedStringFromValue(
        MFObservedQQDiffIdentifierFromCurrentContact(matchedContact));
    return @{
        @"peerUID": peerUID ?: NSNull.null,
        @"peerUIN": peerUINString ?: NSNull.null,
        @"nativeID": nativeIdentifier ?: NSNull.null,
        @"contactID": contactIDString ?: NSNull.null,
        @"diffIdentifier": diffIdentifier ?: NSNull.null
    };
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

static UIImage *MFObservedDouyinAvatarImageFromModel(id model) {
    Class owner = NSClassFromString(MFObservedDouyinChatModelClass);
    id image = MFObservedInvokeObjectGetter(
        model, owner, @"dsAvatarImage", @"AwemeCore",
        MFObservedDouyinDSAvatarImageOffset);
    if (![image isKindOfClass:UIImage.class]) {
        image = MFObservedInvokeObjectGetter(
            model, owner, @"avatarImage", @"AwemeCore",
            MFObservedDouyinAvatarImageOffset);
    }
    if (![image isKindOfClass:UIImage.class]) {
        return nil;
    }
    return image;
}

static NSData *MFObservedDouyinAvatarDataFromModel(id model) {
    return MFObservedNormalizedAvatarData(
        MFObservedDouyinAvatarImageFromModel(model));
}

static BOOL MFObservedDouyinTransferTypeFromModel(
    id model,
    uint64_t conversationType,
    uint64_t *transferTypeOut,
    int64_t *modelTypeOut,
    int64_t *serviceTypeOut
) {
    Class modelClass = NSClassFromString(MFObservedDouyinChatModelClass);
    int64_t modelType = 0;
    BOOL modelTypeKnown = MFObservedInvokeSignedIntegerGetter(
        model, modelClass, @"type", "q16@0:8", @"AwemeCore",
        MFObservedDouyinModelTypeOffset, &modelType);
    int64_t serviceType = 0;
    BOOL serviceTypeKnown = MFObservedInvokeSignedIntegerGetter(
        model, modelClass, @"serviceType", "q16@0:8", @"AwemeCore",
        MFObservedDouyinServiceTypeOffset, &serviceType);
    BOOL oneToOne = modelTypeKnown && serviceTypeKnown &&
        modelType == 0 && serviceType == 0 && conversationType == 1;
    BOOL group = modelTypeKnown && serviceTypeKnown &&
        modelType == 100 && serviceType == 0 && conversationType == 2;
    if (modelTypeOut != NULL) {
        *modelTypeOut = modelType;
    }
    if (serviceTypeOut != NULL) {
        *serviceTypeOut = serviceType;
    }
    if (!oneToOne && !group) {
        return NO;
    }
    if (transferTypeOut != NULL) {
        *transferTypeOut = group ? 1 : 0;
    }
    return YES;
}

static NSArray<NSString *> *MFObservedDouyinAvatarURLsFromValue(id value) {
    Class URLModelClass = NSClassFromString(MFObservedIESIMURLModelClass);
    NSString *directValue = [value isKindOfClass:NSURL.class] ?
        [(NSURL *)value absoluteString] : value;
    NSString *direct = MFObservedHTTPSURLString(directValue);
    if (direct.length > 0) {
        return @[direct];
    }
    id URLModel = [value isKindOfClass:URLModelClass] ? value : nil;
    id URLList = MFObservedInvokeObjectGetter(
        URLModel, URLModelClass, @"URLList", @"AwemeCore",
        MFObservedIESIMURLModelURLListOffset);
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

static void MFObservedAppendAvatarURLs(
    NSMutableArray<NSString *> *URLs,
    NSMutableSet<NSString *> *seen,
    NSArray<NSString *> *candidates
) {
    for (NSString *URLString in candidates) {
        if (![seen containsObject:URLString]) {
            [seen addObject:URLString];
            [URLs addObject:URLString];
        }
    }
}

static void MFObservedIncrementNumericHistogram(
    NSMutableDictionary<NSString *, NSNumber *> *histogram,
    BOOL known,
    int64_t value
) {
    NSString *key = known ? [NSString stringWithFormat:@"%lld",
        (long long)value] : @"unknown";
    histogram[key] = @([histogram[key] unsignedIntegerValue] + 1);
}

static NSString *MFObservedNumericHistogramDescription(
    NSDictionary<NSString *, NSNumber *> *histogram
) {
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    NSArray<NSString *> *keys = [histogram.allKeys
        sortedArrayUsingSelector:@selector(compare:)];
    for (NSString *key in keys) {
        [parts addObject:[NSString stringWithFormat:@"%@:%lu", key,
            (unsigned long)[histogram[key] unsignedIntegerValue]]];
    }
    return parts.count > 0 ? [parts componentsJoinedByString:@","] : @"";
}

static NSArray<NSString *> *MFObservedDouyinAvatarURLsFromModel(
    id model,
    MFObservedDouyinAvatarSources *sourcesOut
) {
    MFObservedDouyinAvatarSources sources = {0};
    Class modelClass = NSClassFromString(MFObservedDouyinChatModelClass);
    NSMutableArray<NSString *> *URLs = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    id avatarForKVO = MFObservedInvokeObjectGetter(
        model, modelClass, @"avatarForKVO", @"AwemeCore",
        MFObservedDouyinAvatarForKVOOffset);
    NSArray<NSString *> *directURLs =
        MFObservedDouyinAvatarURLsFromValue(avatarForKVO);
    if (directURLs.count == 0) {
        id avatar = MFObservedInvokeObjectGetter(
            model, modelClass, @"avatar", @"AwemeCore",
            MFObservedDouyinAvatarOffset);
        directURLs = MFObservedDouyinAvatarURLsFromValue(avatar);
    }
    sources.direct = directURLs.count > 0;
    MFObservedAppendAvatarURLs(URLs, seen, directURLs);

    id primaryModel = MFObservedInvokeObjectGetter(
        model, modelClass, @"avatarURLModel", @"AwemeCore",
        MFObservedDouyinAvatarURLModelOffset);
    NSArray<NSString *> *primaryURLs =
        MFObservedDouyinAvatarURLsFromValue(primaryModel);
    sources.primary = primaryURLs.count > 0;
    MFObservedAppendAvatarURLs(URLs, seen, primaryURLs);

    id secondaryModel = MFObservedInvokeObjectGetter(
        model, modelClass, @"secondaryAvatarURLModel", @"AwemeCore",
        MFObservedDouyinSecondaryAvatarURLModelOffset);
    NSArray<NSString *> *secondaryURLs =
        MFObservedDouyinAvatarURLsFromValue(secondaryModel);
    sources.secondary = secondaryURLs.count > 0;
    MFObservedAppendAvatarURLs(URLs, seen, secondaryURLs);

    id iconModel = MFObservedInvokeObjectGetter(
        model, modelClass, @"avatarIconURLModel", @"AwemeCore",
        MFObservedDouyinAvatarIconURLModelOffset);
    NSArray<NSString *> *iconURLs =
        MFObservedDouyinAvatarURLsFromValue(iconModel);
    sources.icon = iconURLs.count > 0;
    MFObservedAppendAvatarURLs(URLs, seen, iconURLs);

    sources.customizedBlock = MFObservedInvokeBlockGetter(
        model, modelClass, @"customizedAvatarGettingBlock", @"AwemeCore",
        MFObservedDouyinCustomizedAvatarBlockOffset) != nil;
    if (URLs.count > MFObservedMaximumAvatarURLCandidates) {
        [URLs removeObjectsInRange:NSMakeRange(
            MFObservedMaximumAvatarURLCandidates,
            URLs.count - MFObservedMaximumAvatarURLCandidates)];
    }
    if (sourcesOut != NULL) {
        *sourcesOut = sources;
    }
    return URLs.count > 0 ? [URLs copy] : nil;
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
        return nil;
    }
    BOOL qq = [platform isEqualToString:@"qq"];
    if (!qq) {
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
        UIImage *candidateImage = MFObservedQQShownImageForView(view);
        if (candidateImage.CGImage != NULL) {
            CGFloat width = CGRectGetWidth(view.bounds);
            CGFloat height = CGRectGetHeight(view.bounds);
            CGFloat ratio = height > 0.0 ? width / height : 0.0;
            BOOL avatarShape = width >= 24.0 && height >= 24.0 &&
                width <= 120.0 && height <= 120.0 &&
                ratio >= 0.72 && ratio <= 1.38;
            CGFloat score = avatarShape ? MIN(width, height) : 0.0;
            if (score > bestScore) {
                bestScore = score;
                bestImage = candidateImage;
            }
        }
        if (queue.count < 192) {
            [queue addObjectsFromArray:view.subviews ?: @[]];
        }
    }
    return MFObservedNormalizedAvatarData(bestImage);
}

static NSData *MFObservedDouyinAvatarDataFromExactCell(id cell) {
    Class cellClass = NSClassFromString(MFObservedDouyinListCellClass);
    id container = MFObservedInvokeObjectGetter(
        cell, cellClass, @"avatarContainer", @"AwemeCore",
        MFObservedDouyinListCellAvatarContainerOffset);
    if (![container isKindOfClass:UIView.class]) {
        return nil;
    }
    UIView *avatarContainer = container;
    [avatarContainer layoutIfNeeded];
    CGSize size = avatarContainer.bounds.size;
    if (size.width < 24.0 || size.height < 24.0 ||
        size.width > 160.0 || size.height > 160.0) {
        return nil;
    }
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(96.0, 96.0), YES, 1.0);
    CGContextRef context = UIGraphicsGetCurrentContext();
    if (context != NULL) {
        CGContextScaleCTM(context, 96.0 / size.width, 96.0 / size.height);
        [avatarContainer.layer renderInContext:context];
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return MFObservedNormalizedAvatarData(image);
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

- (void)registerQQUnreadListenerIfPossible {
    if (self.qqDiagnosticRecentListenerRegistered ||
        ![self.platformIdentifier isEqualToString:@"qq"]) {
        return;
    }
    Class wrapperClass = NSClassFromString(MFObservedQQKernelWrapperClass);
    id wrapper = MFObservedInvokeClassObjectGetter(
        wrapperClass, @"currentActiveWrapperSession", @"QQ",
        MFObservedQQCurrentWrapperSessionOffset);
    Class wrapperSessionClass = NSClassFromString(
        MFObservedQQWrapperSessionClass);
    id service = MFObservedInvokeObjectGetter(
        wrapper, wrapperSessionClass, @"getRecentContactService", @"QQ",
        MFObservedQQRecentServiceOffset);
    Class serviceClass = NSClassFromString(MFObservedQQRecentServiceClass);
    IMP addImplementation = NULL;
    BOOL serviceExact = service != nil && serviceClass != Nil &&
        object_getClass(service) == serviceClass;
    BOOL addContract = serviceExact && MFObservedMethodContract(
        serviceClass,
        NSSelectorFromString(@"addKernelRecentContactListener:"),
        "Q24@0:8@16", @"QQ", MFObservedQQRecentAddListenerOffset,
        &addImplementation);
    Class listenerClass = MFObservedQQDiagnosticListenerClass();
    BOOL registered = NO;
    if (addContract && listenerClass != Nil) {
        id listener = [listenerClass new];
        @try {
            uint64_t token = ((uint64_t (*)(id, SEL, id))(void *)
                addImplementation)(service,
                    NSSelectorFromString(
                        @"addKernelRecentContactListener:"), listener);
            self.qqDiagnosticRecentService = service;
            self.qqDiagnosticRecentListener = listener;
            self.qqDiagnosticRecentListenerToken = token;
            self.qqDiagnosticRecentListenerRegistered = YES;
            registered = YES;
        } @catch (__unused NSException *exception) {
            registered = NO;
        }
    }
    NSLog(@"[MeiFlow] platform-quick-reply-unread event=qq-listener-registration serviceExact=%d addContract=%d registered=%d tokenPresent=%d syncListInvoked=0 identityLogged=0 contentCaptured=0",
          serviceExact,
          addContract,
          registered,
          self.qqDiagnosticRecentListenerToken != 0);
}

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
        _nativeAvatarCaptureViews = [NSMutableDictionary dictionary];
        _avatarLoadQueue = [NSMutableArray array];
        _queuedAvatarIdentities = [NSMutableSet set];
        _qqAvatarDiagnosticBindSignatures = [NSMutableSet set];
        _qqAvatarDiagnosticLoadSignatures = [NSMutableSet set];
        _qqObservedAvatarProvidersByBinding = [NSMutableDictionary dictionary];
        _activeQQAvatarIdentities = [NSMutableSet set];
        _lastCompletedPublicationRecords = @[];
        _lastDouyinInventoryStructure = @[];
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
        BOOL listContract = MFObservedMethodContract(
            recentControllerClass,
            NSSelectorFromString(@"msgListViewPart"),
            "@16@0:8", @"QQ", MFObservedQQListPartOffset,
            &listPartGetter);
        Class avatarViewClass = NSClassFromString(
            MFObservedQQProAvatarViewClass);
        SEL bindSelector = NSSelectorFromString(
            @"msgListCellSetDataWithPeerUin:chatType:");
        IMP bindImplementation = NULL;
        BOOL bindContract = MFObservedQQAvatarListBindAdmission ||
            MFObservedMethodContract(
                avatarViewClass, bindSelector, "v28@0:8@16i24", @"QQ",
                MFObservedQQProAvatarListBindOffset, &bindImplementation);
        if (bindContract &&
            MFObservedOriginalQQAvatarListBind == NULL) {
            MSHookMessageEx(avatarViewClass, bindSelector,
                (IMP)MFObservedQQAvatarListBindHook,
                (IMP *)&MFObservedOriginalQQAvatarListBind);
            Method installed = class_getInstanceMethod(
                avatarViewClass, bindSelector);
            MFObservedQQAvatarListBindAdmission = MFObservedIMPMatches(
                    (IMP)MFObservedOriginalQQAvatarListBind,
                    bindImplementation) && installed != NULL &&
                MFObservedIMPMatches(method_getImplementation(installed),
                    (IMP)MFObservedQQAvatarListBindHook);
        }
        SEL loadSelector = NSSelectorFromString(
            @"loadAvatarWithIdentity:type:sceneId:size:shape:param:");
        IMP loadImplementation = NULL;
        BOOL loadContract = MFObservedQQAvatarLoadAdmission ||
            MFObservedMethodContract(
                avatarViewClass, loadSelector,
                "v64@0:8@16q24q32q40q48@56", @"QQ",
                MFObservedQQProAvatarLoadOffset, &loadImplementation);
        if (loadContract && MFObservedOriginalQQAvatarLoad == NULL) {
            MSHookMessageEx(avatarViewClass, loadSelector,
                (IMP)MFObservedQQAvatarLoadHook,
                (IMP *)&MFObservedOriginalQQAvatarLoad);
            Method installed = class_getInstanceMethod(
                avatarViewClass, loadSelector);
            MFObservedQQAvatarLoadAdmission = MFObservedIMPMatches(
                    (IMP)MFObservedOriginalQQAvatarLoad,
                    loadImplementation) && installed != NULL &&
                MFObservedIMPMatches(method_getImplementation(installed),
                    (IMP)MFObservedQQAvatarLoadHook);
        }
        IMP getImageImplementation = NULL;
        BOOL getImageContract = MFObservedMethodContract(
            avatarViewClass, NSSelectorFromString(@"getShowedImage"),
            "@16@0:8", @"QQ", MFObservedQQProAvatarGetImageOffset,
            &getImageImplementation);
        MFObservedQQAvatarGetImageAdmission = getImageContract;
        MFObservedQQAvatarGetImageImplementation = getImageContract ?
            getImageImplementation : NULL;
        complete = listContract && bindContract && loadContract &&
            getImageContract && MFObservedQQAvatarListBindAdmission &&
            MFObservedQQAvatarLoadAdmission;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-avatar-diagnostic-hook bindContract=%d bindAdmitted=%d loadContract=%d loadAdmitted=%d getImageContract=%d diagnosticObserverOnly=1 nativeProviderEnabled=1 forceDownloadInvoked=0 identityLogged=0 avatarBytesLogged=0",
              bindContract,
              MFObservedQQAvatarListBindAdmission,
              loadContract,
              MFObservedQQAvatarLoadAdmission,
              getImageContract);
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
        SEL listUpdateSelector = NSSelectorFromString(@"setChatList:");
        IMP listUpdate = NULL;
        BOOL listUpdateContract = MFObservedDouyinListUpdateAdmission ||
            MFObservedMethodContract(
                listClass, listUpdateSelector, "v24@0:8@16",
                @"AwemeCore", MFObservedDouyinListSetChatListOffset,
                &listUpdate);
        if (listUpdateContract &&
            MFObservedOriginalDouyinListSetChatList == NULL) {
            MSHookMessageEx(listClass, listUpdateSelector,
                (IMP)MFObservedDouyinListSetChatListHook,
                (IMP *)&MFObservedOriginalDouyinListSetChatList);
            Method installed = class_getInstanceMethod(
                listClass, listUpdateSelector);
            MFObservedDouyinListUpdateAdmission = MFObservedIMPMatches(
                    (IMP)MFObservedOriginalDouyinListSetChatList,
                    listUpdate) && installed != NULL &&
                MFObservedIMPMatches(method_getImplementation(installed),
                    (IMP)MFObservedDouyinListSetChatListHook);
        }
        Class managerClass = NSClassFromString(
            MFObservedDouyinGlobalChatManagerClass);
        SEL legacyChatsUpdatedSelector = NSSelectorFromString(
            @"p_notifyChatsUpdated:");
        IMP legacyChatsUpdated = NULL;
        BOOL legacyChatsUpdatedContract =
            MFObservedDouyinChatsUpdatedLegacyAdmission ||
            MFObservedMethodContract(
                managerClass, legacyChatsUpdatedSelector, "v24@0:8@16",
                @"AwemeCore", MFObservedDouyinChatsUpdatedLegacyOffset,
                &legacyChatsUpdated);
        if (legacyChatsUpdatedContract &&
            MFObservedOriginalDouyinChatsUpdatedLegacy == NULL) {
            MSHookMessageEx(managerClass, legacyChatsUpdatedSelector,
                (IMP)MFObservedDouyinChatsUpdatedLegacyHook,
                (IMP *)&MFObservedOriginalDouyinChatsUpdatedLegacy);
            Method installed = class_getInstanceMethod(
                managerClass, legacyChatsUpdatedSelector);
            MFObservedDouyinChatsUpdatedLegacyAdmission =
                MFObservedIMPMatches(
                    (IMP)MFObservedOriginalDouyinChatsUpdatedLegacy,
                    legacyChatsUpdated) && installed != NULL &&
                MFObservedIMPMatches(method_getImplementation(installed),
                    (IMP)MFObservedDouyinChatsUpdatedLegacyHook);
        }
        SEL chatsUpdatedSelector = NSSelectorFromString(
            @"p_notifyChatsUpdated_new:");
        IMP chatsUpdated = NULL;
        BOOL chatsUpdatedContract = MFObservedDouyinChatsUpdatedAdmission ||
            MFObservedMethodContract(
                managerClass, chatsUpdatedSelector, "v24@0:8@16",
                @"AwemeCore", MFObservedDouyinChatsUpdatedOffset,
                &chatsUpdated);
        if (chatsUpdatedContract &&
            MFObservedOriginalDouyinChatsUpdated == NULL) {
            MSHookMessageEx(managerClass, chatsUpdatedSelector,
                (IMP)MFObservedDouyinChatsUpdatedHook,
                (IMP *)&MFObservedOriginalDouyinChatsUpdated);
            Method installed = class_getInstanceMethod(
                managerClass, chatsUpdatedSelector);
            MFObservedDouyinChatsUpdatedAdmission = MFObservedIMPMatches(
                    (IMP)MFObservedOriginalDouyinChatsUpdated,
                    chatsUpdated) && installed != NULL &&
                MFObservedIMPMatches(method_getImplementation(installed),
                    (IMP)MFObservedDouyinChatsUpdatedHook);
        }
        SEL didLoadAllSelector = NSSelectorFromString(
            @"conversationDataSource:didLoadAllConversations:");
        IMP didLoadAll = NULL;
        BOOL didLoadAllContract = MFObservedDouyinDidLoadAllAdmission ||
            MFObservedMethodContract(
                managerClass, didLoadAllSelector, "v32@0:8@16@24",
                @"AwemeCore", MFObservedDouyinDidLoadAllOffset,
                &didLoadAll);
        if (didLoadAllContract &&
            MFObservedOriginalDouyinDidLoadAll == NULL) {
            MSHookMessageEx(managerClass, didLoadAllSelector,
                (IMP)MFObservedDouyinDidLoadAllHook,
                (IMP *)&MFObservedOriginalDouyinDidLoadAll);
            Method installed = class_getInstanceMethod(
                managerClass, didLoadAllSelector);
            MFObservedDouyinDidLoadAllAdmission = MFObservedIMPMatches(
                    (IMP)MFObservedOriginalDouyinDidLoadAll, didLoadAll) &&
                installed != NULL && MFObservedIMPMatches(
                    method_getImplementation(installed),
                    (IMP)MFObservedDouyinDidLoadAllHook);
        }
        complete = contract && MFObservedDouyinSelectAdmission &&
            listUpdateContract && MFObservedDouyinListUpdateAdmission &&
            legacyChatsUpdatedContract &&
            MFObservedDouyinChatsUpdatedLegacyAdmission &&
            chatsUpdatedContract && MFObservedDouyinChatsUpdatedAdmission &&
            didLoadAllContract && MFObservedDouyinDidLoadAllAdmission;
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

- (void)noteQQRecentContactDiagnosticEvent:(NSString *)source
                            argumentPresent:(BOOL)argumentPresent {
    (void)argumentPresent;
    [self scheduleUnreadDiagnosticForSource:source ?: @"qq-listener"];
}

- (void)scheduleUnreadDiagnosticForSource:(NSString *)source {
    if (!NSThread.isMainThread) {
        NSString *sourceCopy = [source copy] ?: @"unknown";
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf scheduleUnreadDiagnosticForSource:sourceCopy];
        });
        return;
    }
    if (!self.started) {
        return;
    }
    self.unreadDiagnosticSourceEventCount += 1;
    self.unreadDiagnosticLastSource = source.length > 0 ? source : @"unknown";
    if (self.unreadDiagnosticScheduled) {
        return;
    }
    self.unreadDiagnosticScheduled = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MFObservedUnreadDiagnosticDebounce * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil || !strongSelf.unreadDiagnosticScheduled) {
            return;
        }
        [strongSelf drainUnreadDiagnostic];
    });
}

- (void)drainUnreadDiagnostic {
    NSAssert(NSThread.isMainThread,
             @"Unread diagnostic drains on the main thread.");
    NSUInteger sourceEventCount = self.unreadDiagnosticSourceEventCount;
    NSString *source = self.unreadDiagnosticLastSource ?: @"unknown";
    self.unreadDiagnosticSourceEventCount = 0;
    self.unreadDiagnosticLastSource = @"";
    self.unreadDiagnosticScheduled = NO;

    NSMutableArray<NSDictionary<NSString *, id> *> *changes =
        [NSMutableArray array];
    NSMutableDictionary<NSString *, NSNumber *> *stateByIdentity =
        [NSMutableDictionary dictionary];
    if ([self.platformIdentifier isEqualToString:@"qq"]) {
        UIViewController *controller = self.latestQQRecentController;
        id part = nil;
        NSArray *contacts = nil;
        NSDictionary *indexMap = nil;
        UICollectionView *collection = nil;
        BOOL listReady = [self qqListContextFromController:controller
                                                      part:&part
                                                  contacts:&contacts
                                                  indexMap:&indexMap
                                                collection:&collection];
        Class contactClass = NSClassFromString(
            MFObservedQQCurrentContactClass);
        NSUInteger unreadKnownCount = 0;
        NSUInteger unreadPositiveCount = 0;
        if (listReady) {
            for (id contact in contacts) {
                NSString *identity =
                    MFObservedQQIdentityFromCurrentContact(contact);
                MFObservedPlatformSession *session =
                    self.sessionsByIdentity[identity];
                int64_t unread = 0;
                BOOL known = identity.length > 0 && session != nil &&
                    MFObservedInvokeSignedIntegerGetter(
                        contact, contactClass, @"unreadCnt", "q16@0:8",
                        @"QQ", MFObservedQQUnreadCountOffset, &unread);
                if (!known) {
                    continue;
                }
                BOOL hasUnread = unread > 0;
                unreadKnownCount += 1;
                unreadPositiveCount += hasUnread;
                stateByIdentity[identity] = @(hasUnread);
                if (session.opaqueHandle.length > 0 &&
                    (!session.unreadStateKnown ||
                     session.hasUnread != hasUnread)) {
                    [changes addObject:@{
                        @"opaqueHandle": session.opaqueHandle,
                        @"hasUnread": @(hasUnread)
                    }];
                }
            }
        }
        NSLog(@"[MeiFlow] platform-quick-reply-unread event=foreground-scan platform=qq source=%@ sourceEvents=%lu debounceMilliseconds=%ld listReady=%d listCount=%lu unreadKnownCount=%lu unreadPositiveSessionCount=%lu changedCount=%lu syncListInvoked=0 unreadValuesLogged=0 identityLogged=0 contentCaptured=0",
              source,
              (unsigned long)sourceEventCount,
              (long)llround(MFObservedUnreadDiagnosticDebounce * 1000.0),
              listReady,
              (unsigned long)contacts.count,
              (unsigned long)unreadKnownCount,
              (unsigned long)unreadPositiveCount,
              (unsigned long)changes.count);
        [self publishUnreadChanges:changes stateByIdentity:stateByIdentity];
        return;
    }

    Class baseClass = NSClassFromString(
        MFObservedDouyinBaseDataControllerClass);
    id baseController = MFObservedInvokeClassObjectGetter(
        baseClass, @"sharedInstance", @"AwemeCore",
        MFObservedDouyinBaseDataControllerSharedOffset);
    NSArray *models = MFObservedInvokeObjectGetter(
        baseController, baseClass, @"chatArray", @"AwemeCore",
        MFObservedDouyinBaseChatArrayOffset);
    BOOL countWithinBound = [models isKindOfClass:NSArray.class] &&
        models.count <= MFObservedMaximumSessions;
    Class modelClass = NSClassFromString(MFObservedDouyinChatModelClass);
    NSUInteger eligibleModelCount = 0;
    NSUInteger unreadKnownCount = 0;
    NSUInteger unreadPositiveCount = 0;
    if (countWithinBound) {
        for (id model in models) {
            if (modelClass == Nil || ![model isKindOfClass:modelClass]) {
                continue;
            }
            BOOL fromIM = NO;
            BOOL fromIMKnown = MFObservedInvokeBoolGetter(
                model, modelClass, @"isFromIMSDK", @"AwemeCore",
                MFObservedDouyinIsFromIMSDKOffset, &fromIM);
            if (!fromIMKnown || !fromIM) {
                continue;
            }
            eligibleModelCount += 1;
            NSDictionary *values = [self douyinIdentityValuesFromModel:model];
            NSString *identity = values == nil ? nil :
                [NSString stringWithFormat:@"douyin|%@|%@",
                    values[@"conversationID"], values[@"shortID"]];
            MFObservedPlatformSession *session =
                self.sessionsByIdentity[identity];
            int64_t unread = 0;
            BOOL known = identity.length > 0 && session != nil &&
                MFObservedInvokeSignedIntegerGetter(
                    model, modelClass, @"unreadCount", "q16@0:8",
                    @"AwemeCore", MFObservedDouyinUnreadCountOffset,
                    &unread);
            if (!known) {
                continue;
            }
            BOOL hasUnread = unread > 0;
            unreadKnownCount += 1;
            unreadPositiveCount += hasUnread;
            stateByIdentity[identity] = @(hasUnread);
            if (session.opaqueHandle.length > 0 &&
                (!session.unreadStateKnown || session.hasUnread != hasUnread)) {
                [changes addObject:@{
                    @"opaqueHandle": session.opaqueHandle,
                    @"hasUnread": @(hasUnread)
                }];
            }
        }
    }
    NSLog(@"[MeiFlow] platform-quick-reply-unread event=foreground-scan platform=douyin source=%@ sourceEvents=%lu debounceMilliseconds=%ld baseControllerPresent=%d modelCount=%lu countWithinBound=%d compatibleModel=1 eligibleModelCount=%lu unreadKnownCount=%lu unreadPositiveSessionCount=%lu changedCount=%lu unreadValuesLogged=0 identityLogged=0 contentCaptured=0",
          source,
          (unsigned long)sourceEventCount,
          (long)llround(MFObservedUnreadDiagnosticDebounce * 1000.0),
          baseController != nil,
          (unsigned long)models.count,
          countWithinBound,
          (unsigned long)eligibleModelCount,
          (unsigned long)unreadKnownCount,
          (unsigned long)unreadPositiveCount,
          (unsigned long)changes.count);
    [self publishUnreadChanges:changes stateByIdentity:stateByIdentity];
}

- (void)publishUnreadChanges:
        (NSArray<NSDictionary<NSString *, id> *> *)changes
                    stateByIdentity:
        (NSDictionary<NSString *, NSNumber *> *)stateByIdentity {
    if (changes.count == 0) {
        for (NSString *identity in stateByIdentity) {
            MFObservedPlatformSession *session =
                self.sessionsByIdentity[identity];
            session.unreadStateKnown = YES;
            session.hasUnread = [stateByIdentity[identity] boolValue];
        }
        return;
    }
    if (self.unreadDeltaInFlight) {
        self.unreadDeltaPending = YES;
        return;
    }
    self.unreadDeltaInFlight = YES;
    NSDictionary<NSString *, NSNumber *> *states = [stateByIdentity copy];
    __weak typeof(self) weakSelf = self;
    BOOL submitted = [MFPlatformQuickReplyTransport
        publishClientUnreadStateChanges:changes
        completion:^(BOOL accepted) {
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil) {
            return;
        }
        strongSelf.unreadDeltaInFlight = NO;
        if (accepted) {
            for (NSString *identity in states) {
                MFObservedPlatformSession *session =
                    strongSelf.sessionsByIdentity[identity];
                session.unreadStateKnown = YES;
                session.hasUnread = [states[identity] boolValue];
            }
        }
        NSLog(@"[MeiFlow] platform-quick-reply-unread event=client-completed platform=%@ requested=%lu accepted=%d pending=%d identityLogged=0 contentCaptured=0",
              strongSelf.platformIdentifier,
              (unsigned long)changes.count,
              accepted,
              strongSelf.unreadDeltaPending);
        if (strongSelf.unreadDeltaPending) {
            strongSelf.unreadDeltaPending = NO;
            [strongSelf scheduleUnreadDiagnosticForSource:@"pending-event"];
        }
    }];
    if (!submitted) {
        self.unreadDeltaInFlight = NO;
        self.unreadDeltaPending = YES;
    }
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
    Class contactClass = NSClassFromString(MFObservedQQCurrentContactClass);
    id nativeIdentifier = MFObservedInvokeObjectGetter(
        contact, contactClass, @"id", @"QQ", MFObservedQQCurrentIDOffset);
    if ([nativeIdentifier conformsToProtocol:@protocol(NSCopying)]) {
        [keys addObject:nativeIdentifier];
    }
    uint64_t contactID = 0;
    if (MFObservedInvokeUnsignedIntegerGetterWithTypes(
            contact, contactClass, @"contactId", "Q16@0:8", @"QQ",
            MFObservedQQCurrentContactIDOffset, &contactID) &&
        contactID > 0) {
        [keys addObject:@(contactID)];
        [keys addObject:[NSString stringWithFormat:@"%llu",
            (unsigned long long)contactID]];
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
    Class contactClass = NSClassFromString(MFObservedQQCurrentContactClass);
    NSMutableArray<NSDictionary *> *candidates = [NSMutableArray array];
    NSMutableSet<NSString *> *identities = [NSMutableSet set];
    NSMutableSet<NSIndexPath *> *rows = [NSMutableSet set];
    NSUInteger indexPathValues = 0;
    NSUInteger numberValues = 0;
    NSUInteger localAvatarCount = 0;
    NSUInteger visibleAvatarCount = 0;
    NSUInteger remoteAvatarCandidateCount = 0;
    NSUInteger nativeAvatarBindingCount = 0;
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
        if (avatarData.length > 0) {
            localAvatarCount += 1;
        } else {
            UICollectionViewCell *cell =
                [collection cellForItemAtIndexPath:indexPath];
            avatarData = MFObservedAvatarDataFromView(cell, @"qq");
            avatarIsReal = avatarData.length > 0;
            visibleAvatarCount += avatarIsReal;
        }
        NSString *avatarURL =
            MFObservedQQAvatarURLFromCurrentContact(contact);
        int64_t unreadCount = 0;
        BOOL unreadKnown = MFObservedInvokeSignedIntegerGetter(
            contact, contactClass, @"unreadCnt", "q16@0:8", @"QQ",
            MFObservedQQUnreadCountOffset, &unreadCount);
        remoteAvatarCandidateCount += avatarURL.length > 0;
        [candidates addObject:@{
            @"identity": identity,
            @"nickname": MFObservedQQNicknameFromCurrentContact(contact),
            @"avatarData": avatarData ?: NSNull.null,
            @"avatarIsReal": @(avatarIsReal),
            @"avatarURLs": avatarURL.length > 0 ?
                @[avatarURL] : NSNull.null,
            @"contact": contact,
            @"indexPath": indexPath,
            @"unreadKnown": @(unreadKnown),
            @"hasUnread": @(unreadKnown && unreadCount > 0)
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
            if ([candidate[@"unreadKnown"] boolValue] &&
                (!session.unreadStateKnown ||
                 session.opaqueHandle.length == 0)) {
                session.unreadStateKnown = YES;
                session.hasUnread = [candidate[@"hasUnread"] boolValue];
            }
            NSString *peerUIN = nil;
            int chatType = -1;
            session.qqAvatarBindingKnown =
                MFObservedQQAvatarBindingFromCurrentContact(
                    candidate[@"contact"], &peerUIN, &chatType);
            session.qqAvatarPeerUIN = session.qqAvatarBindingKnown ?
                peerUIN : nil;
            session.qqAvatarChatType = session.qqAvatarBindingKnown ?
                chatType : -1;
            session.qqAvatarProviderKnown = NO;
            session.qqAvatarProviderIdentity = nil;
            if (session.qqAvatarBindingKnown &&
                (chatType == 1 || chatType == 2)) {
                session.qqAvatarProviderIdentity = peerUIN;
                session.qqAvatarProviderType = chatType == 1 ? 1 : 4;
                session.qqAvatarProviderSize = 140;
                session.qqAvatarProviderShape = 0;
                session.qqAvatarProviderKnown = YES;
            } else if (session.qqAvatarBindingKnown) {
                NSString *bindingKey = [NSString stringWithFormat:@"%d|%@",
                    chatType, peerUIN ?: @""];
                NSDictionary<NSString *, id> *observedProvider =
                    self.qqObservedAvatarProvidersByBinding[bindingKey];
                NSString *providerIdentity =
                    [observedProvider[@"identity"] isKindOfClass:
                        NSString.class] ? observedProvider[@"identity"] : nil;
                if (providerIdentity.length > 0) {
                    session.qqAvatarProviderIdentity = providerIdentity;
                    session.qqAvatarProviderType =
                        [observedProvider[@"type"] longLongValue];
                    session.qqAvatarProviderSize =
                        [observedProvider[@"size"] longLongValue];
                    session.qqAvatarProviderShape =
                        [observedProvider[@"shape"] longLongValue];
                    session.qqAvatarProviderKnown = YES;
                }
            }
            nativeAvatarBindingCount += session.qqAvatarBindingKnown;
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
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-inventory-bound ready=%d rawCount=%lu accepted=%lu uniqueRowCount=%lu indexPathValues=%lu numberValues=%lu localAvatarCount=%lu visibleAvatarCount=%lu remoteAvatarCandidateCount=%lu nativeAvatarBindingCount=%lu avatarDiagnosticBindAdmitted=%d avatarDiagnosticLoadAdmitted=%d unsupportedClassCount=%lu invalidIdentityCount=%lu invalidRowCount=%lu duplicateCount=%lu mapKeyClass=%@ mapValueClass=%@ failClosed=%d identityLogged=0 avatarBytesLogged=0",
          complete,
          (unsigned long)contacts.count,
          (unsigned long)candidates.count,
          (unsigned long)rows.count,
          (unsigned long)indexPathValues,
          (unsigned long)numberValues,
          (unsigned long)localAvatarCount,
          (unsigned long)visibleAvatarCount,
          (unsigned long)remoteAvatarCandidateCount,
          (unsigned long)nativeAvatarBindingCount,
          MFObservedQQAvatarListBindAdmission,
          MFObservedQQAvatarLoadAdmission,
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

- (BOOL)observeQQAvatarListBindForView:(id)view
                                peerUIN:(id)peerUIN
                               chatType:(int)chatType {
    NSString *peerValue = MFObservedStringFromValue(peerUIN);
    NSUInteger contactMatchCount = 0;
    NSDictionary<NSString *, id> *identitySources =
        MFObservedQQAvatarIdentitySourcesForBinding(
            self.latestQQRecentController, peerValue, chatType,
            &contactMatchCount);
    NSMutableDictionary<NSString *, id> *context = [@{
        @"peerValue": peerValue ?: NSNull.null,
        @"chatType": @(chatType),
        @"contactMatchCount": @(contactMatchCount)
    } mutableCopy];
    if (identitySources != nil) {
        [context addEntriesFromDictionary:identitySources];
    }
    objc_setAssociatedObject(view, MFObservedQQAvatarBindingContextKey,
        [context copy], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSString *peerClass = peerUIN == nil ? @"" :
        NSStringFromClass([peerUIN class]);
    NSString *signature = [NSString stringWithFormat:
        @"%d|%@|%lu|%lu|%d", chatType, peerClass,
        (unsigned long)peerValue.length,
        (unsigned long)contactMatchCount,
        identitySources != nil];
    if ([self.qqAvatarDiagnosticBindSignatures containsObject:signature] ||
        self.qqAvatarDiagnosticBindCount >=
            MFObservedQQAvatarDiagnosticMaximumEvents) {
        return NO;
    }
    [self.qqAvatarDiagnosticBindSignatures addObject:signature];
    self.qqAvatarDiagnosticBindCount += 1;
    UIImage *shownImage = MFObservedQQShownImageForView(view);
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-avatar-native-bind uniqueSequence=%lu chatType=%d peerPresent=%d peerClass=%@ peerLength=%lu contactMatchCount=%lu contactResolved=%d shownImageBefore=%d deduplicatedBySignature=1 observerOnly=1 forceDownloadInvoked=0 identityLogged=0 avatarBytesLogged=0",
          (unsigned long)self.qqAvatarDiagnosticBindCount,
          chatType,
          peerValue.length > 0,
          peerClass,
          (unsigned long)peerValue.length,
          (unsigned long)contactMatchCount,
          identitySources != nil,
          shownImage.CGImage != NULL);
    return YES;
}

- (BOOL)observeQQAvatarLoadForView:(id)view
                           identity:(id)identity
                               type:(int64_t)type
                            sceneID:(int64_t)sceneID
                               size:(int64_t)size
                              shape:(int64_t)shape
                          parameter:(id)parameter {
    NSDictionary *context = objc_getAssociatedObject(
        view, MFObservedQQAvatarBindingContextKey);
    NSString *boundPeer = [context[@"peerValue"]
        isKindOfClass:NSString.class] ? context[@"peerValue"] : nil;
    NSString *identityValue = MFObservedStringFromValue(identity);
    NSNumber *chatType = [context[@"chatType"]
        isKindOfClass:NSNumber.class] ? context[@"chatType"] : nil;
    BOOL identityMatchesBoundPeer = identityValue.length > 0 &&
        boundPeer.length > 0 && [identityValue isEqualToString:boundPeer];
    NSString *peerUID = [context[@"peerUID"]
        isKindOfClass:NSString.class] ? context[@"peerUID"] : nil;
    NSString *peerUIN = [context[@"peerUIN"]
        isKindOfClass:NSString.class] ? context[@"peerUIN"] : nil;
    NSString *nativeID = [context[@"nativeID"]
        isKindOfClass:NSString.class] ? context[@"nativeID"] : nil;
    NSString *contactID = [context[@"contactID"]
        isKindOfClass:NSString.class] ? context[@"contactID"] : nil;
    NSString *diffIdentifier = [context[@"diffIdentifier"]
        isKindOfClass:NSString.class] ? context[@"diffIdentifier"] : nil;
    BOOL matchesPeerUID = identityValue.length > 0 &&
        [identityValue isEqualToString:peerUID];
    BOOL matchesPeerUIN = identityValue.length > 0 &&
        [identityValue isEqualToString:peerUIN];
    BOOL matchesNativeID = identityValue.length > 0 &&
        [identityValue isEqualToString:nativeID];
    BOOL matchesContactID = identityValue.length > 0 &&
        [identityValue isEqualToString:contactID];
    BOOL matchesDiffIdentifier = identityValue.length > 0 &&
        [identityValue isEqualToString:diffIdentifier];
    BOOL providerObserved = NO;
    if (chatType.intValue == 1) {
        providerObserved = identityMatchesBoundPeer && type == 1 &&
            sceneID == 100 && size == 140 && shape == 0;
    } else if (chatType.intValue == 2) {
        providerObserved = identityMatchesBoundPeer && type == 4 &&
            sceneID == 100 && size == 140 && shape == 0;
    } else if (chatType.intValue == 8) {
        providerObserved = identityValue.length > 0 && type == 7 &&
            sceneID == 100 && size == 140 && shape == 1;
    }
    if (providerObserved && boundPeer.length > 0) {
        NSString *bindingKey = [NSString stringWithFormat:@"%d|%@",
            chatType.intValue, boundPeer];
        self.qqObservedAvatarProvidersByBinding[bindingKey] = @{
            @"identity": identityValue,
            @"type": @(type),
            @"size": @(size),
            @"shape": @(shape)
        };
        for (MFObservedPlatformSession *session in
                self.sessionsByIdentity.allValues) {
            if (!session.qqAvatarBindingKnown ||
                session.qqAvatarChatType != chatType.intValue ||
                ![session.qqAvatarPeerUIN isEqualToString:boundPeer]) {
                continue;
            }
            session.qqAvatarProviderIdentity = identityValue;
            session.qqAvatarProviderType = type;
            session.qqAvatarProviderSize = size;
            session.qqAvatarProviderShape = shape;
            session.qqAvatarProviderKnown = YES;
            if (session.opaqueHandle.length > 0 &&
                session.avatarIsPlaceholder && !session.avatarCacheReal) {
                session.avatarURLsExhausted = NO;
                [self enqueueAvatarLoadForSession:session];
            }
        }
    }
    NSString *identityClass = identity == nil ? @"" :
        NSStringFromClass([identity class]);
    NSString *parameterClass = parameter == nil ? @"" :
        NSStringFromClass([parameter class]);
    NSString *signature = [NSString stringWithFormat:
        @"%d|%d|%d|%@|%lu|%d|%d|%d|%d|%d|%d|%lld|%lld|%lld|%lld|%@",
        context != nil, chatType != nil, chatType.intValue, identityClass,
        (unsigned long)identityValue.length, identityMatchesBoundPeer,
        matchesPeerUID, matchesPeerUIN, matchesNativeID, matchesContactID,
        matchesDiffIdentifier, (long long)type, (long long)sceneID,
        (long long)size, (long long)shape, parameterClass];
    if ([self.qqAvatarDiagnosticLoadSignatures containsObject:signature] ||
        self.qqAvatarDiagnosticLoadCount >=
            MFObservedQQAvatarDiagnosticMaximumEvents) {
        return NO;
    }
    [self.qqAvatarDiagnosticLoadSignatures addObject:signature];
    self.qqAvatarDiagnosticLoadCount += 1;
    UIImage *shownImage = MFObservedQQShownImageForView(view);
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-avatar-native-load uniqueSequence=%lu bindingPresent=%d chatTypeKnown=%d chatType=%d identityPresent=%d identityClass=%@ identityLength=%lu identityMatchesBoundPeer=%d matchesPeerUID=%d matchesPeerUIN=%d matchesNativeID=%d matchesContactID=%d matchesDiffIdentifier=%d type=%lld sceneID=%lld size=%lld shape=%lld parameterPresent=%d parameterClass=%@ shownImageBefore=%d deduplicatedBySignature=1 observerOnly=1 forceDownloadInvoked=0 identityLogged=0 avatarBytesLogged=0",
          (unsigned long)self.qqAvatarDiagnosticLoadCount,
          context != nil,
          chatType != nil,
          chatType.intValue,
          identityValue.length > 0,
          identityClass,
          (unsigned long)identityValue.length,
          identityMatchesBoundPeer,
          matchesPeerUID,
          matchesPeerUIN,
          matchesNativeID,
          matchesContactID,
          matchesDiffIdentifier,
          (long long)type,
          (long long)sceneID,
          (long long)size,
          (long long)shape,
          parameter != nil,
          parameterClass,
          shownImage.CGImage != NULL);
    return YES;
}

- (void)observeDouyinSelectionWithController:(id)controller
                                    tableView:(UITableView *)tableView
                                    indexPath:(NSIndexPath *)indexPath {
    self.latestDouyinListController = controller;
    self.pendingDouyinIndexPath = indexPath;
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    self.pendingAvatarData = MFObservedDouyinAvatarDataFromExactCell(cell);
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
            if (self.pendingActivationAck == nil &&
                !self.douyinDockSelectionInFlight) {
                NSDictionary<NSString *, id> *values =
                    [self douyinIdentityValuesFromModel:model];
                NSString *identity = values == nil ? nil :
                    [NSString stringWithFormat:@"douyin|%@|%@",
                        values[@"conversationID"], values[@"shortID"]];
                MFObservedPlatformSession *session =
                    self.sessionsByIdentity[identity];
                if (session != nil) {
                    session.activationCount += 1;
                }
            }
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
         self.nativeAvatarCaptureViews[session.identity] != nil ||
         [self.queuedAvatarIdentities containsObject:session.identity] ||
         session.avatarCacheReal ||
         session.avatarURLsExhausted)) {
        return;
    }
    if (!sameCandidates) {
        [self.avatarTasks[session.identity] cancel];
        UIView *captureView =
            self.nativeAvatarCaptureViews[session.identity];
        if (captureView != nil) {
            MFObservedCancelDouyinAvatarCaptureView(
                [captureView isKindOfClass:UIImageView.class] ?
                    (UIImageView *)captureView : nil);
            objc_setAssociatedObject(captureView,
                MFObservedAvatarCaptureHandlerKey, nil,
                OBJC_ASSOCIATION_COPY_NONATOMIC);
            [self.nativeAvatarCaptureViews
                removeObjectForKey:session.identity];
            if (self.activeAvatarLoadCount > 0) {
                self.activeAvatarLoadCount -= 1;
            }
        }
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
    BOOL qq = [self.platformIdentifier isEqualToString:@"qq"];
    BOOL douyin = [self.platformIdentifier isEqualToString:@"douyin"];
    BOOL douyinNativeURL = douyin &&
        session.avatarURLAttempt < session.avatarURLStrings.count;
    BOOL douyinExactCell = douyin &&
        session.douyinExactCellAvatarRequired &&
        session.listController != nil && session.listIndexPath != nil;
    if (session == nil || !session.avatarIsPlaceholder ||
        session.avatarCacheReal || session.avatarURLsExhausted ||
        (qq && !session.qqAvatarProviderKnown) ||
        (douyin && !douyinNativeURL && !douyinExactCell) ||
        (!qq && !douyin) ||
        self.sessionsByIdentity[session.identity] != session ||
        self.avatarTasks[session.identity] != nil ||
        [self.activeQQAvatarIdentities containsObject:session.identity] ||
        self.nativeAvatarCaptureViews[session.identity] != nil ||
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
        if (self.avatarTasks[session.identity] != nil ||
            [self.activeQQAvatarIdentities
                containsObject:session.identity] ||
            self.nativeAvatarCaptureViews[session.identity] != nil) {
            [self.avatarLoadQueue addObject:session];
            [self.queuedAvatarIdentities addObject:session.identity];
            remainingScans -= 1;
            continue;
        }
        [self startAvatarLoadForSession:session
                               attempt:session.avatarURLAttempt];
        if (session.douyinExactCellAvatarRequired) {
            return;
        }
        remainingScans = self.avatarLoadQueue.count;
    }
}

- (void)startAvatarLoadForSession:(MFObservedPlatformSession *)session
                           attempt:(NSUInteger)attempt {
    if (session == nil || !session.avatarIsPlaceholder ||
        self.sessionsByIdentity[session.identity] != session) {
        return;
    }
    if ([self.platformIdentifier isEqualToString:@"qq"]) {
        [self startQQNativeAvatarLoadForSession:session];
        return;
    }
    if ([self.platformIdentifier isEqualToString:@"douyin"]) {
        if (session.douyinExactCellAvatarRequired) {
            [self startDouyinExactCellAvatarLoadForSession:session];
            return;
        }
        if (attempt >= session.avatarURLStrings.count) {
            return;
        }
        [self startDouyinNativeAvatarLoadForSession:session
                                           attempt:attempt];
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

- (void)startQQNativeAvatarLoadForSession:
            (MFObservedPlatformSession *)session {
    Class serviceClass = NSClassFromString(
        MFObservedQQProAvatarServiceClass);
    Class metaClass = object_getClass(serviceClass);
    IMP memoryImplementation = NULL;
    IMP loadImplementation = NULL;
    IMP pathImplementation = NULL;
    SEL memorySelector = NSSelectorFromString(
        @"loadAvatarImageInMemoryWithIdentity:type:size:shape:");
    SEL loadSelector = NSSelectorFromString(
        @"loadAvatarImageWithIdentity:type:size:shape:completeBlock:");
    SEL pathSelector = NSSelectorFromString(
        @"getAvatarPathWithIdentity:type:size:shape:");
    BOOL ready = session != nil && session.avatarIsPlaceholder &&
        session.qqAvatarProviderKnown &&
        session.qqAvatarProviderIdentity.length > 0 &&
        self.sessionsByIdentity[session.identity] == session &&
        ![self.activeQQAvatarIdentities containsObject:session.identity] &&
        MFObservedMethodContract(metaClass, memorySelector,
            "@48@0:8@16q24q32q40", @"QQ",
            MFObservedQQProAvatarMemoryOffset, &memoryImplementation) &&
        MFObservedMethodContract(metaClass, loadSelector,
            "@56@0:8@16q24q32q40@?48", @"QQ",
            MFObservedQQProAvatarAsyncLoadOffset, &loadImplementation) &&
        MFObservedMethodContract(metaClass, pathSelector,
            "@48@0:8@16q24q32q40", @"QQ",
            MFObservedQQProAvatarPathOffset, &pathImplementation);
    if (!ready) {
        session.avatarURLsExhausted = YES;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-load-failed platform=qq reason=native-provider-unavailable fallback=0 forceDownloadInvoked=0 identityLogged=0 avatarBytesLogged=0");
        [self drainAvatarLoadQueue];
        return;
    }

    NSString *sessionIdentity = [session.identity copy];
    NSString *providerIdentity = [session.qqAvatarProviderIdentity copy];
    int64_t providerType = session.qqAvatarProviderType;
    int64_t providerSize = session.qqAvatarProviderSize;
    int64_t providerShape = session.qqAvatarProviderShape;
    uint64_t generation = self.avatarLoadGeneration;
    [self.activeQQAvatarIdentities addObject:sessionIdentity];
    self.activeAvatarLoadCount += 1;
    __weak typeof(self) weakSelf = self;
    void (^finish)(UIImage *, NSString *) =
        ^(UIImage *image, NSString *source) {
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) strongSelf = weakSelf;
            if (strongSelf == nil ||
                generation != strongSelf.avatarLoadGeneration ||
                ![strongSelf.activeQQAvatarIdentities
                    containsObject:sessionIdentity]) {
                return;
            }
            [strongSelf.activeQQAvatarIdentities
                removeObject:sessionIdentity];
            if (strongSelf.activeAvatarLoadCount > 0) {
                strongSelf.activeAvatarLoadCount -= 1;
            }
            MFObservedPlatformSession *current =
                strongSelf.sessionsByIdentity[sessionIdentity];
            NSData *avatarData = MFObservedNormalizedAvatarData(image);
            if (current != nil && current.avatarIsPlaceholder &&
                !current.avatarCacheReal && avatarData.length > 0) {
                current.avatarData = avatarData;
                current.avatarIsPlaceholder = NO;
                current.avatarURLsExhausted = NO;
                NSLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-updated platform=qq sessionCount=%lu source=qq-native-provider stage=%@ forceDownloadInvoked=0 identityLogged=0 avatarBytesLogged=0",
                      (unsigned long)strongSelf.sessionsByIdentity.count,
                      source);
                [strongSelf scheduleAvatarRepublish];
            } else if (current != nil && current.avatarIsPlaceholder) {
                current.avatarURLsExhausted = YES;
                NSLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-load-failed platform=qq reason=native-provider-%@ fallback=0 forceDownloadInvoked=0 identityLogged=0 avatarBytesLogged=0",
                      source);
            }
            [strongSelf drainAvatarLoadQueue];
        });
    };

    @try {
        id memoryImage = ((id (*)(id, SEL, id, int64_t, int64_t,
            int64_t))(void *)memoryImplementation)(serviceClass,
                memorySelector, providerIdentity, providerType,
                providerSize, providerShape);
        if ([memoryImage isKindOfClass:UIImage.class] &&
            ((UIImage *)memoryImage).CGImage != NULL) {
            finish(memoryImage, @"memory");
            return;
        }
        id path = ((id (*)(id, SEL, id, int64_t, int64_t, int64_t))
            (void *)pathImplementation)(serviceClass, pathSelector,
                providerIdentity, providerType, providerSize,
                providerShape);
        NSData *pathData = MFObservedAvatarDataFromLocalPath(path);
        UIImage *pathImage = pathData.length > 0 ?
            [UIImage imageWithData:pathData] : nil;
        if (pathImage.CGImage != NULL) {
            finish(pathImage, @"path");
            return;
        }
        void (^completion)(UIImage *) = ^(UIImage *image) {
            finish(image, image.CGImage != NULL ? @"completion" : @"empty");
        };
        (void)((id (*)(id, SEL, id, int64_t, int64_t,
            int64_t, id))(void *)loadImplementation)(serviceClass,
                loadSelector, providerIdentity, providerType,
                providerSize, providerShape, completion);
    } @catch (__unused NSException *exception) {
        finish(nil, @"exception");
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MFObservedQQNativeAvatarTimeout * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil ||
            generation != strongSelf.avatarLoadGeneration ||
            ![strongSelf.activeQQAvatarIdentities
                containsObject:sessionIdentity]) {
            return;
        }
        finish(nil, @"timeout");
    });
}

- (void)startDouyinExactCellAvatarLoadForSession:
            (MFObservedPlatformSession *)session {
    UIViewController *controller = session.listController;
    UITableView *tableView = MFObservedTableViewInView(
        controller.viewIfLoaded);
    NSIndexPath *indexPath = session.listIndexPath;
    BOOL ready = session != nil && session.avatarIsPlaceholder &&
        session.douyinExactCellAvatarRequired && controller != nil &&
        tableView != nil && indexPath != nil && indexPath.section == 0 &&
        indexPath.row >= 0 &&
        indexPath.row < [tableView numberOfRowsInSection:0];
    if (!ready) {
        session.avatarURLsExhausted = YES;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-load-failed platform=douyin reason=exact-cell-unavailable fallback=0 identityLogged=0 avatarBytesLogged=0");
        dispatch_async(dispatch_get_main_queue(), ^{
            [self drainAvatarLoadQueue];
        });
        return;
    }
    self.activeAvatarLoadCount += 1;
    CGPoint originalOffset = tableView.contentOffset;
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    BOOL materialized = cell != nil;
    @try {
        if (!materialized) {
            [UIView performWithoutAnimation:^{
                [tableView scrollToRowAtIndexPath:indexPath
                    atScrollPosition:UITableViewScrollPositionMiddle
                    animated:NO];
                [tableView layoutIfNeeded];
            }];
            cell = [tableView cellForRowAtIndexPath:indexPath];
            materialized = cell != nil;
        }
    } @catch (__unused NSException *exception) {
        cell = nil;
        materialized = NO;
    }
    NSData *avatarData = materialized ?
        MFObservedDouyinAvatarDataFromExactCell(cell) : nil;
    [UIView performWithoutAnimation:^{
        [tableView setContentOffset:originalOffset animated:NO];
        [tableView layoutIfNeeded];
    }];
    if (self.activeAvatarLoadCount > 0) {
        self.activeAvatarLoadCount -= 1;
    }
    MFObservedPlatformSession *current =
        self.sessionsByIdentity[session.identity];
    if (current == session && current.avatarIsPlaceholder &&
        avatarData.length > 0) {
        current.avatarData = avatarData;
        current.avatarIsPlaceholder = NO;
        current.avatarURLsExhausted = NO;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-updated platform=douyin sessionCount=%lu source=app-native-exact-cell materialized=%d identityLogged=0 URLLogged=0 avatarBytesLogged=0",
              (unsigned long)self.sessionsByIdentity.count,
              materialized);
        [self scheduleAvatarRepublish];
    } else if (current == session) {
        current.avatarURLsExhausted = YES;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-load-failed platform=douyin reason=exact-cell-image-unavailable fallback=0 materialized=%d identityLogged=0 URLLogged=0 avatarBytesLogged=0",
              materialized);
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        [self drainAvatarLoadQueue];
    });
}

- (void)startDouyinNativeAvatarLoadForSession:
            (MFObservedPlatformSession *)session
                                         attempt:(NSUInteger)attempt {
    if (session == nil || !session.avatarIsPlaceholder ||
        self.sessionsByIdentity[session.identity] != session ||
        attempt >= session.avatarURLStrings.count ||
        self.nativeAvatarCaptureViews[session.identity] != nil) {
        return;
    }
    Class captureClass = MFObservedDouyinAvatarCaptureViewClass();
    Class utilityClass = NSClassFromString(
        MFObservedDouyinAvatarUtilityClass);
    id utility = MFObservedInvokeClassObjectGetter(
        utilityClass, @"sharedInstance", @"AwemeCore",
        MFObservedDouyinAvatarUtilitySharedOffset);
    Class avatarCacheManagerClass = NSClassFromString(
        MFObservedDouyinAvatarCacheManagerClass);
    UIImage *placeholder = MFObservedInvokeClassObjectGetter(
        avatarCacheManagerClass, @"defaultAvatarPlaceholder", @"AwemeCore",
        MFObservedDouyinAvatarPlaceholderOffset);
    NSData *placeholderData = MFObservedNormalizedAvatarData(placeholder);
    SEL loadSelector = NSSelectorFromString(
        @"loadAvatarWithIMCacheWithImageView:URLArray:placeholder:shareModel:roundCornerRatio:trackScene:completion:");
    IMP loadImplementation = NULL;
    BOOL ready = captureClass != Nil && utility != nil &&
        placeholderData.length > 0 &&
        MFObservedMethodContract(
            utilityClass, loadSelector,
            "v72@0:8@16@24@32@40d48@56@?64", @"AwemeCore",
            MFObservedDouyinAvatarUtilityLoadOffset,
            &loadImplementation);
    NSMutableArray<NSURL *> *URLs = [NSMutableArray array];
    for (NSUInteger index = attempt;
         index < session.avatarURLStrings.count; index += 1) {
        NSURL *URL = [NSURL URLWithString:session.avatarURLStrings[index]];
        if (URL != nil) {
            [URLs addObject:URL];
        }
    }
    if (!ready || URLs.count == 0) {
        session.avatarURLsExhausted = YES;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-load-failed platform=douyin reason=native-loader-unavailable attempt=%lu candidateCount=%lu fallback=0 identityLogged=0 URLLogged=0 avatarBytesLogged=0",
              (unsigned long)(attempt + 1),
              (unsigned long)session.avatarURLStrings.count);
        [self drainAvatarLoadQueue];
        return;
    }
    session.avatarURLAttempt = attempt;
    NSString *identity = [session.identity copy];
    NSArray<NSString *> *candidateSnapshot = session.avatarURLStrings;
    uint64_t loadGeneration = self.avatarLoadGeneration;
    UIImageView *captureView = [[captureClass alloc]
        initWithFrame:CGRectMake(0.0, 0.0, 96.0, 96.0)];
    if (captureView == nil) {
        session.avatarURLsExhausted = YES;
        [self drainAvatarLoadQueue];
        return;
    }
    self.activeAvatarLoadCount += 1;
    self.nativeAvatarCaptureViews[identity] = captureView;
    __weak typeof(self) weakSelf = self;
    __weak UIImageView *weakCaptureView = captureView;
    MFObservedAvatarCaptureHandler handler = ^(UIImage *image) {
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) strongSelf = weakSelf;
            UIImageView *strongCaptureView = weakCaptureView;
            if (strongSelf == nil || strongCaptureView == nil ||
                loadGeneration != strongSelf.avatarLoadGeneration ||
                strongSelf.nativeAvatarCaptureViews[identity] !=
                    strongCaptureView) {
                return;
            }
            NSData *normalized = MFObservedNormalizedAvatarData(image);
            if (normalized.length == 0 ||
                [normalized isEqualToData:placeholderData]) {
                return;
            }
            MFObservedCancelDouyinAvatarCaptureView(strongCaptureView);
            objc_setAssociatedObject(strongCaptureView,
                MFObservedAvatarCaptureHandlerKey, nil,
                OBJC_ASSOCIATION_COPY_NONATOMIC);
            [strongSelf.nativeAvatarCaptureViews removeObjectForKey:identity];
            if (strongSelf.activeAvatarLoadCount > 0) {
                strongSelf.activeAvatarLoadCount -= 1;
            }
            MFObservedPlatformSession *current =
                strongSelf.sessionsByIdentity[identity];
            if (current == nil || current.avatarURLAttempt != attempt ||
                ![current.avatarURLStrings
                    isEqualToArray:candidateSnapshot] ||
                !current.avatarIsPlaceholder || current.avatarCacheReal) {
                [strongSelf drainAvatarLoadQueue];
                return;
            }
            current.avatarData = normalized;
            current.avatarIsPlaceholder = NO;
            current.avatarURLsExhausted = NO;
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-updated platform=douyin sessionCount=%lu source=app-native-loader candidateCount=%lu identityLogged=0 URLLogged=0 avatarBytesLogged=0",
                  (unsigned long)strongSelf.sessionsByIdentity.count,
                  (unsigned long)candidateSnapshot.count);
            [strongSelf scheduleAvatarRepublish];
            [strongSelf drainAvatarLoadQueue];
        });
    };
    objc_setAssociatedObject(captureView,
        MFObservedAvatarCaptureHandlerKey, handler,
        OBJC_ASSOCIATION_COPY_NONATOMIC);
    @try {
        ((void (*)(id, SEL, id, id, id, id, double, id, id))(void *)
            loadImplementation)(
                utility, loadSelector, captureView, [URLs copy],
                placeholder, nil, 0.5, nil, nil);
    } @catch (__unused NSException *exception) {
        MFObservedCancelDouyinAvatarCaptureView(captureView);
        objc_setAssociatedObject(captureView,
            MFObservedAvatarCaptureHandlerKey, nil,
            OBJC_ASSOCIATION_COPY_NONATOMIC);
        [self.nativeAvatarCaptureViews removeObjectForKey:identity];
        if (self.activeAvatarLoadCount > 0) {
            self.activeAvatarLoadCount -= 1;
        }
        session.avatarURLsExhausted = YES;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-load-failed platform=douyin reason=native-loader-exception attempt=%lu candidateCount=%lu fallback=0 identityLogged=0 URLLogged=0 avatarBytesLogged=0",
              (unsigned long)(attempt + 1),
              (unsigned long)candidateSnapshot.count);
        [self drainAvatarLoadQueue];
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MFObservedDouyinNativeAvatarTimeout * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        UIImageView *strongCaptureView = weakCaptureView;
        if (strongSelf == nil || strongCaptureView == nil ||
            loadGeneration != strongSelf.avatarLoadGeneration ||
            strongSelf.nativeAvatarCaptureViews[identity] !=
                strongCaptureView) {
            return;
        }
        MFObservedCancelDouyinAvatarCaptureView(strongCaptureView);
        objc_setAssociatedObject(strongCaptureView,
            MFObservedAvatarCaptureHandlerKey, nil,
            OBJC_ASSOCIATION_COPY_NONATOMIC);
        [strongSelf.nativeAvatarCaptureViews removeObjectForKey:identity];
        if (strongSelf.activeAvatarLoadCount > 0) {
            strongSelf.activeAvatarLoadCount -= 1;
        }
        MFObservedPlatformSession *current =
            strongSelf.sessionsByIdentity[identity];
        if (current != nil && current.avatarURLAttempt == attempt &&
            [current.avatarURLStrings isEqualToArray:candidateSnapshot] &&
            current.avatarIsPlaceholder) {
            current.avatarURLsExhausted = YES;
        }
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=avatar-load-failed platform=douyin reason=native-loader-timeout attempt=%lu candidateCount=%lu fallback=0 identityLogged=0 URLLogged=0 avatarBytesLogged=0",
              (unsigned long)(attempt + 1),
              (unsigned long)candidateSnapshot.count);
        [strongSelf drainAvatarLoadQueue];
    });
}

- (void)cancelAvatarLoadsForBackground:(NSNotification *)notification {
    (void)notification;
    self.avatarLoadGeneration += 1;
    for (NSURLSessionDataTask *task in self.avatarTasks.allValues) {
        [task cancel];
    }
    [self.avatarTasks removeAllObjects];
    for (UIView *captureView in
            self.nativeAvatarCaptureViews.allValues) {
        MFObservedCancelDouyinAvatarCaptureView(
            [captureView isKindOfClass:UIImageView.class] ?
                (UIImageView *)captureView : nil);
        objc_setAssociatedObject(captureView,
            MFObservedAvatarCaptureHandlerKey, nil,
            OBJC_ASSOCIATION_COPY_NONATOMIC);
    }
    [self.nativeAvatarCaptureViews removeAllObjects];
    [self.activeQQAvatarIdentities removeAllObjects];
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

- (void)emitDouyinReturnSurfaceForController:
        (UIViewController *)controller {
    if (![self.platformIdentifier isEqualToString:@"douyin"] ||
        controller == nil) {
        return;
    }
    Class chatClass = NSClassFromString(MFObservedDouyinMessageController);
    BOOL relevant = controller == self.douyinReturnOriginController ||
        controller == self.douyinLastTransferSourceController ||
        controller == self.douyinLastDockDestinationController ||
        (chatClass != Nil && [controller isKindOfClass:chatClass]);
    if (!relevant) {
        return;
    }
    UINavigationController *navigation = controller.navigationController;
    NSArray<UIViewController *> *stack = navigation.viewControllers;
    UIViewController *origin = self.douyinReturnOriginController;
    UIViewController *source = self.douyinLastTransferSourceController;
    UIViewController *destination =
        self.douyinLastDockDestinationController;
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-return-surface controllerClass=%@ navigationPresent=%d stackCount=%lu controllerIsTop=%d controllerIsOrigin=%d controllerIsLastSource=%d controllerIsLastDestination=%d originPresent=%d originInStack=%d lastSourcePresent=%d lastSourceInStack=%d lastDestinationPresent=%d lastDestinationInStack=%d presentingPresent=%d presentedPresent=%d returnStructureOnly=1 navigationMutated=0 identityLogged=0 contentCaptured=0",
          NSStringFromClass(controller.class) ?: @"",
          navigation != nil,
          (unsigned long)stack.count,
          navigation.topViewController == controller,
          controller == origin,
          controller == source,
          controller == destination,
          origin != nil,
          origin != nil && [stack containsObject:origin],
          source != nil,
          source != nil && [stack containsObject:source],
          destination != nil,
          destination != nil && [stack containsObject:destination],
          controller.presentingViewController != nil,
          controller.presentedViewController != nil);
}

- (void)finishDouyinReturnTransactionForSuccess:(BOOL)success {
    if (!self.pendingDouyinReturnDiagnostic) {
        return;
    }
    UIViewController *source = self.pendingDouyinTransferSourceController;
    UIViewController *previousDestination =
        self.pendingDouyinPreviousDestinationController;
    UIViewController *destination = self.pendingDouyinSettledController;
    UINavigationController *sourceNavigation =
        self.pendingDouyinSourceNavigation;
    UINavigationController *destinationNavigation =
        destination.navigationController;
    NSArray<UIViewController *> *destinationStack =
        destinationNavigation.viewControllers;
    NSUInteger previousIndex = previousDestination == nil ? NSNotFound :
        [destinationStack indexOfObjectIdenticalTo:previousDestination];
    NSUInteger destinationIndex = destination == nil ? NSNotFound :
        [destinationStack indexOfObjectIdenticalTo:destination];
    BOOL previousDirectlyBelow = previousIndex != NSNotFound &&
        destinationIndex != NSNotFound && previousIndex + 1 == destinationIndex;
    UIViewController *origin = self.douyinReturnOriginController;
    BOOL sameNavigation = sourceNavigation != nil &&
        sourceNavigation == destinationNavigation;
    BOOL destinationIsTop = destination != nil &&
        destinationNavigation.topViewController == destination;
    BOOL sourceStillInStack = source != nil &&
        [destinationStack containsObject:source];
    BOOL originInStack = origin != nil &&
        [destinationStack containsObject:origin];
    BOOL exactGrowth = self.pendingDouyinSourceStackCount >= 1 &&
        destinationStack.count == self.pendingDouyinSourceStackCount + 1;
    BOOL compactionAdmitted = success && sameNavigation && exactGrowth &&
        destinationIsTop && previousDestination != nil &&
        previousDestination == source && sourceStillInStack &&
        previousDirectlyBelow && originInStack &&
        origin != source && origin != destination;
    BOOL compactionScheduled = NO;
    if (compactionAdmitted) {
        self.pendingDouyinCompactionNavigation = destinationNavigation;
        self.pendingDouyinCompactionOrigin = origin;
        self.pendingDouyinCompactionPreviousDestination =
            previousDestination;
        self.pendingDouyinCompactionDestination = destination;
        self.pendingDouyinCompactionStackCount = destinationStack.count;
        self.pendingDouyinCompactionSequence =
            self.douyinReturnDiagnosticSequence;
        self.pendingDouyinCompactionEnqueued = NO;
        compactionScheduled = YES;
        uint64_t compactionSequence =
            self.pendingDouyinCompactionSequence;
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
            (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            typeof(self) strongSelf = weakSelf;
            if (strongSelf == nil ||
                strongSelf.pendingDouyinCompactionSequence !=
                    compactionSequence ||
                strongSelf.pendingDouyinCompactionDestination == nil) {
                return;
            }
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-return-compaction-timeout sequence=%llu destinationPresent=1 enqueued=%d navigationMutated=0 identityLogged=0 contentCaptured=0",
                  (unsigned long long)compactionSequence,
                  strongSelf.pendingDouyinCompactionEnqueued);
            strongSelf.pendingDouyinCompactionNavigation = nil;
            strongSelf.pendingDouyinCompactionOrigin = nil;
            strongSelf.pendingDouyinCompactionPreviousDestination = nil;
            strongSelf.pendingDouyinCompactionDestination = nil;
            strongSelf.pendingDouyinCompactionStackCount = 0;
            strongSelf.pendingDouyinCompactionSequence = 0;
            strongSelf.pendingDouyinCompactionEnqueued = NO;
        });
    }
    NSUInteger finalStackCount = destinationNavigation.viewControllers.count;
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-return-after-settled sequence=%llu success=%d sourcePresent=%d destinationPresent=%d previousDestinationPresent=%d sourceNavigationPresent=%d destinationNavigationPresent=%d sameNavigation=%d stackCountBefore=%lu stackCountAfter=%lu finalStackCount=%lu destinationIsTop=%d sourceStillInStack=%d previousDestinationStillInStack=%d previousDestinationDirectlyBelow=%d originPresent=%d originInStack=%d exactGrowth=%d compactionAdmitted=%d compactionScheduled=%d compactionAttempted=0 compactionAccepted=0 rollbackAttempted=0 sourcePresentedDestination=%d destinationPresentedBySource=%d navigationMutated=0 identityLogged=0 contentCaptured=0",
          (unsigned long long)self.douyinReturnDiagnosticSequence,
          success,
          source != nil,
          destination != nil,
          previousDestination != nil,
          sourceNavigation != nil,
          destinationNavigation != nil,
          sameNavigation,
          (unsigned long)self.pendingDouyinSourceStackCount,
          (unsigned long)destinationStack.count,
          (unsigned long)finalStackCount,
          destinationIsTop,
          sourceStillInStack,
          previousIndex != NSNotFound,
          previousDirectlyBelow,
          origin != nil,
          originInStack,
          exactGrowth,
          compactionAdmitted,
          compactionScheduled,
          source != nil && destination != nil &&
              source.presentedViewController == destination,
          source != nil && destination != nil &&
              destination.presentingViewController == source);
    if (success && destination != nil) {
        self.douyinLastTransferSourceController = source;
        self.douyinLastDockDestinationController = destination;
    }
    self.pendingDouyinReturnDiagnostic = NO;
    self.pendingDouyinTransferSourceController = nil;
    self.pendingDouyinPreviousDestinationController = nil;
    self.pendingDouyinSettledController = nil;
    self.pendingDouyinSourceNavigation = nil;
    self.pendingDouyinSourceStackCount = 0;
}

- (void)scheduleDouyinCompactionForAppearedController:
        (UIViewController *)controller {
    if (![self.platformIdentifier isEqualToString:@"douyin"] ||
        controller == nil || self.pendingDouyinCompactionEnqueued ||
        controller != self.pendingDouyinCompactionDestination) {
        return;
    }
    self.pendingDouyinCompactionEnqueued = YES;
    uint64_t sequence = self.pendingDouyinCompactionSequence;
    id<UIViewControllerTransitionCoordinator> transitionCoordinator =
        controller.transitionCoordinator;
    BOOL transitionAnimated = transitionCoordinator != nil &&
        transitionCoordinator.isAnimated;
    __weak typeof(self) weakSelf = self;
    void (^performCompaction)(void) = ^{
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) strongSelf = weakSelf;
            UINavigationController *navigation =
                strongSelf.pendingDouyinCompactionNavigation;
            UIViewController *origin =
                strongSelf.pendingDouyinCompactionOrigin;
            UIViewController *previousDestination =
                strongSelf.pendingDouyinCompactionPreviousDestination;
            UIViewController *destination =
                strongSelf.pendingDouyinCompactionDestination;
            if (strongSelf == nil ||
                strongSelf.pendingDouyinCompactionSequence != sequence ||
                navigation == nil || origin == nil ||
                previousDestination == nil || destination == nil) {
                return;
            }
            NSArray<UIViewController *> *originalStack =
                navigation.viewControllers;
            NSUInteger previousIndex = [originalStack
                indexOfObjectIdenticalTo:previousDestination];
            NSUInteger destinationIndex = [originalStack
                indexOfObjectIdenticalTo:destination];
            NSUInteger originIndex = [originalStack
                indexOfObjectIdenticalTo:origin];
            BOOL exactStack = originalStack.count ==
                strongSelf.pendingDouyinCompactionStackCount;
            BOOL destinationIsTop = navigation.topViewController ==
                destination;
            BOOL previousDirectlyBelow = previousIndex != NSNotFound &&
                destinationIndex != NSNotFound &&
                previousIndex + 1 == destinationIndex;
            BOOL originPresent = originIndex != NSNotFound;
            BOOL admitted = exactStack && destinationIsTop &&
                previousDirectlyBelow && originPresent &&
                origin != previousDestination && origin != destination;
            BOOL attempted = NO;
            BOOL accepted = NO;
            BOOL rollbackAttempted = NO;
            BOOL exceptionCaught = NO;
            if (admitted) {
                NSMutableArray<UIViewController *> *compacted =
                    [originalStack mutableCopy];
                [compacted removeObjectAtIndex:previousIndex];
                attempted = YES;
                @try {
                    [UIView performWithoutAnimation:^{
                        [navigation setViewControllers:compacted animated:NO];
                        [navigation.view layoutIfNeeded];
                    }];
                    NSArray<UIViewController *> *settledStack =
                        navigation.viewControllers;
                    accepted = settledStack.count == compacted.count &&
                        navigation.topViewController == destination &&
                        [settledStack indexOfObjectIdenticalTo:
                            previousDestination] == NSNotFound &&
                        [settledStack indexOfObjectIdenticalTo:origin] !=
                            NSNotFound;
                    if (!accepted) {
                        rollbackAttempted = YES;
                        [navigation setViewControllers:originalStack
                                              animated:NO];
                    }
                } @catch (__unused NSException *exception) {
                    exceptionCaught = YES;
                    rollbackAttempted = YES;
                    @try {
                        [navigation setViewControllers:originalStack
                                              animated:NO];
                    } @catch (__unused NSException *rollbackException) {
                    }
                }
            }
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-return-compaction sequence=%llu viewDidAppear=1 nextMainTurn=1 transitionCoordinatorPresent=%d transitionAnimated=%d exactStack=%d destinationIsTop=%d previousDirectlyBelow=%d originPresent=%d admitted=%d attempted=%d accepted=%d rollbackAttempted=%d exceptionCaught=%d originalStackCount=%lu finalStackCount=%lu navigationMutated=%d identityLogged=0 contentCaptured=0",
                  (unsigned long long)sequence,
                  transitionCoordinator != nil,
                  transitionAnimated,
                  exactStack,
                  destinationIsTop,
                  previousDirectlyBelow,
                  originPresent,
                  admitted,
                  attempted,
                  accepted,
                  rollbackAttempted,
                  exceptionCaught,
                  (unsigned long)originalStack.count,
                  (unsigned long)navigation.viewControllers.count,
                  accepted);
            strongSelf.pendingDouyinCompactionNavigation = nil;
            strongSelf.pendingDouyinCompactionOrigin = nil;
            strongSelf.pendingDouyinCompactionPreviousDestination = nil;
            strongSelf.pendingDouyinCompactionDestination = nil;
            strongSelf.pendingDouyinCompactionStackCount = 0;
            strongSelf.pendingDouyinCompactionSequence = 0;
            strongSelf.pendingDouyinCompactionEnqueued = NO;
        });
    };
    if (transitionAnimated) {
        BOOL registered = [transitionCoordinator animateAlongsideTransition:nil
            completion:^(__unused id<UIViewControllerTransitionCoordinatorContext>
                context) {
            performCompaction();
        }];
        if (!registered) {
            performCompaction();
        }
    } else {
        performCompaction();
    }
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
    if ([self.platformIdentifier isEqualToString:@"qq"] &&
        !self.qqDiagnosticRecentListenerRegistered) {
        [self registerQQUnreadListenerIfPossible];
    }
    if ([self.platformIdentifier isEqualToString:@"douyin"]) {
        [self scheduleDouyinVisibleSelectionReconcile];
        [self scheduleDouyinCompactionForAppearedController:controller];
        [self emitDouyinReturnSurfaceForController:controller];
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
        [[MFGlobalDockActivationCoordinator sharedCoordinator]
            restoreOriginIfNavigationReturnedToRoot:
                controller.navigationController];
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
    } else if ([self.platformIdentifier isEqualToString:@"qq"] &&
               [className isEqualToString:
                    MFObservedQQDataLineController]) {
        identity = MFObservedQQIdentityFromCurrentContact(
            self.pendingQQContact);
        if ([identity hasPrefix:@"qq-special|dataline|"]) {
            MFObservedPlatformSession *session = [self
                upsertIdentity:identity
                nickname:controller.title ?: @""
                avatarData:self.pendingAvatarData
                realAvatar:self.pendingAvatarData.length > 0];
            session.nativeAnchor = self.pendingQQContact;
            session.connectorAnchor = self.latestQQListPart;
            session.listController = self.latestQQRecentController;
            session.activationCount += 1;
        } else {
            identity = nil;
        }
        self.pendingQQContact = nil;
        self.pendingAvatarData = nil;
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
        [self observeDouyinListDidUpdate:controller];
        return;
    }
    if (identity.length > 0) {
        MFObservedPlatformSession *observedSession =
            self.sessionsByIdentity[identity];
        if (observedSession != nil) {
            observedSession.unreadStateKnown = YES;
            observedSession.hasUnread = NO;
        }
        if ([self.platformIdentifier isEqualToString:@"douyin"]) {
            [self completePendingActivationWithIdentity:identity
                                              controller:controller];
            if (![self.selectedIdentity isEqualToString:identity]) {
                self.selectedIdentity = identity;
                [self publishSessions];
            }
        } else {
            self.selectedIdentity = identity;
            [self publishSessions];
            [self completePendingActivationWithIdentity:identity
                                              controller:controller];
        }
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
    NSUInteger eligibleCount = 0;
    NSUInteger excludedCount = 0;
    NSUInteger eligibilityUnknownCount = 0;
    NSUInteger unresolvedCount = 0;
    NSUInteger duplicateCount = 0;
    NSUInteger avatarDirectSourceCount = 0;
    NSUInteger avatarPrimarySourceCount = 0;
    NSUInteger avatarSecondarySourceCount = 0;
    NSUInteger avatarIconSourceCount = 0;
    NSUInteger avatarCustomizedBlockCount = 0;
    NSUInteger avatarConversationIconCount = 0;
    NSUInteger avatarCustomizedOnlyCount = 0;
    NSUInteger avatarNoCandidateCount = 0;
    NSMutableDictionary<NSString *, NSNumber *> *noCandidateModelTypes =
        [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, NSNumber *> *noCandidateServiceTypes =
        [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, NSNumber *> *
        noCandidateConversationTypes = [NSMutableDictionary dictionary];
    NSMutableSet<NSString *> *currentIdentities = [NSMutableSet set];
    NSMutableArray<NSDictionary<NSString *, id> *> *candidates =
        [NSMutableArray arrayWithCapacity:reported];
    Class modelClass = NSClassFromString(MFObservedDouyinChatModelClass);
    for (NSUInteger index = 0; index < reported; index += 1) {
        id model = chatList[index];
        BOOL fromIMSDK = NO;
        BOOL eligibilityKnown = MFObservedInvokeBoolGetter(
            model, modelClass, @"isFromIMSDK", @"AwemeCore",
            MFObservedDouyinIsFromIMSDKOffset, &fromIMSDK);
        if (!eligibilityKnown) {
            eligibilityUnknownCount += 1;
            continue;
        }
        if (!fromIMSDK) {
            excludedCount += 1;
            continue;
        }
        eligibleCount += 1;
        NSDictionary *values = [self douyinIdentityValuesFromModel:model];
        BOOL avatarDirect = [values[@"avatarSourceDirect"] boolValue];
        BOOL avatarPrimary = [values[@"avatarSourcePrimary"] boolValue];
        BOOL avatarSecondary = [values[@"avatarSourceSecondary"] boolValue];
        BOOL avatarIcon = [values[@"avatarSourceIcon"] boolValue];
        BOOL avatarCustomized =
            [values[@"avatarSourceCustomizedBlock"] boolValue];
        BOOL avatarConversationIcon =
            [values[@"avatarSourceConversationIcon"] boolValue];
        NSArray<NSString *> *avatarURLs = [values[@"avatarURLs"]
            isKindOfClass:NSArray.class] ? values[@"avatarURLs"] : @[];
        avatarDirectSourceCount += avatarDirect;
        avatarPrimarySourceCount += avatarPrimary;
        avatarSecondarySourceCount += avatarSecondary;
        avatarIconSourceCount += avatarIcon;
        avatarCustomizedBlockCount += avatarCustomized;
        avatarConversationIconCount += avatarConversationIcon;
        avatarCustomizedOnlyCount += avatarCustomized &&
            avatarURLs.count == 0;
        avatarNoCandidateCount += avatarURLs.count == 0;
        if (avatarURLs.count == 0) {
            int64_t modelType = 0;
            BOOL modelTypeKnown = MFObservedInvokeSignedIntegerGetter(
                model, modelClass, @"type", "q16@0:8", @"AwemeCore",
                MFObservedDouyinModelTypeOffset, &modelType);
            int64_t serviceType = 0;
            BOOL serviceTypeKnown = MFObservedInvokeSignedIntegerGetter(
                model, modelClass, @"serviceType", "q16@0:8",
                @"AwemeCore", MFObservedDouyinServiceTypeOffset,
                &serviceType);
            NSNumber *conversationType = [values[@"conversationType"]
                isKindOfClass:NSNumber.class] ?
                    values[@"conversationType"] : nil;
            MFObservedIncrementNumericHistogram(
                noCandidateModelTypes, modelTypeKnown, modelType);
            MFObservedIncrementNumericHistogram(
                noCandidateServiceTypes, serviceTypeKnown, serviceType);
            MFObservedIncrementNumericHistogram(
                noCandidateConversationTypes, conversationType != nil,
                conversationType.longLongValue);
        }
        NSString *identity = values == nil ? nil :
            [NSString stringWithFormat:@"douyin|%@|%@",
                values[@"conversationID"], values[@"shortID"]];
        if (identity.length == 0) {
            unresolvedCount += 1;
            continue;
        }
        fullIdentityCount += 1;
        MFObservedPlatformSession *existingSession =
            self.sessionsByIdentity[identity];
        if ([currentIdentities containsObject:identity]) {
            duplicateCount += 1;
            continue;
        }
        [currentIdentities addObject:identity];
        NSIndexPath *indexPath = [NSIndexPath indexPathForRow:(NSInteger)index
                                                   inSection:0];
        UIImage *modelAvatarImage =
            MFObservedDouyinAvatarImageFromModel(model);
        localAvatarCount += modelAvatarImage != nil;
        BOOL needsAvatar = existingSession == nil ||
            (existingSession.avatarIsPlaceholder &&
             !existingSession.avatarCacheReal);
        NSData *modelAvatar = needsAvatar ?
            MFObservedNormalizedAvatarData(modelAvatarImage) : nil;
        NSData *avatarData = needsAvatar ? modelAvatar : nil;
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
    BOOL complete = eligibleCount > 0 &&
        candidates.count == eligibleCount &&
        currentIdentities.count == eligibleCount &&
        eligibilityUnknownCount == 0 && unresolvedCount == 0 &&
        duplicateCount == 0 && MFObservedOriginalDouyinSelect != NULL &&
        MFObservedDouyinSelectAdmission;
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=list-enumerated platform=douyin reported=%lu eligible=%lu excluded=%lu eligibilityUnknown=%lu accepted=%lu complete=%d fullIdentity=%lu unresolved=%lu duplicates=%lu modelAvatarCount=%lu exactSessionIdentifier=1 nativeEligibility=isFromIMSDK twoPhaseCommit=1 identityLogged=0 avatarBytesLogged=0",
          (unsigned long)reported,
          (unsigned long)eligibleCount,
          (unsigned long)excludedCount,
          (unsigned long)eligibilityUnknownCount,
          (unsigned long)candidates.count,
          complete,
          (unsigned long)fullIdentityCount,
          (unsigned long)unresolvedCount,
          (unsigned long)duplicateCount,
          (unsigned long)localAvatarCount);
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-avatar-source-summary reported=%lu eligible=%lu direct=%lu primary=%lu secondary=%lu icon=%lu conversationIcon=%lu customizedBlock=%lu customizedOnly=%lu noCandidate=%lu URLLogged=0 identityLogged=0 avatarBytesLogged=0",
          (unsigned long)reported,
          (unsigned long)eligibleCount,
          (unsigned long)avatarDirectSourceCount,
          (unsigned long)avatarPrimarySourceCount,
          (unsigned long)avatarSecondarySourceCount,
          (unsigned long)avatarIconSourceCount,
          (unsigned long)avatarConversationIconCount,
          (unsigned long)avatarCustomizedBlockCount,
          (unsigned long)avatarCustomizedOnlyCount,
          (unsigned long)avatarNoCandidateCount);
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-avatar-no-candidate-shape noCandidate=%lu modelTypeHistogram=%@ serviceTypeHistogram=%@ conversationTypeHistogram=%@ numericOnly=1 identityLogged=0 nicknameLogged=0 URLLogged=0 avatarBytesLogged=0",
          (unsigned long)avatarNoCandidateCount,
          MFObservedNumericHistogramDescription(noCandidateModelTypes),
          MFObservedNumericHistogramDescription(noCandidateServiceTypes),
          MFObservedNumericHistogramDescription(
              noCandidateConversationTypes));
    if (!complete) {
        return;
    }
    NSMutableArray<NSDictionary<NSString *, id> *> *structure =
        [NSMutableArray arrayWithCapacity:candidates.count];
    for (NSDictionary<NSString *, id> *candidate in candidates) {
        NSDictionary<NSString *, id> *values = candidate[@"values"];
        NSIndexPath *indexPath = candidate[@"indexPath"];
        [structure addObject:@{
            @"identity": candidate[@"identity"],
            @"nickname": values[@"nickname"] ?: @"",
            @"nativeOrder": @((NSUInteger)indexPath.row),
            @"conversationType": values[@"conversationType"] ?: @0
        }];
    }
    BOOL structureChanged = ![structure isEqualToArray:
        self.lastDouyinInventoryStructure];
    BOOL avatarChanged = NO;
    NSUInteger addedSessionCount = 0;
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
        NSData *previousAvatar = session.avatarData;
        BOOL previousPlaceholder = session == nil ||
            session.avatarIsPlaceholder;
        BOOL sessionWasMissing = session == nil;
        session = [self upsertIdentity:identity
                              nickname:values[@"nickname"] ?: @""
                            avatarData:avatarData
                            realAvatar:avatarData.length > 0];
        if (session == nil) {
            return;
        }
        addedSessionCount += sessionWasMissing;
        avatarChanged = avatarChanged ||
            previousPlaceholder != session.avatarIsPlaceholder ||
            !((previousAvatar == nil && session.avatarData == nil) ||
              [previousAvatar isEqualToData:session.avatarData]);
        NSIndexPath *indexPath = candidate[@"indexPath"];
        session.nativeAnchor = candidate[@"model"];
        session.listController = controller;
        session.listIndexPath = indexPath;
        session.nativeListIdentity = values[@"sessionID"] ?:
            session.nativeListIdentity;
        session.nativeOrder = (NSUInteger)indexPath.row;
        session.nativeOrderKnown = YES;
        int64_t unreadCount = 0;
        BOOL unreadKnown = MFObservedInvokeSignedIntegerGetter(
            candidate[@"model"],
            NSClassFromString(MFObservedDouyinChatModelClass),
            @"unreadCount", "q16@0:8", @"AwemeCore",
            MFObservedDouyinUnreadCountOffset, &unreadCount);
        if (unreadKnown && (!session.unreadStateKnown ||
                            session.opaqueHandle.length == 0)) {
            session.unreadStateKnown = YES;
            session.hasUnread = unreadCount > 0;
        }
        NSArray<NSString *> *sessionAvatarURLs =
            [candidate[@"avatarURLs"] isKindOfClass:NSArray.class] ?
                candidate[@"avatarURLs"] : @[];
        session.douyinExactCellAvatarRequired =
            sessionAvatarURLs.count == 0;
        if (values[@"conversationType"] != nil) {
            session.conversationType = [values[@"conversationType"]
                unsignedLongLongValue];
        }
        uint64_t transferType = 0;
        int64_t modelType = 0;
        int64_t serviceType = 0;
        BOOL transferTypeKnown = MFObservedDouyinTransferTypeFromModel(
            candidate[@"model"], session.conversationType,
            &transferType, &modelType, &serviceType);
        if (transferTypeKnown) {
            session.douyinRouteEligibilityVerified = YES;
            session.douyinTransferTypeKnown = YES;
            session.douyinTransferType = transferType;
            session.douyinModelType = modelType;
            session.douyinServiceType = serviceType;
        }
        [self scheduleAvatarLoadForSession:session
                                URLStrings:sessionAvatarURLs];
    }
    self.lastDouyinInventoryStructure = [structure copy];
    BOOL publishRequested = structureChanged || avatarChanged ||
        addedSessionCount > 0;
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-inventory-commit pageBindings=%lu globalRecords=%lu addedSessions=%lu structuralDigestChanged=%d stableAvatarChanged=%d publishRequested=%d globalInventoryPreserved=1 dynamicCellRecapture=0 identityLogged=0 avatarBytesLogged=0",
          (unsigned long)structure.count,
          (unsigned long)self.sessionsByIdentity.count,
          (unsigned long)addedSessionCount,
          structureChanged,
          avatarChanged,
          publishRequested);
    if (publishRequested) {
        [self publishSessions];
    }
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
    BOOL conversationIcon = [conversationValues[@"avatarURLs"]
        isKindOfClass:NSArray.class] &&
        [conversationValues[@"avatarURLs"] count] > 0;
    MFObservedDouyinAvatarSources avatarSources = {0};
    NSArray<NSString *> *avatarURLs =
        MFObservedDouyinAvatarURLsFromModel(model, &avatarSources);
    if (avatarURLs.count > 0) {
        values[@"avatarURLs"] = avatarURLs;
    }
    values[@"avatarSourceDirect"] = @(avatarSources.direct);
    values[@"avatarSourcePrimary"] = @(avatarSources.primary);
    values[@"avatarSourceSecondary"] = @(avatarSources.secondary);
    values[@"avatarSourceIcon"] = @(avatarSources.icon);
    values[@"avatarSourceCustomizedBlock"] = @(
        avatarSources.customizedBlock);
    values[@"avatarSourceConversationIcon"] = @(conversationIcon);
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

- (id)douyinRouteModelForSession:(MFObservedPlatformSession *)session
                         converted:(BOOL *)convertedOut {
    if (convertedOut != NULL) {
        *convertedOut = NO;
    }
    if (session == nil) {
        return nil;
    }
    Class modelClass = NSClassFromString(MFObservedDouyinChatModelClass);
    Class conversationClass = NSClassFromString(
        MFObservedDouyinConversationClass);
    id routeModel = [session.nativeAnchor isKindOfClass:modelClass] ?
        session.nativeAnchor : nil;
    BOOL conversionInvoked = NO;
    BOOL conversionContract = NO;
    if (routeModel == nil && MFObservedClassMatchesExpectedBase(
            session.nativeAnchor, conversationClass, 3, NULL)) {
        Class utilityClass = NSClassFromString(
            MFObservedDouyinConversationUtilClass);
        Class utilityMetaClass = object_getClass(utilityClass);
        SEL selector = NSSelectorFromString(@"awe_convertToChatModel:");
        IMP implementation = NULL;
        conversionContract = MFObservedMethodContract(
            utilityMetaClass, selector, "@24@0:8@16", @"AwemeCore",
            MFObservedDouyinConvertChatModelOffset, &implementation);
        if (conversionContract) {
            conversionInvoked = YES;
            @try {
                routeModel = ((id (*)(id, SEL, id))(void *)implementation)(
                    utilityClass, selector, session.nativeAnchor);
            } @catch (__unused NSException *exception) {
                routeModel = nil;
            }
        }
    }
    NSDictionary<NSString *, id> *values =
        [routeModel isKindOfClass:modelClass] ?
            [self douyinIdentityValuesFromModel:routeModel] : nil;
    NSString *candidateIdentity = values == nil ? nil :
        [NSString stringWithFormat:@"douyin|%@|%@",
            values[@"conversationID"], values[@"shortID"]];
    BOOL identityMatched = [candidateIdentity
        isEqualToString:session.identity];
    BOOL fromIMSDK = NO;
    BOOL fromIMSDKKnown = MFObservedInvokeBoolGetter(
        routeModel, modelClass, @"isFromIMSDK", @"AwemeCore",
        MFObservedDouyinIsFromIMSDKOffset, &fromIMSDK);
    NSNumber *conversationType = [values[@"conversationType"]
        isKindOfClass:NSNumber.class] ? values[@"conversationType"] : nil;
    BOOL typeMatched = conversationType != nil &&
        (session.conversationType == 0 ||
         session.conversationType == conversationType.unsignedLongLongValue);
    BOOL ready = routeModel != nil && identityMatched &&
        fromIMSDKKnown && fromIMSDK && typeMatched;
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-route-model-converted ready=%d existingModel=%d conversionContract=%d conversionInvoked=%d modelReturned=%d identityMatched=%d fromIMKnown=%d fromIM=%d typeMatched=%d identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
          ready,
          [session.nativeAnchor isKindOfClass:modelClass],
          conversionContract,
          conversionInvoked,
          routeModel != nil,
          identityMatched,
          fromIMSDKKnown,
          fromIMSDK,
          typeMatched);
    if (!ready) {
        return nil;
    }
    session.nativeAnchor = routeModel;
    session.nativeListIdentity = values[@"sessionID"] ?:
        session.nativeListIdentity;
    if (session.conversationType == 0) {
        session.conversationType = conversationType.unsignedLongLongValue;
    }
    if (convertedOut != NULL) {
        *convertedOut = conversionInvoked;
    }
    return routeModel;
}

- (BOOL)commitDouyinFullInventoryFromBaseController:(id)baseController
                           expectedConversationCount:
                               (NSUInteger)expectedConversationCount {
    if (!NSThread.isMainThread || baseController == nil ||
        expectedConversationCount == 0 ||
        expectedConversationCount > MFObservedMaximumSessions) {
        return NO;
    }
    Class baseClass = NSClassFromString(
        MFObservedDouyinBaseDataControllerClass);
    Class modelClass = NSClassFromString(
        MFObservedDouyinChatModelClass);
    id candidateArray = MFObservedInvokeObjectGetter(
        baseController, baseClass, @"chatArray", @"AwemeCore",
        MFObservedDouyinBaseChatArrayOffset);
    NSArray *baseArray = [candidateArray isKindOfClass:NSArray.class] ?
        candidateArray : nil;
    Class transferClass = NSClassFromString(
        MFObservedDouyinHighLevelTransferClass);
    IMP transferImplementation = NULL;
    BOOL transferContract = transferClass != Nil &&
        MFObservedMethodContract(
            object_getClass(transferClass),
            NSSelectorFromString(
                @"transferToMessageVCWithConversationID:conversationType:fromVC:extension:completion:"),
            "v56@0:8@16Q24@32@40@?48", @"AwemeCore",
            MFObservedDouyinHighLevelTransferOffset,
            &transferImplementation);
    if (baseArray.count == 0 ||
        baseArray.count > MFObservedMaximumSessions) {
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-full-inventory-commit ready=0 reason=base-array-unavailable reported=%lu expected=%lu accepted=0 storePublishRequested=0 pageIndependent=1 atomic=1 identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
              (unsigned long)baseArray.count,
              (unsigned long)expectedConversationCount);
        return NO;
    }
    NSUInteger eligibleCount = 0;
    NSUInteger excludedCount = 0;
    NSUInteger eligibilityUnknownCount = 0;
    NSUInteger unresolvedCount = 0;
    NSUInteger duplicateCount = 0;
    NSUInteger invalidConversationTypeCount = 0;
    NSUInteger invalidTransferBindingCount = 0;
    NSUInteger oneToOneTransferCount = 0;
    NSUInteger groupTransferCount = 0;
    NSUInteger modelAvatarCount = 0;
    NSUInteger avatarCandidateCount = 0;
    NSUInteger avatarNoCandidateCount = 0;
    NSMutableSet<NSString *> *currentIdentities = [NSMutableSet set];
    NSMutableArray<NSDictionary<NSString *, id> *> *candidates =
        [NSMutableArray arrayWithCapacity:expectedConversationCount];
    for (NSUInteger index = 0; index < baseArray.count; index += 1) {
        id model = baseArray[index];
        if (![model isKindOfClass:modelClass]) {
            eligibilityUnknownCount += 1;
            continue;
        }
        BOOL fromIMSDK = NO;
        BOOL eligibilityKnown = MFObservedInvokeBoolGetter(
            model, modelClass, @"isFromIMSDK", @"AwemeCore",
            MFObservedDouyinIsFromIMSDKOffset, &fromIMSDK);
        if (!eligibilityKnown) {
            eligibilityUnknownCount += 1;
            continue;
        }
        if (!fromIMSDK) {
            excludedCount += 1;
            continue;
        }
        eligibleCount += 1;
        NSDictionary<NSString *, id> *values =
            [self douyinIdentityValuesFromModel:model];
        NSString *identity = values == nil ? nil :
            [NSString stringWithFormat:@"douyin|%@|%@",
                values[@"conversationID"], values[@"shortID"]];
        if (identity.length == 0) {
            unresolvedCount += 1;
            continue;
        }
        if ([currentIdentities containsObject:identity]) {
            duplicateCount += 1;
            continue;
        }
        NSNumber *conversationType =
            [values[@"conversationType"] isKindOfClass:NSNumber.class] ?
                values[@"conversationType"] : nil;
        if (conversationType == nil ||
            conversationType.unsignedLongLongValue == 0 ||
            conversationType.unsignedLongLongValue > UINT32_MAX) {
            invalidConversationTypeCount += 1;
            continue;
        }
        uint64_t transferType = 0;
        int64_t modelType = 0;
        int64_t serviceType = 0;
        BOOL transferTypeKnown = MFObservedDouyinTransferTypeFromModel(
            model, conversationType.unsignedLongLongValue,
            &transferType, &modelType, &serviceType);
        if (!transferTypeKnown) {
            invalidTransferBindingCount += 1;
            continue;
        }
        oneToOneTransferCount += transferType == 0;
        groupTransferCount += transferType == 1;
        [currentIdentities addObject:identity];
        NSArray<NSString *> *avatarURLs =
            [values[@"avatarURLs"] isKindOfClass:NSArray.class] ?
                values[@"avatarURLs"] : @[];
        avatarCandidateCount += avatarURLs.count > 0;
        avatarNoCandidateCount += avatarURLs.count == 0;
        UIImage *modelAvatarImage =
            MFObservedDouyinAvatarImageFromModel(model);
        NSData *avatarData = MFObservedNormalizedAvatarData(
            modelAvatarImage);
        modelAvatarCount += avatarData.length > 0;
        [candidates addObject:@{
            @"identity": identity,
            @"values": values,
            @"model": model,
            @"nativeOrder": @(index),
            @"transferType": @(transferType),
            @"modelType": @(modelType),
            @"serviceType": @(serviceType),
            @"avatarData": avatarData ?: NSNull.null,
            @"avatarURLs": avatarURLs
        }];
    }
    BOOL complete = transferContract &&
        eligibleCount == expectedConversationCount &&
        candidates.count == expectedConversationCount &&
        currentIdentities.count == expectedConversationCount &&
        eligibilityUnknownCount == 0 && unresolvedCount == 0 &&
        duplicateCount == 0 && invalidConversationTypeCount == 0 &&
        invalidTransferBindingCount == 0;
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-full-inventory-commit ready=%d reported=%lu expected=%lu eligible=%lu excluded=%lu eligibilityUnknown=%lu accepted=%lu unresolved=%lu duplicates=%lu invalidConversationType=%lu invalidTransferBinding=%lu oneToOneTransfer=%lu groupTransfer=%lu transferMapping=tim-1-2_to_native-0-1 transferContract=%d modelAvatarCount=%lu avatarCandidateCount=%lu avatarNoCandidate=%lu nativeOrderSource=base-array stableIdentity=sessionId-conversation pageIndependent=1 atomic=1 storePublishRequested=%d identityLogged=0 nicknameLogged=0 URLLogged=0 avatarBytesLogged=0",
          complete,
          (unsigned long)baseArray.count,
          (unsigned long)expectedConversationCount,
          (unsigned long)eligibleCount,
          (unsigned long)excludedCount,
          (unsigned long)eligibilityUnknownCount,
          (unsigned long)candidates.count,
          (unsigned long)unresolvedCount,
          (unsigned long)duplicateCount,
          (unsigned long)invalidConversationTypeCount,
          (unsigned long)invalidTransferBindingCount,
          (unsigned long)oneToOneTransferCount,
          (unsigned long)groupTransferCount,
          transferContract,
          (unsigned long)modelAvatarCount,
          (unsigned long)avatarCandidateCount,
          (unsigned long)avatarNoCandidateCount,
          complete);
    if (!complete) {
        return NO;
    }
    NSMutableArray<NSDictionary<NSString *, id> *> *structure =
        [NSMutableArray arrayWithCapacity:candidates.count];
    for (NSDictionary<NSString *, id> *candidate in candidates) {
        NSDictionary<NSString *, id> *values = candidate[@"values"];
        [structure addObject:@{
            @"identity": candidate[@"identity"],
            @"nickname": values[@"nickname"] ?: @"",
            @"nativeOrder": candidate[@"nativeOrder"],
            @"conversationType": values[@"conversationType"]
        }];
    }
    for (NSDictionary<NSString *, id> *candidate in candidates) {
        NSString *identity = candidate[@"identity"];
        NSDictionary<NSString *, id> *values = candidate[@"values"];
        NSData *avatarData =
            [candidate[@"avatarData"] isKindOfClass:NSData.class] ?
                candidate[@"avatarData"] : nil;
        MFObservedPlatformSession *session = [self
            upsertIdentity:identity
            nickname:values[@"nickname"] ?: @""
            avatarData:avatarData
            realAvatar:avatarData.length > 0];
        if (session == nil) {
            return NO;
        }
        session.nativeAnchor = candidate[@"model"];
        session.nativeListIdentity = values[@"sessionID"];
        session.nativeOrder = [candidate[@"nativeOrder"]
            unsignedIntegerValue];
        session.nativeOrderKnown = YES;
        session.conversationType = [values[@"conversationType"]
            unsignedLongLongValue];
        session.douyinRouteEligibilityVerified = YES;
        session.douyinTransferTypeKnown = YES;
        session.douyinTransferType = [candidate[@"transferType"]
            unsignedLongLongValue];
        session.douyinModelType = [candidate[@"modelType"]
            longLongValue];
        session.douyinServiceType = [candidate[@"serviceType"]
            longLongValue];
        int64_t unreadCount = 0;
        BOOL unreadKnown = MFObservedInvokeSignedIntegerGetter(
            candidate[@"model"],
            NSClassFromString(MFObservedDouyinChatModelClass),
            @"unreadCount", "q16@0:8", @"AwemeCore",
            MFObservedDouyinUnreadCountOffset, &unreadCount);
        if (unreadKnown && (!session.unreadStateKnown ||
                            session.opaqueHandle.length == 0)) {
            session.unreadStateKnown = YES;
            session.hasUnread = unreadCount > 0;
        }
        NSArray<NSString *> *avatarURLs =
            [candidate[@"avatarURLs"] isKindOfClass:NSArray.class] ?
                candidate[@"avatarURLs"] : @[];
        session.douyinExactCellAvatarRequired = avatarURLs.count == 0;
        [self scheduleAvatarLoadForSession:session
                                URLStrings:avatarURLs];
    }
    for (NSString *identity in self.sessionsByIdentity.allKeys.copy) {
        if (![currentIdentities containsObject:identity]) {
            [self.sessionsByIdentity removeObjectForKey:identity];
        }
    }
    self.lastDouyinInventoryStructure = [structure copy];
    [self publishSessions];
    return YES;
}

- (BOOL)startDouyinFullInventoryLoadIfPossible {
    if (!NSThread.isMainThread) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf refreshDouyinGlobalInventory];
        });
        return NO;
    }
    if (self.douyinFullInventoryLoadStarted ||
        self.douyinFullInventoryLoadFinished ||
        ![self.platformIdentifier isEqualToString:@"douyin"]) {
        return self.douyinFullInventoryLoadStarted ||
            self.douyinFullInventoryLoadFinished;
    }
    Class baseClass = NSClassFromString(
        MFObservedDouyinBaseDataControllerClass);
    Class baseMetaClass = object_getClass(baseClass);
    IMP sharedImplementation = NULL;
    BOOL sharedContract = MFObservedMethodContract(
        baseMetaClass, NSSelectorFromString(@"sharedInstance"),
        "@16@0:8", @"AwemeCore",
        MFObservedDouyinBaseDataControllerSharedOffset,
        &sharedImplementation);
    BOOL sharedInvoked = NO;
    BOOL sharedThrew = NO;
    id baseController = nil;
    if (sharedContract && sharedImplementation != NULL) {
        sharedInvoked = YES;
        @try {
            baseController = ((id (*)(id, SEL))(void *)
                sharedImplementation)(
                    baseClass, NSSelectorFromString(@"sharedInstance"));
        } @catch (__unused NSException *exception) {
            sharedThrew = YES;
        }
    }
    IMP baseLoadImplementation = NULL;
    BOOL baseLoadContract = MFObservedMethodContract(
        baseClass,
        NSSelectorFromString(@"loadRemainingChatListWithCompletion:"),
        "v24@0:8@?16", @"AwemeCore",
        MFObservedDouyinBaseLoadRemainingOffset,
        &baseLoadImplementation);
    IMP unusedImplementation = NULL;
    BOOL createChildrenContract = MFObservedMethodContract(
        baseClass,
        NSSelectorFromString(@"createChildDataControllersIfNeeded"),
        "v16@0:8", @"AwemeCore",
        MFObservedDouyinBaseCreateChildrenOffset,
        &unusedImplementation);
    BOOL setupContract = MFObservedMethodContract(
        baseClass, NSSelectorFromString(@"setupIMDataWithContext:"),
        "v24@0:8@16", @"AwemeCore",
        MFObservedDouyinBaseSetupIMDataOffset, &unusedImplementation);
    id refactorController = MFObservedInvokeObjectGetter(
        baseController, baseClass, @"chatDataController", @"AwemeCore",
        MFObservedDouyinBaseChatDataControllerOffset);
    Class refactorClass = NSClassFromString(
        MFObservedDouyinRefactorDataControllerClass);
    BOOL refactorExact = refactorController != nil &&
        object_getClass(refactorController) == refactorClass;
    id refactorManager = MFObservedInvokeObjectGetter(
        refactorController, refactorClass, @"chatDataManager", @"AwemeCore",
        MFObservedDouyinRefactorChatDataManagerOffset);
    id refactorConfig = MFObservedInvokeObjectGetter(
        refactorController, refactorClass, @"config", @"AwemeCore",
        MFObservedDouyinRefactorConfigOffset);
    BOOL refactorLoadContract = refactorExact && MFObservedMethodContract(
        refactorClass,
        NSSelectorFromString(@"loadRemainingChatListWithCompletion:"),
        "v24@0:8@?16", @"AwemeCore",
        MFObservedDouyinRefactorLoadOffset, &unusedImplementation);
    NSDictionary<NSString *, NSNumber *> *(^readState)(id, id) =
        ^NSDictionary<NSString *, NSNumber *> *(id base, id refactor) {
        id baseArray = MFObservedInvokeObjectGetter(
            base, baseClass, @"chatArray", @"AwemeCore",
            MFObservedDouyinBaseChatArrayOffset);
        id baseDictionary = MFObservedInvokeObjectGetter(
            base, baseClass, @"chatDict", @"AwemeCore",
            MFObservedDouyinBaseChatDictionaryOffset);
        BOOL baseArrayKnown = [baseArray isKindOfClass:NSArray.class] &&
            [(NSArray *)baseArray count] <= MFObservedMaximumSessions;
        BOOL baseDictionaryKnown =
            [baseDictionary isKindOfClass:NSDictionary.class] &&
            [(NSDictionary *)baseDictionary count] <=
                MFObservedMaximumSessions;
        BOOL baseHasMore = NO;
        BOOL baseHasMoreKnown = MFObservedInvokeBoolGetter(
            base, baseClass, @"hasMoreChat", @"AwemeCore",
            MFObservedDouyinBaseHasMoreChatOffset, &baseHasMore);
        BOOL firstPageFinished = NO;
        BOOL firstPageKnown = MFObservedInvokeBoolGetter(
            base, baseClass, @"isFinishedLoadFirstPageData", @"AwemeCore",
            MFObservedDouyinBaseFinishedFirstPageOffset,
            &firstPageFinished);
        int64_t refactorCount = 0;
        BOOL refactorCountKnown = MFObservedInvokeSignedIntegerGetter(
            refactor, refactorClass, @"chatCount", "q16@0:8",
            @"AwemeCore", MFObservedDouyinRefactorChatCountOffset,
            &refactorCount);
        BOOL refactorHasMore = NO;
        BOOL refactorHasMoreKnown = MFObservedInvokeBoolGetter(
            refactor, refactorClass, @"hasMore", @"AwemeCore",
            MFObservedDouyinRefactorHasMoreOffset, &refactorHasMore);
        BOOL refactorHasMoreRemote = NO;
        BOOL refactorHasMoreRemoteKnown = MFObservedInvokeBoolGetter(
            refactor, refactorClass, @"hasMoreRemoteChat", @"AwemeCore",
            MFObservedDouyinRefactorHasMoreRemoteOffset,
            &refactorHasMoreRemote);
        Class coreFactoryClass = NSClassFromString(
            MFObservedDouyinCoreFactoryClass);
        id coreFactory = MFObservedInvokeClassObjectGetter(
            coreFactoryClass, @"sharedInstance", @"AwemeCore",
            MFObservedDouyinCoreFactorySharedOffset);
        id globalManager = MFObservedInvokeObjectGetter(
            coreFactory, coreFactoryClass, @"chatDataManager", @"AwemeCore",
            MFObservedDouyinGlobalChatManagerOffset);
        id globalDictionary = MFObservedInvokeObjectGetter(
            globalManager,
            NSClassFromString(MFObservedDouyinGlobalChatManagerClass),
            @"chatDict", @"AwemeCore",
            MFObservedDouyinGlobalChatDictionaryOffset);
        BOOL globalCountKnown =
            [globalDictionary isKindOfClass:NSDictionary.class] &&
            [(NSDictionary *)globalDictionary count] <=
                MFObservedMaximumSessions;
        return @{
            @"baseArrayKnown": @(baseArrayKnown),
            @"baseArrayCount": @(baseArrayKnown ?
                [(NSArray *)baseArray count] : 0),
            @"baseDictionaryKnown": @(baseDictionaryKnown),
            @"baseDictionaryCount": @(baseDictionaryKnown ?
                [(NSDictionary *)baseDictionary count] : 0),
            @"baseHasMoreKnown": @(baseHasMoreKnown),
            @"baseHasMore": @(baseHasMore),
            @"firstPageKnown": @(firstPageKnown),
            @"firstPageFinished": @(firstPageFinished),
            @"refactorCountKnown": @(refactorCountKnown),
            @"refactorCount": @(refactorCount),
            @"refactorHasMoreKnown": @(refactorHasMoreKnown),
            @"refactorHasMore": @(refactorHasMore),
            @"refactorHasMoreRemoteKnown": @(refactorHasMoreRemoteKnown),
            @"refactorHasMoreRemote": @(refactorHasMoreRemote),
            @"globalCountKnown": @(globalCountKnown),
            @"globalCount": @(globalCountKnown ?
                [(NSDictionary *)globalDictionary count] : 0)
        };
    };
    NSDictionary<NSString *, NSNumber *> *initialState =
        readState(baseController, refactorController);
    BOOL contractsReady = sharedContract && sharedInvoked && !sharedThrew &&
        [baseController isKindOfClass:baseClass] && baseLoadContract &&
        createChildrenContract && setupContract && refactorExact &&
        refactorManager != nil && refactorConfig != nil &&
        refactorLoadContract && [initialState[@"baseArrayKnown"] boolValue] &&
        [initialState[@"baseDictionaryKnown"] boolValue] &&
        [initialState[@"baseHasMoreKnown"] boolValue] &&
        [initialState[@"firstPageKnown"] boolValue] &&
        [initialState[@"firstPageFinished"] boolValue] &&
        [initialState[@"refactorCountKnown"] boolValue] &&
        [initialState[@"refactorHasMoreKnown"] boolValue] &&
        [initialState[@"refactorHasMoreRemoteKnown"] boolValue] &&
        [initialState[@"globalCountKnown"] boolValue];
    BOOL readyToPage = contractsReady &&
        [initialState[@"baseHasMore"] boolValue] &&
        [initialState[@"refactorHasMore"] boolValue];
    BOOL alreadyComplete = contractsReady &&
        ![initialState[@"baseHasMore"] boolValue] &&
        ![initialState[@"refactorHasMore"] boolValue] &&
        [initialState[@"globalCount"] unsignedLongValue] > 0 &&
        [initialState[@"globalCount"] unsignedLongValue] ==
            (NSUInteger)[initialState[@"refactorCount"] longLongValue];
    BOOL ready = readyToPage || alreadyComplete;
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-full-inventory-load stage=preflight ready=%d contractsReady=%d readyToPage=%d alreadyComplete=%d sharedContract=%d sharedInvoked=%d sharedThrew=%d sharedReturned=%d baseLoadContract=%d createChildrenContract=%d setupContract=%d refactorExact=%d refactorManagerPresent=%d refactorConfigPresent=%d refactorLoadContract=%d initialBaseArrayKnown=%d initialBaseArrayCount=%lu initialBaseDictionaryKnown=%d initialBaseDictionaryCount=%lu initialGlobalCountKnown=%d initialGlobalCount=%lu initialRefactorCountKnown=%d initialRefactorCount=%lld initialBaseHasMoreKnown=%d initialBaseHasMore=%d initialFirstPageKnown=%d initialFirstPageFinished=%d initialRefactorHasMoreKnown=%d initialRefactorHasMore=%d initialRefactorHasMoreRemoteKnown=%d initialRefactorHasMoreRemote=%d maximumPages=%lu pageTimeoutMilliseconds=%ld totalTimeoutMilliseconds=%ld oneInFlight=1 boundedPageLoop=1 zeroProgressStopReason=no-progress baseLoadInvoked=0 createChildrenInvoked=0 setupInvoked=0 identityRead=0 storePublishDeferred=1 navigationInvoked=0 periodicTimer=0 identityLogged=0 nicknameLogged=0 contentCaptured=0",
          ready, contractsReady, readyToPage, alreadyComplete,
          sharedContract, sharedInvoked, sharedThrew,
          baseController != nil, baseLoadContract, createChildrenContract,
          setupContract, refactorExact, refactorManager != nil,
          refactorConfig != nil, refactorLoadContract,
          [initialState[@"baseArrayKnown"] boolValue],
          (unsigned long)[initialState[@"baseArrayCount"] unsignedLongValue],
          [initialState[@"baseDictionaryKnown"] boolValue],
          (unsigned long)[initialState[@"baseDictionaryCount"]
            unsignedLongValue],
          [initialState[@"globalCountKnown"] boolValue],
          (unsigned long)[initialState[@"globalCount"] unsignedLongValue],
          [initialState[@"refactorCountKnown"] boolValue],
          [initialState[@"refactorCount"] longLongValue],
          [initialState[@"baseHasMoreKnown"] boolValue],
          [initialState[@"baseHasMore"] boolValue],
          [initialState[@"firstPageKnown"] boolValue],
          [initialState[@"firstPageFinished"] boolValue],
          [initialState[@"refactorHasMoreKnown"] boolValue],
          [initialState[@"refactorHasMore"] boolValue],
          [initialState[@"refactorHasMoreRemoteKnown"] boolValue],
          [initialState[@"refactorHasMoreRemote"] boolValue],
          (unsigned long)MFObservedDouyinFullInventoryMaximumPages,
          (long)llround(
            MFObservedDouyinFullInventoryPageTimeout * 1000.0),
          (long)llround(
            MFObservedDouyinFullInventoryTotalTimeout * 1000.0));
    if (!ready) {
        return NO;
    }
    if (alreadyComplete) {
        self.douyinFullInventoryLoadFinished = YES;
        self.douyinFullInventoryLoadSucceeded = YES;
        BOOL inventoryCommitted = [self
            commitDouyinFullInventoryFromBaseController:baseController
            expectedConversationCount:
                [initialState[@"globalCount"] unsignedLongValue]];
        self.douyinGlobalBootstrapComplete = inventoryCommitted;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-full-inventory-load stage=terminal ready=1 stopReason=already-complete completionHasMoreKnown=1 completionHasMore=0 pagesInvoked=0 pagesCompleted=0 progressPages=0 finalBaseArrayCount=%lu finalGlobalCount=%lu finalRefactorCount=%lld finalCountsAligned=1 finalExhausted=1 loadSucceeded=1 inventoryCommitted=%d storePublishRequested=%d pageIndependent=1 oneInFlight=1 boundedPageLoop=1 navigationInvoked=0 periodicTimer=0 identityLogged=0 nicknameLogged=0 contentCaptured=0",
              (unsigned long)[initialState[@"baseArrayCount"]
                unsignedLongValue],
              (unsigned long)[initialState[@"globalCount"]
                unsignedLongValue],
              [initialState[@"refactorCount"] longLongValue],
              inventoryCommitted,
              inventoryCommitted);
        return YES;
    }
    self.douyinFullInventoryLoadStarted = YES;
    uint64_t sequence = ++self.douyinFullInventoryLoadSequence;
    __weak typeof(self) weakSelf = self;
    __weak id weakBaseController = baseController;
    __weak id weakRefactorController = refactorController;
    NSDate *loadStartedAt = [NSDate date];
    __block NSUInteger pagesInvoked = 0;
    __block NSUInteger pagesCompleted = 0;
    __block NSUInteger progressPages = 0;
    __block uint64_t activePageToken = 0;
    __block void (^runPage)(void) = nil;
    __block __weak void (^weakRunPage)(void) = nil;
    __block void (^finish)(NSString *, BOOL, BOOL) = nil;
    finish = ^(NSString *stopReason, BOOL completionHasMoreKnown,
               BOOL completionHasMore) {
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) strongSelf = weakSelf;
            if (strongSelf == nil ||
                !strongSelf.douyinFullInventoryLoadStarted ||
                strongSelf.douyinFullInventoryLoadSequence !=
                    sequence) {
                return;
            }
            NSDictionary<NSString *, NSNumber *> *finalState =
                readState(weakBaseController, weakRefactorController);
            NSTimeInterval elapsed = [[NSDate date]
                timeIntervalSinceDate:loadStartedAt];
            BOOL finalCountsAligned =
                [finalState[@"globalCountKnown"] boolValue] &&
                [finalState[@"refactorCountKnown"] boolValue] &&
                [finalState[@"globalCount"] unsignedLongValue] > 0 &&
                [finalState[@"globalCount"] unsignedLongValue] ==
                    (NSUInteger)[finalState[@"refactorCount"]
                        longLongValue];
            BOOL finalExhausted =
                [finalState[@"baseHasMoreKnown"] boolValue] &&
                ![finalState[@"baseHasMore"] boolValue] &&
                [finalState[@"refactorHasMoreKnown"] boolValue] &&
                ![finalState[@"refactorHasMore"] boolValue];
            BOOL loadSucceeded = finalCountsAligned && finalExhausted;
            strongSelf.douyinFullInventoryLoadStarted = NO;
            strongSelf.douyinFullInventoryLoadFinished = YES;
            strongSelf.douyinFullInventoryLoadSucceeded = loadSucceeded;
            BOOL inventoryCommitted = loadSucceeded && [strongSelf
                commitDouyinFullInventoryFromBaseController:
                    weakBaseController
                expectedConversationCount:
                    [finalState[@"globalCount"] unsignedLongValue]];
            strongSelf.douyinGlobalBootstrapComplete = inventoryCommitted;
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-full-inventory-load stage=terminal ready=1 stopReason=%@ completionHasMoreKnown=%d completionHasMore=%d pagesInvoked=%lu pagesCompleted=%lu progressPages=%lu maximumPages=%lu elapsedMilliseconds=%ld baseReceiverAlive=%d refactorReceiverAlive=%d finalBaseArrayKnown=%d finalBaseArrayCount=%lu baseArrayGrewFromInitial=%d finalBaseDictionaryKnown=%d finalBaseDictionaryCount=%lu baseDictionaryGrewFromInitial=%d finalGlobalCountKnown=%d finalGlobalCount=%lu globalCountGrewFromInitial=%d finalRefactorCountKnown=%d finalRefactorCount=%lld refactorCountGrewFromInitial=%d finalBaseHasMoreKnown=%d finalBaseHasMore=%d finalFirstPageKnown=%d finalFirstPageFinished=%d finalRefactorHasMoreKnown=%d finalRefactorHasMore=%d finalRefactorHasMoreRemoteKnown=%d finalRefactorHasMoreRemote=%d finalCountsAligned=%d finalExhausted=%d loadSucceeded=%d inventoryCommitted=%d storePublishRequested=%d pageIndependent=1 oneInFlight=1 boundedPageLoop=1 createChildrenInvoked=0 setupInvoked=0 navigationInvoked=0 periodicTimer=0 identityLogged=0 nicknameLogged=0 contentCaptured=0",
                  stopReason, completionHasMoreKnown, completionHasMore,
                  (unsigned long)pagesInvoked,
                  (unsigned long)pagesCompleted,
                  (unsigned long)progressPages,
                  (unsigned long)
                    MFObservedDouyinFullInventoryMaximumPages,
                  (long)llround(elapsed * 1000.0),
                  weakBaseController != nil,
                  weakRefactorController != nil,
                  [finalState[@"baseArrayKnown"] boolValue],
                  (unsigned long)[finalState[@"baseArrayCount"]
                    unsignedLongValue],
                  [finalState[@"baseArrayCount"] unsignedLongValue] >
                    [initialState[@"baseArrayCount"] unsignedLongValue],
                  [finalState[@"baseDictionaryKnown"] boolValue],
                  (unsigned long)[finalState[@"baseDictionaryCount"]
                    unsignedLongValue],
                  [finalState[@"baseDictionaryCount"] unsignedLongValue] >
                    [initialState[@"baseDictionaryCount"]
                        unsignedLongValue],
                  [finalState[@"globalCountKnown"] boolValue],
                  (unsigned long)[finalState[@"globalCount"]
                    unsignedLongValue],
                  [finalState[@"globalCount"] unsignedLongValue] >
                    [initialState[@"globalCount"] unsignedLongValue],
                  [finalState[@"refactorCountKnown"] boolValue],
                  [finalState[@"refactorCount"] longLongValue],
                  [finalState[@"refactorCount"] longLongValue] >
                    [initialState[@"refactorCount"] longLongValue],
                  [finalState[@"baseHasMoreKnown"] boolValue],
                  [finalState[@"baseHasMore"] boolValue],
                  [finalState[@"firstPageKnown"] boolValue],
                  [finalState[@"firstPageFinished"] boolValue],
                  [finalState[@"refactorHasMoreKnown"] boolValue],
                  [finalState[@"refactorHasMore"] boolValue],
                  [finalState[@"refactorHasMoreRemoteKnown"] boolValue],
                  [finalState[@"refactorHasMoreRemote"] boolValue],
                  finalCountsAligned,
                  finalExhausted,
                  loadSucceeded,
                  inventoryCommitted,
                  inventoryCommitted);
            runPage = nil;
            weakRunPage = nil;
            finish = nil;
        });
    };
    runPage = ^{
        typeof(self) strongSelf = weakSelf;
        id strongBaseController = weakBaseController;
        id strongRefactorController = weakRefactorController;
        if (strongSelf == nil ||
            !strongSelf.douyinFullInventoryLoadStarted ||
            strongSelf.douyinFullInventoryLoadSequence != sequence) {
            return;
        }
        if (strongBaseController == nil ||
            strongRefactorController == nil) {
            finish(@"receiver-lost", NO, NO);
            return;
        }
        if (pagesInvoked >=
                MFObservedDouyinFullInventoryMaximumPages) {
            finish(@"maximum-pages", NO, NO);
            return;
        }
        NSDictionary<NSString *, NSNumber *> *beforeState =
            readState(strongBaseController, strongRefactorController);
        if (![beforeState[@"baseHasMoreKnown"] boolValue]) {
            finish(@"base-has-more-unknown", NO, NO);
            return;
        }
        if (![beforeState[@"baseHasMore"] boolValue]) {
            finish(@"base-has-more-false", YES, NO);
            return;
        }
        NSUInteger pageNumber = pagesInvoked + 1;
        pagesInvoked = pageNumber;
        uint64_t pageToken = ++activePageToken;
        NSDate *pageStartedAt = [NSDate date];
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-full-inventory-load stage=page-start page=%lu initialBaseArrayCount=%lu initialBaseDictionaryCount=%lu initialGlobalCount=%lu initialRefactorCount=%lld oneInFlight=1 boundedPageLoop=1 identityLogged=0 contentCaptured=0",
              (unsigned long)pageNumber,
              (unsigned long)[beforeState[@"baseArrayCount"]
                unsignedLongValue],
              (unsigned long)[beforeState[@"baseDictionaryCount"]
                unsignedLongValue],
              (unsigned long)[beforeState[@"globalCount"]
                unsignedLongValue],
              [beforeState[@"refactorCount"] longLongValue]);
        void (^completion)(BOOL) = ^(BOOL hasMore) {
            dispatch_async(dispatch_get_main_queue(), ^{
                typeof(self) completionSelf = weakSelf;
                if (completionSelf == nil ||
                    !completionSelf
                        .douyinFullInventoryLoadStarted ||
                    completionSelf.douyinFullInventoryLoadSequence !=
                        sequence ||
                    activePageToken != pageToken) {
                    return;
                }
                activePageToken += 1;
                NSDictionary<NSString *, NSNumber *> *afterState =
                    readState(weakBaseController, weakRefactorController);
                BOOL baseArrayGrew =
                    [afterState[@"baseArrayKnown"] boolValue] &&
                    [beforeState[@"baseArrayKnown"] boolValue] &&
                    [afterState[@"baseArrayCount"] unsignedLongValue] >
                        [beforeState[@"baseArrayCount"] unsignedLongValue];
                BOOL baseDictionaryGrew =
                    [afterState[@"baseDictionaryKnown"] boolValue] &&
                    [beforeState[@"baseDictionaryKnown"] boolValue] &&
                    [afterState[@"baseDictionaryCount"] unsignedLongValue] >
                        [beforeState[@"baseDictionaryCount"]
                            unsignedLongValue];
                BOOL globalCountGrew =
                    [afterState[@"globalCountKnown"] boolValue] &&
                    [beforeState[@"globalCountKnown"] boolValue] &&
                    [afterState[@"globalCount"] unsignedLongValue] >
                        [beforeState[@"globalCount"] unsignedLongValue];
                BOOL refactorCountGrew =
                    [afterState[@"refactorCountKnown"] boolValue] &&
                    [beforeState[@"refactorCountKnown"] boolValue] &&
                    [afterState[@"refactorCount"] longLongValue] >
                        [beforeState[@"refactorCount"] longLongValue];
                BOOL progressed = baseArrayGrew || baseDictionaryGrew ||
                    globalCountGrew || refactorCountGrew;
                pagesCompleted += 1;
                progressPages += progressed;
                NSTimeInterval pageElapsed = [[NSDate date]
                    timeIntervalSinceDate:pageStartedAt];
                NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-full-inventory-load stage=page-completed page=%lu completionHasMore=%d progressed=%d baseArrayGrew=%d baseDictionaryGrew=%d globalCountGrew=%d refactorCountGrew=%d finalBaseArrayCount=%lu finalBaseDictionaryCount=%lu finalGlobalCount=%lu finalRefactorCount=%lld finalBaseHasMoreKnown=%d finalBaseHasMore=%d finalRefactorHasMoreKnown=%d finalRefactorHasMore=%d finalRefactorHasMoreRemoteKnown=%d finalRefactorHasMoreRemote=%d elapsedMilliseconds=%ld oneInFlight=1 boundedPageLoop=1 identityLogged=0 contentCaptured=0",
                      (unsigned long)pageNumber, hasMore, progressed,
                      baseArrayGrew, baseDictionaryGrew,
                      globalCountGrew, refactorCountGrew,
                      (unsigned long)[afterState[@"baseArrayCount"]
                        unsignedLongValue],
                      (unsigned long)[afterState[@"baseDictionaryCount"]
                        unsignedLongValue],
                      (unsigned long)[afterState[@"globalCount"]
                        unsignedLongValue],
                      [afterState[@"refactorCount"] longLongValue],
                      [afterState[@"baseHasMoreKnown"] boolValue],
                      [afterState[@"baseHasMore"] boolValue],
                      [afterState[@"refactorHasMoreKnown"] boolValue],
                      [afterState[@"refactorHasMore"] boolValue],
                      [afterState[@"refactorHasMoreRemoteKnown"] boolValue],
                      [afterState[@"refactorHasMoreRemote"] boolValue],
                      (long)llround(pageElapsed * 1000.0));
                if (!hasMore) {
                    finish(@"completion-has-more-false", YES, NO);
                    return;
                }
                if ([afterState[@"baseHasMoreKnown"] boolValue] &&
                    ![afterState[@"baseHasMore"] boolValue]) {
                    finish(@"base-has-more-false", YES, hasMore);
                    return;
                }
                if (!progressed) {
                    finish(@"no-progress", YES, hasMore);
                    return;
                }
                if (pagesInvoked >=
                        MFObservedDouyinFullInventoryMaximumPages) {
                    finish(@"maximum-pages", YES, hasMore);
                    return;
                }
                dispatch_async(dispatch_get_main_queue(), ^{
                    void (^nextPage)(void) = weakRunPage;
                    if (nextPage != nil) {
                        nextPage();
                    }
                });
            });
        };
        @try {
            ((void (*)(id, SEL, id))(void *)baseLoadImplementation)(
                strongBaseController,
                NSSelectorFromString(
                    @"loadRemainingChatListWithCompletion:"),
                completion);
        } @catch (__unused NSException *exception) {
            activePageToken += 1;
            finish(@"exception", NO, NO);
            return;
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
            (int64_t)(MFObservedDouyinFullInventoryPageTimeout *
                NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            typeof(self) timeoutSelf = weakSelf;
            if (timeoutSelf == nil ||
                !timeoutSelf.douyinFullInventoryLoadStarted ||
                timeoutSelf.douyinFullInventoryLoadSequence !=
                    sequence ||
                activePageToken != pageToken) {
                return;
            }
            activePageToken += 1;
            finish(@"page-timeout", NO, NO);
        });
    };
    weakRunPage = runPage;
    runPage();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MFObservedDouyinFullInventoryTotalTimeout *
            NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil ||
            !strongSelf.douyinFullInventoryLoadStarted ||
            strongSelf.douyinFullInventoryLoadSequence != sequence) {
            return;
        }
        activePageToken += 1;
        finish(@"total-timeout", NO, NO);
    });
    return YES;
}

- (void)scheduleDouyinVisibleSelectionReconcile {
    uint64_t sequence = ++self.douyinVisibleSelectionSequence;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil ||
            strongSelf.douyinVisibleSelectionSequence != sequence ||
            ![strongSelf.platformIdentifier isEqualToString:@"douyin"]) {
            return;
        }
        UIViewController *visible = MFObservedCurrentVisibleController();
        NSMutableArray<UIViewController *> *queue = [NSMutableArray array];
        if (visible != nil) {
            [queue addObject:visible];
        }
        NSHashTable<UIViewController *> *visited = [NSHashTable
            hashTableWithOptions:NSHashTableObjectPointerPersonality];
        NSString *visibleIdentity = nil;
        NSUInteger visibleIdentityCount = 0;
        for (NSUInteger index = 0;
             index < queue.count && index < 64; index += 1) {
            UIViewController *controller = queue[index];
            if ([visited containsObject:controller]) {
                continue;
            }
            [visited addObject:controller];
            UIView *view = controller.viewIfLoaded;
            BOOL surfaceVisible = view.window != nil && !view.hidden &&
                view.alpha > 0.01;
            NSString *identity = surfaceVisible ?
                MFObservedDouyinIdentityFromController(controller) : nil;
            if (identity.length > 0) {
                visibleIdentityCount += 1;
                if (visibleIdentity == nil) {
                    visibleIdentity = identity;
                } else if (![visibleIdentity isEqualToString:identity]) {
                    visibleIdentity = nil;
                }
            }
            if (controller.presentedViewController != nil &&
                queue.count < 64) {
                [queue addObject:controller.presentedViewController];
            }
            if ([controller isKindOfClass:UINavigationController.class]) {
                UIViewController *next =
                    ((UINavigationController *)controller)
                        .visibleViewController;
                if (next != nil && queue.count < 64) {
                    [queue addObject:next];
                }
                continue;
            }
            if ([controller isKindOfClass:UITabBarController.class]) {
                UIViewController *next =
                    ((UITabBarController *)controller)
                        .selectedViewController;
                if (next != nil && queue.count < 64) {
                    [queue addObject:next];
                }
                continue;
            }
            for (UIViewController *child in
                    controller.childViewControllers) {
                UIView *childView = child.viewIfLoaded;
                if (queue.count >= 64 || childView.window == nil ||
                    childView.hidden || childView.alpha <= 0.01) {
                    continue;
                }
                [queue addObject:child];
            }
        }
        BOOL ambiguous = visibleIdentityCount > 1 &&
            visibleIdentity == nil;
        if (ambiguous) {
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-visible-selection-reconciled visibleIdentityCount=%lu ambiguous=1 selectedChanged=0 selectedPresent=%d pageIndependent=1 identityLogged=0",
                  (unsigned long)visibleIdentityCount,
                  strongSelf.selectedIdentity.length > 0);
            return;
        }
        BOOL selectedChanged = !((strongSelf.selectedIdentity == nil &&
                                  visibleIdentity == nil) ||
            [strongSelf.selectedIdentity isEqualToString:visibleIdentity]);
        if (selectedChanged) {
            strongSelf.selectedIdentity = visibleIdentity;
            [strongSelf publishSessions];
        }
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-visible-selection-reconciled visibleIdentityCount=%lu ambiguous=0 selectedChanged=%d selectedPresent=%d pageIndependent=1 identityLogged=0",
              (unsigned long)visibleIdentityCount,
              selectedChanged,
              visibleIdentity.length > 0);
    });
}

- (void)observeDouyinListDidUpdate:(id)controller {
    if (!NSThread.isMainThread) {
        __weak typeof(self) weakSelf = self;
        __weak id weakController = controller;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf observeDouyinListDidUpdate:weakController];
        });
        return;
    }
    if (![self.platformIdentifier isEqualToString:@"douyin"] ||
        ![controller isKindOfClass:
            NSClassFromString(MFObservedDouyinListController)]) {
        return;
    }
    self.latestDouyinListController = controller;
    self.douyinListRefreshEventCount += 1;
    if (self.douyinListRefreshScheduled) {
        return;
    }
    self.douyinListRefreshScheduled = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MFObservedDouyinListRefreshDebounce * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil) {
            return;
        }
        UIViewController *listController =
            strongSelf.latestDouyinListController;
        NSUInteger eventCount = strongSelf.douyinListRefreshEventCount;
        strongSelf.douyinListRefreshEventCount = 0;
        strongSelf.douyinListRefreshScheduled = NO;
        BOOL ready = [listController isKindOfClass:
                NSClassFromString(MFObservedDouyinListController)] &&
            listController.viewIfLoaded.window != nil;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-list-refresh-drained sourceEvents=%lu ready=%d debounceMilliseconds=%ld periodicTimer=0 identityLogged=0",
              (unsigned long)eventCount,
              ready,
              (long)llround(MFObservedDouyinListRefreshDebounce * 1000.0));
        if (!ready) {
            return;
        }
        [strongSelf enumerateDouyinListController:listController];
    });
}

- (void)observeDouyinChatsDidUpdate:(id)manager source:(NSString *)source {
    if (!NSThread.isMainThread) {
        __weak typeof(self) weakSelf = self;
        __weak id weakManager = manager;
        NSString *sourceCopy = [source copy] ?: @"unknown";
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf observeDouyinChatsDidUpdate:weakManager
                                            source:sourceCopy];
        });
        return;
    }
    if (![self.platformIdentifier isEqualToString:@"douyin"] ||
        manager == nil) {
        return;
    }
    [self scheduleUnreadDiagnosticForSource:
        [@"douyin-" stringByAppendingString:source ?: @"unknown"]];
    if (self.douyinGlobalBootstrapComplete ||
        self.douyinFullInventoryLoadStarted ||
        self.douyinFullInventoryLoadFinished) {
        return;
    }
    __weak typeof(self) weakSelf = self;
    __weak id weakManager = manager;
    dispatch_async(dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        Class managerClass = NSClassFromString(
            MFObservedDouyinGlobalChatManagerClass);
        if (strongSelf == nil || strongSelf.douyinGlobalBootstrapComplete ||
            strongSelf.douyinFullInventoryLoadStarted ||
            strongSelf.douyinFullInventoryLoadFinished ||
            ![weakManager isKindOfClass:managerClass]) {
            return;
        }
        BOOL ready = [strongSelf refreshDouyinGlobalInventory];
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-global-readiness-trigger source=native-chat-update ready=%d identityLogged=0 avatarURLLogged=0",
              ready);
    });
}

- (void)scheduleDouyinGlobalBootstrapAttempt:(NSUInteger)attempt {
    if (!self.started ||
        ![self.platformIdentifier isEqualToString:@"douyin"] ||
        self.douyinGlobalBootstrapComplete ||
        self.douyinFullInventoryLoadStarted ||
        self.douyinFullInventoryLoadFinished) {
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
        } else if (strongSelf.douyinFullInventoryLoadStarted ||
                   strongSelf.douyinFullInventoryLoadFinished) {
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
        BOOL loadSessionsReady = NO;
        BOOL loadSessionsInvokedNow = NO;
        IMP loadSessionsImplementation = NULL;
        SEL loadSessionsSelector = NSSelectorFromString(@"loadSessions");
        if (manager != nil && !self.douyinLoadSessionsInvoked) {
            loadSessionsReady = MFObservedMethodContract(
                managerClass, loadSessionsSelector, "v16@0:8",
                @"AwemeCore", MFObservedDouyinLoadSessionsOffset,
                &loadSessionsImplementation);
            if (loadSessionsReady) {
                self.douyinLoadSessionsInvoked = YES;
                loadSessionsInvokedNow = YES;
                @try {
                    ((void (*)(id, SEL))(void *)loadSessionsImplementation)(
                        manager, loadSessionsSelector);
                } @catch (__unused NSException *exception) {
                    loadSessionsInvokedNow = NO;
                }
            }
        }
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-global-bootstrap ready=0 rawCount=%lu accepted=0 directConversationCount=0 modelCount=0 routeEligibilityKnown=0 routeEligible=0 routeEligibilityUnknown=0 rejected=0 exactABI=%d loadSessionsReady=%d loadSessionsInvokedNow=%d loadSessionsInvokedProcess=%d identityLogged=0 nicknameLogged=0 avatarURLLogged=0",
              (unsigned long)chatDictionary.count,
              factory != nil && manager != nil && chatDictionary != nil,
              loadSessionsReady,
              loadSessionsInvokedNow,
              self.douyinLoadSessionsInvoked);
        return NO;
    }
    BOOL loadAccepted = [self startDouyinFullInventoryLoadIfPossible];
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-global-bootstrap ready=%d rawCount=%lu exactABI=1 loadSessionsInvokedProcess=%d fullLoadAccepted=%d fullLoadStarted=%d fullLoadFinished=%d fullLoadSucceeded=%d publicationAtomic=1 partialPublished=0 pageIndependent=1 identityLogged=0 nicknameLogged=0 avatarURLLogged=0",
          self.douyinGlobalBootstrapComplete,
          (unsigned long)chatDictionary.count,
          self.douyinLoadSessionsInvoked,
          loadAccepted,
          self.douyinFullInventoryLoadStarted,
          self.douyinFullInventoryLoadFinished,
          self.douyinFullInventoryLoadSucceeded);
    return self.douyinGlobalBootstrapComplete;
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
            @"hasUnread": (session.unreadStateKnown &&
                session.hasUnread) ? @YES : @NO,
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
                for (MFObservedPlatformSession *session in sessions) {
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
                        if ([strongSelf.activeQQAvatarIdentities
                                containsObject:session.identity]) {
                            [strongSelf.activeQQAvatarIdentities
                                removeObject:session.identity];
                            if (strongSelf.activeAvatarLoadCount > 0) {
                                strongSelf.activeAvatarLoadCount -= 1;
                            }
                        }
                        UIView *captureView =
                            strongSelf.nativeAvatarCaptureViews[
                                session.identity];
                        if (captureView != nil) {
                            MFObservedCancelDouyinAvatarCaptureView(
                                [captureView isKindOfClass:UIImageView.class] ?
                                    (UIImageView *)captureView : nil);
                            objc_setAssociatedObject(captureView,
                                MFObservedAvatarCaptureHandlerKey, nil,
                                OBJC_ASSOCIATION_COPY_NONATOMIC);
                            [strongSelf.nativeAvatarCaptureViews
                                removeObjectForKey:session.identity];
                            if (strongSelf.activeAvatarLoadCount > 0) {
                                strongSelf.activeAvatarLoadCount -= 1;
                            }
                        }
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
                for (MFObservedPlatformSession *session in sessions) {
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
        (MFPlatformQuickReplyClientAcknowledgement)ack
                       navigationSurface:
        (nullable UINavigationController *)navigationSurface {
    if (session == nil || ack == nil) {
        return;
    }
    MFPlatformQuickReplyClientAcknowledgement superseded =
        self.pendingActivationAck;
    UINavigationController *supersededNavigation =
        self.pendingGlobalDockNavigation;
    self.pendingActivationSequence += 1;
    uint64_t sequence = self.pendingActivationSequence;
    self.pendingActivationIdentity = [session.identity copy];
    self.pendingActivationAck = [ack copy];
    self.pendingGlobalDockNavigation = navigationSurface;
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=activation-pending platform=%@ deadlineMilliseconds=2000 identityLogged=0",
          self.platformIdentifier);
    if (superseded != nil) {
        [[MFGlobalDockActivationCoordinator sharedCoordinator]
            completeNavigationActivationForSurface:supersededNavigation
                                          accepted:NO];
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
            [strongSelf completePendingActivationWithIdentity:identity
                                                    controller:controller];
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
            [strongSelf completePendingActivationWithIdentity:identity
                                                    controller:controller];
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

- (void)completePendingActivationWithIdentity:(NSString *)identity
                                    controller:
        (UIViewController *)controller {
    if (self.pendingActivationAck == nil || identity.length == 0 ||
        ![identity isEqualToString:self.pendingActivationIdentity]) {
        return;
    }
    if ([self.platformIdentifier isEqualToString:@"douyin"] &&
        controller != nil) {
        UINavigationController *navigation =
            controller.navigationController;
        UIViewController *top = navigation.topViewController;
        Class chatClass = NSClassFromString(MFObservedDouyinChatController);
        NSUInteger runtimeDepth = NSNotFound;
        BOOL exactChatTop = navigation != nil && top != nil &&
            MFObservedClassMatchesExpectedBase(
                top, chatClass, 3, &runtimeDepth) &&
            MFObservedControllerContainsDescendant(top, controller);
        if (exactChatTop) {
            self.pendingDouyinSettledController = top;
        }
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-return-destination-bound identityControllerPresent=1 navigationPresent=%d topPresent=%d topRuntimeDepth=%lu exactChatTop=%d controllerContained=%d destinationBound=%d identityLogged=0 contentCaptured=0",
              navigation != nil,
              top != nil,
              (unsigned long)runtimeDepth,
              exactChatTop,
              top != nil &&
                  MFObservedControllerContainsDescendant(top, controller),
              self.pendingDouyinSettledController != nil);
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
    UINavigationController *globalDockNavigation =
        self.pendingGlobalDockNavigation;
    self.pendingActivationIdentity = nil;
    self.pendingActivationAck = nil;
    self.pendingGlobalDockNavigation = nil;
    if (success) {
        MFObservedPlatformSession *session =
            self.sessionsByIdentity[identity];
        session.activationCount += 1;
        session.unreadStateKnown = YES;
        session.hasUnread = NO;
        self.selectedIdentity = identity;
        [self publishSessions];
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
            (int64_t)(0.80 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [weakSelf scheduleUnreadDiagnosticForSource:
                @"activation-settled"];
        });
    }
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=activation-settled platform=%@ targetPresent=1 settledIdentityPresent=%d matched=%d identityLogged=0 reason=%@",
          self.platformIdentifier, success, success, reason);
    if ([self.platformIdentifier isEqualToString:@"douyin"]) {
        [self finishDouyinReturnTransactionForSuccess:success];
    }
    [[MFGlobalDockActivationCoordinator sharedCoordinator]
        completeNavigationActivationForSurface:globalDockNavigation
                                      accepted:success];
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
    UINavigationController *globalDockNavigation = nil;
    if ([self.platformIdentifier isEqualToString:@"qq"]) {
        UIViewController *listController =
            self.latestQQRecentController ?: session.listController;
        UINavigationController *navigation =
            listController.navigationController;
        MFGlobalDockActivationCoordinator *globalCoordinator =
            [MFGlobalDockActivationCoordinator sharedCoordinator];
        if (![globalCoordinator isNavigationSurfaceReady:navigation]) {
            NSString *handleCopy = [opaqueHandle copy];
            MFPlatformQuickReplyClientAcknowledgement ackCopy = [ack copy];
            __weak typeof(self) weakSelf = self;
            [globalCoordinator prepareNavigationSurface:navigation
                completion:^(BOOL ready, NSString *reasonCode) {
                typeof(self) strongSelf = weakSelf;
                if (strongSelf == nil || !ready) {
                    if (ready) {
                        [globalCoordinator
                            completeNavigationActivationForSurface:navigation
                                                          accepted:NO];
                    }
                    ackCopy(NO, ready ? @"adapter-deallocated" : reasonCode);
                    return;
                }
                [strongSelf activateOpaqueHandle:handleCopy
                    completion:^(BOOL accepted, NSString *reason) {
                    [globalCoordinator
                        completeNavigationActivationForSurface:navigation
                                                      accepted:accepted];
                    ackCopy(accepted, reason);
                }];
            }];
            return;
        }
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
        globalDockNavigation = navigation;
        id delegate = collection.delegate;
        [globalCoordinator beginNavigationActivationForSurface:navigation];
        @try {
            [self observeQQCollectionSelection:collection
                                      indexPath:targetIndexPath];
            MFObservedOriginalQQCollectionSelect(delegate,
                NSSelectorFromString(
                    @"collectionView:didSelectItemAtIndexPath:"),
                collection, targetIndexPath);
        } @catch (__unused NSException *exception) {
            [globalCoordinator completeNavigationActivationForSurface:
                navigation accepted:NO];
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
        BOOL authoritativeListAvailable = listController != nil &&
            listController.viewIfLoaded.window != nil;
        if (listRouteReady) {
            UITableView *tableView = MFObservedTableViewInView(
                listController.viewIfLoaded);
            UIWindow *listWindow = listController.viewIfLoaded.window;
            BOOL listSurfaceReady = listWindow != nil && tableView != nil &&
                tableView.window == listWindow &&
                listWindow.windowScene != nil;
            BOOL detachedListReady = tableView != nil &&
                listWindow == nil && tableView.window == nil;
            BOOL listSelectionReady = listSurfaceReady || detachedListReady;
            authoritativeListAvailable = authoritativeListAvailable ||
                listSurfaceReady;
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-list-surface-ready ready=%d detachedReady=%d tablePresent=%d listWindowPresent=%d tableWindowPresent=%d sameWindow=%d identityLogged=0",
                  listSurfaceReady,
                  detachedListReady,
                  tableView != nil,
                  listWindow != nil,
                  tableView.window != nil,
                  tableView != nil && listWindow != nil &&
                    tableView.window == listWindow);
            NSIndexPath *indexPath = nil;
            __block BOOL materializationAttempted = NO;
            __block BOOL materializationSucceeded = NO;
            __block CGPoint originalContentOffset = CGPointZero;
            if (listSelectionReady &&
                [self douyinResolveCurrentIndexForSession:session
                                                tableView:tableView
                                                indexPath:&indexPath]) {
                BOOL rowMaterialized =
                    [tableView cellForRowAtIndexPath:indexPath] != nil;
                if (!rowMaterialized) {
                    materializationAttempted = YES;
                    originalContentOffset = tableView.contentOffset;
                    @try {
                        [UIView performWithoutAnimation:^{
                            [tableView scrollToRowAtIndexPath:indexPath
                                atScrollPosition:UITableViewScrollPositionMiddle
                                animated:NO];
                            [tableView layoutIfNeeded];
                        }];
                        rowMaterialized =
                            [tableView cellForRowAtIndexPath:indexPath] != nil;
                        materializationSucceeded = rowMaterialized;
                    } @catch (__unused NSException *exception) {
                        rowMaterialized = NO;
                    }
                }
                NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-list-route-admission rowMaterialized=%d materializationAttempted=%d materializationSucceeded=%d detachedList=%d exactRow=1 invokeNativeSelection=%d fallbackToHighLevel=%d identityLogged=0",
                      rowMaterialized,
                      materializationAttempted,
                      materializationSucceeded,
                      detachedListReady,
                      rowMaterialized,
                      !rowMaterialized);
                if (!rowMaterialized) {
                    indexPath = nil;
                }
            }
            if (indexPath != nil) {
                self.douyinDockSelectionInFlight = YES;
                @try {
                    [self observeDouyinSelectionWithController:listController
                                                     tableView:tableView
                                                     indexPath:indexPath];
                    MFObservedOriginalDouyinSelect(listController,
                        NSSelectorFromString(
                            @"adapter_tableView:didSelectRowAtIndexPath:isFromAvatar:"),
                        tableView, indexPath, NO);
                    self.douyinDockSelectionInFlight = NO;
                    routed = YES;
                    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-route-invoked route=list-selection identityLogged=0");
                    if (materializationAttempted) {
                        __weak UITableView *weakTableView = tableView;
                        dispatch_async(dispatch_get_main_queue(), ^{
                            UITableView *strongTableView = weakTableView;
                            if (strongTableView == nil) {
                                return;
                            }
                            [UIView performWithoutAnimation:^{
                                [strongTableView setContentOffset:
                                    originalContentOffset animated:NO];
                                [strongTableView layoutIfNeeded];
                            }];
                            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-list-offset-restored materializationAttempted=1 restored=1 identityLogged=0");
                        });
                    }
                } @catch (__unused NSException *exception) {
                    self.douyinDockSelectionInFlight = NO;
                    if (materializationAttempted) {
                        [UIView performWithoutAnimation:^{
                            [tableView setContentOffset:originalContentOffset
                                              animated:NO];
                            [tableView layoutIfNeeded];
                        }];
                    }
                    ack(NO, @"native-failed");
                    return;
                }
            }
        }
        if (!routed) {
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-high-level-fallback authoritativeListAvailable=%d listRouteReady=%d identityLogged=0",
                  authoritativeListAvailable, listRouteReady);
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
            Class modelClass = NSClassFromString(
                MFObservedDouyinChatModelClass);
            BOOL routeModelConverted = NO;
            id routeModel = [self douyinRouteModelForSession:session
                                                  converted:
                                                      &routeModelConverted];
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
            if (routeModel != nil && routeFromIMKnown && routeFromIM) {
                uint64_t transferType = 0;
                int64_t verifiedModelType = 0;
                int64_t verifiedServiceType = 0;
                BOOL transferTypeKnown =
                    MFObservedDouyinTransferTypeFromModel(
                        routeModel, session.conversationType,
                        &transferType, &verifiedModelType,
                        &verifiedServiceType);
                if (transferTypeKnown) {
                    session.douyinRouteEligibilityVerified = YES;
                    session.douyinTransferTypeKnown = YES;
                    session.douyinTransferType = transferType;
                    session.douyinModelType = verifiedModelType;
                    session.douyinServiceType = verifiedServiceType;
                }
            }
            BOOL cachedEvidenceUsed = routeModel == nil &&
                session.douyinRouteEligibilityVerified &&
                session.douyinTransferTypeKnown;
            BOOL routeEligibilityKnown = routeModel != nil ?
                routeFromIMKnown :
                session.douyinRouteEligibilityVerified;
            BOOL routeEligible = routeModel != nil ?
                (routeFromIMKnown && routeFromIM &&
                 session.douyinTransferTypeKnown) : cachedEvidenceUsed;
            if (routeModel == nil && cachedEvidenceUsed) {
                routeModelType = session.douyinModelType;
                routeServiceType = session.douyinServiceType;
                routeModelTypeKnown = YES;
                routeServiceTypeKnown = YES;
            }
            uint64_t transferConversationType =
                session.douyinTransferType;
            BOOL transferReady =
                MFObservedIdentityComponent(conversationID, 12) &&
                session.douyinTransferTypeKnown &&
                transferConversationType <= 1 && routeEligible &&
                fromController != nil && transferClass != Nil &&
                transferMetaClass != Nil && MFObservedMethodContract(
                    transferMetaClass, transferSelector,
                    "v56@0:8@16Q24@32@40@?48", @"AwemeCore",
                    MFObservedDouyinHighLevelTransferOffset,
                    &transferImplementation);
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-high-level-preflight ready=%d originalConversationType=%llu transferTypeKnown=%d transferType=%llu transferMapping=tim-1-2_to_native-0-1 cachedEvidenceUsed=%d fromControllerPresent=%d route=high-level-transfer routeModelPresent=%d routeModelConverted=%d routeEligibilityKnown=%d routeEligible=%d fromIMKnown=%d fromIM=%d modelTypeKnown=%d modelType=%lld serviceTypeKnown=%d serviceType=%lld identityLogged=0",
                  transferReady,
                  (unsigned long long)session.conversationType,
                  session.douyinTransferTypeKnown,
                  (unsigned long long)transferConversationType,
                  cachedEvidenceUsed,
                  fromController != nil,
                  routeModel != nil,
                  routeModelConverted,
                  routeEligibilityKnown,
                  routeEligible,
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
            uint64_t expectedSequence = self.pendingActivationSequence + 1;
            __weak typeof(self) weakSelf = self;
            void (^routeCompletion)(id) = ^(id firstArgument) {
                BOOL errorObject = [firstArgument isKindOfClass:NSError.class];
                NSError *error = errorObject ? firstArgument : nil;
                BOOL failed = firstArgument != nil;
                NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-high-level-completion firstArgumentPresent=%d firstArgumentClass=%@ isNSError=%d errorCode=%lld errorDomainPresent=%d failed=%d immediateNegativeAck=%d errorDescriptionLogged=0 errorDomainLogged=0 identityLogged=0 contentCaptured=0",
                      firstArgument != nil,
                      firstArgument == nil ? @"" :
                          NSStringFromClass([firstArgument class]),
                      errorObject,
                      (long long)error.code,
                      error.domain.length > 0,
                      failed,
                      failed);
                if (failed) {
                    dispatch_async(dispatch_get_main_queue(), ^{
                        typeof(self) strongSelf = weakSelf;
                        if (strongSelf.pendingActivationSequence ==
                                expectedSequence &&
                            strongSelf.pendingActivationAck != nil) {
                            [strongSelf finishPendingActivationSuccess:NO
                                reason:@"native-failed"
                                sequence:expectedSequence];
                        }
                    });
                }
            };
            UIViewController *previousDockDestination =
                self.douyinLastDockDestinationController;
            BOOL continuingDockTransaction = previousDockDestination != nil &&
                previousDockDestination == fromController &&
                self.douyinReturnOriginController != nil;
            if (!continuingDockTransaction) {
                self.douyinReturnOriginController = fromController;
            }
            UINavigationController *sourceNavigation =
                fromController.navigationController;
            NSArray<UIViewController *> *sourceStack =
                sourceNavigation.viewControllers;
            self.douyinReturnDiagnosticSequence += 1;
            self.pendingDouyinReturnDiagnostic = YES;
            self.pendingDouyinTransferSourceController = fromController;
            self.pendingDouyinPreviousDestinationController =
                previousDockDestination;
            self.pendingDouyinSettledController = nil;
            self.pendingDouyinSourceNavigation = sourceNavigation;
            self.pendingDouyinSourceStackCount = sourceStack.count;
            NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-return-before-transfer sequence=%llu sourceClass=%@ sourceNavigationPresent=%d stackCount=%lu sourceIsTop=%d previousDestinationPresent=%d previousDestinationIsSource=%d previousDestinationInStack=%d originPresent=%d originIsSource=%d originInStack=%d continuingDockTransaction=%d sourcePresentingPresent=%d sourcePresentedPresent=%d returnStructureOnly=1 navigationMutated=0 identityLogged=0 contentCaptured=0",
                  (unsigned long long)self.douyinReturnDiagnosticSequence,
                  NSStringFromClass(fromController.class) ?: @"",
                  sourceNavigation != nil,
                  (unsigned long)sourceStack.count,
                  sourceNavigation.topViewController == fromController,
                  previousDockDestination != nil,
                  previousDockDestination == fromController,
                  previousDockDestination != nil &&
                      [sourceStack containsObject:previousDockDestination],
                  self.douyinReturnOriginController != nil,
                  self.douyinReturnOriginController == fromController,
                  self.douyinReturnOriginController != nil &&
                      [sourceStack containsObject:
                          self.douyinReturnOriginController],
                  continuingDockTransaction,
                  fromController.presentingViewController != nil,
                  fromController.presentedViewController != nil);
            @try {
                ((void (*)(id, SEL, id, uint64_t, id, id, id))(void *)
                    transferImplementation)(
                        transferClass, transferSelector, conversationID,
                        transferConversationType, fromController, nil,
                        routeCompletion);
                routed = YES;
                NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-route-invoked route=high-level-transfer nativeOrderKnown=%d nativeOrder=%lu avatarPlaceholder=%d completionAttached=1 identityLogged=0",
                      session.nativeOrderKnown,
                      (unsigned long)session.nativeOrder,
                      session.avatarIsPlaceholder);
            } @catch (__unused NSException *exception) {
                [self finishDouyinReturnTransactionForSuccess:NO];
                ack(NO, @"native-failed");
                return;
            }
        }
    }
    [self beginPendingActivationForSession:session
                                completion:ack
                         navigationSurface:globalDockNavigation];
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

static void MFObservedQQAvatarListBindHook(id view,
                                           SEL selector,
                                           id peerUIN,
                                           int chatType) {
    MFObservedPlatformQuickReplyProbe *probe =
        [MFObservedPlatformQuickReplyProbe sharedProbe];
    BOOL diagnosticLogged = MFObservedQQAvatarListBindAdmission &&
        [probe
            observeQQAvatarListBindForView:view
            peerUIN:peerUIN
            chatType:chatType];
    if (MFObservedOriginalQQAvatarListBind != NULL) {
        MFObservedOriginalQQAvatarListBind(
            view, selector, peerUIN, chatType);
    }
    if (diagnosticLogged) {
        UIImage *shownImage = MFObservedQQShownImageForView(view);
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-avatar-native-bind-returned chatType=%d shownImageAfter=%d observerOnly=1 forceDownloadInvoked=0 identityLogged=0 avatarBytesLogged=0",
              chatType,
              shownImage.CGImage != NULL);
    }
}

static void MFObservedQQAvatarLoadHook(id view,
                                       SEL selector,
                                       id identity,
                                       int64_t type,
                                       int64_t sceneID,
                                       int64_t size,
                                       int64_t shape,
                                       id parameter) {
    MFObservedPlatformQuickReplyProbe *probe =
        [MFObservedPlatformQuickReplyProbe sharedProbe];
    BOOL diagnosticLogged = MFObservedQQAvatarLoadAdmission &&
        [probe
            observeQQAvatarLoadForView:view
            identity:identity
            type:type
            sceneID:sceneID
            size:size
            shape:shape
            parameter:parameter];
    if (MFObservedOriginalQQAvatarLoad != NULL) {
        MFObservedOriginalQQAvatarLoad(view, selector, identity, type,
            sceneID, size, shape, parameter);
    }
    if (diagnosticLogged) {
        UIImage *shownImage = MFObservedQQShownImageForView(view);
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-avatar-native-load-returned shownImageAfter=%d observerOnly=1 forceDownloadInvoked=0 identityLogged=0 avatarBytesLogged=0",
              shownImage.CGImage != NULL);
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

static void MFObservedDouyinListSetChatListHook(id controller,
                                                SEL selector,
                                                id chatList) {
    if (MFObservedOriginalDouyinListSetChatList != NULL) {
        MFObservedOriginalDouyinListSetChatList(
            controller, selector, chatList);
    }
    if (MFObservedDouyinListUpdateAdmission) {
        [[MFObservedPlatformQuickReplyProbe sharedProbe]
            observeDouyinListDidUpdate:controller];
    }
}

static void MFObservedDouyinChatsUpdatedHook(id manager,
                                             SEL selector,
                                             id chats) {
    if (MFObservedOriginalDouyinChatsUpdated != NULL) {
        MFObservedOriginalDouyinChatsUpdated(manager, selector, chats);
    }
    if (MFObservedDouyinChatsUpdatedAdmission) {
        [[MFObservedPlatformQuickReplyProbe sharedProbe]
            observeDouyinChatsDidUpdate:manager source:@"chats-updated"];
    }
}

static void MFObservedDouyinChatsUpdatedLegacyHook(id manager,
                                                   SEL selector,
                                                   id chats) {
    if (MFObservedOriginalDouyinChatsUpdatedLegacy != NULL) {
        MFObservedOriginalDouyinChatsUpdatedLegacy(
            manager, selector, chats);
    }
    if (MFObservedDouyinChatsUpdatedLegacyAdmission) {
        [[MFObservedPlatformQuickReplyProbe sharedProbe]
            observeDouyinChatsDidUpdate:manager
                                    source:@"chats-updated-legacy"];
    }
}

static void MFObservedDouyinDidLoadAllHook(id manager,
                                           SEL selector,
                                           id dataSource,
                                           id conversations) {
    if (MFObservedOriginalDouyinDidLoadAll != NULL) {
        MFObservedOriginalDouyinDidLoadAll(
            manager, selector, dataSource, conversations);
    }
    if (MFObservedDouyinDidLoadAllAdmission) {
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-native-load-completed managerPresent=%d dataSourcePresent=%d conversationsPresent=%d observerOnly=1 identityLogged=0 contentCaptured=0",
              manager != nil, dataSource != nil, conversations != nil);
        [[MFObservedPlatformQuickReplyProbe sharedProbe]
            observeDouyinChatsDidUpdate:manager source:@"did-load-all"];
    }
}
