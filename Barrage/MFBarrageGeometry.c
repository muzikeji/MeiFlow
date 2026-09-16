#include "MFBarrageGeometry.h"

#include <math.h>

double MFBarrageFollowingStartX(double baseStartX,
                                double previousStartX,
                                double previousEndX,
                                double previousWidth,
                                double newWidth,
                                double elapsedSeconds,
                                double previousPointsPerSecond,
                                double newPointsPerSecond,
                                double spacing) {
    double previousSpeed = fmax(1.0, previousPointsPerSecond);
    double newSpeed = fmax(1.0, newPointsPerSecond);
    double elapsedDistance = previousSpeed * fmax(0.0, elapsedSeconds);
    double previousCenterX = fmax(previousEndX,
                                  previousStartX - elapsedDistance);
    double followingStartX = previousCenterX + previousWidth * 0.5 +
        spacing + newWidth * 0.5;
    if (newSpeed > previousSpeed) {
        double previousRemainingTime = fmax(0.0,
            (previousCenterX - previousEndX) / previousSpeed);
        followingStartX += (newSpeed - previousSpeed) * previousRemainingTime;
    }
    return fmax(baseStartX, followingStartX);
}

size_t MFBarrageLaneWithEarliestStart(const double *candidateStartXs,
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

int MFBarrageScheduleCanAdmit(size_t activeCount, size_t maximumActiveCount,
                             double baseStartX, double candidateStartX,
                             double pointsPerSecond,
                             double maximumWaitSeconds) {
    if (activeCount >= maximumActiveCount ||
        !isfinite(baseStartX) || !isfinite(candidateStartX) ||
        !isfinite(pointsPerSecond) || pointsPerSecond <= 0.0 ||
        !isfinite(maximumWaitSeconds) || maximumWaitSeconds < 0.0) {
        return 0;
    }
    double wait = fmax(0.0, candidateStartX - baseStartX) / pointsPerSecond;
    return wait <= maximumWaitSeconds;
}
