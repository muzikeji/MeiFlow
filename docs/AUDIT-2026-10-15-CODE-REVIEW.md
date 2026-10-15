# 2026-10-15 代码审查：架构、实现、重复逻辑、业务偏差与解耦

日期：2026-10-15。基线：`claude/m0-stage0` 提交 `7f9e8e8`（`control` = `0.8.8-391`）。上一轮文档（2026-10-12）描述的是 `0.8.8-353`，其后 38 个候选（354–391）只更新了 Barrage、prefs 两份模块 README。

第 1–11 节的结论与数字以 391 为准。审查结束后，另一会话把 392–402 提交为 `7a76856`，本次文档 / 测试整理在其上提交为 `0.8.8-403`；它们带来的变化与重新统计的数字见 §12，现行的 ARCHITECTURE / BUSINESS-CONTRACTS / BASELINE 已按 403 更新。

验证状态：清理前、清理后各跑一次完整 `sh tests/run.sh`，均退出 0。本机没有 `theos-roothide`，**未构建、未安装、未真机验证**。本文中“仍成立”的结论都来自源码阅读与可复算的统计。

## 1. 结论

1. **产品链路真实、可追踪**：四个交付物（主 dylib、相机 dylib、设置 bundle、root 诊断服务）由 `Tweak.xm` 的 `%ctor` 和两个 constructor 分派；小窗、会话 Dock、通知下拉开窗、通知弹幕、相机、下沉键盘都能从入口追到实现。功能方向与产品目标一致。
2. **文档已整体落后一个阶段**：根 README、`ARCHITECTURE`、`BASELINE`、`DEVELOPMENT` 仍以 353 为“当前包”；354–391 新增的 Full → Mini 连续卡片（6 个新组件）、弹幕 SpringBoard 合成 / 洪峰合并 / 隐私、设置页六组结构，在架构文档中完全没有出现。`CONSTRAINTS` 把 331 的历史动画记录称为“当前动画合同”。本次已全部按代码重写（第 10 节）。
3. **解耦阻力没有减少，反而略有增加**：`MFSmallWindowService`（一类两角，59 处 `routerMode` 分支，本体 + 20 个 `.inc` = 14,644 行）、`MFPlatformQuickReplyRuntime`（QQ + 抖音共用，158 个属性）、`MFSmallWindowEnvironment`（被 SmallWindow 下层 21 个文件 import）三个结构问题都还在；新增的 Full → Mini 组件又直接依赖 Environment，Presentation → Service 的依赖从 2 处增至 4 处。
4. **新出现的结构问题**：弹幕的 SpringBoard 业务管线（section 预览私有 ABI、合成、洪峰汇总发布）直接写在 `Tweak.xm`（540 行）；Full → Mini 组件分散在 Core / Presentation / Interaction 三个目录，`Makefile` 的分组与目录不一致；全屏缩小请求复用 `EdgeGesture` 来源并用无类型字典携带 `routeKind`。
5. **重复逻辑集中在三类**：QQ / 微信成对实现（通知身份 Envelope 131 个、Material 116 个相同 8 行窗口）、私有 ABI 安全调用（33 个各自命名的 getter 定义、16 个文件各自安装 hook）、SmallWindow 内部的成对事务（冷 / 热 Bootstrap 交接 38 个相同窗口、三个系统手势识别器两两 14–17 个）。弹幕新增了 App 端旧合成路径与 SpringBoard 合成的重复。
6. **业务偏差**：上一轮的 B4b（弹幕隐私）、B8（弹幕偏好缓存）已解决；B1（相机同步 IPC）、B2（重置文案与范围）、B3（抖音明文落盘）、B5（诊断服务常驻 root）、B6（activationCount 全链路无用）、B7（横屏位置恢复越权）、B9（App 内 hook 无条件安装）、B10（日志量，主 dylib 现 691 处 `NSLog`）仍成立。新增：全屏缩小手势没有开关；每条 QQ / 微信通知都会遍历通知对象图、登记身份挑战并排队未读解析，App 未运行时在挑战有效期内反复重试，下拉同一条通知时还会再做一遍。
7. **测试体系对重构不友好**：清理后 244 个 shell 测试（不含 `run.sh`）中 67 个只做文本 grep；177 个编译真实代码的测试里有 101 个先用文本切片从生产源码里“抠”出函数体再编译——任何改名或移动都会让它们失败。本次删除 17 个失效测试与 5 个过期工具，接入 4 个通过但从未被执行的测试。

## 2. 方法

| 手段 | 内容 |
| --- | --- |
| 编译集合 | `python3 tools/audit_current_architecture.py`：解析三个 `Makefile`，求引号 include 闭包，列出产品目录内未进入闭包的源文件 |
| 依赖矩阵 | 解析全部引号 `#import/#include`，按模块（SmallWindow 按子目录）统计跨模块边 |
| 重复检测 | 去注释、去空白、把 WeChat/QQ/Douyin 归一为同一记号后，按 8 行有效代码滑动窗口做哈希，统计文件对共享窗口数 |
| 测试清点 | 从 `tests/run.sh` 出发求可达集，检查测试引用的仓库路径是否存在，逐个运行不可达脚本 |
| 人工阅读 | `Tweak.xm`、Runtime 全部、Barrage 全部、QuickReply 的 Transport / Dock / Store / Projection / Preferences 头文件与关键实现、SmallWindow 的 Service 本体与 Router / Lifecycle 切片、Router / Worker / Execution / Registry / Environment 头文件、Full → Mini 全部新组件头文件、通知开窗控制器、设置页 |
| 未做 | 逐行审阅 `MFIOS17SceneSessionProvider`（7,398 行）、`MFSmallWindowShellPresenter`（6,413 行）、`MFSceneOwnerHandoffController`（5,764 行）的全部分支；设备运行 |

