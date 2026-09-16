#import <Foundation/Foundation.h>
#import "MFSmallWindowQuickItemProvider.h"
#include <assert.h>
static NSURL *appURL;
static NSUInteger enumerations;
static BOOL holdFirst;
static dispatch_semaphore_t entered,releaseEnumeration;
@interface Proxy:NSObject
- (NSString*)bundleIdentifier;
- (NSURL*)bundleURL;
@end
@implementation Proxy
- (NSString*)bundleIdentifier{return @"test.app";}
- (NSURL*)bundleURL{return appURL;}
@end
@interface MFTestApplicationWorkspace:NSObject
+ (id)defaultWorkspace;
- (id)allApplications;
@end
@implementation MFTestApplicationWorkspace
+ (id)defaultWorkspace{static id w;if(!w)w=[self new];return w;}
- (id)allApplications{enumerations++;if(holdFirst&&enumerations==1){dispatch_semaphore_signal(entered);dispatch_semaphore_wait(releaseEnumeration,DISPATCH_TIME_FOREVER);}return @[[Proxy new]];}
@end
@interface IconModel:NSObject
- (id)applicationIconForBundleIdentifier:(id)bundle;
@end
@implementation IconModel
- (id)applicationIconForBundleIdentifier:(id)bundle{assert([bundle isEqual:@"test.app"]);return @YES;}
@end
@interface MFTestIconController:NSObject
+ (id)sharedInstance;
- (id)model;
@end
@implementation MFTestIconController
+ (id)sharedInstance{static id c;if(!c)c=[self new];return c;}
- (id)model{return [IconModel new];}
@end
Class MFQuickItemTestClass(NSString *name) {
 if([name isEqual:@"LSApplicationWorkspace"])return MFTestApplicationWorkspace.class;
 if([name isEqual:@"SBIconController"])return MFTestIconController.class;
 return NSClassFromString(name);
}
@interface MFSmallWindowQuickItemProvider(QueueTesting)
@property(readonly) dispatch_queue_t discoveryQueue;
@end
int main(int argc,const char**argv){@autoreleasepool{
 assert(argc==3);NSString*mode=@(argv[1]);NSString*path=[@(argv[2]) stringByAppendingPathComponent:@"Sample.app"];
 [NSFileManager.defaultManager createDirectoryAtPath:path withIntermediateDirectories:YES attributes:nil error:nil];
 NSDictionary*info=@{@"CFBundleIdentifier":@"test.app",@"CFBundleExecutable":@"run",@"CFBundlePackageType":@"APPL",@"CFBundleName":@"Sample"};
 assert([info writeToFile:[path stringByAppendingPathComponent:@"Info.plist"] atomically:YES]);
 NSString*executable=[path stringByAppendingPathComponent:@"run"];
 assert([@"#!/bin/sh\n" writeToFile:executable atomically:YES encoding:NSUTF8StringEncoding error:nil]);
 assert([NSFileManager.defaultManager setAttributes:@{NSFilePosixPermissions:@0755} ofItemAtPath:executable error:nil]);appURL=[NSURL fileURLWithPath:path];
 MFSmallWindowQuickItemProvider*p=[MFSmallWindowQuickItemProvider new];__block NSUInteger completions=0;__block BOOL finished=NO;
 if([mode isEqual:@"queued"])dispatch_suspend(p.discoveryQueue);
 if([mode isEqual:@"in-flight"]){
  holdFirst=YES;entered=dispatch_semaphore_create(0);releaseEnumeration=dispatch_semaphore_create(0);
  [p reloadApplicationsWithCompletion:^(NSArray*items,NSDictionary*details){(void)items;(void)details;completions++;}];
  assert(dispatch_semaphore_wait(entered,dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC))==0);
 }
 NSUInteger requests=[mode isEqual:@"current"]?1:8;
 for(NSUInteger i=0;i<requests;i++)[p reloadApplicationsWithCompletion:^(NSArray*items,NSDictionary*details){
  assert(NSThread.isMainThread&&i==requests-1&&items.count==1&&[details[@"state"]isEqual:@"completed"]);completions++;finished=YES;
 }];
 if([mode isEqual:@"queued"])dispatch_resume(p.discoveryQueue);
 if(holdFirst)dispatch_semaphore_signal(releaseEnumeration);
 NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:3];while(!finished&&deadline.timeIntervalSinceNow>0)[NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
 assert(finished&&completions==1);NSUInteger expected=[mode isEqual:@"in-flight"]?2:1;
 assert(enumerations==expected&&"superseded queued work must not enumerate installed Apps");
 printf("PASS quick-item discovery %s: enumerations=%lu completions=%lu\n",argv[1],(unsigned long)enumerations,(unsigned long)completions);
}}
