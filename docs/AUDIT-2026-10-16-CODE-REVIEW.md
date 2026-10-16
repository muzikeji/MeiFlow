# 2026-10-16 代码审查：架构、实现、重复逻辑、业务偏差与解耦

日期：2026-10-16。基线：`main` = `ab8706e`（`control` = `0.8.8-429`，代码与 v0.8.8-429 安装包一致，source SHA-256 `e6baba20…`）。本文取代 2026-10-15 审查（基线 391 / 404，`git show ab8706e:docs/AUDIT-2026-10-15-CODE-REVIEW.md`），沿用其编号（D = 结构、R = 重复、B = 业务），新增问题接着往下编。

验证状态：429 上完整 `sh tests/run.sh` 通过；429 包已构建；427–429 由用户确认验收。本文的“仍成立 / 新增”结论来自源码阅读与可复算统计（§11），没有新的真机证据。

## 1. 结论

1. **产品链路完整、与入口一致**：四个交付物仍由 `Tweak.xm` 的 `%ctor` 与两个 constructor 分派；小窗、全屏 ↔ 浮窗、会话 Dock、通知下拉、通知弹幕（含点按）、相机、下沉键盘、“更多”面板功能直达，都能从入口追到实现。live-v2 已统一三个会话平台，429 删除了明文 Store 与按句柄偏好，QuickReply 的“两代协议 / 两套偏好”问题（R6、R7、B3、B6）已全部解决。
2. **文档主体结构没错，但数字和若干事实已漂移**：ARCHITECTURE / 模块 README 仍标“基线 404”，编译单元、行数、属性数、依赖边多处不符；还有 3 处事实错误（通知激活 TTL 写 4 秒实为 6 秒；“小窗”组写 6 个开关实为 5 个开关 + 1 个二级页；会话端口表把设置列为抖音端口的客户端）。持久化表漏了 5 类文件。全部列在 §4，本次已按代码改正。
3. **发现 1 个真实缺陷**（B16）：425 起抖音黑名单改按假名，但设置页的预览客户端只配置了 QQ / 微信端口，抖音的 libSandy profile 也不允许设置 App 访问——设置 › 会话黑名单 › 抖音永远取不到名字和头像，只能显示“会话资料未就绪”（恢复功能正常）。另有 3 处死代码与 1 处冗余分支（§9）。
4. **解耦阻力没有下降**：三个“万能对象”都还在——`MFSmallWindowService` 本体 + 21 个 `.inc` 共 14,776 行、`routerMode` 60 处、Context 直接赋值 262 处（D1）；`MFSmallWindowEnvironment` 被 SmallWindow 下层 21 个文件 import（D2）；`MFPlatformQuickReplyRuntime` 由 QQ 与抖音共用（D6）。通知业务仍住在 `SmallWindow/Interaction`，对 QuickReply 有 7 条依赖边（D3）。新增一条反向边：QQ 进程里的 `QuickReply/MFAppShortcutPerformer` 引用 `SmallWindow/Interaction/MFSmallWindowFunctionCatalog.h`（D13）。
5. **新出现的结构问题是“取证代码常驻生产”**（D12）：产品目录里名字带 Probe / Diagnostic 的源文件共 25 个、9,003 行，其中一半是真正的生产组件只是名字误导（微信会话清单、未读、通知扩展信封写入、通知对象图遍历），另一半是开发期取证却每次都运行（方向权威探针 1,046 行在每次前台显示变化时读取、启动布局探针、每次 SpringBoard 启动写 `presentation-abi.plist`、所有第三方 App 内的生命周期诊断 hook 与 IPC 脉冲）。
6. **重复逻辑**（§7）：QQ / 微信通知身份 Envelope（143 个相同 8 行窗口）与 Material（128）仍是第一大重复；假名实现变成三份（QQ、微信各一份，425 为抖音新写了通用 `MFQuickReplyPseudonymKeyMaterial`，QQ / 微信未迁移）；425 的抖音 live 发布照着 QQ 写了一份（12 个窗口）；冷 / 热 Bootstrap 交接（41）、三个系统手势识别器（27 / 21 / 8）仍在。
7. **业务偏差**：B5（诊断服务 root 常驻、采集无上限）、B9（App 内键盘 hook 与弹幕客户端无条件安装）、B10（主 dylib 常开 `NSLog` 674 处）仍成立；新增 B15（诊断 hook 与脉冲在每个第三方 App 常开，与“只在采集诊断时记录”的预期不符）、B16（上述抖音黑名单预览）。
8. **测试仍对重构不友好**：269 个测试脚本里 106 个只做文本检查、163 个编译真实代码中有 83 个先从生产源码文本里切出函数体；22 个测试名、99 个日志 reason 字符串带候选号（D11）。429 的经验是：删一个类要同时改 30 多个文本测试。

