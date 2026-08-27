#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// One record owns only the SpringBoard-side objects needed to resume the
// system Scene for a bundle. Dropping a record releases MeiFlow's references;
// it never destroys the system Scene.
@interface MFApplicationLifecycleRecord : NSObject

@property (nonatomic, copy, readonly) NSString *bundleIdentifier;
@property (nonatomic, copy, nullable) NSString *sceneIdentifier;
@property (nonatomic, strong, nullable) id application;
@property (nonatomic, strong, nullable) id mainDisplaySceneManager;
@property (nonatomic, strong, nullable) id displayIdentity;
@property (nonatomic, strong, nullable) id sceneEntity;
@property (nonatomic, strong, nullable) id sceneHandle;
@property (nonatomic, strong) NSDate *lastUsedAt;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithBundleIdentifier:(NSString *)bundleIdentifier
    NS_DESIGNATED_INITIALIZER;

@end

@interface MFApplicationLifecycleStore : NSObject

@property (nonatomic, assign, readonly) NSUInteger capacity;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithCapacity:(NSUInteger)capacity
    NS_DESIGNATED_INITIALIZER;
- (nullable MFApplicationLifecycleRecord *)recordForBundleIdentifier:
    (NSString *)bundleIdentifier;
- (void)setRecord:(MFApplicationLifecycleRecord *)record;
- (void)removeRecordForBundleIdentifier:(NSString *)bundleIdentifier;
- (NSArray<NSDictionary<NSString *, id> *> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
