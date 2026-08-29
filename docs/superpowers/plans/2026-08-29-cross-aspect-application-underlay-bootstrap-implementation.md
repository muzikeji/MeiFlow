# Cross-Aspect Application-Underlay Bootstrap Handoff Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build `0.8.8-186` so cold and warm cross-aspect small windows opened above an exact full-screen App use the native Workspace Bootstrap handoff and restore that exact App as underlay.

**Architecture:** Add a pure underlay policy and a request-scoped exact underlay snapshot. Route mandatory cross-aspect requests to the existing warm/cold Bootstrap backends, restore Home or the captured App only after target acquisition, then reuse the existing source-release and 184 Atomic Reveal contracts. Direct remains only for same-aspect requests.

**Tech Stack:** Objective-C/Objective-C++, C11 policy modules, UIKit/FrontBoard private runtime contracts already wrapped by MeiFlow, Theos RootHide arm64e, shell/C/Objective-C tests.

**Spec:** `docs/superpowers/specs/2026-08-29-cross-aspect-application-underlay-bootstrap-design.md`

## Global Constraints

- Package version is exactly `0.8.8-186`; bundle/package identifiers and firmware range remain unchanged.
- Scheme B, close-background repair, QuickReply, Barrage, keyboard, Dock, Mini geometry, and UIKit injection scope are out of scope.
- Cross-aspect Application underlay must never fall back to Direct.
- Same-aspect Direct, exact frontmost-owner handoff, and 185 Home Bootstrap behavior must remain unchanged.
- No screenshot, full-screen shield, synthetic Surface, client rotation, second Scene, or target-process kill.
- All callbacks validate worker context, open generation, Bootstrap generation, lease generation, target identity, and expected underlay identity.
- Device behavior remains pending until the user runs the acceptance matrix.

---

### Task 1: Pure underlay authority and route policy

**Files:**
- Create: `SmallWindow/Core/MFSmallWindowBootstrapUnderlayPolicy.h`
- Create: `SmallWindow/Core/MFSmallWindowBootstrapUnderlayPolicy.c`
- Create: `tests/MFSmallWindowBootstrapUnderlayPolicyTests.c`
- Modify: `SmallWindow/Core/MFSmallWindowColdBootstrapPolicy.h`
- Modify: `SmallWindow/Core/MFSmallWindowColdBootstrapPolicy.c`
- Modify: `SmallWindow/Core/MFSmallWindowOpenRoutePolicy.h`
- Modify: `SmallWindow/Core/MFSmallWindowOpenRoutePolicy.c`
- Modify: `tests/MFSmallWindowColdBootstrapPolicyTests.c`
- Modify: `tests/MFSmallWindowOpenRoutePolicyTests.c`
- Modify: `tests/run.sh`
- Modify: `Makefile`

**Interfaces:**
- Produces `MFSmallWindowBootstrapUnderlayKind` with `Unresolved`, `Home`, and `Application`.
- Produces `MFSmallWindowResolveBootstrapUnderlayKind(...)`.
- Produces `MFSmallWindowBootstrapUnderlayDisposition` and `MFSmallWindowResolveBootstrapUnderlayDisposition(...)`.
- Adds `crossAspectWorkspaceBootstrapRequired` to `MFSmallWindowOpenRouteInputs`.
- Extends cold admission with exact Application-underlay eligibility.

- [ ] **Step 1: Write failing policy tests**

Add literal table cases proving:

```c
assert(MFSmallWindowResolveBootstrapUnderlayKind((...Home...)) ==
       MFSmallWindowBootstrapUnderlayKindHome);
assert(MFSmallWindowResolveBootstrapUnderlayKind((...exact App...)) ==
       MFSmallWindowBootstrapUnderlayKindApplication);
assert(MFSmallWindowResolveBootstrapUnderlayKind((...incomplete App...)) ==
       MFSmallWindowBootstrapUnderlayKindUnresolved);
```

Add route cases proving warm/cold Application underlays choose Bootstrap and a
mandatory cross-aspect request with no eligible Bootstrap returns `Rejected`,
not Direct. Name the mutation caught: restoring the old
`interactiveUnderlayRequired -> Direct` branch must fail.

- [ ] **Step 2: Run only the new/changed policy tests and verify RED**

Run the exact `cc -std=c11 -Wall -Wextra -Werror` commands used by
`tests/run.sh` for the three policy binaries. Expected failure: missing
underlay policy symbols/fields and the old Direct assertion.

- [ ] **Step 3: Implement the minimum pure policies**

Implement only the literal classification and route order required by the
tests. Do not read Objective-C runtime state from pure C.

- [ ] **Step 4: Re-run policy tests and verify GREEN**

Expected: all three policy binaries exit 0 with no warnings.

### Task 2: Request-scoped exact underlay snapshot

**Files:**
- Modify: `SmallWindow/Core/MFSmallWindowSessionContext.h`
- Modify: `SmallWindow/Core/MFSmallWindowSessionContext.m`
- Create: `SmallWindow/Service/MFSmallWindowService+UnderlayHandoff.inc`
- Modify: `SmallWindow/Service/MFSmallWindowService.m`
- Create: `tests/MFApplicationUnderlayBootstrap186SourceTests.sh`
- Modify: `tests/run.sh`

**Interfaces:**
- Context fields: underlay kind, bundle, Scene, Handle, process, diagnostics,
  restore-issued flag, and `underlayHandoffGeneration`.
- Service methods:

