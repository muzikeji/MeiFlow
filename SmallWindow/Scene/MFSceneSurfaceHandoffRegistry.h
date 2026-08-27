#import <Foundation/Foundation.h>

@class MFSceneSurfaceHandoff;

NS_ASSUME_NONNULL_BEGIN

typedef void (^MFSceneSurfaceHandoffClaimCompletion)(
    MFSceneSurfaceHandoff * _Nullable handoff,
    NSError * _Nullable error
);

// Main-thread one-shot rendezvous between the system owner hook and the Scene
// provider. It does not create, activate, attach or close a presentation.
@interface MFSceneSurfaceHandoffRegistry : NSObject

+ (instancetype)sharedRegistry;
- (BOOL)hasPendingClaimForScene:(id)scene;
- (BOOL)publishHandoff:(MFSceneSurfaceHandoff *)handoff;
- (void)claimHandoffForScene:(id)scene
                     timeout:(NSTimeInterval)timeout
                  completion:(MFSceneSurfaceHandoffClaimCompletion)completion;
- (void)discardHandoff:(MFSceneSurfaceHandoff *)handoff
                 reason:(NSString *)reason;
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