## 2. 方法

| 手段 | 内容 |
| --- | --- |
| 编译集合 | `python3 tools/audit_current_architecture.py`：解析三个 `Makefile`，求引号 include 闭包，列出产品目录内未进入闭包的源文件 |
| 依赖与重复 | `python3 tools/audit_coupling.py`（本次新增）：引号 `#import/#include` 跨模块边（SmallWindow 按子目录）；去注释、去空行、平台名归一后按 8 行窗口哈希统计文件对的共享窗口（过滤纯标点 / 短行窗口） |
| 定向统计 | `routerMode`、Context 赋值、Environment 引用、`NSLog` / `MFVerboseLog`、带候选号的标识符、hook 安装点、Probe / Diagnostic 文件（命令见 §11） |
| 人工阅读 | `Tweak.xm` 全文；Runtime 全部头文件与 IPC 回调；Barrage 管线与客户端；QuickReply 的 Transport、Dock 协调器、投影、假名偏好、设置页黑名单与预览客户端；SmallWindow 的 Router / Worker / Execution / Environment / Request 头文件、Service 的 Router / Lifecycle / Diagnostics 切片、通知开窗控制器与查找；各 Probe / Diagnostics 的启动点；设置页 plist |
| 文档核对 | 逐条核对 README、ARCHITECTURE、BUSINESS-CONTRACTS、CONSTRAINTS、模块 README 中的数字、名称、常量与流程 |
| 未做 | 逐行审阅 `MFIOS17SceneSessionProvider`（7,399 行）、`MFSmallWindowShellPresenter`（6,418 行）、`MFSceneOwnerHandoffController`（5,851 行）；设备运行 |

## 3. 规模（429，可复算）

| 指标 | 数值 |
| --- | ---: |
| `MeiFlow.dylib` / `MeiFlowCamera.dylib` / `MeiFlowPrefs` / `meiflow-diagnostics` 编译单元 | 179 / 5 / 15 / 5 |
| 四目标去重编译单元 | 195 |
| 引号 include 闭包 | 448 文件 / 112,421 行 |
| 主 dylib 编译单元行数（不含 `.inc`） | 80,419 |
| `.inc` 切片 | SmallWindow/Service 21 个 / 13,577 行；QuickReply 9 个 / 5,608 行；Runtime 1 个 / 38 行 |
| `MFSmallWindowService` 本体 + 21 个 `.inc` | 14,776 行 |
| 产品目录内未进入闭包的源文件 | 0 |
| 主 dylib 常开 `NSLog` / 受开关控制的 `MFVerboseLog`（编译单元 + `.inc`） | 674 / 59 |
| 单文件最大 | `MFIOS17SceneSessionProvider` 7,399、`MFSmallWindowShellPresenter` 6,418、`MFSceneOwnerHandoffController` 5,851、`MFSmallWindowLauncherController` 2,545、`MFPlatformQuickReplyTransport` 2,530、`MFPlatformQuickReplyRuntime` 2,263、`MFSceneTaskLifecycleBridge` 2,251、`MFDouyinQuickReplyAdapter.inc` 2,231 |
| `tests/` 文件 / `tests/*.sh`（含 `run.sh`） | 458 / 270 |

按目录（`.m/.h/.c/.inc`）：Runtime 47 个 / 5,429 行，Barrage 22 / 2,285，QuickReply 134 / 30,829，SmallWindow 222 / 71,612（Core 4,975、Geometry 3,620、Scene 22,704、Presentation 11,146、Interaction 10,299、Service 18,868），prefs 18 / 1,490，Diagnostics 3 / 486，`Tweak.xm` 279。

## 4. 文档与代码不符（本次已改正）

