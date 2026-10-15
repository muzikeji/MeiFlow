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
 // Index jump: the header lands just below the pinned tabs bar, clamped.
 assert(fabs(MFSmallWindowMoreIndexScrollTargetY(400,44,0,2000)-356)<1e-9);
 assert(fabs(MFSmallWindowMoreIndexScrollTargetY(20,44,0,2000)-0)<1e-9);
 assert(fabs(MFSmallWindowMoreIndexScrollTargetY(1900,44,0,1500)-1500)<1e-9);
 assert(fabs(MFSmallWindowMoreIndexScrollTargetY(400,-5,0,2000)-400)<1e-9);
 // Highlight: the section under the first point below the bar.
 double headers[]={100,300,500,700};
 assert(MFSmallWindowMoreIndexSectionAtProbe(headers,4,50)==-1);
 assert(MFSmallWindowMoreIndexSectionAtProbe(headers,4,299.6)==1);
 assert(MFSmallWindowMoreIndexSectionAtProbe(headers,4,450)==1);
 assert(MFSmallWindowMoreIndexSectionAtProbe(headers,4,500)==2);
 assert(MFSmallWindowMoreIndexSectionAtProbe(headers,4,5000)==3);
 assert(MFSmallWindowMoreIndexSectionAtProbe(NULL,0,10)==-1);
 // Jump then probe agree: after jumping to section 2 the probe sees section 2.
 double offset=MFSmallWindowMoreIndexScrollTargetY(headers[2],44,0,5000);
 assert(MFSmallWindowMoreIndexSectionAtProbe(headers,4,offset+44)==2);
 puts("MFMorePanelGeometryTests passed: one canvas, uniform fit, nonzero origins and bounded viewport; index jump below the pinned bar and probe agree");
}
