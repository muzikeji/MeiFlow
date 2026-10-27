# 2026-10-21 架构审查：实际架构、文档核对、重复逻辑、业务偏差与解耦

日期：2026-10-21。基线：`main` = `4ce2896`（`control` = `1.0.4-001`，工作树干净）。本文取代 2026-10-19 审查（基线 436，`git show ae701c7:docs/AUDIT-2026-10-19-ARCHITECTURE-REVIEW.md`），沿用其编号（D = 结构、R = 重复、B = 业务、F = 缺陷 / 死代码、M = 文档不符），新增问题接着往下编：D19–D22、R28–R29、B36–B37、F7–F9、M21–M32。

验证状态：本文的全部数字由 §11 的命令在 `4ce2896` 上复算；完整 `sh tests/run.sh` 的最近一次结果见 [BASELINE](BASELINE.md)（1.0.4-002 候选树，4 分 18 秒）。本轮没有做设备内操作；设备证据沿用 HISTORY 437–464 与 1.0.2-001 至 1.0.2-004 各行。其余结论来自源码阅读与可复算统计。

## 1. 结论

1. **文档在事实层面仍与代码一致，但“看起来不符”有真实原因。** 本次逐条核对了 ARCHITECTURE、BUSINESS-CONTRACTS、BASELINE、CONSTRAINTS 和六个模块 README 里能用代码验证的断言：`%ctor` 分派、8 个全局 IPC 消息、9 个会话端口消息、5 个 libSandy profile、全部设置键与默认值、功能直达链接、以及上轮列出的 60 余个业务常量，全部与 `4ce2896` 相符。真正不符的 12 处（§4，M21–M32）里，10 处是 436 之后 28 个包（437–464、1.0.1–1.0.4）带来的数字与清单漂移，2 处是事实错误（Runtime README 仍写“只允许 iOS 17.1.1”；ARCHITECTURE §5 / §9 漏掉 454 的裁决记录文件与 1.0.3 的“使用说明”行）。“基本不符”的观感来自 M21：除 prefs/README 与 docs/README 外，每份文档的头一行仍写“核对日期 2026-10-19、基线 0.8.8-436”，而包已经是 1.0.4-001——读者第一眼就被告知文档过时，即使正文多数已随包更新。本次把头部、数字和漏项全部改正。
2. **解耦的真实状态：对象已经拆出来，职责没有搬过去（D19，新增，高）。** 436 之后 `MFSmallWindowRouter` / `Worker` / `WorkerExecution` / `FacadeLookup` 四个类都在，但 21 个 `.inc` 切片仍然写 `self.pendingOpenRequests`、`self.workersByBundle`、`self.lockStateRecoveryWitness*`；`MFSmallWindowService.m` 用 120 个转发访问器（第 736–1076 行）把这些名字转到 `routingComponent`，`workersByBundle` 每次访问都新建一个 `MFSmallWindowFacadeLookup` 字典伪装（切片里 69 处），Worker 与 Service 外观互相强持有、由 Router 在下一轮主循环拆环。这意味着 Router 目前只是“状态袋换了个对象放”，不是 D14 要的“每片拥有自己的状态”。好消息是：正因为所有访问都经同一组转发器，把切片里的 `self.<根状态>` 机械改写成 `self.routingComponent.<根状态>` 可以脚本完成、零行为变化，之后 120 个转发器、FacadeLookup 和 5 个空 setter（F8）可以整体删除——这才是 D14 第一刀的正确起点（§10 阶段 1）。
3. **组合根藏在切片里（D20，新增，中）。** `Service+Lifecycle.inc` 的 `start`（第 360–782 行，423 行）同时做两件事：把 TaskBridge、RouteObserver、OwnerHandoffController、Launcher 的 7 个回调接到 Service 上（接线），以及决定“横屏宿主回桌面就关窗”（452/453 的业务策略，写在 frontDisplay 回调里）。接线应独立成一个组合对象，策略应回到 worker 方法；现在两者混在一个 400 行的方法里，是读代码时最难找到“谁调谁”的地方。
4. **一个诊断头文件加了 20 条跨模块边（D21，新增，中）。** 439 为定位 B25 加的 `Runtime/MFLiveObjects.h` 被 23 个按窗对象的类 import，带来 Scene → Runtime 9、Presentation → Runtime 6、Core → Runtime 3、Service → Runtime 2 共 20 条边；`SmallWindow/Core` 对 Runtime 的依赖从 0 变成 3，全部来自它。头文件里是弱定义函数，每个编译单元各复制一份。它已经完成使命（B25 根因在 441 修复并实测通过），应降为一个 `.m` 或只在详细日志打开时计数。
5. **重复逻辑**：上一轮 R10、R11、R12、R14–R17、R19、R21–R27 全部仍在，数字不变（§7）；R25 的锁屏 Darwin 观察从 3 处变 4 处（454 给 Launcher 又加了一处，R28）；新发现 R29：通知对象图遍历的子节点 selector 表（`notificationRequest / request / bulletin / …`）在三个文件各写一份。
6. **业务设计偏差**：上轮的 B5、B17、B19、B21、B22 仍开放；B23–B35 全部已改，验收记录在 HISTORY 437–464 行与 1.0.2-004 的两机验收。新增两项小偏差（§8）：B36 Dock 点头像的激活期限 4 秒、通知进会话 6 秒，同一动作两个期限；B37 相机名单每次角色变化都在 SpringBoard 主线程同步写一份只供诊断归档的 plist。
7. **测试**：295 个脚本中 186 个编译真实代码（其中 100 个先从生产源码切文本）、109 个只做文本检查、62 个 `.m.in` 模板，`run.sh` 覆盖全部脚本；四个脚本读取文档（`MFSettingsLayoutTests`、`MFUserGuideSourceTests`、`MFOutsideDoubleTapCloseSourceTests`、`MFBarrageTapOpenSourceTests`），本次文档改动后全部通过（§11）。

## 2. 方法

| 手段 | 内容 |
| --- | --- |
| 编译集合 | `python3 tools/audit_current_architecture.py`：四个目标的编译单元、引号 include 闭包、未进入闭包的源文件 |
| 依赖与重复 | `python3 tools/audit_coupling.py --pairs 40 --edges`：跨模块引号 import 边（含逐条明细）；8 行归一化窗口的文件对 |
| 测试分层 | `python3 tools/audit_tests.py` |
| 定向统计 | `routerMode`、属性数、转发访问器、`workersByBundle` 访问次数、`NSLog` / `MFVerboseLog` 按目录、`MSHookMessageEx`、selector / 类名字符串、取值辅助函数副本、CFPreferences 读取点、bundle id 字面量、锁屏观察者、候选号（命令见 §11） |
| 逐条核对 | `Tweak.xm` 全文；Runtime 全部头文件与 `MFInterprocessBridgeCore` 的服务端回调、相机 daemon / 名单、App 开关快照、恢复出厂、应用打开 hook 与原生路由；Barrage 全部头文件与 SpringBoard 管线、桥、客户端；QuickReply 的 Transport 头文件与服务端状态、共用运行时的类扩展、共享 live 发布、Dock 协调器、平台识别、微信侧头文件；SmallWindow 的 Service 全部头文件与 `MFSmallWindowService.m` 全文、Router / Worker / WorkerExecution / FacadeLookup 全文、Router / Lifecycle / Close 切片、Core 全部头文件与 Coordinator 方法表、四个协议接缝、Scene / Presentation / Interaction 头文件、通知开窗控制器与查找全文；设置页根 plist、根控制器、使用说明 plist；`layout/` 全部文件；三个 Makefile 与 `build.sh`；四个读文档的测试脚本 |
| 未做 | 逐行审阅 `MFIOS17SceneSessionProvider`（7,491 行）、`MFSmallWindowShellPresenter`（6,638）、`MFSceneOwnerHandoffController`（5,851）、`MFSmallWindowLauncherController`（2,768）的实现体（只看了方法表、静态函数数与类扩展属性数）；设备内操作 |

## 3. 规模（1.0.4-001，可复算）

| 指标 | 数值 |
| --- | ---: |
| `MeiFlow.dylib` / `MeiFlowCamera.dylib` / `MeiFlowPrefs` / `meiflow-diagnostics` 编译单元 | 179 / 5 / 18 / 5 |
| 四目标去重编译单元 | 197 |
| 引号 include 闭包 | 454 文件 / 113,361 行 |
| 主 dylib 编译单元行数（不含 `.inc`） | 80,396 |
| `.inc` 切片 | 32 个 / 19,388 行：SmallWindow/Service 21 / 13,697；QuickReply 10 / 5,649；Runtime 1 / 42 |
| `MFSmallWindowService` 本体 + 21 个 `.inc` | 14,882 行 |
| 产品目录内未进入闭包的源文件 | 0 |
| 主 dylib 常开 `NSLog` / 受开关控制的 `MFVerboseLog`（编译单元 + `.inc`） | 586 / 162 |
| 单文件最大 | `MFIOS17SceneSessionProvider` 7,491（52 个方法、48 个静态函数、类扩展 72 个属性）、`MFSmallWindowShellPresenter` 6,638（193 / 11 / 121）、`MFSceneOwnerHandoffController` 5,851（61 / 26 / 103）、`MFSmallWindowLauncherController` 2,768（71 / 9 / 66）、`MFPlatformQuickReplyTransport` 2,508、`MFDouyinQuickReplyAdapter.inc` 2,231、`MFPlatformQuickReplyRuntime` 2,199、`MFSceneTaskLifecycleBridge` 2,185、`Service+Router.inc` 1,980、`MFKeyboardCarrierController` 1,951、`MFInterprocessBridgeCore` 1,824、`MFSmallWindowEnvironment` 1,728 |
| 私有 ABI 访问面 | selector 查找 412、`NSClassFromString` 230、`objc_msgSend` 247、不同私有 selector 字符串 55、不同私有类名 54、静态取值函数 114、`MSHookMessageEx` 48 处 / 15 文件、extern 声明 10 份、Logos `%hook` 7 组（只在 `Tweak.xm`） |
| Service 外观 | `routerMode` 60 处；Router 60 个公开属性（53 个可写）；Context 99 个属性；`MFPlatformQuickReplyRuntime` 类扩展 111 个属性；转发访问器 120 个（`MFSmallWindowService.m` 第 736–1076 行）；切片访问 `workersByBundle` 69 处；`self.routerMode ? self : self.router` 17 处 |
| 偏好读取 | 11 个文件直接调 `CFPreferencesCopyAppValue` / `CopyMultiple`；`preferences.changed` 有 5 个独立观察者 |
| `tests/` 文件 / `*.sh` / 编译 / 切片 / 文本 / `.m.in` / 未被 `run.sh` 调用 | 488 / 295 / 186 / 100 / 109 / 62 / 0 |

按目录（`.m/.h/.c/.inc`）：Runtime 50 个 / 5,892 行，Barrage 22 / 2,285，QuickReply 131 / 29,654，SmallWindow 224 / 72,707（Core 5,009、Geometry 3,643、Scene 22,955、Presentation 11,500、Interaction 10,624、Service 18,976），prefs 22 / 1,953，Diagnostics 3 / 486，`Tweak.xm` 373。主 dylib 按 `Makefile` 分组：Runtime 15 / 3,775（含 `MFFactoryReset`），Barrage 11 / 1,994，QuickReply 57 / 21,184，Core 16 / 3,823，Geometry 18 / 2,512，Scene 24 / 21,947，Presentation 10 / 10,854，Interaction 18 / 9,466，Service 9 / 4,468。

常开 `NSLog` 按目录：QuickReply 253、SmallWindow/Service 107、Runtime 69、SmallWindow/Scene 69（另 `MFVerboseLog` 95）、Presentation 36、Interaction 34、Barrage 21、Core 1、Geometry 0、prefs 3。QuickReply 一个目录占主 dylib 常开日志的四成以上，是下一轮“日志门”的首选目标。

### 3.1 实际的进程拓扑

与上轮相同：代码运行在 8 种进程角色里（SpringBoard、设置 App、所有第三方 UIKit App、微信 / QQ / 抖音、QQ 与微信通知扩展、`mediaserverd`、root 诊断服务），三个功能目录每个都横跨多个进程，跨进程只有四条通道（全局端口 8 个消息、三个会话端口 9 个消息、诊断端口 7 个操作、notify 状态 + Darwin 通知），没有任何原生对象跨进程。表与通道细节见 ARCHITECTURE §2–§4；1.0.2 起每个进程角色在 iOS 16 / 17 上按方法合同分代、运行时选择（`compat/`）。

## 4. 文档与代码不符（本次已改正）

| # | 旧文档说法 | 代码事实 |
| --- | --- | --- |
| M21 | ARCHITECTURE、BUSINESS-CONTRACTS、DEVELOPMENT 与 Runtime / SmallWindow / QuickReply / Barrage 四个 README 的头一行：“核对日期 2026-10-19，基线 `0.8.8-436`”；docs/README 写按 `1.0.2-004` 核对 | 包为 `1.0.4-001`（`4ce2896`）；正文多数已随包更新，只有头部没有。本次统一改为按 `1.0.4-001` 核对 |
| M22 | Runtime README：`MFRuntimeSupport`“只允许 iOS 17.1.1” | 1.0.2 起 `MFMeiFlowOperatingSystemVersionIsSupported` 接受主版本 16 或 17（`MFRuntimeSupport.m`） |
| M23 | Runtime README 没有 `MFLiveObjects.h`；SmallWindow README 的 Interaction 清单没有 `MFLauncherVisibilityLog`，数量“17 / 9,169” | 439 加了 `Runtime/MFLiveObjects.h`（header-only 存活计数，23 个类 import）；454 加了 `Interaction/MFLauncherVisibilityLog`，Interaction 为 18 / 9,466 |
| M24 | ARCHITECTURE §1：`MeiFlowPrefs.bundle` 16 个编译单元（9 个本目录 `.m`） | 1.0.3 加 `MFUserGuideController` / `MFUserGuideModel`：18（11 个本目录 `.m`） |
| M25 | ARCHITECTURE §3 的行数：`Tweak.xm` 341、Runtime 3,682、QuickReply 21,120、Core 3,792、Scene 21,737、Presentation 10,516、Interaction 9,169、Service 4,464 + 13,555 | 373、3,775、21,184、3,823、21,947、10,854、9,466、4,468 + 13,697（§3） |
| M26 | ARCHITECTURE §5 持久化表没有 `com.xcode.meiflow.launcher-visibility.plist`（454）与 `UserGuideSeenVersion`（1.0.3）；§9 根页“六组”没有顶部的“使用说明”行 | 两者都在代码里：`MFLauncherVisibilityLogPath`（最近 120 条裁决，重置时删除）、`MFRootListController presentUserGuideIfNeeded`（写 `UserGuideSeenVersion`）；`Root.plist` 第一组就是“使用说明” |
| M27 | ARCHITECTURE §10 边数：Presentation → Geometry 21、prefs → Runtime 10；Runtime 入边 Service / Scene / Presentation 14 / 8 / 7 | 22、11；16 / 17 / 13（其中 `MFLiveObjects.h` 贡献 2 / 9 / 6，D21） |
| M28 | ARCHITECTURE §11：Probe / Diagnostic 文件 9,032 行 | 24 个、9,120 行 |
| M29 | BASELINE：编译真实源码的脚本 185 | 186（`tools/audit_tests.py`） |
| M30 | DEVELOPMENT 的“当前状态”停在 2026-10-15 的 354–436 叙述；1.0.x 的状态只在表格行里 | 补 1.0.1–1.0.4 一条；同时指出结构问题：404 至 1.0.4 的逐包行已有约 110 KB，是 CONSTRAINTS §9 不再单独成文的“逐包发布记录”换了个地方（建议见 §10 阶段 0） |
| M31 | 2026-10-19 审查 §8 的 B32–B35 标“待真机验收” | 457–464 的验收记录在 DEVELOPMENT 对应行；1.0.1-001 即 464 的代码，1.0.2-004 于 2026-10-21 在两台真机按清单验收通过（BASELINE）。本文 §5 按此更新 |
| M32 | docs/README、README、BASELINE、Diagnostics / Barrage / Runtime README 指向 2026-10-19 审查 | 改指本文 |

BUSINESS-CONTRACTS 的行为描述与代码一致（含 1.0.3 使用说明、1.0.4 双击窗外关闭）；只改了头部。CONSTRAINTS 无需改动。

## 5. 上一轮（2026-10-19）问题的当前状态

| 编号 | 内容 | 状态（1.0.4-001） |
| --- | --- | --- |
| D1 | `MFSmallWindowService` 一类两角 | 仍成立：`routerMode` 60、Service + 21 个 `.inc` 14,882 行、Context 直接赋值 262 处；具体形态见 D19 |
| D2 | `MFSmallWindowEnvironment` 被下层依赖 | 仍成立：21 个文件（Scene 10、Interaction 6、Presentation 4、Core 1） |
| D3 | 通知业务住在 `SmallWindow/Interaction` | 仍成立：4 个文件，对 QuickReply 6 条边 |
| D4 | Runtime IPC 单体 | 仍成立：1,824 行、8 个消息一个回调、服务由 `MFBarrageEventBridge startSpringBoardServer` 启动；细节见 D22 |
| D5 / D12 | 文件名与职责不符、取证代码在产品目录 | 门控已核对（取证只在详细日志打开时）；改名未做（24 个 Probe / Diagnostic 文件、9,120 行） |
| D6 | QQ / 抖音共用运行时类 | 仍成立：类扩展 111 个属性、10 个 `.inc` include（7 个适配器 / 管线切片 + 共享 live 发布 + 激活管线 + 未读管线） |
| D9 | Full → Mini 过渡对象化 | 未做 |
| D11 | 候选号进入标识符 | 仍成立：100 个带 `-vNNN` 的 reason 字符串；24 个测试文件名带三位数字 |
| D13 | `MFAppShortcutPerformer` 反向依赖 SmallWindow | 仍成立（QuickReply → SW/Interaction 1） |
| D14 | `.inc` 文本拼装是万能对象的根因 | 仍成立：32 个 `.inc` / 19,388 行进 3 个编译单元；第一刀的起点改为 D19（§10） |
| D15 | QuickReply 平铺 131 个文件、5 种进程角色 | 仍成立 |
| D16 | Runtime / Barrage 目录名与内容不符 | 仍成立 |
| D17 | 私有 ABI 访问没有统一入口 | 仍成立：412 / 230 / 247 / 55 / 54 / 114 / 48 / 10（§3） |
| D18 | 偏好读取 5 套机制 | 仍成立：11 个文件直接读 CFPreferences，5 个 `preferences.changed` 观察者 |
| R10 / R11 / R15 / R16 / R19 | 手势识别器、冷热 Bootstrap、Workspace 打开两份、微信对象读取、QQ ↔ 抖音库存 | 仍成立（27 / 21 / 8、41、12、10、12） |
| R12 / F5 | Dock 绑定在 Service 与 WorkerExecution 两份 | 仍在：`replacePresenterDirect:` 第二段（`MFSmallWindowService.m` 第 1144–1156 行）与 `WorkerExecution replacePresenter:` 逐行相同 |
| R14 / R21 / R27 | provider ↔ 后台切换 / 交接控制器；两个能力注册表；轻量几何 ↔ 横屏原生几何等四对 | 仍成立（11 / 10、11、10 / 8 / 7 / 7） |
| R17 | 弹幕最大字数两次截断 | 仍成立 |
| R22 / R3 | 类型校验后 `objc_msgSend` 的辅助函数 20 份；`MSHookMessageEx` extern 10 份 | 仍成立。本次核对到的具名副本：`MFContentLayoutObject`（Runtime 头文件，被当作通用 getter）、`MFCameraIdentityGetter`、`MFNativeMethod` / `MFNativeBool`、`MFNotificationObjectByCallingSelector`、`MFLookupObject`、`MFWeChatIdentityReadObject`、`MFSystemGestureObjectGetter`、`MFPresentationContinuityEvidence`、`MFBulletinSectionInfo` 的三段 |
| R23 / R24 / R26 | 平台名映射 3 处；前台 Scene 枚举两份；三平台 bundle 字面量 | 仍成立（3；`MFHasActiveForegroundWindowScene` ↔ `MFSceneHostSelection`；30 处 / 10 文件，含 Dock 协调器的 `sharedCoordinator` = 微信硬编码与偏好重载的三平台字面量） |
| R25 | 锁屏 Darwin 观察 | 3 → 4 处，见 R28 |
| B5 | 诊断服务 root 常驻、无上限 | 仍成立（`RunAtLoad` + `KeepAlive`） |
| B17 | 弹幕拉取方自报 bundle | 仍成立（维持现状） |
| B18 / B20 | 下拉对所有 App 开窗；Dock 长按 3 秒 | 产品决定（2026-10-19） |
| B19 / B21 / B22 | 两个无界面弹幕键；第三个 App 退掉旧 Mini 无提示；微信假名密钥进备份 | 仍开放（DEVELOPMENT P5） |
| B23 | 相机名单在 SpringBoard 主线程停顿时丢授权 | 437 修；真机 439 live 路线通过，`route=cached` 留作日常观察 |
| B24 | 微信首次清单枚举落在启动看门狗窗口 | 438 / 439 修；真机 439 验收通过 |
| B25 | SpringBoard 按窗泄漏（ARC 家族 selector） | 441 修；真机实测 4 次开关窗后满屏 IOSurface 0、footprint 172 MB |
| B26 | 扫一扫在全屏下滑缩 Mini 后冻结 | 448 根因修复；真机 2026-10-20 12:25 验收通过 |
| B27–B29 | Apple UI 服务装客户端；过渡后键盘留在小窗；键盘状态拉取过早放弃 | 444 / 445 修；真机验收见 HISTORY 445 行 |
| B30 / B31 | 黑名单头像黑角；横屏开窗非满高 | 449、451 / 452 修 |
| B32–B35 | 翻转黑幕 / 小熊猫丢失、小窗翻转异常、键盘随旋转错位 | 453–464 改（Launcher、overlay、键盘载体、接管画布与幕布窗口全部锁竖屏、按显示空间重摆）；验收记录在 HISTORY 457–464 行；1.0.2-004（含这些改动）于 2026-10-21 两机验收通过 |
| F6 | `MFPlatformABIRegistryBindingTests.sh` 未被 `run.sh` 调用 | 已修（2026-10-19） |
| M12–M20 | 上轮文档不符 | 已改正（2026-10-19） |

