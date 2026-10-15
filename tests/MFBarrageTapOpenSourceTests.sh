#!/bin/sh
# Tapping a barrage opens the conversation behind it: the App reports only the
# event identifier through the bridge, SpringBoard recalls the bulletin it kept
# for that barrage and admits a Lightweight window through the same identity
# challenge the pull-down uses; the system notification action never runs. The
# overlay is tappable only on a scrolling label, so the game keeps every other
# touch.
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
fail() { echo "$1" >&2; exit 1; }
contains() { grep -Fq -- "$2" "$1" || fail "missing in $(basename "$1"): $3"; }
excludes() { if grep -Fq -- "$2" "$1"; then fail "$3"; fi; }
TWEAK="$MF_ROOT/Tweak.xm"
PIPELINE="$MF_ROOT/Barrage/MFBarrageSpringBoardPipeline.m"
BRIDGE="$MF_ROOT/Runtime/MFInterprocessBridgeCore.m"
CONTROLLER="$MF_ROOT/Barrage/MFBarrageController.m"
CLIENT="$MF_ROOT/Barrage/MFForegroundBarrageClient.m"
NOTIFICATION="$MF_ROOT/SmallWindow/Interaction/MFNotificationSmallWindowController.m"
ROUTER="$MF_ROOT/SmallWindow/Service/MFSmallWindowService+Router.inc"
# App side: hit only labels, report identifiers only.
contains "$CONTROLLER" '- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {' 'the overlay decides hits itself'
contains "$CONTROLLER" 'return self.itemAtPoint(point) != nil ? self : nil;' 'touches off a label fall through to the App'
contains "$CONTROLLER" 'CALayer *layer = item.label.layer.presentationLayer ?: item.label.layer;' 'hits are read from the presentation layer'
contains "$CONTROLLER" 'activeItem.event = event;' 'each scrolling label remembers its event'
contains "$CONTROLLER" 'id tapOpen = [strongSelf preferenceValueForKey:@"BarrageTapOpenEnabled"];' 'with tap-to-open off the overlay hits nothing'
contains "$CONTROLLER" 'if (self.tapHandler != nil) self.tapHandler(event);' 'the tap reaches the handler'
contains "$CONTROLLER" 'barrage event=tap id=%@ section=%@ handler=%d' 'the tap log carries identifiers only'
contains "$CLIENT" 'requestOpenForEventIdentifier:event.eventIdentifier' 'the client forwards the event identifier'
# Bridge: bounded, validated, eligibility-checked, main-thread handler.
contains "$BRIDGE" 'static const CFIndex MFBridgeBarrageOpenMessageID = 8;' 'dedicated message id'
contains "$BRIDGE" 'CFDataGetLength(data) > MFBridgeMaximumBarrageOpenPayloadBytes) return NULL;' 'payload is bounded'
contains "$BRIDGE" 'BOOL eligible = request != nil && MFBridgeBarrageAllowed(request[@"bundleIdentifier"]);' 'the sender must be the eligible fullscreen App'
contains "$BRIDGE" 'if (age > MFBridgeBarrageOpenMaximumAgeSeconds || age < -MFBridgeBarrageOpenMaximumAgeSeconds) return nil;' 'stale requests are dropped'
contains "$BRIDGE" 'dispatch_async(MFBridgeBarrageOpenQueue, ^{' 'the App sends off the main thread'
# SpringBoard: recall the bulletin, never run the notification action.
contains "$PIPELINE" 'MFBarrageRememberBulletin(eventIdentifier, bulletin, sectionID, YES);' 'a published barrage keeps its bulletin'
contains "$PIPELINE" 'MFBarrageRememberBulletin(eventIdentifier, latestPayload, sectionID, sender.length > 0);' 'a summary keeps its latest bulletin; an App-level one opens the App only'
contains "$PIPELINE" '[MFBarrageEventBridge setOpenRequestHandler:^(NSDictionary<NSString *, id> *request) {' 'SpringBoard handles tap requests'
contains "$PIPELINE" 'BOOL known = entry != nil && [section isEqualToString:request[@"sectionIdentifier"]];' 'unknown identifiers are ignored'
contains "$TWEAK" '[MFBarrageSpringBoardPipeline setOpenHandler:^(id bulletin, NSString *sectionIdentifier, BOOL conversationGoal) {' 'the entry wires the tap to the notification controller'
contains "$TWEAK" 'openBarrageBulletin:bulletin' 'the notification controller opens the conversation'
contains "$NOTIFICATION" '- (BOOL)openBarrageBulletin:(id)bulletin' 'barrage entry on the notification controller'
contains "$NOTIFICATION" 'openBarrageBundleIdentifierIfAdmissible:sectionIdentifier' 'admission goes through the service'
contains "$NOTIFICATION" 'barrage-open stage=%@ section=%@ goal=%@ challengeReady=%d presentation=lightweight systemActionExecuted=0 exactConversationRouted=0 identityLogged=0' 'the barrage path never runs the system action and logs no identity'
contains "$ROUTER" 'source:MFSmallWindowRequestSourceBarrage outcomeHandler:outcomeHandler];' 'the request carries the barrage source'
excludes "$MF_ROOT/docs/BUSINESS-CONTRACTS.md" '弹幕不可点击' 'the contracts no longer list the barrage as untappable'
echo "PASS barrage tap-to-open: label-only hits, identifier-only IPC, bounded and eligibility-checked request, bulletin recall, conversation admission without the system action"
