# MeiFlow 实际架构（按代码核对）

核对日期：2026-11-30。基线：`control` = `1.0.4-017`（含 2026-11-25 审查的修复与 2026-11-30 的三项修复；目录行数是 1.0.4-015 发布时的统计，总数见 BASELINE）、`Makefile`、`prefs/Makefile`、`Diagnostics/Makefile`、`layout/`、`Tweak.xm` 的 `%ctor`。本文只写代码里能找到的事实；问题、重复与建议统一放在 [2026-11-25 审查](AUDIT-2026-11-25-ARCHITECTURE-REVIEW.md)（文中 D1–D22 等旧编号出自 2026-10-21 审查 及其后记），待办在 [DEVELOPMENT](DEVELOPMENT.md)。

> 引用一律用“文件 + 函数 / 方法名”，不写行号。数量能用 [BASELINE](BASELINE.md) 中的命令复算。

## 1. 交付物与注入范围

| 交付物 | 构建定义 | 注入 / 运行位置 | 编译单元 |
| --- | --- | --- | ---: |
| `MeiFlow.dylib` | 根 `Makefile` 的 `MeiFlow_FILES` | `MeiFlow.plist`：`com.apple.springboard`、`com.apple.Preferences`、所有链接 UIKit 的进程（`com.apple.UIKit`）、QQ 通知扩展 `com.tencent.mqq.notificationService`、微信通知扩展 `com.tencent.xin.WeChatNotificationServiceExtension` | 198 |
| `MeiFlowCamera.dylib` | `MeiFlowCamera_FILES` | `MeiFlowCamera.plist`：仅 `mediaserverd` | 6 |
| `MeiFlowPrefs.bundle` | `prefs/Makefile` | 设置 App 内的 PreferenceLoader 页面 | 18（11 个本目录 `.m` + 3 个 QuickReply + `Runtime/MFLauncherOrbImageStore` + 3 个 `Runtime/Diagnostics`） |
| `meiflow-diagnostics` | `Diagnostics/Makefile` | `/usr/bin/meiflow-diagnostics`，LaunchDaemon `com.xcode.meiflow.diagnostics` 以 root 按需启动（`MachServices` 持有 IPC 端口，第一条消息拉起进程，未采集且 60 秒无请求即退出；2026-10-22 审查 B5，未上机） | 5 |

`layout/` 另外打包：5 个 libSandy profile（§4）、LaunchDaemon plist、`DEBIAN/postinst`（`meiflow-diagnostics --preflight` 与 `--install`）、`DEBIAN/prerm`（`build.sh` 同时复制为 `/usr/libexec/meiflow-service-control`）、横屏入口图 `MeiFlowPandaOrb.png`。

版本门槛：`Runtime/MFRuntimeSupport.m` 接受 iOS 16.0–17.x（1.0.2 起；此前只接受 17.1.1）；`control` 依赖 `firmware (>= 16.0), (<< 18.0)`；三个 Makefile 的 deployment target 16.0 是支持的最低系统，`-Wunguarded-availability-new` 作为错误把更高版本的公开 API 调用逼进 `@available`。私有合同在每个支持的构建号上由 `tools/abi-probe` 核对（清单见 `compat/`），差异处按方法合同分代、运行时选择。

构建：`build.sh` 把工作树 rsync 到 `mktemp` 目录 → 用 `tools/render_settings_icons.m` 渲染设置图标 → `scripts/generate_build_identity.py` 生成 `MFBuildIdentity.generated.h`（包版本、source SHA、git HEAD、dirty）→ Theos 打包 → 拷回 `packages/`。运行时 `Runtime/MFCandidateIdentity.h` 报告这些身份与已加载镜像的 LC_UUID。根目录 `MFVersion.h` 只保留报告 schema（`68`）；小窗报告与 iOS17 provider 诊断里的 `packageVersion` 都取生成的包版本（410 起）。设置页脚注在 plist 里写的是产品版本（现为 `1.0.3`），控制器按“开发者：”前缀把整段换成包版本。

## 2. 进程分派（`Tweak.xm` 的 `%ctor`）

```text
任意被注入进程
 ├─ 非 iOS 16.0–17.x → 记录日志后返回
 ├─ MFPrepareFactoryResetForProcess(bundle)             ← 所有进程
 │
 ├─ 非 SpringBoard：
 │   ├─ QQ 通知扩展     → MFQQNotificationServiceIdentity installIfPossible；返回
 │   ├─ 微信通知扩展    → MFWeChatNotificationServiceIdentity installIfPossible；返回
 │   ├─ 设置 App        → %init(MFSettingsIconHooks)（PSTableCell 图标）；随后与普通 App 一样启动 Scene / Keyboard client（2026-11-30，此前在这里返回）
 │   ├─ 普通 UIKit .app → 读 SpringBoard 发布的 App 开关快照（MFAppClientFlagsRead，431）
 │   │                    MFAppSceneStatePublisher（Scene / 几何上报）
 │   │                    详细诊断日志打开时：MFAppLifecycleDiagnostics（相机 start/stop 与
 │   │                      openURL hook、12 种通知 → 窗口快照日志 + IPC 6 脉冲）
 │   │                    MFKeyboardClientRuntime（总是：也负责全屏缩 Mini 前收起键盘）
 │   │                    三个 UIKit 键盘 hook：悬浮键盘开启时；否则等快照通知开启时补装（432）
 │   │                    非 com.apple.* 的 .app 且通知弹幕开启时：MFForegroundBarrageClient（432）
 │   └─ 会话平台：微信 → MFWeChatQuickReplyEntry；QQ / 抖音 → MFPlatformQuickReplyRuntime
 │
 └─ SpringBoard：
     ├─ MFAppClientFlagsStartPublishing（App 开关快照，之后每次 preferences.changed 重发）
     ├─ MFCameraAccessState 注册 provider，发布空 scope
     ├─ MFExternalApplicationRouter installHooksIfNeeded（首次，路由器未绑定）
     ├─ MFBarrageSpringBoardPipeline start（加载时间、来源、偏好缓存、洪峰合并器、偏好重读观察）
     ├─ MFRuntimeServer start   ← 启动全局 IPC 端口（2026-10-26 计划 M1：Runtime 自己的入口，弹幕桥不再代启）
     ├─ 弹幕资格 provider = MFSmallWindowService allowsFullscreenBarrageForBundleIdentifier:；
     │   过渡准备、Switcher 状态、前台状态三个通知触发资格重算
     ├─ 弹幕点按：MFBarrageSpringBoardPipeline setOpenHandler:（按事件 id 取回保留的通知）
     │   → MFNotificationSmallWindowController openBarrageBulletin:…
     ├─ MFQuickReplyRemoveRetiredSpringBoardData（后台队列；删除 429 前的明文 Store 目录与按句柄偏好键）
     ├─ MFPlatformQuickReplyTransport startSpringBoardServerState（三个平台端口）
     ├─ （Dock 协调器不在此启动：三平台都在首次挂到小窗时 start；没有宿主时收到的快照原样暂存、不解码，挂载时再消费——2026-11-25 审查 B39，1.0.4-015）
     ├─ MFKeyboardCarrierController start
     ├─ %hook BBServer publishBulletin:destinations:（先交 MFNotificationSmallWindowController
     │   observePublishedBulletin（后台未读），再交 MFBarrageSpringBoardPipeline）
     ├─ %hook SBNotificationBannerDestination（下拉 → 通知开窗；受理后 completionBlock(NO)，
     │   再由 MFNotificationBannerDismissal 收起这条横幅）、_UIKeyboardLayerHostView（悬浮键盘）
     └─ 2 秒后：MFSmallWindowService start → 绑定 MFNativeApplicationRouter →
                再次 installHooksIfNeeded → 详细诊断日志打开时 MFSystemPresentationDiagnostics
                writeSnapshot（私有类清单 presentation-abi.plist），关闭时删除旧快照
```

另有两个不经过 `%ctor` 的 constructor：`Runtime/Diagnostics/MFDiagnosticIdentityReporter.m`（编进主 dylib、相机 dylib 和设置 bundle，收到 `com.xcode.meiflow.diagnostics.identity-request` 时打印本进程构建身份）、`Runtime/MFCameraDaemon.m`（仅 `mediaserverd`，安装相机资格 hook）。

## 3. 目录与模块职责

主 dylib 按 `Makefile` 分组编译，每个 `MF_*_FILES` 分组只含同名目录的文件（2026-11-25 把四处跨目录的行搬回同名分组，`SmallWindow/System` 有了自己的 `MF_SMALL_WINDOW_SYSTEM_FILES`；守卫 `tests/MFMakefileGroupDirectorySourceTests.sh`）；下表按实际目录统计）；`.inc` 被 `#include` 进单个 `.m`，不是独立编译单元。

