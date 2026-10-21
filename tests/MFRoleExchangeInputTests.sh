#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-role-input.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);router=(r/'SmallWindow/Service/MFSmallWindowService+Router.inc').read_text()
if router.count('setNextMiniEntryRestoresExistingCenter') != 4:
 raise SystemExit('every existing-Mini rollback must arm the one-shot restore disposition')
a=router.index('- (BOOL)exchangeInteractiveRecord:');b=router.index('\n- (',a+3)
exchange=router[a:b]
shell=(r/'SmallWindow/Presentation/MFSmallWindowShellPresenter.m').read_text();batch=''
for selector in ['- (void)beginRoleInputTransition','- (void)endRoleInputTransition']:
 if selector in shell:
  a=shell.index(selector);b=shell.index('\n- (',a+3);batch+=shell[a:b]+'\n'
head=r'''#import <Foundation/Foundation.h>
#import "MFSmallWindowRouterStateStub.h"
#ifndef MFVerboseLog
#define MFVerboseLog(...) NSLog(__VA_ARGS__)
#endif
#import "MFSmallWindowSessionRegistry.h"
#import "MFSmallWindowState.h"
#import "MFSmallWindowSurfaceLease.h"
#include <assert.h>
@class MFSmallWindowShellPresenter;
static MFSmallWindowShellPresenter *miniOwner,*lightOwner;
@interface MFSmallWindowShellPresenter:NSObject
@property MFSmallWindowState mode;
@property NSUInteger roleInputPublicationDepth;
@property(copy) NSString *geometryBundleIdentifier;
@property BOOL restoreExistingMiniPending,restoreExistingMiniConsumed;
- (void)updateInteractionRegions;
- (void)beginRoleInputTransition;
- (void)endRoleInputTransition;
@end
@implementation MFSmallWindowShellPresenter
- (void)updateInteractionRegions {
 if(self.roleInputPublicationDepth)return;
 if(self.mode==MFSmallWindowStateMini)miniOwner=self;else if(miniOwner==self)miniOwner=nil;
 if(self.mode==MFSmallWindowStateLightweight)lightOwner=self;else if(lightOwner==self)lightOwner=nil;
}
- (void)relinquishMiniSystemInputOwnership{if(miniOwner==self)miniOwner=nil;}
- (void)relinquishLightweightSystemInputOwnership{if(lightOwner==self)lightOwner=nil;}
- (void)emitInteractionEvent:(NSString*)event details:(NSDictionary*)details{(void)event;(void)details;}
- (BOOL)isMiniAnchoredLeft{return YES;}
- (void)setNextMiniAnchorOnLeft:(BOOL)left{(void)left;}
- (void)setNextMiniEntryRestoresExistingCenter{self.restoreExistingMiniPending=YES;}
- (void)clearPendingMiniAnchorOverride{self.restoreExistingMiniPending=NO;}
- (BOOL)bringPresentationToFrontWithError:(NSError**)error{(void)error;return YES;}
/* BATCH */
@end
@interface MFSmallWindowCoordinator:NSObject
@property MFSmallWindowState state;
@property(strong) MFSmallWindowShellPresenter *presenter;
@property BOOL rejectNextRestore;
@end
@implementation MFSmallWindowCoordinator
- (BOOL)minimizeWithError:(NSError**)error {
 (void)error;if(self.presenter.restoreExistingMiniPending){self.presenter.restoreExistingMiniPending=NO;self.presenter.restoreExistingMiniConsumed=YES;}self.presenter.mode=MFSmallWindowStateMini;[self.presenter updateInteractionRegions];self.state=MFSmallWindowStateMini;return YES;
}
- (BOOL)restoreLightweightWithError:(NSError**)error {
 if(self.rejectNextRestore){self.rejectNextRestore=NO;if(error)*error=[NSError errorWithDomain:@"test" code:1 userInfo:nil];return NO;}
 // Production restore interrupts its visible pose while still Mini. That
 // pose update republishes the old owner unless the real Router batches it.
 [self.presenter updateInteractionRegions];self.presenter.mode=MFSmallWindowStateLightweight;
 [self.presenter updateInteractionRegions];self.state=MFSmallWindowStateLightweight;return YES;
}
@end
@interface MFSmallWindowSessionContext:NSObject
@property(strong) MFSmallWindowCoordinator *coordinator;
@property(strong) MFSmallWindowShellPresenter *presenter;
@property MFSmallWindowSurfaceLease surfaceLease;
@end
@implementation MFSmallWindowSessionContext @end
@interface MFSmallWindowService:NSObject
@property(strong) NSMutableDictionary *workersByBundle;
@property(strong) MFSmallWindowSessionRegistry *sessionRegistry;
@property(strong) MFSmallWindowSessionContext *context;
@property NSUInteger closeCount;
@property BOOL rejectTargetContractOnce;
@end
MF_ROUTER_STATE_STUB(MFSmallWindowService)
@implementation MFSmallWindowService
- (void)recordReportEvent:(NSString*)event details:(NSDictionary*)details terminal:(BOOL)terminal{(void)event;(void)details;(void)terminal;}
- (void)requestCloseWorker:(MFSmallWindowService*)worker reason:(NSString*)reason{(void)worker;(void)reason;self.closeCount++;}
- (BOOL)validateFloatingContractForWorker:(MFSmallWindowService*)worker expectedPresentation:(MFSmallWindowSessionPresentation)role requireSettled:(BOOL)settled diagnostics:(NSDictionary**)details error:(NSError**)error {
 (void)settled;if(details)*details=@{};
 BOOL ready=role==MFSmallWindowSessionPresentationMini ? miniOwner==worker.context.presenter : lightOwner==worker.context.presenter;
 if(self.rejectTargetContractOnce && role==MFSmallWindowSessionPresentationMini && [worker.context.presenter.geometryBundleIdentifier isEqual:@"A"]){self.rejectTargetContractOnce=NO;ready=NO;}
 if(!ready&&error)*error=[NSError errorWithDomain:@"test.input" code:120 userInfo:nil];return ready;
}
/* EXCHANGE */
@end
static MFSmallWindowService *fixture(void){
 miniOwner=nil;lightOwner=nil;MFSmallWindowService *root=[MFSmallWindowService new];root.workersByBundle=[NSMutableDictionary new];root.sessionRegistry=[[MFSmallWindowSessionRegistry alloc]initWithMaximumFloatingSessionCount:3];
 for(NSString *name in @[@"A",@"B"]){
  BOOL light=[name isEqual:@"A"];MFSmallWindowService *w=[MFSmallWindowService new];w.context=[MFSmallWindowSessionContext new];w.context.presenter=[MFSmallWindowShellPresenter new];w.context.presenter.geometryBundleIdentifier=name;w.context.coordinator=[MFSmallWindowCoordinator new];w.context.coordinator.presenter=w.context.presenter;w.context.coordinator.state=w.context.presenter.mode=light?MFSmallWindowStateLightweight:MFSmallWindowStateMini;
  MFSmallWindowSurfaceLease lease={0};lease.owner=MFSmallWindowSurfaceOwnerMeiFlowFloating;lease.transferPhase=MFSmallWindowSurfaceTransferPhaseIdle;w.context.surfaceLease=lease;
  MFSmallWindowSessionRecord *record=[root.sessionRegistry admitBundleIdentifier:name atDate:NSDate.date error:nil];record.sessionContext=w.context;record.transitionInFlight=NO;assert([root.sessionRegistry updateRecord:record presentation:light?MFSmallWindowSessionPresentationLightweight:MFSmallWindowSessionPresentationMini error:nil]);root.workersByBundle[name]=w;[w.context.presenter updateInteractionRegions];
 }return root;
}
int main(void){@autoreleasepool{
 MFSmallWindowService *r=fixture();
 for(NSUInteger i=0;i<8;i++){
  assert([r exchangeInteractiveRecord:r.sessionRegistry.interactiveRecord withMountedRecord:r.sessionRegistry.miniRecord preserveInteractivePendingAnchor:NO error:nil] && "final Mini owner must survive the old Mini's intermediate visual update");
  assert(miniOwner==[r.workersByBundle[r.sessionRegistry.miniRecord.bundleIdentifier] context].presenter);
  assert(lightOwner==[r.workersByBundle[r.sessionRegistry.interactiveRecord.bundleIdentifier] context].presenter);assert(r.closeCount==0);
 }
 r=fixture();r.rejectTargetContractOnce=YES;
 assert(![r exchangeInteractiveRecord:r.sessionRegistry.interactiveRecord withMountedRecord:r.sessionRegistry.miniRecord preserveInteractivePendingAnchor:NO error:nil]);
 assert([r.sessionRegistry.interactiveRecord.bundleIdentifier isEqual:@"A"]&&[r.sessionRegistry.miniRecord.bundleIdentifier isEqual:@"B"]&&r.closeCount==0);
 assert(lightOwner==[r.workersByBundle[@"A"] context].presenter&&miniOwner==[r.workersByBundle[@"B"] context].presenter);
 assert([r.workersByBundle[@"B"] context].presenter.restoreExistingMiniConsumed &&
     "role-exchange rollback must restore the existing Mini disposition");
 r=fixture();[r.workersByBundle[@"B"] context].coordinator.rejectNextRestore=YES;
 assert(![r exchangeInteractiveRecord:r.sessionRegistry.interactiveRecord withMountedRecord:r.sessionRegistry.miniRecord preserveInteractivePendingAnchor:NO error:nil]);assert(r.closeCount==0&&lightOwner==[r.workersByBundle[@"A"] context].presenter&&miniOwner==[r.workersByBundle[@"B"] context].presenter);
 puts("PASS real Router role exchange: repeated directions, target-contract rollback, rejected restore rollback");
}return 0;}
'''
out.write_text(head.replace('/* BATCH */',batch).replace('/* EXCHANGE */',exchange))
PY
cc -I "$(dirname -- "$0")/fixtures" -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-incomplete-implementation -framework Foundation \
 -I "$MF_ROOT/SmallWindow/Core" "$MF_TMP/test.m" "$MF_ROOT/SmallWindow/Core/MFSmallWindowSessionRegistry.m" -o "$MF_TMP/test"
"$MF_TMP/test"