| # | 旧文档说法 | 代码事实 |
| --- | --- | --- |
| M1 | ARCHITECTURE、各模块 README：基线 `0.8.8-404`，编译单元 / 行数沿用 404（Runtime 13 / 3,327，QuickReply 56 / 24,107，Interaction 14 / 8,502，`Tweak.xm` 268 行） | Runtime 组 13 + `MFFactoryReset` = 14 个编译单元；QuickReply 59 / 22,350（另 9 个 `.inc` 5,608 行）；Interaction 17 / 9,170；`Tweak.xm` 279 行；完整数字见 §3 与 ARCHITECTURE §3 |
| M2 | ARCHITECTURE §7：通知激活 TTL 4 秒 | `MFSmallWindowNotificationConversationActivationTimeToLive = 6.0`（414 起；BUSINESS-CONTRACTS 写的 6 秒是对的） |
| M3 | ARCHITECTURE §9：“小窗”组 6 个开关 | 5 个开关（启用小窗、竖屏左右下角入口、全屏斜划缩成迷你、通知下拉打开小窗、下沉键盘）+ “横屏图标显示配置”二级页（418 起，内含“显示横屏图标”开关与两个按钮） |
| M4 | ARCHITECTURE §4.2：会话端口表未区分客户端，§9 写“三平台都经端口拉取实时预览” | 设置 App 只能连 QQ、微信端口（`MeiFlowQuickReplyDouyin` profile 只允许抖音；预览客户端也没有抖音配置），抖音黑名单预览实际取不到（B16） |
| M5 | ARCHITECTURE §5 持久化表 | 漏了：`com.xcode.meiflow.presentation-abi.plist`（每次 SpringBoard 启动写的私有类清单）、`com.xcode.meiflow.reset-result.plist` 与各容器的 `reset-receipt.plist`、`diagnostics-control.json`、App 容器里的 `{qq,wechat,douyin}-pseudonym-material-v1.bin`、横屏悬浮球图片 `launcher-orb.{png,gif}` |
| M6 | ARCHITECTURE §6.1 / 审查：Router 60 个公开可写属性，SessionContext 98 个属性，`routerMode` 59 处 | Router 60 个属性（53 个可写）；SessionContext 99 个；`routerMode` 60 处 |
| M7 | ARCHITECTURE §9 / BASELINE：`MFVerboseLog` 49 处、常开 `NSLog` 661 处 | 主 dylib 59 / 674（422、428 又收口了一部分取证日志，但 403 之后新增的功能日志更多） |
| M8 | ARCHITECTURE §10、审查 §6.1 依赖表 | 按本次工具重算（§6.1）：SW/Interaction → QuickReply 7（不是 5）；新增 QuickReply → SW/Interaction 1、SW/Presentation → QuickReply 2 |
| M9 | Runtime README 未列 `MFLauncherOrbImageStore`；QuickReply README 未说明 `MFAppShortcutPerformer`（QQ 进程里执行“收付款”快捷操作，与会话无关） | 已补；归属问题记为 D13 |
| M10 | CONSTRAINTS §5、§6：通知挑战与后台未读写“QQ / 微信” | 425 起三平台相同（抖音也走一次性挑战与 live generation） |
| M11 | BASELINE“构建统计（404）”“测试现状（404）” | 按 429 重算（BASELINE） |

BUSINESS-CONTRACTS 的用户行为描述与代码一致，只补了 B15 / B16 与隐私表。

## 5. 上一轮（2026-10-15）问题的当前状态

| 编号 | 内容 | 状态（429） |
| --- | --- | --- |
| D1 | `MFSmallWindowService` 一类两角 | 仍成立：`routerMode` 60 处，Service + 21 个 `.inc` 14,776 行，`self.context` / `worker.context` 直接赋值 262 处，`MFSmallWindowFacadeLookup` 仍在 |
| D2 | `MFSmallWindowEnvironment` 被下层依赖 | 仍成立：Scene 10、Interaction 6、Presentation 4、Core 1 个文件 import |
| D3 | 通知会话逻辑在 SmallWindow | 部分改善（424 收成 `MFNotificationConversationLookup`），但仍在 `SmallWindow/Interaction`，对 QuickReply 7 条边 |
| D4 | Runtime IPC 单体 | 仍成立：8 个消息、99 个文件级静态变量、1,798 行，服务由 `MFBarrageEventBridge startSpringBoardServer` 启动 |
| D5 | 文件名与职责不符 | 仍成立并扩大，见 D12 |
| D6 | QQ / 抖音共用运行时类 | 仍成立：`MFPlatformQuickReplyRuntime` 类扩展 111 个 `@property`，2,263 行 + 9 个 `.inc` |
| D8 | 弹幕管线写在 `Tweak.xm` | **已解决**（404） |
| D9 | Full → Mini 组件归属 | 目录与 `Makefile` 分组已对齐（404）；过渡对象化未做 |
| D10 | 全屏缩小来源 | **已解决**（404，`MFSmallWindowRequestSourceFullscreenShrink`） |
| D11 | 候选号进入标识符 | 仍成立：99 个不同 reason / stage 字符串（118 处）带 `-vNNN`，日志格式里 175 个不同的 `stage=…-vNNN`；22 个测试名带候选号 |
| R1 | libSandy 多份加载 | 已解决 |
| R2 / R3 | 私有 ABI getter、hook 安装分散 | 仍成立：72 个各自命名的静态取值函数；`MSHookMessageEx` 48 处分布在 15 个文件，另有 7 组 Logos hook 与 1 处 `method_setImplementation` |
| R4 | QQ / 微信通知身份成对实现 | 仍成立且加重（§7） |
| R5 | `SBMainWorkspace` 打开入口被两处 hook | 仍成立：`MFExternalApplicationDiagnostics` 与 `MFWorkspaceRouteObserver` 都 hook `_handleOpenApplicationRequest:…` |
| R6 / R7 | 两个 Dock 投影、两套偏好 | **已解决**（429） |
| R11 | 冷 / 热 Bootstrap 交接重复 | 仍成立（41 个窗口） |
| R12 | Dock 绑定在 Service 与 WorkerExecution 两份 | 仍成立（`MFSmallWindowService replacePresenterDirect:` 回退分支与 `MFSmallWindowWorkerExecution replacePresenter:` 逐行相同） |
| R13 | 两套版本身份 | **已解决**（410） |
| R17 | 弹幕最大字数截断两次 | 仍成立（SpringBoard 合成一次，App 绘制前再按同一设置截断一次） |
| B1 | 相机同步 IPC | **已解决**（407：没有小窗时只读 notify 状态） |
| B2 / B7 / B11 / B12 / B14 | 重置文案、横屏位置恢复越权、全屏缩小开关、未连接 App 的未读重试、弹幕点按开关 | **已解决**（405 / 411 / 409 / 408 / 406） |
| B3 / B6 | 抖音明文落盘、`activationCount` | **已解决**（425 / 429） |
| B5 | 诊断服务 root 常驻、无上限 | 仍成立（`RunAtLoad` + `KeepAlive`） |
| B9 | App 内 hook 无条件安装 | 仍成立（键盘 3 个 hook、弹幕客户端、生命周期诊断） |
| B10 | 日志量 | 部分缓解（403 / 422 / 428），常开 674 处 |