| 目录（主 dylib 编译单元 / 行数） | 实际职责 |
| --- | --- |
| `Tweak.xm`（1 / 379） | 进程分派与跨模块接线（弹幕资格 provider、弹幕点按 → 通知开窗控制器）；各 `%hook` 只转交给模块，`BBServer publishBulletin` 交给 `MFBarrageSpringBoardPipeline` |
| `Runtime/`（24 / 5,147，含 `MFFactoryReset` 与 `Runtime/Diagnostics` 的 1 个） | 全局 IPC `MFInterprocessBridgeCore`（2026-10-26 审查 D4：8 条消息各一个 handler、按族相邻、注册表分派；可变静态状态收成 5 个按族状态对象，第三步每族一把锁）及窄封装（Scene / Keyboard bridge）、端口的 SpringBoard 端启动入口 `MFRuntimeServer`（2026-10-26，计划 M1）、`SBMainWorkspace` 三个打开入口的唯一 hook 枢纽 `MFWorkspaceOpenHub`（2026-10-26 审查 R5：外部应用路由器与 SmallWindow 的路线观察者是它的两个订阅者）、SpringBoard 侧的偏好读写与 `preferences.changed` 观察 `MFPreferences`（2026-10-26 审查 D18；例外：`MFVerboseLogging.h` 自己读偏好——2026-11-25 起主 dylib 以 `MF_VERBOSE_LOGGING_SHARED_UNIT` 编译，缓存值与观察者只在 `Runtime/MFVerboseLogging.m` 里有一份，相机 dylib、设置页与测试夹具仍是 header-only；`MFFactoryReset`、`MFLandscapeHorizontalReset.h`、QuickReply 的假名偏好与遗留数据清理也直接调 CFPreferences，见 2026-11-25 审查 D23）、锁屏状态的唯一观察 `MFSystemLockState`（2026-10-26 审查 R28 从 SmallWindow/Service 搬来，发 `MFSystemLockStateDidChangeNotification`）、版本门槛、恢复出厂、App 开关快照 `MFAppClientFlags`、键盘客户端、相机资格、原生跨 App 打开路由（入口类名为 `MFExternalApplicationRouter`）、App 内生命周期诊断、横屏悬浮球图片存储 `MFLauncherOrbImageStore`、App → SpringBoard 的 Scene / 几何 / 内容布局上报 `MFAppSceneStatePublisher`（2026-10-22 审查 D16 从 Barrage 搬来，只依赖 Runtime）、“更多”面板“功能”直达的目录与请求名 `MFSmallWindowFunctionCatalog`（SpringBoard 与 QQ 进程共用，2026-10-22 审查 D13 从 SmallWindow/Interaction 搬来，类名未改）；头文件 `MFConstants.h`（跨进程标识）、`MFSandboxProfile.h`（libSandy 加载）、`MFVerboseLogging.h`（详细日志门）、`MFSceneHostSelection.h`、`MFContentLayout.h`、`MFLiveObjects.h`（按窗对象存活计数的声明与 `MF_LIVE_OBJECTS_TRACK` 宏，439；函数体在 `MFLiveObjects.m`，只在详细日志打开时记录，审查 D21 已做；仍被 SmallWindow 20 个文件 import）、`MFPrivateABI.h`（类型校验的取值 / 赋值函数、方法与 ivar 清单、IMP 剥离与所在镜像、`MFPrivateABIInstallHook` 的唯一实现，2026-10-22 审查 D17 / R22 / R3 第一步，2026-10-26 D17 第二步与 R14 / R16；hook 安装记录与 45 行静态合同表在 `MFPrivateABI.m`（2026-10-26 审查 D17 / R2：按 owner + selector 查表，记录方法的签名形状与裁决，只记录不拒绝），37 处安装 / 14 个单元；被 34 个文件 import，各文件的取值函数只剩写明返回类型编码的一行包装） |
| `Runtime/Diagnostics/` | 诊断路径、会话存储、归档、日志源；主 dylib 只编 `MFDiagnosticIdentityReporter` |
| `Barrage/`（10 / 1,776） | 弹幕：SpringBoard 管线 `MFBarrageSpringBoardPipeline`（section 预览私有 ABI、过滤、合成、洪峰准入与汇总发布、点按回查）、偏好缓存、合成、洪峰合并、事件桥、App 端客户端与绘制（与弹幕无关的 `MFAppSceneStatePublisher` 2026-10-22 搬到 Runtime，审查 D16） |
| `QuickReply/`（61 / 20,180，另 11 个 `.inc` 5,784 行；2026-10-26 审查 D15 起按进程分目录：`Shared` 16 / 6,116、`SpringBoard` 7 / 1,959、`WeChat` 15 / 5,450、`App` 21 / 5,383（QQ / 抖音运行时与它持有的两个平台适配器 `MFQQQuickReplyAdapter` / `MFDouyinQuickReplyAdapter`，2026-10-26 审查 D6 两步：平台切片编进适配器，平台状态是适配器自己的（各自 `+Private.h`），`observeControllerDidAppear:` 按平台各一份，运行时的类扩展在 `MFPlatformQuickReplyRuntime+Private.h`）、`Extension` 2 / 1,272，进程目录只 import 自己与 `Shared`） | 三平台会话清单、头像、未读、原生导航；SpringBoard 端传输与 Dock（只在内存，429 起不持久化任何会话）；通知身份信封与挑战；另含与会话无关的 `MFAppShortcutPerformer`（QQ 进程里执行“更多”面板的“收付款”快捷操作） |
| `Notification/`（4 / 1,323） | 通知到小窗的入口（2026-10-26 审查 D3 从 `SmallWindow/Interaction` 搬出）：下拉 / 弹幕点按的准入 `MFNotificationSmallWindowController`、通知 → 会话查找 `MFNotificationConversationLookup`、横幅收起 `MFNotificationBannerDismissal`、身份候选 `MFNotificationIdentityCandidates`；对 SmallWindow 只要求 `MFNotificationWindowOpening` 协议（组合根安装 Service 的实现），只 import Runtime 与 QuickReply |
| `SmallWindow/Core`（16 / 3,954） | Coordinator 状态机、SessionRegistry、SessionContext、OpenTransaction、SurfaceLease、请求与来源、开窗路线与 bootstrap 纯 C 策略、`MFOpenTimeline`（开窗主线程时间线，只写日志） |
| `SmallWindow/Geometry`（17 / 2,441） | 显示基准、方向、轻量 / Mini / 横屏工作区布局、交互几何、输入合同、过渡几何（多为纯 C） |
| `SmallWindow/Scene`（24 / 20,589） | 真实 Scene 获取与交接：`MFIOS17SceneSessionProvider`、`MFExistingSceneSessionProvider`、`MFSceneSurfaceHandoffSessionProvider`（预挂载接收端）、`MFSceneOwnerHandoffController`（显示权交接）、`MFSceneTaskLifecycleBridge`（任务 / 过渡 hook）、Workspace 路由观察与交接事务、执行 / 显示 lease、方向探测 |
| `SmallWindow/Presentation`（10 / 10,918） | `MFSmallWindowShellPresenter`（壳体、姿态、白条、缩放、Dock 宿主、输入发布、失败提示）、`MFKeyboardCarrierController`、`MFSmallWindowInteractiveShrink`（Full → Mini 手指路径模型与轨迹）、`MFFullscreenShrinkTakeover`、`MFFullscreenHandoffCurtain`、`MFSceneSurfaceContainerView`、`MFSmallWindowVisualTransition`、`MFPassThroughWindow` 等 |
| `SmallWindow/Interaction`（14 / 7,836） | Launcher（小熊猫 / 底角）、更多面板、应用目录与快捷项（功能直达的目录 `MFSmallWindowFunctionCatalog` 2026-10-22 搬到 Runtime，审查 D13）、5 个系统手势识别器与 Corner / Shrink / Mini 三者共用的系统手势断言租约 `MFSystemGestureAssertion`（`SBSystemGestureManager` 的查找、禁用断言的获取 / 持有 / 失效、代际与看门狗调度；2026-10-26 审查 R10，识别器只剩策略）、`MFHomeGestureContinuation`、`MFLauncherVisibilityLog`（小熊猫显示裁决的持久记录，454）；通知下拉 / 弹幕点按的准入、会话查找、横幅收起与身份候选 2026-10-26 搬到顶层 `Notification/`（审查 D3） |
| `SmallWindow/System`（3 / 1,658） | SpringBoard 侧的系统适配 `MFSmallWindowSystemAdaptation`（Workspace 打开、回桌面、前台 App / 主显示方向 / Scene 身份解析、全局手势注册）、遮挡状态 `MFSmallWindowOverlayState`（AppSwitcher / CoverSheet / 锁屏的观察与遮挡判定）、小窗偏好名 `MFSmallWindowPreferences`（经 Runtime `MFPreferences` 读写）——2026-10-26 审查 D2 从 `Service/MFSmallWindowEnvironment` 拆出，旧名留作过渡伞头文件 |
| `SmallWindow/Service`（14 个编译单元 2,933 行，另 24 个 `.inc` 13,261 行） | 根编排 `MFSmallWindowService`、每 bundle 的会话子类 `MFSmallWindowBundleSession`（2026-10-26 审查 D1：worker 实例是它，角色由类决定——子类覆写 `isRootService` / `rootService` / `routingComponent`，`routerMode` 已删；13 个 worker 切片 `MFSmallWindowBundleSession+*.inc` 编进它，含 Lifecycle / Reporting 的 worker 半与 worker 关闭）、准入控制器 `MFSmallWindowAdmissionController`（2026-10-26 审查 D14 第一刀：`Service+Router.inc` 编进它，由根 Router 持有，Service 只留 32 个一行转发器；第二步：Router 的 17 个 `pending*` / `transition*` / `activeNotification*` 字段成为它的属性，其余切片经 Service 的 `admissionController` 访问器读写；2026-10-27 命令接口第二步再收 keep-alive 关闭标志、Launcher 交互事件队列、全屏目标与通知结果回调）、锁屏恢复控制器 `MFSmallWindowLockRecoveryController`（2026-10-26，Router 命令接口的第一个对象：`LockRecovery` 切片编进它，由根 Router 持有，Router 的 22 个锁屏见证字段成为它的属性（去 `lockStateRecovery` 前缀），切片经 Service 的 `lockRecovery` 访问器读写，四个根动作交回 Service）、AppSwitcher 视觉遮挡控制器 `MFSmallWindowSwitcherOcclusionController`（2026-10-27，Router 命令接口第二步：主 Switcher 窗口证据与压制标志及 Lifecycle 的三个方法原文，由根 Router 持有，服务留两个通知入口的转发器）、根报告控制器 `MFSmallWindowReportingController`（2026-10-27，Router 命令接口第三步：`Service+Reporting.inc` 编进它，Router 的 4 个报告去抖字段是它的属性，由根 Router 持有，服务留五个转发器）、Full → Mini 过渡对象 `MFFullscreenShrinkTransition`（2026-10-26 审查 D9：Router 持有，拥有进行中的交互、最近的手势与意图序号、候选采样与手指推进，开始缩回经委托回到根 Service）、组合根 `MFSmallWindowComposition`（2026-10-22 审查 D20：把 TaskBridge / RouteObserver / OwnerHandoff / Launcher 的回调接到 Service 方法上，每个回调一行转交）、`MFSmallWindowRouter` / `Worker` / `WorkerExecution`、`MFSmallWindowReportStore`、`MFLandscapeHorizontalResetRequest`；Service 的类扩展在 `MFSmallWindowService+Private.h`、切片共用的常量与辅助在 `MFSmallWindowServiceInternal.h`（Service、会话子类与两个控制器共用）；原 `MFSmallWindowEnvironment` 2026-10-26 拆到 `SmallWindow/System`（审查 D2），`MFSystemLockState` 搬到 Runtime（审查 R28） |
| `prefs/` | 设置根页、二级页、会话黑名单、诊断 UI 与客户端 |
| `Diagnostics/` | 诊断服务进程 `main.m` 与 `MFNativeLogStream` |

