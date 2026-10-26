// Test fixture (audit D6, first cut, 2026-10-26).
//
// The QQ and Douyin slices compile into MFQQQuickReplyAdapter and
// MFDouyinQuickReplyAdapter in production and read the runtime's state as
// `self.runtime.<name>`, calling the runtime as `[self.runtime …]` and the
// other platform as `[self.runtime.qqAdapter …]`. A fixture that compiles a
// sliced platform method into its own runtime stub adds, after that stub's
// @interface, one line:
//
//     MF_RUNTIME_SELF_STUB(StubClassName)
//
// so the stub is its own runtime and both adapters.
#import <Foundation/Foundation.h>

#define MF_RUNTIME_SELF_STUB(ClassName) \
@interface ClassName (MFRuntimeSelfStub) \
- (ClassName *)runtime; \
- (ClassName *)qqAdapter; \
- (ClassName *)douyinAdapter; \
@end \
@implementation ClassName (MFRuntimeSelfStub) \
- (ClassName *)runtime { return self; } \
- (ClassName *)qqAdapter { return self; } \
- (ClassName *)douyinAdapter { return self; } \
@end
