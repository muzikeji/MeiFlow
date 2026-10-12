#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_DOCK_HEADER="$MF_PROJECT_DIR/QuickReply/MFQuickSessionDockView.h"
MF_DOCK_SOURCE="$MF_PROJECT_DIR/QuickReply/MFQuickSessionDockView.m"
MF_COORDINATOR="$MF_PROJECT_DIR/QuickReply/MFQuickSessionDockCoordinator.m"
MF_DOCK_PREFERENCES="$MF_PROJECT_DIR/QuickReply/MFQuickReplyDockPreferences.m"
MF_PREFERENCE_NOTIFICATION_POLICY_HEADER="$MF_PROJECT_DIR/QuickReply/MFQuickSessionDockPreferenceNotificationPolicy.h"
MF_PREFERENCE_NOTIFICATION_POLICY_SOURCE="$MF_PROJECT_DIR/QuickReply/MFQuickSessionDockPreferenceNotificationPolicy.c"
MF_PROJECTION_HEADER="$MF_PROJECT_DIR/QuickReply/MFQuickReplyDockProjectionPolicy.h"
MF_PROJECTION_SOURCE="$MF_PROJECT_DIR/QuickReply/MFQuickReplyDockProjectionPolicy.m"
MF_PRESENTER_HEADER="$MF_PROJECT_DIR/SmallWindow/Presentation/MFSmallWindowShellPresenter.h"
MF_PRESENTER_SOURCE="$MF_PROJECT_DIR/SmallWindow/Presentation/MFSmallWindowShellPresenter.m"
MF_LIGHTWEIGHT_GEOMETRY_HEADER="$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowLightweightGeometry.h"
MF_PRESENTATION_METRICS_HEADER="$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowPresentationMetrics.h"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_LIMITS="$MF_PROJECT_DIR/QuickReply/MFQuickReplyLimits.h"
MF_PREFS_ROOT="$MF_PROJECT_DIR/prefs/Resources/Root.plist"
MF_PREFS_MAKEFILE="$MF_PROJECT_DIR/prefs/Makefile"
MF_BLACKLIST_PLATFORMS_CONTROLLER="$MF_PROJECT_DIR/prefs/MFConversationBlacklistPlatformsController.m"
MF_BLACKLIST_CONTROLLER="$MF_PROJECT_DIR/prefs/MFQuickReplyBlacklistController.m"
MF_REMOVED_APP_LIST_HEADER="$MF_PROJECT_DIR/prefs/MFSmallWindowAppListController.h"
MF_REMOVED_APP_LIST_SOURCE="$MF_PROJECT_DIR/prefs/MFSmallWindowAppListController.m"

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
            "$MF_PREFERENCE_NOTIFICATION_POLICY_HEADER" \
            "$MF_PREFERENCE_NOTIFICATION_POLICY_SOURCE" \
            "$MF_DOCK_PREFERENCES" \
            "$MF_PRESENTER_HEADER" "$MF_PRESENTER_SOURCE" \
            "$MF_LIGHTWEIGHT_GEOMETRY_HEADER" "$MF_PREFS_ROOT"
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
assert_sequence_five "$MF_DOCK_SOURCE" \
    'CGFloat contentExtent = MAX(extent,pitch*count);' \
    'self.scrollView.contentSize = vertical' \
    'self.scrollView.scrollEnabled = count > slots;' \
    'control.frame = vertical' \
    'leadingInset + pitch * (CGFloat)index' \
    "six or more items must form one continuous strip on either axis"
assert_sequence "$MF_DOCK_SOURCE" \
    '- (void)layoutAvatarWithDiameter:(CGFloat)avatarDiameter {' \
    'CGFloat horizontalInset =' \
    'CGFloat verticalInset =' \
    'CGRect avatarFrame = CGRectMake(horizontalInset, verticalInset,' \
    "avatar layout must center independently on the control width and height"
