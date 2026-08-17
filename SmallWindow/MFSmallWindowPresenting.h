#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@class MFSmallWindowRequest;

NS_ASSUME_NONNULL_BEGIN

@protocol MFSmallWindowPresenting <NSObject>

- (BOOL)attachHostView:(UIView *)hostView
            forRequest:(MFSmallWindowRequest *)request
                 error:(NSError **)error;
- (void)detachHostViewForRequest:(MFSmallWindowRequest *)request;

@optional

// Presenters may stage an already-active system presentation view before
// revealing the Flyme shell.
- (BOOL)revealHostViewForRequest:(MFSmallWindowRequest *)request
                           error:(NSError **)error;
- (BOOL)replaceHostView:(UIView *)hostView
             forRequest:(MFSmallWindowRequest *)request
                  error:(NSError **)error;
- (BOOL)minimizeHostViewForRequest:(MFSmallWindowRequest *)request
                             error:(NSError **)error;
- (BOOL)restoreLightweightHostViewForRequest:(MFSmallWindowRequest *)request
                                       error:(NSError **)error;
- (BOOL)restoreMinimizedHostViewForRequest:(MFSmallWindowRequest *)request
                                     error:(NSError **)error;
- (BOOL)hideHostViewAtEdgeForRequest:(MFSmallWindowRequest *)request
                               error:(NSError **)error;
- (BOOL)bringPresentationToFrontWithError:(NSError **)error;
- (BOOL)parkHostViewForManualCloseForRequest:(MFSmallWindowRequest *)request
                                       error:(NSError **)error;
- (BOOL)restoreHostViewFromManualCloseParkForRequest:
            (MFSmallWindowRequest *)request
                                                error:(NSError **)error;

@end

NS_ASSUME_NONNULL_END