## 6. 解耦核对

### 6.1 依赖方向（`tools/audit_coupling.py`，引号 import 跨模块边）

| 方向 | 边数 | 说明 |
| --- | ---: | --- |
| SW/Service → SW/Core / Scene / Geometry / Presentation / Interaction | 21 / 14 / 11 / 7 / 3 | 根编排依赖所有子目录 |
| SW/Presentation → SW/Geometry / Core / Interaction / Scene | 22 / 3 / 3 / 2 | ShellPresenter 直接取 Mini / 轻量识别器单例（2 处） |
| SW/Scene / Interaction / Presentation / Core → SW/Service | 10 / 10 / 4 / 1 | 21 条是 `MFSmallWindowEnvironment.h`；另 4 条是 Interaction → `MFSystemLockState.h` ×3、`MFSmallWindowService.h` ×1 |
| SW/Core → SW/Presentation / Scene | 3 / 3 | Coordinator / ServiceSupport / SessionContext 引具体类型 |
| SW/Scene → SW/Presentation / Core | 4 / 6 | 四个 provider 引 `MFSceneSurfaceContainerView` |
| SW/Interaction ↔ SW/Presentation | 2 / 3 | 双向 |
| SW/Interaction → QuickReply | 6 | 通知查找与开窗控制器 |
| SW/Service → QuickReply / Barrage | 5 / 1 | Transport、Dock 协调器、平台识别；弹幕资格 |
| SW/Presentation → QuickReply | 2 | Dock 宿主协议与 Dock 视图 |
| QuickReply → SW/Geometry / SW/Interaction | 1 / 1 | Dock 视图 → 附件布局头；`MFAppShortcutPerformer` → 功能目录头（D13） |
| Runtime ← SW/Service / Interaction / Scene / Presentation / Core / Barrage / QuickReply / prefs / Diagnostics / Tweak | 16 / 9 / 17 / 13 / 3 / 9 / 9 / 11 / 4 / 13 | Runtime 仍是唯一被所有模块单向依赖的目录；Scene 17、Presentation 13、Core 3 里分别有 9 / 6 / 3 条只因 `MFLiveObjects.h`（D21） |
| `Tweak.xm` → Runtime / Barrage / QuickReply / SW（Interaction 2、Service 2、Presentation 1） | 13 / 4 / 8 / 5 | 只做分派与接线 |

工具口径说明：`audit_coupling.py` 的文档字符串写“一条边 = 一对不同的（源文件，被引用文件）”，实现按 include 行计数；`MFSmallWindowService.m` 第 10 行与第 13 行重复 import 了 `Runtime/MFContentLayout.h`，所以 Service → Runtime 按行是 16、按对是 15（F9）。本文沿用工具输出的按行数。

### 6.2 主要问题

**D19 Router / Worker 迁移停在半路：状态搬了家，职责没有【高，新增】** 事实：`MFSmallWindowService.m` 第 736–1076 行是 120 个 getter / setter，每个只做 `return [self routingComponent].x` / `[self routingComponent].x = v`（`routingComponent]` 出现 113 次）；`workersByBundle` 的 getter 每次调用都 `[[MFSmallWindowFacadeLookup alloc] initWithRouter:…]`，切片里访问它 69 次（含 `for (worker in self.workersByBundle.allValues)` 这类每次遍历都新建一个字典对象的写法，F7）；`setSessionRegistry:`、`setRetainedBackgroundTasks:`、`setWorkersByBundle:`、`setPendingLauncherInteractionEvents:`、`setRouterMode:` 五个 setter 是空实现且全仓无调用（F8）；worker 外观 `initWorkerWithBundleIdentifier:router:` 让 Worker 与 Service 互相强持有，Router 的 `detachWorker:` 用 `dispatch_async` 到下一轮主循环才拆环（DEVELOPMENT P2 的“引用环”条目就是它）。切片里还有 17 处 `MFSmallWindowService *root = self.routerMode ? self : self.router` 与 8 处 `self.router.`，说明切片仍把“根”当成另一个 Service 实例而不是 Router。后果：Router 自己只在注册 / 注销 Worker 与诊断快照里碰 `workersByBundle`、`sessionRegistry` 和几个计数，其余 50 余个属性全部只被切片经转发器读写，它只是被动的字段集合；任何一片仍能改任何根状态，D14 的诊断（“切片不是 category，共享同一个类扩展的全部私有状态”）在加了 Router 之后一个字都不用改。建议（§10 阶段 1 第 1 项）：用脚本把 21 个切片里对根状态的 `self.<name>` / `root.<name>` 改写成 `self.routingComponent.<name>`（名字表就是那 120 个转发器），删除转发器、`MFSmallWindowFacadeLookup` 与 5 个空 setter，`workersByBundle` 改为 Router 的只读 `NSDictionary<NSString *, MFSmallWindowWorker *>` 并让切片通过 `worker.serviceFacade` 取外观。这一步零行为变化、可逐切片 diff，做完之后切片对根状态的每次读写都显式经过 `routingComponent`，D14 的“把 Router.inc 搬进 AdmissionController”才有一条清楚的边。

**D20 组合根写在 `Lifecycle.inc` 的 `start` 里【中，新增】** `start`（第 360–782 行）依次：延迟 3 秒预热接管画布与三平台方向记录；注册 6 个 NSNotification 观察；清理旧报告键；按详细日志启动方向探针；给 `MFSceneTaskLifecycleBridge` 装 frontDisplay / sceneDidDestroy 两个块；给 `MFWorkspaceRouteObserver`、`MFSceneOwnerHandoffController` 各装一个块；给 Launcher 装 launch / appSelectionExpansion / fullscreenShrinkIntentWillCommit / fullscreenShrinkCandidateSample / fullscreenShrinkProgress / interactionEvent 六个块；扫一遍可见 Switcher 窗口；注册两个 Darwin 观察；启动横屏横向位置重置请求。其中 frontDisplay 块里写死了 452 / 453 的“横屏宿主回桌面即关窗”判定（`leftToHome && landscapeWindow`），fullscreenShrinkProgress 块里写了整个 Full → Mini 的手指跟踪推进（D9 的内容）。接线与策略混在一个 423 行的方法里，是 SmallWindow 里“谁在调谁”最难回答的地方。建议：接线部分抽成 `MFSmallWindowComposition`（只做 set handler / install hooks，每个回调一行转交），两段策略分别回到 worker 的 `handleFrontDisplayDidChange:` 与 D9 的过渡对象。

**D21 `Runtime/MFLiveObjects.h` 把诊断计数变成 20 条跨模块边【中，新增】** 439 为 B25 加的 header-only 存活计数（`__attribute__((weak))` 函数 + `MF_LIVE_OBJECTS_TRACK` 宏）被 Core 3、Scene 9、Presentation 6、Service 2 共 20 个文件 import。它是 `SmallWindow/Core → Runtime` 全部 3 条边的来源，也把 Scene → Runtime 从 8 推到 17。B25 的根因（441）已修并实测通过，这些计数现在只在关窗日志与根报告里出现。建议：改为 `Runtime/MFLiveObjects.m` + 一个只声明宏的头文件，宏在 `MFVerboseLoggingEnabled()` 为否时不计数；或者保留 header 但把 20 个 import 收到 `MFLiveObjects` 只被 `MFSmallWindowReportStore` 与 Close 切片引用（计数挂在 Coordinator 的 alloc / dealloc 一处）。

**D22 全局 IPC 的静态状态跨消息族混用【低，新增，D4 的具体形态】** `MFInterprocessBridgeCore.m` 第 920 / 936 / 963 行用名为 `MFInterprocessKeyboardServerIdentifier` 的静态量充当弹幕拉取的 `serverIdentifier`（它实际是整个端口的会话标识）；99 个文件级静态变量里，弹幕、前台状态、键盘三族各自的 `…Started` / `…Queue` / `…Scheduled` 并排放着，`@synchronized (MFInterprocessBridgeCore.class)` 一把锁保护全部。D4 的建议（handler 注册 + 每族一个状态对象）不变；改名 `MFBridgeServerIdentifier` 是零风险的第一步。

D1–D4、D6、D9、D11、D13–D18 见 §5，评估未变。

### 6.3 可以保留的良好设计

与上轮相同的清单之外，本次新确认：`MFSmallWindowSessionRegistry` 的计划 / 提交分离在 1.0.4 的“双击窗外关闭”里没有被绕开（关闭仍走 `Close`，只是识别器多给一种意图）；1.0.2 的分代做法（`compat/` 清单 + 调用点按类型编码选代，没有版本号分支）让 iOS 16 适配只改了 Scene 几何、横幅 hook、冷开门禁三处；`MFAppClientPolicy.h` 用 Info.plist 事实（路径、图标、hidden 标签）而不是名字后缀排除 Apple UI 服务；`MFNativeApplicationRouter` 的函数直达预约带交付回调，QQ 收付款的三跳（URL → 小窗 → App 内快捷操作）每跳都有超时；`MFLandscapeHorizontalResetRequest` 把设置页的“写请求 / SpringBoard 执行 / 结果回显”做成跨重启的状态机；`MFUserGuideModel` 把说明文案与“按版本只弹一次”的规则放在可离线测试的 Foundation 层。

## 7. 重复逻辑

`tools/audit_coupling.py` 8 行归一化窗口（前 25 对）与人工发现：

| # | 位置 | 共享 | 处理建议 |
| --- | --- | ---: | --- |
| R11 | `Service+BootstrapHandoff.inc` ↔ `Service+ColdBootstrapHandoff.inc` | 41 | 抽“轮询–截止–取消”骨架 |
| R10 | `MFFullscreenShrinkGestureRecognizer` ↔ `MFSystemCornerPanGestureRecognizer` / Corner ↔ `MFSystemMiniGestureRecognizer` / Shrink ↔ Mini | 27 / 21 / 8 | 抽系统手势断言与触点跟踪基类 |
| R22 | 类型校验后 `objc_msgSend` 的辅助函数 | 20 个文件（具名清单见 §5） | 随 D17 收进 `MFPrivateABI.h`；控制器与查找两份逐字相同，可立即合并 |
| R19 | `MFDouyinQuickReplyAdapter+Live.inc` ↔ `MFQQQuickReplyAdapter+Inventory.inc` | 12 | 两边注册通知身份回调的样板；拆适配器时处理 |
| R15 | `MFWorkspaceHandoffTransaction` ↔ `MFSmallWindowEnvironment` | 12 | Workspace 打开 / 回桌面两份，随 D2 合并 |
| R21 | `MFQQDisplayCapabilityRegistry` ↔ `MFWeChatDisplayCapabilityRegistry` | 11 | 各自就绪条件与类样板，可不处理 |
| R14 | `MFIOS17SceneSessionProvider` ↔ `MFSceneSystemBackgroundTransition` / ↔ `MFSceneOwnerHandoffController` | 11 / 10 | 共享私有 ABI 调用工具（D17） |
| R16 | `MFWeChatSessionInventoryProbe` ↔ `MFWeChatUnreadEventProbe` | 10 | 共享微信对象读取工具 |
| R27 | 轻量几何 ↔ 横屏原生几何 / 运行时 ↔ QQ 头像加载 / 抖音适配器 ↔ 微信路由 / 微信头像 ↔ 昵称 | 10 / 8 / 7 / 7 | 同上轮 |
| R23 | 平台名字符串映射（`@"qq"` / `@"douyin"` / `@"wechat"`） | 3 处（`MFNotificationSmallWindowController`、`MFNotificationConversationLookup`、`MFPlatformQuickReplyHookCoordinator` 的日志行） | 改用 `MFQuickReplyPlatformIdentifier` |
| R24 | 前台 Scene 枚举 | 2 份（`MFHasActiveForegroundWindowScene` ↔ `MFSceneHostSelection`） | 弹幕客户端改用 `MFSceneHostSelection` |
| R28【新增，R25 更新】 | `com.apple.springboard.lockstate` 观察 | 4 处：`MFSmallWindowService.m`（Darwin 观察 → Launcher `reloadPreferences` + 锁屏恢复）、`Lifecycle.inc`（`notify_register_check` 只为读状态）、`MFKeyboardCarrierController`、`MFSmallWindowLauncherController`（454，`notify_register_dispatch`，再次 `reloadPreferences`） | 一处观察、`MFSystemLockState` 发一条 NSNotification；Launcher 现在每次锁屏变化被 `reloadPreferences` 两次 |
| R29【新增】 | 通知对象图遍历的子节点 selector 表 `notificationRequest / request / bulletin / bulletinRequest / notificationContent / content / representedObject` | 3 份：`MFNotificationSmallWindowController`（找 section，28 节点上限）、`MFWeChatNotificationIdentityProbe`（身份候选）、`MFNotificationIdentityEnvelope`（信封） | 一个 `MFNotificationObjectGraph` 遍历器，三处只给访问块 |
| R26 | Dock 协调器与其他 9 个文件的三平台 bundle 字面量 | 30 处 / 10 文件 | 改用 `MFQuickReplyPlatformFromBundleIdentifier` / `MFConstants.h` |
| R12 | `Service replacePresenterDirect:` 回退段 ↔ `WorkerExecution replacePresenter:` | 逐行 | 删除回退段（F5） |
| R17 | 弹幕最大字数两次截断 | 逻辑重复 | App 端去掉二次截断 |
| R3 | `MSHookMessageEx` extern 声明 | 10 份 | 随 D17 |

## 8. 业务设计偏差

| 编号 | 现象 | 影响 | 建议 |
| --- | --- | --- | --- |
| B36【低，新增】 | 同一个“让 App 导航到会话”的命令有两个期限：Dock 点头像走 `MFQuickSessionDockCoordinator` 的 `MFQuickSessionActivationTimeToLive = 4.0`，通知下拉 / 弹幕点按走 `MFSmallWindowService` 的 6.0（414 起，注释写明覆盖“App 就绪等待 ≤1.5 秒 + settle 3 秒”） | Dock 路径里 App 已在轻量窗，4 秒只比 App 侧的 settle 期限（微信 `MFWeChatSourceRouteTimeout = 3.0`、QQ / 抖音 `MFObservedActivationDeadlineSeconds = 3.0`）多 1 秒；主线程稍有停顿就会出现 SpringBoard 先超时、App 后 ACK 的“负 ACK 但已到达” | 两处改用一个常量（放 `MFQuickReplyLimits.h`），值取 6 秒；或 Dock 用 settle + 1.5 秒的派生值 |
| B37【低，新增】 | `MFCameraAccessState publishEntries:enabled:` 每次名单变化都在 SpringBoard 主线程 `writeToFile:atomically:` 写 `com.xcode.meiflow.camera-state.plist`；该文件只被诊断归档收集，运行时读取走 IPC（ARCHITECTURE §5） | 每次小窗角色变化多一次主线程 plist 写（原子写 = 临时文件 + rename）；在全屏 ↔ 浮窗的动画窗口里发生 | 只在详细诊断日志打开时写，或改为诊断服务从 IPC 快照取 |
| B38【低，新增，2026-10-26 R14 时发现，已修】 | `Runtime/MFPrivateABI.h` 的共享整数 getter 对 "qQlLiI" 一律按 `NSInteger (*)(id, SEL)` 调用 | arm64 对 32 位返回只保证寄存器低半部分，`int` / `unsigned int` 类型的私有 getter 读到的高半部分未定义（1.0.4-002 起经包装读取的 Scene 整数属性都走这里） | 按返回宽度分支（原 Provider 的 switch），见 §11 R14 |
| B5【中】 | 诊断服务 root `RunAtLoad` + `KeepAlive` 常驻；采集无时长 / 字节上限 | 同上轮 | launchd `MachServices` 按需启动；超过 2 小时或 1 GB 在设置页提醒 |
| B17【低】 | 弹幕拉取方自报 bundle | 同上轮 | 维持现状 |
| B19 / B21 / B22【低】 | 两个无界面弹幕键；第三个 App 退掉旧 Mini 无提示；微信假名密钥在自身 defaults、随备份走 | 同上轮 | DEVELOPMENT P5 |

已确认不是偏差（产品决定）：弹幕只在横屏全屏 App；Dock 只在轻量小窗、1 固定 + 原生顺序；每平台单账号；抖音极速版只做弹幕来源；关闭“通知弹幕”后再开启需重开 App；“重置所有设置”立即结束三个会话 App；通知下拉对所有 App 开小窗、只有三平台进会话（B18）；Dock 长按 3 秒固定（B20）；横屏宿主回桌面小窗随之关闭（452 / 453）；双击窗外关闭开启后窗外单击延后 0.4 秒缩迷你（1.0.4）。

本轮没有发现新的高优先级业务偏差。1.0.2–1.0.4 的三项功能（iOS 16 适配、内置使用说明、双击窗外关闭）在代码里都按 BUSINESS-CONTRACTS 的描述实现：分代只在三处私有合同、说明卡片按内容版本只自动弹一次、窗外配对轻点与白条配对互不干扰。

## 9. 缺陷与死代码

