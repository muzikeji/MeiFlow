#import <Foundation/Foundation.h>

#import "MFInProcessConversationRegistry.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MFWeChatDockEligibilityProbeReason) {
    MFWeChatDockEligibilityProbeReasonNone = 0,
    MFWeChatDockEligibilityProbeReasonHostMismatch,
    MFWeChatDockEligibilityProbeReasonClassUnavailable,
    MFWeChatDockEligibilityProbeReasonReceiverMismatch,
    MFWeChatDockEligibilityProbeReasonMethodUnavailable,
    MFWeChatDockEligibilityProbeReasonTypeEncodingMismatch,
    MFWeChatDockEligibilityProbeReasonArgumentCountMismatch,
    MFWeChatDockEligibilityProbeReasonImplementationMismatch,
    MFWeChatDockEligibilityProbeReasonImplementationImageMismatch,
    MFWeChatDockEligibilityProbeReasonImplementationOffsetMismatch,
    MFWeChatDockEligibilityProbeReasonInvocationException
};

typedef struct {
    // This is the evidence produced by the one private variable in this
    // probe. Verified NO means only "non-brand"; it does not prove that the
    // receiver is an ordinary personal contact.
    MFQuickReplyEvidenceState brandEvidenceState;
    BOOL brandContact;

    // Probe-local product evidence: brand contacts are verified ineligible,
    // while non-brand contacts remain Unknown here. A platform capability
    // adapter may compose this narrow fact with independently verified native
    // navigation and conversation-kind evidence.
    MFQuickReplyEvidenceState dockEligibilityEvidenceState;
    MFQuickReplyDockEligibility dockEligibility;

    MFWeChatDockEligibilityProbeReason reason;
    BOOL contractMatched;
    BOOL privateInvocationPerformed;
} MFWeChatDockEligibilityProbeResult;

// Process-identity-gated, read-only, single-variable probe. It invokes only
// the capability-checked -[CContact isBrandContact] on the exact CContact
// captured by the native observer. It never reads contact identity, display,
// avatar, or message data.
FOUNDATION_EXPORT MFWeChatDockEligibilityProbeResult
MFWeChatProbeDockEligibility(id conversationObject);

NS_ASSUME_NONNULL_END
