#include "MFWeChatSourceRelativeRoutePolicy.h"

bool MFWeChatSourceRoutePreflightAccepts(
    MFWeChatSourceRoutePreflightInput input) {
    return input.main_thread && input.host_matched &&
        input.target_contact_exact && input.manager_proxy_exact &&
        input.push_other_signature_exact &&
        input.visible_navigation_present && input.visible_window_present &&
        input.foreground_scene && input.controller_observer_ready &&
        !MFWeChatSourceRouteBlocksActivationWithNestedContext(
            input.request_in_flight, input.return_transaction_active,
            input.nested_route_eligible);
}

bool MFWeChatSourceRouteSettleAccepts(
    MFWeChatSourceRouteSettleInput input) {
    return input.native_invocation_returned &&
        input.appearing_controller_is_pending_target &&
        input.target_contact_matches && input.same_navigation &&
        input.same_window && input.same_scene &&
        input.stack_incremented_by_one &&
        input.target_is_navigation_top && input.target_in_window;
}

bool MFWeChatSourceRouteReturnConsumesTransaction(
    MFWeChatSourceRouteReturnInput input) {
    return input.return_transaction_active &&
        input.process_generation_matches &&
        input.appearing_controller_is_source && input.same_navigation &&
        input.same_window && input.same_scene &&
        input.source_stack_restored && input.source_is_navigation_top &&
        input.target_absent_from_stack && !input.request_in_flight;
}

bool MFWeChatSourceRouteBlocksActivation(
    bool request_in_flight,
    bool return_transaction_active) {
    return MFWeChatSourceRouteBlocksActivationWithNestedContext(
        request_in_flight, return_transaction_active, false);
}

bool MFWeChatSourceRouteBlocksActivationWithNestedContext(
    bool request_in_flight,
    bool return_transaction_active,
    bool nested_route_eligible) {
    return request_in_flight ||
        (return_transaction_active && !nested_route_eligible);
}

bool MFWeChatNestedRoutePreflightAccepts(
    MFWeChatNestedRoutePreflightInput input) {
    return input.return_transaction_active &&
        input.process_generation_matches &&
        input.visible_source_is_current_target && input.same_navigation &&
        input.same_window && input.same_scene &&
        input.source_stack_is_original_plus_one &&
        input.original_prefix_unchanged &&
        input.current_target_is_navigation_top &&
        input.target_is_different;
}

MFWeChatNestedRouteCompactionDecision
MFWeChatNestedRouteCompactionDecisionMake(
    MFWeChatNestedRouteCompactionInput input) {
    MFWeChatNestedRouteCompactionDecision decision = {0};
    if (!input.nested_route || !input.process_generation_matches ||
        !input.same_navigation || !input.same_window || !input.same_scene ||
        !input.original_prefix_unchanged || !input.controllers_distinct ||
        input.original_prefix_count == 0 ||
        input.current_stack_count != input.original_prefix_count + 2 ||
        input.origin_index != input.original_prefix_count - 1 ||
        input.previous_target_index != input.original_prefix_count ||
        input.new_target_index != input.original_prefix_count + 1) {
        return decision;
    }
    decision.admitted = true;
    decision.remove_index = input.previous_target_index;
    decision.expected_final_count = input.original_prefix_count + 1;
    return decision;
}

MFWeChatVisibleSelectionDecision MFWeChatVisibleSelectionDecisionMake(
    MFWeChatVisibleSelectionInput input) {
    if (!input.main_thread || !input.host_matched ||
        !input.controller_is_current_visible) {
        return MFWeChatVisibleSelectionDecisionIgnore;
    }
    if (!input.controller_is_chat || !input.contact_contract_exact ||
        !input.mapped_record_present) {
        return MFWeChatVisibleSelectionDecisionClear;
    }
    return MFWeChatVisibleSelectionDecisionSelect;
}
