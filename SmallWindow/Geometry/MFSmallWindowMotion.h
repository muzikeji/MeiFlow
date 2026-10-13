#ifndef MF_SMALL_WINDOW_MOTION_H
#define MF_SMALL_WINDOW_MOTION_H
#include <math.h>

// One motion language for every floating-window state change. Every pose
// moves on a critically damped spring (no overshoot: the pose driver never
// extrapolates past an endpoint) and carries the gesture's release velocity.
// A transition is named by its intent; only the settle time differs.
//
// Settle time is when the residual falls below MF_SMALL_WINDOW_MOTION_RESIDUAL
// of the path; ~90% of the travel is covered in 46% of it.

// Release in place: drag, resize and cancel settles.
#define MF_SMALL_WINDOW_MOTION_SETTLE_DURATION 0.32
// Role changes: Lightweight <-> Mini, Mini <-> Edge, first reveal.
#define MF_SMALL_WINDOW_MOTION_ROLE_DURATION 0.42
// Fullscreen in and out: Lightweight -> Full, Full -> floating, recovery.
#define MF_SMALL_WINDOW_MOTION_EXPAND_DURATION 0.52
// Opacity-only chrome (capsules, dismissal fade).
#define MF_SMALL_WINDOW_MOTION_FADE_DURATION 0.20

#define MF_SMALL_WINDOW_MOTION_RESIDUAL 0.002
#define MF_SMALL_WINDOW_MOTION_SHADOW_OPACITY 0.30
#define MF_SMALL_WINDOW_MOTION_BACKDROP_ALPHA 0.24

// omega * settleDuration solves (1 + x) e^-x = MF_SMALL_WINDOW_MOTION_RESIDUAL.
static inline double MFSmallWindowMotionOmegaForDuration(double settleDuration) {
    if (!isfinite(settleDuration) || settleDuration <= 0) return INFINITY;
    return 8.40 / settleDuration;
}

// Normalized critically damped progress from 0 toward 1. initialVelocity is
// in path fractions per second and may be negative (motion away first).
static inline double MFSmallWindowMotionSpringProgress(double elapsed, double initialVelocity,
                                                       double omega) {
    if (!isfinite(elapsed) || elapsed <= 0) return 0;
    if (!isfinite(omega) || omega <= 0) return 1;
    // A release faster than the spring itself would overshoot; the gesture
    // still leads the motion but the arrival stays monotonic.
    double velocity = isfinite(initialVelocity) ? fmin(fmax(initialVelocity, -omega), omega) : 0;
    return 1 - (1 + (omega - velocity) * elapsed) * exp(-omega * elapsed);
}

// Chrome follows how much of the display a growing card covers:
// 0 at its resting floating size, 1 when it fills the display.
static inline double MFSmallWindowMotionFullness(double scale, double restingScale,
                                                 double fullscreenScale) {
    if (!isfinite(scale) || !isfinite(restingScale) || !isfinite(fullscreenScale) ||
        fullscreenScale - restingScale <= 0.0001) return 0;
    double fullness = (scale - restingScale) / (fullscreenScale - restingScale);
    return fmin(fmax(fullness, 0), 1);
}

// The floating shadow fades out as the card becomes the screen.
static inline double MFSmallWindowMotionShadowOpacity(double fullness) {
    double f = isfinite(fullness) ? fmin(fmax(fullness, 0), 1) : 0;
    return MF_SMALL_WINDOW_MOTION_SHADOW_OPACITY * (1 - f);
}

// Content behind a card that grows toward fullscreen recedes slightly. Eased
// in, so a card that has barely grown leaves its surroundings alone.
static inline double MFSmallWindowMotionBackdropAlpha(double fullness) {
    double f = isfinite(fullness) ? fmin(fmax(fullness, 0), 1) : 0;
    return MF_SMALL_WINDOW_MOTION_BACKDROP_ALPHA * f * f * (3 - 2 * f);
}

#endif
