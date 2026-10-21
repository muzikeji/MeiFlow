# 2026-10-19 架构审查：实际架构、文档核对、重复逻辑、业务偏差与解耦

日期：2026-10-19。基线：`main` = `07827e3`（`control` = `0.8.8-436`，与 v0.8.8-436 安装包同一份源码，工作树干净）。本文取代 2026-10-16 审查（基线 429，`git show 07827e3:docs/AUDIT-2026-10-16-CODE-REVIEW.md`），沿用其编号（D = 结构、R = 重复、B = 业务、F = 缺陷 / 死代码、M = 文档不符），新增问题接着往下编。

验证状态：本文的全部数字由 §11 的命令在 436 上复算；`sh tests/run.sh` 的结果记录在 [BASELINE](BASELINE.md)。§8 的 B23–B25 与 §3.2 来自 2026-10-19 经 USB（usbmuxd，`idevicecrashreport`）从目标设备拉取的 526 份系统报告：崩溃、JetsamEvent、每小时一份的 memory-snapshot；设备上没有 sshd 在监听（22 / 44 / 2222 均被远端立即关闭），所以没有做任何设备内操作。其余结论来自源码阅读与可复算统计。

## 1. 结论

1. **文档与代码的事实层面基本一致，不是“基本不符”。** 本次把 ARCHITECTURE、BUSINESS-CONTRACTS、BASELINE、CONSTRAINTS 和六个模块 README 里能用代码验证的断言逐条核对：`%ctor` 分派顺序、8 个全局 IPC 消息号、9 个会话端口消息号、5 个 libSandy profile、全部设置键与默认值、功能直达链接、以及 60 余个业务常量（洪峰 2.5 秒 / 4 条、保留 64 条 / 120 秒、队列 40 / 同时滚动 24 / 去重 128、激活 TTL 6 秒 × 48 次 × 0.25 秒、挑战 30 秒 / 24 令牌 / 8 槽 / 重发 8 次、缩放 0.70 / 0.34 / 0.45、Mini 关闭 52 pt / 420 pt/s、相机名单 3 个 / 30 秒、悬浮球 174 px / 48 帧 / 20 MB、Dock 可见 5 / 固定长按 3 秒……）全部与代码相符；BASELINE 的 576 / 162 条日志、111 个类扩展属性、60 处 `routerMode`、99 个 Context 属性、21 个 Environment 引用也逐一复算成立。真正不符的是 9 处（§4）：1 句过时描述（QuickReply README 仍写“App 未运行时反复重试”，408 起已直接跳过）、1 个漏跑的测试脚本（BASELINE 写“未被 run.sh 触达 0 个”，实际 1 个）、以及 7 处数字 / 措辞漂移。全部已按代码改正。
2. **实际架构应按“进程拓扑”而不是按目录来读。** 代码运行在 8 种进程角色里：SpringBoard、设置 App、所有第三方 UIKit App、微信 / QQ / 抖音三个平台 App、QQ 与微信的通知扩展、`mediaserverd`、root 诊断服务。三个功能目录（SmallWindow / QuickReply / Barrage）每个都横跨多个进程，真正稳定的边界只有 IPC（全局端口 8 个消息、三个会话端口 9 个消息、诊断端口 7 个操作）和四个协议接缝。目录只表达“功能”，不表达“谁在哪个进程里运行”，这是读代码时最容易误判的地方（§6 D15、D16）。
3. **解耦阻力的根因是 `.inc` 文本拼装（D14，新增）。** 32 个 `.inc`（19,242 行）被 `#include` 进 3 个编译单元：`MFSmallWindowService.m`（21 个，拼成 14,738 行的一个类）、`MFPlatformQuickReplyRuntime.m`（10 个，111 个类扩展属性）、`Tweak.xm`（1 个）。切片不是 category，共享同一个类扩展里的全部私有状态，所以 Router 要 60 个属性、Context 要 99 个、运行时类要 111 个——任何一片都能改任何状态。D1、D6 是它的两个表现。改 `.inc` 文件名或搬目录不会改变这一点。
4. **私有 ABI 访问没有统一入口（D17，新增）。** 产品代码里 412 处 selector 查找、227 处 `NSClassFromString`、246 处 `objc_msgSend`、55 个不同的私有 selector 字符串、54 个私有类名，114 个各自命名的静态取值函数，其中“按类型编码校验后再 `objc_msgSend`”的同一段辅助函数被复制到 20 个文件（R22）；48 处 `MSHookMessageEx` 分布在 15 个文件，`MSHookMessageEx` 的 extern 声明重复写了 10 次。每个私有调用都在本地自我防御，但没有一张“依赖哪些类 / selector / 类型编码”的总表。这既是最大的重复来源，也是 iOS 版本风险无法集中评估的原因。
5. **重复逻辑**：上一轮的 R4a–d、R20、R21 已在 434–436 消除；R10（三个系统手势识别器 27 / 21 / 8 个窗口）、R11（冷 / 热 Bootstrap 41 个窗口）、R12（Dock 绑定两份）、R15、R16、R19（余 12 个窗口）仍在。新增 R22–R27（§7）：20 份取值辅助函数、3 处手写的平台名映射、前台 Scene 枚举两份、锁屏 Darwin 观察三份、Dock 协调器的 bundle 白名单字面量、以及工具新报出的 4 对文件（轻量几何 ↔ 横屏原生几何 10、运行时 ↔ QQ 头像加载 8、抖音适配器 ↔ 微信路由 7、微信头像 ↔ 昵称 7）。
6. **业务设计偏差**：上一轮的 B5（root 常驻诊断服务）、B17（弹幕拉取方自报 bundle）仍成立；B9、B10、B15、B16 已解决。新增 5 项（§8）：B18【高】通知下拉开窗对**所有** App 全局生效且默认开启，等于替换了 iOS 自己的“下拉展开 / 快捷回复”手势；B19 两个弹幕参数键没有界面；B20 Dock 固定要长按 3 秒；B21 打开第三个 App 时静默退掉已有 Mini；B22 微信假名密钥存在自身 defaults 里会随备份走，与 QQ / 抖音的 0600 文件不一致。B18 需要产品决定，其余是改进项。
7. **测试**：272 个脚本中 178 个编译真实代码（其中 96 个先从生产源码切文本）、94 个只做文本检查、62 个 `.m.in` 模板；`MFPlatformABIRegistryBindingTests.sh` 没有被 `run.sh` 调用（F6，新增，本次已补进）。统计改由 `tools/audit_tests.py` 复算。
8. **设备证据（2026-10-19 补充）**：目标设备的系统报告给出三个此前文档里没有的运行事实——SpringBoard 在使用期间以每小时约 50–100 MB 的速度增长到 1.1–1.5 GB，随后因 `per-process-limit` 被杀重启（10-12 起 7 次，B25；同日真机定位到小窗每次打开 / 关闭各留一张满屏 IOSurface，440 排除了双重挂起快照，441 归因到 alloc / new / copy 家族 selector 经 `objc_msgSend` 调用时未接管 +1 并修复）；微信一次冷启动被 scene-create 看门狗杀掉时，主线程正停在 MeiFlow 的清单枚举里（B24）；相机资格是对 SpringBoard 主线程的 0.1 秒同步询问，主线程一卡就按“无授权”处理（B23，本次已修）。B18、B20 由用户在同日确认为产品决定，不再是偏差。

## 2. 方法