## 6. 解耦核对

### 6.1 依赖方向（`tools/audit_coupling.py`，引号 import 跨模块边）

| 方向 | 边数 | 说明 |
| --- | ---: | --- |
| SW/Service → SW/Core / Scene / Geometry / Presentation / Interaction | 21 / 14 / 11 / 7 / 3 | 根编排依赖所有子目录 |
| SW/Presentation → SW/Geometry / Core / Interaction / Scene | 21 / 3 / 3 / 2 | ShellPresenter 直接创建 Mini / 轻量识别器；Takeover 依赖 `MFHomeGestureContinuation` |
| SW/Scene / Interaction / Presentation / Core → SW/Service | 10 / 10 / 4 / 1 | 21 条是 `MFSmallWindowEnvironment.h`；另 4 条是 Interaction → `MFSystemLockState.h` ×3、`MFSmallWindowService.h` ×1 |
| SW/Core → SW/Presentation / Scene | 3 / 3 | Coordinator / ServiceSupport / SessionContext 引具体 Presenter 与 Scene 会话类型 |
| SW/Scene → SW/Presentation | 4 | 四个 provider 都引 `MFSceneSurfaceContainerView` |
| SW/Interaction ↔ SW/Presentation | 2 / 3 | 双向 |
| SW/Interaction → QuickReply | 7 | 通知查找与开窗控制器：Transport、两份 Envelope、挑战、抖音身份、未读队列 |
| SW/Service → QuickReply / Barrage | 5 / 1 | Transport、Dock 协调器、平台识别；弹幕资格 |
| SW/Presentation → QuickReply | 2 | ShellPresenter 引 Dock 宿主协议与 Dock 视图 |
| QuickReply → SW/Geometry / SW/Interaction | 1 / 1 | `MFQuickSessionDockView` → `MFSmallWindowAccessoryLayout.h`；`MFAppShortcutPerformer` → `MFSmallWindowFunctionCatalog.h`（D13） |
| prefs → QuickReply / Runtime | 3 / 10 | 假名偏好、黑名单预览 |
| `Tweak.xm` → Runtime / Barrage / QuickReply / SmallWindow | 11 / 4 / 8 / 5 | 只做分派与接线 |

SmallWindow 六个子目录几乎两两互相依赖，目录不表达层次。真正稳定的边界仍只有四个协议：`MFSceneSessionProviding`、`MFSmallWindowPresenting`、`MFQuickSessionDockHosting`、`MFNativeApplicationHosting`。

### 6.2 主要问题

**D1 Service 一类两角【高】** 根实例（`sharedService`，`routerMode = YES`）与每个 bundle 的 worker 外观是同一个类；`MFSmallWindowRouter` 只是 60 个属性的状态袋；21 个切片同时服务两种实例。429 前后没有变化。

**D2 Environment 是隐形系统层【高】** 一个头文件同时导出：前台 App / 主显示方向 / 应用 Scene 身份解析、Switcher 与锁屏遮挡状态、偏好与几何偏好键读写、应用图标、Workspace 打开与回桌面、系统手势注册。下层 21 个文件依赖它。

