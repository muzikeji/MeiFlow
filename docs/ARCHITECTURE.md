# MeiFlow 实际架构（按代码核对）

核对日期：2026-10-15。基线：`control` = `0.8.8-404`（391 + 392–402 的小窗 / 弹幕改动 + 文档与测试整理 + 审查 §9 阶段 A 清理）、`Makefile`、`prefs/Makefile`、`Diagnostics/Makefile`、`layout/`、`Tweak.xm` 的 `%ctor`，以及其后的审查 §9 阶段 A 清理（弹幕管线移出 `Tweak.xm`、`Makefile` 分组对齐目录、全屏缩小请求来源、删除兼容遗留）。本文只写代码里能找到的事实；问题、重复与建议统一放在 [2026-10-15 审查](AUDIT-2026-10-15-CODE-REVIEW.md)，待办在 [DEVELOPMENT](DEVELOPMENT.md)。

> 引用一律用“文件 + 函数 / 方法名”，不写行号。数量能用 [BASELINE](BASELINE.md) 中的命令复算。

## 1. 交付物与注入范围

| 交付物 | 构建定义 | 注入 / 运行位置 | 编译单元 |
| --- | --- | --- | ---: |
| `MeiFlow.dylib` | 根 `Makefile` 的 `MeiFlow_FILES` | `MeiFlow.plist`：`com.apple.springboard`、`com.apple.Preferences`、所有链接 UIKit 的进程（`com.apple.UIKit`）、QQ 通知扩展 `com.tencent.mqq.notificationService`、微信通知扩展 `com.tencent.xin.WeChatNotificationServiceExtension` | 171 |
| `MeiFlowCamera.dylib` | `MeiFlowCamera_FILES` | `MeiFlowCamera.plist`：仅 `mediaserverd` | 5 |
| `MeiFlowPrefs.bundle` | `prefs/Makefile` | 设置 App 内的 PreferenceLoader 页面 | 13（6 个本目录 `.m` + 4 个 QuickReply + 3 个 `Runtime/Diagnostics`） |
| `meiflow-diagnostics` | `Diagnostics/Makefile` | `/usr/bin/meiflow-diagnostics`，LaunchDaemon `com.xcode.meiflow.diagnostics` 以 root、`RunAtLoad` + `KeepAlive` 常驻 | 5 |

`layout/` 另外打包：5 个 libSandy profile（§4）、LaunchDaemon plist、`DEBIAN/postinst`（`meiflow-diagnostics --preflight` 与 `--install`）、`DEBIAN/prerm`（`build.sh` 同时复制为 `/usr/libexec/meiflow-service-control`）、横屏入口图 `MeiFlowPandaOrb.png`。

版本门槛：`Runtime/MFRuntimeSupport.m` 只接受 iOS 17.1.1；`control` 依赖 `firmware (>= 17.1.1), (<< 17.1.2)`；Makefile 的 deployment target 17.1 不是支持声明。

构建：`build.sh` 把工作树 rsync 到 `mktemp` 目录 → 用 `tools/render_settings_icons.m` 渲染设置图标 → `scripts/generate_build_identity.py` 生成 `MFBuildIdentity.generated.h`（包版本、source SHA、git HEAD、dirty）→ Theos 打包 → 拷回 `packages/`。运行时 `Runtime/MFCandidateIdentity.h` 报告这些身份与已加载镜像的 LC_UUID。根目录 `MFVersion.h` 只保留报告 schema（`68`）；小窗报告与 iOS17 provider 诊断里的 `packageVersion` 都取生成的包版本（410 起）。设置页脚注的 `0.8.8` 只是 plist 占位，由控制器替换为包版本。

## 2. 进程分派（`Tweak.xm` 的 `%ctor`）

