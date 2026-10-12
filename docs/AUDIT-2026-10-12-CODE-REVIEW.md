# 2026-10-12 代码审查：架构、重复逻辑、业务偏差与解耦

日期：2026-10-12。对象：工作树（与 `0.8.8-353` 包 source SHA-256 `200b029acf78…` 一致，HEAD `24d9935`，另有 136 处未提交改动）。本轮只读代码并重写文档，没有改生产源码、没有构建、安装或提交。

## 1. 结论

1. **功能链路是真实可用的**：SpringBoard 托管真实 Scene、三平台原生会话入口、通知弹幕、相机 / 键盘配合、独立诊断服务，都能从 `%ctor` 一路追到具体实现。旧文档对“有哪些能力”的描述大体没错，问题在于几乎不描述代码本身（类、流程、端口、持久化），且含若干与代码不符的具体数字和行号。
2. **解耦的主要阻力不是目录，而是三个“万能对象”**：`MFSmallWindowService`（一个类同时扮演根编排和每个 bundle 的 worker，20 个 `.inc` 共 14,386 行）、`MFPlatformQuickReplyRuntime`（QQ 与抖音共用一个类，158 个属性）、`MFSmallWindowEnvironment`（SpringBoard 私有 API、偏好读写、系统遮挡状态混在一起，被 SmallWindow 各层约 20 处引用）。
3. **重复逻辑集中在“私有 ABI 安全调用”和“平台成对实现”**：libSandy 加载写了 4 遍，安全 getter 39 个定义分散在 22 个文件，QQ / 微信通知身份的 Material 与 Envelope 相似度 86% / 77%，`SBMainWorkspace` 三个打开入口被两个模块各 hook 一次。
4. **有几处实现与业务预期不一致**，最值得先处理的是：相机资格 hook 对系统内每个相机客户端都做同步 IPC（影响所有 App，不只是小窗）；“重置所有设置”提示会清除诊断记录，实际不删除诊断服务报告；抖音会话的原始标识、昵称、头像由 SpringBoard 明文落盘，与 QQ / 微信的假名化隐私设计不一致；弹幕不可点击，`RequestSourceBarrage` 已定义却从未接入；弹幕直接显示通知正文，不看系统“显示预览”设置，也不在录屏 / 投屏时隐藏。
5. **测试对重构不友好**：286 个 shell 测试中约 111 个只是对源码文本做 grep / sed，49 个未被 `tests/run.sh` 调用，9 个依赖已不存在的历史 deb。先把测试改成行为测试，才能安全拆分上述万能对象。

## 2. 方法

- 统计：解析 `Makefile` / `prefs/Makefile` / `Diagnostics/Makefile` 得出编译集合；对编译集合做引号 import 依赖统计；10 行归一化窗口做跨文件重复检测；成对文件用 `difflib` 计算相似度（平台名归一化后）。
- 人工阅读：`Tweak.xm`、Runtime 全部、Barrage 全部、QuickReply 的 Platform / Transport / Runtime / Dock / Store / Preferences、SmallWindow Service 本体及 Router / Worker / Execution / Registry / Coordinator 头文件、OpenPipeline / Close / Reporting / Diagnostics 切片、通知开窗控制器、设置页、诊断服务。
- 未做：设备运行、构建、逐行审阅 `MFIOS17SceneSessionProvider`（7,398 行）与 `MFSceneOwnerHandoffController`（5,515 行）的全部分支。

## 3. 文档与代码不符

