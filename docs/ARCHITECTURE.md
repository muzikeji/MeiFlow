# MeiFlow 实际架构（按代码核对）

核对日期：2026-10-12。依据：工作树源码（与 `0.8.8-353` 包 source SHA-256 `200b029a…` 一致）、`Makefile`、`prefs/Makefile`、`Diagnostics/Makefile`、`layout/`、`Tweak.xm` 的 `%ctor`。本文只写代码里能找到的事实；问题与建议统一放在 [2026-10-12 审查](AUDIT-2026-10-12-CODE-REVIEW.md)。

> 文中引用尽量使用“文件 + 函数/方法名”，不写行号；行号在每次修改后都会漂移，是旧文档失真的主要原因之一。

## 1. 交付物与注入范围

| 交付物 | 构建定义 | 注入 / 运行位置 | 编译输入 |
| --- | --- | --- | --- |
| `MeiFlow.dylib` | 根 `Makefile` 的 `MeiFlow_FILES` | `MeiFlow.plist`：`com.apple.springboard`、`com.apple.Preferences`、**所有链接 UIKit 的进程**（`com.apple.UIKit`）、QQ 通知扩展 `com.tencent.mqq.notificationService`、微信通知扩展 `com.tencent.xin.WeChatNotificationServiceExtension` | 164 个（`Tweak.xm` + Runtime 14 + Barrage 7 + QuickReply 56 + SmallWindow 86；`tools/audit_current_architecture.py` 不计 `.xm`，显示 163） |
| `MeiFlowCamera.dylib` | `MeiFlowCamera_FILES` | `MeiFlowCamera.plist`：仅 `mediaserverd` | 5 个（`MFCameraDaemon.m`、`MFCameraAccessState.m`、`MFRuntimeSupport.m`、`MFInterprocessBridgeCore.m`、`MFDiagnosticIdentityReporter.m`） |
| `MeiFlowPrefs.bundle` | `prefs/Makefile` | 设置 App 内的 PreferenceLoader 页面 | 12 个（含 4 个直接引用的 QuickReply 源文件与 3 个 Runtime/Diagnostics 源文件） |
| `meiflow-diagnostics` | `Diagnostics/Makefile` | `/usr/bin/meiflow-diagnostics`，由 `com.xcode.meiflow.diagnostics` LaunchDaemon 以 **root**、`RunAtLoad`+`KeepAlive` 常驻 | 5 个 |

其他打包内容（`layout/`）：

- `Library/libSandy/*.plist`：6 个沙盒例外配置（见 §4.3）。
- `Library/LaunchDaemons/com.xcode.meiflow.diagnostics.plist`。
- `DEBIAN/postinst`：执行 `meiflow-diagnostics --preflight` 与 `--install`；`DEBIAN/prerm` 同时被 `build.sh` 复制为 `/usr/libexec/meiflow-service-control`，dpkg 与运行时共用一份 launchd 控制脚本。
- `Library/Application Support/MeiFlow/MeiFlowPandaOrb.png`：横屏“小熊猫”悬浮入口图。

运行版本门槛：`Runtime/MFRuntimeSupport.m` 只接受 iOS 17.1.1，`control` 依赖 `firmware (>= 17.1.1), (<< 17.1.2)`；部署目标 17.1 不代表放宽。

构建：`build.sh` 把工作树 rsync 到临时目录 → 渲染设置图标 → `scripts/generate_build_identity.py` 生成 `MFBuildIdentity.generated.h`（包版本、source SHA、git HEAD、dirty）→ Theos 打包 → 拷回 `packages/`。运行时通过 `Runtime/MFCandidateIdentity.h` 报告上述身份和已加载镜像的 LC_UUID。另有一套手写版本 `MFVersion.h`（`0.8.8` / build `808` / report schema `68`），两套版本身份并存。

## 2. `%ctor` 进程分派（`Tweak.xm`）