```text
任意被注入进程
 ├─ 非 iOS 17.1.1 → 记录日志后返回
 ├─ MFPrepareFactoryResetForProcess(bundle)             ← 所有进程
 │
 ├─ 非 SpringBoard：
 │   ├─ QQ 通知扩展     → MFQQNotificationServiceIdentityProbe installIfPossible；返回
 │   ├─ 微信通知扩展    → MFWeChatNotificationServiceIdentityProbe installIfPossible；返回
 │   ├─ 设置 App        → %init(MFSettingsIconHooks)（PSTableCell 图标）；返回
 │   ├─ 普通 UIKit .app → MFAppSceneStatePublisher / MFAppLifecycleDiagnostics /
 │   │                    MFKeyboardClientRuntime + 三个 UIKit 键盘 hook（与开关无关）
 │   ├─ 非 com.apple.* 的 .app → MFForegroundBarrageClient
 │   └─ 会话平台：微信 → MFWeChatQuickReplyProbe；QQ / 抖音 → MFPlatformQuickReplyRuntime
 │
 └─ SpringBoard：
     ├─ MFCameraAccessState 注册 provider，发布空 scope
     ├─ MFExternalApplicationDiagnostics installHooksIfNeeded（首次，路由器未绑定）
     ├─ MFBarrageSpringBoardPipeline start（加载时间、来源、偏好缓存、洪峰合并器）
     ├─ MFBarrageEventBridge startSpringBoardServer   ← 实际启动全局 IPC 端口
     ├─ 弹幕资格 provider = MFSmallWindowService allowsFullscreenBarrageForBundleIdentifier:；
     │   过渡准备、Switcher 状态、前台状态三个通知触发资格重算
     ├─ 弹幕点按：MFBarrageSpringBoardPipeline setOpenHandler:（按事件 id 取回保留的通知）
     │   → MFNotificationSmallWindowController openBarrageBulletin:…
     ├─ MFPlatformQuickReplyTransport startSpringBoardServerState（三个平台端口）
     ├─ MFQuickSessionDockCoordinator / MFKeyboardCarrierController start
     ├─ %hook BBServer publishBulletin:destinations:（转交 MFBarrageSpringBoardPipeline）、SBNotificationBannerDestination、_UIKeyboardLayerHostView
     └─ 2 秒后：MFSmallWindowService start → 绑定 MFNativeApplicationRouter →
                再次 installHooksIfNeeded → MFSystemPresentationDiagnostics writeSnapshot
```

另有两个不经过 `%ctor` 的 constructor：`Runtime/Diagnostics/MFDiagnosticIdentityReporter.m`（编进主 dylib、相机 dylib 和设置 bundle，收到 `com.xcode.meiflow.diagnostics.identity-request` 时打印本进程构建身份）、`Runtime/MFCameraDaemon.m`（仅 `mediaserverd`，安装相机资格 hook）。

## 3. 目录与模块职责

主 dylib 按 `Makefile` 分组编译，每个 `MF_*_FILES` 分组只含同名目录的文件；`.inc` 被 `#include` 进单个 `.m`，不是独立编译单元。

| 目录（主 dylib 编译单元 / 行数） | 实际职责 |
| --- | --- |
| `Tweak.xm`（1 / 268） | 进程分派与跨模块接线（弹幕资格 provider、弹幕点按 → 通知开窗控制器）；各 `%hook` 只转交给模块，`BBServer publishBulletin` 交给 `MFBarrageSpringBoardPipeline` |
| `Runtime/`（13 / 3,327） | 全局 IPC `MFInterprocessBridgeCore` 及窄封装（Scene / Keyboard bridge）、版本门槛、恢复出厂、键盘客户端、相机资格、原生跨 App 打开路由、诊断 hook；头文件 `MFConstants.h`（跨进程标识）、`MFSandboxProfile.h`（libSandy 加载）、`MFVerboseLogging.h`（详细日志门）、`MFSceneHostSelection.h`、`MFContentLayout.h` |
| `Runtime/Diagnostics/` | 诊断路径、会话存储、归档、日志源；主 dylib 只编 `MFDiagnosticIdentityReporter` |
| `Barrage/`（11 / 1,977） | 弹幕：SpringBoard 管线 `MFBarrageSpringBoardPipeline`（section 预览私有 ABI、过滤、合成、洪峰准入与汇总发布、点按回查）、偏好缓存、合成、洪峰合并、事件桥、App 端客户端与绘制；另含与弹幕无关的 `MFAppSceneStatePublisher`（App → SpringBoard 的 Scene / 几何上报） |
| `QuickReply/`（56 / 24,107，另 8 个 `.inc` 5,164 行） | 三平台会话清单、头像、未读、原生导航；SpringBoard 端传输、Dock 与存储；通知身份 |
| `SmallWindow/Core`（16 / 3,792） | Coordinator 状态机、SessionRegistry、SessionContext、OpenTransaction、SurfaceLease、请求与来源、开窗路线与 bootstrap 纯 C 策略、`MFOpenTimeline`（开窗主线程时间线，只写日志） |
| `SmallWindow/Geometry`（18 / 2,495） | 显示基准、方向、轻量 / Mini / 横屏工作区布局、交互几何、输入合同、过渡几何（多为纯 C） |
| `SmallWindow/Scene`（24 / 21,714） | 真实 Scene 获取与交接：`MFIOS17SceneSessionProvider`、`MFExistingSceneSessionProvider`、`MFSceneSurfaceHandoffSessionProvider`（预挂载接收端）、`MFSceneOwnerHandoffController`（显示权交接）、`MFSceneTaskLifecycleBridge`（任务 / 过渡 hook）、Workspace 路由观察与交接事务、执行 / 显示 lease、方向探测 |
| `SmallWindow/Presentation`（10 / 10,511） | `MFSmallWindowShellPresenter`（壳体、姿态、白条、缩放、Dock 宿主、输入发布、失败提示）、`MFKeyboardCarrierController`、`MFSmallWindowInteractiveShrink`（Full → Mini 手指路径模型与轨迹）、`MFFullscreenShrinkTakeover`、`MFFullscreenHandoffCurtain`、`MFSceneSurfaceContainerView`、`MFSmallWindowVisualTransition`、`MFPassThroughWindow` 等 |
| `SmallWindow/Interaction`（14 / 8,502） | Launcher（小熊猫 / 底角）、更多面板、应用目录与快捷项、5 个系统手势识别器、`MFHomeGestureContinuation`、通知下拉开窗 `MFNotificationSmallWindowController`、`MFNotificationConversationLookup`（通知 → 会话查找，下拉 / 弹幕 / 后台未读共用，424 起）、`MFWeChatNotificationIdentityProbe`（通用通知对象图遍历） |
| `SmallWindow/Service`（9 个编译单元，另 21 个 `.inc` 13,556 行） | 根编排 `MFSmallWindowService`、`MFSmallWindowRouter` / `Worker` / `WorkerExecution` / `FacadeLookup`、`MFSmallWindowEnvironment`（SpringBoard 私有 API + 偏好 + 遮挡状态）、`MFSmallWindowReportStore`、`MFSystemLockState` |
| `prefs/` | 设置根页、二级页、会话黑名单、诊断 UI 与客户端 |
| `Diagnostics/` | 诊断服务进程 `main.m` 与 `MFNativeLogStream` |

