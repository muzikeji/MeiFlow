#ifndef MF_BARRAGE_GEOMETRY_H
#define MF_BARRAGE_GEOMETRY_H

#include <stddef.h>

double MFBarrageFollowingStartX(double baseStartX,
                                double previousStartX,
                                double previousEndX,
                                double previousWidth,
                                double newWidth,
                                double elapsedSeconds,
                                double previousPointsPerSecond,
                                double newPointsPerSecond,
                                double spacing);

size_t MFBarrageLaneWithEarliestStart(const double *candidateStartXs,
                                      size_t laneCount);

#endif
