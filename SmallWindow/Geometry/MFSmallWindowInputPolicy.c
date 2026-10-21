#include "MFSmallWindowInputPolicy.h"
#include <math.h>
static bool valid(MFSmallWindowGeometryRect r) {
    return isfinite(r.x) && isfinite(r.y) && isfinite(r.width) && isfinite(r.height) && r.width>0 && r.height>0;
}
static bool contains(MFSmallWindowGeometryRect r, MFSmallWindowGeometryPoint p) {
    return valid(r) && p.x>=r.x && p.y>=r.y && p.x<r.x+r.width && p.y<r.y+r.height;
}
MFSmallWindowInputRegion MFSmallWindowClassifyInput(
    MFSmallWindowGeometryPoint point, MFSmallWindowGeometryRect backgroundBounds,
    MFSmallWindowGeometryRect shellFrame, MFSmallWindowGeometryRect contentFrame,
    MFSmallWindowGeometryRect whiteBarFrame, bool otherControlOwnsPoint) {
    if (otherControlOwnsPoint || !isfinite(point.x) || !isfinite(point.y) ||
        !valid(shellFrame) || !valid(contentFrame) || !valid(whiteBarFrame)) return MFSmallWindowInputRegionExcluded;
    if (contains(whiteBarFrame,point)) return MFSmallWindowInputRegionWhiteBar;
    if (contains(contentFrame,point)) return MFSmallWindowInputRegionExcluded;
    if (contains(shellFrame,point)) return MFSmallWindowInputRegionChrome;
    return contains(backgroundBounds,point) ? MFSmallWindowInputRegionBackground : MFSmallWindowInputRegionExcluded;
}
bool MFSmallWindowWhiteBarTapPairMatches(double firstEndedAt, double nextBeganAt,
    MFSmallWindowGeometryPoint firstPoint, MFSmallWindowGeometryPoint nextPoint,
    bool sameTargetAndGeneration) {
    return sameTargetAndGeneration && isfinite(firstEndedAt) && firstEndedAt>0 &&
        isfinite(nextBeganAt) && nextBeganAt>=firstEndedAt && nextBeganAt-firstEndedAt<=MF_SMALL_WINDOW_TAP_PAIR_MAXIMUM_INTERVAL &&
        isfinite(firstPoint.x) && isfinite(firstPoint.y) && isfinite(nextPoint.x) && isfinite(nextPoint.y) &&
        hypot(nextPoint.x-firstPoint.x,nextPoint.y-firstPoint.y)<=18.0;
}

MFSmallWindowGeometryPoint MFSmallWindowWhiteBarProjectVector(
    MFSmallWindowGeometryPoint v, MFSmallWindowGeometryPoint normal) {
    double length=hypot(normal.x,normal.y);
    if (!isfinite(length)||length<0.001) normal=(MFSmallWindowGeometryPoint){0,1};
    else {normal.x/=length;normal.y/=length;}
    return (MFSmallWindowGeometryPoint){v.x*normal.y-v.y*normal.x,v.x*normal.x+v.y*normal.y};
}