```text
任意被注入进程
 ├─ 非 iOS 17.1.1 → 记录日志后直接返回（fail-closed）
 ├─ MFPrepareFactoryResetForProcess(bundle)          ← 所有进程都会执行
 │
 ├─ 非 SpringBoard：
 │   ├─ QQ 通知扩展      → MFQQNotificationServiceIdentityProbe installIfPossible；返回
 │   ├─ 微信通知扩展     → MFWeChatNotificationServiceIdentityProbe installIfPossible；返回
 │   ├─ 设置 App         → 只启用 MFSettingsIconHooks（PSTableCell 图标）；返回
 │   ├─ 普通 UIKit .app  → MFAppSceneStatePublisher / MFAppLifecycleDiagnostics /
 │   │                     MFKeyboardClientRuntime + UIKit 键盘 hooks
 │   ├─ 非 com.apple.* 的 .app → MFForegroundBarrageClient（弹幕客户端）
 │   └─ 按 bundle 选择会话运行时：
 │        微信 → MFWeChatQuickReplyProbe；QQ / 抖音 → MFPlatformQuickReplyRuntime
 │
 └─ SpringBoard：
     ├─ MFCameraAccessState 注册 provider，并发布空 scope
     ├─ MFExternalApplicationDiagnostics 安装 SBMainWorkspace / SpringBoard 打开应用 hooks
     ├─ MFBarrageEventBridge startSpringBoardServer   ← 实际启动的是全局 IPC 端口 com.xcode.meiflow.ipc
     ├─ 设置弹幕全屏资格 provider = MFSmallWindowService allowsFullscreenBarrage…
     ├─ MFPlatformQuickReplyTransport startSpringBoardServerState（三个平台端口）
     ├─ MFQuickSessionDockCoordinator / MFKeyboardCarrierController start
     ├─ %hook BBServer publishBulletin / SBNotificationBannerDestination / _UIKeyboardLayerHostView
     └─ 2 秒后：MFSmallWindowService start → 设置 MFNativeApplicationRouter → 再次安装外部应用 hooks
```

另有两个 `__attribute__((constructor))`，不经过 `%ctor`：

- `MFDiagnosticIdentityReporter.m`：编进主 dylib、Camera dylib 和设置 bundle，在每个被注入进程注册 `com.xcode.meiflow.diagnostics.identity-request` 监听，收到后打印本进程的构建身份。
- `MFCameraDaemon.m`：仅在 `mediaserverd` 中安装相机资格 hook。

## 3. 目录与模块职责

数量为 `Makefile` 实际编译的文件；`.inc` 被 `#include` 进单个 `.m`，不是独立编译单元。