| # | 位置 | 内容 | 处理 |
| --- | --- | --- | --- |
| F5 | `MFSmallWindowService replacePresenterDirect:inContext:` 第二段 | 与 `WorkerExecution` 逐行相同，只在 worker 组件缺失或 Context 不属于该 worker 时走到 | 删除，改为断言 |
| F7【新增】 | `MFSmallWindowService workersByBundle` getter | 每次访问新建一个 `MFSmallWindowFacadeLookup`（切片里 69 处，含 `allValues` 遍历与 `removeObjectForKey:`）；它只是 Router 表的投影，不该是对象 | 随 D19 删除；在此之前至少缓存为 Router 的一个属性 |
| F8【新增】 | `MFSmallWindowService` 的 `setSessionRegistry:`、`setRetainedBackgroundTasks:`、`setWorkersByBundle:`、`setPendingLauncherInteractionEvents:`、`setRouterMode:` | 空实现（“保留旧外观合同”），全仓无调用 | 删除 |
| F9【新增，工具】 | `MFSmallWindowService.m` 第 10 与 13 行重复 import `Runtime/MFContentLayout.h`；`tools/audit_coupling.py` 的边数按 include 行而非按对计数（与其文档字符串不符） | Service → Runtime 报 16，按对是 15 | 删重复行；工具改为 `len(detail[(a, b)])` |
| F10【新增，2026-10-22 扫描】 | 产品树里没有调用方的导出符号 | 扫描 2,292 个 `MF` 符号（静态函数、导出函数、宏、类）后只剩 12 个无人引用：`MFKeyboardStateBridge` 与 `MFSceneStateBridge` 各两个候选校验包装（`…AcceptedCandidate`、`MFSceneStateSemanticallyEqual`）、`MFDiagnosticControlPath`、`MFOpenTimelineIsActive`、prefs 的 `MFQQFetchBlacklistLivePreview`、`MF_KEYBOARD_CARRIER_REFERENCE_HEIGHT`，以及微信头像 / 昵称的旧公开入口 `MFWeChatCopyConversationAvatar` / `MFWeChatCopyConversationNickname`（它们自己做整套 receiver / type / image / offset 校验，而活路径 `…UsingImplementation` 只接受能力解析器批准的 IMP，offset 由 `MFWeChatDisplayCapabilityRegistry` 判定）及只为它们服务的 5 个静态辅助。静态函数与静态常量没有死的：Theos 构建的 `-Wall` 会报 unused，QuickReply 还带 `-Werror` | 全部删除（共 333 行）；守卫 `MFQuickReplyIntegrationSourceTests` 的头像合同改钉活路径与注册表里的 offset |
| F11【新增，2026-10-26 R14 时发现】 | `SmallWindow/Scene/MFIOS17SceneSessionProvider.m` 四段 `#if defined(MF_SCENE_LEGACY_BACKGROUND_EVIDENCE_ONLY)` | 396 行只在一个从未定义的宏下编译的旧证据代码：Provider 自己那份系统后台事务（与 `MFSceneSystemBackgroundTransition` 逐行相同，R14 的 Provider ↔ BackgroundTransition 11 个共享窗口即来自它）、keep-alive 后台校验方法及其声明与代际属性；F10 的符号扫描看不到预处理掉的文本 | 删除（1.0.4-004），见 §11 |

## 10. 优化方案（按风险从低到高）

继续遵守发布纪律：一个包只改一条可验证边界；结构迁移不与全屏视觉 / 时序改动同包；每包完整离线测试。

### 阶段 0：文档与统计（本次）

M21–M32 改正；本文取代 2026-10-19 审查。另一项需要产品决定的文档结构调整：DEVELOPMENT 的 404 至 1.0.4 逐包表（约 110 KB，占该文件 85%）与 CONSTRAINTS §9 “逐包发布记录不再单独成文”的本意相悖——它没有单独成文，但把开发计划变成了发布记录。建议把这张表整体搬到 `docs/HISTORY.md`（一个文件、按版本倒序、每行照搬），DEVELOPMENT 只留“当前状态 / 待办 / 不做”三节（约 15 KB）；审查与 PITFALLS 引用 `HISTORY.md` 的行号或版本号即可。本次未搬，列为 DEVELOPMENT 待办。（后记：2026-10-22 用户同意后已搬，`docs/HISTORY.md`，顺序未倒，见 §11。）

### 阶段 1：零行为变化的机械整理（1–2 个包）

1. **D19 第一步**：脚本把 21 个切片里的根状态访问改写为 `self.routingComponent.<name>`（名字表 = 120 个转发器），删除转发器、`MFSmallWindowFacadeLookup`、F8 的 5 个空 setter、F5 的回退段；`workersByBundle` 改为 Router 的只读属性。每个切片一个 diff，`tests/run.sh` 的切片测试（100 个先切源码文本的脚本）里凡是夹具自带 `routerMode` / `workersByBundle` 桩的要同步改，这是本步最大的工作量，也正是阶段 4 要消灭的脆弱性。
2. **D21**：`MFLiveObjects` 改为 `.m` + 宏头文件，计数受详细日志门控；20 条边随之消失。（后记：已做；“边随之消失”不成立，20 行 import 仍在，见 §11。）
3. **D22 / F9**：`MFInterprocessKeyboardServerIdentifier` 改名；删重复 import；`audit_coupling.py` 改按对计数。（后记：已做，见 §11。）
4. R23 / R24 / R26 / R28 / R29：平台名映射、前台 Scene 枚举、bundle 字面量、锁屏观察、通知对象图遍历各收一处；R17 去掉 App 端二次截断。（后记：已做；R24 以共用的前台 Scene 枚举收一处，R28 只收了通知名常量，R29 只收了 selector 表，两者的其余部分不是零行为变化，见 §11。）
5. B36 / B37：激活期限一个常量；相机名单 plist 只在详细日志时写。（后记：B37 已做；B36 只把两个期限与 App 侧 settle 期限写进同一份合同头文件，值未动——Dock 4 秒改 6 秒会延长失败路径的等待，不是零行为变化，见 §11。）
6. **`Runtime/MFPrivateABI.h`**（D17、R22、R3）：一个类型化的 `MFPrivateABICall` 与 `MFPrivateABIHook`，先替换 20 份辅助函数与 10 份 extern 声明，不动调用逻辑。（后记：第一步已做，见 §11；D17 的静态合同表与记录安装结果的 hook 安装函数未做。）

### 阶段 2：组合根与日志（各 1 个包）

1. **D20**：`Lifecycle.inc start` 拆成 `MFSmallWindowComposition`（接线）+ worker 方法（452 / 453 策略）+ D9 过渡对象的第一块（fullscreenShrinkProgress 块）。
2. **日志门第二轮**：QuickReply 的 253 条常开 `NSLog` 是主 dylib 常开日志的 43%，其中每次发布 / 每次挑战 / 每次 ACK 一行的流水线日志按 433 的规则（结果级保留、逐次状态转 `MFVerboseLog`）再收一次。
3. **B5**：诊断服务按需启动与用量提醒。

### 阶段 3：拆万能对象（分多包，先建行为测试）

1. **D14 第一刀**（在阶段 1 第 1 项之后）：`Service+Router.inc` → `MFSmallWindowAdmissionController`，Router 的 `pending*` / `transition*` / `activeNotification*` 属性随之搬走；三条回归路径（Mini ↔ 轻量、全屏 ↔ 浮窗、普通关闭）验收。之后按 OpenPipeline、SurfaceReadiness、各 Handoff、Close 逐片进行。（后记：切片编进控制器与 32 个转发器已做；属性搬移 2026-10-26 第二批已做；D1 第三批做完——五个带根分支的切片搬入子类、Lifecycle / Reporting 分半、`routerMode` 删除；Router 命令接口的第一个对象（锁屏恢复见证）与 SessionRecord weak 第四批已做；第二步（准入控制器再收 5 个字段、保留任务改命令、Switcher 遮挡成对象）第五批已做，见 §11。）（第六批后记：第三步——根报告控制器——2026-10-27 已做，Router 公开属性 14 → 11，没有裸状态可收。）
2. **D3 通知模块独立**、**D15 QuickReply 按进程分目录**、**D2 拆 Environment**（并入 D18 的 `MFPreferences`）、**D16 搬 `MFAppSceneStatePublisher` 与改名 `MFExternalApplicationDiagnostics`**、**D6 拆 QQ / 抖音适配器**、**D9 / D4**：与上轮计划相同。（后记：D3、D15、D2 + D18、D16 已做；D4 两步、D9、D6 第一刀 2026-10-26 第二批已做；D6 第二步、D4 第三步（分锁）、R5、D17 / R2 第三批已做，见 §11。）

### 阶段 4：测试改造（与阶段 3 同步）

100 个切片测试按模块改为链接真实编译单元的行为测试（优先 Transport、Dock 协调器、通知查找、SessionRegistry、OpenRoutePolicy、弹幕合成 / 合并）；109 个文本检查只保留“禁止回退”护栏；测试名与 reason 去掉候选号（D11，100 个字符串、24 个文件名）。`tools/audit_tests.py` 的 `slices` 数应逐包下降。（后记：D11 2026-10-26 第二批已做，101 个字面量、24 个文件；切片测试与文本守卫的改造第三批仍未动；第四批 Transport 四个与键盘帧桥改为真实单元（切片 100 → 95）；第五批 Transport 的文本守卫改为真实单元上的行为测试，其余见 §11。）（第六批后记：桥核心、通知查找、对象图 walker、工厂重置、OpenRoutePolicy、Dock 投影六个模块的文本守卫改为行为测试，61 条删除，见 §11。）

### 不建议做的事

- 不把三平台原生 ABI 合并成通用会话状态机；共享的只应是值层面的传输、假名、投影、身份信封、live 发布。
- 不把 Mini ↔ 轻量、全屏 ↔ 浮窗、普通关闭合并成一个事务。
- 不在拆 Service 的包里改全屏视觉时序。
- 不靠改 `.inc` 文件名、改成 category 或搬目录宣称解耦完成；也不要在阶段 1 第 1 项之前动 `Router.inc`——转发器还在时搬出去的只是文本。
- 不为“统一入口”把三平台的 selector 表合并成一张：`MFPrivateABI` 按 image / 平台分表。
- 不删 `MFLiveObjects` 的计数能力（B25 的复发要靠它定位），只改它的落点与门控。

## 11. 后记：阶段 1 第 1 项已在工作树完成（2026-10-21）

本文基线 `4ce2896` 之后、同日在工作树完成 §10 阶段 1 第 1 项（未出包）：21 个切片与 `MFSmallWindowService.m` 本体对根状态的访问全部改为 `self.routingComponent.<名字>`（734 处；四个过渡字段用 Router 的名字），worker 外观经 Router 查找（`serviceFacadeForBundleIdentifier:`、`serviceFacadeWorkersSnapshot`、新增 `detachWorkerForBundleIdentifier:`）；删除 120 个转发访问器、`MFSmallWindowFacadeLookup`、F8 的 5 个空 setter；F5 的回退段不是删除而是改为经拥有该 Context 的 Worker 执行——核对发现根外观在 `beginExternalPresenterTakeoverForWorker:` 与 `invalidateWorkerForDestroyedScene:` 里确实会调用它，§9 对 F5“只在 worker 组件缺失时走到”的判断把“根外观没有 worker 组件”这种常规情况当成了不可达；现在 Dock 绑定只有 `MFSmallWindowWorkerExecution` 一处实现。工作树数字：主 dylib 编译单元 178、去重 196、闭包 452 / 112,919、`MFSmallWindowService` 本体 837 行 + 21 个 `.inc` 13,694 行、`routerMode` 仍 60 处（D1 本身未变）、转发访问器 0、`workersByBundle` 伪装 0。测试：新增 `tests/fixtures/MFSmallWindowRouterStateStub.h`，23 个切片夹具接入、10 个源码守卫改钉新写法（细节见 DEVELOPMENT 待办表的已做行）；Theos 构建通过；完整 `tests/run.sh` 结果见 BASELINE。D19 剩余部分（切片仍能写任何根状态、`routerMode` 一类两角）转入 D14 第一刀。

同日继续完成 §10 阶段 1 第 2 项（D21，随 `1.0.4-003` 出包）：`Runtime/MFLiveObjects.h` 的 8 个 `__attribute__((weak))` 函数体收进新单元 `Runtime/MFLiveObjects.m`（主 dylib 链接一次），头文件只剩 7 个函数声明与 `MF_LIVE_OBJECTS_TRACK` 宏；alloc 计数与系统对象弱跟踪只在 `DiagnosticsVerboseLogging` 打开时记录，dealloc 的扣减不门控（已记的计数随对象释放，没记的找不到键，不会留幻影）。20 个 import 该头文件的文件一行未动。§10 第 2 项“20 条边随之消失”的说法要更正：`audit_coupling.py` 按 include 行计数，这 20 行仍在，`--edges` 里 `MFLiveObjects.h` 仍是 20、Runtime 入边 Scene 17 / Service 16 / Presentation 13 / Core 3 都没变；它们的方向是允许的 SmallWindow → Runtime，D21 真正的问题是弱定义函数体复制进 20 个编译单元与常开计数，这两点已消除。要让这些边消失只有把计数改成在 `MFLiveObjects.m` 里按类名表运行时 swizzle 23 个类的 `allocWithZone:` / `dealloc`，那是机制变更、不是零行为变化，本轮不做；D22 / F9 的按对计数对这 20 行没有影响，它们本来就是 20 个不同的文件对。工作树数字：主 dylib 编译单元 179、去重 197、闭包 453 / 112,956、主 dylib 编译单元行数 80,109、Runtime 16 个单元 3,913 行。测试：`run_live_objects.sh` 重写为源码形态守卫 + 计数器（`-DMF_LIVE_OBJECTS_TESTING=1`）+ 门控三段；9 个链接被插桩类的测试加链该单元（见 DEVELOPMENT 已做行）；Theos 构建通过；完整 `tests/run.sh` 结果见 BASELINE。

同日继续完成 §10 阶段 1 第 3 项（D22 第一步 / F9，随 `1.0.4-003` 出包）：`Runtime/MFInterprocessBridgeCore.m` 的静态量 `MFInterprocessKeyboardServerIdentifier` 改名 `MFBridgeServerIdentifier`（8 处，与文件里其余 `MFBridge…` 静态量同一命名；`MFBarrageBridgeDeliveryTests.m`、`MFKeyboardStateDeliveryTests.m.in` 两个夹具随改），D4 的分族状态对象未动；`MFSmallWindowService.m` 删去重复的第二行 `#import "Runtime/MFContentLayout.h"`；`tools/audit_coupling.py` 改为按去重的（源文件，被引用文件）对计数，与其文档字符串一致。数字：Service → Runtime 16 → 15，跨模块边合计 292 → 291，其余模块对不变；闭包 453 / 112,955，主 dylib 编译单元行数 80,108。Theos 构建通过；完整 `tests/run.sh` 结果见 BASELINE。

同日继续完成 §10 阶段 1 第 4 项（随 `1.0.4-003` 出包），逐项：**R23** 三处平台名三元式改为 `MFQuickReplyPlatformIdentifier(MFQuickReplyPlatformFromBundleIdentifier(…))`，两处在 Challenge 分支里（只有三平台到达），第三处的 hook 协调器只由 QQ / 抖音进程的运行时启动，字符串不变。**R24** 审查提议“弹幕客户端改用 `MFSceneHostSelection`”不是零行为变化——它要求唯一的 key / 普通窗口，而弹幕的前台资格只问“有无前台活跃 Scene”；改为在 `MFSceneHostSelection.h` 抽出 `MFForegroundActiveWindowScenes()`，宿主选择与弹幕资格同走这一份枚举，判定不变。**R26** 10 个文件里的三平台 bundle 字面量全部改为 `MF_NS(MF_BUNDLE_ID_*)`（32 个字面量，审查按行数 30；6 个文件新增 `MFConstants.h` import），`hasPrefix:` 的两处用 `MF_NS(MF_BUNDLE_ID_QQ ".")` 形式。**R28** 只收了名字：`MF_NOTIFY_SPRINGBOARD_LOCKSTATE` 入 `MFConstants.h`，四处改用；“一处观察 + `MFSystemLockState` 发 NSNotification”未做——它改变锁屏回调的投递顺序与线程（Launcher 的 454 观察者是 `notify_register_dispatch` 到主队列，Service 的是 Darwin 中心回调再 `dispatch_async`），Service 回调里那次重复的 `reloadPreferences` 也只能在设备验收的包里去掉；留给 D3 / 阶段 3。**R29** 只收了 selector 表：新建 `QuickReply/MFNotificationObjectGraph.h`，三处遍历的 7 个基础子节点 selector 取自同一处，信封与微信探针各自追加自己的扩展名；“一个遍历器”未做——三处遍历的节点上限（28 / 信封常量）、深度上限、容器处理（信封还下钻字典与数组）与可遍历判定都不同，合并不是机械改写，随 D3 通知模块独立时做。**R17** App 端 `MFBarrageController` 删去 `configuredMaximumCharacters` / `truncatedText:`：SpringBoard 合成时已按同一偏好（`MFBarrageClampedMaximumCharacters` 与 App 端的夹紧完全相同，默认 80、20–160）截断，并把该配置随事件下发，App 端再截一次是恒等操作。数字：跨模块边 291 → 303（Interaction → QuickReply 6 → 10，QuickReply → Runtime 9 → 13，prefs → Runtime 11 → 12，Interaction / Presentation / Barrage → Runtime 各 +1，全是共用常量与头文件的真实依赖）；闭包 454 / 112,965，主 dylib 编译单元行数 80,086。测试：`MFBarrageHostLifecycleTests` 的切片表去掉两个已删方法；`MFLauncherOrbVisibilitySourceTests` 的钉子改为常量名；`MFNotificationDiagnosticSourceTests` 与 `MFGlobalDockProductionSourceTests` 原来钉“精确比较 section”的三元式，改为钉 `MFQuickReplyPlatformFromBundleIdentifier(sectionIdentifier)` 并另钉共享映射里的 `isEqualToString:`；整文件链接通知查找与 hook 协调器的两个测试加链 `QuickReply/MFQuickReplyPlatform.m`。Theos 构建通过；完整 `tests/run.sh` 结果见 BASELINE。

同日继续完成 §10 阶段 1 第 5 项（随 `1.0.4-003` 出包）。**B37**：`MFCameraAccessState publishEntries:enabled:` 只在 `MFVerboseLoggingEnabled()` 为真时写 `com.xcode.meiflow.camera-state.plist`，内存记录、`MF_NOTIFY_CAMERA_SCOPE_HINT` 的 notify 状态与 IPC 回复照旧；去重用的 `last` 在不写时也更新（原来只在写成功后更新，设备上写总是成功，等价）；日志行多一个 `archiveWrite=` 字段。诊断归档在详细日志关着时收到的可能是上一次打开期间留下的旧文件，看 `publishedAt`。**B36**：审查提议的“两处改用一个 6 秒常量”会把 Dock 点头像的等待从 4 秒延长到 6 秒，只在 App 迟于 4 秒 ACK 的失败路径上可见，但那正是 B36 要改的行为，不属于零行为变化；本步只把合同写到一处——`QuickReply/MFQuickReplyLimits.h` 新增 `MFQuickReplyActivationSettleSeconds`（3.0，微信源路由超时与 QQ / 抖音观察激活期限共用）、`MFQuickReplyDockActivationTimeToLive`（4.0）、`MFQuickReplyNotificationActivationTimeToLive`（6.0），四个定义点改引用这些名字，值不变；统一为 6 秒留在 DEVELOPMENT P5，随 Dock 点头像进会话的设备验收出包。`MFNotificationConversationRuleSourceTests` 原来钉三个字面量，改为钉定义点的名字与头文件里的值。数字：Service → QuickReply 5 → 6（引 `MFQuickReplyLimits.h`），跨模块边 303 → 304；闭包 454 / 112,987，主 dylib 编译单元行数 80,096。Theos 构建通过；完整 `tests/run.sh` 结果见 BASELINE。

