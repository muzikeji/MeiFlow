#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_SMALL_WINDOW_INCLUDE_PATHS="$MF_PROJECT_DIR:$MF_PROJECT_DIR/SmallWindow/Core:$MF_PROJECT_DIR/SmallWindow/Geometry:$MF_PROJECT_DIR/SmallWindow/Scene:$MF_PROJECT_DIR/SmallWindow/Presentation:$MF_PROJECT_DIR/SmallWindow/Interaction:$MF_PROJECT_DIR/SmallWindow/Service"
if [ -n "${CPATH:-}" ]; then
    CPATH="$MF_SMALL_WINDOW_INCLUDE_PATHS:$CPATH"
else
    CPATH="$MF_SMALL_WINDOW_INCLUDE_PATHS"
fi
export CPATH
MF_GEOMETRY_TEST_BINARY=$(mktemp /private/tmp/mf-barrage-geometry.XXXXXX)
MF_BRIDGE_FOREGROUND_TEST_BINARY=$(mktemp /private/tmp/mf-bridge-foreground.XXXXXX)
MF_SMALL_WINDOW_TEST_BINARY=$(mktemp /private/tmp/mf-small-window-state.XXXXXX)
MF_SMALL_WINDOW_SURFACE_LEASE_TEST_BINARY=$(mktemp /private/tmp/mf-small-window-surface-lease.XXXXXX)
MF_SMALL_WINDOW_OPEN_ROUTE_POLICY_TEST_BINARY=$(mktemp /private/tmp/mf-small-window-open-route-policy.XXXXXX)
MF_SMALL_WINDOW_BOOTSTRAP_UNDERLAY_POLICY_TEST_BINARY=$(mktemp /private/tmp/mf-small-window-bootstrap-underlay-policy.XXXXXX)
MF_SMALL_WINDOW_COLD_BOOTSTRAP_POLICY_TEST_BINARY=$(mktemp /private/tmp/mf-small-window-cold-bootstrap-policy.XXXXXX)
MF_SMALL_WINDOW_WORKSPACE_ISSUANCE_GATE_TEST_BINARY=$(mktemp /private/tmp/mf-small-window-workspace-issuance-gate.XXXXXX)
MF_SMALL_WINDOW_BOOTSTRAP_REVEAL_POLICY_TEST_BINARY=$(mktemp /private/tmp/mf-small-window-bootstrap-reveal-policy.XXXXXX)
MF_SCENE_ORIENTATION_EVIDENCE_POLICY_TEST_BINARY=$(mktemp /private/tmp/mf-scene-orientation-evidence-policy.XXXXXX)
MF_SMALL_WINDOW_INTERACTION_TEST_BINARY=$(mktemp /private/tmp/mf-small-window-interaction.XXXXXX)
MF_SMALL_WINDOW_LIGHTWEIGHT_GEOMETRY_TEST_BINARY=$(mktemp /private/tmp/mf-small-window-lightweight-geometry.XXXXXX)
MF_SMALL_WINDOW_ORIENTATION_GEOMETRY_TEST_BINARY=$(mktemp /private/tmp/mf-small-window-orientation-geometry.XXXXXX)
MF_SMALL_WINDOW_NATIVE_SCENE_GEOMETRY_TEST_BINARY=$(mktemp /private/tmp/mf-small-window-native-scene-geometry.XXXXXX)
MF_SMALL_WINDOW_PRESENTATION_GEOMETRY_TEST_BINARY=$(mktemp /private/tmp/mf-small-window-presentation-geometry.XXXXXX)
MF_SMALL_WINDOW_STARTUP_ROLE_GEOMETRY_TEST_BINARY=$(mktemp /private/tmp/mf-small-window-startup-role-geometry.XXXXXX)
MF_SMALL_WINDOW_NATIVE_LANDSCAPE_TEST_BINARY=$(mktemp /private/tmp/mf-small-window-native-landscape.XXXXXX)
MF_SMALL_WINDOW_DISPLAY_BASIS_TEST_BINARY=$(mktemp /private/tmp/mf-small-window-display-basis.XXXXXX)
MF_SMALL_WINDOW_NATIVE_SURFACE_READINESS_TEST_BINARY=$(mktemp /private/tmp/mf-small-window-native-surface-readiness.XXXXXX)
MF_SMALL_WINDOW_LANDSCAPE_WORKSPACE_TEST_BINARY=$(mktemp /private/tmp/mf-small-window-landscape-workspace.XXXXXX)
MF_FULLSCREEN_SHRINK_GEOMETRY_TEST_BINARY=$(mktemp /private/tmp/mf-fullscreen-shrink-geometry.XXXXXX)
MF_SMALL_WINDOW_OPEN_TRANSACTION_TEST_BINARY=$(mktemp /private/tmp/mf-small-window-open-transaction.XXXXXX)
MF_SCENE_SURFACE_COLD_RESERVATION_TEST_BINARY=$(mktemp /private/tmp/mf-scene-surface-cold-reservation.XXXXXX)
MF_SMALL_WINDOW_APP_CATALOG_TEST_BINARY=$(mktemp /private/tmp/mf-small-window-app-catalog.XXXXXX)
MF_LIFECYCLE_STORE_TEST_BINARY=$(mktemp /private/tmp/mf-lifecycle-store.XXXXXX)
MF_REPORT_STORE_TEST_BINARY=$(mktemp /private/tmp/mf-report-store.XXXXXX)
MF_TASK_BRIDGE_POLICY_TEST_BINARY=$(mktemp /private/tmp/mf-task-bridge-policy.XXXXXX)
MF_OWNER_RESOLUTION_TEST_BINARY=$(mktemp /private/tmp/mf-owner-resolution.XXXXXX)
MF_SESSION_REGISTRY_TEST_BINARY=$(mktemp /private/tmp/mf-session-registry.XXXXXX)
MF_LAUNCHER_WINDOW_LEVEL_TEST_BINARY=$(mktemp /private/tmp/mf-launcher-window-level.XXXXXX)
MF_LAUNCHER_ORIENTATION_POLICY_TEST_BINARY=$(mktemp /private/tmp/mf-launcher-orientation-policy.XXXXXX)
MF_QUICK_REPLY_PLATFORM_TEST_BINARY=$(mktemp /private/tmp/mf-quick-reply-platform.XXXXXX)
MF_QUICK_REPLY_PROJECTION_TEST_BINARY=$(mktemp /private/tmp/mf-quick-reply-projection.XXXXXX)
MF_QUICK_REPLY_TRANSPORT_BOUNDARY_TEST_BINARY=$(mktemp /private/tmp/mf-quick-reply-transport.XXXXXX)
MF_WECHAT_KVO_CONTROLLER_TEST_BINARY=$(mktemp /private/tmp/mf-wechat-kvo-controller.XXXXXX)
MF_WECHAT_NOTIFICATION_IDENTITY_TEST_BINARY=$(mktemp /private/tmp/mf-wechat-notification-identity.XXXXXX)
MF_RUNTIME_SUPPORT_TEST_BINARY=$(mktemp /private/tmp/mf-runtime-support.XXXXXX)
MF_ABI_CONTRACT_METADATA_TEST_BINARY=$(mktemp /private/tmp/mf-abi-contract-metadata.XXXXXX)
MF_ABI_CAPABILITY_RESOLVER_TEST_BINARY=$(mktemp /private/tmp/mf-abi-capability-resolver.XXXXXX)
MF_LIVE_DISPLAY_STATE_TEST_BINARY=$(mktemp /private/tmp/mf-live-display-state.XXXXXX)
MF_DOCK_INTERACTION_POLICY_TEST_BINARY=$(mktemp /private/tmp/mf-dock-interaction-policy.XXXXXX)
MF_QQ_LIVE_NATIVE_KEY_TEST_BINARY=$(mktemp /private/tmp/mf-qq-live-native-key.XXXXXX)
MF_QQ_DISPLAY_CAPABILITY_TEST_BINARY=$(mktemp /private/tmp/mf-qq-display-capability.XXXXXX)
MF_SERVICE_SOURCE=$(mktemp /private/tmp/mf-small-window-run-source.XXXXXX)
trap 'rm -f "$MF_GEOMETRY_TEST_BINARY" "$MF_BRIDGE_FOREGROUND_TEST_BINARY" "$MF_SMALL_WINDOW_TEST_BINARY" "$MF_SMALL_WINDOW_SURFACE_LEASE_TEST_BINARY" "$MF_SMALL_WINDOW_OPEN_ROUTE_POLICY_TEST_BINARY" "$MF_SMALL_WINDOW_BOOTSTRAP_UNDERLAY_POLICY_TEST_BINARY" "$MF_SMALL_WINDOW_COLD_BOOTSTRAP_POLICY_TEST_BINARY" "$MF_SMALL_WINDOW_WORKSPACE_ISSUANCE_GATE_TEST_BINARY" "$MF_SMALL_WINDOW_BOOTSTRAP_REVEAL_POLICY_TEST_BINARY" "$MF_SCENE_ORIENTATION_EVIDENCE_POLICY_TEST_BINARY" "$MF_SMALL_WINDOW_LIGHTWEIGHT_GEOMETRY_TEST_BINARY" "$MF_SMALL_WINDOW_ORIENTATION_GEOMETRY_TEST_BINARY" "$MF_SMALL_WINDOW_NATIVE_SCENE_GEOMETRY_TEST_BINARY" "$MF_SMALL_WINDOW_STARTUP_ROLE_GEOMETRY_TEST_BINARY" "$MF_SMALL_WINDOW_NATIVE_LANDSCAPE_TEST_BINARY" "$MF_SMALL_WINDOW_DISPLAY_BASIS_TEST_BINARY" "$MF_SMALL_WINDOW_NATIVE_SURFACE_READINESS_TEST_BINARY" "$MF_SMALL_WINDOW_LANDSCAPE_WORKSPACE_TEST_BINARY" "$MF_FULLSCREEN_SHRINK_GEOMETRY_TEST_BINARY" "$MF_SMALL_WINDOW_OPEN_TRANSACTION_TEST_BINARY" "$MF_SCENE_SURFACE_COLD_RESERVATION_TEST_BINARY" "$MF_SMALL_WINDOW_APP_CATALOG_TEST_BINARY" "$MF_LIFECYCLE_STORE_TEST_BINARY" "$MF_REPORT_STORE_TEST_BINARY" "$MF_TASK_BRIDGE_POLICY_TEST_BINARY" "$MF_OWNER_RESOLUTION_TEST_BINARY" "$MF_SESSION_REGISTRY_TEST_BINARY" "$MF_LAUNCHER_WINDOW_LEVEL_TEST_BINARY" "$MF_LAUNCHER_ORIENTATION_POLICY_TEST_BINARY" "$MF_QUICK_REPLY_PLATFORM_TEST_BINARY" "$MF_QUICK_REPLY_PROJECTION_TEST_BINARY" "$MF_QUICK_REPLY_TRANSPORT_BOUNDARY_TEST_BINARY" "$MF_WECHAT_KVO_CONTROLLER_TEST_BINARY" "$MF_WECHAT_NOTIFICATION_IDENTITY_TEST_BINARY" "$MF_RUNTIME_SUPPORT_TEST_BINARY" "$MF_ABI_CONTRACT_METADATA_TEST_BINARY" "$MF_ABI_CAPABILITY_RESOLVER_TEST_BINARY" "$MF_LIVE_DISPLAY_STATE_TEST_BINARY" "$MF_DOCK_INTERACTION_POLICY_TEST_BINARY" "$MF_QQ_LIVE_NATIVE_KEY_TEST_BINARY" "$MF_QQ_DISPLAY_CAPABILITY_TEST_BINARY" "$MF_SERVICE_SOURCE"' EXIT HUP INT TERM

