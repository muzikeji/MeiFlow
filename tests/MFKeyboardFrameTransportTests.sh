#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-keyboard-frame-transport.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r=Path(sys.argv[1]);s=(r/'Runtime/MFInterprocessBridgeCore.m').read_text();a=s.index('+ (void)publishKeyboardFrameDictionary:');a=s.index('    NSMutableDictionary<NSString *, id> *filtered',a);b=s.index('    dispatch_async(MFBridgePort().clientStateQueue',a)
head='''#import <Foundation/Foundation.h>
#import "MFInterprocessBridgeCore.h"
#include <assert.h>
static NSDictionary *wire(NSDictionary *frameDictionary) {
'''
end='''
 NSData *data=[NSPropertyListSerialization dataWithPropertyList:snapshot format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
 return [NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:NULL];
}
int main(void){@autoreleasepool{
 NSDate *now=[NSDate date];
 NSDictionary *state=@{@"active":@YES,@"bundleIdentifier":@"app",@"sceneIdentifier":@"scene",@"serverIdentifier":@"server",@"generation":@7};
 NSMutableDictionary *frame=[@{@"bundleIdentifier":@"app",@"sceneIdentifier":@"scene",@"serverIdentifier":@"server",@"generation":@7,@"visible":@YES,@"x":@0,@"y":@573.6666667,@"width":@393,@"height":@278.3333333,@"duration":@.25,@"curve":@7,@"capturedAt":now,@"frameCoordinateSpace":@"client-keyboard-reference-v1",@"referenceWidth":@393,@"referenceHeight":@852,@"unrelated":@"discard"} mutableCopy];
 NSDictionary *packet=wire(frame);
 assert([packet[@"frameCoordinateSpace"] isEqual:@"client-keyboard-reference-v1"]);
 assert([packet[@"referenceWidth"] isEqual:@393]&&[packet[@"referenceHeight"] isEqual:@852]);
 assert(!packet[@"unrelated"]);
 NSDictionary *accepted=MFInterprocessAcceptedKeyboardFrameCandidate(packet,state,now);
 assert([accepted[@"frameCoordinateSpace"] isEqual:@"client-keyboard-reference-v1"]&&[accepted[@"referenceHeight"] isEqual:@852]);
 frame[@"generation"]=@6;assert(!MFInterprocessAcceptedKeyboardFrameCandidate(wire(frame),state,now));
 puts("MFKeyboardFrameTransportTests passed: actual outbound whitelist, binary serialization, exact-owner acceptance, reference preservation, stale rejection");
}}
'''
Path(sys.argv[2]).write_text(head+s[a:b]+end)
PY
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation \
 -I "$MF_ROOT/Runtime" "$MF_ROOT/Runtime/MFInterprocessBridgeCore.m" "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
