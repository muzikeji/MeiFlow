#!/bin/sh
# Actual carrier ownership methods + both actual registered recognizers.
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-keyboard-ownership.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PYCODE'
from pathlib import Path
import sys
root,out=map(Path,sys.argv[1:])
carrier=(root/'SmallWindow/Presentation/MFKeyboardCarrierController.m').read_text()
def method(selector):
 a=carrier.find(selector)
 if a<0:return ''
 b=carrier.find('\n- (',a+2)
 return carrier[a:b] if b>=0 else carrier[a:]
priority=method('- (BOOL)ownsPriorityInteractionAtScreenPoint:(CGPoint)screenPoint {')
full=method('- (BOOL)ownsKeyboardInteractionAtPoint:')
prefix=(root/'tests/MFSmallWindowSystemInputTests.m').read_text().split('int main(void)')[0]
prefix=prefix.replace('static BOOL overlay,keyboardPriority;','static BOOL overlay;')
prefix=prefix.replace('@implementation MFKeyboardCarrierController', '''
// Simulate a carrier-local origin that differs from the touch's coordinate
// space. This catches using raw display coordinates as keyboard-local ones.
@interface InputSpace:UIWindow
@property CGPoint offset;
@end
@implementation InputSpace @end
@implementation MFKeyboardCarrierWindow
- (CGPoint)convertPoint:(CGPoint)p fromCoordinateSpace:(id)s {
 if ([s isKindOfClass:InputSpace.class]) {
  p.x+=((InputSpace*)s).offset.x;p.y+=((InputSpace*)s).offset.y;
 }
 return p;
}
@end
static BOOL MFKeyboardCarrierPointInRect(CGPoint p,MFSmallWindowInteractionRect r) {
 return CGRectContainsPoint(CGRectMake(r.x,r.y,r.width,r.height),p);
}
@implementation MFKeyboardCarrierController
''')
prefix=prefix.replace('- (BOOL)ownsPriorityInteractionAtScreenPoint:(CGPoint)p{(void)p;return keyboardPriority;}',priority)
prefix=prefix.replace('- (BOOL)ownsKeyboardInteractionAtPoint:(CGPoint)p inCoordinateSpace:(id<UICoordinateSpace>)s{(void)p;(void)s;return keyboardPriority;}', '')
prefix=prefix.replace('@implementation MFKeyboardCarrierController\n','@implementation MFKeyboardCarrierController\n'+full)
out.write_text(prefix+(root/'tests/MFSmallWindowKeyboardOwnershipTests.m.in').read_text())
PYCODE
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics \
 -I "$MF_ROOT/tests/fixtures/SystemGestureUIKit" -I "$MF_ROOT/SmallWindow/Interaction" -I "$MF_ROOT/SmallWindow/System" -I "$MF_ROOT/SmallWindow/Geometry" \
 "$MF_ROOT/SmallWindow/Interaction/MFSystemMiniGestureRecognizer.m" \
 "$MF_ROOT/SmallWindow/Interaction/MFSystemGestureAssertion.m" \
 "$MF_ROOT/SmallWindow/Interaction/MFSystemLightweightGestureRecognizer.m" \
 "$MF_ROOT/SmallWindow/Geometry/MFSmallWindowInteractionGeometry.c" \
 "$MF_ROOT/SmallWindow/Geometry/MFSmallWindowInputPolicy.c" "$MF_TMP/test.m" -lm -o "$MF_TMP/test"
"$MF_TMP/test"
