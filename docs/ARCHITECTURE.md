# MeiFlow 当前运行架构

核对日期：2026-09-16。当前工作树候选为 `com.xcode.meiflow` / `0.8.8-332`。基线身份和验证结果见 [`BASELINE.md`](BASELINE.md)。本文只描述当前源码接线；日期命名的验证文件是历史证据，不能反向定义当前代码。详细重复逻辑和业务偏离见[2026-09-13 源码审计](history/AUDIT-2026-09-13-SOURCE-ARCHITECTURE.md)。

## 编译和注入

`Makefile` 的主 target 是 RootHide `arm64e` tweak，deployment target 17.1；运行时由 [`Runtime/MFRuntimeSupport.m`](../Runtime/MFRuntimeSupport.m) 精确接受 iOS 17.1.1。`MeiFlowCamera` 是独立的 `mediaserverd` target，只复用 Foundation/IPC 状态，不启动 UIKit 小窗客户端。主过滤器见 [`MeiFlow.plist`](../MeiFlow.plist)，媒体过滤器见 [`MeiFlowCamera.plist`](../MeiFlowCamera.plist)。

## `%ctor` 实际分派

```text
Tweak.xm:%ctor
 ├─ OS 17.1.1 gate + factory-reset preparation
 ├─ QQ/微信通知扩展：安装 exact identity probe 后返回
 ├─ 普通 UIKit App：Scene/Lifecycle/Keyboard client；符合能力时启动 Barrage client
 ├─ 微信主进程：MFWeChatQuickReplyProbe
 ├─ QQ/抖音主进程：MFPlatformQuickReplyRuntime，各自 adapter
 └─ SpringBoard：Runtime/Barrage/Platform transport、Dock、Keyboard、诊断
     └─ 延迟约 2 秒启动 MFSmallWindowService(root) 与 native router
```

包中存在一个类或 `.inc` 文件，不等于它会被 `%ctor` 启动；`Makefile` 决定生产编译集合，`Tweak.xm` 决定运行时分支。

## SmallWindow 所有权

`MFSmallWindowService` 的 root 实例持有跨 bundle 的 `workersByBundle`、`MFSmallWindowSessionRegistry` 和角色计划；worker 实例绑定单一 bundle 的 `SessionContext`、`Coordinator`、`Presenter` 和 Workspace 队列。`Service/*.inc` 共享同一私有状态，不是独立对象。多个 slice 仍重复做 identity/generation/owner 校验，后续只能抽无副作用 validator，不能合并业务状态。

```text
用户意图
  → Root role plan / request outcome
  → Worker exact Scene/handle/process resolution
  → OpenTransaction / Provider / OwnerHandoff
  → HostedSession + Surface readiness
  → Presenter Shell / VisualTransition
  → Registry stable role commit
```

Lightweight、Mini、EdgeHidden 是独立角色，各自最多一个；Registry 的浮动记录总上限由实现限制为 3。底层记录按 bundle key 保存，因此同一 App 当前只能有一个 Session/浮窗记录，不能表达多 Scene 或多账号并存。WorkspaceFull retained 不占浮动槽位。计划、视觉状态、系统 owner、Surface readiness 和业务会话到达是不同事实，不能互相替代。

## 当前动画接线

轻量白条由 [`MFSystemLightweightGestureRecognizer`](../SmallWindow/Interaction/MFSystemLightweightGestureRecognizer.m) 负责触点归属和方向候选；[`MFSmallWindowShellPresenter.m`](../SmallWindow/Presentation/MFSmallWindowShellPresenter.m) 负责 source/target pose、动态行程、tracking progress、释放判定和 driver 接续；Root/worker 负责最终角色提交。当前行为和 331 修正见[动画合同](history/ANIMATION-DIAGNOSTICS-2026-09-11.md)。

FullscreenShrink 使用独立 recognizer、`MFSmallWindowInteractiveShrink` 和相同的 VisualTransition 进度域；手势输入不直接决定 Registry 角色，Service 仍需核对当前 bundle、generation 和 owner。

`MFSmallWindowVisualTransition` 是可接续的单一 pose writer。手指拖动期间写 tracking pose，释放后用有符号速度 spring settle；系统 Workspace animator 没有在当前代码中被复制或直接接管。全屏交接还会读取当前 activeSession 的 presentationReadiness 后再清理浮动 host；此读数不是系统目标 Surface 首帧已呈现的证明。

## QuickReply、Barrage 和媒体

- Runtime、Barrage、Scene 和 Keyboard 共用 `com.xcode.meiflow.ipc` 底层 CFMessagePort，以 message ID 和状态域隔离；PlatformQuickReplyTransport 才是按平台分开的端口组。
- 微信、QQ、抖音共用 Dock 显示外壳，但各自的 inventory、identity、unread、native route 和空列表语义保持隔离。
- `processGeneration` 只表示当前 App 进程代际；源码没有现役多账号切换隔离合同。
- Barrage 只在系统确认的目标 App 全屏横屏资格成立时渲染，不创建第二个 App window。
- `MeiFlowCamera` 从 SpringBoard 当前有效范围读取相机资格；不以文件存在或旧缓存代替实时状态。
- Barrage 当前在失去横屏 host、资格撤销或布局失效时 fail-drop 并清空队列；这不是旋转后自动重试。

模块职责和源码入口见 [`SmallWindow/README.md`](../SmallWindow/README.md)、[`QuickReply/README.md`](../QuickReply/README.md)、[`Barrage/README.md`](../Barrage/README.md)。

## 当前限制

源码、focused tests、Final 包和历史设备记录必须分层报告。332 尚未完成同候选设备视频复测；因此不能把当前动画写成系统动画像素级一致，也不能把 330/331 的设备结果外推到 332。私有 Scene/FrontBoard ABI、真实 Surface 首帧、跨 App 返回和多 Scene 行为仍需对应候选设备证据。