| 手段 | 内容 |
| --- | --- |
| 编译集合 | `python3 tools/audit_current_architecture.py`：三个 `Makefile` 的编译单元、引号 include 闭包、未进入闭包的源文件 |
| 依赖与重复 | `python3 tools/audit_coupling.py --pairs 40`：跨模块引号 import 边；8 行归一化窗口的文件对 |
| 测试分层 | `python3 tools/audit_tests.py`（本次新增）：编译 / 切片 / 文本 / 模板 / 未被 `run.sh` 调用 |
| 定向统计 | `routerMode`、属性数、`NSLog` / `MFVerboseLog`、`MSHookMessageEx` 与 extern 声明、selector / 类名字符串、取值辅助函数副本、CFPreferences 读取点、bundle id 字面量、候选号（命令见 §11） |
| 逐条核对 | `Tweak.xm` 全文；Runtime 全部头文件与 IPC 消息表；Barrage 管线；QuickReply 的 Transport / Runtime / Dock 协调器 / 共享 live 发布 / 平台识别头文件；SmallWindow 的 Service / Router / Worker / Execution / Coordinator / Registry / Environment 头文件与 Router / OpenPipeline / Lifecycle 切片的方法表；通知开窗控制器与查找全文；设置页四个 plist；`layout/` 全部文件；三个构建脚本 |
| 设备证据 | `idevicecrashreport -e`（usbmuxd，无需 SSH）拉取 526 份报告：43 份提到 MeiFlow 的崩溃、33 份 JetsamEvent、265 份每小时 memory-snapshot（`Processes[].Footprint`，16 KB 页）；`idevicesyslog` 60 秒空闲采样（46,203 行，MeiFlow 8 行、全部来自微信通知扩展）；clang 静态分析 20 个热路径文件（只报出可忽略的 nullability 与 CF 返回值提示） |
| 未做 | 逐行审阅 `MFIOS17SceneSessionProvider`（7,399 行）、`MFSmallWindowShellPresenter`（6,418）、`MFSceneOwnerHandoffController`（5,851）、`MFSmallWindowLauncherController`（2,545）；设备内操作（无 sshd） |

## 3. 规模（436，可复算）

| 指标 | 数值 |
| --- | ---: |
| `MeiFlow.dylib` / `MeiFlowCamera.dylib` / `MeiFlowPrefs` / `meiflow-diagnostics` 编译单元 | 178 / 5 / 16 / 5 |
| 四目标去重编译单元 | 194 |
| 引号 include 闭包 | 447 文件 / 111,400 行 |
| 主 dylib 编译单元行数（不含 `.inc`） | 79,327 |
| `.inc` 切片 | SmallWindow/Service 21 个 / 13,555 行；QuickReply 10 个 / 5,649 行；Runtime 1 个 / 38 行 |
| `MFSmallWindowService` 本体 + 21 个 `.inc` | 14,738 行 |
| 产品目录内未进入闭包的源文件 | 0 |
| 主 dylib 常开 `NSLog` / 受开关控制的 `MFVerboseLog`（编译单元 + `.inc`） | 576 / 162 |
| 单文件最大 | `MFIOS17SceneSessionProvider` 7,399、`MFSmallWindowShellPresenter` 6,418、`MFSceneOwnerHandoffController` 5,851、`MFSmallWindowLauncherController` 2,545、`MFPlatformQuickReplyTransport` 2,508、`MFSceneTaskLifecycleBridge` 2,251、`MFDouyinQuickReplyAdapter.inc` 2,231、`MFPlatformQuickReplyRuntime` 2,199、`Service+Router.inc` 1,980 |
| 私有 ABI 访问面 | selector 查找 412、`NSClassFromString` 227、`objc_msgSend` 246、不同私有 selector 字符串 55、不同私有类名 54、静态取值函数 114、`MSHookMessageEx` 48 处 / 15 文件、extern 声明 10 份、Logos `%hook` 7 组 |
| `tests/` 文件 / `*.sh` / 编译 / 切片 / 文本 / `.m.in` | 463 / 272 / 178 / 96 / 94 / 62 |

按目录（`.m/.h/.c/.inc`）：Runtime 49 个 / 5,592 行，Barrage 22 / 2,285，QuickReply 131 / 29,590，SmallWindow 222 / 71,592（Core 4,975、Geometry 3,620、Scene 22,722、Presentation 11,147、Interaction 10,298、Service 18,830），prefs 18 / 1,503，Diagnostics 3 / 486，`Tweak.xm` 341。

### 3.1 实际的进程拓扑

| 进程 | 由谁启动 | 运行的组件 |
| --- | --- | --- |
| SpringBoard | `%ctor` SpringBoard 分支 | App 开关发布、相机名单、应用打开 hook + 原生路由、弹幕管线 + 全局 IPC 服务端、三平台会话端口服务端、三个 Dock 协调器、键盘承载、小窗服务（2 秒后）、通知下拉 / 弹幕点按 / 后台未读入口、`BBServer` 与横幅位 hook |
| 设置 App | `%ctor` Preferences 分支 + PreferenceLoader | 设置图标 hook；`MeiFlowPrefs.bundle`（根页、二级页、黑名单预览客户端、诊断客户端、悬浮球图片） |
| 所有第三方 UIKit App | `%ctor` 普通 App 分支 | Scene / 几何上报、键盘客户端（总是）、3 个键盘 hook（按开关）、弹幕客户端（按开关）、生命周期取证（详细日志时） |
| 微信 | 同上 + 平台分支 | `MFWeChatQuickReplyProbe`：清单、live-v2、头像 / 昵称、未读、导航、本地通知信封 |
| QQ / 抖音 | 同上 + 平台分支 | `MFPlatformQuickReplyRuntime`（共用）+ 各自 `.inc`；QQ 另有收付款快捷操作执行器 |
| QQ / 微信通知扩展 | `%ctor` 扩展分支（最先返回） | 给通知内容加身份信封 |
| `mediaserverd` | `MeiFlowCamera.dylib` 自身 constructor | 后台相机资格 hook |
| `meiflow-diagnostics` | LaunchDaemon（root、常驻） | 统一日志采集服务 |

跨进程只有四条通道：全局 CFMessagePort（8 个消息）、三个会话 CFMessagePort（9 个消息）、诊断 CFMessagePort（7 个操作）、notify(3) 状态 + Darwin 通知（唤醒与少量标量：App 开关、相机名单提示、功能快捷请求时间戳）。没有任何原生对象跨进程。

### 3.2 设备上的运行事实（2026-10-19，iPhone 15 Pro / iOS 17.1.1）

| 来源 | 事实 |
| --- | --- |
| 265 份 memory-snapshot | SpringBoard footprint 在使用期间持续上升（10-13 22:17 939 MB → 10-14 09:17 1,148 MB；10-14 17:21 824 MB → 20:21 1,488 MB；10-18 14:08 998 MB → 19:15 1,149 MB），夜间空闲时完全持平（10-14 01:17–09:17 一直 1,141 MB），被杀后回到约 250 MB |
| 33 份 JetsamEvent | SpringBoard 以 `per-process-limit` 被杀 7 次（10-12 ×2、10-13、10-16 ×2、10-19 ×2），另 10-14 21:09 以 `highwater` 被杀（99,100 页 ≈ 1.5 GB） |
| 43 份提到 MeiFlow 的崩溃 | 只有 1 份故障线程里有 MeiFlow 栈帧：微信 10-12 18:24 scene-create 看门狗（`0x8BADF00D`，CPU 配额 7.54 秒耗尽），主线程停在 MeiFlow 的 `dispatch_after` 回调 → 微信私有方法 → `NSInvocation`。抖音的 20 份崩溃全部在另一插件 `siwenjiajia.dylib` 的 `method_setImplementation` / `class_addMethod` 上，与 MeiFlow 无关 |
| 16 份 ExcUserFault_SpringBoard | `EXC_GUARD` / `XPC_EXIT_REASON_FAULT` 轻量 corpse，无镜像表，无法归因 |
| 60 秒空闲 syslog | SpringBoard 内 MeiFlow 没有任何周期性活动 |

## 4. 文档与代码不符（本次已改正）

| # | 旧文档说法 | 代码事实 |
| --- | --- | --- |
| M12 | QuickReply README“已知结构问题”：每条 QQ / 微信通知都登记挑战并排队未读，App 未运行时在挑战有效期内反复重试 | 408 起 `MFNotificationSmallWindowController observePublishedBulletin:` 先查 `hasLiveClientGenerationForBundleIdentifier:`，App 本次未连接则直接跳过（日志 `skipped=no-client-generation`）；且三平台相同 |
| M13 | ARCHITECTURE §3：`Tweak.xm` 279 行；Scene 21,719、Presentation 10,515、Interaction 9,170 | 432 给 `Tweak.xm` 加了键盘 hook 按开关安装的逻辑，现为 341 行；Scene 21,737、Presentation 10,516、Interaction 9,169；QuickReply `.inc` 5,649 |
| M14 | ARCHITECTURE §10、审查 §6.1：SW/Interaction → QuickReply 7 条 | 436 合并信封头文件后为 6 条 |
| M15 | ARCHITECTURE §11：Probe / Diagnostic 文件 25 个、9,003 行 | 24 个、9,032 行 |
| M16 | BASELINE：四目标去重编译单元 195；测试 458 文件 / 270 脚本 / 未被 `run.sh` 触达 0 | 194；463 / 272 / 1（`MFPlatformABIRegistryBindingTests.sh`，F6） |
| M17 | BUSINESS-CONTRACTS §2：QQ 扫一扫 `mqqapi://qrcode/scan_qrcode` | 实际 `mqqapi://qrcode/scan_qrcode?version=1&src_type=app` |
| M18 | ARCHITECTURE §5、BUSINESS-CONTRACTS §13：三平台假名密钥“文件 0600、不进备份” | 只有 QQ / 抖音是容器内 0600 文件并排除备份；微信的密钥在自身 standard defaults 里（随 App 数据进备份，B22） |
| M19 | BASELINE / DEVELOPMENT：完整 `tests/run.sh` 最后一次通过是 429 | 2026-10-19 在 436 上重跑，结果见 BASELINE |
| M20 | ARCHITECTURE §3 Runtime “15 / 3,681”，QuickReply “另 10 个 `.inc` 5,648 行” | 15 / 3,682；5,649 |

