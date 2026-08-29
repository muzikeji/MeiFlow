#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Immutable, process-local value handed from the SpringBoard owner observer to
// the bundle worker. It intentionally carries no Presenter or activation block.
@interface MFSceneSurfaceColdCandidate : NSObject

@property (nonatomic, copy, readonly) NSString *reservationIdentifier;
@property (nonatomic, copy, readonly) NSString *bundleIdentifier;
@property (nonatomic, assign, readonly) NSUInteger openGeneration;
@property (nonatomic, strong, readonly) id scene;
@property (nonatomic, assign, readonly) CGSize nativeSourceSize;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithReservationIdentifier:(NSString *)reservationIdentifier
                              bundleIdentifier:(NSString *)bundleIdentifier
                                openGeneration:(NSUInteger)openGeneration
                                         scene:(id)scene
                              nativeSourceSize:(CGSize)nativeSourceSize
    NS_DESIGNATED_INITIALIZER;

@end

NS_ASSUME_NONNULL_END
