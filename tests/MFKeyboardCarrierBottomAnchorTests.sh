#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-keyboard-bottom.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r = Path(sys.argv[1]); s = (r / 'SmallWindow/Presentation/MFKeyboardCarrierController.m').read_text()
start = s.index('@implementation MFKeyboardCarrierController')
def method(signature):
    a = s.index(signature, start); b = s.index('\n- (', a + 3)
    return s[a:b]
constants = s[s.index('static CGFloat const MFKeyboardCarrierMinimumScale'):s.index('static NSString * const MFKeyboardCarrierWindowAccessibilityIdentifier')]
constants = '\n'.join(line for line in constants.splitlines(True) if True)
keys = s[s.index('static NSString *MFKeyboardCarrierGeometryKey('):s.index('static BOOL MFKeyboardCarrierSuperviewUsesHostConstraints(')]
ra = s.index('        // A new native/display geometry owns its pose.', start)
rb = s.index('        if (displayChanged) [self applyPersistedCarrierGeometryToViewport:viewportView];', ra)
rebase = ('- (void)rebaseToTargetFrame:(CGRect)target {\n'
          '    MFKeyboardCarrierWindow *window = self.carrierWindow; UIView *viewportView = self.carrierViewportView;\n'
          '    struct { CGRect reportedKeyboardFrame, targetFrame, nativeKeyboardFrame; CGFloat hostFitScale; } geometry = {target, target, target, 1.0};\n'
          '    CGRect displayBounds = window.screen.coordinateSpace.bounds; CGAffineTransform displayTransform = CGAffineTransformIdentity;\n'
          '    BOOL displayChanged = NO;\n    {\n' + s[ra:rb] + '    }\n}\n')
body = '\n'.join([method('- (void)applyPersistedCarrierGeometryToViewport:'), method('- (CGFloat)carrierBottomYRatioForViewport:'), method('- (void)persistCarrierGeometry {'),
                  method('- (CGPoint)clampedCarrierViewportCenter {'), rebase])
fixture = (r / 'tests/MFKeyboardCarrierBottomAnchorTests.m.in').read_text()
Path(sys.argv[2]).write_text(fixture.replace('/* CONSTANTS */', constants).replace('/* KEYS */', keys).replace('/* PRODUCTION */', body))
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-const-variable -framework Foundation -framework CoreGraphics "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
