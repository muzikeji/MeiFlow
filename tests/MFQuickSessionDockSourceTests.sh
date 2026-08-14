#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_DOCK_HEADER="$MF_PROJECT_DIR/QuickReply/MFQuickSessionDockView.h"
MF_DOCK_SOURCE="$MF_PROJECT_DIR/QuickReply/MFQuickSessionDockView.m"
MF_COORDINATOR="$MF_PROJECT_DIR/QuickReply/MFQuickSessionDockCoordinator.m"
MF_PROJECTION_HEADER="$MF_PROJECT_DIR/QuickReply/MFQuickReplyDockProjectionPolicy.h"
MF_PROJECTION_SOURCE="$MF_PROJECT_DIR/QuickReply/MFQuickReplyDockProjectionPolicy.m"
MF_PRESENTER_HEADER="$MF_PROJECT_DIR/SmallWindow/MFFlymeWindowShellPresenter.h"
MF_PRESENTER_SOURCE="$MF_PROJECT_DIR/SmallWindow/MFFlymeWindowShellPresenter.m"
MF_LIGHTWEIGHT_GEOMETRY_HEADER="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowLightweightGeometry.h"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_LIMITS="$MF_PROJECT_DIR/QuickReply/MFQuickReplyLimits.h"

fail() {
    echo "MFQuickSessionDock source test failed: $1" >&2
    exit 1
}

contains() {
    file=$1
    needle=$2
    label=$3
    grep -Fq -- "$needle" "$file" || fail "$label"
}

excludes() {
    file=$1
    needle=$2
    label=$3
    if grep -Fq -- "$needle" "$file"; then
        fail "$label"
    fi
}

count_exactly() {
    file=$1
    needle=$2
    expected=$3
    label=$4
    actual=$(grep -Fc -- "$needle" "$file" || true)
    [ "$actual" -eq "$expected" ] ||
        fail "$label (expected $expected, found $actual)"
}

contains "$MF_LIMITS" 'MFQuickReplySessionCountSafetyLimit 4096U' \
    "Dock data count may only clamp at the shared corruption safety ceiling"
contains "$MF_COORDINATOR" 'MFQuickReplySessionCountSafetyLimit' \
    "Dock coordinator must not retain the legacy 32-item projection cap"

assert_sequence() {
    file=$1
    first=$2
    second=$3
    third=$4
    fourth=$5
    label=$6
    awk -v first="$first" -v second="$second" \
        -v third="$third" -v fourth="$fourth" '
        stage == 0 && index($0, first) > 0 { stage = 1; next }
        stage == 1 && index($0, second) > 0 { stage = 2; next }
        stage == 2 && index($0, third) > 0 { stage = 3; next }
        stage == 3 && index($0, fourth) > 0 { stage = 4 }
        END { if (stage != 4) exit 1 }
    ' "$file" || fail "$label"
}

assert_sequence_five() {
    file=$1
    first=$2
    second=$3
    third=$4
    fourth=$5
    fifth=$6
    label=$7
    awk -v first="$first" -v second="$second" -v third="$third" \
        -v fourth="$fourth" -v fifth="$fifth" '
        stage == 0 && index($0, first) > 0 { stage = 1; next }
        stage == 1 && index($0, second) > 0 { stage = 2; next }
        stage == 2 && index($0, third) > 0 { stage = 3; next }
        stage == 3 && index($0, fourth) > 0 { stage = 4; next }
        stage == 4 && index($0, fifth) > 0 { stage = 5 }
        END { if (stage != 5) exit 1 }
    ' "$file" || fail "$label"
}

assert_method_excludes() {
    file=$1
    method_start=$2
    next_method=$3
    forbidden=$4
    label=$5
    awk -v method_start="$method_start" -v next_method="$next_method" \
        -v forbidden="$forbidden" '
        index($0, method_start) > 0 { inside = 1; found = 1 }
        inside && index($0, next_method) > 0 &&
            index($0, method_start) == 0 { inside = 0 }
        inside && index($0, forbidden) > 0 { exit 1 }
        END { if (!found) exit 1 }
    ' "$file" || fail "$label"
}

for file in "$MF_DOCK_HEADER" "$MF_DOCK_SOURCE" \
            "$MF_PROJECTION_HEADER" "$MF_PROJECTION_SOURCE" \
            "$MF_PRESENTER_HEADER" "$MF_PRESENTER_SOURCE" \
            "$MF_LIGHTWEIGHT_GEOMETRY_HEADER"
do
    [ -f "$file" ] || fail "required production file is missing: $file"
done