**D3 通知业务住在 SmallWindow【中】** `SmallWindow/Interaction` 里的 `MFNotificationSmallWindowController`（下拉、弹幕点按、后台未读的入口）、`MFNotificationConversationLookup`（三平台通知 → 会话）、`MFNotificationBannerDismissal`（横幅收起）、`MFWeChatNotificationIdentityProbe`（名字是微信，实际是三平台通用的通知对象图遍历）合起来是一个独立的“通知”领域，却挂在小窗交互目录下。

**D4 Runtime IPC 单体【中】** 见 §5。

**D6 QQ / 抖音共用运行时类【中】** 抖音的 live 发布（`+Live.inc`）、库存缓存、选择与激活都以 `.inc` 形式编进同一个类，靠 `self.platform` 分支；425 的抖音 live 发布逐段照抄 QQ（§7 R19）。

**D12 取证代码常驻生产【中，新增】** 25 个 Probe / Diagnostic 文件、9,003 行，分两类：

| 类别 | 文件 | 问题 |
| --- | --- | --- |
| 生产组件，名字误导 | `MFWeChatSessionInventoryProbe`（微信会话清单，1,591 行）、`MFWeChatUnreadEventProbe`（未读）、`MFWeChatQuickReplyProbe`（微信入口）、`MF{QQ,WeChat}NotificationServiceIdentityProbe` 与 `MFQQNotificationServiceProtobufProbe`（通知扩展写信封）、`MFWeChatNotificationIdentityProbe`（通知对象图遍历）、`MFQuickReplyRuntimeValueProbe`（取值策略）、`MFSmallWindowSurfaceProbe`（表层读取工具）、`MFExternalApplicationDiagnostics`（应用打开路由入口） | 读代码的人会以为能删；删了功能就断 |
| 开发期取证，常开 | `MFSceneOrientationAuthorityProbe`（1,046 行，SpringBoard 启动即 `start`，每次前台显示变化都观察）、`MFSceneLaunchLayoutContextProbe`（617 行，每次冷启动开窗都调用）、`MFSystemPresentationDiagnostics`（每次 SpringBoard 启动写 `presentation-abi.plist`）、`MFAppLifecycleDiagnostics`（每个第三方 App：相机 start/stop 与 openURL hook、12 种通知、窗口快照 JSON、IPC 6 脉冲；SpringBoard 端普通事件只写详细日志，相机事件常开记一行 Scene 表层 JSON） | 运行成本、日志量与 hook 冲突面都花在没有决策读取的数据上（B15）；428 只关掉了 QQ / 抖音的接口普查与方向事实 |
| 边界不清 | `MFQQRemoteNotificationRoutePassiveProbe`（名为被动探针，但 `isBasicRouteInstalled` 被 QQ 的路由就绪判断读取）、`MFPlatformConversationABIDiagnosticProbe`（428 起只在详细模式运行，627 行仍编进包） | 需要先拆出被生产读取的那一小部分 |

**D13 “更多”面板功能的 App 端放在 QuickReply【低，新增】** `QuickReply/MFAppShortcutPerformer`（421，在 QQ 里执行“收付款”快捷操作）与会话无关，并反向 import `SmallWindow/Interaction/MFSmallWindowFunctionCatalog.h` 取请求名与 notify 状态；QuickReply 因此依赖 SmallWindow。

### 6.3 可以保留的良好设计

四个协议接缝；Geometry 与 Core 的纯 C 策略；`MFSmallWindowSessionRegistry` 的“先出计划、后提交”；每平台独立端口 + processGeneration / nonce / TTL / ACK；live-v2 的“每个 revision 完整替换、只在 SpringBoard 内存”；`MFNotificationConversationLookup` 把三个入口收成一个函数；`MFBarrageComposer` / `MFBarrageCoalescer` / `MFBarrageSpringBoardPipeline` 是可单测的独立模块；`MFQuickReplyRetiredData` 这类“删除遗留数据”的一次性逻辑独立成函数并有行为测试。

## 7. 重复逻辑（`tools/audit_coupling.py`，8 行归一化窗口）