| # | 旧文档说法 | 代码事实 |
| --- | --- | --- |
| M1 | ARCHITECTURE / ARCH353：`Tweak.xm:262–397` 为分派顺序 | `Tweak.xm` 只有 367 行，`%ctor` 位于 262–367 |
| M2 | QuickReply README：“runtime 包含 8 个 `.inc`，合计 7,519 行” | 7,519 是 `MFPlatformQuickReplyRuntime.m`（2,355）加 8 个 `.inc`（5,164）的合计，原句易读成 `.inc` 自身行数；目录里还有第 9 个未被 include 的 `MFQQAvatarViewControlledSpike.inc`（492 行）未被提及 |
| M3 | 只描述 Router / Worker / Context 的分层 | 实际还有关键事实：worker 其实是 `MFSmallWindowService` 的第二种实例（`initWorkerWithBundleIdentifier`，`routerMode = NO`），Router 本身无行为，只是属性容器 |
| M4 | 通用 IPC 只按 message ID 分域 | 全局 IPC 服务由 `MFBarrageEventBridge startSpringBoardServer` 启动；`MeiFlow` libSandy profile 对 `*` 开放 mach-lookup |
| M5 | `MFExternalApplicationDiagnostics` 被当作诊断 | 它承载生产路由：hook `_executeApplicationTransitionRequest:` 并交给 `MFNativeApplicationRouter`；与 `MFWorkspaceRouteObserver` 重复 hook 同三个打开入口 |
| M6 | 非生产源码 21 文件 / 12,742 行 | 数字正确，但遗漏“编译了却无调用方”的 `MFQQHighLevelRouteMetadataProbe.m`、`MFQQHighLevelRoutePassiveProbe.m`（共 510 行） |
| M7 | Barrage 来源名单不限制小窗 | 正确；但未提及弹幕覆盖层 `userInteractionEnabled = NO`，弹幕不能点击打开小窗 |
| M8 | 设置项未成文 | `Tweak.xm` 还读取 `BarrageMaximumCharacters`、`BarrageMaximumWidthRatio`、`BarrageDisplayFormat`，设置页没有对应入口 |
| M9 | 版本身份只写 `0.8.8-353` | `MFVersion.h` 另有 `0.8.8` / build `808` / schema `68`；`MFMeiFlowBuild` 无人使用，设置页诊断提示里硬编码“schema 68” |
| M10 | 重置说明（设置页弹窗）：清除“诊断记录” | `MFFactoryResetOwnedContainerPaths` 与偏好清理都不包含 `/var/mobile/Library/Logs/MeiFlowDiagnostics`，诊断服务报告保留 |
| M11 | SmallWindow README：Interaction 只是入口与手势 | 还包含微信 / QQ / 抖音通知身份解析（`MFNotificationSmallWindowController`、`MFWeChatNotificationIdentityProbe`） |
| M12 | 文档以候选版本、验证层级为主 | 缺少类关系、打开流程、端口表、持久化位置、设置键表；本次已补入 [ARCHITECTURE](ARCHITECTURE.md) 与 [BUSINESS-CONTRACTS](BUSINESS-CONTRACTS.md) |

## 4. 死代码与无效配置

| 类别 | 内容 | 建议 |
| --- | --- | --- |
| 未编译源文件 | QuickReply 20 个（旧 `MFQuickReplyTransport.m` 2,272 行、`MFWeChatConversationAdapter.m` 2,179 行及各类 Passive / Metadata 探针）+ `prefs/MFQuickReplyBlacklistController.m`，共 12,742 行 | 移入 `Archive/`（或只保留在 git 历史），同步删除引用它们的旧测试 |
| 未 include 的切片 | `QuickReply/MFQQAvatarViewControlledSpike.inc` | 同上 |
| 编译但不可达 | `MFQQHighLevelRouteMetadataProbe.m`、`MFQQHighLevelRoutePassiveProbe.m` | 从 `Makefile` 移除 |
| 生产包内的开发采样 | `MFNormalAppLaunchObserver`（60 秒、50 ms 采样，报告写到 `/var/mobile` 根目录）；设置页 `captureNormalApplicationLaunchObservation` 无 `Root.plist` 入口 | 改为调试构建开关或删除 |
| 多余安装物 | `MeiFlowQuickReply.plist`（旧端口 profile） | 从 `layout` 删除 |
| 只写不读 | `camera-state.plist`（读路径走 IPC）、`activationCount`（App 计算 → 传输 → Store 落盘，但排序策略明确不用它）、`MFMeiFlowBuild` | 删除，或者明确用途 |
| 无 UI 的设置键 | `BarrageMaximumCharacters`、`BarrageMaximumWidthRatio`、`BarrageDisplayFormat` | 要么加入设置页，要么改为常量 |
| 未使用枚举 | `MFSmallWindowRequestSourceBarrage` | 见 B4：接入弹幕点击，或删除 |

## 5. 解耦核对

### D1 `MFSmallWindowService` 一类两角【高】

