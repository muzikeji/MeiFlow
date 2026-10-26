#import <UIKit/UIKit.h>
#import "MFQQQuickReplyAdapter.h"

@class MFPlatformQuickReplyRuntime;
@class MFQQDisplayCapabilityRegistry;
@class MFQuickReplyLiveDisplayClientRegistry;
@class MFQuickReplyPseudonymKeyMaterial;
@class MFQQProductionAvatarLoadTask;
// The QQ side's own state (audit D6, second step, 2026-10-26): the
// qq* properties that lived on the runtime's class extension until the
// adapters existed. The QQ slices read them as `self.<name>`; the
// runtime and the shared pipelines as `self.qqAdapter.<name>`.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wnullability-completeness"
@interface MFQQQuickReplyAdapter ()
@property (nonatomic, weak, readwrite) MFPlatformQuickReplyRuntime *runtime;
@property (nonatomic, strong, nullable)
    MFQQDisplayCapabilityRegistry *qqDisplayCapabilities;
@property (nonatomic, assign) BOOL qqDisplayCapabilitySummaryLogged;
@property (nonatomic, strong)
    MFQuickReplyLiveDisplayClientRegistry *qqLiveClientRegistry;
@property (nonatomic, strong, nullable)
    MFQuickReplyPseudonymKeyMaterial *qqPseudonymKeyMaterial;
@property (nonatomic, assign) uint64_t qqDisplayInventoryRevision;
@property (nonatomic, assign) BOOL qqLiveInventoryAvailable;
@property (nonatomic, assign) BOOL qqChatIdentityDiagnosticProbeConsumed;
@property (nonatomic, assign) uint64_t
    qqGroupNotificationParameterSequence;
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
@property (nonatomic, assign) uint64_t qqLiveRefreshBatchSequence;
@property (nonatomic, assign) uint64_t qqLiveRefreshDirtySequence;
@property (nonatomic, strong, nullable) NSDate *qqLiveRefreshBatchStartedAt;
@end
#pragma clang diagnostic pop
