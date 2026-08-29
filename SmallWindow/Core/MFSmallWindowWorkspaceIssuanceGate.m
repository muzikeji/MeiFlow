#import "MFSmallWindowWorkspaceIssuanceGate.h"

@interface MFSmallWindowWorkspaceIssuanceGate () {
    BOOL _issuanceBegan;
    BOOL _cancelled;
}
@property (nonatomic, assign, readwrite) NSUInteger generation;
@property (nonatomic, copy, readwrite) NSString *reservationIdentifier;
@end

@implementation MFSmallWindowWorkspaceIssuanceGate

- (instancetype)initWithGeneration:(NSUInteger)generation
              reservationIdentifier:(NSString *)reservationIdentifier {
    NSParameterAssert(generation > 0);
    NSParameterAssert(reservationIdentifier.length > 0);
    self = [super init];
    if (self != nil) {
        _generation = generation;
        _reservationIdentifier = [reservationIdentifier copy];
    }
    return self;
}

- (BOOL)beginIssuance {
    @synchronized (self) {
        if (_issuanceBegan || _cancelled) {
            return NO;
        }
        _issuanceBegan = YES;
        return YES;
    }
}

- (BOOL)cancelBeforeIssuance {
    @synchronized (self) {
        if (_issuanceBegan || _cancelled) {
            return NO;
        }
        _cancelled = YES;
        return YES;
    }
}

- (BOOL)isIssuanceBegan {
    @synchronized (self) {
        return _issuanceBegan;
    }
}

- (BOOL)isCancelled {
    @synchronized (self) {
        return _cancelled;
    }
}

@end
