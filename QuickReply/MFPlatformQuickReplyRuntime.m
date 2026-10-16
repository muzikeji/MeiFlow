#import "MFAppShortcutPerformer.h"
#import "../Runtime/MFVerboseLogging.h"
#import "MFQuickReplyVisibleSurface.h"
#import "MFPlatformQuickReplyRuntime.h"
#import "MFPlatformObservedABIConstants.h"
#import "MFPlatformNativeAccess.h"

#import "MFPlatformQuickReplyTransport.h"
#import "MFPlatformConversationABIDiagnosticProbe.h"
#import "MFABIContractMetadata.h"
#import "MFABICapabilityResolver.h"
#import "MFDouyinInventoryRefreshPolicy.h"
#import "MFDouyinInventoryCache.h"
#import "MFDouyinSessionIdentity.h"
#import "MFQuickReplyPseudonymKeyMaterial.h"
#import "MFDouyinRuntimeCapability.h"
#import "MFNotificationIdentityChallenge.h"
#import "MFQQNotificationIdentityActivationPolicy.h"
#import "MFQQNotificationIdentityMaterial.h"
#import "MFQQDisplayCapabilityRegistry+Private.h"
#import "MFQQAvatarParameterBuilder.h"
#import "MFQQInventoryRefreshPolicy.h"
#import "MFQQRemoteNotificationRoutePassiveProbe.h"
#import "MFQQLiveDisplayNativeKey.h"
#import "MFQQStableSessionPseudonym.h"
#import "MFQuickReplyLiveDisplayState.h"
#import "MFQuickReplyPlatform.h"
#import "MFQuickReplyLimits.h"
#import "MFGlobalDockActivationCoordinator.h"
#import "MFQuickReplyRuntimeValueProbe.h"
#import "MFPlatformQuickReplyHookCoordinator.h"

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <CommonCrypto/CommonDigest.h>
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

static NSUInteger const MFObservedMaximumSessions = 512;
static NSUInteger const MFObservedMaximumAvatarDownloadBytes = 1024 * 1024;
static NSUInteger const MFObservedMaximumAvatarURLCandidates = 4;
static NSUInteger const MFObservedMaximumConcurrentAvatarLoads = 2;
static NSUInteger const MFQQProductionMaximumConcurrentAvatarLoads = 4;
static NSUInteger const MFObservedQQAvatarDiagnosticMaximumEvents = 128;
static NSUInteger const MFObservedDouyinBootstrapMaximumAttempts = 10;
static NSTimeInterval const MFObservedActivationDeadlineSeconds = 3.0;
static NSTimeInterval const MFObservedAvatarRepublishDebounce = 0.75;
static NSTimeInterval const MFObservedAvatarRepublishMaximumLatency = 2.0;
static NSTimeInterval const MFObservedDouyinNativeAvatarTimeout = 12.0;
static NSTimeInterval const MFQQProductionAvatarPollInterval = 0.10;
static NSTimeInterval const MFQQProductionAvatarTimeout = 2.0;
static NSTimeInterval const MFObservedDouyinListRefreshDebounce = 0.12;
static NSTimeInterval const MFObservedUnreadDiagnosticDebounce = 0.18;
static NSTimeInterval const MFObservedQQLiveRefreshDebounce = 0.25;
static NSTimeInterval const MFObservedQQLiveRefreshMaximumLatency = 1.0;
static NSUInteger const MFObservedDouyinFullInventoryMaximumPages = 16;
static NSTimeInterval const MFObservedDouyinFullInventoryPageTimeout = 8.0;
static NSTimeInterval const MFObservedDouyinFullInventoryTotalTimeout = 60.0;
static NSUInteger const MFObservedDouyinFullInventoryMaximumRetries = 3;
static NSTimeInterval const MFObservedDouyinFullInventoryRetryBaseDelay = 1.0;

typedef struct {
    BOOL direct;
    BOOL primary;
    BOOL secondary;
    BOOL icon;
    BOOL customizedBlock;
} MFObservedDouyinAvatarSources;

@interface MFPlatformQuickReplySession : NSObject
@property (nonatomic, copy) NSString *identity;
@property (nonatomic, copy) NSString *clientRecordID;
@property (nonatomic, copy) NSString *nickname;
@property (nonatomic, copy) NSData *avatarData;
@property (nonatomic, assign) BOOL avatarIsPlaceholder;
@property (nonatomic, assign) uint64_t activationCount;
@property (nonatomic, copy, nullable) NSString *opaqueHandle;
@property (nonatomic, copy, nullable) NSData *stableSessionPseudonym;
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
// Native observation and remote delivery are independent facts.
@property (nonatomic, assign) BOOL unreadStateKnown;
@property (nonatomic, assign) BOOL hasUnread;
@property (nonatomic, assign) BOOL unreadPublicationDirty;
@property (nonatomic, assign) uint64_t qqDisplayInventoryRevision;
@property (nonatomic, copy) NSArray<NSString *> *notificationIdentityCandidates;
@end
@implementation MFPlatformQuickReplySession
@end

@interface MFQQProductionAvatarLoadTask : NSObject
@property (nonatomic, copy) NSString *identity;
@property (nonatomic, copy) NSString *clientRecordID;
@property (nonatomic, copy) NSString *peerUIN;
@property (nonatomic, assign) int chatType;
@property (nonatomic, assign) int64_t providerType;
@property (nonatomic, assign) int64_t providerSize;
@property (nonatomic, assign) int64_t providerShape;
@property (nonatomic, assign) uint64_t loadGeneration;
@property (nonatomic, strong) UIView *view;
@property (nonatomic, strong) NSDate *startedAt;
@property (nonatomic, assign) NSUInteger pollCount;
@end

@implementation MFQQProductionAvatarLoadTask
@end

@interface MFPlatformQuickReplyRuntime ()
    <MFPlatformQuickReplyHookCoordinatorSink>
@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign, readwrite) MFQuickReplyPlatform platform;
@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, copy) NSString *platformIdentifier;
@property (nonatomic, copy) NSString *processGeneration;
@property (nonatomic, strong)
    NSMutableDictionary<NSString *, MFPlatformQuickReplySession *>
        *sessionsByIdentity;
@property (nonatomic, strong)
    NSMutableDictionary<NSString *, MFPlatformQuickReplySession *>
        *sessionsByHandle;
// SpringBoard's latest handle -> clientRecordID mappings, kept from every
// reply even when the local inventory moved on meanwhile. SpringBoard keeps a
// record's handle for as long as the record exists, so an activation that
// races a publication can still find its session.
@property (nonatomic, copy)
    NSDictionary<NSString *, NSString *> *recordIDsByServerHandle;
@property (nonatomic, copy, nullable) NSString *selectedIdentity;
@property (nonatomic, assign) BOOL publishInFlight;
@property (nonatomic, assign) uint64_t clientConnectionRevision;
@property (nonatomic, assign) BOOL publishPending;
@property (nonatomic, strong) NSURLSession *avatarSession;
@property (nonatomic, strong)
    NSMutableDictionary<NSString *, NSURLSessionDataTask *> *avatarTasks;
@property (nonatomic, strong)
    NSMutableDictionary<NSString *, UIView *>
        *nativeAvatarCaptureViews;
@property (nonatomic, strong)
    NSMutableArray<MFPlatformQuickReplySession *> *avatarLoadQueue;
@property (nonatomic, strong) NSMutableSet<NSString *> *queuedAvatarIdentities;
@property (nonatomic, assign) NSUInteger activeAvatarLoadCount;
@property (nonatomic, assign) uint64_t avatarLoadGeneration;
@property (nonatomic, assign) BOOL avatarRepublishScheduled;
@property (nonatomic, assign) uint64_t avatarRepublishBatchSequence;
@property (nonatomic, assign) uint64_t avatarRepublishDirtySequence;
@property (nonatomic, strong, nullable) NSDate *avatarRepublishBatchStartedAt;
@property (nonatomic, copy) NSArray<NSDictionary<NSString *, id> *>
    *lastCompletedPublicationRecords;
@property (nonatomic, strong, nullable)
    MFQQDisplayCapabilityRegistry *qqDisplayCapabilities;
@property (nonatomic, assign) BOOL qqDisplayCapabilitySummaryLogged;
@property (nonatomic, strong)
    MFQuickReplyLiveDisplayClientRegistry *qqLiveClientRegistry;
@property (nonatomic, strong, nullable)
    MFQQPseudonymKeyMaterial *qqPseudonymKeyMaterial;
@property (nonatomic, assign) uint64_t qqDisplayInventoryRevision;
@property (nonatomic, strong, nullable)
    MFQuickReplyPseudonymKeyMaterial *douyinPseudonymKeyMaterial;
// Douyin has committed an inventory (or an authoritative empty one) in this
// process, so a live publication describes its whole current list.
@property (nonatomic, assign) BOOL douyinLiveInventoryKnown;
@property (nonatomic, assign) BOOL douyinInventoryCacheSaveScheduled;
@property (nonatomic, assign) BOOL qqLiveInventoryAvailable;
@property (nonatomic, assign) BOOL lastCompletedLiveDisplayInventoryAvailable;
@property (nonatomic, assign) uint64_t liveDisplayPublicationRevision;
@property (nonatomic, assign) BOOL liveDisplayHasCompletedPublication;
@property (nonatomic, copy) NSArray<NSDictionary<NSString *, id> *>
    *lastCompletedLiveDisplayItems;
@property (nonatomic, assign) BOOL qqChatIdentityDiagnosticProbeConsumed;
@property (nonatomic, assign) uint64_t
    qqGroupNotificationParameterSequence;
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
@property (nonatomic, strong)
    NSMutableDictionary<NSString *, MFQQProductionAvatarLoadTask *>
        *qqAvatarLoadTasksByIdentity;
