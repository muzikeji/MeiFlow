#include "../SmallWindow/Geometry/MFSmallWindowTransitionGeometry.h"
#include <assert.h>
#include <math.h>
#include <stdio.h>
static void near(double a,double b){assert(fabs(a-b)<.00001);}
int main(void){
 MFSmallWindowTransitionPose full={196.5,426,1,0,0,1},mini={339,110,.22,0,12,1};
 MFSmallWindowTransitionPose middle=MFSmallWindowInterpolateTransitionPose(full,mini,.5);
 near(middle.centerX,267.75);near(middle.centerY,268);near(middle.scale,.61);near(middle.alpha,1);
 MFSmallWindowTransitionPose reverse=MFSmallWindowInterpolateTransitionPose(middle,full,0);
 near(reverse.centerX,middle.centerX);near(reverse.scale,middle.scale);
 near(MFSmallWindowInterpolateTransitionPose(full,mini,1).scale,.22);
 MFSmallWindowTransitionPose landscape=full;landscape.rotation=M_PI_2;
 // The turn runs ahead of the growth: 7/8 of the way from pi/2 to 0 at half way.
 near(MFSmallWindowInterpolateTransitionPose(landscape,mini,.5).rotation,M_PI_2*.125);
 near(MFSmallWindowInterpolateTransitionPose(landscape,mini,.9).rotation,M_PI_2*.001);
 MFSmallWindowTransitionPose roundedA=full,roundedB=mini;
 roundedA.cornerRadius=18;roundedB.cornerRadius=18;
 near(MFSmallWindowInterpolateTransitionPose(roundedA,roundedB,.5).cornerRadius,18);
 MFSmallWindowTransitionPose a=full,b=mini;a.rotation=3.1;b.rotation=-3.1;
 near(MFSmallWindowInterpolateTransitionPose(a,b,.5).rotation,3.1+.875*atan2(sin(-6.2),cos(-6.2)));
 assert(!MFSmallWindowTransitionPoseIsValid((MFSmallWindowTransitionPose){0}));
 assert(!MFSmallWindowTransitionPoseIsValid(MFSmallWindowInterpolateTransitionPose(full,mini,NAN)));
 near(MFSmallWindowTransitionSettlingProgress(0,.25),0);near(MFSmallWindowTransitionSettlingProgress(.25,.25),1);
 assert(MFSmallWindowTransitionSettlingProgress(.1,.25)>0&&MFSmallWindowTransitionSettlingProgress(.1,.25)<1);
 near(MFSmallWindowInteractiveProgress(32,0,128),0.15625);
 assert(MFSmallWindowInteractiveProgress(32,800,128)>MFSmallWindowInteractiveProgress(32,0,128));
 near(MFSmallWindowInteractiveTrackingProgress(32,128),0.25);
 assert(MFSmallWindowInteractiveTrackingProgress(64,128)>
        MFSmallWindowInteractiveTrackingProgress(32,128));
 assert(MFSmallWindowTransitionSettlingProgressWithVelocity(.1,.25,1.0) !=
        MFSmallWindowTransitionSettlingProgress(.1,.25));
 puts("MFSmallWindowTransitionGeometryTests passed: continuous pose, reverse from visible pose, rotation and bounded progress");
}
