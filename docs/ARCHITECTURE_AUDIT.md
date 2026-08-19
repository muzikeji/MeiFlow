# MeiFlow 架构审计与渐进式重构计划

审计日期：2026-08-18

审计分支：`codex/meiflow-stabilization-08859`

源码身份：`0.8.8` / runtime build `808` / report schema `68`

## 0. 结论摘要

MeiFlow 的真实形态不是传统 Layered App，而是一个按注入进程分流的 Theos tweak：

```text
Tweak.xm:%ctor
  ├─ SpringBoard
  │    ├─ Barrage server / Bulletin hooks
  │    ├─ QuickReply servers / Dock
  │    ├─ SmallWindow root router / lifecycle hooks
  │    └─ Keyboard carrier
  ├─ 普通第三方 UIKit App
  │    ├─ Barrage client
  │    └─ keyboard externalization client/hooks
  ├─ 精确微信进程
  │    └─ WeChat QuickReply probes/adapter/transport/connector
  └─ 精确 QQ / 抖音进程
       └─ observed platform adapter/transport/connector candidate
```

当前代码已经具有严格的私有 ABI 校验、generation 门、SurfaceLease、Registry、
transaction 和 fail-closed 约束。主要问题不是“没有架构”，而是这些已经存在的边界仍被
一个 9,448 行的 `MFSmallWindowService` 集中编排，导致阅读和修改扩散过大；同时 QuickReply
曾反向依赖具体 SmallWindow Presenter，形成模块级编译环。

本轮采取 Hybrid 目标结构，不进行目录大搬迁：保留 `Barrage/`、`QuickReply/`、
`SmallWindow/` 三个 feature 根，只先消除一个确定的反向依赖、删除 7 个无调用 API，并同步
当前事实文档。涉及 SpringBoard 主线程持久化、通知身份扫描和大快照图片解码的性能风险，
均需要真机 signpost/Time Profiler 数据后再改，不以静态推测改变事务语义。

### 本轮结果

- 删除 7 个无调用、无注册、无动态入口的旧 C API，以及其唯一孤儿图片资源。
- 新增 `MFQuickSessionDockHosting`，QuickReply 不再 import 具体 SmallWindow Presenter。
- 修正 README / PROJECT / SmallWindow README 中已失真的 Parked、QQ 通知身份和进程拓扑。
- 本报告固化 Phase 1–6 的代码证据、问题分级、目标边界和后续迁移顺序。
- 本地 `tests/run.sh` 与隔离 Theos arm64e package build 作为离线验收；真机行为不在本轮
  冒充已验证。

---

# Phase 1 — Repository Discovery & Architecture Reconstruction

## 1. Project Overview

| 项目 | 当前事实 |
| --- | --- |
| 语言 | Objective-C / Objective-C++ Logos (`.m/.h/.xm`) + C (`.c/.h`) + shell |
| Framework | UIKit、Foundation、BulletinBoard 私有 API、Objective-C runtime、CommonCrypto |
| 构建系统 | Theos / RootHide package scheme |
| 包管理 | Debian control metadata；无应用层依赖管理器 |
| 目标 | iOS 17.1.1 精确门、arm64e、deployment target 17.1 |
| 产品形态 | 注入 SpringBoard 与 UIKit App 的 tweak + PreferenceLoader bundle |
| 测试 | Foundation/C 可执行单测 + shell source guards；统一入口 `tests/run.sh` |
| CI/CD | 仓库内无 CI 配置；本地 `build.sh` 负责隔离构建 |
| DB / Migration | 无数据库、ORM、Migration |
| Docker / 服务端 | 无 |

审计基线共有 219 个 Git tracked 文件。代码规模扫描结果：

| 区域 | tracked files | 行数 |
| --- | ---: | ---: |
| `Barrage/` | 13 | 2,608 |
| `QuickReply/` | 48 | 19,340 |
| `SmallWindow/` | 76 | 40,643 |
| `prefs/` | 13 | 965 |
| `tests/` | 50 | 13,888 |
| `docs/` | 4 | 1,806 |
| 源码/头文件合计（含未编译诊断） | — | 63,313 |

`.theos/`、`packages/`、`.DS_Store`、`device-access/` 均被 `.gitignore` 排除；它们不是
架构事实或源码输入。

## 2. Repository Structure

```text
MeiFlow/
  Tweak.xm                         唯一 Logos 组合入口与进程角色分流
  MFRuntimeSupport.*               iOS 17.1.1 fail-closed 运行门
  MFVersion.h                      runtime build/report schema
  Makefile / build.sh / control    构建、隔离打包、Debian metadata
  MeiFlow.plist                    SpringBoard + UIKit 注入过滤
  Barrage/                         通知短生命周期传输与前台弹道 UI
  QuickReply/                      会话注册、持久值、IPC、Dock、平台适配
  SmallWindow/                     Scene/owner/surface/输入/窗口状态机
  prefs/                           PreferenceLoader 设置 bundle
  layout/                          libSandy profile、设置入口、资源
  tests/                           单元测试与 source guard
  tools/                           未进入产品清单的人工运行时探针
  docs/                            当前事实、约束、开发状态、踩坑档案
```

## 3. Runtime Entry Points

唯一进程构造入口是 `Tweak.xm:%ctor`。执行顺序为：

```text
动态库加载
  -> MFMeiFlowCurrentOperatingSystemIsSupported
  -> 按 NSBundle.mainBundle.bundleIdentifier 分流
```

### SpringBoard

`Tweak.xm:%ctor` 调用：

