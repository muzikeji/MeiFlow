// The runtime's private interface (audit D6, first cut, 2026-10-26): the class
// extension the runtime and its two platform adapters both include, so the
// platform slices compiled into the adapters read the runtime's state as
// `self.runtime.<name>`. Internal to QuickReply/App.
#import "MFPlatformQuickReplyRuntime.h"
#import "MFQQQuickReplyAdapter.h"
#import "MFDouyinQuickReplyAdapter.h"
#import "MFAppShortcutPerformer.h"
#import "../../Runtime/MFPrivateABI.h"
#import "../../Runtime/MFVerboseLogging.h"
#import "../Shared/MFQuickReplyVisibleSurface.h"
#import "MFPlatformQuickReplyRuntime.h"
#import "MFPlatformObservedABIConstants.h"
#import "MFPlatformNativeAccess.h"
#import "../Shared/MFPlatformQuickReplyTransport.h"
#import "MFPlatformConversationABIDiagnosticProbe.h"
#import "../Shared/MFABIContractMetadata.h"
#import "../Shared/MFABICapabilityResolver.h"
#import "MFDouyinInventoryRefreshPolicy.h"
#import "MFDouyinInventoryCache.h"
#import "../Shared/MFDouyinSessionIdentity.h"
#import "../Shared/MFQuickReplyPseudonymKeyMaterial.h"
#import "MFDouyinRuntimeCapability.h"
#import "../Shared/MFNotificationIdentityChallenge.h"
#import "MFQQNotificationIdentityActivationPolicy.h"
#import "../Shared/MFNotificationIdentityMaterial.h"
#import "MFQQDisplayCapabilityRegistry+Private.h"
#import "MFQQAvatarParameterBuilder.h"
#import "MFQQInventoryRefreshPolicy.h"
#import "MFQQRemoteNotificationRoute.h"
#import "MFQQLiveDisplayNativeKey.h"
#import "MFQQStableSessionPseudonym.h"
#import "../Shared/MFQuickReplyLiveDisplayState.h"
#import "../Shared/MFQuickReplyPlatform.h"
#import "../Shared/MFQuickReplyLimits.h"
#import "MFGlobalDockActivationCoordinator.h"
#import "MFQuickReplyRuntimeValues.h"
#import "MFPlatformQuickReplyHookCoordinator.h"


// The helpers and the extension mix nullability marks with unannotated pointers,
// as they did in the implementation file; the completeness check stays off here.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wnullability-completeness"

// Audit D6: what the platform slices used from the runtime file.
static NSUInteger const MFObservedMaximumAvatarURLCandidates = 4;
// The per-session record, the QQ avatar load task and the Douyin avatar source
// flags (their implementations stay in the runtime file).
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

// Prototypes first: the helpers call one another in either order.
static inline UICollectionView *MFObservedQQSessionCollectionViewInView( UIView *rootView );
static inline UITableView *MFObservedTableViewInView(UIView *rootView);
static inline NSData *MFObservedDouyinAvatarDataFromExactCell(id cell);
static inline NSData *MFObservedAvatarDataFromView(UIView *rootView, NSString *platform);
static inline void MFObservedAppendAvatarURLs( NSMutableArray<NSString *> *URLs, NSMutableSet<NSString *> *seen, NSArray<NSString *> *candidates );
static inline NSArray<NSString *> *MFObservedDouyinAvatarURLsFromModel( id model, MFObservedDouyinAvatarSources *sourcesOut );
static inline NSString *MFObservedNumericHistogramDescription( NSDictionary<NSString *, NSNumber *> *histogram );
static inline void MFObservedIncrementNumericHistogram( NSMutableDictionary<NSString *, NSNumber *> *histogram, BOOL known, int64_t value );
static inline NSArray<NSString *> *MFObservedDouyinAvatarURLsFromValue(id value);
static inline BOOL MFObservedDouyinTransferTypeFromModel( id model, uint64_t conversationType, uint64_t *transferTypeOut, int64_t *modelTypeOut, int64_t *serviceTypeOut );
static inline NSData *MFObservedDouyinAvatarDataFromModel(id model);
static inline UIImage *MFObservedDouyinAvatarImageFromModel(id model);
static inline NSString *MFObservedDouyinSessionIDFromModel(id model);
static inline NSString *MFObservedDouyinIdentityFromController(id controller);
static inline NSDictionary<NSString *, NSString *> * MFObservedDouyinIdentityValuesFromController(id controller);
static inline NSDictionary<NSString *, id> * MFObservedQQAvatarIdentitySourcesForBinding( id recentController, NSString *boundPeer, int chatType, NSUInteger *matchCountOut );
static inline id MFObservedQQDiffIdentifierFromCurrentContact(id contact);
static inline BOOL MFObservedQQAvatarBindingFromCurrentContact( id contact, NSString **peerUINOut, int *chatTypeOut );
static inline NSString *MFObservedQQAvatarURLFromCurrentContact(id contact);
static inline NSData *MFObservedQQAvatarFromCurrentContact(id contact);
static inline NSString *MFObservedQQNicknameFromCurrentContact(id contact);
static inline NSString *MFObservedQQIdentityFromCurrentContact(id contact);
static inline BOOL MFObservedQQControllerRouteValues(id controller, NSString **identityOut, NSString **peerUINOut, int *chatTypeOut);
static inline NSString *MFObservedQQIdentityFromController(id controller);
static inline UIViewController *MFObservedCurrentVisibleController(void);
static inline UIImage *MFObservedQQShownImageForView(id view);

