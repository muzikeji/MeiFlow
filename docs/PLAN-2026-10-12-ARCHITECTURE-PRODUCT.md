# MeiFlow 重构与产品规划（2026-10-12）

依据：主检出工作树（`codex/meiflow-stabilization-08859` HEAD `24d9935` + 未提交的 2026-10-12 阶段 0 清理）、同日 [代码审查](AUDIT-2026-10-12-CODE-REVIEW.md) 与 [ARCHITECTURE](ARCHITECTURE.md) / [BUSINESS-CONTRACTS](BUSINESS-CONTRACTS.md)，以及本次 USB 只读查看的设备状态。本文是计划，不是当前事实；落地时逐项转入 `DEVELOPMENT.md`。

> 更正：此前一轮审查（R-01～R-23）误基于 `main`（0.8.8-37，2026-08-14），比实际代码落后 242 个提交。其中已在当前代码解决或失效的条目见附录 A，本文只采用仍成立的部分。

## 0. 基线

| 项 | 值 |
| --- | --- |
| 设备 | iPhone16,1 · iOS 17.1.1 (21B91) · RootHide · ellekit 1.2 · libSandy 1.1.6 |
| 已安装 | `com.xcode.meiflow 0.8.8-353`（dylib 2026-10-11 16:38） |
| 目标 App | 微信 8.0.79 (8.0.79.35) · QQ 9.3.70 (9.3.70.606) · 抖音 40.7.0 (407019) · 未安装抖音极速版 |
| 设置现状 | 下沉键盘开；弹幕 2 轨；微信已固定 1 个会话；快捷栏 4 项；QQ / 微信假名 keyID 已绑定 |
| 设备数据 | 无 `MeiFlowQuickReplySpringBoard/` 目录（抖音 Store 未生成）；诊断报告目录为空；无 MeiFlow 相关崩溃；40 秒空闲采集中无 MeiFlow 日志 |
| 源码 | 约 10.6 万行（SmallWindow 6.65 万、QuickReply 3.24 万、Runtime 0.48 万、Barrage 0.13 万） |
| 待闭合 | 353 原生全屏边界实机验收；阶段 0 清理尚未在 Mac 上构建与跑测试 |

## 1. 产品定位与原则

一句话：**通知到达 → 小窗打开 → 直达会话 → 在 Dock 中切换**，全程不离开当前任务。三个能力（小窗、会话 Dock、通知弹幕）围绕这条闭环设计，而不是三个互不相干的开关。

原则：

1. **可关、可解释**：每个能力有总开关；任何“不可用 / 同步中 / 不支持此版本”都给出用户能看懂的状态，不留“灰着点不动”的界面。
2. **隐私最小化**：跨进程只传当前显示所需；长期只存假名；正文不落盘；录屏 / 投屏时不显示正文。
3. **失败隔离**：一个平台的 ABI 不匹配只关闭该平台，不影响小窗和其他平台。
4. **一次只改一条边界**：沿用现有发布纪律，结构迁移与视觉 / 时序改动不同包。

## 2. 产品设计

### 2.1 会话 Dock

**排序（新合同，替代 CONSTRAINTS §6 中“activation count 不参与排序”与“投影顺序固定为黑名单 → 一个固定 → 原生顺序”）：**

```text
黑名单过滤 → 固定区（≤3，按固定先后）→ 常用区（≤2）→ 其余按 App 原生顺序 → 去重
```

- **常用 = 在 App 里正常打开的次数**（你的 R-01 决定）。“打开一次”定义为该会话在 App 内**成为可见聊天页**：live-v2 快照的 `selected` 从别的会话变为它。Dock 点击引发的打开同样计入，因为它也是在 App 内打开。
  - 防抖：同一会话 30 秒内重复成为可见页只计 1 次（返回列表再进入不刷分）。
  - 衰减：分数按 14 天半衰期衰减，常用区反映近期习惯而不是历史累积。
  - 门槛：分数 ≥ 2 才进入常用区，避免一次误点就上位。
  - 存储：SpringBoard 侧按 `平台 + 假名 keyID + 会话假名` 记录 `{score, lastOpenedAt}`，每平台最多 128 条，超出淘汰最低分；换账号（keyID 变化）不串用；加入黑名单或重置时清除。不传、不存原始 ID。
  - 实现位置：SpringBoard 观察 `selected` 变化即可，**微信 / QQ 不需要改传输协议**；抖音迁移到 live-v2（见 2.6）后同样适用。
  - 现有 `activationCount` 链路（App 计算 → 传输 → Store）在抖音迁移后整体删除。
