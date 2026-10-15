#import "MFLauncherOrbImageStore.h"

#import "MFConstants.h"

#import <CoreFoundation/CoreFoundation.h>
#import <ImageIO/ImageIO.h>

NSUInteger const MFLauncherOrbImagePixelSize = 174;
NSUInteger const MFLauncherOrbImageMaximumInputBytes = 20 * 1024 * 1024;
NSUInteger const MFLauncherOrbImageMaximumFrames = 48;

NSString * const MFLauncherOrbImageStaticFileName = @"com.xcode.meiflow.launcher-orb.png";
NSString * const MFLauncherOrbImageAnimatedFileName = @"com.xcode.meiflow.launcher-orb.gif";

static CFStringRef const MFLauncherOrbPNGType = CFSTR("public.png");
static CFStringRef const MFLauncherOrbGIFType = CFSTR("com.compuserve.gif");

NSString *MFLauncherOrbImageDefaultDirectory(void) {
    return @"/var/mobile/Library/Preferences";
}

static void MFLauncherOrbSetReason(NSString **failureReason, NSString *reason) {
    if (failureReason != NULL) *failureReason = reason;
}

// Seconds frame `index` stays on screen (GIF or APNG); browsers' 0.1 s for
// missing or near-zero delays.
static NSTimeInterval MFLauncherOrbFrameDelay(CGImageSourceRef source, size_t index) {
    NSDictionary *properties = CFBridgingRelease(
        CGImageSourceCopyPropertiesAtIndex(source, index, NULL));
    NSDictionary *gif = properties[(__bridge NSString *)kCGImagePropertyGIFDictionary];
    NSDictionary *png = properties[(__bridge NSString *)kCGImagePropertyPNGDictionary];
    NSNumber *delay =
        gif[(__bridge NSString *)kCGImagePropertyGIFUnclampedDelayTime] ?:
        gif[(__bridge NSString *)kCGImagePropertyGIFDelayTime] ?:
        png[(__bridge NSString *)kCGImagePropertyAPNGUnclampedDelayTime] ?:
        png[(__bridge NSString *)kCGImagePropertyAPNGDelayTime];
    double value = [delay isKindOfClass:NSNumber.class] ? delay.doubleValue : 0.0;
    return value < 0.02 ? 0.1 : value;
}

static CGImageRef MFLauncherOrbCopyScaledFrame(CGImageSourceRef source, size_t index) {
    NSDictionary *options = @{
        (__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
        (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform: @YES,
        (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize: @(MFLauncherOrbImagePixelSize),
        (__bridge NSString *)kCGImageSourceShouldCacheImmediately: @YES,
    };
    return CGImageSourceCreateThumbnailAtIndex(source, index, (__bridge CFDictionaryRef)options);
}

NSData *MFLauncherOrbImageNormalizedData(NSData *input, BOOL *animated, NSString **failureReason) {
    if (animated != NULL) *animated = NO;
    if (![input isKindOfClass:NSData.class] || input.length == 0) {
        MFLauncherOrbSetReason(failureReason, @"没有读到图片数据。");
        return nil;
    }
    if (input.length > MFLauncherOrbImageMaximumInputBytes) {
        MFLauncherOrbSetReason(failureReason, @"图片超过 20 MB，请换一张较小的图片。");
        return nil;
    }
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)input, NULL);
    size_t count = source == NULL ? 0 : CGImageSourceGetCount(source);
    if (source == NULL || count == 0) {
        if (source != NULL) CFRelease(source);
        MFLauncherOrbSetReason(failureReason, @"无法识别这张图片，请选择 jpg、png 或 gif。");
        return nil;
    }

    // Evenly sampled frames; each kept frame also shows the dropped ones' time.
    size_t kept = MIN(count, (size_t)MFLauncherOrbImageMaximumFrames);
    NSMutableArray *frames = [NSMutableArray arrayWithCapacity:kept];
    NSMutableArray<NSNumber *> *delays = [NSMutableArray arrayWithCapacity:kept];
    for (size_t slot = 0; slot < kept; slot += 1) {
        size_t first = slot * count / kept;
        size_t next = (slot + 1) * count / kept;
        CGImageRef frame = MFLauncherOrbCopyScaledFrame(source, first);
        if (frame == NULL) continue;
        NSTimeInterval delay = 0.0;
        for (size_t index = first; index < MAX(next, first + 1); index += 1) {
            delay += MFLauncherOrbFrameDelay(source, index);
        }
        [frames addObject:(__bridge_transfer id)frame];
        [delays addObject:@(delay)];
    }
    CFRelease(source);
    if (frames.count == 0) {
        MFLauncherOrbSetReason(failureReason, @"无法解码这张图片。");
        return nil;
    }

    BOOL isAnimated = frames.count > 1;
    NSMutableData *output = [NSMutableData data];
    CGImageDestinationRef destination = CGImageDestinationCreateWithData(
        (__bridge CFMutableDataRef)output,
        isAnimated ? MFLauncherOrbGIFType : MFLauncherOrbPNGType,
        frames.count, NULL);
    if (destination == NULL) {
        MFLauncherOrbSetReason(failureReason, @"无法生成图标文件。");
        return nil;
    }
    if (isAnimated) {
        NSDictionary *fileProperties = @{
            (__bridge NSString *)kCGImagePropertyGIFDictionary: @{
                (__bridge NSString *)kCGImagePropertyGIFLoopCount: @0
            }
        };
        CGImageDestinationSetProperties(destination, (__bridge CFDictionaryRef)fileProperties);
    }
    for (NSUInteger index = 0; index < frames.count; index += 1) {
        NSDictionary *frameProperties = isAnimated ? @{
            (__bridge NSString *)kCGImagePropertyGIFDictionary: @{
                (__bridge NSString *)kCGImagePropertyGIFDelayTime: delays[index],
                (__bridge NSString *)kCGImagePropertyGIFUnclampedDelayTime: delays[index]
            }
        } : nil;
        CGImageDestinationAddImage(destination, (__bridge CGImageRef)frames[index],
                                   (__bridge CFDictionaryRef)frameProperties);
    }
    BOOL finalized = CGImageDestinationFinalize(destination);
    CFRelease(destination);
    if (!finalized || output.length == 0) {
        MFLauncherOrbSetReason(failureReason, @"无法生成图标文件。");
        return nil;
    }
    if (animated != NULL) *animated = isAnimated;
    return output;
}

static void MFLauncherOrbPostChange(void) {
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        CFSTR(MF_NOTIFY_LAUNCHER_ORB_IMAGE_CHANGED), NULL, NULL, true);
}

