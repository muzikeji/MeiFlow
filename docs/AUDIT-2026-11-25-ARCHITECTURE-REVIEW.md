# 2026-11-25 架构审查：实际架构、文档核对、重复逻辑、业务偏差与解耦

日期：2026-11-25。基线：`main` = `9c83d06`（`control` = `1.0.4-014`，工作树干净；当前源码按 `scripts/generate_build_identity.py` 的算法复算为 540 个文件、SHA `70e4aa3a…`，与 [BASELINE](BASELINE.md) 记录的 1.0.4-014 一致）。本文取代 2026-10-21 审查，沿用其编号（D = 结构、R = 重复、B = 业务、F = 缺陷 / 死代码 / 工具、M = 文档不符），新增接着往下编：D23–D26、R30–R32、B39–B42、F12–F18、M33–M47。旧审查与它的后记（六批改动的逐项记录）已按用户要求移出工作树，现行文档里对 D1–D22 等旧编号的引用改为纯文字，原文用 `git show 9c83d06:docs/AUDIT-2026-10-21-ARCHITECTURE-REVIEW.md` 读取。

验证状态：本文数字由 §11 的命令在 `9c83d06` 上复算。本轮没有做设备内操作，也没有改任何产品源码与测试；F12 用真实编译单元在 macOS 上离线复现（“源码复现”，不是真机结论），其余结论来自源码阅读与可复算统计。读文档的 5 个测试脚本在文档改动后通过（§11）。

## 1. 结论

1. **架构主体与文档描述一致，文档的问题是“没跟上”和“写得过满”。** `%ctor` 分派、8 个全局 IPC 消息、三个会话端口的 8 个消息号、5 个 libSandy profile、四个设置 plist 的全部键与默认值、Router 的 11 个属性、Context 的 99 个属性、28 处 `isRootService`、37 处 hook 安装 / 45 行合同表，逐条核对都与代码相符。不符的 15 处（§4，M33–M47）分三类：1.0.4-010 至 014 五个包之后没改的头部与数字（ARCHITECTURE 仍写“编译单元 178 / 5”，实际 196 / 6，且这个数在它自称的基线 `9141977` 上就已经不对）；重构后没同步的图（§6.1 还画着已删除的 `routerMode = YES`，§7 还写通知控制器“位于 SmallWindow/Interaction”）；以及三处“唯一”说法与代码不符（偏好读写与观察、跨进程标识、每块锁自己的族）。本次全部改正。
2. **一处高优先级并发回归（F12）。** 2026-10-26 的“D4 第三步”（`afd1e52`，随 1.0.4-006 发布）把 `MFInterprocessBridgeCore.m` 里写成 `@synchronized (MFInterprocessBridgeCore.class)` 的 19 块改成按族加锁，但类方法里写成 `@synchronized (self)` 的 21 块没有动。改之前两种写法是同一把锁（类方法里 `self` 就是类对象），改之后同一份状态被两把不同的锁保护。App 侧有两对真实的跨线程访问因此失去互斥：前台状态信箱（主线程发布 ↔ `clientStateQueue` 投递）与键盘状态（主线程读取 ↔ 键盘拉取队列写入）。用真实单元离线复现了前一对（键盘那一对是按同样的读法从源码得出，没有单独复现）：ThreadSanitizer 在 `9c83d06` 上报 21 处数据竞争，在 `afd1e52^` 上为 0；不带 sanitizer 连续发布 20,000 次，`9c83d06` 12 轮里 8 轮段错误，`afd1e52^` 12 轮全过。前台状态发布跑在每一个被注入的 UIKit App 里。修法是机械的（§10 阶段 1 第 1 项），建议单独出一个包。
3. **业务上最大的偏差是“会话清单常驻发布”（B39）。** Dock 只在微信 / QQ / 抖音的**轻量小窗**旁出现，但三个 App 里的清单 hook、枚举与整份发布不看任何开关、也不看有没有人消费：关掉“启用小窗”照常运行；微信全屏使用时每来一条消息（180 ms 合并后）都在微信主线程枚举全部会话，并把整份清单连头像发给 SpringBoard；SpringBoard 主线程解包后，微信的 Dock 协调器（开机即启动，QQ / 抖音是第一次挂到小窗时才启动）不管有没有宿主都把每个头像解码成图片。大多数时间这些工作没有任何可见结果。方案见 §10 阶段 2：按需发布。
4. **解耦的方向是对的，剩下的是三块“没拆完的单体”。** 上一轮的 D1–D22 除 D5 余项外都已落地并与代码相符。新看到的结构问题：`MFVerboseLogging.h` 把缓存值与 Darwin 观察者做成每个编译单元一份（主 dylib 43 个单元用到它，D23）；会话传输的服务端是一个 486 行的方法处理全部 8 个消息（D24，全局端口在 D4 已拆成 handler 表，这里没有）；准入队列用 14 个字符串键的字典袋传请求，已有的类型 `MFSmallWindowRequest` 没用上（D25）；15 个跨进程通知名定义在 `MFConstants.h` 之外，其中 3 个在收发两端各写一遍（D26）。
5. **重复与死代码**：工具前 12 对重复里 4 对只是开头的 import 段（三对控制器单元、一对头文件与它的 `.m`），不是逻辑重复。新发现的逻辑重复三项（R30–R32）；死代码：服务对外的 9 个实例方法里 3 个在产品里无人调用（F16），一个从 2026-09-16 起没有产品调用方的编译单元仍在 `Makefile` 里（F17）。
6. **工具缺口（F13 / F14）**：包身份脚本、`bump.py` 与 `build.sh` 都不排除 `.claude/`。本机这个检出里有两个嵌套工作树（217 MB），在这里直接跑会把 1,574 个文件算进 source SHA（应为 540），并把两份旧代码 rsync 进构建目录。两个审计脚本的产品目录表里没有 `Notification/`。

## 2. 方法

