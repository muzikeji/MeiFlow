#ifndef MF_SMALL_WINDOW_TRANSITION_GEOMETRY_H
#define MF_SMALL_WINDOW_TRANSITION_GEOMETRY_H
#include <stdbool.h>

typedef struct {
    double centerX, centerY;
    double scale, rotation;
    double cornerRadius, alpha;
} MFSmallWindowTransitionPose;

// The content card a shell pose draws, in the pose's fixed space: center,
// visible width, rotation and visible corner radius.
typedef struct {
    double centerX, centerY;
    double width, rotation, visibleRadius;
} MFSmallWindowTransitionCard;

bool MFSmallWindowTransitionPoseMatches(MFSmallWindowTransitionPose current, MFSmallWindowTransitionPose target);
bool MFSmallWindowTransitionPoseIsValid(MFSmallWindowTransitionPose pose);
MFSmallWindowTransitionPose MFSmallWindowInterpolateTransitionPose(
    MFSmallWindowTransitionPose source, MFSmallWindowTransitionPose target, double progress);
double MFSmallWindowTransitionSettlingProgress(double elapsed, double duration);
// `cardOffsetX/Y` is the card center minus the shell center and `cardWidth`
// the card width, both in unscaled shell space.
MFSmallWindowTransitionCard MFSmallWindowTransitionCardForPose(MFSmallWindowTransitionPose pose,
    double cardOffsetX, double cardOffsetY, double cardWidth);
bool MFSmallWindowTransitionCardIsValid(MFSmallWindowTransitionCard card);

// Historical velocity projection, retained for diagnostics only.
double MFSmallWindowInteractiveProgress(double directedTranslation,
                                        double directedVelocity,
                                        double distance);
double MFSmallWindowInteractiveTrackingProgress(double directedTranslation,
                                                double distance);
// Poses and the grab point must share one fixed coordinate basis. grabX/Y are
// unscaled offsets from the source shell center; axisLength is in display pt.
double MFSmallWindowInteractiveTravelDistance(MFSmallWindowTransitionPose source,
    MFSmallWindowTransitionPose target, double grabX, double grabY, double axisLength);
bool MFSmallWindowInteractiveShouldFinish(double directedTranslation,
    double directedVelocity, double distance);
// Critically damped with signed initial motion. The driver bounds original-path
// progress; local spring progress may be negative during a release reversal.
double MFSmallWindowTransitionSpringProgress(double elapsed, double initialVelocity);
double MFSmallWindowTransitionSettlingProgressWithVelocity(
    double elapsed, double duration, double initialVelocity);
#endif