| 目录 | 编译文件 / 行数 | 实际职责 |
| --- | --- | --- |
| `Runtime/` | 13 / 3,219 | 全局 IPC（`MFInterprocessBridgeCore`）及其窄封装（Scene / Keyboard bridge）、系统版本门槛、恢复出厂、键盘客户端、相机资格、原生跨 App 打开路由、若干诊断 hooks；共享头 `MFConstants.h`（跨进程标识）、`MFSandboxProfile.h`（libSandy 加载） |
| `Runtime/Diagnostics/` | 主 dylib 只编 1 个 | 诊断服务与设置页共用的路径、会话存储、归档、日志源；仅 `MFDiagnosticIdentityReporter` 进入主 dylib |
| `Barrage/` | 7 / 1,133 | 通知弹幕：SpringBoard 发布 → App 内绘制；另含与弹幕无关的 `MFAppSceneStatePublisher`（App → SpringBoard 的 Scene/几何上报） |
| `QuickReply/` | 56 / 24,133（另 8 个 `.inc` 5,164 行） | 微信 / QQ / 抖音的会话清单、头像、未读、原生导航，SpringBoard 端存储与 Dock UI，通知身份解析 |
| `SmallWindow/Core` | 16 / 3,630 | Coordinator 状态机、SessionRegistry 角色槽位、OpenTransaction、各类纯 C 策略、SurfaceLease |
| `SmallWindow/Geometry` | 18 / 2,380 | 显示基准、方向、轻量 / Mini / 横屏工作区布局、输入合同等几何计算（大多纯 C） |
| `SmallWindow/Scene` | 24 / 21,335 | 真实 Scene 获取与交接：iOS17 provider、existing provider、prepared-receiver provider、OwnerHandoff、Task 生命周期 hooks、Workspace 路由观察、方向探测 |
| `SmallWindow/Presentation` | 7 / 8,316 | 小窗壳体 `MFSmallWindowShellPresenter`、键盘承载 `MFKeyboardCarrierController`、远程 Surface 容器、视觉过渡 |
| `SmallWindow/Interaction` | 13 / 8,173 | Launcher（小熊猫 / 边角手势）、更多面板、应用目录、系统级手势、通知下拉开窗、微信 / QQ 通知身份遍历 |
| `SmallWindow/Service` | 8 / 4,290（另 20 个 `.inc` 13,204 行） | 根编排 `MFSmallWindowService`、Router / Worker / WorkerExecution、`MFSmallWindowEnvironment`（SpringBoard 私有 API 与偏好读写集合）、报告存储、锁屏状态 |
| `prefs/` | 5 个自有 `.m` | 设置根页、会话黑名单页、QQ/微信黑名单实时预览客户端、诊断设置与客户端 |
| `Diagnostics/` | 2 + 3 共用 | 诊断服务进程 `main.m`（CFMessagePort 服务、launchctl 安装）和 `MFNativeLogStream`（LoggingSupport 日志流） |

2026-10-12 清理后，产品目录内没有未编译的源文件、未被 include 的 `.inc` 或无调用方的编译单元（清理记录见审查报告 §11）。跨进程标识（三平台 bundle id、偏好域、端口、libSandy profile、IPC 通知名）统一定义在 `Runtime/MFConstants.h`；libSandy 加载统一在 `Runtime/MFSandboxProfile.h`。

## 4. 进程间通信

### 4.1 全局端口 `com.xcode.meiflow.ipc`（`Runtime/MFInterprocessBridgeCore.m`）

SpringBoard 创建本地 `CFMessagePort`；App、`mediaserverd` 作为客户端。推送靠 Darwin 通知唤醒，数据靠客户端主动请求。

| message ID | 方向 | 内容 | 上层封装 |
| --- | --- | --- | --- |
| 1 FetchEvents | App → SB 拉取 | 弹幕事件缓冲（最多 40 条、3 秒有效） | `MFBarrageEventBridge` / `MFForegroundBarrageClient` |
| 2 PublishForegroundState | App → SB | 前台 Scene 身份、方向、尺寸、内容布局（≤4 KB） | `MFSceneStateBridge` / `MFAppSceneStatePublisher` |
| 3 FetchKeyboardState | App → SB 拉取 | 键盘外置目标（bundle + scene + generation） | `MFKeyboardStateBridge` / `MFKeyboardClientRuntime` |
| 4 PublishKeyboardFrame | App → SB | 键盘 frame | 同上 |
| 5 FetchKeyboardDismissal | App → SB 拉取 | 拖动小窗时的收键盘请求 | 同上 |
| 6 DiagnosticPulse | App → SB | 生命周期 / 相机 / URL 事件脉冲（白名单 19 种 reason） | `MFAppLifecycleDiagnostics` |
| 7 CameraAccessState | mediaserverd → SB 拉取 | 当前允许后台用相机的 bundle 列表 | `MFCameraAccessState` |

Darwin 通知：`com.xcode.meiflow.barrage-event`、`…barrage-revoke.<bundle>`、`…keyboard-state`、`…keyboard-dismiss`、`…foreground-state-request`。客户端在首次通信前通过 `dlopen` libSandy 并应用 `MeiFlow` profile 获得 mach-lookup 权限；该 profile 的 `AllowedProcesses` 为 `*`。

### 4.2 会话端口（`QuickReply/MFPlatformQuickReplyTransport.m`）

