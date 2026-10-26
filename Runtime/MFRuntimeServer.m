#import "MFRuntimeServer.h"
#import "MFInterprocessBridgeCore.h"

@implementation MFRuntimeServer

+ (BOOL)start {
    return [MFInterprocessBridgeCore startServer];
}

@end
