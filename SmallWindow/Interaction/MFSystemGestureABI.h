#ifndef MF_SYSTEM_GESTURE_ABI_H
#define MF_SYSTEM_GESTURE_ABI_H
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
static inline NSString *MFSystemGestureMethodTypes(Method method) {
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    return types == NULL ? @"" : [NSString stringWithUTF8String:types];
}

static inline BOOL MFSystemGestureObjectGetter(Method method) {
    if (method == NULL) {
        return NO;
    }
    NSMethodSignature *signature = [NSMethodSignature
        signatureWithObjCTypes:method_getTypeEncoding(method)];
    return signature != nil && signature.numberOfArguments == 2 &&
        signature.methodReturnType[0] == '@';
}

static inline BOOL MFSystemGestureTwoObjectObjectMethod(Method method) {
    if (method == NULL) {
        return NO;
    }
    NSMethodSignature *signature = [NSMethodSignature
        signatureWithObjCTypes:method_getTypeEncoding(method)];
    return signature != nil && signature.numberOfArguments == 4 &&
        signature.methodReturnType[0] == '@' &&
        [signature getArgumentTypeAtIndex:2][0] == '@' &&
        [signature getArgumentTypeAtIndex:3][0] == '@';
}

static inline BOOL MFSystemGestureVoidNoArgumentMethod(Method method) {
    if (method == NULL) {
        return NO;
    }
    NSMethodSignature *signature = [NSMethodSignature
        signatureWithObjCTypes:method_getTypeEncoding(method)];
    return signature != nil && signature.numberOfArguments == 2 &&
        signature.methodReturnType[0] == 'v';
}
#endif
