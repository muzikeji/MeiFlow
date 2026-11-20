#import "MFPlatformObservedABIContracts.h"
#import "MFPlatformObservedABIConstants.h"

NSString * const MFObservedQQRecentControllerClass =
    @"QQRecentController";
uint64_t const MFObservedQQListPartOffset = 2114740;
NSString * const MFObservedQQListPartClass =
    @"NTMsgList.NTMsgListViewPartDeprecated";
uint64_t const MFObservedQQListPartViewOffset = 149963280;
uint64_t const MFObservedQQSessionRawDataOffset = 149965068;
uint64_t const MFObservedQQSessionIndexMapOffset = 149965516;
NSString * const MFObservedQQCurrentContactClass =
    @"OCRecentContactInfo";
uint64_t const MFObservedQQCurrentIDOffset = 103705188;
uint64_t const MFObservedQQCurrentContactIDOffset = 103705208;
uint64_t const MFObservedQQCurrentDiffIdentifierOffset = 144557636;
uint64_t const MFObservedQQCurrentChatTypeOffset = 103705240;
uint64_t const MFObservedQQCurrentSessionTypeOffset = 103705684;
uint64_t const MFObservedQQCurrentPeerUIDOffset = 103705292;
uint64_t const MFObservedQQCurrentPeerUINOffset = 103705312;
uint64_t const MFObservedQQCurrentPeerNameOffset = 103705468;
uint64_t const MFObservedQQCurrentAvatarURLOffset = 103705528;
uint64_t const MFObservedQQCurrentAvatarPathOffset = 103705548;
// Observed QQ global recent-contact service. Candidate 105 only invokes
// the class/session/service getters and the synchronous read-only list getter;
// the two jump methods are contract-checked but never called.
NSString * const MFObservedQQKernelWrapperClass =
    @"QZNTKernelServiceWrapper";
uint64_t const MFObservedQQCurrentWrapperSessionOffset = 0xF1C7AA4;
NSString * const MFObservedQQWrapperSessionClass =
    @"OCIQQNTWrapperSession";
uint64_t const MFObservedQQRecentServiceOffset = 0x622D110;
NSString * const MFObservedQQRecentServiceClass =
    @"OCIKernelRecentContactService";
uint64_t const MFObservedQQRecentAddListenerOffset = 0x619B438;
NSString * const MFObservedQQRecentListenerProtocol =
    @"OCIKernelRecentContactListener";
uint64_t const MFObservedQQUnreadCountOffset = 0x62E6CF0;
NSString * const MFObservedQQProAvatarViewClass =
    @"_TtC9ProAvatar13ProAvatarView";
NSString * const MFObservedQQProAvatarServiceClass =
    @"_TtC9ProAvatar16ProAvatarService";
uint64_t const MFObservedQQProAvatarListBindOffset = 157191448;
uint64_t const MFObservedQQProAvatarLoadOffset = 157186724;
uint64_t const MFObservedQQProAvatarGetImageOffset = 157187592;
uint64_t const MFObservedQQProAvatarMemoryOffset = 157156384;
uint64_t const MFObservedQQProAvatarAsyncLoadOffset = 157161168;
uint64_t const MFObservedQQProAvatarPathOffset = 157169508;
NSString * const MFObservedQQControllerOwner =
    @"NTAIOChat.NTAIOChatViewController";
NSString * const MFObservedQQDataLineController =
    @"DataLineAIOChat.DataLineAIOChatViewController";
NSString * const MFObservedQQDataLineManagerClass =
    @"FADataLineTransferMgr";
uint64_t const MFObservedQQContextOffset = 134031840;
NSString * const MFObservedQQContextClass =
    @"AIOChatParameter.AIOChatContext";
NSString * const MFObservedQQGroupRemoteNotificationHandlerClass =
    @"GroupRemoteNotificationHandler";
uint64_t const MFObservedQQChatTypeOffset = 40668300;
uint64_t const MFObservedQQPeerUIDOffset = 40668380;
uint64_t const MFObservedQQPeerUINOffset = 40668464;
NSString * const MFObservedDouyinListController =
    @"AWEIMChatListViewController";
NSString * const MFObservedDouyinListCellClass =
    @"AWEIMChatListCommonCell";
uint64_t const MFObservedDouyinListCellAvatarContainerOffset =
    523838148;
uint64_t const MFObservedDouyinSelectOffset = 524069020;
uint64_t const MFObservedDouyinChatListOffset = 524087788;
NSString * const MFObservedDouyinChatModelClass =
    @"AWEIMChatModel";
uint64_t const MFObservedDouyinSessionIDOffset = 524127672;
uint64_t const MFObservedDouyinAvatarImageOffset = 524115272;
uint64_t const MFObservedDouyinAvatarOffset = 524117960;
uint64_t const MFObservedDouyinIsFromIMSDKOffset = 524098428;
uint64_t const MFObservedDouyinDSAvatarImageOffset = 524138148;
uint64_t const MFObservedDouyinModelTypeOffset = 524127680;
uint64_t const MFObservedDouyinServiceTypeOffset = 524127688;
uint64_t const MFObservedDouyinAvatarForKVOOffset = 524127736;
uint64_t const MFObservedDouyinUnreadCountOffset = 524127776;
uint64_t const MFObservedDouyinConversationOffset = 524127640;
NSString * const MFObservedDouyinConversationClass =
    @"TIMXOConversation";
