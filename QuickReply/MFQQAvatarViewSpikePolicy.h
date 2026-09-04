#ifndef MF_QQ_AVATAR_VIEW_SPIKE_POLICY_H
#define MF_QQ_AVATAR_VIEW_SPIKE_POLICY_H

#include <stdbool.h>

typedef enum {
    MFQQAvatarViewSpikePeerKindUnknown = 0,
    MFQQAvatarViewSpikePeerKindString = 1,
    MFQQAvatarViewSpikePeerKindNumber = 2,
} MFQQAvatarViewSpikePeerKind;

typedef struct {
    bool consumed;
    bool scheduled;
    bool avatar_missing;
    bool provider_known;
    bool bind_contract_ready;
    bool load_contract_ready;
    bool view_class_ready;
    MFQQAvatarViewSpikePeerKind peer_kind;
    MFQQAvatarViewSpikePeerKind identity_kind;
    bool identity_matches_bound_peer;
    bool parameter_template_ready;
} MFQQAvatarViewSpikeAttemptInput;

bool MFQQAvatarViewSpikeShouldAttempt(
    MFQQAvatarViewSpikeAttemptInput input);

bool MFQQAvatarViewSpikeSampleSucceeded(bool memory_ready,
                                        bool path_ready,
                                        bool shown_image_ready,
                                        bool shown_image_changed,
                                        bool delayed_sample);

#endif
