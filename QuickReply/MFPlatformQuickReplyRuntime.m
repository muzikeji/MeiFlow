#import "MFPlatformQuickReplyRuntime.h"

#import "MFPlatformQuickReplyTransport.h"
#import "MFPlatformConversationABIDiagnosticProbe.h"
#import "MFABIContractMetadata.h"
#import "MFABICapabilityResolver.h"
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
// Observed QQ global recent-contact service. Candidate 105 only invokes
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
static NSString * const MFObservedQQGroupRemoteNotificationHandlerClass =
    @"GroupRemoteNotificationHandler";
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
static NSUInteger const MFQQProductionMaximumConcurrentAvatarLoads = 4;
static NSUInteger const MFObservedQQAvatarDiagnosticMaximumEvents = 128;
static NSUInteger const MFObservedQQLiveHookLogLimit = 8;
static NSUInteger const MFObservedDouyinBootstrapMaximumAttempts = 10;
static NSTimeInterval const MFObservedActivationDeadlineSeconds = 2.0;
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

static void MFPlatformABI189AddContractRow(
    NSMutableArray<NSDictionary<NSString *, id> *> *rows,
    NSString *phase,
    NSString *gate,
    NSString *className,
    NSString *selectorName,
    BOOL classMethod,
    NSString *ownerName,
    NSString *types,
    NSUInteger argumentCount,
    NSString *imageName,
    NSNumber *offset
) {
    [rows addObject:@{
        @"phase": phase,
        @"gate": gate,
        @"class": className,
        @"selector": selectorName,
        @"classMethod": @(classMethod),
        @"owner": ownerName,
        @"types": types,
        @"arguments": @(argumentCount),
        @"image": imageName,
        @"offset": offset
    }];
}

static void MFPlatformABI189AddClassRow(
    NSMutableArray<NSDictionary<NSString *, id> *> *rows,
    NSString *phase,
    NSString *gate,
    NSString *className
) {
    [rows addObject:@{
        @"phase": phase,
        @"gate": gate,
        @"class": className,
        @"classOnly": @YES
    }];
}

