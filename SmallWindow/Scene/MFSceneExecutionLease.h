#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Owns only the exact Scene's temporary execution protection. Presentation
// ownership and visual attachment deliberately live in separate objects.
@interface MFSceneExecutionLease : NSObject

@property (nonatomic, strong, readonly) id scene;
@property (nonatomic, copy, readonly) NSString *sceneIdentifier;
@property (nonatomic, copy, readonly) NSString *token;
@property (nonatomic, assign, readonly, getter=isActive) BOOL active;

- (instancetype)init NS_UNAVAILABLE;
- (nullable instancetype)initWithScene:(id)scene
                       sceneIdentifier:(NSString *)sceneIdentifier
                                 reason:(NSString *)reason
    NS_DESIGNATED_INITIALIZER;
- (BOOL)invalidateWithReason:(NSString *)reason;
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
