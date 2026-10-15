#import "../Runtime/MFLauncherOrbImageStore.h"

#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        fprintf(stderr, "MFLauncherOrbImageStore test failed: %s\n", message.UTF8String);
        exit(1);
    }
}

static CGImageRef MFSolidImage(size_t width, size_t height, CGFloat red) {
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, width, height, 8, 0, space,
        (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGContextSetRGBFillColor(context, red, 0.4, 0.2, 1.0);
    CGContextFillRect(context, CGRectMake(0, 0, width, height));
    CGImageRef image = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    return image;
}

static NSData *MFEncode(CFStringRef type, NSUInteger frames, size_t width, size_t height,
                        double delay) {
    NSMutableData *data = [NSMutableData data];
    CGImageDestinationRef destination = CGImageDestinationCreateWithData(
        (__bridge CFMutableDataRef)data, type, frames, NULL);
    for (NSUInteger index = 0; index < frames; index += 1) {
        CGImageRef image = MFSolidImage(width, height, (CGFloat)index / (CGFloat)MAX(frames, 1));
        NSDictionary *properties = frames > 1 ? @{
            (__bridge NSString *)kCGImagePropertyGIFDictionary: @{
                (__bridge NSString *)kCGImagePropertyGIFDelayTime: @(delay)
            }
        } : nil;
        CGImageDestinationAddImage(destination, image, (__bridge CFDictionaryRef)properties);
        CGImageRelease(image);
    }
    CGImageDestinationFinalize(destination);
    CFRelease(destination);
    return data;
}

static void MFImageFacts(NSData *data, NSString **type, size_t *count, size_t *width, size_t *height) {
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    *type = (__bridge NSString *)CGImageSourceGetType(source);
    *count = CGImageSourceGetCount(source);
    CGImageRef first = CGImageSourceCreateImageAtIndex(source, 0, NULL);
    *width = CGImageGetWidth(first);
    *height = CGImageGetHeight(first);
    CGImageRelease(first);
    CFRelease(source);
}

int main(void) {
    @autoreleasepool {
        NSString *type = nil;
        size_t count = 0, width = 0, height = 0;

        // A large JPEG becomes one PNG frame no larger than the orb.
        BOOL animated = YES;
        NSString *reason = nil;
        NSData *jpeg = MFEncode(CFSTR("public.jpeg"), 1, 1200, 800, 0);
        NSData *fromJPEG = MFLauncherOrbImageNormalizedData(jpeg, &animated, &reason);
        MFImageFacts(fromJPEG, &type, &count, &width, &height);
        MFAssert(fromJPEG != nil && !animated && [type isEqualToString:@"public.png"] && count == 1 &&
                     width == MFLauncherOrbImagePixelSize && height < MFLauncherOrbImagePixelSize,
                 @"a JPEG must become a single PNG frame scaled to the orb");

        // A small PNG keeps its size.
        NSData *png = MFEncode(CFSTR("public.png"), 1, 90, 90, 0);
        NSData *fromPNG = MFLauncherOrbImageNormalizedData(png, &animated, NULL);
        MFImageFacts(fromPNG, &type, &count, &width, &height);
        MFAssert(!animated && count == 1 && width == 90 && height == 90,
                 @"a small PNG must not be enlarged");

        // An animated GIF stays animated, frames scaled, timing kept.
        NSData *gif = MFEncode(CFSTR("com.compuserve.gif"), 6, 400, 400, 0.2);
        NSData *fromGIF = MFLauncherOrbImageNormalizedData(gif, &animated, NULL);
        MFImageFacts(fromGIF, &type, &count, &width, &height);
        NSTimeInterval duration = 0;
        NSArray *frames = MFLauncherOrbImageAnimationFrames(fromGIF, &duration);
        MFAssert(animated && [type isEqualToString:@"com.compuserve.gif"] && count == 6 &&
                     width == MFLauncherOrbImagePixelSize && frames.count == 6 &&
                     fabs(duration - 1.2) < 0.05,
                 @"a GIF must stay animated with scaled frames and its timing");

        // A long GIF is sampled down to the frame cap, total duration kept.
        NSData *longGIF = MFEncode(CFSTR("com.compuserve.gif"), 100, 60, 60, 0.05);
        NSData *fromLong = MFLauncherOrbImageNormalizedData(longGIF, &animated, NULL);
        frames = MFLauncherOrbImageAnimationFrames(fromLong, &duration);
        MFAssert(animated && frames.count == MFLauncherOrbImageMaximumFrames &&
                     fabs(duration - 5.0) < 0.2,
                 @"a long GIF must be sampled to the cap with its duration kept");

        // Not an image, empty or oversized input fails with a reason.
        reason = nil;
        MFAssert(MFLauncherOrbImageNormalizedData([@"not an image" dataUsingEncoding:NSUTF8StringEncoding], NULL, &reason) == nil &&
                     reason.length > 0, @"text must be rejected with a reason");
        MFAssert(MFLauncherOrbImageNormalizedData([NSData data], NULL, NULL) == nil, @"empty data must be rejected");
        NSMutableData *huge = [NSMutableData dataWithLength:MFLauncherOrbImageMaximumInputBytes + 1];
        reason = nil;
        MFAssert(MFLauncherOrbImageNormalizedData(huge, NULL, &reason) == nil && [reason containsString:@"20 MB"],
                 @"oversized input must be rejected before decoding");

        // Save / current / reset in a scratch directory; one kind at a time.
        NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
        [NSFileManager.defaultManager createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:NULL];
        MFAssert(MFLauncherOrbImageCurrentPath(directory, NULL) == nil, @"no custom image means the panda");
        MFAssert(MFLauncherOrbImageSave(directory, fromPNG, NO, NULL), @"saving a PNG must succeed");
        BOOL currentAnimated = YES;
        NSString *current = MFLauncherOrbImageCurrentPath(directory, &currentAnimated);
        MFAssert([current.lastPathComponent isEqualToString:MFLauncherOrbImageStaticFileName] && !currentAnimated,
                 @"the saved PNG must be current");
        MFAssert(MFLauncherOrbImageSave(directory, fromGIF, YES, NULL), @"saving a GIF must succeed");
        current = MFLauncherOrbImageCurrentPath(directory, &currentAnimated);
        MFAssert([current.lastPathComponent isEqualToString:MFLauncherOrbImageAnimatedFileName] && currentAnimated &&
                     ![NSFileManager.defaultManager fileExistsAtPath:
                         [directory stringByAppendingPathComponent:MFLauncherOrbImageStaticFileName]],
                 @"saving a GIF must replace the PNG");
        MFAssert(MFLauncherOrbImageReset(directory) && MFLauncherOrbImageCurrentPath(directory, NULL) == nil,
                 @"reset must bring back the panda");
        [NSFileManager.defaultManager removeItemAtPath:directory error:NULL];
        puts("MFLauncherOrbImageStore tests passed");
    }
    return 0;
}