产品目录内没有未编译或未被 include 的源文件（`tools/audit_current_architecture.py` 的 `nonProductionSources` 为空）。

## 4. 进程间通信

### 4.1 全局端口 `com.xcode.meiflow.ipc`（`Runtime/MFInterprocessBridgeCore.m`）

SpringBoard 创建本地 `CFMessagePort`（在主 run loop）；App、`mediaserverd` 作为客户端，首次通信前经 `MFSandboxProfile.h` 应用 `MeiFlow` profile（`AllowedProcesses` 为 `*`）。推送用 Darwin 通知唤醒，数据由客户端请求。

| message ID | 方向 | 内容 | 上层封装 |
| --- | --- | --- | --- |
| 1 FetchEvents | App → SB 拉取 | 弹幕事件（缓冲最多 40 条、3 秒有效、按 sequence 增量）；只向当前有全屏弹幕资格的 bundle 返回 | `MFBarrageEventBridge` / `MFForegroundBarrageClient` |
| 2 PublishForegroundState | App → SB | 前台 Scene 身份、方向、尺寸、内容布局（≤4 KB） | `MFSceneStateBridge` / `MFAppSceneStatePublisher` |
| 3 FetchKeyboardState | App → SB 拉取 | 键盘外置目标（bundle + scene + generation） | `MFKeyboardStateBridge` / `MFKeyboardClientRuntime` |
| 4 PublishKeyboardFrame | App → SB | 键盘 frame | 同上 |
| 5 FetchKeyboardDismissal | App → SB 拉取 | 收键盘请求：拖动小窗时（绑定当前外置目标），或全屏 → Mini 手势开始时（`scope=fullscreen-shrink`，只校验精确 bundle 与时效） | 同上 |
| 6 DiagnosticPulse | App → SB | 生命周期 / 相机 / URL 事件脉冲 | `MFAppLifecycleDiagnostics` |
| 7 CameraAccessState | mediaserverd → SB 拉取 | 允许后台使用相机的 bundle 列表 | `MFCameraAccessState` |
| 8 BarrageOpen | App → SB | 被点按的弹幕：事件 id、来源 section、自身 bundle（≤2 KB、10 秒内有效；SpringBoard 再校验该 bundle 的弹幕资格），不带内容 | `MFBarrageEventBridge requestOpenForEventIdentifier:sectionIdentifier:` |

Darwin 通知：`com.xcode.meiflow.barrage-event`、`…barrage-revoke.<bundle>`、`…keyboard-state`、`…keyboard-dismiss`、`…foreground-state-request`。

### 4.2 会话端口（`QuickReply/MFPlatformQuickReplyTransport.m`）

| 端口 | 客户端进程 | libSandy profile | 协议 |
| --- | --- | --- | --- |
| `com.xcode.meiflow.quickreply.wechat.v2.ipc` | 微信、设置 | `MeiFlowQuickReplyWeChatV2` | live-v2：假名 + 当前代 handle + 头像 + revision |
| `com.xcode.meiflow.quickreply.qq.ipc` | QQ、设置 | `MeiFlowQuickReplyQQ` | live-v2 |
| `com.xcode.meiflow.quickreply.douyin.ipc` | 抖音 | `MeiFlowQuickReplyDouyin` | live-v2（425 起）：假名 + 昵称 + 头像，只在 SpringBoard 内存 |

