#import "../Runtime/MFFactoryReset.h"
#import "../Runtime/MFConstants.h"
#import "MFRootListController.h"
#import "MFDiagnosticSettings.h"
#import "MFLauncherOrbImagePicker.h"
#import "../Runtime/MFCandidateIdentity.h"
#import <Preferences/PSSpecifier.h>

@interface MFRootListController ()
@property (nonatomic, strong, nullable) MFLauncherOrbImagePicker *orbImagePicker;
- (void)refreshFactoryResetResult;
@end
static void MFResetStatusChanged(CFNotificationCenterRef center,void *observer,CFStringRef name,const void *object,CFDictionaryRef info) {
    (void)center;(void)name;(void)object;(void)info;
    __weak MFRootListController *controller = (__bridge MFRootListController *)observer;
    dispatch_async(dispatch_get_main_queue(), ^{[controller refreshFactoryResetResult];});
}

@implementation MFRootListController

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    CFNotificationCenterRemoveObserver(CFNotificationCenterGetDarwinNotifyCenter(),(__bridge const void *)self,MFFactoryResetStatusChangedNotification,NULL);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),(__bridge const void *)self,MFResetStatusChanged,
        MFFactoryResetStatusChangedNotification,NULL,CFNotificationSuspensionBehaviorDeliverImmediately);
    [self refreshFactoryResetResult];
    [self refreshDiagnosticCaptureState];
}

- (void)viewWillDisappear:(BOOL)animated {
    CFNotificationCenterRemoveObserver(CFNotificationCenterGetDarwinNotifyCenter(),(__bridge const void *)self,MFFactoryResetStatusChangedNotification,NULL);
    [super viewWillDisappear:animated];
}

- (void)dealloc {
    CFNotificationCenterRemoveObserver(CFNotificationCenterGetDarwinNotifyCenter(),(__bridge const void *)self,MFFactoryResetStatusChangedNotification,NULL);
}

- (void)refreshFactoryResetResult {
    if (!self.isViewLoaded || self.view.window == nil) return;
    CFStringRef domain = CFSTR("com.xcode.meiflow");
    CFPreferencesAppSynchronize(domain);
    id result = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("FactoryResetResult"),domain));
    if (![result isKindOfClass:NSDictionary.class]) return;
    NSString *identifier = result[@"resetIdentifier"];
    NSString *status = result[@"status"];
    if (![identifier isKindOfClass:NSString.class] || [status isEqual:@"requested"]) return;
    NSString *receipt = [NSString stringWithFormat:@"%@/%@",identifier,status];
    NSString *seen = [NSUserDefaults.standardUserDefaults stringForKey:@"com.xcode.meiflow.reset-result-seen"];
    if ([receipt isEqual:seen] || self.presentedViewController != nil) return;
    BOOL completed = [result[@"completed"] boolValue];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:completed ? @"重置已完成" : @"重置尚未完成"
        message:completed ? @"已恢复默认大小和位置，快捷 App 列表已清空。" : @"部分数据或桌面重新加载未完成。请再次点“重置所有设置”重试。为保留您之后的新设置，下一次启动不会自动重复清理。"
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [NSUserDefaults.standardUserDefaults setObject:receipt forKey:@"com.xcode.meiflow.reset-result-seen"];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)resetAllMeiFlowSettings {
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"重置魅流？"
        message:@"将恢复所有默认设置，清除应用列表、位置与尺寸、Dock 固定与黑名单、头像和会话缓存。桌面将重新加载；正在运行的微信、QQ、抖音会被立即结束，需要重新打开。不会删除这些 App 的聊天记录、账号或其他数据，也不会删除已保存的诊断日志报告（可在“诊断日志报告”中删除）。"
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"重置所有设置与缓存" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
        // Send only after the confirmation leaves the screen, so an immediate
        // preflight failure can be presented instead of being hidden by this alert.
        [self dismissViewControllerAnimated:YES completion:^{
            CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                CFSTR("com.xcode.meiflow.factory-reset.request"),NULL,NULL,true);
        }];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}


- (void)resetLandscapeHorizontalPlacement {
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"恢复横屏默认横向位置？"
        message:@"仅清除横屏工作区两种内容方向的横向位置，保留大小、纵向位置、竖屏/Mini 设置、Dock 和日志。由桌面执行：没有打开的小窗时立即生效，否则在关闭全部轻量、迷你和贴边小窗后生效；之后打开的横屏小窗靠近 Dock 显示，不重载桌面。"
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"恢复横向位置" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        [self dismissViewControllerAnimated:YES completion:^{
            // SpringBoard owns the keys: an open window would write its position
            // back if Settings removed them here.
            CFStringRef domain=CFSTR(MF_PREFERENCES_DOMAIN);
            NSString *identifier=NSUUID.UUID.UUIDString;
            CFPreferencesSetAppValue(CFSTR("LandscapeHorizontalResetRequest"),(__bridge CFStringRef)identifier,domain);
            if (!CFPreferencesAppSynchronize(domain)) {
                [self presentLandscapeResetStatus:@"failed"];
                return;
            }
            CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                CFSTR(MF_NOTIFY_LANDSCAPE_HORIZONTAL_RESET_REQUEST),NULL,NULL,true);
            [self awaitLandscapeResetResult:identifier deadline:[NSDate dateWithTimeIntervalSinceNow:3.0]];
        }];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

