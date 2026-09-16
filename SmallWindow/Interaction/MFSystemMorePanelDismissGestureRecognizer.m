#import "MFSystemMorePanelDismissGestureRecognizer.h"
#import "MFSystemMiniGestureRecognizer+Subclassing.h"
@implementation MFSystemMorePanelDismissGestureRecognizer
+ (instancetype)sharedRecognizer {
    static id recognizer;static dispatch_once_t once;
    dispatch_once(&once,^{recognizer=[[self alloc] initPrivate];});return recognizer;
}
- (BOOL)respectsKeyboardPriority { return NO; }
- (MFSystemMiniGestureIntent)releaseIntentForTouch:(UITouch *)touch {
    (void)touch;return MFSystemMiniGestureIntentNone;
}
@end
