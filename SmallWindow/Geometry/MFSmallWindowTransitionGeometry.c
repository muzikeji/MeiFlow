#include "MFSmallWindowTransitionGeometry.h"
#include <math.h>

bool MFSmallWindowTransitionPoseIsValid(MFSmallWindowTransitionPose p) {
    return isfinite(p.centerX) && isfinite(p.centerY) && isfinite(p.scale) &&
        p.scale > 0 && isfinite(p.rotation) && isfinite(p.cornerRadius) &&
        p.cornerRadius >= 0 && isfinite(p.alpha) && p.alpha >= 0 && p.alpha <= 1;
}

MFSmallWindowTransitionPose MFSmallWindowInterpolateTransitionPose(
    MFSmallWindowTransitionPose a, MFSmallWindowTransitionPose b, double p) {
    if (!MFSmallWindowTransitionPoseIsValid(a) || !MFSmallWindowTransitionPoseIsValid(b) || !isfinite(p))
        return (MFSmallWindowTransitionPose){0};
    if (p <= 0) return a;
    if (p >= 1) return b;
    double angle = atan2(sin(b.rotation - a.rotation), cos(b.rotation - a.rotation));
    // The turn (shortest way round) is done well before the growth: a card
    // that fills the screen while still a few degrees off shows the screen's
    // corners, and a spring's tail spends its last tenth there.
    double turn = 1 - (1-p)*(1-p)*(1-p);
    return (MFSmallWindowTransitionPose){
        a.centerX + (b.centerX-a.centerX)*p,
        a.centerY + (b.centerY-a.centerY)*p,
        a.scale + (b.scale-a.scale)*p,
        a.rotation + angle*turn,
        a.cornerRadius + (b.cornerRadius-a.cornerRadius)*p,
        a.alpha + (b.alpha-a.alpha)*p
    };
}

MFSmallWindowTransitionCard MFSmallWindowTransitionCardForPose(MFSmallWindowTransitionPose pose,
    double cardOffsetX, double cardOffsetY, double cardWidth) {
    if (!MFSmallWindowTransitionPoseIsValid(pose) || !isfinite(cardOffsetX) || !isfinite(cardOffsetY) ||
        !isfinite(cardWidth) || cardWidth <= 0) return (MFSmallWindowTransitionCard){0};
    double c = cos(pose.rotation) * pose.scale, s = sin(pose.rotation) * pose.scale;
    return (MFSmallWindowTransitionCard){
        pose.centerX + c * cardOffsetX - s * cardOffsetY,
        pose.centerY + s * cardOffsetX + c * cardOffsetY,
        cardWidth * pose.scale, pose.rotation, pose.cornerRadius * pose.scale
    };
}

bool MFSmallWindowTransitionCardIsValid(MFSmallWindowTransitionCard card) {
    return isfinite(card.centerX) && isfinite(card.centerY) && isfinite(card.width) && card.width > 1 &&
        isfinite(card.rotation) && isfinite(card.visibleRadius) && card.visibleRadius >= 0;
}

double MFSmallWindowTransitionSettlingProgress(double elapsed, double duration) {
    if (!isfinite(elapsed) || !isfinite(duration) || elapsed <= 0) return 0;
    if (duration <= 0 || elapsed >= duration) return 1;
    double remaining = 1 - elapsed/duration;
    return 1 - remaining*remaining*remaining;
}

double MFSmallWindowTransitionSettlingProgressWithVelocity(
    double elapsed, double duration, double initialVelocity) {
    double base = MFSmallWindowTransitionSettlingProgress(elapsed, duration);
    if (base <= 0 || base >= 1 || !isfinite(initialVelocity)) return base;
    double t = fmin(fmax(elapsed / duration, 0), 1);
    double velocity = fmin(fmax(initialVelocity * duration, -1), 1);
    double value = base + velocity * t * (1 - t) * 0.5;
    return fmin(fmax(value, 0), 1);
}

double MFSmallWindowInteractiveProgress(double directedTranslation,
                                        double directedVelocity,
                                        double distance) {
    if (!isfinite(directedTranslation) || !isfinite(directedVelocity) ||
        !isfinite(distance) || distance <= 0) {
        return 0;
    }
    double projected = directedTranslation + directedVelocity * 0.08;
    double raw = fmin(fmax(projected / distance, 0), 1);
    // Smoothstep keeps the preview continuous at both ends while giving the
    // middle of the drag a perceptible acceleration/deceleration.
    return raw * raw * (3 - 2 * raw);
}

double MFSmallWindowInteractiveTrackingProgress(double directedTranslation,
                                                double distance) {
    if (!isfinite(directedTranslation) || !isfinite(distance) || distance <= 0) {
        return 0;
    }
    return fmin(fmax(directedTranslation / distance, 0), 1);
}

double MFSmallWindowInteractiveTravelDistance(MFSmallWindowTransitionPose source,
    MFSmallWindowTransitionPose target, double grabX, double grabY, double axisLength) {
    if (!MFSmallWindowTransitionPoseIsValid(source) || !MFSmallWindowTransitionPoseIsValid(target) ||
        !isfinite(grabX) || !isfinite(grabY) || !isfinite(axisLength) || axisLength<=0) return 0;
    double sx=source.centerX+source.scale*(cos(source.rotation)*grabX-sin(source.rotation)*grabY);
    double sy=source.centerY+source.scale*(sin(source.rotation)*grabX+cos(source.rotation)*grabY);
    double tx=target.centerX+target.scale*(cos(target.rotation)*grabX-sin(target.rotation)*grabY);
    double ty=target.centerY+target.scale*(sin(target.rotation)*grabX+cos(target.rotation)*grabY);
    // A nearby saved Mini anchor must not make a small drag complete the whole
    // transform. The floor and reachability cap scale with the gesture axis.
    return fmin(fmax(hypot(tx-sx,ty-sy),axisLength*.25),axisLength*.75);
}

bool MFSmallWindowInteractiveShouldFinish(double translation, double velocity, double distance) {
    if (!isfinite(translation) || !isfinite(velocity) || !isfinite(distance) || distance<=0) return false;
    // Prediction chooses the release destination only; it never advances the
    // pose while the finger is down. A tiny accidental flick cannot commit.
    return translation/distance>=.12 && (translation+velocity*.12)/distance>=.5;
}

double MFSmallWindowTransitionSpringProgress(double elapsed, double initialVelocity) {
    if (!isfinite(elapsed) || elapsed<=0) return 0;
    const double omega=16.0;
    double velocity=isfinite(initialVelocity) ? fmin(fmax(initialVelocity,-omega),omega) : 0;
    double value=1-(1+(omega-velocity)*elapsed)*exp(-omega*elapsed);
    // Negative local progress preserves initial motion away from the chosen
    // destination. The driver bounds the resulting original-path progress.
    return value;
}

bool MFSmallWindowTransitionPoseMatches(MFSmallWindowTransitionPose current, MFSmallWindowTransitionPose target) {
    return MFSmallWindowTransitionPoseIsValid(current) && MFSmallWindowTransitionPoseIsValid(target) &&
        fabs(current.centerX-target.centerX)<1.0 && fabs(current.centerY-target.centerY)<1.0 &&
        fabs(current.scale-target.scale)<0.001 && fabs(remainder(current.rotation-target.rotation,2.0*M_PI))<0.001 &&
        fabs(current.cornerRadius-target.cornerRadius)<0.1 && fabs(current.alpha-target.alpha)<0.01;
}
