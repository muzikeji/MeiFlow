#import <Foundation/Foundation.h>

// Read-only event probes. Never opens URLs, requests camera permission, changes
// capture configuration, replaces delegates, or captures image/audio buffers.
@interface MFAppLifecycleDiagnostics : NSObject
+ (void)start;
@end
