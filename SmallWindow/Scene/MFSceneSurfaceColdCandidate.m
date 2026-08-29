#import "MFSceneSurfaceColdCandidate.h"

@implementation MFSceneSurfaceColdCandidate

- (instancetype)initWithReservationIdentifier:(NSString *)reservationIdentifier
                              bundleIdentifier:(NSString *)bundleIdentifier
                                openGeneration:(NSUInteger)openGeneration
                                         scene:(id)scene
                              nativeSourceSize:(CGSize)nativeSourceSize {
    NSParameterAssert(reservationIdentifier.length > 0);
    NSParameterAssert(bundleIdentifier.length > 0);
    NSParameterAssert(openGeneration > 0);
    NSParameterAssert(scene != nil);
    self = [super init];
    if (self != nil) {
        _reservationIdentifier = [reservationIdentifier copy];
        _bundleIdentifier = [bundleIdentifier copy];
        _openGeneration = openGeneration;
        _scene = scene;
        _nativeSourceSize = nativeSourceSize;
    }
    return self;
}

@end
