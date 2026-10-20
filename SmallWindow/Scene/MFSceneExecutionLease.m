#import "MFSceneExecutionLease.h"
#import "Runtime/MFLiveObjects.h"

#import "MFSceneTaskLifecycleBridge.h"

@interface MFSceneExecutionLease ()

@property (nonatomic, strong, readwrite) id scene;
@property (nonatomic, copy, readwrite) NSString *sceneIdentifier;
@property (nonatomic, copy, readwrite) NSString *token;
@property (nonatomic, assign, readwrite, getter=isActive) BOOL active;

@end

@implementation MFSceneExecutionLease
MF_LIVE_OBJECTS_TRACK(MFSceneExecutionLease)

- (instancetype)initWithScene:(id)scene
               sceneIdentifier:(NSString *)sceneIdentifier
                         reason:(NSString *)reason {
    if (scene == nil || sceneIdentifier.length == 0) {
        return nil;
    }
    NSString *token = [[MFSceneTaskLifecycleBridge sharedBridge]
        beginProtectingSceneObject:scene
                   sceneIdentifier:sceneIdentifier
                            reason:reason ?: @"scene-execution-lease"];
    if (token.length == 0) {
        return nil;
    }
    self = [super init];
    if (self != nil) {
        _scene = scene;
        _sceneIdentifier = [sceneIdentifier copy];
        _token = [token copy];
        _active = YES;
    }
    return self;
}

- (BOOL)invalidateWithReason:(NSString *)reason {
    if (!NSThread.isMainThread) {
        __block BOOL result = NO;
        dispatch_sync(dispatch_get_main_queue(), ^{
            result = [self invalidateWithReason:reason];
        });
        return result;
    }
    if (!self.active) {
        return YES;
    }
    BOOL stopped = [[MFSceneTaskLifecycleBridge sharedBridge]
        stopProtectingSceneLeaseToken:self.token
                                reason:reason ?: @"scene-execution-lease-end"];
    if (stopped) {
        self.active = NO;
        self.scene = nil;
    }
    return stopped;
}

- (NSDictionary<NSString *,id> *)diagnosticSnapshot {
    return @{
        @"active": @(self.active),
        @"sceneIdentifier": self.sceneIdentifier ?: @"",
        @"sceneToken": self.scene == nil ? @"" :
            [NSString stringWithFormat:@"%p", (__bridge void *)self.scene],
        @"leaseToken": self.token ?: @""
    };
}

@end