1. `MFBridgeTransport.startServer`
2. `MFQuickReplyTransport.startSpringBoardServer`
3. `MFQuickSessionDockCoordinator.start`
4. `MFKeyboardCarrierController.start`
5. 初始化 `BBServer`、`SBNotificationBannerDestination` 与键盘 host hooks
6. `MFNormalAppLaunchObserver.start`
7. 主队列延迟 2 秒调用 `MFSmallWindowService.start`

### 普通第三方 UIKit App

`MFShouldStartForegroundClient` 排除 Apple bundle 与 appex，然后启动：

- `MFForegroundBarrageClient.start`
- `MFBridgeTransport.startKeyboardExternalizationClientForBundleIdentifier`
- `UITextEffectsWindow` / `UIWindowScene` / `_UIRemoteKeyboards` hooks

### 精确平台 App

- 微信：`MFWeChatQuickReplyProbe.start` 再编排 transport、PassiveNavigation、
  SessionInventory、UnreadEvent 和 `MFWeChatConversationAdapter`。
- QQ / 抖音：`MFObservedPlatformQuickReplyProbe.start` 建立精确 build adapter 与
  `MFPlatformQuickReplyTransport` client。

### 设置入口

PreferenceLoader 从 `layout/Library/PreferenceLoader/Preferences/MeiFlowPrefs.plist` 打开
`MFRootListController`；`prefs/Makefile` 单独编译设置控制器以及 QuickReply preference/store
值层。

## 4. Main Business Capabilities

| 能力 | 实际入口 | 核心实现 | 输出 |
| --- | --- | --- | --- |
| 通知弹幕 | `BBServer publishBulletin:destinations:` | `MFBridgeTransport`、`MFForegroundBarrageClient`、`MFBarrageController` | 前台 App 既有 window 内不可交互弹道 |
| 真 App 小窗 | Launcher/通知/全屏缩回/状态球 | `MFSmallWindowService`、Registry、Coordinator、Provider、Presenter | Interactive + Mounted 实时 App shell |
| 通知下拉小窗 | `SBNotificationBannerDestination` stage transition | `MFNotificationSmallWindowController` | 对应 bundle 的 Lightweight；精确身份可附带 opaque handle |
| 微信会话 Dock | 微信 native 观察与 inventory | WeChat Adapter/Transport/Store/Dock/Connector | 头像 Dock、稳定 handle、ACK 驱动切换 |
| QQ/抖音 Dock 候选 | 平台 list/page hooks | ObservedPlatform probe + Platform transport/store | 平台隔离的快照与激活候选 |
| 下沉键盘 | App keyboard hooks + SpringBoard host hook | `MFBridgeTransport` + `MFKeyboardCarrierController` | 与 App shell 平级的非 key carrier |
| 设置 | PreferenceLoader | `prefs/` + CFPreferences | 功能、几何、Dock 偏好 |
| 诊断 | lifecycle hooks / report events / 设置按钮 | `MFSmallWindowReportStore`、观察器、人工 probes | 有界 plist 报告与日志 |

## 5. Infrastructure Components

| 基础设施 | 实现与位置 |
| --- | --- |
| IPC | `MFBridgeTransport` 的 `com.xcode.meiflow.ipc`；QuickReply 的 `com.xcode.meiflow.quickreply.ipc` |
| 唤醒 | Darwin notifications；消息本体仍经 CFMessagePort 拉取/请求 |
| 权限 | `layout/Library/libSandy/*.plist` + 运行时 `libSandy_applyProfile` |
| 持久偏好 | CFPreferences domain `com.xcode.meiflow` |
| 持久会话值 | `MFQuickReplySpringBoardStore` 的受保护 binary plist |
| 生产报告 | `MFSmallWindowReportStore` 的 current/history atomic plist |
| 加密摘要 | CommonCrypto HMAC-SHA256；仅诊断 scope/稳定匿名 token |
| 调度 | main dispatch queue、有限 serial queues、Darwin callbacks、NSTimer |
| 私有系统边界 | SpringBoard Scene/Workspace/Task/gesture/lock ABI，均做 runtime contract gate |

## 6. External Dependencies

- firmware `>= 17.1.1 && < 17.1.2`
- MobileSubstrate / Logos runtime
- `com.opa334.libsandy`
- PreferenceLoader
- SpringBoard/UIKit/BulletinBoard 私有类与 selector
- 精确支持的微信、QQ、抖音版本 ABI

仓库没有独立后端、WebSocket、socket、数据库、Redis、MQ 或 CoreData。83新增的唯一HTTP边界位于QQ/抖音App进程：只下载App会话模型已经提供的HTTPS头像，限制为单host 4连接、单响应1MiB、2xx image MIME，并归一化到Store的32KiB头像上限；身份、通知正文和消息不经网络发送。

## 7. Current Architecture

当前是 feature roots + process composition + state-machine internals 的 Hybrid 架构：

```text
Tweak composition root
  -> feature entry/adapters
  -> process-local or SpringBoard coordinators
  -> explicit value/state contracts
  -> private ABI / IPC / filesystem infrastructure
```

它没有统一 Controller/Service/Repository 分层，也不需要强行套用。Barrage 是相对内聚的
pipeline；QuickReply 是跨进程 feature；SmallWindow 是由根路由协调多个状态机和系统 owner
的 orchestration subsystem。

## 8. Core Execution Paths

### Barrage

```text
BBServer hook
  -> MFNotificationEvent
  -> MFBridgeTransport bounded event buffer
  -> Darwin wakeup
  -> foreground App CFMessagePort fetch
  -> MFForegroundBarrageClient eligibility
  -> MFBarrageController overlay
```

### SmallWindow open

