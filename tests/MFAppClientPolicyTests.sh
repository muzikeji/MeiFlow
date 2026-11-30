#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-app-client.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
cat > "$MF_TMP/test.m" <<'EOF'
#import "Runtime/MFAppClientPolicy.h"
#include <assert.h>
int main(void){@autoreleasepool{
 // 2026-11-30: Settings is a windowed App like any other; its small window gets the floating keyboard too.
 assert(MFShouldStartApplicationSceneClient(@"com.apple.Preferences",@"app",YES));
 for(NSString *app in @[@"com.apple.mobilesafari",@"com.apple.calculator",@"com.apple.camera",@"com.tencent.xin",@"com.tencent.mqq",@"com.tencent.live4iphone"])assert(MFShouldStartApplicationSceneClient(app,@"app",YES));
 assert(!MFShouldStartApplicationSceneClient(@"com.apple.springboard",@"app",YES));
 assert(!MFShouldStartApplicationSceneClient(@"com.tencent.xin.extension",@"appex",YES));
 assert(!MFShouldStartApplicationSceneClient(@"com.example.service",@"",YES));
 assert(!MFShouldStartApplicationSceneClient(@"com.example.app",@"app",NO));
 assert(!MFShouldStartApplicationSceneClient(@"",@"app",YES));
 // B27 (444/445): Apple UI services are .app bundles with UIKit (BluetoothUIService ran the
 // keyboard client, InputUI got the keyboard hooks; device 2026-10-20). They live under
 // /System/Library, carry SBAppTags "hidden", or have no CFBundleIcons; real Apple apps stay.
 NSDictionary *icons=@{@"CFBundleIcons":@{@"CFBundlePrimaryIcon":@{}}};
 NSDictionary *hidden=@{@"SBAppTags":@[@"hidden"],@"UIApplicationSceneManifest":@{}};
 NSDictionary *camera=@{@"CFBundleIcons":@{@"CFBundlePrimaryIcon":@{}},@"SBAppTags":@[@"still-camera"]};
 assert(!MFShouldStartApplicationSceneClientForBundle(@"com.apple.BluetoothUIService",@"app",YES,@"/System/Library/CoreServices/BluetoothUIService.app",@{}));
 assert(!MFShouldStartApplicationSceneClientForBundle(@"com.apple.BluetoothUIService",@"app",YES,@"/Applications/BluetoothUIService.app",@{}) && "no icons: a UI service even under /Applications");
 assert(!MFShouldStartApplicationSceneClientForBundle(@"com.apple.InputUI",@"app",YES,@"/Applications/InputUI.app",hidden) && "SBAppTags hidden: the keyboard UI service");
 assert(!MFShouldStartApplicationSceneClientForBundle(@"com.apple.AAUIViewService",@"app",YES,@"/Applications/AAUIViewService.app",hidden));
 assert(!MFShouldStartApplicationSceneClientForBundle(@"com.apple.AutomationModeUI",@"app",YES,@"/private/preboot/Cryptexes/OS/System/Library/PrivateFrameworks/AutomationMode.framework/AutomationModeUI.app",icons));
 assert(MFShouldStartApplicationSceneClientForBundle(@"com.apple.camera",@"app",YES,@"/Applications/Camera.app",camera));
 assert(MFShouldStartApplicationSceneClientForBundle(@"com.apple.mobilesafari",@"app",YES,@"/Applications/MobileSafari.app",icons));
 assert(MFShouldStartApplicationSceneClientForBundle(@"com.apple.MobileSMS",@"app",YES,@"/Applications/MobileSMS.app",icons));
 assert(MFShouldStartApplicationSceneClientForBundle(@"com.tencent.xin",@"app",YES,@"/private/var/containers/Bundle/Application/DCF89969/WeChat.app",icons));
 assert(MFShouldStartApplicationSceneClientForBundle(@"com.example.HiddenTool",@"app",YES,@"/private/var/containers/Bundle/Application/1/HiddenTool.app",hidden) && "the plist rules are Apple-only");
 assert(MFShouldStartApplicationSceneClientForBundle(@"com.apple.Preferences",@"app",YES,@"/Applications/Preferences.app",icons));
 assert(!MFShouldStartApplicationSceneClientForBundle(@"com.apple.camera",@"app",YES,nil,camera) && "an unknown bundle path admits no Apple bundle");
 assert(!MFShouldStartApplicationSceneClientForBundle(@"com.apple.camera",@"app",YES,@"/Applications/Camera.app",nil) && "an unreadable Info.plist admits no Apple bundle");
 puts("PASS UIKit App Scene client admission: Apps including Settings; excluding SpringBoard, extensions, services and Apple UI-service bundles (path, hidden tag, no icons)");
}}
EOF
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation -I "$MF_ROOT" "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
python3 - "$MF_ROOT" <<'PY'
from pathlib import Path
import sys
s=(Path(sys.argv[1])/'Tweak.xm').read_text();body=s[s.index('%ctor'):]
a=body.index('[MFAppSceneStatePublisher start]');b=body.index('%init(MFSettingsIconHooks)');assert b<a
assert 'MFShouldStartApplicationSceneClient' in body
assert body.index('[MFAppSceneStatePublisher start]') < body.index('[MFForegroundBarrageClient start]')
assert body.index('[bundleIdentifier isEqualToString:@"com.apple.Preferences"]') < body.index('MFShouldStartApplicationSceneClient')
# 2026-11-30: Settings installs its icon hooks and then starts the App client like every App.
settings=body[body.index('[bundleIdentifier isEqualToString:@"com.apple.Preferences"]'):body.index('if (MFShouldStartApplicationSceneClientForBundle(')]
assert '%init(MFSettingsIconHooks);' in settings and 'return;' not in settings
client=(Path(sys.argv[1])/'Barrage/MFForegroundBarrageClient.m').read_text()
assert '[MFAppSceneStatePublisher start];' not in client
for name in ['MFQQNotificationServiceProcessIdentityMatches','MFWeChatNotificationServiceProcessIdentityMatches']:assert body.index(name)<a
assert body.index('MFShouldStartForegroundClient')>a
print('PASS App entry wiring: Settings installs its icon hooks and then starts the shared App client, extension identities stay outside')
PY
