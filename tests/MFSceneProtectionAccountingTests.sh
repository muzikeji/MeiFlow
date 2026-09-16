#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-protection-accounting.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r=Path(sys.argv[1]);s=(r/'SmallWindow/Scene/MFSceneTaskLifecycleBridge.m').read_text()
def method(selector):
 if selector not in s:return ''
 a=s.index(selector);b=s.index('\n- (',a+3);return s[a:b]
head=(r/'tests/MFSceneProtectionAccountingTests.m.in').read_text()
head=head.replace('@interface MFSceneTaskLifecycleBridge:NSObject','@interface MFSceneTaskLifecycleBridge:NSObject')
methods='\n'.join(method(n) for n in ['- (void)rebuildProtectionIndex {','- (void)beginProtectingSession:','- (void)stopProtectingSession:','- (NSString *)beginProtectingSceneObject:','- (BOOL)stopProtectingSceneLeaseToken:'])
main='''
@end
#include <assert.h>
int main(void){@autoreleasepool{
 MFSceneTaskLifecycleBridge*b=[MFSceneTaskLifecycleBridge new];MFTaskBridgeInstance=b;b.stableLifecycleHooksInstalled=YES;b.protectedObjects=[NSHashTable hashTableWithOptions:NSPointerFunctionsStrongMemory];b.protectedSessions=[NSHashTable hashTableWithOptions:NSPointerFunctionsStrongMemory];b.protectedSceneIdentifiers=[NSMutableSet new];b.sceneProtectionLeases=[NSMutableDictionary new];
 Scene *scene=[Scene new];scene.identifier=@"scene:A";Scene*other=[Scene new];other.identifier=@"scene:B";
 Session*a=[Session new];a.sceneObject=scene;a.sceneIdentifierValue=scene.identifier;
 Session*bSession=[Session new];bSession.sceneObject=scene;bSession.sceneIdentifierValue=scene.identifier;
 NSString *otherToken=[b beginProtectingSceneObject:other sceneIdentifier:other.identifier reason:@"other"];
 NSString *token=[b beginProtectingSceneObject:scene sceneIdentifier:scene.identifier reason:@"source"];
 [b beginProtectingSession:a];[b beginProtectingSession:bSession];[b stopProtectingSession:a];
 assert(MFTaskBridgeProtectsObject(scene)&&"removing one session must preserve other owners of this Scene");
 [b stopProtectingSession:bSession];assert(MFTaskBridgeProtectsObject(scene)&&b.sceneProtectionLeases[token]!=nil&&"the execution token remains effective after session registration is removed");
 assert([b stopProtectingSceneLeaseToken:token reason:@"end"]);assert(!MFTaskBridgeProtectsObject(scene));assert(MFTaskBridgeProtectsObject(other));
 [b beginProtectingSession:a];token=[b beginProtectingSceneObject:scene sceneIdentifier:scene.identifier reason:@"second"];
 assert([b stopProtectingSceneLeaseToken:token reason:@"end-token-first"]);assert(MFTaskBridgeProtectsObject(scene));
 // Closed Session may already have cleared its native identity before unregister.
 a.sceneObject=nil;a.sceneIdentifierValue=@"";[b stopProtectingSession:a];assert(!MFTaskBridgeProtectsObject(scene));
 assert(MFTaskBridgeProtectsObject(other));assert([b stopProtectingSceneLeaseToken:otherToken reason:@"end-other"]);assert(!MFTaskBridgeProtectsObject(other));
 assert(b.protectedObjects.count==0&&b.protectedSceneIdentifiers.count==0);
 puts("MFSceneProtectionAccountingTests passed: actual registry methods, overlapping sessions and leases, both release orders, cleared session identity and foreign Scene isolation");
}}
''';Path(sys.argv[2]).write_text(head+'\n@implementation MFSceneTaskLifecycleBridge\n'+methods+main)
PY
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