- **固定位扩到 3 个**：长按头像 3 秒固定 / 取消（现有手势）；已满时提示“最多固定 3 个，请先取消一个”。
- **设置项**：`常用优先`（默认开，关闭即回到“固定 + 原生顺序”）；`清除常用记录`。
- **视觉**：固定 = 现有固定圈样式；常用区不加额外标记；未读点保持；当前会话蓝圈保持。

**Dock 状态（补齐空态）：**

| 状态 | 判定 | Dock 显示 |
| --- | --- | --- |
| 同步中 | 当前代 `rebindComplete=NO` 且未超时（10 秒） | 5 个灰色占位圆，禁点 |
| 暂不支持此版本 | App 端能力解析失败上报 | 一行提示“当前微信版本暂未适配会话 Dock”，点按进入设置页平台状态 |
| 无会话 | 权威空 `YES + []` | 隐藏 Dock |
| 全部已隐藏 | 有会话但全被黑名单过滤 | “会话均已隐藏 · 管理”，点按进入黑名单页 |
| 同步超时 | 超过 10 秒仍未完成 | 隐藏 Dock，设置页显示“上次同步失败” |

需要新增 App → SpringBoard 的 `capability-report`（平台、App 版本、解析结果、原因码），用于“暂不支持”与设置页状态。

### 2.2 通知弹幕

| 设置 | 默认 | 说明 |
| --- | --- | --- |
| 通知弹幕（总开关） | 开 | 当前无法关闭，只能卸载 |
| 来源 App | 微信、QQ、抖音、抖音极速版全选 | 多选 |
| 显示内容 | 跟随系统 | 跟随系统 = 该 App 的“显示预览”为不显示时只显示“微信 · 新消息”；可选：完整 / 仅发送者 / 仅应用名（复用现有 `BarrageDisplayFormat`，补齐界面） |
| 录屏 / 投屏时隐藏内容 | 开 | `UIScreen.isCaptured` 时只显示应用名 |
| 专注模式下不显示 | 开 | 需先取证系统专注状态的可读来源 |
| 点按弹幕打开会话 | 开（依赖横屏小窗验收） | 见下 |

- **点按开窗**：只让弹幕标签本身可点（覆盖层其余部分继续穿透），点按 → IPC 把事件 ID 交给 SpringBoard → 复用通知下拉的开窗 + 会话定位路径，来源记为 `MFSmallWindowRequestSourceBarrage`（枚举已存在）。弹幕只出现在横屏全屏 App 中，所以此功能依赖“横屏工作区小窗”实机验收；验收前开关隐藏。
- **隐私加固**：SpringBoard 端先按显示格式生成最终单行文本，只下发这一行；只向当前有弹幕资格的前台 bundle 返回事件（SpringBoard 已有 `allowsFullscreenBarrageForBundleIdentifier`）。
- **性能**：偏好在 SpringBoard 缓存，收到 `preferences.changed` 再刷新，不再每条通知同步读取（审查 B8）。
- 最大字数、宽度比例保持常量，不进界面。

### 2.3 真 App 小窗

保持现有角色模型和入口，补齐：