| 手段 | 内容 |
| --- | --- |
| 编译集合与依赖 | `tools/audit_current_architecture.py`、`tools/audit_coupling.py --pairs 60 --edges`、`tools/audit_tests.py`；另按 `Makefile` 分组与实际目录各算一遍单元数与行数（§11） |
| 逐条核对 | `Tweak.xm`、三个 `Makefile`、`build.sh`、两个注入 plist、`layout/` 全部文件、四个设置 plist；Runtime：桥核心的状态对象 / handler 表 / 全部加锁块、偏好、App 开关快照、详细日志门、常量头；Barrage 全部实现；Notification 的控制器与查找；QuickReply：Transport 头与服务端入口、平台识别、微信入口 / 清单触发 / live 发布、QQ / 抖音运行时启动、Dock 协调器全文、假名偏好；SmallWindow/Service 的全部头文件、Router、WorkerExecution、准入控制器接口与 `Router.inc` 的入口段；设置根控制器 |
| 定向扫描 | 全部 `com.xcode.meiflow*` 字面量及其所在文件；直接调用 CFPreferences 的文件；`preferences.changed` 的观察点；只在自己单元与测试里出现的导出符号；头文件里声明而产品里没有发送点的方法；`@synchronized` 的锁对象 |
| 复现 | F12：`#import` 真实的 `Runtime/MFInterprocessBridgeCore.m`，只换两个端口原语与 Darwin post（与 `tests/MFBridgeCoreContractTests.m` 同一做法），在 `9c83d06` 与 `afd1e52^` 上各编一份，带 / 不带 `-fsanitize=thread` 各跑（§11） |
| 未做 | 逐行审阅 `MFIOS17SceneSessionProvider`（6,932 行）、`MFSmallWindowShellPresenter`（6,669）、`MFSceneOwnerHandoffController`（5,796）、`MFSmallWindowLauncherController`（2,770）与 QQ / 抖音适配器切片的实现体；完整 `tests/run.sh`（本轮不改代码，只跑了读文档的 5 个脚本）；设备内操作 |

## 3. 规模（1.0.4-014，可复算）

| 指标 | 数值 |
| --- | ---: |
| `MeiFlow.dylib` / `MeiFlowCamera.dylib` / `MeiFlowPrefs` / `meiflow-diagnostics` 编译单元 | 196 / 6 / 18 / 5 |
| 四目标去重编译单元 | 214 |
| 引号 include 闭包 | 500 文件 / 115,141 行 |
| 主 dylib 编译单元行数（不含 `.inc`） | 79,420 |
| `.inc` 切片 | 36 个 / 19,116 行：SmallWindow/Service 24 / 13,304；QuickReply/App 11 / 5,770；Runtime 1 / 42 |
| 主 dylib 常开 `NSLog` / 受开关控制的 `MFVerboseLog` | 437 / 314 |
| 跨模块引号 import 边 | 586 |
| `tests/` 文件 / `*.sh` / 编译 / 切片 / 文本 / `.m.in` / 未被 `run.sh` 调用 | 513 / 312 / 196 / 100 / 116 / 59 / 0 |

主 dylib 按实际目录：`Tweak.xm` 1 / 374；Runtime 23 / 5,118（含 `Runtime/Diagnostics` 的 1 个）；Barrage 10 / 1,767；Notification 4 / 1,325；QuickReply 59 / 20,122（Shared 14 / 6,075、SpringBoard 7 / 1,937、WeChat 15 / 5,440、App 21 / 5,398、Extension 2 / 1,272）；SmallWindow：Core 16 / 3,820、Geometry 18 / 2,512、Scene 24 / 21,025、Presentation 10 / 10,918、Interaction 14 / 7,836、System 3 / 1,658、Service 14 / 2,945。

Service 的组成：基类本体 443 行 + 8 个切片 3,187；子类 `MFSmallWindowBundleSession` 100 + 13 个切片 6,819；准入控制器 167 + `Router.inc` 1,986；锁屏恢复控制器 111 + 切片 912；Switcher 遮挡控制器 282；报告控制器 99 + 切片 400。QuickReply/App 的切片：QQ 4 个 1,615、抖音 3 个 2,463、共享管线 4 个 1,692。

1.0.4-009 之后的变化都来自 010–014 五个包（弹幕补发与点按、Router 两处、键盘圆角与下沿定位、小窗位置、微信 Dock 成员与密钥副本、抖音头像、QQ“我的电脑”）：主 dylib +434 行、闭包 +576 行、编译单元数不变；测试 +7 个文件、+5 个脚本，切片测试 95 → 100（新增的 7 个脚本全是“先切生产文本再编译”的写法，另有 2 个切片脚本改成了真机测试）。

进程拓扑与上轮相同：8 种进程角色，四条跨进程通道（全局端口 8 个消息、三个会话端口各 8 个消息号、诊断端口 7 个操作、notify 状态 + Darwin 通知），没有原生对象跨进程。

## 4. 文档与代码不符（本次已改正）

