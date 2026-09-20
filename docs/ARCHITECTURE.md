# MeiFlow 当前运行架构

核对日期：2026-09-20。当前工作树候选为 `com.xcode.meiflow` / `0.8.8-341`。基线身份和验证结果见 [`BASELINE.md`](BASELINE.md)；当前工作树的重复逻辑、旧资源/测试错接和业务偏差见 [`AUDIT-2026-09-20-CURRENT-CODE.md`](AUDIT-2026-09-20-CURRENT-CODE.md)。本文只描述当前源码接线；日期命名的验证文件是对应候选的证据快照，不能反向定义未来代码。339 稳定性修复见[离线稳定性审计](AUDIT-2026-09-19-OFFLINE-STABILIZATION.md)，340 横屏冷启动/Mini 修复见[横屏几何审计](AUDIT-2026-09-19-LANDSCAPE-COLD-MINI.md)。

## 编译和注入

`Makefile` 的主 target 是 RootHide `arm64e` tweak，deployment target 17.1；运行时由 [`Runtime/MFRuntimeSupport.m`](../Runtime/MFRuntimeSupport.m) 精确接受 iOS 17.1.1。`MeiFlowCamera` 是独立的 `mediaserverd` target，只复用 Foundation/IPC 状态，不启动 UIKit 小窗客户端。主过滤器见 [`MeiFlow.plist`](../MeiFlow.plist)，媒体过滤器见 [`MeiFlowCamera.plist`](../MeiFlowCamera.plist)。

## `%ctor` 实际分派

```text
Tweak.xm:%ctor
 ├─ OS 17.1.1 gate + factory-reset preparation
 ├─ QQ/微信通知扩展：安装 exact identity probe 后返回
 ├─ com.apple.Preferences：只安装设置图标 hook 后返回
 ├─ 其他非 SpringBoard UIKit .app：先由 `%ctor` 启动 Scene/Lifecycle/Keyboard client，再按能力启动 Barrage client
 ├─ 微信主进程：MFWeChatQuickReplyProbe
 ├─ QQ/抖音主进程：MFPlatformQuickReplyRuntime，各自 adapter
 └─ SpringBoard：Runtime/Barrage/Platform transport、Dock、Keyboard、诊断
     └─ 延迟约 2 秒启动 MFSmallWindowService(root) 与 native router
```

包中存在一个类或 `.inc` 文件，不等于它会被 `%ctor` 启动；`Makefile` 决定生产编译集合，`Tweak.xm` 决定运行时分支。Preferences 是设置图标专用分支，不进入通用 Scene/Lifecycle/Keyboard admission，也不启动 Barrage。

## SmallWindow 所有权

SmallWindow 现在有三个明确边界：

- `MFSmallWindowRouter` 是唯一 root owner：typed `workersByBundle`、SessionRegistry、open/close/launcher/transition/lock queues、retained tasks 和 generation 都在这里；它不执行 UIKit/private ABI mutation。
- `MFSmallWindowWorker` 绑定一个不可重绑定的 bundle，持有 `MFSmallWindowSessionContext`、Coordinator、Presenter、Scene provider、callback generation，以及 `MFSmallWindowWorkerExecution`。Execution contract 负责 bundle-local identity gate、Presenter binding 和 report command。
- `MFSmallWindowService` 是 façade/cross-boundary coordinator。旧 `.inc` 下标接口通过 `MFSmallWindowFacadeLookup` 投影到 Router typed registry，不再有第二份 `legacyWorkersByBundle` map；`routerMode` 只是无状态兼容 selector，不是存储字段。

`Service/*.inc` 仍然是 façade 的跨边界协调实现，不应被误读为第二个 Context owner；Context/Coordinator/Presenter 的可变状态只由 Worker/Execution 和现有 UIKit owner 持有。`MFSmallWindowIdentityValidator` 统一提供无副作用的 bundle/Scene/handle/process/generation/owner/phase 结果；RoleContracts、ExternalHandoff 和 NativeApplication close 仍保留各自阶段的额外业务条件。Lock recovery witness 也通过 typed Worker 引用，不再以裸 `id` 作为 root identity。