根实例（`sharedService`，`routerMode = YES`）负责跨 bundle 编排；每个 bundle 又创建一个同类实例作为 worker 外观（`initWorkerWithBundleIdentifier:`），由 `MFSmallWindowWorker.serviceFacade` 持有。20 个 `.inc` 的方法对两种实例都可见，靠 58 处 `routerMode` 判断分流；`MFSmallWindowService.m` 中 100 余个 getter / setter 只是把属性转发到 `MFSmallWindowRouter`（部分 setter 故意为空实现，`workersByBundle` getter 每次调用都新建一个 `MFSmallWindowFacadeLookup` 字典视图）。结果是：

- Router（60 个属性、`NSMutableDictionary` / `NSMutableArray` 公开）没有行为，状态集中但写权限完全开放；
- 同一组引用存三份：`SessionRecord.coordinator/presenter/sessionContext`（`id` 类型）、`Worker.coordinator/presenter`（转发到 Context）、`Context.coordinator/presenter`；
- `callbackGeneration` 在 Worker 与 Context 各维护一份并同时递增；
- Dock 绑定逻辑在 `MFSmallWindowService replacePresenterDirect:inContext:` 回退分支与 `MFSmallWindowWorkerExecution replacePresenter:inContext:reason:` 中逐行重复。

### D2 `MFSmallWindowEnvironment` 是隐形的“系统层”【高】

它位于 `Service/`，却提供前台 App 解析、主显示方向、Workspace 打开 / 回桌面、系统手势注册、Switcher / 锁屏遮挡判定、应用图标、偏好读写和几何偏好键。Scene（10 处）、Interaction（7 处）、Presentation（2 处）、Core（`SessionContext.h`）都 import 它，造成“下层依赖 Service”。拆成三块即可理顺方向：`SBSystemAdapter`（私有 API）、`MFPreferences`（全部偏好键与读写）、`MFSystemOverlayState`（锁屏 / Switcher / 遮挡）。

### D3 SmallWindow 与 QuickReply 互相渗透【中】

- `SmallWindow/Interaction/MFNotificationSmallWindowController` 内含三平台分支：微信 / QQ 注册身份挑战、抖音按 thread id 查 handle、BBServer 新通知的未读标记；`MFWeChatNotificationIdentityProbe` 也放在 SmallWindow。
- Service 的 Router / NotificationOutcome 切片直接调用 `MFPlatformQuickReplyTransport` 的挑战与激活 API；Service 与 WorkerExecution 直接调用 `MFQuickSessionDockCoordinator`。
- 反向：`MFQuickSessionDockView` import `MFSmallWindowAccessoryLayout.h`。

已有良好接缝 `MFQuickSessionDockHosting`（Dock 只依赖协议）。建议同样为通知会话定义 `MFConversationRouting` 协议（`resolveNotification: → conversationToken`、`activateConversation:afterWindowCommit:`），由 QuickReply 实现，SmallWindow 只依赖协议。

### D4 Runtime IPC 单体与命名错位【中】

`MFInterprocessBridgeCore.m`（1,709 行、约 60 个静态全局）承载弹幕、前台状态、内容布局、键盘、相机、诊断脉冲；`MFSceneStateBridge` / `MFKeyboardStateBridge` 只是 40–60 行的转发，并且把同一通知字符串再定义成另一个常量名（如 `MFSceneStateDidChangeNotification` 与 `MFInterprocessForegroundStateDidChangeNotification`）。全局服务的启动挂在 `MFBarrageEventBridge` 上。建议：Core 只保留端口、编解码、libSandy 与重试；各消息域以 handler 注册（`registerHandler:forMessageID:`），SpringBoard 端由 `MFRuntimeServer start` 统一启动。

### D5 文件名与职责不符【低，但影响阅读】

| 文件 | 名字暗示 | 实际 |
| --- | --- | --- |
| `Runtime/MFExternalApplicationDiagnostics.m` | 诊断 | 生产路由 hook |
| `Barrage/MFAppSceneStatePublisher.m` | 弹幕 | App → SpringBoard 的 Scene / 几何上报，供小窗使用 |
| `Service+Reporting.inc` | 报告 | 含键盘外置状态计算 `reconcileKeyboardExternalizationStateForReason:` |
| `Service+Diagnostics.inc` | 诊断 | 含相机资格发布 `reconcileCameraAccessScope` |
| `prefs/MFQQBlacklistLivePreviewClient.m`、`QuickReply/MFQQBlacklistLivePreview.m` | 只服务 QQ | 同时服务微信 |
| `Runtime/Diagnostics/` | Runtime 一部分 | 主要编进设置页与诊断服务 |