```text
Launcher / notification / shrink request
  -> MFSmallWindowService root router
  -> MFSmallWindowSessionRegistry selection/admission
  -> per-bundle worker + MFSmallWindowSessionContext
  -> MFSmallWindowOpenTransaction / SurfaceLease
  -> MFSceneSessionProviderIOS17
  -> MFSmallWindowCoordinator
  -> MFFlymeWindowShellPresenter
  -> live-surface readiness
  -> Registry + lease stable commit
```

### WeChat QuickReply

```text
WeChat exact process
  -> passive navigation + inventory + unread probes
  -> MFWeChatConversationAdapter / in-process registry
  -> authenticated MFQuickReplyTransport
  -> SpringBoard store + snapshot
  -> Dock projection
  -> opaque handle activation
  -> existing-surface connector
  -> settled ACK
```

### QQ / Douyin QuickReply candidate

```text
exact platform list/page hook
  -> MFObservedPlatformQuickReplyProbe
  -> platform-isolated publish/rebind
  -> MFPlatformQuickReplyTransport + per-platform Store
  -> shared Dock host/value UI
  -> platform activation + settled ACK/fail-closed
```

### Notification exact conversation

```text
banner stage transition
  -> lock + preference + installed-App admission
  -> WeChat/QQ bounded object graph OR Douyin threadIdentifier
  -> unique opaque handle or nil
  -> ordinary Lightweight stable commit
  -> current-generation activation retry
  -> ACK success or retain ordinary App Lightweight
```

## 9. Areas Requiring Deeper Analysis

- `MFSmallWindowService` 中 router 与 worker 职责仍共居一个实现文件。
- QuickReply Store 的同步持久化是否阻塞 SpringBoard main run loop。
- QQ 通知对象图对大 Store 的重复排序/扫描成本。
- Dock 对完整 snapshot 逐项同步图片解码的峰值成本。
- QQ/抖音当前候选仍需目标设备 ABI/settled 证据。

---

# Phase 2 — Module Boundaries, Dependency Graph & Feature Cohesion

## 1. Module Map

| 模块 | 实际职责 | 主要入口 | 主要依赖 | 被谁依赖 | 风险 |
| --- | --- | --- | --- | --- | --- |
| Root/Tweak | 进程分流、hook 组合 | `%ctor` | 三个 features、UIKit/BulletinBoard | runtime | 入口逻辑含较多键盘辅助代码 |
| Barrage | 通知短生命周期 pipeline | BBServer / App client | Foundation/UIKit/CFMessagePort | Tweak、键盘/诊断复用 Bridge | Bridge 同时承载键盘与诊断，名称已小于职责 |
| QuickReply Core | value registry、store、preferences、projection | transport snapshots | Foundation/CFMessagePort/libSandy | WeChat/platform adapters、prefs、SmallWindow | feature 根目录较平，平台代码混排 |
| WeChat Adapter | 精确 ABI 观察、rebind、activation | `MFWeChatQuickReplyProbe.start` | QuickReply Core、WeChat private ABI | Tweak | 多个阶段探针，认知成本高但边界严格 |
| Platform Adapter | QQ/抖音精确 ABI 候选 | `MFObservedPlatformQuickReplyProbe.start` | Platform transport、UIKit/runtime | Tweak | 1,895 行单文件承载两平台 |
| Dock UI | value projection 与头像 UI | Coordinator + DockView | QuickReply transport/preferences | SmallWindow Presenter host | 本轮前存在反向具体依赖 |
| SmallWindow Router | 跨 bundle 串行事务 | `MFSmallWindowService.sharedService` | 26 个内部/跨 feature imports | 所有小窗入口 | 9,448 行、高耦合中心 |
| SmallWindow State | Registry/Context/OpenTransaction/Lease | Router | Foundation/C | Router/Coordinator | 边界明确、测试覆盖好 |
| Scene Infrastructure | Provider/TaskBridge/Workspace observers | Router/Coordinator | private SpringBoard ABI | SmallWindow | ABI 风险高，不能泛化抽象 |
| Presentation/Input | Presenter/Launcher/Carrier/Gestures | Router/Coordinator | UIKit/QuickReply host contract | SmallWindow | 文件较大、真机敏感 |
| Diagnostics | ReportStore/observers/frozen probes | lifecycle events | filesystem/runtime | development flow | 当前与业务源码同目录，需按状态冻结 |
| Prefs | 设置 UI | PreferenceLoader | QuickReply values/CFPreferences | user | 独立 bundle，边界合理 |

## 2. Dependency Graph

审计时最重要的模块关系：

```text
Tweak
  -> Barrage
  -> QuickReply
  -> SmallWindow

SmallWindow
  -> QuickReply transport/store/value UI contracts

QuickReply Coordinator  --审计前--> concrete SmallWindow Presenter
SmallWindow Presenter   -----------> QuickReply DockView/Snapshot
```

最后两条形成 `QuickReply ↔ SmallWindow` 的模块级编译环。本轮改为：

```text
QuickReply owns MFQuickSessionDockHosting
  <- SmallWindow Presenter implements protocol
  <- QuickReply Coordinator holds weak id<MFQuickSessionDockHosting>
```

现在 QuickReply 不再 import `SmallWindow/MFFlymeWindowShellPresenter.h`；依赖方向收敛为
SmallWindow 使用 QuickReply 提供的 Dock contract。

## 3. Core Feature Call Chains

核心链见 Phase 1 第 8 节。所有结论都由以下真实方法交叉确认：