BUSINESS-CONTRACTS 的行为描述与代码一致；本次只补了 §6 的 B18、§3 的 B19、§5 的 B20 / B21 偏差标注与 §13 的密钥存放。CONSTRAINTS 无需改动。

## 5. 上一轮（2026-10-16）问题的当前状态

| 编号 | 内容 | 状态（436） |
| --- | --- | --- |
| D1 | `MFSmallWindowService` 一类两角 | 仍成立：`routerMode` 60、Service + 21 个 `.inc` 14,738 行、Context 直接赋值 262 处；根因见 D14 |
| D2 | `MFSmallWindowEnvironment` 被下层依赖 | 仍成立：21 个文件（Scene 10、Interaction 6、Presentation 4、Core 1）；头文件导出 40 余个函数，横跨前台 / 方向 / Scene 身份、Switcher 与锁屏遮挡、偏好读写、图标、Workspace 打开 / 回桌面、手势注册 |
| D3 | 通知业务住在 `SmallWindow/Interaction` | 仍成立：4 个文件，对 QuickReply 6 条边 |
| D4 | Runtime IPC 单体 | 仍成立：1,798 行、8 个消息一个回调、服务由 `MFBarrageEventBridge startSpringBoardServer` 启动 |
| D5 / D12 | 文件名与职责不符、取证代码在产品目录 | 取证已全部受详细日志门控（431：`MFSceneOrientationAuthorityProbe`、`MFSceneLaunchLayoutContextProbe`、`MFPlatformConversationABIDiagnosticProbe` 的 `start` / 调用点都先查 `MFVerboseLoggingEnabled()`，本次逐一确认）；改名未做（24 个 Probe / Diagnostic 文件、9,032 行） |
| D6 | QQ / 抖音共用运行时类 | 仍成立：类扩展 111 个属性、7 个 `.inc`；共享 live 发布（434）已把重复降到 12 个窗口 |
| D9 | Full → Mini 过渡对象化 | 未做 |
| D11 | 候选号进入标识符 | 仍成立：99 个带 `-vNNN` 的 reason 字符串；23 个测试文件名带三位候选号 |
| D13 | `MFAppShortcutPerformer` 反向依赖 SmallWindow | 仍成立（QuickReply → SW/Interaction 1 条） |
| R2 / R3 | 私有 ABI getter 与 hook 安装分散 | 仍成立并量化为 D17 |
| R4a–d、R20、R21 | 通知身份信封 / 密钥 / 假名 / 能力注册表成对实现 | **已解决**（434–436；注册表余 11 个窗口是各自的就绪条件） |
| R10 / R11 / R15 / R16 / R19 | 手势识别器、冷热 Bootstrap、Workspace 打开两份、微信对象读取、QQ ↔ 抖音库存 | 仍成立（27 / 21 / 8、41、12、10、12） |
| R12 | Dock 绑定在 Service 与 WorkerExecution 两份 | 仍成立：`MFSmallWindowService replacePresenterDirect:inContext:` 的回退段与 `MFSmallWindowWorkerExecution replacePresenter:inContext:reason:` 逐行相同，只在 worker 组件缺失或 Context 不属于该 worker 时走到 |
| R17 | 弹幕最大字数截断两次 | 仍成立 |
| B5 | 诊断服务 root 常驻、无上限 | 仍成立（`RunAtLoad` + `KeepAlive`，`main.m` 注释写明“无时长 / 字节配额”） |
| B9 / B10 / B15 / B16 | App 内 hook 无条件安装、日志量、取证常开、抖音黑名单预览 | **已解决**（432 / 433 / 431 / 430） |
| B17 | 弹幕拉取方自报 bundle | 仍成立（维持现状） |
| F2 / F3 / F4 | 不可达分支、无调用方函数、恒为 NO 的字段 | **已解决**（431 / 434；全仓无引用） |
| F5 | R12 回退分支 | 仍在 |

## 6. 解耦核对

### 6.1 依赖方向（`tools/audit_coupling.py`，引号 import 跨模块边）

| 方向 | 边数 | 说明 |
| --- | ---: | --- |
| SW/Service → SW/Core / Scene / Geometry / Presentation / Interaction | 21 / 14 / 11 / 7 / 3 | 根编排依赖所有子目录 |
| SW/Presentation → SW/Geometry / Core / Interaction / Scene | 21 / 3 / 3 / 2 | ShellPresenter 直接创建 Mini / 轻量识别器 |
| SW/Scene / Interaction / Presentation / Core → SW/Service | 10 / 10 / 4 / 1 | 21 条是 `MFSmallWindowEnvironment.h`；另 4 条是 Interaction → `MFSystemLockState.h` ×3、`MFSmallWindowService.h` ×1 |
| SW/Core → SW/Presentation / Scene | 3 / 3 | Coordinator / ServiceSupport / SessionContext 引具体类型 |
| SW/Scene → SW/Presentation / Core | 4 / 6 | 四个 provider 引 `MFSceneSurfaceContainerView` |
| SW/Interaction ↔ SW/Presentation | 2 / 3 | 双向 |
| SW/Interaction → QuickReply | 6 | 通知查找与开窗控制器：Transport、统一信封、挑战、抖音身份、未读队列 |
| SW/Service → QuickReply / Barrage | 5 / 1 | Transport、Dock 协调器、平台识别；弹幕资格 |
| SW/Presentation → QuickReply | 2 | Dock 宿主协议与 Dock 视图 |
| QuickReply → SW/Geometry / SW/Interaction | 1 / 1 | Dock 视图 → 附件布局头；`MFAppShortcutPerformer` → 功能目录头（D13） |
| Runtime ← SW/Service / Interaction / Scene / Presentation / Barrage / QuickReply / prefs / Diagnostics / Tweak | 14 / 9 / 8 / 7 / 9 / 9 / 10 / 4 / 13 | Runtime 是唯一被所有模块单向依赖的目录 |
| `Tweak.xm` → Runtime / Barrage / QuickReply / SmallWindow | 13 / 4 / 8 / 5 | 只做分派与接线 |

SmallWindow 六个子目录仍几乎两两互相依赖；真正稳定的边界只有四个协议（`MFSceneSessionProviding`、`MFSmallWindowPresenting`、`MFQuickSessionDockHosting`、`MFNativeApplicationHosting`）和 Runtime 的单向性。

### 6.2 主要问题

**D14 `.inc` 文本拼装是万能对象的根因【高，新增】** 32 个 `.inc`、19,242 行被 `#include` 进 3 个编译单元；`MFSmallWindowService.m` 第 1161–1181 行连续 include 21 片，`MFPlatformQuickReplyRuntime.m` 第 2016–2022 行 include 7 片。每一片都能读写同一个类扩展里的全部私有属性，所以状态只能越堆越多（Router 60、Context 99、Runtime 111），任何一片的改动都要重编整个 14.7K 行单元，静态分析与测试也只能按“切源码文本”的方式进行（§9 的 96 个切片测试正是这个后果）。D1、D6、R12、测试脆弱四个问题共享这一个根因。把 `.inc` 改成 category 不解决问题（状态袋不变）；必须让每片拥有自己的状态对象。第一刀建议切 `Service+Router.inc`（1,980 行：准入、待处理队列、Launcher 意图、通知激活重试）——它读写的 Router 属性最集中（`pending*`、`transition*`、`activeNotification*`），可以整体搬进一个 `MFSmallWindowAdmissionController`，Router 随之少约 20 个属性。

