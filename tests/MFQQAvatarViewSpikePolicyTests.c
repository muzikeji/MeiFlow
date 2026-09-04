#include "../QuickReply/MFQQAvatarViewSpikePolicy.h"

#include <assert.h>
#include <stdio.h>

static MFQQAvatarViewSpikeAttemptInput ready_input(void) {
    MFQQAvatarViewSpikeAttemptInput input = {
        .consumed = false,
        .scheduled = false,
        .avatar_missing = true,
        .provider_known = true,
        .bind_contract_ready = true,
        .load_contract_ready = true,
        .view_class_ready = true,
        .peer_kind = MFQQAvatarViewSpikePeerKindString,
        .identity_kind = MFQQAvatarViewSpikePeerKindString,
        .identity_matches_bound_peer = true,
        .parameter_template_ready = true,
    };
    return input;
}

int main(void) {
    MFQQAvatarViewSpikeAttemptInput input = ready_input();
    assert(MFQQAvatarViewSpikeShouldAttempt(input));

    input.consumed = true;
    assert(!MFQQAvatarViewSpikeShouldAttempt(input));
    input = ready_input();
    input.scheduled = true;
    assert(!MFQQAvatarViewSpikeShouldAttempt(input));
    input = ready_input();
    input.avatar_missing = false;
    assert(!MFQQAvatarViewSpikeShouldAttempt(input));
    input = ready_input();
    input.provider_known = false;
    assert(!MFQQAvatarViewSpikeShouldAttempt(input));
    input = ready_input();
    input.bind_contract_ready = false;
    assert(!MFQQAvatarViewSpikeShouldAttempt(input));
    input = ready_input();
    input.view_class_ready = false;
    assert(!MFQQAvatarViewSpikeShouldAttempt(input));
    input = ready_input();
    input.peer_kind = MFQQAvatarViewSpikePeerKindUnknown;
    assert(!MFQQAvatarViewSpikeShouldAttempt(input));
    input = ready_input();
    input.peer_kind = MFQQAvatarViewSpikePeerKindNumber;
    assert(!MFQQAvatarViewSpikeShouldAttempt(input));
    input = ready_input();
    input.identity_kind = MFQQAvatarViewSpikePeerKindNumber;
    assert(!MFQQAvatarViewSpikeShouldAttempt(input));
    input = ready_input();
    input.load_contract_ready = false;
    assert(!MFQQAvatarViewSpikeShouldAttempt(input));
    input = ready_input();
    input.identity_matches_bound_peer = false;
    assert(!MFQQAvatarViewSpikeShouldAttempt(input));
    input = ready_input();
    input.parameter_template_ready = false;
    assert(!MFQQAvatarViewSpikeShouldAttempt(input));

    assert(MFQQAvatarViewSpikeSampleSucceeded(
        true, false, false, false, false));
    assert(MFQQAvatarViewSpikeSampleSucceeded(
        false, true, false, false, false));
    assert(!MFQQAvatarViewSpikeSampleSucceeded(
        false, false, true, true, false));
    assert(!MFQQAvatarViewSpikeSampleSucceeded(
        false, false, false, true, true));
    assert(!MFQQAvatarViewSpikeSampleSucceeded(
        false, false, true, false, true));
    assert(MFQQAvatarViewSpikeSampleSucceeded(
        false, false, true, true, true));

    puts("MFQQAvatarViewSpikePolicyTests passed");
    return 0;
}