NSArray<NSDictionary<NSString *, id> *> *
MFPlatformABI189ExpectedContracts(MFQuickReplyPlatform platform) {
    NSMutableArray<NSDictionary<NSString *, id> *> *rows =
        [NSMutableArray array];
    if (platform == MFQuickReplyPlatformQQ) {
        MFPlatformABI189AddContractRow(rows, @"qq-list", @"qq-list-part", MFObservedQQRecentControllerClass, @"msgListViewPart", NO, MFObservedQQRecentControllerClass, @"@16@0:8", 2, @"QQ", @(MFObservedQQListPartOffset));
        MFPlatformABI189AddContractRow(rows, @"qq-list", @"qq-list-part-view", MFObservedQQListPartClass, @"view", NO, MFObservedQQListPartClass, @"@16@0:8", 2, @"QQ", @(MFObservedQQListPartViewOffset));
        MFPlatformABI189AddContractRow(rows, @"qq-list", @"qq-list-raw-data", MFObservedQQListPartClass, @"sessionRawData", NO, MFObservedQQListPartClass, @"@16@0:8", 2, @"QQ", @(MFObservedQQSessionRawDataOffset));
        MFPlatformABI189AddContractRow(rows, @"qq-list", @"qq-list-index-map", MFObservedQQListPartClass, @"sessionIndexMap", NO, MFObservedQQListPartClass, @"@16@0:8", 2, @"QQ", @(MFObservedQQSessionIndexMapOffset));
        MFPlatformABI189AddContractRow(rows, @"qq-contact", @"qq-contact-id", MFObservedQQCurrentContactClass, @"id", NO, MFObservedQQCurrentContactClass, @"@16@0:8", 2, @"QQ", @(MFObservedQQCurrentIDOffset));
        MFPlatformABI189AddContractRow(rows, @"qq-contact", @"qq-contact-contact-id", MFObservedQQCurrentContactClass, @"contactId", NO, MFObservedQQCurrentContactClass, @"Q16@0:8", 2, @"QQ", @(MFObservedQQCurrentContactIDOffset));
        MFPlatformABI189AddContractRow(rows, @"qq-contact", @"qq-contact-diff-identifier", MFObservedQQCurrentContactClass, @"diffIdentifier", NO, MFObservedQQCurrentContactClass, @"@16@0:8", 2, @"QQ", @(MFObservedQQCurrentDiffIdentifierOffset));
        MFPlatformABI189AddContractRow(rows, @"qq-contact", @"qq-contact-chat-type", MFObservedQQCurrentContactClass, @"chatType", NO, MFObservedQQCurrentContactClass, @"i16@0:8", 2, @"QQ", @(MFObservedQQCurrentChatTypeOffset));
        MFPlatformABI189AddContractRow(rows, @"qq-contact", @"qq-contact-session-type", MFObservedQQCurrentContactClass, @"sessionType", NO, MFObservedQQCurrentContactClass, @"I16@0:8", 2, @"QQ", @(MFObservedQQCurrentSessionTypeOffset));
        MFPlatformABI189AddContractRow(rows, @"qq-contact", @"qq-contact-peer-uid", MFObservedQQCurrentContactClass, @"peerUid", NO, MFObservedQQCurrentContactClass, @"@16@0:8", 2, @"QQ", @(MFObservedQQCurrentPeerUIDOffset));
        MFPlatformABI189AddContractRow(rows, @"qq-contact", @"qq-contact-peer-uin-signed", MFObservedQQCurrentContactClass, @"peerUin", NO, MFObservedQQCurrentContactClass, @"q16@0:8", 2, @"QQ", @(MFObservedQQCurrentPeerUINOffset));
        MFPlatformABI189AddContractRow(rows, @"qq-contact", @"qq-contact-peer-uin-unsigned", MFObservedQQCurrentContactClass, @"peerUin", NO, MFObservedQQCurrentContactClass, @"Q16@0:8", 2, @"QQ", @(MFObservedQQCurrentPeerUINOffset));
        MFPlatformABI189AddContractRow(rows, @"qq-contact", @"qq-contact-peer-name", MFObservedQQCurrentContactClass, @"peerName", NO, MFObservedQQCurrentContactClass, @"@16@0:8", 2, @"QQ", @(MFObservedQQCurrentPeerNameOffset));
        MFPlatformABI189AddContractRow(rows, @"qq-contact", @"qq-contact-avatar-url", MFObservedQQCurrentContactClass, @"avatarUrl", NO, MFObservedQQCurrentContactClass, @"@16@0:8", 2, @"QQ", @(MFObservedQQCurrentAvatarURLOffset));
        MFPlatformABI189AddContractRow(rows, @"qq-contact", @"qq-contact-avatar-path", MFObservedQQCurrentContactClass, @"avatarPath", NO, MFObservedQQCurrentContactClass, @"@16@0:8", 2, @"QQ", @(MFObservedQQCurrentAvatarPathOffset));
        MFPlatformABI189AddContractRow(rows, @"qq-contact", @"qq-contact-unread-count", MFObservedQQCurrentContactClass, @"unreadCnt", NO, MFObservedQQCurrentContactClass, @"q16@0:8", 2, @"QQ", @(MFObservedQQUnreadCountOffset));
        MFPlatformABI189AddContractRow(rows, @"qq-recent-service", @"qq-current-wrapper-session", MFObservedQQKernelWrapperClass, @"currentActiveWrapperSession", YES, MFObservedQQKernelWrapperClass, @"@16@0:8", 2, @"QQ", @(MFObservedQQCurrentWrapperSessionOffset));
        MFPlatformABI189AddContractRow(rows, @"qq-recent-service", @"qq-recent-contact-service", MFObservedQQWrapperSessionClass, @"getRecentContactService", NO, MFObservedQQWrapperSessionClass, @"@16@0:8", 2, @"QQ", @(MFObservedQQRecentServiceOffset));
        MFPlatformABI189AddContractRow(rows, @"qq-recent-service", @"qq-recent-add-listener", MFObservedQQRecentServiceClass, @"addKernelRecentContactListener:", NO, MFObservedQQRecentServiceClass, @"Q24@0:8@16", 3, @"QQ", @(MFObservedQQRecentAddListenerOffset));
        MFPlatformABI189AddContractRow(rows, @"qq-avatar", @"qq-avatar-list-bind", MFObservedQQProAvatarViewClass, @"msgListCellSetDataWithPeerUin:chatType:", NO, MFObservedQQProAvatarViewClass, @"v28@0:8@16i24", 4, @"QQ", @(MFObservedQQProAvatarListBindOffset));
        MFPlatformABI189AddContractRow(rows, @"qq-avatar", @"qq-avatar-view-load", MFObservedQQProAvatarViewClass, @"loadAvatarWithIdentity:type:sceneId:size:shape:param:", NO, MFObservedQQProAvatarViewClass, @"v64@0:8@16q24q32q40q48@56", 8, @"QQ", @(MFObservedQQProAvatarLoadOffset));
        MFPlatformABI189AddContractRow(rows, @"qq-avatar", @"qq-avatar-shown-image", MFObservedQQProAvatarViewClass, @"getShowedImage", NO, MFObservedQQProAvatarViewClass, @"@16@0:8", 2, @"QQ", @(MFObservedQQProAvatarGetImageOffset));
        MFPlatformABI189AddContractRow(rows, @"qq-avatar", @"qq-avatar-memory", MFObservedQQProAvatarServiceClass, @"loadAvatarImageInMemoryWithIdentity:type:size:shape:", YES, MFObservedQQProAvatarServiceClass, @"@48@0:8@16q24q32q40", 6, @"QQ", @(MFObservedQQProAvatarMemoryOffset));
        MFPlatformABI189AddContractRow(rows, @"qq-avatar", @"qq-avatar-async-load", MFObservedQQProAvatarServiceClass, @"loadAvatarImageWithIdentity:type:size:shape:completeBlock:", YES, MFObservedQQProAvatarServiceClass, @"@56@0:8@16q24q32q40@?48", 7, @"QQ", @(MFObservedQQProAvatarAsyncLoadOffset));
        MFPlatformABI189AddContractRow(rows, @"qq-avatar", @"qq-avatar-path", MFObservedQQProAvatarServiceClass, @"getAvatarPathWithIdentity:type:size:shape:", YES, MFObservedQQProAvatarServiceClass, @"@48@0:8@16q24q32q40", 6, @"QQ", @(MFObservedQQProAvatarPathOffset));
        MFPlatformABI189AddContractRow(rows, @"qq-aio", @"qq-aio-context", MFObservedQQControllerOwner, @"getAIOChatContext", NO, MFObservedQQControllerOwner, @"@16@0:8", 2, @"QQ", @(MFObservedQQContextOffset));
        MFPlatformABI189AddContractRow(rows, @"qq-aio", @"qq-aio-chat-type", MFObservedQQContextClass, @"chatType", NO, MFObservedQQContextClass, @"i16@0:8", 2, @"QQ", @(MFObservedQQChatTypeOffset));
        MFPlatformABI189AddContractRow(rows, @"qq-aio", @"qq-aio-peer-uid", MFObservedQQContextClass, @"peerUid", NO, MFObservedQQContextClass, @"@16@0:8", 2, @"QQ", @(MFObservedQQPeerUIDOffset));
        MFPlatformABI189AddContractRow(rows, @"qq-aio", @"qq-aio-peer-uin", MFObservedQQContextClass, @"peerUin", NO, MFObservedQQContextClass, @"@16@0:8", 2, @"QQ", @(MFObservedQQPeerUINOffset));
        return [rows copy];
    }
    if (platform != MFQuickReplyPlatformDouyin) {
        return @[];
    }

    MFPlatformABI189AddContractRow(rows, @"douyin-hooks", @"douyin-select-hook", MFObservedDouyinListController, @"adapter_tableView:didSelectRowAtIndexPath:isFromAvatar:", NO, MFObservedDouyinListController, @"v36@0:8@16@24B32", 5, @"AwemeCore", @(MFObservedDouyinSelectOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-hooks", @"douyin-set-chat-list-hook", MFObservedDouyinListController, @"setChatList:", NO, MFObservedDouyinListController, @"v24@0:8@16", 3, @"AwemeCore", @(MFObservedDouyinListSetChatListOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-hooks", @"douyin-chats-updated-legacy-hook", MFObservedDouyinGlobalChatManagerClass, @"p_notifyChatsUpdated:", NO, MFObservedDouyinGlobalChatManagerClass, @"v24@0:8@16", 3, @"AwemeCore", @(MFObservedDouyinChatsUpdatedLegacyOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-hooks", @"douyin-chats-updated-hook", MFObservedDouyinGlobalChatManagerClass, @"p_notifyChatsUpdated_new:", NO, MFObservedDouyinGlobalChatManagerClass, @"v24@0:8@16", 3, @"AwemeCore", @(MFObservedDouyinChatsUpdatedOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-hooks", @"douyin-did-load-all-hook", MFObservedDouyinGlobalChatManagerClass, @"conversationDataSource:didLoadAllConversations:", NO, MFObservedDouyinGlobalChatManagerClass, @"v32@0:8@16@24", 4, @"AwemeCore", @(MFObservedDouyinDidLoadAllOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-bootstrap", @"douyin-core-factory", MFObservedDouyinCoreFactoryClass, @"sharedInstance", YES, MFObservedDouyinCoreFactoryClass, @"@16@0:8", 2, @"AwemeCore", @(MFObservedDouyinCoreFactorySharedOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-bootstrap", @"douyin-global-manager", MFObservedDouyinCoreFactoryClass, @"chatDataManager", NO, MFObservedDouyinCoreFactoryClass, @"@16@0:8", 2, @"AwemeCore", @(MFObservedDouyinGlobalChatManagerOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-bootstrap", @"douyin-global-chat-dictionary", MFObservedDouyinGlobalChatManagerClass, @"chatDict", NO, MFObservedDouyinGlobalChatManagerClass, @"@16@0:8", 2, @"AwemeCore", @(MFObservedDouyinGlobalChatDictionaryOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-bootstrap", @"douyin-load-sessions", MFObservedDouyinGlobalChatManagerClass, @"loadSessions", NO, MFObservedDouyinGlobalChatManagerClass, @"v16@0:8", 2, @"AwemeCore", @(MFObservedDouyinLoadSessionsOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-inventory", @"douyin-chat-list", MFObservedDouyinListController, @"chatList", NO, MFObservedDouyinListController, @"@16@0:8", 2, @"AwemeCore", @(MFObservedDouyinChatListOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-inventory", @"douyin-model-conversation", MFObservedDouyinChatModelClass, @"conversation", NO, MFObservedDouyinChatModelClass, @"@16@0:8", 2, @"AwemeCore", @(MFObservedDouyinConversationOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-inventory", @"douyin-model-session-id", MFObservedDouyinChatModelClass, @"sessionId", NO, MFObservedDouyinChatModelClass, @"@16@0:8", 2, @"AwemeCore", @(MFObservedDouyinSessionIDOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-inventory", @"douyin-model-type", MFObservedDouyinChatModelClass, @"type", NO, MFObservedDouyinChatModelClass, @"q16@0:8", 2, @"AwemeCore", @(MFObservedDouyinModelTypeOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-inventory", @"douyin-model-service-type", MFObservedDouyinChatModelClass, @"serviceType", NO, MFObservedDouyinChatModelClass, @"q16@0:8", 2, @"AwemeCore", @(MFObservedDouyinServiceTypeOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-inventory", @"douyin-model-from-im", MFObservedDouyinChatModelClass, @"isFromIMSDK", NO, MFObservedDouyinChatModelClass, @"B16@0:8", 2, @"AwemeCore", @(MFObservedDouyinIsFromIMSDKOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-inventory", @"douyin-model-ds-avatar-image", MFObservedDouyinChatModelClass, @"dsAvatarImage", NO, MFObservedDouyinChatModelClass, @"@16@0:8", 2, @"AwemeCore", @(MFObservedDouyinDSAvatarImageOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-inventory", @"douyin-model-avatar-image", MFObservedDouyinChatModelClass, @"avatarImage", NO, MFObservedDouyinChatModelClass, @"@16@0:8", 2, @"AwemeCore", @(MFObservedDouyinAvatarImageOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-inventory", @"douyin-model-avatar", MFObservedDouyinChatModelClass, @"avatar", NO, MFObservedDouyinChatModelClass, @"@16@0:8", 2, @"AwemeCore", @(MFObservedDouyinAvatarOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-inventory", @"douyin-model-avatar-for-kvo", MFObservedDouyinChatModelClass, @"avatarForKVO", NO, MFObservedDouyinChatModelClass, @"@16@0:8", 2, @"AwemeCore", @(MFObservedDouyinAvatarForKVOOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-inventory", @"douyin-model-avatar-url-model", MFObservedDouyinChatModelClass, @"avatarURLModel", NO, MFObservedDouyinChatModelClass, @"@16@0:8", 2, @"AwemeCore", @(MFObservedDouyinAvatarURLModelOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-inventory", @"douyin-model-secondary-avatar-url-model", MFObservedDouyinChatModelClass, @"secondaryAvatarURLModel", NO, MFObservedDouyinChatModelClass, @"@16@0:8", 2, @"AwemeCore", @(MFObservedDouyinSecondaryAvatarURLModelOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-inventory", @"douyin-model-avatar-icon-url-model", MFObservedDouyinChatModelClass, @"avatarIconURLModel", NO, MFObservedDouyinChatModelClass, @"@16@0:8", 2, @"AwemeCore", @(MFObservedDouyinAvatarIconURLModelOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-inventory", @"douyin-model-customized-avatar-block", MFObservedDouyinChatModelClass, @"customizedAvatarGettingBlock", NO, MFObservedDouyinChatModelClass, @"@?16@0:8", 2, @"AwemeCore", @(MFObservedDouyinCustomizedAvatarBlockOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-inventory", @"douyin-model-unread-count", MFObservedDouyinChatModelClass, @"unreadCount", NO, MFObservedDouyinChatModelClass, @"q16@0:8", 2, @"AwemeCore", @(MFObservedDouyinUnreadCountOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-inventory", @"douyin-conversation-identifier", MFObservedDouyinConversationClass, @"identifier", NO, MFObservedDouyinConversationClass, @"@16@0:8", 2, @"AwemeCore", @(MFObservedDouyinConversationIdentifierOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-inventory", @"douyin-conversation-short-id", MFObservedDouyinConversationClass, @"shortID", NO, MFObservedDouyinConversationClass, @"@16@0:8", 2, @"AwemeCore", @(MFObservedDouyinConversationShortIDOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-inventory", @"douyin-conversation-type", MFObservedDouyinConversationClass, @"type", NO, MFObservedDouyinConversationClass, @"Q16@0:8", 2, @"AwemeCore", @(MFObservedDouyinConversationTypeOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-inventory", @"douyin-conversation-sort-order", MFObservedDouyinConversationClass, @"sortOrder", NO, MFObservedDouyinConversationClass, @"q16@0:8", 2, @"AwemeCore", @(MFObservedDouyinConversationSortOrderOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-inventory", @"douyin-conversation-name", MFObservedDouyinConversationClass, @"name", NO, MFObservedDouyinConversationClass, @"@16@0:8", 2, @"AwemeCore", @(MFObservedDouyinConversationNameOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-inventory", @"douyin-conversation-icon", MFObservedDouyinConversationClass, @"icon", NO, MFObservedDouyinConversationClass, @"@16@0:8", 2, @"AwemeCore", @(MFObservedDouyinConversationIconOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-base", @"douyin-base-shared", MFObservedDouyinBaseDataControllerClass, @"sharedInstance", YES, MFObservedDouyinBaseDataControllerClass, @"@16@0:8", 2, @"AwemeCore", @(MFObservedDouyinBaseDataControllerSharedOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-base", @"douyin-base-create-children", MFObservedDouyinBaseDataControllerClass, @"createChildDataControllersIfNeeded", NO, MFObservedDouyinBaseDataControllerClass, @"v16@0:8", 2, @"AwemeCore", @(MFObservedDouyinBaseCreateChildrenOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-base", @"douyin-base-setup", MFObservedDouyinBaseDataControllerClass, @"setupIMDataWithContext:", NO, MFObservedDouyinBaseDataControllerClass, @"v24@0:8@16", 3, @"AwemeCore", @(MFObservedDouyinBaseSetupIMDataOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-base", @"douyin-base-has-more", MFObservedDouyinBaseDataControllerClass, @"hasMoreChat", NO, MFObservedDouyinBaseDataControllerClass, @"B16@0:8", 2, @"AwemeCore", @(MFObservedDouyinBaseHasMoreChatOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-base", @"douyin-base-load-remaining", MFObservedDouyinBaseDataControllerClass, @"loadRemainingChatListWithCompletion:", NO, MFObservedDouyinBaseDataControllerClass, @"v24@0:8@?16", 3, @"AwemeCore", @(MFObservedDouyinBaseLoadRemainingOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-base", @"douyin-base-chat-array", MFObservedDouyinBaseDataControllerClass, @"chatArray", NO, MFObservedDouyinBaseDataControllerClass, @"@16@0:8", 2, @"AwemeCore", @(MFObservedDouyinBaseChatArrayOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-base", @"douyin-base-chat-dictionary", MFObservedDouyinBaseDataControllerClass, @"chatDict", NO, MFObservedDouyinBaseDataControllerClass, @"@16@0:8", 2, @"AwemeCore", @(MFObservedDouyinBaseChatDictionaryOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-base", @"douyin-base-finished-first-page", MFObservedDouyinBaseDataControllerClass, @"isFinishedLoadFirstPageData", NO, MFObservedDouyinBaseDataControllerClass, @"B16@0:8", 2, @"AwemeCore", @(MFObservedDouyinBaseFinishedFirstPageOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-base", @"douyin-base-chat-data-controller", MFObservedDouyinBaseDataControllerClass, @"chatDataController", NO, MFObservedDouyinBaseDataControllerClass, @"@16@0:8", 2, @"AwemeCore", @(MFObservedDouyinBaseChatDataControllerOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-refactor", @"douyin-refactor-load-remaining", MFObservedDouyinRefactorDataControllerClass, @"loadRemainingChatListWithCompletion:", NO, MFObservedDouyinRefactorDataControllerClass, @"v24@0:8@?16", 3, @"AwemeCore", @(MFObservedDouyinRefactorLoadOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-refactor", @"douyin-refactor-has-more", MFObservedDouyinRefactorDataControllerClass, @"hasMore", NO, MFObservedDouyinRefactorDataControllerClass, @"B16@0:8", 2, @"AwemeCore", @(MFObservedDouyinRefactorHasMoreOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-refactor", @"douyin-refactor-has-more-remote", MFObservedDouyinRefactorDataControllerClass, @"hasMoreRemoteChat", NO, MFObservedDouyinRefactorDataControllerClass, @"B16@0:8", 2, @"AwemeCore", @(MFObservedDouyinRefactorHasMoreRemoteOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-refactor", @"douyin-refactor-chat-count", MFObservedDouyinRefactorDataControllerClass, @"chatCount", NO, MFObservedDouyinRefactorDataControllerClass, @"q16@0:8", 2, @"AwemeCore", @(MFObservedDouyinRefactorChatCountOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-refactor", @"douyin-refactor-chat-data-manager", MFObservedDouyinRefactorDataControllerClass, @"chatDataManager", NO, MFObservedDouyinRefactorDataControllerClass, @"@16@0:8", 2, @"AwemeCore", @(MFObservedDouyinRefactorChatDataManagerOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-refactor", @"douyin-refactor-config", MFObservedDouyinRefactorDataControllerClass, @"config", NO, MFObservedDouyinRefactorDataControllerClass, @"@16@0:8", 2, @"AwemeCore", @(MFObservedDouyinRefactorConfigOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-route", @"douyin-convert-chat-model", MFObservedDouyinConversationUtilClass, @"awe_convertToChatModel:", YES, MFObservedDouyinConversationUtilClass, @"@24@0:8@16", 3, @"AwemeCore", @(MFObservedDouyinConvertChatModelOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-route", @"douyin-high-level-transfer", MFObservedDouyinHighLevelTransferClass, @"transferToMessageVCWithConversationID:conversationType:fromVC:extension:completion:", YES, MFObservedDouyinHighLevelTransferClass, @"v56@0:8@16Q24@32@40@?48", 7, @"AwemeCore", @(MFObservedDouyinHighLevelTransferOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-settled", @"douyin-message-conversation-id", MFObservedDouyinMessageController, @"msg_conversationID", NO, MFObservedDouyinMessageController, @"@16@0:8", 2, @"AwemeCore", @(MFObservedDouyinConversationIDOffset));
    MFPlatformABI189AddContractRow(rows, @"douyin-settled", @"douyin-message-conversation-short-id", MFObservedDouyinMessageController, @"msg_conversationShortID", NO, MFObservedDouyinMessageController, @"@16@0:8", 2, @"AwemeCore", @(MFObservedDouyinShortIDOffset));
    MFPlatformABI189AddClassRow(rows, @"douyin-settled", @"douyin-message-base-class", MFObservedDouyinChatController);
    MFPlatformABI189AddClassRow(rows, @"douyin-settled", @"douyin-message-list-class", MFObservedDouyinMessageController);
    return [rows copy];
}

typedef void (*MFObservedViewDidAppearIMP)(id, SEL, BOOL);
typedef void (*MFObservedViewWillAppearIMP)(id, SEL, BOOL);
typedef void (*MFObservedQQCollectionSelectIMP)(id, SEL, id, id);
typedef void (*MFObservedQQAvatarListBindIMP)(id, SEL, id, int);
typedef void (*MFObservedQQAvatarLoadIMP)(id, SEL, id, int64_t, int64_t,
                                          int64_t, int64_t, id);
typedef void (*MFObservedDouyinSelectIMP)(id, SEL, id, id, BOOL);
typedef void (*MFObservedObjectEventIMP)(id, SEL, id);
typedef void (*MFObservedTwoObjectEventIMP)(id, SEL, id, id);
typedef void (*MFQQGroupRemoteNotificationOpenIMP)(
    Class, SEL, BOOL, id, uint64_t, BOOL, id, id);
typedef void (*MFQQGroupHighLevelRouteIMP)(
    Class, SEL, id, uint64_t, BOOL, id, id);

static MFObservedViewDidAppearIMP MFObservedOriginalViewDidAppear;
static MFObservedViewWillAppearIMP MFObservedOriginalViewWillAppear;
static MFObservedQQCollectionSelectIMP MFObservedOriginalQQCollectionSelect;
static MFObservedQQAvatarListBindIMP MFObservedOriginalQQAvatarListBind;
static MFObservedQQAvatarLoadIMP MFObservedOriginalQQAvatarLoad;
static IMP MFObservedQQAvatarGetImageImplementation;
static MFObservedDouyinSelectIMP MFObservedOriginalDouyinSelect;
static MFObservedObjectEventIMP MFObservedOriginalDouyinListSetChatList;
static MFObservedObjectEventIMP MFObservedOriginalDouyinChatsUpdatedLegacy;
static MFObservedObjectEventIMP MFObservedOriginalDouyinChatsUpdated;
static MFObservedTwoObjectEventIMP MFObservedOriginalDouyinDidLoadAll;
static MFQQGroupRemoteNotificationOpenIMP
    MFObservedOriginalQQGroupRemoteNotificationOpen;
static BOOL MFObservedQQCollectionSelectAdmission;
static BOOL MFObservedQQAvatarListBindAdmission;
static BOOL MFObservedQQAvatarLoadAdmission;
static BOOL MFObservedQQAvatarGetImageAdmission;
static BOOL MFObservedDouyinSelectAdmission;
static BOOL MFObservedDouyinListUpdateAdmission;
static BOOL MFObservedDouyinChatsUpdatedLegacyAdmission;
static BOOL MFObservedDouyinChatsUpdatedAdmission;
static BOOL MFObservedDouyinDidLoadAllAdmission;
static BOOL MFObservedQQGroupRemoteNotificationOpenAdmission;
static BOOL MFObservedQQGroupRemoteNotificationInstallLogged;

static void MFObservedViewDidAppearHook(UIViewController *controller,
                                        SEL selector,
                                        BOOL animated);
static void MFObservedViewWillAppearHook(UIViewController *controller,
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
static const void *MFObservedQQAvatarProductionLoadKey =
    &MFObservedQQAvatarProductionLoadKey;
static const void *MFObservedQQAvatarNaturalBindingKey =
    &MFObservedQQAvatarNaturalBindingKey;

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
@property (nonatomic, assign) BOOL unreadStateKnown;
@property (nonatomic, assign) BOOL hasUnread;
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
- (void)scheduleDouyinVisibleSelectionReconcile;
- (BOOL)refreshQQInventoryFromController:(UIViewController *)controller;
- (BOOL)refreshQQLiveDisplayInventoryFromController:
    (UIViewController *)controller;
- (BOOL)installQQNotificationIdentityHandler;
- (void)publishQQLiveDisplaySessions;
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

static void MFObservedQQGroupRemoteNotificationOpenHook(
    Class receiver,
    SEL selector,
    BOOL isInGroupAssistant,
    id groupCode,
    uint64_t routeType,
    BOOL jumpGroupGuild,
    id bodyContent,
    id userInfo
) {
    MFPlatformQuickReplyRuntime *runtime =
        [MFPlatformQuickReplyRuntime sharedRuntime];
    uint64_t sequence = [runtime
        observeQQGroupRemoteNotificationInvocationWithIsInGroupAssistant:
            isInGroupAssistant
        groupCode:groupCode
        type:routeType
        jumpGroupGuild:jumpGroupGuild
        bodyContent:bodyContent
        userInfo:userInfo];
    BOOL originalReady =
        MFObservedOriginalQQGroupRemoteNotificationOpen != NULL;
    if (originalReady) {
        MFObservedOriginalQQGroupRemoteNotificationOpen(
            receiver, selector, isInGroupAssistant, groupCode, routeType,
            jumpGroupGuild, bodyContent, userInfo);
    }
    NSLog(@"[MeiFlow] qq-group-notification-parameter event=forwarded sequence=%llu originalForwarded=%d main=%d groupCodeValueLogged=0 identityLogged=0 payloadLogged=0 selectorInvokedByProbe=0 navigationMutated=0",
          (unsigned long long)sequence, originalReady,
          NSThread.isMainThread);
}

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

static BOOL MFQQDisplayDispatchMatches(id receiver,
                                       SEL selector,
                                       IMP implementation) {
    if (receiver == nil || selector == NULL || implementation == NULL) {
        return NO;
    }
    IMP dispatch = class_getMethodImplementation(
        object_getClass(receiver), selector);
    return MFObservedIMPMatches(dispatch, implementation);
}

static id MFQQDisplayInvokeObjectGetter(id receiver,
                                        Class expectedClass,
                                        SEL selector,
                                        IMP implementation) {
    if (expectedClass == Nil ||
        ![receiver isKindOfClass:expectedClass] ||
        !MFQQDisplayDispatchMatches(receiver, selector, implementation)) {
        return nil;
    }
    @try {
        return ((MFQQDisplayObjectGetterIMP)(void *)implementation)(
            receiver, selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static id MFQQDisplayInvokeClassObjectGetter(Class receiver,
                                             SEL selector,
                                             IMP implementation) {
    if (receiver == Nil || selector == NULL || implementation == NULL ||
        !MFQQDisplayDispatchMatches(receiver, selector, implementation)) {
        return nil;
    }
    @try {
        return ((MFQQDisplayClassObjectGetterIMP)(void *)implementation)(
            receiver, selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static BOOL MFQQDisplayInvokeInt64(id receiver,
                                   Class expectedClass,
                                   SEL selector,
                                   IMP implementation,
                                   int64_t *valueOut) {
    if (valueOut == NULL || expectedClass == Nil ||
        ![receiver isKindOfClass:expectedClass] ||
        !MFQQDisplayDispatchMatches(receiver, selector, implementation)) {
        return NO;
    }
    @try {
        *valueOut = ((MFQQDisplayInt64GetterIMP)(void *)implementation)(
            receiver, selector);
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

static BOOL MFQQDisplayInvokeInt32(id receiver,
                                   Class expectedClass,
                                   SEL selector,
                                   IMP implementation,
                                   int32_t *valueOut) {
    if (valueOut == NULL || expectedClass == Nil ||
        ![receiver isKindOfClass:expectedClass] ||
        !MFQQDisplayDispatchMatches(receiver, selector, implementation)) {
        return NO;
    }
    @try {
        *valueOut = ((MFQQDisplayInt32GetterIMP)(void *)implementation)(
            receiver, selector);
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

static id MFQQDisplayInvokeAvatarValue(Class serviceClass,
                                       SEL selector,
                                       IMP implementation,
                                       id identity,
                                       int64_t type,
                                       int64_t size,
                                       int64_t shape) {
    if (serviceClass == Nil || identity == nil || selector == NULL ||
        implementation == NULL ||
        !MFQQDisplayDispatchMatches(serviceClass, selector, implementation)) {
        return nil;
    }
    @try {
        return ((MFQQDisplayAvatarValueIMP)(void *)implementation)(
            serviceClass, selector, identity, type, size, shape);
    } @catch (__unused NSException *exception) {
        return nil;
    }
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
    if ([imageName isEqualToString:@"AwemeCore"]) {
        NSString *expectedTypes = types == NULL ? @"" :
            [NSString stringWithUTF8String:types];
        return MFDouyinRuntimeCapabilityResolve(
            owner,
            selector,
            expectedTypes,
            imageName,
            @(offset),
            implementation,
            NULL);
    }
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

typedef struct {
    Method method;
    IMP implementation;
    BOOL methodPresent;
    BOOL directOwnerMatches;
    BOOL typeMatches;
    BOOL argumentCountMatches;
    BOOL imageMatches;
    BOOL dynamicContractReady;
} MFObservedDynamicMethodEvidence;

static MFObservedDynamicMethodEvidence
MFObservedCollectDynamicMethodEvidence(Class owner,
                                       SEL selector,
                                       const char *expectedTypes,
                                       unsigned int expectedArgumentCount,
                                       NSString *expectedImage) {
    MFObservedDynamicMethodEvidence evidence = {0};
    if (owner == Nil || selector == NULL || expectedTypes == NULL ||
        expectedImage.length == 0) {
        return evidence;
    }
    Method method = class_getInstanceMethod(owner, selector);
    const char *actualTypes = method == NULL ? NULL :
        method_getTypeEncoding(method);
    IMP implementation = method == NULL ? NULL :
        method_getImplementation(method);
    Dl_info info = {0};
    const void *normalized = implementation == NULL ? NULL :
        MFObservedNormalizedIMP(implementation);
    BOOL located = normalized != NULL && dladdr(normalized, &info) != 0 &&
        info.dli_fname != NULL && info.dli_fbase != NULL &&
        (uintptr_t)normalized >= (uintptr_t)info.dli_fbase;
    NSString *actualImage = located ?
        [[NSString stringWithUTF8String:info.dli_fname]
            lastPathComponent] : @"";
    evidence.method = method;
    evidence.implementation = implementation;
    evidence.methodPresent = method != NULL;
    evidence.directOwnerMatches = method != NULL &&
        MFObservedMethodOwner(owner, selector) == owner;
    evidence.typeMatches = actualTypes != NULL &&
        strcmp(actualTypes, expectedTypes) == 0;
    evidence.argumentCountMatches = method != NULL &&
        method_getNumberOfArguments(method) == expectedArgumentCount;
    evidence.imageMatches = located &&
        [actualImage isEqualToString:expectedImage];
    evidence.dynamicContractReady = evidence.methodPresent &&
        evidence.directOwnerMatches && evidence.typeMatches &&
        evidence.argumentCountMatches && evidence.imageMatches &&
        implementation != NULL;
    return evidence;
}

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
        peerUID = MFObservedStringFromValue(
            ((id (*)(id, SEL))(void *)peerUIDEvidence.implementation)(
                context, peerUIDSelector));
        peerUIN = MFObservedStringFromValue(
            ((id (*)(id, SEL))(void *)peerUINEvidence.implementation)(
                context, peerUINSelector));
        chatType = ((int (*)(id, SEL))(void *)
            chatTypeEvidence.implementation)(context, chatTypeSelector);
    } @catch (__unused NSException *exception) {
        return NO;
    }
    if (chatType < 0 || !MFObservedIdentityComponent(peerUID, 8) ||
        !MFObservedIdentityComponent(peerUIN, 8)) {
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

@implementation MFPlatformQuickReplyRuntime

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
            peerUID = MFObservedStringFromValue(
                ((id (*)(id, SEL))(void *)peerUIDEvidence.implementation)(
                    context, peerUIDSelector));
        } @catch (__unused NSException *exception) {
            peerUID = nil;
        }
    }
    BOOL peerUIDPresent = peerUID.length > 0;
    BOOL peerUIDComponentValid =
        MFObservedIdentityComponent(peerUID, 8);

    SEL peerUINSelector = NSSelectorFromString(@"peerUin");
    MFObservedDynamicMethodEvidence peerUINEvidence =
        MFObservedCollectDynamicMethodEvidence(
            contextExpectedClass, peerUINSelector, "@16@0:8", 2,
            @"QQ");
    NSString *peerUIN = nil;
    if (contextKindOfExpectedClass &&
        peerUINEvidence.dynamicContractReady) {
        @try {
            peerUIN = MFObservedStringFromValue(
                ((id (*)(id, SEL))(void *)peerUINEvidence.implementation)(
                    context, peerUINSelector));
        } @catch (__unused NSException *exception) {
            peerUIN = nil;
        }
    }
    BOOL peerUINPresent = peerUIN.length > 0;
    BOOL peerUINComponentValid =
        MFObservedIdentityComponent(peerUIN, 8);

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
    NSString *normalizedGroupCode = MFObservedStringFromValue(groupCode);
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
    if (self.platform != MFQuickReplyPlatformQQ ||
        MFObservedQQGroupRemoteNotificationOpenAdmission) {
        return;
    }
    Class owner = NSClassFromString(
        MFObservedQQGroupRemoteNotificationHandlerClass);
    Class metaClass = object_getClass(owner);
    SEL selector = NSSelectorFromString(
        @"openAIOWithIsInGroupAssistant:groupCode:type:jumpGroupGuild:bodyContent:userInfo:");
    MFObservedDynamicMethodEvidence evidence =
        MFObservedCollectDynamicMethodEvidence(
            metaClass, selector, "v56@0:8B16@20Q28B36@40@48", 8,
            @"QQ");
    if (!evidence.dynamicContractReady) {
        return;
    }
    MSHookMessageEx(metaClass, selector,
        (IMP)MFObservedQQGroupRemoteNotificationOpenHook,
        (IMP *)&MFObservedOriginalQQGroupRemoteNotificationOpen);
    Method installedMethod = class_getInstanceMethod(metaClass, selector);
    IMP installedImplementation = installedMethod == NULL ? NULL :
        method_getImplementation(installedMethod);
    MFObservedQQGroupRemoteNotificationOpenAdmission =
        MFObservedIMPMatches(
            (IMP)MFObservedOriginalQQGroupRemoteNotificationOpen,
            evidence.implementation) &&
        MFObservedIMPMatches(
            installedImplementation,
            (IMP)MFObservedQQGroupRemoteNotificationOpenHook);
    if (!MFObservedQQGroupRemoteNotificationInstallLogged) {
        MFObservedQQGroupRemoteNotificationInstallLogged = YES;
        NSLog(@"[MeiFlow] qq-group-notification-parameter event=installed owner=GroupRemoteNotificationHandler classMethod=1 methodPresent=%d directOwnerMatches=%d typeMatches=%d argumentCountMatches=%d imageMatches=%d admitted=%d expectedArguments=8 expectedTypes=v56@0:8B16@20Q28B36@40@48 versionRead=0 offsetGated=0 selectorInvokedByProbe=0 receiverRead=0 identityLogged=0 payloadLogged=0 navigationMutated=0",
              evidence.methodPresent, evidence.directOwnerMatches,
              evidence.typeMatches, evidence.argumentCountMatches,
              evidence.imageMatches,
              MFObservedQQGroupRemoteNotificationOpenAdmission);
    }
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
    BOOL notificationIdentityHandlerReady =
        self.platform != MFQuickReplyPlatformQQ ||
        [self installQQNotificationIdentityHandler];
    [NSNotificationCenter.defaultCenter
        addObserver:self
           selector:@selector(cancelAvatarLoadsForBackground:)
               name:UIApplicationDidEnterBackgroundNotification
             object:nil];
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
    Class baseController = UIViewController.class;
    if (MFObservedOriginalViewWillAppear == NULL) {
        MSHookMessageEx(baseController, @selector(viewWillAppear:),
            (IMP)MFObservedViewWillAppearHook,
            (IMP *)&MFObservedOriginalViewWillAppear);
    }
    if (MFObservedOriginalViewDidAppear == NULL) {
        MSHookMessageEx(baseController, @selector(viewDidAppear:),
            (IMP)MFObservedViewDidAppearHook,
            (IMP *)&MFObservedOriginalViewDidAppear);
    }
    BOOL complete = NO;
    if ([self.platformIdentifier isEqualToString:@"qq"]) {
        [self installQQGroupRemoteNotificationParameterProbeIfPossible];
        MFQQDisplayCapabilityRegistry *displayCapabilities =
            [MFQQDisplayCapabilityRegistry resolveCurrentRuntime];
        self.qqDisplayCapabilities = displayCapabilities;
        Class recentControllerClass = NSClassFromString(
            MFObservedQQRecentControllerClass);
        IMP listPartGetter = [displayCapabilities
            implementationForCapability:MFQQDisplayCapabilityListPart];
        BOOL listContract = recentControllerClass != Nil &&
            listPartGetter != NULL && displayCapabilities.inventoryReady &&
            displayCapabilities.identityReady;
        Class avatarViewClass = NSClassFromString(
            MFObservedQQProAvatarViewClass);
        SEL bindSelector = NSSelectorFromString(
            @"msgListCellSetDataWithPeerUin:chatType:");
        IMP bindImplementation = [displayCapabilities
            implementationForCapability:MFQQDisplayCapabilityAvatarListBind];
        BOOL bindContract = MFObservedQQAvatarListBindAdmission ||
            bindImplementation != NULL;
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
        IMP loadImplementation = [displayCapabilities
            implementationForCapability:MFQQDisplayCapabilityAvatarLoad];
        BOOL loadContract = MFObservedQQAvatarLoadAdmission ||
            loadImplementation != NULL;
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
        IMP getImageImplementation = [displayCapabilities
            implementationForCapability:MFQQDisplayCapabilityAvatarShownImage];
        BOOL getImageContract = getImageImplementation != NULL;
        MFObservedQQAvatarGetImageAdmission = getImageContract;
        MFObservedQQAvatarGetImageImplementation = getImageContract ?
            getImageImplementation : NULL;
        complete = listContract &&
            (displayCapabilities.localAvatarReady ||
             displayCapabilities.nativeAvatarReady) &&
            MFObservedQQAvatarListBindAdmission &&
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
        selectedNavigationTop != nil &&
        selectedNavigationTop.viewIfLoaded.window != nil &&
        selectedNavigation.topViewController == selectedNavigationTop;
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
            !session.nativeOrderKnown || session.avatarIsPlaceholder ||
            session.avatarData.length == 0 ||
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
            @"avatarData": session.avatarData,
            @"nickname": session.nickname ?: @"",
            @"selected": @(selected),
            @"hasUnread": session.unreadStateKnown && session.hasUnread ?
                @YES : @NO,
            @"activationAvailable": @(activationAvailable)
        }];
        submittedSessions[session.clientRecordID] = session;
    }
    if (self.liveDisplayHasCompletedPublication &&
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
    self.publishInFlight = YES;
    __weak typeof(self) weakSelf = self;
    [MFPlatformQuickReplyTransport
        publishLiveDisplayItems:submittedItems
        pseudonymKeyID:self.qqPseudonymKeyMaterial.keyID
        revision:publicationRevision
        completion:^(BOOL accepted,
                     NSArray<NSDictionary<NSString *, NSString *> *> *mappings,
                     NSString *reasonCode) {
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil) {
            return;
        }
        BOOL current = accepted &&
            [strongSelf.processGeneration isEqualToString:generation] &&
            [strongSelf.qqPseudonymKeyMaterial.keyID
                isEqualToString:pseudonymKeyID] &&
            strongSelf.qqDisplayInventoryRevision == inventoryRevision &&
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

- (void)publishSessions {
    if (self.platform == MFQuickReplyPlatformQQ) {
        [self publishQQLiveDisplaySessions];
        return;
    }
    if (self.publishInFlight) {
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
    for (MFPlatformQuickReplySession *session in sessions) {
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
                for (MFPlatformQuickReplySession *session in sessions) {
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
                                    MFPlatformQuickReplySession *candidate,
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
                for (MFPlatformQuickReplySession *session in sessions) {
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

#include "MFQuickReplyActivationPipeline.inc"
#pragma clang diagnostic pop

@end

static void MFObservedViewWillAppearHook(UIViewController *controller,
                                         SEL selector,
                                         BOOL animated) {
    if (MFObservedOriginalViewWillAppear != NULL) {
        MFObservedOriginalViewWillAppear(controller, selector, animated);
    }
    MFPlatformQuickReplyRuntime *runtime =
        [MFPlatformQuickReplyRuntime sharedRuntime];
    if (runtime.platform != MFQuickReplyPlatformQQ ||
        ![controller isKindOfClass:
            NSClassFromString(MFObservedQQRecentControllerClass)]) {
        return;
    }
    BOOL restored = [[MFGlobalDockActivationCoordinator sharedCoordinator]
        restoreOriginIfNavigationWillRevealRoot:
            controller.navigationController];
    if (!restored) {
        return;
    }
    [runtime publishQQLiveDisplaySessions];
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-return-origin-restored phase=before-list-appear selectedRepublished=1 identityLogged=0");
}

static void MFObservedViewDidAppearHook(UIViewController *controller,
                                        SEL selector,
                                        BOOL animated) {
    if (MFObservedOriginalViewDidAppear != NULL) {
        MFObservedOriginalViewDidAppear(controller, selector, animated);
    }
    MFPlatformQuickReplyRuntime *runtime =
        [MFPlatformQuickReplyRuntime sharedRuntime];
    [runtime observeControllerDidAppear:controller];
    [[MFPlatformConversationABIDiagnosticProbe sharedProbe]
        observeViewControllerDidAppear:controller];
    if (runtime.platform == MFQuickReplyPlatformQQ &&
        [controller isKindOfClass:
            NSClassFromString(MFObservedQQRecentControllerClass)]) {
        [runtime installQQGroupRemoteNotificationParameterProbeIfPossible];
        [[MFQQRemoteNotificationRoutePassiveProbe sharedProbe]
            installIfPossible];
    }
    if (runtime.platform == MFQuickReplyPlatformQQ) {
        [[MFQQRemoteNotificationRoutePassiveProbe sharedProbe]
            observeViewControllerDidAppear:controller];
    }
}

static void MFObservedQQCollectionSelectHook(id delegate,
                                              SEL selector,
                                              id collectionView,
                                              id indexPath) {
    if (MFObservedQQCollectionSelectAdmission &&
        [collectionView isKindOfClass:UICollectionView.class] &&
        [indexPath isKindOfClass:NSIndexPath.class]) {
        [[MFPlatformQuickReplyRuntime sharedRuntime]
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
    MFPlatformQuickReplyRuntime *probe =
        [MFPlatformQuickReplyRuntime sharedRuntime];
    BOOL observed = MFObservedQQAvatarListBindAdmission;
    MFQQInventoryRefreshDecision refreshDecision =
        MFQQInventoryRefreshDecisionMake(
            MFQQInventoryEventNaturalAvatarBind);
    BOOL diagnosticLogged = observed &&
        probe.qqAvatarDiagnosticBindCount < MFObservedQQLiveHookLogLimit;
    if (diagnosticLogged) {
        probe.qqAvatarDiagnosticBindCount += 1;
    }
    if (observed && refreshDecision.observeAvatarProvider) {
        [probe observeQQProductionAvatarNaturalBindForView:view
                                                   peerUIN:peerUIN
                                                  chatType:chatType];
    }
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
    if (observed && refreshDecision.scheduleFullReplacement) {
        [probe scheduleUnreadDiagnosticForSource:@"avatar-list-event"];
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
    MFPlatformQuickReplyRuntime *probe =
        [MFPlatformQuickReplyRuntime sharedRuntime];
    BOOL observed = MFObservedQQAvatarLoadAdmission;
    BOOL productionLoad = objc_getAssociatedObject(
        view, MFObservedQQAvatarProductionLoadKey) != nil;
    MFQQInventoryRefreshDecision refreshDecision =
        MFQQInventoryRefreshDecisionMake(productionLoad ?
            MFQQInventoryEventProductionAvatarLoad :
            MFQQInventoryEventNaturalAvatarLoad);
    BOOL diagnosticLogged = observed &&
        probe.qqAvatarDiagnosticLoadCount < MFObservedQQLiveHookLogLimit;
    if (diagnosticLogged) {
        probe.qqAvatarDiagnosticLoadCount += 1;
    }
    if (observed && refreshDecision.observeAvatarProvider) {
        [probe observeQQProductionAvatarNaturalLoadForView:view
                                                  identity:identity
                                                      type:type
                                                   sceneID:sceneID
                                                      size:size
                                                     shape:shape
                                                 parameter:parameter];
    }
    if (MFObservedOriginalQQAvatarLoad != NULL) {
        MFObservedOriginalQQAvatarLoad(view, selector, identity, type,
            sceneID, size, shape, parameter);
    }
    if (diagnosticLogged) {
        UIImage *shownImage = MFObservedQQShownImageForView(view);
        NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-avatar-native-load-returned shownImageAfter=%d observerOnly=1 forceDownloadInvoked=0 identityLogged=0 avatarBytesLogged=0",
              shownImage.CGImage != NULL);
    }
    if (observed && refreshDecision.scheduleFullReplacement) {
        [probe scheduleUnreadDiagnosticForSource:@"avatar-list-event"];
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
        [[MFPlatformQuickReplyRuntime sharedRuntime]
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
        [[MFPlatformQuickReplyRuntime sharedRuntime]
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
        [[MFPlatformQuickReplyRuntime sharedRuntime]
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
        [[MFPlatformQuickReplyRuntime sharedRuntime]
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
        [[MFPlatformQuickReplyRuntime sharedRuntime]
            observeDouyinChatsDidUpdate:manager source:@"did-load-all"];
    }
}