- `Tweak.xm:%ctor`
- `MFBridgeTransport.startServer/publishEventDictionary/startClient...`
- `MFSmallWindowService.start/routeOpenBundleIdentifier/performOpenBundleIdentifier`
- `MFSmallWindowSessionRegistry.selectionPlanForBundleIdentifier`
- `MFSceneSessionProviderIOS17.prepareSessionForRequest`
- `MFSmallWindowCoordinator.openRequest`
- `MFQuickReplyTransport.startSpringBoardServer/rebindClientRecords/enqueueActivation...`
- `MFPlatformQuickReplyTransport.handleSpringBoardMessageID/enqueueActivation...`
- `MFWeChatConversationAdapter.rebindEnumeratedConversationCandidates/activateOpaqueSessionHandle`

## 4. Feature Cohesion Analysis

| Feature | 涉及目录/模块 | 扩散 | 判断 |
| --- | --- | --- | --- |
| 弹幕布局/样式 | `Tweak.xm` config snapshot + `Barrage/` + prefs | Medium | 边界明确；配置读取仍在 root |
| SmallWindow owner/role 变更 | `SmallWindowService` + Registry + Coordinator + Provider + Presenter + tests/docs | Critical | 状态层合理，但编排集中且文件过大 |
| 微信 QuickReply | `Tweak` + 多个 QuickReply probes/adapter/transport/store + Dock + SmallWindow host | High | 跨进程本质导致部分合理扩散 |
| QQ/抖音 QuickReply | Tweak + Observed probe + Platform transport/store + Dock + notification controller | High | 两平台共用一个大 adapter 文件，后续可按平台拆内部实现 |
| 通知下拉 | Tweak hook + notification controller + SmallWindow router + QuickReply identity | High | 产品本身跨两个 feature；opaque handle 边界合理 |
| 键盘外置 | Tweak hooks + Bridge + Carrier + Service reconciliation + prefs/tests | Critical | 多进程/多 Scene 本质复杂，禁止仅按目录移动 |
| 纯几何/状态规则 | 独立 C/Foundation files + focused tests | Low | 当前最佳内聚区域 |

## 5. High Coupling Areas

1. `MFSmallWindowService.m`：9,448 行、26 个内部 imports，同时拥有 root router、worker、
   lock recovery、report、workspace handoff、notification activation 和 close/open orchestration。
2. `MFSmallWindowSessionContext`：聚合约 70 个 per-bundle mutable fields，是当前 worker state bag；
   合理集中身份，但后续应按事务 owner 形成只读 snapshots，而非继续加字段。
3. `MFObservedPlatformQuickReplyProbe.m`：QQ 和抖音两套 runtime hook/identity/activation 共居。
4. `MFBridgeTransport.m`：Barrage port 还承担 foreground、keyboard、conversation diagnostic。
5. `MFNotificationSmallWindowController.m`：同时知道 lock、SmallWindow、WeChat Store、Platform
   transport 和通知对象图。

## 6. Circular Dependency Candidates

- **Confirmed / fixed**：QuickReply Coordinator -> concrete SmallWindow Presenter -> QuickReply
  Dock types。
- 没有发现 Objective-C import 层面的其他直接 A↔B 环。
- SmallWindow router/worker callbacks 构成运行时反馈链，但由 generation/context identity gate
  约束，不是编译循环，不能机械替换为 Event Bus。

## 7. Modules That Should Be Closer Together

- QQ-specific observation、identity 和 activation 逻辑应在设备合同闭合后从
  `MFObservedPlatformQuickReplyProbe.m` 收敛为一个 QQ 内部实现单元。
- Douyin-specific list model、identity 和 activation 同理。
- `MFSmallWindowService` 内的 root-only queue/selection methods 应最终形成一个 root router
  实现文件；worker-only open/close methods形成 worker lifecycle 文件，但仍共享现有 class/API。

## 8. Modules That Should Be Separated

- QuickReply UI coordinator 不应依赖具体 SmallWindow class；本轮已由 host protocol 分离。
- 冻结的 ABI/getter diagnostic probes 在 D0.Q 关闭后应移入 `tools/diagnostics/` 或由 Git 历史
  保存；当前仍有审计价值，不在功能未闭合时删除。
- Report snapshot 构造可最终从 `MFSmallWindowService` 抽到无状态 builder；ReportStore I/O 已独立。

## 9. Current Architectural Friction

- 修改 SmallWindow 路由常需理解一个超大实现文件中的多套异步 generation。
- feature 目录平铺大量平台/阶段文件，首次阅读不易识别 production、diagnostic、value core。
- source-guard tests 对实现文本有较强耦合；能保护私有 ABI 方向，但会增加安全重构成本。
- 文档同时承载“当前事实”和大量版本证据，容易出现历史段落与当前段落矛盾。

---

# Phase 3 — Performance & Runtime Path Audit

## 1. Performance Summary

没有发现数据库、无限缓存或无界网络问题；也没有静态证据支持 P0。当前最高风险仍在
SpringBoard 主线程边界和完整会话 snapshot。以下 `Likely` 表示代码路径成立，但尚未取得
真机 wall-time/energy 数据。

## PERF-001 — QuickReply Store 同步持久化

- **代码位置**：`MFQuickReplySpringBoardStore.applyValues`、
  `mergeActivationCountsByOpaqueHandle`、`setUnreadStatesByOpaqueHandle`、`writeRecords`。
- **执行路径**：QuickReply/Platform CFMessagePort server callback -> Store mutation -> binary plist
  serialization -> `NSDataWritingAtomic` -> chmod/no-backup/readback contract。
- **当前实现**：在 `@synchronized(self)` 内完成排序、序列化和文件写入。
- **为什么可能慢**：请求回调属于 SpringBoard 运行路径；原子写、文件属性和大 avatar batch
  可能阻塞 main run loop，同时延长 Store monitor 持有时间。
