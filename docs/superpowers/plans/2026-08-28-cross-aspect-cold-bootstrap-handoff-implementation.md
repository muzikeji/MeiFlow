# Cross-Aspect Cold Bootstrap Handoff Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the `0.8.8-185` candidate that pre-registers one bundle-level consumer before a cross-aspect Workspace cold launch, binds the first verified source Presenter to one exact Scene identity, and then reuses the established 182–184 handoff/reveal pipeline.

**Architecture:** A pure-C policy separates authoritative Scene absence and bounded post-candidate identity stabilization from private-object code. `MFSceneSurfaceHandoffRegistry` owns the one-shot bundle reservation and promotes it to its existing exact-Scene waiter only after Service freezes Scene/Handle/Process identity. The Owner observer only offers an ABI-checked candidate; the Service owns routing, launch, lease, rollback, and the handoff into the shared warm Bootstrap path.

**Tech Stack:** Objective-C ARC, C11 policy modules, UIKit/CoreGraphics, SpringBoard/FrontBoard private runtime inspection, Theos RootHide arm64e, shell-based source-boundary checks, Foundation/C unit tests.

**Spec:** `docs/superpowers/specs/2026-08-28-cross-aspect-cold-bootstrap-handoff-design.md`

## Global Constraints

- Target package is exactly `0.8.8-185`, `iphoneos-arm64e`, RootHide, firmware `>=17.1.1 && <17.1.2`.
- Scheme B, second Scene creation, Direct-to-Bootstrap fallback, client orientation setters, geometry requests, snapshots, covers, and pixel rotation remain absent.
- A cold route is admitted only from an authoritative enumerable zero-handle result; `uniqueIdentity == false` alone is never evidence.
- Before exact bind there is no MeiFlow Shell, Coordinator, StartupPlaceholder, Lease target, or owner mutation.
- After exact bind, cold reuses the existing exact provider, SurfaceLease, Home demotion, SourceReleased, and 184 Atomic Reveal.
- No ordinary App assignment is inspected beyond one cheap pending-reservation check when no cold reservation exists.
- QQ, WeChat, Douyin, Barrage, Dock, Mini geometry, lock recovery, and same-aspect Direct contracts are unchanged.
- Source/build/package success does not prove the private Workspace cold-launch ABI or device behavior.
- The current branch is `codex/meiflow-stabilization-08859`, not main/master.
- The working tree already contains the accepted 181–184 implementation. Do not reset, revert, or hide it. Because several 185 files overlap that uncommitted foundation, do not create intermediate code commits that would silently absorb older changes; preserve an explicit diff manifest and produce the requested package.

---

## File Responsibility Map

**Create**

- `SmallWindow/Core/MFSmallWindowColdBootstrapPolicy.h` — pure-C eligibility, Owner-candidate admission, and identity stabilization dispositions.
- `SmallWindow/Core/MFSmallWindowColdBootstrapPolicy.c` — deterministic policy implementation with no UIKit/private objects.
- `SmallWindow/Scene/MFSceneSurfaceColdCandidate.h` — immutable Registry→Service candidate value.
- `SmallWindow/Scene/MFSceneSurfaceColdCandidate.m` — candidate initializer only.
- `SmallWindow/Service/MFSmallWindowService+ColdBootstrapHandoff.inc` — pre-bind reservation, Workspace cold launch, candidate stabilization, exact bind, and pre-bind failure cleanup.
- `tests/MFSmallWindowColdBootstrapPolicyTests.c` — real policy behavior.
- `tests/MFSceneSurfaceColdReservationTests.m` — real Registry reservation/promotion behavior.
- `tests/MFColdBootstrapHandoff185SourceTests.sh` — architecture ordering, forbidden-path, and version boundary checks.

**Modify**