Router 的 `retainedBackgroundTasks` 只有一份。root Service 与 Worker façade 都投影到同一个 Router map，因此保存 exact background session 后不得再执行“worker 侧第二份 map cleanup”；普通关闭和 identity mismatch 则必须显式清理 canonical entry。

Scene provider 的 `MFSceneSessionRuntimeProbe` 与 OwnerHandoff controller 的 `MFSceneOwnerHandoffRuntimeProbe` 已成为独立编译单元，分别拥有只读 ABI/value observation；`MFSmallWindowSurfaceProbe` 独立拥有 Shell 的 bounded layer/presentation/surface readback，并沿内部 view/layer 路径传播 ancestor visibility；Scene/session 资源、hook predecessor、owner transaction、staging root reveal、UIKit mutation 和异步生命周期仍由原 owner 持有。这样拆的是可验证的 observation ownership，不是把同一组 UIKit 可变状态复制到多个 Presenter。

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

Direct Cold 的启动占位不是 MeiFlow 自绘卡片。`MFIOS17SceneSessionProvider` 使用目标 Scene handle 建立临时 `SBSceneView`，请求其 SpringBoard placeholder provider 返回 UIView；临时 SceneView 在进程发射前失效，返回的 View 禁止交互并由 Shell 暂时承载。系统 provider 内部使用 LaunchScreen 表示还是其他恢复表示不由本项目决定，文档不能写死。若 interface orientation 与物理 display 尚未形成稳定 basis，但 Direct Cold、物理 display 横屏、UIKit display→root mapping 可解析且 landscape geometry 有效，Presenter 只为视觉壳体采用 provisional landscape workspace；portrait-local root canvas 本身不是否决理由，Surface/input/owner 的稳定合同仍不放宽。

## 当前动画接线

轻量白条由 [`MFSystemLightweightGestureRecognizer`](../SmallWindow/Interaction/MFSystemLightweightGestureRecognizer.m) 负责触点归属和方向候选；[`MFSmallWindowShellPresenter.m`](../SmallWindow/Presentation/MFSmallWindowShellPresenter.m) 负责 source/target pose、动态行程、tracking progress、释放判定和 driver 接续；Root/worker 负责最终角色提交。Lightweight 的稳定输入合同要求 lightweight/bottom-double-tap owner 且 Mini target 为空，不要求 Mini owner；MiniShield 才要求 Mini owner。历史动画诊断见[动画合同](history/ANIMATION-DIAGNOSTICS-2026-09-11.md)，不覆盖当前候选的设备验收边界。

FullscreenShrink 使用独立 recognizer、`MFSmallWindowInteractiveShrink` 和相同的 VisualTransition 进度域；手势输入不直接决定 Registry 角色，Service 仍需核对当前 bundle、generation 和 owner。

`MFSmallWindowVisualTransition` 是可接续的单一 pose writer。手指拖动期间写 tracking pose，释放后用有符号速度 spring settle；系统 Workspace animator 没有在当前代码中被复制或直接接管。全屏交接还会读取当前 activeSession 的 presentationReadiness 后再清理浮动 host；此读数不是系统目标 Surface 首帧已呈现的证明。

进入 Mini 与已经处于 Mini 后的自由拖动是两种几何语义。横屏 Lightweight→Mini、初始 Mini 和白条预览使用同一个 top-entry target，物理 Y 为安全区顶部加 Mini 半高和 12 pt；pending/persisted/current side 仍决定左或右。通用 `compactCenterForLeft:preferredPhysicalY:` 继续保留已有 Mini 的 Y。Router 在四个既有 Mini 回滚点显式设置一次性 `RestoreExistingMini` disposition，Presenter 同步消费并清除，因此取消、拖动、Edge 恢复和失败回滚不会被错误吸回顶部，之后的普通 fresh entry 仍回到上角。

## QuickReply、Barrage 和媒体

