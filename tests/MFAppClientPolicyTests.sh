#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-app-client.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
cat > "$MF_TMP/test.m" <<'EOF'
#import "Runtime/MFAppClientPolicy.h"
#include <assert.h>
int main(void){@autoreleasepool{
 assert(!MFShouldStartApplicationSceneClient(@"com.apple.Preferences",@"app",YES));
 for(NSString *app in @[@"com.apple.mobilesafari",@"com.apple.calculator",@"com.apple.camera",@"com.tencent.xin",@"com.tencent.mqq",@"com.tencent.live4iphone"])assert(MFShouldStartApplicationSceneClient(app,@"app",YES));
 assert(!MFShouldStartApplicationSceneClient(@"com.apple.springboard",@"app",YES));
 assert(!MFShouldStartApplicationSceneClient(@"com.tencent.xin.extension",@"appex",YES));
 assert(!MFShouldStartApplicationSceneClient(@"com.example.service",@"",YES));
 assert(!MFShouldStartApplicationSceneClient(@"com.example.app",@"app",NO));
 assert(!MFShouldStartApplicationSceneClient(@"",@"app",YES));
 puts("PASS UIKit App Scene client admission excluding Preferences/settings hook process, extensions and services");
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
client=(Path(sys.argv[1])/'Barrage/MFForegroundBarrageClient.m').read_text()
assert '[MFAppSceneStatePublisher start];' not in client
for name in ['MFQQNotificationServiceProcessIdentityMatches','MFWeChatNotificationServiceProcessIdentityMatches']:assert body.index(name)<a
assert body.index('MFShouldStartForegroundClient')>a
print('PASS App entry wiring: shared Scene branch precedes Settings return, extension identities stay outside')
PY
