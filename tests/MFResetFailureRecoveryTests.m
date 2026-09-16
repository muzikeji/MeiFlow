#import "../Runtime/MFFactoryReset.m"
#import <objc/runtime.h>
#include <assert.h>
static NSString *blockedPath;
static BOOL (*originalRemove)(id,SEL,NSString *,NSError **);
static BOOL deniedRemove(id self,SEL sel,NSString *path,NSError **error){
 if([path isEqualToString:blockedPath]){if(error)*error=[NSError errorWithDomain:NSCocoaErrorDomain code:NSFileWriteNoPermissionError userInfo:nil];return NO;}
 return originalRemove(self,sel,path,error);
}
int main(void){@autoreleasepool{
 NSString *root=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
 blockedPath=[root stringByAppendingPathComponent:@"Library/Caches/com.xcode.meiflow"];
 [NSFileManager.defaultManager createDirectoryAtPath:blockedPath withIntermediateDirectories:YES attributes:nil error:nil];
 NSString *domain=[@"com.xcode.meiflow.audit-reset." stringByAppendingString:NSUUID.UUID.UUIDString];
 CFPreferencesSetAppValue(MFResetPendingKey,kCFBooleanTrue,(__bridge CFStringRef)domain);CFPreferencesAppSynchronize((__bridge CFStringRef)domain);
 Method m=class_getInstanceMethod(NSFileManager.class,@selector(removeItemAtPath:error:));
 originalRemove=(void *)method_setImplementation(m,(IMP)deniedRemove);
 NSDictionary *result=MFResetPersistentData(root,(__bridge CFStringRef)domain);
 method_setImplementation(m,(IMP)originalRemove);
 BOOL pending=CFPreferencesGetAppBooleanValue(MFResetPendingKey,(__bridge CFStringRef)domain,NULL);
 printf("completed=%d failures=%lu pending=%d residualOwnedCache=%d\n",[result[@"completed"] boolValue],(unsigned long)[result[@"failures"] count],pending,[NSFileManager.defaultManager fileExistsAtPath:blockedPath]);
 assert(![result[@"completed"] boolValue] && pending && [NSFileManager.defaultManager fileExistsAtPath:blockedPath]);
 assert(!MFResetShouldCleanAtStartup(YES,result));
 assert(MFResetShouldCleanAtStartup(YES,@{@"status":@"requested"}));
 assert(!MFResetShouldCleanAtStartup(NO,@{@"status":@"requested"}));
 assert(!MFResetShouldCleanAtStartup(YES,@{@"status":@"reload-failed"}));
 NSDictionary *retry=MFResetPersistentData(root,(__bridge CFStringRef)domain);
 assert([retry[@"completed"] boolValue]);
 assert([retry[@"resetIdentifier"] isEqual:result[@"resetIdentifier"]]);
 assert(!CFPreferencesGetAppBooleanValue(MFResetPendingKey,(__bridge CFStringRef)domain,NULL));
 [NSFileManager.defaultManager removeItemAtPath:root error:nil];
 puts("PASS: partial reset retains result without automatic destructive retry; explicit retry succeeds.");
}}