| # | 旧文档说法 | 代码事实 |
| --- | --- | --- |
| M33 | ARCHITECTURE §1：主 dylib 178 个编译单元、相机 dylib 5 个 | 196 / 6（`Makefile`；BASELINE 一直是对的，两份文档互相矛盾） |
| M34 | ARCHITECTURE、BUSINESS-CONTRACTS、docs/README 与 Runtime / SmallWindow / QuickReply / Notification / prefs / Diagnostics 六个 README 的头部：2026-10-27、基线 `1.0.4-009` | 代码是 `1.0.4-014`（`9c83d06`）；BUSINESS-CONTRACTS 的正文已写到 014（QQ“我的电脑”），只有头部没改——与 M21 是同一种漂移 |
| M35 | ARCHITECTURE §3：“每个 `MF_*_FILES` 分组只含同名目录的文件”；SmallWindow README：“分组与目录一一对应” | 4 个分组跨目录：`MF_BARRAGE_FILES` 含 `Runtime/MFAppSceneStatePublisher.m`；`MF_SMALL_WINDOW_INTERACTION_FILES` 含 `Runtime/MFSmallWindowFunctionCatalog.m`；`MF_SMALL_WINDOW_SERVICE_FILES` 含 `SmallWindow/System` 的 3 个与 `Runtime/MFSystemLockState.m`；`Runtime/MFFactoryReset.m` 直接写在 `MeiFlow_FILES` 里。D2 / D13 / D16 / R28 搬了文件，没搬 Makefile 的行 |
| M36 | ARCHITECTURE §3 的行数：`Tweak.xm` 373、Runtime 5,128、Barrage 1,654、QuickReply 19,943（`.inc` 5,666）、Scene 21,119、Presentation 10,849、Service 2,939（`.inc` 13,311） | 374、5,118、1,767、20,122（5,770）、21,025、10,918、2,945（13,304）（§3） |
| M37 | ARCHITECTURE §6.1 对象图：`MFSmallWindowService (sharedService, routerMode = YES)`、Service 下挂 `interactiveShrink`、Service 直接持有 Launcher 与 ReportStore；“保留后台任务经六个命令” | `routerMode` 2026-10-26 已删（产品源码里没有这个词）；进行中的 Full → Mini 交互在 Router 持有的 `MFFullscreenShrinkTransition`；Launcher 与 ReportStore 是 Router 的属性；命令 1.0.4-012 起是 7 个（多了 `removeRetainedBackgroundTask:forBundleIdentifier:`） |
| M38 | ARCHITECTURE §7 图：`MFNotificationSmallWindowController + Lookup（位于 SmallWindow/Interaction）` | 2026-10-26 起在顶层 `Notification/`（同一份文档的 §3 写对了） |
| M39 | ARCHITECTURE §4.2 标题：`QuickReply/MFPlatformQuickReplyTransport.m` | `QuickReply/Shared/MFPlatformQuickReplyTransport.m` |
| M40 | ARCHITECTURE §3、Runtime README：`MFPreferences` 是“偏好的唯一读写与唯一 `preferences.changed` 观察” | 守卫 `MFPreferencesSourceTests` 自己列了例外：`MFVerboseLogging.h`（直接读 CFPreferences，并在每个编译单元各注册一个观察者，D23）、`MFFactoryReset`、`MFLandscapeHorizontalReset.h`、`MFQuickReplyPseudonymPreferences`、`MFQuickReplyRetiredData`。其中假名偏好读写的就是 `com.xcode.meiflow` 这同一个域，守卫注释里说的“App 进程的域”不准确 |
| M41 | BASELINE“构建统计 / 测试现状”标注 1.0.4-009：闭包 114,565 行、主 dylib 78,986 行、`tests/` 506 / 307 / 191 / 切片 95 / 模板 58；Service `.inc`“24 个 / 13,535 行” | 115,141、79,420、513 / 312 / 196 / 100 / 59；13,535 与它自己下一行的分项之和（13,311）也对不上，现为 13,304 |
| M42 | Runtime README：`MFConstants.h` 是“跨进程标识的唯一定义” | 15 个跨进程通知名定义在别处，其中 3 个在收发两端各写一遍；偏好域字面量与 5 个文件名另有第二份（D26） |
| M43 | QuickReply README：通知扩展组件写作 `MF{QQ,WeChat}NotificationServiceIdentityProbe`；“名字带 Probe 的类多数是生产组件”；微信密钥“1.0.4-002 起从自身 defaults 一次性迁入”；适配器“24 个属性” | 类名 2026-10-22 已去掉 Probe；1.0.4-012 起微信密钥在自身 defaults **保留**副本（撤回 B22 的迁出）；两个适配器的类扩展各 25 个属性 |
| M44 | ARCHITECTURE §1 / §9、prefs README：设置页脚注把 plist 里的 `0.8.8` 替换为包版本 | `Root.plist` 的脚注是“开发者：张小生\n版本：1.0.3”；`MFRootListController specifiers` 按前缀“开发者：”整段替换，不依赖占位的数字 |
| M45 | ARCHITECTURE §9：小窗组“5 个开关” | 6 个（1.0.4-001 加了 `OutsideDoubleTapCloseEnabled`；prefs README 写对了） |
| M46 | ARCHITECTURE §4.1、Runtime README：“每个 `@synchronized` 块锁自己族的状态对象（19 块）” | 文件里有 40 块：19 块锁族对象，21 块仍是类方法里的 `@synchronized (self)`（F12） |
| M47 | ARCHITECTURE §5、Diagnostics README：控制文件 `com.xcode.meiflow.diagnostics-control.json` | 代码里没有任何地方读写这个文件（2026-10-22 的 F10 删了 `MFDiagnosticControlPath`）；采集状态在会话目录的 `metadata.json` |

BUSINESS-CONTRACTS 的行为描述与代码一致，只改头部并在 §3 / §5 / §7 的“偏差”处登记 B39–B42。CONSTRAINTS、PITFALLS、HISTORY 无需改动。

## 5. 上一轮（2026-10-21）问题的当前状态

| 编号 | 内容 | 状态（1.0.4-014） |
| --- | --- | --- |
| D1 / D14 / D19 / D20 | 一类两角、`.inc` 拼装、Router 迁移、组合根 | 已做并与代码相符：角色由类决定，四个控制器 + 过渡对象由 Router 持有，Router 11 个属性全是对象引用，`start` 的接线在 `MFSmallWindowComposition`。残留见 D25 |
| D2 / D3 / D13 / D15 / D16 / D18 | Environment 拆分、通知独立、功能目录与 Scene 上报搬到 Runtime、QuickReply 按进程分目录、偏好统一 | 已做；`quickReplyProcessViolations` 为空；SmallWindow 子目录 → `Service/` 0 条边。Makefile 分组没跟着搬（M35）；D18 的“唯一”有例外（M40、D23） |
| D4 / D22 | 全局 IPC 单体 | handler 表与 5 个状态对象已做；第三步“分锁”只做了一半，引入 F12 |
| D5 / D12 | 名字与职责 | 11 个已改名；名字仍带 Probe / Diagnostic 的 30 个文件 4,246 行。微信入口里还留着 `sharedProbe`、日志标签 `quick-reply-probe` 与一段取证代码（F18） |
| D6 | QQ / 抖音共用运行时 | 适配器已拆；运行时类扩展 65 个属性、适配器各 25 个 |
| D9 / D11 / D17 / D21 | 过渡对象、候选号、私有 ABI 入口、存活计数 | 已做；合同表 45 行、37 处安装 / 14 个单元、34 个文件 import `MFPrivateABI.h` |
| R10 / R11 / R14–R17 / R23 / R24 / R26 / R28 / R29 | 上轮各项重复 | 已收。工具里手势识别器三对仍是 25 / 17 / 14 个共享窗口：断言租约抽走后剩下的是看门狗调度的包装方法与手势代理样板；冷热 Bootstrap 41 → 12 |
| R19 / R21 / R27 | QQ ↔ 抖音库存样板、两个能力注册表、几何四对 | 未动（12、11、10），上轮结论“可不处理”不变 |
| B5 / B19 / B21 / B36 / B37 | 诊断按需启动、弹幕两个键、Mini 被顶掉的震动、激活期限、相机名单落盘 | 已做（B5 仍未上机） |
| B22 | 微信假名密钥进备份 | 1.0.4-002 迁出，1.0.4-012 因微信清理容器目录而撤回：密钥在 defaults 留副本（用户决定 2026-11-19） |
| B17 / B18 / B20 | 弹幕拉取方自报 bundle、下拉对所有 App 生效、长按 3 秒固定 | 维持（产品决定） |
| F5–F11 | 上轮缺陷与死代码 | 已处理 |
| 阶段 4 | 测试改造 | 切片 100、文本 116：010–014 新增的测试又用了切片写法，没有继续下降 |

