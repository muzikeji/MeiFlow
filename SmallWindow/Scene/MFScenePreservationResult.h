#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MFScenePreservationDisposition) {
    MFScenePreservationDispositionFailed = 0,
    MFScenePreservationDispositionBackgrounded,
    MFScenePreservationDispositionWorkspaceRetained
};

// An immutable result of one completed native close transaction. Providers
// publish Backgrounded only after their native lifecycle/identity readback.
// Diagnostic dictionaries are not the business result contract.
@interface MFScenePreservationResult : NSObject
@property (nonatomic, readonly) MFScenePreservationDisposition disposition;
@property (nonatomic, strong, readonly, nullable) id scene;
@property (nonatomic, strong, readonly, nullable) id sceneHandle;
@property (nonatomic, strong, readonly, nullable) id clientProcess;
@property (nonatomic, readonly) BOOL backgroundCommitted;
+ (instancetype)resultWithDisposition:(MFScenePreservationDisposition)disposition
                               scene:(nullable id)scene
                              handle:(nullable id)handle
                       clientProcess:(nullable id)clientProcess;
- (BOOL)matchesScene:(id)scene sceneHandle:(id)handle clientProcess:(id)clientProcess;
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;
@end

NS_ASSUME_NONNULL_END