## 3. 规模（391，可复算；403 见 §12）

| 指标 | 数值 |
| --- | ---: |
| `MeiFlow.dylib` / `MeiFlowCamera.dylib` / `MeiFlowPrefs` / `meiflow-diagnostics` 编译单元 | 170 / 5 / 13 / 5 |
| 四目标去重编译单元 | 183 |
| 引号 include 闭包 | 420 文件 / 111,401 行 |
| 产品目录内未进入闭包的 `.m/.c/.h/.inc` | 0 |
| `MFSmallWindowService` 本体 + 20 个 `.inc` | 14,644 行 |
| `NSLog`（主 dylib 编译单元 + `.inc` / 全部产品源码） | 691 / 702（全部产品源码按目录：SmallWindow 371、QuickReply 237、Runtime 72、Barrage 12、Tweak 10） |
| `tests/*.sh`（含 `run.sh`，清理后） | 245 |

## 4. 文档与代码不符（已在本次重写中修正）

| # | 旧文档说法 | 代码事实 |
| --- | --- | --- |
| M1 | 根 README / ARCHITECTURE / BASELINE：当前包 `0.8.8-353`，工作树等于 353 包 | `control` 为 `0.8.8-391`；HEAD `7f9e8e8` |
| M2 | ARCHITECTURE：主 dylib 164 个编译输入，Presentation 7 个文件 / 8,316 行 | 主 dylib 170 个；Presentation 组 12 个文件 / 10,801 行，其中 3 个文件实际位于 Core（`MFOpenTimeline`、`MFSmallWindowInteractiveShrink`）和 Interaction（`MFHomeGestureContinuation`） |
| M3 | ARCHITECTURE §6.4：手势只列识别器 | 全屏 → Mini 已是“一张连续卡片”管线：`MFFullscreenShrinkGestureRecognizer` → `beginFullscreenShrinkTakeoverForGesture:` → `MFSmallWindowInteractiveShrink`（手指路径模型、渲染服务器轨迹）→ `MFFullscreenShrinkTakeover`（冻结系统卡片的替身）→ `MFHomeGestureContinuation`（让 SpringBoard 自己的 Home 手势收尾）→ live 接手；浮窗 → 全屏另有 `MFFullscreenHandoffCurtain` |
| M4 | ARCHITECTURE §8 / BUSINESS §7：每条通知同步读取 7 个偏好，标题和正文经 IPC 下发 | `MFBarragePreferences` 缓存并在 `preferences.changed` 时重读；SpringBoard 用 `MFBarrageComposer` 合成一行 `displayLine` + `privateLine`，标题和正文不再离开 SpringBoard；`MFBarrageCoalescer` 2.5 秒洪峰合并 |
| M5 | BUSINESS §2：全屏缩 Mini 只在竖屏 | 识别器按物理显示坐标工作，375–386 起横屏全屏 App 也走同一路径 |
| M6 | ARCHITECTURE §9：根页“弹幕 4 项、小窗 3 个开关……” | 根页六组（弹幕通知 / 小窗 / 头像 Dock / 恢复与重置 / 诊断日志 / 版本脚注），弹幕来源与样式移入 `MFSettingsSubpageController` 驱动的二级页 |
| M7 | DEVELOPMENT：P0 是 353 实机验收与“清理未在 Mac 上验证” | 阶段 0 清理已提交并通过完整离线测试；354–391 的工作集中在全屏 ↔ 浮窗过渡与弹幕 |
| M8 | CONSTRAINTS 页首：当前动画合同见 `history/ANIMATION-DIAGNOSTICS-2026-09-11.md` | 那份记录描述 331 的白条跟手模型，带行号链接；全屏 → Mini 已在 357–369 改为路径模型 + 渲染服务器轨迹 |
| M9 | CONSTRAINTS §3：filter 只列 SpringBoard、UIKit 与两个通知扩展 | `MeiFlow.plist` 还包含 `com.apple.Preferences`；相机 dylib 另由 `MeiFlowCamera.plist` 注入 `mediaserverd` |
| M10 | SmallWindow / QuickReply / Diagnostics README 链接 `AUDIT-2026-10-12-CODE-REVIEW.md` | 该审查已被本文取代并删除 |

## 5. 上一轮（2026-10-12）问题的当前状态

