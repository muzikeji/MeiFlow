#import "MFRootListController.h"
#import "../MFVersion.h"

static CFStringRef const MFNormalAppLaunchObservationRequestNotification =
    CFSTR("com.xcode.meiflow.normal-app-launch-observation-request");

@implementation MFRootListController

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
