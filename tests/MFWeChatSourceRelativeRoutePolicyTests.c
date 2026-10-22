#include "../QuickReply/WeChat/MFWeChatSourceRelativeRoutePolicy.h"

#include <assert.h>

static MFWeChatSourceRoutePreflightInput ReadyPreflight(void) {
    return (MFWeChatSourceRoutePreflightInput){
        .main_thread = true,
        .host_matched = true,
        .target_contact_exact = true,
        .manager_proxy_exact = true,
        .push_other_signature_exact = true,
        .visible_navigation_present = true,
        .visible_window_present = true,
        .foreground_scene = true,
        .controller_observer_ready = true,
        .request_in_flight = false,
        .return_transaction_active = false,
    };
}

static MFWeChatSourceRouteSettleInput ReadySettle(void) {
    return (MFWeChatSourceRouteSettleInput){
        .native_invocation_returned = true,
        .appearing_controller_is_pending_target = true,
        .target_contact_matches = true,
        .same_navigation = true,
        .same_window = true,
        .same_scene = true,
        .stack_incremented_by_one = true,
        .target_is_navigation_top = true,
        .target_in_window = true,
    };
}

static MFWeChatSourceRouteReturnInput ReadyReturn(void) {
    return (MFWeChatSourceRouteReturnInput){
        .return_transaction_active = true,
        .process_generation_matches = true,
        .appearing_controller_is_source = true,
        .same_navigation = true,
        .same_window = true,
        .same_scene = true,
        .source_stack_restored = true,
        .source_is_navigation_top = true,
        .target_absent_from_stack = true,
        .request_in_flight = false,
    };
}

static MFWeChatNestedRoutePreflightInput ReadyNestedPreflight(void) {
    return (MFWeChatNestedRoutePreflightInput){
        .return_transaction_active = true,
        .process_generation_matches = true,
        .visible_source_is_current_target = true,
        .same_navigation = true,
        .same_window = true,
        .same_scene = true,
        .source_stack_is_original_plus_one = true,
        .original_prefix_unchanged = true,
        .current_target_is_navigation_top = true,
        .target_is_different = true,
    };
}

static MFWeChatNestedRouteCompactionInput ReadyNestedCompaction(void) {
    return (MFWeChatNestedRouteCompactionInput){
        .nested_route = true,
        .process_generation_matches = true,
        .same_navigation = true,
        .same_window = true,
        .same_scene = true,
        .original_prefix_unchanged = true,
        .controllers_distinct = true,
        .original_prefix_count = 3,
        .current_stack_count = 5,
        .origin_index = 2,
        .previous_target_index = 3,
        .new_target_index = 4,
    };
}

int main(void) {
    MFWeChatSourceRoutePreflightInput preflight = ReadyPreflight();
    assert(MFWeChatSourceRoutePreflightAccepts(preflight));

#define REJECT_PREFLIGHT(field) do { \
    preflight = ReadyPreflight(); \
    preflight.field = false; \
    assert(!MFWeChatSourceRoutePreflightAccepts(preflight)); \
} while (0)
    REJECT_PREFLIGHT(main_thread);
    REJECT_PREFLIGHT(host_matched);
    REJECT_PREFLIGHT(target_contact_exact);
    REJECT_PREFLIGHT(manager_proxy_exact);
    REJECT_PREFLIGHT(push_other_signature_exact);
    REJECT_PREFLIGHT(visible_navigation_present);
    REJECT_PREFLIGHT(visible_window_present);
    REJECT_PREFLIGHT(foreground_scene);
    REJECT_PREFLIGHT(controller_observer_ready);
    preflight = ReadyPreflight();
    preflight.request_in_flight = true;
    assert(!MFWeChatSourceRoutePreflightAccepts(preflight));
    preflight = ReadyPreflight();
    preflight.return_transaction_active = true;
    assert(!MFWeChatSourceRoutePreflightAccepts(preflight));
    preflight.nested_route_eligible = true;
    assert(MFWeChatSourceRoutePreflightAccepts(preflight));
    preflight.request_in_flight = true;
    assert(!MFWeChatSourceRoutePreflightAccepts(preflight));

    MFWeChatSourceRouteSettleInput settle = ReadySettle();
    assert(MFWeChatSourceRouteSettleAccepts(settle));
#define REJECT_SETTLE(field) do { \
    settle = ReadySettle(); \
    settle.field = false; \
    assert(!MFWeChatSourceRouteSettleAccepts(settle)); \
} while (0)
    REJECT_SETTLE(native_invocation_returned);
    REJECT_SETTLE(appearing_controller_is_pending_target);
    REJECT_SETTLE(target_contact_matches);
    REJECT_SETTLE(same_navigation);
    REJECT_SETTLE(same_window);
    REJECT_SETTLE(same_scene);
    REJECT_SETTLE(stack_incremented_by_one);
    REJECT_SETTLE(target_is_navigation_top);
    REJECT_SETTLE(target_in_window);

    MFWeChatSourceRouteReturnInput returned = ReadyReturn();
    assert(MFWeChatSourceRouteReturnConsumesTransaction(returned));
