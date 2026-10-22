#import "MFSmallWindowService.h"
#import "Notification/MFNotificationWindowOpening.h"

NS_ASSUME_NONNULL_BEGIN

// The small window as the notification module's window opener (audit D3): the
// goals map onto the request goals and the calls land on the admission
// boundary in MFSmallWindowService.h.
@interface MFSmallWindowService (NotificationOpening) <MFNotificationWindowOpening>
@end

NS_ASSUME_NONNULL_END
