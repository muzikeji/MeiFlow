#import "MFQuickReplyRuntimeValues.h"

#import "../Shared/MFQuickReplyLimits.h"

#import <UIKit/UIKit.h>

#include <CoreFoundation/CoreFoundation.h>

BOOL MFQuickReplyIdentityComponentIsValid(NSString *value,
                                          NSUInteger minimumLength) {
    return [value isKindOfClass:NSString.class] &&
        value.length >= minimumLength && value.length <= 128 &&
        [value lengthOfBytesUsingEncoding:NSUTF8StringEncoding] <= 256 &&
        [value rangeOfString:@"|"].location == NSNotFound &&
        [value rangeOfCharacterFromSet:
            NSCharacterSet.controlCharacterSet].location == NSNotFound;
}

NSString *MFQuickReplyStringFromValue(id value) {
    if ([value isKindOfClass:NSString.class]) {
        return value;
    }
    if ([value isKindOfClass:NSNumber.class] &&
        CFGetTypeID((__bridge CFTypeRef)value) != CFBooleanGetTypeID() &&
        !CFNumberIsFloatType((__bridge CFNumberRef)value)) {
        int64_t integer = 0;
        if (CFNumberGetValue((__bridge CFNumberRef)value,
                             kCFNumberSInt64Type,
                             &integer) && integer > 0) {
            return [NSString stringWithFormat:@"%lld", (long long)integer];
        }
    }
    return nil;
}

