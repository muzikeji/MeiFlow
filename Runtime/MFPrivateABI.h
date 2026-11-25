#pragma once
#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <dlfcn.h>
#if __has_feature(ptrauth_calls)
#include <ptrauth.h>
#endif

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
// Also here (audit R14, 2026-10-26): the integral getter and setter read and
// write through the method's own width, and the method / ivar listings the
// diagnostic reports print. Not covered on purpose: struct returns (CGRect)
// and getters called through a Class rather than an instance keep their own
// code next to their use.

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

// Integer getter for any integral return ("cCBsSiIlLqQ"), read through the
// method's own width and widened to NSInteger. (Before audit R14 this read
// "qQlLiI" through one NSInteger call; a 32-bit return leaves the upper half
// of the register unspecified, so the per-width switch the scene-session
// provider carried is the shared form now.)
static inline BOOL MFPrivateABIIntegerGetter(id object, NSString *selectorName,
                                             NSInteger *valueOut) {
    Method method = MFPrivateABIInstanceMethod(object, selectorName);
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    char type = MFPrivateABIUnqualifiedType(returnType);
    free(returnType);
    SEL selector = NSSelectorFromString(selectorName);
    NSInteger value = 0;
    @try {
        switch (type) {
            case 'c': {
                char (*send)(id, SEL) = (void *)objc_msgSend;
                value = send(object, selector);
                break;
            }
            case 'C':
            case 'B': {
                unsigned char (*send)(id, SEL) = (void *)objc_msgSend;
                value = send(object, selector);
                break;
            }
            case 's': {
                short (*send)(id, SEL) = (void *)objc_msgSend;
                value = send(object, selector);
                break;
            }
            case 'S': {
                unsigned short (*send)(id, SEL) = (void *)objc_msgSend;
                value = send(object, selector);
                break;
            }
            case 'i': {
                int (*send)(id, SEL) = (void *)objc_msgSend;
                value = send(object, selector);
                break;
            }
            case 'I': {
                unsigned int (*send)(id, SEL) = (void *)objc_msgSend;
                value = send(object, selector);
                break;
            }
            case 'l': {
                long (*send)(id, SEL) = (void *)objc_msgSend;
                value = send(object, selector);
                break;
            }
            case 'L': {
                unsigned long (*send)(id, SEL) = (void *)objc_msgSend;
                value = (NSInteger)send(object, selector);
                break;
            }
            case 'q': {
                long long (*send)(id, SEL) = (void *)objc_msgSend;
                value = (NSInteger)send(object, selector);
                break;
            }
            case 'Q': {
                unsigned long long (*send)(id, SEL) = (void *)objc_msgSend;
                value = (NSInteger)send(object, selector);
                break;
            }
            default:
                return NO;
        }
    } @catch (__unused NSException *exception) {
        return NO;
    }
    if (valueOut != NULL) {
        *valueOut = value;
    }
    return YES;
}

