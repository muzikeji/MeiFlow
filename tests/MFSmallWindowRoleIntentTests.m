#import <Foundation/Foundation.h>
#import "../SmallWindow/Core/MFSmallWindowSessionRegistry.h"
#include <assert.h>
static MFSmallWindowSessionRecord *add(MFSmallWindowSessionRegistry *r, NSString *name, MFSmallWindowSessionPresentation role) {
 MFSmallWindowSessionRecord *v=[r admitBundleIdentifier:name atDate:[NSDate date] error:nil];assert(v);
 assert([r updateRecord:v presentation:role error:nil]);v.transitionInFlight=NO;return v;
}
int main(void) { @autoreleasepool {
 MFSmallWindowSessionRegistry *r=[[MFSmallWindowSessionRegistry alloc] initWithMaximumFloatingSessionCount:3];
 MFSmallWindowSessionRecord *a=add(r,@"a",MFSmallWindowSessionPresentationLightweight);
 MFSmallWindowSessionRecord *b=add(r,@"b",MFSmallWindowSessionPresentationMini);
 MFSmallWindowSessionRecord *c=add(r,@"c",MFSmallWindowSessionPresentationEdgeHidden);
 MFSmallWindowRoleChangePlan *p=[r roleChangePlanForRecord:a action:MFSmallWindowRoleActionMinimize];
 assert(p.kind==MFSmallWindowRoleChangeRetireThenMove && p.otherRecord==b);
 p=[r roleChangePlanForRecord:a action:MFSmallWindowRoleActionYieldToWorkspace];
 assert(p.kind==MFSmallWindowRoleChangeRetireThenMove && p.otherRecord==b && p.targetPresentation==MFSmallWindowSessionPresentationMini);
 p=[r roleChangePlanForRecord:b action:MFSmallWindowRoleActionHideAtEdge];
 assert(p.kind==MFSmallWindowRoleChangeRetireThenMove && p.otherRecord==c);
 p=[r roleChangePlanForRecord:c action:MFSmallWindowRoleActionRestoreMini];
 assert(p.kind==MFSmallWindowRoleChangeRetireThenMove && p.otherRecord==b);
 assert(a.isLargeInteractive && b.presentation==MFSmallWindowSessionPresentationMini && c.presentation==MFSmallWindowSessionPresentationEdgeHidden);
 p=[r roleChangePlanForRecord:a action:MFSmallWindowRoleActionFullscreen];
 assert(p.kind!=MFSmallWindowRoleChangeRejected && p.otherRecord==nil && p.targetPresentation==MFSmallWindowSessionPresentationNone);
 assert([r roleChangePlanForRecord:b action:MFSmallWindowRoleActionFullscreen].kind==MFSmallWindowRoleChangeRejected);
 b.transitionInFlight=YES;
 assert([r roleChangePlanForRecord:a action:MFSmallWindowRoleActionYieldToWorkspace].kind==MFSmallWindowRoleChangeRejected);
 b.transitionInFlight=NO;
 assert([r removeRecord:b error:nil]);
 p=[r roleChangePlanForRecord:a action:MFSmallWindowRoleActionMinimize];
 assert(p.kind==MFSmallWindowRoleChangeMove && p.otherRecord==nil);
 p=[r roleChangePlanForRecord:c action:MFSmallWindowRoleActionRestoreMini];
 assert(p.kind==MFSmallWindowRoleChangeMove && p.otherRecord==nil);
 assert([r roleChangePlanForRecord:c action:MFSmallWindowRoleActionYieldToWorkspace].kind==MFSmallWindowRoleChangeRejected);
 puts("MFSmallWindowRoleIntentTests passed");
} }