## 6. 解耦核对

### 6.1 依赖方向（`tools/audit_coupling.py`）

与 ARCHITECTURE §10 的表一致（586 条）；表里 `Tweak.xm` → Runtime 原写 14，实为 15，已改。方向上没有新的反向边：Runtime 不依赖任何功能目录；Notification 只依赖 Runtime 与 QuickReply；QuickReply → SmallWindow 只剩 Dock 视图引用附件布局头 1 条；SmallWindow 子目录不依赖 `Service/`。

仍然成立的两点：SmallWindow 内部 Core ↔ Scene ↔ Presentation 互相引用，目录是按主题分的，不是分层；`SW/Service` 一个目录占全部跨模块边的 53%（309 / 586），其中 157 条来自四个控制器单元各自携带的约 40 行 import（控制器经共用的私有头看到整个 Service 的类扩展）。

### 6.2 主要问题

**D23 `MFVerboseLogging.h` 把状态做成每个编译单元一份【中，新增】** 这个头文件里的缓存值、`dispatch_once` 和 Darwin 回调都是 `static`。主 dylib 有 43 个编译单元调用 `MFVerboseLog` / `MFVerboseLoggingEnabled()`，每个单元第一次执行到时各自读一次偏好、各自向 Darwin 通知中心注册一个观察者；此后设置页每改一个开关，每个已注册的回调各做一次 `CFPreferencesAppSynchronize` + 读取（SpringBoard 里会用到它的单元约 25 个：Runtime 5、SmallWindow 14、QuickReply 的 Shared / SpringBoard 4、Notification 1、`Tweak.xm` 1；其余在各 App 进程里）。这与 D21 的 `MFLiveObjects.h` 是同一个问题（那次的解法是函数体收进 `.m`），也是 D18“一个观察者”唯一成规模的例外。头文件注明 header-only 是为了测试夹具能直接编译；可以保留这一点：`MFVerboseLogging.m` 提供一份状态与一个观察者，头文件在 `MF_VERBOSE_LOGGING_HEADER_ONLY` 下保留现在的内联实现供夹具用。SpringBoard 侧的读取顺便改经 `MFPreferences`。

**D24 会话传输的服务端是一个方法【中，新增】** `+[MFPlatformQuickReplyTransport handleSpringBoardMessageID:data:expectedPlatform:]` 一个方法 486 行，用 `if (messageID == …)` 依次处理 hello、拉取、ACK、未读增量、live 发布、黑名单预览、选中增量、查找 ACK。全局端口在 D4 第一步已经拆成“每条消息一个 handler + 注册表”，这里是同一形状却没有做。另外客户端（App）与服务端（SpringBoard）的全部代码在同一个 2,509 行的文件里，所以它只能放在 `Shared/`；D15 的“按进程分目录”在这个文件上停住了。建议：先按 D4 第一步的做法拆 handler（零行为变化，现有的 Transport 行为测试直接覆盖），再把客户端半边移到一个独立单元。

**D25 准入队列传的是字典袋【低，新增】** `MFSmallWindowAdmissionController` 的 `pendingOpenRequests`、`pendingCloseRequests`、`pendingLauncherIntent`、`pendingRoleRequest` 都是 `NSDictionary<NSString *, id>`，`Router.inc` 里按 14 个不同的字符串键取值；Core 里已有带类型的 `MFSmallWindowRequest`（标识、bundle、会话、来源、时间），没有用于排队。键名拼错只能在运行时暴露。建议给排队请求一个值类型（可以直接扩展 `MFSmallWindowRequest`），一次只换一个队列。同处的命名问题：`MFSmallWindowService+Router.inc` 现在是准入控制器的正文，另外两个控制器的切片都已按控制器改名，它没有。

**D26 跨进程标识散在各处【低，新增】** `MFConstants.h` 自称是跨进程标识的唯一来源，实际收了端口、profile、偏好域与 7 个通知名。不在其中的 15 个通知名：桥核心自己的 5 个 Darwin 名字（`barrage-event`、`barrage-revoke.`、`keyboard-state`、`keyboard-dismiss`、`foreground-state-request`，收发都在同一个文件里，问题不大）；Transport 的 `platformquickreply.command` / `server-ready`；`app-client-flags`；`app-shortcut.`；`pseudonym-preferences.changed`；恢复出厂的 3 个；诊断的 2 个。真正有风险的是收发两端各写一遍的 3 个：`factory-reset.request`（`MFFactoryReset.m` 导出了常量，`prefs/MFRootListController.m` 不链接它，自己再写一遍字面量）、`diagnostics.changed`（`Diagnostics/main.m` 4 处、`prefs/MFDiagnosticSettingsUI.m` 2 处）、`diagnostics.identity-request`（`Diagnostics/main.m` 与 `MFDiagnosticIdentityReporter.m`）。同样各有第二份的还有：悬浮球图片的两个文件名（`MFLauncherOrbImageStore.m` 与 `MFFactoryReset.m`）、偏好域字面量 `com.xcode.meiflow`（`MFVerboseLogging.h` 与 prefs 的两个控制器不用 `MF_PREFERENCES_DOMAIN`）、诊断归档按文件名收集的三个报告文件（写入方与 `MFDiagnosticSessionStore.m`）。一边改名另一边不会编译失败。建议把这几组收进 `MFConstants.h`（它是纯宏头文件，prefs 与诊断服务都能 include），README 的“唯一定义”才成为事实。

D1–D22 的评估见 §5。

### 6.3 可以保留的良好设计