| 编号 | 内容 | 状态 |
| --- | --- | --- |
| D1 | `MFSmallWindowService` 一类两角 | 仍成立：`routerMode` 59 处；`self.routerMode ? self : self.router` 写法仍在 Router / Lifecycle 切片中 |
| D2 | `MFSmallWindowEnvironment` 被下层依赖 | 仍成立并扩大：Scene 10、Interaction 6、Presentation 4、Core 1 个文件 import |
| D3 | SmallWindow 与 QuickReply 互相渗透 | 仍成立：`MFNotificationSmallWindowController` 内三平台分支 |
| D4 | Runtime IPC 单体、全局服务由 `MFBarrageEventBridge` 启动 | 仍成立：`MFInterprocessBridgeCore.m` 1,672 行，单个回调按 message ID 串联 `if` |
| D5 | 文件名与职责不符 | 仍成立（`MFExternalApplicationDiagnostics` 是生产路由、`MFAppSceneStatePublisher` 位于 Barrage 等） |
| D6 | QuickReply 平台适配器名不副实 | 仍成立 |
| D7 | 字符串常量与 reason 字符串控制流 | 部分改善（`MFConstants.h`）；reason 字符串比较仍有 74 处 |
| R1 | libSandy 加载 4 份 | **已解决**（`MFSandboxProfile.h`） |
| R2 / R3 | 私有 ABI getter、hook 安装 | 仍成立：33 个不同名字的 getter 定义；16 个文件各自 `MSHookMessageEx` |
| R4 | QQ / 微信通知身份成对实现 | 仍成立（见第 7 节） |
| R5 | `SBMainWorkspace` 三个打开入口被两处 hook | 仍成立：`MFExternalApplicationDiagnostics` 与 `MFWorkspaceRouteObserver` |
| R6 | Dock 两个投影函数 | 部分解决（共用 `MFQuickReplyPromotePinnedItem`），两套 key 体系仍在 |
| R7 | 两套 Dock 偏好 | 仍成立 |
| R8 | LaunchServices / `SBApplicationController` 查询多处实现 | 仍成立：`applicationWithBundleIdentifier:` 3 处各自校验调用 |
| R9 | 前台 Scene / 窗口选择多处实现 | 仍成立 |
| R10 | 三个系统手势识别器重复 | 仍成立 |
| R11 | 冷 / 热 Bootstrap 交接重复 | 仍成立（38 个相同窗口） |
| R12 | Dock 绑定在 Service 与 WorkerExecution 两份 | 仍成立（`replacePresenterDirect:inContext:` 回退分支） |
| R13 | 两套版本身份 | 仍成立：`MFVersion.h` 的 `0.8.8` / schema `68` 仍被报告与 provider 使用；`Root.plist` 硬编码 `0.8.8` 并由测试锁定 |
| B1 | 相机资格同步 IPC | 仍成立，且 `readState` 与 `copyCameraAccessStateForClient` 每次调用打印 4–5 条日志 |
| B2 | 重置文案称清除诊断记录 | 仍成立：`MFFactoryReset` 不删除 `Logs/MeiFlowDiagnostics` |
| B3 | 抖音明文落盘 | 仍成立；设置页直接读 SpringBoard 的 `sessions-douyin-v1.plist` |
| B4 | 弹幕不可点击 | 391 仍成立；403 已接线点按开窗（见 §12），待真机验收 |
| B4b | 弹幕隐私 | **已解决**（387–390：跟随系统预览、录屏隐藏、单行载荷、显示格式设置） |
| B5 | 诊断服务 root 常驻 | 仍成立（`RunAtLoad` + `KeepAlive`） |
| B6 | 只 1 个固定位、`activationCount` 无用 | 仍成立：`activationCount` 在 App、Transport、Store 共 66 处维护，排序从不使用 |
| B7 | 横屏位置恢复由设置进程改 SpringBoard 在用的键 | 仍成立 |
| B8 | 每条通知同步读偏好 | **已解决**（`MFBarragePreferences`） |
| B9 | App 内 hook 无条件安装 | 仍成立 |
| B10 | 日志量 | 391 恶化（主 dylib 666 → 691）；403 把 49 处逐帧 / 证据日志改为受开关控制的 `MFVerboseLog`，常开 `NSLog` 降到 661 |

## 6. 解耦核对

### 6.1 依赖方向（引号 import 跨模块边）

| 方向 | 边数 | 说明 |
| --- | ---: | --- |
| SW/Scene → SW/Service | 10 | 全部是 `MFSmallWindowEnvironment.h` |
| SW/Interaction → SW/Service | 10 | Environment、`MFSystemLockState`、`MFSmallWindowService.h` |
| SW/Presentation → SW/Service | 4 | Environment（Curtain、Takeover、KeyboardCarrier、ShellPresenter） |
| SW/Core → SW/Service / Presentation / Scene | 1 / 3 / 3 | `SessionContext.h` 引 Environment；Coordinator / ServiceSupport 引具体 Presenter 与 Scene 协议 |
| SW/Presentation → SW/Interaction | 3 | ShellPresenter 直接创建 Mini / Lightweight 识别器，Takeover 依赖 HomeGestureContinuation |
| SW/Interaction → QuickReply | 5 | 通知开窗控制器引 Transport、两份 Envelope、挑战、未读队列 |
| SW/Service → QuickReply / Barrage | 5 / 1 | Transport、Dock 协调器；弹幕资格刷新 |
| QuickReply → SW/Geometry | 1 | `MFQuickSessionDockView` → `MFSmallWindowAccessoryLayout.h` |
| prefs → QuickReply | 5 | 直接编译 Store、两套偏好与预览源文件 |

