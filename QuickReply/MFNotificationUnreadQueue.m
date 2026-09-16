#import "MFNotificationUnreadQueue.h"
@interface MFNotificationUnreadQueue ()
@property(nonatomic,copy) BOOL (^submit)(NSString *,NSString *,dispatch_block_t);
@property(nonatomic,copy) BOOL (^usable)(NSString *,NSString *);
@property(nonatomic,copy) void (^discard)(NSString *,NSString *);
@property(nonatomic,strong) NSMutableArray<NSDictionary *> *entries;
@property(nonatomic) BOOL draining,scheduled;
@end
@implementation MFNotificationUnreadQueue
- (instancetype)initWithSubmit:(BOOL (^)(NSString *,NSString *,dispatch_block_t))submit
                         usable:(BOOL (^)(NSString *,NSString *))usable
                        discard:(void (^)(NSString *,NSString *))discard {
    self=[super init];if(self){_submit=[submit copy];_usable=[usable copy];_discard=[discard copy];_entries=[NSMutableArray array];}return self;
}
- (NSUInteger)count {return self.entries.count;}
- (BOOL)enqueueBundle:(NSString *)bundle challenge:(NSString *)challenge {
    NSAssert(NSThread.isMainThread,@"Unread intents belong to the main queue");
    if(bundle.length==0||challenge.length==0)return NO;
    for(NSDictionary *entry in self.entries)
        if([entry[@"bundle"] isEqual:bundle]&&[entry[@"challenge"] isEqual:challenge])return YES;
    if(self.entries.count>=6){self.discard(bundle,challenge);return NO;}
    [self.entries addObject:@{@"bundle":bundle,@"challenge":challenge}];
    [self drain];return YES;
}
- (void)drain {
    NSAssert(NSThread.isMainThread,@"Unread intents belong to the main queue");
    if(self.draining)return;self.draining=YES;
    __weak typeof(self) weakSelf=self;
    for(NSDictionary *entry in self.entries.copy){
        NSString *bundle=entry[@"bundle"],*challenge=entry[@"challenge"];
        if(!self.usable(bundle,challenge)){
            [self.entries removeObjectIdenticalTo:entry];self.discard(bundle,challenge);continue;
        }
        BOOL accepted=self.submit(bundle,challenge,^{
            dispatch_async(dispatch_get_main_queue(), ^{[weakSelf drain];});
        });
        if(accepted)[self.entries removeObjectIdenticalTo:entry];
    }
    self.draining=NO;
    if(self.entries.count>0&&!self.scheduled){
        self.scheduled=YES;
        // Only while bounded, unexpired work exists. Completion also wakes us;
        // this covers a navigation owned by a different producer releasing its slot.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(0.25*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
            typeof(self) self=weakSelf;if(!self)return;self.scheduled=NO;[self drain];
        });
    }
}
@end