产品目录内没有未编译或未被 include 的源文件（`tools/audit_current_architecture.py` 的 `nonProductionSources` 为空）。

## 4. 进程间通信

### 4.1 全局端口 `com.xcode.meiflow.ipc`（`Runtime/MFInterprocessBridgeCore.m`）

SpringBoard 创建本地 `CFMessagePort`（在主 run loop）；App、`mediaserverd` 作为客户端，首次通信前经 `MFSandboxProfile.h` 应用 `MeiFlow` profile（`AllowedProcesses` 为 `*`）。推送用 Darwin 通知唤醒，数据由客户端请求。

2026-10-26 审查 D4 第一步起，8 条消息各有一个 handler 函数（按族相邻：弹幕 2、前台状态 1、键盘 3、诊断 2），登记在 `MFBridgeMessageHandlers` 表里，端口回调只查表；消息号是一个 enum，值不变。第二步（同日）起，可变的文件级静态量（50 个）按族收成 5 个状态对象——`MFBridgePortState`（端口、run-loop source、会话标识、客户端 profile / 启动标志、拉取与状态队列、IPC 失败计数、资格 handler）、`MFBridgeBarrageState`、`MFBridgeForegroundState`、`MFBridgeKeyboardState`、`MFBridgeDiagnosticsState`，经 `MFBridgePort()` / `MFBridgeBarrage()` / `MFBridgeForeground()` / `MFBridgeKeyboard()` / `MFBridgeDiagnostics()`（`dispatch_once`）到达；文件级只剩 17 个常量。第三步（同日）把静态函数里的 19 个 `@synchronized` 块改为锁自己族的状态对象（Port 2、Foreground 7、Barrage 4、Keyboard 5、Diagnostics 1）；类方法里的 21 块当时没有改、仍锁类对象，同一族的状态分属两把锁（2026-11-25 审查 F12）；1.0.4-015 已改正：全部 41 块都锁自己族的状态对象，守卫与 ThreadSanitizer 测试为 `tests/MFBridgeCoreLockFamilyTests.sh`。端口的 SpringBoard 端启动入口是 `Runtime/MFRuntimeServer`（计划 M1）。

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

### 4.2 会话端口（`QuickReply/Shared/MFPlatformQuickReplyTransport.m`）

传输分成三个文件（2026-11-25 审查 D24）：`MFPlatformQuickReplyTransport.m` 是 SpringBoard 服务端（端点、每平台的服务端状态、挑战与激活命令），`MFPlatformQuickReplyTransportClient.m` 是 App 客户端（`MFPlatformQuickReplyTransport (Client)`：连接状态、握手、命令拉取与确认、各项发布），两者只共用 `MFPlatformQuickReplyTransportWire.h`（消息号、上限、命令种类、端口与 Darwin 名字、纯校验 / 编码函数）。服务端入口 `+handleSpringBoardMessageID:data:expectedPlatform:` 只做端点校验与分派（63 行），8 条消息各有一个 `+serve…Request:state:` 方法（此前是一个 485 行的方法）；`fetch` / `ack` / `unread-update` 共用入口里的会话认证。

按需发布（2026-11-25 审查 B39）：SpringBoard 用 notify(3) 状态发布“该平台现在有没有 Dock 宿主”（`QuickReply/Shared/MFQuickReplyDockDemand`，三个名字 `com.xcode.meiflow.quickreply.{wechat,qq,douyin}.dock-demand`；Dock 协调器挂载 / 卸载宿主时发布，SpringBoard 启动时全部置为“没有”；没人发布过时读作“有”）。App 在前台且没有宿主时（“在前台”是 2026-11-30 加的条件：`applicationState` 不是 Background，微信 `MFInventoryApplicationInForeground`、QQ / 抖音 `MFObservedApplicationInForeground`）：微信的列表 / 未读事件只置脏标记、不枚举（`-[MFWeChatSessionInventory requestRefreshForSessionEvent:]`），QQ / 抖音变化后的清单在 `submitLiveDisplayItems:` 处暂缓；宿主挂上或 App 退到后台时各补发一次（`UIApplicationDidEnterBackgroundNotification`：微信 `applicationDidEnterBackground:`，QQ / 抖音 `publishHeldBackInventoryForBackground:`）。App 在后台时不暂缓。启动、回到前台、新连接的首次发布与清单撤回不受这个开关影响；抖音的未读增量（104）也不受它影响。

未读的归属（2026-11-30）：快照里每个会话的 `hasUnread` 是 App 最近一次清单里的值，再叠加服务端的覆盖表 `liveUnreadOverridesByHandle`。覆盖表有三个写入方，都经 `MFPlatformApplyUnreadChanges`：App 的未读增量（104）、激活 ACK（写“已读”）、通知未读查找的 ACK（写“未读”）。前两个是 App 自己的话；第三个只是提示，写入后另记在 `notificationUnreadHintsByHandle`（句柄 → 这一次标记的序号）并起一个 `MF_NOTIFICATION_UNREAD_HINT_SECONDS`（10 秒）的定时器（`MFPlatformArmNotificationUnreadHint`）。`MFPlatformApplyUnreadChanges` 的任何一次写入、清单对账移除该覆盖（清单报告同样的值、该会话被选中且已读、会话不在了）、hello 都结清提示；定时器到点时句柄上记着的仍是它自己那一次（没被结清，也没被后一条通知续期），就把覆盖写回“已读”并重发快照（`MFPlatformWithdrawNotificationUnreadHint`，常开日志 `event=notification-mark-withdrawn`）。写回“已读”而不是删掉覆盖：标记只打在显示为已读的会话上，而它下面的清单可能比 App 的增量旧（抖音）。匹配到的会话当前 `selected` 时不写覆盖；显示为未读且没有提示的会话（App 已报告）收到通知不新起提示。选中增量（107）不对账，所以不结清提示。准入控制器的四个队列（关闭、角色、Launcher 意图、打开）都是 `SmallWindow/Core/MFSmallWindowRequest.h` 里的值类型（审查 D25）。