SmallWindow 六个子目录之间几乎两两互相依赖，目录不表达层次。真正可依赖的边界只有四个协议：`MFSceneSessionProviding`、`MFSmallWindowPresenting`、`MFQuickSessionDockHosting`、`MFNativeApplicationHosting`。

### 6.2 主要问题

**D1 Service 一类两角【高】** 根实例（`sharedService`，`routerMode = YES`）与每个 bundle 的 worker 外观（`initWorkerWithBundleIdentifier:`）是同一个类；`MFSmallWindowRouter`（60 个公开可写属性）只存不管；`MFSmallWindowFacadeLookup` 把 typed Worker 表伪装成 `NSMutableDictionary` 给旧切片用；`replacePresenter` 有三层转发（Service → Execution / Service → Worker → Execution / Service 回退直改 Context）。审计脚本统计 `self.context.* =` / `worker.context.* =` 赋值 259 处，说明 bundle 局部状态仍由 Service 切片直接改写。

**D2 Environment 是隐形系统层【高】** 它同时提供前台 App 解析、主显示方向、Workspace 打开 / 回桌面、系统手势注册、Switcher / 锁屏遮挡、应用图标、偏好读写和几何偏好键。新增的 Full → Mini 组件也直接用它，依赖面在继续扩大。

**D3 SmallWindow ↔ QuickReply【中】** `MFNotificationSmallWindowController`（SmallWindow/Interaction）负责：微信 / QQ 身份挑战注册、抖音 thread → handle、后台通知未读排队；抖音兜底遍历借用 `MFWeChatNotificationIdentityDiagnostic`（名字是微信，实际是通用对象图遍历）。Service 的 Router / NotificationOutcome 切片直接调 Transport 的挑战与激活 API。

**D4 Runtime IPC 单体【中】** 7 个消息域共用一个回调和约 60 个静态变量；弹幕的服务会话 ID 复用了名为 `MFInterprocessKeyboardServerIdentifier` 的变量；全局服务由 `MFBarrageEventBridge startSpringBoardServer` 启动。

**D8 弹幕 SpringBoard 管线写在 `Tweak.xm`【中，新增】** `Tweak.xm` 从 367 行增至 540 行：`BBServer` section 信息的私有 ABI 读取（三套 selector + 三个 ivar 名回退）、预览许可缓存、洪峰汇总发布、事件字典拼装都在入口文件里，名为 `MFLogBulletin` 的函数实际负责发布。入口文件应只做分派。

**D9 Full → Mini 组件归属与分组不一致【中，新增】** `MFSmallWindowInteractiveShrink` 位于 Core 却依赖 UIKit 视图；`MFOpenTimeline`（Core）、`MFHomeGestureContinuation`（Interaction）都编进 `MF_SMALL_WINDOW_PRESENTATION_FILES`；Takeover、Curtain、Continuation 都是进程级单例，由 Service 的 Lifecycle 切片串起来，没有一个“全屏 ↔ 浮窗过渡”对象拥有它们的生命周期。

**D10 请求来源与路由类型【低，新增】** 全屏缩小请求的 `source` 是 `MFSmallWindowRequestSourceEdgeGesture`，真正的区分靠待处理字典里的 `routeKind = "fullscreen-shrink"`；Barrage 来源枚举存在但未使用。来源统计、报告和后续“弹幕点按开窗”都会受这个模糊影响。

**D11 候选号进入标识符【低，新增】** 生产代码有 100 个不同的 reason / stage 字符串带候选号后缀（共 119 处，如 `"prepared-receiver-timeout-v353"`、`"fullscreen-shrink-home-continuation-v358"`），测试文件名也有 24 个带候选号（`MFBootstrapHandoff182SourceTests.sh`、`MFPreparedReceiver353Tests.sh` 等）。候选号属于提交记录，放进标识符会让同一语义随版本漂移，也让日志检索依赖版本。

### 6.3 可以保留的良好设计

四个协议接缝；Geometry 与 Core 的纯 C 策略（可直接单测）；`MFSmallWindowSessionRegistry` 的“先出计划、后提交”；每平台独立端口 + processGeneration / nonce / TTL / ACK；`MFBarrageComposer` / `MFBarrageCoalescer` 是纯 Foundation、可单测的新模块；诊断服务独立进程。

## 7. 重复逻辑（8 行归一化窗口，按共享窗口数）