#define REJECT_RETURN(field) do { \
    returned = ReadyReturn(); \
    returned.field = false; \
    assert(!MFWeChatSourceRouteReturnConsumesTransaction(returned)); \
} while (0)
    REJECT_RETURN(return_transaction_active);
    REJECT_RETURN(process_generation_matches);
    REJECT_RETURN(appearing_controller_is_source);
    REJECT_RETURN(same_navigation);
    REJECT_RETURN(same_window);
    REJECT_RETURN(same_scene);
    REJECT_RETURN(source_stack_restored);
    REJECT_RETURN(source_is_navigation_top);
    REJECT_RETURN(target_absent_from_stack);
    returned = ReadyReturn();
    returned.request_in_flight = true;
    assert(!MFWeChatSourceRouteReturnConsumesTransaction(returned));

    assert(MFWeChatSourceRouteBlocksActivation(false, true));
    assert(MFWeChatSourceRouteBlocksActivation(true, false));
    assert(!MFWeChatSourceRouteBlocksActivation(false, false));
    assert(!MFWeChatSourceRouteBlocksActivationWithNestedContext(
        false, true, true));
    assert(MFWeChatSourceRouteBlocksActivationWithNestedContext(
        false, true, false));
    assert(MFWeChatSourceRouteBlocksActivationWithNestedContext(
        true, true, true));

    MFWeChatNestedRoutePreflightInput nested = ReadyNestedPreflight();
    assert(MFWeChatNestedRoutePreflightAccepts(nested));
#define REJECT_NESTED_PREFLIGHT(field) do { \
    nested = ReadyNestedPreflight(); \
    nested.field = false; \
    assert(!MFWeChatNestedRoutePreflightAccepts(nested)); \
} while (0)
    REJECT_NESTED_PREFLIGHT(return_transaction_active);
    REJECT_NESTED_PREFLIGHT(process_generation_matches);
    REJECT_NESTED_PREFLIGHT(visible_source_is_current_target);
    REJECT_NESTED_PREFLIGHT(same_navigation);
    REJECT_NESTED_PREFLIGHT(same_window);
    REJECT_NESTED_PREFLIGHT(same_scene);
    REJECT_NESTED_PREFLIGHT(source_stack_is_original_plus_one);
    REJECT_NESTED_PREFLIGHT(original_prefix_unchanged);
    REJECT_NESTED_PREFLIGHT(current_target_is_navigation_top);
    REJECT_NESTED_PREFLIGHT(target_is_different);

    MFWeChatNestedRouteCompactionInput compact = ReadyNestedCompaction();
    MFWeChatNestedRouteCompactionDecision compactDecision =
        MFWeChatNestedRouteCompactionDecisionMake(compact);
    assert(compactDecision.admitted);
    assert(compactDecision.remove_index == 3);
    assert(compactDecision.expected_final_count == 4);
#define REJECT_NESTED_COMPACTION(field) do { \
    compact = ReadyNestedCompaction(); \
    compact.field = false; \
    assert(!MFWeChatNestedRouteCompactionDecisionMake(compact).admitted); \
} while (0)
    REJECT_NESTED_COMPACTION(nested_route);
    REJECT_NESTED_COMPACTION(process_generation_matches);
    REJECT_NESTED_COMPACTION(same_navigation);
    REJECT_NESTED_COMPACTION(same_window);
    REJECT_NESTED_COMPACTION(same_scene);
    REJECT_NESTED_COMPACTION(original_prefix_unchanged);
    REJECT_NESTED_COMPACTION(controllers_distinct);
    compact = ReadyNestedCompaction();
    compact.current_stack_count = 4;
    assert(!MFWeChatNestedRouteCompactionDecisionMake(compact).admitted);
    compact = ReadyNestedCompaction();
    compact.origin_index = 1;
    assert(!MFWeChatNestedRouteCompactionDecisionMake(compact).admitted);
    compact = ReadyNestedCompaction();
    compact.previous_target_index = 2;
    assert(!MFWeChatNestedRouteCompactionDecisionMake(compact).admitted);
    compact = ReadyNestedCompaction();
    compact.new_target_index = 3;
    assert(!MFWeChatNestedRouteCompactionDecisionMake(compact).admitted);

    MFWeChatVisibleSelectionInput selection = {
        .main_thread = true,
        .host_matched = true,
        .controller_is_current_visible = true,
        .controller_is_chat = true,
        .contact_contract_exact = true,
        .mapped_record_present = true,
    };
    assert(MFWeChatVisibleSelectionDecisionMake(selection) ==
        MFWeChatVisibleSelectionDecisionSelect);
    selection.mapped_record_present = false;
    assert(MFWeChatVisibleSelectionDecisionMake(selection) ==
        MFWeChatVisibleSelectionDecisionClear);
    selection.controller_is_chat = false;
    assert(MFWeChatVisibleSelectionDecisionMake(selection) ==
        MFWeChatVisibleSelectionDecisionClear);
    selection.controller_is_current_visible = false;
    assert(MFWeChatVisibleSelectionDecisionMake(selection) ==
        MFWeChatVisibleSelectionDecisionIgnore);
    selection.controller_is_current_visible = true;
    selection.main_thread = false;
    assert(MFWeChatVisibleSelectionDecisionMake(selection) ==
        MFWeChatVisibleSelectionDecisionIgnore);

    return 0;
}