SpringBoard 为每个平台创建一个服务端口，App 内运行时是客户端：

| 端口 | 客户端进程 | libSandy profile | 协议 |
| --- | --- | --- | --- |
| `com.xcode.meiflow.quickreply.wechat.v2.ipc` | 微信、设置 | `MeiFlowQuickReplyWeChatV2` | live-v2：假名化条目 + revision + 黑名单预览 |
| `com.xcode.meiflow.quickreply.qq.ipc` | QQ、设置 | `MeiFlowQuickReplyQQ` | live-v2 |
| `com.xcode.meiflow.quickreply.douyin.ipc` | 抖音 | `MeiFlowQuickReplyDouyin` | 旧“records”协议：原始 identity + 昵称 + 头像字节，由 SpringBoard 落盘 |

SpringBoard 下发命令时发 Darwin `com.xcode.meiflow.platformquickreply.command`，客户端随后拉取；服务端就绪时发 `…server-ready`。命令种类包括会话激活、通知身份挑战解析、未读同步，均带 TTL、nonce、processGeneration 与 ACK。

旧 WeChat 传输及其 `MeiFlowQuickReply.plist`（端口 `com.xcode.meiflow.quickreply.ipc`）已于 2026-10-12 删除。

### 4.3 诊断端口

`com.xcode.meiflow.diagnostics.ipc` 由 `meiflow-diagnostics` 创建，只允许设置 App 通过 `MeiFlowDiagnostics` profile 访问。操作：`status / start / stop / reports / report / read / delete`。状态变化通过 `notify_post("com.xcode.meiflow.diagnostics.changed")` 通知设置页。

### 4.4 Darwin 通知（偏好与控制）

| 名称 | 发出方 | 接收方 |
| --- | --- | --- |
| `com.xcode.meiflow/preferences.changed` | 设置页 | SmallWindowService（重载 Launcher、键盘外置、关闭全部窗口）、AppCatalog、Dock 偏好 |
| `com.xcode.meiflow.pseudonym-preferences.changed` | 黑名单 / 固定操作 | Dock 协调器 |
| `com.xcode.meiflow.factory-reset.request` → `…factory-reset.clients` | 设置页 → SpringBoard → 三个会话 App | SpringBoard 清理存储；会话 App 清理 defaults 后 `_exit(0)` |
| `com.apple.springboard.lockstate` | 系统 | SmallWindowService、Launcher |

## 5. 持久化

| 位置 | 写入方 | 内容 |
| --- | --- | --- |
| CFPreferences 域 `com.xcode.meiflow` | 设置页、SpringBoard | 用户开关、弹幕参数、`SmallWindowGeometry.Global.*` / `SmallWindowGeometry.<bundle>.*` 位置与尺寸、`SmallWindowAppCatalog` 快捷栏、Dock 固定 / 黑名单（handle 版）、重置状态 |
| `/var/mobile/Library/Preferences/com.xcode.meiflow.production-report.plist`、`…production-history.plist` | `MFSmallWindowReportStore` | 小窗操作报告与历史（串行队列，50 ms 合并） |
| `/var/mobile/Library/Preferences/com.xcode.meiflow.camera-state.plist` | `MFCameraAccessState publishEntries` | 相机 scope 副本；实际读取走 IPC，文件只被诊断归档收集 |
| `…/Application Support/MeiFlowQuickReplySpringBoard/sessions-{v2,qq-v1,douyin-v1}.plist` | `MFQuickReplySpringBoardStore` | 旧协议会话记录：opaqueHandle、internalUsername、昵称、头像、activationCount、未读；实际只有抖音在用 |
| 假名偏好（`MFQuickReplyPseudonymPreferences`） | Dock / 设置页 | QQ、微信按 pseudonym keyID 绑定的固定与黑名单 |
| App Group `meiflow-{qq,wechat}-notification-identity-v1.bin` | 两个通知扩展 | 通知身份信封，供 App 解析 SpringBoard 发出的身份挑战 |
| `/var/mobile/Library/Logs/MeiFlowDiagnostics/` | 诊断服务 | 诊断会话：原始日志、索引、状态、快照 |
| `/var/mobile/MeiFlow-<ver>-launch-contrast-report.plist` | 旧版本 `MFNormalAppLaunchObserver`（已删除） | 历史启动对照报告；重置仍会清理残留文件 |