# Dynamic five-slot geometry: no fixed avatar points. One slot is width/5,
# the circular avatar is 80% of that slot, and 1...5 items are centered as a
# group. Six or more items stay in one continuous, linear content strip.
contains "$MF_DOCK_SOURCE" \
    'MFQuickSessionDockVisibleSlotCount = 5' \
    "Dock geometry must have five visible slots"
contains "$MF_DOCK_SOURCE" \
    'MFQuickSessionDockAvatarDiameterRatio = 0.8' \
    "avatar diameter must remain 80 percent of a dynamic slot"
assert_sequence "$MF_DOCK_SOURCE" \
    'CGFloat MFQuickSessionDockSlotPitch(CGFloat dockWidth) {' \
    'dockWidth / (CGFloat)MFQuickSessionDockVisibleSlotCount' \
    'CGFloat MFQuickSessionDockAvatarDiameter(CGFloat dockWidth) {' \
    'MFQuickSessionDockAvatarDiameterRatio;' \
    "slot pitch and avatar diameter must derive from current Dock width"
assert_sequence_five "$MF_DOCK_SOURCE" \
    'CGFloat MFQuickSessionDockBelowShellExtent(CGFloat dockWidth) {' \
    'CGFloat pitch = MFQuickSessionDockSlotPitch(dockWidth);' \
    '(pitch - MFQuickSessionDockAvatarDiameter(dockWidth)) * 0.5;' \
    'return MAX(0.0, pitch - avatarInset);' \
    'CGFloat MFQuickSessionDockLeadingInset(' \
    "joint clamping must derive only the visual extent below the shell"
assert_sequence_five "$MF_DOCK_SOURCE" \
    'CGFloat MFQuickSessionDockLeadingInset(' \
    'renderableItemCount == 0 ||' \
    'renderableItemCount >= MFQuickSessionDockVisibleSlotCount' \
    'return 0.0;' \
    '(dockWidth - pitch * (CGFloat)renderableItemCount) * 0.5' \
    "one through four items must center while five fills the Dock"
assert_sequence "$MF_DOCK_SOURCE" \
    'CGFloat contentWidth = count > MFQuickSessionDockVisibleSlotCount' \
    '? pitch * (CGFloat)count : dockWidth;' \
    'self.scrollView.contentSize = CGSizeMake(contentWidth,' \
    'control.frame = CGRectMake(leadingInset + pitch * (CGFloat)index,' \
    "six or more items must form one continuous linear strip"

# Continuous scrolling snaps by one avatar pitch, never by a five-item page.
contains "$MF_DOCK_SOURCE" '_scrollView.pagingEnabled = NO;' \
    "UIKit page scrolling must remain disabled"
assert_sequence_five "$MF_DOCK_SOURCE" \
    'CGFloat MFQuickSessionDockSnappedContentOffsetX(' \
    '(renderableItemCount - MFQuickSessionDockVisibleSlotCount)' \
    'round(clamped / pitch) * pitch;' \
    '- (void)scrollViewWillEndDragging:' \
    'MFQuickSessionDockSnappedContentOffsetX(' \
    "continuous scrolling must settle on one-slot boundaries"
for forbidden in UIPageControl pageIndex currentPage numberOfPages pageControl
do
    excludes "$MF_DOCK_HEADER" "$forbidden" \
        "Dock API must not expose page state: $forbidden"
    excludes "$MF_DOCK_SOURCE" "$forbidden" \
        "Dock implementation must not create page state: $forbidden"
done

# The Dock is pure-avatar. Missing avatars and duplicate handles cannot create
# controls; opaque handles never become labels or visible text.
assert_sequence "$MF_DOCK_SOURCE" \
    'for (MFQuickSessionDockItem *item in snapshot.items ?: @[]) {' \
    'if (item.avatarImage == nil || item.opaqueSessionHandle.length == 0 ||' \
    'continue;' \
    '[renderable addObject:item];' \
    "missing-avatar and duplicate-handle items must be filtered before render"
for forbidden in UILabel displayName userName nickname setTitle:
do
    excludes "$MF_DOCK_SOURCE" "$forbidden" \
        "pure-avatar Dock must not render a name field: $forbidden"
done

# Long press is an explicit three-second pin gesture. Starting a horizontal
# pan cancels every still-possible pin recognizer so the two intents cannot
# race. Selected visuals and taps obey the ACK-driven single-flight contract.
contains "$MF_DOCK_SOURCE" \
    'MFQuickSessionDockPinMinimumPressDuration = 3.0' \
    "pin long press must remain exactly three seconds"
contains "$MF_DOCK_SOURCE" \
    'MFQuickSessionDockSelectedRingWidth = 2.0' \
    "selected ring must remain two points"
