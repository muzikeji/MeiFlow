#import <Foundation/Foundation.h>
#import "../SmallWindow/Core/MFSmallWindowSessionRegistry.h"
#include <assert.h>
static MFSmallWindowSessionRecord *add(MFSmallWindowSessionRegistry *r, NSString *name, MFSmallWindowSessionPresentation role) {
    MFSmallWindowSessionRecord *v=[r admitBundleIdentifier:name atDate:[NSDate date] error:nil];
    assert(v); assert([r updateRecord:v presentation:role error:nil]); v.transitionInFlight=NO;return v;
}
int main(void) { @autoreleasepool {
    MFSmallWindowSessionRegistry *r=[[MFSmallWindowSessionRegistry alloc] initWithMaximumFloatingSessionCount:3];
    MFSmallWindowSessionRecord *a=add(r,@"a",MFSmallWindowSessionPresentationLightweight);
    MFSmallWindowSessionRecord *b=add(r,@"b",MFSmallWindowSessionPresentationMini);
    MFSmallWindowSessionRecord *c=add(r,@"c",MFSmallWindowSessionPresentationEdgeHidden);
    assert([r validateInvariantsWithError:nil]);
    MFSmallWindowSessionSelectionPlan *miniPlan=[r miniSelectionPlanForBundleIdentifier:@"new-full" atDate:NSDate.date];
    assert(miniPlan.miniRecordToReplace==b && !miniPlan.interactiveRecordToReplace && !miniPlan.interactiveRecordToMount);
    assert(!miniPlan.requiresAtomicRoleExchange && r.interactiveRecord==a && r.edgeHiddenRecord==c);
    assert([r removeRecord:b error:nil]);
    miniPlan=[r miniSelectionPlanForBundleIdentifier:@"new-full" atDate:NSDate.date];
    assert(!miniPlan.miniRecordToReplace && !miniPlan.interactiveRecordToReplace && !miniPlan.interactiveRecordToMount);
    b=add(r,@"b",MFSmallWindowSessionPresentationMini);

    assert([r exchangeInteractiveRecord:a withMountedRecord:b focusedAtDate:[NSDate date] error:nil]);
    assert(a.presentation==MFSmallWindowSessionPresentationMini && b.isLargeInteractive);
    assert(c.presentation==MFSmallWindowSessionPresentationEdgeHidden);
    assert(![r exchangeInteractiveRecord:b withMountedRecord:c focusedAtDate:[NSDate date] error:nil]);
    MFSmallWindowSessionSelectionPlan *p=[r selectionPlanForBundleIdentifier:@"d" atDate:[NSDate date]];
    assert(p.miniRecordToReplace==a && p.interactiveRecordToMount==b && !p.interactiveRecordToReplace);
    p=[r selectionPlanForBundleIdentifier:@"c" atDate:[NSDate date]];
    assert(!p.requiresAtomicRoleExchange && p.miniRecordToReplace==a && p.interactiveRecordToMount==b && !p.interactiveRecordToReplace);
    assert([r removeRecord:a error:nil]);
    p=[r selectionPlanForBundleIdentifier:@"d" atDate:[NSDate date]];
    assert(p.interactiveRecordToMount==b && p.interactiveRecordToReplace==nil);
    p=[r selectionPlanForBundleIdentifier:@"c" atDate:[NSDate date]];
    assert(!p.requiresAtomicRoleExchange && p.interactiveRecordToMount==b);
    assert([r updateRecord:b presentation:MFSmallWindowSessionPresentationMini error:nil]);
    assert(c.presentation==MFSmallWindowSessionPresentationEdgeHidden);
    assert(![r updateRecord:b presentation:MFSmallWindowSessionPresentationEdgeHidden error:nil]);
    // A second instance of either small role is forbidden even with free total capacity.
    MFSmallWindowSessionRecord *e=[r admitBundleIdentifier:@"e" atDate:[NSDate date] error:nil]; assert(e);
    assert(![r updateRecord:e presentation:MFSmallWindowSessionPresentationMini error:nil]);
    assert(![r updateRecord:e presentation:MFSmallWindowSessionPresentationEdgeHidden error:nil]);
    assert([r updateRecord:e presentation:MFSmallWindowSessionPresentationLightweight error:nil]);e.transitionInFlight=NO;
    assert([r validateInvariantsWithError:nil]);
    puts("MFSmallWindowThreeRoleTests passed");
} }