| # | 文件对 | 共享窗口 | 处理建议 |
| --- | --- | ---: | --- |
| R4a | `MFQQNotificationIdentityEnvelope.m` ↔ `MFWeChatNotificationIdentityEnvelope.m` | 143 | 抽平台参数化的 Envelope 编解码，平台只保留字段表与 namespace |
| R4b | `MFQQNotificationIdentityMaterial.m` ↔ `MFWeChatNotificationIdentityMaterial.m` | 128 | 同上（key material 读写、HMAC） |
| R11 | `Service+BootstrapHandoff.inc` ↔ `Service+ColdBootstrapHandoff.inc` | 41 | 抽“轮询–截止–取消”骨架 |
| R4d | `MFQQStableSessionPseudonym.m` ↔ `MFWeChatStableSessionPseudonym.m` | 27 | 迁到 425 的 `MFQuickReplyPseudonymKeyMaterial`（R20） |
| R10 | `MFFullscreenShrinkGestureRecognizer` ↔ `MFSystemCornerPanGestureRecognizer` / Corner ↔ `MFSystemMiniGestureRecognizer` / Shrink ↔ Mini | 27 / 21 / 8 | 抽系统手势断言与触点跟踪基类 |
| R4c | 两个 Envelope 头 / 两个 Material 头 | 25 / 15 | 随 R4a / R4b |
| R21 | `MFQQDisplayCapabilityRegistry.m` ↔ `MFWeChatDisplayCapabilityRegistry.m` | 17 | 平台参数化的能力注册表 |
| R19 | `MFDouyinQuickReplyAdapter+Live.inc` ↔ `MFQQQuickReplyAdapter+Inventory.inc`（另 `+Live.inc` ↔ Runtime 6） | 12 | 抽共享的 live 发布器：revision、在途合并、映射记忆、过期应答丢弃（D6 拆类的第一步） |
| R15 | `MFWorkspaceHandoffTransaction` ↔ `MFSmallWindowEnvironment` | 12 | Workspace 打开 / 回桌面两份，随 D2 合并 |
| R14 | `MFIOS17SceneSessionProvider` ↔ `MFSceneSystemBackgroundTransition` / ↔ `MFSceneOwnerHandoffController` | 11 / 10 | 共享的私有 ABI 调用工具（R2） |
| R16 | `MFWeChatSessionInventoryProbe` ↔ `MFWeChatUnreadEventProbe` | 10 | 共享的微信对象读取工具 |
| R12 | `Service replacePresenterDirect:` ↔ `WorkerExecution replacePresenter:` | 逐行 | 删除 Service 回退分支 |
| R20 | 假名密钥：QQ、微信各自的 key material 读写 + 通用 `MFQuickReplyPseudonymKeyMaterial`（只有抖音用） | 三份 | QQ / 微信迁到通用实现，保留现有文件名与格式，固定 / 黑名单不受影响 |
| R2 | 72 个静态取值函数（`MF…Getter` / `…Object` / `…Read` / `…Value`），48 处 `MSHookMessageEx` | 定义分散 | `MFPrivateABI.h`：类型化 getter + 统一 hook 安装与签名校验 |
| R5 | `SBMainWorkspace _handleOpenApplicationRequest:…` | 两处 hook | 一处 hook，多处订阅 |
| R17 | 弹幕最大字数：SpringBoard 合成截断 ↔ App 绘制前截断 | 逻辑重复 | App 端去掉二次截断 |

## 8. 业务设计偏差

| 编号 | 现象 | 影响 | 建议 |
| --- | --- | --- | --- |
| B16【高，新增】 | 设置 › 会话黑名单 › 抖音：预览客户端 `MFBlacklistPreviewConfiguration` 只配了 QQ / 微信；`MeiFlowQuickReplyDouyin` profile 的 `AllowedProcesses` 只有抖音。SpringBoard 端 425 已接受抖音预览请求，但请求根本发不出 | 抖音黑名单永远显示“会话资料未就绪 · 编码”，用户无法分辨要恢复哪个会话（恢复本身可用）。425 的验收要点写了“设置页黑名单能显示名字并恢复”，与实际不符 | 预览客户端加抖音端口与 profile，`MeiFlowQuickReplyDouyin.plist` 的 `AllowedProcesses` 加 `com.apple.Preferences`；补行为测试（预览客户端三平台配置齐全 + profile 与客户端一致） |
| B15【中，新增】 | 每个第三方 App 启动都装 `AVCaptureSession startRunning / stopRunning` 与 `UIApplication openURL:`（新旧两个）共 4 个 hook，监听 12 种通知（7 种生命周期、5 种相机会话），每次都在 App 内写窗口快照 JSON 日志并经 IPC 6 发给 SpringBoard；SpringBoard 对普通事件只在详细日志打开时记录，对相机事件常开记一行 Scene 表层 JSON | 诊断日志采集关闭时也在付出 hook 冲突面、主线程开销与 IPC；与“诊断只在用户打开采集时工作”的设计不符 | App 启动时读 `DiagnosticsVerboseLogging`（或采集状态）决定是否 `MFAppLifecycleDiagnostics start`；SpringBoard 端方向权威探针、启动布局探针、`presentation-abi.plist` 快照同样受该开关控制 |
| B5【中】 | 诊断服务 root `RunAtLoad` + `KeepAlive` 常驻；采集无时长 / 字节上限 | 未采集也常驻；忘关时持续写盘 | launchd 按端口按需启动；超过 N 小时 / N GB 在设置页提醒 |
| B9【低】 | 下沉键盘默认关闭，但每个第三方 App 都装 3 个键盘 hook；弹幕客户端在每个非 Apple App 启动，不看 `BarrageEnabled` | 与其他插件的冲突面 | App 启动时读开关决定是否安装；设置页注明“对新启动的 App 生效” |
| B10【低】 | 主 dylib 常开 `NSLog` 674 处，含每次打开应用的 JSON、相机 / IPC 热路径与约 99 处常开的取证行（`evidence stage=` 等） | 日志噪声；诊断全量采集与 USB 抓日志时放大 | 继续收口：取证与逐帧进 `MFVerboseLog`；决策级保留 |
| B17【低】 | 弹幕拉取方自报 bundle，SpringBoard 以前台资格为准，无法核验调用进程身份（BUSINESS-CONTRACTS §7 已记） | 理论上任意注入进程可拉到当前全屏 App 的弹幕行 | 维持现状；若要收紧，可在回复里带上调用方 PID 与前台 Scene PID 比对 |