## 6. SmallWindow 运行结构

### 6.1 对象关系

```text
MFSmallWindowService (sharedService, routerMode = YES)   ← 根编排
 ├─ MFSmallWindowRouter          60 个属性的状态容器：Worker 表、待处理队列、全局过渡、锁屏恢复见证……
 │   ├─ MFSmallWindowSessionRegistry   每 bundle 一条记录；Lightweight / Mini / EdgeHidden 各 1 槽，上限 3
 │   └─ workersByBundle → MFSmallWindowWorker
 │          ├─ MFSmallWindowSessionContext   98 个属性的 bundle 局部状态（含十余个 generation 计数）
 │          ├─ MFSmallWindowWorkerExecution  身份校验、Presenter 替换、报告转发
 │          ├─ MFIOS17SceneSessionProvider
 │          └─ serviceFacade = 另一个 MFSmallWindowService 实例 (routerMode = NO)
 │                                ↑ 同一个类以“worker 模式”承担 bundle 级开窗流程
 ├─ MFSmallWindowLauncherController   小熊猫 / 边角 / 更多面板入口
 └─ MFSmallWindowReportStore
Context.coordinator → MFSmallWindowCoordinator（Closed/Opening/Lightweight/Mini/EdgeHidden/Closing）
                        ├─ id<MFSceneSessionProviding>   iOS17 / Existing / SurfaceHandoff(prepared receiver)
                        └─ id<MFSmallWindowPresenting>   MFSmallWindowShellPresenter
```

`MFSmallWindowService` 的 20 个 `.inc`（Router、OpenPipeline、SurfaceReadiness、FullscreenHandoff、BootstrapHandoff、ColdBootstrapHandoff、UnderlayHandoff、ExternalHandoff、RoleContracts、RoleInteraction、RolePresentation、Close、OpenFailure、LockRecovery、Lifecycle、Reporting、NotificationOutcome、NativeApplication、Diagnostics、BootstrapWorkspaceLaunch）都编进同一个类，同时服务根实例与 worker 实例，方法内部用 `self.routerMode` 区分（共 58 处）。

### 6.2 打开流程（简化）

1. 入口：`openBundleIdentifier:fromSource:`。来源枚举有 5 种，实际使用 4 种：边角手势、小熊猫、通知下拉、外部 App 打开；`Barrage` 来源从未被使用。
2. 根实例 `admitApplicationBundleIdentifier`：检查 `SmallWindowEnabled`、锁屏、Switcher、全局过渡；忙时进入 `pendingOpenRequests` / `pendingLauncherIntent`。
3. `SessionRegistry selectionPlanForBundleIdentifier` 得出“聚焦已有 / 新建 / 替换轻量 / 替换 Mini / 原子交换”。
4. 取得或创建该 bundle 的 Worker，调用 worker 实例的 `performOpenBundleIdentifier`。
5. `resolveOpenOwnerForBundleIdentifier`：多次采样前台 App（最多 5 次、间隔 40 ms），再由纯函数 `MFSmallWindowResolveOpenRoute` 选择路线：
   `DirectSystemScene`、`DirectExistingScene`、`DirectColdScene`、`ExactOwnerHandoff`（全屏 → 浮窗）、`CrossAspectBootstrapHandoff`、`CrossAspectColdBootstrapHandoff`。