**D15 QuickReply 平铺 131 个文件，混合 5 种进程角色【中，新增】** 按名字粗分：微信进程 14 个、QQ 进程 12 个、抖音进程 6 个、SpringBoard 端 11 个、三平台 App 共用 16 个、通知扩展 2 个（其余为共享值模型）。同一目录里的两个文件可能永远不会在同一进程里加载（`MFQuickSessionDockView` 与 `MFWeChatSessionInventoryProbe`），而 import 关系又不受进程边界约束——例如 SpringBoard 端的 `MFNotificationConversationLookup` 直接 import 抖音进程用的 `MFDouyinSessionIdentity.h`。建议按进程分子目录（`SpringBoard/`、`WeChat/`、`QQ/`、`Douyin/`、`Extension/`、`Shared/`），并让 `audit_coupling.py` 检查“跨进程目录只允许引用 `Shared/`”。

**D16 Runtime 与 Barrage 的目录名与内容不符【低，新增】** `Barrage/MFAppSceneStatePublisher`（307 行）是 App → SpringBoard 的 Scene / 几何上报，供小窗使用，与弹幕无关；`Runtime/` 里混有生产 hook 入口（`MFExternalApplicationDiagnostics`，SpringBoard 应用打开路由）、`mediaserverd` 的 daemon 代码（`MFCameraDaemon`）、设置页代码（`MFLauncherOrbImageStore`、`MFSettingsIconHooks.inc`）、诊断服务代码（`Runtime/Diagnostics/`）。Runtime README 已注明“并非纯底层”，但目录本身仍在误导。

**D17 私有 ABI 访问没有统一入口【高，新增】** 数字见 §3。具体形态：

| 形态 | 数量 | 例 |
| --- | ---: | --- |
| 按类型编码校验后 `objc_msgSend` 的辅助函数副本 | 20 个文件 | `MFNotificationObjectByCallingSelector`（控制器）与 `MFLookupObject`（查找）逐字相同；`MFSmallWindowEnvironment.m`、`MFIOS17SceneSessionProvider.m`、`MFSceneTaskLifecycleBridge.m`、`MFKeyboardClientRuntime.m`、`MFAppSceneStatePublisher.m` 等各一份 |
| 各自命名的静态取值函数 | 114 | `MF…Getter` / `…Object` / `…Read` / `…Value` |
| `MSHookMessageEx` 调用 / extern 声明 | 48 处 / 10 份 | 声明重复在 QuickReply 8 个文件与 SmallWindow 2 个文件 |
| Logos `%hook` | 7 组 | 只在 `Tweak.xm` |
| 私有 selector / 类名字符串 | 55 / 54 | 散在 40 余个文件里 |

没有一处能回答“MeiFlow 依赖 SpringBoard / UIKit / 三个 App 的哪些类和 selector、期望什么类型编码”。`MFSystemPresentationDiagnostics` 在详细日志打开时写出的 `presentation-abi.plist` 其实就是这张表的运行时快照，却是从代码外部探出来的。建议 `Runtime/MFPrivateABI.{h,m}`：一张静态表（类、selector、类型编码、所在 image、用途）+ 一个类型化调用函数 + 一个 hook 安装函数（校验签名、记录安装结果），把 20 份辅助函数与 10 份 extern 声明替换掉；`presentation-abi.plist` 改为按表生成。

**D18 偏好读取有 5 套机制【低，新增】** `MFSmallWindowPreferenceBool/CGFloat`（Environment，38 处 / 12 个文件）、`MFBarragePreferences`（缓存对象）、`MFVerboseLogging.h`（header 内缓存）、`MFAppClientFlags`（给 App 的 notify 状态）、`MFQuickReplyPseudonymPreferences`，另有 `MFSmallWindowAppCatalog`、`MFLandscapeHorizontalResetRequest`、`MFFactoryReset`、`MFRootListController` 直接调 `CFPreferencesCopyAppValue`；`preferences.changed` 有 5 个独立观察者。合并为一个 `MFPreferences`（键常量 + 类型化读取 + 单一观察者 + App 端快照）即可，三平台 bundle id 字面量仍在 10 个文件出现 30 次（R26）也可随手收口。

D1–D4、D6、D9、D11、D13 见 §5，评估未变。

### 6.3 可以保留的良好设计

四个协议接缝；Runtime 的单向性；Geometry 与 Core 的纯 C 策略（可单测）；`MFSmallWindowSessionRegistry` 的“先出计划、后提交”；每平台独立端口 + processGeneration / nonce / TTL / ACK；live-v2 的“每个 revision 完整替换、只在 SpringBoard 内存”；一次性身份挑战让 SpringBoard 永远不读聊天身份；`MFNotificationConversationLookup` 把三个入口收成一个函数；`MFQuickReplyLivePublication.inc` 让 QQ / 抖音只提供 item 构建；`MFBarrageComposer` / `MFBarrageCoalescer` / `MFBarrageSpringBoardPipeline` 可单测；`MFAppClientFlags` 用 notify 状态解决沙盒 App 读不到偏好域的问题；`MFQuickReplyRetiredData` 这类一次性清理独立成函数并有行为测试；`build.sh` 从隔离副本构建并生成唯一的包身份。

## 7. 重复逻辑

`tools/audit_coupling.py` 8 行归一化窗口（前 40 对中与审查相关的）与人工发现：

| # | 位置 | 共享 | 处理建议 |
| --- | --- | ---: | --- |
| R11 | `Service+BootstrapHandoff.inc` ↔ `Service+ColdBootstrapHandoff.inc` | 41 | 抽“轮询–截止–取消”骨架 |
| R10 | `MFFullscreenShrinkGestureRecognizer` ↔ `MFSystemCornerPanGestureRecognizer` / Corner ↔ `MFSystemMiniGestureRecognizer` / Shrink ↔ Mini | 27 / 21 / 8 | 抽系统手势断言与触点跟踪基类 |
| R22【新增】 | 类型校验后 `objc_msgSend` 的辅助函数 | 20 个文件 | 随 D17 收进 `MFPrivateABI.h`；其中控制器与查找两份逐字相同，可立即合并 |
| R19 | `MFDouyinQuickReplyAdapter+Live.inc` ↔ `MFQQQuickReplyAdapter+Inventory.inc` | 12 | 两边注册通知身份回调的样板；拆适配器时处理 |
| R15 | `MFWorkspaceHandoffTransaction` ↔ `MFSmallWindowEnvironment` | 12 | Workspace 打开 / 回桌面两份，随 D2 合并 |
| R21 | `MFQQDisplayCapabilityRegistry` ↔ `MFWeChatDisplayCapabilityRegistry` | 11 | 436 后余下各自就绪条件与类样板，可不处理 |
| R14 | `MFIOS17SceneSessionProvider` ↔ `MFSceneSystemBackgroundTransition` / ↔ `MFSceneOwnerHandoffController` | 11 / 10 | 共享私有 ABI 调用工具（D17） |
| R16 | `MFWeChatSessionInventoryProbe` ↔ `MFWeChatUnreadEventProbe` | 10 | 共享微信对象读取工具 |
| R27【新增】 | `MFSmallWindowLightweightGeometry.c` ↔ `MFSmallWindowNativeLandscapeGeometry.c` | 10 | 两份纯 C 布局里相同的夹紧 / 边距段，抽公共函数 |
| R27 | `MFPlatformQuickReplyRuntime.m` ↔ `MFQQAvatarProductionLoader.inc` | 8 | 同一编译单元内的重复，拆适配器时处理 |
| R27 | `MFDouyinQuickReplyAdapter.inc` ↔ `MFWeChatSourceRelativeRouter.m` | 7 | 到达确认（settle）轮询骨架两份 |
| R27 | `MFWeChatAvatarProvider` ↔ `MFWeChatNicknameProvider` | 7 | 同一套镜像 / 回退读取 |
| R23【新增】 | 平台名字符串映射（`@"qq"` / `@"douyin"` / `@"wechat"`） | 3 处手写 | 改用已有的 `MFQuickReplyPlatformIdentifier`（已有 6 个调用方） |
| R24【新增】 | 前台 Scene 枚举：`MFHasActiveForegroundWindowScene`（弹幕客户端）↔ `MFSceneHostSelection`（Runtime） | 2 份 | 弹幕客户端改用 `MFSceneHostSelection` 的结果 |
| R25【新增】 | `com.apple.springboard.lockstate` Darwin 观察 | 3 处（Service.m、Lifecycle.inc、KeyboardCarrierController） | 一处观察、`MFSystemLockState` 发 NSNotification |
| R26【新增】 | Dock 协调器的 bundle 白名单：`coordinatorForBundleIdentifier:` 与偏好重载各写一遍三平台字面量 | 2 处 ×3 | 改用 `MFQuickReplyPlatformFromBundleIdentifier`；全仓 30 处字面量（10 个文件）统一到 `MFConstants.h` / `MFQuickReplyPlatform` |
| R12 | `Service replacePresenterDirect:` 回退段 ↔ `WorkerExecution replacePresenter:` | 逐行 | 删除回退段（F5） |
| R17 | 弹幕最大字数两次截断 | 逻辑重复 | App 端去掉二次截断 |
| R3 | `MSHookMessageEx` extern 声明 | 10 份 | 随 D17 |

