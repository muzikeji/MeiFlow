#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSDictionary<NSString *, id> *
MFABIContractMetadataSnapshot(
    NSString *className,
    NSString *selectorName,
    BOOL classMethod,
    NSString *expectedOwnerName,
    NSString *expectedTypes,
    NSUInteger expectedArgumentCount,
    NSString *expectedImageName,
    NSNumber * _Nullable expectedOffset
);

NS_ASSUME_NONNULL_END