- `SmallWindow/Core/MFSmallWindowOpenRoutePolicy.{h,c}` — add `CrossAspectColdBootstrapHandoff` and its staging/reacquisition contracts.
- `SmallWindow/Core/MFSmallWindowSessionContext.{h,m}` — add per-open cold state and diagnostics; reuse the existing Bootstrap generation.
- `SmallWindow/Scene/MFSceneSurfaceHandoffRegistry.{h,m}` — add one global cold reservation mode without changing exact reservation behavior.
- `SmallWindow/Scene/MFSceneOwnerHandoffController.m` — exact offer first, then one ABI-checked cold candidate offer using the same deferred activation block.
- `SmallWindow/Service/MFSmallWindowService.m` — imports, declarations, constants, and responsibility-slice include order.
- `SmallWindow/Service/MFSmallWindowService+OpenPipeline.inc` — policy input, route selection, report fields, and cold entry.
- `SmallWindow/Service/MFSmallWindowService+BootstrapHandoff.inc` — extract the post-bind exact-claim preparation shared by warm and cold.
- `SmallWindow/Service/MFSmallWindowService+OpenFailure.inc`, `+Close.inc`, `+SurfaceReadiness.inc` — route all Bootstrap cleanup through single reservation ownership and authority-gated Home restoration.
- `Makefile`, `tests/run.sh`, `control` — compile/test/package 185.
- `docs/CONSTRAINTS.md`, `docs/DEVELOPMENT.md`, `docs/PROJECT.md`, `docs/SMALL_WINDOW_ARCHITECTURE.md`, `SmallWindow/README.md` — describe 185 as a device-pending candidate and preserve 184 as the proven warm baseline.

---

### Task 1: Pure Cold Policy and Route

**Files:**

- Create: `SmallWindow/Core/MFSmallWindowColdBootstrapPolicy.h`
- Create: `SmallWindow/Core/MFSmallWindowColdBootstrapPolicy.c`
- Create: `tests/MFSmallWindowColdBootstrapPolicyTests.c`
- Modify: `SmallWindow/Core/MFSmallWindowOpenRoutePolicy.h`
- Modify: `SmallWindow/Core/MFSmallWindowOpenRoutePolicy.c`
- Modify: `tests/MFSmallWindowOpenRoutePolicyTests.c`

**Interfaces:**

- Produces:

```c
typedef struct {
    bool frontmostIsHome;
    bool ownerDispositionIsSceneAbsent;
    bool targetSceneAuthoritativelyAbsent;
    bool handlesEnumerable;
    bool enumerationCompleted;
    size_t handleContractFailureCount;
    size_t targetHandleCount;
    bool uniqueIdentityAvailable;
    bool retainedSessionPresent;
    bool targetOrientationConstrained;
    int targetAspectValue;
    int homeAspectValue;
} MFSmallWindowColdBootstrapEligibilityInputs;

bool MFSmallWindowColdBootstrapIsEligible(
    MFSmallWindowColdBootstrapEligibilityInputs inputs
);

typedef enum {
    MFSmallWindowColdIdentityResolutionReject = 0,
    MFSmallWindowColdIdentityResolutionRetry,
    MFSmallWindowColdIdentityResolutionAccept
} MFSmallWindowColdIdentityResolutionDisposition;

typedef struct {
    bool bundleMatches;
    bool generationMatches;
    bool managerGetterTransientNil;
    bool handlesGetterTransientNil;
    bool handlesEnumerable;
    bool enumerationCompleted;
    size_t handleContractFailureCount;
    size_t targetHandleCount;
    size_t targetSceneCount;
    bool uniqueIdentityComplete;
    bool candidateSceneMatches;
    bool retriesRemaining;
} MFSmallWindowColdIdentityResolutionInputs;

MFSmallWindowColdIdentityResolutionDisposition
MFSmallWindowClassifyColdIdentityResolution(
    MFSmallWindowColdIdentityResolutionInputs inputs
);

typedef struct {
    bool reservationPresent;
    bool scenePresent;
    bool presenterPresent;
    bool presentationViewPresent;
    bool clientProcessGetterValid;
    bool clientProcessPresent;
    bool processBundleGetterValid;
    bool processBundleMatches;
    bool sceneIdentifierGetterValid;
    bool sceneIdentifierMatches;
    bool targetAspectMatches;
} MFSmallWindowColdOwnerCandidateInputs;

bool MFSmallWindowColdOwnerCandidateIsEligible(
    MFSmallWindowColdOwnerCandidateInputs inputs
);
```