6. `continueOpeningBundleIdentifier` → `Coordinator openRequest` → provider `prepareSessionForRequest` 返回 `id<MFHostedSceneSession>` 与宿主视图。全屏 → 浮窗在准确源已捕获时先通过 prepared handler 挂载未激活接收视图，再激活（353 路线）。
7. `ShellPresenter` 挂载 / 揭示宿主视图；`SurfaceReadiness` 用 App 通过 IPC 上报的前台样本确认准确 Scene 已按目标方向布局。
8. 记录提交为 Lightweight（或 Mini），写报告，发布键盘外置与相机 scope，刷新弹幕资格。

### 6.3 角色变化与关闭

- Mini ↔ Lightweight / EdgeHidden：`RoleInteraction` + `RolePresentation`，保留同一 `activeSession`，只改 pose 与输入归属；`SessionRegistry exchangeInteractiveRecord…` 原子提交。
- 浮窗 → 全屏：`FullscreenHandoff.inc` 先放大 live 内容，再发系统激活，轮询 Workspace 所有权；成功后记录变为 `workspaceFullRetained`，不占浮动槽位。
- 普通关闭：`Close.inc`，按保留策略后台化或保留准确实例；关闭开关（`SmallWindowEnabled = NO`）会关闭全部记录。
- 锁屏恢复：`LockRecovery.inc` 维护“见证”对象，解锁后核对同一 Scene/handle/process 再解冻。

### 6.4 输入与手势

系统级手势识别器经 `SBSystemGestureManager` 注册：`MFSystemCornerPanGestureRecognizer`（竖屏左右下角呼出 Launcher）、`MFFullscreenShrinkGestureRecognizer`（全屏 App 斜滑缩成 Mini）、`MFSystemMiniGestureRecognizer`（Mini 唯一输入 owner）、`MFSystemLightweightGestureRecognizer`、`MFSystemMorePanelDismissGestureRecognizer`。键盘：开启“下沉键盘”后，`MFKeyboardCarrierController` 把轻量窗口所属 Scene 的键盘 layer host 移到同 Scene 的兄弟窗口，App 内 `MFKeyboardClientRuntime` 改写键盘参考尺寸与遮挡高度。

## 7. QuickReply 运行结构

```text
                 SpringBoard                                         App 进程
 ┌──────────────────────────────────────────┐     ┌────────────────────────────────────────────┐
 │ MFPlatformQuickReplyTransport（服务端）     │◀───▶│ 微信：MFWeChatQuickReplyProbe               │
 │  ├─ 每平台 ServerState、待处理命令、挑战表     │     │   ├─ MFWeChatSessionInventoryProbe（清单）   │
 │  └─ 抖音：MFQuickReplySpringBoardStore 落盘  │     │   ├─ MFWeChatLiveDisplayProducer（live-v2）  │
 │ MFQuickSessionDockCoordinator（每平台一个）   │     │   ├─ MFWeChatUnreadEventProbe（未读）        │
 │  ├─ Projection：黑名单 → 1 个固定 → 原生顺序   │     │   └─ MFWeChatSourceRelativeRouter（导航）    │
 │  └─ 通过 MFQuickSessionDockHosting 挂到 Shell │     │ QQ / 抖音：MFPlatformQuickReplyRuntime        │
 │ MFNotificationSmallWindowController          │     │   ├─ HookCoordinator（列表 / 头像 / 选择 hooks）│
 │  （位于 SmallWindow/Interaction）             │     │   ├─ QQ：live-v2 + 假名；GlobalDockActivation │
 └──────────────────────────────────────────┘     │   └─ 抖音：records + prefix/final-full 收敛     │
                                                   └────────────────────────────────────────────┘
 通知扩展（QQ / 微信）：hook didReceiveNotificationRequest → 把身份信封写入 App Group
```

- Dock 点击：`requestSelectionForHandle` → Shell `prepareForUserConversationSelection` → Transport `enqueueActivation` → App 原生导航 → ACK。插件不发送消息，输入和发送由原 App 完成。
- 通知下拉：`SBNotificationBannerDestination` hook → 判断下拉手势、解锁、开关 → 微信 / QQ 从通知对象遍历出候选 token 注册“身份挑战”，抖音按 thread id 查 opaque handle → `openNotificationBundleIdentifierIfAdmissible:conversationIdentifier:goal:outcomeHandler:` → 小窗提交后发送通知激活命令 → App 用通知扩展写入的信封解析出具体会话。
- 新通知：`BBServer publishBulletin` hook 同时驱动通知未读标记（`observePublishedBulletin`）和弹幕。