2026-10-22 完成 §10 阶段 1 第 6 项的第一步（随 `1.0.4-003` 出包）：新建 header-only 的 `Runtime/MFPrivateABI.h`（166 行）：`MFPrivateABIUnqualifiedType`、`MFPrivateABIInstanceMethod`、`MFPrivateABIMethodReturns(Method, 接受的返回类型编码)`、严格对象 getter `MFPrivateABIObjectForSelector` / `MFPrivateABIObjectGetter`（原始类型编码首字符必须是 `@`，与通知代码被审的门一致）、`MFPrivateABIObjectOrClassGetter`（去限定符后 `@` / `#`）、`MFPrivateABIBoolGetter`（按调用方给的编码集）、`MFPrivateABIIntegerGetter`（`qQlLiI`，按 NSInteger 读，沿用原副本的读法）、`MFPrivateABIDoubleGetter`；以及 `MSHookMessageEx` 的原型（有 `substrate.h` 时引它）。20 个文件里的 22 个辅助函数改为调用这些函数的一行包装，**名字与签名全部保留**，调用点和切源码文本的夹具一行未动，各文件在包装里写明自己接受的编码（Banner `Bc`、Handoff / Environment / QuickItem `BcC`、Background `B`）。等价性：共享实现对数值 getter 按去限定符的返回类型比较，原副本有的按原始首字符比较——`compat/` 两个构建号的合同清单里带限定符的只有多参的 `oneway void` 方法，无参 getter 一个都没有，所以在支持的构建上两者行为相同；QQ 通知扩展的副本保留它的 `respondsToSelector:` 前置检查；`MFQuickItemReadOptionalBool` 原来经 `NSMethodSignature` 校验，改为同一编码集的直接校验。保留各自实现的 10 处：`MFIOS17SceneSessionProvider` 的三个（无 `@try`、带完整类型 switch 的诊断读取）、`MFSceneSessionRuntimeProbe`、`MFSceneLaunchLayoutGetterValue`、`MFSceneOrientationProbeGetterEntry`、`MFSystemOrientationRead`（`NSInvocation` 读取）、`MFWeChatContextIsUserContext`（精确编码 + IMP 一致性）、`MFQuickItemObjectGetterContract`（按 Class 与类方法标志）、`MFSceneOwnerHandoffObjectGetterContract`（同时校验参数类型）、`MFEnvironmentReadRect`（结构体返回）。R3：10 个文件的 `extern void MSHookMessageEx(...)` 删除，改 import 共用头文件。测试：切片含包装的五个夹具（键盘 dismissal / republish、全屏原生动画、task snapshot persist、后台回读）加 import；`MFNotificationDiagnosticSourceTests` 的“只读 ABI 门”三条合同改到共用头文件的严格 getter 上，并钉两个本地包装调用它；`MFScenePrimaryLayerSelectionSourceTests` 原来钉 double getter 的返回类型检查文本，改为钉包装调用 `MFPrivateABIDoubleGetter` 与头文件里的 `"d"` 校验。数字：`method_getNumberOfArguments(method) != 2` 的文件 20 → 10（含头文件），`MSHookMessageEx` 原型 10 → 1，跨模块边 304 → 327（`MFPrivateABI.h` 23 条：Scene 7、QuickReply 8、Interaction 6、Service 1、Barrage 1），闭包 455 / 112,817，主 dylib 编译单元行数 79,760，Runtime 16 个单元 3,904 行。D17 其余（静态合同表、记录安装结果的 hook 安装函数、`presentation-abi.plist` 按表生成）未做。Theos 构建通过；完整 `tests/run.sh` 结果见 BASELINE。

阶段 1 六项以一个包 `1.0.4-002`（代码提交 `0faea99`）发布到越狱源（2026-10-22，用户要求一次出包，未上机）；这违反“一个包只改一条可验证边界”的发布纪律，是用户的决定，各项的复查要点见 DEVELOPMENT 的 1.0.4-002 行。

2026-10-22 死代码扫描（F10，工作树）：按 §9 F10 删除 12 个无人引用的导出符号与它们独占的 5 个静态辅助，共 333 行；`MFKeyboardStateBridge` / `MFSceneStateBridge` 现在只剩通知名与类方法包装；微信头像 / 昵称提供者只剩经能力解析器批准 IMP 的入口；`MFQuickReplyIntegrationSourceTests` 原来钉旧入口的四处合同改钉活路径（`object_getClass(conversationObject) != contactClass`、`admittedImplementation` 唯一调用点）与注册表里的 offset `13291472`；顺手修正该守卫里第 1 项留下的 `$MF_ROOT` 未定义变量（应为 `$MF_PROJECT_DIR`，单独运行时会被 `set -u` 中止）。扫描方法：把产品树的标识符做一次词频统计，静态符号出现 1 次、导出符号 2 次（声明 + 定义）即为候选，再逐个核对；`-Wall` 已保证静态函数 / 常量无死，所以候选只可能是导出函数、宏与类。数字：主 dylib 编译单元行数 79,760 → 79,484，闭包 455 / 112,493。Theos 构建通过；完整 `tests/run.sh` 结果见 BASELINE。

2026-10-22 用户裁决后的改动（工作树）：**B36** `MFQuickReplyDockActivationTimeToLive` 4.0 → 6.0，Dock 点头像与通知进会话用同一期限。**B22** 微信假名密钥不再存自身 standard defaults：`MFQuickReplyPseudonymKeyMaterial` 新增带 `migratingFromUserDefaults:defaultsKey:` 的装载，文件不存在而 defaults 有记录时把记录原样写成容器文件（0600、排除备份），随后删掉 defaults 项；文件已存在时以文件为准、同样删掉 defaults 项；记录损坏或 magic 不符仍是错误、不换钥匙。`MFWeChatLiveDisplayProducer start` 改走这条路，日志行写 `storage=container-file migratedFromDefaults=`；只给 defaults 用的 `loadOrCreateWithMagic:inUserDefaults:` 删除，`MFWeChatStableSessionPseudonymTests` 改测迁移、文件优先、损坏与异 magic 四种情况。M18 据此改回三平台一致。**文档结构**：DEVELOPMENT 的 404 起逐包表（71 行，约 119 KB）整体搬到 `docs/HISTORY.md`，顺序未倒、每行照搬，DEVELOPMENT 只留当前状态、待办、不做三节（约 21 KB）；本文、BASELINE、CONSTRAINTS、docs/README 里“DEVELOPMENT NNN 行”改为 HISTORY。

**D5 / D12 改名**（2026-10-22，用户允许）：11 个名字说 Probe / Diagnostics 而职责是生产组件的文件、类与测试改名，`git mv` 加全文替换，调用点、Makefile、`run.sh`、测试与当前文档一并改；`tools/abi-probe/contracts.json` / `contracts.h` 用 `extract_contracts.py` 重新生成（它按源文件路径记录合同，顺带把 R29 之后 selector 表所在的 `MFNotificationObjectGraph.h` 记进去）；本文正文、HISTORY 与 `compat/` 保留旧名作为历史。名字仍带 Probe / Diagnostic 的只剩取证与诊断服务本身。

| 旧名 | 新名 | 职责 |
| --- | --- | --- |
| `MFWeChatSessionInventoryProbe` | `MFWeChatSessionInventory` | 微信会话清单 |
| `MFWeChatUnreadEventProbe` | `MFWeChatUnreadEvents` | 微信未读事件 |
| `MFWeChatQuickReplyProbe` | `MFWeChatQuickReplyEntry` | 微信侧入口 |
| `MFQQNotificationServiceIdentityProbe` | `MFQQNotificationServiceIdentity` | QQ 通知扩展写身份信封 |
| `MFWeChatNotificationServiceIdentityProbe` | `MFWeChatNotificationServiceIdentity` | 微信通知扩展写身份信封 |
| `MFQQNotificationServiceProtobufProbe` | `MFQQNotificationServiceProtobuf` | QQ 通知扩展的 protobuf 读取 |
| `MFWeChatNotificationIdentityProbe` | `MFNotificationIdentityCandidates` | 三平台通知对象图的身份候选 |
| `MFQuickReplyRuntimeValueProbe` | `MFQuickReplyRuntimeValues` | 运行时取值 |
| `MFQQRemoteNotificationRoutePassiveProbe` | `MFQQRemoteNotificationRoute` | QQ 远程通知路由 hook（含两个受详细日志门控的取证 hook） |
| `MFSmallWindowSurfaceProbe` | `MFSmallWindowSurfaceReader` | 小窗表面读取 |
| `MFExternalApplicationDiagnostics` | `MFExternalApplicationRouter` | 应用打开路由入口（D16 的改名） |

**D20 组合根**（2026-10-22，随 `1.0.4-003` 出包，§10 阶段 2 第 1 项）：`Lifecycle.inc` 的 `start`（423 行）拆成三份。接线进新单元 `SmallWindow/Service/MFSmallWindowComposition`（`+installForService:`，147 行）：8 个 NSNotification 观察、`MFSmallWindowSynchronizePreferences()`、旧报告键清理、方向探针按详细日志启动、`MFSceneTaskLifecycleBridge` 的 frontDisplay / sceneDidDestroy 两个块、`MFWorkspaceRouteObserver` 与 `MFSceneOwnerHandoffController` 各一块、Launcher 的 launch / appSelectionExpansion / fullscreenShrinkIntentWillCommit / fullscreenShrinkCandidateSample / fullscreenShrinkProgress / interactionEvent 六个 handler、可见 Switcher 窗口扫描、`[launcher start]`，每个回调一行转交给 Service 方法（经 `MFSmallWindowService+Composition.h` 类别声明）。策略回到切片方法：`Lifecycle.inc` 新增 `handleFrontDisplayDidChangeAtRoot:`（含 452 / 453 的 `leftToHome && landscapeWindow` 判定）、`handleSceneHandle:didDestroySceneAtRoot:`、`handleWorkspaceRouteObservationAtRoot:`、`setLauncherAppSelectionExpandedForWorkers:`，`Reporting.inc` 新增 `clearLegacyReportKeys`、`recordLauncherInteractionEvent:details:`，`FullscreenHandoff.inc` 新增 `sampleFullscreenShrinkCandidateForGesture:` 与 `handleFullscreenShrinkProgressForGesture:`（D9 过渡对象的第一块）。`start` 只剩预热、安装组合根、两个 Darwin 观察与锁屏令牌、横屏重置请求、持久化（66 行）。块体逐行照搬，`weakSelf` 换成组合根里的 `weakService`、块内 `self` 换成方法里的 `self`，顺序不变（观察注册仍在 TaskBridge 装块之前，`[launcher start]` 仍在 Darwin 观察之前）。数字：主 dylib 编译单元 180、去重 198、主 dylib 编译单元行数 79,641、闭包 458 / 112,620、Service 本体 + 21 个 `.inc` 14,445 行（`Lifecycle.inc` 变短、新单元 147 行）、跨模块边 327 → 336（`MFSmallWindowComposition.m` 自己的 import：Scene 4、Runtime 2、Interaction 2、Core 1，是 `Lifecycle.inc` 原有依赖换了源文件）。测试：7 个切文本 / 钉文本的守卫改钉新位置（见 DEVELOPMENT 已做行）；`MFFullscreenWorkspaceIssuanceTests` 把 `yieldFullscreenCanvasWithEvidence:` 之后到文件末尾当成轮询段编进夹具，追加在末尾的两个手势方法曾使它编译失败，方法挪到 `awaitFullscreenVisualForCoordinator:` 之前后通过、测试本身未改。Theos 构建通过；完整 `tests/run.sh` 结果见 BASELINE。

**日志门第二轮**（2026-10-22，随 `1.0.4-003` 出包，§10 阶段 2 第 2 项）：QuickReply 的 253 条常开 `NSLog` 逐条按 433 的规则判定——结果级保留（失败 / 拒绝 / 超时 / 耗尽 / 取消、hook 与观察者安装、启动与启动拒绝、密钥就绪与镜像、挑战解析结果、客户端 / 查找 / 激活 ACK、提交与完成结论、用户触发的置顶 / 黑名单变更、一次性能力解析与引导结果、`global-dock-activation` 的两条多事件行、黑名单预览服务），逐次状态转 `MFVerboseLog`（每次发布 / 未读接受 / 入队 / 挑战登记 / 查找推迟与重发 / 清单与头像流水 / 选择增量 / 返回事务步骤 / 激活等待 / 探针与 ABI 转储 / Dock 几何）。结果 150 条改、103 条留：其中 4 条 ABI 行（`MFPlatformConversationABIDiagnosticProbe` 的 `abi-capability-190 shadow`、`MFWeChatSessionInventory` 的 `abi-189 class-chain` / `contract` 与 `abi-capability-190 shadow`）本应转门控，但 `MFPlatformConversationABIDiagnosticSourceTests` 与 `MFWeChatSessionInventorySourceTests` 的结构守卫把这几个发射函数钉为“恰好一次 `NSLog`”并校验预处理后的 C 调用表，`MFVerboseLog` 展开后多出 `MFVerboseLoggingEnabled()` 与 `do/while`，守卫不认；本轮不改守卫，保留 `NSLog`（探针那条只在详细日志打开时到达，微信清单的三条每次能力解析各一行）。15 个 `.m` 补 `../Runtime/MFVerboseLogging.h` import；通知扩展与沙盒 App 一样经 SpringBoard 发布的 App 开关快照读门（`MFAppClientFlagsGovernBundle` 只排除 SpringBoard 与设置）。数字：QuickReply 常开 `NSLog` 253 → 103，主 dylib 常开 `NSLog` / `MFVerboseLog` 587 / 162 → 437 / 312，主 dylib 编译单元行数 79,641 → 79,656（15 行 import），闭包 458 / 112,635。测试：`MFQQVisibleConversationTests` 的切片锚点改 `MFVerboseLog`；11 个切 QuickReply 文本的夹具加测试侧 `#define MFVerboseLog(...) NSLog(__VA_ARGS__)`（7 个 `.m.in`、`MFLivePublicationLookupOrderingTests` / `run_live_inventory_publication_epoch` / `run_wechat_live_asset_projection` 的内联夹具、`MFDouyinLivePublicationTests.m`）；`MFVerboseEvidenceGateSourceTests` 未改即通过。Theos 构建通过；完整 `tests/run.sh` 结果见 BASELINE。

**B5 诊断服务按需启动与用量提醒**（2026-10-22，随 `1.0.4-003` 出包、未上机，§10 阶段 2 第 3 项）：`layout/Library/LaunchDaemons/com.xcode.meiflow.diagnostics.plist` 与 `Diagnostics/main.m --install` 写出的定义去掉 `RunAtLoad` / `KeepAlive`，加 `MachServices = {com.xcode.meiflow.diagnostics.ipc: true}`——launchd 持有接收权，`CFMessagePortCreateLocal` 以 check-in 取得它，第一条消息拉起进程；`MFDiagnosticCollector` 记录最近一次请求的 uptime，1 秒 tick 里 `MFDiagnosticShouldExitIdle(status, source != nil, idle)` 为真（未采集、未归档、没有日志源、空闲 ≥ 60 秒）时 `exit(0)`，报告留在磁盘，下一条消息起新实例；采集中进程常在，与原来相同。设置页客户端 `MFDiagnosticSend` 在发送 / 接收超时后重连重发一次以覆盖冷启动，控制请求带 requestID、服务按回执应答，重发不会执行两次；`--install` 的健康检查（`--check-service` 循环发 status）本身就会拉起服务，postinst / prerm 与 `meiflow-service-control` 未改。用量提醒在设置页：`MFDiagnosticUsageExceeded` 按 `startedAt` 与 `report.bytes` 判定超过 2 小时或 1 GB，状态行追加“已采集 X 小时、Y MB，已超过提醒线”，并每个会话弹一次“停止采集 / 继续采集”，停止走与开关相同的 `stop` 命令；没有配额，采集不会自动停止（业务合同 §12 保持“无配额”）。ThrottleInterval 10 秒只约束 10 秒内退出又重启的实例，空闲退出的实例至少活了 60 秒，不会被节流。测试：`MFDiagnosticCollectorTests` 加纯函数五例；`MFDiagnosticCaptureTests` 钉定义、采集器、客户端、设置页；`tools/verify_diagnostic_package.py` 核对包内定义为按需。Theos 构建通过；完整 `tests/run.sh` 结果见 BASELINE。**上机前不算完成**：launchd 按需拉起 CFMessagePort 服务、设置页（`com.apple.Preferences` 经 libSandy 例外查找该名字）在服务未运行时的查找与首条消息、prerm 在进程不存在时的 bootout，都要在 17.1.1 与 16.0.2 两台上各验一次。

**B19 / B21**（2026-10-22 用户裁决，随 `1.0.4-003` 出包、未上机）：B19 选“加进设置页”——弹幕样式页新增“长度”组，`BarrageMaximumCharacters` 用 `MFIntegerSliderCell` 滑杆（20–160，默认 80），`BarrageMaximumWidthRatio` 用四档列表（0.40 / 0.50 / 0.68 / 0.80，默认 0.68）；两个读取方（SpringBoard 合成时截断、App 端标签宽度上限）与夹紧常量一行未动，范围与夹紧一致，`MFSettingsLayoutTests` 钉住这组对应关系，合同 §3 表加两行、§“弹幕”的偏差改为无，使用说明两处文字补齐。B21 选“退出时震动一次”——`Router.inc` 在 `plan.miniRecordToReplace != nil` 分支、`closeActiveWindowWithReason:@"mini-role-replacement"` 之前放一次中等力度 `UIImpactFeedbackGenerator`，不加横幅、不加找回槽位；全屏缩小顶掉已有 Mini（`miniSelectionPlanForBundleIdentifier:` 也走这个分支）同样震一次。新守卫 `MFMiniReplacementFeedbackSourceTests` 钉门控、恰好一次、在关窗之前，并钉合同与使用说明的措辞；`run.sh` 接入（`tests/*.sh` 296、只做文本检查 110）。Theos 构建通过；完整 `tests/run.sh` 结果见 BASELINE。

**D13 / D16 搬动**（2026-10-22，随 `1.0.4-003` 出包，只移动不改逻辑）：`MFSmallWindowFunctionCatalog`（“更多”面板功能直达的目录、请求时钟与 App 内快捷请求戳）从 `SmallWindow/Interaction` 搬到 `Runtime/`——它只依赖 `MFConstants.h`，而 QQ 进程的 `MFAppShortcutPerformer` 要读同一份目录，搬过去后 QuickReply → SW/Interaction 的反向边归零；类名保留 `MFSmallWindow` 前缀，改名留给以后。`MFAppSceneStatePublisher`（App → SpringBoard 的 Scene / 几何 / 内容布局上报）从 `Barrage/` 搬到 `Runtime/`——它只 import 六个 Runtime 头文件，与弹幕无关。两处都是 `git mv` 加 import / Makefile / 测试路径改写，`contracts.json` 重新生成。边数账目：日志门第二轮给 15 个 QuickReply 文件加 `MFVerboseLogging.h` import，跨模块边 336 → 351（上一段漏记）；本次 Barrage → Runtime −6 +1、Interaction → Runtime −1 +2、Tweak → Barrage −1 / → Runtime +1、QuickReply → Interaction −1 / → Runtime +1，合计 347；Runtime 18 个单元 4,384 行，Barrage 10 / 1,661，Interaction 17 / 9,233，闭包 458 / 112,759。`MFSceneHostSelectionSourceTests` 钉的 import 文本随路径改为同目录形式。Theos 构建通过；完整 `tests/run.sh` 结果见 BASELINE。

阶段 2 三项、F10、B22 / B36、HISTORY 拆出、改名与搬动、B19 / B21 与整数滑杆排版以一个包 `1.0.4-003`（代码提交 `2a4a485`）发布到越狱源（2026-10-22，用户要求一次出包，未上机）；与 1.0.4-002 一样，这违反“一个包只改一条可验证边界”的发布纪律，是用户的决定。B5 的 launchd 按需拉起、B19 / B21 与两行滑杆的真机表现都要上机复查，要点见 DEVELOPMENT 的 1.0.4-003 行与各已做行。

## 12. 复核命令

