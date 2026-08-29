# Launcher Visual Isolation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Remove MeiFlow Launcher from idle SpringBoard orientation participation while preserving system-global gestures and every existing Launcher visual entry.

**Architecture:** Keep the existing Launcher UIWindow and view hierarchy as a reusable visual host, but make one pure policy and one coordinator method its only visibility authority. Remove physical-device orientation observation entirely; the Launcher reads only already-committed front-display/Scene evidence when existing business events require it.

**Tech Stack:** Objective-C/Objective-C++, UIKit, Foundation, Theos/Logos, host-side Clang tests, shell source-contract tests.

**Spec:** `docs/superpowers/specs/2026-08-29-versionless-dock-and-launcher-isolation-design.md`

## Global Constraints

- Do not add `shouldAutorotate`, `supportedInterfaceOrientations`, a geometry request, a private orientation setter, or client-pixel rotation.
- Remove `UIDeviceOrientationDidChangeNotification` from Launcher production source.
- System-global corner and fullscreen-shrink recognizers must remain registered through `MFRegisterSystemGlobalGestureRecognizer`.
- The Launcher UIWindow is visible only while fan, fan dismissal, More, Panda, or landscape rail visuals need it.
- Do not modify SmallWindow Scene acquisition, Scheme A runtime behavior, Mini entry semantics, QuickReply, or platform ABI.
- Preserve the user's existing dirty worktree. The user authorized commits on
  2026-08-29; each commit may contain only the task-owned files named by that
  task and must never stage unrelated 0.8.8-187 changes.

---

### Task 1: Add a pure visual-window visibility policy

**Files:**
- Modify: `SmallWindow/Interaction/MFSmallWindowLauncherController.h`
- Modify: `tests/MFSmallWindowLauncherOrientationPolicyTests.m`

**Interfaces:**
- Consumes: Boolean UI ownership/blocking facts already held by `MFSmallWindowLauncherController`.
- Produces: `MFSmallWindowLauncherVisualWindowState` and `MFSmallWindowLauncherVisualWindowShouldBeVisible(state)`.

- [ ] **Step 1: Write failing policy tests**

Add these cases to `MFSmallWindowLauncherOrientationPolicyTests.m` before its final failure check:

```objc
MFSmallWindowLauncherVisualWindowState visual = {0};
MF_ASSERT_FALSE(MFSmallWindowLauncherVisualWindowShouldBeVisible(visual));

visual.fanVisible = YES;
MF_ASSERT_TRUE(MFSmallWindowLauncherVisualWindowShouldBeVisible(visual));

visual = (MFSmallWindowLauncherVisualWindowState){
    .fanDismissalInFlight = YES
};
MF_ASSERT_TRUE(MFSmallWindowLauncherVisualWindowShouldBeVisible(visual));

visual = (MFSmallWindowLauncherVisualWindowState){
    .morePanelVisible = YES
};
MF_ASSERT_TRUE(MFSmallWindowLauncherVisualWindowShouldBeVisible(visual));

visual = (MFSmallWindowLauncherVisualWindowState){
    .pandaVisible = YES
};
MF_ASSERT_TRUE(MFSmallWindowLauncherVisualWindowShouldBeVisible(visual));

visual = (MFSmallWindowLauncherVisualWindowState){
    .landscapeRailVisible = YES
};
MF_ASSERT_TRUE(MFSmallWindowLauncherVisualWindowShouldBeVisible(visual));

visual.systemOccluded = YES;
MF_ASSERT_FALSE(MFSmallWindowLauncherVisualWindowShouldBeVisible(visual));
visual.systemOccluded = NO;
visual.locked = YES;
MF_ASSERT_FALSE(MFSmallWindowLauncherVisualWindowShouldBeVisible(visual));
visual.locked = NO;
visual.hiddenForActiveWindow = YES;
MF_ASSERT_FALSE(MFSmallWindowLauncherVisualWindowShouldBeVisible(visual));
```