- Extends `MFSmallWindowOpenRouteInputs` with `authoritativeColdCrossAspectBootstrapEligible`.
- Adds `MFSmallWindowOpenRouteCrossAspectColdBootstrapHandoff`.

- [ ] **Step 1: Write failing literal policy tests**

Add table rows that independently derive expected outcomes:

```c
MFSmallWindowColdBootstrapEligibilityInputs eligible = {
    .frontmostIsHome = true,
    .ownerDispositionIsSceneAbsent = true,
    .targetSceneAuthoritativelyAbsent = true,
    .handlesEnumerable = true,
    .enumerationCompleted = true,
    .handleContractFailureCount = 0,
    .targetHandleCount = 0,
    .uniqueIdentityAvailable = false,
    .retainedSessionPresent = false,
    .targetOrientationConstrained = true,
    .targetAspectValue = 2,
    .homeAspectValue = 1
};
assert(MFSmallWindowColdBootstrapIsEligible(eligible));
eligible.enumerationCompleted = false;
assert(!MFSmallWindowColdBootstrapIsEligible(eligible));
```

Also assert: ABI failure rejects, nonzero handle rejects, same aspect rejects, retained session rejects; candidate admission requires every ABI/identity/aspect fact; identity resolution accepts only one exact identity, retries only transient manager/index states with retries remaining, and rejects multi-Scene or candidate mismatch.

- [ ] **Step 2: Run RED**

Run:

```sh
cc -std=c11 -Wall -Wextra -Werror \
  SmallWindow/Core/MFSmallWindowColdBootstrapPolicy.c \
  tests/MFSmallWindowColdBootstrapPolicyTests.c \
  -o /private/tmp/mf-cold-bootstrap-policy-red
```

Expected: nonzero exit because the policy module/API does not yet exist.

- [ ] **Step 3: Implement the minimal pure policy**

Implement conjunction-only eligibility, explicit candidate conjunction, and identity classification ordered as:

```text
bundle/generation mismatch or contract failure or count > 1 -> Reject
unique exact candidate -> Accept
only transient nil/incomplete/zero-index with retries -> Retry
everything else -> Reject
```

- [ ] **Step 4: Extend route tests before route production code**

Assert the new route wins after warm-exact and before interactive Direct, cannot stage before source release, does not abort for target Workspace ownership before SourceReleased, does abort afterward, and reports `cross-aspect-cold-bootstrap-handoff`.

- [ ] **Step 5: Run RED for route**

Run the existing route compile command from `tests/run.sh`. Expected: nonzero exit because the new enum/input/cases are absent.

- [ ] **Step 6: Implement the minimal route cases**

Add all switch cases explicitly; do not let a compiler default hide the new enum.

- [ ] **Step 7: Run GREEN**

Run both targeted C binaries. Expected: exit 0 and no compiler warnings.

---

### Task 2: Bundle Reservation Registry

**Files:**

- Create: `SmallWindow/Scene/MFSceneSurfaceColdCandidate.h`
- Create: `SmallWindow/Scene/MFSceneSurfaceColdCandidate.m`
- Create: `tests/MFSceneSurfaceColdReservationTests.m`
- Modify: `SmallWindow/Scene/MFSceneSurfaceHandoffRegistry.h`
- Modify: `SmallWindow/Scene/MFSceneSurfaceHandoffRegistry.m`

**Interfaces:**

