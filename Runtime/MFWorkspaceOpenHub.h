#import <Foundation/Foundation.h>
#import <objc/runtime.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^MFWorkspaceOpenContinuation)(void);

/// What a subscriber receives for one Workspace open route. It must call
/// `next` exactly once, synchronously; whatever it does before and after
/// (an observation, a diagnostic scope) is its own, and it must not change
/// the arguments.
@protocol MFWorkspaceOpenSubscriber <NSObject>
- (void)workspaceOpenRoute:(NSString *)route
                  selector:(SEL)selector
                  receiver:(id)receiver
                   request:(id)request
                   options:(id)options
        activationSettings:(id)settings
                    origin:(id)origin
                    result:(id)result
                      next:(MFWorkspaceOpenContinuation)next;
@end

/// One hook per SBMainWorkspace open route for every subscriber (2026-10-12
/// plan M1, audit R5, 2026-10-26). The three routes are the generic, trusted
/// and untrusted open requests. The hub installs each hook once on the first
/// subscription, when the route's method has the shape `v@:@@@@@?`; a
/// subscriber added later wraps the earlier ones — it runs first before the
/// native route and last after it — which is the nesting two separately
/// installed hooks had. Each subscriber keeps its own contract check and only
/// takes part in a route that passes it.
@interface MFWorkspaceOpenHub : NSObject

+ (instancetype)sharedHub;

/// Adds the subscriber (once) and installs the hooks if not yet installed.
/// Main thread.
- (void)addSubscriber:(id<MFWorkspaceOpenSubscriber>)subscriber;

/// Per route name: selector, types, contractComplete, installed.
@property (nonatomic, copy, readonly) NSDictionary<NSString *, NSDictionary<NSString *, id> *> *contracts;
/// YES once at least one route's hook is installed.
@property (nonatomic, readonly) BOOL hooksInstalled;

/// The route name for a selector (generic / trusted / untrusted), nil otherwise.
+ (nullable NSString *)routeNameForSelector:(SEL)selector;
/// The typed contract of a route method: returns void, five object arguments.
+ (BOOL)routeContractForMethod:(nullable Method)method;
/// The method's type encoding, "" when there is no method.
+ (NSString *)methodTypes:(nullable Method)method;

@end

NS_ASSUME_NONNULL_END