### D6 QuickReply 平台适配器名不副实【中】

`MFQuickReplyPlatformAdapter` 协议只有 `start`；QQ 与抖音没有各自的适配器类，而是同一个 `MFPlatformQuickReplyRuntime` 加 8 个 `.inc`，属性 158 个（`qq*`、`douyin*` 混排），`HookCoordinator` 内也按平台分支。Transport 同时维护旧 records 协议（抖音）和 live-v2（QQ / 微信），偏好也分为 handle 版（`MFQuickReplyDockPreferences`）与假名版（`MFQuickReplyPseudonymPreferences`）。

### D7 字符串常量无中心定义【低】

约 80 个不同的 `com.xcode.meiflow…` 字面量散落各处；三平台 bundle id 在 20 个文件里硬编码；偏好域 `com.xcode.meiflow` 在 8 个文件里各写一遍；部分控制流靠比较 reason 字符串（如 `[reason isEqualToString:@"preference-disabled"]` 决定是否关闭全部窗口），待处理队列用无类型 `NSDictionary`。

### 现有可保留的良好设计

`MFQuickSessionDockHosting`、`MFSceneSessionProviding`、`MFSmallWindowPresenting`、`MFNativeApplicationHosting` 四个协议接缝；Geometry 与 Core 中大量纯 C 策略（可直接单测）；SessionRegistry 的“先出计划、后提交”模式；每平台独立端口与 processGeneration / nonce / TTL / ACK 的传输合同；诊断服务独立进程。

## 6. 重复逻辑

| # | 重复点 | 位置 | 处理 |
| --- | --- | --- | --- |
| R1 | libSandy `dlopen` + `libSandy_applyProfile` | `MFInterprocessBridgeCore`、`MFPlatformQuickReplyTransport`、`prefs/MFQQBlacklistLivePreviewClient`、`prefs/MFDiagnosticClientTransport`（旧 Transport 第 5 份） | 抽 `MFSandboxProfile.h`：按 profile 名缓存结果 |
| R2 | 私有方法安全调用（类型编码校验 + `objc_msgSend`） | 39 个 `*Getter` / `*ObjectByCallingSelector` 定义分布在 22 个文件 | 抽 `MFPrivateABI.h`：`MFObjectGetter`、`MFBoolGetter`、`MFIntegerGetter`、`MFHookMethod(cls, sel, types, imp, &orig)` |
| R3 | hook 安装与签名校验 | 15 个编译文件各自安装 hook 并手写类型编码比对（其中 9 个自行 `extern` 声明 `MSHookMessageEx`） | 并入 R2 的 `MFHookMethod` |
| R4 | QQ / 微信通知身份 | Material 86%、Envelope 77%、ActivationPolicy 59%、DisplayCapabilityRegistry 52%、StableSessionPseudonym 52% | 公共部分做成按平台参数化的实现，平台差异只保留 selector / 字段表 |
| R5 | `SBMainWorkspace` 三个打开应用入口 | `MFExternalApplicationDiagnostics` 与 `MFWorkspaceRouteObserver` 各 hook 一次 | 一处 hook，多处订阅 |
| R6 | Dock 投影（黑名单 → 1 固定 → 原生顺序 → 去重） | `MFQuickReplyProjectTransportDockItems` 与 `MFQuickReplyProjectPseudonymousLiveDockItems` | 一个函数 + key 提取器 |
| R7 | 固定 / 黑名单偏好 | `MFQuickReplyDockPreferences`（handle）与 `MFQuickReplyPseudonymPreferences` | 抖音迁移到假名后只保留一套 |
| R8 | LaunchServices 查询（`dlopen MobileCoreServices` + `LSApplicationProxy`） | `MFSmallWindowEnvironment`、`MFSmallWindowInstalledOrientationPolicy`、`MFSmallWindowQuickItemProvider` | 合并到 `SBSystemAdapter` |
| R9 | 前台 Scene / 窗口选择 | `MFSceneHostSelection`、`MFForegroundBarrageClient` 的 `MFHasActiveForegroundWindowScene`、`MFAppSceneStatePublisher` 的宿主窗口、QQ passive chooser、GlobalDock | 统一候选枚举，平台只加额外约束（保留 GlobalDock 的 tab / navigation 校验） |
| R10 | 系统手势断言与触点跟踪 | `MFFullscreenShrinkGestureRecognizer` / `MFSystemCornerPanGestureRecognizer` / `MFSystemMiniGestureRecognizer` 两两共享 175–217 行 | 抽公共基类（`MFSystemGestureABI.h` 已有一部分） |
| R11 | 冷 / 热 bootstrap 交接轮询、取消、失败 | `Service+BootstrapHandoff.inc` 与 `Service+ColdBootstrapHandoff.inc`（25 个相同 10 行窗口） | 抽共用的“轮询-截止-取消”骨架 |
| R12 | Dock 绑定 | `Service replacePresenterDirect:` 与 `WorkerExecution replacePresenter:` | 只保留 Execution 版本 |
| R13 | 版本身份 | `MFVersion.h` 与生成的 `MFBuildIdentity.generated.h` | 报告统一用生成身份 |

