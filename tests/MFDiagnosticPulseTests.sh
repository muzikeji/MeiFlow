#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-diag-pulse.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
cat > "$MF_TMP/test.m" <<'EOF'
#import "Runtime/MFInterprocessBridgeCore.m"
#include <assert.h>
int main(void){@autoreleasepool{
 NSDate *now=NSDate.date;NSMutableDictionary *d=[@{@"bundleIdentifier":@"com.tencent.xin",@"sceneIdentifier":@"scene",@"sourcePID":@42,@"sequence":@1,@"reason":@"capture-interrupted",@"capturedAt":now,@"URL":@"never-pass",@"cameraFrames":@"never-pass"}mutableCopy];
 NSDictionary *accepted=MFBridgeDiagnosticPulse(d,now);assert(accepted.count==6&&!accepted[@"URL"]&&!accepted[@"cameraFrames"]);
 assert(!MFBridgeDiagnosticPulse(d,[now dateByAddingTimeInterval:3]));
 d[@"sourcePID"]=@0;assert(!MFBridgeDiagnosticPulse(d,now));d[@"sourcePID"]=@42;
 d[@"reason"]=@"launch-app-command";assert(!MFBridgeDiagnosticPulse(d,now));d[@"reason"]=@"capture-interrupted";
 __block NSUInteger count=0;id token=[NSNotificationCenter.defaultCenter addObserverForName:@"com.xcode.meiflow.app-diagnostic-pulse" object:nil queue:nil usingBlock:^(NSNotification *note){count++;assert([note.userInfo isEqual:accepted]);}];
 NSData *payload=[NSPropertyListSerialization dataWithPropertyList:d format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
 assert(MFBridgeServerCallback(NULL,6,(__bridge CFDataRef)payload,NULL)==NULL);assert(count==1);
 assert(!MFBridgeForeground().latestForegroundState&&!MFBridgeKeyboard().latestKeyboardState&&!MFBridgeForeground().contentLayouts);
 [NSNotificationCenter.defaultCenter removeObserver:token];
 puts("PASS diagnostic pulse: exact whitelist/freshness/PID, dedicated read-only delivery without changing Scene/keyboard/layout state");
}}
EOF
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$MF_ROOT" "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
