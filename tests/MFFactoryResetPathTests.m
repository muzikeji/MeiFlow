#import <Foundation/Foundation.h>
NSString *MFTestResetRoot;
#import "../Runtime/MFFactoryReset.m"
#include <assert.h>
#include <sys/stat.h>
int main(void){@autoreleasepool{
 MFTestResetRoot=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
 NSString *mapped=[MFTestResetRoot stringByAppendingPathComponent:@"usr/bin/sbreload"];
 assert(MFResetReloadExecutablePath()==nil);
 [NSFileManager.defaultManager createDirectoryAtPath:mapped.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
 [@"#!/bin/sh\nexit 0\n" writeToFile:mapped atomically:YES encoding:NSUTF8StringEncoding error:nil];
 chmod(mapped.fileSystemRepresentation,0600);assert(MFResetReloadExecutablePath()==nil);
 chmod(mapped.fileSystemRepresentation,0700);assert([MFResetReloadExecutablePath() isEqual:mapped]);
 assert(![MFResetReloadExecutablePath() isEqual:@"/usr/bin/sbreload"]);
 [NSFileManager.defaultManager removeItemAtPath:MFTestResetRoot error:nil];
 puts("PASS actual reset executable resolution: RootHide mapping, missing and non-executable refusal; no reload executed");
}}