```sh
python3 tools/audit_current_architecture.py
python3 tools/audit_coupling.py --pairs 40          # 依赖边与重复窗口；--edges 列出每条边的文件（F9 起按去重文件对计数，Service → Runtime 由 16 变 15）
python3 tools/audit_tests.py                        # 测试分层与未被 run.sh 调用的脚本
python3 tools/audit_coupling.py --edges --pairs 0 | grep -c 'MFLiveObjects.h'                 # D21：20（基线；做完 D21 后仍为 20，见 §11）
cat SmallWindow/Service/*.inc SmallWindow/Service/MFSmallWindowService.m | grep -c routerMode   # 60
grep -c '^@property' SmallWindow/Service/MFSmallWindowRouter.h SmallWindow/Core/MFSmallWindowSessionContext.h   # 60 / 99
sed -n '142,462p' QuickReply/MFPlatformQuickReplyRuntime.m | grep -c '^@property'              # 111
sed -n '736,1076p' SmallWindow/Service/MFSmallWindowService.m | grep -c '^- ('                 # D19：120 个转发访问器（基线 4ce2896；工作树为 0，见 §11）
grep -c 'routingComponent\]' SmallWindow/Service/MFSmallWindowService.m                        # 113
grep -o 'workersByBundle' SmallWindow/Service/*.inc | wc -l                                    # F7：69
grep -c 'self.routerMode ? self : self.router' SmallWindow/Service/*.inc | awk -F: '{s+=$2} END {print s}'   # 17
grep -rln 'MFSmallWindowEnvironment.h' SmallWindow/Core SmallWindow/Scene SmallWindow/Presentation SmallWindow/Interaction | wc -l   # D2：21
grep -rl 'method_getNumberOfArguments(method) != 2' Runtime SmallWindow QuickReply Barrage prefs | wc -l   # R22：20（基线；第 6 项后 10，其中 1 个是 MFPrivateABI.h 本身，其余 9 个是保留的专用读取）
grep -rhoE '^static [A-Za-z_<> *]+ ?\*? ?MF[A-Za-z0-9]*(Getter|Object|Read|Value|Selector|Invoke|Call)[A-Za-z0-9]*\(' Runtime SmallWindow QuickReply Barrage | wc -l   # 114（基线；第 6 项后 125——各文件的取值函数保留为一行包装，头文件又加 9 个共用函数，此数不再反映重复）
grep -r 'MSHookMessageEx(' Runtime SmallWindow QuickReply Barrage | wc -l; grep -rn 'MSHookMessageEx(Class' Runtime SmallWindow QuickReply Barrage | wc -l   # 48 / 10（基线；第 6 项后 39 / 1，原型只在 MFPrivateABI.h）
grep -rE 'sel_registerName|NSSelectorFromString' --include='*.m' --include='*.inc' Runtime SmallWindow QuickReply Barrage | wc -l   # 412
grep -rE 'NSClassFromString' --include='*.m' --include='*.inc' Runtime SmallWindow QuickReply Barrage | wc -l   # 230
grep -rE 'objc_msgSend' --include='*.m' --include='*.inc' Runtime SmallWindow QuickReply Barrage | wc -l        # 247
grep -rhoE '@"_[A-Za-z0-9_:]+"' --include='*.m' --include='*.inc' Runtime SmallWindow QuickReply Barrage | sort -u | wc -l   # 55
grep -rhoE 'NSClassFromString\(@"[A-Za-z0-9_]+"\)' --include='*.m' --include='*.inc' --include='*.h' Runtime SmallWindow QuickReply Barrage | sort -u | wc -l   # 54
grep -rn '"com\.tencent\.xin"\|"com\.tencent\.mqq"\|"com\.ss\.iphone\.ugc\.Aweme"' Runtime SmallWindow QuickReply Barrage prefs Tweak.xm | grep -v MFConstants.h | wc -l   # R26：30（基线，按行；做完阶段 1 第 4 项后为 0）
grep -rhoE '"[a-z0-9-]+-v[0-9]{3}"' Runtime SmallWindow QuickReply Barrage Tweak.xm | sort -u | wc -l   # D11：100
grep -rln 'com.apple.springboard.lockstate' --include='*.m' --include='*.inc' SmallWindow | wc -l   # R28：4（基线；第 4 项后为 0，名字只在 MFConstants.h）
grep -rn '@"notificationRequest", @"request", @"bulletin"' --include='*.m' SmallWindow QuickReply | wc -l   # R29：3（基线；第 4 项后为 0，表在 QuickReply/MFNotificationObjectGraph.h）
grep -rl 'CFPreferencesCopyAppValue\|CFPreferencesCopyMultiple' --include='*.m' --include='*.inc' --include='*.h' Runtime SmallWindow QuickReply Barrage prefs | wc -l   # D18：11
git ls-files Runtime SmallWindow QuickReply Barrage | grep -E '(Probe|Diagnostic|Diagnostics)[^/]*\.(m|inc|c)$' | xargs wc -l | tail -1   # 9,120
for d in Runtime Barrage QuickReply SmallWindow/Core SmallWindow/Geometry SmallWindow/Scene SmallWindow/Presentation SmallWindow/Interaction SmallWindow/Service prefs; do printf "%-24s NSLog=%4d MFVerboseLog=%4d\n" $d $(cat $(git ls-files $d | grep -E '\.(m|inc|c|xm)$') | grep -c 'NSLog(') $(cat $(git ls-files $d | grep -E '\.(m|inc|c|xm)$') | grep -c 'MFVerboseLog('); done
sh tests/MFSettingsLayoutTests.sh; sh tests/MFUserGuideSourceTests.sh; sh tests/MFOutsideDoubleTapCloseSourceTests.sh; sh tests/MFBarrageTapOpenSourceTests.sh   # 读文档的四个脚本
sh tests/run.sh
```

2026-10-22 用户要求把剩余各项一次性处理、下一个包总包测试（不再一个包一条边界）；2026-10-26 在工作树完成，以 `1.0.4-004`（代码提交 `e69a19a`）出包、未上机。每项一个提交，每个提交前 Theos 构建通过、300 个测试脚本逐个跑一遍找齐失败、再跑完整 `tests/run.sh`（结果见 BASELINE）。逐项：

**R28 锁屏一处观察**（2026-10-26）：`Runtime/MFSystemLockState` 独占 `com.apple.springboard.lockstate` 的 `notify_register_dispatch`（主队列），状态变化发 `MFSystemLockStateDidChangeNotification`（携带原始 state 与 locked）；Service（锁屏恢复诊断）、Launcher（悬浮球裁决）、键盘载体三处改观察它，`Lifecycle.inc` 只为读状态的 `notify_register_check` 删除，Service 回调里重复的 Launcher `reloadPreferences` 删除（Launcher 每次锁屏变化只重载一次）。回调线程与顺序有变（原 Service 回调在主队列后再转交 Launcher），需真机验收 454 的悬浮球决策。新守卫 `MFSystemLockStateObserverSourceTests`。

**D2 拆 Environment、D18 一处偏好、R29 一个遍历器**（2026-10-26）：`SmallWindow/Service/MFSmallWindowEnvironment`（`.m` 1,679 行、`.h` 313 行）拆成 `SmallWindow/System/` 三个单元——`MFSmallWindowSystemAdaptation`（Workspace 打开、回桌面、前台 App / 主显示方向 / Scene 身份解析、全局手势注册等 SpringBoard 私有 API）、`MFSmallWindowOverlayState`（AppSwitcher / CoverSheet / 锁屏的观察与遮挡判定）、`MFSmallWindowPreferences`（小窗偏好名）；旧名 `MFSmallWindowEnvironment.h` 留作过渡伞头文件（只 import 三个新头文件），21 个下层文件的 import 不改意思但不再指向 `Service/`，SmallWindow 子目录 → `Service/` 的边 25 → 0。`Runtime/MFPreferences` 是 SpringBoard 侧唯一的 CFPreferences 读写（可指定域）与唯一的 `preferences.changed` Darwin 观察，再发 `MFPreferencesDidChangeNotification`；Service、弹幕偏好缓存、App 开关快照、应用目录、横屏重置请求改经它（原 11 个直接读 CFPreferences 的文件、5 个 Darwin 观察者）。`QuickReply/Shared/MFNotificationObjectGraph.h` 的 `MFNotificationObjectGraphWalk(root, maxNodes, maxDepth, visit)` 是唯一的通知对象图广度遍历，section 查找（28 节点上限）、身份候选、身份信封三处只给访问块，各自的上限与容器处理不变。测试：include 路径、钉文本与夹具改钉新位置；新增 `MFPreferencesSourceTests`、单测 `run_preferences_unit`、`MFNotificationObjectGraphWalkerSourceTests`。

**D3 通知模块独立、D17 第二步**（2026-10-26）：顶层 `Notification/`（4 个单元 1,325 行）：下拉 / 弹幕点按的准入 `MFNotificationSmallWindowController`、通知 → 会话查找 `MFNotificationConversationLookup`、横幅收起 `MFNotificationBannerDismissal`、身份候选 `MFNotificationIdentityCandidates`、手势判定 `MFNotificationGesturePolicy.h` 从 `SmallWindow/Interaction` 搬出；对 SmallWindow 的唯一要求是 `MFNotificationWindowOpening` 协议（按 bundle / 会话 / 目标 `MFNotificationOpenGoal` 打开小窗并回报结果），Service 在 `MFSmallWindowService+NotificationOpening` 实现、组合根安装；模块只 import Runtime 与 QuickReply（出边 Notification → QuickReply 10、→ Runtime 9），SW/Interaction → QuickReply 10 → 0。D17 第二步：所有 `MSHookMessageEx` 改经 `MFPrivateABIInstallHook(owner, cls, sel, imp, orig)`（38 处 / 14 个单元），安装结果（owner、类、selector、原实现是否捕获）记入进程内的表，`MFPrivateABIInstalledHooks()` 供详细日志的 presentation ABI 快照写出；记录表在新单元 `Runtime/MFPrivateABI.m`（主 dylib 与相机 dylib 各链接一次）。D17 的静态合同表未做。

**D15 QuickReply 按进程分目录**（2026-10-26）：每个单元进它经 include 图可达的那一个进程组——`Shared/`（14 个单元 6,062 行，三平台与 SpringBoard 共用的值层）、`SpringBoard/`（7 / 1,887）、`WeChat/`（15 / 5,409）、`App/`（19 / 6,264，QQ / 抖音运行时与适配器）、`Extension/`（2 / 1,272）；只移动，import、两个 Makefile、160 个测试文件与 ABI 合同表随改（`extract_contracts.py` 顺带把 `Notification/` 加进扫描目录，selector 3,630 → 3,703）。`tools/audit_coupling.py` 新增 `quickReplyProcessViolations`（进程目录之间除 `Shared` 外的任何引用），为空；守卫 `MFQuickReplyProcessDirectorySourceTests` 钉住。D6（拆 QQ / 抖音适配器）未随之做，见下。

**D14 第一刀**（2026-10-26，§10 阶段 3 第 1 项）：`Service+Router.inc`（1,991 行、32 个方法）改由新单元 `SmallWindow/Service/MFSmallWindowAdmissionController.m` `#include`，对象由根 Router 持有（`MFSmallWindowRouter.admissionController`，`sharedService` 创建）；控制器的 `routerMode` 恒为 YES，切片里 7 处 `root = routerMode ? self : self.router` 写成 `typeof(self)` 形式后在控制器内解析为自身，worker 创建改传 `self.rootService`。Service 保留 32 个一行转发器：原来以 `!self.routerMode` 提前返回的 7 个方法，转发器照样提前返回；`openBundleIdentifier:fromSource:` 的 worker 分支仍走 `performOpenBundleIdentifier:`。Service 的类扩展与锁屏恢复见证接口搬进 `MFSmallWindowService+Private.h`（两个单元共用；扩展里混有 `nullable` 与未标注的指针，放进头文件会触发 `-Wnullability-completeness`，该头文件内关掉此检查，与原来在 `.m` 里的情形一致；两个在 RoleInteraction 切片里定义却从未声明的 selector 与 Lifecycle 切片的 worker 初始化方法补了声明），切片用到的 5 个常量与 4 个辅助函数搬进 `MFSmallWindowServiceInternal.h`（`static inline`）。控制器向 Service 回转发 14 个 selector。控制器起初照搬了 Service.m 的 71 个 import，其中 23 个声明的东西切片不用，删后只剩 48 个（多算的 Core 6、Scene 2、Geometry 6、Runtime 8 条边随之消失）。未做：Router 的 `pending*` / `transition*` / `activeNotification*` 属性仍在 Router 上（控制器经 `routingComponent` 读写），搬进控制器是下一步；三条回归路径（Mini ↔ 轻量、全屏 ↔ 浮窗、普通关闭）待上机。数字：Service 本体 837 → 532 行，控制器 164 行（另 include Router.inc 1,991），Private.h 447，Internal.h 82；`routerMode` 60 → 70 处（32 个转发器里保留的 7 个提前返回、控制器与 `rootService` 的判定）。`audit_coupling.py` 的重复窗口榜上新增 `AdmissionController.m ↔ Service.m` 23 个窗口（32 个转发器的签名）——转发器固有，属性搬走后不变。测试：新脚本 `tests/materialize_service_text.sh` 把控制器、Service、内部头文件拼成守卫读的“Service 文本”（控制器在前：切“第一个匹配 selector 的方法”的守卫要看到切片体而不是转发器）；8 个守卫改经它读（HardBoundary、LauncherIntent、NotificationKeyboardBoundary、NotificationLiveV2、PlatformQuickReplyProduction、ImmediateClose 原来直接物化 `Service.m`；NotificationConversationRule 的 TTL 常量改钉 Internal.h；ResponsibilitySlice 把 Router.inc 的 include 钉在控制器上）；`MFLauncherIntentSourceTests` 的 `capturePendingLauncherIntent…` 区域从第 2 次出现改为第 1 次；夹具宏 `MF_ROUTER_STATE_STUB` 补 `rootService`。

**R11**（2026-10-26）：冷热 Bootstrap 的取消复位（issuance gate、Registry 预留、14 个热交接字段归零）与失败路径（`cancelAny…`、surface transfer 取消、open transaction 收尾、underlay 恢复、terminal report 与日志）各收成热切片里的一个方法——`resetBootstrapHandoffStateCancellingReservation:reason:issuanceCancelled:issuanceBegan:` 与 `finishFailedBootstrapHandoffForBundleIdentifier:reason:details:underlayClearReason:reportEvent:logStage:logMutation:`，冷切片以自己的字符串调用。副作用顺序相同、日志内容相同（热取消里 `reservation` 的读取从 gate 取消之后挪到之前，gate 不碰该字段）。数字：`BootstrapHandoff.inc` 621 → 659 行，`ColdBootstrapHandoff.inc` 559 → 516 行；两文件的共享窗口 41 → 12（剩下的是两个 begin 方法的采样与截止判定，各带自己的字段）。测试：185 守卫“cold cancellation must invalidate a queued launch before its side effect”改钉共享复位 selector；`MFVerboseEvidenceGateSourceTests` 的结果级判定接受这一条参数化 stage（两个调用方传的都是 failed 结果）。

**R14 与 B38**（2026-10-26）：`Runtime/MFPrivateABI.h` 收进整数 setter `MFPrivateABISetInteger`（按参数宽度分支、异常读作拒绝，即 `MFSceneSystemBackgroundTransition` 的版本），整数 getter `MFPrivateABIIntegerGetter` 改为按返回宽度分支（即 Provider 的版本）——此前共享版对 "qQlLiI" 一律按 `NSInteger (*)(id, SEL)` 调用，arm64 对 32 位返回只保证寄存器低半部分，这是 B38，顺手修掉；调用方 `MFSmallWindowSystemAdaptation` / `MFWorkspaceHandoffTransaction` 的包装不变，接受的编码从 6 种变 11 种——以及方法 / ivar 清单 `MFPrivateABIMethodListing` / `MFPrivateABIIvarListing`（相关性谓词由调用方给）。Provider 的 `MFSceneSessionIntegerGetter` / `SetInteger` / `FilteredMethodsV145` / `FilteredIvarsV145`、BackgroundTransition 的 `MFBackgroundSetInteger`、OwnerHandoff 的 `TargetMethodsV153` / `TargetIvarsV153` 保留名字成为一行包装（谓词 `MFSceneOwnerHandoffTargetNameRelevantV153`）。数字：Provider 7,491 → 7,328 行（F11 后 6,932）、BackgroundTransition 459 → 382、OwnerHandoffController 5,834 → 5,796、`MFPrivateABI.h` 181 → 420（含 R16）。Provider ↔ OwnerHandoff 的共享窗口降到榜外；Provider ↔ BackgroundTransition 的 11 个窗口在 R14 后仍是 11——它们来自 Provider 里一段从未编译的旧代码，见 F11。守卫未改。

**R16**（2026-10-26）：`MFPrivateABINormalizedIMP`（指针认证剥离）与 `MFPrivateABIImageLocation`（IMP 所在镜像的名字与偏移）收进 `MFPrivateABI.h`；微信清单的两处与未读的一处 dladdr 块改调它，两份 ptrauth 剥离函数删除。能力 shadow 日志行不动：`MFWeChatSessionInventorySourceTests` 与 `MFPlatformConversationABIDiagnosticSourceTests` 的 Perl 守卫逐 token 钉住 28 个字段的 schema，共享一个格式化函数要改两个守卫。工具数字不变（10：剩下的是能力日志的 18 行与 `start` 的主线程跳板 9 行）；其余 9 个文件里的 ptrauth / dladdr 副本未动。

**D4 第一步**（2026-10-26）：`MFInterprocessBridgeCore.m` 端口回调的 220 行 if 链拆成 8 个 handler 函数（按族相邻：弹幕 2、前台状态 1、键盘 3、诊断 2，函数体照搬分支体），登记在 `MFBridgeMessageHandlers` 表里，回调只查表；8 个消息号由 `static const CFIndex` 改为一个 `CF_ENUM`（值不变），表才能是编译期常量。未做：每族一个状态对象——14 个静态量（`MFBridgeNextSequence`、`MFBridgeBufferedEvents`、`MFBridgeClientEventHandler`、`MFBridgeLatestKeyboardState` …）被 4 个行为夹具按名字直接赋值，改名属阶段 4 的测试改造。数字：1,824 → 1,870 行，文件级静态变量 71、静态函数 31。`MFBarrageTapOpenSourceTests` 钉的声明文本随 enum 改。

**F11**（2026-10-26，R14 时发现）：`MFIOS17SceneSessionProvider.m` 四段 `#if defined(MF_SCENE_LEGACY_BACKGROUND_EVIDENCE_ONLY)`（396 行）删除：宏在产品树与测试里都没有定义，四段只互相引用——Provider 自己那份系统后台事务（`MFSceneSessionCommitSystemBackground`，与 `MFSceneSystemBackgroundTransition` 逐行相同）、keep-alive 后台校验方法及其声明与代际属性。F10 的符号扫描看不到预处理掉的文本。构建产物不变；Provider 7,328 → 6,932 行；R14 的 Provider ↔ BackgroundTransition 共享窗口随之归零。

**工具**（2026-10-26）：`tools/audit_tests.py` 把只被其他测试脚本调用的辅助脚本（`materialize_service_text.sh`）算作已接入 `run.sh`，“未被 run.sh 调用的脚本”仍为 0；`tools/audit_coupling.py` 的扫描目录加 `Notification/`（此前漏掉该模块的全部出边）。

**本批数字**（工具复算）：主 dylib 编译单元 180 → 186、四目标去重 198 → 204、主 dylib 编译单元行数 79,656 → 79,020、闭包 458 / 112,759 → 473 / 113,207、`.inc` 仍 32 个、Service 本体 + 21 个 `.inc` 14,445 → 14,124（另控制器 164）、主 dylib 常开 `NSLog` / `MFVerboseLog` 437 / 312 → 436 / 313、跨模块边 347 → 410（Notification 的出边 19 此前未计；SW/System 入边 24 原来是 `Service/` 的 21 条；`MFPrivateABI.h` import 24 → 31；`MFPreferences.h`、`MFSystemLockState.h` 的新入边；控制器自己的 48 个 import）；重复窗口：R11 41 → 12，R14 11 / 10 → 0 / 榜外，R16 仍 10，R10 仍 27 / 21 / 8，新增控制器 ↔ Service 23。目录：Runtime 21 / 4,613、Notification 4 / 1,325、QuickReply 57 / 20,894、Barrage 10 / 1,654、SW/Core 16 / 3,820、SW/Geometry 18 / 2,512、SW/Scene 24 / 21,119、SW/Presentation 10 / 10,849、SW/Interaction 13 / 7,890、SW/System 3 / 1,658、SW/Service 9 / 2,313 + 21 个 `.inc` 13,592、`Tweak.xm` 373。测试：`tests/` 496 个文件、302 个脚本（187 编译真实源码，其中 100 个先切文本；115 个只做文本检查；62 个 `.m.in`）、候选号命名 23 个。