已确认不是偏差：弹幕只在横屏全屏 App 中显示（产品决定 2026-10-14）；Dock 只在轻量小窗显示、1 个固定位 + 原生顺序（429 按用户要求删除点击计数）；每平台单账号；抖音极速版只做弹幕来源、不做会话（点按只开 App）。

## 9. 缺陷与死代码

| # | 位置 | 内容 | 处理 |
| --- | --- | --- | --- |
| F1 | `prefs/MFQQBlacklistLivePreviewClient.m` `MFBlacklistPreviewConfiguration`、`layout/Library/libSandy/MeiFlowQuickReplyDouyin.plist` | B16 | 单独出包修复并上机验证 |
| F2 | `SmallWindow/Service/MFSmallWindowService+Router.inc` 通知激活的 `else` 分支（直接按句柄 `enqueueActivationForBundleIdentifier:`） | 425 起三平台都走挑战，`MFSmallWindowBundleUsesLiveNotificationChallenge` 对它们恒为 YES，其他 App 没有会话引用，该分支不可达 | 删除 |
| F3 | `QuickReply/MFQuickSessionDockInteractionPolicy` `MFQuickSessionDockUsesPlatformActivationTransport(liveDisplayChannel, legacyWeChatBundle)` | 生产代码没有调用方，只有测试 | 删除 |
| F4 | live-v2 快照的 `persistedInventoryComplete` 字段 | 429 后恒为 NO，只有黑名单预览的字段集合校验还要求它存在 | 下次改快照协议时去掉 |
| F5 | R12 Dock 绑定回退分支 | 与 `WorkerExecution` 重复，只在 worker 组件缺失时走到 | 随 D1 删除 |

## 10. 优化方案（按风险从低到高）

继续遵守发布纪律：一个包只改一条可验证边界；结构迁移不与全屏视觉 / 时序改动同包；每包完整离线测试。

### 阶段 0：缺陷（1 个包）

F1 / B16：抖音黑名单预览。改两处配置 + 测试，上机看设置页抖音黑名单显示名字与头像。

### 阶段 1：零行为变化的清理（1–2 天，可 1–2 个包）

1. 删死代码 F2、F3（测试同步）。
2. **取证代码分家（D12、B15）**：开发期取证（方向权威探针、启动布局探针、`presentation-abi.plist` 快照、App 内生命周期诊断）统一受 `DiagnosticsVerboseLogging` 控制——关闭时不 `start`、不装 hook、不发脉冲；`MFQQRemoteNotificationRoutePassiveProbe` 先把被路由就绪读取的 `isBasicRouteInstalled` 拆到生产类里。这一步只改日志与诊断，不改功能，与 428 同类。
3. 生产组件按职责改名（只改名不改逻辑）：`MFWeChatSessionInventoryProbe` → `MFWeChatSessionInventory`、`MFWeChatUnreadEventProbe` → `MFWeChatUnreadObserver`、`MFWeChatQuickReplyProbe` → `MFWeChatQuickReplyRuntime`、`MF{QQ,WeChat}NotificationServiceIdentityProbe` → `…NotificationServiceEnvelopeWriter`、`MFWeChatNotificationIdentityProbe` → `MFNotificationIdentityCandidates`、`MFExternalApplicationDiagnostics` → `MFApplicationOpenHooks`。改名会让按路径切片的测试一起改，宜与阶段 3 的测试改造同步做。
4. `MFAppShortcutPerformer` 与功能目录的共享部分（请求名、notify 状态）挪到中立位置（如 `Runtime/MFFunctionShortcutRequest.h`），去掉 QuickReply → SmallWindow 的反向边（D13）。