- 设置页新增 **全屏斜划缩小为 Mini** 开关（当前无开关）。
- 设置页新增 **快捷栏编辑**：复用 `SmallWindowAppCatalog`，与 More 面板同一数据源。
- **恢复默认位置**改为向 SpringBoard 发命令，由服务在无浮窗时执行或立即作用到当前窗口；分“全部”和“仅横屏横向”两档（审查 B7）。
- **通知下拉开窗**、**下沉键盘** 移入小窗子页；下沉键盘注明“对新启动的 App 生效”，App 内键盘 hooks 仅在开关打开时安装（审查 B9）。
- 相机 scope 在 `mediaserverd` 侧缓存，SpringBoard 发布变化时 Darwin 失效；非小窗 App 打开相机不再做同步 IPC（审查 B1）。

### 2.4 设置页信息架构（前端）

```text
魅流
├─ [状态卡] 0.8.8-xxx · iOS 17.1.1 已支持 · 小窗服务运行中
│          微信 已连接 · QQ 未运行 · 抖音 暂不支持此版本
├─ 功能
│   ├─ 真 App 小窗 ›      总开关、竖屏底角、横屏熊猫球、全屏斜划缩小、快捷栏编辑、
│   │                     通知下拉开窗、下沉键盘、恢复默认位置
│   ├─ 会话 Dock ›        常用优先、清除常用记录、会话黑名单 ›、各平台状态（版本 / 适配 / 最近同步）
│   └─ 通知弹幕 ›         总开关、来源 App、显示内容、录屏隐藏、专注模式、点按开窗、
│                         轨道数、速度、颜色、高度（附实时预览条）
├─ 系统与隐私
│   ├─ 数据与隐私 ›       本地数据清单（与 BUSINESS-CONTRACTS §13 一致）、清除会话缓存、
│   │                     重置所有设置（可选“同时删除诊断报告”；注明会立即结束微信 / QQ / 抖音）
│   └─ 诊断与反馈 ›       采集开关、采集时长与占用、报告列表 / 导出 / 删除
└─ 关于                   版本、构建身份（source SHA / UUID）、开发者
```

- 根页只放状态与入口，开关进子页；分组说明只写用户语言，不出现 schema、Coordinator、generation 等内部词。
- 状态卡通过新增的只读 `FetchProductStatus` 请求向 SpringBoard 获取（全局端口新 message ID），失败时显示“状态不可用”，不阻塞设置页。
- 实现：`Root.plist` 拆为 `SmallWindow.plist`、`Dock.plist`、`Barrage.plist`、`Privacy.plist`、`Diagnostics.plist`、`About.plist`，各配一个轻量 `PSListController` 子类；状态卡用一个自定义 `PSTableCell`。

### 2.5 诊断

保留“不截断已采集内容、不自动删除”原则，增加：采集超过 2 小时或 1 GB 时在设置页与通知中提醒并可一键停止；`meiflow-diagnostics` 改为 launchd 按端口按需启动，未采集时不常驻（审查 B5）。

### 2.6 隐私对齐

- **抖音迁移到 live-v2 + 假名**，SpringBoard 不再明文落盘抖音内部 ID、昵称、头像；随后退役 `MFQuickReplySpringBoardStore` 与 handle 版偏好（审查 B3 / R6 / R7）。迁移时抖音的固定、黑名单需一次性按假名重建，旧数据丢弃（与 0.8.8-18 时的处理一致）。
- 重置文案与清理范围对齐（审查 B2）。

## 3. 目标架构（按依赖方向解耦）

### 3.1 分层

```text
L3 组合层     Tweak.xm（只做进程角色判定）→ MFProcessRole → 各功能 start 表
L2 功能层     SmallWindow  ·  Conversation（现 QuickReply）  ·  Barrage  ·  Settings / Diagnostics
L1 运行时层   IPC（服务端 + 按 message 注册的 handler）· System（SpringBoard 私有 API 适配）
             · OverlayState（锁屏 / Switcher / 遮挡）· Camera · Keyboard · Reset
L0 基础层     MFConstants · MFPreferences（键表 + 缓存 + 变更通知）· MFSandboxProfile
             · MFPrivateABI（安全 getter / hook / ABI 合同）· MFLog（os_log 分类）· 类型化事件
```

规则：上层可依赖下层，下层不 import 上层；同层功能之间只通过协议通信。

### 3.2 功能之间的协议接缝