| # | 文件对 | 共享窗口 | 处理建议 |
| --- | --- | ---: | --- |
| R4a | `MFQQNotificationIdentityEnvelope.m` ↔ `MFWeChatNotificationIdentityEnvelope.m` | 131 | 抽平台参数化的 Envelope 编解码，平台只保留字段表与 namespace |
| R4b | `MFQQNotificationIdentityMaterial.m` ↔ `MFWeChatNotificationIdentityMaterial.m` | 116 | 同上（key material 读写与 HMAC） |
| R11 | `Service+BootstrapHandoff.inc` ↔ `Service+ColdBootstrapHandoff.inc` | 38 | 抽“轮询–截止–取消”骨架 |
| R4c | 两个 Envelope 头文件 / 两个 Material 头文件 | 21 / 11 | 随 R4a / R4b |
| R10 | `MFSystemCornerPanGestureRecognizer` ↔ `MFSystemMiniGestureRecognizer` / ↔ `MFFullscreenShrinkGestureRecognizer` | 17 / 14 | 抽系统手势断言与触点跟踪基类（`MFSystemGestureABI.h` 已有一部分） |
| R14 | `MFIOS17SceneSessionProvider` ↔ `MFSceneSystemBackgroundTransition` | 16 | 合并到共享的私有 ABI 调用工具（R2） |
| R15 | `MFWorkspaceHandoffTransaction` ↔ `MFSmallWindowEnvironment` | 15 | Workspace 打开 / 回桌面调用两份，随 D2 拆分合并 |
| R4d | `MFQQStableSessionPseudonym` ↔ `MFWeChatStableSessionPseudonym` | 13 | 平台参数化 |
| R16 | `MFWeChatSessionInventoryProbe` ↔ `MFWeChatUnreadEventProbe` | 9 | 共享的微信对象读取工具 |
| R12 | `Service replacePresenterDirect:` ↔ `WorkerExecution replacePresenter:` | 逐行 | 删除 Service 回退分支 |
| R17 | 弹幕：SpringBoard `MFBarrageComposeLine` ↔ App `displayTextForEvent:` 的标题 / 正文旧路径；`MFBarrageClampedMaximumCharacters` ↔ `configuredMaximumCharacters` | 逻辑重复 | 删除 App 端旧合成路径与 `MFNotificationEvent` 的 title/message 字段（同包内 SpringBoard 总是下发 `displayLine`），App 端不再二次截断 |
| R18 | `MFQuickReplyDockVisibleSlotCount`（未使用）↔ `MFQuickSessionDockVisibleSlotCount` | 常量重复 | 只保留一个 |
| R2 | 33 个私有 getter（`MFHandoffObjectGetter`、`MFBackgroundObjectGetter`、`MFTaskObjectGetter`……）；`MFContentLayoutObject` 被当作通用 getter | 定义分散 | `MFPrivateABI.h`：`MFObjectGetter / MFBoolGetter / MFIntegerGetter / MFHookMethod` |
| R5 | `SBMainWorkspace` 三个打开入口 | 两处 hook | 一处 hook，多处订阅 |
| R13 | `MFVersion.h` ↔ 生成的 `MFBuildIdentity.generated.h` | 两套身份 | 报告统一用生成身份；设置脚注不再硬编码 |

另有两处兼容遗留可以直接删除：`MFInterprocessBridgeCore` 对“旧客户端”返回数组形状的分支（同包内客户端总是带 `serverIdentifier`），以及 R17 的 App 端旧合成路径。

## 8. 业务设计偏差

| 编号 | 现象 | 影响 | 建议 |
| --- | --- | --- | --- |
| B1【高】 | `mediaserverd` 的 `hasBackgroundCameraAccess` 每次调用都同步 IPC 询问 SpringBoard（发 / 收超时各 0.1 秒），并打印多条日志 | 所有 App 打开相机都付出 IPC 往返，SpringBoard 主线程忙时最坏约 200 ms；与“只服务小窗”的目标不符 | `mediaserverd` 缓存 scope，SpringBoard 发布时 Darwin 失效；只有调用方 bundle 在缓存中才需要确认；日志去重 |
| B2【中】 | 重置确认文案写“清除……诊断记录”，实际不删 `Logs/MeiFlowDiagnostics`；也没说明会立即结束正在使用的微信 / QQ / 抖音 | 用户以为隐私数据已清 | 重置时通知诊断服务删除报告，或改文案；把“会立即结束三款 App”写进确认文案 |
| B3【中】 | 抖音仍走 records 协议：原始 identity、昵称、头像由 SpringBoard 明文写入 `sessions-douyin-v1.plist`，设置页直接读文件 | 与 QQ / 微信假名化不一致；R6 / R7 的根源 | 抖音迁 live-v2 + 假名后退役 Store 与 handle 版偏好（Store 中微信 / QQ 两个文件名分支已无写入方，可一并删除） |
| B5【中】 | 诊断服务 root `KeepAlive` 常驻；采集不限时长 | 未开启采集也常驻；忘关时持续占用存储 | 按需启动（launchd `MachServices`）；超过 N 小时 / N GB 提醒 |
| B6【低】 | Dock 只允许 1 个固定项；`activationCount` 全链路维护但不参与排序 | 无用状态跨三进程传输与落盘 | 产品定：若坚持原生顺序，删除 `activationCount`；若要常用区，按 App 内打开次数重新设计（不复用该字段） |
| B7【低】 | “恢复横屏默认横向位置”在设置进程直接删 SpringBoard 正在使用的键，只靠文案要求先关小窗 | 窗口未关时会被写回，用户以为没生效 | 改为向 SpringBoard 发命令，由服务在无浮窗时执行或立即作用到当前窗口 |
| B9【低】 | 下沉键盘默认关闭，但每个第三方 App 都安装 3 个键盘 hook；弹幕客户端在每个非 Apple App 启动 | 增加与其他插件冲突面 | App 启动时读开关决定是否安装，设置页注明“对新启动的 App 生效” |
| B10【低】 | 主 dylib 691 处 `NSLog`，含相机、手势、IPC 热路径与每次打开应用的 JSON 日志（`MFExternalApplicationDiagnostics`） | 性能与日志噪声；诊断服务全量采集时放大 | 统一日志门：关键事件常开，逐帧 / 热路径默认关（另一工作树已在引入 `MFVerboseLogging.h`） |
| B11【中，新增】 | 全屏斜划缩 Mini 没有开关（`FullscreenShrinkGestureEnabled` 已移除），且与系统 Home 手势、游戏的手势共用底部区域 | 用户无法关闭；游戏等推迟系统手势的 App 中误触成本高 | 在“小窗”组加开关（默认开），识别器在关闭时不加入竞争 |
| B12【低，新增】 | 每条 QQ / 微信通知发布时都会遍历通知对象图、登记一次身份挑战并排队一次未读解析（`MFNotificationUnreadQueue` 在挑战有效期 12 秒内每 0.25 秒重试，直到 App 接受）；用户下拉同一条通知时再遍历、登记一次 | 同一通知两次对象图遍历、两份挑战；App 未运行时 SpringBoard 主线程空转重试到挑战过期 | 该平台没有当前 live generation 时不排队未读；下拉时在有效期内复用发布时登记的挑战 |
| B14【低，403】 | 弹幕点按开窗没有独立开关，也不受 `NotificationDownSwipeEnabledV2` 约束；只要求解锁与 `SmallWindowEnabled` | 游戏中误触文字会直接打开小窗，用户无法单独关闭 | 加“点按弹幕打开会话”开关（默认开），或至少受下拉开关约束 |
| B13【低，新增】 | 设置脚注版本写死 `0.8.8` 再由控制器替换为包版本；报告 `packageVersion` 仍写 `0.8.8` | 报告与设置看到的版本不同 | 统一用生成的包身份（R13） |