- [ ] **Step 2: Run the focused policy test and verify failure**

Run:

```bash
MF_TEST_BIN=$(mktemp /private/tmp/mf-launcher-orientation-policy.XXXXXX)
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation \
  tests/MFSmallWindowLauncherOrientationPolicyTests.m \
  -o "$MF_TEST_BIN"
"$MF_TEST_BIN"
rm -f "$MF_TEST_BIN"
```

Expected: compilation fails because `MFSmallWindowLauncherVisualWindowState` and `MFSmallWindowLauncherVisualWindowShouldBeVisible` are undefined.

- [ ] **Step 3: Implement the pure policy**

Add to `MFSmallWindowLauncherController.h`:

```objc
typedef struct {
    BOOL fanVisible;
    BOOL fanDismissalInFlight;
    BOOL morePanelVisible;
    BOOL pandaVisible;
    BOOL landscapeRailVisible;
    BOOL systemOccluded;
    BOOL locked;
    BOOL hiddenForActiveWindow;
} MFSmallWindowLauncherVisualWindowState;

static inline BOOL MFSmallWindowLauncherVisualWindowShouldBeVisible(
    MFSmallWindowLauncherVisualWindowState state
) {
    BOOL blocked = state.systemOccluded || state.locked ||
        state.hiddenForActiveWindow;
    BOOL ownsVisual = state.fanVisible || state.fanDismissalInFlight ||
        state.morePanelVisible || state.pandaVisible ||
        state.landscapeRailVisible;
    return !blocked && ownsVisual;
}
```

- [ ] **Step 4: Re-run the focused policy test**

Run the Step 2 command again.

Expected: `MFSmallWindowLauncherOrientationPolicyTests: PASS` and exit 0.

- [ ] **Step 5: Review checkpoint**

Confirm the pure policy contains no UIKit object access and that every positive visual owner and every blocking state has an explicit test. Commit only the two Task 1 files.

---

### Task 2: Add source guards for native-orientation non-participation

**Files:**
- Modify: `tests/MFSmallWindowOrientationSourceTests.sh`

**Interfaces:**
- Consumes: `MF_LAUNCHER` path already declared by the source test.
- Produces: a source contract that fails while physical direction observation or new orientation authority remains.

- [ ] **Step 1: Add failing source assertions**

Add these checks beside the existing Launcher orientation guards:

```sh
reject_text "$MF_LAUNCHER" 'UIDeviceOrientationDidChangeNotification' \
    "Launcher must not observe physical device orientation"
reject_text "$MF_LAUNCHER" 'sceneGeometryDidChange:' \
    "Launcher must remove the physical-orientation callback"
reject_text "$MF_LAUNCHER" 'supportedInterfaceOrientations' \
    "Launcher must not become an orientation authority"
reject_text "$MF_LAUNCHER" 'shouldAutorotate' \
    "Launcher must not become an autorotation authority"
require_text "$MF_LAUNCHER" 'reconcileVisualWindowVisibilityForReason:' \
    "Launcher must centralize visual-window visibility"
require_text "$MF_LAUNCHER" 'MFSmallWindowLauncherVisualWindowShouldBeVisible' \
    "Launcher visibility must use the tested pure policy"
```

- [ ] **Step 2: Run the source test and verify failure**

Run:

```bash
sh tests/MFSmallWindowOrientationSourceTests.sh
```

Expected: failure at the physical-orientation notification or missing visibility coordinator assertion.

- [ ] **Step 3: Leave production unchanged until Task 3**

Do not weaken the assertions. Their failure is the TDD red state for the production edit.

---

### Task 3: Make Launcher UIWindow a visual-only host

**Files:**
- Modify: `SmallWindow/Interaction/MFSmallWindowLauncherController.m`

**Interfaces:**
- Consumes: `MFSmallWindowLauncherVisualWindowShouldBeVisible` from Task 1 and existing fan/More/Panda/rail states.
- Produces: `-reconcileVisualWindowVisibilityForReason:` and a bounded `fanDismissalInFlight` state.

