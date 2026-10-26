#import <UIKit/UIKit.h>

@class MFPlatformQuickReplyRuntime;
@class MFPlatformQuickReplySession;

// The Douyin side of the quick-reply runtime: inventory and refresh, selection, live publication (and the controller-did-appear observation both platforms enter through)
// (audit D6, first cut, 2026-10-26). The state is still the runtime's: the
// slices compiled here read it as `self.runtime.<name>` and call the runtime
// and the shared pipelines as `[self.runtime …]`.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wnullability-completeness"
@interface MFDouyinQuickReplyAdapter : NSObject
- (instancetype)initWithRuntime:(MFPlatformQuickReplyRuntime *)runtime;
@property (nonatomic, weak, readonly) MFPlatformQuickReplyRuntime *runtime;

- (void)emitDouyinReturnSurfaceForController:
        (UIViewController *)controller;
- (void)finishDouyinReturnTransactionForSuccess:(BOOL)success;
- (void)scheduleDouyinCompactionForAppearedController:
        (UIViewController *)controller;
- (void)observeControllerDidAppear:(UIViewController *)controller;
- (void)enumerateDouyinListController:(UIViewController *)controller;
- (NSDictionary<NSString *, id> *)douyinIdentityValuesFromModel:(id)model;
- (NSDictionary<NSString *, id> *)douyinIdentityValuesFromConversation:
        (id)conversation
                        expectedSessionID:(NSString *)sessionID;
- (id)douyinRouteModelForSession:(MFPlatformQuickReplySession *)session
                         converted:(BOOL *)convertedOut;
- (BOOL)commitDouyinInventoryFromBaseController:(id)baseController
                           expectedConversationCount:
                               (NSUInteger)expectedConversationCount
                           requireCompleteInventory:
                               (BOOL)requireCompleteInventory
                                    tolerateInvalid:(BOOL)tolerateInvalid
                                       pruneMissing:(BOOL)pruneMissing;
- (BOOL)mergeDouyinInventoryFromBaseController:(id)baseController
                                  pruneMissing:(BOOL)pruneMissing
                                       trigger:(NSString *)trigger;
- (BOOL)publishDouyinCurrentPrefixIfPossibleFromBaseController:
            (id)baseController
                           expectedConversationCount:
                               (NSUInteger)expectedConversationCount
                                      prefixTrigger:(NSString *)prefixTrigger;
- (BOOL)canCommitDouyinFullInventoryRefreshRevision:(uint64_t)revision;
- (BOOL)finishDouyinFullInventoryRefreshRevision:(uint64_t)revision
                                         committed:(BOOL)committed;
- (BOOL)startDouyinFullInventoryLoadIfPossible;
- (void)scheduleDouyinFullInventoryRetryAfterFailure;
- (void)scheduleDouyinVisibleSelectionReconcile;
- (void)observeDouyinListDidUpdate:(id)controller;
- (void)observeDouyinChatsDidUpdate:(id)manager source:(NSString *)source;
- (void)scheduleDouyinGlobalBootstrapAttempt:(NSUInteger)attempt;
- (BOOL)commitDouyinAuthoritativeEmptyIfPossibleForKnownEmptyDictionary:
        (BOOL)dictionaryKnownEmpty;
- (BOOL)refreshDouyinGlobalInventory;
- (void)observeDouyinSelectionWithController:(id)controller
                                    tableView:(UITableView *)tableView
                                    indexPath:(NSIndexPath *)indexPath;
- (void)restoreDouyinInventoryCache;
- (void)scheduleDouyinInventoryCacheSave;
- (void)saveDouyinInventoryCacheNow;
- (BOOL)installDouyinNotificationIdentityHandler;
- (void)publishDouyinLiveDisplaySessions;
@end
#pragma clang diagnostic pop
