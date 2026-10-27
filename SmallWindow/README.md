# SmallWindow

更新：2026-10-27（基线 `1.0.4-009`）。在 SpringBoard 中托管真实 App Scene，提供轻量 / Mini / 贴边三种浮动角色，以及与系统全屏的双向交接。全部代码运行在 SpringBoard。

## 子目录

数量为主 dylib 实际编译的文件；`Makefile` 的 `MF_SMALL_WINDOW_*_FILES` 分组与目录一一对应。

| 目录 | 编译文件 / 行数 | 主要类型 |
| --- | --- | --- |
| `Service/` | 14 / 2,939，另 24 个 `.inc` 13,311 行 | `MFSmallWindowService`（根编排；基类编进 8 个根切片，Reporting 的根半 2026-10-27 起在报告控制器，根专用方法以 `isRootService` 守卫，切片经 `routingComponent` 读写 Router 状态）、`MFSmallWindowBundleSession`（每 bundle 的 worker 实例的真实类型，`MFSmallWindowService` 的子类，覆写 `isRootService` / `rootService` / `routingComponent`；13 个 worker 切片 `MFSmallWindowBundleSession+*.inc`（六个 Bootstrap / Handoff / 就绪切片、OpenPipeline、OpenFailure、UnderlayHandoff、RolePresentation、worker 关闭、Lifecycle 与 Reporting 的 worker 半）编进它；`Worker.bundleSession` 指向它；2026-10-26 审查 D1 三步）、`MFSmallWindowAdmissionController`（准入 / 排队 / 路线 / 替换 / 待处理 Launcher 意图 / 通知会话激活 / 关闭请求：`Service+Router.inc` 编进它，由 Router 持有，Service 留 32 个一行转发器，Router 的 17 个 `pending*` / `transition*` / `activeNotification*` 字段是它的属性；2026-10-26 审查 D14 两步；2026-10-27 再收 keep-alive 关闭标志、Launcher 交互事件队列、全屏目标与通知结果回调）、`MFSmallWindowLockRecoveryController`（锁屏恢复见证：`LockRecovery` 切片编进它，由 Router 持有，Router 的 22 个见证字段是它的属性，切片经 `lockRecovery` 读写，四个根动作交回 Service；2026-10-26，Router 命令接口的第一个对象）、`MFSmallWindowSwitcherOcclusionController`（AppSwitcher 视觉遮挡：主 Switcher 窗口证据与压制标志及 Lifecycle 的三个方法原文，由 Router 持有，服务留两个通知转发器；2026-10-27，Router 命令接口第二步）、`MFSmallWindowReportingController`（根报告：活动会话索引的去抖持久化、键盘外置状态核对、报告快照；`Service+Reporting.inc` 编进它，Router 的 4 个去抖字段是它的属性，由 Router 持有，服务留五个转发器；2026-10-27，Router 命令接口第三步）、`MFFullscreenShrinkTransition`（Router 持有的 Full → Mini 过渡对象：进行中的交互、最近的手势与意图序号、候选采样、手指推进，开始缩回经委托回到根 Service；2026-10-26 审查 D9）、`MFSmallWindowComposition`（组合根：TaskBridge / RouteObserver / OwnerHandoff / Launcher 的回调与 NSNotification 观察接到 Service 方法上，每个回调一行转交；2026-10-22 审查 D20）、`MFSmallWindowRouter`（根状态与 worker 注册表，11 个公开属性，全是对象引用：准入、锁屏恢复、Switcher 遮挡、根报告四个控制器与过渡对象、Launcher、报告仓、Worker 表、会话登记表、委托、`started`；保留后台任务经六个命令读写）、`MFSmallWindowWorker` / `WorkerExecution`、`MFSmallWindowReportStore`、`MFLandscapeHorizontalResetRequest`（设置页“恢复横屏默认横向位置”的执行端）；Service 的类扩展在 `MFSmallWindowService+Private.h`，切片共用的常量与辅助在 `MFSmallWindowServiceInternal.h` |
| `System/` | 3 / 1,658 | `MFSmallWindowSystemAdaptation`（SpringBoard 私有 API：Workspace 打开、回桌面、前台 App / 主显示方向 / Scene 身份解析、全局手势注册）、`MFSmallWindowOverlayState`（AppSwitcher / CoverSheet / 锁屏的观察与遮挡判定）、`MFSmallWindowPreferences`（小窗偏好名，经 Runtime `MFPreferences` 读写）——2026-10-26 审查 D2 从 `Service/MFSmallWindowEnvironment` 拆出，旧名留作过渡伞头文件 |
| `Core/` | 16 / 3,820 | `MFSmallWindowCoordinator`（Closed → Opening → Lightweight / Mini / EdgeHidden → Closing）、`MFSmallWindowSessionRegistry`（角色槽位与计划）、`MFSmallWindowSessionContext`、`MFSmallWindowOpenTransaction`、`MFSmallWindowSurfaceLease`、`MFSmallWindowRequest`（请求与来源）、开窗路线 / bootstrap 纯 C 策略；`MFOpenTimeline`（开窗主线程时间线日志） |
| `Scene/` | 24 / 21,119 | `MFIOS17SceneSessionProvider`（主 provider）、`MFExistingSceneSessionProvider`、`MFSceneSurfaceHandoffSessionProvider` + Registry / Session（预挂载接收端）、`MFSceneOwnerHandoffController`（显示权交接）、`MFSceneTaskLifecycleBridge`（任务 / 过渡 hook、Scene 保护）、`MFWorkspaceRouteObserver`、`MFWorkspaceHandoffTransaction`、执行 / 显示 lease、方向探测 |
| `Presentation/` | 10 / 10,849 | `MFSmallWindowShellPresenter`（壳体、姿态、白条、缩放、Dock 宿主、输入发布、失败提示）、`MFKeyboardCarrierController`、`MFSmallWindowInteractiveShrink`（Full → Mini 手指路径模型与渲染服务器轨迹）、`MFFullscreenShrinkTakeover`（Full → Mini 替身卡片）、`MFFullscreenHandoffCurtain`（浮窗 → 全屏帘幕）、`MFSceneSurfaceContainerView`、`MFSmallWindowVisualTransition`、`MFSmallWindowSurfaceReader`、`MFPassThroughWindow` |
| `Geometry/` | 18 / 2,512 | 显示基准、方向、轻量 / Mini / 横屏工作区布局、交互几何、输入合同、过渡几何、`MFSmallWindowMotion.h`（统一动效参数）——多为纯 C，可单测 |
| `Interaction/` | 14 / 7,836 | `MFSmallWindowLauncherController`、`MorePanel`、`AppCatalog`、`QuickItemProvider`（功能直达的目录 `MFSmallWindowFunctionCatalog` 2026-10-22 搬到 Runtime，审查 D13）、系统手势识别器 ×5 与 Corner / Shrink / Mini 共用的断言租约 `MFSystemGestureAssertion`（2026-10-26 审查 R10）、`MFHomeGestureContinuation`（让 SpringBoard 的 Home 手势收尾）、`MFLauncherVisibilityLog`（小熊猫显示裁决的持久记录，454）；通知下拉 / 弹幕点按的入口、通知 → 会话查找、横幅收起、通知对象图候选 2026-10-26 搬到顶层 `Notification/`（审查 D3） |

