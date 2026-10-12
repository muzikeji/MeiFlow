# Runtime

更新：2026-10-12。被多个模块与多个进程共用的底层设施。注意：这里并非纯底层，部分文件含生产业务 hook（见下表“备注”）。

| 文件 | 运行进程 | 职责 | 备注 |
| --- | --- | --- | --- |
| `MFRuntimeSupport` | 全部 | 只允许 iOS 17.1.1 | |
| `MFConstants.h` | 全部 | 跨进程标识的唯一定义：三平台 bundle id、偏好域与变更通知、IPC 端口、libSandy profile 名、IPC 内部通知名 | 修改即协议 / 安装变更，需同步 `layout/Library/libSandy` |
| `MFSandboxProfile.h` | App、mediaserverd、设置 | 共享 libSandy 加载与 `libSandy_applyProfile`（header-only）；调用方自管“已应用 / 进行中”状态并在锁外调用 | |
| `MFInterprocessBridgeCore` | SpringBoard（服务端）、App、mediaserverd | 全局端口 `com.xcode.meiflow.ipc`：message 1–7（弹幕、前台状态、键盘 ×3、诊断脉冲、相机 scope），Darwin 唤醒，经 `MFSandboxProfile.h` 应用 libSandy profile | 1,709 行单体，各消息域共用静态状态 |
| `MFSceneStateBridge`、`MFKeyboardStateBridge` | 同上 | Core 的窄封装与候选校验 | 通知名与 Core 共用 `MFConstants.h` 中的同一取值 |
| `MFSceneHostSelection.h` | App | 唯一前台 Scene / 窗口选择（有歧义即拒绝） | 并非所有调用方都使用它 |
| `MFContentLayout.h` | App、SpringBoard | 内容布局字典与安全取值 | `MFContentLayoutObject` 也被当作通用 getter 使用 |
| `MFKeyboardClientRuntime` | 所有第三方 UIKit App | 下沉键盘时改写键盘参考尺寸与遮挡高度；拉取外置状态 | hooks 不论开关都会安装 |
| `MFAppClientPolicy.h` | App | 判断是否启动 App 端 Scene / 键盘客户端（排除 SpringBoard、设置） | |
| `MFAppLifecycleDiagnostics` | App | 生命周期 / 相机 / URL 事件 → 诊断脉冲 | |
| `MFCameraAccessState` | SpringBoard、mediaserverd | 发布 / 读取允许后台使用相机的 bundle 列表 | 同时写一份只被诊断收集的 plist |
| `MFCameraDaemon` | mediaserverd | hook `hasBackgroundCameraAccess` | 每次调用都同步 IPC（审查 B1） |
| `MFExternalApplicationDiagnostics` | SpringBoard | hook `SBMainWorkspace` 打开应用、URL、过渡执行入口；把过渡交给原生路由 | 名为诊断，实为生产路由入口 |
| `MFNativeApplicationRouter` | SpringBoard | 小窗内 App 打开另一 App 时的浮窗路由与返回关系 | 宿主协议 `MFNativeApplicationHosting` 由 `MFSmallWindowService` 实现 |
| `MFFactoryReset` | 全部 | 设置页触发的全量重置；会话 App 清理后退出 | 不清理诊断服务报告（审查 B2） |
| `MFLandscapeHorizontalReset.h` | 设置 | 删除横屏横向位置键 | 直接改 SpringBoard 使用中的偏好（审查 B7） |
| `MFSystemPresentationDiagnostics`、`MFPresentationContinuityDiagnostics.h` | SpringBoard | 启动快照与连续性日志 | |
| `MFCandidateIdentity.h` | 全部 | 构建身份 + 已加载镜像 UUID | |
| `MFAsyncOperationPolicy` | SpringBoard | 异步操作代际判定（纯 C） | |
| `MFSettingsIconHooks.inc` | 设置 | 设置列表图标 | 被 `Tweak.xm` include |
| `Diagnostics/` | 设置、诊断服务（`MFDiagnosticIdentityReporter` 进所有被注入进程） | 诊断路径、会话存储、归档、日志源 | 实际属于诊断模块 |

架构全貌见 [docs/ARCHITECTURE.md](../docs/ARCHITECTURE.md)。