已确认不是偏差：弹幕只在横屏全屏 App 中显示（用户 2026-10-14 明确不扩展到竖屏）。

## 9. 优化方案（按风险从低到高）

每一步都遵守现有发布纪律：一个包只改一条可验证边界，结构迁移不与全屏视觉时序改动同包。

### 阶段 A：零行为变化的清理（1–2 天）

1. 删除兼容遗留：App 端弹幕旧合成路径与 `MFNotificationEvent` 的 title/message、IPC 的数组响应分支、`MFQuickReplyDockVisibleSlotCount`、Store 的微信 / QQ 文件名分支、`MFSmallWindowInteractiveShrink` 中“为兼容保留”的 `travel / travelRate` 参数重载。
2. 弹幕 SpringBoard 管线从 `Tweak.xm` 移到 `Barrage/MFBarrageSpringBoardPipeline.{h,m}`（section 预览读取 + 合成 + 洪峰 + 发布），`%hook BBServer` 只调一行。
3. `Makefile` 分组与目录对齐：`MFSmallWindowInteractiveShrink` 移到 Presentation（它依赖 UIKit），`MFOpenTimeline` 留 Core 但归 Core 组，`MFHomeGestureContinuation` 归 Interaction 组。
4. 新增 `MFSmallWindowRequestSourceFullscreenShrink`，替代 `EdgeGesture + routeKind` 组合。
5. 版本身份统一（R13）。

### 阶段 B：测试改造（约 1 周，阶段 C/D 的前提）

1. 把“文本切片抠函数体”的 101 个测试按模块改为链接真实编译单元的行为测试；优先 SessionRegistry、OpenRoutePolicy、SurfaceLease、Dock 投影、Transport 编解码、弹幕合成 / 合并。
2. 67 个纯 grep 测试只保留“禁止方向”的护栏（如不得恢复已删 profile），其余删除或转行为测试。
3. 测试文件名去掉候选号；日志 reason 去掉候选号后缀（D11），测试按语义断言。

### 阶段 C：热点与隐私（各自独立包）

B1 相机 scope 缓存；B11 全屏缩小开关；B2 重置范围；B7 位置恢复改由 SpringBoard 执行；B12 通知未读只在有 live generation 时登记；B10 日志门。

### 阶段 D：拆万能对象（2–4 周，分多包）

1. 拆 Environment：`MFSystemAdapter`（SpringBoard 私有 API，合并 R8 / R15）、`MFSmallWindowPreferences`（全部偏好键与读写）、`MFSystemOverlayState`（锁屏 / Switcher / 遮挡）；Scene / Presentation / Core / Interaction 不再 import `Service/`。先移动、不改逻辑。
2. worker 模式独立为 `MFSmallWindowBundleSession`，承接 OpenPipeline、SurfaceReadiness、各 Handoff、Close、OpenFailure；删除 `routerMode`、`serviceFacade`、`MFSmallWindowFacadeLookup`；Router 改为命令接口（`enqueueOpen:`、`beginTransition:`、`takeRetainedTaskForBundle:expectedScene:`），外部只读快照；`SessionRecord` 不再持有 coordinator / presenter。
3. Full → Mini 过渡对象化：一个 `MFFullscreenTransition` 拥有 InteractiveShrink、Takeover、HomeGestureContinuation、Curtain 的单次生命周期，Service 只发起和接收结果。
4. Runtime IPC：Core 只保留端口、编解码、libSandy、重试；各消息域注册 handler；SpringBoard 端 `MFRuntimeServer start` 统一启动。