## 关键事实

- 角色上限：Lightweight / Mini / EdgeHidden 各 1；每 bundle 1 条记录；系统全屏保留的记录不占槽位。
- 开窗路线（`MFSmallWindowResolveOpenRoute`）：DirectSystemScene、DirectExistingScene、DirectColdScene、ExactOwnerHandoff、CrossAspectBootstrapHandoff、CrossAspectColdBootstrapHandoff。
- 四类事务分开：Mini ↔ 轻量（同一 activeSession，只改姿态 / 输入）、全屏 → Mini（连续卡片 + 显示权交接）、浮窗 → 全屏（放大 + 帘幕 + 显示权交接）、普通关闭（后台化 / 保留）。
- 开窗成功以“App 通过 IPC 上报的准确前台样本已按目标方向布局”为准，而不是 provider 返回或视图存在。
- 请求来源（`MFSmallWindowRequestSource`）：弹幕点按、通知下拉、底角手势、小熊猫、外部 App 打开、全屏缩小。全屏缩小排队时只靠来源 `FullscreenShrink` 识别，出队后回到 `routeFullscreenShrinkBundleIdentifier:anchorSide:`。
- Full → Mini 流程见 [ARCHITECTURE §6.3](../docs/ARCHITECTURE.md)：手势开始先让 App 收起键盘；ExactOwnerHandoff 在交接当下从当前 Scene 取目标（多层 App 用基础层）；落位后 `Service+HandoffNormalization.inc` 在冻结快照下换成标准整 Scene presenter（`MFSmallWindowCoordinator replaceActiveSessionUsingProvider:`），失败则关闭该小窗。
- 弹幕点按与通知下拉共用准入（`openBarrageBundleIdentifierIfAdmissible:…`，来源 `barrage`）。

## 已知结构问题