## 7. 业务设计偏差

### B1 相机资格检查对全系统相机客户端做同步 IPC【高】

`MFCameraDaemon.m` 替换 `hasBackgroundCameraAccess`，每次调用都执行 `MFCameraAccessState readState` → `copyCameraAccessStateForClient`：重新确认 libSandy、创建远端端口、同步请求（发送 / 接收超时各 0.1 秒），并打印 5 条 NSLog。这个方法被 `mediaserverd` 为所有使用相机的 App 调用，所以即使没有任何小窗，相机启动也承担 IPC 往返；SpringBoard 主线程繁忙时最坏每次增加约 200 ms。
建议：`mediaserverd` 侧缓存 scope，SpringBoard 发布时用 Darwin 通知使缓存失效；只有当调用方 bundle 出现在缓存中时才需要进一步确认；热路径日志改为去重计数。

### B2 “重置所有设置”的说明与实际清理范围不一致【中】

弹窗写“清除……诊断记录”，实际清理偏好、Store、QuickReply 诊断目录和 production-report，但不清理诊断服务的 `Logs/MeiFlowDiagnostics`。另外三平台 App 收到重置通知会 `_exit(0)`，弹窗已提示“需要重新打开”，但没说明正在使用的 App 会被立即结束。建议：要么在重置中通知诊断服务删除全部报告，要么把文案改成“不包括诊断报告”；把“会立即结束微信 / QQ / 抖音”写进确认文案。

### B3 抖音与 QQ / 微信的隐私模型不一致【中】

QQ / 微信走 live-v2：SpringBoard 只拿假名和当前代 handle，不持久化原始账号标识。抖音仍走旧 records 协议：`MFPlatformQuickReplyRuntime publishSessions` 发送原始 `identity`、昵称和头像字节，SpringBoard 用 `MFQuickReplySpringBoardStore` 明文写入 `sessions-douyin-v1.plist`，设置页再直接读这个文件。这同时是 D6 / R7 重复的根源。建议抖音迁移到 live-v2 + 假名，Store 退役。

### B4 弹幕不可交互，与“Flyme 式弹幕通知”的预期不符【中，产品决策】

`MFBarrageController` 覆盖层 `userInteractionEnabled = NO`，点击弹幕不会有任何反应；`MFSmallWindowRequestSourceBarrage` 已定义但从未使用。Flyme 的弹幕通知典型交互是点按以小窗打开对应会话。基础设施已齐（通知身份挑战、小窗开窗、会话激活）。建议作为功能补齐：弹幕点击 → SpringBoard 复用通知下拉开窗路径。若有意保持不可点，删除枚举并在业务合同中写明。

### B4b 弹幕不检查系统“显示预览”与录屏状态【中，隐私】

