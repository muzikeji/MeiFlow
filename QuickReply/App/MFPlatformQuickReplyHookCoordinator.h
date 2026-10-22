#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "../Shared/MFQuickReplyPlatform.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MFPlatformQuickReplyHookKind) {
    MFPlatformQuickReplyHookKindViewWillAppear = 0,
    MFPlatformQuickReplyHookKindViewDidAppear,
    MFPlatformQuickReplyHookKindQQCollectionSelection,
    MFPlatformQuickReplyHookKindQQAvatarListBind,
    MFPlatformQuickReplyHookKindQQAvatarLoad,
    MFPlatformQuickReplyHookKindDouyinSelection,
    MFPlatformQuickReplyHookKindDouyinListUpdate,
    MFPlatformQuickReplyHookKindDouyinChatsUpdatedLegacy,
    MFPlatformQuickReplyHookKindDouyinChatsUpdated,
    MFPlatformQuickReplyHookKindDouyinDidLoadAll,
    MFPlatformQuickReplyHookKindQQGroupRemoteNotification,
};

typedef NS_ENUM(NSUInteger, MFPlatformQuickReplyHookAssociationKind) {
    MFPlatformQuickReplyHookAssociationKindAvatarCaptureHandler = 0,
    MFPlatformQuickReplyHookAssociationKindQQAvatarBindingContext,
    MFPlatformQuickReplyHookAssociationKindQQAvatarProductionLoad,
    MFPlatformQuickReplyHookAssociationKindQQAvatarNaturalBinding,
    MFPlatformQuickReplyHookAssociationKindQQAvatarSpikeNaturalBinding,
    MFPlatformQuickReplyHookAssociationKindQQAvatarControlledSpike,
};

@class MFQQDisplayCapabilityRegistry;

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
    Class, SEL, BOOL, id _Nullable, uint64_t, BOOL, id _Nullable, id _Nullable);
typedef void (*MFQQGroupHighLevelRouteIMP)(
    Class, SEL, id _Nullable, uint64_t, BOOL, id _Nullable, id _Nullable);
typedef void (^MFObservedAvatarCaptureHandler)(UIImage *image);

extern MFObservedViewDidAppearIMP MFObservedOriginalViewDidAppear;
extern MFObservedViewWillAppearIMP MFObservedOriginalViewWillAppear;
extern MFObservedQQCollectionSelectIMP MFObservedOriginalQQCollectionSelect;
extern MFObservedQQAvatarListBindIMP MFObservedOriginalQQAvatarListBind;
extern MFObservedQQAvatarLoadIMP MFObservedOriginalQQAvatarLoad;
extern IMP MFObservedQQAvatarGetImageImplementation;
extern MFObservedDouyinSelectIMP MFObservedOriginalDouyinSelect;
extern MFObservedObjectEventIMP MFObservedOriginalDouyinListSetChatList;
extern MFObservedObjectEventIMP MFObservedOriginalDouyinChatsUpdatedLegacy;
extern MFObservedObjectEventIMP MFObservedOriginalDouyinChatsUpdated;
extern MFObservedTwoObjectEventIMP MFObservedOriginalDouyinDidLoadAll;
extern MFQQGroupRemoteNotificationOpenIMP
    MFObservedOriginalQQGroupRemoteNotificationOpen;
extern BOOL MFObservedQQCollectionSelectAdmission;
extern BOOL MFObservedQQAvatarListBindAdmission;
extern BOOL MFObservedQQAvatarLoadAdmission;
extern BOOL MFObservedQQAvatarGetImageAdmission;
extern BOOL MFObservedDouyinSelectAdmission;
extern BOOL MFObservedDouyinListUpdateAdmission;
extern BOOL MFObservedDouyinChatsUpdatedLegacyAdmission;
extern BOOL MFObservedDouyinChatsUpdatedAdmission;
extern BOOL MFObservedDouyinDidLoadAllAdmission;
extern BOOL MFObservedQQGroupRemoteNotificationOpenAdmission;
extern BOOL MFObservedQQGroupRemoteNotificationInstallLogged;
extern const void *MFObservedAvatarCaptureHandlerKey;
extern const void *MFObservedQQAvatarBindingContextKey;
extern const void *MFObservedQQAvatarProductionLoadKey;
extern const void *MFObservedQQAvatarNaturalBindingKey;
extern const void *MFObservedQQAvatarSpikeNaturalBindingKey;
extern const void *MFObservedQQAvatarControlledSpikeKey;

FOUNDATION_EXPORT Class _Nullable MFObservedDouyinAvatarCaptureViewClass(void);
FOUNDATION_EXPORT void MFObservedCancelDouyinAvatarCaptureView(
    UIImageView * _Nullable view);

@protocol MFPlatformQuickReplyHookCoordinatorSink <NSObject>
@optional
- (void)hookCoordinator:(id)coordinator
    didResolveQQDisplayCapabilities:(MFQQDisplayCapabilityRegistry *)capabilities;
