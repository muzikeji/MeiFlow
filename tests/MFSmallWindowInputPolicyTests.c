#include "../SmallWindow/Geometry/MFSmallWindowInputPolicy.h"
#include <assert.h>
#include <math.h>
#include <stdio.h>
int main(void) {
 MFSmallWindowGeometryRect bg={0,20,393,790},shell={90,150,220,450},content={90,150,220,420},bar={145,570,100,30};
 assert(MFSmallWindowClassifyInput((MFSmallWindowGeometryPoint){190,585},bg,shell,content,bar,false)==MFSmallWindowInputRegionWhiteBar);
 assert(MFSmallWindowClassifyInput((MFSmallWindowGeometryPoint){190,585},bg,shell,content,bar,true)==MFSmallWindowInputRegionExcluded);
 assert(MFSmallWindowClassifyInput((MFSmallWindowGeometryPoint){190,400},bg,shell,content,bar,false)==MFSmallWindowInputRegionExcluded);
 assert(MFSmallWindowClassifyInput((MFSmallWindowGeometryPoint){110,585},bg,shell,content,bar,false)==MFSmallWindowInputRegionChrome);
 assert(MFSmallWindowClassifyInput((MFSmallWindowGeometryPoint){35,300},bg,shell,content,bar,false)==MFSmallWindowInputRegionBackground);
 assert(MFSmallWindowClassifyInput((MFSmallWindowGeometryPoint){35,3},bg,shell,content,bar,false)==MFSmallWindowInputRegionExcluded);
 assert(MFSmallWindowClassifyInput((MFSmallWindowGeometryPoint){NAN,3},bg,shell,content,bar,false)==MFSmallWindowInputRegionExcluded);
 assert(MFSmallWindowWhiteBarTapPairMatches(1,1.25,(MFSmallWindowGeometryPoint){10,20},(MFSmallWindowGeometryPoint){12,22},true));
 assert(!MFSmallWindowWhiteBarTapPairMatches(1,1.25,(MFSmallWindowGeometryPoint){10,20},(MFSmallWindowGeometryPoint){12,22},false));
 assert(!MFSmallWindowWhiteBarTapPairMatches(1,1.8,(MFSmallWindowGeometryPoint){10,20},(MFSmallWindowGeometryPoint){12,22},true));
 assert(!MFSmallWindowWhiteBarTapPairMatches(1,1.2,(MFSmallWindowGeometryPoint){10,20},(MFSmallWindowGeometryPoint){90,22},true));
 assert(!MFSmallWindowWhiteBarTapPairMatches(1,.8,(MFSmallWindowGeometryPoint){10,20},(MFSmallWindowGeometryPoint){12,22},true));
 // The policy uses the supplied coordinate space equally in landscape.
 bg=(MFSmallWindowGeometryRect){20,0,790,393};shell=(MFSmallWindowGeometryRect){150,90,450,220};content=(MFSmallWindowGeometryRect){150,90,420,220};bar=(MFSmallWindowGeometryRect){570,145,30,100};
 assert(MFSmallWindowClassifyInput((MFSmallWindowGeometryPoint){585,190},bg,shell,content,bar,false)==MFSmallWindowInputRegionWhiteBar);
 puts("MFSmallWindowInputPolicyTests passed");
}