`MFLogBulletin` 直接取 `bulletin.title` / `bulletin.message` 拼进弹幕；代码里没有读取系统通知“显示预览”设置，也没有在 `UIScreen.isCaptured`（录屏、投屏、直播）时抑制。弹幕只在全屏横屏 App（游戏、视频）里出现，恰好是录屏 / 直播最常见的场景，聊天内容可能被录进视频。建议：遵循系统预览设置（隐藏预览时只显示“微信 · 新消息”），客户端在 `isCaptured` 时不绘制或只显示 App 名，并在设置页给出“弹幕显示内容”选项（`BarrageDisplayFormat` 已有 `message-only` / `sender-message` / 默认三种格式，只是没有界面）。

### B5 诊断采集无上限且服务常驻 root【中】

产品原则是“无时长 / 字节 / 数量配额、不自动删除”。但采集对象是全部进程统一日志，用户忘关开关时会持续占用存储与电量；`meiflow-diagnostics` 以 root `KeepAlive` 常驻，即使从未开启采集。建议保留“不截断已采集内容”的原则，同时增加：采集超过 N 小时或 N GB 时在设置页和通知中提醒并允许一键停止；未开启采集时服务可按需启动（launchd `MachServices` 按端口激活）。

### B6 Dock 只允许 1 个固定项、activationCount 无用【低，产品决策】

`MFQuickReplyDockMaximumPinnedSlotCount = 1`。Dock 可见位 5 个，常用联系人多于 1 个时只能靠原生顺序。若坚持只按原生顺序，应删除 activationCount 全链路；若希望更贴近使用习惯，可以开放 2–3 个固定位（投影函数已支持“固定项置顶 + 其余保持原生顺序”，改上限即可）。

### B7 横屏位置恢复由设置进程直接改 SpringBoard 正在使用的键【低】

`MFResetLandscapeHorizontalPosition` 在设置进程里删除 `SmallWindowGeometry.*` 横向键，并要求用户“先关闭所有小窗”，但代码不检查。若窗口仍在，SpringBoard 下次持久化会把旧值写回。建议改为发命令给 SpringBoard，由 SmallWindowService 在无浮窗时执行或立即作用于当前窗口。

### B8 每条通知都同步读取偏好【低】

`Tweak.xm` 的 `MFBarrageConfigurationSnapshot` 对每条来自 4 个来源的通知都执行 `CFPreferencesAppSynchronize` 并读 7 个键。偏好变化本来就有 `preferences.changed` 通知，应缓存并在通知到达时刷新。

### B9 功能关闭时 App 内 hook 仍全部安装【低】

“下沉键盘”默认关闭，但每个第三方 UIKit App 都会安装 `UITextEffectsWindow` / `UIWindowScene _referenceBounds` / `_UIRemoteKeyboards` hooks；弹幕客户端也在每个非 Apple App 启动。成本不大，但在 17.1.1 之外不可能放开，且增加与其他插件冲突的面。可在 App 启动时读偏好决定是否安装，并在开关变化时提示“对新启动的 App 生效”。

### B10 日志量【低】

主 dylib 中有 678 处 `NSLog`（SmallWindow 346、QuickReply 244），包括相机、键盘、手势热路径；没有级别与开关。建议统一到 `os_log`（按模块分类，debug 级别默认不落盘），保留诊断服务采集所需的关键事件。

## 8. 优化方案（按风险从低到高）

### 阶段 0：清理，零行为变化（1–2 天）

1. 删除或归档 §4 列出的死代码、旧 profile、无入口的设置方法、不可达探针。
2. 新建 `Runtime/MFConstants.h`：偏好域、所有端口 / Darwin 名称、三平台 bundle id、偏好键；替换散落字面量。
3. 合并 R1（`MFSandboxProfile`）、R2 / R3（`MFPrivateABI`）、R12、R13。
4. 修 B2 文案、B8 偏好缓存、B1 的日志去重（缓存逻辑放阶段 1）。

验收：`tests/run.sh` 全绿；打包后 `nm` 对比只少了被删除的符号。

### 阶段 1：测试改造与热路径修复（约 1 周）

1. 删除 9 个依赖已不存在 deb 的测试，处理 49 个孤立测试（接入 `run.sh` 或删除）。
2. 把 grep 源码文本的测试逐步替换为编译真实代码的行为测试，优先覆盖 SessionRegistry、OpenRoutePolicy、SurfaceLease、Dock 投影、Transport 编解码——它们已经是纯函数或可独立编译。
3. B1 相机 scope 缓存 + 失效通知。
4. B4b 弹幕隐私：遵循系统预览设置、录屏时抑制、开放显示格式设置。

