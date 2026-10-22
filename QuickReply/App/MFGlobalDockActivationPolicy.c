#include "MFGlobalDockActivationPolicy.h"

bool MFGlobalDockNativeRouteSurfaceContractReady(
    bool tab_present,
    bool target_child_present,
    bool selected_child_present,
    bool foreground_window_present,
    bool foreground_scene_active,
    bool tab_window_matches,
    bool navigation_window_present,
    bool navigation_window_matches,
    bool root_contains_tab,
    bool target_selected
) {
    return tab_present && target_child_present && selected_child_present &&
        foreground_window_present && foreground_scene_active &&
        tab_window_matches && root_contains_tab &&
        ((!navigation_window_present && !target_selected) ||
         navigation_window_matches);
}

MFGlobalDockNativeRoutePreparation MFGlobalDockNativeRoutePreparationMake(
    bool surface_contract_ready,
    bool target_selected,
    bool modal_present
) {
    const bool route_ready = surface_contract_ready && !modal_present;
    MFGlobalDockNativeRoutePreparation decision = {
        .route_ready = route_ready,
        .capture_origin = route_ready && !target_selected,
        .mutate_selected_tab = false,
    };
    return decision;
}

bool MFGlobalDockReturnRestoreAdmitted(
    bool context_ready,
    bool awaiting_commit,
    bool activation_in_flight,
    bool exact_root,
    bool target_selected,
    bool same_window,
    bool same_scene
) {
    return context_ready && !awaiting_commit && !activation_in_flight &&
        exact_root && target_selected && same_window && same_scene;
}
