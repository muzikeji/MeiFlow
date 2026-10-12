#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <dlfcn.h>
int main(void) { @autoreleasepool {
    void *handle=dlopen("/System/Library/PrivateFrameworks/LoggingSupport.framework/LoggingSupport",RTLD_NOW|RTLD_LOCAL);
    printf("LoggingSupport=%d\n",handle!=NULL);
    for(NSString *name in @[@"OSActivityEvent",@"OSActivityLogMessageEvent",@"OSActivityStream"]) {
        Class cls=NSClassFromString(name);printf("CLASS %s exists=%d\n",name.UTF8String,cls!=Nil);
        for(NSUInteger meta=0;meta<2;meta++) {
            unsigned int n=0;Method *methods=class_copyMethodList(meta ? object_getClass(cls) : cls,&n);
            for(unsigned int i=0;i<n;i++) {
                NSString *sel=NSStringFromSelector(method_getName(methods[i]));
                if([sel containsString:@"ntry"] || [sel containsString:@"essage"] || [sel containsString:@"rocess"] ||
                   [sel containsString:@"imestamp"] || [sel containsString:@"ictionary"] || [sel containsString:@"nder"])
                    printf("%c %s %s\n",meta?'+':'-',sel.UTF8String,method_getTypeEncoding(methods[i]));
            }
            free(methods);
        }
    }
} return 0; }
