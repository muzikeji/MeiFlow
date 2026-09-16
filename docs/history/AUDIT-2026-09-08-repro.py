#!/usr/bin/env python3
"""Audit reproductions. Exit 0 means the documented defects were reproduced.

Uses the current production transition driver and extracts the fullscreen reflow
branch. Reset invokes only MFResetPersistentData against temporary files and a
unique test preference domain; it never invokes the reset request, sbreload,
client-exit path, or /var/mobile reset. UIKit/display scheduling is controlled.
This script is evidence for the 2026-09-08 audit, not a product passing test.
"""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
REFLOW = r'''#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <QuartzCore/QuartzCore.h>
#import "MFSmallWindowVisualTransition.h"
#include <assert.h>
static double MFShellAnimationDuration(double d){return d;}
@interface MFSmallWindowVisualTransition (AuditClock)
- (void)advanceAtTimestamp:(CFTimeInterval)t;
@end
@interface AuditReflow : NSObject
@property BOOL liveFullscreenPresentation;
@property CGRect fullscreenDisplayBounds;
@property MFSmallWindowVisualTransition *visualTransition;
- (MFSmallWindowTransitionPose)interruptVisualTransition;
- (MFSmallWindowTransitionPose)fullscreenTargetPose;
- (void)ensureVisualTransition;
- (void)reflow:(CGRect)displayBounds;
@end
@implementation AuditReflow
- (MFSmallWindowTransitionPose)interruptVisualTransition { return [self.visualTransition stopPreservingCurrentPose]; }
- (MFSmallWindowTransitionPose)fullscreenTargetPose { return (MFSmallWindowTransitionPose){100,100,1,0,0,1}; }
- (void)ensureVisualTransition {}
- (void)reflow:(CGRect)displayBounds {
/* PRODUCTION_REFLOW_BRANCH */
}
@end
int main(void){@autoreleasepool{
 for(int scenario=0;scenario<3;scenario++){
  AuditReflow *h=[AuditReflow new];h.liveFullscreenPresentation=YES;
  h.fullscreenDisplayBounds=CGRectMake(0,0,393,852);
  h.visualTransition=[[MFSmallWindowVisualTransition alloc] initWithApply:^(__unused MFSmallWindowTransitionPose p){}];
  MFSmallWindowTransitionPose a={50,100,.5,0,12,1},b={100,100,1,0,0,1};
  __block NSUInteger workspaceDispatchCount=0;
  [h.visualTransition beginFromPose:a toPose:b];
  [h.visualTransition settleToProgress:1 duration:.25 completion:^{workspaceDispatchCount++;}];
  if(scenario==1)[h reflow:h.fullscreenDisplayBounds];
  if(scenario==2)[h reflow:CGRectMake(0,0,852,393)];
  [h.visualTransition advanceAtTimestamp:CACurrentMediaTime()+2];
  printf("reflow=%d workspaceContinuation=%lu animationActive=%d\n",scenario,(unsigned long)workspaceDispatchCount,h.visualTransition.active);
  assert(workspaceDispatchCount==(scenario==2?0:1));
 }
 puts("REPRODUCED: exact production display-change branch drops the Workspace continuation; controls preserve it.");
}}
'''
RESET = r'''#import "Runtime/MFFactoryReset.m"
#import <objc/runtime.h>
#include <assert.h>
static NSString *blockedPath;
static BOOL (*originalRemove)(id,SEL,NSString *,NSError **);
static BOOL deniedRemove(id self,SEL sel,NSString *path,NSError **error){
 if([path isEqualToString:blockedPath]){if(error)*error=[NSError errorWithDomain:NSCocoaErrorDomain code:NSFileWriteNoPermissionError userInfo:nil];return NO;}
 return originalRemove(self,sel,path,error);
}
int main(void){@autoreleasepool{
 NSString *root=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
 blockedPath=[root stringByAppendingPathComponent:@"Library/Caches/com.xcode.meiflow"];
 [NSFileManager.defaultManager createDirectoryAtPath:blockedPath withIntermediateDirectories:YES attributes:nil error:nil];
 NSString *domain=[@"com.xcode.meiflow.audit-reset." stringByAppendingString:NSUUID.UUID.UUIDString];
 CFPreferencesSetAppValue(MFResetPendingKey,kCFBooleanTrue,(__bridge CFStringRef)domain);CFPreferencesAppSynchronize((__bridge CFStringRef)domain);
 Method m=class_getInstanceMethod(NSFileManager.class,@selector(removeItemAtPath:error:));
 originalRemove=(void *)method_setImplementation(m,(IMP)deniedRemove);
 NSDictionary *result=MFResetPersistentData(root,(__bridge CFStringRef)domain);
 method_setImplementation(m,(IMP)originalRemove);
 BOOL pending=CFPreferencesGetAppBooleanValue(MFResetPendingKey,(__bridge CFStringRef)domain,NULL);
 printf("completed=%d failures=%lu pending=%d residualOwnedCache=%d\n",[result[@"completed"] boolValue],(unsigned long)[result[@"failures"] count],pending,[NSFileManager.defaultManager fileExistsAtPath:blockedPath]);
 assert(![result[@"completed"] boolValue] && !pending && [NSFileManager.defaultManager fileExistsAtPath:blockedPath]);
 [NSFileManager.defaultManager removeItemAtPath:root error:nil];
 puts("REPRODUCED: actual persistent reset drops the pending receipt even when owned cache deletion fails. Only temporary files and an isolated preference domain were used.");
}}
'''

def run(args):
    subprocess.run(args, cwd=ROOT, check=True)

with tempfile.TemporaryDirectory(prefix="meiflow-audit-repro-") as temporary:
    out = Path(temporary)
    source = (ROOT / "SmallWindow/Presentation/MFSmallWindowShellPresenter.m").read_text()
    start = source.index("    if (self.liveFullscreenPresentation) {", source.index("- (void)updateForSceneSize:"))
    end = source.index("\n    NSInteger orientationValue", start)
    (out / "reflow.m").write_text(REFLOW.replace("/* PRODUCTION_REFLOW_BRANCH */", source[start:end]))
    (out / "reset.m").write_text(RESET)
    common = ["cc", "-fobjc-arc", "-fblocks", "-Wall", "-Wextra", "-Werror", "-framework", "Foundation", "-I", str(ROOT)]
    run(common + ["-framework", "CoreGraphics", "-framework", "QuartzCore",
        "-I", "tests/fixtures/ExistingSceneUIKit", "-I", "SmallWindow/Geometry", "-I", "SmallWindow/Presentation",
        str(out / "reflow.m"), "tests/MFVisualTransitionScheduler.m",
        "SmallWindow/Geometry/MFSmallWindowTransitionGeometry.c", "-o", str(out / "reflow")])
    run([str(out / "reflow")])
    run(common + [str(out / "reset.m"), "-o", str(out / "reset")])
    run([str(out / "reset")])