- [ ] **Step 1: Add visual lifecycle state and coordinator declaration**

Add to the private interface:

```objc
@property (nonatomic, assign) BOOL fanDismissalInFlight;
- (void)reconcileVisualWindowVisibilityForReason:(NSString *)reason;
```

- [ ] **Step 2: Implement the single visibility authority**

Implement adjacent to `reconcileLauncherWindowLevelForReason:`:

```objc
- (void)reconcileVisualWindowVisibilityForReason:(NSString *)reason {
    if (self.window == nil) {
        return;
    }
    MFSmallWindowLauncherVisualWindowState state = {
        .fanVisible = self.fanMenuVisible,
        .fanDismissalInFlight = self.fanDismissalInFlight,
        .morePanelVisible = self.morePanelController.isVisible,
        .pandaVisible = self.pandaOrbButton != nil &&
            !self.pandaOrbButton.hidden,
        .landscapeRailVisible = self.landscapeRailVisible,
        .systemOccluded = self.systemSwitcherVisuallyOccluded,
        .locked = [self isSpringBoardLocked],
        .hiddenForActiveWindow = self.hiddenForActiveWindow
    };
    BOOL visible = MFSmallWindowLauncherVisualWindowShouldBeVisible(state);
    BOOL changed = self.window.hidden == visible ||
        self.window.userInteractionEnabled != visible;
    self.window.hidden = !visible;
    self.window.userInteractionEnabled = visible;
    if (changed) {
        [self emitInteractionEvent:@"launcher-visual-window-visibility"
                           details:@{
            @"reason": reason ?: @"",
            @"visible": @(visible),
            @"fanVisible": @(state.fanVisible),
            @"fanDismissalInFlight": @(state.fanDismissalInFlight),
            @"morePanelVisible": @(state.morePanelVisible),
            @"pandaVisible": @(state.pandaVisible),
            @"landscapeRailVisible": @(state.landscapeRailVisible),
            @"systemOccluded": @(state.systemOccluded),
            @"locked": @(state.locked),
            @"hiddenForActiveWindow": @(state.hiddenForActiveWindow),
            @"nativeOrientationMutation": @NO
        }];
    }
}
```

Keep the log value-only and bounded. Correct the `changed` expression during implementation only if the focused tests expose a truth-table mistake; the intended condition is “hidden or interaction state differs from the desired state.”

- [ ] **Step 3: Remove physical direction observation**

Delete the `UIDeviceOrientationDidChangeNotification` observer block and the entire `-sceneGeometryDidChange:` method. Keep `MFSceneStateDidChangeNotification`, `front-display-did-change`, and touch-down read-only refreshes.

- [ ] **Step 4: Hide the idle window after startup**

Replace unconditional `window.hidden = NO` with this order:

```objc
[self ensureGlobalGestureRecognizersInstalled];
[self ensureFullscreenShrinkGestureRecognizerInstalled];
[self reconcileVisualWindowVisibilityForReason:@"launcher-started"];
```

The root view already has a concrete frame, so gesture registration and corner geometry remain available while the window is hidden.

- [ ] **Step 5: Wire every visual transition**

Call the coordinator at these exact state boundaries:

```objc
// More visibility handler, after level reconciliation:
[self reconcileVisualWindowVisibilityForReason:visible
    ? @"more-panel-opened" : @"more-panel-dismissed"];

// reloadPreferences, after Panda/rail/fan states are reconciled:
[self reconcileVisualWindowVisibilityForReason:@"preferences-reloaded"];

// showFanMenuForLeftSide:, after fanMenuVisible=YES and before animation:
self.fanDismissalInFlight = NO;
[self reconcileVisualWindowVisibilityForReason:@"portrait-fan-opened"];

// landscape rail request / quick-dock replacement / Panda state changes:
[self reconcileVisualWindowVisibilityForReason:@"landscape-visual-state-changed"];

// switcher and hidden-for-active-window state changes:
[self reconcileVisualWindowVisibilityForReason:@"launcher-blocking-state-changed"];
```