| 端口 | 客户端进程（= profile 的 `AllowedProcesses`） | libSandy profile | 协议 |
| --- | --- | --- | --- |
| `com.xcode.meiflow.quickreply.wechat.v2.ipc` | 微信；设置（黑名单预览） | `MeiFlowQuickReplyWeChatV2` | live-v2：假名 + 当前代 handle + 头像 + revision |
| `com.xcode.meiflow.quickreply.qq.ipc` | QQ；设置（黑名单预览） | `MeiFlowQuickReplyQQ` | live-v2 |
| `com.xcode.meiflow.quickreply.douyin.ipc` | 抖音；设置（黑名单预览，430 起） | `MeiFlowQuickReplyDouyin` | live-v2（425 起）：假名 + 昵称 + 头像，只在 SpringBoard 内存 |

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
| `com.xcode.meiflow.launcher-orb-image.changed` | 设置页（更换 / 恢复横屏悬浮球图标） | Launcher 当场换图 |
| notify 状态 `com.xcode.meiflow.camera-scope` | SpringBoard 发布相机名单时设置 | `mediaserverd` 的 `MFCameraDaemon`（为 0 时不发 IPC） |
| notify 状态 + Darwin `com.xcode.meiflow.app-client-flags` | SpringBoard（`%ctor` 最先、每次 `preferences.changed` 后；431） | App 端：启动时读一次（取证 hook、键盘 hook、弹幕客户端是否安装 / 启动）；悬浮键盘未开启的 App 与 `MFVerboseLogging.h` 随通知更新。高 32 位为签名，未发布时 App 保持旧行为 |
| notify 状态 + Darwin `com.xcode.meiflow.app-shortcut.<功能 id>`（目前只有 `qq.pay`） | SpringBoard（功能直达交付后） | 小窗里的 QQ（`MFAppShortcutPerformer`，补读 3 秒内的请求、同一请求只执行一次） |
| `com.xcode.meiflow.diagnostics.identity-request` | 诊断服务 | 每个被注入进程的 `MFDiagnosticIdentityReporter`（打印本进程构建身份） |
| `com.apple.springboard.lockstate` | 系统 | SmallWindowService、Launcher |

## 5. 持久化

| 位置 | 写入方 | 内容 |
| --- | --- | --- |
| CFPreferences `com.xcode.meiflow` | 设置页、SpringBoard | 开关与弹幕参数、`UserGuideSeenVersion`（设置页关闭使用说明时写入内容版本，1.0.3）、`SmallWindowGeometry.Global.*` / `SmallWindowGeometry.<bundle>.*`、悬浮键盘的位置与缩放 `KeyboardCarrierGeometry.Global.*` / `.Landscape.*`（1.0.4-013 起纵向按 `BottomYRatio`）、`SmallWindowAppCatalog`、横屏横向位置重置的 `LandscapeHorizontalResetRequest` / `Receipt` / `Result`、Dock 固定 / 黑名单（按假名：`QuickReplyPseudonymKeyID.<命名空间>`、`QuickReplyPinnedStableSessionPseudonym.<命名空间>`、`QuickReplyBlacklistedStableSessionPseudonyms.<命名空间>`，命名空间为 `WeChat.v2` / `QQ.v2` / `Douyin.v2`；429 前按句柄的 `QuickReplyPinnedOpaqueHandle[.QQ/.Douyin]`、`QuickReplyDockBlacklistedOpaqueHandles[.QQ/.Douyin]` 由 SpringBoard 启动时删除）、重置状态 |
| `/var/mobile/Library/Preferences/com.xcode.meiflow.production-report.plist`、`…production-history.plist` | `MFSmallWindowReportStore` | 小窗操作报告与历史 |
| `/var/mobile/Library/Preferences/com.xcode.meiflow.camera-state.plist` | `MFCameraAccessState publishEntries:enabled:` | 相机 scope 副本；读取走 IPC，文件只被诊断归档收集；2026-10-21 审查 B37 起只在详细日志打开时写，归档里的副本可能是上次打开期间的旧文件（看 `publishedAt`） |
| `/var/mobile/Library/Preferences/com.xcode.meiflow.presentation-abi.plist` | `MFSystemPresentationDiagnostics writeSnapshot`（详细诊断日志打开时每次 SpringBoard 启动写，关闭时删除；431） | 私有呈现类与方法清单，只供诊断 |
| `/var/mobile/Library/Preferences/com.xcode.meiflow.launcher-orb.{png,gif}` | 设置页 `MFLauncherOrbImageStore` | 自定义横屏悬浮球图片 |
| `/var/mobile/Library/Preferences/com.xcode.meiflow.launcher-visibility.plist` | `MFLauncherVisibilityLog`（SpringBoard，454） | 小熊猫显示裁决的最近 120 条，只在变化时写；“重置所有设置”删除 |
| `/var/mobile/Library/Preferences/com.xcode.meiflow.reset-result.plist`；各 App 容器 `Library/Preferences/com.xcode.meiflow.reset-receipt.plist` | `MFFactoryReset` | 重置结果与各进程回执 |
| ~~`…/Application Support/MeiFlowQuickReplySpringBoard/`~~ | 无（429 删除 `MFQuickReplySpringBoardStore`） | 425 前的抖音会话明文缓存；SpringBoard 启动时 `MFQuickReplyRemoveRetiredSpringBoardData` 删除整个目录 |
| 抖音容器 `…/Application Support/MeiFlowQuickReplyIdentity/douyin-inventory-v1.plist` | `MFDouyinInventoryCache`（抖音进程） | 抖音上次的会话清单，冷启动先发布；只在抖音进程内读写（426） |
| 三平台容器 `…/MeiFlowQuickReplyIdentity/{qq,douyin,wechat}-pseudonym-material-v1.bin`（微信另在自身 standard defaults 的 `com.xcode.meiflow.quickreply.wechat.pseudonym-material-v1` 留同一条记录；文件被微信的存储清理清掉后依次从该副本、App Group 镜像恢复，见 `loadOrCreateNamed:…copyInUserDefaults:defaultsKey:recovery:`） | `MFQuickReplyPseudonymKeyMaterial`（三平台共用，magic 分别为 `MFQQKEY1` / `MFPSKEY1` / `MFWXKEY1`，435 起）；派生在 `MFQQStableSessionPseudonym`、`MFWeChatStableSessionPseudonym`、`MFDouyinSessionIdentity` | 各 App 自持的假名密钥：QQ / 抖音为容器内 0600 文件且排除备份，微信的随自身 defaults 进备份（审查 B22）；固定 / 黑名单按它的 keyID 绑定 |
| App Group `meiflow-{qq,wechat}-notification-identity-v1.bin` | 主 App（`MFMirrorNotificationIdentityMaterial`）；通知扩展只读 | App 假名密钥的副本，扩展用它给通知加身份信封（`MFNotificationIdentityEnvelope` / `Material`，436 起两平台一份实现） |
| `/var/mobile/Library/Logs/MeiFlowDiagnostics/` | 诊断服务 | 诊断会话：原始日志、索引、状态、快照 |

## 6. SmallWindow 运行结构

### 6.1 对象关系

