#import <Foundation/Foundation.h>
extern NSString *MFTestResetRoot;
static inline NSString *jbroot(NSString *path) {
    return [MFTestResetRoot stringByAppendingPathComponent:path];
}