每迁一类事务出一个包，按 Mini ↔ 轻量、全屏 ↔ 浮窗、普通关闭三条回归路径验收。

### 阶段 E：QuickReply 平台化（约 2 周）

1. `MFConversationRouting` 协议收回通知会话逻辑（D3），`MFWeChatNotificationIdentityProbe` 移回 QuickReply 并按用途改名。
2. `MFPlatformQuickReplyRuntime` 拆为 QQ 与抖音两个适配器，头像 / 未读 / 激活管线由 `.inc` 改为组合对象。
3. 抖音迁 live-v2 + 假名（B3），退役 Store、records 协议与 handle 版偏好（R6、R7）。
4. 合并 QQ / 微信通知身份公共实现（R4）。

### 不建议做的事

- 不把三平台原生 ABI 合并成通用会话状态机；共享的只应是值层面的传输、假名、投影、身份信封。
- 不把 Mini ↔ 轻量、全屏 ↔ 浮窗、普通关闭合并成一个事务；它们的 Scene 所有权不同。
- 不在拆 Service 的包里改全屏视觉时序。
- 不靠改 `.inc` 文件名或搬目录宣称解耦完成。

## 10. 本次清理记录

### 删除的测试与工具（22 个文件）

| 文件 | 原因 |
| --- | --- |
| `tests/MFQQ{HighLevelRouteControlledProbe197,HighLevelRouteControlledProbe198,CommonUtilControlledRoute206,CommonUtilChatToChat207,ChatIdentityDiagnostic208,ChatIdentityGetterDiagnostic209,ChatIdentityDynamicContract210,DynamicIdentityChatToChat211,NativeRouteKeyChatToChat212}SourceTests.sh` | 未被 `run.sh` 调用；针对已删除的 QQ 实验探针，单独运行全部失败 |
| `tests/audit_20260905_{bridge,quickreply,smallwindow}.sh`、`tests/audit_20260905_quickreply.m.in` | 2026-09-05 一次性审查脚本，已无法编译 |
| `tests/MFDiagnosticTerminalRecoveryTests.py` | 依赖仓库外的 `packages/install-meiflow-348.sh` |
| `tests/inspect_packaged_icons.py` | 347 图标预览一次性工具 |
| `tests/MFDiagnosticNativeProbe.m`、`tests/MFDiagnosticNativeSmoke.m` | LoggingSupport 调研探针与手工冒烟入口，无任何引用 |
| `tools/MFWindowRuntimeProbe.m` | 无引用的类方法转储工具 |
| `tools/analyze_camera_archive.py`、`tools/capture_camera_diagnostics.py` | 2026-09-21 相机黑屏排查专用，已被诊断服务取代；未闭合的问题转入 DEVELOPMENT |
| `tools/audits/CB9413E5_continuity_witness.{sh,m.in}` | 2026-09-22 一次性审查 |

### 接入 `run.sh` 的测试（通过但从未执行）

`MFAsyncOperationPolicyTests.c`、`MFSmallWindowDisplayBasisPolicyTests.c`（新增 `tests/run_c_policy_units.sh`）、`MFQQProductionGroupDock222SourceTests.sh`、`MFQQRemoteNotificationRoutePassiveProbeSourceTests.sh`。

### 删除的文档（165 个文件）

`docs/history/`（133）、`docs/evidence/`（3）、`docs/superpowers/plans/`（5）、`RELEASE-0.8.8-344…353`（10）、`AUDIT-2026-09-18…23`（8）、`ARCHITECTURE-REVIEW-0.8.8-347`、`CAMERA-BLACKSCREEN-2026-09-21`、`DIAGNOSTIC-CAPTURE-2026-09-21`、`OWNERSHIP-MIGRATION-2026-09-18`、`AUDIT-2026-10-12-CODE-REVIEW`（本文取代）、`PLAN-2026-10-12-ARCHITECTURE-PRODUCT`（未完成项并入 DEVELOPMENT）。全部可从 Git 历史恢复（`git show 7f9e8e8:docs/<路径>`）。仍有效的规则已在 `CONSTRAINTS` / `PITFALLS` 中；指向它们的链接已改写。

### 保留但标注的测试

`MFPlatformQuickReplyProductionSourceTests.sh`、`MFQuickSessionDockSourceTests.sh`、`MFSmallWindowOrientationSourceTests.sh` 引用的已删路径是“必须不存在”的护栏，按阶段 B 处理。

## 11. 复核命令