```objc
- (BOOL)captureBootstrapUnderlayForTargetBundleIdentifier:(NSString *)target
                                           frontmostState:(MFFrontmostApplicationResolutionState)state
                                frontmostBundleIdentifier:(NSString *)frontmost
                                                   details:(NSDictionary **)details;
- (void)clearBootstrapUnderlayWithReason:(NSString *)reason;
- (void)beginBootstrapUnderlayRestorationForBundleIdentifier:(NSString *)bundle
                                                   fromSource:(MFSmallWindowRequestSource)source;
```

- [ ] **Step 1: Write failing source/structure tests**

Require the new context fields and shared underlay slice; reject Home-only
method names as the production owner of Bootstrap restoration. Require exact
underlay identity capture before Workspace issuance.

- [ ] **Step 2: Run the source test and verify RED**

Expected: failure naming the absent underlay slice/context fields.

- [ ] **Step 3: Add context state and exact capture/cleanup**

Home stores no objects. Application capture calls
`MFResolveUniqueApplicationSceneIdentity`, requires one exact Scene/Handle/
process, and stores all tokens on the worker context. Cleanup clears every
field together and increments the generation.

- [ ] **Step 4: Run source and policy tests and verify GREEN**

Expected: the exact snapshot exists only for the current worker/request.

### Task 3: Integrate cold/warm admission and expected-underlay restoration

**Files:**
- Modify: `SmallWindow/Service/MFSmallWindowService+OpenPipeline.inc`
- Modify: `SmallWindow/Service/MFSmallWindowService+BootstrapHandoff.inc`
- Modify: `SmallWindow/Service/MFSmallWindowService+ColdBootstrapHandoff.inc`
- Modify: `SmallWindow/Service/MFSmallWindowService+OpenFailure.inc`
- Modify: `SmallWindow/Service/MFSmallWindowService+RoleContracts.inc`
- Modify: `tests/MFApplicationUnderlayBootstrap186SourceTests.sh`
- Modify: `tests/MFBootstrapHandoff182SourceTests.sh`
- Modify: `tests/MFColdBootstrapHandoff185SourceTests.sh`

**Interfaces:**
- OpenPipeline computes `crossAspectWorkspaceBootstrapRequired`, captures the
  underlay, and passes only the pure admission facts to the route policy.
- Underlay restoration issues Home or `MFOpenApplicationWithSystemWorkspace`
  once, then samples expected underlay authority and exact target source
  release before releasing the source lease.

- [ ] **Step 1: Extend the failing source test with production ordering**

Require this order:

```text
capture exact underlay
-> arm target Bootstrap
-> acquire target floating owner
-> request expected underlay
-> confirm expected exact underlay twice
-> release target source owner
-> existing Surface readiness / Atomic Reveal
```

Reject `MFReturnToHomeScreenWithCompletion` as the unconditional application-
underlay action and reject Direct fallback for mandatory cross-aspect.

- [ ] **Step 2: Run the source test and verify RED**

Expected: old `frontmostIsHome` warm/cold gates and unconditional Home restore
are reported.

- [ ] **Step 3: Implement warm and cold Application-underlay admission**

Use the existing target reservation/assignment code. Do not duplicate target
owner acquisition. Record `bootstrap-underlay-captured-v186` before Workspace
issuance.

- [ ] **Step 4: Implement expected-underlay restore and owner sampling**

Home keeps its current API. Application underlay uses the existing Workspace
open helper. A third App, Home while an App is expected, unresolved owner, or
identity mismatch aborts and preserves the current owner. Do not call Direct.

- [ ] **Step 5: Reuse source release and Atomic Reveal**

Only mark the underlay authoritative after two exact samples and the existing
handoff source-owner signal. Then release the lease source and allow the
existing readiness pipeline to reveal.

- [ ] **Step 6: Run focused policy/source tests and verify GREEN**

Expected: Home and Application paths share the transaction without changing
same-aspect Direct.

### Task 4: Version, documentation, full verification, and package

**Files:**
- Modify: `control`
- Modify: `SmallWindow/README.md`
- Modify: `docs/CONSTRAINTS.md`
- Modify: `docs/DEVELOPMENT.md`
- Modify: `docs/PITFALLS.md`
- Modify: `docs/PROJECT.md`
- Modify: `docs/SMALL_WINDOW_ARCHITECTURE.md`
- Modify: version-sensitive tests under `tests/`

**Interfaces:**
- Package `com.xcode.meiflow`, version `0.8.8-186`, architecture
  `iphoneos-arm64e`.

- [ ] **Step 1: Update version-sensitive source tests first and verify RED**

Change expected control version to 186 and require the new route/log contracts.
Run them before changing `control`; expected failure is the old 185 version.

- [ ] **Step 2: Update control and current documentation**

Document the four underlay/aspect combinations, the 185 device evidence, the
186 production boundary, the still-open close background transaction, and
scheme B as shelved. Move the disproven another-App cross-aspect Direct rule
to pitfalls rather than deleting its evidence.

- [ ] **Step 3: Run `./tests/run.sh`**

Expected: exit 0. Save the complete log and hash.

- [ ] **Step 4: Run structural verification**

Run `git diff --check`, plist lint, version/reference scans, and verify no
debug-only payload files or forbidden screenshot/full-screen shield strings.

- [ ] **Step 5: Build the Final RootHide package**

Run the project's existing Final package command with `FINALPACKAGE=1`, then
inspect Debian control, architecture, firmware bounds, binary UUIDs,
entitlements, minOS/SDK, plist validity, package size, and SHA-256.

- [ ] **Step 6: Perform final self-review**

Review only the 186 delta against this spec. Confirm every changed production
line maps to the App-underlay Bootstrap contract and that close background,
scheme B, Mini geometry, QuickReply, and Barrage were not modified.
