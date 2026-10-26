#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d /private/tmp/mf-visual-monitor353.XXXXXX)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
mkdir -p "$TMP/QuartzCore"
cat > "$TMP/QuartzCore/QuartzCore.h" <<'EOF'
#import <Foundation/Foundation.h>
@interface CADisplayLink : NSObject
@property NSInteger preferredFramesPerSecond;
@property BOOL invalidated;
@property id target;
@property SEL selector;
+ (instancetype)displayLinkWithTarget:(id)target selector:(SEL)selector;
- (void)addToRunLoop:(NSRunLoop *)loop forMode:(NSRunLoopMode)mode;
- (void)invalidate;
- (void)fire;
@end
EOF
cat > "$TMP/test.m" <<'EOF'
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/message.h>
#import "MFWorkspaceVisualTransferMonitor.h"
#include <assert.h>
static CADisplayLink *lastLink;
@implementation CADisplayLink
+ (instancetype)displayLinkWithTarget:(id)t selector:(SEL)s {CADisplayLink *v=[self new];v.target=t;v.selector=s;lastLink=v;return v;}
- (void)addToRunLoop:(NSRunLoop *)loop forMode:(NSRunLoopMode)mode {(void)loop;assert([mode isEqual:NSRunLoopCommonModes]);}
- (void)invalidate {self.invalidated=YES;self.target=nil;}
- (void)fire {if(!self.invalidated)((void(*)(id,SEL,id))objc_msgSend)(self.target,self.selector,self);}
@end
int main(void){@autoreleasepool{
 __block NSUInteger samples=0;__block BOOL done=NO;
 MFWorkspaceVisualTransferMonitor *m=[[MFWorkspaceVisualTransferMonitor alloc]initWithDeadline:NSProcessInfo.processInfo.systemUptime+15 evaluate:^BOOL{samples++;return done;}];
 CADisplayLink *link=lastLink;[link fire];assert(samples==1&&!link.invalidated);done=YES;[link fire];[link fire];assert(samples==2&&link.invalidated);
 m=[[MFWorkspaceVisualTransferMonitor alloc]initWithDeadline:0 evaluate:^BOOL{samples++;return NO;}];[lastLink fire];assert(samples==2&&lastLink.invalidated);
 m=[[MFWorkspaceVisualTransferMonitor alloc]initWithDeadline:NSProcessInfo.processInfo.systemUptime+15 evaluate:^BOOL{samples++;return NO;}];link=lastLink;[m invalidate];[link fire];assert(samples==2&&link.invalidated);
 m=[[MFWorkspaceVisualTransferMonitor alloc]initWithDeadline:NSProcessInfo.processInfo.systemUptime+15 evaluate:^BOOL{[NSException raise:@"fixture" format:@"failure"];return NO;}];[lastLink fire];assert(lastLink.invalidated);
 m=[[MFWorkspaceVisualTransferMonitor alloc]initWithDeadline:NSProcessInfo.processInfo.systemUptime+15 evaluate:^BOOL{return NO;}];link=lastLink;__weak id weak=m;m=nil;assert(!weak&&link.invalidated);
 puts("PASS frame observation: exact completion, deadline, explicit cancel, exception isolation and no target retain cycle");
}return 0;}
EOF
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$TMP" -I "$ROOT/SmallWindow/Presentation" \
 "$TMP/test.m" "$ROOT/SmallWindow/Presentation/MFWorkspaceVisualTransferMonitor.m" -o "$TMP/test"
"$TMP/test"