# Audit D14 / D1: the service text is the admission controller, the root service,
# the bundle session and the internal header.
sh "$MF_TEST_DIR/materialize_service_text.sh" > "$MF_SERVICE_SOURCE"
sh "$MF_TEST_DIR/MFVisualLifecycleTests.sh"
sh "$MF_TEST_DIR/MFPreparedReceiverTests.sh"
sh "$MF_TEST_DIR/MFVisualMonitorTests.sh"
sh "$MF_TEST_DIR/MFSceneTransitionTests.sh"
sh "$MF_TEST_DIR/MFWorkspaceVisualHandoffTests.sh"
python3 "$MF_TEST_DIR/MFSettingsEntryTests.py"
sh "$MF_TEST_DIR/MFSettingsRoundedIconTests.sh"
sh "$MF_TEST_DIR/MFEdgePresentationTests.sh"
sh "$MF_TEST_DIR/MFHandoffConsumerActivationTests.sh"
sh "$MF_TEST_DIR/MFNativeSceneLayerSetTests.sh"
sh "$MF_TEST_DIR/MFContentLayoutTests.sh"
sh "$MF_TEST_DIR/MFContentLayoutRoutingTests.sh"
sh "$MF_TEST_DIR/MFSceneDestructionLifetimeTests.sh"
sh "$MF_TEST_DIR/MFQuickItemDiscoveryLifetimeTests.sh"
sh "$MF_TEST_DIR/MFLockRecoveryCallbackLifetimeTests.sh"
sh "$MF_TEST_DIR/MFDockPinPersistenceTests.sh"
sh "$MF_TEST_DIR/MFKeyboardMountLifetimeTests.sh"
sh "$MF_TEST_DIR/MFKeyboardCarrierBottomAnchorTests.sh"
sh "$MF_TEST_DIR/MFFullscreenCandidateLifetimeTests.sh"
sh "$MF_TEST_DIR/MFMorePanelLifecycleTests.sh"
sh "$MF_TEST_DIR/MFFullscreenDeferredHandoffTests.sh"
sh "$MF_TEST_DIR/MFFullscreenGestureDeliveryTests.sh"
sh "$MF_TEST_DIR/MFFullscreenDisplayCoordinatesTests.sh"
sh "$MF_TEST_DIR/MFCloseVisualDeadlineTests.sh"
sh "$MF_TEST_DIR/MFMorePanelGeometryTests.sh"
sh "$MF_TEST_DIR/MFSmallWindowInitialLayoutTests.sh"
sh "$MF_TEST_DIR/MFFactoryResetPathTests.sh"
sh "$MF_TEST_DIR/MFAuditRemediationTests.sh"
sh "$MF_TEST_DIR/MFQuickSessionDockRevocationTests.sh"
sh "$MF_TEST_DIR/MFQQVisibleConversationTests.sh"
sh "$MF_TEST_DIR/MFQQMyComputerDockTests.sh"
sh "$MF_TEST_DIR/MFLiveMemberAssetsTests.sh"
sh "$MF_TEST_DIR/MFPlatformCommandDrainTests.sh"
sh "$MF_TEST_DIR/MFPlatformAcknowledgementTests.sh"
sh "$MF_TEST_DIR/MFPlatformConnectionRecoveryTests.sh"
sh "$MF_TEST_DIR/MFPlatformCommandConnectionTests.sh"
sh "$MF_TEST_DIR/MFPlatformClientContractTests.sh"
sh "$MF_TEST_DIR/MFBridgeCoreContractTests.sh"
sh "$MF_TEST_DIR/MFNotificationChallengeLifetimeTests.sh"
sh "$MF_TEST_DIR/MFBarrageBridgeDeliveryTests.sh"
sh "$MF_TEST_DIR/MFBarrageFullscreenPolicyTests.sh"
sh "$MF_TEST_DIR/MFKeyboardDismissalIntentTests.sh"
sh "$MF_TEST_DIR/MFKeyboardStateDeliveryTests.sh"
sh "$MF_TEST_DIR/MFDouyinAuthoritativeEmptySourceTests.sh"
sh "$MF_TEST_DIR/MFDouyinCachedAvatarTests.sh"
sh "$MF_TEST_DIR/MFDouyinInventoryRefreshPolicyTests.sh"
sh "$MF_TEST_DIR/MFDouyinSteadyInventoryWiringTests.sh"
sh "$MF_TEST_DIR/MFDouyinFullLoadRetrySourceTests.sh"
sh "$MF_TEST_DIR/MFDouyinRetryAndEmptySourceTests.sh"
sh "$MF_TEST_DIR/MFDouyinRefreshCoalescingSourceTests.sh"
sh "$MF_TEST_DIR/MFSmallWindowWhiteBarCompletionTests.sh"
sh "$MF_TEST_DIR/run_small_window_three_roles.sh"
sh "$MF_TEST_DIR/run_small_window_role_intents.sh"
sh "$MF_TEST_DIR/MFSmallWindowRoleExecutionTests.sh"
sh "$MF_TEST_DIR/run_small_window_input_policy.sh"
sh "$MF_TEST_DIR/run_small_window_system_input.sh"
sh "$MF_TEST_DIR/MFSmallWindowKeyboardOwnershipTests.sh"
sh "$MF_TEST_DIR/MFSmallWindowAnimatedHitGeometryTests.sh"
sh "$MF_TEST_DIR/MFSmallWindowPhysicalMiniGeometryTests.sh"
sh "$MF_TEST_DIR/MFSmallWindowFormPositionTests.sh"
sh "$MF_TEST_DIR/MFKeyboardFrameTransportTests.sh"
sh "$MF_TEST_DIR/MFSmallWindowHardBoundarySourceTests.sh"
sh "$MF_TEST_DIR/MFSceneStateDeliveryTests.sh"
sh "$MF_TEST_DIR/MFAppClientPolicyTests.sh"
sh "$MF_TEST_DIR/MFDiagnosticPulseTests.sh"
sh "$MF_TEST_DIR/MFAppDiagnosticHooksTests.sh"
sh "$MF_TEST_DIR/MFCameraAccessPolicyTests.sh"
sh "$MF_TEST_DIR/MFCameraIPCBridgeTests.sh"
sh "$MF_TEST_DIR/MFCameraScopeLifecycleTests.sh"
sh "$MF_TEST_DIR/MFCameraDaemonHooksTests.sh"
sh "$MF_TEST_DIR/MFCameraDaemonStallFallbackTests.sh"
sh "$MF_TEST_DIR/run_live_objects.sh"
sh "$MF_TEST_DIR/run_task_snapshot_persist.sh"
sh "$MF_TEST_DIR/MFSelectorFamilyOwnershipSourceTests.sh"
sh "$MF_TEST_DIR/run_handoff_presenter_replacement.sh"
sh "$MF_TEST_DIR/run_existing_scene_replacement_gate.sh"
sh "$MF_TEST_DIR/run_keyboard_frame_republish.sh"
sh "$MF_TEST_DIR/MFKeyboardInputSetCornerTests.sh"
sh "$MF_TEST_DIR/MFLandscapeHomeReturnCloseSourceTests.sh"
sh "$MF_TEST_DIR/MFLauncherRotationTransitionSourceTests.sh"
sh "$MF_TEST_DIR/MFLauncherVisibilityLogTests.sh"
sh "$MF_TEST_DIR/MFLauncherOrbVisibilitySourceTests.sh"
sh "$MF_TEST_DIR/MFWindowRotationOpacitySourceTests.sh"
sh "$MF_TEST_DIR/MFLauncherWindowOrientationLockSourceTests.sh"
sh "$MF_TEST_DIR/MFOverlayWindowDisplaySpaceSourceTests.sh"
sh "$MF_TEST_DIR/MFDisplayMappingReflowSourceTests.sh"
sh "$MF_TEST_DIR/MFOverlayWindowOrientationLockSourceTests.sh"
sh "$MF_TEST_DIR/MFKeyboardCarrierOrientationLockSourceTests.sh"
sh "$MF_TEST_DIR/MFTransientWindowOrientationLockSourceTests.sh"
sh "$MF_TEST_DIR/MFIOS16ContractGenerationsSourceTests.sh"
sh "$MF_TEST_DIR/MFExistingSceneResumeGateDiagnosticsSourceTests.sh"
sh "$MF_TEST_DIR/MFExternalApplicationRouterTests.sh"
sh "$MF_TEST_DIR/MFSmallWindowWorkspaceRestorationTests.sh"
sh "$MF_TEST_DIR/MFFullscreenWorkspaceIssuanceTests.sh"
sh "$MF_TEST_DIR/run_small_window_request_outcome.sh"
sh "$MF_TEST_DIR/MFSmallWindowDockHostingTests.sh"
sh "$MF_TEST_DIR/MFSmallWindowNotificationOutcomeWiringTests.sh"
sh "$MF_TEST_DIR/MFSmallWindowReplacementOutcomeTests.sh"
sh "$MF_TEST_DIR/MFSmallWindowRetainedBackgroundTaskAliasTests.sh"
sh "$MF_TEST_DIR/MFBusinessIntentRegressionTests.sh"
sh "$MF_TEST_DIR/MFSmallWindowCloseIntentTests.sh"
sh "$MF_TEST_DIR/MFSceneBackgroundReadbackTests.sh"
sh "$MF_TEST_DIR/MFDockHostIntentTests.sh"
sh "$MF_TEST_DIR/MFBlacklistRestoreInteractionTests.sh"
sh "$MF_TEST_DIR/MFBlacklistPreviewRefreshTests.sh"
sh "$MF_TEST_DIR/MFDockVisibilityCommitTests.sh"
sh "$MF_TEST_DIR/MFWeChatSelectionRecoveryTests.sh"
sh "$MF_TEST_DIR/MFWeChatBindingRefreshTests.sh"
sh "$MF_TEST_DIR/MFWeChatInventoryRoundTests.sh"
sh "$MF_TEST_DIR/MFWeChatDisplayProjectionReadinessTests.sh"
sh "$MF_TEST_DIR/MFWeChatNotificationLookupReadinessTests.sh"
sh "$MF_TEST_DIR/MFLiveUnreadAuthorityTests.sh"
sh "$MF_TEST_DIR/MFPlatformIntentAdmissionTests.sh"
sh "$MF_TEST_DIR/MFUnreadDeltaOrderingTests.sh"
sh "$MF_TEST_DIR/MFSmallWindowShrinkCapacityTests.sh"
sh "$MF_TEST_DIR/MFPlatformNativeAccessTests.sh"
sh "$MF_TEST_DIR/run_barrage_schedule_admission.sh"
sh "$MF_TEST_DIR/run_quick_reply_live_mapping_lifecycle.sh"
sh "$MF_TEST_DIR/run_live_inventory_completeness.sh"
sh "$MF_TEST_DIR/MFWeChatMainListMembershipTests.sh"
sh "$MF_TEST_DIR/run_live_inventory_publication_epoch.sh"
sh "$MF_TEST_DIR/run_qq_live_publication_epoch.sh"
sh "$MF_TEST_DIR/MFLivePublicationLookupOrderingTests.sh"
sh "$MF_TEST_DIR/run_qq_live_inventory_projection.sh"
sh "$MF_TEST_DIR/run_wechat_live_asset_projection.sh"
sh "$MF_TEST_DIR/MFResponsibilitySliceSourceTests.sh"
sh "$MF_TEST_DIR/MFSmallWindowMorePanelSourceTests.sh"
sh "$MF_TEST_DIR/MFBarrageLifecycleSourceTests.sh"
sh "$MF_TEST_DIR/MFBarrageNoHostRetentionSourceTests.sh"
sh "$MF_TEST_DIR/MFBarrageHostLifecycleTests.sh"
sh "$MF_TEST_DIR/MFBarrageAdmissionDedupSourceTests.sh"
sh "$MF_TEST_DIR/MFPlatformConversationABIDiagnosticSourceTests.sh"
sh "$MF_TEST_DIR/MFPlatformABIRegistryBindingTests.sh"
sh "$MF_TEST_DIR/MFABICapabilityResolverSourceTests.sh"
sh "$MF_TEST_DIR/run_douyin_runtime_capability.sh"
sh "$MF_TEST_DIR/MFDouyinCurrentPrefixPublicationSourceTests.sh"
sh "$MF_TEST_DIR/MFNotificationDiagnosticSourceTests.sh"
sh "$MF_TEST_DIR/MFNotificationLiveV2SourceTests.sh"
sh "$MF_TEST_DIR/MFQQNotificationServiceIdentitySourceTests.sh"
sh "$MF_TEST_DIR/run_qq_notification_service_identity_probe.sh"
sh "$MF_TEST_DIR/MFWeChatNotificationServiceIdentitySourceTests.sh"
sh "$MF_TEST_DIR/run_wechat_notification_service_identity_probe.sh"
sh "$MF_TEST_DIR/run_wechat_local_notification_identity_producer.sh"
sh "$MF_TEST_DIR/MFWeChatLocalNotificationIdentitySourceTests.sh"
sh "$MF_TEST_DIR/run_wechat_notification_identity_material.sh"
sh "$MF_TEST_DIR/run_wechat_notification_identity_envelope.sh"
sh "$MF_TEST_DIR/run_wechat_notification_identity_activation_policy.sh"
sh "$MF_TEST_DIR/MFWeChatNotificationIdentityActivationSourceTests.sh"
sh "$MF_TEST_DIR/MFQQNotificationServiceProtobufSourceTests.sh"
sh "$MF_TEST_DIR/run_qq_notification_service_protobuf_probe.sh"
sh "$MF_TEST_DIR/run_qq_notification_identity_material.sh"
sh "$MF_TEST_DIR/run_qq_notification_identity_envelope.sh"
sh "$MF_TEST_DIR/run_qq_notification_identity_activation_policy.sh"
sh "$MF_TEST_DIR/MFQQNotificationIdentityActivationSourceTests.sh"
sh "$MF_TEST_DIR/MFNoExactControlRevisionSourceTests.sh"
sh "$MF_TEST_DIR/MFPlatformQuickReplyProductionSourceTests.sh"
sh "$MF_TEST_DIR/MFPlatformQuickReplyHookCoordinatorSourceTests.sh"
sh "$MF_TEST_DIR/MFSmallWindowShellPlanSourceTests.sh"
sh "$MF_TEST_DIR/MFSmallWindowShellPlanFixtureTests.sh"
sh "$MF_TEST_DIR/MFSmallWindowRouterWorkerSourceTests.sh"
sh "$MF_TEST_DIR/MFSmallWindowRouterDetachLifetimeTests.sh"
sh "$MF_TEST_DIR/MFSmallWindowRouterRetainedTaskTests.sh"
sh "$MF_TEST_DIR/MFSmallWindowWorkerExecutionSourceTests.sh"
sh "$MF_TEST_DIR/MFSmallWindowWorkerExecutionFixtureTests.sh"
sh "$MF_TEST_DIR/MFQuickReplyRuntimeValuesSourceTests.sh"
sh "$MF_TEST_DIR/MFQQProductionDiagnosticRetirementSourceTests.sh"
sh "$MF_TEST_DIR/MFGlobalDockProductionSourceTests.sh"
sh "$MF_TEST_DIR/MFQQDirectNativeRouteReturnSourceTests.sh"
sh "$MF_TEST_DIR/MFQQOffTabNativeSurfaceSourceTests.sh"
sh "$MF_TEST_DIR/MFQQStableLivePublicationSourceTests.sh"
sh "$MF_TEST_DIR/MFQQPseudonymousDockCoordinatorSourceTests.sh"
sh "$MF_TEST_DIR/MFQQBlacklistRestoreAllSourceTests.sh"
sh "$MF_TEST_DIR/MFQQPersistentDockSourceTests.sh"
sh "$MF_TEST_DIR/run_qq_avatar_parameter_builder.sh"
sh "$MF_TEST_DIR/run_qq_inventory_refresh_policy.sh"
sh "$MF_TEST_DIR/MFQQProductionAvatarLoaderSourceTests.sh"
sh "$MF_TEST_DIR/MFQQRealtimeNicknameSourceTests.sh"
sh "$MF_TEST_DIR/MFQQBlacklistIndividualRestoreSourceTests.sh"
sh "$MF_TEST_DIR/run_qq_blacklist_live_preview.sh"
sh "$MF_TEST_DIR/run_qq_blacklist_live_preview_client.sh"
sh "$MF_TEST_DIR/run_global_dock_activation_policy.sh"
sh "$MF_TEST_DIR/run_quick_session_dock_preference_notification_policy.sh"
sh "$MF_TEST_DIR/run_qq_stable_session_pseudonym.sh"
sh "$MF_TEST_DIR/run_qq_pseudonymous_dock_preferences.sh"
sh "$MF_TEST_DIR/MFWeChatQuickReplyEntrySourceTests.sh"
sh "$MF_TEST_DIR/MFWeChatContextProviderSourceTests.sh"
sh "$MF_TEST_DIR/MFWeChatProducerStartRecoverySourceTests.sh"
sh "$MF_TEST_DIR/MFWeChatTransientInventorySourceTests.sh"
sh "$MF_TEST_DIR/MFWeChatSourceRelativeRouteRetrySourceTests.sh"
sh "$MF_TEST_DIR/MFWeChatSessionInventorySourceTests.sh"
sh "$MF_TEST_DIR/MFWeChatInventoryHotPathSourceTests.sh"
sh "$MF_TEST_DIR/MFWeChatIdentityReaderTests.sh"
sh "$MF_TEST_DIR/run_wechat_stable_session_pseudonym.sh"
sh "$MF_TEST_DIR/run_notification_identity_challenge.sh"
sh "$MF_TEST_DIR/run_wechat_display_capability_registry.sh"
sh "$MF_TEST_DIR/run_wechat_avatar_cache_policy.sh"
sh "$MF_TEST_DIR/run_wechat_live_display_item_builder.sh"
sh "$MF_TEST_DIR/run_wechat_source_relative_route_policy.sh"
sh "$MF_TEST_DIR/MFWeChatLiveDisplaySourceTests.sh"
sh "$MF_TEST_DIR/MFSingleAccountLiveDockBoundarySourceTests.sh"
sh "$MF_TEST_DIR/MFQuickSessionDockSourceTests.sh"
sh "$MF_TEST_DIR/MFQuickReplyIntegrationSourceTests.sh"
sh "$MF_TEST_DIR/MFSmallWindowLockStateDiagnosticSourceTests.sh"
sh "$MF_TEST_DIR/MFNotificationKeyboardBoundarySourceTests.sh"
sh "$MF_TEST_DIR/MFLauncherIntentSourceTests.sh"
sh "$MF_TEST_DIR/MFImmediateCloseSourceTests.sh"
sh "$MF_TEST_DIR/MFPerformanceSourceTests.sh"
sh "$MF_TEST_DIR/MFNativeApplicationRouterTests.sh"
sh "$MF_TEST_DIR/MFFullscreenNativeAnimationTests.sh"
sh "$MF_TEST_DIR/MFSmallWindowOrientationSourceTests.sh"
sh "$MF_TEST_DIR/MFSmallWindowLandscapeWorkspaceSourceTests.sh"
sh "$MF_TEST_DIR/MFSmallWindowUnifiedArchitectureSourceTests.sh"
sh "$MF_TEST_DIR/MFDirectSceneLaunchSourceTests.sh"
sh "$MF_TEST_DIR/MFSceneOrientationAuthorityProbeSourceTests.sh"
sh "$MF_TEST_DIR/MFInterfaceOrientationValidationTests.sh"
sh "$MF_TEST_DIR/MFExistingSceneSessionTests.sh"
sh "$MF_TEST_DIR/MFColdSceneOrientationTests.sh"
sh "$MF_TEST_DIR/MFColdProcessContextTests.sh"
sh "$MF_TEST_DIR/MFColdStartupPresentationTests.sh"
sh "$MF_TEST_DIR/MFNativeStartupSurfaceOnlyTests.sh"
sh "$MF_TEST_DIR/MFNativeStartupLifecycleTests.sh"
sh "$MF_TEST_DIR/MFQueuedOpenIdentityTests.sh"
sh "$MF_TEST_DIR/MFRoleExchangeInputTests.sh"
sh "$MF_TEST_DIR/MFScenePreservationResultTests.sh"
sh "$MF_TEST_DIR/MFSystemPresentationDiagnosticsTests.sh"
sh "$MF_TEST_DIR/run_landscape_layout.sh"
sh "$MF_TEST_DIR/MFLandscapeDockLayoutTests.sh"
sh "$MF_TEST_DIR/MFPresentationSpacingTests.sh"
sh "$MF_TEST_DIR/MFLandscapeStoredPlacementTests.sh"
sh "$MF_TEST_DIR/MFPresentationContinuityTests.sh"
sh "$MF_TEST_DIR/MFLandscapeHorizontalResetTests.sh"
sh "$MF_TEST_DIR/MFNativeStartupDecisionTests.sh"
sh "$MF_TEST_DIR/MFLauncherPandaStateTests.sh"
sh "$MF_TEST_DIR/MFNativeRetainedOpenTests.sh"
sh "$MF_TEST_DIR/MFSceneOrientationSystemObserverTests.sh"
sh "$MF_TEST_DIR/MFSceneLaunchLayoutContextProbeSourceTests.sh"
sh "$MF_TEST_DIR/MFWorkspaceOrientationCleanControlSourceTests.sh"
sh "$MF_TEST_DIR/MFBootstrapHandoffSourceTests.sh"
sh "$MF_TEST_DIR/MFCrossAspectPresentationSourceTests.sh"
sh "$MF_TEST_DIR/MFAtomicBootstrapRevealSourceTests.sh"
sh "$MF_TEST_DIR/MFColdBootstrapHandoffSourceTests.sh"
sh "$MF_TEST_DIR/MFApplicationUnderlayBootstrapSourceTests.sh"
sh "$MF_TEST_DIR/MFExactSceneGeometryHandoffSourceTests.sh"
sh "$MF_TEST_DIR/MFSceneHostSelectionSourceTests.sh"
sh "$MF_TEST_DIR/MFSceneSessionRuntimeProbeSourceTests.sh"
sh "$MF_TEST_DIR/MFSceneOwnerHandoffRuntimeProbeSourceTests.sh"
sh "$MF_TEST_DIR/MFSmallWindowSurfaceReaderSourceTests.sh"
sh "$MF_TEST_DIR/MFSmallWindowSurfaceReaderTests.sh"
sh "$MF_TEST_DIR/MFSmallWindowIdentityValidatorTests.sh"
sh "$MF_TEST_DIR/run_scene_owner_handoff_controller.sh"
sh "$MF_TEST_DIR/MFSceneHandoffNativeBoundsTests.sh"
sh "$MF_TEST_DIR/MFHandoffWorkspaceLifecycleTests.sh"
sh "$MF_TEST_DIR/MFRetainedOwnerClassificationTests.sh"
sh "$MF_TEST_DIR/MFSceneProtectionAccountingTests.sh"
sh "$MF_TEST_DIR/MFScenePreparationIsolationTests.sh"
sh "$MF_TEST_DIR/MFVisualTransitionTests.sh"
sh "$MF_TEST_DIR/MFHomeGestureContinuationTests.sh"
sh "$MF_TEST_DIR/MFFullscreenShrinkReplicaTests.sh"
sh "$MF_TEST_DIR/MFFullscreenVisualHandoffSourceTests.sh"
sh "$MF_TEST_DIR/MFFullscreenGestureProgressSourceTests.sh"
sh "$MF_TEST_DIR/MFHandoffSourceRefreshTests.sh"
if ! grep -Fq '__weak MFSmallWindowSessionContext *weakCallbackContext' \
        "$MF_SERVICE_SOURCE" ||
   ! grep -Fq '__weak MFSmallWindowCoordinator *weakCallbackCoordinator' \
        "$MF_SERVICE_SOURCE"; then
    echo "MFSmallWindowService callback handlers must weak-capture context and coordinator" >&2
    exit 1
