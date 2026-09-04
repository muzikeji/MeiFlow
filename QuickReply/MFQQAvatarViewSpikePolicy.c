#include "MFQQAvatarViewSpikePolicy.h"

bool MFQQAvatarViewSpikeShouldAttempt(
    MFQQAvatarViewSpikeAttemptInput input) {
    bool identity_contract_ready =
        input.peer_kind == MFQQAvatarViewSpikePeerKindString &&
        input.identity_kind == MFQQAvatarViewSpikePeerKindString &&
        input.identity_matches_bound_peer && input.parameter_template_ready;
    return !input.consumed && !input.scheduled && input.avatar_missing &&
        input.provider_known && input.bind_contract_ready &&
        input.load_contract_ready && input.view_class_ready &&
        identity_contract_ready;
}

bool MFQQAvatarViewSpikeSampleSucceeded(bool memory_ready,
                                        bool path_ready,
                                        bool shown_image_ready,
                                        bool shown_image_changed,
                                        bool delayed_sample) {
    return memory_ready || path_ready ||
        (delayed_sample && shown_image_ready && shown_image_changed);
}