assert_sequence "$MF_DOCK_SOURCE" \
    'control.frame = vertical' \
    'CGRectGetWidth(self.bounds), pitch)' \
    '0.0, pitch, pitch);' \
    '[control layoutAvatarWithDiameter:avatarDiameter];' \
    "each control must receive its final frame before avatar centering"
contains "$MF_DOCK_SOURCE" \
    'quick-session-dock event=geometry-v129' \
    "the evidence package must publish event-driven Dock geometry"
contains "$MF_DOCK_SOURCE" \
    'lastGeometryEvidenceSignature' \
    "unchanged Dock layout must not emit repeated geometry evidence"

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
    'MFQuickSessionDockInteractionDecisionMake(' \
    'control.enabled = decision.activationEnabled;' \
    'control.pinGesture.enabled = decision.preferenceActionsEnabled;' \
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
contains "$MF_DOCK_SOURCE" 'self.interactionEnabled,' \
    "Dock interaction policy must consume the generation rebind gate"
contains "$MF_DOCK_SOURCE" 'self.selectionRequestPending,' \
    "Dock interaction policy must consume the in-flight request gate"
contains "$MF_COORDINATOR" \
    'self.rebindingGeneration = YES;' \
    "generation replacement must enter a fail-visible rebind state"
contains "$MF_COORDINATOR" \
    'BOOL hasCompletedObservationSnapshot = incomingRevision > 0 &&' \
    "only a completed-observation revision may publish live avatars"
contains "$MF_COORDINATOR" 'incomingRebindComplete' \
    "generation rebind must require the explicit completion marker"
contains "$MF_COORDINATOR" 'incomingItems.count > 0 &&' \
    "an empty early observation must not become an authoritative Dock snapshot"
contains "$MF_COORDINATOR" 'accepted.count == incomingItems.count;' \
    "every live Dock item must pass local decoding before publication"
contains "$MF_COORDINATOR" 'self.rawItems = @[];' \
    "non-authoritative snapshots must clear stale visuals instead of projecting Store state"
excludes "$MF_COORDINATOR" 'shouldApplyPersistedVisuals' \
    "persisted Store records must not be rendered as a live Dock"
contains "$MF_COORDINATOR" \
    'interactionEnabled:!self.rebindingGeneration' \
    "coordinator must publish the live-snapshot interaction gate"
excludes "$MF_DOCK_SOURCE" \
    '- (void)rebuildControlsAnimated:' \
    "Dock must not use the old full teardown/rebuild path"
assert_sequence "$MF_DOCK_SOURCE" \
    '_selectionRingView.layer.borderWidth =' \
    'MFQuickSessionDockSelectedRingWidth;' \
    '- (void)applyAvatarImage:' \
    'self.selectionRingView.hidden = !selected || pinned || hasUnread;' \
    "the selected ring must yield to pin and unread visuals"
contains "$MF_DOCK_HEADER" \
    '@property (nonatomic, assign, readonly, getter=isPinned) BOOL pinned;' \
    "the immutable Dock item must carry pin presentation state"
contains "$MF_DOCK_HEADER" \
    '@property (nonatomic, assign, readonly) BOOL hasUnread;' \
    "the immutable Dock item must carry value-only unread state"
assert_sequence "$MF_DOCK_SOURCE" \
    '_unreadRingView.layer.borderWidth =' \
    'MFQuickSessionDockSelectedRingWidth;' \
    '_unreadRingView.layer.borderColor = UIColor.systemGreenColor.CGColor;' \
    '- (void)applyAvatarImage:' \
    "the unread and selected avatar rings must share the exact border width"
excludes "$MF_DOCK_SOURCE" \
    'MFQuickSessionDockUnreadRingWidth' \
    "the unread ring must not maintain a second geometry constant"
contains "$MF_DOCK_SOURCE" \
    '_unreadRingView.layer.borderColor = UIColor.systemGreenColor.CGColor;' \
    "non-pinned unread sessions must render a green ring"