fi
if sed -n '/__weak MFSmallWindowSessionContext \*weakCallbackContext/,/- (BOOL)validateCallbackContext:/p' \
        "$MF_SERVICE_SOURCE" |
        grep -Eq 'validateCallbackContext:callbackContext|coordinator:coordinator'; then
    echo "MFSmallWindowService callback region retains a legacy strong callback owner" >&2
    exit 1
fi
if grep -Fq -- '- (void)restoreActiveWindow' "$MF_SERVICE_SOURCE" ||
   ! grep -Fq '[self.router openBundleIdentifier:context.bundleIdentifier' \
        "$MF_SERVICE_SOURCE"; then
    echo "Mini restore must route through the root selection plan" >&2
    exit 1
fi

cc -fobjc-arc -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_PROJECT_DIR/Runtime/MFRuntimeSupport.m" \
    "$MF_TEST_DIR/MFRuntimeSupportTests.m" \
    -o "$MF_RUNTIME_SUPPORT_TEST_BINARY"
"$MF_RUNTIME_SUPPORT_TEST_BINARY"

cc -std=c11 -Wall -Wextra -Werror \
    "$MF_PROJECT_DIR/Barrage/MFBarrageGeometry.c" \
    "$MF_TEST_DIR/MFBarrageGeometryTests.c" \
    -lm \
    -o "$MF_GEOMETRY_TEST_BINARY"
