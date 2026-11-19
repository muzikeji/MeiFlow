#import "MFBarrageCoalescer.h"

static const NSTimeInterval MFBarrageCoalescerIdleSeconds = 60.0;
static const NSTimeInterval MFBarrageCoalescerMinimumTimerDelay = 0.01;

@interface MFBarrageCoalescerEntry : NSObject
@property (nonatomic, copy) NSString *sectionIdentifier;
@property (nonatomic, copy) NSString *sender;
@property (nonatomic, strong) NSDate *lastPublishDate;
@property (nonatomic, strong) NSDate *dueDate;
@property (nonatomic, assign) NSUInteger pending;
@property (nonatomic, copy) NSString *singleTitle;
@property (nonatomic, copy) NSString *singleMessage;
@property (nonatomic, assign) BOOL previewsAllowed;
@property (nonatomic, strong) id latestPayload;
@property (nonatomic, strong) NSDate *latestDate;
@end

@implementation MFBarrageCoalescerEntry

- (void)clearPending {
    self.pending = 0;
    self.dueDate = nil;
    self.singleTitle = nil;
    self.singleMessage = nil;
    self.latestPayload = nil;
    self.latestDate = nil;
}

@end

@interface MFBarrageCoalescer ()
@property (nonatomic, assign) NSTimeInterval window;
@property (nonatomic, assign) NSUInteger maximumSendersPerWindow;
@property (nonatomic, strong, nullable) dispatch_queue_t queue;
@property (nonatomic, copy) MFBarrageCoalescerFlushHandler flushHandler;
@property (nonatomic, strong) NSMutableDictionary<NSString *, MFBarrageCoalescerEntry *> *entries;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSMutableArray<NSDate *> *> *publishDatesBySection;
@property (nonatomic, strong, nullable) NSDate *scheduledFlushDate;
@end

@implementation MFBarrageCoalescer

- (instancetype)initWithWindow:(NSTimeInterval)window
       maximumSendersPerWindow:(NSUInteger)maximumSendersPerWindow
                         queue:(dispatch_queue_t)queue
                  flushHandler:(MFBarrageCoalescerFlushHandler)flushHandler {
    self = [super init];
    if (self != nil) {
        _window = MAX(window, 0.1);
        _maximumSendersPerWindow = MAX(maximumSendersPerWindow, (NSUInteger)1);
        _queue = queue;
        _flushHandler = [flushHandler copy];
        _entries = [NSMutableDictionary dictionary];
        _publishDatesBySection = [NSMutableDictionary dictionary];
    }
    return self;
}

static NSString *MFBarrageCoalescerKey(NSString *sectionIdentifier, NSString *sender) {
    return [NSString stringWithFormat:@"%@\x01%@", sectionIdentifier, sender];
}

// Callers hold the lock.
- (MFBarrageCoalescerEntry *)entryForSectionIdentifier:(NSString *)sectionIdentifier sender:(NSString *)sender {
    NSString *key = MFBarrageCoalescerKey(sectionIdentifier, sender);
    MFBarrageCoalescerEntry *entry = self.entries[key];
    if (entry == nil) {
        entry = [[MFBarrageCoalescerEntry alloc] init];
        entry.sectionIdentifier = sectionIdentifier;
        entry.sender = sender;
        self.entries[key] = entry;
    }
    return entry;
}

// The App's publish dates still inside the window at `date`. Callers hold the lock.
- (NSMutableArray<NSDate *> *)recentPublishDatesForSectionIdentifier:(NSString *)sectionIdentifier date:(NSDate *)date {
    NSMutableArray<NSDate *> *dates = self.publishDatesBySection[sectionIdentifier];
    if (dates == nil) {
        dates = [NSMutableArray array];
        self.publishDatesBySection[sectionIdentifier] = dates;
    }
    while (dates.count > 0 && [date timeIntervalSinceDate:dates.firstObject] >= self.window) {
        [dates removeObjectAtIndex:0];
    }
    return dates;
}

// Callers hold the lock.
- (void)absorbIntoEntry:(MFBarrageCoalescerEntry *)entry title:(NSString *)title message:(NSString *)message
         previewAllowed:(BOOL)previewAllowed payload:(id)payload date:(NSDate *)date dueDate:(NSDate *)dueDate {
    entry.previewsAllowed = previewAllowed && (entry.pending == 0 || entry.previewsAllowed);
    entry.pending += 1;
    entry.singleTitle = entry.pending == 1 ? title : nil;
    entry.singleMessage = entry.pending == 1 ? message : nil;
    entry.latestPayload = payload;
    entry.latestDate = date;
    if (entry.dueDate == nil || [dueDate compare:entry.dueDate] == NSOrderedAscending) {
        entry.dueDate = dueDate;
    }
    [self scheduleFlushAtDate:entry.dueDate];
}

// Callers hold the lock. One timer per due date at most; an earlier need
// schedules its own, a later one waits for the pending timer's flush to
// reschedule.
- (void)scheduleFlushAtDate:(NSDate *)date {
    if (self.queue == nil) return;
    if (self.scheduledFlushDate != nil && [self.scheduledFlushDate compare:date] != NSOrderedDescending) return;
    self.scheduledFlushDate = date;
    NSTimeInterval delay = MAX(date.timeIntervalSinceNow, MFBarrageCoalescerMinimumTimerDelay);
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), self.queue, ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil) return;
        @synchronized (strongSelf) {
            if ([strongSelf.scheduledFlushDate isEqualToDate:date]) strongSelf.scheduledFlushDate = nil;
        }
        [strongSelf flushDueAtDate:[NSDate date]];
    });
}

