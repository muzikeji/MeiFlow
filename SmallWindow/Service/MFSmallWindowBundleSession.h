#import "MFSmallWindowService.h"

// One bundle's small-window session (audit D1, 2026-10-26): the worker
// instances the Router keeps per bundle are instances of this class, not of
// the root service. The role is the class: the root service is
// MFSmallWindowService, this subclass overrides the three resolvers
// (`isRootService`, `rootService`, `routingComponent`) and compiles the
// worker slices — the warm and cold bootstrap hand-offs, the Workspace
// launch gate, the fullscreen hand-off, the hand-off presenter
// normalization, the surface readiness poll, the open pipeline and its
// failure path, the underlay hand-off, the role presentation, the worker
// close, and the worker halves of lifecycle and reporting. The root keeps the
// root slices and overrides nothing here.
@interface MFSmallWindowBundleSession : MFSmallWindowService
@end