| 协议 | 提供方 → 使用方 | 状态 |
| --- | --- | --- |
| `MFQuickSessionDockHosting` | SmallWindow 壳 → Dock | 已有，保留 |
| `MFSceneSessionProviding` / `MFSmallWindowPresenting` / `MFNativeApplicationHosting` | SmallWindow 内部 | 已有，保留 |
| `MFSmallWindowOpening`（open / close / 查询角色） | SmallWindow → 通知下拉、弹幕点按、原生跳转路由 | 新增；替代对 `MFSmallWindowService` 的直接调用 |
| `MFConversationRouting`（`resolveNotification:` / `activateConversation:afterWindowCommit:`） | Conversation → SmallWindow | 新增；把三平台通知分支从 `SmallWindow/Interaction` 收回 |
| `MFConversationPlatform`（inventory / avatar / unread / activate / notification identity） | 每个平台适配器 → Conversation 公共层 | 新增；替代只有 `start` 的空协议与 QQ / 抖音共用的 158 属性运行时 |
| `MFBarrageEligibilityProviding` | SmallWindow → Barrage | 现有 provider 正式化 |
| `MFWorkspaceOpenObserving` | System 层单一 `SBMainWorkspace` hook → 路由与诊断订阅 | 新增；消除重复 hook（审查 R5） |

### 3.3 目标目录

```text
Foundation/      MFConstants.h、MFPreferences、MFSandboxProfile.h、MFPrivateABI、MFLog、MFTypedEvents
Runtime/
  IPC/           MFIPCServer、MFIPCClient、handlers/{Barrage, SceneState, Keyboard, Camera, Status, DiagnosticPulse}
  System/        MFSystemAdapter、MFSystemOverlayState、MFWorkspaceOpenHub、MFSystemGestureAssertion
  Camera/ Keyboard/ Reset/
SmallWindow/
  Core/ Geometry/                 纯 C / Foundation 策略，零私有 API
  Scene/                          providers、owner handoff（只依赖 L0 / L1）
  Presentation/                   Shell、键盘承载、附件槽位（DockHosting）
  Interaction/                    Launcher、更多面板、手势（共用 MFSystemGestureAssertion）
  Service/
    MFSmallWindowRouter           命令接口：enqueueOpen / beginTransition / takeRetainedTask…
    MFSmallWindowBundleSession    原 worker 模式，单 bundle 生命周期
    Transactions/                 Open、Close、RoleChange、FullscreenHandoff、Bootstrap、LockRecovery
  API/MFSmallWindowOpening.h
Conversation/
  Common/                         传输、live 状态、投影（固定 + 常用 + 原生）、假名偏好、打开计数、Dock UI
  Notification/                   身份挑战 / 信封（平台参数化，合并 QQ / 微信的相似实现）、MFConversationRouting 实现
  Platforms/WeChat/ QQ/ Douyin/   各自实现 MFConversationPlatform
Barrage/                          事件模型、SpringBoard 缓冲、App 渲染、点按转发
prefs/                            子页控制器、状态卡、诊断 UI
Diagnostics/
```

迁移原则：先移动、后改写；每次移动后跑测试确认零行为变化；依赖方向用 `tools/audit_current_architecture.py` 加一条“下层 import 上层即失败”的检查固化。

### 3.4 三个“万能对象”的拆法

1. **`MFSmallWindowService`（本体 + 20 个 `.inc`，约 1.44 万行）**：worker 模式整体迁到 `MFSmallWindowBundleSession`，删除 `routerMode`、`serviceFacade`、`MFSmallWindowFacadeLookup`；Router 由“60 个公开可写属性的容器”改为命令接口，外部只读快照；`SessionRecord` 只存 bundle 身份与角色，不再持有 coordinator / presenter；按事务类型逐个迁出 `.inc`，每迁一类出一个包，按 Mini↔轻量、全屏交接、普通关闭三条回归路径验收。
2. **`MFSmallWindowEnvironment`**：拆为 `MFSystemAdapter`（私有 API、LaunchServices 查询合并）、`MFPreferences`（全部键与读写）、`MFSystemOverlayState`（锁屏 / Switcher / 遮挡），Scene / Interaction / Presentation / Core 不再 import `Service/`。
3. **`MFPlatformQuickReplyRuntime`（QQ + 抖音共用，158 个属性）**：拆为 `MFQQConversationPlatform` 与 `MFDouyinConversationPlatform`；头像队列、未读管线、激活管线由 `.inc` 改为可组合对象。

