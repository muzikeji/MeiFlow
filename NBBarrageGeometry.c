#include "NBBarrageGeometry.h"

#include <math.h>

double NBBarrageFollowingStartX(double baseStartX,
                                double previousStartX,
                                double previousEndX,
                                double previousWidth,
                                double newWidth,
                                double elapsedSeconds,
                                double pointsPerSecond,
                                double spacing) {
    double elapsedDistance = pointsPerSecond * fmax(0.0, elapsedSeconds);
    double previousCenterX = fmax(previousEndX,
                                  previousStartX - elapsedDistance);
    double followingStartX = previousCenterX + previousWidth * 0.5 +
        spacing + newWidth * 0.5;
    return fmax(baseStartX, followingStartX);
}

size_t NBBarrageLaneWithEarliestStart(const double *candidateStartXs,
                                      size_t laneCount) {
    if (candidateStartXs == NULL || laneCount == 0) {
        return 0;
    }
    size_t selectedLane = 0;
    for (size_t laneIndex = 1; laneIndex < laneCount; laneIndex++) {
        if (candidateStartXs[laneIndex] < candidateStartXs[selectedLane]) {
            selectedLane = laneIndex;
        }
    }
    return selectedLane;
}
