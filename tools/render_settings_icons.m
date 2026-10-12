#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <ImageIO/ImageIO.h>
#include <math.h>

// Settings-row artwork only. Preserve the approved MF strokes; do not alter
// other preference cells or depend on a runtime clipping hook.
static CGImageRef ReadImage(NSString *path) {
    CGImageSourceRef source=CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path],NULL);
    CGImageRef image=source ? CGImageSourceCreateImageAtIndex(source,0,NULL) : NULL;
    if(source) CFRelease(source); return image;
}
static CGContextRef Bitmap(size_t size) {
    CGColorSpaceRef space=CGColorSpaceCreateDeviceRGB();
    CGContextRef context=CGBitmapContextCreate(NULL,size,size,8,size*4,space,
        kCGImageAlphaPremultipliedLast|kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space); return context;
}
static BOOL Save(CGImageRef image,NSString *path) {
    CGImageDestinationRef out=CGImageDestinationCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path],CFSTR("public.png"),1,NULL);
    if(!out) return NO; CGImageDestinationAddImage(out,image,NULL);
    BOOL ok=CGImageDestinationFinalize(out); CFRelease(out); return ok;
}
static CGImageRef Glyph(CGImageRef source,BOOL darkBackground) {
    size_t size=CGImageGetWidth(source);
    if(!size || size!=CGImageGetHeight(source)) return NULL;
    CGContextRef context=Bitmap(size); if(!context) return NULL;
    CGContextDrawImage(context,CGRectMake(0,0,size,size),source);
    uint8_t *pixels=CGBitmapContextGetData(context);
    size_t minX=size,minY=size,maxX=0,maxY=0;
    for(size_t y=0;y<size;y++) for(size_t x=0;x<size;x++) {
        uint8_t *p=pixels+(y*size+x)*4;
        double luminance=(p[0]+p[1]+p[2])/3.0;
        double ink=darkBackground ? luminance : 255-luminance;
        unsigned char alpha=(unsigned char)fmin(255,fmax(0,(ink-24)*255/231));
        // Suppress background compression noise, retaining antialiased strokes.
        unsigned char tone=darkBackground ? alpha : 0;
        p[0]=p[1]=p[2]=tone;p[3]=alpha;
        if(alpha>64){minX=MIN(minX,x);minY=MIN(minY,y);maxX=MAX(maxX,x);maxY=MAX(maxY,y);}
    }
    CGImageRef result=NULL;
    if(minX<maxX && minY<maxY){
        CGImageRef full=CGBitmapContextCreateImage(context);
        result=CGImageCreateWithImageInRect(full,CGRectMake(minX,minY,maxX-minX+1,maxY-minY+1));
        CGImageRelease(full);
        printf("glyph source=%zu bbox=%zu,%zu,%zu,%zu originalWidth=%.3f targetWidth=0.700\n",
            size,minX,minY,maxX-minX+1,maxY-minY+1,(double)(maxX-minX+1)/size);
    }
    CGContextRelease(context);return result;
}
static CGImageRef Render(CGImageRef glyph,BOOL darkBackground,size_t outputSize) {
    size_t high=outputSize*4;CGContextRef context=Bitmap(high);if(!context)return NULL;
    CGRect bounds=CGRectMake(0,0,high,high);
    CGPathRef mask=CGPathCreateWithRoundedRect(bounds,high*.22,high*.22,NULL);
    CGContextAddPath(context,mask);CGContextClip(context);CGPathRelease(mask);
    double tone=darkBackground ? 0 : 1;
    CGContextSetRGBFillColor(context,tone,tone,tone,1);CGContextFillRect(context,bounds);
    double width=high*.70,height=width*CGImageGetHeight(glyph)/CGImageGetWidth(glyph);
    CGContextSetInterpolationQuality(context,kCGInterpolationHigh);
    CGContextDrawImage(context,CGRectMake((high-width)/2,(high-height)/2,width,height),glyph);
    CGImageRef large=CGBitmapContextCreateImage(context);CGContextRelease(context);
    context=Bitmap(outputSize);if(!context){CGImageRelease(large);return NULL;}
    CGContextSetInterpolationQuality(context,kCGInterpolationHigh);
    CGContextDrawImage(context,CGRectMake(0,0,outputSize,outputSize),large);
    CGImageRef result=CGBitmapContextCreateImage(context);CGContextRelease(context);CGImageRelease(large);return result;
}
static BOOL Verify(CGImageRef image,size_t size,BOOL darkBackground) {
    if(!image || CGImageGetWidth(image)!=size || CGImageGetHeight(image)!=size)return NO;
    CGContextRef c=Bitmap(size);if(!c)return NO;CGContextDrawImage(c,CGRectMake(0,0,size,size),image);
    const uint8_t *p=CGBitmapContextGetData(c);
    BOOL ok=p[3]==0 && p[(size-1)*4+3]==0 && p[(size*(size-1))*4+3]==0 && p[(size*size-1)*4+3]==0;
    size_t left=size,right=0;
    for(size_t y=0;y<size;y++)for(size_t x=0;x<size;x++){
        const uint8_t *q=p+(y*size+x)*4;
        if(q[3]>240 && (darkBackground ? q[0]>96 : q[0]<159)){left=MIN(left,x);right=MAX(right,x);}
    }
    double fraction=right>=left ? (double)(right-left+1)/size : 0;
    ok=ok && fraction>.64 && fraction<.76;
    CGContextRelease(c);return ok;
}
int main(int argc,char **argv){@autoreleasepool{
    if(argc!=3){fprintf(stderr,"usage: render-settings-icons ARTWORK OUTPUT\n");return 64;}
    NSString *input=[NSString stringWithUTF8String:argv[1]],*output=[NSString stringWithUTF8String:argv[2]];
    if(![NSFileManager.defaultManager createDirectoryAtPath:output withIntermediateDirectories:YES attributes:nil error:NULL])return 73;
    for(NSString *theme in @[@"icon",@"icon-dark"]){
        BOOL dark=[theme isEqual:@"icon-dark"];
        CGImageRef master=ReadImage([input stringByAppendingPathComponent:[theme stringByAppendingPathExtension:@"png"]]);
        if(!master)return 66;CGImageRef glyph=Glyph(master,dark);CGImageRelease(master);if(!glyph)return 65;
        for(size_t scale=1;scale<=3;scale++){
            CGImageRef icon=Render(glyph,dark,29*scale);
            NSString *name=scale==1 ? [theme stringByAppendingPathExtension:@"png"] : [NSString stringWithFormat:@"%@@%zux.png",theme,scale];
            BOOL ok=icon && Verify(icon,29*scale,dark) && Save(icon,[output stringByAppendingPathComponent:name]);
            if(icon)CGImageRelease(icon);if(!ok){CGImageRelease(glyph);return 74;}
        }
        CGImageRelease(glyph);
    }
    puts("PASS generated six Settings icons: rounded alpha corners, 29pt @1/2/3x, MF width 70%, unchanged source artwork");
}return 0;}
