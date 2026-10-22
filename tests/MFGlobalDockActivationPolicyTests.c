#include "../QuickReply/App/MFGlobalDockActivationPolicy.h"

#include <stdio.h>
#include <stdlib.h>

static void MFAssert(int condition, const char *message) {
    if (condition) {
        return;
    }
    fprintf(stderr, "MFGlobalDockActivationPolicy test failed: %s\n",
            message);
    exit(1);
}

static void MFTestNativeRoutePreparation(void) {
    MFAssert(MFGlobalDockNativeRouteSurfaceContractReady(
                 true, true, true, true, true, true, false, false, true,
                 false),
             "an off-tab native target must not require its navigation view "
             "to be attached before the provider runs");
    MFAssert(!MFGlobalDockNativeRouteSurfaceContractReady(
                 true, true, true, true, true, true, false, false, true,
                 true),
             "a selected target must still belong to the foreground window");
    MFAssert(!MFGlobalDockNativeRouteSurfaceContractReady(
                 true, true, true, true, true, true, true, false, true,
                 false),
             "an off-tab navigation attached to another window must fail "
             "closed");
    MFAssert(!MFGlobalDockNativeRouteSurfaceContractReady(
                 true, true, true, true, false, true, false, false, true,
                 false),
             "an inactive foreground scene must fail closed");

    MFGlobalDockNativeRoutePreparation direct =
        MFGlobalDockNativeRoutePreparationMake(true, false, false);
    MFAssert(direct.route_ready,
             "a valid non-target source must admit the native route");
    MFAssert(direct.capture_origin,
             "a non-target source must capture its origin");
    MFAssert(!direct.mutate_selected_tab,
             "native route preparation must never preselect the message tab");

    MFGlobalDockNativeRoutePreparation already_target =
        MFGlobalDockNativeRoutePreparationMake(true, true, false);
    MFAssert(already_target.route_ready,
             "the selected message surface must remain route-ready");
    MFAssert(!already_target.capture_origin,
             "the selected message surface must not create a cross-tab return");
    MFAssert(!already_target.mutate_selected_tab,
             "the selected message surface needs no tab mutation");

    MFGlobalDockNativeRoutePreparation invalid_surface =
        MFGlobalDockNativeRoutePreparationMake(false, false, false);
    MFAssert(!invalid_surface.route_ready &&
                 !invalid_surface.capture_origin &&
                 !invalid_surface.mutate_selected_tab,
             "an invalid foreground surface must fail closed");

    MFGlobalDockNativeRoutePreparation modal =
        MFGlobalDockNativeRoutePreparationMake(true, false, true);
    MFAssert(!modal.route_ready && !modal.capture_origin,
             "a presented controller must not be dismissed by QQ preparation");
}

static void MFTestEarlyReturnAdmission(void) {
    MFAssert(MFGlobalDockReturnRestoreAdmitted(
                 true, false, false, true, true, true, true),
             "a committed exact message root must restore before display");
    MFAssert(!MFGlobalDockReturnRestoreAdmitted(
                 false, false, false, true, true, true, true),
             "missing return context must fail closed");
    MFAssert(!MFGlobalDockReturnRestoreAdmitted(
                 true, true, false, true, true, true, true),
             "an uncommitted route must not restore through its transient list");
    MFAssert(!MFGlobalDockReturnRestoreAdmitted(
                 true, false, true, true, true, true, true),
             "an in-flight route must not restore through its transient list");
    MFAssert(!MFGlobalDockReturnRestoreAdmitted(
                 true, false, false, false, true, true, true),
             "a non-root navigation stack must not restore");
    MFAssert(!MFGlobalDockReturnRestoreAdmitted(
                 true, false, false, true, false, true, true),
             "a non-target tab must not consume the return context");
    MFAssert(!MFGlobalDockReturnRestoreAdmitted(
                 true, false, false, true, true, false, true),
             "a different window must not consume the return context");
    MFAssert(!MFGlobalDockReturnRestoreAdmitted(
                 true, false, false, true, true, true, false),
             "a different scene must not consume the return context");
}

int main(void) {
    MFTestNativeRoutePreparation();
    MFTestEarlyReturnAdmission();
    puts("MFGlobalDockActivationPolicy tests passed");
    return 0;
}
