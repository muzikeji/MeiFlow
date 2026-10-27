// The strict read-only object getter of Runtime/MFPrivateABI.h (audit R22),
// the one gate every notification / Scene read of a private object goes
// through: it calls only a method whose raw type encoding starts with '@' and
// that takes no argument, reads an exception as nil, and the Class-accepting
// variant admits '#' as well.
#import <Foundation/Foundation.h>
#include <assert.h>
#import "Runtime/MFPrivateABI.h"

@interface MFGetterProbe : NSObject
@end
@implementation MFGetterProbe
- (id)object { return @"object"; }
- (Class)klass { return NSString.class; }
- (id)withArgument:(id)argument { return argument; }
- (NSInteger)number { return 7; }
- (void)nothing {}
- (id)raising { [NSException raise:@"MFGetterProbe" format:@"boom"]; return nil; }
- (NSString *)string { return @"typed"; }
@end

int main(void) {
    @autoreleasepool {
        MFGetterProbe *probe = [MFGetterProbe new];
        assert([MFPrivateABIObjectGetter(probe, @"object") isEqual:@"object"] && "an argument-less object getter is read");
        assert([MFPrivateABIObjectGetter(probe, @"string") isEqual:@"typed"] && "a typed object return is still '@'");
        assert(MFPrivateABIObjectGetter(probe, @"klass") == nil && "a Class return is refused by the strict getter");
        assert(MFPrivateABIObjectGetter(probe, @"withArgument:") == nil && "a method taking an argument is refused");
        assert(MFPrivateABIObjectGetter(probe, @"number") == nil && "a scalar return is refused");
        assert(MFPrivateABIObjectGetter(probe, @"nothing") == nil && "a void method is refused");
        assert(MFPrivateABIObjectGetter(probe, @"missing") == nil && "an unknown selector reads as nil");
        assert(MFPrivateABIObjectGetter(probe, @"raising") == nil && "an exception reads as nil");
        MFGetterProbe *none = nil;
        assert(MFPrivateABIObjectGetter(none, @"object") == nil && "no object, no read");
        assert(MFPrivateABIObjectGetter(probe, @"") == nil && "no selector name, no read");
        assert(MFPrivateABIObjectForSelector(probe, NULL) == nil && "no selector, no read");
        assert(MFPrivateABIObjectOrClassGetter(probe, @"klass") == NSString.class && "the Class-accepting variant admits '#'");
        assert([MFPrivateABIObjectOrClassGetter(probe, @"object") isEqual:@"object"] && "and '@'");
        assert(MFPrivateABIObjectOrClassGetter(probe, @"number") == nil && MFPrivateABIObjectOrClassGetter(probe, @"withArgument:") == nil &&
               "but no scalar and no argument");
    }
    printf("PASS private ABI object getter: '@' and no argument only, Class refused unless asked for, exceptions and unknown selectors read as nil\n");
    return 0;
}