本轮新确认：`MFBarrageCoalescer` 与 `MFBarrageComposer` 是纯 Foundation 值逻辑，1.0.4-010 / 011 的五个弹幕修复都只动了管线与合并器，没有碰 App 端；`MFNotificationWindowOpening` 让通知模块完全不 import SmallWindow；`MFQuickSessionDockHosting` 让 Dock 协调器不认识壳的具体类；点按回查表、合并器闲置状态都有到期定时释放并在空闲时不留定时器；`MFAppClientFlags` 用 notify 状态的高 32 位签名区分“未发布”和“全关”；QQ“我的电脑”按“类 + 选择子 + 类型编码”准入，没有为它放宽任何既有路线。

## 7. 重复逻辑

`tools/audit_coupling.py` 的输出里，四个控制器单元与 `MFSmallWindowBundleSession.m`、`MFSmallWindowService.m` 两两之间的各对（14 / 13 / 11 / 9 / 8 / 8 / 8 / 7 / 7 / 7 个窗口）是它们开头的 import 段，不是逻辑（逐窗口核对：只有准入 ↔ 锁屏恢复之间有 3 个窗口不是 import）；`MFPlatformQuickReplyRuntime+Private.h` ↔ `.m` 的 17 个窗口是同一组 import；两个适配器单元之间的 12 个窗口有 7 个也是。工具对“4 个以上文件共有的窗口”不计数，所以这些数字还偏小。人工核对后的新项：

| # | 位置 | 内容 | 处理建议 |
| --- | --- | --- | --- |
| R30 | `MFNotificationConversationReferenceKindForBundleIdentifier`、`+[MFQuickSessionDockCoordinator coordinatorForBundleIdentifier:]`、`MFQuickReplyPseudonymPreferencesForBundleIdentifier`、`MFLookupChallenge` 里的 `qq` / `douyin` 布尔 | “这个 bundle 是不是三平台之一、是哪一个”各比一遍三个 bundle id；`MFQuickReplyPlatformFromBundleIdentifier` 已经给出答案 | 四处改为 `switch (MFQuickReplyPlatformFromBundleIdentifier(…))`；`sharedCoordinator`（= 微信）随 B39 的改动删除 |
| R31 | `MFWeChatQuickReplyEntry.m`、`MFWeChatSourceRelativeRouter.m`、`MFQQRemoteNotificationRoute.m`、`MFPlatformConversationABIDiagnosticProbe.m`、`MFWeChatUnreadEvents.m` | IMP 的指针认证剥离 4 份、所在镜像 / 偏移 2 份、“沿类链找直接实现者”3 份；`MFPrivateABINormalizedIMP` / `ImageLocation` 在 R16 时已收进 `MFPrivateABI.h`，这 5 个文件没换 | 换成共用函数；“直接实现者”补进 `MFPrivateABI.h` |
| R32 | 两端各写一遍的跨进程名字 | 见 D26：3 个通知名、偏好域字面量、5 个文件名 | 收进 `MFConstants.h` |

R19 / R21 / R27 与手势识别器剩下的样板维持上轮结论。

## 8. 业务设计偏差

| 编号 | 现象 | 影响 | 建议 |
| --- | --- | --- | --- |
| B39【中高，新增】 | **会话清单常驻发布，与 Dock 的出现条件不匹配。** `Tweak.xm` 对三平台无条件启动 `MFWeChatQuickReplyEntry` / `MFPlatformQuickReplyRuntime`；App 开关快照只有详细日志、悬浮键盘、弹幕三位，没有小窗。微信：`MFWeChatUnreadEvents` 的两个 hook → `requestRefreshForReason:`（180 ms 合并）→ `runInventoryAttempt:` 枚举全部会话 → `publishInventoryCandidates:`，内容有任何变化（含一个未读位）就整份重发，每项带头像（单个 ≤32 KB，整包上限 18 MB）。QQ / 抖音的未读走增量（消息 104），清单变化时同样整份重发。SpringBoard：`consumeTransportSnapshot:` 对每个快照里的每一项 `[UIImage imageWithData:]`，在 `publishPresentationAnimated:` 检查有没有宿主**之前**；微信的协调器由 `Tweak.xm` 开机启动，QQ / 抖音在 `-[MFSmallWindowWorkerExecution replacePresenter:inContext:reason:]` 里第一次挂载时才启动，之后同样常驻 | 用户全屏用微信（最常见的用法）或根本没开小窗时，每条消息都触发一轮“微信主线程全量枚举 + 跨进程整份发布 + SpringBoard 主线程解包与逐项建图”，没有任何可见结果。DEVELOPMENT 已有的 P3“新消息到绿圈慢”是同一条链路在有 Dock 时的表现。QQ / 抖音懒启动而功能正常，说明“没有宿主时也消费”不是功能需要 | §10 阶段 2：SpringBoard 发布“哪个平台现在有人要清单”，App 无需求时只记脏标记；协调器没有宿主时不解码。需要真机先量一次现状（微信全屏收消息时两侧的耗时），再定做到哪一步 |
| B40【低，新增】 | 关掉“启用小窗”、保留“点按弹幕打开会话”时，弹幕文字仍拦截点按：App 端只看随事件下发的 `BarrageTapOpenEnabled`（`MFBarragePreferences renderingConfiguration` 不看小窗开关），SpringBoard 端 `openBarrageBulletin:…` 在 `SmallWindowEnabled` 为否时直接返回，连日志都没有 | 横屏游戏里点到弹幕文字的那一下被吃掉，什么也不发生；设置页写的是“关闭后所有触摸都交给当前 App”，用户以为只有这一个开关管这件事 | 下发的 `BarrageTapOpenEnabled` 取“点按开关 && 小窗开关”；拒绝时记一行日志 |
| B41【低，新增】 | 没有任何 App 具备弹幕资格（桌面、竖屏 App、小窗里）时，四个来源的每条通知仍走完整条管线：读 section 预览许可、合并、合成、为点按保留通知 120 秒、发 Darwin 通知；前台 App 收到后做一次 IPC 拉取，得到“不可显示” | 每条通知 2–3 行常开日志与一次无结果的跨进程往返；量不大，但它发生在用户绝大多数使用时间里 | `handlePublishedBulletin:…` 在合成之前问一次“当前前台 App 有没有资格”（现有的资格 provider 按 bundle 回答，需要给桥加一个不带参数的入口，由 SpringBoard 侧用 `MFResolveFrontmostApplication` 的结果去问），无资格只记一行详细日志。注意合并器的窗口要照常推进，避免转横屏后补出旧消息 |
| B42【低，新增】 | 设置页“头像 Dock”分组说明写“向下滑动并确认可隐藏会话”；横屏时 Dock 竖排在 Launcher 栏上，`handleBlacklistGesture:` 的“向外”是横向 | 文案只对竖屏成立 | 改为“向 Dock 外侧拖动”，与 BUSINESS-CONTRACTS §5 一致 |
| B17 / B18 / B20【维持】 | 同上轮 | — | — |