"$MF_GEOMETRY_TEST_BINARY"

cc -fobjc-arc -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_PROJECT_DIR/Runtime/MFInterprocessBridgeCore.m" \
    "$MF_TEST_DIR/MFInterprocessForegroundStateTests.m" \
    -o "$MF_BRIDGE_FOREGROUND_TEST_BINARY"
"$MF_BRIDGE_FOREGROUND_TEST_BINARY"

cc -std=c11 -Wall -Wextra -Werror \
    "$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowState.c" \
    "$MF_TEST_DIR/MFSmallWindowStateTests.c" \
    -o "$MF_SMALL_WINDOW_TEST_BINARY"
"$MF_SMALL_WINDOW_TEST_BINARY"

cc -std=c11 -Wall -Wextra -Werror \
    "$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowSurfaceLease.c" \
    "$MF_TEST_DIR/MFSmallWindowSurfaceLeaseTests.c" \
    -o "$MF_SMALL_WINDOW_SURFACE_LEASE_TEST_BINARY"
"$MF_SMALL_WINDOW_SURFACE_LEASE_TEST_BINARY"

cc -std=c11 -Wall -Wextra -Werror \
    "$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowOpenRoutePolicy.c" \
    "$MF_TEST_DIR/MFSmallWindowOpenRoutePolicyTests.c" \
    -o "$MF_SMALL_WINDOW_OPEN_ROUTE_POLICY_TEST_BINARY"
