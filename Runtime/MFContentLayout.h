#ifndef MF_CONTENT_LAYOUT_H
#define MF_CONTENT_LAYOUT_H
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <objc/runtime.h>
#include <math.h>
#include <limits.h>

typedef struct {
    BOOL valid;
    CGRect windowBounds, sceneBounds;
    CGAffineTransform windowToScene;
} MFContentLayoutGeometry;

static inline BOOL MFContentLayoutNumbers(id value, NSUInteger count, double *out) {
    if (![value isKindOfClass:NSArray.class] || [value count]!=count) return NO;
    for(NSUInteger i=0;i<count;i++) {
        id n=value[i];if(![n isKindOfClass:NSNumber.class]||!isfinite([n doubleValue]))return NO;
        out[i]=[n doubleValue];
    }
    return YES;
}
static inline MFContentLayoutGeometry MFContentLayoutParse(id value) {
    MFContentLayoutGeometry g={0}; double w[4],s[4],t[6];
    if(![value isKindOfClass:NSDictionary.class] ||
       !MFContentLayoutNumbers(value[@"windowBounds"],4,w) ||
       !MFContentLayoutNumbers(value[@"sceneBounds"],4,s) ||
       !MFContentLayoutNumbers(value[@"windowToScene"],6,t))return g;
    if(w[2]<=0||w[3]<=0||s[2]<=0||s[3]<=0||w[2]>16384||w[3]>16384||s[2]>16384||s[3]>16384)return g;
    // v1 accepts complete rigid quarter-turn canvases, not transient shear,
    // perspective, reflection, partial overlays or guessed aspect ratios.
    for(NSUInteger i=0;i<4;i++) {
        if(fabs(t[i]-round(t[i]))>0.0001||fabs(t[i])>1.0001)return g;
        t[i]=round(t[i]);
    }
    if(fabs(t[0]*t[3]-t[1]*t[2]-1)>0.0001||fabs(t[0]*t[2]+t[1]*t[3])>0.0001)return g;
    g.windowBounds=CGRectMake(w[0],w[1],w[2],w[3]);g.sceneBounds=CGRectMake(s[0],s[1],s[2],s[3]);
    g.windowToScene=CGAffineTransformMake(t[0],t[1],t[2],t[3],t[4],t[5]);
    // Keep the transport validator Foundation-only at link time. The four
    // corners determine the bounds of this already-validated rigid transform.
    double x=t[0]*w[0]+t[2]*w[1]+t[4],y=t[1]*w[0]+t[3]*w[1]+t[5];
    double dx=t[0]*w[2],dy=t[1]*w[2],ex=t[2]*w[3],ey=t[3]*w[3];
    double minX=fmin(fmin(x,x+dx),fmin(x+ex,x+dx+ex)),maxX=fmax(fmax(x,x+dx),fmax(x+ex,x+dx+ex));
    double minY=fmin(fmin(y,y+dy),fmin(y+ey,y+dy+ey)),maxY=fmax(fmax(y,y+dy),fmax(y+ey,y+dy+ey));
    CGRect mapped=CGRectMake(minX,minY,maxX-minX,maxY-minY);
    if(fabs(mapped.origin.x-s[0])>.5||fabs(mapped.origin.y-s[1])>.5||fabs(mapped.size.width-s[2])>.5||fabs(mapped.size.height-s[3])>.5)return (MFContentLayoutGeometry){0};
    g.valid=YES;return g;
}
static inline NSDictionary *MFContentLayoutNormalize(id value) {
    if(![value isKindOfClass:NSDictionary.class]||![value[@"version"] isEqual:@1])return nil;
    MFContentLayoutGeometry g=MFContentLayoutParse(value);
    if(!g.valid)return nil;
    NSNumber *pid=value[@"sourcePID"];NSString *window=value[@"sourceWindow"];
    if(![pid isKindOfClass:NSNumber.class]||pid.doubleValue<=0||pid.doubleValue>INT_MAX||floor(pid.doubleValue)!=pid.doubleValue||
       ![window isKindOfClass:NSString.class]||window.length==0||window.length>128)return nil;
    CGAffineTransform t=g.windowToScene;CGRect w=g.windowBounds,s=g.sceneBounds;
    return @{@"version":@1,@"sourcePID":@([pid intValue]),@"sourceWindow":window,
        @"windowBounds":@[@(w.origin.x),@(w.origin.y),@(w.size.width),@(w.size.height)],
        @"sceneBounds":@[@(s.origin.x),@(s.origin.y),@(s.size.width),@(s.size.height)],
        @"windowToScene":@[@(t.a),@(t.b),@(t.c),@(t.d),@(t.tx),@(t.ty)]};
}
static inline id MFContentLayoutObject(id object, NSString *name) {
    SEL selector=NSSelectorFromString(name);Method m=object?class_getInstanceMethod([object class],selector):NULL;
    if(!m||method_getNumberOfArguments(m)!=2)return nil;
    NSMethodSignature *s=[NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(m)];
    if(s.methodReturnType[0]!='@')return nil;
    @try { NSInvocation *i=[NSInvocation invocationWithMethodSignature:s];i.target=object;i.selector=selector;[i invoke];__unsafe_unretained id v=nil;[i getReturnValue:&v];return v;} @catch(__unused NSException *e){return nil;}
}
static inline NSInteger MFContentLayoutScenePID(id scene) {
    id process=MFContentLayoutObject(scene,@"clientProcess");SEL selector=NSSelectorFromString(@"pid");
    Method m=process?class_getInstanceMethod([process class],selector):NULL;if(!m||method_getNumberOfArguments(m)!=2)return 0;
    NSMethodSignature *s=[NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(m)];
    char type=s.methodReturnType[0];if((type!='i'&&type!='l'&&type!='q')||s.methodReturnLength>8)return 0;
    @try {NSInvocation *i=[NSInvocation invocationWithMethodSignature:s];i.target=process;i.selector=selector;[i invoke];int64_t v=0;[i getReturnValue:&v];return v>0&&v<=INT_MAX?(NSInteger)v:0;} @catch(__unused NSException *e){return 0;}
}
#endif
