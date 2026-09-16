#import "../Runtime/MFFactoryReset.h"
#import "MFRootListController.h"
#import "../MFVersion.h"

static CFStringRef const MFNormalAppLaunchObservationRequestNotification =
    CFSTR("com.xcode.meiflow.normal-app-launch-observation-request");

@interface MFRootListController ()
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
        message:@"将恢复所有默认设置，清除应用列表、位置与尺寸、Dock 固定与黑名单、头像和会话缓存及诊断记录。桌面将重新加载，微信、QQ、抖音需要重新打开。不会删除这些 App 的聊天记录、账号或其他数据。"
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


- (NSArray *)specifiers {
    if (_specifiers == nil) {
        _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    }
    return _specifiers;
}

- (void)captureNormalApplicationLaunchObservation {
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:[NSString stringWithFormat:@"采集 %@ schema 68 报告？", MFMeiFlowVersion]
                         message:@"本次只读观察 60 秒，不会主动打开 App 或创建 Scene。请录屏测试竖屏 Launcher、固定启用的全屏斜滑缩 Mini、Interactive/Mounted、A/B 原子交换、新 App 替换、主窗下拉全屏后 Mounted 保持及关闭后二开；同时确认普通竖直 Home 上滑仍正常返回桌面。重点核对 Coordinator、Presenter、Registry 与 SurfaceLease 的唯一 typed 稳定态、Mini 主显示级单一全局输入 owner 与内容禁触、Lightweight 缩放下限 0.70、标准 Mini 0.34、竖屏显示中的原生横屏 App Mini 0.45、sticky intent，以及失败回滚或 fail-closed。结束后回收 schema 68 current/history，核对角色 before/after、稳定态 commit、同一 Scene/handle/process、唯一 Surface owner及横屏 Mini 独立纵向位置。"
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消"
                                             style:UIAlertActionStyleCancel
                                           handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"开始并返回桌面"
                                             style:UIAlertActionStyleDefault
                                           handler:^(__unused UIAlertAction *action) {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            MFNormalAppLaunchObservationRequestNotification,
            NULL,
            NULL,
            true
        );
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
