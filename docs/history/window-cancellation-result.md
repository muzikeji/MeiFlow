# SmallWindow cancellation and request outcome result

Date: 2026-09-05. Implemented in isolated `/private/tmp/meiflow-business-20260905-xq0pfaej`; no commit, installation or device restart.

## Revalidation and business decisions

- Existing audit `tests/audit_20260905_smallwindow.sh` reproduced both defects before edits: the rollback timer completed at 2 s with zero Workspace calls, then the suspended queue was resumed and called Workspace; close underlay restoration likewise survived close completion/generation invalidation. The audit is dated evidence of the original source. New regressions assert the corrected behavior.
- Optional restoration must stop when a newer Launcher/open intent wins, including when old mandatory presenter release finishes only after the newer intent was captured. Required presenter release, task preservation and terminal cleanup retain their existing native contracts.
- The gate separates cancellation-before-issuance from already-begun calls. Compatibility `issued=NO` on a cancelled/expired indeterminate call is accompanied by `issuanceBegan` and `issuanceResultKnown`; consumers must not treat unknown return as proof no system call occurred.
- Bootstrap failure underlay restoration is also optional. Its wrapper registers the existing underlying gate with the same cancellation owner and 2 s completion deadline. Normal Bootstrap underlay owner handoff is unchanged.
- Notification admission (`BOOL`) was not a result. A root-owned Foundation outcome now records the original request ID and goal through queued routing, real stable floating-contract commit, exact platform activation ACK or failure, cancellation and supersession. A supported-platform notification whose challenge cannot be resolved may preserve the existing App-window fallback but ends with an explicit failed conversation result after window commit.
- A superseded request cancels only its exact queued platform transport ID. Once activation has been fetched, the transport remains serialized until native ACK/TTL; local supersession does not claim native reversal. Synchronous completion before enqueue returns cannot resurrect transport ownership.
- Fullscreen shrink with two occupied floating roles previously called Home despite admitting no new role. That branch now preserves the current fullscreen owner and both existing roles. The one-free-slot path is unchanged. The existing Launcher path still bypasses shrink for an already-floating App. The demotion-failure Home branch is deferred: demotion contains its own source-contract rollback, so changing that branch requires its own focused owner/rollback evidence.

## Changed ownership

- `MFSmallWindowSessionContext` owns `pendingWorkspaceRestorationGate`, `pendingWorkspaceRestorationCancellation` and `cancelPendingWorkspaceRestorationWithReason:`. Cancellation clears its fields before delivering mandatory rollback completion, so reentry cannot complete the old operation twice. Terminal owners clear the callback first when they already own cleanup.
- Close, rollback and bootstrap-failure restoration queue blocks use the real `MFSmallWindowWorkspaceIssuanceGate`. Main callbacks require the same context/gate and relevant generation. Close release and report sealing cancel remaining optional issuance.
- `MFSmallWindowService+NotificationOutcome.inc` owns outcome publication and completion. Context carries value-only original request and transport identifiers. The controller consumes immutable main-queue snapshots, retains the latest outcome and permits retry after current-generation failure. Reports and actual `MFSmallWindowRequest` use the same original notification request ID.
- Root independently owns the explicit Dock-host integration change and its verification; no Dock behavior claims are made by this result note.

## Verification evidence

- RED: new restoration regression failed on `timed-out restoration must never issue later` before the fix.
- RED: delayed restoration failed because Workspace still returned `issued=YES` after B intent preceded A release completion.
- RED: optional Bootstrap failure cancellation failed on `optional bootstrap failure cancellation must release terminal cleanup` before its wrapper joined the cancellation owner.
- GREEN: `sh tests/MFSmallWindowWorkspaceRestorationTests.sh`, 11 actual-method/Foundation dispatch cases: Bootstrap cancel and delayed cancel; rollback delayed cancel; queued deadline; initiated-call deadline; close cancel; rollback supersession; issuance-wins; stale Home completion; current close; current rollback. Workspace is the external spy boundary.
- RED: notification wiring failed because admitted requests had no actual outcome. A later exact-transport test failed because the returned transport request ID was not retained.
- GREEN: `sh tests/MFSmallWindowNotificationOutcomeWiringTests.sh`, actual admission/stage/activation/outcome helper methods: admission only, stable window vs exact ACK, same-App supersession, queued-request removal, exact transport cancellation, stale/duplicate ACK, native negative ACK, synchronous ACK, App-only goal, and failed conversation fallback with 3 ordered caller snapshots.
- RED/GREEN: `sh tests/MFSmallWindowShrinkCapacityTests.sh`, actual full shrink method with Home boundary spy: full capacity gives zero Home/open/demotion calls and unchanged role objects; one available slot still demotes once and opens once.
- Existing `MFSmallWindowWorkspaceIssuanceGateTests`, `MFSmallWindowOpenRoutePolicyTests`, and `MFSmallWindowBootstrapUnderlayPolicyTests` compiled with warnings as errors and passed.
- `git diff --check` passed. Root owns full-suite/package verification and final source integration. These Foundation tests do not establish real private-framework/device behavior.

## Integration

- Register `MFSmallWindowRequestOutcome.m` in Makefile (root owns build list).
- Add `MFSmallWindowWorkspaceRestorationTests.sh`, `MFSmallWindowNotificationOutcomeWiringTests.sh`, and `MFSmallWindowShrinkCapacityTests.sh` to `tests/run.sh`, alongside the root-owned pure outcome and Dock-host tests.
- Platform cancellation declaration/implementation is supplied by the transport implementer. API: `+cancelPendingRequestForBundleIdentifier:requestIdentifier:` returning BOOL.

## Independent review correction: replacement prerequisite vs target result

Review found a P1 regression in notification-driven Interactive replacement: the new notification outcome was terminalized when the old victim reached `closed`/`closed-keepalive`, removing the still-needed target replay. The corrected finish boundary preserves an uncommitted outcome only when successful victim cleanup coincides with an `internalReplacementReplay` whose bundle and original request ID exactly match both the transition and current active outcome. Actual target failure, victim failure/context mismatch, and stale/superseded IDs do not receive that exception.

`tests/MFSmallWindowReplacementOutcomeTests.sh` first failed because successful victim cleanup produced zero target route calls. It now passes five real terminal/finish/queue-drain/target-ID-admission paths: `closed`, `closed-keepalive`, `close-failed`, victim context mismatch, and a newer outcome with a late stale replay. Successful cleanup replays the target exactly once while the same outcome remains admitted; failures/stale replay produce no target route and do not corrupt the newer outcome. The production next-owner reconciliation is the spy boundary. Compilation uses `-Wall -Wextra -Werror` without warning suppression. Add this runner to the official suite as well.
