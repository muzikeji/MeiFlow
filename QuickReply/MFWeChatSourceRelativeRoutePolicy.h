#ifndef MF_WECHAT_SOURCE_RELATIVE_ROUTE_POLICY_H
#define MF_WECHAT_SOURCE_RELATIVE_ROUTE_POLICY_H

#include <stdbool.h>
#include <stddef.h>

typedef struct {
    bool main_thread;
    bool host_matched;
    bool target_contact_exact;
    bool manager_proxy_exact;
    bool push_other_signature_exact;
    bool visible_navigation_present;
    bool visible_window_present;
    bool foreground_scene;
    bool controller_observer_ready;
    bool request_in_flight;
    bool return_transaction_active;
    bool nested_route_eligible;
} MFWeChatSourceRoutePreflightInput;

typedef struct {
    bool return_transaction_active;
    bool process_generation_matches;
    bool visible_source_is_current_target;
    bool same_navigation;
    bool same_window;
    bool same_scene;
    bool source_stack_is_original_plus_one;
    bool original_prefix_unchanged;
    bool current_target_is_navigation_top;
    bool target_is_different;
} MFWeChatNestedRoutePreflightInput;

typedef struct {
    bool nested_route;
    bool process_generation_matches;
    bool same_navigation;
    bool same_window;
    bool same_scene;
    bool original_prefix_unchanged;
    bool controllers_distinct;
    size_t original_prefix_count;
    size_t current_stack_count;
    size_t origin_index;
    size_t previous_target_index;
    size_t new_target_index;
} MFWeChatNestedRouteCompactionInput;

typedef struct {
    bool admitted;
    size_t remove_index;
    size_t expected_final_count;
} MFWeChatNestedRouteCompactionDecision;

typedef struct {
    bool native_invocation_returned;
    bool appearing_controller_is_pending_target;
    bool target_contact_matches;
    bool same_navigation;
    bool same_window;
    bool same_scene;
    bool stack_incremented_by_one;
    bool target_is_navigation_top;
    bool target_in_window;
} MFWeChatSourceRouteSettleInput;

typedef struct {
    bool return_transaction_active;
    bool process_generation_matches;
    bool appearing_controller_is_source;
    bool same_navigation;
    bool same_window;
    bool same_scene;
    bool source_stack_restored;
    bool source_is_navigation_top;
    bool target_absent_from_stack;
    bool request_in_flight;
} MFWeChatSourceRouteReturnInput;

typedef enum {
    MFWeChatVisibleSelectionDecisionIgnore = 0,
    MFWeChatVisibleSelectionDecisionClear,
    MFWeChatVisibleSelectionDecisionSelect,
} MFWeChatVisibleSelectionDecision;

typedef struct {
    bool main_thread;
    bool host_matched;
    bool controller_is_current_visible;
    bool controller_is_chat;
    bool contact_contract_exact;
    bool mapped_record_present;
} MFWeChatVisibleSelectionInput;

bool MFWeChatSourceRoutePreflightAccepts(
    MFWeChatSourceRoutePreflightInput input);
bool MFWeChatSourceRouteSettleAccepts(
    MFWeChatSourceRouteSettleInput input);
bool MFWeChatSourceRouteReturnConsumesTransaction(
    MFWeChatSourceRouteReturnInput input);
bool MFWeChatSourceRouteBlocksActivation(
    bool request_in_flight,
    bool return_transaction_active);
bool MFWeChatSourceRouteBlocksActivationWithNestedContext(
    bool request_in_flight,
    bool return_transaction_active,
    bool nested_route_eligible);
bool MFWeChatNestedRoutePreflightAccepts(
    MFWeChatNestedRoutePreflightInput input);
MFWeChatNestedRouteCompactionDecision
MFWeChatNestedRouteCompactionDecisionMake(
    MFWeChatNestedRouteCompactionInput input);
MFWeChatVisibleSelectionDecision MFWeChatVisibleSelectionDecisionMake(
    MFWeChatVisibleSelectionInput input);

#endif