**本批未做与理由**：
- **D6** 拆 QQ / 抖音适配器：`MFPlatformQuickReplyRuntime.m` 2,200 行 + 10 个 `.inc` 4,496 行，类扩展 159 个属性，QuickReply 的大多数守卫钉这一个文件的文本；不是机械移动，前置是先为 Dock / 通知 / 弹幕 / 未读建行为测试（阶段 4）。
- **D9** 过渡对象：`interactiveShrink` 同时住在 Router（进行中的一次）、每个 worker 的 Context（落位后的那一次）与 Presenter（渲染），12 个行为夹具（`MFFullscreenDeferredHandoffTests.m.in` 9 处、`MFVisualLifecycleTests.m.in` 7 处 …）直接引用；D20 已把手指跟踪推进收成 `handleFullscreenShrinkProgressForGesture:`，Router 上只剩 3 个字段；下一步是把这 3 个字段与该方法收成 Router 持有的 `MFFullscreenShrinkTransition`，夹具随改（DEVELOPMENT 的 D9 行已按此改写）。
- **R10** 手势基类：Shrink / Mini 继承 `UIGestureRecognizer`，Corner 继承 `UIPanGestureRecognizer`，没有共同基类可抽；断言机制三份各有不同（Shrink 的延后获取、Mini 的合同探测、Corner 的看门狗失效计数），精确重复的只有仲裁样板（3 个 NO 委托方法 + canBePrevented / canPrevent 计数，38 / 16 行）与看门狗调度（17 行）；可行的是一个 `MFSystemGestureAssertion` 组合对象（获取 / 软硬看门狗 / 失效 / 代际 / 路线字符串），HardBoundary 守卫对每个识别器各 23 处钉文本随改（DEVELOPMENT 新增 P4 行）。
- **D11** 候选号：stage 名是 DEVELOPMENT / HISTORY 验收记录的词汇，改名切断追溯；随阶段 4 做。
- **D1 其余切片**（OpenPipeline、SurfaceReadiness、各 Handoff、Close）与 D14 的 Router 属性搬移、**D4** 每族状态对象：D14 / D4 的后续各步。

本批以一个包 `1.0.4-004`（代码提交 `e69a19a`）发布到越狱源（2026-10-26，用户要求一次出包，未上机）：总包验收清单见 HISTORY 该行。

2026-10-26 用户在上一批之后回复“你这些我全部都同意，全部都认可，你直接做就好”——剩余各项（含 D11 改名与 D1 的命名 / 范围、`.inc` 重排与文件改名）全部放行，继续一次出包、总包测试；第二批同日在工作树完成，以 `1.0.4-005`（代码提交 `e69d964`）出包、未上机。逐项（每项一个提交，每个提交前 Theos 构建通过、300 余个脚本逐个跑一遍找齐失败、再跑完整 `tests/run.sh`，结果见 BASELINE）：

**D14 第二步**（2026-10-26）：Router 为 Router 切片持有的 17 个字段（`pendingRoleRequest`、`pendingFloatingIntentDrainScheduled`、`pendingOpenRequests`、`pendingCloseRequests`、`pendingLauncherIntent`、`pendingLauncherIntentGeneration`、`pendingLauncherIntentDrainScheduled`、`pendingInteractiveReplacementBundleIdentifier`、`pendingInitialMiniBundleIdentifier`、`pendingInitialMiniAnchorSide`、`pendingOpeningDemotedBundleIdentifier`、`transitionInFlight` / `Generation` / `BundleIdentifier` / `RequiresGeneration`、`activeNotificationOutcome`、`transitionNotificationRequestIdentifier`——最后一个去掉了 `router` 前缀）成为 `MFSmallWindowAdmissionController` 自己的属性：控制器内 `self.<名字>`（107 处），其余切片经 Service 的 `admissionController` 访问器读写（121 处，`self.admissionController.<名字>`），Router.m 的诊断快照也经控制器读；两个 `NSMutableArray` 在控制器 init 建。夹具宏 `MF_ROUTER_STATE_STUB` 的 `admissionController` 返回同一个桩，`transition*` 的 KVC 别名照旧。守卫：`MFLauncherIntentSourceTests` 的“root Router must own one pending Launcher intent”改钉控制器头文件；HardBoundary 的 9 处 `routingComponent.<字段>` 序列改 `admissionController.`；`MFFullscreenDeferredHandoffTests` 切片锚点改控制器自读的写法；`MFSmallWindowRouterWorkerSourceTests` 把 `routerTransition*` 当退役访问器，故字段改名。Router 此时剩 45 个公开属性（D9 再去 3 个、加过渡对象 1 个后 42 个）。

**D9 过渡对象**（2026-10-26）：`SmallWindow/Service/MFFullscreenShrinkTransition`（Router 持有，`fullscreenShrinkTransition`）拥有进行中的 `interaction`、`lastRecognizer` / `lastIntentSequence`、候选采样 `sampleCandidateForGesture:` 与手指推进 `handleProgressForGesture:`（即 D20 收进 `FullscreenHandoff.inc` 的两个方法，正文照搬，`self.routingComponent.*` 改为自己的字段）；开始缩回经委托 `fullscreenShrinkTransition:beginShrinkOfBundleIdentifier:toMiniAnchorSide:` 回到根 Service（转给 `shrinkFullscreenBundleIdentifier:toMiniAnchorSide:`，再由 Router 切片准入）。组合根直接把 Launcher 的两个手势回调接到过渡对象；`MFFullscreenShrinkFixedFingerSample` 随之从 `Lifecycle.inc` 搬出成导出函数。Router 的三个字段删除；Router 切片 8 处改读 `fullscreenShrinkTransition.interaction`。落位后的那一次交互仍在每个 worker 的 Context（`context.interactiveShrink`）与 Presenter 上——过渡对象管“进行中”，Context 管“已落位”，这条边界以后再合。测试：`MFFullscreenGestureDeliveryTests` / `MFFullscreenDeferredHandoffTests` 改从新单元切方法体，桩的字段改名并实现委托；6 个 Service 桩的 `interactiveShrink` 改 `interaction`；`MFFullscreenGestureProgressSourceTests` 改钉新单元；夹具宏的 `fullscreenShrinkTransition` 返回同一个桩。

**R15**（2026-10-26）：`MFWorkspaceHandoffTransaction` 的六个生命周期事实（settings 的 foreground / backgrounded、scene 的 contentState、clientProcess 的 running / foreground / visibility）改从 `MFApplicationSceneLifecycleSnapshot` 取，12 个字典项按键拷入，其余所有权身份字段仍是它自己的；`MFHandoffIntegerGetter` 无人调用而删。Workspace 打开 / 回桌面两份早在 D2 时已归 `MFSmallWindowSystemAdaptation` 一处，R15 剩下的就是这段读取。共享窗口 12 → 0。`MFFullscreenNativeAnimationTests` 切辅助函数的终点锚改到 `MFHandoffOwnershipSnapshot`。

**D4 第二步**（2026-10-26）：`MFInterprocessBridgeCore.m` 的 50 个可变文件级静态量按族收成 5 个状态对象——`MFBridgePortState`（端口、run-loop source、会话标识、客户端 profile / 启动标志、拉取与状态队列、IPC 失败计数、资格 handler）、`MFBridgeBarrageState`、`MFBridgeForegroundState`、`MFBridgeKeyboardState`、`MFBridgeDiagnosticsState`，经 `MFBridgePort()` 等访问器（`dispatch_once`）到达；常量照旧。核心 191 处、6 个行为夹具 46 处按同一映射改名（`MFBridgeNextSequence` → `MFBridgeBarrage().nextSequence` …）；`@synchronized (MFInterprocessBridgeCore.class)` 一把锁不变——按族分锁需要行为测试先行。

**R10**（2026-10-26）：`SmallWindow/Interaction/MFSystemGestureAssertion`（“断言租约”）收进三个识别器各自那份 `SBSystemGestureManager` 机制：`mainDisplayManager` 查找与合同校验、`acquireSystemGestureDisableAssertionForReason:exceptSystemGestureTypes:` 调用、`invalidate` 调用、句柄、代际、看门狗的身份校验，以及类型编码与异常名的诊断。识别器只剩策略：原因字符串（`MeiFlowFullscreenShrinkGesture` / `MeiFlowFanMenuGesture` / `MeiFlowMiniGesture` / 探测用 `MeiFlowMiniGestureContractProbe`）、路线名、事件、看门狗到期做什么、失效失败是否保留句柄（Mini 保留，Shrink / Corner 丢弃）。三者没有共同基类（Shrink / Mini 继承 `UIGestureRecognizer`，Corner 继承 `UIPanGestureRecognizer`），所以仲裁样板（3 个 NO 委托方法 + canBePrevented / canPrevent 计数）与 touches 转发仍各一份。数字：Shrink 681 → 636 行、Corner 548 → 504、Mini 1,031 → 923（+ 租约 .h 48 / .m 142）；共享窗口 Corner ↔ Mini 27 → 25、Shrink ↔ Corner 21 → 17、Shrink ↔ Mini 8 → 14（三个识别器各自接租约的几行同形）。测试：两个编译 Mini 识别器的夹具链接租约单元；HardBoundary 的 Mini 失效序列改钉租约调用；`MFFullscreenDisplayCoordinatesTests` 的识别器桩加 `assertionLease` 返回自身。

**D1 第一步**（2026-10-26）：Router 为每个 bundle 建的 worker 实例改为子类 `MFSmallWindowBundleSession`（`routerMode` 恒 NO；`Router.inc` 的 `initWorkerWithBundleIdentifier:router:` 改 alloc 子类），它的编译单元 `#include` 六个完全不含 `routerMode` 分支的 worker 切片——BootstrapHandoff、BootstrapWorkspaceLaunch、ColdBootstrapHandoff、FullscreenHandoff、HandoffNormalization、SurfaceReadiness（共 2,970 行、25 个方法），文件按归属改名 `MFSmallWindowBundleSession+<名字>.inc`。基类 `MFSmallWindowService` 留根切片与五个仍带根分支的 worker 切片（Close、OpenPipeline、OpenFailure、UnderlayHandoff、RolePresentation；它们在 `self` 上调用搬走的方法时 `self` 必是 worker 实例，所以基类以类别 `(BundleSessionSlices)` 声明那 25 个 selector），本体 433 行 + 14 个切片 8,547 行（Router 切片 1,991 行仍由控制器 include）；子类单元 93 行 + 6 个切片 2,970 行。切片用到的 5 个常量（所有权解析重试次数 / 间隔、Bootstrap 的最长时长 / 轮询间隔 / 预留时长）与 2 个辅助（`MFSmallWindowNativeLayerSignature`、`MFSmallWindowClientGeometryWitness`）从 `Service.m` 搬进 `MFSmallWindowServiceInternal.h`（187 行）；`replacePresenter:inContext:` 补声明；D9 的过渡委托方法原在 FullscreenHandoff 切片，委托是根 Service，故搬回 `Service.m`。未做：五个带根分支的 worker 切片要先拆出根分支（`closeActiveWindowWithReason:` 的根分支、`performOpenBundleIdentifier:` 的 `routerMode` 拒绝等）再搬；Lifecycle / Reporting 按方法分根 / worker 两半（Lifecycle 的 worker 半：`handleFrontDisplayDidChange:`、`handleWorkspaceRouteObservation:`、`handleLandscapeWorkspaceExitForReason:`、worker 版 `handleSceneHandle:didDestroyScene:`；Reporting 的 worker 半：`beginReportForBundleIdentifier:source:`、`recordReportEventDirect:…`、`persistActiveReportTerminal:`、`sampleSurfaceTimeline…`）；最后删除 `routerMode`（现在 73 处）。Router 剩 42 个公开属性。测试：`materialize_service_text.sh` 把子类单元排在 Service 之后；ResponsibilitySlice 守卫把六个 include 钉在子类单元；182 / 185 / HandoffNormalization 的 include 钉改指子类单元；`MFSmallWindowLockStateDiagnosticSourceTests` 的区域终点从 SurfaceReadiness 的方法改为 Reporting 的第一个方法，它与 `MFPerformanceSourceTests` 改经 `materialize_service_text.sh` 读；`MFSmallWindowUnifiedArchitectureSourceTests` 的几何见证钉改指 Internal.h；12 个文件里的切片路径随改名跟进。

**D6 第一刀**（2026-10-26）：QQ 的三个切片（`MFQQQuickReplyAdapter+Topology.inc`、`+Inventory.inc`、`MFQQAvatarProductionLoader.inc`，1,489 行、17 个 selector）编进 `QuickReply/App/MFQQQuickReplyAdapter`，抖音的三个（`MFDouyinQuickReplyAdapter.inc`、`+Selection.inc`、`+Live.inc`，2,525 行、28 个 selector）编进 `MFDouyinQuickReplyAdapter`；两个适配器由运行时在 init 里以 `initWithRuntime:` 创建（弱引用运行时），运行时经只读属性 `qqAdapter` / `douyinAdapter` 持有。状态暂留运行时：切片里 `self.<属性>`（含 `strongSelf` / `weakSelf` / `completionSelf` / `timeoutSelf`）改为 `self.runtime.<属性>`（402 处），调用运行时与共享管线的方法改为 `[self.runtime …]`（37 处），抖音调 QQ 的两处改 `[self.runtime.qqAdapter …]`；运行时正文与四个共享管线（Unread、Avatar、Activation、LivePublication，1,630 行）调平台方法改 `[self.qqAdapter …]` / `[self.douyinAdapter …]`（6 / 13 处）。类扩展（113 个属性：QQ 前缀 32、抖音前缀 43、其余共享）、切片用到的 12 个常量、26 个 `static inline` 辅助、会话记录与 QQ 头像加载任务的 interface、抖音头像来源 struct 搬进 `MFPlatformQuickReplyRuntime+Private.h`（979 行），运行时本体 2,200 → 1,179 行；`publishSessions` 补声明；`observeControllerDidAppear:` 留在抖音适配器（两平台都从它进入，运行时的 hook 回调转给它）。未做：75 个平台前缀属性搬进适配器、`observeControllerDidAppear:` 的两平台分派拆开、两个适配器照搬运行时的 import 集合收窄（`audit_coupling.py` 现把 QQ ↔ 抖音适配器 .m 的 48 个共享窗口、各自 ↔ 运行时 .m 的 33 个记为重复，全是 import 行）。测试：新夹具 `tests/fixtures/MFQuickReplyRuntimeStub.h`（`MF_RUNTIME_SELF_STUB(类名)` 让编译切片方法的桩同时充当自己的运行时与两个适配器）与 `tests/materialize_runtime_text.sh`（两个适配器单元 + 运行时 + 私有头文件合成一份文本）；20 个守卫改钉——`run_qq_live_inventory_projection` / `run_qq_live_publication_epoch` / `MFDouyinSteadyInventoryWiringTests` / `run_douyin_live_publication` 的桩加宏并 `-I tests/fixtures`，`MFPlatformQuickReplyProductionSourceTests` / `MFPlatformConversationABIDiagnosticSourceTests` / `MFGlobalDockProductionSourceTests` 改读合成文本，`MFQQVisibleConversationTests` 从私有头文件切可见控制器辅助，其余按字面量改指私有头文件、适配器头文件或 `.inc`；`MFResponsibilitySliceSourceTests` 把六个 include 钉在两个适配器单元。

**D11**（2026-10-26，用户放行）：生产代码里 101 个带 `-vNNN` 候选号的 reason / stage 字面量去号（其中 6 个去号后与同一事实的无号字面量合一：`bootstrap-handoff-failed`、`cold-bootstrap-failed`、`client-surface-resumed`、`committed`、`rejected`、`direct-existing-scene`），生产 / 测试 / 工具里的每处引用随改（37 个文件）；24 个以候选号命名的测试文件改名（`MFBootstrapHandoff182SourceTests` → `MFBootstrapHandoffSourceTests`、`MFPreparedReceiver353Tests.m` → `MFPreparedReceiverTests.m`、`MFSceneTransition351Tests.m.in` → `MFSceneTransitionTests.m.in` 等），`run.sh`、按名字加载模板的脚本、BASELINE / DEVELOPMENT / README 的验证入口随改（9 个文件）；脚本自己打印的“… 222 source tests passed”一类文字未动。HISTORY 与本审查正文保留旧名作为历史；`tools/audit_tests.py` 的 `namesWithCandidateNumber` 为 0。诊断日志与报告里的 stage 名从此不带候选号——总包验收时按新名读日志。

**本批数字**（工具复算）：主 dylib 编译单元 186 → 191（`MFFullscreenShrinkTransition`、`MFSystemGestureAssertion`、`MFSmallWindowBundleSession`、两个 QuickReply 适配器）、四目标去重 204 → 209、主 dylib 编译单元行数 79,020 → 78,229、闭包 473 / 113,207 → 484 / 113,779、`.inc` 仍 32 个（Service 21 个 13,592 → 13,508 行：基类 14 个 8,547、子类 6 个 2,970、控制器 1 个 1,991；QuickReply/App 10 个 5,649 → 5,644）、Service 本体 532 → 433 行、主 dylib 常开 `NSLog` / `MFVerboseLog` 436 / 313 不变、跨模块边 410 → 486（新单元照搬宿主的 import：`MFSmallWindowBundleSession.m` 与 Service.m 66 个共享窗口、两个适配器之间 48、各自与运行时 33，`audit_coupling.py` 的重复榜前五全是这些 import 行，收窄留给下一批）、`MFPrivateABI.h` import 31 → 35、Router 公开属性 60 → 42、`routerMode` 70 → 73 处（含子类的实现与注释）、`MFInterprocessBridgeCore.m` 1,870 → 1,945 行（可变静态量 50 → 0，常量 17，静态函数 36，状态对象 5）、识别器 Shrink / Corner / Mini 681 / 548 / 1,031 → 632 / 500 / 922 行（租约 47 + 152）、`MFWorkspaceHandoffTransaction.m` 579 行且与 Provider 的共享窗口 12 → 0；测试 496 → 497 个文件、302 → 303 个脚本（编译 187、文本 116、模板 62，`run.sh` 外 0 个，带候选号的名字 0）。

**本批未做与理由**：
- **D1 其余**：五个带根分支的 worker 切片（Close、OpenPipeline、OpenFailure、UnderlayHandoff、RolePresentation）要先把根分支拆出再搬；Lifecycle / Reporting 按方法分根 / worker 两半；最后删 `routerMode`。每一步都改同一批守卫钉的文本，与第一步分包。
- **D6 其余**：75 个平台前缀属性搬进适配器会改 402 处读写与 20 个守卫的钉法，先在这一刀上做总包验收。
- **D4 按族分锁**：要行为测试先行（阶段 4）。
- **Router 命令接口、SessionRecord 不持有运行时对象**：D14 / D1 之后，不变。
- **阶段 4 测试改造**：未动（D11 已单独完成）。

本批以一个包 `1.0.4-005`（代码提交 `e69d964`）发布到越狱源（2026-10-26，用户放行全部剩余项、一次出包，未上机）：总包验收清单见 HISTORY 该行。

2026-10-26 用户在第二批之后要求：第三批把剩下的结构项做完，接着做阶段 4 测试改造与 D4 按族分锁，一起出一个包。第三批同日在工作树完成，以 `1.0.4-006`（代码提交 `dcd16de`）出包、未上机。逐项（每项一个提交，每个提交前 Theos 构建通过、300 余个脚本逐个跑一遍找齐失败、再跑完整 `tests/run.sh`，结果见 BASELINE）：