SpringBoard 下发命令时发 Darwin `com.xcode.meiflow.platformquickreply.command`，客户端随后拉取；服务端就绪时发 `…server-ready`。命令：会话激活、通知身份挑战解析、未读同步，均带 TTL、nonce、processGeneration 与 ACK。消息号 100 hello、102 拉取、103 激活 ACK、104 未读增量、105 live-v2 发布、106 黑名单预览、107 选中增量、108 通知查找 ACK；101（明文 records 整表发布）429 起不再受理。

### 4.3 诊断端口

`com.xcode.meiflow.diagnostics.ipc` 由 `meiflow-diagnostics` 创建，只允许设置 App（`MeiFlowDiagnostics` profile）访问。操作：`status / start / stop / reports / report / read / delete`。状态变化发 `com.xcode.meiflow.diagnostics.changed`。

### 4.4 偏好与控制通知

| 名称 | 发出方 | 接收方 |
| --- | --- | --- |
| `com.xcode.meiflow/preferences.changed` | 设置页（每个偏好单元的 `PostNotification`） | SmallWindowService、AppCatalog、Dock 偏好、`MFBarragePreferences` |
| `com.xcode.meiflow.pseudonym-preferences.changed` | 黑名单 / 固定操作 | Dock 协调器 |
| `com.xcode.meiflow.factory-reset.request` → `…factory-reset.clients` → `…factory-reset.status-changed` | 设置页 → SpringBoard → 三个会话 App / 设置页 | SpringBoard 清理存储并 `sbreload`；会话 App 清理 defaults 后 `_exit(0)` |
| `com.xcode.meiflow.landscape-horizontal-reset.request` → `…status-changed` | 设置页 → SpringBoard | `MFLandscapeHorizontalResetRequest`：无浮动小窗时删除横屏横向位置键，否则待全部关闭后执行；结果写入 `LandscapeHorizontalResetResult` |
| `com.apple.springboard.lockstate` | 系统 | SmallWindowService、Launcher |

## 5. 持久化

| 位置 | 写入方 | 内容 |
| --- | --- | --- |
| CFPreferences `com.xcode.meiflow` | 设置页、SpringBoard | 开关与弹幕参数、`SmallWindowGeometry.Global.*` / `SmallWindowGeometry.<bundle>.*`、`SmallWindowAppCatalog`、Dock 固定 / 黑名单（按假名，`QuickReplyPseudonymKeyID.<平台>` 等；429 前按句柄的 `QuickReplyPinnedOpaqueHandle[.QQ/.Douyin]`、`QuickReplyDockBlacklistedOpaqueHandles[.QQ/.Douyin]` 由 SpringBoard 启动时删除）、重置状态 |
| `/var/mobile/Library/Preferences/com.xcode.meiflow.production-report.plist`、`…production-history.plist` | `MFSmallWindowReportStore` | 小窗操作报告与历史 |
| `/var/mobile/Library/Preferences/com.xcode.meiflow.camera-state.plist` | `MFCameraAccessState publishEntries:enabled:` | 相机 scope 副本；读取走 IPC，文件只被诊断归档收集 |
| ~~`…/Application Support/MeiFlowQuickReplySpringBoard/`~~ | 无（429 删除 `MFQuickReplySpringBoardStore`） | 425 前的抖音会话明文缓存；SpringBoard 启动时 `MFQuickReplyRemoveRetiredSpringBoardData` 删除整个目录 |
| 抖音容器 `…/Application Support/MeiFlowQuickReplyIdentity/douyin-inventory-v1.plist` | `MFDouyinInventoryCache`（抖音进程） | 抖音上次的会话清单，冷启动先发布；只在抖音进程内读写（426） |
| App Group `meiflow-{qq,wechat}-notification-identity-v1.bin` | 两个通知扩展 | 通知身份信封 |
| `/var/mobile/Library/Logs/MeiFlowDiagnostics/` | 诊断服务 | 诊断会话：原始日志、索引、状态、快照 |

## 6. SmallWindow 运行结构

### 6.1 对象关系