assert_sequence "$MF_DOCK_SOURCE" \
    'pinGesture.minimumPressDuration =' \
    'MFQuickSessionDockPinMinimumPressDuration;' \
    'pinGesture.cancelsTouchesInView = YES;' \
    '[control addGestureRecognizer:pinGesture];' \
    "each avatar must own the exact cancelling long-press recognizer"
assert_sequence "$MF_DOCK_SOURCE" \
    '- (void)cancelPendingPinGestures {' \
    'control.pinGesture.state == UIGestureRecognizerStatePossible' \
    '- (void)scrollViewWillBeginDragging:' \
    '[self cancelPendingPinGestures];' \
    "pan begin must cancel every not-yet-recognized pin"
assert_sequence_five "$MF_DOCK_SOURCE" \
    '- (void)handleAvatarTap:' \
    'if (self.selectionRequestPending) {' \
    'item == nil || item.isSelected ||' \
    'self.locallyPendingHandle = item.opaqueSessionHandle;' \
    'self.selectionRequestHandler(item.opaqueSessionHandle);' \
    "current taps must no-op and only one request may enter flight"
assert_sequence "$MF_DOCK_SOURCE" \
    '- (void)updateControlEnabledStates {' \
    'BOOL enabled = !pending;' \
    'control.enabled = enabled;' \
    'control.pinGesture.enabled = enabled;' \
    "an in-flight selection must disable every tap and pin target"
contains "$MF_DOCK_SOURCE" \
    'self.locallyPendingHandle = snapshot.pendingOpaqueSessionHandle;' \
    "only the next authoritative snapshot may clear or retain pending state"

# Applying a selection/ACK snapshot must keep existing controls mounted. The
# Dock reconciles by opaque handle and only removes handles absent from the
# incoming projection, preventing a state-only refresh from flashing.
contains "$MF_DOCK_SOURCE" \
    '- (void)reconcileControlsAnimated:(BOOL)animated {' \
    "Dock snapshots must reconcile controls in place"
contains "$MF_DOCK_SOURCE" \
    'available[control.opaqueSessionHandle] = control;' \
    "existing controls must be indexed by opaque handle"
contains "$MF_DOCK_SOURCE" \
    'MFQuickSessionAvatarControl *control = available[item.opaqueSessionHandle];' \
    "incoming items must reuse their matching controls"
contains "$MF_DOCK_SOURCE" \
    'if (animated && orderChanged && newControls.count > 0) {' \
    "only genuinely new controls may animate"
contains "$MF_DOCK_SOURCE" \
    'self.interactionEnabled = snapshot.interactionEnabled;' \
    "Dock must carry the generation rebind interaction gate"
contains "$MF_DOCK_SOURCE" \
    'BOOL pending = self.selectionRequestPending || !self.interactionEnabled;' \
    "retained avatars must be disabled while native anchors rebind"
contains "$MF_COORDINATOR" \
    'self.rebindingGeneration = YES;' \
    "generation replacement must enter a retained-visual rebind state"
contains "$MF_COORDINATOR" \
    'BOOL hasCompletedObservationSnapshot = incomingRevision > 0 &&' \
    "only a completed-observation revision may replace retained avatars"
contains "$MF_COORDINATOR" 'incomingRebindComplete' \
    "generation rebind must require the explicit completion marker"
contains "$MF_COORDINATOR" \
    'interactionEnabled:!self.rebindingGeneration' \
    "coordinator must publish the rebind gate without clearing the Dock"
excludes "$MF_DOCK_SOURCE" \
    '- (void)rebuildControlsAnimated:' \
    "Dock must not use the old full teardown/rebuild path"
assert_sequence "$MF_DOCK_SOURCE" \
    '_selectionRingView.layer.borderWidth =' \
    'MFQuickSessionDockSelectedRingWidth;' \
    '- (void)applyAvatarImage:' \
    'self.selectionRingView.hidden = !selected || pinned;' \
    "the selected ring must yield to the pinned visual"
contains "$MF_DOCK_HEADER" \
    '@property (nonatomic, assign, readonly, getter=isPinned) BOOL pinned;' \
    "the immutable Dock item must carry pin presentation state"
assert_sequence_five "$MF_DOCK_SOURCE" \
    '_pinnedGradientLayer.colors = @[' \
    'UIColor.systemRedColor.CGColor' \
    'UIColor.systemGreenColor.CGColor' \
    'UIColor.systemBlueColor.CGColor' \
    'UIColor.systemPurpleColor.CGColor' \
    "the pinned avatar must render a rainbow ring"