assert_sequence_five "$MF_DOCK_SOURCE" \
    '_pinnedGradientLayer.colors = @[' \
    'UIColor.systemRedColor.CGColor' \
    'UIColor.systemGreenColor.CGColor' \
    'UIColor.systemBlueColor.CGColor' \
    'UIColor.systemPurpleColor.CGColor' \
    "the pinned avatar must render a rainbow ring"
assert_sequence_five "$MF_DOCK_SOURCE" \
    'self.unreadRingView.hidden = !hasUnread || pinned;' \
    'self.selectionRingView.hidden = !selected || pinned || hasUnread;' \
    'self.pinnedRingView.hidden = !pinned;' \
    'self.accessibilityValue = hasUnread ? @"有新消息" : nil;' \
    'selected ? UIAccessibilityTraitSelected : 0' \
    "pin must stay rainbow-only while non-pinned unread overrides blue"
excludes "$MF_DOCK_SOURCE" \
    'self.pinnedRingView.hidden = !pinned || hasUnread;' \
    "unread state must never hide the persistent pin rainbow"
contains "$MF_COORDINATOR" \
    '@"hasUnread": @([unreadValue boolValue])' \
    "the coordinator must retain authenticated unread state"
contains "$MF_COORDINATOR" \
    'hasUnread:[value[@"hasUnread"] boolValue]' \
    "the coordinator must project unread state into immutable Dock items"

# Runtime ordering is owned by the pure production policy and consumed by the
# SpringBoard coordinator: blacklist first, one optional persisted pin, then
# every remaining conversation in the platform-native relative order.
contains "$MF_DOCK_PREFERENCES" 'QuickReplyPinnedOpaqueHandle' \
    "the single pin must persist across SpringBoard and client generations"
contains "$MF_COORDINATOR" 'MFQuickReplyDockLoadPinnedHandleForBundleIdentifier' \
    "the coordinator must restore the persisted pin"
contains "$MF_COORDINATOR" 'pinRetirementEligible = persistedInventoryComplete &&' \
    "an empty process hello must never retire the persistent pin"
contains "$MF_COORDINATOR" 'incomingItems.count > 0 && accepted.count == incomingItems.count' \
    "pin retirement must require a nonempty completely decoded inventory"
contains "$MF_COORDINATOR" 'MFQuickReplyDockSavePinnedHandleForBundleIdentifier(' \
    "a successful three-second pin must be persisted per platform"
excludes "$MF_DOCK_PREFERENCES" 'QuickReplyFrequentSessionsEnabled' \
    "the removed frequent preference must not remain readable"
contains "$MF_DOCK_PREFERENCES" 'QuickReplyDockBlacklistedOpaqueHandles' \
    "the blacklist must persist opaque handles only"
assert_sequence_five "$MF_PROJECTION_SOURCE" \
    '[result addObject:pinnedItem];' \
    'if (item != pinnedItem) {' \
    '[blacklist containsObject:handle]' \
    '[nativeOrder addObject:item]' \
    'return MFQuickReplyPromotePinnedItem(nativeOrder, pinnedItem);' \
    "blacklist, one pin and the untouched native tail must stay in priority order"
excludes "$MF_PROJECTION_SOURCE" 'activationCount' \
    "activity counters must never participate in Dock projection"

# A direction-locked downward avatar pan owns the blacklist intent. Horizontal
# movement must fail that recognizer so the existing linear scroll remains
# available, and the Presenter confirms before mutating persistence.
contains "$MF_DOCK_HEADER" 'MFQuickSessionDockBlacklistRequestHandler' \
    "Dock must expose an opaque blacklist intent"
assert_sequence_five "$MF_DOCK_SOURCE" \
    'UIPanGestureRecognizer *blacklistGesture =' \
    'blacklistGesture.delegate = self;' \
    'requireGestureRecognizerToFail:blacklistGesture' \
    'if (outward < MFQuickSessionDockBlacklistMinimumTranslation' \
    'self.blacklistRequestHandler(item.opaqueSessionHandle);' \
    "downward blacklist must be direction locked and preserve horizontal scroll"