```text
MFSmallWindowService (sharedService, routerMode = YES)     ← 根编排
 ├─ MFSmallWindowRouter           60 个公开可写属性：Worker 表、待处理队列、全局过渡、锁屏恢复见证……
 │   ├─ MFSmallWindowSessionRegistry   每 bundle 一条记录；Lightweight / Mini / EdgeHidden 各 1 槽
 │   └─ workersByBundle → MFSmallWindowWorker
 │          ├─ MFSmallWindowSessionContext   98 个属性的 bundle 局部状态
 │          ├─ MFSmallWindowWorkerExecution  身份校验、Presenter 替换（含 Dock attach/detach）、报告转发
 │          ├─ MFIOS17SceneSessionProvider
 │          └─ serviceFacade = 另一个 MFSmallWindowService 实例（routerMode = NO）
 ├─ MFSmallWindowLauncherController   小熊猫 / 底角 / 更多面板
 ├─ MFSmallWindowReportStore
 └─ interactiveShrink（进行中的 Full → Mini）
Context.coordinator → MFSmallWindowCoordinator（Closed / Opening / Lightweight / Mini / EdgeHidden / Closing）
                       ├─ id<MFSceneSessionProviding>   iOS17 / Existing / SurfaceHandoff（预挂载接收端）
                       └─ id<MFSmallWindowPresenting>   MFSmallWindowShellPresenter
```

`MFSmallWindowService` 的 21 个 `.inc`（HandoffNormalization、Router、OpenPipeline、SurfaceReadiness、FullscreenHandoff、BootstrapHandoff、ColdBootstrapHandoff、UnderlayHandoff、ExternalHandoff、RoleContracts、RoleInteraction、RolePresentation、Close、OpenFailure、LockRecovery、Lifecycle、Reporting、NotificationOutcome、NativeApplication、Diagnostics、BootstrapWorkspaceLaunch）编进同一个类，同时服务根实例与 worker 实例，用 `routerMode` 区分（59 处）。

### 6.2 打开流程

1. 入口 `openBundleIdentifier:fromSource:`；通知下拉与弹幕点按分别经 `openNotificationBundleIdentifierIfAdmissible:…`、`openBarrageBundleIdentifierIfAdmissible:…` 进入同一准入。来源枚举 6 种：底角手势、小熊猫、通知下拉、外部 App 打开、弹幕点按、全屏缩小（`FullscreenShrink`；排队后出队时据此回到 `routeFullscreenShrinkBundleIdentifier:anchorSide:`）。
2. 根实例 `admitApplicationBundleIdentifier:…`：检查 `SmallWindowEnabled`、应用已安装、全局过渡与待处理队列；忙时进入 `pendingOpenRequests` / `pendingLauncherIntent`（Launcher 意图最长 10 秒）。
3. `MFSmallWindowSessionRegistry selectionPlanForBundleIdentifier:atDate:` 给出“聚焦已有 / 新建 / 替换轻量 / 替换 Mini / 原子交换”计划；全屏缩小走 `miniSelectionPlanForBundleIdentifier:atDate:`，目标角色恒为 Mini。
4. 取得或创建该 bundle 的 Worker，调用 worker 实例的 `performOpenBundleIdentifier:fromSource:`。
5. 解析开窗 owner：多次采样前台 App（最多 5 次、间隔 40 ms），纯函数 `MFSmallWindowResolveOpenRoute` 选择 `DirectSystemScene`、`DirectExistingScene`、`DirectColdScene`、`ExactOwnerHandoff`（全屏 → 浮窗）、`CrossAspectBootstrapHandoff`、`CrossAspectColdBootstrapHandoff`。
6. `Coordinator openRequest` → provider `prepareSessionForRequest` 返回 `id<MFHostedSceneSession>` 与宿主视图；全屏 → 浮窗在源已捕获时先挂载未激活的接收视图再激活。
7. `MFSmallWindowShellPresenter` 挂载 / 揭示；`Service+SurfaceReadiness` 用 App 上报的前台样本确认准确 Scene 已按目标方向布局。
8. 提交角色（Registry + SurfaceLease），写报告，发布键盘外置状态与相机 scope，刷新弹幕资格；Dock 快照在落位之后才应用（374 起），不在打开路径内。

### 6.3 全屏 → Mini 连续卡片（357–402）