## 8. Barrage、相机、外部应用路由

- **弹幕**：`Tweak.xm` 的 `MFLogBulletin` 过滤 4 个来源（微信、QQ、抖音、抖音极速版），跳过只进通知中心和加载前的通知，每条通知同步读取 7 个弹幕偏好，打包进事件，经 IPC 缓冲。前台 App 的 `MFForegroundBarrageClient` 拉取，`MFBarrageController` 在该 App 现有窗口上加不可交互的覆盖层绘制（最多 3 条轨道）。SpringBoard 用 `allowsFullscreenBarrageForBundleIdentifier` 判定系统全屏横屏资格，资格撤销时发 `barrage-revoke.<bundle>`。
- **相机**：SpringBoard 在小窗角色变化时发布允许 bundle（轻量 / Mini，以及 30 秒内的 opening）。`mediaserverd` 中的 hook 改写 `FigCaptureClient{Session,ApplicationState}MonitorClient hasBackgroundCameraAccess`：每次调用都同步 IPC 询问 SpringBoard（超时各 0.1 s），允许则返回 YES，否则走原实现。
- **外部应用打开**：`MFExternalApplicationDiagnostics` hook `SBMainWorkspace` 三个打开应用入口、`_openURLCore…`、`_executeApplicationTransitionRequest:`、`_handleUserActionRequest…` 等；其中 `_executeApplicationTransitionRequest:` 交给 `MFNativeApplicationRouter`，在“小窗内 App 打开另一 App”时把目标也放进小窗或调整全屏交接。`MFWorkspaceRouteObserver`（SmallWindow/Scene）对同样三个打开入口另装一套 hook 用于路由观察。

## 9. 设置页与诊断

- 根页 `Root.plist` + `MFRootListController`：弹幕 4 项、小窗 3 个开关、横屏位置恢复、下沉键盘、通知下拉开窗、会话黑名单、重置、诊断开关与报告。
- 黑名单页 `MFConversationBlacklistPlatformsController`：QQ / 微信经 SpringBoard 会话端口获取实时预览；抖音直接读取 SpringBoard 的 `sessions-douyin-v1.plist`。
- 诊断：设置页 `MFDiagnosticSettingsUI` / `MFDiagnosticClientTransport` ↔ `meiflow-diagnostics`。开始后通过 LoggingSupport 采集全部进程统一日志，停止时排空并归档；导出在设置侧按分块读取并打 ZIP64 包。无时长、字节、数量配额，不自动删除。

## 10. 模块依赖（引号 import 统计）

| 方向 | 次数 | 代表 |
| --- | ---: | --- |
| SmallWindow → QuickReply | 12 | Service 直接调用 `MFPlatformQuickReplyTransport`、`MFQuickSessionDockCoordinator`；通知开窗控制器内含三平台身份逻辑 |
| SmallWindow → Runtime | 16 | Scene / Keyboard bridge、Camera、NativeRouter |
| QuickReply → SmallWindow | 1 | `MFQuickSessionDockView` → `MFSmallWindowAccessoryLayout.h` |
| SmallWindow → Barrage | 1 | Service 刷新弹幕资格 |
| prefs → QuickReply | 7 | 直接编译 Store / Preferences / LivePreview 源文件 |
| SmallWindow 子目录 → `Service/MFSmallWindowEnvironment.h` | 约 20 | Scene 10、Interaction 7、Presentation 2、Core 1 |

SmallWindow 内部 Core、Scene、Presentation、Service 之间存在双向引用（Core → Presentation / Service，Scene → Presentation / Service，Presentation → Service / Interaction），目录分层并不对应依赖方向。详细评估见审查报告 §5。
