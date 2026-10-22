#import "MFPrivateABI.h"
#import "MFVerboseLogging.h"

#import <objc/runtime.h>

// The process-wide record of hook installations (audit D17). Every
// MFPrivateABIInstallHook call lands here; the verbose presentation ABI
// snapshot writes the table out.
static NSMutableArray<NSDictionary<NSString *, id> *> *MFPrivateABIHookTable;
static NSLock *MFPrivateABIHookTableLock;

void MFPrivateABIRecordHookInstallation(NSString *owner, Class cls, SEL selector, BOOL originalCaptured) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        MFPrivateABIHookTable = [NSMutableArray array];
        MFPrivateABIHookTableLock = [NSLock new];
    });
    Method method = cls == Nil || selector == NULL ? NULL : class_getInstanceMethod(cls, selector);
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    NSDictionary<NSString *, id> *record = @{
        @"owner": owner ?: @"",
        @"class": cls == Nil ? @"" : NSStringFromClass(cls),
        @"selector": selector == NULL ? @"" : NSStringFromSelector(selector),
        @"types": types == NULL ? @"" : [NSString stringWithUTF8String:types],
        @"originalCaptured": @(originalCaptured),
        @"at": @(NSDate.date.timeIntervalSince1970)
    };
    [MFPrivateABIHookTableLock lock];
    if (MFPrivateABIHookTable.count < 256) {
        [MFPrivateABIHookTable addObject:record];
    }
    [MFPrivateABIHookTableLock unlock];
    MFVerboseLog(@"[MeiFlow] private-abi event=hook-installed owner=%@ class=%@ selector=%@ originalCaptured=%d",
                 record[@"owner"], record[@"class"], record[@"selector"], originalCaptured);
}

NSArray<NSDictionary<NSString *, id> *> *MFPrivateABIInstalledHooks(void) {
    [MFPrivateABIHookTableLock lock];
    NSArray *copy = [MFPrivateABIHookTable copy] ?: @[];
    [MFPrivateABIHookTableLock unlock];
    return copy;
}