@property (nonatomic, strong) NSMutableSet<NSString *>
    *qqAvatarNaturalContractSignatures;
@property (nonatomic, strong)
    NSMutableDictionary<NSNumber *, NSNumber *>
        *qqAvatarBuilderValidationByChatType;
@property (nonatomic, strong, nullable) id qqDiagnosticRecentService;
@property (nonatomic, strong, nullable) id qqDiagnosticRecentListener;
@property (nonatomic, assign) uint64_t qqDiagnosticRecentListenerToken;
@property (nonatomic, assign) BOOL qqDiagnosticRecentListenerRegistered;
@property (nonatomic, assign) BOOL unreadDiagnosticScheduled;
@property (nonatomic, assign) NSUInteger unreadDiagnosticSourceEventCount;
@property (nonatomic, copy) NSString *unreadDiagnosticLastSource;
@property (nonatomic, assign) uint64_t qqLiveRefreshBatchSequence;
@property (nonatomic, assign) uint64_t qqLiveRefreshDirtySequence;
@property (nonatomic, strong, nullable) NSDate *qqLiveRefreshBatchStartedAt;
@property (nonatomic, assign) BOOL unreadDeltaInFlight;
@property (nonatomic, assign) BOOL unreadDeltaPending;
@property (nonatomic, assign) NSUInteger unreadDeltaRetryCount;
@property (nonatomic, copy, nullable) NSData *pendingAvatarData;
@property (nonatomic, weak, nullable) id latestDouyinListController;
@property (nonatomic, strong, nullable) NSIndexPath *pendingDouyinIndexPath;
@property (nonatomic, copy, nullable) NSString *pendingDouyinListIdentity;
@property (nonatomic, assign) BOOL douyinGlobalBootstrapComplete;
@property (nonatomic, assign) BOOL douyinGlobalBootstrapScheduled;
@property (nonatomic, assign) BOOL douyinLoadSessionsInvoked;
@property (nonatomic, assign) BOOL douyinListRefreshScheduled;
@property (nonatomic, assign) NSUInteger douyinListRefreshEventCount;
@property (nonatomic, assign) BOOL douyinGlobalRefreshScheduled;
@property (nonatomic, assign) NSUInteger douyinGlobalRefreshEventCount;
@property (nonatomic, weak, nullable) id latestDouyinGlobalManager;
@property (nonatomic, assign)
    MFDouyinInventoryRefreshState douyinInventoryRefreshState;
@property (nonatomic, assign) BOOL douyinFullInventoryLoadStarted;
@property (nonatomic, assign) BOOL douyinFullInventoryLoadFinished;
@property (nonatomic, assign) BOOL douyinFullInventoryLoadSucceeded;
@property (nonatomic, assign) uint64_t douyinFullInventoryLoadSequence;
@property (nonatomic, assign) BOOL douyinFullInventoryRetryScheduled;
@property (nonatomic, assign) NSUInteger douyinFullInventoryRetryCount;
@property (nonatomic, assign) BOOL douyinCurrentPrefixPublished;
@property (nonatomic, assign) uint64_t douyinVisibleSelectionSequence;
@property (nonatomic, assign) BOOL douyinGlobalRouteInvocationInFlight;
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
@property (nonatomic, copy, nullable) NSString *pendingQQActivationPeerUIN;
@property (nonatomic, assign) int pendingQQActivationChatType;
@property (nonatomic, copy, nullable)
    MFPlatformQuickReplyClientAcknowledgement pendingActivationAck;
@property (nonatomic, assign) uint64_t pendingActivationSequence;
@property (nonatomic, weak, nullable)
    UINavigationController *pendingGlobalDockNavigation;

- (void)scheduleQQRemoteNotificationRouteProbeInstallation;
- (void)installQQGroupRemoteNotificationParameterProbeIfPossible;
- (void)emitQQListTopologyForController:(UIViewController *)controller;
- (void)registerQQUnreadListenerIfPossible;
- (void)noteQQRecentContactDiagnosticEvent:(NSString *)source
                            argumentPresent:(BOOL)argumentPresent;
- (void)scheduleUnreadDiagnosticForSource:(NSString *)source;
- (void)drainUnreadDiagnostic;
- (void)scheduleUnreadDeltaRetry;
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
- (void)observeQQProductionAvatarNaturalBindForView:(nullable id)view
                                             peerUIN:(nullable id)peerUIN
                                            chatType:(int)chatType;
- (void)observeQQProductionAvatarNaturalLoadForView:(nullable id)view
                                            identity:(nullable id)identity
                                                type:(int64_t)type
                                             sceneID:(int64_t)sceneID
                                                size:(int64_t)size
                                               shape:(int64_t)shape
                                           parameter:(nullable id)parameter;
- (void)scheduleQQProductionAvatarLoadsIfPossible;
- (void)cancelQQProductionAvatarLoadsForChatType:(int)chatType
                                          reason:(NSString *)reason;
- (void)startQQProductionAvatarLoadForSession:
    (MFPlatformQuickReplySession *)session;
- (void)pollQQProductionAvatarLoadTask:
    (MFQQProductionAvatarLoadTask *)task;
- (void)finishQQProductionAvatarLoadTask:
            (MFQQProductionAvatarLoadTask *)task
                                avatarData:(nullable NSData *)avatarData
                                    reason:(NSString *)reason;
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
- (void)scheduleDouyinFullInventoryRetryAfterFailure;
- (BOOL)canCommitDouyinFullInventoryRefreshRevision:(uint64_t)revision;
- (BOOL)finishDouyinFullInventoryRefreshRevision:(uint64_t)revision
                                         committed:(BOOL)committed;
- (BOOL)commitDouyinAuthoritativeEmptyIfPossibleForKnownEmptyDictionary:
    (BOOL)dictionaryKnownEmpty;
- (BOOL)commitDouyinInventoryFromBaseController:(id)baseController
                           expectedConversationCount:
                               (NSUInteger)expectedConversationCount
                           requireCompleteInventory:
                               (BOOL)requireCompleteInventory;
- (BOOL)publishDouyinCurrentPrefixIfPossibleFromBaseController:
            (id)baseController
                           expectedConversationCount:
                               (NSUInteger)expectedConversationCount
                                      prefixTrigger:(NSString *)prefixTrigger;
- (nullable id)douyinRouteModelForSession:
            (MFPlatformQuickReplySession *)session
                                      converted:(BOOL *)convertedOut;
- (void)observeDouyinListDidUpdate:(id)controller;
- (void)observeDouyinChatsDidUpdate:(id)manager source:(NSString *)source;
- (void)observeDouyinSelectionWithController:(id)controller
                                   tableView:(id)tableView
                                   indexPath:(id)indexPath;
- (void)observeControllerDidAppear:(UIViewController *)controller;
- (void)scheduleDouyinVisibleSelectionReconcile;
- (BOOL)refreshQQInventoryFromController:(UIViewController *)controller;
- (BOOL)refreshQQLiveDisplayInventoryFromController:
    (UIViewController *)controller;
- (BOOL)installQQNotificationIdentityHandler;
- (void)publishQQLiveDisplaySessions;
- (BOOL)installDouyinNotificationIdentityHandler;
- (void)publishDouyinLiveDisplaySessions;
- (void)restoreDouyinInventoryCache;
- (nullable NSURL *)douyinInventoryCacheDirectory;
- (void)scheduleDouyinInventoryCacheSave;
- (void)saveDouyinInventoryCacheNow;
- (BOOL)mergeDouyinInventoryFromBaseController:(id)baseController
                                  pruneMissing:(BOOL)pruneMissing
                                       trigger:(NSString *)trigger;
- (void)invalidateQQLiveDisplayInventory;
- (uint64_t)observeQQGroupRemoteNotificationInvocationWithIsInGroupAssistant:
        (BOOL)isInGroupAssistant
    groupCode:(nullable id)groupCode
          type:(uint64_t)routeType
 jumpGroupGuild:(BOOL)jumpGroupGuild
   bodyContent:(nullable id)bodyContent
       userInfo:(nullable id)userInfo;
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
- (MFPlatformQuickReplySession *)upsertIdentity:(NSString *)identity
                                      nickname:(NSString *)nickname
                                    avatarData:(nullable NSData *)avatarData
                                    realAvatar:(BOOL)realAvatar;
- (void)scheduleAvatarLoadForSession:(MFPlatformQuickReplySession *)session
                          URLStrings:(nullable NSArray<NSString *> *)URLStrings;
- (void)startAvatarLoadForSession:(MFPlatformQuickReplySession *)session
                           attempt:(NSUInteger)attempt;
- (void)startQQNativeAvatarLoadForSession:
            (MFPlatformQuickReplySession *)session;
- (void)startDouyinNativeAvatarLoadForSession:
            (MFPlatformQuickReplySession *)session
                                         attempt:(NSUInteger)attempt;
- (void)startDouyinExactCellAvatarLoadForSession:
            (MFPlatformQuickReplySession *)session;
- (void)enqueueAvatarLoadForSession:(MFPlatformQuickReplySession *)session;
- (void)drainAvatarLoadQueue;
- (void)cancelAvatarLoadsForBackground:(NSNotification *)notification;
- (void)scheduleAvatarRepublish;
- (void)beginPendingActivationForSession:(MFPlatformQuickReplySession *)session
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