- Produces:

```objc
typedef void (^MFSceneSurfaceColdCandidateHandler)(
    MFSceneSurfaceColdCandidate *candidate
);

- (nullable NSString *)pendingColdReservationBundleIdentifier;
- (nullable NSString *)reserveColdHandoffForBundleIdentifier:
        (NSString *)bundleIdentifier
                                                   openGeneration:
        (NSUInteger)openGeneration
                                                 targetAspectValue:
        (NSInteger)targetAspectValue
                                                           timeout:
        (NSTimeInterval)timeout
                                                  candidateHandler:
        (MFSceneSurfaceColdCandidateHandler)candidateHandler;
- (BOOL)offerAssignmentSourceForColdScene:(id)scene
                         bundleIdentifier:(NSString *)bundleIdentifier
                         nativeSourceSize:(CGSize)nativeSourceSize
                               activation:(dispatch_block_t)activation;
- (BOOL)bindColdReservationIdentifier:(NSString *)identifier
                                scene:(id)scene
                     bundleIdentifier:(NSString *)bundleIdentifier
                       openGeneration:(NSUInteger)openGeneration;
```

- `hasPendingClaimForScene:` recognizes `candidateScene` immediately after offer.
- Existing exact reservation methods retain their observable behavior.

- [ ] **Step 1: Write failing real Registry tests**

Instantiate a fresh Registry on the main thread and assert:

```objc
NSObject *scene = [NSObject new];
__block MFSceneSurfaceColdCandidate *received = nil;
NSString *reservation = [registry
    reserveColdHandoffForBundleIdentifier:@"app.cold"
                           openGeneration:7
                         targetAspectValue:2
                                  timeout:1.0
                         candidateHandler:^(MFSceneSurfaceColdCandidate *value) {
    received = value;
}];
NSCAssert(reservation.length > 0, @"cold reservation must arm");
NSCAssert([registry.pendingColdReservationBundleIdentifier
    isEqualToString:@"app.cold"], @"registry must expose only the pending bundle");
NSCAssert([registry offerAssignmentSourceForColdScene:scene
    bundleIdentifier:@"app.cold"
    nativeSourceSize:CGSizeMake(852.0, 393.0)
    activation:^{}], @"matching landscape candidate must be accepted");
NSCAssert([registry hasPendingClaimForScene:scene],
          @"offered candidate must satisfy the Owner exact-consumer gate");
```

Add wrong bundle/aspect, global duplicate reservation, second offer, wrong Scene bind, generation drift, second bind, cancel, and waiter-before-activation cases. Drain the main run loop only for the Registry’s real asynchronous callback.

- [ ] **Step 2: Run RED**

Compile the test against the current Registry. Expected: nonzero exit because the cold APIs and value object do not exist.

- [ ] **Step 3: Implement candidate and reservation mode**

Initialize arrays in `-init` so both `sharedRegistry` and real isolated tests work. Add an internal exact/cold mode, global one-cold-reservation enforcement, bounded timeout, candidate retention, one-time exact bind, and diagnostic counts.

- [ ] **Step 4: Preserve waiter ordering**

In `claimHandoffForScene:`, add the waiter before dispatching the stored activation. Cold reservations cannot promote before exact bind. Clear handlers and activation on cancel/expire/promotion.

- [ ] **Step 5: Run GREEN and exact-regression tests**

Run the new Registry test and existing 182 source test. Expected: both exit 0.

---

### Task 3: Owner Assignment Candidate Bridge

**Files:**

- Modify: `SmallWindow/Scene/MFSceneOwnerHandoffController.m`
- Create: `tests/MFColdBootstrapHandoff185SourceTests.sh` (Owner section)

**Consumes:**

- `pendingColdReservationBundleIdentifier`
- `MFSmallWindowColdOwnerCandidateIsEligible`
- `offerAssignmentSourceForColdScene:bundleIdentifier:nativeSourceSize:activation:`

