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
// 1.0.2-003 (20A380): FBScene carries isLegacy but not _isLegacy, and the
// scene settings have no host reference angle pair.
@interface MFFakeSettings16 : NSObject
@property (nonatomic) BOOL isForeground, isBackgrounded;
@end
@implementation MFFakeSettings16
- (CGRect)frame { return CGRectMake(0, 0, 393, 852); }
- (long long)interfaceOrientation { return 1; }
- (long long)interfaceOrientationMode { return 0; }
- (id)interfaceOrientationMapResolver { return self; }
- (id)displayConfiguration { return self; }
@end
@interface MFFakeHalfPairSettings : MFFakeSettings16 @end
@implementation MFFakeHalfPairSettings
- (unsigned long long)hostReferenceAngleMode { return 0; }
@end
@interface MFFakeScene16 : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, strong) MFFakeProcess *clientProcess;
@property (nonatomic, strong) id settings;
@property (nonatomic) BOOL legacy;
@end
@implementation MFFakeScene16
- (BOOL)isLegacy { return self.legacy; }
@end
@interface MFFakeSceneBothFlags : MFFakeScene16 @end
@implementation MFFakeSceneBothFlags
- (BOOL)_isLegacy { return NO; }
@end
static id registered;
@interface FBSceneManager : NSObject
+ (instancetype)sharedInstance;
- (id)sceneWithIdentifier:(NSString *)identifier;
@end
@implementation FBSceneManager
+ (instancetype)sharedInstance { static FBSceneManager *m; if (!m) m = [self new]; return m; }
- (id)sceneWithIdentifier:(NSString *)identifier { return [[registered identifier] isEqualToString:identifier] ? registered : nil; }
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
    // 1.0.2-003: the 20A380 generation (isLegacy, no host reference angle pair) passes both gates.
    MFFakeScene16 *scene16 = [MFFakeScene16 new]; scene16.identifier = @"sceneID:com.tencent.xin-Y"; scene16.legacy = YES;
    scene16.clientProcess = [MFFakeProcess new]; scene16.clientProcess.isRunning = YES;
    MFFakeSettings16 *settings16 = [MFFakeSettings16 new]; settings16.isForeground = NO; settings16.isBackgrounded = YES; scene16.settings = settings16;
    MFFakeHandle *handle16 = [MFFakeHandle new]; handle16.sceneIdentifier = scene16.identifier; handle16.sceneIfExists = (id)scene16;
    registered = scene16;
    assert([MFExistingSceneSessionProvider canResumeScene:scene16 handle:handle16 clientProcess:scene16.clientProcess] && "20A380: isLegacy and no host reference angle pair still resume directly");
    settings16.isForeground = YES; settings16.isBackgrounded = NO;
    assert([MFExistingSceneSessionProvider canReplacePresenterForScene:scene16 handle:handle16 clientProcess:scene16.clientProcess] && "20A380: presenter replacement accepts the same generation");
    scene16.settings = [MFFakeHalfPairSettings new]; ((MFFakeHalfPairSettings *)scene16.settings).isForeground = YES;
    assert(![MFExistingSceneSessionProvider canReplacePresenterForScene:scene16 handle:handle16 clientProcess:scene16.clientProcess] && "half a host reference angle pair is not a geometry contract");
    MFFakeSceneBothFlags *both = [MFFakeSceneBothFlags new]; both.identifier = @"sceneID:com.tencent.xin-Z"; both.legacy = YES;
    both.clientProcess = scene16.clientProcess; both.settings = settings16; settings16.isForeground = NO; settings16.isBackgrounded = YES;
    MFFakeHandle *handleBoth = [MFFakeHandle new]; handleBoth.sceneIdentifier = both.identifier; handleBoth.sceneIfExists = (id)both;
    registered = both;
    assert(![MFExistingSceneSessionProvider canResumeScene:both handle:handleBoth clientProcess:both.clientProcess] && "when _isLegacy exists it decides, even if isLegacy says otherwise");
    puts("PASS existing-scene gates: resume needs a backgrounded Scene, presenter replacement needs a foreground Scene, both need the exact identity; 20A380 generation (isLegacy, no host reference angle pair) accepted, half pair and a false _isLegacy refused");
}}
EOM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-function -framework Foundation -framework CoreGraphics -I "$MF_TMP" "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
