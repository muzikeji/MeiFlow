#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
@interface MFTestDisplayLink : NSObject
@property CFTimeInterval timestamp;
+ (instancetype)displayLinkWithTarget:(id)target selector:(SEL)selector;
- (void)addToRunLoop:(NSRunLoop *)loop forMode:(NSString *)mode;
- (void)invalidate;
@end
@implementation MFTestDisplayLink
+ (instancetype)displayLinkWithTarget:(id)target selector:(SEL)selector{(void)target;(void)selector;return [self new];}
- (void)addToRunLoop:(NSRunLoop *)loop forMode:(NSString *)mode{(void)loop;(void)mode;}
- (void)invalidate{}
@end
#define CADisplayLink MFTestDisplayLink
#import "SmallWindow/Presentation/MFSmallWindowVisualTransition.m"
#undef CADisplayLink