- (BOOL)admitSectionIdentifier:(NSString *)sectionIdentifier sender:(NSString *)sender
                         title:(NSString *)title message:(NSString *)message previewAllowed:(BOOL)previewAllowed
                       payload:(id)payload date:(NSDate *)date {
    NSString *section = sectionIdentifier ?: @"";
    NSString *who = [sender isKindOfClass:NSString.class]
        ? [sender stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] : @"";
    date = date ?: [NSDate date];
    @synchronized (self) {
        MFBarrageCoalescerEntry *entry = [self entryForSectionIdentifier:section sender:who];
        if (entry.lastPublishDate != nil && [date timeIntervalSinceDate:entry.lastPublishDate] < self.window) {
            [self absorbIntoEntry:entry title:title message:message previewAllowed:previewAllowed payload:payload date:date
                          dueDate:[entry.lastPublishDate dateByAddingTimeInterval:self.window]];
            return NO;
        }
        NSMutableArray<NSDate *> *dates = [self recentPublishDatesForSectionIdentifier:section date:date];
        if (dates.count >= self.maximumSendersPerWindow) {
            MFBarrageCoalescerEntry *sectionEntry = [self entryForSectionIdentifier:section sender:@""];
            NSDate *dueDate = [dates.firstObject dateByAddingTimeInterval:self.window];
            if (sectionEntry.lastPublishDate != nil) {
                NSDate *afterLast = [sectionEntry.lastPublishDate dateByAddingTimeInterval:self.window];
                if ([afterLast compare:dueDate] == NSOrderedDescending && [afterLast compare:date] == NSOrderedDescending) {
                    dueDate = afterLast;
                }
            }
            [self absorbIntoEntry:sectionEntry title:title message:message previewAllowed:previewAllowed
                          payload:payload date:date dueDate:dueDate];
            return NO;
        }
        entry.lastPublishDate = date;
        [dates addObject:date];
        [self scheduleFlushAtDate:[date dateByAddingTimeInterval:MFBarrageCoalescerIdleSeconds]];
        return YES;
    }
}

- (void)flushDueAtDate:(NSDate *)date {
    date = date ?: [NSDate date];
    NSMutableArray<MFBarrageCoalescerEntry *> *due = [NSMutableArray array];
    @synchronized (self) {
        NSDate *nextDue = nil;
        for (NSString *key in self.entries.allKeys) {
            MFBarrageCoalescerEntry *entry = self.entries[key];
            if (entry.pending > 0) {
                if ([entry.dueDate compare:date] != NSOrderedDescending) {
                    MFBarrageCoalescerEntry *snapshot = [[MFBarrageCoalescerEntry alloc] init];
                    snapshot.sectionIdentifier = entry.sectionIdentifier;
                    snapshot.sender = entry.sender;
                    snapshot.pending = entry.pending;
                    snapshot.singleTitle = entry.singleTitle;
                    snapshot.singleMessage = entry.singleMessage;
                    snapshot.previewsAllowed = entry.previewsAllowed;
                    snapshot.latestPayload = entry.latestPayload;
                    snapshot.latestDate = entry.latestDate ?: date;
                    [due addObject:snapshot];
                    [entry clearPending];
                    entry.lastPublishDate = date;
                    [[self recentPublishDatesForSectionIdentifier:entry.sectionIdentifier date:date] addObject:date];
                } else if (nextDue == nil || [entry.dueDate compare:nextDue] == NSOrderedAscending) {
                    nextDue = entry.dueDate;
                }
            } else if (entry.lastPublishDate == nil ||
                       [date timeIntervalSinceDate:entry.lastPublishDate] > MFBarrageCoalescerIdleSeconds) {
                [self.entries removeObjectForKey:key];
            }
        }
        if (nextDue == nil && self.entries.count > 0) {
            nextDue = [date dateByAddingTimeInterval:MFBarrageCoalescerIdleSeconds];
        }
        if (nextDue != nil) [self scheduleFlushAtDate:nextDue];
    }
    [due sortUsingComparator:^NSComparisonResult(MFBarrageCoalescerEntry *a, MFBarrageCoalescerEntry *b) {
        return [a.latestDate compare:b.latestDate];
    }];
    for (MFBarrageCoalescerEntry *snapshot in due) {
        self.flushHandler(snapshot.sectionIdentifier, snapshot.sender, snapshot.pending,
                          snapshot.singleTitle, snapshot.singleMessage, snapshot.previewsAllowed,
                          snapshot.latestPayload, snapshot.latestDate);
    }
}

- (void)discardPendingForSectionIdentifier:(NSString *)sectionIdentifier {
    @synchronized (self) {
        for (MFBarrageCoalescerEntry *entry in self.entries.allValues) {
            if (sectionIdentifier == nil || [entry.sectionIdentifier isEqualToString:sectionIdentifier]) [entry clearPending];
        }
    }
}

- (NSUInteger)pendingCount {
    @synchronized (self) {
        NSUInteger total = 0;
        for (MFBarrageCoalescerEntry *entry in self.entries.allValues) total += entry.pending;
        return total;
    }
}

@end