"$MF_SMALL_WINDOW_OPEN_ROUTE_POLICY_TEST_BINARY"

cc -std=c11 -Wall -Wextra -Werror \
    "$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowBootstrapUnderlayPolicy.c" \
    "$MF_TEST_DIR/MFSmallWindowBootstrapUnderlayPolicyTests.c" \
    -o "$MF_SMALL_WINDOW_BOOTSTRAP_UNDERLAY_POLICY_TEST_BINARY"
"$MF_SMALL_WINDOW_BOOTSTRAP_UNDERLAY_POLICY_TEST_BINARY"

cc -std=c11 -Wall -Wextra -Werror \
    "$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowBootstrapUnderlayPolicy.c" \
    "$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowColdBootstrapPolicy.c" \
    "$MF_TEST_DIR/MFSmallWindowColdBootstrapPolicyTests.c" \
    -o "$MF_SMALL_WINDOW_COLD_BOOTSTRAP_POLICY_TEST_BINARY"
"$MF_SMALL_WINDOW_COLD_BOOTSTRAP_POLICY_TEST_BINARY"

cc -fobjc-arc -fblocks -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowWorkspaceIssuanceGate.m" \
    "$MF_TEST_DIR/MFSmallWindowWorkspaceIssuanceGateTests.m" \
    -o "$MF_SMALL_WINDOW_WORKSPACE_ISSUANCE_GATE_TEST_BINARY"
