#ifndef MFGlobalDockActivationPolicy_h
#define MFGlobalDockActivationPolicy_h

#include <stdbool.h>

typedef struct {
    bool route_ready;
    bool capture_origin;
    bool mutate_selected_tab;
} MFGlobalDockNativeRoutePreparation;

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
);

MFGlobalDockNativeRoutePreparation MFGlobalDockNativeRoutePreparationMake(
    bool surface_contract_ready,
    bool target_selected,
    bool modal_present
);

bool MFGlobalDockReturnRestoreAdmitted(
    bool context_ready,
    bool awaiting_commit,
    bool activation_in_flight,
    bool exact_root,
    bool target_selected,
    bool same_window,
    bool same_scene
);

#endif