assert_sequence "$MF_DOCK_SOURCE" \
    'self.selectionRingView.hidden = !selected || pinned;' \
    'self.pinnedRingView.hidden = !pinned;' \
    'selected ? UIAccessibilityTraitSelected : 0' \
    '}' \
    "pin presentation must override blue without changing selection semantics"

# Runtime ordering is owned by the SpringBoard coordinator: optional persisted
# pin, exactly two frequent sessions, then current native list order. One seen
# set deduplicates all roles, so a promoted session cannot appear again later.
contains "$MF_COORDINATOR" 'QuickReplyPinnedOpaqueHandle' \
    "the single pin must persist across SpringBoard and client generations"
contains "$MF_COORDINATOR" 'MFQuickSessionLoadPinnedHandle' \
    "the coordinator must restore the persisted pin"
contains "$MF_COORDINATOR" 'MFQuickSessionSavePinnedHandle(handle);' \
    "a successful three-second pin must be persisted"
assert_sequence_five "$MF_COORDINATOR" \
    'if (pinned != nil) {' \
    '[result addObject:pinned];' \
    'if (frequentAdded == 2) {' \
    'for (NSDictionary<NSString *, id> *item in base) {' \
    'if ([seen containsObject:item[@"opaqueHandle"]]) {' \
    "pin and two frequent roles must precede a globally deduplicated native-order tail"

# Presenter integration is one sibling accessory in the existing full-screen
# transparent overlay. It must not resize the shell or add a second window.
count_exactly "$MF_MAKEFILE" 'QuickReply/MFQuickSessionDockView.m' 1 \
    "Makefile must link exactly one Dock view implementation"
contains "$MF_PRESENTER_HEADER" '- (void)applyQuickSessionDockSnapshot:' \
    "Presenter must expose the typed Dock snapshot boundary"
assert_sequence "$MF_PRESENTER_SOURCE" \
    'MFQuickSessionDockView *quickSessionDock =' \
    '[rootController.view addSubview:shell];' \
    '[rootController.view addSubview:quickSessionDock];' \
    'self.quickSessionDockView = quickSessionDock;' \
    "Dock must be a sibling in the existing overlay root"
count_exactly "$MF_PRESENTER_SOURCE" \
    '[rootController.view addSubview:quickSessionDock];' 1 \
    "Presenter must attach one Dock sibling"
excludes "$MF_PRESENTER_SOURCE" '[shell addSubview:quickSessionDock]' \
    "Dock must not expand or nest inside the existing shell"
excludes "$MF_DOCK_SOURCE" 'UIWindow' \
    "Dock view must never create a window"
assert_method_excludes "$MF_PRESENTER_SOURCE" \
    '- (void)updateQuickSessionDockVisibilityAndLayout {' \
    '- (CGRect)quickSessionDockHitFrame {' \
    'self.shellView.frame =' \
    "Dock layout must not mutate shell geometry"

# The shell already owns 8pt + 4pt + 8pt indicator chrome. Dock layout uses
# shell maxY as the avatar visual top and must not append another 8pt gap.
contains "$MF_LIGHTWEIGHT_GEOMETRY_HEADER" \
    'MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_BOTTOM_SPACING 8.0' \
    "white-bar chrome must retain its existing eight-point bottom spacing"
assert_sequence_five "$MF_PRESENTER_SOURCE" \
    'CGFloat avatarInset = (pitch - avatarDiameter) * 0.5;' \
    'dockView.frame = CGRectMake(' \
    'CGRectGetMinX(shellVisualFrame),' \
    'CGRectGetMaxY(shellVisualFrame) - avatarInset,' \
    'dockWidth,' \
    "Dock visual top must start after the existing white-bar spacing exactly once"
assert_method_excludes "$MF_PRESENTER_SOURCE" \
    '- (void)updateQuickSessionDockVisibilityAndLayout {' \
    '- (CGRect)quickSessionDockHitFrame {' \
    'CGRectGetMaxY(shellVisualFrame) +' \
    "Dock layout must not add a duplicate post-white-bar gap"
assert_sequence_five "$MF_PRESENTER_SOURCE" \
    '- (CGPoint)clampedCenter:(CGPoint)center scale:(CGFloat)scale {' \
    'if (self.quickSessionDockView.hasRenderableItems) {' \
    'CGFloat dockWidth = shellSize.width * scale;' \
    'MFQuickSessionDockBelowShellExtent(dockWidth);' \
    '(halfHeight + belowShellExtent) * 0.72' \
    "joint clamping must reserve the Dock below-shell extent without resizing the shell"