"$MF_SMALL_WINDOW_WORKSPACE_ISSUANCE_GATE_TEST_BINARY"

cc -std=c11 -Wall -Wextra -Werror \
    "$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowBootstrapRevealPolicy.c" \
    "$MF_TEST_DIR/MFSmallWindowBootstrapRevealPolicyTests.c" \
    -o "$MF_SMALL_WINDOW_BOOTSTRAP_REVEAL_POLICY_TEST_BINARY"
"$MF_SMALL_WINDOW_BOOTSTRAP_REVEAL_POLICY_TEST_BINARY"

cc -std=c11 -Wall -Wextra -Werror \
    "$MF_PROJECT_DIR/SmallWindow/Scene/MFSceneOrientationEvidencePolicy.c" \
    "$MF_TEST_DIR/MFSceneOrientationEvidencePolicyTests.c" \
    -lm \
    -o "$MF_SCENE_ORIENTATION_EVIDENCE_POLICY_TEST_BINARY"
"$MF_SCENE_ORIENTATION_EVIDENCE_POLICY_TEST_BINARY"

cc -std=c11 -Wall -Wextra -Werror \
    "$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowInteractionGeometry.c" \
    "$MF_TEST_DIR/MFSmallWindowInteractionGeometryTests.c" \
    -lm \
    -o "$MF_SMALL_WINDOW_INTERACTION_TEST_BINARY"
"$MF_SMALL_WINDOW_INTERACTION_TEST_BINARY"

cc -std=c11 -Wall -Wextra -Werror \
    "$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowPresentationGeometry.c" \
    "$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowLightweightGeometry.c" \
    "$MF_TEST_DIR/MFSmallWindowLightweightGeometryTests.c" \
    -lm \
    -o "$MF_SMALL_WINDOW_LIGHTWEIGHT_GEOMETRY_TEST_BINARY"
"$MF_SMALL_WINDOW_LIGHTWEIGHT_GEOMETRY_TEST_BINARY"

cc -std=c11 -Wall -Wextra -Werror \
    "$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowOrientationGeometry.c" \
    "$MF_TEST_DIR/MFSmallWindowOrientationGeometryTests.c" \
    -lm \
    -o "$MF_SMALL_WINDOW_ORIENTATION_GEOMETRY_TEST_BINARY"
"$MF_SMALL_WINDOW_ORIENTATION_GEOMETRY_TEST_BINARY"

cc -std=c11 -Wall -Wextra -Werror \
    "$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowOrientationGeometry.c" \
    "$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowNativeSceneGeometry.c" \
    "$MF_TEST_DIR/MFSmallWindowNativeSceneGeometryTests.c" \
    -lm \
    -o "$MF_SMALL_WINDOW_NATIVE_SCENE_GEOMETRY_TEST_BINARY"
"$MF_SMALL_WINDOW_NATIVE_SCENE_GEOMETRY_TEST_BINARY"

cc -std=c11 -Wall -Wextra -Werror \
    "$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowPresentationGeometry.c" \
    "$MF_TEST_DIR/MFSmallWindowPresentationGeometryTests.c" \
    -lm \
    -o "$MF_SMALL_WINDOW_PRESENTATION_GEOMETRY_TEST_BINARY"
"$MF_SMALL_WINDOW_PRESENTATION_GEOMETRY_TEST_BINARY"

cc -std=c11 -Wall -Wextra -Werror \
    "$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowPresentationGeometry.c" \
    "$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowStartupRoleGeometry.c" \
    "$MF_TEST_DIR/MFSmallWindowStartupRoleGeometryTests.c" \
    -lm \
    -o "$MF_SMALL_WINDOW_STARTUP_ROLE_GEOMETRY_TEST_BINARY"
"$MF_SMALL_WINDOW_STARTUP_ROLE_GEOMETRY_TEST_BINARY"

cc -std=c11 -Wall -Wextra -Werror \
    "$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowPresentationGeometry.c" \
    "$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowLightweightGeometry.c" \
    "$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowNativeLandscapeGeometry.c" \
    "$MF_TEST_DIR/MFSmallWindowNativeLandscapeGeometryTests.c" \
    -lm \
    -o "$MF_SMALL_WINDOW_NATIVE_LANDSCAPE_TEST_BINARY"
