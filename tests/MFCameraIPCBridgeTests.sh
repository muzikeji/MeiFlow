#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-camera-ipc.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
cat > "$MF_TMP/test.m" <<'EOF'
#import <Foundation/Foundation.h>
#include <assert.h>
static BOOL unavailable;
static CFMessagePortRef TestPort(CFAllocatorRef a,CFStringRef n);
static SInt32 TestSend(CFMessagePortRef p,SInt32 m,CFDataRef d,CFTimeInterval s,CFTimeInterval t,CFStringRef mode,CFDataRef *reply);
#define CFMessagePortCreateRemote TestPort
#define CFMessagePortSendRequest TestSend
#import "Runtime/MFInterprocessBridgeCore.m"
#undef CFMessagePortCreateRemote
#undef CFMessagePortSendRequest
#import "Runtime/MFCameraAccessState.m"
static CFMessagePortRef TestPort(CFAllocatorRef a,CFStringRef n){(void)a;(void)n;return unavailable?NULL:(CFMessagePortRef)CFBridgingRetain([NSObject new]);}
static SInt32 TestSend(CFMessagePortRef p,SInt32 m,CFDataRef d,CFTimeInterval s,CFTimeInterval t,CFStringRef mode,CFDataRef *reply){(void)p;(void)s;(void)t;(void)mode;assert(m==7);*reply=MFBridgeServerCallback(NULL,m,d,NULL);return kCFMessagePortSuccess;}
int main(void){@autoreleasepool{
 MFBridgePort().clientProfileApplied=YES;
 __block NSDictionary *state=@{@"version":@1,@"ownerPID":@42,@"enabled":@YES,@"entries":@[@{@"bundle":@"camera",@"role":@"lightweight"}]};
 [MFInterprocessBridgeCore setCameraAccessStateProvider:^NSDictionary*{return state;}];
 NSDictionary *received=[MFCameraAccessState readState];assert(received&&[MFCameraAccessState ownerIsAlive:received]);
 assert(MFCameraAccessStateAllows(received,@[@"camera"],NSDate.date,[MFCameraAccessState ownerIsAlive:received]));
 state=@{@"version":@1,@"ownerPID":@42,@"enabled":@NO,@"entries":@[]};received=[MFCameraAccessState readState];assert(!MFCameraAccessStateAllows(received,@[@"camera"],NSDate.date,[MFCameraAccessState ownerIsAlive:received]));
 unavailable=YES;assert([MFCameraAccessState readState]==nil&&"no stale cached/file grant after server disappears");
 assert(![MFCameraAccessState ownerIsAlive:state]&&"file state alone cannot prove a live publisher");
 assert(!MFBridgeForeground().latestForegroundState&&!MFBridgeKeyboard().latestKeyboardState&&!MFBridgeForeground().contentLayouts);
 [MFCameraAccessState publishEntries:@[@{@"bundle":@"camera",@"role":@"lightweight"}] enabled:YES];
 assert([MFCameraAccessState scopeMayGrant]&&"a scope that grants sets a nonzero hint");
 [MFCameraAccessState publishEntries:@[] enabled:YES];
 assert(![MFCameraAccessState scopeMayGrant]&&"an empty scope clears the hint");
 [MFCameraAccessState publishEntries:@[@{@"bundle":@"camera",@"role":@"mini"}] enabled:NO];
 assert(![MFCameraAccessState scopeMayGrant]&&"a disabled scope grants nobody");
 [MFCameraAccessState publishEntries:@[@{@"bundle":@"camera",@"role":@"mini"}] enabled:YES];
 assert([MFCameraAccessState scopeMayGrant]);
 [MFCameraAccessState publishEntries:@[] enabled:NO];
 puts("PASS camera IPC: live provider, revoke, server disappearance, no filesystem fallback or unrelated state mutation, scope hint follows publication");
}}
EOF
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$MF_ROOT" "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