一类两角的 Service（角色现在由类决定：根 `MFSmallWindowService` 本体 443 行 + 8 个 `.inc` 3,188 行，worker 子类 `MFSmallWindowBundleSession` 100 行 + 13 个 `.inc` 6,825 行，准入控制器 167 行 + `Router.inc` 1,986 行，锁屏恢复控制器 111 行 + 其切片 912 行，Switcher 遮挡控制器 282 行，报告控制器 99 行 + 其切片 400 行；`routerMode` 已删，根专用方法以 `isRootService` 守卫 28 处）、Router 只存不管（2026-10-26 审查 D14 起持有准入、锁屏恢复、Switcher 遮挡、根报告四个控制器与过渡对象，`pending*` / `transition*` / `activeNotification*` 与 keep-alive 关闭 / Launcher 事件队列 / 全屏目标 / 通知结果回调已归准入控制器、锁屏见证已归锁屏恢复控制器、Switcher 证据已归 Switcher 遮挡控制器、报告去抖字段已归报告控制器，保留后台任务经 Router 的六个命令）、Full → Mini 组件（InteractiveShrink、Takeover、HomeGestureContinuation、Curtain）都是进程级对象，生命周期由 Service 的 Lifecycle 切片串起；worker 模式切片已增至 21 个；方向权威探针（`MFSceneOrientationAuthorityProbe`，1,046 行）与启动布局探针仍在产品目录里（431 起只在详细诊断日志打开时运行）。这些问题共享一个根因：21 个 `.inc` 被 `#include` 进同一个编译单元并共享同一个类扩展的全部状态（审查 D14）——详见 [审查 §6、§10](../docs/AUDIT-2026-10-21-ARCHITECTURE-REVIEW.md)。2026-10-21 审查补充：Router / Worker / WorkerExecution 已拆出；审查 D19 的第一步同日完成——21 个切片改为经 `self.routingComponent.<名字>` 读写 Router 状态、经 Router 查找 worker 外观，`MFSmallWindowService.m` 的 120 个转发访问器、`MFSmallWindowFacadeLookup` 与 5 个空 setter 删除，`replacePresenterDirect:` 经拥有该 Context 的 Worker 绑定 presenter（F5 / F7 / F8）；组合根（TaskBridge / RouteObserver / OwnerHandoff / Launcher 的 7 个回调）与 452 / 453 的回桌面关窗策略原来一起写在 `Lifecycle.inc` 的 `start` 里（D20），2026-10-22 拆开：接线抽成 `MFSmallWindowComposition`，回桌面关窗判定回到 `handleFrontDisplayDidChangeAtRoot:`，手指跟踪推进回到 `FullscreenHandoff.inc` 的 `handleFullscreenShrinkProgressForGesture:`，`start` 423 → 66 行。2026-10-26 批次（1.0.4-004）：Router 切片编进 `MFSmallWindowAdmissionController`（D14 第一刀，属性搬移未做）、Environment 拆成 `System/` 三个单元（D2，子目录 → `Service/` 的边归零）、通知业务搬到顶层 `Notification/`（D3）、锁屏观察与偏好读写收进 Runtime（R28 / D18）、冷热 Bootstrap 共享取消复位与失败路径（R11）；Full → Mini 过渡对象（D9）与手势识别器共用断言对象（R10）当时未做。同日第二批（1.0.4-005，用户放行全部剩余项）：Router 的 17 个准入字段归控制器（D14 第二步）、`MFFullscreenShrinkTransition`（D9）、三个识别器共用 `MFSystemGestureAssertion`（R10）、worker 实例改为子类 `MFSmallWindowBundleSession` 并编进六个无根分支的切片（D1 第一步）、交接事务改读 `MFApplicationSceneLifecycleSnapshot`（R15）；同日第三批（1.0.4-006）：D1 做完——五个带根分支的切片搬入子类、根关闭留在基类、Lifecycle / Reporting 分半、`routerMode` 删除、façade 改名 `bundleSession`；BundleSession 与 Service 的 import 收窄。同日第四批（1.0.4-007）：Router 的 22 个锁屏恢复见证字段归 `MFSmallWindowLockRecoveryController`（Router 命令接口的第一个对象），SessionRecord 对运行时对象改为 weak；Router 其余 21 个属性仍由切片经 `routingComponent` 直接读写，见审查 §11。2026-10-27 第五批（1.0.4-008）：Router 命令接口第二步——keep-alive 关闭、Launcher 事件队列、全屏目标、通知结果回调归准入控制器，保留后台任务改为 Router 的六个命令（字典私有），AppSwitcher 视觉遮挡成对象 `MFSmallWindowSwitcherOcclusionController`；Router 公开属性 21 → 14，剩下的是对象引用、`started` 与根报告去抖字段，见审查 §11。2026-10-27 第六批（1.0.4-009）：Router 命令接口第三步——根报告成对象 `MFSmallWindowReportingController`，4 个去抖字段归它；Router 公开属性 14 → 11，剩下的是四个控制器、过渡对象、Launcher、报告仓、Worker 表、会话登记表、委托与 `started`，没有裸状态可收，见审查 §11。

## 验证入口（项目根运行）

```sh
sh tests/MFPreparedReceiverTests.sh
sh tests/MFHandoffWorkspaceLifecycleTests.sh
sh tests/MFFullscreenShrinkReplicaTests.sh
sh tests/MFHomeGestureContinuationTests.sh
sh tests/run.sh
```
