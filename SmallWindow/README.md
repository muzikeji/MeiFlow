# SmallWindow

更新：2026-10-12。在 SpringBoard 中托管真实 App Scene，提供轻量 / Mini / 贴边三种浮动角色以及与系统全屏的双向交接。全部代码运行在 SpringBoard。

## 子目录

| 目录 | 编译文件 / 行数 | 主要类型 |
| --- | --- | --- |
| `Service/` | 8 / 4,290 + 20 个 `.inc` 13,204 | `MFSmallWindowService`（根编排，同类实例兼作每 bundle 的 worker 外观）、`MFSmallWindowRouter`（状态容器）、`MFSmallWindowWorker` / `WorkerExecution`、`MFSmallWindowFacadeLookup`、`MFSmallWindowEnvironment`（SpringBoard 私有 API + 偏好 + 遮挡状态）、`MFSmallWindowReportStore`、`MFSystemLockState` |
| `Core/` | 16 / 3,630 | `MFSmallWindowCoordinator`（Closed → Opening → Lightweight / Mini / EdgeHidden → Closing）、`MFSmallWindowSessionRegistry`（角色槽位与计划）、`MFSmallWindowSessionContext`（bundle 局部状态）、`MFSmallWindowOpenTransaction`、`MFSmallWindowSurfaceLease`、开窗路线 / bootstrap 纯 C 策略 |
| `Scene/` | 24 / 21,335 | `MFIOS17SceneSessionProvider`（主 provider）、`MFExistingSceneSessionProvider`、`MFSceneSurfaceHandoffSessionProvider` + Registry / Session（353 预挂载接收端）、`MFSceneOwnerHandoffController`（显示权交接）、`MFSceneTaskLifecycleBridge`（任务 / 过渡 hooks）、`MFWorkspaceRouteObserver`、`MFWorkspaceHandoffTransaction`、执行 / 显示 lease、方向探测 |
| `Presentation/` | 7 / 8,316 | `MFSmallWindowShellPresenter`（壳体、姿态、白条、缩放、Dock 宿主、输入发布、内容布局、失败提示）、`MFKeyboardCarrierController`、`MFSceneSurfaceContainerView`、`MFSmallWindowVisualTransition` |
| `Geometry/` | 18 / 2,380 | 显示基准、方向、轻量 / Mini / 横屏工作区布局、交互几何、输入合同（多为纯 C，可单测） |
| `Interaction/` | 13 / 8,173 | `MFSmallWindowLauncherController`、`MorePanel`、`AppCatalog`、`QuickItemProvider`、系统手势识别器 ×5、`MFNotificationSmallWindowController`（通知下拉）、`MFWeChatNotificationIdentityProbe` |

## 关键事实

- 角色上限：Lightweight / Mini / EdgeHidden 各 1，浮动记录总数 3；每 bundle 1 条记录；系统全屏保留的记录不占槽位。
- 开窗路线（`MFSmallWindowResolveOpenRoute`）：DirectSystemScene、DirectExistingScene、DirectColdScene、ExactOwnerHandoff、CrossAspectBootstrapHandoff、CrossAspectColdBootstrapHandoff。
- ExactOwnerHandoff 的目标选择（`MFSceneOwnerHandoffController`，393）：iOS 17.1.1 上 App 每次回前台会重建窗口 context，早期捕获的目标很少再匹配，系统宿主的 context 也只在同一次前台会话内等于某一层；多层 App（设置、输入过文字的微信）因此选不出目标而回滚全屏。现在单层 App 选唯一层；多层 App 选"基础层"走已验证的单层 presenter：活宿主正在显示的层 → 窗口 level 最低的层 → 第一层。整 Scene presenter（356）激活后收不到 owner 赋值，395 起不再选用，只保留宿主↔层相关性诊断。
- 接管后的 presenter 归一化（`MFSmallWindowService+HandoffNormalization.inc`，398）：单层 presenter 不会被 UIKit 挂键盘宿主层，小窗落位后在冻结快照下换成 `MFExistingSceneSessionProvider` 的标准整 Scene presenter（`MFSmallWindowCoordinator replaceActiveSessionUsingProvider:`），之后键盘与 Dock 打开的小窗一致。
- 三类事务分开：Mini ↔ 轻量（同一 activeSession，只改 pose / 输入）、浮窗 ↔ 系统全屏（显示权交接）、普通关闭（后台化 / 保留）。
- 开窗成功以“App 通过 IPC 上报的准确前台样本已按目标方向布局”为准，而不是 provider 返回或视图存在。

## 已知结构问题

一类两角的 Service、Router 只存不管、Environment 被下层依赖、Interaction 内含三平台会话身份逻辑、Dock 绑定逻辑重复——详见 [审查 D1–D3、R10–R12](../docs/AUDIT-2026-10-12-CODE-REVIEW.md)。

## 验证入口（项目根运行）

```sh
sh tests/MFPreparedReceiver353Tests.sh
sh tests/MFHandoffWorkspaceLifecycleTests.sh
sh tests/MFFullscreenWorkspaceIssuanceTests.sh
sh tests/run.sh
```
