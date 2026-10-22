#import "QuickReply/SpringBoard/MFNotificationUnreadQueue.h"
#import "Notification/MFNotificationGesturePolicy.h"
#import "SmallWindow/Geometry/MFSmallWindowPresentationMetrics.h"
#import "SmallWindow/Geometry/MFSmallWindowPresentationGeometry.h"
#import "SmallWindow/Geometry/MFSmallWindowTransitionGeometry.h"
#include <assert.h>
#include <math.h>
int main(void){@autoreleasepool{
 for(long t=-1;t<10;t++)assert(MFNotificationTriggerIsPullDown(t)==(t==6));
 MFSmallWindowPresentationGeometry g=MFSmallWindowCalculatePresentationGeometry(
  (MFSmallWindowGeometryRect){0,0,393,852},(MFSmallWindowGeometryRect){0,59,393,759},
  (MFSmallWindowGeometrySize){393,852},MF_SMALL_WINDOW_DEFAULT_SCALE,MF_SMALL_WINDOW_DEFAULT_CENTER_X_RATIO,MF_SMALL_WINDOW_DEFAULT_CENTER_Y_RATIO,-1);
 assert(g.valid&&fabs(g.contentVisualFrame.width/393-.603)<.003);
 assert(fabs(g.contentVisualFrame.y/852-.160)<.005);
 assert(fabs(MF_SMALL_WINDOW_DEFAULT_PANDA_Y_RATIO-.16)<.0001);
 MFSmallWindowTransitionPose target={200,200,.461,0,0,1};
 assert(MFSmallWindowTransitionPoseMatches(target,target));
 MFSmallWindowTransitionPose wrong=target;wrong.scale=.5;assert(!MFSmallWindowTransitionPoseMatches(wrong,target));
 __block BOOL busy=YES,usable=YES;__block NSUInteger sent=0,discarded=0;
 MFNotificationUnreadQueue *q=[[MFNotificationUnreadQueue alloc] initWithSubmit:^BOOL(NSString*b,NSString*c,dispatch_block_t done){(void)b;(void)c;if(busy)return NO;sent++;done();return YES;} usable:^BOOL(NSString*b,NSString*c){(void)b;(void)c;return usable;} discard:^(NSString*b,NSString*c){(void)b;(void)c;discarded++;}];
 assert([q enqueueBundle:@"qq" challenge:@"A"]);assert([q enqueueBundle:@"qq" challenge:@"B"]);
 assert([q enqueueBundle:@"qq" challenge:@"A"]);assert(q.count==2&&sent==0);
 busy=NO;[q drain];assert(q.count==0&&sent==2);
 busy=YES;[q enqueueBundle:@"wechat" challenge:@"C"];usable=NO;[q drain];assert(q.count==0&&discarded==1);
 usable=YES;for(int i=0;i<6;i++)assert(([q enqueueBundle:@"qq" challenge:[NSString stringWithFormat:@"%d",i]]));
 assert(![q enqueueBundle:@"qq" challenge:@"overflow"]&&q.count==6&&discarded==2);
 usable=NO;[q drain];assert(q.count==0&&discarded==8);
 puts("PASS defaults, verified pull-down trigger, aspect-fit pose, queued unread busy/rebind/expiry/capacity");
}}
