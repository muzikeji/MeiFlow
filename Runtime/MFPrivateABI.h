#pragma once
#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>

// One place for the two things every private-ABI touch point used to carry
// its own copy of (2026-10-21 audit D17 / R22 / R3):
//
// 1. Type-gated getters. A private getter is called only after its Method is
//    found on the receiver's class, takes no argument (self and _cmd only)
//    and returns the type the caller can hold; the call is wrapped so an
//    exception reads as "unavailable". The per-file helpers that had this
//    logic are now one-line wrappers around the functions below and keep
//    their names, so each file still states which return encodings it
//    accepts.
// 2. The hook installer declaration. substrate.h is used when the SDK has it
//    (Theos builds); an offline test compiles against the prototype and
//    provides its own implementation.
//
// Encodings are compared after the method qualifiers (const / in / inout /
// out / bycopy / byref / oneway) are skipped; the argument-free private
// getters MeiFlow calls never carry one (compat/ lists only oneway void
// methods with arguments), so this equals the first-character comparison
// the copies used. The strict object getter keeps the exact gate the
// notification code is audited against: the raw type encoding must start
// with '@'.
//
// Not covered here on purpose: readers that need the full type switch for a
// diagnostic report, struct returns (CGRect) and getters called through a
// Class rather than an instance keep their own code next to their use.

static inline char MFPrivateABIUnqualifiedType(const char *types) {
    if (types == NULL) {
        return '\0';
    }
    while (*types == 'r' || *types == 'n' || *types == 'N' ||
           *types == 'o' || *types == 'O' || *types == 'R' ||
           *types == 'V') {
        types += 1;
    }
    return *types;
}

// The instance method `object` runs for `selectorName`, or NULL.
static inline Method MFPrivateABIInstanceMethod(id object, NSString *selectorName) {
    return object == nil || selectorName.length == 0 ? NULL :
        class_getInstanceMethod([object class], NSSelectorFromString(selectorName));
}

// An argument-free method whose return type (qualifiers skipped) is one of
// `returnTypes`, for example "@#" or "BcC".
static inline BOOL MFPrivateABIMethodReturns(Method method, const char *returnTypes) {
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    char base = MFPrivateABIUnqualifiedType(returnType);
    free(returnType);
    return base != '\0' && strchr(returnTypes, base) != NULL;
}

// Strict object getter: the raw type encoding starts with '@' (a Class return
// is refused), the method takes no argument, an exception reads as nil.
static inline id MFPrivateABIObjectForSelector(id object, SEL selector) {
    if (object == nil || selector == NULL) {
        return nil;
    }
    Method method = class_getInstanceMethod([object class], selector);
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    if (types == NULL || types[0] != '@' ||
        method_getNumberOfArguments(method) != 2) {
        return nil;
    }
    id (*sendObject)(id, SEL) = (id (*)(id, SEL))(void *)objc_msgSend;
    @try {
        return sendObject(object, selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static inline id MFPrivateABIObjectGetter(id object, NSString *selectorName) {
    if (object == nil || selectorName.length == 0) {
        return nil;
    }
    return MFPrivateABIObjectForSelector(object, NSSelectorFromString(selectorName));
}

// Object getter that also accepts a Class return ('#').
static inline id MFPrivateABIObjectOrClassGetter(id object, NSString *selectorName) {
    Method method = MFPrivateABIInstanceMethod(object, selectorName);
    if (!MFPrivateABIMethodReturns(method, "@#")) {
        return nil;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        return sendObject(object, NSSelectorFromString(selectorName));
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

// YES when the getter exists with a return type in `returnTypes` (a subset of
// "BcC") and was called; the value lands in `valueOut` when that is non-NULL.
static inline BOOL MFPrivateABIBoolGetter(id object, NSString *selectorName,
                                          const char *returnTypes, BOOL *valueOut) {
    Method method = MFPrivateABIInstanceMethod(object, selectorName);
    if (!MFPrivateABIMethodReturns(method, returnTypes)) {
        return NO;
    }
    @try {
        BOOL (*sendBool)(id, SEL) = (void *)objc_msgSend;
        BOOL value = sendBool(object, NSSelectorFromString(selectorName));
        if (valueOut != NULL) {
            *valueOut = value;
        }
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

// Integer getter for any integral return ("qQlLiI"), read as NSInteger.
static inline BOOL MFPrivateABIIntegerGetter(id object, NSString *selectorName,
                                             NSInteger *valueOut) {
    Method method = MFPrivateABIInstanceMethod(object, selectorName);
    if (!MFPrivateABIMethodReturns(method, "qQlLiI")) {
        return NO;
    }
    @try {
        NSInteger (*sendInteger)(id, SEL) = (void *)objc_msgSend;
        NSInteger value = sendInteger(object, NSSelectorFromString(selectorName));
        if (valueOut != NULL) {
            *valueOut = value;
        }
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

static inline BOOL MFPrivateABIDoubleGetter(id object, NSString *selectorName,
                                            double *valueOut) {
    Method method = MFPrivateABIInstanceMethod(object, selectorName);
    if (!MFPrivateABIMethodReturns(method, "d")) {
        return NO;
    }
    @try {
        double (*sendDouble)(id, SEL) = (void *)objc_msgSend;
        double value = sendDouble(object, NSSelectorFromString(selectorName));
        if (valueOut != NULL) {
            *valueOut = value;
        }
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

// The hook installer (R3): the SDK's declaration when substrate.h is
// available, the prototype otherwise so an offline test can provide its own.
#if __has_include(<substrate.h>)
#import <substrate.h>
#else
extern void MSHookMessageEx(Class _class, SEL message, IMP hook, IMP *old);
#endif

// Every hook installation goes through here (audit D17, 2026-10-22). The call
// is MSHookMessageEx as before; afterwards the installation is recorded —
// owner, class, selector, type encoding, whether an original was captured —
// in the process-wide table Runtime/MFPrivateABI.m keeps, which the verbose
// presentation ABI snapshot writes out; offline fixtures that compile a hooking
// unit link that file next to their MSHookMessageEx stub. Validation stays at
// the call site, which knows the contract it depends on.
extern void MFPrivateABIRecordHookInstallation(NSString *owner, Class cls, SEL selector, BOOL originalCaptured);
static inline void MFPrivateABIInstallHook(NSString *owner, Class cls, SEL selector, IMP replacement, IMP *original) {
    MSHookMessageEx(cls, selector, replacement, original);
    MFPrivateABIRecordHookInstallation(owner, cls, selector, original != NULL && *original != NULL);
}
// The table, oldest first: owner, class, selector, types, originalCaptured, at.
extern NSArray<NSDictionary<NSString *, id> *> *MFPrivateABIInstalledHooks(void);
