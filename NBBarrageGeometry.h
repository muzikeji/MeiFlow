#ifndef NB_BARRAGE_GEOMETRY_H
#define NB_BARRAGE_GEOMETRY_H

#include <stddef.h>

double NBBarrageFollowingStartX(double baseStartX,
                                double previousStartX,
                                double previousEndX,
                                double previousWidth,
                                double newWidth,
                                double elapsedSeconds,
                                double pointsPerSecond,
                                double spacing);

size_t NBBarrageLaneWithEarliestStart(const double *candidateStartXs,
                                      size_t laneCount);

#endif
