#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

@class MFSceneSurfaceHandoff;
@class MFSceneSurfaceColdCandidate;

NS_ASSUME_NONNULL_BEGIN

typedef void (^MFSceneSurfaceHandoffClaimCompletion)(
    MFSceneSurfaceHandoff * _Nullable handoff,
    NSError * _Nullable error
);
typedef void (^MFSceneSurfaceHandoffSourceOfferHandler)(
    NSString *reservationIdentifier
);
typedef void (^MFSceneSurfaceColdCandidateHandler)(
    MFSceneSurfaceColdCandidate *candidate
);

// Main-thread one-shot rendezvous between the system owner hook and the Scene
// provider. It does not create, activate, attach or close a presentation.
@interface MFSceneSurfaceHandoffRegistry : NSObject

+ (instancetype)sharedRegistry;
- (nullable NSString *)pendingColdReservationBundleIdentifier;
- (NSInteger)pendingColdReservationTargetAspectValue;
- (BOOL)hasPendingClaimForScene:(id)scene;
- (nullable NSString *)reserveHandoffForScene:(id)scene
                                       timeout:(NSTimeInterval)timeout
                            sourceOfferHandler:
        (nullable MFSceneSurfaceHandoffSourceOfferHandler)sourceOfferHandler;
- (BOOL)offerAssignmentSourceForReservedScene:(id)scene
                                    activation:(dispatch_block_t)activation;
- (nullable NSString *)reserveColdHandoffForBundleIdentifier:
        (NSString *)bundleIdentifier
                                                   openGeneration:
        (NSUInteger)openGeneration
                                                 targetAspectValue:
        (NSInteger)targetAspectValue
                                                           timeout:
        (NSTimeInterval)timeout
                                                  candidateHandler:
        (MFSceneSurfaceColdCandidateHandler)candidateHandler;
- (BOOL)offerAssignmentSourceForColdScene:(id)scene
                         bundleIdentifier:(NSString *)bundleIdentifier
                         nativeSourceSize:(CGSize)nativeSourceSize
                               activation:(dispatch_block_t)activation;
- (BOOL)bindColdReservationIdentifier:(NSString *)identifier
                                scene:(id)scene
                     bundleIdentifier:(NSString *)bundleIdentifier
                       openGeneration:(NSUInteger)openGeneration;
- (void)cancelReservationIdentifier:(NSString *)identifier
                              reason:(NSString *)reason;
- (BOOL)publishHandoff:(MFSceneSurfaceHandoff *)handoff;
- (void)claimHandoffForScene:(id)scene
                     timeout:(NSTimeInterval)timeout
                  completion:(MFSceneSurfaceHandoffClaimCompletion)completion;
- (void)discardHandoff:(MFSceneSurfaceHandoff *)handoff
                 reason:(NSString *)reason;
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
