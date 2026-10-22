#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSArray<NSString *> *MFSmallWindowSurfaceSubviewClassNames(UIView * _Nullable view);
FOUNDATION_EXPORT NSString *MFSmallWindowSurfaceObjectToken(id _Nullable object);
FOUNDATION_EXPORT NSDictionary<NSString *, id> *MFSmallWindowSurfaceLayerSnapshot(CALayer * _Nullable layer, NSUInteger depth);
FOUNDATION_EXPORT BOOL MFSmallWindowSurfaceHasExactObjectGetter(id _Nullable object, SEL _Nullable selector);
FOUNDATION_EXPORT UIView * _Nullable MFSmallWindowSurfaceReadPresentationView(id _Nullable presenter, BOOL * _Nullable abiAvailable, BOOL * _Nullable readSucceeded, NSString * _Nullable * _Nullable exceptionName, NSString * _Nullable * _Nullable exceptionReason);
FOUNDATION_EXPORT BOOL MFSmallWindowSurfaceViewHasVisibleGeometry(UIView * _Nullable view, UIWindow * _Nullable window, CGRect * _Nullable frameInWindowOut);
FOUNDATION_EXPORT BOOL MFSmallWindowSurfaceClassDescribesClientSurface(Class _Nullable candidateClass);
FOUNDATION_EXPORT NSDictionary<NSString *, id> *MFSmallWindowSurfaceClientSurfaceEvidence(UIView * _Nullable hostView);

NS_ASSUME_NONNULL_END
