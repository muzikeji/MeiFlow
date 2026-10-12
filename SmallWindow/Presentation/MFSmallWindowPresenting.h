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

- (BOOL)stagePreparedHostView:(UIView *)view
                  forRequest:(MFSmallWindowRequest *)request
                       error:(NSError **)error;

// Synchronously groups native presentation release and shell detachment.
// Implementations must not retain the block or hold a UI transaction across
// an asynchronous completion. This is not a displayed-frame acknowledgement.
- (void)performWorkspaceVisualTransfer:(dispatch_block_t)transfer;

- (BOOL)stageNativeStartupView:(UIView *)view
                   forRequest:(MFSmallWindowRequest *)request
                        error:(NSError **)error;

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
@end

NS_ASSUME_NONNULL_END