- (void)hookCoordinator:(id)coordinator
    didObserveViewControllerWillAppear:(UIViewController *)controller
                              animated:(BOOL)animated;
- (void)hookCoordinator:(id)coordinator
    didObserveViewControllerDidAppear:(UIViewController *)controller
                             animated:(BOOL)animated;
- (void)hookCoordinator:(id)coordinator
    willObserveQQCollectionSelection:(UICollectionView *)collectionView
                           indexPath:(NSIndexPath *)indexPath;
- (void)hookCoordinator:(id)coordinator
    willObserveQQAvatarListBindForView:(id)view
                               peerUIN:(id)peerUIN
                              chatType:(int)chatType;
- (void)hookCoordinator:(id)coordinator
    didObserveQQAvatarListBindForView:(id)view
                    shownImageAvailable:(BOOL)shownImageAvailable;
- (void)hookCoordinator:(id)coordinator
    willObserveQQAvatarLoadForView:(id)view
                          identity:(id)identity
                              type:(int64_t)type
                           sceneID:(int64_t)sceneID
                              size:(int64_t)size
                             shape:(int64_t)shape
                         parameter:(nullable id)parameter;
- (void)hookCoordinator:(id)coordinator
    didObserveQQAvatarLoadForView:(id)view
               shownImageAvailable:(BOOL)shownImageAvailable;
- (void)hookCoordinator:(id)coordinator
    willObserveDouyinSelectionWithController:(id)controller
                                    tableView:(id)tableView
                                    indexPath:(id)indexPath
                                   fromAvatar:(BOOL)fromAvatar;
- (void)hookCoordinator:(id)coordinator
    didObserveDouyinListDidUpdate:(id)controller;
- (void)hookCoordinator:(id)coordinator
    didObserveDouyinChatsDidUpdate:(id)manager
                             source:(NSString *)source;
- (void)hookCoordinator:(id)coordinator
    didObserveDouyinDidLoadAllWithManager:(id)manager
                              dataSource:(id)dataSource
                           conversations:(id)conversations;
- (uint64_t)hookCoordinator:(id)coordinator
    willObserveQQGroupRemoteNotificationWithIsInGroupAssistant:
        (BOOL)isInGroupAssistant
        groupCode:(nullable id)groupCode
              type:(uint64_t)routeType
     jumpGroupGuild:(BOOL)jumpGroupGuild
       bodyContent:(nullable id)bodyContent
           userInfo:(nullable id)userInfo;
- (void)hookCoordinator:(id)coordinator
    didCaptureAvatarImage:(UIImage *)image
                  fromView:(UIImageView *)view;
@end

@interface MFPlatformQuickReplyHookCoordinator : NSObject

+ (instancetype)sharedCoordinator;

@property (nonatomic, assign, readonly) MFQuickReplyPlatform platform;
@property (nonatomic, copy, nullable, readonly) NSString *processGeneration;
@property (nonatomic, assign, readonly) uint64_t hookGeneration;
@property (nonatomic, assign, readonly, getter=isStarted) BOOL started;

- (void)startForPlatform:(MFQuickReplyPlatform)platform
       bundleIdentifier:(NSString *)bundleIdentifier
       processGeneration:(NSString *)processGeneration
                    sink:(id<MFPlatformQuickReplyHookCoordinatorSink>)sink;
- (void)stop;
- (void)installHooksAttempt:(NSUInteger)attempt;
- (BOOL)isAdmittedForHookKind:(MFPlatformQuickReplyHookKind)kind;

- (void)ensureQQCollectionSelectionHookForDelegate:(id)delegate
                                             owner:(Class)owner
                                          selector:(SEL)selector
                                      implementation:(IMP)implementation;
- (void)ensureQQGroupRemoteNotificationParameterProbeIfPossible;

- (nullable UIImage *)shownImageForQQAvatarView:(id)view;
- (void)invokeAdmittedQQAvatarListBindForView:(id)view
                                      peerUIN:(id)peerUIN
                                     chatType:(int)chatType;
- (void)invokeAdmittedQQAvatarLoadForView:(id)view
                                 identity:(id)identity
                                     type:(int64_t)type
                                  sceneID:(int64_t)sceneID
                                     size:(int64_t)size
                                    shape:(int64_t)shape
                                parameter:(nullable id)parameter;

- (void)setAssociationValue:(nullable id)value
                     forView:(id)view
                        kind:(MFPlatformQuickReplyHookAssociationKind)kind;
- (nullable id)associationValueForView:(id)view
                                  kind:(MFPlatformQuickReplyHookAssociationKind)kind;
- (void)clearAssociationForView:(id)view
                            kind:(MFPlatformQuickReplyHookAssociationKind)kind;

- (nullable Class)douyinAvatarCaptureViewClass;
- (void)cancelDouyinAvatarCaptureView:(nullable UIImageView *)view;

@end

NS_ASSUME_NONNULL_END
