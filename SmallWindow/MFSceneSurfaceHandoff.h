#import <Foundation/Foundation.h>

@class MFSceneExecutionLease;
@class MFScenePresentationLease;

NS_ASSUME_NONNULL_BEGIN

// One make-before-break handoff. It composes presentation ownership and Scene
// execution protection without owning routing, shell geometry or App launch.
@interface MFSceneSurfaceHandoff : NSObject

@property (nonatomic, copy, readonly) NSString *identifier;
@property (nonatomic, copy, readonly) NSString *transitionIdentifier;
@property (nonatomic, strong, readonly) MFScenePresentationLease
    *presentationLease;
@property (nonatomic, strong, readonly) MFSceneExecutionLease
    *executionLease;
@property (nonatomic, assign, readonly, getter=isClaimed) BOOL claimed;
@property (nonatomic, assign, readonly, getter=isClosed) BOOL closed;
@property (nonatomic, assign, readonly) BOOL sourceOwnerReleaseObserved;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithTransitionIdentifier:(NSString *)transitionIdentifier
                            presentationLease:
                                (MFScenePresentationLease *)presentationLease
                               executionLease:
                                (MFSceneExecutionLease *)executionLease
    NS_DESIGNATED_INITIALIZER;
- (BOOL)claimForScene:(id)scene;
- (BOOL)observeSourceOwnerReleaseForScene:(id)scene;
- (void)closeWithReason:(NSString *)reason
             completion:(void (^)(NSError * _Nullable error))completion;
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
