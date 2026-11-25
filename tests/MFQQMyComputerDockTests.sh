#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-qq-my-computer.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r = Path(sys.argv[1])
inventory = (r / 'QuickReply/App/MFQQQuickReplyAdapter+Inventory.inc').read_text()
live = inventory.index('- (BOOL)refreshQQLiveDisplayInventoryFromController:\n')
a = inventory.index('    NSMutableArray<NSDictionary<NSString *, id> *> *rows =', live)
admission = inventory[a:inventory.index('    // Validate the entire identity projection', a)]
a = inventory.index('- (void)applyQQDataLineValuesToSession:')
session_values = inventory[a:live]
private = (r / 'QuickReply/App/MFPlatformQuickReplyRuntime+Private.h').read_text()
a = private.index('static inline BOOL MFObservedQQControllerRouteValues(id controller,\n')
route_values = private[a:private.index('static inline NSString *MFObservedQQIdentityFromController(id controller) {', a)]
runtime = (r / 'QuickReply/App/MFPlatformQuickReplyRuntime.m').read_text()
a = runtime.index('static BOOL MFObservedQQDataLineRouteContract(')
route = runtime[a:runtime.index('static void MFObservedQQRecentListChanged(', a)]
values = (r / 'QuickReply/App/MFQuickReplyRuntimeValues.m').read_text()
a = values.index('BOOL MFQuickReplyIdentityComponentIsValid')
values = values[a:values.index('NSString *MFQuickReplyNormalizedNickname', a)]
# Wiring that the slices above do not execute.
def ordered(text, parts, message):
    position = 0
    for part in parts:
        found = text.find(part, position)
        assert found >= 0, f'{message}: {part}'
        position = found + len(part)
pipeline = (r / 'QuickReply/App/MFQuickReplyActivationPipeline.inc').read_text()
ordered(pipeline, ['BOOL opensOnVisibleTab =', 'session.qqAvatarChatType == MFQQDataLineChatType;',
                   'if (![globalCoordinator isNavigationSurfaceReady:navigation]) {', 'if (opensOnVisibleTab ||',
                   '![globalCoordinator prepareNativeRouteContextForSurface:', 'ack(NO, @"not-ready");'],
        'from another tab a My Computer request must be refused before a return tab is remembered')
ordered(pipeline, ['BOOL dataLineRouteRequested =', 'session.qqAvatarChatType == MFQQDataLineChatType;',
                   '(c2cRouteRequested || groupRouteRequested ||', 'dataLineRouteRequested) &&',
                   '(dataLineRouteRequested &&', 'MFObservedQQDataLineRouteContract(NULL, NULL, NULL)));',
                   'BOOL routeInvoked = YES;', '} else if (dataLineRouteRequested) {',
                   'routeInvoked = MFObservedQQInvokeDataLineRoute(peerUIN);', '} @catch (__unused NSException *exception) {',
                   'routeInvoked = NO;', 'if (!routeInvoked) {', 'reason:@"native-failed"'],
        'a Dock tap on My Computer must go through its own route and report a failed call')
session_loop = inventory[live:]
ordered(session_loop, ['session.qqAvatarProviderKnown = YES;', 'BOOL dataLine = key.chatType == MFQQDataLineChatType;',
                       '[self applyQQDataLineValuesToSession:session peerUID:key.peerUID];', 'id localPath = dataLine ? nil :',
                       'if (!dataLine && avatarData.length == 0 &&', 'memoryImplementation != NULL) {',
                       'if (!dataLine && avatarData.length == 0 &&', 'providerPathImplementation != NULL) {'],
        'My Computer must get its own values and never be looked up in the avatar provider')
observation = (r / 'QuickReply/App/MFQQQuickReplyAdapter+Observation.inc').read_text()
ordered(observation, ['MFObservedQQDataLineController]) {', '} else {', 'identity = MFObservedQQIdentityFromController(controller);',
                      'self.runtime.pendingQQContact = nil;'], 'a My Computer chat opened without its list row must still be reported')
assert '@"FADataLineTransferMgr";' in (r / 'QuickReply/App/MFPlatformObservedABIContracts.m').read_text()
drawing = (r / 'QuickReply/App/MFQuickReplyRuntimeValues.m').read_text()
drawing = drawing[drawing.index('NSData *MFQQDataLineAvatarData(void) {'):]
body = drawing[:drawing.index('\n}\n')]
# 2026-11-25: the Dock shows QQ's own image for this row, read from QQ's
# bundle; it is never imitated with a drawing.
ordered(body, ['MFQQDataLineAvatarResourcePath', 'data.length > MFQuickReplyAvatarByteLimit', 'imageWithData:data'],
        "QQ's own icon must respect the avatar size limit and decode")
assert 'systemImageNamed' not in body and 'UIGraphics' not in body and 'UIRectFill' not in body, 'the icon must not be drawn locally'
assert '@"resource/Default/friendlist/conversation_PC_avatar@2x.png"' in (r / 'QuickReply/App/MFQuickReplyRuntimeValues.m').read_text()
fixture = (r / 'tests/MFQQMyComputerDockTests.m.in').read_text()
for marker, text in (('/* VALUES */', values), ('/* ADMISSION */', admission), ('/* ROUTE_VALUES */', route_values),
                     ('/* ROUTE */', route), ('/* SESSION_VALUES */', session_values)):
    assert fixture.count(marker) == 1, marker
    fixture = fixture.replace(marker, text)
Path(sys.argv[2]).write_text(fixture)
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$MF_ROOT/QuickReply/App" \
 "$MF_TMP/test.m" "$MF_ROOT/QuickReply/App/MFQQLiveDisplayNativeKey.m" -o "$MF_TMP/test"
"$MF_TMP/test"