# Staged (!hostRevealed), Mini, EdgeHidden, Frozen, explicit transition and
# system occlusion all fail closed. Only occupied Dock slots intercept touch;
# transparent margins for a centered one-to-four-item Dock remain available to
# existing resize/pass-through handling.
assert_sequence_five "$MF_PRESENTER_SOURCE" \
    '- (BOOL)shouldShowQuickSessionDock {' \
    'self.hostRevealed && !self.compact && !self.edgeHidden &' \
    '!self.clientSurfaceFrozen &' \
    '!self.quickSessionDockTransitionActive &' \
    '!self.systemSwitcherVisuallyOccluded &' \
    "all unstable Presenter modes must hide and disable Dock input"
assert_sequence_five "$MF_DOCK_SOURCE" \
    '- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {' \
    'self.displayItems.count >= MFQuickSessionDockVisibleSlotCount' \
    'CGFloat leadingInset = MFQuickSessionDockLeadingInset(' \
    'pitch * (CGFloat)self.displayItems.count,' \
    'return CGRectContainsPoint(occupiedSlots, point);' \
    "Dock ownership must cover all five-plus slots but only centered occupied slots below five"
assert_sequence_five "$MF_PRESENTER_SOURCE" \
    '- (BOOL)quickSessionDockOwnsPointInOverlay:(CGPoint)point {' \
    'CGRectContainsPoint(hitFrame, point)' \
    'convertPoint:point fromView:self.overlayWindow' \
    'pointInside:localPoint withEvent:nil' \
    '- (void)reconcileQuickSessionDockJointEnvelopeAnimated:' \
    "Presenter must refine the broad Dock frame through the Dock's real occupied-slot hit test"
assert_sequence_five "$MF_PRESENTER_SOURCE" \
    '- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer' \
    'CGPoint location = [touch locationInView:self.overlayWindow];' \
    '[self quickSessionDockOwnsPointInOverlay:location]' \
    'return NO;' \
    'gestureRecognizer == self.bottomIndicatorDoubleTapGesture' \
    "owned Dock touches must be excluded before existing gestures arbitrate"
assert_sequence_five "$MF_PRESENTER_SOURCE" \
    'CGPoint candidate = candidateValue.CGPointValue;' \
    'CGRectContainsPoint(self.shellView.frame, candidate)' \
    '[self quickSessionDockOwnsPointInOverlay:candidate]' \
    'continue;' \
    'outsideCandidateCount += 1;' \
    "only shell and genuinely occupied Dock points may stay inside the shared overlay hit group"

# Projection is a globally deduplicated linear list with no selected/page
# input. Pin, frequent and verified message activity are independent roles;
# every tie falls back to first-observed sequence then the full value key.
contains "$MF_PROJECTION_HEADER" 'MFQuickReplyProjectLinearDockKeys(' \
    "projection must expose one linear key list"
for forbidden in pageIndex currentPage UIPageControl numberOfPages
do
    excludes "$MF_PROJECTION_HEADER" "$forbidden" \
        "projection must not expose page state: $forbidden"
    excludes "$MF_PROJECTION_SOURCE" "$forbidden" \
        "projection must not own page state: $forbidden"
done
excludes "$MF_PROJECTION_SOURCE" 'activeKey' \
    "selected state must not participate in projection"
excludes "$MF_PROJECTION_SOURCE" 'isSelected' \
    "selected state must not participate in projection"
assert_sequence_five "$MF_PROJECTION_SOURCE" \
    'MFQuickReplySessionRecord *pinnedRecord' \
    'MFQuickReplyAppendRecordIfNeeded(pinnedRecord, keys, seen);' \
    'if (left.activationCount > right.activationCount)' \
    'frequentCount == MFQuickReplyDockFrequentSlotCount' \
    'NSArray<MFQuickReplySessionRecord *> *remaining =' \
    "optional pin and two frequent roles must precede chronological fallback"
assert_sequence "$MF_PROJECTION_SOURCE" \
    'signal.evidenceState != MFQuickReplyEvidenceStateVerified' \
    'NSDate *current = activityByKey[signal.key];' \
    'activityByKey[signal.key] = signal.activityAt;' \
    'return [activityByKey copy];' \
    "only latest Verified message activity may affect order"
assert_sequence_five "$MF_PROJECTION_SOURCE" \
    'if (left.firstObservedSequence < right.firstObservedSequence)' \
    'if (left.firstObservedSequence > right.firstObservedSequence)' \
    'return MFQuickReplyCompareKeys(left.key, right.key);' \
    'NSMutableSet<MFQuickReplySessionKey *> *seen' \
    '[seen containsObject:record.key]' \
    "deduplication and every tie must have deterministic value order"

echo "MFQuickSessionDock source tests passed"