```text
MFFullscreenShrinkGestureRecognizer（物理显示坐标，竖屏 / 横屏；底部 Home 条区域斜划，未定方向前保持 Possible）
  └─ intentWillCommitHandler → Service+Lifecycle beginFullscreenShrinkTakeoverForGesture:
       ├─ MFKeyboardStateBridge requestDismissalForBundleIdentifier:…  先让 App 收起键盘（键盘宿主绑在全屏呈现上）
       ├─ MFSceneOwnerHandoffController systemPresentationViewForBundleIdentifier:scene:  取系统卡片视图
       ├─ MFSmallWindowInteractiveShrink   捕获卡片姿态；手指路径模型（起点 → Mini 姿态）；
       │                                   轨迹交给渲染服务器播放，主线程卡顿时卡片不停
       ├─ MFFullscreenShrinkTakeover       冻结系统卡片为替身，隐藏系统卡片；替身与 live 窗口共用同一轨迹记录
       ├─ MFHomeGestureContinuation        系统 Home 手势已在进行时，让它以 HomeScreen 收尾（Scene 由
       │                                   MFSceneTaskLifecycleBridge 保护）；否则管线自行请求回桌面
       └─ routeFullscreenShrinkBundleIdentifier:anchorSide: → 常规开窗（来源 FullscreenShrink，ExactOwnerHandoff）
            → live 窗口首帧 performLiveHandover → 落位
            → Service+HandoffNormalization normalizeHandoffPresenterAfterLandingWithReason:
               冻结快照后用 MFExistingSceneSessionProvider 为同一 Scene / handle / 进程重建标准整 Scene presenter
               （MFSmallWindowCoordinator replaceActiveSessionUsingProvider:），每次打开只尝试一次，失败则关闭该小窗
```

ExactOwnerHandoff 的接收目标在交接当下从当前 Scene 读取：单层 App 用唯一层；多层 App 用“基础层”的单层 presenter（活宿主正在显示的层 → 窗口 level 最低的层 → 第一层）。单层 presenter 不会被 UIKit 挂上键盘宿主层，所以落位后要做上面的归一化。

所在目录与 `Makefile` 分组一致：识别器、`MFHomeGestureContinuation` 在 Interaction，`MFSmallWindowInteractiveShrink`、Takeover、Curtain 在 Presentation，`MFOpenTimeline` 在 Core。

浮窗 → 全屏方向：`Service+FullscreenHandoff` 先放大 live 内容，`MFFullscreenHandoffCurtain` 在 SpringBoard 接管期间用 App 的静态画面盖住（App 隐藏状态栏时连状态栏一起盖，等待 SpringBoard 收起状态栏最多约 0.8 秒），确认 SpringBoard 已画出几帧后降下，最长寿命 1.5 秒。`MFOpenTimeline` 记录一次开窗从提交到接手的主线程时间线（只写日志）。

### 6.4 角色变化、关闭、锁屏

- Mini ↔ 轻量 / 贴边：`RoleInteraction` + `RolePresentation`，保留同一 `activeSession`，只改姿态与输入归属；`SessionRegistry exchangeInteractiveRecord:withMountedRecord:…` 原子提交。
- 浮窗 → 全屏：成功后记录变为 `workspaceFullRetained`，不占浮动槽位，之后可用全屏缩小手势回到 Mini。
- 普通关闭：`Close.inc`，先撤视觉与输入，再按保留策略后台化或保留；关闭总开关（`SmallWindowEnabled = NO`）会关闭全部记录。
- 锁屏：`LockRecovery.inc` 记录 Scene / handle / 进程“见证”，解锁后核对一致才恢复。
- App Switcher：`reconcileSwitcherVisualOcclusionForReason:` 在语义 authority 与精确 Switcher 窗口双证据下撤下 MeiFlow 表层。

### 6.5 输入与手势

经 `SBSystemGestureManager` 注册（`MFRegisterSystemGlobalGestureRecognizer`）：`MFSystemCornerPanGestureRecognizer`（竖屏底角呼出 Launcher）、`MFFullscreenShrinkGestureRecognizer`、`MFSystemMiniGestureRecognizer`（Mini 唯一输入 owner）、`MFSystemLightweightGestureRecognizer`、`MFSystemMorePanelDismissGestureRecognizer`。`MFPassThroughWindow` 在交互区域外返回 `nil`。下沉键盘开启时，`MFKeyboardCarrierController` 把轻量窗口所属 Scene 的键盘 layer host 移到同 Scene 的兄弟窗口，App 内 `MFKeyboardClientRuntime` 改写键盘参考尺寸与遮挡高度。

## 7. QuickReply 运行结构

```text
                 SpringBoard                                         App 进程
 ┌──────────────────────────────────────────┐     ┌────────────────────────────────────────────┐
 │ MFPlatformQuickReplyTransport（服务端）     │◀───▶│ 微信：MFWeChatQuickReplyProbe               │
 │  ├─ 每平台 ServerState、待处理命令、挑战表     │     │   ├─ MFWeChatSessionInventoryProbe（清单）   │
 │  └─ 三平台 live-v2，只在内存（抖音 425 起）  │     │   ├─ MFWeChatLiveDisplayProducer（live-v2）  │
 │ MFQuickSessionDockCoordinator（每平台一个）   │     │   ├─ MFWeChatUnreadEventProbe（未读）        │
 │  ├─ Projection：黑名单 → 1 个固定 → 原生顺序   │     │   └─ MFWeChatSourceRelativeRouter（导航）    │
 │  └─ 经 MFQuickSessionDockHosting 挂到 Shell   │     │ QQ / 抖音：MFPlatformQuickReplyRuntime        │
 │ MFNotificationSmallWindowController + Lookup │     │   ├─ HookCoordinator（列表 / 头像 / 选择 hook）│
 │  （位于 SmallWindow/Interaction）             │     │   ├─ QQ：live-v2 + 假名；GlobalDockActivation │
 └──────────────────────────────────────────┘     │   └─ 抖音：live-v2 + 假名；prefix / full 收敛  │
                                                   └────────────────────────────────────────────┘
 通知扩展（QQ / 微信）：hook didReceiveNotificationRequest → 把身份信封写入 App Group
```

