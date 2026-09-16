#import "MFSmallWindowVisualTransition.h"
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#include <math.h>

@class MFSmallWindowVisualTransition;
@interface MFVisualTransitionTickTarget : NSObject
@property (nonatomic, weak) MFSmallWindowVisualTransition *owner;
- (void)tick:(CADisplayLink *)link;
@end

@interface MFSmallWindowVisualTransition ()
@property (nonatomic, copy) void (^apply)(MFSmallWindowTransitionPose);
@property (nonatomic, assign) MFSmallWindowTransitionPose sourcePose, targetPose;
@property (nonatomic, assign, readwrite) MFSmallWindowTransitionPose currentPose;
@property (nonatomic, assign, readwrite) double progress;
@property (nonatomic, assign, readwrite, getter=isActive) BOOL active;
@property (nonatomic, assign, readwrite) NSUInteger generation;
@property (nonatomic, strong) CADisplayLink *displayLink;
@property (nonatomic, strong) MFVisualTransitionTickTarget *tickTarget;
@property (nonatomic, assign) CFTimeInterval settlingStartedAt;
@property (nonatomic, assign) double settlingSourceProgress, settlingTargetProgress;
@property (nonatomic, assign) NSTimeInterval settlingDuration;
@property (nonatomic, assign) double settlingInitialVelocity;
@property (nonatomic, assign) BOOL springSettling;
@property (nonatomic, assign) NSUInteger settlingSequence;
@property (nonatomic, copy) dispatch_block_t completion;
- (void)advanceAtTimestamp:(CFTimeInterval)timestamp;
@end
@implementation MFVisualTransitionTickTarget
- (void)tick:(CADisplayLink *)link { [self.owner advanceAtTimestamp:link.timestamp]; }
@end
@implementation MFSmallWindowVisualTransition
- (instancetype)initWithApply:(void (^)(MFSmallWindowTransitionPose))apply {
    self=[super init];if(self){_apply=[apply copy];_tickTarget=[MFVisualTransitionTickTarget new];_tickTarget.owner=self;}return self;
}
- (BOOL)beginFromPose:(MFSmallWindowTransitionPose)source toPose:(MFSmallWindowTransitionPose)target {
    NSAssert(NSThread.isMainThread,@"Visual transitions run on main.");
    if (!MFSmallWindowTransitionPoseIsValid(source)||!MFSmallWindowTransitionPoseIsValid(target)) return NO;
    [self stopPreservingCurrentPose];self.sourcePose=source;self.targetPose=target;self.active=YES;
    [self updateProgress:0];return YES;
}
- (void)updateProgress:(double)progress {
    if(!self.active||!isfinite(progress))return;
    self.progress=fmin(fmax(progress,0),1);
    self.currentPose=MFSmallWindowInterpolateTransitionPose(self.sourcePose,self.targetPose,self.progress);
    [CATransaction begin];[CATransaction setDisableActions:YES];
    if(self.apply)self.apply(self.currentPose);
    [CATransaction commit];
}
- (void)updateTrackingTargetPose:(MFSmallWindowTransitionPose)target {
    if (!self.active || self.displayLink!=nil || !MFSmallWindowTransitionPoseIsValid(target)) return;
    self.targetPose=target;
}
- (void)settleToProgress:(double)progress duration:(NSTimeInterval)duration completion:(dispatch_block_t)completion {
    [self settleToProgress:progress duration:duration initialVelocity:0 completion:completion];
}
- (void)settleToProgress:(double)progress
                duration:(NSTimeInterval)duration
         initialVelocity:(double)initialVelocity
              completion:(dispatch_block_t)completion {
    [self.displayLink invalidate];self.displayLink=nil;
    if(!self.active||!isfinite(progress))return;
    self.settlingSequence++;
    self.springSettling=NO;
    self.completion=[completion copy];self.settlingSourceProgress=self.progress;
    self.settlingTargetProgress=fmin(fmax(progress,0),1);self.settlingDuration=fmax(duration,0);
    self.settlingInitialVelocity=isfinite(initialVelocity) ? initialVelocity : 0;
    self.settlingStartedAt=CACurrentMediaTime();
    if(duration<=0){[self advanceAtTimestamp:self.settlingStartedAt+1];return;}
    self.displayLink=[CADisplayLink displayLinkWithTarget:self.tickTarget selector:@selector(tick:)];
    [self.displayLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}
- (void)springToProgress:(double)progress initialVelocity:(double)velocity
              completion:(dispatch_block_t)completion {
    if (!self.active || !isfinite(progress)) return;
    self.settlingSequence++;
    [self.displayLink invalidate];self.displayLink=nil;
    self.springSettling=YES;
    self.completion=[completion copy];
    self.settlingSourceProgress=self.progress;
    self.settlingTargetProgress=fmin(fmax(progress,0),1);
    double remaining=self.settlingTargetProgress-self.settlingSourceProgress;
    self.settlingInitialVelocity=fabs(remaining)>.0001 && isfinite(velocity) ? velocity/remaining : 0;
    self.settlingStartedAt=CACurrentMediaTime();
    if (fabs(remaining)<.0001) {
        [self advanceAtTimestamp:self.settlingStartedAt+1.2];return;
    }
    self.displayLink=[CADisplayLink displayLinkWithTarget:self.tickTarget selector:@selector(tick:)];
    [self.displayLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}
- (void)advanceAtTimestamp:(CFTimeInterval)timestamp {
    if (!self.active) return;
    NSUInteger generation = self.generation;
    NSUInteger settlingSequence = self.settlingSequence;
    double elapsed=timestamp-self.settlingStartedAt;
    double t=self.springSettling ? MFSmallWindowTransitionSpringProgress(elapsed,self.settlingInitialVelocity) :
        MFSmallWindowTransitionSettlingProgressWithVelocity(elapsed,self.settlingDuration,self.settlingInitialVelocity);
    // Settle by remaining error rather than a fixed gesture duration. The
    // deadline bounds completion even when the run loop was suspended.
    if (self.springSettling && (1-t<.0005 || elapsed>=1.2)) t=1;
    [self updateProgress:self.settlingSourceProgress+(self.settlingTargetProgress-self.settlingSourceProgress)*t];
    if (generation != self.generation || settlingSequence != self.settlingSequence || !self.active) return;
    if(t>=1){
        [self.displayLink invalidate];self.displayLink=nil;self.active=NO;
        dispatch_block_t completion=self.completion;self.completion=nil;
        if(completion)completion();
    }
}
- (MFSmallWindowTransitionPose)stopPreservingCurrentPose {
    [self.displayLink invalidate];self.displayLink=nil;self.completion=nil;self.active=NO;self.generation++;self.settlingSequence++;
    return self.currentPose;
}
- (void)dealloc { [_displayLink invalidate]; }
@end