static BOOL MFObservedQQCommonUtilRouteContract(Class *routeClassOut,
                                                SEL *routeSelectorOut,
                                                IMP *implementationOut) {
    if (routeClassOut != NULL) {
        *routeClassOut = Nil;
    }
    if (routeSelectorOut != NULL) {
        *routeSelectorOut = NULL;
    }
    if (implementationOut != NULL) {
        *implementationOut = NULL;
    }
    Class routeClass = NSClassFromString(@"RemoteNotificationCommonUtil");
    Class routeMetaClass = object_getClass(routeClass);
    SEL routeSelector = NSSelectorFromString(@"jumpToAIOVC:originType:");
    Method routeMethod = routeMetaClass == Nil ? NULL :
        class_getInstanceMethod(routeMetaClass, routeSelector);
    const char *routeTypes = routeMethod == NULL ? NULL :
        method_getTypeEncoding(routeMethod);
    IMP routeImplementation = routeMethod == NULL ? NULL :
        method_getImplementation(routeMethod);
    BOOL routeHookReady =
        [[MFQQRemoteNotificationRoutePassiveProbe sharedProbe]
            isBasicRouteInstalled];
    BOOL ready = routeClass != Nil && routeMetaClass != Nil &&
        routeMethod != NULL && routeTypes != NULL &&
        strcmp(routeTypes, "v32@0:8@16Q24") == 0 &&
        method_getNumberOfArguments(routeMethod) == 4 &&
        MFObservedMethodOwner(routeMetaClass, routeSelector) ==
            routeMetaClass &&
        routeImplementation != NULL && routeHookReady;
    if (ready) {
        if (routeClassOut != NULL) {
            *routeClassOut = routeClass;
        }
        if (routeSelectorOut != NULL) {
            *routeSelectorOut = routeSelector;
        }
        if (implementationOut != NULL) {
            *implementationOut = routeImplementation;
        }
    }
    return ready;
}

static BOOL MFObservedQQGroupProductionRouteContract(
    Class *routeClassOut,
    SEL *routeSelectorOut,
    IMP *implementationOut
) {
    if (routeClassOut != NULL) {
        *routeClassOut = Nil;
    }
    if (routeSelectorOut != NULL) {
        *routeSelectorOut = NULL;
    }
    if (implementationOut != NULL) {
        *implementationOut = NULL;
    }
    Class routeClass = NSClassFromString(
        MFObservedQQGroupRemoteNotificationHandlerClass);
    Class routeMetaClass = object_getClass(routeClass);
    SEL routeSelector = NSSelectorFromString(
        @"jumpToGroupAIOVCWithGroupCode:originType:jumpGroupGuild:bodyContent:userInfo:");
    MFObservedDynamicMethodEvidence evidence =
        MFObservedCollectDynamicMethodEvidence(
            routeMetaClass, routeSelector,
            "v52@0:8@16Q24B32@36@44", 7, @"QQ");
    if (!evidence.dynamicContractReady) {
        return NO;
    }
    if (routeClassOut != NULL) {
        *routeClassOut = routeClass;
    }
    if (routeSelectorOut != NULL) {
        *routeSelectorOut = routeSelector;
    }
    if (implementationOut != NULL) {
        *implementationOut = evidence.implementation;
    }
    return YES;
}