待设备确认后再定性的一条：后台通知未读（`observePublishedBulletin:` → 一次性挑战 → App 解析 → SpringBoard 改快照里的未读位）与 App 自己的未读事件是两条来源。Dock 只在 App 活着且处于轻量小窗时可见，那时 App 自己的事件已经覆盖；这条链路可能只在“微信处于非活跃状态、未读事件被丢弃”时有独立价值。不要在没有设备对照的情况下删除。

已确认不是偏差（产品决定，沿用上轮清单）：弹幕只在横屏全屏 App；Dock 只在轻量小窗、1 固定 + 原生顺序；每平台单账号；抖音极速版只做弹幕来源；QQ 列表里 12 行特殊会话不进 Dock；系统“显示预览”读不到时视为允许。

## 9. 缺陷、死代码与工具

| # | 位置 | 内容 | 处理 |
| --- | --- | --- | --- |
| F12【高，新增】 | `Runtime/MFInterprocessBridgeCore.m` | 见 §1 第 2 条。同一份状态分属两把锁的对子：`clientPendingForeground*` / `clientForegroundDeliveryScheduled` / `clientDeliveredForegroundGeneration`（`+publishForegroundStateDictionary:`、`+hasForegroundStateDeliveryForGeneration:` 锁类对象，`MFBridgeAttemptPendingForegroundStateDelivery` 锁前台状态对象，两个线程）；`clientLatestKeyboardState`（`+latestKeyboardExternalizationStateDictionary`，`MFKeyboardClientRuntime` 在主线程收键盘时调用 ↔ `MFBridgeFetchKeyboardStateForClient`，键盘拉取队列）；SpringBoard 侧的 `bufferedEvents`、`openRequestHandler`、`cameraStateProvider`、`latestForegroundState`、`latestKeyboardState` 也分属两把锁，但服务端的读写都在主线程（端口回调跑在主 run loop，发布方法先切回主线程），本轮没有找到实际竞争。属性都是 `nonatomic, strong`，竞争的后果是过度释放（崩溃）与丢样本（最新的前台状态没发出去，表现为开窗等就绪变慢） | §10 阶段 1 第 1 项：21 块各改锁自己族的状态对象（其中 3 块同时碰两个族：`+startClientWithEligibilityHandler:eventHandler:` 的端口 + 弹幕拆成两块；`+publishForegroundStateDictionary:` 与 `+requestKeyboardDismissalForBundleIdentifier:…` 各读了一个只设置一次的端口字段，`clientStateQueue` 与 `serverIdentifier`，提到块外）；把 §11 的复现做成 `tests/` 里带 `-fsanitize=thread` 的行为测试；加一条守卫：该文件不再出现 `@synchronized (self)` |
| F13【中，新增，工具】 | `scripts/generate_build_identity.py`、`scripts/bump.py`、`build.sh` | 排除表里没有 `.claude`。有嵌套工作树时：source SHA 把它们算进去（本机 1,574 个文件 / `201a69e9…`，正确值 540 / `70e4aa3a…`），`bump.py` 会把错的值写进 BASELINE，`build.sh` 把 217 MB 的旧代码 rsync 进构建目录。已发布的 1.0.4-014 身份是对的（在没有这些目录的检出里构建） | 三处排除表加 `.claude`（或一律排除以 `.` 开头的目录） |
| F14【低，新增，工具】 | `tools/audit_current_architecture.py` 的 `product_dirs`、`tools/audit_tests.py` 的 `PRODUCTION` | 都没有 `Notification`：该目录里没进编译的源文件不会被报出来，只切 `Notification/` 文本的测试不计入切片 | 各加一项 |
| F15【低，新增】 | `+[MFPlatformQuickReplyTransport handleSpringBoardMessageID:data:]`（两参数版） | 只返回 NULL，产品与测试都没有调用方 | 删除 |
| F16【低，新增】 | `MFSmallWindowService.h` | 对外 9 个实例方法里 3 个在产品里无人调用：`closeActiveWindow`，以及 `openNotificationBundleIdentifierIfAdmissible:` 的一参数与两参数版本（只有一个测试夹具调用）。后两者在 `MFSmallWindowService.m`、`MFSmallWindowAdmissionController.h`、`Router.inc` 各有一份声明或转发。头文件注释还写着抖音用“current opaque handle … legacy transport”，425 起三平台都是一次性挑战（`MFNotificationWindowOpening.h`、`MFNotificationSmallWindowController.m` 里同一句） | 删除三者，夹具改调四参数版本；注释改正 |
| F17【低，新增】 | 只有测试引用的导出符号 | 整个单元：`SmallWindow/Geometry/MFSmallWindowStartupRoleGeometry.c`（最后一个产品调用方在 2026-09-16 的 `372dd36` 里删除，单元仍在 `Makefile`，两个测试 include 它）。函数：`MFWeChatAvatarCacheCanReuse`、`MFSmallWindowSurfaceLeaseCanTransition` / `HasLiveOwner`、`MFSmallWindowBottomActionForRelease`、`MFSmallWindowLauncherItemFrame`、`MFSmallWindowGeometryRectMaximumDelta`、`MFSmallWindowTransitionSettlingProgressWithVelocity`、`MFSmallWindowTransitionSpringProgress`、`MFWeChatSourceRouteBlocksActivation`、`MFPreferencesDouble`、`MFReturnToHomeScreenForLiveHandoff`。产品与测试都不引用：常量 `MFDiagnosticControlNotification`、枚举值 `MFQuickReplyLiveDisplayErrorGenerationMappingLimit`。另有 `MFIOS17SceneSessionProvider.m` 里三个标了 `__attribute__((unused))` 的静态函数共 433 行（`MFSceneSessionCreateControllerOwnedHostView` 361 行、`MFSceneSessionLogSceneViewControllerABIV147` 50 行、`MFSceneSessionObjectArgumentsVoidMethod` 22 行）：前两个是被否决路线的遗留，两个文本守卫要求“只保留定义、不得调用” | 逐个确认后删除，或把只为测试存在的接口移到测试头；`StartupRoleGeometry` 连同它的两个测试一起决定去留；被否决路线的函数删掉后，守卫改成“名字不再出现”即可 |
| F18【低，新增】 | `-[MFWeChatQuickReplyEntry emitCapabilitySnapshot]` | 开发期取证：微信每次启动在主线程为 37 个“类 + 选择子”各算两份方法快照（含逐类拷贝方法表找实现者、`dladdr`），结果只经 `MFVerboseLog` 输出——日志受开关控制，计算不受 | 方法开头加 `if (!MFVerboseLoggingEnabled()) return;` |

