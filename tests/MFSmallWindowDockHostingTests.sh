#!/bin/sh
set -eu
MF_TEST_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TEST_TMP=$(mktemp -d /private/tmp/mf-dock-hosting.XXXXXX)
trap 'rm -rf "$MF_TEST_TMP"' EXIT HUP INT TERM
python3 - "$MF_TEST_ROOT" "$MF_TEST_TMP/test.m" <<'PY'
from pathlib import Path
import sys
root=Path(sys.argv[1]); source=(root/'SmallWindow/Core/MFSmallWindowSessionContext.m').read_text()
a=source.index('- (void)setPresenter:'); b=source.index('- (void)setTransitionInFlight:',a)
setter=source[a:b]
service=(root/'SmallWindow/Service/MFSmallWindowService.m').read_text()
marker='- (void)replacePresenter:'
helper=''
if marker in service:
 a=service.index(marker)
 direct=service.index('- (void)replacePresenterDirect:',a)
 b=service.index('\n}\n',direct)+3
 helper=service[a:b]
head=r'''#import <Foundation/Foundation.h>
#import "MFSmallWindowRouterStateStub.h"
#include <assert.h>
static NSMutableArray *events;
@protocol MFQuickSessionDockHosting @end
@interface MFSmallWindowShellPresenter : NSObject <MFQuickSessionDockHosting>
@property BOOL quickSessionDockTransitionActive;
@end
@implementation MFSmallWindowShellPresenter @end
@interface MFQuickSessionDockCoordinator : NSObject
+ (instancetype)coordinatorForBundleIdentifier:(NSString *)bundle;
- (void)start;
- (void)detachPresenterIfCurrent:(id)p;
- (void)attachPresenter:(id)p;
@end
@implementation MFQuickSessionDockCoordinator
+ (instancetype)coordinatorForBundleIdentifier:(NSString *)bundle { assert([bundle isEqual:@"test.platform"]); [events addObject:@"lookup"];return [self new]; }
- (void)start { [events addObject:@"start"]; }
- (void)detachPresenterIfCurrent:(id)p { assert(p);[events addObject:@"detach"]; }
- (void)attachPresenter:(id)p { assert(p);[events addObject:@"attach"]; }
@end
typedef NSInteger MFQuickReplyPlatform;
static const __attribute__((unused)) MFQuickReplyPlatform MFQuickReplyPlatformUnknown=0;
static __attribute__((unused)) MFQuickReplyPlatform MFQuickReplyPlatformFromBundleIdentifier(NSString *bundle) { return [bundle isEqual:@"test.platform"] ? 1 : 0; }
static __attribute__((unused)) BOOL MFQuickReplyBundleOwnsDock(NSString *bundle) { return [bundle isEqual:@"test.platform"]; }
@interface MFSmallWindowSessionContext : NSObject
@property(copy) NSString *bundleIdentifier;
@property(nonatomic,strong) MFSmallWindowShellPresenter *presenter;
@property BOOL transitionInFlight;
@end
@implementation MFSmallWindowSessionContext
@synthesize presenter = _presenter;
@synthesize transitionInFlight = _transitionInFlight;
'''
body=head+setter+'\n@end\n'
if helper:
 body+='''@interface MFSmallWindowWorkerExecution:NSObject
- (BOOL)replacePresenter:(id)p inContext:(id)c reason:(id)r;
@end
@interface MFSmallWindowWorker:NSObject
@property(nonatomic,strong) MFSmallWindowWorkerExecution *execution;
@property(nonatomic,strong) MFSmallWindowSessionContext *context;
- (BOOL)replacePresenter:(id)p inContext:(id)c reason:(id)r;
@end
@interface AuditService:NSObject
@property(nonatomic,strong) MFSmallWindowWorker *workerComponent;
@property(nonatomic,strong) NSMutableDictionary *workersByBundle;
@end
MF_ROUTER_STATE_STUB(AuditService)
@interface Facade:NSObject
@property(nonatomic,strong) MFSmallWindowWorker *workerComponent;
@end
@implementation Facade @end
@implementation MFSmallWindowWorkerExecution
- (BOOL)replacePresenter:(id)p inContext:(id)c reason:(id)r {(void)p;(void)c;(void)r;return NO;}
@end
@implementation MFSmallWindowWorker
// The Worker's execution owns the Dock binding (MFSmallWindowWorkerExecution);
// here it only records that the root façade handed the binding to it.
- (BOOL)replacePresenter:(id)p inContext:(MFSmallWindowSessionContext *)c reason:(id)r {
 (void)r; if (self.context != c) return NO; if (c.presenter == p) return YES; [events addObject:@"worker-replace"]; c.presenter = p; return YES;
}
@end
@implementation AuditService
'''+helper+'\n@end\n'
body+=r'''int main(void) { @autoreleasepool {
 events=[NSMutableArray new]; MFSmallWindowSessionContext *c=[MFSmallWindowSessionContext new];c.bundleIdentifier=@"test.platform";c.transitionInFlight=YES;
 MFSmallWindowShellPresenter *first=[MFSmallWindowShellPresenter new];c.presenter=first;
 assert(events.count==0);assert(first.quickSessionDockTransitionActive);
'''
if helper:
 body+=r'''AuditService *service=[AuditService new];MFSmallWindowShellPresenter *second=[MFSmallWindowShellPresenter new];
 MFSmallWindowWorker *owner=[MFSmallWindowWorker new];owner.context=c;Facade *facade=[Facade new];facade.workerComponent=owner;
 service.workersByBundle=[@{@"test.platform":facade,@"test.no-dock":facade} mutableCopy];
 // The root façade (no workerComponent) binds through the Worker that owns the Context.
 [service replacePresenter:second inContext:c];
 assert(([events isEqual:@[@"worker-replace"]]));assert(c.presenter==second);
 [events removeAllObjects];[service replacePresenter:second inContext:c];assert(events.count==0);
 [service replacePresenter:nil inContext:c];assert(([events isEqual:@[@"worker-replace"]]));assert(c.presenter==nil);
 [events removeAllObjects];c.bundleIdentifier=@"test.no-dock";[service replacePresenter:first inContext:c];assert(([events isEqual:@[@"worker-replace"]]));assert(c.presenter==first);
 // A Context without a registered Worker is left alone.
 [events removeAllObjects];MFSmallWindowSessionContext *orphan=[MFSmallWindowSessionContext new];orphan.bundleIdentifier=@"test.orphan";
 [service replacePresenter:second inContext:orphan];assert(events.count==0);assert(orphan.presenter==nil);
'''
body+='puts("MFSmallWindowDockHostingTests passed");return 0;} }\n'
Path(sys.argv[2]).write_text(body)
PY
cc -I "$(dirname -- "$0")/fixtures" -fobjc-arc -Wall -Wextra -Werror -framework Foundation "$MF_TEST_TMP/test.m" -o "$MF_TEST_TMP/test"
"$MF_TEST_TMP/test"
