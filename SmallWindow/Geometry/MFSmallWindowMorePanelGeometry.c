#include "MFSmallWindowMorePanelGeometry.h"
#include <math.h>
MFSmallWindowMorePanelGeometry MFSmallWindowFitMorePanelCanvas(
    MFSmallWindowGeometrySize canvas, MFSmallWindowGeometryRect available, double preferredX) {
    MFSmallWindowMorePanelGeometry result={0};
    if(!isfinite(canvas.width)||!isfinite(canvas.height)||canvas.width<=0||canvas.height<=0||
       !isfinite(available.x)||!isfinite(available.y)||!isfinite(available.width)||!isfinite(available.height)||
       available.width<=0||available.height<=0||!isfinite(preferredX))return result;
    result.scale=fmin(1.0,fmin(available.width/canvas.width,available.height/canvas.height));
    double width=canvas.width*result.scale,height=canvas.height*result.scale;
    result.frame=(MFSmallWindowGeometryRect){fmin(fmax(preferredX,available.x),available.x+available.width-width),
        available.y+(available.height-height)*.5,width,height};
    result.valid=true;return result;
}

double MFSmallWindowMoreIndexScrollTargetY(
    double headerY, double pinnedHeaderHeight, double minimumY, double maximumY) {
    double target=headerY-fmax(pinnedHeaderHeight,0.0);
    if(maximumY<minimumY)maximumY=minimumY;
    return fmin(fmax(target,minimumY),maximumY);
}

long MFSmallWindowMoreIndexSectionAtProbe(
    const double *headerYs, long count, double probeY) {
    long found=-1;
    for(long index=0;headerYs!=0&&index<count;index++) {
        // Half a point of tolerance for a header resting exactly on the bar.
        if(headerYs[index]<=probeY+0.5)found=index;else break;
    }
    return found;
}