uint64_t const MFObservedDouyinConversationIdentifierOffset = 613281684;
uint64_t const MFObservedDouyinConversationShortIDOffset = 613281840;
uint64_t const MFObservedDouyinConversationTypeOffset = 613281712;
uint64_t const MFObservedDouyinConversationSortOrderOffset =
    613282440;
uint64_t const MFObservedDouyinConversationNameOffset = 613282820;
uint64_t const MFObservedDouyinConversationIconOffset = 613282876;
NSString * const MFObservedDouyinCoreFactoryClass =
    @"IESIMCoreServiceFactory";
uint64_t const MFObservedDouyinCoreFactorySharedOffset = 317802452;
uint64_t const MFObservedDouyinGlobalChatManagerOffset = 518151516;
NSString * const MFObservedDouyinGlobalChatManagerClass =
    @"IESIMChatDataManager";
uint64_t const MFObservedDouyinGlobalChatDictionaryOffset = 518066020;
NSString * const MFObservedDouyinHighLevelTransferClass =
    @"AWEIMTransferUtility";
uint64_t const MFObservedDouyinHighLevelTransferOffset = 522714060;
uint64_t const MFObservedDouyinAvatarURLModelOffset = 524127744;
uint64_t const MFObservedDouyinSecondaryAvatarURLModelOffset =
    524127752;
uint64_t const MFObservedDouyinAvatarIconURLModelOffset = 524127760;
uint64_t const MFObservedDouyinCustomizedAvatarBlockOffset =
    524090444;
NSString * const MFObservedDouyinAvatarUtilityClass =
    @"AWEIMAvatarUtility";
uint64_t const MFObservedDouyinAvatarUtilitySharedOffset = 521445168;
uint64_t const MFObservedDouyinAvatarUtilityLoadOffset = 521445284;
NSString * const MFObservedDouyinAvatarCacheManagerClass =
    @"AWEIMAvatarCacheManager";
uint64_t const MFObservedDouyinAvatarPlaceholderOffset = 521443972;
uint64_t const MFObservedDouyinAvatarCancelOffset = 521466820;
uint64_t const MFObservedDouyinListSetChatListOffset = 524033260;
uint64_t const MFObservedDouyinChatsUpdatedLegacyOffset = 518008152;
uint64_t const MFObservedDouyinChatsUpdatedOffset = 518009592;
uint64_t const MFObservedDouyinLoadSessionsOffset = 517997384;
uint64_t const MFObservedDouyinDidLoadAllOffset = 518020480;
NSString * const MFObservedDouyinBaseDataControllerClass =
    @"AWEIMBaseDataController";
uint64_t const MFObservedDouyinBaseDataControllerSharedOffset = 523502468;
uint64_t const MFObservedDouyinBaseCreateChildrenOffset = 523504180;
uint64_t const MFObservedDouyinBaseSetupIMDataOffset = 523504856;
uint64_t const MFObservedDouyinBaseHasMoreChatOffset = 523508256;
uint64_t const MFObservedDouyinBaseLoadRemainingOffset = 523508328;
uint64_t const MFObservedDouyinBaseChatArrayOffset = 523512756;
uint64_t const MFObservedDouyinBaseChatDictionaryOffset = 523512828;
uint64_t const MFObservedDouyinBaseFinishedFirstPageOffset = 523513008;
uint64_t const MFObservedDouyinBaseChatDataControllerOffset = 523513056;
NSString * const MFObservedDouyinRefactorDataControllerClass =
    @"AWEIMRefactorChatDataController";
uint64_t const MFObservedDouyinRefactorLoadOffset = 524492500;
uint64_t const MFObservedDouyinRefactorHasMoreOffset = 524494032;
uint64_t const MFObservedDouyinRefactorHasMoreRemoteOffset =
    524494096;
uint64_t const MFObservedDouyinRefactorChatCountOffset = 524494160;
uint64_t const MFObservedDouyinRefactorChatDataManagerOffset =
    524527556;
uint64_t const MFObservedDouyinRefactorConfigOffset = 524527636;
NSString * const MFObservedDouyinConversationUtilClass =
    @"AWEIMCoreConversationUtil";
uint64_t const MFObservedDouyinConvertChatModelOffset = 521608152;
NSString * const MFObservedIESIMURLModelClass = @"IESIMURLModel";
uint64_t const MFObservedIESIMURLModelURLListOffset = 523465648;
NSString * const MFObservedDouyinChatController =
    @"AWEIMMessageBaseViewController";
NSString * const MFObservedDouyinMessageController =
    @"AWEIMMessageListViewController";
uint64_t const MFObservedDouyinConversationIDOffset = 513169468;
uint64_t const MFObservedDouyinShortIDOffset = 513169540;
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
