#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import "MFSmallWindowVisualTransition.h"
#include <assert.h>
#include <math.h>
@interface MFSmallWindowVisualTransition (ClockTest)
- (void)advanceAtTimestamp:(CFTimeInterval)timestamp;
- (void)springToProgress:(double)progress initialVelocity:(double)velocity completion:(dispatch_block_t)completion;
@end
int main(void){@autoreleasepool{
 MFSmallWindowTransitionPose a={0,0,1,0,0,1},b={100,200,.3,0,10,1};
 __block NSUInteger applied=0,completed=0;__block BOOL replaceOnFinal=NO;
 __block MFSmallWindowVisualTransition *driver=nil;
 driver=[[MFSmallWindowVisualTransition alloc] initWithApply:^(MFSmallWindowTransitionPose p){
  applied++;if(replaceOnFinal&&fabs(p.scale-.3)<.00001){replaceOnFinal=NO;[driver beginFromPose:p toPose:a];}
 }];
 assert([driver beginFromPose:a toPose:b]);[driver updateProgress:.4];
 MFSmallWindowTransitionPose current=[driver stopPreservingCurrentPose];assert(fabs(current.centerX-40)<.001&&!driver.active);
 assert([driver beginFromPose:current toPose:a]);[driver updateProgress:0];assert(fabs(driver.currentPose.centerX-40)<.001);
 [driver settleToProgress:1 duration:.2 completion:^{completed++;}];[driver stopPreservingCurrentPose];
 [driver advanceAtTimestamp:CACurrentMediaTime()+1];assert(completed==0);
 [driver beginFromPose:a toPose:b];replaceOnFinal=YES;
 [driver settleToProgress:1 duration:.2 completion:^{completed++;}];
 [driver advanceAtTimestamp:CACurrentMediaTime()+1];
 assert(driver.active&&"an old frame completion must not stop a reentrant newer transition");
 assert(completed==0);[driver stopPreservingCurrentPose];
 [driver beginFromPose:a toPose:b];[driver updateProgress:.4];
 NSUInteger springGeneration=driver.generation;
 [driver springToProgress:1 initialVelocity:2 completion:^{completed++;}];
 assert(driver.generation==springGeneration && fabs(driver.currentPose.centerX-40)<.001);
 double start=[[driver valueForKey:@"settlingStartedAt"] doubleValue];
 [driver advanceAtTimestamp:start+.00001];
 assert(fabs((driver.progress-.4)/.00001-2)<.02 && "release velocity must retain units when only 60 percent remains");
 [driver advanceAtTimestamp:start+1.2];assert(completed==1 && !driver.active);
 [driver beginFromPose:a toPose:b];[driver updateProgress:.4];
 [driver springToProgress:0 initialVelocity:-2 completion:^{completed++;}];
 start=[[driver valueForKey:@"settlingStartedAt"] doubleValue];
 [driver advanceAtTimestamp:start+.00001];assert(driver.progress<.4);
 [driver stopPreservingCurrentPose];[driver advanceAtTimestamp:start+2];assert(completed==1);
 [driver beginFromPose:a toPose:b];[driver updateProgress:.4];
 [driver springToProgress:0 initialVelocity:2 completion:nil];
 start=[[driver valueForKey:@"settlingStartedAt"] doubleValue];
 [driver advanceAtTimestamp:start+.00001];
 assert(driver.progress>.4 && "cancel must initially retain motion away from the return destination");
 [driver advanceAtTimestamp:start+1.2];assert(driver.progress==0);
 driver=nil;assert(applied>3);
 puts("MFVisualTransitionTests passed: current pose retention, cancellation and reentrant generation ownership");
}}
