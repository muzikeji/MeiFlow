#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Owns one already-activated system presenter and its native presentation
// view. It never starts/stops Scene execution and never mutates geometry.
@interface MFScenePresentationLease : NSObject

@property (nonatomic, strong, readonly) id scene;
@property (nonatomic, strong, readonly) id presenter;
@property (nonatomic, strong, readonly) UIView *presentationView;
@property (nonatomic, assign, readonly) uint32_t contextIdentifier;
@property (nonatomic, assign, readonly, getter=isActive) BOOL active;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithScene:(id)scene
                     presenter:(id)presenter
              presentationView:(UIView *)presentationView
             contextIdentifier:(uint32_t)contextIdentifier
    NS_DESIGNATED_INITIALIZER;
- (BOOL)invalidateWithError:(NSError * _Nullable * _Nullable)error;
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