### 阶段 2：拆开万能对象（2–3 周，分多个包）

1. **SmallWindow worker 独立成类**：新建 `MFSmallWindowBundleSession`（承接 worker 模式的 OpenPipeline、SurfaceReadiness、各 Handoff、Close、OpenFailure），`MFSmallWindowService` 只保留根编排；删除 `routerMode` 与 `serviceFacade`、`MFSmallWindowFacadeLookup`。每迁一类事务出一个包，按 Mini↔Lightweight、全屏交接、普通关闭三条回归路径验收。
2. **Router 改为带行为的命令接口**：`enqueueOpen:`、`takeRetainedTaskForBundle:expectedScene:`、`beginTransition:` 等，外部只读快照；SessionRecord 只存 bundle 身份与角色，不再持有 coordinator / presenter。
3. **拆 `MFSmallWindowEnvironment`**（D2），先移动函数不改逻辑。

### 阶段 3：QuickReply 平台化（2 周）

1. 新增 `MFConversationRouting` 协议，把 `MFNotificationSmallWindowController` 的平台分支与 `MFWeChatNotificationIdentityProbe` 移回 QuickReply（D3）。
2. `MFPlatformQuickReplyRuntime` 拆为 `MFQQQuickReplyAdapter` 与 `MFDouyinQuickReplyAdapter`，共享部分（头像队列、未读管线、激活管线）做成组合对象而非 `.inc`。
3. 抖音迁到 live-v2 + 假名（B3），随后删除旧 records 协议、`MFQuickReplySpringBoardStore`、handle 版偏好（R6、R7）。
4. 合并 QQ / 微信通知身份公共实现（R4）。

### 阶段 4：产品补齐（按需求排期）

弹幕点击开窗（B4）、诊断提醒与按需启动（B5）、固定位数量（B6）、横屏位置恢复走 SpringBoard（B7）、按开关安装 App 内 hooks（B9）、`os_log`（B10）。

## 9. 不建议做的事

- 不要把三平台原生 ABI 合并成一个“通用会话状态机”；共享的是传输、假名、投影、身份信封这些值层面的东西。
- 不要把 Mini ↔ Lightweight、全屏交接、普通关闭合并成一个事务；它们的 Scene 所有权不同。
- 不要在拆 Service 的同一个包里修改全屏视觉时序。
- 不要只是把 `.inc` 改名或搬目录；依赖方向和写权限不变，解耦就没有发生。

## 10. 可复核的命令

```sh
python3 tools/audit_current_architecture.py          # 编译集合、闭包、非生产文件
grep -c routerMode SmallWindow/Service/*.inc SmallWindow/Service/MFSmallWindowService.m
grep -rn 'libSandy_applyProfile' Runtime QuickReply prefs
grep -rn '_handleOpenApplicationRequest' Runtime SmallWindow
grep -n 'readState\|copyCameraAccessStateForClient' Runtime/MFCameraDaemon.m Runtime/MFCameraAccessState.m
grep -n 'userInteractionEnabled' Barrage/MFBarrageController.m
grep -n 'OwnedContainerPaths' -A5 Runtime/MFFactoryReset.m
```

## 11. 执行记录（2026-10-12，阶段 0）

本节记录按 §8 阶段 0 实际完成的改动。环境限制：本轮改动所在机器没有 Xcode / Theos / iOS SDK，**未构建、未运行 `tests/run.sh`**。验证方式是：在 Linux 上对改动前后两份代码跑可运行的 shell 测试做差分（改动前 90 个通过的测试，除被删除的 3 个外全部仍通过，没有新增失败），并用 clang + GNUstep 头对每个改动文件做语法差分（没有新增编译错误）。上线前必须在 Mac 上跑 `sh tests/run.sh` 与 `sh build.sh`。

### 已删除（共 91 个文件）