另：业务控制流里的字符串 reason（如 `"preference-disabled"` 决定是否关闭全部窗口）与无类型 `NSDictionary` 队列改为枚举 / 值类型。

## 4. 测试策略

- 先把将被重构的模块从 grep 测试改为行为测试，再动结构：SessionRegistry、OpenRoutePolicy、SurfaceLease、Dock 投影（含新的常用 / 固定规则）、Transport 编解码、弹幕准入与格式化。
- 新增：打开计数（防抖、衰减、门槛、换账号隔离）、Dock 状态机（5 种空态）、弹幕设置组合（预览 × 录屏 × 来源）、依赖方向检查。
- grep 测试只保留“禁止方向”护栏；每个测试标注层级（真实代码 / 自建模型 / 源码文本）。

## 5. 路线图

每个里程碑可拆成多个候选包；每包“只改一条可验证的边界”，并在 `BASELINE` 记录 source SHA 与 loaded UUID。

| 里程碑 | 内容 | 行为变化 | 退出条件 | 估时 |
| --- | --- | --- | --- | --- |
| **M0 落地基线** | Mac 上对阶段 0 工作树跑 `tests/run.sh` 与 `build.sh FINALPACKAGE=1`；353 原生全屏实机验收；提交阶段 0；真机核对微信 8.0.79 / QQ 9.3.70 / 抖音 40.7.0 的适配状态 | 无 | 全绿 + 新包 UUID；三平台状态记录进 BASELINE | 1–2 天 |
| **M1 基础设施** | `Foundation/` 层（MFPreferences、MFPrivateABI、MFLog）；IPC handler 注册 + `MFRuntimeServer`；单一 Workspace hook；`MFSystemGestureAssertion`；对应 grep 测试改行为测试 | 无 | 包内符号对比只少不多；三条回归路径通过 | 1 周 |
| **M2 用户可见快速改进** | 2a 弹幕：总开关、来源、显示内容 / 跟随预览、录屏隐藏、偏好缓存、单行载荷与资格过滤；2b 相机 scope 缓存；2c 设置页 IA v1（子页 + 状态卡 + 文案、重置范围、位置恢复走 SpringBoard）；2d Dock 空态 + `capability-report` | 有，各自独立包 | 每项按 2.x 的验收描述实机确认 | 1.5–2 周 |
| **M3 Dock 常用与固定** | 打开计数存储与衰减、投影函数、固定 ≤3、设置开关；更新 CONSTRAINTS §6 | 有 | 微信 / QQ：打开 X 两次 → X 进入常用；杀 App / 重启 SpringBoard 后保持；换账号不串用；关闭开关回到原生顺序 | 1 周 |
| **M4 SmallWindow 拆分** | Environment 拆分 → BundleSession → Router 命令化 → 事务逐个迁出 → `MFSmallWindowOpening` | 无（每包回归） | 不再有 `routerMode`；Scene / Presentation / Core 不 import Service；三条回归路径逐包通过 | 3–4 周 |
| **M5 Conversation 平台化** | `MFConversationRouting`；三平台适配器拆类；抖音迁 live-v2 + 假名并退役 Store；身份实现合并；目录改名 `Conversation/` | 抖音数据重建 | 三平台 Dock、通知下拉、黑名单回归；设备上不再有 `MeiFlowQuickReplySpringBoard/` 明文数据 | 2–3 周 |
| **M6 产品补齐** | 弹幕点按开窗（横屏小窗验收后）；诊断提醒与按需启动；`os_log` 全量替换 `NSLog`（现 669 处） | 有 | 各自验收 | 按需 |

