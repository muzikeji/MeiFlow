#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// A summary that is due: `count` notifications absorbed since the sender's
// (with an empty sender, the App's) last published barrage. Only a lone
// follow-up needs its original text; previewsAllowed covers every absorbed item.
typedef void (^MFBarrageCoalescerFlushHandler)(NSString *sectionIdentifier, NSString *sender,
                                               NSUInteger count, NSString * _Nullable singleTitle,
                                               NSString * _Nullable singleMessage, BOOL previewsAllowed,
                                               id _Nullable latestPayload, NSDate *date);

// SpringBoard-side burst coalescing. A sender's first notification publishes
// at once; the ones that follow inside `window` are absorbed and summarized
// when the window closes. Once `maximumSendersPerWindow` barrages of one App
// have published inside the window, further senders are absorbed into an
// App-level summary. Every method is safe on any thread.
@interface MFBarrageCoalescer : NSObject

// `queue` runs the flush timers and the handler; nil runs no timers, so the
// owner (tests) calls -flushDueAtDate: itself.
- (instancetype)initWithWindow:(NSTimeInterval)window
       maximumSendersPerWindow:(NSUInteger)maximumSendersPerWindow
                         queue:(nullable dispatch_queue_t)queue
                  flushHandler:(MFBarrageCoalescerFlushHandler)flushHandler;
// YES: publish this notification now. NO: absorbed; a summary follows. The
// payload is opaque to the coalescer and comes back with the summary.
- (BOOL)admitSectionIdentifier:(NSString *)sectionIdentifier
                        sender:(nullable NSString *)sender
                         title:(nullable NSString *)title
                       message:(nullable NSString *)message
                previewAllowed:(BOOL)previewAllowed
                       payload:(nullable id)payload
                          date:(NSDate *)date;
// Emits every summary whose window has closed at `date`; the timers call it.
- (void)flushDueAtDate:(NSDate *)date;
- (void)discardPendingForSectionIdentifier:(nullable NSString *)sectionIdentifier;
@property (nonatomic, assign, readonly) NSUInteger pendingCount;

@end

NS_ASSUME_NONNULL_END