## 8. 业务设计偏差

| 编号 | 现象 | 影响 | 建议 |
| --- | --- | --- | --- |
| B18 → 产品决定 | `SBNotificationBannerDestination` hook 对所有 App 的横幅生效，非会话 App 只打开普通小窗，三平台进入对应会话 | 2026-10-19 用户确认这正是预期：“所有 App 下滑打开小窗；只有对应 App 下滑进入对应对话”。代码与此一致，无需改动 | BUSINESS-CONTRACTS §6 改为产品决定 |
| B19【低，新增】 | `BarrageMaximumCharacters`（80，20–160）、`BarrageMaximumWidthRatio`（0.68，0.35–0.80）没有设置界面 | 用户无法调；代码却在两端读取并夹紧 | 要么加进弹幕样式页，要么改为常量并删除夹紧逻辑（与 R17 一起处理） |
| B20 → 产品决定 | Dock 头像长按 3 秒（`MFQuickSessionDockPinMinimumPressDuration = 3.0`） | 2026-10-19 用户确认 3 秒为预期。注意代码里的映射：长按 3 秒 = 固定到首位（再按取消），向 Dock 外侧拖出 18 pt 并确认 = 加入黑名单；设置页脚注写的也是这个映射 | 不改 |
| B21【低，新增】 | 已有轻量 + Mini 时打开第三个 App：旧轻量降为 Mini，旧 Mini 直接退出（`selectionPlanForBundleIdentifier:` 的 `miniRecordToReplace`） | 用户没有被告知某个小窗被关掉；Flyme 的做法是最老的进入“最近小窗”可找回 | 若产品接受，文档已写明；否则给被退出的 Mini 一个贴边或“最近”槽位 |
| B22【低，新增】 | 微信假名密钥存在微信自身 standard defaults（`com.xcode.meiflow.quickreply.wechat.pseudonym-material-v1`），随 App 数据进 iCloud / iTunes 备份；QQ / 抖音是容器内 0600 文件且排除备份 | 换机恢复后微信的固定 / 黑名单仍有效而 QQ / 抖音失效，行为不一致；文档此前笼统写“不进备份” | 文档已改为按平台写明；若要一致，可把微信也迁到容器文件（keyID 不变即可，迁移时读旧 defaults 一次） |
| B23【高，新增，437 已修】 | `MFCameraDaemon` 在 `mediaserverd` 每次 `hasBackgroundCameraAccess` 检查时同步向 SpringBoard **主 run loop** 发 CFMessagePort 请求，发送 / 接收各 0.1 秒；没有回复就按“无授权”交还系统原判断 | SpringBoard 主线程任何超过约 100 ms 的停顿（恰恰包括 MeiFlow 自己驱动的全屏 ↔ 浮窗动画、冷启动占位、App 启动）都会让小窗里正在用相机的 App 被 iOS 当作后台 App，采集会话被打断——这就是 2026-09-21 记录、2026-10-15 因“未复现”关闭的“小窗相机约 2 秒停帧”的机制 | 437：`mediaserverd` 记住上一次成功的回复；回复缺失时，只要 notify 提示里的 generation 仍等于那次回复的 generation，且发布它的 SpringBoard 进程仍存在（`kill(pid, 0)`），就沿用那次授权；提示变化、不可读、发布者消失、活回复不授权或 bundle 不同都照旧交还原判断。行为测试 `tests/MFCameraDaemonStallFallbackTests.sh` |
| B24【中，新增，438 + 439 已改】 | `MFWeChatSessionInventoryProbe start` 在微信进程启动后 0.35 秒就在主线程做首次清单枚举（`dispatch_after` → `runInventoryAttempt:`），逐个会话经 `NSInvocation` 调微信私有方法读联系人与 username；微信 275 个会话 | 微信冷启动处于 scene-create 看门狗窗口（CPU 配额 7.5 秒）；设备 10-12 18:24 的崩溃表明微信被杀时主线程正在这段枚举里。枚举本身多重也会抢占微信自己的启动 CPU，偶发把它推过配额 | 首次枚举不要落在启动窗口：进程仍在启动时（`UIApplication.sharedApplication` 为 nil 或尚未 `didFinishLaunching`）不排 0.35 秒的尝试，改由已有的 `applicationDidBecomeActive:` 刷新路径触发（前台启动），后台启动用 6 秒、最多 5 次的回退定时器且只在 `applicationState == Background` 时执行；探针已在运行的 App 里晚启动时保持现状。438 按此实现：`MFInventoryProcessStillLaunching()`（`sharedApplication` 为 nil 或 Inactive）、`scheduleLaunchFallbackAttempt:`。真机（微信 pid 2821）确认首次尝试已延后，但微信自己的 `unread-count-change` 事件仍在启动窗口内触发了枚举；439 让 `requestRefreshForReason:` 在启动期同样延后（launch-event-refresh 用例先红后绿）。Dock 与下拉进会话的时序待 439 真机验收 |
| B25【高，新增，已归因到 ARC 所有权，441 修并实测通过】 | SpringBoard footprint 在使用期间持续增长到 1.1–1.5 GB 后被 jetsam（§3.2），空闲时持平。2026-10-19 真机：重启后空闲 118 MB；开关微信 / QQ / 抖音 / 微信各一次 143 → 269 MB，关窗、杀 App 都不回落；439 的 `router.liveObjects` 关窗后每类至多 1 个，MeiFlow 自身对象不累积；按 VM 标签（`--vmtags`，经 task port 读驻留 / 压缩页）看，增长是 8 个 12,144 KB 的 IOSurface，记在 purgeable-nonvolatile 账本上（驻留 15 MB + 压缩 87 MB），每次开关恰好 +2 | 每 1–2 天一次 SpringBoard 重启（小窗全部消失、桌面重载）。两张快照都来自 `MFTaskPersistSuspendSnapshot`（`SmallWindow/Scene/MFSceneTaskLifecycleBridge.m`）：关窗持久化与多任务刷新各调一次，每次先用 `newSnapshotContext` + `saveSnapshotForSceneHandle:context:completion:` 存一张，再用 `newSnapshot` + `saveSuspendSnapshot:forSceneHandle:` 存一张；两张都被 SpringBoard 的快照管理器按不同键留存 | 440 去掉了 context 路线（每次持久化只保存一张挂起快照，`run_task_snapshot_persist.sh` 先红后绿），装机后 4 次开关窗仍是 8 张：1 秒采样显示每次打开 +1（不驻留，小窗揭示前约 3 秒）、关闭 +1（驻留 +20–33 MB），两种打开方式相同；不开小窗的全屏开 / 回桌面只有一张 2 秒即释放的瞬时表面；系统快照日志（SplashBoard / SceneSnapshots）显示挂起快照被正常替换与清理，Scene 标识符跨次稳定。根因（441）：alloc / init / new / copy 家族 selector 经 `id` 返回的 `objc_msgSend` 函数指针按名调用，ARC 按 +0 处理，每次多留一个引用：`newSceneViewWithReferenceSize:…` 的临时 SceneView（连同启动占位图，打开 +1）、`SBDeviceApplicationSceneViewController` 的 alloc/init、`_UIScenePresenter newSnapshot`（关闭 +1）、`transitionParameters mutableCopy`，以及通知信封的内容 `mutableCopy`（每条通知一份）。修法是 `void *` 返回 + `(__bridge_transfer id)` 接管或直接发消息；护栏 `MFSelectorFamilyOwnershipSourceTests.sh`。装机实测（2026-10-19）：4 次开关窗后满屏 IOSurface 0（修前 8），每次打开出现 1 张、关窗即释放；purgeable nonvolatile 0.9 + 6.7 MB（修前 15 + 87 MB）；footprint 172 MB（修前 269–286 MB）；`router.liveSystemObjects` 关窗后为空。设备侧工具：`/var/root/mf-footprint <name>` 读 footprint，`--regions` / `--vmtags` 按 VM 标签汇总（后者含压缩页），`--vm` 读 `task_vm_info` 账本（purgeable、graphics / media 标签），`--hist <name> <tag>` 按大小直方图，`--images` 列已映射的 MeiFlow 镜像；`/var/root/mf-snap-sample.sh` 每 5 秒记 footprint / purgeable / 满屏 IOSurface 数到 `/var/root/mf-snap.log`；`/var/root/mf-diag-ctl start|stop|status` 直接驱动诊断采集（这台设备上 `idevicesyslog` 收不到 SpringBoard 的任何日志） |
| B26【中，新增，442/443/446/447 四个假设均非触发点，448 修根因并实测通过】 | 微信小窗里扫一扫运行中，全屏下滑缩成 Mini 再点开成轻量后预览冻结，放大为全屏即恢复；白条上推的 Mini 不冻结 | 真机持久化统一日志（2026-10-20 11:36，方法与时间线见 DEVELOPMENT 448）：缩 Mini 时 App 离开全屏布局，mediaserverd 的 `FigCaptureClientApplicationStateMonitor` 把微信判为 `Backgrounded` 并询问 `hasBackgroundCameraAccess`，这发生在浮窗提交前 50 ms（RunningBoard 全程报微信可见，换 presenter 时也没有再丢继承）；此时微信的会话记录仍是全屏交接留下的 `workspaceFullRetained=YES`，`reconcileCameraAccessScope` 在算“打开中”之前就跳过它，名单为空、notify 捷径答否，mediaserverd 停掉会话（-16403）且此后不再重评。换 presenter、系统后台切换、替身遮挡都不是触发点；前四个假设都建立在丢掉 SpringBoard 行的采集上（项目采集一轮只留 9 行 SpringBoard 日志） | 448：全屏保留记录只在没有进行中的打开事务时跳过，缩回小窗期间按“打开中”授权；`MFCameraScopeLifecycleTests.sh` 先红后绿。442/443/446/447 的改动行为无害、保留。真机 2026-10-20 12:25：B 场景预览继续动；持久化日志里 mediaserverd 在同一布局切换点（`_layoutState` Fullscreen → No Apps）判为 `Foregrounded`、`bg:0 shouldRun:1`，没有 -16403，微信无打断行（项目采集这轮没留下相机行，不能作证据） |
| B27【低，新增，444 修、445 补全】 | Apple 的 UI 服务进程（`BluetoothUIService`、`AccessibilityUIServer`、各 `*ViewService`）跑着 Scene 状态发布与键盘客户端 | `MFShouldStartApplicationSceneClient` 只看"有 UIKit 且是 .app"；真机 5 分钟采集里 BluetoothUIService 对每次键盘状态发布都拉 4 次失败（8 轮）、收键盘命令拉 5 次失败 | 444 按路径与名字后缀排除，装机后 `/Applications/InputUI.app`（hidden）仍装了键盘 hook；445 改为 Info.plist 规则（`/System/Library/` 路径、无 `CFBundleIcons`、`SBAppTags` hidden 三者任一），真 App 仍装；`MFAppClientPolicyTests.sh` 先红后绿 |
| B28【中，新增，444 修、445 补全】 | 悬浮键盘：窗口过渡（开第二个窗、全屏往返等）后键盘留在缩放的小窗里，直到用户收起再弹出 | SpringBoard 在过渡开始发 active=0、结束时以新 generation 再发 active=1；承载器在身份变化时丢掉旧 frame，只从带新 generation 的 frame 重新挂载；App 侧只在 UIKit 键盘通知时发 frame，键盘没动就没有通知 | 444：App 侧记住最后一次键盘通知，目标以新 generation 变为 active 时补发一次（非 active、已收起、同 generation 不发）；`run_keyboard_frame_republish.sh` 先红后绿。装机后补发到了（`route=republish-frame`），但承载器在身份变化时清掉候选宿主，补发的 frame 无宿主触发 self-heal 收起；445 让承载器按窗口而非 generation 保留候选宿主、归还后的宿主留作候选，`MFKeyboardMountLifetimeTests` 四个新用例先红后绿 |
| B29【低，新增，444 修】 | 键盘状态拉取 4 × 100 ms 后放弃到下一次事件 | 端口由 SpringBoard 主线程应答，交接期间停顿可超过 1 秒（BluetoothUIService 的失败轮次全部落在交接时刻）；放弃后 App 持有旧 generation，之后发的 frame 被 SpringBoard 拒绝，键盘不外置 | 444：0.5 / 1 / 2 秒慢尾重试，慢尾期间来新信号立即重开快速周期；`MFKeyboardStateDeliveryTests` stall 用例先红后绿 |
| B30【低，新增，449 修】 | 设置 › 会话黑名单：QQ 与抖音的头像四角黑边，微信正常 | QQ 的头像图是圆形带透明角，抖音把圆形头像容器的 layer 渲染进不透明位图，两者再经不透明上下文 + JPEG 后四角固化为黑色；设置页 232 起用圆角方形裁剪，正好露出黑角（Dock 一直是圆形，看不到） | 449：设置页改为圆形裁剪，三个平台与 Dock 一致；232 护栏改为要求圆形。App 侧快照格式不变 |
| B31【中，新增，451 修】 | 横屏小窗每次打开都是 0.945 缩放、垂直居中，不再满高（用户要求满高、顶部 5 pt） | `reloadGlobalLightweightGeometry` 的缩放上限按安全区算（横屏底部 21 pt 内边距 → (372−10)/383 = 0.945），而几何引擎按显示区减 5 pt 的槽位排壳；上限值还被当作用户选择持久化，从此每次恢复都缩小 | 451：上限改用工作区槽位，安全区只兜底；装机后存储值未重置（按值匹配旧上限的条件在恢复时不成立）。452：无 `ScaleRevision` 的存储缩放一次性恢复默认并写修订 |
| B32【中，457 修复，待真机验收】 | 横屏：旋转期间多次黑色画布切换、小熊猫“经常丢失”；抖音横屏冷 / 热启动先全屏（系统工作区激活、主显示翻到竖屏）再缩回小窗 | 已核对的部分：方向判断正确——三个 SpringBoard 方向源一致，3 ↔ 4 是横屏锁定游戏的 180° 翻转；每次翻转 Launcher 按设计收起应用栏并复位小熊猫展开态。抖音走 `CrossAspectBootstrapHandoff` 是因为 `directExistingSceneContractAvailable` 不成立（`workspaceWarmActivationRequired=1`），微信 / QQ 走 Direct 路线无此现象 | A/B 已做：横屏图标关则翻转无黑幕，开则有——黑幕与 Launcher 窗口相关。453 起 Launcher 窗口在旋转过渡期间隐藏并记录旋转事件；真机确认翻转不再黑幕，根因成立。455 曾假设根因是透明窗口的 `opaque` 默认 YES，把旋转隐藏关掉——真机当日即黑幕回归且翻转时小熊猫被旋转动画甩到对侧，假设不成立；457 把旋转期间隐藏开回，`opaque = NO` 作为无害标志保留。MeiFlow 的窗口根控制器支持所有方向，随 SpringBoard 主场景由 UIKit 旋转（映射恒等为证），推测 180° 翻转时 UIKit 的窗口旋转动画带来黑色过渡；待区分实验（图标关、小窗开着翻转）后决定是否锁定窗口不随 UIKit 旋转。抖音：456 的 `existingSceneResumeGate` 取证表明门槛只差 `interfaceOrientationMapResolver` 存在性（无任何消费者），457 改为可选，所有不带 resolver 的 App 由此回到 Direct 路线；待真机验收 |
| B33【中，458 已改，待真机验收】 | 横屏 App 里小熊猫“呈现不稳定”：每次 180° 翻转都短暂不见 | 457 装机后 17:12–17:13 的 `launcher-visibility.plist`：裁决 `showPanda` 全程为真，窗口的 34 次隐藏全部是 `rotation-transition-began` → `rotation-transition-ended`（无锁屏、无遮挡、无几何失败、无方向未解析），即剩下的唯一不稳定来源是 453/457 的“旋转过渡期间隐藏窗口”本身。会话历史里同一批翻转的 `launcher-rotation-transition`（代 12–15）给出关键事实：一次 3 ↔ 4 翻转，UIKit 对 Launcher 窗口发出的尺寸过渡是 `{393, 852}` → `{852, 393}` → `{852, 393}` → `{393, 852}`——窗口被 UIKit 当作两段 90° 旋转经过竖屏尺寸再转回横屏（共享缓存里 UIKit 的 `_UIWindowRotationAnimationController` / `shouldWindowUseOnePartInterfaceRotationAnimation:` / `_forceTwoPartRotationAnimation:` 对应这种两段式动画），黑幕就是这段窗口动画；隐藏窗口避开了动画，代价是小熊猫在动画期间不在屏幕上。呈现链路（代码核对）：(1) 方向路线 `MFLauncherForegroundIsLandscape`：前台 App 判定 + SpringBoard 主显示方向三源 + App 桥样本 → `landscapeMode` / `orientationRouteResolved` / `resolvedDisplayOrientation`，触发点为 front-display-did-change、foreground-bridge-state-changed、global-corner-touch-down、lock-state-changed、unresolved-resample；(2) 几何 `layoutLauncherViews` → `MFLauncherPandaDisplayGeometry`（以 `UIScreen.coordinateSpace` 为显示空间，经 `convertPoint:fromCoordinateSpace:` 往返校验）+ `MFSmallWindowResolveDisplayTransformForView`（由坐标空间基向量解出视图到显示的旋转，施加到小熊猫图片、应用栏、“更多”面板背板）→ `pandaGeometryResolved`，失败时 8 × 0.15 秒重试；(3) 裁决 `reloadPreferences`：`showPanda = SmallWindowEnabled ∧ FloatingOrbEnabled ∧ landscapeMode ∧ routeResolved ∧ geometryResolved ∧ ¬hiddenForActiveWindow ∧ ¬locked` → `pandaOrbButton.hidden`；(4) 窗口 `reconcileVisualWindowVisibilityForReason:`：`MFSmallWindowLauncherVisualWindowShouldBeVisible(state)`（扇形 / 面板 / 小熊猫 / 应用栏可见性、系统遮挡、锁屏、活动小窗隐藏）∧ ¬(旋转隐藏开关 ∧ 过渡进行中) → `window.hidden`；(5) 层级 `reconcileLauncherWindowLevelForReason:`。整条链里 (2) 已经按“窗口坐标系可以不等于显示坐标系”写成（转换 + 变换），只是设备上映射恒为恒等，因为窗口根控制器默认支持全部方向、随 SpringBoard 主场景被 UIKit 旋转 | 建议 458：让 Launcher 窗口不再随 UIKit 旋转——根控制器只声明竖屏（`supportedInterfaceOrientations = Portrait`，`shouldAutorotate = NO`），窗口 frame 固定为 `UIScreen.fixedCoordinateSpace.bounds`、不再在 `refreshOrientationForReason:` 里改写为场景 bounds；横屏下小熊猫 / 应用栏 / 面板沿用现有显示空间转换与基向量变换（映射从恒等变为 ±90°），方向变化时由自己的路线刷新瞬时重摆，不经过任何 UIKit 窗口旋转动画——没有动画就没有黑幕也无需隐藏，翻转时小熊猫只是瞬间换到另一侧。真机验证点：窗口是否真的不再收到 `viewWillTransitionToSize`、`MFLauncherPandaDisplayGeometry` 往返误差、`safeAreaLayoutGuide` 在竖屏窗口里的含义（Y 夹紧改用显示 bounds）、触摸分类 `MFLauncherClassifyPandaTouch` 的跨窗口坐标转换、扇形（竖屏）不受影响。458 按此实现（见 DEVELOPMENT 458）；若 UIKit 仍旋转该窗口，次选是根控制器覆写 `shouldWindowUseOnePartInterfaceRotationAnimation:` 返回 YES 试一段式动画；两者都不成立则保留 457 的隐藏 |
| B34【中，459–461 真机通过；464 收口全屏接管 / 幕布窗口，待验收】 | 小窗开着时翻转屏幕，小窗显示异常；回到桌面后从底角再开同一 App，小窗一闪即关 | 会话历史（2026-10-20）：17:38:09 横屏游戏里经小熊猫开微信（冷路线，壳 {107,5,200.67×383}），17:38:14–17:38:33 六次 3 ↔ 4 翻转，小窗全程开着；壳 presenter 的 overlay 窗口仍由 UIKit 旋转（根控制器支持全部方向），翻转走与 458 前启动器相同的两段式窗口动画——黑幕来源相同——且 `updateForSceneSize:` 在每段完成时把 overlay 窗口 frame 改写成当时的过渡尺寸再整体重排，一次翻转重排两次。17:46:34 上滑回桌面：`landscape-workspace-exited`（root-layout-pass，frontmost=Home）→ 按 453 设计关窗，正常。17:47:11 桌面竖屏底角开微信（Direct 路线，门槛通过）：presenter 用 `MFMainSpringBoardWindowScene().coordinateSpace.bounds` 建窗，得到 852×393（`overlayBounds` / `rootBounds` 852×393），而显示空间 `displayBounds` 为 393×852、方向 1；竖屏轻量布局直接以窗口 bounds 为场景（`sceneBounds = overlayWindow.bounds`），壳 frame {170,5,200.67×383} 落在与显示相差 90° 的空间（`presentationPhysicalContent` {5,170,383×176}），输入合同不成立（failureMask 32，底部双击命中框 inf）→ `floating-stable-contract-rejected` 失败关闭。对照启动器 17:38 在横屏时从同一函数读到 393×852：SpringBoard 主场景的 coordinateSpace 两次都与当前显示相反（像是滞后一拍），不能作为窗口尺寸与竖屏布局的依据；`UIScreen.coordinateSpace` 与 `MFResolveMainDisplayInterfaceOrientation` 则两次都正确 | 可优化之处，按代价排序：(a) 459 定点：建窗与竖屏轻量布局改以屏幕坐标空间为准（横屏工作区路径本就经显示空间换算），窗口与显示不一致时推迟 reveal 而不是失败关闭；`updateForSceneSize:` 忽略与显示纵横比不符的过渡尺寸（两段式动画的中间段），不再改写窗口 frame；presenter 把 reflow 提交记进会话事件（现在只有 `MFVerboseLog`，翻转期间的布局无从核对）——459 已做（见 DEVELOPMENT 459）；459 记录证明过渡尺寸忽略与桌面再开均成立，另暴露“桥事件提前重排后旋转完成不再重排”一例，460 以映射变化补上。(b) 黑幕根治：461 把 overlay 窗口锁竖屏（见 DEVELOPMENT 461）；清点发现各路径本就经显示空间换算，只需去掉 459 的过渡尺寸规则与 frame 改写；键盘载体 463 已锁竖屏；全屏接管 / 幕布窗口 464 同法收口（见 DEVELOPMENT 464） |
| B35【中，463 根治（载体锁竖屏 + 显示变化重排，收起退为兜底），待验收】 | 小窗开着外置键盘时翻转屏幕，键盘位置变化 | 键盘载体窗口 `MFKeyboardCarrierWindow` 仍随 UIKit 旋转，`reconcileForReason:` 以主场景 `coordinateSpace.bounds`（滞后于显示）改写载体 frame，参考 bounds 取 overlay 窗口（461 起锁竖屏为 393×852）| 462 先按用户设计改为方向变化即收起；463 根治：载体窗口锁竖屏、以固定坐标空间建窗、显示变化交给载体重排，重排不成才收起（见 DEVELOPMENT 463） |
| B5【中】 | 诊断服务 root `RunAtLoad` + `KeepAlive` 常驻；采集无时长 / 字节上限 | 未采集也常驻一个 root 进程；忘关时持续写盘；对一个消费者插件来说是最重的系统足迹 | launchd `MachServices` 按端口按需启动（服务只开一个 CFMessagePort，天然适合）；超过 2 小时或 1 GB 在设置页提醒并可一键停止 |
| B17【低】 | 弹幕拉取方自报 bundle | 任意注入进程可拉到当前全屏 App 的弹幕行 | 维持现状；收紧可比对调用方 PID 与前台 Scene PID |

