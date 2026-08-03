#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MFSceneHostPrototypeStrategy) {
    MFSceneHostPrototypeStrategyUnavailable = 0,
    MFSceneHostPrototypeStrategyLegacyInitializer,
    MFSceneHostPrototypeStrategyDebugInitializer
};

FOUNDATION_EXPORT NSString *MFSceneHostPrototypeStrategyName(
    MFSceneHostPrototypeStrategy strategy
);

@interface MFSmallWindowRuntimeCapabilities : NSObject

@property (nonatomic, assign, readonly) MFSceneHostPrototypeStrategy prototypeStrategy;
@property (nonatomic, assign, readonly) BOOL hasSceneManagerPath;
@property (nonatomic, assign, readonly) BOOL hasApplicationLookupPath;
@property (nonatomic, assign, readonly) BOOL hasSceneLayerHostPath;
@property (nonatomic, assign, readonly) BOOL hasRunningBoardAssertionSymbols;
@property (nonatomic, copy, readonly) NSDictionary<NSString *, NSDictionary<NSString *, id> *> *symbols;

+ (instancetype)captureCurrentRuntime;
- (NSDictionary<NSString *, id> *)propertyListRepresentation;

@end

NS_ASSUME_NONNULL_END