```sh
python3 tools/audit_current_architecture.py
grep -c routerMode SmallWindow/Service/*.inc SmallWindow/Service/MFSmallWindowService.m
grep -rln 'MFSmallWindowEnvironment.h' SmallWindow/Core SmallWindow/Scene SmallWindow/Presentation SmallWindow/Interaction
grep -rc 'NSLog(' Runtime SmallWindow QuickReply Barrage Tweak.xm
grep -rn '_handleOpenApplicationRequest' Runtime SmallWindow
grep -n 'copyCameraAccessStateForClient' Runtime/MFCameraAccessState.m Runtime/MFInterprocessBridgeCore.m
grep -n 'OwnedContainerPaths' -A5 Runtime/MFFactoryReset.m
grep -rn 'MFSmallWindowRequestSourceBarrage\|routeKind' SmallWindow
grep -rhoE '"[a-z-]+-v[0-9]{3}"' Runtime SmallWindow QuickReply Barrage | sort -u | wc -l
sh tests/run.sh
```

## 12. 0.8.8-403 合入的变化（392–402）

403 = 391 + 另一会话提交的 392–402（`7a76856`）+ 本次文档与测试整理。按该提交说明：多层 App 选层（393/394）与接管后键盘（399）已在目标设备验证，弹幕点按的会话定位尚未验证。403 上完整离线测试通过。

| 变化 | 代码位置 | 对本审查结论的影响 |
| --- | --- | --- |
| 弹幕点按开窗：覆盖层只在滚动文字上收点按；IPC 消息 8（≤2 KB、10 秒）；SpringBoard 校验弹幕资格后从保留表（64 条、120 秒，内存）取回通知，走通知下拉同一身份挑战与准入，来源 `barrage` | `MFBarrageController`、`MFInterprocessBridgeCore`、`Tweak.xm`、`MFNotificationSmallWindowController openBarrageBulletin:…`、`MFSmallWindowService openBarrageBundleIdentifierIfAdmissible:…` | B4 已接线；D10 中“Barrage 来源未使用”不再成立；D8（`Tweak.xm` 承载弹幕业务）与 D4（IPC 单体增至 8 个消息、1,799 行）加重；新增 B14 |
| 详细日志门 `DiagnosticsVerboseLogging`（默认关），`Runtime/MFVerboseLogging.h` | 49 处 `MFVerboseLog` | B10 部分缓解：常开 `NSLog` 主 dylib 691 → 661 |
| 通知身份挑战 30 秒；App 回答“未找到”时每秒重发查询、最多 8 次 | `MFNotificationSmallWindowController`、`MFPlatformQuickReplyTransport` | CONSTRAINTS §5 的“12 秒、同 revision 不得重复派发”已按新行为改写 |
| 全屏 → Mini 手势开始时让 App 收起键盘（IPC 5 新增 `scope=fullscreen-shrink`） | `MFKeyboardStateBridge requestDismissalForBundleIdentifier:…`、`MFKeyboardClientRuntime`、`MFKeyboardCarrierController` | 无新结构问题 |
| 落位后把接管用的单层 presenter 换成标准整 Scene presenter；多层 App 用基础层交接 | `Service+HandoffNormalization.inc`（第 21 个切片）、`MFSmallWindowCoordinator replaceActiveSessionUsingProvider:`、`MFSceneOwnerHandoffController` | D1 又多一个 worker 模式切片（Service 本体 + 21 个 `.inc` = 14,757 行，`routerMode` 仍为 59 处） |

403 重新统计：主 dylib 编译单元仍为 170（`.inc` 不计）；引号 include 闭包 422 文件 / 112,259 行；`self.context` / `worker.context` 直接赋值 262 处；`Tweak.xm` 602 行；`MFSceneOwnerHandoffController` 5,851 行；`tests/*.sh` 250 个（含 `run.sh`）。

## 13. 0.8.8-404：阶段 A 第 1–4 项

在 403 上完成 §9 阶段 A 的第 1–4 项，零行为变化：

- 删除兼容遗留：App 端弹幕旧合成路径与 `MFNotificationEvent` 的 title / message（R17 的一半；App 端二次截断仍在）；IPC 拉取的数组响应分支；未使用的 `MFQuickReplyDockVisibleSlotCount`（R18）；Store 的微信 / QQ 文件名分支与 `sharedStore`（Store 只接受 `sessions-douyin-v1.plist`）；`MFSmallWindowInteractiveShrink` 的 `travel / travelRate` 兼容参数。
- D8 解决：弹幕 SpringBoard 管线（section 预览私有 ABI、过滤、合成、洪峰准入与汇总、点按回查表）原样移入 `Barrage/MFBarrageSpringBoardPipeline`，`Tweak.xm` 从 602 行降到 268 行，只做分派与接线；新增编译真实代码的 `tests/MFBarrageSpringBoardPipelineTests.sh`。
- D9 部分解决：`MFSmallWindowInteractiveShrink` 移到 Presentation，`MFOpenTimeline` 归 Core 组，`MFHomeGestureContinuation` 归 Interaction 组，`Makefile` 各 SmallWindow 分组与目录一一对应。过渡对象化（§9-D3）未做。
- D10 解决：新增 `MFSmallWindowRequestSourceFullscreenShrink`，替代 `EdgeGesture + routeKind`；报告里全屏缩小的来源从 `edge-gesture` 变为 `fullscreen-shrink`（唯一的可见差异，只在日志 / 报告中）。

阶段 A 第 5 项（统一版本身份，R13）未做。404 上完整离线测试通过。
