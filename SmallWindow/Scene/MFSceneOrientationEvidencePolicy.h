#ifndef MF_SCENE_ORIENTATION_EVIDENCE_POLICY_H
#define MF_SCENE_ORIENTATION_EVIDENCE_POLICY_H

#include <stdbool.h>

typedef struct {
    bool exactPrepare;
    bool prepareOnMainThread;
    bool transitionIdentifierPresent;
    bool fromHomeScreen;
    bool toApplication;
    bool frontmostApplication;
    bool targetBundlePresent;
    bool targetLandscapeConstrained;
    bool displayPortraitAtPrepare;
    bool duplicateRendezvous;
    double intervalSeconds;
} MFSceneOrientationEvidenceRendezvousInputs;

bool MFSceneOrientationEvidenceRendezvousAllowed(
    MFSceneOrientationEvidenceRendezvousInputs inputs,
    double maximumIntervalSeconds
);

#endif