static NSUInteger const MFObservedMaximumSessions = 512;
static NSUInteger const MFObservedQQAvatarDiagnosticMaximumEvents = 128;
static NSUInteger const MFObservedDouyinBootstrapMaximumAttempts = 10;
static NSTimeInterval const MFQQProductionAvatarPollInterval = 0.10;
static NSTimeInterval const MFQQProductionAvatarTimeout = 2.0;
static NSTimeInterval const MFObservedDouyinListRefreshDebounce = 0.12;
static NSUInteger const MFObservedDouyinFullInventoryMaximumPages = 16;
static NSTimeInterval const MFObservedDouyinFullInventoryPageTimeout = 8.0;
static NSTimeInterval const MFObservedDouyinFullInventoryTotalTimeout = 60.0;
static NSUInteger const MFObservedDouyinFullInventoryMaximumRetries = 3;
static NSTimeInterval const MFObservedDouyinFullInventoryRetryBaseDelay = 1.0;

static inline UICollectionView *MFObservedQQSessionCollectionViewInView(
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
static inline UITableView *MFObservedTableViewInView(UIView *rootView) {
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
static inline NSData *MFObservedDouyinAvatarDataFromExactCell(id cell) {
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
static inline NSData *MFObservedAvatarDataFromView(UIView *rootView,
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
static inline void MFObservedAppendAvatarURLs(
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
static inline NSArray<NSString *> *MFObservedDouyinAvatarURLsFromModel(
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
static inline NSString *MFObservedNumericHistogramDescription(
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
static inline void MFObservedIncrementNumericHistogram(
    NSMutableDictionary<NSString *, NSNumber *> *histogram,
    BOOL known,
    int64_t value
) {
    NSString *key = known ? [NSString stringWithFormat:@"%lld",
        (long long)value] : @"unknown";
    histogram[key] = @([histogram[key] unsignedIntegerValue] + 1);
}
static inline NSArray<NSString *> *MFObservedDouyinAvatarURLsFromValue(id value) {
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
static inline BOOL MFObservedDouyinTransferTypeFromModel(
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
static inline NSData *MFObservedDouyinAvatarDataFromModel(id model) {
    return MFQuickReplyNormalizedAvatarData(
        MFObservedDouyinAvatarImageFromModel(model));
}
static inline UIImage *MFObservedDouyinAvatarImageFromModel(id model) {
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
static inline NSString *MFObservedDouyinSessionIDFromModel(id model) {
    Class modelClass = NSClassFromString(MFObservedDouyinChatModelClass);
    NSString *sessionID = MFQuickReplyStringFromValue(
        MFObservedInvokeObjectGetter(
            model, modelClass, @"sessionId", @"AwemeCore",
            MFObservedDouyinSessionIDOffset));
    return MFQuickReplyIdentityComponentIsValid(sessionID, 1) ? sessionID : nil;
}
static inline NSString *MFObservedDouyinIdentityFromController(id controller) {
    NSDictionary *values =
        MFObservedDouyinIdentityValuesFromController(controller);
    return values == nil ? nil : [NSString stringWithFormat:
        @"douyin|%@|%@", values[@"conversationID"], values[@"shortID"]];
}
static inline NSDictionary<NSString *, NSString *> *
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
static inline NSDictionary<NSString *, id> *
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
static inline id MFObservedQQDiffIdentifierFromCurrentContact(id contact) {
    Class owner = NSClassFromString(MFObservedQQCurrentContactClass);
    id value = MFObservedInvokeObjectGetter(
        contact, owner, @"diffIdentifier", @"QQ",
        MFObservedQQCurrentDiffIdentifierOffset);
    return [value conformsToProtocol:@protocol(NSCopying)] ? value : nil;
}
static inline BOOL MFObservedQQAvatarBindingFromCurrentContact(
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
static inline NSString *MFObservedQQAvatarURLFromCurrentContact(id contact) {
    Class owner = NSClassFromString(MFObservedQQCurrentContactClass);
    id value = MFObservedInvokeObjectGetter(
        contact, owner, @"avatarUrl", @"QQ",
        MFObservedQQCurrentAvatarURLOffset);
    return MFQuickReplyHTTPSURLString(value);
}
static inline NSData *MFObservedQQAvatarFromCurrentContact(id contact) {
    Class owner = NSClassFromString(MFObservedQQCurrentContactClass);
    id value = MFObservedInvokeObjectGetter(
        contact, owner, @"avatarPath", @"QQ",
        MFObservedQQCurrentAvatarPathOffset);
    return MFQuickReplyAvatarDataFromLocalPath(value);
}
static inline NSString *MFObservedQQNicknameFromCurrentContact(id contact) {
    Class owner = NSClassFromString(MFObservedQQCurrentContactClass);
    id value = MFObservedInvokeObjectGetter(
        contact, owner, @"peerName", @"QQ",
        MFObservedQQCurrentPeerNameOffset);
    return MFQuickReplyNormalizedNickname(value);
}
static inline NSString *MFObservedQQIdentityFromCurrentContact(id contact) {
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
static inline BOOL MFObservedQQControllerRouteValues(id controller,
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
static inline NSString *MFObservedQQIdentityFromController(id controller) {
    NSString *identity = nil;
    return MFObservedQQControllerRouteValues(
        controller, &identity, NULL, NULL) ? identity : nil;
}
static inline UIViewController *MFObservedCurrentVisibleController(void) {
    return MFQuickReplyCurrentVisibleController();
}
static inline UIImage *MFObservedQQShownImageForView(id view) {
    return [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]
        shownImageForQQAvatarView:view];
}

@interface MFPlatformQuickReplyRuntime ()
    <MFPlatformQuickReplyHookCoordinatorSink>
/// The platform adapters (audit D6, first cut): the QQ and Douyin slices as objects.
@property (nonatomic, strong, readonly) MFQQQuickReplyAdapter *qqAdapter;
@property (nonatomic, strong, readonly) MFDouyinQuickReplyAdapter *douyinAdapter;
- (void)publishSessions;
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
@property (nonatomic, strong, nullable)
    MFQQDisplayCapabilityRegistry *qqDisplayCapabilities;
@property (nonatomic, assign) BOOL qqDisplayCapabilitySummaryLogged;
@property (nonatomic, strong)
    MFQuickReplyLiveDisplayClientRegistry *qqLiveClientRegistry;
@property (nonatomic, strong, nullable)
    MFQuickReplyPseudonymKeyMaterial *qqPseudonymKeyMaterial;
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
- (void)publishQQLiveDisplaySessions;
- (void)submitLiveDisplayItems:(NSArray<NSDictionary<NSString *, id> *> *)items
                      sessions:(NSDictionary<NSString *, MFPlatformQuickReplySession *> *)sessions
                pseudonymKeyID:(NSString *)pseudonymKeyID
            inventoryAvailable:(BOOL)inventoryAvailable
                  stillCurrent:(BOOL (^)(void))stillCurrent
           sessionStillCurrent:(nullable BOOL (^)(MFPlatformQuickReplySession *session))sessionStillCurrent
                     onCurrent:(nullable void (^)(void))onCurrent
                       settled:(void (^)(uint64_t revision, NSUInteger mappingCount,
                                         BOOL accepted, BOOL current, NSString *reason))settled;
- (nullable NSURL *)douyinInventoryCacheDirectory;
- (void)invalidateQQLiveDisplayInventory;
- (uint64_t)observeQQGroupRemoteNotificationInvocationWithIsInGroupAssistant:
        (BOOL)isInGroupAssistant
    groupCode:(nullable id)groupCode
          type:(uint64_t)routeType
 jumpGroupGuild:(BOOL)jumpGroupGuild
   bodyContent:(nullable id)bodyContent
       userInfo:(nullable id)userInfo;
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
@end

#pragma clang diagnostic pop
