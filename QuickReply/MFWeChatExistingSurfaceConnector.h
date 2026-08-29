#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^MFWeChatExistingSurfaceActivationCompletion)(
    BOOL accepted,
    NSString *reason
);
typedef BOOL (^MFWeChatExistingSurfaceContactIdentityMatcher)(
    id leftContact,
    id rightContact,
    BOOL *contractMatched
);

// WeChat process-local, capability-gated connector. It changes only the
// official conversation controller in the already-existing navigation/Scene
// surface.
// The production path admits the inspected list-root -> native push and the
// same-surface chat-root -> root-reset -> native list Push route. List mode may enter the
// exact MMServiceWrapper through normal NSProxy forwarding after revalidating
// its runtime signatures; chat mode requires both the exact native manager as
// current-page evidence and the independently retained exact list proxy. Chat
// mode additionally requires the exact current/settled BaseMsgContentViewController
// GetContact contract. Contact equivalence uses pointer identity as a fast path
// and the private-ABI-gated internal identity matcher as a fail-closed fallback.
// Both require the passive full-navigation hook plus a
// settled stack/surface check. It never opens an App or allocates its own Scene/controller,
// rebuilds the MeiFlow shell, or reads message data.
@interface MFWeChatExistingSurfaceConnector : NSObject

+ (instancetype)sharedConnector;
+ (BOOL)isInvocationInProgress;

// Candidate 105 diagnostic-only contract snapshot. It verifies the already
// used Push/Open and proxy-forwarding signatures without invoking navigation.
- (NSDictionary<NSString *, NSNumber *> *)diagnosticContractSnapshotForManager:
            (nullable id)manager
                                                      listManagerProxy:
            (nullable id)listManagerProxy;

- (void)activateTargetContact:(id)targetContact
               currentContact:(nullable id)currentContact
                       manager:(id)manager
              listManagerProxy:(id)listManagerProxy
          navigationController:(id)navigationController
                identityMatcher:
    (nullable MFWeChatExistingSurfaceContactIdentityMatcher)identityMatcher
                    completion:
    (MFWeChatExistingSurfaceActivationCompletion)completion;

@end

NS_ASSUME_NONNULL_END
