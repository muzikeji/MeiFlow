#import <Foundation/Foundation.h>

FOUNDATION_EXPORT NSString * const MFCameraAccessStatePath;
FOUNDATION_EXPORT BOOL MFCameraAccessStateAllows(NSDictionary *state, NSArray<NSString *> *identities, NSDate *now, BOOL ownerAlive);
@interface MFCameraAccessState : NSObject
+ (void)registerSpringBoardProvider;
+ (void)publishEntries:(NSArray<NSDictionary *> *)entries enabled:(BOOL)enabled;
+ (NSDictionary *)readState;
+ (BOOL)ownerIsAlive:(NSDictionary *)state;
// mediaserverd's shortcut before the live request. NO only when SpringBoard's
// latest publication is known to grant no App (empty or disabled scope), the
// same answer the request would give; YES when it may grant, and whenever the
// hint cannot be read, so the live request (with its liveness check) decides.
+ (BOOL)scopeMayGrant;
// The raw hint: NO when it cannot be read; otherwise the generation of the
// publication that may grant (0 when the latest publication grants nobody).
+ (BOOL)scopeHintState:(uint64_t *)state;
// Whether the publishing SpringBoard (ownerPID of a reply) still exists,
// without any IPC. A missing or malformed ownerPID is NO.
+ (BOOL)ownerProcessExists:(NSDictionary *)state;
@end