- **证据等级**：Likely。
- **影响**：大 inventory rebind、未读 batch、平台 publish 时出现 UI/输入抖动的风险。
- **优先级**：P1。
- **推荐方案**：先测量；若 p95 明显，再设计带 generation/CAS 的 off-main preparation，明确
  ACK 是“内存提交”还是“持久化提交”，不能无协议决策直接异步落盘。
- **修改风险**：高；可能破坏 handle 稳定性、ACK durable 语义或并发顺序。
- **测量**：对 1/100/500/1000/4096 records 增加 `os_signpost`，记录 validate、sort、serialize、
  atomic write、attributes、total；真机冷/热文件系统各跑 20 次。

## PERF-002 — QQ 通知对象图重复 Store 扫描

- **代码位置**：`MFNotificationSmallWindowController.handleBannerTransition...` ->
  `MFWeChatNotificationIdentityDiagnostic` matcher ->
  `MFPlatformQuickReplyTransport.opaqueHandleForNotificationIdentityCandidate`。
- **执行路径**：系统 banner stage -> 最多 64 节点/深度 6 的对象图 -> 每个候选重新调用
  `store.records` -> 排序/copy -> 线性匹配。
- **当前实现**：Store 安全上限为 4096；候选级调用会重复构造有序 records。
- **为什么可能慢**：最坏接近 candidates × (N log N + N)，且发生在 SpringBoard main。
- **证据等级**：Likely。
- **影响**：QQ 通知下拉响应延迟。
- **优先级**：P1。
- **推荐方案**：测量后，为一次对象图 probe 捕获一个 immutable identity index/snapshot；保持
  exact/unique/cross-platform fail-closed 语义，不缓存原始通知对象。
- **修改风险**：中；错误 index 会误路由会话。
- **测量**：构造 1/100/1000/4096 record store 与 8/32/64 candidate graph，记录 matcher
  次数、`store.records` 次数和总耗时。

## PERF-003 — Dock 完整 snapshot 同步图片解码

- **代码位置**：`MFQuickSessionDockCoordinator.consumeTransportSnapshot`。
- **执行路径**：transport notification(main) -> 遍历全部 items -> `UIImage imageWithData` -> 投影。
- **当前实现**：逐项验证并解码；安全计数上限 4096，传输另有 16 MiB aggregate avatar bound。
- **为什么可能慢**：完整 inventory 可达数百项，图片对象创建发生在主线程；一次 malformed
  item 还会使整个 projection fail visible。
- **证据等级**：Needs measurement。
- **影响**：App generation rebind 时短时 SpringBoard 卡顿/内存峰值。
- **优先级**：P1。
- **推荐方案**：先 signpost；若热点成立，将 immutable decode preparation 移到 serial utility
  queue，按 generation 丢弃迟到结果，最终一次主线程 commit。不能逐项渐进显示旧 generation。
- **修改风险**：中高；需保持 generation/rebindComplete 全量原子门。
- **测量**：真实 259 项 snapshot 与 16 MiB 上限合成样本，记录 decode total、peak RSS、main
  thread stall 和 generation replacement。

## PERF-004 — SmallWindow readiness/timeline 主线程轮询

- **代码位置**：`MFSmallWindowService.waitForSurfaceForCoordinator`（最多 160×50ms）、
  `sampleSurfaceTimelineForCoordinator`（最多 120×50ms，open commit 后立即停止）。
- **当前实现**：轮询有 generation/context gate；timeline 每 20 个样本合并报告写请求。
- **为什么可能慢**：每次读取 Scene/presentation/surface/shell diagnostics；打开失败时持续 6–8 秒。
- **证据等级**：Needs measurement。
- **影响**：异常设备 ABI 或慢启动时主线程工作放大。
- **优先级**：P2。
- **推荐方案**：保留现有 bounded gate，先统计每次 sample duration/成功 poll index；只有事件
  观察可覆盖同等身份/readiness 证据时才替换轮询。
- **修改风险**：高；提前停止可能 reveal 空 host。
- **测量**：signpost 每次 probe 与总 open timeline，区分 cold/hot/failed open。

## PERF-005 — Foreground freshness heartbeat

- **代码位置**：`MFForegroundBarrageClient` 1 秒 `NSTimer` -> `MFPublishForegroundState` ->
  serialized CFMessagePort send。
- **当前实现**：只有 active foreground scene 才发送；SpringBoard semantic equality 避免 freshness
  heartbeat 唤醒 Launcher observer。
- **为什么可能慢**：活跃第三方 App 全程每秒一次 IPC/serialization。
- **证据等级**：Needs measurement。
- **影响**：持续 CPU/energy，而非单次延迟。
- **优先级**：P2。
- **推荐方案**：先用 Energy Log 验证；若显著，再评估 lifecycle + 低频 lease refresh，不能直接
  删除，因为当前 freshness 最大年龄为 2 秒。
- **修改风险**：中；会使 Launcher 错判前台状态陈旧。

## 2. Database Risks

不适用：没有数据库、ORM、query、transaction 或 index。

## 3. Network Risks

CFMessagePort 请求均有 0.20 秒级超时或 fire-and-forget 边界；QuickReply activation 有4秒TTL与一次completion。83的头像下载是唯一远程路径：请求10秒、资源15秒超时，单host最多4连接，响应大于1MiB或非HTTPS/2xx/image MIME即丢弃；失败不重试、不阻断会话发布或激活。真机仍需关注首轮多头像并发的流量和解码成本，但它不形成业务轮询或导航依赖。

## 4. Cache Risks

- Barrage queue 40、recent IDs 128、TTL 3 秒，均有界。
- QuickReply records、avatar bytes、wire payload、history entries 均有安全上限。
- QQ/抖音头像任务数受会话上限约束，单host并发为4；完成后只保留归一化后的头像数据和App提供的URL字符串，失败任务从表中移除。
- lifecycle store 与 session registry 有容量边界。
- 没有发现无限增长缓存。

