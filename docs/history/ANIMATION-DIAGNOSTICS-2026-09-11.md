# 当前动画合同与 331 修正

核对日期：2026-09-12。本文以当前工作树源码为准，候选包为 `com.xcode.meiflow` / `0.8.8-331`。旧日志仍作为历史证据保留，不能覆盖当前源码事实。

## 当前真实调用链

```text
MFSystemLightweightGestureRecognizer
  → MFSmallWindowShellPresenter -handleLightweightSystemGesture:
  → MFSmallWindowVisualTransition
  → minimizeRequestHandler / fullscreenRequestHandler
  → Root Service 角色计划与当前 Scene/Surface 交接
```

识别器负责触点归属、白条方向候选、双击关闭和位移采样。Presenter 负责 source/target pose、实际行程、tracking progress、释放完成判定和视觉驱动。Root Service 负责角色提交，不替代手势视觉进度。

## 331 当前实现

- 手指仍在屏幕上时，Presenter 使用 `MFSmallWindowInteractiveTrackingProgress`，只按有向位移除以动态行程更新 pose；速度不再直接抢跑主动 pose。[`MFSmallWindowShellPresenter.m`](../../SmallWindow/Presentation/MFSmallWindowShellPresenter.m#L1696-L1740)
- 动态行程由 source/target pose、白条抓取点和显示轴长度计算，带随显示轴变化的 25% 下限和 75% 上限；不再把 `128 pt` 当作所有设备的完整行程。[`MFSmallWindowTransitionGeometry.c`](../../SmallWindow/Geometry/MFSmallWindowTransitionGeometry.c#L66-L86)
- 活动白条路径不再使用固定 `44 pt` 阈值：识别器以 12 pt 点按容差提供当前方向候选，触觉反馈在动态行程的 50% 处触发。Presenter 在释放时要求实际进度至少达到动态行程的 12%，并结合 120 ms 的释放速度预测是否完成。[`MFSmallWindowInteractionGeometry.c`](../../SmallWindow/Geometry/MFSmallWindowInteractionGeometry.c#L37-L75)、[`MFSmallWindowShellPresenter.m`](../../SmallWindow/Presentation/MFSmallWindowShellPresenter.m#L1776-L1818)
- Mini 左右预览目标在屏幕中间 20% 宽度内连续插值，并通过 `updateTrackingTargetPose:` 更新，释放时若最终目标不同，则从当前可见 pose 重新建立一次目标。[`MFSmallWindowVisualTransition.m`](../../SmallWindow/Presentation/MFSmallWindowVisualTransition.m#L41-L55)、[`MFSmallWindowShellPresenter.m`](../../SmallWindow/Presentation/MFSmallWindowShellPresenter.m#L1704-L1714)
- 释放后的交互收尾使用有符号、临界阻尼的 spring progress；回拉时的初始速度可以指向原目标的反方向，driver 会保留这段初始运动并在原始 progress 域内限制结果。[`MFSmallWindowTransitionGeometry.c`](../../SmallWindow/Geometry/MFSmallWindowTransitionGeometry.c#L88-L108)、[`MFSmallWindowVisualTransition.m`](../../SmallWindow/Presentation/MFSmallWindowVisualTransition.m#L70-L112)
- 同一 `MFSmallWindowVisualTransition` 贯穿白条预览和被接受的 Mini/全屏收尾。`animateLiveToCenter` 会先尝试接续白条 driver，只有目标或 generation 不匹配时才回到当前可见 pose 建立新 transition。[`MFSmallWindowShellPresenter.m`](../../SmallWindow/Presentation/MFSmallWindowShellPresenter.m#L642-L668)
- 诊断同时记录 `travelDistance`、`rawProgress`、`trackingProgress`、`releaseVelocity`、实际应用的 center/scale 和 apply timestamp。`easedProgress` 只保留在历史/诊断兼容字段中，不能当作当前屏幕 pose。[`MFSmallWindowShellPresenter.m`](../../SmallWindow/Presentation/MFSmallWindowShellPresenter.m#L1718-L1742)

FullscreenShrink 已使用按起点和显示高度计算的 travel，并在释放收尾使用 release velocity；其输入闭环位于 [`MFSmallWindowService+Lifecycle.inc`](../../SmallWindow/Service/MFSmallWindowService+Lifecycle.inc#L479-L510)。

## 视频与日志能证明什么

用户提供的视频显示，系统多任务段由 Workspace/Switcher 持有连续交互；魅流段在白条候选确认后有自定义收尾段。这符合当前源码的“候选确认”和“Presenter/Service 角色提交”边界，不能从视频单独推导 UIKit 丢失 Changed。

同设备 v4 采样的轻量慢滑有 42 个样本，`trackingProgress` 从 `0.104` 到 `1.0`，回退次数为 0；这否定“轻量主要因为中间事件丢失”。旧 v2 中的 `0.85` 停滞和速度前瞻倒退描述的是当时实现，不能继续写成 331 当前行为。[`analysis-summary.json`](../../device-access/330-animation-follow-v4/analysis-summary.json)

331 新增的纯逻辑和 Presenter 夹具覆盖动态行程、短滑取消、拖回起点取消候选、同 driver 接续到 Mini、释放速度方向和 spring 回拉。它们证明源码策略，不证明设备逐帧观感。

## 未完成的设备边界

当前没有 331 同设备的新视频，因此不能宣称已经达到系统多任务的像素级速度曲线。仍需在同一设备上复测慢滑、快滑、短滑取消、跨中线换侧、向全屏方向释放，以及全屏 Surface 首帧和圆角交接。系统私有 animator 没有可安全复用的公开 ABI；目标是复现连续进度、速度接续、目标几何和 Surface readiness 合同。

黑帧属于独立的 Workspace Surface readiness 问题，不能用调整 Mini spring 代替。全屏交接会检查当前 coordinator.activeSession 的 `presentationReadiness.ready` 与 `layerCount > 0`；这不等价于系统目标 Surface 首帧已经显示，相关源码见 [`MFSmallWindowService+FullscreenHandoff.inc`](../../SmallWindow/Service/MFSmallWindowService+FullscreenHandoff.inc#L251-L271)。

## 后续验收标准

1. 触点持续移动时，`trackingProgress` 和实际应用的 center/scale 同向变化，不出现固定行程提前锁死。
2. 触点回到起点并释放时，不提交 Mini，窗口从当前 pose 回弹。
3. 超过动态行程中点且朝目标方向释放时，收尾从最后一个 applied pose 开始。
4. 慢滑与快滑的 release settle 起点和初速度不同，但最终都到同一个目标 pose。
5. 331 包、主 dylib UUID、安装日志和操作窗口一致后，才把设备观感写成已验收。
