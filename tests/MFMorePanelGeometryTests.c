#include "../SmallWindow/Geometry/MFSmallWindowMorePanelGeometry.h"
#include <assert.h>
#include <math.h>
#include <stdio.h>
int main(void){
 MFSmallWindowGeometrySize canvas={240,480};
 MFSmallWindowMorePanelGeometry g=MFSmallWindowFitMorePanelCanvas(canvas,(MFSmallWindowGeometryRect){12,8,828,377},122);
 assert(g.valid);assert(fabs(g.frame.width/g.frame.height-.5)<1e-8);assert(fabs(g.scale-377.0/480)<1e-8);
 assert(fabs(g.frame.x-122)<1e-8&&fabs(g.frame.y-8)<1e-8);
 g=MFSmallWindowFitMorePanelCanvas(canvas,(MFSmallWindowGeometryRect){30,15,170,300},1000);
 assert(g.valid&&g.frame.x>=30&&g.frame.x+g.frame.width<=200.001&&g.frame.y+g.frame.height<=315.001);
 assert(fabs(g.frame.width/canvas.width-g.frame.height/canvas.height)<1e-8);
 assert(!MFSmallWindowFitMorePanelCanvas(canvas,(MFSmallWindowGeometryRect){0,0,0,100},0).valid);
 puts("MFMorePanelGeometryTests passed: one canvas, uniform fit, nonzero origins and bounded viewport");
}