## 5. CPU / Memory Risks

Top 风险为 PERF-002、PERF-003 与诊断轮询。通知对象图自身限制为 64 nodes、depth 6、
container children 16；ReportStore current/history 分别限制 512 KiB/2 MiB/8 entries。

## 6. Concurrency Risks

- 大多数 UI/state transition 强制 main-thread，降低数据竞争但放大主线程阻塞风险。
- Transport 使用 `@synchronized` 与 serial queues；loader gate 明确禁止持锁进入 dyld/libSandy。
- ReportStore 使用独立 serial storage queue；普通 enqueue 不在 caller 执行 I/O。
- 所有主要 poll/timeout 都有 generation/context/pending request identity gate；未见无界 retry。

## 7. Performance Top 5

1. QuickReply Store 同步持久化（P1 / Likely）
2. QQ 通知对象图重复 Store 扫描（P1 / Likely）
3. Dock 完整 snapshot 主线程图片解码（P1 / Needs measurement）
4. SmallWindow readiness/timeline polling（P2 / Needs measurement）
5. 每秒 foreground heartbeat（P2 / Needs measurement）

## 8. Need Profiling Before Optimization

本轮不修改上述路径。任何优化必须记录 before/after 同一设备、同一 inventory、同一入口的
p50/p95/max 与行为合同；未测量前不得声称性能提升。

---

# Phase 4 — Code Governance, Legacy Detection & Deletion Candidates

## 1. Dead Code Candidates

### Safe to remove — 本轮已删除

以下符号在仓库中只有声明与定义，无调用、无测试调用、无 route/DI/notification/hook/config/
reflection/CLI 入口；它们是普通 C function，不存在 Objective-C selector 动态派发：

- `MFSectionIdentifierHasVerifiedCapture`
- `MFQuickReplyDockLoadPinnedHandle`
- `MFQuickReplyDockSavePinnedHandle`
- `MFQuickReplyDockLoadFrequentEnabled`
- `MFQuickReplyDockAddBlacklistedHandle`
- `MFSmallWindowPreferenceString`
- `MFMeiFlowBrandImage`

`prefs/Resources/MeiFlowBrand.png` 只可能由上述已删除 loader 读取；设置 Plist、控制器、
Makefile 与其余源码均无引用，但 Theos 会把它无条件复制进 Preference bundle，因此也已删除。

保留仍有调用的 WeChat compatibility wrappers：
`MFQuickReplyDockLoadBlacklistedHandles` 与 `MFQuickReplyDockRemoveBlacklistedHandle`。

### Likely removable / Freeze first

| 候选 | 事实 | 分类 |
| --- | --- | --- |
| `MFPlatformConversationABIDiagnosticProbe.*` | 不在 Makefile、不在 `%ctor`；source guard 与 DEVELOPMENT 明确保留审计 | FREEZE；D0.Q 关闭后移 tools 或删 |
| `MFPlatformConversationGetterDiagnosticProbe.*` | 同上；历史 76/77 ABI 证据源 | FREEZE；不要在当前平台开发未闭合时删 |
| `tools/MFWindowRuntimeProbe.m` | 不在产品构建清单 | VERIFY；确认人工调试是否仍需要 |
| `MFWeChatOneShotActivationProbe` | 编译并被 passive probe/Darwin arm 机制引用 | KEEP；不能按“诊断命名”静态删除 |

### Needs manual verification

- 所有通过 `NSClassFromString`/`NSSelectorFromString`/`MSHookMessageEx`/Logos 注册的私有 ABI 代码。
- 设置 action、Darwin notification callback、SpringBoard lifecycle hook。
- `MFNormalAppLaunchObserver`：当前设置中仍有只读采集按钮，不能删除。

## 2. Legacy Modules

- `manualCloseParked`、Presenter park/restore、Freeform、第三 App LRU、FrozenHidden sibling 等旧
  方向已从生产源码删除；只在历史证据文档中出现。
- 当前文档曾在 README/SmallWindow README 继续把 Parked 写成现行行为，本轮已修正。
- ABI/getter diagnostics 是冻结证据，不是生产模块；当前仍保留是明确决策，不应误判为运行时。

## 3. Duplicate Implementations

| Capability | Implementation A | Implementation B | 结论 |
| --- | --- | --- | --- |
| QuickReply IPC | `MFQuickReplyTransport` | `MFPlatformQuickReplyTransport` | KEEP separated；协议/state/store 隔离是产品边界，不合并成大 transport |
| 私有 object getter | 多个 feature-local typed helpers | 其他 probe helpers | LEAVE；每处 ABI/exception/argument contract 不同，泛化会弱化 fail-closed |
| Notification graph | `MFWeChatNotificationIdentityProbe` | controller 的 section/thread bounded getters | MERGE only when semantics equal；当前一个遍历值图，一个解析系统入口，不机械统一 |
| Dock ranking | `MFQuickReplyProjectTransportDockItems` | Coordinator | 已收敛；Coordinator 无第二 comparator |
| Store | WeChat + per-platform factories | 同一 `MFQuickReplySpringBoardStore` implementation | 已 canonical；文件/generation 分离 |

## 4. Over-engineered Areas

- `MFSceneSessionProviding`、`MFSmallWindowPresenting` 虽当前各只有一个生产实现，但分别是
  private infrastructure boundary 与测试 seam，KEEP。
- `MFConversationPlatformAdapter` 是跨平台 contract，尽管当前 protocol adoption 主要为微信，
  也有真实多平台方向，KEEP。
- 没有建议引入 DDD、Event Bus、Repository、Factory 或新 manager 层。

