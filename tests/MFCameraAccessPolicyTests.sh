#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-camera-access.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
cat > "$MF_TMP/test.m" <<'EOF'
#import "Runtime/MFCameraAccessState.h"
#include <assert.h>
int main(void){@autoreleasepool{
 NSDate *now=NSDate.date;NSMutableDictionary *entry=[@{@"bundle":@"com.example.scan",@"role":@"lightweight"}mutableCopy];
 NSMutableDictionary *state=[@{@"version":@1,@"enabled":@YES,@"entries":@[entry]}mutableCopy];
 assert(MFCameraAccessStateAllows(state,@[@"com.example.scan"],now,YES));
 assert(!MFCameraAccessStateAllows(state,@[@"com.example.other"],now,YES));
 assert(!MFCameraAccessStateAllows(state,@[@"com.example.scan"],now,NO));
 entry[@"role"]=@"mini";assert(MFCameraAccessStateAllows(state,@[@"com.example.scan"],now,YES));
 for(NSString *role in @[@"edge-hidden",@"closed",@"workspace-full",@"closing"]){entry[@"role"]=role;assert(!MFCameraAccessStateAllows(state,@[@"com.example.scan"],now,YES));}
 entry[@"role"]=@"opening";assert(!MFCameraAccessStateAllows(state,@[@"com.example.scan"],now,YES));
 entry[@"deadline"]=[now dateByAddingTimeInterval:8];assert(MFCameraAccessStateAllows(state,@[@"com.example.scan"],now,YES));
 assert(!MFCameraAccessStateAllows(state,@[@"com.example.scan"],[now dateByAddingTimeInterval:9],YES));
 entry[@"deadline"]=[now dateByAddingTimeInterval:100];assert(!MFCameraAccessStateAllows(state,@[@"com.example.scan"],now,YES));
 entry[@"role"]=@"lightweight";state[@"enabled"]=@NO;assert(!MFCameraAccessStateAllows(state,@[@"com.example.scan"],now,YES));
 state[@"enabled"]=@YES;state[@"entries"]=@[];assert(!MFCameraAccessStateAllows(state,@[@"com.example.scan"],now,YES));
 assert(![MFCameraAccessState ownerIsAlive:@{@"ownerPID":@0}]);
 puts("PASS camera scope: visible roles, exact bundle, bounded opening, revoked/locked/dead owner and unrelated app rejection");
}}
EOF
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$MF_ROOT" "$MF_TMP/test.m" "$MF_ROOT/Runtime/MFCameraAccessState.m" "$MF_ROOT/Runtime/MFInterprocessBridgeCore.m" -o "$MF_TMP/test"
"$MF_TMP/test"
