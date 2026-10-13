#import "MFSmallWindowVisualTransition.h"
#import "MFSmallWindowMotion.h"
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
@property (nonatomic, assign) double settlingInitialVelocity;
@property (nonatomic, assign) double settlingOmega;
@property (nonatomic, assign) NSUInteger settlingSequence;
@property (nonatomic, copy) dispatch_block_t completion;
@property (nonatomic, assign) MFSmallWindowTransitionPose previousAppliedPose;
@property (nonatomic, assign, readwrite) BOOL trajectoryPlaying;
@property (nonatomic, assign) CFTimeInterval previousAppliedAt, lastAppliedAt;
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
    MFSmallWindowTransitionPose previous=self.currentPose;
    self.currentPose=MFSmallWindowInterpolateTransitionPose(self.sourcePose,self.targetPose,self.progress);
    CFTimeInterval now=CACurrentMediaTime();
    if (MFSmallWindowTransitionPoseIsValid(previous) && now-self.lastAppliedAt>0.002) {
        self.previousAppliedPose=previous;self.previousAppliedAt=self.lastAppliedAt;self.lastAppliedAt=now;
    }
    [CATransaction begin];[CATransaction setDisableActions:YES];
    if(self.apply)self.apply(self.currentPose);
    [CATransaction commit];
}
- (void)updateTrackingTargetPose:(MFSmallWindowTransitionPose)target {
    if (!self.active || self.displayLink!=nil || !MFSmallWindowTransitionPoseIsValid(target)) return;
    self.targetPose=target;
}
- (void)updateTrackingSourcePose:(MFSmallWindowTransitionPose)source {
    if (!self.active || self.displayLink!=nil || !MFSmallWindowTransitionPoseIsValid(source)) return;
    self.sourcePose=source;
    [self updateProgress:self.progress];
}
- (void)settleToProgress:(double)progress duration:(NSTimeInterval)duration completion:(dispatch_block_t)completion {
    [self settleToProgress:progress duration:duration initialVelocity:0 completion:completion];
}
- (void)settleToProgress:(double)progress
                duration:(NSTimeInterval)duration
         initialVelocity:(double)initialVelocity
              completion:(dispatch_block_t)completion {
    // Every timed settle is the shared critically damped spring that comes to
    // rest at `duration`; a zero duration (Reduce Motion) lands immediately.
    [self beginSettlingToProgress:progress
                            omega:MFSmallWindowMotionOmegaForDuration(fmax(duration,0))
                  initialVelocity:initialVelocity
                       completion:completion];
}
- (void)springToProgress:(double)progress initialVelocity:(double)velocity
              completion:(dispatch_block_t)completion {
    [self beginSettlingToProgress:progress
                            omega:MFSmallWindowMotionOmegaForDuration(MF_SMALL_WINDOW_MOTION_EXPAND_DURATION)
                  initialVelocity:velocity
                       completion:completion];
}
// Velocity is in the original 0...1 path; the spring runs over the remaining
// segment, so a release with 60% left keeps its physical speed.
- (void)beginSettlingToProgress:(double)progress omega:(double)omega
                initialVelocity:(double)velocity completion:(dispatch_block_t)completion {
    if (!self.active || !isfinite(progress)) return;
    self.settlingSequence++;
    [self.displayLink invalidate];self.displayLink=nil;
    self.trajectoryPlaying=NO;
    self.completion=[completion copy];
    self.settlingSourceProgress=self.progress;
    self.settlingTargetProgress=fmin(fmax(progress,0),1);
    self.settlingOmega=omega;
    double remaining=self.settlingTargetProgress-self.settlingSourceProgress;
    self.settlingInitialVelocity=fabs(remaining)>.0001 && isfinite(velocity) ? velocity/remaining : 0;
    self.settlingStartedAt=CACurrentMediaTime();
    if (fabs(remaining)<.0001 || !isfinite(omega)) {
        [self advanceAtTimestamp:self.settlingStartedAt+1.2];return;
    }
    self.displayLink=[CADisplayLink displayLinkWithTarget:self.tickTarget selector:@selector(tick:)];
    [self.displayLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    [self publishTrajectory];
}
// The same spring, sampled until it rests (~120 Hz).
- (void)publishTrajectory {
    if (self.trajectoryHandler==nil || !isfinite(self.settlingOmega) || self.settlingOmega<=0) return;
    double duration=fmin(1.2, (8.4+fmax(0,-self.settlingInitialVelocity)/self.settlingOmega)/self.settlingOmega);
    NSUInteger steps=MAX((NSUInteger)8, (NSUInteger)ceil(duration*120));
    NSMutableArray<NSValue *> *poses=[NSMutableArray arrayWithCapacity:steps+1];
    for (NSUInteger i=0;i<=steps;i++) {
        double elapsed=duration*i/steps;
        double t=i==steps?1:MFSmallWindowMotionSpringProgress(elapsed,self.settlingInitialVelocity,self.settlingOmega);
        double progress=fmin(fmax(self.settlingSourceProgress+(self.settlingTargetProgress-self.settlingSourceProgress)*t,0),1);
        MFSmallWindowTransitionPose pose=MFSmallWindowInterpolateTransitionPose(self.sourcePose,self.targetPose,progress);
        if (!MFSmallWindowTransitionPoseIsValid(pose)) return;
        [poses addObject:[NSValue valueWithBytes:&pose objCType:@encode(MFSmallWindowTransitionPose)]];
    }
    self.trajectoryPlaying=YES;
    self.trajectoryHandler(poses,duration,self.settlingStartedAt);
}
- (void)advanceAtTimestamp:(CFTimeInterval)timestamp {
    if (!self.active) return;
    NSUInteger generation = self.generation;
    NSUInteger settlingSequence = self.settlingSequence;
    double elapsed=timestamp-self.settlingStartedAt;
    double t=MFSmallWindowMotionSpringProgress(elapsed,self.settlingInitialVelocity,self.settlingOmega);
    // Settle by remaining error rather than a fixed gesture duration. The
    // deadline bounds completion even when the run loop was suspended.
    if (1-t<MF_SMALL_WINDOW_MOTION_RESIDUAL || elapsed>=1.2) t=1;
    [self updateProgress:self.settlingSourceProgress+(self.settlingTargetProgress-self.settlingSourceProgress)*t];
    if (generation != self.generation || settlingSequence != self.settlingSequence || !self.active) return;
    if(t>=1){
        [self.displayLink invalidate];self.displayLink=nil;self.active=NO;
        if (self.trajectoryPlaying && self.trajectoryEndHandler) self.trajectoryEndHandler();
        self.trajectoryPlaying=NO;
        dispatch_block_t completion=self.completion;self.completion=nil;
        if(completion)completion();
    }
}
- (CGPoint)currentCenterVelocity {
    double dt=self.lastAppliedAt-self.previousAppliedAt;
    // Older than a few frames: the card is not moving under this driver.
    if (self.previousAppliedAt<=0 || dt<=0 || dt>0.1 || CACurrentMediaTime()-self.lastAppliedAt>0.1 ||
        !MFSmallWindowTransitionPoseIsValid(self.previousAppliedPose)) return CGPointZero;
    return CGPointMake((self.currentPose.centerX-self.previousAppliedPose.centerX)/dt,
                       (self.currentPose.centerY-self.previousAppliedPose.centerY)/dt);
}
- (void)endTrajectoryAtDrawnPose {
    if (!self.trajectoryPlaying) return;
    self.trajectoryPlaying=NO;
    if (self.trajectoryInterruptHandler==nil) return;
    MFSmallWindowTransitionPose drawn=self.trajectoryInterruptHandler();
    if (MFSmallWindowTransitionPoseIsValid(drawn)) self.currentPose=drawn;
}
- (MFSmallWindowTransitionPose)stopPreservingCurrentPose {
    [self endTrajectoryAtDrawnPose];
    [self.displayLink invalidate];self.displayLink=nil;self.completion=nil;self.active=NO;self.generation++;self.settlingSequence++;
    return self.currentPose;
}
- (void)dealloc { [_displayLink invalidate]; }
@end
