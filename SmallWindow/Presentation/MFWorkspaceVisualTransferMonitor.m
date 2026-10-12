#import "MFWorkspaceVisualTransferMonitor.h"
#import <QuartzCore/QuartzCore.h>

@interface MFWorkspaceVisualTransferTick : NSObject
@property (nonatomic, weak) MFWorkspaceVisualTransferMonitor *owner;
- (void)tick:(CADisplayLink *)link;
@end
@interface MFWorkspaceVisualTransferMonitor ()
@property (nonatomic, strong) CADisplayLink *link;
@property (nonatomic, copy) BOOL (^evaluate)(void);
@property (nonatomic, assign) NSTimeInterval deadline;
- (void)sample;
@end
@implementation MFWorkspaceVisualTransferTick
- (void)tick:(CADisplayLink *)link {
    MFWorkspaceVisualTransferMonitor *owner = self.owner;
    if (owner) [owner sample]; else [link invalidate];
}
@end
@implementation MFWorkspaceVisualTransferMonitor
- (instancetype)initWithDeadline:(NSTimeInterval)deadline evaluate:(BOOL (^)(void))evaluate {
    NSAssert(NSThread.isMainThread, @"Visual observation is main-thread serialized.");
    if (!(self = [super init])) return nil;
    _deadline = deadline;
    _evaluate = [evaluate copy];
    MFWorkspaceVisualTransferTick *target = [MFWorkspaceVisualTransferTick new];
    target.owner = self;
    _link = [CADisplayLink displayLinkWithTarget:target selector:@selector(tick:)];
    _link.preferredFramesPerSecond = 60;
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    return self;
}
- (void)sample {
    BOOL (^evaluate)(void) = self.evaluate;
    if (!evaluate || NSProcessInfo.processInfo.systemUptime >= self.deadline) {
        [self invalidate]; return;
    }
    @try { if (evaluate()) [self invalidate]; }
    @catch (NSException *exception) {
        NSLog(@"[MeiFlow] fullscreen-visual-monitor-v353 exception=%@", exception.name);
        [self invalidate];
    }
}
- (void)invalidate { [self.link invalidate]; self.link = nil; self.evaluate = nil; }
- (void)dealloc { [_link invalidate]; }
@end
