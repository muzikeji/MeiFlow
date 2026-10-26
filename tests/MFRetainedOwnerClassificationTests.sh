#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-retained-owner.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r=Path(sys.argv[1]);s=(r/'SmallWindow/Service/MFSmallWindowBundleSession+OpenPipeline.inc').read_text();e=(r/'SmallWindow/System/MFSmallWindowSystemAdaptation.h').read_text();ea=e.index('typedef NS_ENUM(NSUInteger, MFSmallWindowOwnerResolutionDisposition)');eb=e.index('};',ea)+2
if 'BOOL exactRetainedBackgroundTask = retainedIdentityMatches' in s:
 a=s.index('    BOOL exactRetainedBackgroundTask = retainedIdentityMatches');b=s.index('    BOOL exactExistingBackgroundTask',a);body=s[a:b]
else:
 a=s.index('    BOOL targetFullscreenOwner =');b=s.index('    BOOL exactExistingBackgroundTask',a);body='    BOOL exactRetainedBackgroundTask = retainedIdentityMatches;\n'+s[a:b]
code='#import <Foundation/Foundation.h>\n#include "MFSmallWindowOpenRoutePolicy.h"\n#include <assert.h>\n'+e[ea:eb]+'''\nstatic void check(BOOL retainedIdentityMatches, BOOL targetSceneSafelyNotForeground, MFSmallWindowOwnerResolutionDisposition ownerDisposition) {
'''+body+'''
 BOOL full=ownerDisposition==MFSmallWindowOwnerResolutionDispositionWorkspaceFull;
 assert(targetFullscreenOwner==full && "cached task identity must not overturn the actual fullscreen owner");
 BOOL background=retainedIdentityMatches&&targetSceneSafelyNotForeground&&ownerDisposition==MFSmallWindowOwnerResolutionDispositionExistingNotForeground;
 assert(exactRetainedBackgroundTask==background && "cached identity alone does not prove background lifecycle");
 MFSmallWindowOpenRoute route=MFSmallWindowResolveOpenRoute((MFSmallWindowOpenRouteInputs){.requestValid=true,.ownerResolutionAuthoritative=true,.targetIsCurrentWorkspaceOwner=targetFullscreenOwner,.exactSceneIdentityAvailable=true,.exactOwnerHandoffCapabilityAvailable=targetFullscreenOwner,.interactiveUnderlayRequired=!targetFullscreenOwner,.directExistingSceneContractAvailable=exactRetainedBackgroundTask});
 if(full)assert(route==MFSmallWindowOpenRouteExactOwnerHandoff);
 if(background)assert(route==MFSmallWindowOpenRouteDirectExistingScene);
}
int main(void){@autoreleasepool{
 for(int cached=0;cached<2;cached++){
  check(cached,NO,MFSmallWindowOwnerResolutionDispositionWorkspaceFull);
  check(cached,YES,MFSmallWindowOwnerResolutionDispositionExistingNotForeground);
  check(cached,NO,MFSmallWindowOwnerResolutionDispositionExistingNotForeground);
  check(cached,NO,MFSmallWindowOwnerResolutionDispositionSceneAbsent);
 }
 puts("MFRetainedOwnerClassificationTests passed: production classification and route, fullscreen truth independent of cache, background requires authoritative readback");
}}
''';Path(sys.argv[2]).write_text(code)
PY
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation -I "$MF_ROOT/SmallWindow/Core" \
 "$MF_TMP/test.m" "$MF_ROOT/SmallWindow/Core/MFSmallWindowOpenRoutePolicy.c" -o "$MF_TMP/test"
"$MF_TMP/test"