可以退役的迁移代码（不是缺陷）：`MFQuickReplyRemoveRetiredSpringBoardData` 每次 SpringBoard 启动都检查 429 之前的目录与 6 个偏好键。429 是上线版 1.0.1 之前的开发包，公开安装的设备上不可能有这些数据；确认开发机都已清理后可以删除这个单元与它在 `Tweak.xm` 的调用。

## 10. 优化方案（按风险从低到高）

发布纪律不变：一个包只改一条可验证边界；结构迁移不与全屏视觉 / 时序改动同包；每包完整离线测试。

### 阶段 0：文档（本次）

M33–M47 改正；本文登记新问题；DEVELOPMENT 增加对应待办。

### 阶段 1：修复与零行为变化的整理

1. **F12（单独一个包，优先）**：先把复现做成失败的测试，再改 21 块锁，再跑完整 `tests/run.sh`。验收：TSan 无报告；不带 sanitizer 的 20,000 次发布不崩；真机上开窗就绪与键盘外置各走一遍。
2. **F13 / F14**：三处排除表与两个工具各加一项。验收：在有 `.claude/worktrees` 的检出里 `python3 scripts/generate_build_identity.py . /tmp/id.h` 得到 540 个文件的 SHA。
3. **F15–F18、R30–R32、B42**：删死代码、收重复、改文案。每项都有现成的离线测试覆盖周边。
4. **M35 的根因**：把四个跨目录的 Makefile 行移到与目录同名的分组（`MF_SMALL_WINDOW_SYSTEM_FILES` 新建一组），之后“分组 = 目录”可以写回文档并加守卫。

### 阶段 2：按需发布（B39，先量后做）

第 0 步（只加日志，不改行为）：在详细日志下记录微信一次 `runInventoryAttempt:` 与 `publishInventoryCandidates:` 的主线程耗时、发布字节数，以及 SpringBoard 侧 `consumeTransportSnapshot:` 的耗时；真机全屏用微信收 20 条消息取数。数字小就只做第 1 步。

1. **SpringBoard 不为没人看的快照建图**（最小、收益确定）：协调器保存原始条目，`attachPresenter:` 与有宿主时的 `publishPresentationAnimated:` 才解码；删掉 `Tweak.xm` 里微信协调器的开机启动与 `sharedCoordinator`，三平台都在第一次挂载时启动。行为上 Dock 出现的时刻不变（它本来就在小窗落位之后才应用快照）。
2. **App 按需发布**：SpringBoard 用一个 notify 状态（做法同 `MFAppClientFlags`）发布每个平台的“清单需求”——该 bundle 有小窗记录或正在打开、或有通知查找在途时为真。App 端 hook 保持安装；需求为假时事件只置脏标记，需求变真时做一次枚举与发布。通知查找本来就要求“小窗表面稳定后等当前代的完整快照”（CONSTRAINTS §6），与这个时序相容。
3. **微信未读增量**：微信复用 QQ / 抖音已有的未读增量通道（消息 104），未读变化不再整份重发。这一步同时解决 DEVELOPMENT 的 P3“绿圈慢”。

B40 / B41 各自独立，可以排在任何一个弹幕包里。

### 阶段 3：继续拆单体

D24（Transport 服务端按消息拆 handler，再分客户端 / 服务端单元）、D23（详细日志门收成一个单元）、D25（排队请求值类型）、D26（标识收进常量头）。阶段 4 的测试改造继续：新测试不再用切片写法，`tools/audit_tests.py` 的切片数应回到下降。

### 不建议做的事

上轮的六条不变。新增两条：不要为了“唯一入口”把 `MFVerboseLogging.h` 的 header-only 能力删掉（夹具依赖它），只把生产路径收成一份；不要在量出数字之前直接做阶段 2 的第 2、3 步——它们改的是三个 App 里的发布时序，回归面比第 1 步大得多。

## 11. 复核命令

```sh
python3 tools/audit_current_architecture.py        # 196 / 6 / 18 / 5，214，500 文件 / 115,141 行，79,420，437 / 314
python3 tools/audit_coupling.py --pairs 60 --edges # 586 条边；重复窗口
python3 tools/audit_tests.py                       # 513 / 312 / 196 / 100 / 116 / 59 / 0

# M46 / F12：锁对象分布（19 块族对象 + 21 块 self）
grep -o '@synchronized *([A-Za-z]*' Runtime/MFInterprocessBridgeCore.m | sort | uniq -c
git show afd1e52 --stat

# D23：直接读 CFPreferences 的文件；详细日志门所在的编译单元数用引号 include 闭包统计
grep -rl 'CFPreferencesCopyAppValue\|CFPreferencesCopyMultiple\|CFPreferencesSetAppValue' Runtime Barrage QuickReply SmallWindow Notification

# D26：全部跨进程名字及其所在文件
grep -rhoE '"com\.xcode\.meiflow[^"]*"' Tweak.xm Runtime Barrage QuickReply Notification SmallWindow prefs Diagnostics | sort | uniq -c

# F13：有无 .claude 时的包身份
python3 scripts/generate_build_identity.py . /tmp/mf-identity.h && cat /tmp/mf-identity.h

# 读文档的测试
sh tests/MFSettingsLayoutTests.sh && sh tests/MFUserGuideSourceTests.sh && sh tests/MFOutsideDoubleTapCloseSourceTests.sh && sh tests/MFBarrageTapOpenSourceTests.sh && sh tests/MFMiniReplacementFeedbackSourceTests.sh
```