**D1 第二步**（2026-10-26）：角色由类决定——根是 `MFSmallWindowService`，每个 bundle 的 worker 是子类 `MFSmallWindowBundleSession`，子类覆写三个解析器 `isRootService`（NO）、`rootService`（`self.router`）、`routingComponent`（`self.router.routerComponent`）；由 `router == nil` 推导的实例标志 `routerMode` 与 `isRouterFacade` 删除。五个仍带根分支的 worker 切片编进子类（改名 `MFSmallWindowBundleSession+{OpenPipeline,OpenFailure,UnderlayHandoff,RolePresentation,Close}.inc`）：`performOpenBundleIdentifier:` 的 `routerMode` 拒绝、`validateCallbackContext:` 的 `routerMode` 拒绝随之消失（worker 由构造保证）；`closeActiveWindowWithReason:` 的根分支留在基类的 `MFSmallWindowService+Close.inc`（关闭聚焦的或全部记录），worker 分支成为子类的覆写。Lifecycle 与 Reporting 按方法分两半：worker 半（`handleFrontDisplayDidChange:`、`handleWorkspaceRouteObservation:`、`handleLandscapeWorkspaceExitForReason:`、worker 版 `handleSceneHandle:didDestroyScene:`；`beginReportForBundleIdentifier:source:`、`recordReportEvent:…`、`recordReportEventDirect:…`、`persistActiveReport` / `Terminal:`、`sampleSurfaceTimelineForCoordinator:…`）编进 `MFSmallWindowBundleSession+Lifecycle.inc` / `+Reporting.inc`，根半留在基类；`persistRootActiveSessionIndex` 的 worker 分支（转给 router）成为子类覆写；`start` 只被根调用（`Tweak.xm` 的 `sharedService`），两个 `if (self.routerMode)` 包装拆掉；`initWorkerWithBundleIdentifier:router:` 留在基类（它初始化基类自己的存储）。17 处 `root = routerMode ? self : self.router` 改 `self.rootService`，控制器切片里 7 处 `typeof(self) root = …` 改 `root = self`、8 处恒真守卫删掉；剩下的 31 处根专用守卫改读 `isRootService`。基类类别 `(BundleSessionSlices)` 声明子类切片的 60 个 selector（根切片在 worker 实例上调用它们）。数字：基类本体 433 → 412 行 + 11 个切片 6,700 行（含控制器 include 的 `Router.inc` 1,984）、子类 108 行 + 13 个切片 6,831 行；`routerMode` 73 → 0。测试：夹具宏 `MF_ROUTER_STATE_STUB` 用桩的 `routerMode` 回答 `isRootService`；20 个守卫改钉——改从子类切片取方法体（CloseVisualDeadline、ScenePreservationResult、WorkspaceRestoration、CloseIntent 把根关闭重新裹进桩的 `routerMode` 分支）、按子类文本读 worker 版 `closeActiveWindowWithReason:`（HardBoundary 五处、ImmediateClose；合成文本里同名 selector 的第一个是根版）、LockStateDiagnostic 的区域终点改为根半的第一个方法、ResponsibilitySlice 的 include 清单、VersionIdentity 的两处 `packageVersion` 分在两半；`run.sh` 的内联检查改读 `materialize_service_text.sh` 的全文。

**D1 第三步**（2026-10-26）：“Service façade”这个名字退役——`MFSmallWindowWorker.serviceFacade`（`id`）改为 `bundleSession`（`MFSmallWindowBundleSession *`），绑定 `bindBundleSession:`；Router 的查找改名 `bundleSessionForBundleIdentifier:` / `bundleSessionsSnapshot` / `bundleSessionBundleIdentifiersSnapshot`，调用点保持原来的基类类型。13 个文件；夹具宏、一个桩、一个守卫跟进。

**D6 第二步**（2026-10-26）：24 个 `qq*` 属性归 `MFQQQuickReplyAdapter`、24 个 `douyin*` 归 `MFDouyinQuickReplyAdapter`（各自的类扩展在 `<Adapter>+Private.h`，运行时私有头文件 import 它们），运行时 init 里的 6 个 QQ 可变集合与 live 客户端注册表改在 QQ 适配器 init 建、抖音的刷新状态初值改在抖音适配器 init 设。QQ 切片 48 处 `self.runtime.qq…` 改 `self.qq…`，抖音切片 131 处改 `self.douyin…`（读 QQ 的一处改 `self.runtime.qqAdapter.…`），运行时与共享管线 58 处 `self.qq…` / `self.douyin…` 改 `self.qqAdapter.…` / `self.douyinAdapter.…`。`observeControllerDidAppear:` 拆开：QQ 半（最近列表 / 聊天 / 数据线三种控制器）进新切片 `MFQQQuickReplyAdapter+Observation.inc`，抖音半留在 `MFDouyinQuickReplyAdapter.inc`，共同的尾段（已观察会话的未读标记、选中身份、发布、激活完成）各带自己平台原来的顺序；运行时的 hook 回调按 `platformIdentifier` 分派。未做：两个适配器与运行时之间仍是互相调用（`self.runtime …` 37 处、`self.qqAdapter` / `douyinAdapter …` 19 处），运行时的共享管线仍直接读平台属性。测试：`materialize_runtime_text.sh` 末尾追加两个适配器私有头文件；14 个守卫改钉；`MFQQVisibleConversationTests` 与 `MFLiveMemberAssetsTests` 的桩加 `MF_RUNTIME_SELF_STUB`。

**import 收窄**（2026-10-26，D1 / D6 的遗留）：`MFSmallWindowBundleSession.m` 删 8 个、`MFSmallWindowService.m` 删 11 个正文不点名任何声明的头文件；两个 QuickReply 适配器单元删 31 个运行时私有头文件已经带来的头文件，各留自己的头文件、运行时私有头文件与自己的扩展（45 → 11 个 import）。

**MFRuntimeServer**（2026-10-26，计划 M1 / D4 后续）：`Runtime/MFRuntimeServer`（`+start` → `[MFInterprocessBridgeCore startServer]`）是组合根启动 SpringBoard 端全局端口的入口；`MFBarrageEventBridge startSpringBoardServer`（弹幕桥只是端口的一个客户端）删除，`Tweak.xm` 改调它。端口、run-loop source、按族状态对象与 handler 注册表仍在核心里。

**D17 / R2 合同表**（2026-10-26）：`Runtime/MFPrivateABI.m` 内一张静态表，45 行——owner、类（运行时才解析的填空）、selector、该 owner 自己的校验接受的签名形状（去掉偏移量的类型码，`|` 分隔多种，`*` 表示任意返回类型；按别的方式校验的填空）、所在 image、用途。`MFPrivateABIRecordHookInstallation` 按 owner + selector（+ 类）查表，把方法的形状与裁决（matched / mismatch / unlisted / unchecked）记进安装记录与详细日志；调用点的校验原样不动，表只记录、不拒绝（零行为变化）。presentation-abi 快照加 `hookContracts`，类清单由表里的类 + 原来的 display-layout 集合生成。38 个安装点全部有行；QQ 头像两条按能力注册表的编码填，场景所有权交接的 setter 与 QQ 列表选择的 owner 填空。

**D4 第三步**（2026-10-26）：`MFInterprocessBridgeCore.m` 的 19 个 `@synchronized (MFInterprocessBridgeCore.class)` 改为各自族的状态对象——Port 2、Foreground 7、Barrage 4、Keyboard 5、Diagnostics 1；脚本核对每块只碰一个族（按块内的 `MFBridge<族>()` 访问器与两个辅助函数判定），没有一块嵌套另一族的锁。行为夹具 `MFSceneStateDeliveryTests.m` 里“加载 profile 时不能持有状态锁”的检查改锁 Port 族。

**R5**（2026-10-26）：`SBMainWorkspace` 三个打开入口（generic / trusted / untrusted）原来有两套 hook——`MFExternalApplicationRouter`（诊断作用域、用户动作设置）在 `Tweak.xm` 启动时装，`MFWorkspaceRouteObserver`（will-handle / returned 观察）在 Service 启动时装，后装的在外层。改为 `Runtime/MFWorkspaceOpenHub` 只装一次：订阅者实现 `MFWorkspaceOpenSubscriber`，拿到路线名、receiver 与五个参数和一个 `next`，必须同步调用一次（没调用时枢纽替它调，原生路线不会丢）；后订阅者包在外层，调用顺序与原来两套 hook 的嵌套完全一致（路由器先订阅、观察者后订阅）。枢纽自己的安装合同是观察者原来的按类型校验（返回 void、五个对象参数）；路由器保留它逐个 selector 的精确编码校验（`v56@0:8@16@24@32@40@?48`），只参与通过校验的路线；观察者的 `hookContracts` / `hooksInstalled` 由枢纽的合同推导、字段形状不变。路由器的 `_handleUserActionRequest…`、`_openURLCore…`、过渡上下文与执行 hook 不动；路由器的三个 original 指针与观察者的三个 hook 函数、两份合同校验删除（观察者保留 `MFWorkspaceMethodTypes` 给诊断快照）。合同表里两个 owner 的六行合成 `workspace-open-hub` 三行。测试：`MFExternalApplicationRouterTests` 的夹具多链接枢纽单元。

**阶段 4**（未做）：100 个切片测试把生产文本切进各自的桩里编译——改为链接真实编译单元，要么单元需要 UIKit（Service、Presenter、Scene、Launcher、Dock 视图，macOS 的 Foundation 夹具编不了），要么要先给单元开测试缝（Transport 的客户端命令 `MFPlatformClientFinishCommand` 等是 static 函数，4 个 ack / 命令测试切的就是它们；OpenRoutePolicy 的 `.c` 已经是真实链接，切的是旁边的 OpenPipeline 方法）。每个测试都是一次重写而不是机械改动，这一批做不完，也不做一半。116 个文本守卫“只留禁止回退”要逐条判断钉的是事实（日志 token、常量、禁止的调用）还是实现文本（include、方法在哪个文件、某一行代码），约 2,000 条断言，脚本判不了。两者留给下一批，按审查 §10 的顺序（Transport、Dock 协调器、通知查找、SessionRegistry、OpenRoutePolicy、弹幕合成）一次一个模块。

**本批数字**（工具复算）：主 dylib 编译单元 191 → 193（`MFRuntimeServer`、`MFWorkspaceOpenHub`）、四目标去重 209 → 211、主 dylib 编译单元行数 78,229 → 78,421、闭包 484 / 113,779 → 494 / 114,078、`.inc` 32 → 36 个（Service 21 → 24：Close / Lifecycle / Reporting 各分两份；QuickReply/App 10 → 11：QQ 的 Observation）、Service 基类本体 433 → 401 行 + 10 个切片 4,718、子类 93 → 100 + 13 个切片 6,831、`routerMode` 73 → 0（`isRootService` 31 处）、Router 公开属性 42 不变、跨模块边 486 → 465（SW/Service → Core 41、→ Scene 41、→ Runtime 33；QuickReply → Runtime 40）、`MFPrivateABI.h` import 35 → 34、`MFInterprocessBridgeCore.m` 1,947 行（常量 17、静态函数 36、按族锁 19 块）、运行时本体 1,179 → 1,174 行、类扩展 113 → 65 个属性、QQ 适配器 4 个切片 1,577 行、抖音 3 个 2,459 行、切片读运行时 402 → 221 处；测试 497 个文件、303 个脚本（编译 187、切片 100、文本 116、模板 62，`run.sh` 外 0 个）。

**本批未做与理由**：
- **阶段 4 测试改造**：见上，按模块一次一个，下一批开始。
- **Router 命令接口**：下一步是把 Router 的 20 个 `lockStateRecovery*` 属性与 `pendingLockStateRecoveryWitnesses` 收成一个状态对象（LockRecovery 切片 158 处、Reporting 17、Lifecycle 16 处读写，6 个夹具按名字赋值），D14 第二步同一套做法；本批时间给了 D1 / D6 / D4 / R5。
- **SessionRecord 不持有运行时对象**：记录对 `coordinator` / `presenter` / `openTransaction` / `sessionContext` 的强引用（RoleContracts 634 / 704 / 1135、ExternalHandoff 759、Router 切片 1607 处写）兜着对象的生命周期——Worker 在 `detachWorker:` 的下一轮主循环才拆环；改为经 Router 按 bundle 查找会改变释放时机，不是零行为变化，要先定设计、建行为测试。

本批以一个包 `1.0.4-006`（代码提交 `dcd16de`）发布到越狱源（2026-10-26，未上机）：总包验收清单见 HISTORY 该行。

2026-10-26 用户在真机验证前三批的全部改动无误之后要求：把剩下的全部做完。第四批同日在工作树完成，以 `1.0.4-007`（代码提交 `6b60902`）出包；用户 2026-10-27 实机验证通过。逐项（每项一个提交；改生产代码的提交前 Theos 构建通过，每个提交前完整 `tests/run.sh` 通过，结果见 BASELINE）：

**锁屏恢复见证状态对象**（2026-10-26，Router 命令接口的第一个对象）：Router 的 22 个 `lockStateRecovery*` 字段与 `pendingLockStateRecoveryWitnesses` 搬进 `SmallWindow/Service/MFSmallWindowLockRecoveryController`（Router 持有，`lockRecovery`），`LockRecovery.inc` 改名 `MFSmallWindowLockRecoveryController.inc` 编进它（11 个方法 912 行），属性去掉 `lockStateRecovery` 前缀（`lockStateDiagnosticSequence` → `diagnosticSequence`、`lockStateRecoveryDebounceGeneration` → `debounceGeneration`、`…WitnessArmed` → `witnessArmed`、`…InFlight` → `inFlight`、`…OperationGeneration` → `operationGeneration`、`…VisualFreezeActive` / `…VisualFreezeSequence` → `visualFreezeActive` / `visualFreezeSequence`、`…WitnessSequence` → `witnessSequence`、`pendingLockStateRecoveryWitnesses` → `pendingWitnesses`、`…WitnessRecord` / `Worker` / `Context` / `Coordinator` / `Session` / `RecordGeneration` / `CallbackGeneration` / `RecordIdentifier` / `SessionIdentifier` / `SceneToken` / `HandleToken` / `ProcessToken` / `Role` → `witness*`）。Service 留 `lockRecovery` 访问器与锁屏通知的一行转发器 `handleSystemLockStateDidChangeNotification:`，RoleContracts / RoleInteraction / Reporting / Router 切片读 `self.lockRecovery.<名字>`（16 处），控制器把四个根动作（`reconcileCameraAccessScope`、`drainPendingLauncherIntentForReason:`、`validateFloatingContractForWorker:`、`requestCloseWorker:`）交回 Service；报告键保留旧名（HISTORY 对照）。Router 公开属性 42 → 21。测试：夹具宏 `lockRecovery` 返回同一个桩，8 个测试文件跟改名，3 个守卫改钉。控制器单元照搬了 Service 的 import 集合，同批按第三批的规则收窄（59 → 48 个头文件）。

**SessionRecord 不持有运行时对象**（2026-10-26）：`MFSmallWindowSessionRecord` 的 `coordinator` / `presenter` / `openTransaction` / `sessionContext` 改为 weak。第三批后记担心的“改变释放时机”不成立：这四个对象由 worker 的 Context 持有（前三个）、Context 由 Worker 持有、Worker 由 Router 持有，记录从未是最后一个持有者，切片在交接与关闭时照旧显式清空它们；一条比窗口活得久的记录现在什么也兜不住。头文件注明持有关系。只改一个头文件。

**阶段 4：Transport**（2026-10-26）：4 个 Transport 客户端测试（`MFPlatformAcknowledgementTests`、`MFPlatformCommandConnectionTests`、`MFPlatformCommandDrainTests`、`MFPlatformConnectionRecoveryTests`）原来把 `MFPlatformClientFinishCommand` 到 `MFPlatformCommandDarwinCallback` 之间的 static 函数切出来、配上自己写的 send / 握手 / 校验桩编译。现在经 `tests/fixtures/MFPlatformTransportHarness.h` `#import` 真实单元 `QuickReply/Shared/MFPlatformQuickReplyTransport.m`，只换两个 CoreFoundation 端口原语（`CFMessagePortCreateRemote` / `CFMessagePortSendRequest`，弹幕桥测试 `MFBarrageBridgeDeliveryTests` 同一做法）：SpringBoard 一侧由测试的一个 block 扮演，请求经单元自己的编码、上限、hello 与认证元组、回复解码。测试二进制以 QQ 客户进程的身份运行（命名 `QQ`，`-sectcreate __TEXT __info_plist` 嵌入 `tests/fixtures/MFPlatformTransportHost.plist`），单元自己的配置与 `+startClientWithProcessGeneration:` / `+setClientNotificationIdentityHandler:` 就能走通，夹具只写一个静态量（沙盒 profile 视为已应用）。连接替换改走真实路径：SpringBoard 的 ready 事件 → `revalidateClientConnection:` → 新 server nonce 的 hello；“失败的 hello 不能抹掉认证”改为核对真实 ACK 请求里的 nonce。27 个场景全部保留，不开生产测试缝。变异核对：去掉 `MFPlatformClientCommandCanExecute` 的 nonce 比较、让失败的 hello 清掉 server nonce，各有测试报红。

**阶段 4：键盘帧桥**（2026-10-26）：`MFKeyboardFrameTransportTests` 原来链接 `MFInterprocessBridgeCore.m` 却把 `publishKeyboardFrameDictionary:` 的过滤段切成一个 `wire()` 函数；现在 `#import` 核心、只换端口原语，调用真实的 `+publishKeyboardFrameDictionary:`，取到的是客户端真正放上线的包，再交给 SpringBoard 的接受函数。

**阶段 4 其余的普查**（2026-10-26，`tools/audit_tests.py` 的切片数 100 → 95）：剩下的 95 个“切片”里，1 个是 `run.sh` 自己的内联切片；2 个（`run_app_client_flags.sh`、`run_quick_reply_retired_data.sh`）已经链接真实单元，只因在 `Tweak.xm` 文本上用 `index(` 核对接线顺序而被工具按启发式计入；72 个切的单元在 macOS 的 Foundation 夹具里编不了（`UIKit/UIKit.h`、`substrate.h`、`Preferences/PSListController.h`、`roothide.h`：Service、Presenter、Scene、Launcher、Dock 视图 / 协调器、微信生产者与清单、运行时、弹幕控制器、通知小窗控制器、相机守护、外部应用路由器、设置页）；9 个只切 Service / 适配器的 `.inc` 文本（同样要 UIKit）；11 个链接了真实的 `.c` / `.m`（OpenRoutePolicy、SurfaceLease、RequestOutcome、ScenePreservationResult、NativeApplicationRouter、Douyin 刷新策略……）但同时切旁边的 Service / 适配器方法文本。审查 §10 点名的后几个模块里，Dock 协调器、弹幕合成与通知查找的切片测试都在 UIKit 那 72 个里，SessionRegistry 没有切片测试（`run.sh` 内联段已真实链接）。再往下要么给 Service 建 UIKit 外的测试缝，要么在模拟器里跑——都不是测试改造能单独做的。

**文本守卫**（未做）：116 个脚本 13,445 行。本批试过按行分类（`grep -Fq` / `awk` 顺序 / `assert_file_contains` / `assert_*_excludes` / python `assert`），1,017 条检查里 15 个脚本一条也认不出——它们用自己的包装函数、变量驱动的循环、`rg`、`[ -n ]` 行号比较或 python 游走——“常量”一类 578 条里又混着包装调用，数字站不住，没有写进文档。逐条判断仍是读的工作，不是脚本的。