- [ ] **Step 6: Preserve fan dismissal animation**

In `hideFanMenuAnimated:`:

```objc
BOOL holdsVisual = animated && buttons.count > 0;
self.fanDismissalInFlight = holdsVisual;
[self reconcileVisualWindowVisibilityForReason:
    holdsVisual ? @"portrait-fan-dismissal-began" : @"portrait-fan-hidden"];

void (^finish)(BOOL) = ^(__unused BOOL completed) {
    for (UIButton *button in buttons) {
        [button removeFromSuperview];
    }
    self.fanDismissalInFlight = NO;
    [self reconcileVisualWindowVisibilityForReason:
        @"portrait-fan-dismissal-completed"];
};
```

For `buttons.count == 0`, clear `fanDismissalInFlight` and reconcile before returning.

- [ ] **Step 7: Run focused tests**

Run:

```bash
MF_TEST_BIN=$(mktemp /private/tmp/mf-launcher-orientation-policy.XXXXXX)
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation \
  tests/MFSmallWindowLauncherOrientationPolicyTests.m \
  -o "$MF_TEST_BIN"
"$MF_TEST_BIN"
rm -f "$MF_TEST_BIN"
sh tests/MFSmallWindowOrientationSourceTests.sh
sh tests/MFLauncherIntentSourceTests.sh
```

Expected: all commands exit 0.

- [ ] **Step 8: Review checkpoint**

Search production source for direct `window.hidden` assignments. The startup and centralized coordinator may set it; unrelated system-switcher alpha preservation may remain, but no visual business method may independently decide idle visibility. Commit only the Task 2/3 Launcher and test files.

---

### Task 4: Verify Launcher isolation against the repository

**Files:**
- Verify only: Launcher files, tests, existing dirty worktree.

**Interfaces:**
- Consumes: Tasks 1–3.
- Produces: an offline-verified candidate ready for device build; it does not claim device success.

- [ ] **Step 1: Run all Launcher and orientation tests**

Run:

```bash
sh tests/MFSmallWindowOrientationSourceTests.sh
sh tests/MFLauncherIntentSourceTests.sh
./tests/run.sh
```

Expected: all exit 0. If the full suite fails, stop on the first concrete failure and use `superpowers:systematic-debugging`; do not weaken the new contract.

- [ ] **Step 2: Run static mutation guards**

Run:

```bash
rg -n 'UIDeviceOrientationDidChangeNotification|sceneGeometryDidChange:|supportedInterfaceOrientations|shouldAutorotate|requestGeometryUpdateWithPreferences:|setInterfaceOrientation:|setContentOrientation:' \
  SmallWindow/Interaction/MFSmallWindowLauncherController.m
```

Expected: no matches.

- [ ] **Step 3: Check the diff without touching unrelated changes**

Run:

```bash
git diff --check
git diff -- SmallWindow/Interaction/MFSmallWindowLauncherController.h \
  SmallWindow/Interaction/MFSmallWindowLauncherController.m \
  tests/MFSmallWindowLauncherOrientationPolicyTests.m \
  tests/MFSmallWindowOrientationSourceTests.sh
git status --short
```

Expected: no whitespace errors; only the intended hunks are attributed to this task. Existing unrelated dirty files remain untouched.

- [ ] **Step 4: Device acceptance handoff**

After a later build/install authorization step, collect live logs before the action and test:

```text
Home portrait -> physical landscape -> portrait
portrait corner fan -> More -> dismiss
real landscape App -> Panda/rail
fullscreen App -> bottom swipe to Mini
```

Expected: native system direction behavior matches plugin-disabled behavior; Launcher entries remain functional. Do not claim this from offline tests.