已确认不是偏差（产品决定）：弹幕只在横屏全屏 App；Dock 只在轻量小窗、1 固定 + 原生顺序；每平台单账号；抖音极速版只做弹幕来源；只支持 iOS 17.1.1；关闭“通知弹幕”后再开启需重开 App；“重置所有设置”立即结束三个会话 App；通知下拉对所有 App 开小窗、只有三平台进会话（B18）；Dock 长按 3 秒固定（B20）。

## 9. 缺陷与死代码

| # | 位置 | 内容 | 处理 |
| --- | --- | --- | --- |
| F5 | `MFSmallWindowService replacePresenterDirect:inContext:` 第二段 | 与 `WorkerExecution` 逐行相同，只在 worker 组件缺失或 Context 不属于该 worker 时走到 | 删除，改为断言 |
| F6【新增】 | `tests/MFPlatformABIRegistryBindingTests.sh` | `run.sh` 没有调用它（`run.sh` 逐个显式调用，没有 glob）；它编译 `MFPlatformObservedABIContracts` / `MFQQDisplayCapabilityRegistry` / `MFABICapabilityResolver` 并链接 `MFPlatformABIRegistryBindingTests.m` | 2026-10-19 已补进 `run.sh`（单独运行 1.6 秒通过；它链接的是真实编译单元，不与 `run_qq_display_capability` 系列重复） |

