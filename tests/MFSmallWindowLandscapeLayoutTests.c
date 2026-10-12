#include "../SmallWindow/Geometry/MFSmallWindowPresentationGeometry.h"
#include "../SmallWindow/Geometry/MFSmallWindowStartupRoleGeometry.h"
#include "../SmallWindow/Geometry/MFSmallWindowAccessoryLayout.h"
#include <assert.h>
#include <math.h>
#include <stdio.h>
static void near(double a,double b){assert(fabs(a-b)<.001);}
int main(void){
 assert(MFSmallWindowVerticalSlotCount(40,383)==8);
 assert(MFSmallWindowVerticalSlotCount(52,383)==7);
 assert(MFSmallWindowVerticalSlotCount(52,317)==6);
 assert(MFSmallWindowVerticalSlotCount(40,270)==6);
 near(MFSmallWindowVerticalSlotPitch(40,383)*8,383);
 for(int landscape=0;landscape<2;landscape++)for(int target=0;target<2;target++){
  MFSmallWindowGeometryRect d=landscape?(MFSmallWindowGeometryRect){0,0,852,393}:(MFSmallWindowGeometryRect){0,0,393,852};
  MFSmallWindowGeometrySize n=target?(MFSmallWindowGeometrySize){852,393}:(MFSmallWindowGeometrySize){393,852};
  MFSmallWindowPresentationGeometry g=MFSmallWindowCalculatePresentationGeometry(d,d,n,1,.5,.5,-1);
  assert(MFSmallWindowUsesRightSideChrome(landscape,target)==(landscape&&!target));
  assert(g.valid);near(g.contentSize.width/g.contentSize.height,n.width/n.height);
  if(landscape){
   near(g.launcherRailFrame.x,58);near(g.launcherRailFrame.width,52);
   near(g.miniRoleScale,.38);
   if(!target){near(g.contentVisualFrame.y,5);near(g.contentSize.height,383);}near(g.quickDockRailFrame.x,g.launcherRailFrame.x);
   assert(g.launcherRailFrame.x+g.launcherRailFrame.width+1<=g.shellVisualFrame.x);
   double avatarRight=g.quickDockRailFrame.x+(g.quickDockRailFrame.width+g.landscapeDockAvatarDiameter)*.5;
   near(g.landscapeDockVisibleGap,g.shellVisualFrame.x-avatarRight);
   near(g.landscapeDockVisibleGap,(122-avatarRight)*.5);
   if(!target){near(g.shellSize.width-g.contentSize.width,g.chromeHeight);near(g.shellSize.height,g.contentSize.height);}
   else{near(g.shellSize.width,g.contentSize.width);near(g.shellSize.height-g.contentSize.height,g.chromeHeight);}
  }else{near(g.shellSize.width,g.contentSize.width);near(g.shellSize.height-g.contentSize.height,g.chromeHeight);}
  for(int role=0;role<3;role++){
   MFSmallWindowStartupRoleGeometry p=MFSmallWindowResolveStartupRoleGeometry(g,role);
   assert(p.valid);near(p.contentVisualFrame.x,p.shellVisualFrame.x);near(p.contentVisualFrame.y,p.shellVisualFrame.y);
   near(p.contentVisualFrame.width/p.contentVisualFrame.height,n.width/n.height);
  }
 }
 for(int origin=0;origin<2;origin++)for(int scaleIndex=0;scaleIndex<3;scaleIndex++) {
  double scale=scaleIndex==0?.891:scaleIndex==1?.915:1.0;
  MFSmallWindowGeometryRect d={origin*23.0,origin*17.0,852,393};
  MFSmallWindowPresentationGeometry g=MFSmallWindowCalculatePresentationGeometry(d,d,(MFSmallWindowGeometrySize){393,852},scale,.5,.5,-1);
  double right=g.quickDockRailFrame.x+(g.quickDockRailFrame.width+g.landscapeDockAvatarDiameter)*.5;
  near(g.shellVisualFrame.x-right,(d.x+122-right)*.5);
  near(g.contentSize.height,383);near(g.contentSize.width,383.0*393/852);
  near(g.landscapeDockAvatarDiameter,floor(393*.66)*scale/5*.8);
  if(origin==0)printf("scale=%.3f oldVisibleGap=%.4fpt newVisibleGap=%.4fpt old3x=%.4fpx new3x=%.4fpx\n",scale,122-right,g.landscapeDockVisibleGap,(122-right)*3,g.landscapeDockVisibleGap*3);
 }
 puts("MFSmallWindowLandscapeLayoutTests passed: shared rails, right chrome, preserved aspect and startup roles");
}
