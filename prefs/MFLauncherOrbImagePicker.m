#import "MFLauncherOrbImagePicker.h"

#import "../Runtime/MFLauncherOrbImageStore.h"

#import <ImageIO/ImageIO.h>
#import <PhotosUI/PhotosUI.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <roothide.h>

@interface MFLauncherOrbImagePicker () <PHPickerViewControllerDelegate, UIDocumentPickerDelegate>
@property (nonatomic, weak) UIViewController *presenter;
@property (nonatomic, copy) void (^completion)(BOOL changed);
@end

@implementation MFLauncherOrbImagePicker

- (instancetype)initWithPresenter:(UIViewController *)presenter
                       completion:(void (^)(BOOL changed))completion {
    self = [super init];
    if (self != nil) {
        _presenter = presenter;
        _completion = [completion copy];
    }
    return self;
}

- (void)finish:(BOOL)changed {
    void (^completion)(BOOL) = self.completion;
    self.completion = nil;
    if (completion != nil) completion(changed);
}

- (void)anchor:(UIViewController *)controller to:(UIView *)sourceView {
    UIPopoverPresentationController *popover = controller.popoverPresentationController;
    if (popover == nil) return;
    UIView *view = sourceView ?: self.presenter.view;
    popover.sourceView = view;
    popover.sourceRect = view.bounds;
}

- (void)presentFromSourceView:(UIView *)sourceView {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"更换横屏悬浮球图标"
        message:@"支持 jpg、png 和 gif 动图。图片会被裁成圆形显示，动图循环播放。"
        preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"从相册选择" style:UIAlertActionStyleDefault
        handler:^(__unused UIAlertAction *action) { [weakSelf presentPhotoPicker]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"从文件选择" style:UIAlertActionStyleDefault
        handler:^(__unused UIAlertAction *action) { [weakSelf presentDocumentPicker]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel
        handler:^(__unused UIAlertAction *action) { [weakSelf finish:NO]; }]];
    [self anchor:sheet to:sourceView];
    [self.presenter presentViewController:sheet animated:YES completion:nil];
}

- (void)presentPhotoPicker {
    PHPickerConfiguration *configuration = [[PHPickerConfiguration alloc] init];
    configuration.filter = [PHPickerFilter imagesFilter];
    configuration.selectionLimit = 1;
    // Keep the original file (a GIF stays a GIF instead of a still).
    configuration.preferredAssetRepresentationMode =
        PHPickerConfigurationAssetRepresentationModeCurrent;
    PHPickerViewController *picker = [[PHPickerViewController alloc] initWithConfiguration:configuration];
    picker.delegate = self;
    [self.presenter presentViewController:picker animated:YES completion:nil];
}

- (void)presentDocumentPicker {
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
        initForOpeningContentTypes:@[UTTypeJPEG, UTTypePNG, UTTypeGIF] asCopy:YES];
    picker.delegate = self;
    picker.allowsMultipleSelection = NO;
    [self.presenter presentViewController:picker animated:YES completion:nil];
}

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    [picker dismissViewControllerAnimated:YES completion:nil];
    NSItemProvider *provider = results.firstObject.itemProvider;
    if (provider == nil) {
        [self finish:NO];
        return;
    }
    NSString *type = [provider hasItemConformingToTypeIdentifier:UTTypeGIF.identifier] ?
        UTTypeGIF.identifier : UTTypeImage.identifier;
    __weak typeof(self) weakSelf = self;
    [provider loadDataRepresentationForTypeIdentifier:type completionHandler:^(NSData *data, NSError *error) {
        [weakSelf storePickedData:data readError:error];
    }];
}

- (void)documentPicker:(__unused UIDocumentPickerViewController *)controller
    didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject;
    NSError *error = nil;
    NSData *data = url == nil ? nil : [NSData dataWithContentsOfURL:url options:0 error:&error];
    [self storePickedData:data readError:error];
}

- (void)documentPickerWasCancelled:(__unused UIDocumentPickerViewController *)controller {
    [self finish:NO];
}

// Any thread. Normalizing a large GIF can take a moment, so it stays off main.
- (void)storePickedData:(NSData *)data readError:(NSError *)readError {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *reason = nil;
        BOOL animated = NO;
        NSData *normalized = data.length > 0 ?
            MFLauncherOrbImageNormalizedData(data, &animated, &reason) : nil;
        if (data.length == 0) {
            reason = readError.localizedDescription.length > 0 ?
                [NSString stringWithFormat:@"读取图片失败：%@", readError.localizedDescription] :
                @"读取图片失败。";
        }
        BOOL saved = normalized != nil &&
            MFLauncherOrbImageSave(MFLauncherOrbImageDefaultDirectory(), normalized, animated, &reason);
        NSLog(@"[MeiFlow] settings event=launcher-orb-image-picked inputBytes=%lu animated=%d saved=%d contentLogged=0",
              (unsigned long)data.length, animated, saved);
        dispatch_async(dispatch_get_main_queue(), ^{
            [self presentResultTitle:saved ? @"图标已更换" : @"未能更换图标"
                             message:saved ? (animated ? @"横屏悬浮球已换成这张动图，会循环播放。" :
                                                         @"横屏悬浮球已换成这张图片。") :
                                             (reason ?: @"请换一张 jpg、png 或 gif 再试。")
                             changed:saved];
        });
    });
}

- (void)confirmResetFromSourceView:(UIView *)sourceView {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"恢复默认小熊猫？"
        message:@"删除已上传的图标，横屏悬浮球恢复为小熊猫。"
        preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel
        handler:^(__unused UIAlertAction *action) { [weakSelf finish:NO]; }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"恢复小熊猫" style:UIAlertActionStyleDestructive
        handler:^(__unused UIAlertAction *action) {
        BOOL removed = MFLauncherOrbImageReset(MFLauncherOrbImageDefaultDirectory());
        [weakSelf presentResultTitle:removed ? @"已恢复小熊猫" : @"未能恢复"
                             message:removed ? @"横屏悬浮球已恢复为小熊猫。" : @"删除自定义图标失败，请稍后再试。"
                             changed:removed];
    }]];
    [self anchor:alert to:sourceView];
    [self.presenter presentViewController:alert animated:YES completion:nil];
}

- (void)presentResultTitle:(NSString *)title message:(NSString *)message changed:(BOOL)changed {
    UIViewController *presenter = self.presenter;
    if (presenter.view.window == nil) {
        [self finish:changed];
        return;
    }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message
        preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault
        handler:^(__unused UIAlertAction *action) { [weakSelf finish:changed]; }]];
    UIViewController *top = presenter;
    while (top.presentedViewController != nil && !top.presentedViewController.isBeingDismissed) {
        top = top.presentedViewController;
    }
    [top presentViewController:alert animated:YES completion:nil];
}

+ (UIImage *)currentPreviewImage {
    NSString *path = MFLauncherOrbImageCurrentPath(MFLauncherOrbImageDefaultDirectory(), NULL);
    if (path == nil) {
        path = jbroot(@"/Library/Application Support/MeiFlow/MeiFlowPandaOrb.png");
    }
    NSData *data = path == nil ? nil : [NSData dataWithContentsOfFile:path];
    CGImageSourceRef source = data.length == 0 ? NULL :
        CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    if (source == NULL) return nil;
    NSDictionary *options = @{
        (__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
        (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform: @YES,
        (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize: @87,
    };
    CGImageRef frame = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
    CFRelease(source);
    if (frame == NULL) return nil;
    UIImage *image = [UIImage imageWithCGImage:frame scale:3.0 orientation:UIImageOrientationUp];
    CGImageRelease(frame);
    return image;
}

@end