- Dock 点击：`requestSelectionForHandle` → Shell `prepareForUserConversationSelection` → Transport `enqueueActivationForBundleIdentifier:…` → App 原生导航 → ACK。插件不发送消息。
- 通知下拉：`SBNotificationBannerDestination` hook → 下拉、解锁、两个开关 → 从通知对象图取出身份候选并注册一次性挑战（三平台，30 秒；App 回答“未找到”时在命令有效期内每秒重发一次，最多 8 次）→ `openNotificationBundleIdentifierIfAdmissible:conversationIdentifier:goal:outcomeHandler:` → 小窗提交后发送通知激活命令（TTL 4 秒，最多 48 次 × 0.25 秒）→ App 在自己的清单中匹配挑战（QQ / 微信借助通知扩展写入的信封，抖音用会话短 ID）。
- 新通知：`BBServer publishBulletin` hook 先驱动 `observePublishedBulletin:sectionIdentifier:`（App 本次已连接时注册挑战并排队未读解析，三平台相同），再进入弹幕管线。
- 通知 → 会话：下拉（横幅的 request presenter）、点按弹幕与后台新通知（`BBBulletin`）三处都只调 `MFNotificationConversationReferenceResolve`，拿到一次性挑战（请求终止或未受理时由 `MFNotificationConversationReferenceDiscard` 释放）。抖音的令牌取自 thread（`threadIdentifier` / `threadID`）及其 19 位窗口与通用字段（425 起；424 时抖音仍是 SpringBoard 端句柄查找）。入口只保留各自的门槛与日志（后台未读的“App 本次已连接”检查等）。

## 8. Barrage、相机、外部应用路由

### 8.1 弹幕

```text
SpringBoard  BBServer publishBulletin（Tweak.xm hook）→ MFBarrageSpringBoardPipeline handlePublishedBulletin:server:destinations:
  └─ 来源（Barrage/MFAppRegistry，4 个）→ 总开关 / 来源开关（MFBarragePreferences 缓存）
       → 跳过只进通知中心（destinations == 2）与插件加载前的通知
       → MFBulletinSectionShowsPreview：BBServer _sectionInfoForSectionID:effective: → showsMessagePreview
       → MFBarrageComposeLine（显示格式 × 预览许可）得到 displayLine，另给只含应用名的 privateLine
       → MFBarrageCoalescer admit：同发送者 2.5 秒内只放行第一条；同 App 2.5 秒内已放行 4 条后改为 App 级汇总
       → 保留通知供点按回查（64 条、120 秒）→ MFBarrageEventBridge publishEvent（全局 IPC 缓冲 + Darwin barrage-event）
     洪峰窗口结束 → MFPublishBarrageSummary（“发送者 · N 条新消息”）
App          MFForegroundBarrageClient 拉取 → 前台活跃 + SpringBoard 资格
  └─ MFBarrageController：队列 40、同时滚动 24（3 轨 × 8）、128 个 id 去重；
     UIScreen.isCaptured 且开启录屏隐藏时显示 privateLine；
     覆盖层只在滚动中的文字上（按呈现层位置）接收点按，其余触摸到达 App
点按         App：MFBarrageEventBridge requestOpenForEventIdentifier:… → IPC 8
             SpringBoard：资格校验 → MFBarrageSpringBoardPipeline 取回保留的通知 → Tweak.xm 接线 → openBarrageBulletin:…（与通知下拉同一身份挑战；
             App 级汇总只开 App）→ openBarrageBundleIdentifierIfAdmissible:…（来源 barrage），不执行系统通知动作
资格         MFSmallWindowService allowsFullscreenBarrageForBundleIdentifier:（系统全屏、横屏、非小窗、非过渡）；
             撤销时 Darwin barrage-revoke.<bundle>，客户端立即清空
```

标题和正文只在 SpringBoard 内使用，跨进程只传最终一行；为点按保留的通知对象只在 SpringBoard 内存中、最多 120 秒。App 端只用 `displayLine` / `privateLine`，绘制前按同一最大字数再截断一次。全局端口的取事件回复只有一种形状（`serverIdentifier`、`events`、`renderAllowed`、`lastSequence` 的字典）。

