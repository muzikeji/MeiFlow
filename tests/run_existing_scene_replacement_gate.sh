#!/bin/sh
# MFExistingSceneSessionProvider gates (B26, 443). Resuming an existing Scene
# requires it to be backgrounded (the window re-foregrounds it). A presenter
# replacement in a landed window (442) keeps the Scene foreground, so it needs
# its own gate that accepts a foreground Scene with the same exact identity;
# 442 reused the resume gate and every fullscreen -> Mini landing closed itself
# with "Exact background Scene contract is unavailable" (device, 2026-10-19).
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-existing-gate.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT/SmallWindow/Scene/MFExistingSceneSessionProvider.m" "$MF_TMP/slice.m" "$MF_TMP/gates.m" <<'PY'
import re,sys
src=open(sys.argv[1],encoding='utf-8').read()
a=src.index('static NSError *MFExistingSceneError(')
b=src.index('static BOOL MFExistingSceneTargetIsWorkspaceOwner(')
open(sys.argv[2],'w').write(src[a:b])
gates=[]
for name in ('canResumeScene:','canReplacePresenterForScene:'):
    m=re.search(r'^\+ \(BOOL\)'+re.escape(name)+r'.*?\n\}\n',src,re.S|re.M)
    if m: gates.append(m.group(0))
open(sys.argv[3],'w').write('\n'.join(gates))
PY
cat > "$MF_TMP/test.m" <<'EOM'
#import <Foundation/Foundation.h>
#import <objc/message.h>
#include <assert.h>
#include <math.h>
#include <string.h>
#define NSStringFromCGRect(r) NSStringFromRect(r)
static BOOL MFSmallWindowInterfaceOrientationIsValid(long long o) { return o >= 1 && o <= 4; }
#include "slice.m"
@interface FBUpdateSceneTransaction : NSObject @end
@implementation FBUpdateSceneTransaction @end
@interface MFFakeSettings : NSObject
@property (nonatomic) BOOL isForeground, isBackgrounded;
@end
@implementation MFFakeSettings
- (CGRect)frame { return CGRectMake(0, 0, 393, 852); }
- (long long)interfaceOrientation { return 1; }
- (long long)interfaceOrientationMode { return 0; }
- (unsigned long long)hostReferenceAngleMode { return 0; }
- (double)angleFromHostReferenceUprightDirection { return 0; }
- (id)interfaceOrientationMapResolver { return self; }
- (id)displayConfiguration { return self; }
@end
@interface MFFakeProcess : NSObject
@property (nonatomic) BOOL isRunning;
@end
@implementation MFFakeProcess @end
@interface MFFakeScene : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, strong) MFFakeProcess *clientProcess;
@property (nonatomic, strong) MFFakeSettings *settings;
@property (nonatomic) BOOL legacy;
@end
@implementation MFFakeScene
- (BOOL)_isLegacy { return self.legacy; }
@end
@interface MFFakeHandle : NSObject
@property (nonatomic, copy) NSString *sceneIdentifier;
@property (nonatomic, strong) MFFakeScene *sceneIfExists;
@end
@implementation MFFakeHandle @end
static MFFakeScene *registered;
@interface FBSceneManager : NSObject
+ (instancetype)sharedInstance;
- (id)sceneWithIdentifier:(NSString *)identifier;
@end
@implementation FBSceneManager
+ (instancetype)sharedInstance { static FBSceneManager *m; if (!m) m = [self new]; return m; }
- (id)sceneWithIdentifier:(NSString *)identifier { return [registered.identifier isEqualToString:identifier] ? registered : nil; }
@end
@interface MFExistingSceneSessionProvider : NSObject
+ (BOOL)canResumeScene:(id)scene handle:(id)handle clientProcess:(id)process;
+ (BOOL)canReplacePresenterForScene:(id)scene handle:(id)handle clientProcess:(id)process;
@end
@implementation MFExistingSceneSessionProvider
#include "gates.m"
@end
int main(void) { @autoreleasepool {
    MFFakeScene *scene = [MFFakeScene new]; scene.identifier = @"sceneID:com.tencent.xin-X"; scene.legacy = YES;
    scene.clientProcess = [MFFakeProcess new]; scene.clientProcess.isRunning = YES;
    scene.settings = [MFFakeSettings new];
    MFFakeHandle *handle = [MFFakeHandle new]; handle.sceneIdentifier = scene.identifier; handle.sceneIfExists = scene;
    registered = scene;
    // A backgrounded Scene: the resume gate accepts, the replacement gate rejects.
    scene.settings.isForeground = NO; scene.settings.isBackgrounded = YES;
    assert([MFExistingSceneSessionProvider canResumeScene:scene handle:handle clientProcess:scene.clientProcess]);
    assert(![MFExistingSceneSessionProvider canReplacePresenterForScene:scene handle:handle clientProcess:scene.clientProcess] && "a backgrounded Scene is not a presenter replacement");
    // A foreground Scene (landed window, 442 keeps it foreground): only the replacement gate accepts.
    scene.settings.isForeground = YES; scene.settings.isBackgrounded = NO;
    assert(![MFExistingSceneSessionProvider canResumeScene:scene handle:handle clientProcess:scene.clientProcess] && "resume still requires a backgrounded Scene");
    assert([MFExistingSceneSessionProvider canReplacePresenterForScene:scene handle:handle clientProcess:scene.clientProcess] && "a foreground Scene with exact identity can have its presenter replaced");
    // Identity still gates both: a handle that resolves another Scene is rejected.
    handle.sceneIfExists = [MFFakeScene new];
    assert(![MFExistingSceneSessionProvider canReplacePresenterForScene:scene handle:handle clientProcess:scene.clientProcess]);
    assert(![MFExistingSceneSessionProvider canResumeScene:scene handle:handle clientProcess:scene.clientProcess]);
    puts("PASS existing-scene gates: resume needs a backgrounded Scene, presenter replacement needs a foreground Scene, both need the exact identity");
}}
EOM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-function -framework Foundation -framework CoreGraphics -I "$MF_TMP" "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