assert_sequence "$MF_PRESENTER_SOURCE" \
    'void (^requestHandler)(NSString *) = [self.quickSessionBlacklistRequestHandler copy];' \
    'alertControllerWithTitle:@"隐藏这个会话头像？"' \
    'actionWithTitle:@"加入黑名单"' \
    'requestHandler(handle);' \
    "Presenter must confirm through the original guarded handler"
excludes "$MF_PREFS_ROOT" '<string>QuickReplyFrequentSessionsEnabled</string>' \
    "settings must not expose the removed frequent-session switch"
contains "$MF_PREFS_ROOT" '<string>MFConversationBlacklistPlatformsController</string>' \
    "settings must route blacklist management through the platform list"
excludes "$MF_PREFS_ROOT" '<string>MFQuickReplyBlacklistController</string>' \
    "root settings must not bypass platform selection"
excludes "$MF_PREFS_ROOT" '<string>管理小窗应用</string>' \
    "the obsolete small-window application management entry must be removed"
contains "$MF_BLACKLIST_PLATFORMS_CONTROLLER" \
    '[self platformSpecifierNamed:@"微信"' \
    "platform blacklist settings must include WeChat"
contains "$MF_BLACKLIST_PLATFORMS_CONTROLLER" \
    '[self platformSpecifierNamed:@"QQ"' \
    "platform blacklist settings must include QQ"
contains "$MF_BLACKLIST_PLATFORMS_CONTROLLER" \
    '[self platformSpecifierNamed:@"抖音"' \
    "platform blacklist settings must include Douyin"
count_exactly "$MF_BLACKLIST_PLATFORMS_CONTROLLER" \
    'detail:MFPlatformConversationBlacklistController.class' 3 \
    "QQ, WeChat and Douyin must open one platform-scoped blacklist page"
contains "$MF_BLACKLIST_PLATFORMS_CONTROLLER" \
    'MFQuickReplyPseudonymPreferencesForBundleIdentifier' \
    "QQ and WeChat live-v2 pages must use their isolated pseudonym preferences"
contains "$MF_BLACKLIST_PLATFORMS_CONTROLLER" \
    'MFQuickReplyFetchBlacklistLivePreview(' \
    "QQ and WeChat live-v2 pages must load current avatar and nickname previews"
