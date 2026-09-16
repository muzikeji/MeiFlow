#import <Foundation/Foundation.h>

FOUNDATION_EXPORT NSString * const MFCameraAccessStatePath;
FOUNDATION_EXPORT BOOL MFCameraAccessStateAllows(NSDictionary *state, NSArray<NSString *> *identities, NSDate *now, BOOL ownerAlive);
@interface MFCameraAccessState : NSObject
+ (void)registerSpringBoardProvider;
+ (void)publishEntries:(NSArray<NSDictionary *> *)entries enabled:(BOOL)enabled;
+ (NSDictionary *)readState;
+ (BOOL)ownerIsAlive:(NSDictionary *)state;
@end