## 5. Wrong-direction Development

没有仍在 production wiring 中的已否定架构方向。74/76/77 diagnostics 已从 Makefile/ctor 退出；
70 已删除 Parked；当前 QQ/抖音 adapter 是 78–80 的显式候选，不能因未真机闭合而直接删除。

## 6. Dependency Cleanup

- `control` 中 firmware、mobilesubstrate、libsandy、PreferenceLoader 均有实际运行/打包用途。
- `Makefile` 的 UIKit、RootHide scheme、arm64e 与代码一致。
- 无第三方 package manifest、重复 library 或可安全删除的 package dependency。
- 链接器仍报告 Theos 侧 `-multiply_defined` obsolete 和 prefs `-undefined dynamic_lookup`
  deprecated；它们来自当前构建策略，不作为本轮业务代码清理。

## 7. Documentation Drift

| 文档 | 漂移 | 状态 | 本轮处理 |
| --- | --- | --- | --- |
| `README.md` | 同时宣称 5 秒 Parked 与其已删除 | MISLEADING | 改为即时 Scene 后台事务 |
| `SmallWindow/README.md` | 把 `manualCloseParked` 写成当前白条行为 | OUTDATED | 已修正 |
| `README.md` | QQ 仍按 thread 匹配，实际 80 为对象图 exact candidate | PARTIALLY_OUTDATED | 已修正 |
| `docs/PROJECT.md` | 入口拓扑遗漏 QQ/抖音，多个行号已漂移 | PARTIALLY_OUTDATED | 补拓扑并移除脆弱行号 |
| `docs/DEVELOPMENT.md` | 历史证据与当前任务共 789 行 | CORRECT but high-cost | 保留；后续按已验证/已否定归档 |
| `docs/PITFALLS.md` | 历史 Parked 段落明确标注当时版本/后续否定 | CORRECT | 保留证据 |

## 8. Removal Candidates Summary

- **REMOVE**：7 个已执行的 dead APIs。
- **FREEZE**：两个 platform diagnostic probe 及 source guards。
- **VERIFY**：manual `tools/MFWindowRuntimeProbe.m` 的当前使用者/用途。
- **KEEP**：所有动态 hooks、private ABI adapters、state enums/test seams。

---

# Phase 5 — Target Architecture & Refactoring Plan

## 1. Problem Table

| ID | 位置 | 问题 | 类型 | 严重度 | 收益 | 成本/风险 | 决策 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| ARCH-001 | `MFSmallWindowService.m` | 9,448 行、root/worker/report/recovery 共居 | ARCH/COHESION | High | 高 | 高 | DO_LATER |
| COUPLING-001 | Dock Coordinator/Presenter | QuickReply 反向依赖具体 SmallWindow class | COUPLING | Medium | 中 | 低 | DO_NOW / done |
| PERF-001 | QuickReply Store | SpringBoard 路径同步写盘且持 monitor | PERF | High | 可能高 | 高 | VERIFY_FIRST |
| PERF-002 | QQ notification match | candidate 级重复 records sort/scan | PERF | High | 中高 | 中 | VERIFY_FIRST |
| PERF-003 | Dock Coordinator | 完整 snapshot 主线程图片解码 | PERF | High | 中高 | 中高 | VERIFY_FIRST |
| DEAD-001 | 7 个 C APIs + 1 图片 | 无入口/引用的实现与孤儿资源 | DEAD_CODE | Low | 低但确定 | 低 | REMOVE / done |
| LEGACY-001 | platform diagnostics | 冻结源码位于 production feature 目录 | LEGACY | Medium | 认知收益 | 中 | FREEZE, DO_LATER |
| DUP-001 | 两套 QuickReply transports | loader/handshake 结构重复 | DUPLICATION | Medium | 不确定 | 高 | LEAVE_AS_IS |
| DOC-001 | README/SmallWindow README | Parked 与当前源码冲突 | DOC | High | 高 | 低 | DO_NOW / done |
| DOC-002 | README/PROJECT | QQ/抖音拓扑与身份入口漂移 | DOC | Medium | 中 | 低 | DO_NOW / done |
| DOC-003 | DEVELOPMENT/PITFALLS | 当前状态和长历史混排 | DOC | Medium | 中 | 中 | DO_LATER |
| COHESION-002 | ObservedPlatform probe | QQ/抖音 1,895 行共居 | COHESION | Medium | 中 | 中高/ABI | DO_LATER |

## 2. Current vs Target

### Current

```text
feature roots
  + SmallWindow mega-orchestrator
  + QuickReply concrete Presenter back-reference
  + production/frozen diagnostic files flat-mixed
```

### Target

```text
Tweak composition root
  -> Barrage feature
  -> QuickReply feature
       -> core value/transport contracts
       -> platform adapters (wechat / qq / douyin)
       -> Dock UI + MFQuickSessionDockHosting
  -> SmallWindow feature
       -> root router orchestration
       -> per-bundle worker lifecycle
       -> state/policy contracts
       -> Scene/Workspace infrastructure
       -> presentation/input
       -> diagnostics builder/store
```

目标仍是 Hybrid，不改变产品为多 framework、microservice、event-driven 或 DDD。

## 3. Module Boundaries

### Barrage

- Public：event transport、foreground eligibility、renderer。
- Allowed：Foundation/UIKit/CFMessagePort。
- Forbidden：SmallWindow owner、QuickReply identity、persistent message content。

### QuickReply

- Public：value snapshots、opaque handles、activation ACK、Dock host contract。
- Internal：native objects、platform identity、generation/nonce、private selectors。
- Allowed：platform adapters -> QuickReply Core；SmallWindow -> QuickReply public contracts。
- Forbidden：QuickReply Core/Coordinator -> concrete SmallWindow implementation。

