#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// The custom image of the landscape launcher orb (the panda by default).
// Settings normalizes a picked jpg / png / gif and stores it here; SpringBoard
// reads it when the orb is built and again on MF_NOTIFY_LAUNCHER_ORB_IMAGE_CHANGED.
// No file means the bundled panda.

// Pixel size of the stored image: the 58 pt orb at 3x.
FOUNDATION_EXPORT NSUInteger const MFLauncherOrbImagePixelSize;
// Largest picked file accepted before decoding.
FOUNDATION_EXPORT NSUInteger const MFLauncherOrbImageMaximumInputBytes;
// An animated image keeps at most this many frames (evenly sampled, total
// duration preserved) so the decoded animation stays small in SpringBoard.
FOUNDATION_EXPORT NSUInteger const MFLauncherOrbImageMaximumFrames;

FOUNDATION_EXPORT NSString * const MFLauncherOrbImageStaticFileName;   // ...launcher-orb.png
FOUNDATION_EXPORT NSString * const MFLauncherOrbImageAnimatedFileName; // ...launcher-orb.gif

// /var/mobile/Library/Preferences
FOUNDATION_EXPORT NSString *MFLauncherOrbImageDefaultDirectory(void);

// A PNG (one frame) or GIF (several frames, loop forever) at most
// MFLauncherOrbImagePixelSize on its longer side, or nil with a user-facing
// reason. Accepts anything ImageIO decodes; the UI offers jpg / png / gif.
FOUNDATION_EXPORT NSData * _Nullable MFLauncherOrbImageNormalizedData(
    NSData *input, BOOL * _Nullable animated, NSString * _Nullable * _Nullable failureReason);

// Stores normalized data (removing the other kind) and posts the change notice.
FOUNDATION_EXPORT BOOL MFLauncherOrbImageSave(NSString *directory, NSData *normalized,
                                              BOOL animated, NSString * _Nullable * _Nullable failureReason);
// Removes the custom image (back to the panda) and posts the change notice.
FOUNDATION_EXPORT BOOL MFLauncherOrbImageReset(NSString *directory);
// The stored custom image, or nil for the panda. GIF wins if both exist.
FOUNDATION_EXPORT NSString * _Nullable MFLauncherOrbImageCurrentPath(NSString *directory,
                                                                     BOOL * _Nullable animated);

// Decoded frames of a stored GIF for display: CGImageRefs (bridged) and the
// total duration in seconds. nil when the data has fewer than two frames.
FOUNDATION_EXPORT NSArray * _Nullable MFLauncherOrbImageAnimationFrames(NSData *data,
                                                                       NSTimeInterval * _Nullable duration);

NS_ASSUME_NONNULL_END
