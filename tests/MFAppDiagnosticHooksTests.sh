#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-app-hooks.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'Runtime/MFAppLifecycleDiagnostics.m').read_text();a=s.index('static void (*MFOriginalCaptureStart)');b=s.index('@implementation MFAppLifecycleDiagnostics',a)
out.write_text(r'''#import <Foundation/Foundation.h>
#ifndef MFVerboseLog
#define MFVerboseLog(...) NSLog(__VA_ARGS__)
#endif
#import <objc/runtime.h>
#include <assert.h>
static NSMutableArray *events,*jobs;static NSUInteger starts,stops,opens,callbacks;
#define UIApplicationOpenURLOptionUniversalLinksOnly @"UIApplicationOpenURLOptionUniversalLinksOnly"
static NSURL *expectedURL;static NSDictionary *expectedOptions;
@interface AVCaptureSession:NSObject
- (void)startRunning;- (void)stopRunning;
@end
@implementation AVCaptureSession
- (void)startRunning{starts++;}
- (void)stopRunning{stops++;}
@end
@interface UIApplication:NSObject
- (void)openURL:(NSURL*)url options:(NSDictionary*)options completionHandler:(void(^)(BOOL))block;
- (BOOL)openURL:(NSURL*)url;
@end
@implementation UIApplication
- (void)openURL:(NSURL*)url options:(NSDictionary*)options completionHandler:(void(^)(BOOL))block {assert(url==expectedURL&&options==expectedOptions);opens++;if(block)block(YES);}
- (BOOL)openURL:(NSURL*)url{assert(url==expectedURL);opens++;return NO;}
@end
static void MFDiagnosticRecord(NSString *reason,NSDictionary *details,AVCaptureSession *session){(void)session;[events addObject:@{@"reason":reason,@"details":details?:@{}}];}
static void TestAfter(dispatch_time_t t,dispatch_queue_t q,dispatch_block_t b){(void)t;(void)q;[jobs addObject:[b copy]];}
#define dispatch_after TestAfter
'''+s[a:b]+r'''
#undef dispatch_after
int main(void){@autoreleasepool{
 events=[NSMutableArray new];jobs=[NSMutableArray new];
 assert(!MFDiagnosticInstall(AVCaptureSession.class,@selector(startRunning),(IMP)MFCaptureStart,(IMP *)&MFOriginalCaptureStart,"B",2));
 assert(MFDiagnosticInstall(AVCaptureSession.class,@selector(startRunning),(IMP)MFCaptureStart,(IMP *)&MFOriginalCaptureStart,"v",2));
 assert(MFDiagnosticInstall(AVCaptureSession.class,@selector(stopRunning),(IMP)MFCaptureStop,(IMP *)&MFOriginalCaptureStop,"v",2));
 AVCaptureSession *capture=[AVCaptureSession new];[capture startRunning];[capture stopRunning];assert(starts==1&&stops==1&&events.count==3&&jobs.count==1);
 capture=nil;dispatch_block_t job=jobs[0];job();assert(events.count==3&&"settled read must not retain a camera session");
 assert(MFDiagnosticInstall(UIApplication.class,@selector(openURL:options:completionHandler:),(IMP)MFOpenURL,(IMP *)&MFOriginalOpenURL,"v",5));
 assert(MFDiagnosticInstall(UIApplication.class,@selector(openURL:),(IMP)MFLegacyOpenURL,(IMP *)&MFOriginalLegacyOpenURL,@encode(BOOL),3));
 expectedURL=[NSURL URLWithString:@"mqqapi://oauth/path?code=private-secret"];expectedOptions=@{@"private-key":@"private-value"};
 UIApplication *app=[UIApplication new];[app openURL:expectedURL options:expectedOptions completionHandler:^(BOOL success){assert(success);callbacks++;}];
 assert(opens==1&&callbacks==1);assert(![app openURL:expectedURL]);assert(opens==2&&callbacks==1);
 NSData *json=[NSJSONSerialization dataWithJSONObject:events options:0 error:nil];NSString *text=[[NSString alloc]initWithData:json encoding:NSUTF8StringEncoding];assert(![text containsString:@"private-"]&&![text containsString:@"oauth/path"]);
 assert([text containsString:@"mqqapi"]);
 puts("PASS diagnostic hooks: exact ABI, original call/arguments/results/completion preserved, weak camera lifetime, URL secrets omitted");
}}
''')
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