**Produces:** one deferred activation block offered first to exact reservation, then to cold reservation only when the exact offer returns false.

- [ ] **Step 1: Write the failing Owner boundary check**

Require:

```text
exact offer occurs first
pending cold bundle is read only when exact offer is false
clientProcess, process bundle, Scene identifier and presentationView bounds use checked getters
cold candidate policy is evaluated
cold offer receives the same activation block
no owner mutation occurs inside candidate admission
```

Reject client orientation setters, geometry requests, second Scene creation, snapshots, and Direct provider calls from the Owner file.

- [ ] **Step 2: Run RED**

Run `tests/MFColdBootstrapHandoff185SourceTests.sh`. Expected: nonzero exit because the cold bridge markers/API calls are absent.

- [ ] **Step 3: Refactor the existing activation block once**

Create one copied `dispatch_block_t assignmentActivation` containing the existing generation/current checks and `attemptActiveOwnerHandoffV162...`. Pass it to the existing exact offer. Only when that returns false, read the pending cold bundle and build candidate facts.

- [ ] **Step 4: Add ABI-gated candidate facts**

Use the existing safe object getter for:

```text
scene.clientProcess
clientProcess.bundleIdentifier
scene.identifier
presenter.presentationView
presentationView.bounds
```

Require process bundle equality and the exact `sceneID:<bundle>-` prefix. The prefix is secondary evidence only; never mutate from it when process bundle ABI fails.

- [ ] **Step 5: Run GREEN plus controller compile tests**

Run the new source boundary test and `tests/run_scene_owner_handoff_controller.sh`. Expected: exit 0.

---

### Task 4: Cold Service Lifecycle and Shared Exact Claim

**Files:**

- Create: `SmallWindow/Service/MFSmallWindowService+ColdBootstrapHandoff.inc`
- Modify: `SmallWindow/Service/MFSmallWindowService.m`
- Modify: `SmallWindow/Service/MFSmallWindowService+BootstrapHandoff.inc`
- Modify: `SmallWindow/Core/MFSmallWindowSessionContext.{h,m}`
- Extend: `tests/MFColdBootstrapHandoff185SourceTests.sh`

**Interfaces:**

- Produces:

```objc
- (void)beginColdBootstrapHandoffForBundleIdentifier:(NSString *)bundleIdentifier
                                         fromSource:(MFSmallWindowRequestSource)source;
- (void)handleColdBootstrapCandidate:(MFSceneSurfaceColdCandidate *)candidate
                 bundleIdentifier:(NSString *)bundleIdentifier
                        generation:(NSUInteger)generation
                           attempt:(NSUInteger)attempt;
- (BOOL)prepareExactBootstrapClaimForBundleIdentifier:(NSString *)bundleIdentifier
                                                scene:(id)scene
                                               handle:(id)handle
                                        clientProcess:(id)clientProcess
                                reservationIdentifier:(NSString *)reservationIdentifier
                                           fromSource:(MFSmallWindowRequestSource)source
                                           generation:(NSUInteger)generation;
- (BOOL)cancelColdBootstrapHandoffWithReason:(NSString *)reason;
- (BOOL)cancelAnyBootstrapHandoffWithReason:(NSString *)reason;
```

- Cold context fields exactly match the approved spec and reuse `bootstrapHandoffGeneration`.

- [ ] **Step 1: Extend the failing architecture/order test**

Assert this source order inside the cold slice:

```text
reserveColdHandoff
< cold-bootstrap-reservation-armed-v185
< MFOpenApplicationWithSystemWorkspace
< candidate callback
< MFResolveUniqueApplicationSceneIdentity
< OpenTransaction bindExpectedSceneIdentifier
< Registry bindColdReservationIdentifier
< reservation ID transfer
< shared prepareExactBootstrapClaim
< exact provider waiter
```