static void MFObservedQQRecentListChanged(id listener,
                                          SEL selector,
                                          id first,
                                          id second,
                                          id third) {
    (void)listener;
    (void)selector;
    [[MFPlatformQuickReplyRuntime sharedRuntime]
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
    [[MFPlatformQuickReplyRuntime sharedRuntime]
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
    [[MFPlatformQuickReplyRuntime sharedRuntime]
        noteQQRecentContactDiagnosticEvent:@"notification"
                            argumentPresent:first != nil || second != nil];
}

static void MFObservedQQUnreadCountUpdate(id listener,
                                          SEL selector,
                                          id unreadCount) {
    (void)listener;
    (void)selector;
    [[MFPlatformQuickReplyRuntime sharedRuntime]
        noteQQRecentContactDiagnosticEvent:@"unread-count"
                            argumentPresent:unreadCount != nil];
}

static void MFObservedQQDeletedContacts(id listener,
                                        SEL selector,
                                        id contacts) {
    (void)listener;
    (void)selector;
    [[MFPlatformQuickReplyRuntime sharedRuntime]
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

static BOOL MFPlatformRuntimeHostMatches(
    NSString **bundleIdentifier,
    MFQuickReplyPlatform *platformOut
) {
    NSString *bundle = NSBundle.mainBundle.bundleIdentifier ?: @"";
    MFQuickReplyPlatform platform =
        MFQuickReplyPlatformFromBundleIdentifier(bundle);
    BOOL matched = MFQuickReplyCurrentProcessMatchesPlatform(platform) &&
        (platform == MFQuickReplyPlatformQQ ||
         platform == MFQuickReplyPlatformDouyin);
    if (!matched) {
        return NO;
    }
    if (bundleIdentifier != NULL) {
        *bundleIdentifier = bundle;
    }
    if (platformOut != NULL) {
        *platformOut = platform;
    }
    return YES;
}

// Identity/string normalization is owned by MFQuickReplyRuntimeValueProbe;
// this runtime keeps only platform ABI readers and mutable session state.

static UIImage *MFObservedQQShownImageForView(id view) {
    return [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
        shownImageForQQAvatarView:view];
}

// Nickname and URL normalization are value policies, not runtime ownership.

static UIViewController *MFObservedCurrentVisibleController(void) {
    return MFQuickReplyCurrentVisibleController();
}

// QQ display selection and settle share visibility; native identity stays platform-specific.
static BOOL MFObservedQQChatControllerIsCurrentVisible(UIViewController *controller) {
    UIView *view = controller.viewIfLoaded;
    UIWindow *window = view.window;
    return controller != nil && view != nil && window != nil &&
        !view.hidden && view.alpha > 0.01 && !window.hidden && window.alpha > 0.01 &&
        window.windowScene != nil &&
        UIApplication.sharedApplication.applicationState == UIApplicationStateActive &&
        window.windowScene.activationState == UISceneActivationStateForegroundActive &&
        MFObservedCurrentVisibleController() == controller;
}

static BOOL MFObservedQQControllerRouteValues(id controller,
                                              NSString **identityOut,
                                              NSString **peerUINOut,
                                              int *chatTypeOut) {
    if (identityOut != NULL) {
        *identityOut = nil;
    }
    if (peerUINOut != NULL) {
        *peerUINOut = nil;
    }
    if (chatTypeOut != NULL) {
        *chatTypeOut = -1;
    }
    Class owner = NSClassFromString(MFObservedQQControllerOwner);
    SEL contextSelector = NSSelectorFromString(@"getAIOChatContext");
    MFObservedDynamicMethodEvidence contextEvidence =
        MFObservedCollectDynamicMethodEvidence(
            owner, contextSelector, "@16@0:8", 2, @"QQ");
    if (controller == nil || owner == Nil ||
        ![controller isKindOfClass:owner] ||
        !contextEvidence.dynamicContractReady) {
        return NO;
    }
    id context = nil;
    @try {
        context = ((id (*)(id, SEL))(void *)
            contextEvidence.implementation)(controller, contextSelector);
    } @catch (__unused NSException *exception) {
        return NO;
    }
    Class contextClass = NSClassFromString(MFObservedQQContextClass);
    if (context == nil || contextClass == Nil ||
        object_getClass(context) != contextClass) {
        return NO;
    }
    SEL peerUIDSelector = NSSelectorFromString(@"peerUid");
    SEL peerUINSelector = NSSelectorFromString(@"peerUin");
    SEL chatTypeSelector = NSSelectorFromString(@"chatType");
    MFObservedDynamicMethodEvidence peerUIDEvidence =
        MFObservedCollectDynamicMethodEvidence(
            contextClass, peerUIDSelector, "@16@0:8", 2, @"QQ");
    MFObservedDynamicMethodEvidence peerUINEvidence =
        MFObservedCollectDynamicMethodEvidence(
            contextClass, peerUINSelector, "@16@0:8", 2, @"QQ");
    MFObservedDynamicMethodEvidence chatTypeEvidence =
        MFObservedCollectDynamicMethodEvidence(
            contextClass, chatTypeSelector, "i16@0:8", 2, @"QQ");
    if (!peerUIDEvidence.dynamicContractReady ||
        !peerUINEvidence.dynamicContractReady ||
        !chatTypeEvidence.dynamicContractReady) {
        return NO;
    }
    NSString *peerUID = nil;
    NSString *peerUIN = nil;
    int chatType = -1;
    @try {
        peerUID = MFQuickReplyStringFromValue(
            ((id (*)(id, SEL))(void *)peerUIDEvidence.implementation)(
                context, peerUIDSelector));
        peerUIN = MFQuickReplyStringFromValue(
            ((id (*)(id, SEL))(void *)peerUINEvidence.implementation)(
                context, peerUINSelector));
        chatType = ((int (*)(id, SEL))(void *)
            chatTypeEvidence.implementation)(context, chatTypeSelector);
    } @catch (__unused NSException *exception) {
        return NO;
    }
    if (chatType < 0 || !MFQuickReplyIdentityComponentIsValid(peerUID, 8) ||
        !MFQuickReplyIdentityComponentIsValid(peerUIN, 8)) {
        return NO;
    }
    NSString *identity = [NSString stringWithFormat:@"qq|%d|%@|%@",
        chatType, peerUID, peerUIN];
    if (identityOut != NULL) {
        *identityOut = identity;
    }
    if (peerUINOut != NULL) {
        *peerUINOut = peerUIN;
    }
    if (chatTypeOut != NULL) {
        *chatTypeOut = chatType;
    }
    return YES;
}

static NSString *MFObservedQQIdentityFromController(id controller) {
    NSString *identity = nil;
    return MFObservedQQControllerRouteValues(
        controller, &identity, NULL, NULL) ? identity : nil;
}

static NSString *MFObservedQQIdentityFromCurrentContact(id contact) {
    Class owner = NSClassFromString(MFObservedQQCurrentContactClass);
    NSString *peerUID = MFQuickReplyStringFromValue(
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
        MFQuickReplyIdentityComponentIsValid(peerUID, 8)) {
        NSString *peerUINString = [NSString stringWithFormat:@"%lld",
            (long long)peerUIN];
        if (MFQuickReplyIdentityComponentIsValid(peerUINString, 8)) {
            return [NSString stringWithFormat:@"qq|%d|%@|%@",
                (int)chatType, peerUID, peerUINString];
        }
    }
    uint64_t sessionType = 0;
    uint64_t contactID = 0;
    NSString *nativeIdentifier = MFQuickReplyStringFromValue(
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
        MFQuickReplyIdentityComponentIsValid(nativeIdentifier, 1);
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
    return MFQuickReplyNormalizedNickname(value);
}

static NSData *MFObservedQQAvatarFromCurrentContact(id contact) {
    Class owner = NSClassFromString(MFObservedQQCurrentContactClass);
    id value = MFObservedInvokeObjectGetter(
        contact, owner, @"avatarPath", @"QQ",
        MFObservedQQCurrentAvatarPathOffset);
    return MFQuickReplyAvatarDataFromLocalPath(value);
}

static NSString *MFObservedQQAvatarURLFromCurrentContact(id contact) {
    Class owner = NSClassFromString(MFObservedQQCurrentContactClass);
    id value = MFObservedInvokeObjectGetter(
        contact, owner, @"avatarUrl", @"QQ",
        MFObservedQQCurrentAvatarURLOffset);
    return MFQuickReplyHTTPSURLString(value);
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

    NSString *peerUID = MFQuickReplyStringFromValue(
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
    NSString *nativeIdentifier = MFQuickReplyStringFromValue(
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
    NSString *diffIdentifier = MFQuickReplyStringFromValue(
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
    NSString *conversationID = MFQuickReplyStringFromValue(
        MFObservedInvokeObjectGetter(controller, owner,
            @"msg_conversationID", @"AwemeCore",
            MFObservedDouyinConversationIDOffset));
    NSString *shortID = MFQuickReplyStringFromValue(
        MFObservedInvokeObjectGetter(controller, owner,
            @"msg_conversationShortID", @"AwemeCore",
            MFObservedDouyinShortIDOffset));
    if (!MFQuickReplyIdentityComponentIsValid(conversationID, 12) ||
        !MFQuickReplyIdentityComponentIsValid(shortID, 12)) {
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
    NSString *sessionID = MFQuickReplyStringFromValue(
        MFObservedInvokeObjectGetter(
            model, modelClass, @"sessionId", @"AwemeCore",
            MFObservedDouyinSessionIDOffset));
    return MFQuickReplyIdentityComponentIsValid(sessionID, 1) ? sessionID : nil;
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
    return MFQuickReplyNormalizedAvatarData(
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
    NSString *direct = MFQuickReplyHTTPSURLString(directValue);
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
        NSString *URLString = MFQuickReplyHTTPSURLString(value);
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
    return MFQuickReplyNormalizedAvatarData(bestImage);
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
    return MFQuickReplyNormalizedAvatarData(image);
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

@implementation MFPlatformQuickReplyRuntime

- (void)hookCoordinator:(id)coordinator
    didResolveQQDisplayCapabilities:(MFQQDisplayCapabilityRegistry *)capabilities {
    (void)coordinator;
    self.qqDisplayCapabilities = capabilities;
}

- (void)hookCoordinator:(id)coordinator
    didObserveViewControllerWillAppear:(UIViewController *)controller
                              animated:(BOOL)animated {
    (void)coordinator;
    (void)animated;
    if (self.platform != MFQuickReplyPlatformQQ ||
        ![controller isKindOfClass:
            NSClassFromString(MFObservedQQRecentControllerClass)]) {
        return;
    }
    BOOL restored = [[MFGlobalDockActivationCoordinator sharedCoordinator]
        restoreOriginIfNavigationWillRevealRoot:
            controller.navigationController];
    if (!restored) return;
    [self publishQQLiveDisplaySessions];
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-return-origin-restored phase=before-list-appear selectedRepublished=1 identityLogged=0");
}

- (void)hookCoordinator:(id)coordinator
    didObserveViewControllerDidAppear:(UIViewController *)controller
                             animated:(BOOL)animated {
    (void)coordinator;
    (void)animated;
    [self observeControllerDidAppear:controller];
    [[MFPlatformConversationABIDiagnosticProbe sharedProbe]
        observeViewControllerDidAppear:controller];
    if (self.platform == MFQuickReplyPlatformQQ &&
        [controller isKindOfClass:
            NSClassFromString(MFObservedQQRecentControllerClass)]) {
        [self installQQGroupRemoteNotificationParameterProbeIfPossible];
        [[MFQQRemoteNotificationRoutePassiveProbe sharedProbe]
            installIfPossible];
    }
    if (self.platform == MFQuickReplyPlatformQQ) {
        [[MFQQRemoteNotificationRoutePassiveProbe sharedProbe]
            observeViewControllerDidAppear:controller];
    }
}

- (void)hookCoordinator:(id)coordinator
    willObserveQQCollectionSelection:(UICollectionView *)collectionView
                           indexPath:(NSIndexPath *)indexPath {
    (void)coordinator;
    [self observeQQCollectionSelection:collectionView indexPath:indexPath];
}

- (void)hookCoordinator:(id)coordinator
    willObserveQQAvatarListBindForView:(id)view
                               peerUIN:(id)peerUIN
                              chatType:(int)chatType {
    (void)coordinator;
    MFQQInventoryRefreshDecision decision =
        MFQQInventoryRefreshDecisionMake(MFQQInventoryEventNaturalAvatarBind);
    if (decision.observeAvatarProvider) {
        [self observeQQProductionAvatarNaturalBindForView:view
                                                   peerUIN:peerUIN
                                                  chatType:chatType];
    }
}

- (void)hookCoordinator:(id)coordinator
    didObserveQQAvatarListBindForView:(id)view
                    shownImageAvailable:(BOOL)shownImageAvailable {
    (void)coordinator;
    (void)view;
    (void)shownImageAvailable;
    MFQQInventoryRefreshDecision decision =
        MFQQInventoryRefreshDecisionMake(MFQQInventoryEventNaturalAvatarBind);
    if (decision.scheduleFullReplacement) {
        [self scheduleUnreadDiagnosticForSource:@"avatar-list-event"];
    }
}

- (void)hookCoordinator:(id)coordinator
    willObserveQQAvatarLoadForView:(id)view
                          identity:(id)identity
                              type:(int64_t)type
                           sceneID:(int64_t)sceneID
                              size:(int64_t)size
                             shape:(int64_t)shape
                         parameter:(id)parameter {
    (void)coordinator;
    BOOL productionLoad =
        [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
            associationValueForView:view
            kind:MFPlatformQuickReplyHookAssociationKindQQAvatarProductionLoad] != nil;
    MFQQInventoryRefreshDecision decision =
        MFQQInventoryRefreshDecisionMake(productionLoad ?
            MFQQInventoryEventProductionAvatarLoad :
            MFQQInventoryEventNaturalAvatarLoad);
    if (decision.observeAvatarProvider) {
        [self observeQQProductionAvatarNaturalLoadForView:view
                                                  identity:identity
                                                      type:type
                                                   sceneID:sceneID
                                                      size:size
                                                     shape:shape
                                                 parameter:parameter];
    }
}

- (void)hookCoordinator:(id)coordinator
    didObserveQQAvatarLoadForView:(id)view
               shownImageAvailable:(BOOL)shownImageAvailable {
    (void)coordinator;
    (void)view;
    (void)shownImageAvailable;
    BOOL productionLoad =
        [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
            associationValueForView:view
            kind:MFPlatformQuickReplyHookAssociationKindQQAvatarProductionLoad] != nil;
    MFQQInventoryRefreshDecision decision =
        MFQQInventoryRefreshDecisionMake(productionLoad ?
            MFQQInventoryEventProductionAvatarLoad :
            MFQQInventoryEventNaturalAvatarLoad);
    if (decision.scheduleFullReplacement) {
        [self scheduleUnreadDiagnosticForSource:@"avatar-list-event"];
    }
}

- (void)hookCoordinator:(id)coordinator
    willObserveDouyinSelectionWithController:(id)controller
                                    tableView:(id)tableView
                                    indexPath:(id)indexPath
                                   fromAvatar:(BOOL)fromAvatar {
    (void)coordinator;
    (void)fromAvatar;
    [self observeDouyinSelectionWithController:controller
                                     tableView:tableView
                                     indexPath:indexPath];
}

- (void)hookCoordinator:(id)coordinator
    didObserveDouyinListDidUpdate:(id)controller {
    (void)coordinator;
    [self observeDouyinListDidUpdate:controller];
}

- (void)hookCoordinator:(id)coordinator
    didObserveDouyinChatsDidUpdate:(id)manager
                             source:(NSString *)source {
    (void)coordinator;
    [self observeDouyinChatsDidUpdate:manager source:source];
}

- (void)hookCoordinator:(id)coordinator
    didObserveDouyinDidLoadAllWithManager:(id)manager
                              dataSource:(id)dataSource
                           conversations:(id)conversations {
    (void)coordinator;
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-native-load-completed managerPresent=%d dataSourcePresent=%d conversationsPresent=%d observerOnly=1 identityLogged=0 contentCaptured=0", manager != nil, dataSource != nil, conversations != nil);
    [self observeDouyinChatsDidUpdate:manager source:@"did-load-all"];
}

- (uint64_t)hookCoordinator:(id)coordinator
    willObserveQQGroupRemoteNotificationWithIsInGroupAssistant:
        (BOOL)isInGroupAssistant
        groupCode:(id)groupCode
              type:(uint64_t)routeType
     jumpGroupGuild:(BOOL)jumpGroupGuild
       bodyContent:(id)bodyContent
           userInfo:(id)userInfo {
    (void)coordinator;
    return [self observeQQGroupRemoteNotificationInvocationWithIsInGroupAssistant:
        isInGroupAssistant groupCode:groupCode type:routeType
        jumpGroupGuild:jumpGroupGuild bodyContent:bodyContent userInfo:userInfo];
}

- (void)registerQQUnreadListenerIfPossible {
    if (self.qqDiagnosticRecentListenerRegistered ||
        ![self.platformIdentifier isEqualToString:@"qq"]) {
        return;
    }
    MFQQDisplayCapabilityRegistry *capabilities =
        self.qqDisplayCapabilities ?:
            [MFQQDisplayCapabilityRegistry resolveCurrentRuntime];
    self.qqDisplayCapabilities = capabilities;
    if (!capabilities.listEventsReady) {
        return;
    }
    Class wrapperClass = NSClassFromString(MFObservedQQKernelWrapperClass);
    SEL wrapperSelector = NSSelectorFromString(
        @"currentActiveWrapperSession");
    id wrapper = MFQQDisplayInvokeClassObjectGetter(
        wrapperClass, wrapperSelector,
        [capabilities implementationForCapability:
            MFQQDisplayCapabilityCurrentWrapperSession]);
    Class wrapperSessionClass = NSClassFromString(
        MFObservedQQWrapperSessionClass);
    SEL serviceSelector = NSSelectorFromString(@"getRecentContactService");
    id service = MFQQDisplayInvokeObjectGetter(
        wrapper, wrapperSessionClass, serviceSelector,
        [capabilities implementationForCapability:
            MFQQDisplayCapabilityRecentContactService]);
    Class serviceClass = NSClassFromString(MFObservedQQRecentServiceClass);
    SEL addSelector = NSSelectorFromString(
        @"addKernelRecentContactListener:");
    IMP addImplementation = [capabilities implementationForCapability:
        MFQQDisplayCapabilityAddRecentContactListener];
    BOOL serviceExact = [service isKindOfClass:serviceClass];
    BOOL addContract = serviceExact &&
        MFQQDisplayDispatchMatches(service, addSelector, addImplementation);
    Class listenerClass = MFObservedQQDiagnosticListenerClass();
    BOOL registered = NO;
    if (addContract && listenerClass != Nil) {
        id listener = [listenerClass new];
        @try {
            uint64_t token = ((uint64_t (*)(id, SEL, id))(void *)
                addImplementation)(service,
                    addSelector, listener);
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

- (void)runQQChatIdentityDiagnosticProbe {
    NSAssert(NSThread.isMainThread,
             @"QQ chat identity diagnostic runs on the main thread.");
    if (self.platform != MFQuickReplyPlatformQQ ||
        self.qqChatIdentityDiagnosticProbeConsumed) {
        return;
    }
    self.qqChatIdentityDiagnosticProbeConsumed = YES;
    UIViewController *listController = self.latestQQRecentController;
    UINavigationController *navigation = listController.navigationController;
    UIViewController *currentController = navigation.topViewController;
    NSString *currentControllerClass =
        NSStringFromClass(currentController.class);
    BOOL currentChatVisible = listController != nil && navigation != nil &&
        currentController != nil &&
        ([currentControllerClass
            isEqualToString:@"C2CAIOChatViewController"] ||
         [currentControllerClass
            hasSuffix:@".C2CAIOChatViewController"]) &&
        currentController.viewIfLoaded.window != nil &&
        navigation.topViewController == currentController;
    Class controllerOwner = NSClassFromString(MFObservedQQControllerOwner);
    BOOL controllerOwnerAvailable = controllerOwner != Nil;
    SEL contextSelector = NSSelectorFromString(@"getAIOChatContext");
    MFObservedDynamicMethodEvidence contextEvidence =
        MFObservedCollectDynamicMethodEvidence(
            controllerOwner, contextSelector, "@16@0:8", 2, @"QQ");
    BOOL currentControllerKindOfOwner = currentController != nil &&
        controllerOwnerAvailable &&
        [currentController isKindOfClass:controllerOwner];
    id context = nil;
    if (currentChatVisible && currentControllerKindOfOwner &&
        contextEvidence.dynamicContractReady) {
        @try {
            context = ((id (*)(id, SEL))(void *)
                contextEvidence.implementation)(currentController,
                                                contextSelector);
        } @catch (__unused NSException *exception) {
            context = nil;
        }
    }
    BOOL contextPresent = context != nil;
    Class contextExpectedClass =
        NSClassFromString(MFObservedQQContextClass);
    BOOL contextExpectedClassAvailable = contextExpectedClass != Nil;
    BOOL contextExactClass = contextPresent &&
        contextExpectedClassAvailable &&
        object_getClass(context) == contextExpectedClass;
    BOOL contextKindOfExpectedClass = contextPresent &&
        contextExpectedClassAvailable &&
        [context isKindOfClass:contextExpectedClass];

    SEL peerUIDSelector = NSSelectorFromString(@"peerUid");
    MFObservedDynamicMethodEvidence peerUIDEvidence =
        MFObservedCollectDynamicMethodEvidence(
            contextExpectedClass, peerUIDSelector, "@16@0:8", 2,
            @"QQ");
    NSString *peerUID = nil;
    if (contextKindOfExpectedClass &&
        peerUIDEvidence.dynamicContractReady) {
        @try {
            peerUID = MFQuickReplyStringFromValue(
                ((id (*)(id, SEL))(void *)peerUIDEvidence.implementation)(
                    context, peerUIDSelector));
        } @catch (__unused NSException *exception) {
            peerUID = nil;
        }
    }
    BOOL peerUIDPresent = peerUID.length > 0;
    BOOL peerUIDComponentValid =
        MFQuickReplyIdentityComponentIsValid(peerUID, 8);

    SEL peerUINSelector = NSSelectorFromString(@"peerUin");
    MFObservedDynamicMethodEvidence peerUINEvidence =
        MFObservedCollectDynamicMethodEvidence(
            contextExpectedClass, peerUINSelector, "@16@0:8", 2,
            @"QQ");
    NSString *peerUIN = nil;
    if (contextKindOfExpectedClass &&
        peerUINEvidence.dynamicContractReady) {
        @try {
            peerUIN = MFQuickReplyStringFromValue(
                ((id (*)(id, SEL))(void *)peerUINEvidence.implementation)(
                    context, peerUINSelector));
        } @catch (__unused NSException *exception) {
            peerUIN = nil;
        }
    }
    BOOL peerUINPresent = peerUIN.length > 0;
    BOOL peerUINComponentValid =
        MFQuickReplyIdentityComponentIsValid(peerUIN, 8);

    SEL chatTypeSelector = NSSelectorFromString(@"chatType");
    MFObservedDynamicMethodEvidence chatTypeEvidence =
        MFObservedCollectDynamicMethodEvidence(
            contextExpectedClass, chatTypeSelector, "i16@0:8", 2,
            @"QQ");
    int chatType = -1;
    BOOL chatTypeKnown = NO;
    if (contextKindOfExpectedClass &&
        chatTypeEvidence.dynamicContractReady) {
        @try {
            chatType = ((int (*)(id, SEL))(void *)
                chatTypeEvidence.implementation)(context,
                                                 chatTypeSelector);
            chatTypeKnown = YES;
        } @catch (__unused NSException *exception) {
            chatType = -1;
        }
    }
    BOOL chatTypeNonnegative = chatTypeKnown && chatType >= 0;
    BOOL dynamicIdentityWouldBuild = currentChatVisible &&
        contextKindOfExpectedClass && peerUIDComponentValid &&
        peerUINComponentValid && chatTypeNonnegative;
    NSLog(@"[MeiFlow] qq-chat-identity-diagnostic event=dynamic-contract-diagnostic segment=context currentChatVisible=%d controllerOwnerAvailable=%d currentControllerKindOfOwner=%d contextMethodPresent=%d contextDirectOwnerMatches=%d contextTypeMatches=%d contextArgumentCountMatches=%d contextImageMatches=%d contextLegacyOffsetMatches=%d contextDynamicContractReady=%d contextPresent=%d contextExpectedClassAvailable=%d contextExactClass=%d contextKindOfExpectedClass=%d main=%d oneShot=1 observerOnly=1 systemActionExecuted=0 listSelectionInvoked=0 rootResetInvoked=0 identityLogged=0",
          currentChatVisible, controllerOwnerAvailable,
          currentControllerKindOfOwner, contextEvidence.methodPresent,
          contextEvidence.directOwnerMatches, contextEvidence.typeMatches,
          contextEvidence.argumentCountMatches,
          contextEvidence.imageMatches,
          NO,
          contextEvidence.dynamicContractReady, contextPresent,
          contextExpectedClassAvailable, contextExactClass,
          contextKindOfExpectedClass, NSThread.isMainThread);
    NSLog(@"[MeiFlow] qq-chat-identity-diagnostic event=dynamic-contract-diagnostic segment=peer peerUIDMethodPresent=%d peerUIDDirectOwnerMatches=%d peerUIDTypeMatches=%d peerUIDArgumentCountMatches=%d peerUIDImageMatches=%d peerUIDLegacyOffsetMatches=%d peerUIDDynamicContractReady=%d peerUIDPresent=%d peerUIDComponentValid=%d peerUINMethodPresent=%d peerUINDirectOwnerMatches=%d peerUINTypeMatches=%d peerUINArgumentCountMatches=%d peerUINImageMatches=%d peerUINLegacyOffsetMatches=%d peerUINDynamicContractReady=%d peerUINPresent=%d peerUINComponentValid=%d main=%d oneShot=1 observerOnly=1 systemActionExecuted=0 listSelectionInvoked=0 rootResetInvoked=0 identityLogged=0",
          peerUIDEvidence.methodPresent,
          peerUIDEvidence.directOwnerMatches,
          peerUIDEvidence.typeMatches,
          peerUIDEvidence.argumentCountMatches,
          peerUIDEvidence.imageMatches,
          NO,
          peerUIDEvidence.dynamicContractReady,
          peerUIDPresent, peerUIDComponentValid,
          peerUINEvidence.methodPresent,
          peerUINEvidence.directOwnerMatches,
          peerUINEvidence.typeMatches,
          peerUINEvidence.argumentCountMatches,
          peerUINEvidence.imageMatches,
          NO,
          peerUINEvidence.dynamicContractReady,
          peerUINPresent, peerUINComponentValid, NSThread.isMainThread);
    NSLog(@"[MeiFlow] qq-chat-identity-diagnostic event=dynamic-contract-diagnostic segment=chat chatTypeMethodPresent=%d chatTypeDirectOwnerMatches=%d chatTypeTypeMatches=%d chatTypeArgumentCountMatches=%d chatTypeImageMatches=%d chatTypeLegacyOffsetMatches=%d chatTypeDynamicContractReady=%d chatTypeKnown=%d chatTypeNonnegative=%d dynamicIdentityWouldBuild=%d main=%d oneShot=1 observerOnly=1 systemActionExecuted=0 listSelectionInvoked=0 rootResetInvoked=0 identityLogged=0",
          chatTypeEvidence.methodPresent,
          chatTypeEvidence.directOwnerMatches,
          chatTypeEvidence.typeMatches,
          chatTypeEvidence.argumentCountMatches,
          chatTypeEvidence.imageMatches,
          NO,
          chatTypeEvidence.dynamicContractReady,
          chatTypeKnown, chatTypeNonnegative,
          dynamicIdentityWouldBuild, NSThread.isMainThread);
}

+ (instancetype)sharedRuntime {
    static MFPlatformQuickReplyRuntime *probe;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        probe = [MFPlatformQuickReplyRuntime new];
    });
    return probe;
}

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _processGeneration = NSUUID.UUID.UUIDString;
        _qqLiveClientRegistry =
            [[MFQuickReplyLiveDisplayClientRegistry alloc]
                initWithProcessGeneration:_processGeneration];
        _sessionsByIdentity = [NSMutableDictionary dictionary];
        _sessionsByHandle = [NSMutableDictionary dictionary];
        _recordIDsByServerHandle = @{};
        _avatarTasks = [NSMutableDictionary dictionary];
        _nativeAvatarCaptureViews = [NSMutableDictionary dictionary];
        _avatarLoadQueue = [NSMutableArray array];
        _queuedAvatarIdentities = [NSMutableSet set];
        _qqAvatarDiagnosticBindSignatures = [NSMutableSet set];
        _qqAvatarDiagnosticLoadSignatures = [NSMutableSet set];
        _qqObservedAvatarProvidersByBinding = [NSMutableDictionary dictionary];
        _activeQQAvatarIdentities = [NSMutableSet set];
        _qqAvatarLoadTasksByIdentity = [NSMutableDictionary dictionary];
        _qqAvatarNaturalContractSignatures = [NSMutableSet set];
        _qqAvatarBuilderValidationByChatType =
            [NSMutableDictionary dictionary];
        _lastCompletedPublicationRecords = @[];
        _lastCompletedLiveDisplayItems = @[];
        _lastDouyinInventoryStructure = @[];
        _douyinInventoryRefreshState =
            MFDouyinInventoryRefreshStateInitial();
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

- (uint64_t)observeQQGroupRemoteNotificationInvocationWithIsInGroupAssistant:
        (BOOL)isInGroupAssistant
    groupCode:(id)groupCode
          type:(uint64_t)routeType
 jumpGroupGuild:(BOOL)jumpGroupGuild
   bodyContent:(id)bodyContent
       userInfo:(id)userInfo {
    self.qqGroupNotificationParameterSequence += 1;
    uint64_t sequence = self.qqGroupNotificationParameterSequence;
    NSString *normalizedGroupCode = MFQuickReplyStringFromValue(groupCode);
    NSUInteger liveGroupCandidateCount = 0;
    NSUInteger liveGroupMatchCount = 0;
    BOOL currentInventoryMatch = NO;
    for (MFPlatformQuickReplySession *session in
            self.sessionsByIdentity.allValues) {
        BOOL currentGroup = session.qqDisplayInventoryRevision ==
                self.qqDisplayInventoryRevision &&
            session.qqAvatarBindingKnown &&
            session.qqAvatarChatType == 2 &&
            session.qqAvatarPeerUIN.length > 0;
        if (!currentGroup) {
            continue;
        }
        liveGroupCandidateCount += 1;
        if (normalizedGroupCode.length > 0 &&
            [session.qqAvatarPeerUIN
                isEqualToString:normalizedGroupCode]) {
            liveGroupMatchCount += 1;
            currentInventoryMatch = YES;
        }
    }
    BOOL uniqueLiveGroupMatch = liveGroupMatchCount == 1;
    NSLog(@"[MeiFlow] qq-group-notification-parameter event=invoked sequence=%llu isInGroupAssistant=%d groupCodePresent=%d groupCodeClass=%@ groupCodeNormalized=%d type=%llu jumpGroupGuild=%d bodyContentPresent=%d bodyContentClass=%@ userInfoPresent=%d userInfoClass=%@ liveGroupCandidateCount=%lu liveGroupMatchCount=%lu uniqueLiveGroupMatch=%d currentInventoryMatch=%d main=%d groupCodeValueLogged=0 identityLogged=0 payloadLogged=0 selectorInvokedByProbe=0 navigationMutated=0",
          (unsigned long long)sequence, isInGroupAssistant,
          groupCode != nil,
          groupCode == nil ? @"" : NSStringFromClass([groupCode class]),
          normalizedGroupCode.length > 0,
          (unsigned long long)routeType, jumpGroupGuild,
          bodyContent != nil,
          bodyContent == nil ? @"" :
              NSStringFromClass([bodyContent class]),
          userInfo != nil,
          userInfo == nil ? @"" : NSStringFromClass([userInfo class]),
          (unsigned long)liveGroupCandidateCount,
          (unsigned long)liveGroupMatchCount,
          uniqueLiveGroupMatch, currentInventoryMatch,
          NSThread.isMainThread);
    return sequence;
}

- (void)scheduleQQRemoteNotificationRouteProbeInstallation {
    if (self.platform != MFQuickReplyPlatformQQ) {
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        [[MFQQRemoteNotificationRoutePassiveProbe sharedProbe]
            installIfPossible];
    });
}

- (void)installQQGroupRemoteNotificationParameterProbeIfPossible {
    [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
        ensureQQGroupRemoteNotificationParameterProbeIfPossible];
    return;

}

- (void)start {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self start]; });
        return;
    }
    NSString *bundleIdentifier = nil;
    MFQuickReplyPlatform platform = MFQuickReplyPlatformUnknown;
    if (self.started || !MFPlatformRuntimeHostMatches(
            &bundleIdentifier, &platform)) {
        return;
    }
    self.bundleIdentifier = bundleIdentifier;
    self.platform = platform;
    self.platformIdentifier = MFQuickReplyPlatformIdentifier(platform);
    if (platform == MFQuickReplyPlatformQQ) {
        // QQ 收付款 has no public URL: the More panel runs QQ's own quick
        // action in the window.
        [MFAppShortcutPerformer installForBundleIdentifier:bundleIdentifier];
        NSError *pseudonymError = nil;
        self.qqPseudonymKeyMaterial = [MFQQPseudonymKeyMaterial
            loadOrCreateForCurrentQQContainer:&pseudonymError];
        NSLog(@"[MeiFlow] qq-pseudonym event=key-ready ready=%d keyLengthValid=%d keyIDValid=%d reason=%ld keyValueLogged=0 keyIDLogged=0 identityLogged=0",
              self.qqPseudonymKeyMaterial != nil,
              self.qqPseudonymKeyMaterial.key.length == 32,
              [[NSUUID alloc] initWithUUIDString:
                    self.qqPseudonymKeyMaterial.keyID] != nil,
              (long)pseudonymError.code);
        NSURL *sharedDirectoryURL =
            MFQQNotificationIdentityAppGroupDirectoryURL();
        NSError *mirrorError = nil;
        BOOL mirrorReady = self.qqPseudonymKeyMaterial != nil &&
            sharedDirectoryURL != nil &&
            MFQQMirrorNotificationIdentityMaterial(
                self.qqPseudonymKeyMaterial.key,
                self.qqPseudonymKeyMaterial.keyID,
                sharedDirectoryURL,
                &mirrorError);
        NSLog(@"[MeiFlow] qq-notification-identity event=shared-key-mirror ready=%d groupContainerReady=%d sourceKeyReady=%d reason=%ld mainQQSoleWriter=1 extensionReadOnly=1 keyLogged=0 keyIDLogged=0 pathLogged=0",
              mirrorReady,
              sharedDirectoryURL != nil,
              self.qqPseudonymKeyMaterial != nil,
              (long)mirrorError.code);
    }
    if (platform == MFQuickReplyPlatformDouyin) {
        // Douyin's pseudonym key stays in its own container (425).
        NSError *keyError = nil;
        self.douyinPseudonymKeyMaterial = [MFQuickReplyPseudonymKeyMaterial
            loadOrCreateNamedInCurrentContainer:@"douyin" error:&keyError];
        NSLog(@"[MeiFlow] douyin-pseudonym event=key-ready ready=%d reason=%ld keyValueLogged=0 keyIDLogged=0 identityLogged=0",
              self.douyinPseudonymKeyMaterial != nil, (long)keyError.code);
        [self restoreDouyinInventoryCache];
    }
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
    [MFPlatformQuickReplyTransport observeClientConnectionChangesForObserver:self
        selector:@selector(clientConnectionDidChange:)
        foregroundNotificationName:UIApplicationDidBecomeActiveNotification];
    BOOL notificationIdentityHandlerReady =
        self.platform == MFQuickReplyPlatformQQ ?
            [self installQQNotificationIdentityHandler] :
        self.platform == MFQuickReplyPlatformDouyin ?
            [self installDouyinNotificationIdentityHandler] : YES;
    [NSNotificationCenter.defaultCenter
        addObserver:self
           selector:@selector(cancelAvatarLoadsForBackground:)
               name:UIApplicationDidEnterBackgroundNotification
             object:nil];
    [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
        startForPlatform:self.platform
        bundleIdentifier:self.bundleIdentifier
        processGeneration:self.processGeneration
        sink:self];
    [self installHooksAttempt:0];
    [self installQQGroupRemoteNotificationParameterProbeIfPossible];
    [self scheduleQQRemoteNotificationRouteProbeInstallation];
    [[MFPlatformConversationABIDiagnosticProbe sharedProbe]
        startPassiveForPlatform:self.platform];
    if ([self.platformIdentifier isEqualToString:@"douyin"]) {
        [self scheduleDouyinGlobalBootstrapAttempt:0];
    }
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=started platform=%@ bundle=%@ generationReady=1 processIdentity=1 notificationIdentityHandlerReady=%d capabilityDiscovery=started versionRead=0 identityLogged=0",
          self.platformIdentifier, self.bundleIdentifier,
          notificationIdentityHandlerReady);
}

- (void)installHooksAttempt:(NSUInteger)attempt {
    if (!self.started || attempt > 8) {
        return;
    }
    // Transitional forwarding boundary: Coordinator owns all hook slots.
    [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
        installHooksAttempt:attempt];
    return;
}

// Responsibility slices remain in this translation unit so cached private
// IMPs, diagnostic offsets, hook predecessors, and call order stay unchanged.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wnullability-completeness"
#include "MFQQQuickReplyAdapter+Topology.inc"
#include "MFQuickReplyUnreadPipeline.inc"
#include "MFQQQuickReplyAdapter+Inventory.inc"
#include "MFQQAvatarProductionLoader.inc"
#include "MFDouyinQuickReplyAdapter+Selection.inc"
#include "MFQuickReplyAvatarPipeline.inc"
#include "MFDouyinQuickReplyAdapter.inc"
#include "MFDouyinQuickReplyAdapter+Live.inc"
- (void)invalidateQQLiveDisplayInventory {
    self.qqDisplayInventoryRevision += 1;
    self.qqLiveInventoryAvailable = NO;
    [self.sessionsByHandle removeAllObjects];
    self.recordIDsByServerHandle = @{};
    [self publishQQLiveDisplaySessions];
}

- (void)publishQQLiveDisplaySessions {
    if (self.qqPseudonymKeyMaterial.key.length != 32 ||
        [[NSUUID alloc] initWithUUIDString:
            self.qqPseudonymKeyMaterial.keyID] == nil) {
        NSLog(@"[MeiFlow] qq-live-display event=publish-rejected reason=pseudonym-key-unavailable keyValueLogged=0 keyIDLogged=0 identityLogged=0 avatarBytesLogged=0");
        return;
    }
    if (self.publishInFlight) {
        self.publishPending = YES;
        return;
    }
    NSArray<MFPlatformQuickReplySession *> *sessions =
        [self.sessionsByIdentity.allValues
            sortedArrayUsingComparator:^NSComparisonResult(
                MFPlatformQuickReplySession *left,
                MFPlatformQuickReplySession *right) {
            if (left.nativeOrder < right.nativeOrder) {
                return NSOrderedAscending;
            }
            if (left.nativeOrder > right.nativeOrder) {
                return NSOrderedDescending;
            }
            return [left.clientRecordID compare:right.clientRecordID];
        }];
    NSMutableArray<NSDictionary<NSString *, id> *> *items =
        [NSMutableArray array];
    NSMutableDictionary<NSString *, MFPlatformQuickReplySession *> *
        submittedSessions = [NSMutableDictionary dictionary];
    UINavigationController *selectedNavigation =
        self.latestQQRecentController.navigationController;
    UIViewController *selectedNavigationTop =
        selectedNavigation.topViewController;
    UITabBarController *selectedTab = selectedNavigation.tabBarController;
    BOOL messagesTabSelected = selectedTab != nil &&
        selectedTab.selectedViewController != nil &&
        MFObservedControllerContainsDescendant(
            selectedTab.selectedViewController, selectedNavigation);
    BOOL selectedSurfaceVisible = messagesTabSelected &&
        MFObservedQQChatControllerIsCurrentVisible(selectedNavigationTop);
    NSString *selectedPeerUIN = nil;
    int selectedChatType = -1;
    BOOL selectedChatTypeSupported = NO;
    BOOL selectedRouteKeyReady = selectedSurfaceVisible &&
        MFObservedQQControllerRouteValues(selectedNavigationTop, NULL,
            &selectedPeerUIN, &selectedChatType) &&
        (selectedChatType == 1 || selectedChatType == 2) &&
        selectedPeerUIN.length > 0;
    selectedChatTypeSupported = selectedChatType == 1 ||
        selectedChatType == 2;
    BOOL c2cRouteCapabilityReady =
        MFObservedQQCommonUtilRouteContract(NULL, NULL, NULL);
    BOOL groupRouteCapabilityReady =
        MFObservedQQGroupProductionRouteContract(NULL, NULL, NULL);
    BOOL routeCapabilityReady = c2cRouteCapabilityReady ||
        groupRouteCapabilityReady;
    uint32_t ordinal = 0;
    NSUInteger activationAvailableCount = 0;
    NSUInteger c2cActivationAvailableCount = 0;
    NSUInteger groupActivationAvailableCount = 0;
    for (MFPlatformQuickReplySession *session in sessions) {
        if (session.qqDisplayInventoryRevision !=
                self.qqDisplayInventoryRevision ||
            !session.nativeOrderKnown ||
            session.avatarData.length > MFQuickReplyAvatarByteLimit ||
            session.clientRecordID.length != 36) {
            continue;
        }
        if (session.stableSessionPseudonym.length != 32) {
            continue;
        }
        BOOL selected = selectedRouteKeyReady &&
            session.qqAvatarChatType == selectedChatType &&
            [session.qqAvatarPeerUIN isEqualToString:selectedPeerUIN];
        BOOL c2cActivationAvailable = c2cRouteCapabilityReady &&
            session.qqAvatarChatType == 1;
        BOOL groupActivationAvailable = groupRouteCapabilityReady &&
            session.qqAvatarChatType == 2;
        BOOL activationAvailable = session.qqAvatarBindingKnown &&
            session.qqAvatarPeerUIN.length > 0 &&
            (c2cActivationAvailable || groupActivationAvailable);
        activationAvailableCount += activationAvailable;
        c2cActivationAvailableCount += activationAvailable &&
            c2cActivationAvailable;
        groupActivationAvailableCount += activationAvailable &&
            groupActivationAvailable;
        [items addObject:@{
            @"clientRecordID": session.clientRecordID,
            @"stableSessionPseudonym": session.stableSessionPseudonym,
            @"ordinal": @(ordinal++),
            @"avatarData": session.avatarIsPlaceholder ? [NSData data] :
                (session.avatarData ?: [NSData data]),
            @"nickname": session.nickname ?: @"",
            @"selected": @(selected),
            @"hasUnread": session.unreadStateKnown && session.hasUnread ?
                @YES : @NO,
            @"activationAvailable": @(activationAvailable)
        }];
        submittedSessions[session.clientRecordID] = session;
    }
    BOOL inventoryAvailable = self.qqLiveInventoryAvailable &&
        (sessions.count == 0 || items.count > 0);
    if (!inventoryAvailable) {
        [items removeAllObjects];
        [submittedSessions removeAllObjects];
        [self.sessionsByHandle removeAllObjects];
        self.recordIDsByServerHandle = @{};
    }
    if (self.liveDisplayHasCompletedPublication &&
        inventoryAvailable == self.lastCompletedLiveDisplayInventoryAvailable &&
        (!inventoryAvailable || self.sessionsByHandle.count == items.count) &&
        [items isEqualToArray:self.lastCompletedLiveDisplayItems]) {
        return;
    }
    self.liveDisplayPublicationRevision += 1;
    uint64_t publicationRevision = self.liveDisplayPublicationRevision;
    uint64_t inventoryRevision = self.qqDisplayInventoryRevision;
    NSString *generation = [self.processGeneration copy];
    NSString *pseudonymKeyID =
        [self.qqPseudonymKeyMaterial.keyID copy];
    NSArray<NSDictionary<NSString *, id> *> *submittedItems = [items copy];
    NSUInteger submittedActivationAvailableCount =
        activationAvailableCount;
    NSUInteger submittedC2CActivationAvailableCount =
        c2cActivationAvailableCount;
    NSUInteger submittedGroupActivationAvailableCount =
        groupActivationAvailableCount;
    BOOL submittedRouteCapabilityReady = routeCapabilityReady;
    BOOL submittedC2CRouteCapabilityReady = c2cRouteCapabilityReady;
    BOOL submittedGroupRouteCapabilityReady = groupRouteCapabilityReady;
    NSDictionary<NSString *, MFPlatformQuickReplySession *> *capturedSessions =
        [submittedSessions copy];
    uint64_t connectionRevision = self.clientConnectionRevision;
    self.publishInFlight = YES;
    self.liveDisplayHasCompletedPublication = NO;
    __weak typeof(self) weakSelf = self;
    [MFPlatformQuickReplyTransport
        publishLiveDisplayItems:submittedItems
        pseudonymKeyID:self.qqPseudonymKeyMaterial.keyID
        revision:publicationRevision
        inventoryAvailable:inventoryAvailable
        completion:^(BOOL accepted,
                     NSArray<NSDictionary<NSString *, NSString *> *> *mappings,
                     NSString *reasonCode) {
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil) {
            return;
        }
        if (accepted && strongSelf.clientConnectionRevision == connectionRevision) {
            [strongSelf rememberServerHandleMappings:mappings];
        }
        BOOL current = accepted &&
            strongSelf.clientConnectionRevision == connectionRevision &&
            [strongSelf.processGeneration isEqualToString:generation] &&
            [strongSelf.qqPseudonymKeyMaterial.keyID
                isEqualToString:pseudonymKeyID] &&
            strongSelf.qqDisplayInventoryRevision == inventoryRevision &&
            strongSelf.liveDisplayPublicationRevision == publicationRevision &&
            mappings.count == submittedItems.count;
        NSMutableDictionary<NSString *, NSString *> *handlesByRecordID =
            [NSMutableDictionary dictionary];
        for (NSDictionary<NSString *, NSString *> *mapping in mappings) {
            NSString *recordID = mapping[@"clientRecordID"];
            NSString *handle = mapping[@"opaqueHandle"];
            if (recordID.length != 36 || handle.length != 36 ||
                handlesByRecordID[recordID] != nil) {
                current = NO;
                break;
            }
            handlesByRecordID[recordID] = handle;
        }
        if (current) {
            NSMutableDictionary<NSString *, MFPlatformQuickReplySession *> *
                nextSessionsByHandle = [NSMutableDictionary dictionary];
            for (NSString *recordID in capturedSessions) {
                MFPlatformQuickReplySession *captured =
                    capturedSessions[recordID];
                MFPlatformQuickReplySession *live =
                    strongSelf.sessionsByIdentity[recordID];
                NSString *handle = handlesByRecordID[recordID];
                if (live != captured ||
                    live.qqDisplayInventoryRevision != inventoryRevision ||
                    handle.length != 36) {
                    current = NO;
                    break;
                }
                live.opaqueHandle = handle;
                nextSessionsByHandle[handle] = live;
            }
            if (current) {
                strongSelf.sessionsByHandle = nextSessionsByHandle;
            }
        }
        if (current) {
            strongSelf.lastCompletedLiveDisplayItems = submittedItems;
            strongSelf.liveDisplayHasCompletedPublication = YES;
            strongSelf.lastCompletedLiveDisplayInventoryAvailable = inventoryAvailable;
        }
        strongSelf.publishInFlight = NO;
        BOOL republish = strongSelf.publishPending;
        strongSelf.publishPending = NO;
        NSLog(@"[MeiFlow] qq-live-display event=publish-completed revision=%llu items=%lu mappings=%lu accepted=%d current=%d reason=%@ routeCapabilityReady=%d c2cRouteCapabilityReady=%d groupRouteCapabilityReady=%d activationAvailableCount=%lu c2cActivationAvailableCount=%lu groupActivationAvailableCount=%lu selectedChatTypeSupported=%d identityLogged=0 avatarBytesLogged=0",
              (unsigned long long)publicationRevision,
              (unsigned long)submittedItems.count,
              (unsigned long)mappings.count, accepted, current,
              reasonCode ?: @"unknown", submittedRouteCapabilityReady,
              submittedC2CRouteCapabilityReady,
              submittedGroupRouteCapabilityReady,
              (unsigned long)submittedActivationAvailableCount,
              (unsigned long)submittedC2CActivationAvailableCount,
              (unsigned long)submittedGroupActivationAvailableCount,
              selectedChatTypeSupported);
        if (republish) {
            [strongSelf publishQQLiveDisplaySessions];
        }
    }];
}

- (void)clientConnectionDidChange:(NSNotification *)notification {
    if ([notification.userInfo[@"initialConnection"] boolValue] && self.publishInFlight) return;
    self.clientConnectionRevision += 1;
    self.lastCompletedPublicationRecords = nil;
    self.liveDisplayHasCompletedPublication = NO;
    [self.sessionsByHandle removeAllObjects];
    self.recordIDsByServerHandle = @{};
    for (MFPlatformQuickReplySession *session in self.sessionsByIdentity.allValues) session.opaqueHandle = nil;
    [self publishSessions];
}

// Douyin's own container; the restore / save in +Live.inc go through here.
- (NSURL *)douyinInventoryCacheDirectory {
    return MFDouyinInventoryCacheDefaultDirectory();
}

- (void)publishSessions {
    if (self.platform == MFQuickReplyPlatformQQ) {
        [self publishQQLiveDisplaySessions];
        return;
    }
    if (self.platform == MFQuickReplyPlatformDouyin) {
        [self publishDouyinLiveDisplaySessions];
        return;
    }
    if (self.publishInFlight || self.unreadDeltaInFlight) {
        self.publishPending = YES;
        return;
    }
    if (self.sessionsByIdentity.count == 0) {
        return;
    }
    NSArray<MFPlatformQuickReplySession *> *sessions =
        [self.sessionsByIdentity.allValues
            sortedArrayUsingComparator:^NSComparisonResult(
                MFPlatformQuickReplySession *left,
                MFPlatformQuickReplySession *right) {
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
    NSMutableArray<MFPlatformQuickReplySession *> *publishedSessions = [NSMutableArray array];
    for (MFPlatformQuickReplySession *session in sessions) {
        if (session.avatarData.length == 0) {
            continue;
        }
        [publishedSessions addObject:session];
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
    uint64_t connectionRevision = self.clientConnectionRevision;
    self.publishInFlight = YES;
    // The server may apply this publication even if its reply is lost.
    self.lastCompletedPublicationRecords = nil;
    __weak typeof(self) weakSelf = self;
    BOOL accepted = [MFPlatformQuickReplyTransport
        publishClientRecords:records
        completion:^(NSArray<NSDictionary<NSString *, id> *> *mappings) {
            typeof(self) strongSelf = weakSelf;
            if (strongSelf == nil) {
                return;
            }
            if (strongSelf.clientConnectionRevision == connectionRevision) {
                [strongSelf rememberServerHandleMappings:mappings];
            }
            BOOL complete = strongSelf.clientConnectionRevision == connectionRevision &&
                mappings.count == records.count;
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
            NSMutableDictionary *nextByHandle = [NSMutableDictionary dictionary];
            complete = complete && byRecordID.count == records.count;
            if (complete) for (MFPlatformQuickReplySession *session in publishedSessions) {
                NSString *handle = byRecordID[session.clientRecordID][@"opaqueHandle"];
                if (strongSelf.sessionsByIdentity[session.identity] != session ||
                    handle.length != 36 || nextByHandle[handle] != nil) {
                    complete = NO;
                    break;
                }
                nextByHandle[handle] = session;
            }
            NSUInteger avatarCacheRealCount = 0, publishedIndex = 0;
            if (complete) {
                strongSelf.sessionsByHandle = nextByHandle;
                for (MFPlatformQuickReplySession *session in publishedSessions) {
                    NSDictionary *mapping =
                        byRecordID[session.clientRecordID];
                    NSString *handle = mapping[@"opaqueHandle"];
                    BOOL avatarCacheReal =
                        [mapping[@"avatarCacheReal"] boolValue];
                    session.opaqueHandle = handle;
                    NSDictionary *sentRecord = records[publishedIndex++];
                    if (session.unreadStateKnown &&
                        session.hasUnread == [sentRecord[@"hasUnread"] boolValue]) {
                        session.unreadPublicationDirty = NO;
                    }
                    session.avatarCacheReal = avatarCacheReal;
                    avatarCacheRealCount += avatarCacheReal;
                    // Cache acknowledgement describes the displayed fallback.
                    // It must not cancel or exhaust this process's native load.
                }
            }
            if (complete) {
                strongSelf.lastCompletedPublicationRecords = [records copy];
                for (MFPlatformQuickReplySession *session in publishedSessions) {
                    if (session.avatarIsPlaceholder) {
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
            if (strongSelf.unreadDeltaPending) {
                strongSelf.unreadDeltaPending = NO;
                [strongSelf scheduleUnreadDiagnosticForSource:@"pending-event"];
            }
        }];
    if (!accepted) {
        self.publishInFlight = NO;
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=publish-rejected platform=%@ records=%lu synchronous=1 identityLogged=0 avatarBytesLogged=0",
              self.platformIdentifier, (unsigned long)records.count);
    }
}

#include "MFQuickReplyActivationPipeline.inc"
#pragma clang diagnostic pop
@end