- Runtime、Barrage、Scene 和 Keyboard 共用 `com.xcode.meiflow.ipc` 底层 CFMessagePort，以 message ID 和状态域隔离；PlatformQuickReplyTransport 才是按平台分开的端口组。
- 微信、QQ、抖音共用 Dock 显示外壳，但各自的 inventory、identity、unread、native route 和空列表语义保持隔离。
- `processGeneration` 只表示当前 App 进程代际；源码没有现役多账号切换隔离合同。
- QuickReply visible-surface、Scene publisher、Barrage 共用 `Runtime/MFSceneHostSelection.h` 的结构化 `MFSceneHostSelectionResult`；结果同时携带 Scene/window identity、key/fallback 计数、ambiguity 和失败原因。多个 active key window 或（没有唯一 key 时）多个 normal fallback 统一 fail-closed，不按枚举顺序猜测。QQ remote-notification passive probe 与 GlobalDock activation 仍有自己的被动/导航 surface chooser，不能把它们描述成已经完全共用该规则。
- Barrage 只在系统确认的目标 App 全屏横屏资格成立时渲染，不创建第二个 App window。
- `MeiFlowCamera` 从 SpringBoard 当前有效范围读取相机资格；不以文件存在或旧缓存代替实时状态。
- Barrage 在资格撤销、竖屏、窗口替换或 geometry invalidation 时 fail-drop 并清空队列；暂时没有 host 时只清视觉、保留事件最多 3 秒并重试，超时后丢弃。这不是无限期的旋转后重试。
- 微信 identity 读取集中在 `MFWeChatIdentityReader.h`；inventory 把 native membership 与 display readiness 分开，contact/avatar 暂未 ready 时内部保留 metadata-only membership 并继续有界 generation-bound 启动轮次。`avatarUnavailableCount > 0` 会使 display projection 判定为未就绪并驱动 inventory retry，但 Producer 仍可提交 metadata-only items，activation 能力仍由 native route readiness 决定；约 3 秒 retention/invalidate 只针对 invalid native candidates。通知 lookup 的 in-flight/confirmed-empty 返回 `not-found` 等待更高 revision，never-ready/confirmed-unavailable 仍返回 `not-ready`。
- 抖音 `MFDouyinInventoryRefreshPolicy` 以 requested/active/committed revision 管理 bootstrap 后的稳态全量刷新。native update 不再因首次 full success 被忽略；steady refresh 不发布 prefix 半成品，只有 final-full 或具备历史 full-commit 证据的 authoritative-empty 才收敛 Store。
- QuickReply 的 `MFQuickReplyRuntimeValueProbe` 独立编译 identity/string/URL 归一化、头像视觉细节/编码、占位图等无状态策略；`MFPlatformQuickReplyHookCoordinator` 独占 hook/original IMP/admission，`MFPlatformQuickReplyRuntime` 只保留私有 ABI reader 和 QQ/抖音 session/pipeline mutable state。
- Shell 的 `MFSmallWindowSurfaceProbe` 独立编译 token、layer snapshot、presentationView ABI 读取、可见几何和 client-surface evidence；Presenter 仍是唯一的 window/gesture/transition mutation owner。
- SpringBoard diagnostics 使用 `installHooksIfNeeded` 表达两阶段、可重试的 hook 安装；`setNativeRouter` 只负责绑定 router，不再用一个含义宽泛的 `start` 名称代表两个阶段。

模块职责和源码入口见 [`SmallWindow/README.md`](../SmallWindow/README.md)、[`QuickReply/README.md`](../QuickReply/README.md)、[`Barrage/README.md`](../Barrage/README.md)。

## 当前限制

源码、focused tests、Final 包和历史设备记录必须分层报告。当前机器的 Xcode license check、clang、完整 `tests/run.sh` 和 `./build.sh FINALPACKAGE=1` 均退出 0；单独的 `xcodebuild -checkFirstLaunchStatus` 返回 69 不是当前构建 blocker。340 包身份见 [`BASELINE.md`](BASELINE.md)；此前设备回执仍属于旧候选，不能外推为 340 loaded。横屏冷启动首帧、横屏 Mini 上角、host ambiguity、完整 Scene/Surface、方向输入、跨 App 返回和多 Scene 操作矩阵仍需继续执行。