### 8.2 相机

SpringBoard 在小窗角色变化时发布允许的 bundle（轻量 / Mini，以及 30 秒内的 opening，最多 3 个）。`mediaserverd` 中 `MFCameraDaemon` 替换 `FigCaptureClient{Session,ApplicationState}MonitorClient hasBackgroundCameraAccess`：先读 SpringBoard 发布名单时一并设置的 notify(3) 状态 `com.xcode.meiflow.camera-scope`（名单可授权时为非零 generation，否则为 0）。为 0 时直接走原实现，不发请求；非零或读不到时，像以前一样同步 IPC 询问 SpringBoard（发 / 收超时各 0.1 秒），回复 0.5 秒内有效且 SpringBoard 存活才允许，否则走原实现。

### 8.3 外部应用打开

`MFExternalApplicationDiagnostics` hook `SBMainWorkspace` 三个打开入口、`_handleUserActionRequest…`、`SpringBoard _openURLCore…`、`SBWorkspaceApplicationSceneTransitionContext setBackground: / setAnimationDisabled: / sendActivationResultError:`、`SBMainWorkspace _executeApplicationTransitionRequest:`；最后一个交给 `MFNativeApplicationRouter`，在“小窗内 App 打开另一 App”时把目标也放进小窗或调整全屏交接。`MFWorkspaceRouteObserver` 对同样三个打开入口另装一套 hook 做路由观察。

## 9. 设置页与诊断

- 根页 `Root.plist` + `MFRootListController`，六组：弹幕通知（总开关、弹幕来源 ›、显示内容、弹幕样式 ›、录屏 / 投屏时隐藏内容、点按弹幕打开会话）、小窗（6 个开关）、头像 Dock（会话黑名单 ›）、恢复与重置（两个按钮）、诊断日志（采集开关、报告、状态、详细诊断日志开关）、版本脚注（控制器把 plist 中的 `0.8.8` 替换为 `MFCandidatePackageVersion`）。
- 二级页 `MFSettingsSubpageController` 按链接条目的 `MFPlistName` 加载 `BarrageSources.plist`、`BarrageStyle.plist`。
- 黑名单页 `MFConversationBlacklistPlatformsController`：三平台都按假名偏好列出被隐藏的会话，并经 SpringBoard 会话端口拉取实时预览（`MFQQBlacklistLivePreviewClient`；抖音 425 起，按句柄的旧列表 429 删除）。
- 详细日志：`DiagnosticsVerboseLogging`（默认关）经 `Runtime/MFVerboseLogging.h` 控制主 dylib 中 49 处 `MFVerboseLog`（逐帧轨迹、证据转储）；各进程缓存取值，`preferences.changed` 时重读。决策级 `NSLog`（主 dylib 661 处）不受影响。
- 诊断：`MFDiagnosticSettingsUI` / `MFDiagnosticClientTransport` ↔ `meiflow-diagnostics`。开始后通过 LoggingSupport 采集全部进程统一日志，停止时排空并归档；导出在设置侧分块读取并打 ZIP64 包。无时长、字节、数量配额，不自动删除。

## 10. 模块依赖（引号 import 跨模块边）

| 方向 | 边数 | 代表 |
| --- | ---: | --- |
| SmallWindow 子目录 → `Service/MFSmallWindowEnvironment.h` | 21 | Scene 10、Interaction 6、Presentation 4、Core 1 |
| SW/Service → SW/Core / Scene / Geometry / Presentation / Interaction | 21 / 14 / 11 / 7 / 3 | 根编排几乎依赖全部子目录 |
| SW/Presentation → SW/Geometry / Core / Interaction / Scene | 21 / 3 / 3 / 2 | |
| SW/Interaction → QuickReply | 5 | 通知开窗控制器 |
| SW/Service → QuickReply / Barrage | 5 / 1 | Transport、Dock；弹幕资格 |
| QuickReply → SW/Geometry | 1 | `MFQuickSessionDockView` → `MFSmallWindowAccessoryLayout.h` |
| prefs → QuickReply / Runtime | 3 / 9 | 直接编译假名偏好与预览源文件（Store 与按句柄偏好 429 删除） |
| `Tweak.xm` → Runtime / Barrage / QuickReply / SmallWindow | 11 / 4 / 8 / 4 | Barrage 只剩管线、事件桥、App 端客户端与 Scene 上报 |

SmallWindow 内部 Core、Scene、Presentation、Interaction、Service 之间存在双向引用，目录分层不对应依赖方向。评估与拆分建议见审查报告 §6、§9。