```text
MFSmallWindowService (sharedService；根实例，isRootService = YES)     ← 根编排，持有 Router
 ├─ MFSmallWindowRouter           11 个公开属性（2026-10-27 命令接口第三步之后；第二步后 14，锁屏恢复归状态对象后 21，D14 第二步 / D9 后 42，此前 60）：四个控制器、过渡对象、委托、Launcher、报告仓、Worker 表、会话登记表、`started`——全是对象引用，没有裸状态；保留后台任务经七个命令读写（1.0.4-012 加了按实例删除的 `removeRetainedBackgroundTask:forBundleIdentifier:`）
 │   ├─ MFSmallWindowAdmissionController   准入 / 排队 / 路线选择 / 替换 / 待处理 Launcher 意图 / 通知会话激活 / 关闭请求（`Service+Router.inc` 的正文，2026-10-26 审查 D14 第一刀；它总是根角色（`rootService` 返回根 Service），经 `routingComponent` 读写 Router 状态；第二步起 17 个 pending* / transition* / activeNotification* 字段是它自己的属性，其余切片经 Service 的 `admissionController` 访问器读写；2026-10-27 起也持有 keep-alive 关闭标志、Launcher 交互事件队列、全屏目标与通知结果回调）
 │   ├─ MFFullscreenShrinkTransition   进行中的 Full → Mini 交互（`interaction`、最近的手势与意图序号、候选采样、手指推进；2026-10-26 审查 D9），开始缩回经委托回到根 Service
 │   ├─ MFSmallWindowLockRecoveryController   锁屏恢复见证（Scene / handle / 进程令牌、去抖与操作代、视觉冻结、待处理见证；`LockRecovery` 切片的正文，2026-10-26 Router 命令接口的第一个对象），四个根动作交回根 Service
 │   ├─ MFSmallWindowSwitcherOcclusionController   AppSwitcher 视觉遮挡（主 Switcher 窗口证据 `visibleWindow`、压制标志 `visualOcclusionActive`；Lifecycle 切片的三个方法原文，2026-10-27 Router 命令接口第二步），两个通知入口经服务转发
 │   ├─ MFSmallWindowReportingController   根报告（活动会话索引的去抖持久化 `rootActiveSessionIndexPersist*`、键盘外置指纹与原因、报告快照、旧报告键清理；`Service+Reporting.inc` 的根半原文编进它，2026-10-27 Router 命令接口第三步），服务留五个转发器
 │   ├─ MFSmallWindowSessionRegistry   每 bundle 一条记录；Lightweight / Mini / EdgeHidden 各 1 槽；记录对 coordinator / presenter / openTransaction / sessionContext 是 weak（2026-10-26：Context 持有对象、Worker 持有 Context、Router 持有 Worker，记录不兜生命周期）
 │   └─ workersByBundle → MFSmallWindowWorker
 │          ├─ MFSmallWindowSessionContext   99 个属性的 bundle 局部状态
 │          ├─ MFSmallWindowWorkerExecution  身份校验、Presenter 替换（含 Dock attach/detach）、报告转发
 │          ├─ MFIOS17SceneSessionProvider
 │          └─ bundleSession = MFSmallWindowBundleSession 实例（MFSmallWindowService 的子类：isRootService NO、rootService = router；2026-10-26 审查 D1）
 │   ├─ launcherController = MFSmallWindowLauncherController   小熊猫 / 底角 / 更多面板
 │   └─ reportStore = MFSmallWindowReportStore
 └─（进行中的 Full → Mini 交互在上面的 MFFullscreenShrinkTransition；落位后的那一次在 worker 的 Context / Presenter）
Context.coordinator → MFSmallWindowCoordinator（Closed / Opening / Lightweight / Mini / EdgeHidden / Closing）
                       ├─ id<MFSceneSessionProviding>   iOS17 / Existing / SurfaceHandoff（预挂载接收端）
                       └─ id<MFSmallWindowPresenting>   MFSmallWindowShellPresenter
```

`MFSmallWindowService` 的 8 个 `.inc`（Close、Diagnostics、ExternalHandoff、Lifecycle、NativeApplication、NotificationOutcome、RoleContracts、RoleInteraction；Reporting 的根半 2026-10-27 起编进报告控制器）编进基类，根专用方法以 `isRootService` 守卫（28 处，含 2026-10-26 审查 D14 第一刀的 32 个转发器里保留的提前返回）；worker 的 13 个切片（BootstrapHandoff、BootstrapWorkspaceLaunch、ColdBootstrapHandoff、FullscreenHandoff、HandoffNormalization、SurfaceReadiness、OpenPipeline、OpenFailure、UnderlayHandoff、RolePresentation、Close 的 worker 关闭、Lifecycle 与 Reporting 的 worker 半，6,819 行、60 个方法）2026-10-26 审查 D1 两步起编进子类 `MFSmallWindowBundleSession`（worker 实例的真实类型；角色由类决定——子类覆写 `isRootService` / `rootService` / `routingComponent`，由 `router == nil` 推导的 `routerMode` 删除；基类以类别 `(BundleSessionSlices)` 声明这 60 个 selector，因为根切片在 worker 实例上调用它们）；第 21 个切片 `Router`（准入、排队、路线选择、替换、待处理 Launcher 意图、通知会话激活、关闭请求）由 `MFSmallWindowAdmissionController.m` include，对象由根 Router 持有、总是根角色，Service 的 32 个入口一行转发给它，Router 为它持有的 17 个 `pending*` / `transition*` / `activeNotification*` 字段 2026-10-26 审查 D14 第二步起是控制器自己的属性（其余切片经 `self.admissionController.<名字>` 读写），Service 的类扩展在 `MFSmallWindowService+Private.h`、四个单元共用的常量与辅助在 `MFSmallWindowServiceInternal.h`；锁屏恢复切片 `MFSmallWindowLockRecoveryController.inc` 由同名控制器 include（2026-10-26，Router 持有，Router 的 22 个见证字段是它的属性，其余切片经 `self.lockRecovery.<名字>` 读写 16 处，Service 只留锁屏通知的一行转发器）。切片对根状态（Launcher 等 Router 的 11 个属性，保留后台任务经 Router 的七个命令）的每次读写都显式经 `self.routingComponent.<名字>` 到达 `MFSmallWindowRouter`，worker 的会话按 bundle 查找经 Router 的 `bundleSessionForBundleIdentifier:` / `detachWorkerForBundleIdentifier:`（2026-10-26 审查 D1 第三步：`Worker.serviceFacade` 改名带类型的 `bundleSession`）；Service 本体不再有转发访问器，也没有字典伪装（2026-10-21 审查 D19 第一步）。`Lifecycle.inc` 的 `start` 现在 66 行：3 秒后预热接管画布与三平台方向记录、`[MFSmallWindowComposition installForService:self]`、两个 Darwin 观察与锁屏令牌、横屏横向位置重置请求、持久化根活动会话；接线（8 个 NSNotification 观察、旧报告键清理、按详细日志启动方向探针、TaskBridge 的 frontDisplay / sceneDidDestroy 块、RouteObserver 与 OwnerHandoffController 各一块、Launcher 的 6 个 handler、可见 Switcher 窗口扫描、`[launcher start]`）在 `MFSmallWindowComposition`（167 行，每个回调一行转交），452 / 453 的“横屏宿主回桌面即关窗”判定在 `Lifecycle.inc` 的 `handleFrontDisplayDidChangeAtRoot:`，Full → Mini 的候选采样与手指推进 2026-10-26 审查 D9 起在 Router 持有的 `MFFullscreenShrinkTransition`（`sampleCandidateForGesture:` / `handleProgressForGesture:`，组合根直接把 Launcher 的两个手势回调接到它；开始缩回经 `fullscreenShrinkTransition:beginShrinkOfBundleIdentifier:toMiniAnchorSide:` 委托回根 Service）；落位后的那一次交互仍在每个 worker 的 Context 与 Presenter 上（2026-10-22 审查 D20；1.0.4-015：基类本体 431 行 + 8 个 `.inc` 3,191 行、子类 100 行 + 13 个 `.inc` 6,819 行、准入控制器 167 行 + `Router.inc` 1,939 行、锁屏恢复控制器 111 行 + 其切片 912 行、Switcher 遮挡控制器 282 行、报告控制器 99 行 + 其切片 400 行）。

### 6.2 打开流程