## 10. 优化方案（按风险从低到高）

继续遵守发布纪律：一个包只改一条可验证边界；结构迁移不与全屏视觉 / 时序改动同包；每包完整离线测试。

### 阶段 0：文档与统计（本次）

M12–M20 改正；`tools/audit_tests.py` 使 BASELINE 的测试统计可复算；F6 补进 `run.sh`。

### 阶段 1：零行为变化的机械去重（1–2 天，1–2 个包）

1. **`Runtime/MFPrivateABI.h`**（D17、R22、R3）：一个类型化的 `MFPrivateABICall(object, selector, expectedTypes)` 与 `MFPrivateABIHook(class, selector, expectedTypes, replacement, &original)`，先替换 20 份辅助函数与 10 份 extern 声明，不动调用逻辑。每个文件各出一个 diff，可逐文件验证。
2. R23 / R24 / R25 / R26：平台名映射、前台 Scene 枚举、锁屏观察、bundle 字面量各收一处。
3. F5 删除；R17 去掉 App 端二次截断。

### 阶段 2：设备上观察到的问题（各 1 个包）

1. **B25 SpringBoard 内存增长**：441 修了家族 selector 的 ARC 所有权（根因），装机验收通过（DEVELOPMENT 441 行）；日常使用的 footprint 走势继续用 `/var/root/mf-sb-sample.sh` 观察。
2. **B24 微信首次清单枚举避开启动窗口**：438 已改（§8），待真机验收冷启动 Dock 与下拉进会话。
3. **B5 诊断服务按需启动**：LaunchDaemon 改 `MachServices` + 去掉 `KeepAlive`；设置页加时长 / 大小提醒。
4. B19 / B21 按产品意见处理。