Also assert no Shell/Coordinator/StartupPlaceholder/Direct provider creation appears in the cold slice before the shared helper.

- [ ] **Step 2: Run RED**

Expected: failure because the cold Service slice and context fields are absent.

- [ ] **Step 3: Add cold context state**

Add:

```objc
@property BOOL activeOpenUsesColdBootstrapHandoff;
@property NSString *coldBootstrapReservationIdentifier;
@property NSDate *coldBootstrapStartedAt;
@property BOOL coldBootstrapCandidateReceived;
@property BOOL coldBootstrapExactIdentityBound;
@property BOOL coldBootstrapWorkspaceLaunchIssued;
@property NSUInteger coldBootstrapIdentityResolutionAttempt;
```

Initialize/reset strings and expose non-content diagnostics.

- [ ] **Step 4: Implement pre-arm before Workspace launch**

Validate route/state/Workspace contract, increment the existing Bootstrap generation, reserve by bundle/open generation/target aspect, capture the 184 Home display basis, advance the transaction to `WaitingWorkspaceRelease`, then dispatch `MFOpenApplicationWithSystemWorkspace`. Log the reservation before the launch invocation.

- [ ] **Step 5: Implement bounded candidate identity stabilization**

Build `MFSmallWindowColdIdentityResolutionInputs` from the real resolver details. Retry only `Retry` at 40ms through attempt 5. On `Accept`, require candidate Scene identity, bind the existing OpenTransaction, bind Registry, transfer reservation ownership to the shared Bootstrap field, populate expected Scene/Handle/Process, and call the common helper.

- [ ] **Step 6: Extract and reuse exact-claim preparation**

Move the current warm handler’s WorkspaceFull lease construction, BeginTransfer, `activeOpenUsesSceneSurfaceHandoff`, target-acquired Home flag, transaction advance, and `continueOpening...exactSceneOnly:YES` into the common helper. Warm and cold both call it; neither duplicates Lease/provider/waiter logic.

- [ ] **Step 7: Implement ownership-aware cancellation**

Pre-bind cancellation removes only the cold reservation. Post-bind cancellation uses the existing shared reservation. An aggregate function dispatches to exactly one owner; no fallback double cancellation. Authority-gated failure restoration preserves a different user-selected frontmost App.

- [ ] **Step 8: Run GREEN**

Run the new source test, 182/183/184 source tests, OpenTransaction tests, and a full Objective-C syntax/build check. Expected: exit 0.

---

### Task 5: Route the Authoritative Cold Request

**Files:**

- Modify: `SmallWindow/Service/MFSmallWindowService+OpenPipeline.inc`
- Modify: `SmallWindow/Service/MFSmallWindowService+OpenFailure.inc`
- Modify: `SmallWindow/Service/MFSmallWindowService+Close.inc`
- Modify: `SmallWindow/Service/MFSmallWindowService+SurfaceReadiness.inc`
- Modify: `SmallWindow/Service/MFSmallWindowService+RoleContracts.inc` only if the stable diagnostic needs a route field; do not change geometry/admission.
- Extend: `tests/MFColdBootstrapHandoff185SourceTests.sh`

**Consumes:** pure eligibility policy, new route, cold Service entry, and aggregate Bootstrap cancellation.

- [ ] **Step 1: Add failing routing assertions**

Require production inputs to include enumerable/complete/zero-handle/zero-contract-failure/SceneAbsent/Home/constrained-cross-aspect/no-retained-session facts. Require `workspaceColdLaunchRequired=1`, `workspaceWarmActivationRequired=0`, and Direct staging disabled for the cold route.

- [ ] **Step 2: Run RED**

Expected: failure because OpenPipeline does not yet select the cold route.

- [ ] **Step 3: Compute and route the cold eligibility**

Populate the pure input from existing owner-resolution values. Split:

```objc
BOOL usesWarmBootstrapHandoff = ...;
BOOL usesColdBootstrapHandoff = ...;
BOOL usesAnyBootstrapHandoff =
    usesWarmBootstrapHandoff || usesColdBootstrapHandoff;
```

Only non-Bootstrap routes begin the Direct lease transfer. Warm calls its existing entry; cold calls the new pre-arm entry.

- [ ] **Step 4: Update cleanup call sites**

Replace lifecycle calls that own either Bootstrap route with `cancelAnyBootstrapHandoffWithReason:`. Keep the cold flag available long enough to emit route-specific commit/failure evidence, then clear it.

- [ ] **Step 5: Run GREEN and mutation checks**

Temporarily reason through these mutations and ensure tests catch them: accepting incomplete enumeration, placing cold after Direct, beginning Direct lease for cold, calling Workspace before reservation, allowing a second candidate, or double-canceling a promoted reservation.

---

### Task 6: Build Integration, Version, and Documentation

**Files:**

- Modify: `Makefile`
- Modify: `tests/run.sh`
- Modify: `control`
- Modify current docs listed in the File Responsibility Map.

- [ ] **Step 1: Add new test binaries and sources**

Compile the pure policy in the core file list, candidate in the Scene file list, and both test binaries in `tests/run.sh`. Run each binary immediately after compilation and include it in the cleanup trap.

- [ ] **Step 2: Set package version**

Change exactly:

```text
Version: 0.8.8-185
```

Update prior version source checks to expect 185 while retaining their 182–184 behavioral assertions.

- [ ] **Step 3: Update current docs**

Document 184 as the device-proven warm baseline and 185 as a cold candidate pending the first native Workspace client Surface result. Keep Scheme B only in future research/pitfalls; do not state cold startup is fixed.

- [ ] **Step 4: Run focused integration tests**

Run the new tests and every 182–184 test. Expected: all pass.

---

### Task 7: Full Verification, Independent Review, and Release Package

**Files/Artifacts:**

- Test log: `/private/tmp/meiflow-088185-tests.log`
- Build log: `/private/tmp/meiflow-088185-build.log`
- Audit directory: a fresh `/private/tmp/meiflow-088185-final-audit.*`
- Package: `packages/com.xcode.meiflow_0.8.8-185_iphoneos-arm64e.deb`

- [ ] **Step 1: Preserve a working-tree manifest**

Record `git status --short`, `git diff --stat`, and the list of new files before final verification. This proves no unrelated files were reset or deleted.

- [ ] **Step 2: Run the full suite freshly**

```sh
tests/run.sh > /private/tmp/meiflow-088185-tests.log 2>&1
```

Read the exit code and complete tail. Any failure blocks packaging.

- [ ] **Step 3: Run diff/placeholder/forbidden-path checks**

Run `git diff --check`, scan the new plan/code for placeholders, and confirm the cold Service/Owner slices contain no forbidden Scheme B, rotation, snapshot, second-Scene, or Direct fallback calls.

- [ ] **Step 4: Request independent code review**

Give the reviewer the approved spec, this plan, the 185 diff/file manifest, and test log. Fix all Critical and Important findings, then rerun the affected tests.

- [ ] **Step 5: Build the non-Debug package**

```sh
FINALPACKAGE=1 ./build.sh > /private/tmp/meiflow-088185-build.log 2>&1
```

Require exit 0 and the exact package filename.

- [ ] **Step 6: Audit the package**

Verify control metadata, architecture, minOS, Mach-O UUIDs, plist lint, entitlements, absence of dSYM/object/archive/map/debug payloads, installed size, byte size, and SHA-256. Extract to a fresh audit directory; do not trust the filename alone.

- [ ] **Step 7: Report the verification boundary**

State separately:

```text
source/static tests
RootHide arm64e compile/package
package metadata/payload audit
private ABI/device behavior pending
```

Do not claim the cold-start symptom fixed until the user installs 185 and provides the first cold-launch log/video.
