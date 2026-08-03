#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <dlfcn.h>
#include <stdio.h>

static void MFPrintMethodsForClass(Class candidate) {
    for (Class current = candidate; current != Nil; current = class_getSuperclass(current)) {
        printf("class=%s superclass=%s\n",
               class_getName(current),
               class_getSuperclass(current) == Nil ? "" : class_getName(class_getSuperclass(current)));

        unsigned int methodCount = 0;
        Method *methods = class_copyMethodList(current, &methodCount);
        for (unsigned int index = 0; index < methodCount; index++) {
            SEL selector = method_getName(methods[index]);
            const char *types = method_getTypeEncoding(methods[index]);
            printf("  method=%s types=%s\n",
                   sel_getName(selector),
                   types == NULL ? "" : types);
        }
        free(methods);
    }
}

int main(void) {
    @autoreleasepool {
        const char *frameworkPath =
            "/System/Library/PrivateFrameworks/SpringBoardFoundation.framework/SpringBoardFoundation";
        void *handle = dlopen(frameworkPath, RTLD_NOW | RTLD_LOCAL);
        printf("dlopen=%s error=%s\n", handle == NULL ? "failed" : "ok", dlerror() ?: "");

        NSArray<NSString *> *classNames = @[
            @"SBFTouchPassThroughWindow",
            @"SBFWindow",
            @"SBFTouchPassThroughViewController"
        ];
        for (NSString *className in classNames) {
            Class candidate = NSClassFromString(className);
            printf("target=%s available=%s\n",
                   className.UTF8String,
                   candidate == Nil ? "no" : "yes");
            if (candidate != Nil) {
                MFPrintMethodsForClass(candidate);
            }
        }

        if (handle != NULL) {
            dlclose(handle);
        }
    }
    return 0;
}