NSString *MFQuickReplyNormalizedNickname(id value) {
    if (![value isKindOfClass:NSString.class]) {
        return @"";
    }
    NSString *nickname = value;
    if (nickname.length > 256 ||
        [nickname lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > 1024 ||
        [nickname rangeOfCharacterFromSet:
            NSCharacterSet.controlCharacterSet].location != NSNotFound) {
        return @"";
    }
    return [nickname copy];
}

NSString *MFQuickReplyHTTPSURLString(id value) {
    if (![value isKindOfClass:NSString.class] || [value length] == 0 ||
        [value length] > 2048) {
        return nil;
    }
    NSURLComponents *components = [NSURLComponents
        componentsWithString:value];
    if (![[components.scheme lowercaseString] isEqualToString:@"https"] ||
        components.host.length == 0 || components.user.length > 0 ||
        components.password.length > 0) {
        return nil;
    }
    return [value copy];
}

BOOL MFQuickReplyAvatarImageHasVisualDetail(UIImage *image) {
    if (![image isKindOfClass:UIImage.class] || image.CGImage == NULL) {
        return NO;
    }
    enum { sampleSide = 12, bytesPerPixel = 4 };
    unsigned char pixels[sampleSide * sampleSide * bytesPerPixel] = {0};
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    if (colorSpace == NULL) {
        return NO;
    }
    CGContextRef context = CGBitmapContextCreate(
        pixels, sampleSide, sampleSide, 8,
        sampleSide * bytesPerPixel, colorSpace,
        kCGBitmapByteOrder32Big | kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(colorSpace);
    if (context == NULL) {
        return NO;
    }
    CGContextSetInterpolationQuality(context, kCGInterpolationLow);
    CGContextDrawImage(context, CGRectMake(0.0, 0.0, sampleSide,
                                            sampleSide), image.CGImage);
    CGContextRelease(context);

    unsigned char minimum[3] = {255, 255, 255};
    unsigned char maximum[3] = {0, 0, 0};
    NSUInteger nearWhite = 0;
    NSUInteger nearBlack = 0;
    NSUInteger pixelCount = sampleSide * sampleSide;
    for (NSUInteger index = 0; index < pixelCount; index += 1) {
        unsigned char *pixel = &pixels[index * bytesPerPixel];
        for (NSUInteger channel = 0; channel < 3; channel += 1) {
            minimum[channel] = MIN(minimum[channel], pixel[channel]);
            maximum[channel] = MAX(maximum[channel], pixel[channel]);
        }
        nearWhite += pixel[0] >= 248 && pixel[1] >= 248 &&
            pixel[2] >= 248;
        nearBlack += pixel[0] <= 7 && pixel[1] <= 7 && pixel[2] <= 7;
    }
    NSUInteger largestChannelRange = 0;
    for (NSUInteger channel = 0; channel < 3; channel += 1) {
        largestChannelRange = MAX(largestChannelRange,
            (NSUInteger)(maximum[channel] - minimum[channel]));
    }
    BOOL nearlyUniform = largestChannelRange < 18;
    BOOL almostEntirelyWhite = nearWhite * 100 >= pixelCount * 96;
    BOOL almostEntirelyBlack = nearBlack * 100 >= pixelCount * 96;
    return !nearlyUniform && !almostEntirelyWhite &&
        !almostEntirelyBlack;
}

NSData *MFQuickReplyNormalizedAvatarData(UIImage *image) {
    if (![image isKindOfClass:UIImage.class] || image.CGImage == NULL) {
        return nil;
    }
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(96.0, 96.0), YES,
                                            1.0);
    [image drawInRect:CGRectMake(0.0, 0.0, 96.0, 96.0)];
    UIImage *normalized = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (!MFQuickReplyAvatarImageHasVisualDetail(normalized)) {
        return nil;
    }
    NSData *data = UIImageJPEGRepresentation(normalized, 0.78);
    return data.length > 0 && data.length <= MFQuickReplyAvatarByteLimit ?
        data : nil;
}

NSData *MFQuickReplyAvatarDataFromLocalPath(NSString *path) {
    if (![path isKindOfClass:NSString.class] || path.length == 0 ||
        path.length > 4096 || ![path hasPrefix:@"/"]) {
        return nil;
    }
    UIImage *image = [UIImage imageWithContentsOfFile:path];
    if (image == nil) {
        return nil;
    }
    return MFQuickReplyNormalizedAvatarData(image);
}

NSData *MFQuickReplyPlaceholderAvatarData(NSString *platform) {
    CGSize size = CGSizeMake(96.0, 96.0);
    UIGraphicsBeginImageContextWithOptions(size, YES, 1.0);
    UIColor *background = [platform isEqualToString:@"qq"] ?
        [UIColor colorWithRed:0.12 green:0.55 blue:0.96 alpha:1.0] :
        [UIColor colorWithRed:0.08 green:0.08 blue:0.10 alpha:1.0];
    [background setFill];
    UIRectFill((CGRect){CGPointZero, size});
    NSString *text = [platform isEqualToString:@"qq"] ? @"Q" : @"抖";
    NSDictionary *attributes = @{
        NSFontAttributeName: [UIFont boldSystemFontOfSize:48.0],
        NSForegroundColorAttributeName: UIColor.whiteColor
    };
    CGSize textSize = [text sizeWithAttributes:attributes];
    [text drawAtPoint:CGPointMake((size.width - textSize.width) * 0.5,
                                  (size.height - textSize.height) * 0.5)
       withAttributes:attributes];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    NSData *data = image == nil ? nil : UIImagePNGRepresentation(image);
    return data.length > 0 && data.length <= MFQuickReplyAvatarByteLimit ?
        data : nil;
}

// QQ shows a white desktop on its blue for this entry; drawn here because
// the row has neither an avatar file nor an avatar URL.
NSData *MFQQDataLineAvatarData(void) {
    CGSize size = CGSizeMake(96.0, 96.0);
    UIGraphicsBeginImageContextWithOptions(size, YES, 1.0);
    [[UIColor colorWithRed:0.07 green:0.72 blue:0.96 alpha:1.0] setFill];
    UIRectFill((CGRect){CGPointZero, size});
    UIImage *glyph = [[UIImage systemImageNamed:@"desktopcomputer"
        withConfiguration:[UIImageSymbolConfiguration
            configurationWithPointSize:42.0
                                weight:UIImageSymbolWeightMedium]]
        imageWithTintColor:UIColor.whiteColor];
    [glyph drawAtPoint:CGPointMake(
        (size.width - glyph.size.width) * 0.5,
        (size.height - glyph.size.height) * 0.5)];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    NSData *data = image == nil ? nil : UIImagePNGRepresentation(image);
    return data.length > 0 && data.length <= MFQuickReplyAvatarByteLimit ?
        data : nil;
}
