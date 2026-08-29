#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Thread-safe one-shot boundary between a main-thread Bootstrap reservation
// and its serial Workspace queue block. Cancellation and issuance race once;
// exactly one side can win.
@interface MFSmallWindowWorkspaceIssuanceGate : NSObject

@property (nonatomic, assign, readonly) NSUInteger generation;
@property (nonatomic, copy, readonly) NSString *reservationIdentifier;
@property (nonatomic, assign, readonly, getter=isIssuanceBegan)
    BOOL issuanceBegan;
@property (nonatomic, assign, readonly, getter=isCancelled) BOOL cancelled;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithGeneration:(NSUInteger)generation
              reservationIdentifier:(NSString *)reservationIdentifier
    NS_DESIGNATED_INITIALIZER;
- (BOOL)beginIssuance;
- (BOOL)cancelBeforeIssuance;

@end

NS_ASSUME_NONNULL_END
