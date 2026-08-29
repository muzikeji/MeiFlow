#import <Foundation/Foundation.h>

#import "MFInProcessConversationRegistry.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MFWeChatConversationKindProbeReason) {
    MFWeChatConversationKindProbeReasonNone = 0,
    MFWeChatConversationKindProbeReasonHostMismatch,
    MFWeChatConversationKindProbeReasonClassUnavailable,
    MFWeChatConversationKindProbeReasonReceiverMismatch,
    MFWeChatConversationKindProbeReasonInheritanceMismatch,
    MFWeChatConversationKindProbeReasonBaseMethodUnavailable,
    MFWeChatConversationKindProbeReasonContactOverridePresent,
    MFWeChatConversationKindProbeReasonTypeEncodingMismatch,
    MFWeChatConversationKindProbeReasonArgumentCountMismatch,
    MFWeChatConversationKindProbeReasonImplementationMismatch,
    MFWeChatConversationKindProbeReasonImplementationImageMismatch,
    MFWeChatConversationKindProbeReasonOpenIMMethodUnavailable,
    MFWeChatConversationKindProbeReasonOpenIMOverridePresent,
    MFWeChatConversationKindProbeReasonOpenIMTypeEncodingMismatch,
    MFWeChatConversationKindProbeReasonOpenIMArgumentCountMismatch,
    MFWeChatConversationKindProbeReasonOpenIMImplementationMismatch,
    MFWeChatConversationKindProbeReasonOpenIMImplementationImageMismatch,
    MFWeChatConversationKindProbeReasonKernelClassUnavailable,
    MFWeChatConversationKindProbeReasonKernelMethodUnavailable,
    MFWeChatConversationKindProbeReasonKernelTypeEncodingMismatch,
    MFWeChatConversationKindProbeReasonKernelArgumentCountMismatch,
    MFWeChatConversationKindProbeReasonKernelImplementationMismatch,
    MFWeChatConversationKindProbeReasonKernelImplementationImageMismatch,
    MFWeChatConversationKindProbeReasonInvocationException
};

typedef struct {
    MFQuickReplyEvidenceState evidenceState;
    MFQuickReplyConversationKind conversationKind;
    MFWeChatConversationKindProbeReason reason;
    BOOL contractMatched;
    BOOL privateInvocationPerformed;
} MFWeChatConversationKindProbeResult;

// One process-identity-gated, read-only variable. It invokes only
// CBaseContact's capability-checked isChatroom BOOL getter on the exact
// CContact already captured by the native navigation observer. It never
// resolves contacts or reads other fields.
FOUNDATION_EXPORT MFWeChatConversationKindProbeResult
MFWeChatProbeConversationKind(id conversationObject);

NS_ASSUME_NONNULL_END
