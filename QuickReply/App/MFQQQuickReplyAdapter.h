#import <UIKit/UIKit.h>

@class MFPlatformQuickReplyRuntime;
@class MFPlatformQuickReplySession;
@class MFQQProductionAvatarLoadTask;

// The QQ side of the quick-reply runtime: list topology, session inventory, production avatar loads
// (audit D6, first cut, 2026-10-26). The state is still the runtime's: the
// slices compiled here read it as `self.runtime.<name>` and call the runtime
// and the shared pipelines as `[self.runtime …]`.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wnullability-completeness"
@interface MFQQQuickReplyAdapter : NSObject
- (instancetype)initWithRuntime:(MFPlatformQuickReplyRuntime *)runtime;
- (void)observeControllerDidAppear:(UIViewController *)controller;
@property (nonatomic, weak, readonly) MFPlatformQuickReplyRuntime *runtime;

- (void)emitQQListTopologyForController:(UIViewController *)controller;
- (BOOL)installQQNotificationIdentityHandler;
- (BOOL)qqListContextFromController:(UIViewController *)controller
                               part:(id *)partOut
                           contacts:(NSArray **)contactsOut
                           indexMap:(NSDictionary **)indexMapOut
                         collection:(UICollectionView **)collectionOut;
- (NSIndexPath *)qqIndexPathForContact:(id)contact
                              contacts:(NSArray *)contacts
                              indexMap:(NSDictionary *)indexMap
                            collection:(UICollectionView *)collection
                          mapValueKind:(NSUInteger *)mapValueKindOut;
- (void)refreshQQInventoryFromController:(UIViewController *)controller
                                 attempt:(NSUInteger)attempt;
- (BOOL)refreshQQLiveDisplayInventoryFromController:
        (UIViewController *)controller;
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
- (void)observeQQProductionAvatarNaturalBindForView:(id)view
                                             peerUIN:(id)peerUIN
                                            chatType:(int)chatType;
- (void)observeQQProductionAvatarNaturalLoadForView:(id)view
                                            identity:(id)identity
                                                type:(int64_t)type
                                             sceneID:(int64_t)sceneID
                                                size:(int64_t)size
                                               shape:(int64_t)shape
                                           parameter:(id)parameter;
- (void)scheduleQQProductionAvatarLoadsIfPossible;
- (void)cancelQQProductionAvatarLoadsForChatType:(int)chatType
                                          reason:(NSString *)reason;
- (void)startQQProductionAvatarLoadForSession:
            (MFPlatformQuickReplySession *)session;
- (void)pollQQProductionAvatarLoadTask:
            (MFQQProductionAvatarLoadTask *)task;
- (void)finishQQProductionAvatarLoadTask:
            (MFQQProductionAvatarLoadTask *)task
                                avatarData:(NSData *)avatarData
                                    reason:(NSString *)reason;
@end
#pragma clang diagnostic pop
