#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <dlfcn.h>
// Read-only selector check for classes the probe cannot name from source
// literals (settings objects reached through [object class] at runtime).
// Usage on the device, from a trusted path (Dopamine: inside jbroot, e.g.
// /usr/local/bin): selcheck @ClassName selector selector ... @OtherClass ...
// class_getInstanceMethod triggers BoardServices' lazy accessor synthesis,
// so settings properties resolve in SpringBoard's process; in this CLI they
// resolve on 20A380 and not always on 21B91 (frame, displayConfiguration):
// read the "owner" column and the MISSING lines with that in mind.
int main(int argc, char **argv) {
    @autoreleasepool {
        dlopen("/System/Library/Frameworks/UIKit.framework/UIKit", RTLD_NOW);
        dlopen("/System/Library/PrivateFrameworks/FrontBoardServices.framework/FrontBoardServices", RTLD_NOW);
        dlopen("/System/Library/PrivateFrameworks/BoardServices.framework/BoardServices", RTLD_NOW);
        Class c = Nil; const char *cname = "";
        for (int i = 1; i < argc; i++) {
            const char *a = argv[i];
            if (a[0] == '@') { cname = a + 1; c = objc_getClass(cname); printf("## %s%s\n", cname, c ? "" : " ABSENT"); continue; }
            if (c == Nil) continue;
            SEL sel = sel_registerName(a);
            Method m = class_getInstanceMethod(c, sel);
            Method cm = class_getClassMethod(c, sel);
            if (m) printf("- %s %s  (owner %s)\n", a, method_getTypeEncoding(m), class_getName(class_getSuperclass(c) && class_getInstanceMethod(class_getSuperclass(c), sel) == m ? class_getSuperclass(c) : c));
            else if (cm) printf("+ %s %s\n", a, method_getTypeEncoding(cm));
            else printf("x %s MISSING (respondsToSelector=%d)\n", a, (int)[c instancesRespondToSelector:sel]);
        }
    }
    return 0;
}