// Integer setter: a void method with one integral argument ("cCBsSiIlLqQ"),
// written through the argument's own width; an exception reads as refused.
static inline BOOL MFPrivateABISetInteger(id object, NSString *selectorName,
                                          NSInteger value) {
    Method method = MFPrivateABIInstanceMethod(object, selectorName);
    if (method == NULL || method_getNumberOfArguments(method) != 3) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    char *argumentType = method_copyArgumentType(method, 2);
    BOOL returnsVoid = MFPrivateABIUnqualifiedType(returnType) == 'v';
    char type = MFPrivateABIUnqualifiedType(argumentType);
    free(returnType);
    free(argumentType);
    if (!returnsVoid) {
        return NO;
    }
    SEL selector = NSSelectorFromString(selectorName);
    @try {
        switch (type) {
            case 'c': {
                void (*send)(id, SEL, char) = (void *)objc_msgSend;
                send(object, selector, (char)value);
                return YES;
            }
            case 'C':
            case 'B': {
                void (*send)(id, SEL, unsigned char) = (void *)objc_msgSend;
                send(object, selector, (unsigned char)value);
                return YES;
            }
            case 's': {
                void (*send)(id, SEL, short) = (void *)objc_msgSend;
                send(object, selector, (short)value);
                return YES;
            }
            case 'S': {
                void (*send)(id, SEL, unsigned short) = (void *)objc_msgSend;
                send(object, selector, (unsigned short)value);
                return YES;
            }
            case 'i': {
                void (*send)(id, SEL, int) = (void *)objc_msgSend;
                send(object, selector, (int)value);
                return YES;
            }
            case 'I': {
                void (*send)(id, SEL, unsigned int) = (void *)objc_msgSend;
                send(object, selector, (unsigned int)value);
                return YES;
            }
            case 'l': {
                void (*send)(id, SEL, long) = (void *)objc_msgSend;
                send(object, selector, (long)value);
                return YES;
            }
            case 'L': {
                void (*send)(id, SEL, unsigned long) = (void *)objc_msgSend;
                send(object, selector, (unsigned long)value);
                return YES;
            }
            case 'q': {
                void (*send)(id, SEL, long long) = (void *)objc_msgSend;
                send(object, selector, (long long)value);
                return YES;
            }
            case 'Q': {
                void (*send)(id, SEL, unsigned long long) = (void *)objc_msgSend;
                send(object, selector, (unsigned long long)value);
                return YES;
            }
            default:
                return NO;
        }
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

// Diagnostic listings: `name=types` entries joined by '|', for the methods of
// `owner` (a class or its metaclass) or the ivars of `candidate`, keeping the
// first `limit` names `relevant` accepts (every name when it is nil).
static inline NSString *MFPrivateABIMethodListing(Class owner, NSUInteger limit,
                                                  BOOL (^relevant)(NSString *name)) {
    if (owner == Nil) {
        return @"";
    }
    unsigned int count = 0;
    Method *methods = class_copyMethodList(owner, &count);
    NSMutableArray<NSString *> *entries = [NSMutableArray array];
    for (unsigned int index = 0;
         index < count && entries.count < limit;
         index += 1) {
        SEL selector = method_getName(methods[index]);
        NSString *name = selector == NULL ? @"" :
            NSStringFromSelector(selector);
        if (relevant != nil && !relevant(name)) {
            continue;
        }
        const char *types = method_getTypeEncoding(methods[index]);
        [entries addObject:[NSString stringWithFormat:@"%@=%@",
            name,
            types == NULL ? @"" :
                [NSString stringWithUTF8String:types]]];
    }
    free(methods);
    return [entries componentsJoinedByString:@"|"];
}

static inline NSString *MFPrivateABIIvarListing(Class candidate, NSUInteger limit,
                                                BOOL (^relevant)(NSString *name)) {
    if (candidate == Nil) {
        return @"";
    }
    unsigned int count = 0;
    Ivar *ivars = class_copyIvarList(candidate, &count);
    NSMutableArray<NSString *> *entries = [NSMutableArray array];
    for (unsigned int index = 0;
         index < count && entries.count < limit;
         index += 1) {
        const char *rawName = ivar_getName(ivars[index]);
        const char *rawTypes = ivar_getTypeEncoding(ivars[index]);
        NSString *name = rawName == NULL ? @"" :
            [NSString stringWithUTF8String:rawName];
        if (relevant != nil && !relevant(name)) {
            continue;
        }
        [entries addObject:[NSString stringWithFormat:@"%@=%@",
            name,
            rawTypes == NULL ? @"" :
                [NSString stringWithUTF8String:rawTypes]]];
    }
    free(ivars);
    return [entries componentsJoinedByString:@"|"];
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

// Where an implementation lives (audit R16): the IMP with its pointer
// authentication stripped, and the image that contains it with the offset
// from that image's base. `imageNameOut` receives the image's last path
// component; when the lookup fails it stays untouched, `offsetOut` stays 0
// and the result is NO.
static inline const void *MFPrivateABINormalizedIMP(IMP implementation) {
#if __has_feature(ptrauth_calls)
    return ptrauth_strip((const void *)implementation,
                         ptrauth_key_function_pointer);
#else
    return (const void *)implementation;
#endif
}

static inline BOOL MFPrivateABIImageLocation(IMP implementation,
                                             NSString **imageNameOut,
                                             uintptr_t *offsetOut) {
    const void *normalized = implementation == NULL ? NULL :
        MFPrivateABINormalizedIMP(implementation);
    Dl_info imageInfo = {0};
    BOOL locationKnown = normalized != NULL &&
        dladdr(normalized, &imageInfo) != 0 &&
        imageInfo.dli_fname != NULL && imageInfo.dli_fbase != NULL &&
        (uintptr_t)normalized >= (uintptr_t)imageInfo.dli_fbase;
    if (offsetOut != NULL) {
        *offsetOut = locationKnown ?
            (uintptr_t)normalized - (uintptr_t)imageInfo.dli_fbase : 0;
    }
    if (locationKnown && imageNameOut != NULL) {
        *imageNameOut = [NSString stringWithUTF8String:imageInfo.dli_fname]
            .lastPathComponent;
    }
    return locationKnown;
}

// The class in `candidateClass`'s chain whose own method list carries
// `selector` (not an inherited entry); Nil when none does (2026-11-25 audit R31).
static inline Class MFPrivateABIDirectMethodOwner(Class candidateClass, SEL selector) {
    for (Class current = candidateClass; current != Nil; current = class_getSuperclass(current)) {
        unsigned int methodCount = 0;
        Method *methods = class_copyMethodList(current, &methodCount);
        BOOL found = NO;
        for (unsigned int index = 0; index < methodCount; index += 1) {
            if (method_getName(methods[index]) == selector) {
                found = YES;
                break;
            }
        }
        free(methods);
        if (found) {
            return current;
        }
    }
    return Nil;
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
// The table, oldest first: owner, class, selector, types, shape, contract
// (matched / mismatch / unlisted / unchecked), expectedShapes, purpose,
// originalCaptured, at.
extern NSArray<NSDictionary<NSString *, id> *> *MFPrivateABIInstalledHooks(void);

// The static hook contract table (audit D17 / R2, 2026-10-26): every owner's
// hooks — the class (empty when the owner resolves it at runtime), the
// selector, the signature shapes the owner's own validation accepts (type
// codes without offsets, '|'-separated alternatives, '*' for any return type;
// empty when the owner validates by other means), the image the
// implementation is expected to live in, and what the hook is for.
// MFPrivateABIRecordHookInstallation looks the installed method up here by
// owner + selector (+ class when the entry names one) and records whether the
// method's shape matches; the validation at the call site is unchanged, so an
// entry can only report, never refuse.
typedef struct {
    const char *owner;
    const char *className;
    const char *selector;
    const char *shapes;
    const char *image;
    const char *purpose;
} MFPrivateABIHookContract;
// A type encoding without its offsets: "v56@0:8@16@24@32@40@?48" -> "v@:@@@@@?".
extern NSString *MFPrivateABITypeShape(const char *types);
// The contract table as dictionaries (owner, class, selector, shapes, image, purpose).
extern NSArray<NSDictionary<NSString *, id> *> *MFPrivateABIHookContracts(void);