// SpringBoard answers in the preferences; poll briefly instead of holding a
// Darwin observer on a controller that may already be gone.
- (void)awaitLandscapeResetResult:(NSString *)identifier deadline:(NSDate *)deadline {
    CFStringRef domain=CFSTR(MF_PREFERENCES_DOMAIN);
    CFPreferencesAppSynchronize(domain);
    NSDictionary *result=CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("LandscapeHorizontalResetResult"),domain));
    if ([result isKindOfClass:NSDictionary.class] && [result[@"requestIdentifier"] isEqual:identifier] &&
        [result[@"status"] isKindOfClass:NSString.class]) {
        [self presentLandscapeResetStatus:result[@"status"]];
        return;
    }
    if ([deadline timeIntervalSinceNow] <= 0) {
        [self presentLandscapeResetStatus:@"no-answer"];
        return;
    }
    __weak typeof(self) weakSelf=self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(0.2*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
        [weakSelf awaitLandscapeResetResult:identifier deadline:deadline];
    });
}

- (void)presentLandscapeResetStatus:(NSString *)status {
    if (self.view.window == nil || self.presentedViewController != nil) return;
    NSString *title=@"尚未确认保存成功", *message=@"请保留日志并重试；未调用全部设置重置。";
    if ([status isEqual:@"completed"] || [status isEqual:@"already-default"]) {
        title=@"横向位置已恢复";message=@"现在重新打开横屏小窗。窗口大小与其他设置没有更改。";
    } else if ([status isEqual:@"pending"]) {
        title=@"将在关闭小窗后恢复";message=@"有小窗正在显示。关闭全部轻量、迷你和贴边小窗后，桌面会恢复横向位置。";
    } else if ([status isEqual:@"no-answer"]) {
        title=@"桌面没有回应";message=@"请求已保存，桌面加载魅流后会执行。若一直没有生效，请重新打开设置再试。";
    }
    UIAlertController *done=[UIAlertController alertControllerWithTitle:title message:message
        preferredStyle:UIAlertControllerStyleAlert];
    [done addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:done animated:YES completion:nil];
}

// The landscape orb ("小熊猫") image: Photos / Files jpg, png or gif, or back
// to the panda. The cell shows the current image as its icon.
- (PSSpecifier *)launcherOrbChooseSpecifier {
    for (PSSpecifier *specifier in _specifiers) {
        if ([[specifier propertyForKey:@"action"] isEqual:@"chooseLauncherOrbImage"]) return specifier;
    }
    return nil;
}

- (void)refreshLauncherOrbPreview {
    PSSpecifier *specifier = [self launcherOrbChooseSpecifier];
    if (specifier == nil) return;
    [specifier setProperty:[MFLauncherOrbImagePicker currentPreviewImage] forKey:@"iconImage"];
    [self reloadSpecifier:specifier animated:NO];
}

- (UIView *)sourceViewForSpecifier:(PSSpecifier *)specifier {
    return [self respondsToSelector:@selector(cachedCellForSpecifier:)] ?
        [self cachedCellForSpecifier:specifier] : nil;
}

- (void)chooseLauncherOrbImage:(PSSpecifier *)specifier {
    if (self.orbImagePicker != nil) return;
    __weak typeof(self) weakSelf = self;
    self.orbImagePicker = [[MFLauncherOrbImagePicker alloc] initWithPresenter:self completion:^(BOOL changed) {
        weakSelf.orbImagePicker = nil;
        if (changed) [weakSelf refreshLauncherOrbPreview];
    }];
    [self.orbImagePicker presentFromSourceView:[self sourceViewForSpecifier:specifier]];
}

- (void)resetLauncherOrbImage:(PSSpecifier *)specifier {
    if (self.orbImagePicker != nil) return;
    __weak typeof(self) weakSelf = self;
    self.orbImagePicker = [[MFLauncherOrbImagePicker alloc] initWithPresenter:self completion:^(BOOL changed) {
        weakSelf.orbImagePicker = nil;
        if (changed) [weakSelf refreshLauncherOrbPreview];
    }];
    [self.orbImagePicker confirmResetFromSourceView:[self sourceViewForSpecifier:specifier]];
}

- (NSArray *)specifiers {
    if (_specifiers == nil) {
        _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
        // The plist carries the product version; the installed package adds its build.
        for (PSSpecifier *specifier in _specifiers) {
            NSString *footer = [specifier propertyForKey:@"footerText"];
            if ([footer isKindOfClass:NSString.class] && [footer hasPrefix:@"开发者："]) {
                [specifier setProperty:[NSString stringWithFormat:@"开发者：张小生\n版本：%@", MFCandidatePackageVersion]
                                forKey:@"footerText"];
            }
            if ([[specifier propertyForKey:@"action"] isEqual:@"chooseLauncherOrbImage"]) {
                [specifier setProperty:[MFLauncherOrbImagePicker currentPreviewImage] forKey:@"iconImage"];
            }
        }
    }
    return _specifiers;
}

@end