### 阶段 3：拆万能对象（分多包，先建行为测试）

1. **D14 第一刀**：`Service+Router.inc` → `MFSmallWindowAdmissionController`（准入、待处理队列、Launcher 意图、通知激活重试），Router 的 `pending*` / `transition*` / `activeNotification*` 属性随之搬走；三条回归路径（Mini ↔ 轻量、全屏 ↔ 浮窗、普通关闭）验收。之后按 OpenPipeline、SurfaceReadiness、各 Handoff、Close 逐片进行，每片一个包。
2. **D3 通知模块独立**：`MFNotificationSmallWindowController`、`MFNotificationConversationLookup`、`MFNotificationBannerDismissal`、对象图遍历移出 `SmallWindow/Interaction`，SmallWindow 只经 `openNotification… / openBarrage…IfAdmissible:` 协议提供开窗。
3. **D15 QuickReply 按进程分目录**，`audit_coupling.py` 加“跨进程目录只能引用 Shared”的检查。
4. **D2 拆 Environment**：系统适配 / 偏好（并入 D18 的 `MFPreferences`）/ 遮挡状态三份，先移动不改逻辑。
5. D16 搬 `MFAppSceneStatePublisher` 到 Runtime（或新建 `AppClient/`），`MFExternalApplicationDiagnostics` 改名 `MFApplicationOpenHooks` 并搬到 SmallWindow/Scene；D6 拆 QQ / 抖音适配器；D9、D4 依旧按上一轮计划。

### 阶段 4：测试改造（与阶段 3 同步）

96 个切片测试按模块改为链接真实编译单元的行为测试（优先 Transport、Dock 协调器、通知查找、SessionRegistry、OpenRoutePolicy、弹幕合成 / 合并）；94 个文本检查只保留“禁止回退”护栏；测试名与 reason 去掉候选号（D11）。`tools/audit_tests.py` 的 `slices` 数应逐包下降。

### 不建议做的事

- 不把三平台原生 ABI 合并成通用会话状态机；共享的只应是值层面的传输、假名、投影、身份信封、live 发布。
- 不把 Mini ↔ 轻量、全屏 ↔ 浮窗、普通关闭合并成一个事务。
- 不在拆 Service 的包里改全屏视觉时序。
- 不靠改 `.inc` 文件名、改成 category 或搬目录宣称解耦完成；先有行为测试，再让每片拥有自己的状态。
- 不为“统一入口”把三平台的 selector 表合并成一张：`MFPrivateABI` 按 image / 平台分表。

## 11. 复核命令

```sh
python3 tools/audit_current_architecture.py
python3 tools/audit_coupling.py --pairs 40          # 依赖边与重复窗口；--edges 列出每条边的文件
python3 tools/audit_tests.py                        # 测试分层与未被 run.sh 调用的脚本
idevicecrashreport -e <空目录>                       # 设备报告（崩溃、JetsamEvent、memory-snapshot）；§3.2 的数字来自其中 Processes[].Footprint × 16 KB
cat SmallWindow/Service/*.inc SmallWindow/Service/MFSmallWindowService.m | grep -c routerMode
grep -c '^@property' SmallWindow/Service/MFSmallWindowRouter.h SmallWindow/Core/MFSmallWindowSessionContext.h
sed -n '142,462p' QuickReply/MFPlatformQuickReplyRuntime.m | grep -c '^@property'
grep -rln 'MFSmallWindowEnvironment.h' SmallWindow/Core SmallWindow/Scene SmallWindow/Presentation SmallWindow/Interaction | wc -l
grep -rl 'method_getNumberOfArguments(method) != 2' Runtime SmallWindow QuickReply Barrage prefs | wc -l   # R22
grep -rhoE '^static [A-Za-z_<> *]+ ?\*? ?MF[A-Za-z0-9]*(Getter|Object|Read|Value|Selector|Invoke|Call)[A-Za-z0-9]*\(' Runtime SmallWindow QuickReply Barrage | wc -l
grep -r 'MSHookMessageEx(' Runtime SmallWindow QuickReply Barrage | wc -l; grep -rn 'MSHookMessageEx(Class' Runtime SmallWindow QuickReply Barrage | wc -l
grep -rE 'sel_registerName|NSSelectorFromString' --include='*.m' --include='*.inc' Runtime SmallWindow QuickReply Barrage | wc -l
grep -rhoE '@"_[A-Za-z0-9_:]+"' --include='*.m' --include='*.inc' Runtime SmallWindow QuickReply Barrage | sort -u | wc -l
grep -rn '"com\.tencent\.xin"\|"com\.tencent\.mqq"\|"com\.ss\.iphone\.ugc\.Aweme"' Runtime SmallWindow QuickReply Barrage prefs Tweak.xm | grep -v MFConstants.h | wc -l   # R26
grep -rhoE '"[a-z0-9-]+-v[0-9]{3}"' Runtime SmallWindow QuickReply Barrage Tweak.xm | sort -u | wc -l
git ls-files Runtime SmallWindow QuickReply Barrage | grep -E '(Probe|Diagnostic|Diagnostics)[^/]*\.(m|inc|c)$' | xargs wc -l | tail -1
sh tests/run.sh
```
