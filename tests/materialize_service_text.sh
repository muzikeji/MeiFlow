#!/bin/sh
# The small-window service as one text for the source guards (audit D14,
# 2026-10-26). The admission controller comes first: it compiles the Router
# slice, and a guard that slices the first method of a selector must see the
# slice body, not the service's one-line forwarder. Then the service with its
# slices, then the bundle session (the worker-only slices, audit D1), then the
# internal header the units share (the constants and
# helpers the Router slice used from the service file).
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_SERVICE_DIR=$(dirname "$MF_TEST_DIR")/SmallWindow/Service

sh "$MF_TEST_DIR/materialize_local_includes.sh" \
    "$MF_SERVICE_DIR/MFSmallWindowAdmissionController.m"
# the lock-state recovery controller (audit D19 follow-up) next
sh "$MF_TEST_DIR/materialize_local_includes.sh" \
    "$MF_SERVICE_DIR/MFSmallWindowLockRecoveryController.m"
# the AppSwitcher visual occlusion controller (2026-10-27) next
sh "$MF_TEST_DIR/materialize_local_includes.sh" \
    "$MF_SERVICE_DIR/MFSmallWindowSwitcherOcclusionController.m"
# the root reporting controller (2026-10-27) next
sh "$MF_TEST_DIR/materialize_local_includes.sh" \
    "$MF_SERVICE_DIR/MFSmallWindowReportingController.m"
sh "$MF_TEST_DIR/materialize_local_includes.sh" \
    "$MF_SERVICE_DIR/MFSmallWindowService.m"
sh "$MF_TEST_DIR/materialize_local_includes.sh" \
    "$MF_SERVICE_DIR/MFSmallWindowBundleSession.m"
cat "$MF_SERVICE_DIR/MFSmallWindowServiceInternal.h"
