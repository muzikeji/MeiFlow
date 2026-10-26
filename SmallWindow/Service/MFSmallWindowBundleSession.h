#import "MFSmallWindowService.h"

// One bundle's small-window session (audit D1, first step, 2026-10-26): the
// worker instances the Router keeps per bundle are instances of this class,
// not of the root service. Its compile unit carries the worker-only slices
// (the warm and cold bootstrap hand-offs, the Workspace launch gate, the
// fullscreen hand-off, the hand-off presenter normalization and the surface
// readiness poll); the root service keeps the root slices and, for now, the
// five worker slices that still branch on `routerMode` (open pipeline, open
// failure, underlay hand-off, role presentation, close). `routerMode` is NO
// here by construction.
@interface MFSmallWindowBundleSession : MFSmallWindowService
@end