BOOL MFLauncherOrbImageSave(NSString *directory, NSData *normalized, BOOL animated,
                            NSString **failureReason) {
    if (directory.length == 0 || normalized.length == 0) {
        MFLauncherOrbSetReason(failureReason, @"没有可保存的图标。");
        return NO;
    }
    NSString *target = [directory stringByAppendingPathComponent:
        animated ? MFLauncherOrbImageAnimatedFileName : MFLauncherOrbImageStaticFileName];
    NSString *other = [directory stringByAppendingPathComponent:
        animated ? MFLauncherOrbImageStaticFileName : MFLauncherOrbImageAnimatedFileName];
    NSError *error = nil;
    if (![normalized writeToFile:target options:NSDataWritingAtomic error:&error]) {
        MFLauncherOrbSetReason(failureReason, [NSString stringWithFormat:@"保存失败：%@",
            error.localizedDescription ?: @"无法写入"]);
        return NO;
    }
    [NSFileManager.defaultManager removeItemAtPath:other error:NULL];
    MFLauncherOrbPostChange();
    return YES;
}

BOOL MFLauncherOrbImageReset(NSString *directory) {
    BOOL removed = YES;
    for (NSString *name in @[MFLauncherOrbImageStaticFileName, MFLauncherOrbImageAnimatedFileName]) {
        NSString *path = [directory stringByAppendingPathComponent:name];
        if ([NSFileManager.defaultManager fileExistsAtPath:path] &&
            ![NSFileManager.defaultManager removeItemAtPath:path error:NULL]) {
            removed = NO;
        }
    }
    MFLauncherOrbPostChange();
    return removed;
}

NSString *MFLauncherOrbImageCurrentPath(NSString *directory, BOOL *animated) {
    if (animated != NULL) *animated = NO;
    if (directory.length == 0) return nil;
    NSString *gif = [directory stringByAppendingPathComponent:MFLauncherOrbImageAnimatedFileName];
    if ([NSFileManager.defaultManager fileExistsAtPath:gif]) {
        if (animated != NULL) *animated = YES;
        return gif;
    }
    NSString *png = [directory stringByAppendingPathComponent:MFLauncherOrbImageStaticFileName];
    return [NSFileManager.defaultManager fileExistsAtPath:png] ? png : nil;
}

NSArray *MFLauncherOrbImageAnimationFrames(NSData *data, NSTimeInterval *duration) {
    if (duration != NULL) *duration = 0.0;
    if (data.length == 0) return nil;
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    if (source == NULL) return nil;
    size_t count = MIN(CGImageSourceGetCount(source), (size_t)MFLauncherOrbImageMaximumFrames);
    if (count < 2) {
        CFRelease(source);
        return nil;
    }
    NSMutableArray *frames = [NSMutableArray arrayWithCapacity:count];
    NSTimeInterval total = 0.0;
    for (size_t index = 0; index < count; index += 1) {
        CGImageRef frame = CGImageSourceCreateImageAtIndex(source, index, NULL);
        if (frame == NULL) continue;
        [frames addObject:(__bridge_transfer id)frame];
        total += MFLauncherOrbFrameDelay(source, index);
    }
    CFRelease(source);
    if (frames.count < 2) return nil;
    if (duration != NULL) *duration = total;
    return frames;
}
