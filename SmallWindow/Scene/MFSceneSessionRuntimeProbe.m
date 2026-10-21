#import "MFSceneSessionRuntimeProbe.h"

#import <objc/message.h>
#include <stdlib.h>

Method MFSceneSessionRuntimeMethod(id target, NSString *selectorName) {
    return target == nil ? NULL : class_getInstanceMethod(
        object_getClass(target), NSSelectorFromString(selectorName)
    );
}

NSString *MFSceneSessionRuntimeMethodTypes(
    Class candidate,
    BOOL classMethod,
    NSString *selectorName
) {
    if (candidate == Nil) {
        return @"";
    }
    Method method = classMethod ?
        class_getClassMethod(candidate, NSSelectorFromString(selectorName)) :
        class_getInstanceMethod(candidate, NSSelectorFromString(selectorName));
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    return types == NULL ? @"" : [NSString stringWithUTF8String:types];
}

BOOL MFSceneSessionRuntimeHasExactMethod(
    Class candidate,
    BOOL classMethod,
    NSString *selectorName,
    NSString *types
) {
    return [MFSceneSessionRuntimeMethodTypes(
        candidate, classMethod, selectorName) isEqualToString:types];
}

BOOL MFSceneSessionRuntimeHasAnyMethod(
    Class candidate,
    BOOL classMethod,
    NSString *selectorName,
    NSArray<NSString *> *types
) {
    NSString *actual = MFSceneSessionRuntimeMethodTypes(
        candidate, classMethod, selectorName);
    return [types containsObject:actual];
}

BOOL MFSceneSessionSceneIsLegacy(id scene, NSString **contractOut) {
    NSArray<NSString *> *selectors = @[@"_isLegacy", @"isLegacy"];
    NSArray<NSString *> *contracts = @[@"ios17-_isLegacy", @"ios16-isLegacy"];
    for (NSUInteger i = 0; i < selectors.count; i++) {
        Method method = MFSceneSessionRuntimeMethod(scene, selectors[i]);
        if (method == NULL || method_getNumberOfArguments(method) != 2) continue;
        char *returnType = method_copyReturnType(method);
        BOOL returnsBool = returnType != NULL && returnType[0] == 'B';
        free(returnType);
        if (!returnsBool) continue;
        BOOL (*sendBool)(id, SEL) = (void *)objc_msgSend;
        BOOL value = sendBool(scene, NSSelectorFromString(selectors[i]));
        if (contractOut != NULL) *contractOut = contracts[i];
        return value;
    }
    if (contractOut != NULL) *contractOut = @"unavailable";
    return NO;
}

id MFSceneSessionRuntimeObjectGetter(id target, NSString *selectorName) {
    Method method = MFSceneSessionRuntimeMethod(target, selectorName);
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return nil;
    }
    char *returnType = method_copyReturnType(method);
    BOOL returnsObject = returnType != NULL &&
        (returnType[0] == '@' || returnType[0] == '#');
    free(returnType);
    if (!returnsObject) {
        return nil;
    }
    id (*sendObject)(id, SEL) = (void *)objc_msgSend;
    return sendObject(target, NSSelectorFromString(selectorName));
}

id MFSceneSessionRuntimeExactObjectGetter(
    id target,
    NSString *selectorName,
    NSString *types
) {
    if (target == nil || !MFSceneSessionRuntimeHasExactMethod(
            [target class], NO, selectorName, types)) {
        return nil;
    }
    id (*sendObject)(id, SEL) = (void *)objc_msgSend;
    return sendObject(target, NSSelectorFromString(selectorName));
}

id MFSceneSessionRuntimeExactClassObjectGetter(
    Class candidate,
    NSString *selectorName,
    NSString *types
) {
    if (!MFSceneSessionRuntimeHasExactMethod(
            candidate, YES, selectorName, types)) {
        return nil;
    }
    id (*sendObject)(id, SEL) = (void *)objc_msgSend;
    return sendObject(candidate, NSSelectorFromString(selectorName));
}

NSString *MFSceneSessionRuntimeObjectToken(id object) {
    return object == nil ? @"" :
        [NSString stringWithFormat:@"%p", (__bridge void *)object];
}

NSString *MFSceneSessionRuntimeClassName(id object) {
    return object == nil ? @"" : NSStringFromClass([object class]);
}
