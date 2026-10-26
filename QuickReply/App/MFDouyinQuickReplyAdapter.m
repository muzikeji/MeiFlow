#import "MFDouyinQuickReplyAdapter.h"
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <CommonCrypto/CommonDigest.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <string.h>
#include <limits.h>
#include <math.h>
#import <ptrauth.h>
#import <substrate.h>
// The runtime's private header brings the shared imports; this unit adds only its own extension.
#import "MFPlatformQuickReplyRuntime+Private.h"
#import "MFDouyinQuickReplyAdapter+Private.h"

@implementation MFDouyinQuickReplyAdapter

- (instancetype)initWithRuntime:(MFPlatformQuickReplyRuntime *)runtime {
    self = [super init];
    if (self != nil) {
        _runtime = runtime;
        _douyinInventoryRefreshState =
            MFDouyinInventoryRefreshStateInitial();
    }
    return self;
}

#include "MFDouyinQuickReplyAdapter.inc"
#include "MFDouyinQuickReplyAdapter+Selection.inc"
#include "MFDouyinQuickReplyAdapter+Live.inc"

@end
