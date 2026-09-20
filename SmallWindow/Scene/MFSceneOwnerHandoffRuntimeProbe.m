#import "MFSceneOwnerHandoffRuntimeProbe.h"

#include <stdlib.h>

char MFSceneOwnerHandoffRuntimeUnqualifiedType(const char *type) {
    if (type == NULL) {
        return '\0';
    }
    while (*type == 'r' || *type == 'n' || *type == 'N' ||
           *type == 'o' || *type == 'O' || *type == 'R' ||
           *type == 'V') {
        type += 1;
    }
    return *type;
}

NSString *MFSceneOwnerHandoffRuntimeMethodTypes(Method method) {
    const char *types = method == NULL ? NULL :
        method_getTypeEncoding(method);
    return types == NULL ? @"" : [NSString stringWithUTF8String:types];
}

Method MFSceneOwnerHandoffRuntimeDirectInstanceMethod(
    Class candidate,
    SEL selector
) {
    if (candidate == Nil || selector == NULL) {
        return NULL;
    }
    unsigned int methodCount = 0;
    Method *methods = class_copyMethodList(candidate, &methodCount);
    Method directMethod = NULL;
    for (unsigned int index = 0; index < methodCount; index += 1) {
        Method method = methods[index];
        if (method_getName(method) == selector) {
            directMethod = method;
            break;
        }
    }
    free(methods);
    return directMethod;
}

BOOL MFSceneOwnerHandoffRuntimeClassIsSubclassOfClass(
    Class candidate,
    Class ancestor
) {
    if (candidate == Nil || ancestor == Nil) {
        return NO;
    }
    for (Class current = candidate; current != Nil;
         current = class_getSuperclass(current)) {
        if (current == ancestor) {
            return YES;
        }
    }
    return NO;
}

NSString *MFSceneOwnerHandoffRuntimeClassRelationship(
    Class candidate,
    Class ownerClass
) {
    if (candidate != Nil && candidate == ownerClass) {
        return @"owner-base";
    }
    if (MFSceneOwnerHandoffRuntimeClassIsSubclassOfClass(
            candidate, ownerClass)) {
        return @"owner-subclass";
    }
    return @"exact-selector-contract-fallback";
}

NSString *MFSceneOwnerHandoffRuntimeImplementationSource(
    Method directMethod,
    Method effectiveMethod
) {
    if (directMethod != NULL) {
        return @"direct";
    }
    return effectiveMethod == NULL ? @"missing" : @"inherited";
}

NSString *MFSceneOwnerHandoffRuntimeObjectToken(id object) {
    return object == nil ? @"" :
        [NSString stringWithFormat:@"%p", (__bridge void *)object];
}

NSString *MFSceneOwnerHandoffRuntimeClassToken(id object) {
    return object == nil ? @"" : NSStringFromClass([object class]);
}

NSString *MFSceneOwnerHandoffRuntimeClassNameToken(id object) {
    Class runtimeClass = object == nil ? Nil : object_getClass(object);
    return runtimeClass == Nil ? @"" : NSStringFromClass(runtimeClass);
}
