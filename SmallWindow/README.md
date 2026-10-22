# SmallWindow

更新：2026-10-22（基线 `1.0.4-002`）。在 SpringBoard 中托管真实 App Scene，提供轻量 / Mini / 贴边三种浮动角色，以及与系统全屏的双向交接。全部代码运行在 SpringBoard。

## 子目录

数量为主 dylib 实际编译的文件；`Makefile` 的 `MF_SMALL_WINDOW_*_FILES` 分组与目录一一对应。

| 目录 | 编译文件 / 行数 | 主要类型 |
| --- | --- | --- |
| `Service/` | 9 / 4,144，另 21 个 `.inc` 13,605 行 | `MFSmallWindowService`（根编排；同一个类的实例兼作每 bundle 的 worker 外观，切片经 `routingComponent` 读写 Router 状态）、`MFSmallWindowComposition`（组合根：TaskBridge / RouteObserver / OwnerHandoff / Launcher 的回调与 NSNotification 观察接到 Service 方法上，每个回调一行转交；2026-10-22 审查 D20）、`MFSmallWindowRouter`（根状态与 worker 注册表）、`MFSmallWindowWorker` / `WorkerExecution`、`MFSmallWindowEnvironment`（SpringBoard 私有 API + 偏好 + 遮挡状态）、`MFSmallWindowReportStore`、`MFSystemLockState`、`MFLandscapeHorizontalResetRequest`（设置页“恢复横屏默认横向位置”的执行端） |
| `Core/` | 16 / 3,823 | `MFSmallWindowCoordinator`（Closed → Opening → Lightweight / Mini / EdgeHidden → Closing）、`MFSmallWindowSessionRegistry`（角色槽位与计划）、`MFSmallWindowSessionContext`、`MFSmallWindowOpenTransaction`、`MFSmallWindowSurfaceLease`、`MFSmallWindowRequest`（请求与来源）、开窗路线 / bootstrap 纯 C 策略；`MFOpenTimeline`（开窗主线程时间线日志） |
| `Scene/` | 24 / 21,947 | `MFIOS17SceneSessionProvider`（主 provider）、`MFExistingSceneSessionProvider`、`MFSceneSurfaceHandoffSessionProvider` + Registry / Session（预挂载接收端）、`MFSceneOwnerHandoffController`（显示权交接）、`MFSceneTaskLifecycleBridge`（任务 / 过渡 hook、Scene 保护）、`MFWorkspaceRouteObserver`、`MFWorkspaceHandoffTransaction`、执行 / 显示 lease、方向探测 |
| `Presentation/` | 10 / 10,854 | `MFSmallWindowShellPresenter`（壳体、姿态、白条、缩放、Dock 宿主、输入发布、失败提示）、`MFKeyboardCarrierController`、`MFSmallWindowInteractiveShrink`（Full → Mini 手指路径模型与渲染服务器轨迹）、`MFFullscreenShrinkTakeover`（Full → Mini 替身卡片）、`MFFullscreenHandoffCurtain`（浮窗 → 全屏帘幕）、`MFSceneSurfaceContainerView`、`MFSmallWindowVisualTransition`、`MFSmallWindowSurfaceReader`、`MFPassThroughWindow` |
| `Geometry/` | 18 / 2,512 | 显示基准、方向、轻量 / Mini / 横屏工作区布局、交互几何、输入合同、过渡几何、`MFSmallWindowMotion.h`（统一动效参数）——多为纯 C，可单测 |
| `Interaction/` | 17 / 9,233 | `MFSmallWindowLauncherController`、`MorePanel`、`AppCatalog`、`QuickItemProvider`（功能直达的目录 `MFSmallWindowFunctionCatalog` 2026-10-22 搬到 Runtime，审查 D13）、系统手势识别器 ×5、`MFNotificationBannerDismissal`（下拉后收起横幅）、`MFHomeGestureContinuation`（让 SpringBoard 的 Home 手势收尾）、`MFNotificationSmallWindowController`（通知下拉、弹幕点按、后台未读的入口）、`MFNotificationConversationLookup`（三处共用的通知 → 会话查找）、`MFNotificationIdentityCandidates`（通知对象图遍历）、`MFLauncherVisibilityLog`（小熊猫显示裁决的持久记录，454） |

