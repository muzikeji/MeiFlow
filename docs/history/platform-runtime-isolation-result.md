# Platform Runtime isolation and ABI diagnostic upkeep — 2026-09-05

Revalidation found two different maintenance failures. The Runtime composition
root had 3687 lines before this task's extraction. Its active QQ avatar calls
already used the versionless `MFQQDisplayCapabilityRegistry`, while the ABI
source guard still tried to find fixed-offset `MFObservedMethodContract` calls
for the three avatar service rows. Once those were corrected, the same obsolete
expectation appeared for the four QQ AIO identity rows, whose active admission
checks direct owner, type, argument count and image without offset gating.
No native selector/type/dispatch correction was necessary.

Two independent compilation units now own the verified stateless concerns:

- `MFPlatformObservedABIContracts.m` owns the 111 immutable observed class/offset
  values and the receiver-free diagnostic table. `MFPlatformObservedABIConstants.h`
  is consumed only by this implementation and the native Runtime inside
  QuickReply. The passive observer imports the narrow
  `MFPlatformObservedABIContracts.h` table API instead of declaring a Runtime
  function locally.
- `MFPlatformNativeAccess.m` owns 20 stateless functions for direct method/IMP
  evidence and exactly typed native getters. Its header carries the existing
  evidence struct and explicit function signatures. QQ and Douyin admission
  branches retain their existing platform-specific policies. Runtime state,
  navigation, listeners, host lifecycle and hooks remain with their owners.

These are normal separately compiled `.m` modules with explicit interfaces.
No new `.inc` slice, universal ABI fallback or routing abstraction was added.
Runtime edits used freshly read exact source blocks, preserving concurrent
inventory-owner changes. At the latest check the root contained 2979 lines and
the original `< 3000` threshold passed without adjustment.

The ABI source test now executes `MFPlatformABIRegistryBindingTests.sh`, which
links the actual catalog, QQ descriptor builder and capability resolver. It
compares all 17 registry contracts to their independently mapped diagnostic
gates: class, selector, class/instance method, owner, encoding, arity, image and
diagnostic-only offset. The fixed-call parser handles the remaining rows; its
dynamic-method branch now checks the four current QQ AIO contracts, including
explicit arity, while treating their observed offsets as diagnostic data.

Verification:

- Pre-change `sh tests/MFPlatformConversationABIDiagnosticSourceTests.sh` failed
  at `qq-avatar-memory` with no matching production call schema. The root
  responsibility guard also failed its original line limit.
- Exact-body parity compared the new modules against HEAD: all 20 helper bodies,
  the evidence struct, 111 observed constants and table rows matched byte for
  byte after removing only the old `static` linkage. No selector, encoding,
  return type, pointer cast or native dispatch body changed.
- Both new production modules compiled independently with
  `cc -fobjc-arc -Wall -Wextra -Werror -c` on macOS.
- `sh tests/MFPlatformNativeAccessTests.sh` passed exact type/image/offset and
  direct-owner rejection, no IMP invocation after rejection, dispatch mismatch,
  and preservation of 64-bit signed return/argument values.
- `sh tests/MFPlatformABIRegistryBindingTests.sh` passed all 17 registry bindings.
  A temporary mutation of only the `qq-avatar-memory` signedness encoding
  produced the expected `ABI catalog mismatch ... field=types` failure.
- Official source guards passed: PlatformConversationABIDiagnostic,
  ResponsibilitySlice, PlatformQuickReplyProduction, QuickReplyIntegration,
  DouyinCurrentPrefixPublication, QQDirectNativeRouteReturn223,
  QQProductionDiagnosticRetirement246, GlobalDockProduction,
  QQRealtimeNickname232, NotificationLiveV2, QQPersistentDock225,
  QQStableLivePublication225, QQNotificationIdentityActivation,
  QQProductionAvatarLoader231 and SingleAccountLiveDock192.
- `git diff --check` passed at the final check.

Only four official source guards needed owner-path/contract updates. Historical
candidate-only 209, 210, 211 and 213 scripts were inspected separately; their
historical notification/package assertions still fail and they are absent from
the official runner. They were left unchanged. No edits were made to the root's
five separately assigned stale guards.

Root integration: compile the two new `.m` units and add
`sh "$MF_TEST_DIR/MFPlatformNativeAccessTests.sh"` to the runner. The existing ABI
diagnostic guard invokes its registry binding executable itself. Full official
suite and candidate build remain with root. This evidence proves source and
macOS boundary behavior; it does not establish device private ABI behavior.
