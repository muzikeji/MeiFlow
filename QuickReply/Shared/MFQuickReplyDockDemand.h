#import <Foundation/Foundation.h>
#import "MFQuickReplyPlatform.h"

NS_ASSUME_NONNULL_BEGIN

// Whether SpringBoard currently hosts a session Dock for a platform
// (2026-11-25 audit B39). SpringBoard publishes it as a notify(3) state when a
// Dock host attaches or detaches; the platform's App reads it to decide
// whether a list event is worth an enumeration and a full publication.
// Measured on a device (WeChat, 217 conversations): one publication costs
// about 0.38 s of the App's main thread and 0.1 s of SpringBoard's.
//
// A name nobody published reads as active, so an App next to a SpringBoard
// that never published keeps publishing on every event as before.

/// SpringBoard: a Dock host attached (YES) or the last one detached (NO).
FOUNDATION_EXPORT void MFQuickReplyDockDemandPublish(MFQuickReplyPlatform platform, BOOL active);
/// SpringBoard start: no Dock is hosted yet for any platform.
FOUNDATION_EXPORT void MFQuickReplyDockDemandResetAll(void);
/// App: YES while a Dock host is attached, and when nothing was published.
FOUNDATION_EXPORT BOOL MFQuickReplyDockDemandIsActive(MFQuickReplyPlatform platform);
/// App: `handler` runs on the main queue each time the state is published.
FOUNDATION_EXPORT void MFQuickReplyDockDemandObserve(MFQuickReplyPlatform platform, dispatch_block_t handler);

/// The two primitives on an explicit name (the platform functions use these).
FOUNDATION_EXPORT void MFQuickReplyDockDemandPublishForName(const char * _Nullable name, BOOL active);
FOUNDATION_EXPORT BOOL MFQuickReplyDockDemandStateForName(const char * _Nullable name, BOOL * _Nullable published);

NS_ASSUME_NONNULL_END
