#import <Foundation/Foundation.h>

@class BBBulletin;
@class BBServer;

NS_ASSUME_NONNULL_BEGIN

// A tapped barrage that SpringBoard still remembers: the bulletin behind it
// (nil for an App-level summary that kept none) and whether it names one
// conversation. Runs on the main thread.
typedef void (^MFBarrageOpenHandler)(id _Nullable bulletin, NSString *sectionIdentifier,
                                     BOOL conversationGoal);

// The SpringBoard half of the notification barrage: which published bulletins
// become barrages, the one line each shows (composed here with the App's own
// "Show Previews"; title and message never leave SpringBoard), burst
// coalescing, publishing to the foreground App, and the bulletins kept so a
// tapped barrage can open its conversation. SpringBoard only.
@interface MFBarrageSpringBoardPipeline : NSObject

// Notes the load time (bulletins published earlier are not shown) and the
// monitored sections, loads the preference cache and the coalescer.
+ (void)start;
@property (class, nonatomic, copy, readonly) NSSet<NSString *> *monitoredSectionIdentifiers;
// Installs the bridge's open-request handler; `handler` receives the tapped
// barrages whose bulletin is still remembered for the same section.
+ (void)setOpenHandler:(MFBarrageOpenHandler)handler;
// BBServer published `bulletin` to `destinations`.
+ (void)handlePublishedBulletin:(BBBulletin *)bulletin
                         server:(BBServer *)server
                   destinations:(unsigned long long)destinations;

@end

NS_ASSUME_NONNULL_END
