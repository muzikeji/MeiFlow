#import <Foundation/Foundation.h>

#import "MFHostedSceneSession.h"

@class MFSmallWindowRequest;

NS_ASSUME_NONNULL_BEGIN

typedef void (^MFSceneSessionPreparationCompletion)(
    id<MFHostedSceneSession> _Nullable session,
    NSError * _Nullable error
);

@protocol MFSceneSessionProviding <NSObject>

- (void)prepareSessionForRequest:(MFSmallWindowRequest *)request
                       completion:(MFSceneSessionPreparationCompletion)completion;

@end

NS_ASSUME_NONNULL_END