**本批数字**（工具复算）：主 dylib 编译单元 193 → 194（`MFSmallWindowLockRecoveryController`）、四目标去重 211 → 212、主 dylib 编译单元行数 78,421 → 78,539、闭包 494 / 114,078 → 496 / 114,242、`.inc` 36 个不变（Service 24：`LockRecovery` 改名 `MFSmallWindowLockRecoveryController.inc`）、Service 基类本体 401 → 409 行 + 9 个切片 3,808、子类 100 + 13 个切片 6,831、准入控制器 162 + `Router.inc` 1,984、锁屏恢复控制器 111 + 切片 912（11 个方法）、Router 公开属性 42 → 21、`isRootService` 31 处、跨模块边 465 → 506（SW/Service → Core 49、→ Scene 53、→ Runtime 37；QuickReply → Runtime 40；控制器单元收窄后仍保留 48 个头文件）、主 dylib 常开 `NSLog` / `MFVerboseLog` 437 / 314；测试 498 个文件、303 个脚本（编译 187、切片 95、文本 116、模板 58，`run.sh` 外 0 个）。

**本批未做与理由**：
- **文本守卫只留禁止回退**：见上。
- **阶段 4 其余 92 个切片测试**：见普查；需要 UIKit 或 Service 的测试缝。
- **Router 命令接口的其余**：Router 仍有 21 个公开属性（Worker 表、Launcher、横屏等）由切片经 `routingComponent` 直接读写；把它们收成方法要逐族设计，锁屏恢复是第一个族。

本批以一个包 `1.0.4-007`（代码提交 `6b60902`）发布到越狱源（2026-10-26；用户 2026-10-27 实机验证通过）：总包验收清单见 HISTORY 该行。

2026-10-27 用户实机验证 `1.0.4-007` 无误后要求继续做剩下的内容。第五批同日在工作树完成，以 `1.0.4-008`（代码提交 `6359414`）出包、未上机。逐项（每项一个提交；改生产代码的提交前 Theos 构建通过，每个提交前完整 `tests/run.sh` 通过，结果见 BASELINE）：

**Router 命令接口第二步**（2026-10-27）：Router 剩下的 21 个公开属性里 13 个是裸状态，按族处理。①准入族：`keepAliveCloseInFlight` / `keepAliveCloseSupersededByLauncher`（关闭请求）、`pendingLauncherInteractionEvents`（Launcher 意图）、`fullscreenTargetBundleIdentifier`（transition*）、`notificationOutcomeHandler`（通知会话激活）归 `MFSmallWindowAdmissionController`，D14 第二步同一套做法：Router 切片读自己的属性，其余切片读 `self.admissionController.<名字>`（36 处）；经可能为 nil 的 transition worker 读到的那一处保留显式的 nil 判断。②保留后台任务：`retainedBackgroundTasks` 原是每个切片直接下标的公开可变字典，改为 Router 私有，Router 答六个命令（`retainedBackgroundTaskForBundleIdentifier:`、`setRetainedBackgroundTask:forBundleIdentifier:`、`removeRetainedBackgroundTaskForBundleIdentifier:`、`removeRetainedBackgroundTasksForBundleIdentifiers:`、`enumerateRetainedBackgroundTasksUsingBlock:`、`retainedBackgroundTaskCount`），语义与字典逐一对应（nil 任务即删除，下标赋 nil 本来如此）；39 处调用一一改写，含两处先经 worker 的 routingComponent 再回退根的 `?:` 写法照搬。③AppSwitcher 视觉遮挡：Router 的 `visibleSwitcherWindow` / `switcherVisualOcclusionActive` 与 Lifecycle 切片拥有它们的三个方法（Switcher 窗口可见性通知、语义 AppSwitcher 状态变化、遮挡调和）成为 `SmallWindow/Service/MFSmallWindowSwitcherOcclusionController`（Router 持有，`switcherOcclusion`；属性改名 `visibleWindow` / `visualOcclusionActive`），方法原文搬入，锁屏恢复的配方：Router 在创建锁屏恢复控制器处创建它，服务留两个通知入口的一行转发器给组合根，其余切片读 `self.switcherOcclusion.visualOcclusionActive`（10 处）；单元 import 按第三批的规则收窄到 47 个（第一轮因共用的私有头要宿主的 import 报错，照搬锁屏恢复控制器的集合再收）。Router 公开属性 21 → 14：剩下的是 8 个对象引用与委托（准入 / 锁屏恢复 / Switcher 遮挡三个控制器、过渡对象、Launcher、报告仓、worker 表、会话登记表）、`started`，以及只有根 Reporting 切片读写的 4 个报告去抖字段（根活动会话索引持久化的调度与代、键盘外置的指纹与代）——再收要先定报告状态的归属。测试：夹具宏答 `admissionController` / `switcherOcclusion` 与六个保留任务命令（经 KVC 走桩自己的字典），4 个桩改名属性，4 个守卫改钉（More 面板守卫改读含控制器的服务全文：遮挡转发给 Launcher 的那行搬进了控制器）。

**阶段 4：Transport 的文本守卫改为行为测试**（2026-10-27）：读过 13 个钉 Transport 文本的守卫后逐条判定。钉实现文本而行为可测的，改为真实单元上的场景：客户端新建 `MFPlatformClientContractTests`（经第四批的 harness，15 个场景——hello 恰好七个键与值、QQ 专用端口且不与抖音 / 微信共用、认证请求恰好元组加 op、进程代非 UUID / 无处理器 / 进程名不对三道门（最后一道由同一二进制改名 `NotQQ` 运行）、live display 发布为消息 105 / op `publish-live-display-v2`、回复丢失重试一次后接受、session-invalid 先重握手、四次耗尽报 `transport-exhausted`、拒绝也走满预算、接受且 `notificationLookupReady` 时立即 fetch、查找答案六种归一化（not-found / not-ready / 未知理由 → not-ready / matched / 记录非 UUID → not-ready / ambiguous 原样））；服务端在 `MFQuickReplyTransportBoundaryTests` 新增两组场景（hello 多键 / 缺键 / 超长字符串拒绝且不抛异常、QQ hello 投到抖音端点不建任何状态、同会话 hello 保留待处理激活并沿用 nonce、单飞（待处理时第二次入队返回 nil）、激活成功清目标未读、未读批次一条畸形即全不生效、未读变化只重发一次快照、相同未读不重发、ambiguous 立即失败关闭、not-ready 与"记录尚未发布"都等下一修订、发布该记录的修订恢复查找并派发激活、客户代只在主线程作答；查找 not-found 后约一秒以同一请求重发、过期后不再重发）。禁止回退（退役符号、共享端点、强制转型、不存在的 libSandy 符号）与常量（重发间隔 1.0 秒、上限 8）的钉子保留；设备才能证明的事实（沙盒 profile 名的映射）保留；"必须用共享 libSandy 加载器"改为禁止 Transport 自己 `dlsym(`。共删 52 条实现文本钉子：`MFPlatformQuickReplyProductionSourceTests` 的五个 awk / sed 结构断言与它的自变异检查、13 条 `require`；`MFNotificationLookupReissueSourceTests` 8 → 2 条；`MFNotificationUnreadGateSourceTests`、`MFNotificationConversationRuleSourceTests`、`MFNotificationLiveV2SourceTests`、`MFGlobalDockProductionSourceTests`、`MFQQPersistentDockSourceTests`、`MFQQStableLivePublicationSourceTests`、`MFSingleAccountLiveDockBoundarySourceTests`、`MFQQNotificationIdentityActivationSourceTests`、`MFWeChatNotificationIdentityActivationSourceTests` 各删它们钉 Transport 客户端 / 服务端文本的部分。`tools/audit_tests.py`：文本守卫脚本数不变（没有整个删掉的脚本），编译脚本 187 → 188。其他模块的文本守卫未动：同样逐条读，一次一个模块。

**本批数字**（工具复算）：主 dylib 编译单元 194 → 195（`MFSmallWindowSwitcherOcclusionController`）、四目标去重 212 → 213、主 dylib 编译单元行数 78,539 → 78,869、闭包 496 / 114,242 → 498 / 114,409、`.inc` 36 个不变、Service 基类本体 424 行 + 9 个切片 3,589（Lifecycle 切片 390 行）、子类 100 + 13 个切片 6,825、准入控制器 167 行 / 24 个属性 + `Router.inc` 1,986、锁屏恢复控制器 111 + 切片 912、Switcher 遮挡控制器 282 行、Router 公开属性 21 → 14、跨模块边 506 → 544（SW/Service → Core 55、→ Scene 64、→ Runtime 40；QuickReply → Runtime 40）、主 dylib 常开 `NSLog` / `MFVerboseLog` 437 / 314；测试 500 个文件、304 个脚本（编译 188、切片 95、文本 116、模板 58，`run.sh` 外 0 个），`MFPlatformQuickReplyProductionSourceTests` 1,174 → 898 行。

**本批未做与理由**：
- **文本守卫（Transport 以外）**：按模块逐条读，下一个是桥核心（7 个守卫钉 `MFInterprocessBridgeCore.m`，`MFBarrageBridgeDeliveryTests` 与键盘帧测试已经是真实核心）。
- **阶段 4 其余 92 个切片测试**：见第四批普查；需要 UIKit 或 Service 的测试缝。
- **Router 的 4 个报告去抖字段与 `started`**：见上。

本批以一个包 `1.0.4-008`（代码提交 `6359414`）发布到越狱源（2026-10-27，未上机）：总包验收清单见 HISTORY 该行。

2026-10-27 用户要求把剩下的改完，全部改完后自行实机测试所有功能。第六批同日在工作树完成，以 `1.0.4-009`（代码提交 `9141977`）出包、未上机。逐项（每项一个提交；改生产代码的提交前 Theos 构建通过并跑完整 `tests/run.sh`，只改测试的提交前跑改到的脚本，六个测试提交之后与候选树各再跑一轮完整 `run.sh`，结果见 BASELINE）：

**Router 命令接口第三步**（2026-10-27）：Router 剩下的 4 个裸状态是根报告的去抖字段（`rootActiveSessionIndexPersistScheduled` / `Generation`、`keyboardExternalizationFingerprint` / `Reason`），只有 `Service+Reporting.inc` 的根半读写。做法与锁屏恢复控制器相同：`Service+Reporting.inc` 改名 `MFSmallWindowReportingController.inc`，编进新单元 `MFSmallWindowReportingController`（`.h` 7 个方法 4 个属性，`.m` 99 行，Lifecycle 里与其他三个控制器相邻创建），四个字段是它的属性，两个报告键与 0.05 秒合并间隔随方法搬走；方法原文照搬，只去掉根判断（控制器只为根存在）、把留在 Service 的相机范围核对改经 `self.service` 调用。Service 留 `reporting` 访问器与五个一行转发器（Lifecycle、通知结果与子类的 Reporting 切片经它调根）；夹具 `MF_ROUTER_STATE_STUB` 以 KVC 答 `reporting`。Router 公开属性 14 → 11，剩下的全是对象引用（四个控制器、过渡对象、Launcher、报告仓、Worker 表、会话登记表）、委托与 `started`——D19 说的“裸状态改走命令接口”到此没有裸状态可收；再往下是把 Router 并进组合根，不在本审查的清单里。新单元照搬锁屏恢复控制器的 import 集合再按使用裁到 51 个（`MFVersion.h`、`MFCandidateIdentity.h`、`MFLiveObjects.h`、`MFPreferences.h` 四个是报告方法自己要的）。守卫：Performance 的合并区间从控制器文本取，VersionIdentity / ResponsibilitySlice / DirectSceneLaunch / Preferences / materialize 跟着新单元。

**一个自 2026-10-22 起静默未跑的守卫**（2026-10-27，做第三步时发现）：`tests/MFLandscapeHorizontalResetRequestTests.sh` 第 9 行引用了未定义的 `$MF_PROJECT_DIR`（f7cdbf1 把 `MFPreferences.m` 加进它的编译行时写错了变量），`set -eu` 下本该退出 1；但 bash 3.2（macOS 的 `/bin/sh`）在设了 EXIT trap 时把 `set -u` 的展开错误报成退出码 0（`set -e` 的命令失败、编译失败与 assert 中止都正确传出，只有未定义变量这一种被吞），所以它的行为测试（`MFLandscapeHorizontalResetRequestTests.m`：复位请求等浮窗、空闲时执行、重复请求答一次、重启后续跑）与 python 检查五天没跑过，`run.sh` 也没停过。它钉的角色变更检查（`if (!self.routerMode)`）在 5f5cb8c（2026-10-26，`routerMode` 删除）就已失效，同样没人发现。改为 `$ROOT`，钉子改钉 `runPendingIfIdle` 调用，跑通。随后把 302 个脚本逐个跑一遍并扫 stderr（unbound variable / bad substitution / syntax error / No such file），只有这一个。约定记在 DEVELOPMENT 的测试改造行：带 EXIT trap 的脚本里未定义变量不会让套件失败，脚本只用自己定义的根路径变量，逐个脚本跑一遍时同时扫 stderr。

**阶段 4：六个模块的文本守卫改为行为测试**（2026-10-27）：按第五批的判法逐条读，先列出每个守卫钉在“已被真实测试链接的单元”上的条数（57 个守卫有，其余钉的全是 UIKit / SpringBoard 单元），再按 §10 的顺序取模块。
- 桥核心（Runtime，第五批点名的下一个）：新建 `MFBridgeCoreContractTests`，`#import` 真实的 `MFInterprocessBridgeCore.m`、只换两个端口原语与 Darwin post，每个场景一个进程——弹幕点按请求（专用消息号 8、App 侧在非主线程发送且只带标识符；合格且新鲜的请求到达处理器，不合格发送者 / 过期 / 超长 / 多余字段都丢）、键盘收起命令（shrink 范围的收起带 bundle 与空 scene、不需外置会话；scope 键只许 shrink 命令；每条命令都做精确 bundle 核对）、前台状态发布（语义相同不重发、几何代际与方向变化重发、越界代际拒绝）。`MFBarrageTapOpenSourceTests`、`MFFullscreenShrinkKeyboardSourceTests`、`MFPerformanceSourceTests`、`MFSmallWindowOrientationSourceTests` 删 15 条；客户端五次重试的常量与日志 token 保留。
- 通知查找（§10 点名）：`MFNotificationConversationLookupTests` 本就链接真实的查找、遍历、挑战与信封代码，加五个场景——平台比较精确（前缀 / 后缀 / 大小写变体都不算）、只经严格 getter 读（返回 Class 的 `threadID` 不读）、QQ 信封恰成一个 token 且 QQ 从清单匹配到、微信信封是唯一 token（不再加通用字段 token）、一条通知里两个信封即歧义、不登记。顺带新建 `MFPrivateABIObjectGetterTests`（`Runtime/MFPrivateABI.h` 原样编译：只调无参、编码以 `@` 开头的方法，Class 返回除非点名否则拒绝，异常与未知 selector 读作 nil）。七个守卫删 21 条（含 `MFNotificationDiagnosticSourceTests` 钉共用 getter 门的三条与查找 helper 的一条）；禁止回退与日志 token 保留。读代码时见到：查找的微信分支把信封计数只写进日志行、不写进引用的 `details`（QQ 分支两处都写）——`details` 只供日志，未改。
- 对象图 walker（Notification）：`MFNotificationObjectGraphWalkerTests` 原样编译头文件，在小图上验证广度优先、每对象一次（共享子节点与环）、节点上限、深度门、enqueue 拒绝 nil / 自身 / 满队列、停止信号、七个子 selector；守卫的 4 条头文件钉子删，三个 UIKit 调用方的规则钉子留。
- 工厂重置（Runtime）：`MFFactoryResetTests` 加断言 `MFFactoryResetOwnsPreferenceName` 认领悬浮球 PNG / GIF、不认领外来偏好文件；`MFLauncherOrbImageSourceTests` 的 2 条删。
- OpenRoutePolicy / StartupRoleGeometry（§10 点名）：`MFSmallWindowOpenRoutePolicyTests.c` 早已覆盖 `MFDirectSceneLaunchSourceTests` 钉的全部输入 / 结果 / 顺序，`MFSmallWindowStartupRoleGeometryTests.c` 覆盖三个启动角色与 Mini 缩放：17 条删；`chromeHeight` 在 Mini 摆位里的份额测试没断言，1 条留。
- Dock 投影（§10 的 Dock 协调器）：协调器与视图是 UIKit 单元、没有 Foundation 测试，它们的钉子全留；`MFQuickReplyDockProjectionTests` 覆盖的投影策略顺序钉与入口钉 2 条删。
合计 61 条实现文本钉子删除、三个新测试脚本（桥核心、walker、getter）、两个既有测试加场景（查找、工厂重置），`tools/audit_tests.py`：编译脚本 188 → 191，文本守卫脚本数不变（没有整个删掉的脚本），切片 95 不变。SessionRegistry（§10 点名）没有文本守卫钉它、行为测试早已真实链接，无事可做；弹幕合成只有设置页的范围核对读它的文本，留。

**模拟器探路**（2026-10-27）：为阶段 4 剩下的 92 个切片测试试了模拟器路线：`MFSmallWindowShellPresenter.m`、`MFKeyboardCarrierController.m`、`MFFullscreenShrinkGestureRecognizer.m`、`MFSmallWindowDisplayCoordinateMapper.m` 四个 UIKit 单元用 iPhoneSimulator SDK 能原样编成目标文件（无告警）；但本机只有 iOS 27.0 / 27.1 的模拟器运行时，产品面向 iOS 16–17，而且这些单元在 SpringBoard 里靠私有 ABI 与 hook，模拟器 App 进程里没有宿主对象——能证明的只是“编得过”与纯 UIKit 几何，每个测试仍是一次重写，还给套件加一个 Xcode / 模拟器依赖。没有动手，等用户裁决。

**本批数字**（工具复算）：主 dylib 编译单元 195 → 196（`MFSmallWindowReportingController`）、四目标去重 213 → 214、主 dylib 编译单元行数 78,869 → 78,986、闭包 498 / 114,409 → 500 / 114,565、`.inc` 24 个不变（基类 8 + `Router.inc` + 子类 13 + 两个控制器切片）、Service 基类本体 443 行 + 8 个切片 3,188（Lifecycle 切片 392 行）、子类 100 + 13 个切片 6,825、准入控制器 167 行 / 24 个属性 + `Router.inc` 1,986、锁屏恢复控制器 111 + 切片 912、Switcher 遮挡控制器 282 行、报告控制器 99 + 切片 400、Router 公开属性 14 → 11、跨模块边 544 → 586（SW/Service → Core 62、→ Scene 75、→ Runtime 46；QuickReply → Runtime 40）、主 dylib 常开 `NSLog` / `MFVerboseLog` 437 / 314；测试 506 个文件、307 个脚本（编译 191、切片 95、文本 116、模板 58，`run.sh` 外 0 个）。

**本批未做与理由**：
- **阶段 4 其余 92 个切片测试**：见第四批普查与上面的模拟器探路；需要 UIKit 外的 Service 测试缝或模拟器。
- **其他模块的文本守卫**：按钉在已真实链接单元上的条数排下一批——ABI 能力解析器（`MFABICapabilityResolverSourceTests` 20 条，`MFABICapabilityResolverTests.m` 在）、QQ / 微信通知服务身份与 protobuf（三个守卫约 15 条，各自的 `.m` 测试在）、横幅收起（`MFNotificationBannerDismissSourceTests` 14 条，`run_notification_banner_dismissal.sh` 真实链接）、Scene 方向观察者的详细证据门（`MFVerboseEvidenceGateSourceTests` 21 条 python 断言，`MFSceneOrientationSystemObserverTests.m` 在）、Service 守卫钉的四个 `.c` 策略（各 1 条）与 Scene handoff 控制器 / 任务生命周期桥（`MFSmallWindowHardBoundarySourceTests` 46 + 27 条，先要判定链接它们的 `.sh` 是真实单元还是带桩）；其余守卫钉的都是 UIKit / SpringBoard 单元，留。
- **Router**：没有裸状态可收，见上。

本批以一个包 `1.0.4-009`（代码提交 `9141977`）发布到越狱源（2026-10-27，未上机）：总包验收清单见 HISTORY 该行。