1. 入口 `openBundleIdentifier:fromSource:`；通知下拉与弹幕点按分别经 `openNotificationBundleIdentifierIfAdmissible:…`、`openBarrageBundleIdentifierIfAdmissible:…` 进入同一准入。来源枚举 6 种：底角手势、小熊猫、通知下拉、外部 App 打开、弹幕点按、全屏缩小（`FullscreenShrink`；排队后出队时据此回到 `routeFullscreenShrinkBundleIdentifier:anchorSide:`）。
2. 根实例 `admitApplicationBundleIdentifier:…`：检查 `SmallWindowEnabled`、应用已安装、全局过渡与待处理队列；忙时进入 `pendingOpenRequests` / `pendingLauncherIntent`（Launcher 意图最长 10 秒）。
3. `MFSmallWindowSessionRegistry selectionPlanForBundleIdentifier:atDate:` 给出“聚焦已有 / 新建 / 替换轻量 / 替换 Mini / 原子交换”计划（替换 Mini 时 Router 在关掉旧 Mini 之前震动一次，2026-10-22 审查 B21）；全屏缩小走 `miniSelectionPlanForBundleIdentifier:atDate:`，目标角色恒为 Mini。
4. 取得或创建该 bundle 的 Worker，调用 worker 实例的 `performOpenBundleIdentifier:fromSource:`。
5. 解析开窗 owner：多次采样前台 App（最多 5 次、间隔 40 ms），纯函数 `MFSmallWindowResolveOpenRoute` 选择 `DirectSystemScene`、`DirectExistingScene`、`DirectColdScene`、`ExactOwnerHandoff`（全屏 → 浮窗）、`CrossAspectBootstrapHandoff`、`CrossAspectColdBootstrapHandoff`。
6. `Coordinator openRequest` → provider `prepareSessionForRequest` 返回 `id<MFHostedSceneSession>` 与宿主视图；全屏 → 浮窗在源已捕获时先挂载未激活的接收视图再激活。
7. `MFSmallWindowShellPresenter` 挂载 / 揭示；`Service+SurfaceReadiness` 用 App 上报的前台样本确认准确 Scene 已按目标方向布局（`MFSmallWindowClientGeometryWitness`，只在会话的朝向策略为“受限”时要求：`direct-existing-scene` 恒为受限，`direct-cold-scene` 取 App 声明的方向，`exact-owner-handoff` 没有朝向策略）。上报缺席时（2026-11-30）由 `MFSmallWindowClientWitnessAbsenceAdmitsNativeLayers`（`SmallWindow/Geometry/MFSmallWindowNativeSurfaceReadiness`）裁决：没有来自目标 Scene 的样本、宿主方向已对、原生图层已在宿主里（presenter 就绪、图层数 > 0、绑定有效）即放行；按 `MFShouldStartApplicationSceneClient` 不会运行 App 端的 bundle 立即放行，其余（含 2026-11-30 起运行 App 端的设置）自第一层出现起等 `MF_SMALL_WINDOW_CLIENT_WITNESS_GRACE_SECONDS`（1 秒）。放行时记一次常开日志与报告事件 `client-witness-absent-native-layers-admitted`。
8. 提交角色（Registry + SurfaceLease），写报告，发布键盘外置状态与相机 scope，刷新弹幕资格；Dock 快照在落位之后才应用（374 起），不在打开路径内。

### 6.3 全屏 → Mini 连续卡片（357–402）

```text
MFFullscreenShrinkGestureRecognizer（物理显示坐标，竖屏 / 横屏；底部 Home 条区域斜划，未定方向前保持 Possible）
  └─ intentWillCommitHandler（MFSmallWindowComposition 接线）→ Service+Lifecycle beginFullscreenShrinkTakeoverForGesture:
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
- 锁屏：Router 持有的 `MFSmallWindowLockRecoveryController`（切片 `MFSmallWindowLockRecoveryController.inc`）记录 Scene / handle / 进程“见证”，解锁后核对一致才恢复（2026-10-26 起是对象；此前是 Service 的 `LockRecovery.inc` 加 Router 的 22 个字段）。
- AppSwitcher：Router 持有的 `MFSmallWindowSwitcherOcclusionController` 记录主 Switcher 窗口的可见 / key 证据，与语义 AppSwitcher 权威一起决定是否压制 MeiFlow 的视觉（2026-10-27 起是对象；此前是 Lifecycle 切片的三个方法加 Router 的两个字段）。
- 根报告：Router 持有的 `MFSmallWindowReportingController` 做活动会话索引的去抖持久化、键盘外置状态的核对与报告快照（2026-10-27 起是对象；此前是 Service 的 `Reporting.inc` 根半加 Router 的 4 个去抖字段；worker 半仍在子类的 `BundleSession+Reporting.inc`，经服务的转发器调根）。
- App Switcher：`reconcileSwitcherVisualOcclusionForReason:` 在语义 authority 与精确 Switcher 窗口双证据下撤下 MeiFlow 表层。

### 6.5 输入与手势

经 `SBSystemGestureManager` 注册（`MFRegisterSystemGlobalGestureRecognizer`）：`MFSystemCornerPanGestureRecognizer`（竖屏底角呼出 Launcher）、`MFFullscreenShrinkGestureRecognizer`、`MFSystemMiniGestureRecognizer`（Mini 唯一输入 owner）、`MFSystemLightweightGestureRecognizer`、`MFSystemMorePanelDismissGestureRecognizer`。Corner / Shrink / Mini 三个识别器各持一个 `MFSystemGestureAssertion`“断言租约”（2026-10-26 审查 R10：`SBSystemGestureManager` 的查找与合同校验、禁用断言的获取 / 持有 / 失效、代际与看门狗调度），识别器只剩原因字符串、路线名、看门狗到期策略与失效失败是否保留句柄。`MFPassThroughWindow` 在交互区域外返回 `nil`。悬浮键盘开启时，`MFKeyboardCarrierController` 把轻量窗口所属 Scene 的键盘 layer host 移到同 Scene 的兄弟窗口，App 内 `MFKeyboardClientRuntime` 改写键盘参考尺寸与遮挡高度。

## 7. QuickReply 运行结构

```text
                 SpringBoard                                         App 进程
 ┌──────────────────────────────────────────┐     ┌────────────────────────────────────────────┐
 │ MFPlatformQuickReplyTransport（服务端）     │◀───▶│ 微信：MFWeChatQuickReplyEntry               │
 │  ├─ 每平台 ServerState、待处理命令、挑战表     │     │   ├─ MFWeChatSessionInventory（清单）   │
 │  └─ 三平台 live-v2，只在内存（抖音 425 起）  │     │   ├─ MFWeChatLiveDisplayProducer（live-v2）  │
 │ MFQuickSessionDockCoordinator（每平台一个）   │     │   ├─ MFWeChatUnreadEvents（未读）        │
 │  ├─ Projection：黑名单 → 1 个固定 → 原生顺序   │     │   └─ MFWeChatSourceRelativeRouter（导航）    │
 │  └─ 经 MFQuickSessionDockHosting 挂到 Shell   │     │ QQ / 抖音：MFPlatformQuickReplyRuntime        │
 │ MFNotificationSmallWindowController + Lookup │     │   ├─ HookCoordinator（列表 / 头像 / 选择 hook）│
 │  （位于顶层 Notification/）                   │     │   ├─ QQ：live-v2 + 假名；GlobalDockActivation │
 └──────────────────────────────────────────┘     │   └─ 抖音：live-v2 + 假名；prefix / full 收敛  │
                                                   └────────────────────────────────────────────┘
 通知扩展（QQ / 微信）：hook didReceiveNotificationRequest → 用主 App 镜像到 App Group 的密钥给通知内容追加身份信封（扩展对 App Group 只读）
```

- QQ / 抖音的 live 发布共用 `MFQuickReplyLivePublication.inc`（434）：平台只构建 item、给出“仍是当前”的条件与成功后的动作；跳过未变化、编号、单个在途、映射校验与 `sessionsByHandle` 重建在一处。
- Dock 点击：`requestSelectionForHandle` → Shell `prepareForUserConversationSelection` → Transport `enqueueActivationForBundleIdentifier:…` → App 原生导航 → ACK。插件不发送消息。
- 通知下拉：`SBNotificationBannerDestination` hook → 下拉、解锁、两个开关 → 从通知对象图取出身份候选并注册一次性挑战（三平台，30 秒；App 回答“未找到”时在命令有效期内每秒重发一次，最多 8 次）→ `openNotificationBundleIdentifierIfAdmissible:conversationIdentifier:goal:outcomeHandler:` → 小窗提交后发送通知激活命令（TTL 6 秒，最多 48 次、间隔 0.25 秒）→ App 在自己的清单中匹配挑战（QQ / 微信借助通知扩展写入的信封，抖音用会话短 ID）。
- 新通知：`BBServer publishBulletin` hook 先驱动 `observePublishedBulletin:sectionIdentifier:`（App 本次已连接时注册挑战并排队未读解析，三平台相同；解析到的会话得到一个待 App 确认的未读标记，§4.2），再进入弹幕管线。
- 通知 → 会话：下拉（横幅的 request presenter）、点按弹幕与后台新通知（`BBBulletin`）三处都只调 `MFNotificationConversationReferenceResolve`，拿到一次性挑战（请求终止或未受理时由 `MFNotificationConversationReferenceDiscard` 释放）。抖音的令牌取自 thread（`threadIdentifier` / `threadID`）及其 19 位窗口与通用字段（425 起；424 时抖音仍是 SpringBoard 端句柄查找）。入口只保留各自的门槛与日志（后台未读的“App 本次已连接”检查等）。

## 8. Barrage、相机、外部应用路由

### 8.1 弹幕

```text
SpringBoard  BBServer publishBulletin（Tweak.xm hook）→ MFBarrageSpringBoardPipeline handlePublishedBulletin:server:destinations:
  └─ 来源（Barrage/MFAppRegistry，4 个）→ 总开关 / 来源开关（MFBarragePreferences 缓存）
       → 跳过只进通知中心（destinations == 2）与插件加载前的通知
       → MFBulletinSectionShowsPreview：BBServer _sectionInfoForSectionID:effective: → showsMessagePreview
       → MFBarrageCoalescer admit：同发送者 2.5 秒内只放行第一条；同 App 2.5 秒内已放行 4 条后改为 App 级汇总
       → 立即放行：MFBarrageComposeLine（显示格式 × 预览许可）得到 displayLine，另给只含应用名的 privateLine
       → 保留通知供点按回查（64 条、120 秒，到期定时释放）→ MFBarrageEventBridge publishEvent（全局 IPC 缓冲 + Darwin barrage-event）
     洪峰窗口结束 → MFFlushBarrageSummary：跟随系统且将显示内容时，回到 BBServer 发布该通知的队列重读预览许可
       （0.5 秒无应答沿用收到时的许可）→ MFPublishBarrageSummary：按当前设置合成单条原文或计数行 → 保留通知 → 发布
     偏好重读 → MFBarragePreferencesDidReloadNotification：总开关或来源已关闭时，MFBarrageCoalescer 丢弃该范围的待发通知
     合并器清扫：发送者最后一次发布 60 秒后释放其状态；没有状态时不留定时器