| 类别 | 内容 |
| --- | --- |
| 未编译源文件 | QuickReply 20 个 `.m/.c` 及其头文件、`MFConversationPlatformAdapter.h`、`prefs/MFQuickReplyBlacklistController.{h,m}` |
| 未被 include 的切片 | `QuickReply/MFQQAvatarViewControlledSpike.inc` |
| 编译但无调用方 | `MFQQHighLevelRouteMetadataProbe`、`MFQQHighLevelRoutePassiveProbe`（同时移出 `Makefile`） |
| 生产包内开发采样 | `MFNormalAppLaunchObserver`（`Makefile`、`Tweak.xm` 启动、设置页无入口方法 `captureNormalApplicationLaunchObservation` 一并删除；重置仍清理历史报告文件） |
| 旧安装物 | `layout/Library/libSandy/MeiFlowQuickReply.plist` |
| 无用常量 | `MFVersion.h` 的 `MFMeiFlowBuild` |
| 测试 | 只测上述死代码的 31 个测试文件，以及依赖已不存在的 213–221 历史 deb 的 9 个测试（共 40 个） |

生产代码删除 51 个文件、15,347 行；测试删除 40 个文件、6,297 行。

### 已调整的保留测试

- `run.sh`、`MFDockHostIntentTests`、`MFLegacyPublicationReplayTests`、`MFLiveUnreadAuthorityTests`、`MFNotificationChallengeLifetimeTests`、`MFPlatformIntentAdmissionTests`：链接清单去掉旧 `MFQuickReplyTransport.m`（这些测试并不引用其符号）。
- `MFQuickReplyTransportBoundaryTests.m`：删除只针对旧 WeChat 传输的部分，平台传输的全部用例保持逐字不变。
- `MFQuickReplyIntegrationSourceTests.sh`：删除针对已删文件的 154 条文本断言与空循环，其余断言不变。
- `MFPlatformQuickReplyProductionSourceTests.sh`：旧 profile 改为“必须不存在”；bundle id 与 libSandy 符号改为检查 `MFConstants.h` / `MFSandboxProfile.h` 及其使用点。
- `MFQQDirectNativeRouteReturn223SourceTests.sh`、`MFQuickSessionDockSourceTests.sh`：去掉对已删文件的检查；Dock 投影顺序断言改为匹配新的公共函数。

### 已合并的公共底层工具

| 工具 | 合并前 | 合并后 |
| --- | --- | --- |
| `Runtime/MFSandboxProfile.h` | libSandy 加载 4 份（全局 IPC、平台传输、设置页黑名单预览、设置页诊断） | 一份 header-only 实现：统一候选路径（PreferenceBundles 推导的 jbroot、上两级目录、/var/jb、/usr/lib）与 `libSandy_applyProfile` 调用；各调用方保留自己的“已应用 / 进行中”状态，且仍在自身锁外调用 |
| `Runtime/MFConstants.h` | 三平台 bundle id、偏好域、偏好变更通知、5 个 IPC 端口、5 个 libSandy profile 名、5 个 IPC 内部通知名分散在 15 个文件 | 一处定义；15 个文件的文件级常量改为引用宏（`MF_NS(...)` / `CFSTR(...)`），本地常量名不变 |
| Dock 投影 | 两个投影函数各自实现“固定项置顶 + 其余保持原生顺序” | 抽出 `MFQuickReplyPromotePinnedItem`，两个公开函数的过滤规则与签名不变 |

### 本轮刻意没有做的（及原因）

- **私有方法安全 getter（R2）**：43 个定义中只有 5 个逐字相同，其余语义（签名校验、返回类型）各不相同，合并等于重新设计；多个测试按函数名抽取这些函数体编进夹具，没有 Mac 测试环境时改动风险高。放到 P2 测试改造之后。
- **hook 安装工具（R3）**：同上，且测试按文本校验各文件的 hook 签名写法。
- **Dock 绑定重复（R12）**：Service 的回退分支被 `MFSmallWindowDockHostingTests` 抽取执行；该分支会随 P3 拆分 worker 自然消失，届时一起删除。
- **QQ / 微信身份实现合并（R4）、抖音协议迁移（B3）、`activationCount` 删除**：涉及跨进程协议与持久化格式，归入 P4。
- 文件内部（函数体内）的 bundle id 字面量：仍有约 20 处，未改，避免触动被测试抽取的函数体；后续随各模块重构逐步替换。