F12 的复现（仓库外的临时文件，按下面的做法可重建）：一个 `.m`，开头照抄 `tests/MFBridgeCoreContractTests.m` 的前 28 行（把 `CFMessagePortCreateRemote`、`CFMessagePortSendRequest`、`CFNotificationCenterPostNotification` 换成桩，再 `#import "Runtime/MFInterprocessBridgeCore.m"`），`main` 里置 `MFBridgePort().clientProfileApplied = YES`，循环 20,000 次：用递增的 `geometryGeneration` 调 `+publishForegroundStateDictionary:`，紧接着调 `+hasForegroundStateDeliveryForGeneration:`；最后 `dispatch_sync` 到 `MFBridgePort().clientStateQueue` 排空。

```sh
cc -fobjc-arc -fblocks -fsanitize=thread -g -O1 -framework Foundation -I . race.m -o race && ./race   # 9c83d06：21 处 data race
git archive afd1e52^ Runtime | tar -x -C /tmp/old && cc … -I /tmp/old race.m -o race_old && ./race_old   # 0 处
cc -fobjc-arc -fblocks -g -O1 -framework Foundation -I . race.m -o plain && for i in $(seq 12); do ./plain; done   # 9c83d06：8 / 12 段错误；afd1e52^：0 / 12
```

TSan 报告里的两把锁：`M0` 创建于 `MFBridgeAttemptPendingForegroundStateDelivery`（前台状态对象），`M1` 创建于 `+publishForegroundStateDictionary:`（类对象）；竞争的写入点是 `setClientPendingForegroundPayload:` 等五个 setter。

## 12. 后记：修复状态（2026-11-25，随 1.0.4-015 发布，`7658e2d`）

| 项 | 状态 |
| --- | --- |
| F12 | 已修：41 个加锁块全部锁族对象；`tests/MFBridgeCoreLockFamilyTests.sh`（ThreadSanitizer，前台信箱与键盘状态两个场景，修复前都失败） |
| F13 / F14 | 已修 |
| F15 / F16 / F18 | 已做 |
| F17 | 已做：删 `MFDiagnosticControlNotification`、`MFSceneSessionObjectArgumentsVoidMethod`、`MFSmallWindowStartupRoleGeometry` 单元及其测试、Provider 里被否决的 Controller 路线两个函数（411 行）；守卫改为“不得再出现”。只被测试引用的纯策略函数保留 |
| R30 / R31 | 已做（另有 5 个文件里的 `ptrauth_strip` 副本未动） |
| R32 / D26 | 已做：三个收发两端各写一遍的通知名、被第二个单元引用的文件名（`MF_FILE_*`）与偏好域字面量都收进 `MFConstants.h`；收发都在同一个单元的名字（桥核心 5 个等）保留原处 |
| B40 / B41 / B42 | 已修 |
| B39 | 已做。真机取数（微信 217 个会话）：一次枚举 + 发布占微信主线程 380.7 ms、SpringBoard 主线程 100.4 ms、1,190,738 字节。SpringBoard 一侧：没有宿主时不建图、协调器不开机启动；App 一侧：SpringBoard 发布每个平台“有没有 Dock 宿主”，没有时微信的列表事件只置脏标记、QQ / 抖音变化后的清单暂缓，宿主挂上后补发一次。微信未读增量不做（新消息同时改变顺序，省不掉整份重发） |
| D23 | 已做：主 dylib 一份状态、一个观察者（`Runtime/MFVerboseLogging.m` + `MF_VERBOSE_LOGGING_SHARED_UNIT`），夹具仍 header-only；`tests/MFVerboseLoggingSharedUnitTests.sh` |
| D24 | 已做：服务端入口 485 行 → 63 行分派 + 8 个方法；客户端分到 `MFPlatformQuickReplyTransportClient.m`，两半共用 `MFPlatformQuickReplyTransportWire.h` |
| D25 | 已做：关闭、角色、Launcher 意图、打开四个队列都是值类型；`Router.inc` 的文件名未改 |
| M35 | 已做：分组 = 目录，`tests/MFMakefileGroupDirectorySourceTests.sh` |

验证：完整 `sh tests/run.sh` 在最终工作树上退出 0（本机 + USB 连接的 iPhone 15 Pro 17.1.1，781 条 PASS，含 3 个设备测试与新增的 `MFBridgeCoreLockFamilyTests`、`MFVerboseLoggingSharedUnitTests`、`MFMakefileGroupDirectorySourceTests`、`MFQuickReplyDockDemandTests`）；`sh build.sh FINALPACKAGE=1` 通过（5 条既有 ld 警告），构建出的主 dylib 只导出一个 `MFVerboseLoggingEnabled`、相机 dylib 不导出；测试包（版本号仍是 `1.0.4-014`，身份头 dirty）装到该机，SpringBoard 重载后 `production-report` 为 `status=stable`（15:10:32 生成）。用户随后在该机上用这份代码的测试包确认各项功能正常（未附日志对时）；1.0.4-015 的 deb 随后装到该机，状态报告为 stable。

真机发现（不是本轮改动引入，已列入 DEVELOPMENT 待办）：设备上 11 月有 9 份微信 `0x8badf00d` 报告，7 份是同一签名——冷启动约 12 秒后因 `scene-create` 用尽 5–7 秒 CPU 配额被 FrontBoard 结束（进程可见性 Background），其中 5 份早于本轮改动，11-25 的两份栈上没有 MeiFlow 的帧。它与 B39 有关联的可能：启动期 MeiFlow 在微信主线程上的清单枚举与发布会计入这份配额，取数行 `attempt-cost` 正好量这一段。

### 2026-11-30 补记：B39 的按需发布收窄

B39 的 App 一侧（“没有 Dock 宿主就不发布”）在 1.0.4-015 / 016 上造成一个用户可见的缺陷：通知打的未读标记要靠 App 之后的发布来接手，App 不发布时标记无人撤回，表现为消息已读、Dock 仍是绿圈（用户 2026-11-27 报告，微信）。本审查 §8 与 §10 阶段 2 只看了“没有人看得见 Dock”，没有核对还有谁在等 App 的发布。

修订（1.0.4-017）：暂缓的条件收窄为“App 在前台且没有宿主”，后台的 App 随事件发布，前台期间暂缓的内容在退到后台时补发；通知打的标记改为待确认，10 秒内 App 没有确认即撤回，小窗里正开着的会话不打标记。全屏使用时不枚举、不发布的收益保留；后台存活的 App 回到 014 及以前的开销（每批消息一次整份发布）。细节见 ARCHITECTURE §4.2、PITFALLS 7.36、DEVELOPMENT“Dock 未读圈与 App 不一致”。