"$MF_SMALL_WINDOW_NATIVE_LANDSCAPE_TEST_BINARY"

cc -std=c11 -Wall -Wextra -Werror \
    "$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowDisplayBasisGeometry.c" \
    "$MF_TEST_DIR/MFSmallWindowDisplayBasisGeometryTests.c" \
    -lm \
    -o "$MF_SMALL_WINDOW_DISPLAY_BASIS_TEST_BINARY"
"$MF_SMALL_WINDOW_DISPLAY_BASIS_TEST_BINARY"

cc -std=c11 -Wall -Wextra -Werror \
    "$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowNativeSurfaceReadiness.c" \
    "$MF_TEST_DIR/MFSmallWindowNativeSurfaceReadinessTests.c" \
    -o "$MF_SMALL_WINDOW_NATIVE_SURFACE_READINESS_TEST_BINARY"
"$MF_SMALL_WINDOW_NATIVE_SURFACE_READINESS_TEST_BINARY"

cc -std=c11 -Wall -Wextra -Werror \
    "$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowPresentationGeometry.c" \
    "$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowLandscapeWorkspaceGeometry.c" \
    "$MF_TEST_DIR/MFSmallWindowLandscapeWorkspaceGeometryTests.c" \
    -lm \
    -o "$MF_SMALL_WINDOW_LANDSCAPE_WORKSPACE_TEST_BINARY"
"$MF_SMALL_WINDOW_LANDSCAPE_WORKSPACE_TEST_BINARY"

cc -std=c11 -Wall -Wextra -Werror \
    "$MF_PROJECT_DIR/SmallWindow/Interaction/MFFullscreenShrinkGestureGeometry.c" \
    "$MF_TEST_DIR/MFFullscreenShrinkGestureGeometryTests.c" \
    -lm \
    -o "$MF_FULLSCREEN_SHRINK_GEOMETRY_TEST_BINARY"
"$MF_FULLSCREEN_SHRINK_GEOMETRY_TEST_BINARY"

cc -fobjc-arc -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_TEST_DIR/MFSmallWindowLauncherWindowLevelPolicyTests.m" \
    -o "$MF_LAUNCHER_WINDOW_LEVEL_TEST_BINARY"
"$MF_LAUNCHER_WINDOW_LEVEL_TEST_BINARY"

cc -fobjc-arc -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_TEST_DIR/MFSmallWindowLauncherOrientationPolicyTests.m" \
    -o "$MF_LAUNCHER_ORIENTATION_POLICY_TEST_BINARY"
"$MF_LAUNCHER_ORIENTATION_POLICY_TEST_BINARY"

cc -fobjc-arc -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowOpenTransaction.m" \
    "$MF_PROJECT_DIR/Runtime/MFLiveObjects.m" \
    "$MF_TEST_DIR/MFSmallWindowOpenTransactionTests.m" \
    -o "$MF_SMALL_WINDOW_OPEN_TRANSACTION_TEST_BINARY"
"$MF_SMALL_WINDOW_OPEN_TRANSACTION_TEST_BINARY"

cc -fobjc-arc -fblocks -Wall -Wextra -Werror \
    -framework Foundation \
    -framework CoreGraphics \
    "$MF_PROJECT_DIR/SmallWindow/Scene/MFSceneSurfaceColdCandidate.m" \
    "$MF_PROJECT_DIR/SmallWindow/Scene/MFSceneSurfaceHandoffRegistry.m" \
    "$MF_TEST_DIR/MFSceneSurfaceColdReservationTests.m" \
    -o "$MF_SCENE_SURFACE_COLD_RESERVATION_TEST_BINARY"
"$MF_SCENE_SURFACE_COLD_RESERVATION_TEST_BINARY"

cc -fobjc-arc -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowSessionRegistry.m" \
    "$MF_TEST_DIR/MFSmallWindowSessionRegistryTests.m" \
    -o "$MF_SESSION_REGISTRY_TEST_BINARY"
"$MF_SESSION_REGISTRY_TEST_BINARY"

cc -fobjc-arc -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_PROJECT_DIR/QuickReply/Shared/MFQuickReplyPlatform.m" \
    "$MF_TEST_DIR/MFQuickReplyPlatformTests.m" \
    -o "$MF_QUICK_REPLY_PLATFORM_TEST_BINARY"
"$MF_QUICK_REPLY_PLATFORM_TEST_BINARY"

cc -fobjc-arc -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_PROJECT_DIR/QuickReply/Shared/MFABIContractMetadata.m" \
    "$MF_TEST_DIR/MFABIContractMetadataTests.m" \
    -o "$MF_ABI_CONTRACT_METADATA_TEST_BINARY"
"$MF_ABI_CONTRACT_METADATA_TEST_BINARY"

cc -DMF_ABI_CAPABILITY_RESOLVER_TESTING -fobjc-arc -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_PROJECT_DIR/QuickReply/Shared/MFABICapabilityResolver.m" \
    "$MF_TEST_DIR/MFABICapabilityResolverTests.m" \
    -o "$MF_ABI_CAPABILITY_RESOLVER_TEST_BINARY"
"$MF_ABI_CAPABILITY_RESOLVER_TEST_BINARY"

cc -fobjc-arc -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_PROJECT_DIR/QuickReply/Shared/MFQuickReplyLiveDisplayState.m" \
    "$MF_TEST_DIR/MFQuickReplyLiveDisplayStateTests.m" \
    -o "$MF_LIVE_DISPLAY_STATE_TEST_BINARY"
"$MF_LIVE_DISPLAY_STATE_TEST_BINARY"

cc -fobjc-arc -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_PROJECT_DIR/QuickReply/SpringBoard/MFQuickSessionDockInteractionPolicy.m" \
    "$MF_TEST_DIR/MFQuickSessionDockInteractionPolicyTests.m" \
    -o "$MF_DOCK_INTERACTION_POLICY_TEST_BINARY"
"$MF_DOCK_INTERACTION_POLICY_TEST_BINARY"

cc -fobjc-arc -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_PROJECT_DIR/QuickReply/App/MFQQLiveDisplayNativeKey.m" \
    "$MF_TEST_DIR/MFQQLiveDisplayNativeKeyTests.m" \
    -o "$MF_QQ_LIVE_NATIVE_KEY_TEST_BINARY"
"$MF_QQ_LIVE_NATIVE_KEY_TEST_BINARY"

cc -fobjc-arc -Wall -Wextra -Werror \
    -DMF_QQ_DISPLAY_CAPABILITY_TESTING \
    -framework Foundation \
    "$MF_PROJECT_DIR/QuickReply/Shared/MFABICapabilityResolver.m" \
    "$MF_PROJECT_DIR/QuickReply/App/MFQQDisplayCapabilityRegistry.m" \
    "$MF_TEST_DIR/MFQQDisplayCapabilityRegistryTests.m" \
    -o "$MF_QQ_DISPLAY_CAPABILITY_TEST_BINARY"
"$MF_QQ_DISPLAY_CAPABILITY_TEST_BINARY"

cc -fobjc-arc -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_PROJECT_DIR/QuickReply/SpringBoard/MFQuickReplyDockProjectionPolicy.m" \
    "$MF_TEST_DIR/MFQuickReplyDockProjectionTests.m" \
    -o "$MF_QUICK_REPLY_PROJECTION_TEST_BINARY"
"$MF_QUICK_REPLY_PROJECTION_TEST_BINARY"

