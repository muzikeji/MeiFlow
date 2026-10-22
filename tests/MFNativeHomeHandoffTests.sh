#!/bin/sh
set -eu
MF_HOME_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_HOME_TMP=$(mktemp -d /private/tmp/mf-native-home.XXXXXX)
trap 'rm -rf "$MF_HOME_TMP"' EXIT HUP INT TERM
python3 - "$MF_HOME_ROOT" "$MF_HOME_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'SmallWindow/System/MFSmallWindowSystemAdaptation.m').read_text();a=s.index('static BOOL MFNativeHomeMethodMatches(');b=s.index('BOOL MFReturnToHomeScreenWithCompletion(',a)
fixture='''#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <assert.h>
static BOOL controllerAvailable=YES;
static NSUInteger calls;static long long lastAnimationFlag;
BOOL MFReturnToHomeScreenForLiveHandoffAnimated(BOOL animated, NSDictionary<NSString *, id> **details);
static id MFMainSpringBoardWindowScene(void){static id value;if(!value)value=[NSObject new];return value;}
@interface SBSwitcherTransitionRequest:NSObject
@property long long animationDisabled;
+ (instancetype)requestForActivatingHomeScreen;
@end
@implementation SBSwitcherTransitionRequest
+ (instancetype)requestForActivatingHomeScreen{return [self new];}
@end
@interface TestSwitcher:NSObject
- (id)contentViewController;
@end
@implementation TestSwitcher
- (id)contentViewController{return self;}
@end
@interface SBMainSwitcherControllerCoordinator:NSObject
+ (instancetype)sharedInstanceIfExists;
- (id)switcherControllerForWindowScene:(id)scene;
- (void)switcherContentController:(id)content performTransitionWithRequest:(id)request gestureInitiated:(_Bool)gesture;
@end
@implementation SBMainSwitcherControllerCoordinator
+ (instancetype)sharedInstanceIfExists{static id value;if(!value)value=[self new];return value;}
- (id)switcherControllerForWindowScene:(id)scene{assert(scene==MFMainSpringBoardWindowScene());return controllerAvailable?[TestSwitcher new]:nil;}
- (void)switcherContentController:(id)content performTransitionWithRequest:(id)request gestureInitiated:(_Bool)gesture {
 assert([content isKindOfClass:TestSwitcher.class]);assert([request isKindOfClass:SBSwitcherTransitionRequest.class]);
 lastAnimationFlag=[request animationDisabled];assert(!gesture);calls++;
}
@end
'''
main='''int main(void){@autoreleasepool{
 NSDictionary *details=nil;assert(MFReturnToHomeScreenForLiveHandoff(&details));assert(calls==1 && [details[@"requestIssued"] boolValue]);
 assert(lastAnimationFlag==1 && [details[@"nativeAnimationDisabled"] boolValue]);
 // A landscape App's own Home rides the animated switcher transition (BSSettingFlagIsNo).
 assert(MFReturnToHomeScreenForLiveHandoffAnimated(YES,&details));assert(calls==2 && lastAnimationFlag==2 && ![details[@"nativeAnimationDisabled"] boolValue]);
 controllerAvailable=NO;assert(!MFReturnToHomeScreenForLiveHandoff(&details));assert(calls==2 && ![details[@"requestIssued"] boolValue]);
 assert(![details[@"completionIsOwnerEvidence"] boolValue]);
 puts("MFNativeHomeHandoffTests passed: native Home request, resolved display controller, no gesture timer, method return not owner commit");
}}
'''
out.write_text(fixture+s[a:b]+main)
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation "$MF_HOME_TMP/test.m" -o "$MF_HOME_TMP/test"
"$MF_HOME_TMP/test"
