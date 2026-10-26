#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// The SpringBoard side of the global IPC port as a Runtime-owned lifecycle
/// (2026-10-12 plan M1, audit D4 follow-up): the composition root starts the
/// server here instead of through the barrage bridge, which is one client of
/// the port, not its owner. The port, its run-loop source and the per-family
/// state objects stay inside MFInterprocessBridgeCore; the handler registry
/// (audit D4) dispatches the 8 messages.
@interface MFRuntimeServer : NSObject

/// Creates the local CFMessagePort on the main run loop once; YES when the
/// server is running after the call.
+ (BOOL)start;

@end

NS_ASSUME_NONNULL_END