MF_LEGACY_CHANGE_CALLBACK=$(awk '
    /static void MFQuickSessionDockPreferencesDidChange\(/ {
        inside = 1
    }
    inside { print }
    inside && /^}/ { exit }
' "$MF_COORDINATOR")
MF_PSEUDONYM_CHANGE_CALLBACK=$(awk '
    /static void MFQuickSessionDockPseudonymPreferencesDidChange\(/ {
        inside = 1
    }
    inside { print }
    inside && /^}/ { exit }
' "$MF_COORDINATOR")
printf '%s\n' "$MF_LEGACY_CHANGE_CALLBACK" |
    grep -Fq 'MFQuickSessionDockPreferenceNotificationLegacy' ||
    fail "legacy preference changes must use the tested Douyin reload policy"
printf '%s\n' "$MF_PSEUDONYM_CHANGE_CALLBACK" |
    grep -Fq 'MFQuickSessionDockPreferenceNotificationPseudonym' ||
    fail "pseudonym preference changes must use the tested QQ/WeChat reload policy"
contains "$MF_COORDINATOR" \
    'static void MFQuickSessionDockInstallPreferenceObservers(void)' \
    "Dock preference observers must have one process-global installation gate"
contains "$MF_COORDINATOR" 'static dispatch_once_t onceToken;' \
    "Dock preference observer installation must be idempotent"
contains "$MF_COORDINATOR" 'MFQuickSessionDockInstallPreferenceObservers();' \
    "every coordinator start must pass through the process-global observer gate"
assert_method_excludes "$MF_COORDINATOR" \
    '- (void)start {' \
    '- (void)attachPresenter:' \
    'CFNotificationCenterAddObserver(' \
    "individual coordinators must not register duplicate Darwin observers"
count_exactly "$MF_COORDINATOR" 'CFNotificationCenterAddObserver(' 2 \
    "the global observer hub must register exactly the two preference channels"
count_exactly "$MF_MAKEFILE" \
    'QuickReply/MFQuickSessionDockPreferenceNotificationPolicy.c' 1 \
    "Makefile must link the tested preference notification routing policy once"
contains "$MF_PREFS_MAKEFILE" 'MFConversationBlacklistPlatformsController.m' \
    "preferences bundle must compile the platform blacklist hierarchy"
excludes "$MF_PREFS_MAKEFILE" 'MFSmallWindowAppListController.m' \
    "preferences bundle must not compile the removed application list"
excludes "$MF_PREFS_MAKEFILE" '../SmallWindow/Interaction/MFSmallWindowAppCatalog.m' \
    "preferences bundle must not retain the removed application-list dependency"
if [ -e "$MF_BLACKLIST_CONTROLLER" ] ||
   [ -e "$MF_REMOVED_APP_LIST_HEADER" ] ||
   [ -e "$MF_REMOVED_APP_LIST_SOURCE" ]; then
    echo "removed small-window application settings sources must not remain in the tree" >&2
    exit 1
fi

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

# The shell already owns 10pt + 4pt + 10pt indicator chrome. Dock layout uses
# shell maxY as the avatar visual top and must not append another gap.
contains "$MF_PRESENTATION_METRICS_HEADER" \
    'MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_TOP_SPACING 10.0' \
    "white-bar chrome must use the confirmed ten-point top spacing"
contains "$MF_PRESENTATION_METRICS_HEADER" \
    'MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_BOTTOM_SPACING 10.0' \
    "white-bar chrome must use the confirmed ten-point avatar spacing"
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
    'if (!self.landscapeWorkspaceActive &&' \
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
    'if (self.displayItems.count >= slots) return YES;' \
    'CGFloat leadingInset = vertical ? 0.0 :' \
    'pitch * (CGFloat)self.displayItems.count,' \
    'return CGRectContainsPoint(occupiedSlots, point);' \
    "Dock ownership must follow occupied slots; vertical short lists start at the top"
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
    'gestureRecognizer == self.topDragGesture' \
    "owned Dock touches must be excluded before existing gestures arbitrate"
contains "$MF_PRESENTER_SOURCE" \
    'return [owner quickSessionDockOwnsPointInOverlay:overlayPoint];' \
    "Lightweight system input must honor actual occupied Dock slots"
assert_sequence_five "$MF_PRESENTER_SOURCE" \
    'CGPoint candidate = candidateValue.CGPointValue;' \
    'CGRectContainsPoint(self.shellView.frame, chromePoint)' \
    '[self quickSessionDockOwnsPointInOverlay:candidate]' \
    'continue;' \
    'outsideCandidateCount += 1;' \
    "only shell and genuinely occupied Dock points may stay inside the shared overlay hit group"

# Projection is one globally deduplicated native-order list with no selected or
# page input. A single optional pin is the only ordering override.
contains "$MF_PROJECTION_HEADER" 'MFQuickReplyProjectTransportDockItems(' \
    "production transport projection must be a pure tested policy"
contains "$MF_COORDINATOR" 'MFQuickReplyProjectTransportDockItems(' \
    "SpringBoard Coordinator must call the production projection policy"
excludes "$MF_COORDINATOR" 'sortedArrayUsingComparator:' \
    "SpringBoard Coordinator must not duplicate production ranking"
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
excludes "$MF_PROJECTION_HEADER" 'MFQuickReplyProjectLinearDockKeys(' \
    "the retired activity-ranked projection must not remain public"
excludes "$MF_PROJECTION_SOURCE" 'MFQuickReplyMessageActivitySignal' \
    "message activity must not remain an ordering input"

echo "MFQuickSessionDock source tests passed"
