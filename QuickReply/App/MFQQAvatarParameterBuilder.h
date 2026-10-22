#import <Foundation/Foundation.h>
#include <stdint.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSDictionary * _Nullable
MFQQAvatarParameterForChatType(int chatType);

FOUNDATION_EXPORT BOOL MFQQAvatarParameterMatchesBuilder(
    int chatType,
    id _Nullable parameter
);

FOUNDATION_EXPORT BOOL MFQQAvatarProviderTupleForChatType(
    int chatType,
    int64_t *typeOut,
    int64_t *sceneIDOut,
    int64_t *sizeOut,
    int64_t *shapeOut
);

NS_ASSUME_NONNULL_END
