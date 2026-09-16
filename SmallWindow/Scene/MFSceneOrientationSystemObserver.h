#import <Foundation/Foundation.h>

// SpringBoard service startup only. Observes native per-Scene direction events;
// it does not create participants, change settings, or activate a workspace.
FOUNDATION_EXPORT void MFSceneOrientationSystemObserverStart(void);
FOUNDATION_EXPORT NSDictionary<NSString *, id> *
    MFSceneOrientationSystemObserverDiagnosticSnapshot(void);
