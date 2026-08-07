#import "MFRootListController.h"

static CFStringRef const MFSmallWindowProbeRequestNotification =
    CFSTR("com.xcode.meiflow.small-window.probe-request");
static CFStringRef const MFSmallWindowHostConstructionRequestNotification =
    CFSTR("com.xcode.meiflow.small-window.host-construction-request");
static CFStringRef const MFSmallWindowLifecycleProbeRequestNotification =
    CFSTR("com.xcode.meiflow.small-window.lifecycle-probe-request");
static CFStringRef const MFSceneTransactionProbeRequestNotification =
    CFSTR("com.xcode.meiflow.small-window.transaction-probe-request");
static CFStringRef const MFSceneOwnershipProbeRequestNotification =
    CFSTR("com.xcode.meiflow.small-window.scene-ownership-probe-request");
static CFStringRef const MFFunctionalSceneSessionRequestNotification =
    CFSTR("com.xcode.meiflow.small-window.functional-session-request");
static CFStringRef const MFTrollOpenReuseBranchRequestNotification =
    CFSTR("com.xcode.meiflow.small-window.trollopen-reuse-branch-request");

@implementation MFRootListController

- (NSArray *)specifiers {
    if (_specifiers == nil) {
        _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    }
    return _specifiers;
}

- (void)captureSmallWindowRuntimeReport {
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(),
        MFSmallWindowProbeRequestNotification,
        NULL,
        NULL,
        true
    );

    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"已请求采集"
                         message:@"魅流只会读取 Scene 类、标识、selector 和 ABI，不会打开小窗或读取聊天内容。"
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好"
                                             style:UIAlertActionStyleDefault
                                           handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)testSmallWindowHostConstruction {
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(),
        MFSmallWindowHostConstructionRequestNotification,
        NULL,
        NULL,
        true
    );

    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"已请求构造测试"
                         message:@"本次只对当前设置 Scene 创建不可见宿主及其 layer host view 并立即释放，不加入视图层级，不测试微信，不读取界面内容。"
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好"
                                             style:UIAlertActionStyleDefault
                                           handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)captureSmallWindowLifecycle {
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"只读重放 0.5.9 条件？"
                         message:@"本次不会创建或更新 Scene。点击开始后请立即返回桌面，0.5.12 会在 8 秒内只读记录同一个设置 Scene 的 legacy、对象身份、transaction ID、client/provider、PID 和图层变化。"
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消"
                                             style:UIAlertActionStyleCancel
                                           handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"开始并返回桌面"
                                             style:UIAlertActionStyleDefault
                                           handler:^(__unused UIAlertAction *action) {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            MFSmallWindowLifecycleProbeRequestNotification,
            NULL,
            NULL,
            true
        );
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)captureSceneTransactionSurface {
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(),
        MFSceneTransactionProbeRequestNotification,
        NULL,
        NULL,
        true
    );

    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"已请求采集"
                         message:@"0.5.7 只读取 TrollOpen 技术路线涉及的 Scene/workspace transaction 类、selector、ABI 和现有设置 Scene 对象类型；不会创建或修改 Scene，不会打开窗口。"
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好"
                                             style:UIAlertActionStyleDefault
                                           handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)captureModernSceneWorkspaceOwnership {
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(),
        MFSceneOwnershipProbeRequestNotification,
        NULL,
        NULL,
        true
    );

    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"已请求系统 Owner 合同采集"
                         message:@"0.7.3 只读取当前 Settings Scene、main display scene manager、display identity、App process/identity 以及 scene entity initializer 的对象类型和 ABI；不会调用 initializer，不会创建、更新或激活 Scene，也不会创建窗口或申请保活权限。"
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好"
                                             style:UIAlertActionStyleDefault
                                           handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)captureTrollOpenEntityInitializer {
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"开始 0.7.41 微信 Scene presenter 只读合同验证？"
                         message:@"开始前请先在多任务界面划掉微信。点击开始后立即返回桌面并等待约 70 秒，不要操作 TrollOpen 或魅流其他小窗按钮。0.7.41 重放 0.7.40 已验证的 update transaction completion + begin；微信 Scene 出现后，只读取其 identifier、legacy、settings/client/process/layers、uiPresentationManager 及 createPresenterWithIdentifier: ABI。不会创建 presenter、presentation view 或窗口，也不会主动显示或关闭 Scene。"
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消"
                                             style:UIAlertActionStyleCancel
                                           handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"开始并返回桌面"
                                             style:UIAlertActionStyleDefault
                                           handler:^(__unused UIAlertAction *action) {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            MFTrollOpenReuseBranchRequestNotification,
            NULL,
            NULL,
            true
        );
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)testManagedSettingsSmallWindow {
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"开始 0.7.49 微信 Owner definition 热态恢复测试？"
                         message:@"点击后立即返回桌面。第一次请先从多任务界面划掉微信，以建立冷态 entity/handle Owner 租约；第一次小窗关闭后不要划掉微信，再点击一次。第二次只在同一 Scene、同一 handle、同一 Owner 租约和同一运行中 process 全部匹配时，以新 workspace context 重建该 Scene 的完整 definition/parameters transaction；不重启进程、不创建第二个 Scene、不直接 activate。真实小窗显示 8 秒后自动关闭；任一身份或 ABI 不匹配都会停止。"
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消"
                                             style:UIAlertActionStyleCancel
                                           handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"开始并返回桌面"
                                             style:UIAlertActionStyleDefault
                                           handler:^(__unused UIAlertAction *action) {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            MFFunctionalSceneSessionRequestNotification,
            NULL,
            NULL,
            true
        );
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