### SmallWindow

- Public：bundle/request admission、typed presentation/session contracts。
- Internal：Scene/handle/process/presenter objects、router queues、surface lease。
- Allowed：notification入口传 opaque handle；Presenter implement Dock host protocol。
- Forbidden：raw username/message/native platform contact 进入 SessionContext/Request。

### Diagnostics

- Public：property-list-safe snapshots only。
- Forbidden：驱动业务状态、持久化正文/identity/private pointer、无限采样。

## 4. Feature Cohesion Rule

新增功能首先按业务能力定位：

- 新 App 会话适配：QuickReply/platform adapter，不改 SmallWindow Scene internals。
- 新小窗角色/owner 行为：SmallWindow router/state/provider/presenter 的明确边界，不写进 Dock。
- 新通知字段识别：notification identity boundary，输出只能是 opaque handle/nil。
- 新纯几何/排序：独立 C/Foundation policy + focused unit test。
- 新诊断：有界、只读、可退出；生产门关闭后移 tools/archive。

## 5. Progressive Migration

### Phase A — Safe Cleanup（本轮）

1. 删除 7 个 dead APIs 及其唯一孤儿图片资源。
2. 修正文档事实。
3. 冻结而不删除仍有审计价值的 probes。

### Phase B — Boundary Cleanup（本轮第一步）

1. QuickReply 定义 `MFQuickSessionDockHosting`。
2. Presenter 实现该 contract。
3. Coordinator 只持有 weak protocol host。

### Phase C — Service Consolidation（后续、逐提交）

1. 仅搬 root-only queue/selection private methods 到 `MFSmallWindowService+Router.m`；不改 selector、
   property、调用顺序。
2. 仅搬 worker open/close private methods 到 `MFSmallWindowService+WorkerLifecycle.m`。
3. 将 report dictionary 构造提取为无状态 builder；ReportStore 不变。
4. 每一步以完整 source guards、unit tests、arm64e build 和目标设备最小矩阵验收。

### Phase D — Platform Adapter Cohesion（D0.Q 设备合同闭合后）

1. 将 QQ 与 Douyin private static/helper/method regions 拆成内部实现文件。
2. 移走或删除冻结 diagnostics；Git tag/commit 保存历史证据。
3. 不合并三个平台 Store/generation/connector 状态。

### Phase E — Performance（仅测量确认后）

1. Store I/O signpost/benchmark。
2. QQ notification identity snapshot/index benchmark。
3. Dock decode generation-safe off-main prototype。
4. 同设备 before/after；无显著收益则 LEAVE_AS_IS。

## 6. Risk Assessment

| 改动 | 主要风险 | 控制方式 |
| --- | --- | --- |
| Dead API 删除 | 隐式外部 dlsym | 仅删 repo 内部 C API；无 exported integration 文档/调用/注册 |
| Dock host protocol | Objective-C protocol typing/ARC weak 行为 | 方法签名和 callback 完全不变；source guard + full build |
| 文档同步 | 把候选误写成已验证 | 明确“源码候选/离线/待真机” |
| Service 拆文件 | private method/link/初始化顺序 | 后续逐 category/implementation batch，不改 class/API |
| Store 异步化 | durable ACK/顺序改变 | VERIFY_FIRST，先定义协议语义 |

## 7. Verification Plan

### 本地/离线

```sh
sh tests/run.sh
git diff --check
plutil -lint <六个产品 plist>
sh build.sh
```

### 真机（本轮未执行）

- SpringBoard reload 与无 Safe Mode。
- Barrage 单条/突发/失活/横竖屏。
- SmallWindow cold/hot/双角色/close/reopen/lock/keyboard。
- WeChat Dock generation rebind 与连续 ACK。
- QQ/抖音 80 候选的精确 ABI、row、notification identity 与 settled。
- Time Profiler/Energy/signpost 性能矩阵。

本地通过只能证明 source/build contracts；不能证明 iOS 17.1.1 私有 ABI 或真实 surface/input E2E。

---

# Phase 6 — Controlled Refactoring Execution

## Batch 1 — COUPLING-001

- **问题**：QuickReply Coordinator import 具体 SmallWindow Presenter，形成 feature compile cycle。
- **修改**：新增 `QuickReply/MFQuickSessionDockHosting.h`；Presenter adopt；Coordinator 改为 weak
  `id<MFQuickSessionDockHosting>`。
- **行为变化**：无。selection/pin/blacklist callbacks、snapshot apply、main-thread dispatch 和
  attach/detach identity 全部保持。
- **验证**：QuickReply integration/source tests 与 arm64e package build 通过。

## Batch 2 — DEAD-001

- **问题**：7 个内部 C APIs 无任何调用或注册入口；其中旧 brand loader 对应的图片也无其他引用。
- **修改**：从 headers/implementations 删除对应声明与定义，并删除孤儿图片资源。
- **行为变化**：无；live compatibility wrappers 保留。
- **验证**：全仓符号搜索应为零；完整 tests/build 见最终交付结果。

## Batch 3 — DOC-001 / DOC-002

- **问题**：当前文档仍描述已删除 Parked，或遗漏 QQ/抖音真实入口。
- **修改**：同步 README、PROJECT、SmallWindow README；增加本审计报告。
- **行为变化**：无。
- **验证**：链接/文本搜索、`git diff --check`、完整测试与构建。

## Remaining Work

- `ARCH-001`、`PERF-001/002/003` 不在缺少设备/测量证据时实施。
- D0.Q 候选仍需现有 DEVELOPMENT 定义的目标设备单变量验收。
- 本轮不 commit、不 push、不安装设备包；是否形成独立提交由维护者决定。