## 关键事实

- 角色上限：Lightweight / Mini / EdgeHidden 各 1；每 bundle 1 条记录；系统全屏保留的记录不占槽位。
- 开窗路线（`MFSmallWindowResolveOpenRoute`）：DirectSystemScene、DirectExistingScene、DirectColdScene、ExactOwnerHandoff、CrossAspectBootstrapHandoff、CrossAspectColdBootstrapHandoff。
- 四类事务分开：Mini ↔ 轻量（同一 activeSession，只改姿态 / 输入）、全屏 → Mini（连续卡片 + 显示权交接）、浮窗 → 全屏（放大 + 帘幕 + 显示权交接）、普通关闭（后台化 / 保留）。
- 开窗成功以“App 通过 IPC 上报的准确前台样本已按目标方向布局”为准，而不是 provider 返回或视图存在。
- 请求来源（`MFSmallWindowRequestSource`）：弹幕点按、通知下拉、底角手势、小熊猫、外部 App 打开、全屏缩小。全屏缩小排队时只靠来源 `FullscreenShrink` 识别，出队后回到 `routeFullscreenShrinkBundleIdentifier:anchorSide:`。
- Full → Mini 流程见 [ARCHITECTURE §6.3](../docs/ARCHITECTURE.md)：手势开始先让 App 收起键盘；ExactOwnerHandoff 在交接当下从当前 Scene 取目标（多层 App 用基础层）；落位后 `Service+HandoffNormalization.inc` 在冻结快照下换成标准整 Scene presenter（`MFSmallWindowCoordinator replaceActiveSessionUsingProvider:`），失败则关闭该小窗。
- 弹幕点按与通知下拉共用准入（`openBarrageBundleIdentifierIfAdmissible:…`，来源 `barrage`）。

## 已知结构问题

一类两角的 Service（60 处 `routerMode`，Service + 21 个 `.inc` 共 14,882 行）、Router 只存不管、Environment 被 Scene / Interaction / Presentation / Core 共 21 个文件 import、Interaction 内含三平台会话身份逻辑、Dock 绑定逻辑两份、Full → Mini 组件（InteractiveShrink、Takeover、HomeGestureContinuation、Curtain）都是进程级对象，生命周期由 Service 的 Lifecycle 切片串起；worker 模式切片已增至 21 个；方向权威探针（`MFSceneOrientationAuthorityProbe`，1,046 行）与启动布局探针仍在产品目录里（431 起只在详细诊断日志打开时运行）。这些问题共享一个根因：21 个 `.inc` 被 `#include` 进同一个编译单元并共享同一个类扩展的全部状态（审查 D14）——详见 [审查 §6、§10](../docs/AUDIT-2026-10-21-ARCHITECTURE-REVIEW.md)。2026-10-21 审查补充：Router / Worker / WorkerExecution 已拆出；审查 D19 的第一步同日完成——21 个切片改为经 `self.routingComponent.<名字>` 读写 Router 状态、经 Router 查找 worker 外观，`MFSmallWindowService.m` 的 120 个转发访问器、`MFSmallWindowFacadeLookup` 与 5 个空 setter 删除，`replacePresenterDirect:` 经拥有该 Context 的 Worker 绑定 presenter（F5 / F7 / F8）；组合根（TaskBridge / RouteObserver / OwnerHandoff / Launcher 的 7 个回调）与 452 / 453 的回桌面关窗策略原来一起写在 `Lifecycle.inc` 的 `start` 里（D20），2026-10-22 拆开：接线抽成 `MFSmallWindowComposition`，回桌面关窗判定回到 `handleFrontDisplayDidChangeAtRoot:`，手指跟踪推进回到 `FullscreenHandoff.inc` 的 `handleFullscreenShrinkProgressForGesture:`，`start` 423 → 66 行。

## 验证入口（项目根运行）

```sh
sh tests/MFPreparedReceiver353Tests.sh
sh tests/MFHandoffWorkspaceLifecycleTests.sh
sh tests/MFFullscreenShrinkReplicaTests.sh
sh tests/MFHomeGestureContinuationTests.sh
sh tests/run.sh
```
