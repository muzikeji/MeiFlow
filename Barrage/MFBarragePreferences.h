#import <Foundation/Foundation.h>

#import "MFBarrageComposer.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const MFBarragePreferencesDidReloadNotification;

// SpringBoard's cached view of the barrage preferences. A notification used
// to synchronize and read seven keys on the publishing queue every time; the
// cache loads once and again when the settings page posts
// com.xcode.meiflow/preferences.changed. Every getter is safe on any thread.
@interface MFBarragePreferences : NSObject

// The production domain (com.xcode.meiflow), observing the change notice.
+ (instancetype)sharedPreferences;
// Any domain, no observer: tests reload by hand.
- (instancetype)initWithDomain:(NSString *)domain;

@property (nonatomic, assign, readonly) BOOL enabled;                       // BarrageEnabled, YES
@property (nonatomic, assign, readonly) BOOL hidesWhenCaptured;             // BarrageHideWhenCaptured, YES
@property (nonatomic, assign, readonly) BOOL tapOpenEnabled;                // BarrageTapOpenEnabled, YES
@property (nonatomic, assign, readonly) MFBarrageDisplayFormat displayFormat; // BarrageDisplayFormat, follow-system
@property (nonatomic, assign, readonly) NSUInteger maximumCharacters;       // BarrageMaximumCharacters, 80
@property (nonatomic, assign, readonly) NSUInteger reloadCount;
// BarrageSource.<bundle>, YES when unset.
- (BOOL)sourceEnabledForSectionIdentifier:(NSString *)sectionIdentifier;
// The keys the App renders with (lanes, speed, colour, height, width ratio,
// maximum characters, the capture rule, whether a tap opens the conversation);
// never the sources or the master switch.
- (NSDictionary<NSString *, id> *)renderingConfiguration;
- (void)reload;

@end

NS_ASSUME_NONNULL_END
