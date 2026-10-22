#import <Foundation/Foundation.h>

@class MFSmallWindowService;

// The composition root of the small-window service (audit D20): registers the
// notification observers, installs the task-bridge / workspace-route / owner
// hooks, sets the launcher handlers and starts the launcher, in the order
// `MFSmallWindowService start` always used. Every callback is one line that
// hands the event to a service method; no policy lives here.
@interface MFSmallWindowComposition : NSObject

+ (void)installForService:(MFSmallWindowService *)service;

@end
