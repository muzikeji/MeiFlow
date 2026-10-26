#import <UIKit/UIKit.h>
#import "MFDouyinQuickReplyAdapter.h"
#import "MFDouyinInventoryRefreshPolicy.h"
@class MFPlatformQuickReplyRuntime;
@class MFQuickReplyPseudonymKeyMaterial;
// The Douyin side's own state (audit D6, second step, 2026-10-26): the
// douyin* properties that lived on the runtime's class extension until the
// adapters existed. The Douyin slices read them as `self.<name>`; the
// runtime and the shared pipelines as `self.douyinAdapter.<name>`.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wnullability-completeness"
@interface MFDouyinQuickReplyAdapter ()
@property (nonatomic, weak, readwrite) MFPlatformQuickReplyRuntime *runtime;
@property (nonatomic, strong, nullable)
    MFQuickReplyPseudonymKeyMaterial *douyinPseudonymKeyMaterial;
@property (nonatomic, assign) BOOL douyinLiveInventoryKnown;
@property (nonatomic, assign) BOOL douyinInventoryCacheSaveScheduled;
@property (nonatomic, assign) BOOL douyinGlobalBootstrapComplete;
@property (nonatomic, assign) BOOL douyinGlobalBootstrapScheduled;
@property (nonatomic, assign) BOOL douyinLoadSessionsInvoked;
@property (nonatomic, assign) BOOL douyinListRefreshScheduled;
@property (nonatomic, assign) NSUInteger douyinListRefreshEventCount;
@property (nonatomic, assign) BOOL douyinGlobalRefreshScheduled;
@property (nonatomic, assign) NSUInteger douyinGlobalRefreshEventCount;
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
@property (nonatomic, assign) uint64_t douyinReturnDiagnosticSequence;
@end
#pragma clang diagnostic pop