建议顺序：M0 → M1 → M2 → M3 → M4 → M5 → M6。M2 / M3 放在大拆分之前，是为了先拿到用户可见收益，并用新增的行为测试为 M4 / M5 铺路。

## 6. 需要真机取证的问题

1. 微信 8.0.79.35、QQ 9.3.70.606、抖音 40.7.0 当前是否被 ABI 解析器接受（设备上没有抖音 Store 文件，抖音 Dock 可能未工作）。
2. 系统“显示预览”与专注模式在 SpringBoard 中可读的来源与时机。
3. 相机资格 IPC 的实际耗时（非小窗 App 打开相机的冷启动对比）。
4. 微信列表因新消息重排后，Dock 原生顺序的刷新延迟（当前由未读事件触发清单刷新）。
5. 横屏全屏 App 中打开小窗的完整矩阵（弹幕点按开窗的前置条件）。

## 7. 需要改动的长期约束

| 条款 | 现状 | 改为 |
| --- | --- | --- |
| CONSTRAINTS §6 投影顺序 | 黑名单 → 一个固定 → 原生顺序 → 去重 | 黑名单 → 固定（≤3）→ 常用（≤2，可关）→ 原生顺序 → 去重 |
| CONSTRAINTS §6 排序输入 | activation count、点击次数、selected、unread 不参与排序 | 只有“App 内打开次数（selected 变化、防抖、衰减）”参与常用区；点击次数、unread 仍不参与 |
| CONSTRAINTS §5 长期偏好 | 只存 keyID、一个固定假名、黑名单假名 | 增加：最多 3 个固定假名；每平台 ≤128 条 `{假名, 分数, 最近打开时间}` |

## 8. 风险

- **大拆分与全屏视觉改动互相干扰**：353 的全屏验收未闭合前不开始 M4。
- **测试改造不足就重构**：M1 未完成行为测试替换前，不迁移 `.inc`。
- **抖音迁移丢数据**：固定 / 黑名单需要重建，发布说明里写明。
- **私有 ABI 随 App 更新失效**：`capability-report` + 设置页状态让失效可见；不放宽 fail-closed。

## 附录 A：上一轮（基于 `main`）审查条目在当前代码中的状态

| 条目 | 当前代码 |
| --- | --- |
| R-01 常用计数未持久化 | 常用排序已按约束禁用；本计划按“App 内打开”重新设计（2.1） |
| R-02 原生顺序只在启动时采样 | 已解决：清单在前台激活、重连、未读事件时刷新（待真机确认延迟） |
| R-04 新会话临时 handle 导致固定丢失 | QQ / 微信已改为假名固定；抖音随 M5 解决 |
| R-05 不支持版本时 Dock 永久灰 | 仍成立，见 2.1 Dock 状态 |
| R-06 无系统版本门控 | 已解决：`control` 与 `MFRuntimeSupport` 精确限定 17.1.1 |
| R-07 弹幕缺少控制 | 仍成立，见 2.2 |
| R-08 正文进入第三方进程 | 仍成立，2.2 以单行载荷 + 资格过滤缓解 |
| R-09 设置页工程术语 | 已大幅清理，仍为平铺结构，见 2.4 |
| R-10 昵称 / 原始 ID 落盘 | QQ / 微信已假名化；抖音仍明文，见 2.6 |
| R-11 D1 诊断在生产包 | 已删除 |
| R-12～R-14 ABI 样板、手势、libSandy 等重复 | libSandy 与常量已在阶段 0 合并；ABI getter / hook、手势断言仍重复（M1） |
| R-16 / R-17 Service 上帝类、报告驱动状态 | Service 已拆成 `.inc` + Router / Worker，但仍是“一类两角”（M4） |
| R-19 1Hz 心跳 | 已删除（“不产生闲置心跳”）；相机同步 IPC 是新的热点（2.3） |
| R-20 生产内诊断代码 | `MFNormalAppLaunchObserver` 等已删除 |
| R-21 grep 测试 | 仍成立（约 111 个文本检查脚本），见第 4 节 |
