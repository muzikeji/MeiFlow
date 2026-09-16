#include "../SmallWindow/Geometry/MFSmallWindowTransitionGeometry.h"
#include <assert.h>
#include <math.h>
#include <stdio.h>

// These declarations let the red run identify the missing production policy.
extern double MFSmallWindowInteractiveTravelDistance(MFSmallWindowTransitionPose,
    MFSmallWindowTransitionPose, double, double, double);
extern bool MFSmallWindowInteractiveShouldFinish(double, double, double);
extern double MFSmallWindowTransitionSpringProgress(double, double);

int main(void) {
    MFSmallWindowTransitionPose source={196,426,.6,0,18,1};
    MFSmallWindowTransitionPose target={330,130,.22,0,18,1};
    double travel=MFSmallWindowInteractiveTravelDistance(source,target,0,350,852);
    assert(travel>128 && travel<852);
    assert(MFSmallWindowInteractiveTrackingProgress(128,travel)<.5);
    MFSmallWindowTransitionPose twiceSource=source,twiceTarget=target;
    twiceSource.centerX*=2;twiceSource.centerY*=2;
    twiceTarget.centerX*=2;twiceTarget.centerY*=2;
    assert(fabs(MFSmallWindowInteractiveTravelDistance(twiceSource,twiceTarget,0,700,1704)-2*travel)<.001);
    // A side target close to the original position still has usable travel.
    assert(MFSmallWindowInteractiveTravelDistance(source,source,0,0,852)>=213);
    assert(MFSmallWindowInteractiveTravelDistance(source,target,0,350,NAN)==0);
    assert(!MFSmallWindowInteractiveShouldFinish(44,0,travel));
    assert(!MFSmallWindowInteractiveShouldFinish(travel*.05,5000,travel));
    assert(MFSmallWindowInteractiveShouldFinish(travel*.55,0,travel));
    assert(MFSmallWindowInteractiveShouldFinish(travel*.3,travel*2,travel));
    assert(!MFSmallWindowInteractiveShouldFinish(travel*.55,-travel*2,travel));
    // A spring starts with the supplied velocity, unlike fixed cubic ease-out.
    const double dt=.000001;
    assert(MFSmallWindowTransitionSpringProgress(dt,0)/dt<.001);
    assert(fabs(MFSmallWindowTransitionSpringProgress(dt,2)/dt-2)<.001);
    assert(fabs(MFSmallWindowTransitionSpringProgress(dt,-2)/dt+2)<.001);
    double previous=0;
    for(int i=0;i<=1000;i++) {
        double p=MFSmallWindowTransitionSpringProgress(i*.001,2);
        assert(isfinite(p)&&p>=previous&&p<=1);previous=p;
    }
    assert(previous>.999);
    puts("MFInteractiveTransitionPolicyTests passed: geometry travel, reversible release and spring velocity");
}
