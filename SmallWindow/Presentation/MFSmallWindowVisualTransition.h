#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import "MFSmallWindowTransitionGeometry.h"

NS_ASSUME_NONNULL_BEGIN
// One writer for the visible pose. Gesture tracking writes progress directly;
// release settling starts at that exact pose and never restores a model endpoint.
@interface MFSmallWindowVisualTransition : NSObject
@property (nonatomic, readonly) MFSmallWindowTransitionPose currentPose;
@property (nonatomic, readonly) double progress;
@property (nonatomic, readonly, getter=isActive) BOOL active;
@property (nonatomic, readonly) NSUInteger generation;
// Velocity of the drawn card center (points per second, pose space) over the
// last two applied frames; zero when unknown.
@property (nonatomic, readonly) CGPoint currentCenterVelocity;
- (instancetype)initWithApply:(void (^)(MFSmallWindowTransitionPose pose))apply;
- (BOOL)beginFromPose:(MFSmallWindowTransitionPose)source toPose:(MFSmallWindowTransitionPose)target;
- (void)updateProgress:(double)progress;
- (void)updateTrackingTargetPose:(MFSmallWindowTransitionPose)target;
// A finger-held card: the pose at the current progress follows `source`.
- (void)updateTrackingSourcePose:(MFSmallWindowTransitionPose)source;
// Keeps the current source/target and generation. Velocity uses the original
// progress domain, including a negative velocity when returning to zero.
// Both settles share one critically damped spring (MFSmallWindowMotion.h):
// spring uses the fullscreen settle time, settle rests at `duration`.
- (void)springToProgress:(double)progress initialVelocity:(double)velocity
              completion:(nullable dispatch_block_t)completion;
- (void)settleToProgress:(double)progress duration:(NSTimeInterval)duration completion:(nullable dispatch_block_t)completion;
- (void)settleToProgress:(double)progress
                duration:(NSTimeInterval)duration
         initialVelocity:(double)initialVelocity
              completion:(nullable dispatch_block_t)completion;
- (MFSmallWindowTransitionPose)stopPreservingCurrentPose;
@end
NS_ASSUME_NONNULL_END