### 阶段 2：QuickReply 去重（约 1 周，3 个包）

1. **共享 live 发布器**（R19、D6 第一步）：QQ 与抖音的 revision、在途合并、映射记忆、过期应答丢弃、成功后的头像加载排队收成一个对象，两边只提供 item 构建；完成后运行时类按平台拆为 QQ / 抖音两个适配器。
2. **假名密钥统一**（R20、R4d）：QQ / 微信改用 `MFQuickReplyPseudonymKeyMaterial`，沿用现有 `{qq,wechat}-pseudonym-material-v1.bin` 文件与格式，keyID 不变，已有固定 / 黑名单不受影响。
3. **通知身份信封统一**（R4a–c、R21）：Envelope / Material / DisplayCapabilityRegistry 平台参数化，平台只保留字段表、namespace 与 App Group。

### 阶段 3：测试改造（与阶段 1 第 3 项、阶段 4 同步）

把 83 个切片测试按模块改为链接真实编译单元的行为测试（优先 Transport、Dock 协调器、通知查找、SessionRegistry、OpenRoutePolicy、弹幕合成 / 合并）；106 个文本检查只保留“禁止回退”的护栏；测试名与 reason 去掉候选号（D11）。429 的经验：一次删除牵动 30 多个文本测试，这一步决定后续重构的成本。

### 阶段 4：拆万能对象（2–4 周，分多包）

1. **通知模块独立（D3）**：新建 `Notification/`（或 `QuickReply/Notification/`）承接 `MFNotificationSmallWindowController`、`MFNotificationConversationLookup`、`MFNotificationBannerDismissal`、通知对象图遍历；SmallWindow 只经协议提供 `openNotification…IfAdmissible:` / `openBarrage…IfAdmissible:`。
2. **拆 Environment（D2）**：`MFSystemAdapter`（前台 App、方向、Scene 身份、图标、Workspace 打开 / 回桌面、手势注册，合并 R15）、`MFSmallWindowPreferences`（全部偏好键与读写）、`MFSystemOverlayState`（锁屏 / Switcher / 遮挡）；先移动、不改逻辑，下层不再 import `Service/`。
3. **worker 独立（D1）**：`MFSmallWindowBundleSession` 承接 OpenPipeline、SurfaceReadiness、各 Handoff、Close、OpenFailure；删除 `routerMode`、`serviceFacade`、`MFSmallWindowFacadeLookup` 与 R12；Router 改命令接口。每迁一类事务出一个包，按 Mini ↔ 轻量、全屏 ↔ 浮窗、普通关闭三条回归路径验收。
4. **Full → Mini 过渡对象化（D9）**、**Runtime IPC handler 注册（D4）**、**统一 hook 安装（R2、R5）**。

### 不建议做的事

- 不把三平台原生 ABI 合并成通用会话状态机；共享的只应是值层面的传输、假名、投影、身份信封、live 发布。
- 不把 Mini ↔ 轻量、全屏 ↔ 浮窗、普通关闭合并成一个事务；它们的 Scene 所有权不同。
- 不在拆 Service 的包里改全屏视觉时序。
- 不靠改 `.inc` 文件名或搬目录宣称解耦完成；先有行为测试，再搬代码。

## 11. 复核命令

```sh
python3 tools/audit_current_architecture.py
python3 tools/audit_coupling.py --pairs 40          # 依赖边与重复窗口；--edges 列出每条边的文件
grep -c routerMode SmallWindow/Service/*.inc SmallWindow/Service/MFSmallWindowService.m
grep -rln 'MFSmallWindowEnvironment.h' SmallWindow/Core SmallWindow/Scene SmallWindow/Presentation SmallWindow/Interaction
grep -c '^@property' SmallWindow/Service/MFSmallWindowRouter.h SmallWindow/Core/MFSmallWindowSessionContext.h
grep -rhoE '"[a-z0-9-]+-v[0-9]{3}"' Runtime SmallWindow QuickReply Barrage Tweak.xm | sort -u | wc -l
grep -r 'MSHookMessageEx(' Runtime SmallWindow QuickReply Barrage | wc -l
git ls-files Runtime SmallWindow QuickReply Barrage | grep -E '(Probe|Diagnostic|Diagnostics)[^/]*\.(m|inc|c)$'
grep -n 'MF_PORT\|MF_SANDBOX' prefs/MFQQBlacklistLivePreviewClient.m; plutil -p layout/Library/libSandy/MeiFlowQuickReplyDouyin.plist
sh tests/run.sh
```