cc -fobjc-arc -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_PROJECT_DIR/QuickReply/Shared/MFQuickReplyLiveDisplayState.m" \
    "$MF_PROJECT_DIR/QuickReply/Shared/MFQQBlacklistLivePreview.m" \
    "$MF_PROJECT_DIR/QuickReply/Shared/MFPlatformQuickReplyTransport.m" \
    "$MF_TEST_DIR/MFQuickReplyTransportBoundaryTests.m" \
    -o "$MF_QUICK_REPLY_TRANSPORT_BOUNDARY_TEST_BINARY"
"$MF_QUICK_REPLY_TRANSPORT_BOUNDARY_TEST_BINARY"

cc -fobjc-arc -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_PROJECT_DIR/Notification/MFNotificationIdentityCandidates.m" \
    "$MF_TEST_DIR/MFNotificationIdentityCandidatesTests.m" \
    -o "$MF_WECHAT_NOTIFICATION_IDENTITY_TEST_BINARY"
"$MF_WECHAT_NOTIFICATION_IDENTITY_TEST_BINARY"

cc -fobjc-arc -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_TEST_DIR/MFWeChatKVOControllerAdmissionTests.m" \
    -o "$MF_WECHAT_KVO_CONTROLLER_TEST_BINARY"
"$MF_WECHAT_KVO_CONTROLLER_TEST_BINARY"

cc -fobjc-arc -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_TEST_DIR/MFSmallWindowOwnerResolutionTests.m" \
    -o "$MF_OWNER_RESOLUTION_TEST_BINARY"
"$MF_OWNER_RESOLUTION_TEST_BINARY"

cc -fobjc-arc -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_PROJECT_DIR/SmallWindow/Interaction/MFSmallWindowAppCatalog.m" \
    "$MF_PROJECT_DIR/Runtime/MFPreferences.m" \
    "$MF_TEST_DIR/MFSmallWindowAppCatalogTests.m" \
    -o "$MF_SMALL_WINDOW_APP_CATALOG_TEST_BINARY"
"$MF_SMALL_WINDOW_APP_CATALOG_TEST_BINARY"

cc -fobjc-arc -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_PROJECT_DIR/SmallWindow/Scene/MFApplicationLifecycleStore.m" \
    "$MF_TEST_DIR/MFApplicationLifecycleStoreTests.m" \
    -o "$MF_LIFECYCLE_STORE_TEST_BINARY"
"$MF_LIFECYCLE_STORE_TEST_BINARY"

cc -fobjc-arc -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowReportStore.m" \
    "$MF_TEST_DIR/MFSmallWindowReportStoreTests.m" \
    -o "$MF_REPORT_STORE_TEST_BINARY"
"$MF_REPORT_STORE_TEST_BINARY"

cc -fobjc-arc -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_TEST_DIR/MFSceneTaskLifecycleBridgePolicyTests.m" \
    -o "$MF_TASK_BRIDGE_POLICY_TEST_BINARY"
"$MF_TASK_BRIDGE_POLICY_TEST_BINARY"

sh "$MF_TEST_DIR/run_transition_geometry.sh"
sh "$MF_TEST_DIR/MFFactoryResetTests.sh"

sh "$MF_TEST_DIR/MFNativeHomeHandoffTests.sh"
sh "$MF_TEST_DIR/MFBarrageComposerTests.sh"
sh "$MF_TEST_DIR/MFSettingsLayoutTests.sh"
sh "$MF_TEST_DIR/MFUserGuideSourceTests.sh"
sh "$MF_TEST_DIR/MFUserGuideModelTests.sh"
sh "$MF_TEST_DIR/MFOutsideDoubleTapCloseSourceTests.sh"
sh "$MF_TEST_DIR/MFMiniReplacementFeedbackSourceTests.sh"
sh "$MF_TEST_DIR/MFSystemLockStateObserverSourceTests.sh"
sh "$MF_TEST_DIR/MFPreferencesSourceTests.sh"
sh "$MF_TEST_DIR/run_preferences_unit.sh"
sh "$MF_TEST_DIR/MFNotificationObjectGraphWalkerTests.sh"
sh "$MF_TEST_DIR/MFNotificationObjectGraphWalkerSourceTests.sh"
sh "$MF_TEST_DIR/MFQuickReplyProcessDirectorySourceTests.sh"
sh "$MF_TEST_DIR/MFSettingsActionSelectorTests.sh"
sh "$MF_TEST_DIR/run_small_window_function_catalog.sh"
sh "$MF_TEST_DIR/run_app_shortcut_performer.sh"
sh "$MF_TEST_DIR/run_launcher_orb_image_store.sh"
sh "$MF_TEST_DIR/MFLauncherOrbImageSourceTests.sh"
sh "$MF_TEST_DIR/MFFactoryResetCopySourceTests.sh"
sh "$MF_TEST_DIR/MFNotificationUnreadGateSourceTests.sh"
sh "$MF_TEST_DIR/MFNotificationConversationRuleSourceTests.sh"
sh "$MF_TEST_DIR/MFNotificationBannerDismissSourceTests.sh"
sh "$MF_TEST_DIR/run_notification_banner_dismissal.sh"
sh "$MF_TEST_DIR/MFFullscreenShrinkSwitchSourceTests.sh"
sh "$MF_TEST_DIR/MFVersionIdentitySourceTests.sh"
sh "$MF_TEST_DIR/MFLandscapeHorizontalResetRequestTests.sh"
sh "$MF_TEST_DIR/MFScenePrimaryLayerSelectionSourceTests.sh"
sh "$MF_TEST_DIR/MFFullscreenShrinkKeyboardSourceTests.sh"
sh "$MF_TEST_DIR/MFHandoffPresenterNormalizationSourceTests.sh"
sh "$MF_TEST_DIR/MFBarrageTapOpenSourceTests.sh"
sh "$MF_TEST_DIR/run_notification_conversation_lookup.sh"
sh "$MF_TEST_DIR/MFPrivateABIObjectGetterTests.sh"
sh "$MF_TEST_DIR/MFNotificationConversationEntrySourceTests.sh"
sh "$MF_TEST_DIR/run_douyin_session_identity.sh"
sh "$MF_TEST_DIR/run_douyin_live_publication.sh"
sh "$MF_TEST_DIR/run_quick_reply_retired_data.sh"
sh "$MF_TEST_DIR/run_app_client_flags.sh"
sh "$MF_TEST_DIR/run_notification_identity_wire_format.sh"
sh "$MF_TEST_DIR/run_douyin_inventory_cache.sh"
sh "$MF_TEST_DIR/MFVerboseEvidenceGateSourceTests.sh"
sh "$MF_TEST_DIR/MFBarrageSpringBoardPipelineTests.sh"
sh "$MF_TEST_DIR/MFNotificationLookupReissueSourceTests.sh"
sh "$MF_TEST_DIR/MFDiagnosticCaptureTests.sh"
sh "$MF_TEST_DIR/run_c_policy_units.sh"
sh "$MF_TEST_DIR/MFQQProductionGroupDockSourceTests.sh"
sh "$MF_TEST_DIR/MFQQRemoteNotificationRouteSourceTests.sh"

# The UIKit / SpringBoard-bound units run on the USB-connected phone (audit
# phase 4, 2026-10-27): tests/device/*Tests.m against the real production
# objects; MF_SKIP_DEVICE_TESTS=1 skips with a line, an unreachable phone fails.
sh "$MF_TEST_DIR/device/run.sh"
