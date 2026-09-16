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

// Admission bounds the active animations and the extra offscreen wait caused
// by following another item. It does not change normal animation speed.
int MFBarrageScheduleCanAdmit(size_t activeCount, size_t maximumActiveCount,
                             double baseStartX, double candidateStartX,
                             double pointsPerSecond,
                             double maximumWaitSeconds);

#endif