App          MFForegroundBarrageClient 拉取 → 前台活跃 + SpringBoard 资格
  └─ MFBarrageController：队列 40、同时滚动 24（3 轨 × 8）、128 个 id 去重；
     UIScreen.isCaptured 且开启录屏隐藏时显示 privateLine；
     覆盖层只在滚动中的文字上（按呈现层位置）接收点按，其余触摸到达 App
点按         App：MFBarrageEventBridge requestOpenForEventIdentifier:… → IPC 8
             SpringBoard：资格校验 → MFBarrageSpringBoardPipeline 取回保留的通知 → Tweak.xm 接线 → openBarrageBulletin:…（与通知下拉同一身份挑战；
             单条原文与发送者汇总定位会话，App 级计数行只开 App）→ openBarrageBundleIdentifierIfAdmissible:…（来源 barrage），不执行系统通知动作
资格         MFSmallWindowService allowsFullscreenBarrageForBundleIdentifier:（系统全屏、横屏、非小窗、非过渡）；
             撤销时 Darwin barrage-revoke.<bundle>，客户端立即清空
```

标题和正文只在 SpringBoard 内使用，跨进程只传最终一行；为点按保留的通知对象只在 SpringBoard 内存中、最多 120 秒。App 端只用 `displayLine` / `privateLine`，直接绘制（2026-10-21 审查 R17 起不再二次截断）。全局端口的取事件回复只有一种形状（`serverIdentifier`、`events`、`renderAllowed`、`lastSequence` 的字典）。

### 8.2 相机

SpringBoard 在小窗角色变化时发布允许的 bundle（轻量 / Mini，以及 30 秒内的 opening，最多 3 个）。`mediaserverd` 中 `MFCameraDaemon` 替换 `FigCaptureClient{Session,ApplicationState}MonitorClient hasBackgroundCameraAccess`：先读 SpringBoard 发布名单时一并设置的 notify(3) 状态 `com.xcode.meiflow.camera-scope`（名单可授权时为非零 generation，否则为 0）。为 0 时直接走原实现，不发请求；非零或读不到时，像以前一样同步 IPC 询问 SpringBoard（发 / 收超时各 0.1 秒），回复 0.5 秒内有效且 SpringBoard 存活才允许，否则走原实现。437 起 `mediaserverd` 记住最近一次成功回复：询问没有回复时，若 `com.xcode.meiflow.camera-scope` 的状态值仍等于该回复的 `generation` 且 `ownerPID` 进程仍存在（`kill(pid, 0)`），沿用该回复（日志 `route=cached`）；否则 `route=no-reply` 走原实现。

### 8.3 外部应用打开

`MFExternalApplicationRouter` hook `SBMainWorkspace` 三个打开入口、`_handleUserActionRequest…`、`SpringBoard _openURLCore…`、`SBWorkspaceApplicationSceneTransitionContext setBackground: / setAnimationDisabled: / sendActivationResultError:`、`SBMainWorkspace _executeApplicationTransitionRequest:`；最后一个交给 `MFNativeApplicationRouter`，在“小窗内 App 打开另一 App”时把目标也放进小窗或调整全屏交接。三个打开入口的 hook 2026-10-26 审查 R5 起只装一次，在 `Runtime/MFWorkspaceOpenHub`：外部应用路由器（诊断作用域与用户动作设置）与 `MFWorkspaceRouteObserver`（will-handle / returned 观察）是它的两个订阅者，订阅者各自保留合同校验、只参与通过校验的路线，后订阅者在外层——与原来两套 hook 的嵌套顺序相同；`_handleUserActionRequest…` 仍是路由器自己的 hook。

## 9. 设置页与诊断

- 根页 `Root.plist` + `MFRootListController`，最顶上一行“使用说明”（`PSButtonCell`，1.0.3；装机后第一次打开设置页自动弹出 `MFUserGuideController` 的翻页卡片，关闭时写 `UserGuideSeenVersion`，内容版本升高再弹一次），其后六组：弹幕通知（总开关、弹幕来源 ›、显示内容、弹幕样式 ›、录屏 / 投屏时隐藏内容、点按弹幕打开会话）、小窗（6 个开关 + “横屏图标显示配置 ›”二级页）、头像 Dock（会话黑名单 ›）、恢复与重置（两个按钮）、诊断日志（采集开关、报告、状态、详细诊断日志开关）、版本脚注（plist 里是产品版本，控制器按“开发者：”前缀把整段换成 `MFCandidatePackageVersion`）。
- 二级页 `MFSettingsSubpageController` 按链接条目的 `MFPlistName` 加载 `BarrageSources.plist`、`BarrageStyle.plist`；横屏图标页 `MFLauncherOrbSettingsController`（`LauncherOrb.plist`）；弹幕高度滑块用 `MFIntegerSliderCell`（整数取值）。
- 黑名单页 `MFConversationBlacklistPlatformsController`：三平台都按假名偏好列出被隐藏的会话（按句柄的旧列表 429 删除），并经 SpringBoard 会话端口拉取名字与头像（`MFQQBlacklistLivePreviewClient` 按平台查端口与 profile；抖音 430 起，此前取不到）。
- 详细日志：`DiagnosticsVerboseLogging`（默认关）经 `Runtime/MFVerboseLogging.h` 控制主 dylib 中的 `MFVerboseLog`（逐帧轨迹、证据转储）、QQ / 抖音接口普查与方向事实读取（428），以及 431 起的方向权威探针、启动布局探针、`presentation-abi.plist` 快照、App 内生命周期诊断、QQ 通知路由取证；2026-10-22 起 QuickReply 的流水线日志（每次发布 / 入队 / 挑战登记 / 清单与头像流水 / 返回事务步骤一行）也受此开关控制，失败、拒绝、ACK、安装、启动等结果级行仍常开（审查 §10 阶段 2 第 2 项，253 → 103 条）。SpringBoard 与设置缓存偏好值、`preferences.changed` 时重读；沙盒 App 读不到偏好域，改读 SpringBoard 发布的 App 开关快照（`Runtime/MFAppClientFlags`，随其通知更新；App 内 hook 类取证在 App 重开后才随开关变化）。433 起取证转储与逐次状态行（`small-window evidence stage=`、IPC / 任务桥 / 键盘承载的逐次状态、每次打开应用的 JSON）也只在详细模式输出，结果级行（失败、取消、拒绝、提交、路由决定）保持常开；主 dylib 常开 `NSLog` / `MFVerboseLog` 现为 436 / 317（433 时 576 / 162，2026-10-22 QuickReply 日志门第二轮后降到现值）。
- 诊断：`MFDiagnosticSettingsUI` / `MFDiagnosticClientTransport` ↔ `meiflow-diagnostics`。开始后通过 LoggingSupport 采集全部进程统一日志，停止时排空并归档；导出在设置侧分块读取并打 ZIP64 包。无时长、字节、数量配额，不自动删除。

## 10. 模块依赖（引号 import 跨模块边）

`python3 tools/audit_coupling.py` 计算（一条边 = 一对“源文件 → 被引用文件”；`--edges` 列出明细。2026-10-21 审查 F9 起工具按去重的文件对计数，与此口径一致；2026-10-26 起工具也扫 `Notification/`（此前漏掉它的出边），全部边 410 条，第二批后 486 条（新单元 `MFSmallWindowBundleSession.m`、`MFSmallWindowAdmissionController.m`、两个 QuickReply 适配器照搬宿主的 import 集合，每个 import 都算新的文件对），第三批 import 收窄后 465 条，第四批 506 条（锁屏恢复控制器单元照搬宿主的 import 集合，按同一规则收窄到 48 个头文件后仍多 41 条：它保留的多数头文件由共用的私有头点名），第五批 544 条（Switcher 遮挡控制器单元同样收窄到 47 个），第六批 586 条（报告控制器单元收窄到 51 个）；此前按 include 行计数，只有 `MFSmallWindowService.m` 重复 import 的一行曾多算 Service → Runtime 一条）。

| 方向 | 边数 | 代表 |
| --- | ---: | --- |
| SmallWindow 子目录 → `Service/` | 0 | 2026-10-26 审查 D2 起 `MFSmallWindowEnvironment` 住在 `SmallWindow/System`（指向 System 的边：Scene 10、Interaction 5、Presentation 4、Service 3、Core 1、`Tweak.xm` 1），`MFSystemLockState` 审查 R28 起在 Runtime；`MFSmallWindowService.h` 只剩 `Tweak.xm` 1 条 |
| SW/Service → SW/Core / Scene / Geometry / Presentation / Interaction / System | 62 / 75 / 28 / 34 / 21 / 3 | 根编排几乎依赖全部子目录；2026-10-26 第二批起 `MFSmallWindowBundleSession.m` 照搬 Service.m 的 import 集合（44 / 43 / 23 / 19 / 12 / 4），第三批两个单元各删正文不点名的头文件（8 / 11 个）后回落；2026-10-26 审查 D14 第一刀起 `MFSmallWindowAdmissionController.m` 只 import Router 切片点名的 48 个头文件（起初照搬了 Service.m 的 71 个，多算 Core 6、Scene 2、Geometry 6、Runtime 8 条边，已删） |
| SW/Presentation → SW/Geometry / Core / Interaction / Scene / System | 22 / 3 / 3 / 2 / 4 | ShellPresenter 直接创建 Mini / 轻量识别器 |
| SW/Core → SW/Presentation / Scene / System | 3 / 3 / 1 | Coordinator / ServiceSupport / SessionContext 引具体类型 |
| SW/Scene → SW/Presentation / Core / Geometry / System | 4 / 6 / 9 / 10 | 四个 provider 引 `MFSceneSurfaceContainerView`；System 的 10 条原来指向 `Service/MFSmallWindowEnvironment.h` |
| SW/Interaction → QuickReply | 0 | 通知查找与开窗控制器 2026-10-26 搬到 `Notification/`（审查 D3）；该模块的出边：Notification → QuickReply 10、→ Runtime 9 |
| SW/Service → QuickReply / Barrage / Notification | 29 / 6 / 2 | Transport、Dock、平台识别、通知请求结果；弹幕资格；`MFNotificationWindowOpening` 协议与控制器 |
| SW/Presentation → QuickReply | 2 | Dock 宿主协议与 Dock 视图 |
| QuickReply → SW/Geometry / SW/Interaction | 1 / 0 | `MFQuickSessionDockView` → `MFSmallWindowAccessoryLayout.h`；2026-10-26 审查 D15 起 QuickReply 内部的 `SpringBoard` / `WeChat` / `App` / `Extension` 只 import 自己与 `Shared`（`tools/audit_coupling.py` 的 `quickReplyProcessViolations` 为空） |
| prefs → QuickReply / Runtime | 3 / 14 | 假名偏好与黑名单预览；R26 起黑名单平台页也引 `MFConstants.h` |
| `Tweak.xm` → Runtime / Barrage / QuickReply / Notification / SmallWindow | 15 / 3 / 8 / 2 / 3 | 只做分派与接线（SmallWindow 的 3 条：Presentation、Service、System 各 1） |

SmallWindow 内部 Core、Scene、Presentation、Interaction、Service 之间存在双向引用，目录分层不对应依赖方向；Runtime 是唯一被所有模块单向依赖的目录；439 的 `Runtime/MFLiveObjects.h` 单独贡献 SmallWindow → Runtime 20 条边（Scene 9、Presentation 6、Core 3、Service 2，审查 D21）；2026-10-21 起函数体收进 `Runtime/MFLiveObjects.m`、计数受详细日志门控，头文件只剩声明与宏，但这 20 行 import 仍在，边数不变（审查后记已更正“边随之消失”的说法）；2026-10-22 起 `Runtime/MFPrivateABI.h` 再贡献 23 条（Scene 7、QuickReply 8、Interaction 6、Service 1、Barrage 1），是取值函数共用实现与 hook 原型的真实依赖；同日审查 D20 的 `MFSmallWindowComposition.m` 贡献 9 条（Scene 4、Runtime 2、Interaction 2、Core 1），合计 336；同日日志门第二轮给 15 个 QuickReply 文件加 `MFVerboseLogging.h` import，QuickReply → Runtime +15（合计 351）；同日 D13 / D16 把功能目录与 Scene 上报搬进 Runtime：Barrage → Runtime −6 +1（搬走的文件自己的 6 条变成 Runtime 内部，`MFForegroundBarrageClient` 的 1 条跨出）、Interaction → Runtime −1 +2、Tweak → Barrage −1 / → Runtime +1、QuickReply → Interaction −1 / → Runtime +1，跨模块边合计 347（QuickReply → Runtime 37、Interaction → Runtime 17、Barrage → Runtime 6）；2026-10-26 工具加扫 `Notification/` 后 410；同日第二批（D14 第二步 / D9 / D4 第二步 / R10 / D1 第一步 / D6 第一刀）新增 5 个主 dylib 编译单元及其 import，合计 486（SW/Service → Core 44、→ Scene 43、→ Runtime 38；QuickReply → Runtime 44）；同日第三批 import 收窄（BundleSession、Service、两个适配器）与 `MFRuntimeServer` / `MFWorkspaceOpenHub` 两个新单元后 465（SW/Service → Core 41、→ Scene 41、→ Runtime 33；QuickReply → Runtime 40）；第四批锁屏恢复控制器单元后 506（SW/Service → Core 49、→ Scene 53、→ Runtime 37；QuickReply → Runtime 40）；第五批 Switcher 遮挡控制器单元后 544（SW/Service → Core 55、→ Scene 64、→ Runtime 40；QuickReply → Runtime 40）；第六批报告控制器单元后 586（SW/Service → Core 62、→ Scene 75、→ Runtime 46；QuickReply → Runtime 40）。1.0.4-014 复算仍是 586 条；1.0.4-015 为 591 条（QuickReply → Runtime 40 → 42、prefs → Runtime 12 → 14、Diagnostics → Runtime 4 → 5：改用共用的 `MFPrivateABI.h` 与 `MFConstants.h`；`Tweak.xm` → QuickReply 仍是 8：不再引 Dock 协调器，改引 `MFQuickReplyDockDemand.h`）。评估与拆分建议见 [2026-11-25 审查](AUDIT-2026-11-25-ARCHITECTURE-REVIEW.md) §6、§10。

## 11. 生产包里的诊断与取证代码

产品源文件按实际用途分三类（详见审查 D5 / D12；三类取证的 `start` 与调用点都先查 `MFVerboseLoggingEnabled()`，2026-10-19 逐一核对）。2026-10-22 按 D5 把第一类 11 个名字误导的生产组件改了名（旧名 → 新名的映射见审查后记），名字仍带 Probe / Diagnostic 的只剩真正的取证与诊断服务文件：30 个、4,246 行：

| 类别 | 文件 | 运行条件 |
| --- | --- | --- |
| 生产组件（2026-10-22 起按职责命名） | `MFWeChatSessionInventory`（微信会话清单）、`MFWeChatUnreadEvents`（未读）、`MFWeChatQuickReplyEntry`（微信入口）、`MF{QQ,WeChat}NotificationServiceIdentity` 与 `MFQQNotificationServiceProtobuf`（通知扩展写信封）、`MFNotificationIdentityCandidates`（三平台通知对象图遍历）、`MFQuickReplyRuntimeValues`、`MFQQRemoteNotificationRoute` 的基础路由 hook（QQ 单聊激活经它调用）、`MFSmallWindowSurfaceReader`、`MFExternalApplicationRouter`（应用打开路由入口） | 常开 |
| 开发期取证，受详细日志开关控制 | `MFPlatformConversationABIDiagnosticProbe`、`MFSceneOrientationSystemObserver` 的取证读取（428）；`MFSceneOrientationAuthorityProbe`（含 3 个系统方向 hook）、`MFSceneLaunchLayoutContextProbe`、`MFSystemPresentationDiagnostics`（启动快照）、`MFAppLifecycleDiagnostics`（App 内 4 个 hook 与 IPC 6 脉冲）、`MFQQRemoteNotificationRoute` 的两个取证 hook 与调用记录（431） | 详细诊断日志打开时（App 内的需重开 App） |
| 诊断服务本身 | `Runtime/Diagnostics/*`、`Diagnostics/` | 设置页开始采集时 |
