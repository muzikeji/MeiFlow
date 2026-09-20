# 2026-09-18 当前源码架构、重复逻辑与业务偏差审计

> 本页冻结在 338 ownership 完成时；339 回归与修复结论见 [`AUDIT-2026-09-19-OFFLINE-STABILIZATION.md`](AUDIT-2026-09-19-OFFLINE-STABILIZATION.md)，当前 340 横屏 cold/Mini 增量见 [`AUDIT-2026-09-19-LANDSCAPE-COLD-MINI.md`](AUDIT-2026-09-19-LANDSCAPE-COLD-MINI.md)。其中关于 source list 的例子是历史快照；截至当前工作树，QQ route probe 中只有 `MFQQRemoteNotificationRoutePassiveProbe` 有 Runtime caller 并参与 readiness，`MFQQHighLevelRouteMetadataProbe`/`MFQQHighLevelRoutePassiveProbe` 虽进入 Makefile 但没有当前非测试 caller。当前综合结论见 [`AUDIT-2026-09-20-CURRENT-CODE.md`](AUDIT-2026-09-20-CURRENT-CODE.md)。

本文以当前工作树 `HEAD=5ac5905` 和生产接线为对象。依据是 `control`、`Makefile`、两个 filter plist、`Tweak.xm:%ctor` 以及被 Makefile 编译的调用链；目录中存在但未进入生产 target 的旧实现、历史验证文件和旧包不作为当前行为证据。

本次审计后的实现候选为 `0.8.8-338`。本页同时记录源码、离线测试、包构建和设备边界；没有把设备未安装或旧包日志升级为当前真机通过。

## 当前生产拓扑

### 编译和注入边界

`Makefile` 的主 target 是 RootHide `MeiFlow` tweak，编译目标为 `iphone:clang:latest:17.1`、架构 `arm64e`；运行时由 `Runtime/MFRuntimeSupport.m` 精确接受 iOS `17.1.1`。主 target 显式分组编译 Runtime、Barrage、QuickReply、SmallWindow、`Tweak.xm` 和 factory-reset 实现；`Service/*.inc` 不是独立对象，而是由 `MFSmallWindowService.m` 包含进同一编译单元。`MeiFlowCamera` 是另一个 target，只有 `mediaserverd` filter，复用相机状态、Runtime support 和 IPC core，不启动 UIKit 或 SmallWindow。

主 filter 注入 SpringBoard、Preferences、UIKit、QQ 通知服务和微信通知扩展；相机 filter 只注入 `mediaserverd`。因此“文件在目录中”不能推出“会在设备上运行”：生产编译由 Makefile 决定，进程分派由 `%ctor` 决定，RootHide/私有 ABI/设备行为还需要同候选真机证据。

### `%ctor` 的实际顺序

```text
Tweak.xm:%ctor
 ├─ 精确 iOS 17.1.1 gate + factory-reset preparation
 ├─ QQ/微信 notification extension：安装 exact identity probe 后立即返回
 ├─ com.apple.Preferences：只安装设置图标 hook 后返回
 ├─ 其他非 SpringBoard、UIKit .app：
 │    ├─ Scene publisher + lifecycle diagnostics + keyboard client
 │    ├─ Barrage client（非 com.apple bundle）
 │    └─ 微信/QQ/抖音：各自 QuickReply runtime
 └─ SpringBoard：
      ├─ 相机状态、Barrage server、三平台 QuickReply transport、Dock、Keyboard、诊断和系统 hook
      ├─ 约 2 秒后启动 SmallWindow root，并绑定 native application router
      └─ 写系统 presentation snapshot
```

Preferences 在通用 UIKit admission 之前直接进入设置图标窄分支并返回，不再启动 Scene/Lifecycle/Keyboard/Barrage client。通用 SmallWindow 的真实 App Scene 合同不依赖 Preferences 进程；这样设置页只承担设置图标职责，避免无关 observer 和诊断噪声。

`%ctor` 现在先启动 Scene publisher，再启动 Barrage client；Barrage client 不再拥有 Scene publisher 的启动责任。SpringBoard diagnostics 由 `installHooksIfNeeded` 表达两阶段、可重试的 hook 安装：第一次安装当前可用 hook，延迟阶段绑定 router 后再次尝试剩余 hook；`setNativeRouter` 只负责绑定 router，`installed[]` guard 负责幂等。

### IPC 和状态所有权

Runtime、Scene、Keyboard、Barrage、Camera 使用 `Runtime/MFInterprocessBridgeCore.m` 建立的同一个 CFMessagePort `com.xcode.meiflow.ipc`，由 message ID 和状态字段分域；Darwin notification 只是唤醒/表示状态可能变化，不承载可靠 payload。QuickReply 另有 QQ、微信、抖音三组独立 transport、generation、nonce、revision 和 pending command。

```text
第三方 App / notification extension / mediaserverd
          │  property-list-safe payload
          ▼
  com.xcode.meiflow.ipc（Runtime/Barrage/Scene/Keyboard/Camera 分域）
          │
          ▼
  SpringBoard server / SmallWindow root / platform transport

微信、QQ、抖音主进程 ── 各自 QuickReply endpoint ── Dock coordinator / Store
```

SmallWindow Router 跨 bundle 持有 typed Worker、Registry、角色计划、全局队列、retained tasks 和 generation；Worker 绑定一个 bundle 的 Context、Coordinator、Presenter、Execution 和 Workspace 事务；Service 只保留 façade/跨边界协调。旧 `workersByBundle` 下标由无存储 `MFSmallWindowFacadeLookup` 派生，Router 不再保存 `legacyWorkersByBundle` 第二份 map。Registry 的实际字典键是 `recordsByBundle[bundleIdentifier]`，所以同一 App 当前只能有一个浮动 Session 记录；Lightweight、Mini、EdgeHidden 各最多一个，三者可共存，WorkspaceFull retained 不占浮动槽位。Scene、handle、process、owner、Surface readiness、视觉状态和业务会话到达仍是不同事实，不能由一个 `ready` Boolean 替代。

## 当前功能合同

| 模块 | 实际实现 | 当前产品边界 |
| --- | --- | --- |
| SmallWindow | SpringBoard 管理真实 App Scene/remote Surface；Launcher、通知和系统原生跨 App 请求进入 Root/worker/open transaction/owner handoff | 同一 bundle 单一浮动记录；没有多 Scene/多账号并存合同 |
| QuickReply/Dock | 微信、QQ、抖音各自读取 inventory、identity、unread、头像和 native route，共享值模型、transport 外壳和 Dock 投影 | 微信/QQ 是 live-v2；抖音是 current-prefix/final-full + legacy Store；抖音极速版没有 QuickReply |
| Notification | QQ/微信 extension 只做精确 identity probe；主 App 生成 key material；SpringBoard 通过 challenge、revision、generation 和 ACK 进入 native activation | identity 命中、原生调用发起、目标页面 settle 是三个阶段，不能合并 |
| Barrage | 通知经通用 IPC 到当前 App 进程，使用已有全屏横屏 host window 渲染单行文本 | 资格、方向或 host geometry 失效时清理；无 host 时视觉清理但保留队列最多 3 秒，随后丢弃 |
| Camera | `MeiFlowCamera` 在 `mediaserverd` 读取 SpringBoard 发布的当前相机范围 | 文件存在、旧缓存或历史日志不代表当前可用 |

当前代码已收敛的几项边界如下：微信 inventory 出现坏条目时，如果存在已确认 publication，会以 3 秒 retention 保留上一确认快照，同时把 activation 标为不可用，超时才 invalidate；抖音在完整 load 成功、计数对齐、分页 exhausted 且 `loadSessions` 已调用后，才把空字典视为 authoritative-empty 并清理 legacy publication；抖音 list/global 更新都有事件合并，full-load 失败后还有绑定 process generation 的最多 3 次指数退避；Barrage 只有在 host/eligibility 通过后才登记 recent event ID；QuickReply、Scene publisher 和 Barrage 现在共用结构化 host selection，多个 active key window/fallback 都 fail-closed；SmallWindow 的三处 exact identity/owner 入口已共用 typed validator/result。

## 重复逻辑和不应合并的边界

| 发现 | 当前证据 | 影响 | 建议 |
| --- | --- | --- | --- |
| UIKit client 启动责任重复 | `Tweak.xm:%ctor`、`MFForegroundBarrageClient.m` | **已解决**：Scene publisher 只有 `%ctor` 的生产启动路径；Barrage client 仍保留自身幂等 UI observer guard，但不再启动 publisher | 继续保留各模块 guard 作为防线，不再把 guard 当作 ownership |
| Preferences 通用 client 过启动 | 原先 `%ctor` 先走 Scene/Lifecycle/Keyboard，再安装 Settings hook | **已解决**：Preferences 在 generic admission 之前直接进入设置图标窄分支并返回 | 若未来要让 Preferences 成为通用小窗目标，必须另建显式 admission 合同，不复用设置进程窄分支 |
| SpringBoard diagnostics 是两阶段安装 | `Tweak.xm` 的早期/延迟调用；`MFExternalApplicationDiagnostics.m` 的 `installed[]` | **部分解决**：API 已改为 `installHooksIfNeeded` + `setNativeRouter`，两次安装明确是同一可重试阶段而非两个服务；两阶段行为本身仍存在 |
| 微信身份读取重复 | 原先由 `MFWeChatLiveDisplayProducer.m` 与 `MFWeChatSourceRelativeRouter.m` 分别读取 `GetContact`/`m_nsUsrName` | **已解决**：`MFWeChatIdentityReader.h` 统一无副作用读取和 shape 校验；producer/route 状态仍隔离。单次 chat-controller helper 仍可能重复一次 signature introspection，但不再有跨模块分叉 | 后续可消除该微重复，不合并 producer、inventory、route 状态 |
| SmallWindow 的 exact identity/generation/owner 校验分散 | `Service/*.inc` 的 RoleContracts、ExternalHandoff、NativeApplication close 等 | **部分解决**：`MFSmallWindowIdentityValidator` 提供 typed value/result 和标准失败原因，并已接入三处；各阶段额外的 registry/surface/presenter/owner 条件仍然分散且有意保留 | 继续把纯值比较迁移到 validator；不要合并不同阶段业务状态 |
| 热/冷启动的 orientation/display-basis 计算分散 | `OpenPipeline.inc`、`BootstrapHandoff.inc`、`ColdBootstrapHandoff.inc` 和 Geometry 目录 | fallback/unknown 分支差异会造成同一请求选路不同 | 抽纯 `resolveTargetAspect/displayBasis`，先用值测试锁定现状 |
| 多 Scene host 选择规则不一致 | 原先 QuickReply、Scene publisher、Barrage 各自枚举窗口 | **部分解决**：三者现在共享结构化 `MFSceneHostSelectionResult`，统一唯一 key/fallback 和 fail-closed；完整设备矩阵仍未执行 |
| 大型编译单元掩盖真实边界 | `MFPlatformQuickReplyRuntime.m` 仍承载 hook/ABI/session pipeline；`MFSmallWindowShellPresenter.m` 仍承载 UIKit mutation；Service `.inc` 仍组成 façade 事务 | **已完成本轮强制拆分**：HookCoordinator、Shell geometry/input/surface probes、Router typed root registry、WorkerExecution local contract、FacadeLookup 和 typed lock witness 均独立编译并由 source tests/Makefile 约束；可变状态仍留在唯一 owner，避免假 category/状态复制 | 后续只在有维护收益和设备证据时继续拆私有 ABI/Scene mutation；不要统一平台 ABI 或不同阶段状态机 |
| 生产与休眠实现并存 | `QuickReply/MFQuickReplyTransport.m` 仍不在主 Makefile；但 `MFQQHighLevelRouteMetadataProbe.m`、`MFQQHighLevelRoutePassiveProbe.m`、`MFQQRemoteNotificationRoutePassiveProbe.m` 已在当前 Makefile | 维护者可能按文件名把仍在生产的 QQ route probe 当成休眠，或修改真正未接线的旧 transport | 按当前 Makefile 分组记录，README 明确 current/retired 两类；不要仅按 `PassiveProbe`/`MetadataProbe` 文件名推断可达 |

这些重复中，能安全共享的是无副作用的值策略、identity/generation/expiry validator 和 host selection result；不能共享的是 QQ/微信/抖音私有 ABI、native route、live-v2 与 legacy Store、以及 SmallWindow 不同 owner 阶段的可变状态。

`MFSceneHostSelectionResult.sceneIdentity/windowIdentity` 当前优先服务同一进程内的选择、诊断和 fail-closed 决策；测试 fixture 与旧 UIKit surface 兼容时使用对象生命周期内稳定的 pointer identity，并不等同于跨进程或跨重启的持久 Scene session ID。持久身份仍由各自的 SmallWindow/IPC 合同单独负责。

## 本轮剩余项完成度

按本页列出的 7 类问题核对：

| 状态 | 数量 | 项目 |
| --- | ---: | --- |
| 已解决 | 7 | Preferences 过启动、UIKit Scene publisher ownership、微信 identity 读取分叉、HookCoordinator、Shell DTO/probe、Router/Worker/Facade ownership、typed lock witness |
| 部分解决 | 3 | diagnostics 两阶段行为仍需两次尝试、SmallWindow validator 的阶段性迁移、SceneHost 设备验证/持久 identity |
| 未完成的强制项 | 0 | 本轮要求的源码/构建/离线验证项已完成；设备私有 ABI/E2E 是独立证据层，不伪称已完成 |

这里的“部分解决”表示代码边界已经收敛，但仍有明确的验证或阶段性迁移工作；不能把它升级写成完整设备通过。大型编译单元本轮已经按状态合同完成 Router/Worker/Facade 拆分；剩余大单元是有意保留的私有 ABI/UIKit mutation/跨边界协调 owner。

## 仍然偏离实际业务或需要明确取舍的地方

1. **多账号和多 Scene 尚未建模。** `processGeneration` 只是进程代际，不能冒充账号代际；`recordsByBundle` 也不能表达同一 App 的多 Scene。若业务要求账号切换或同 App 并行 Scene，必须把 key 和所有 request/handle/route/cleanup identity 升级为可验证的 tuple（至少 bundle+scene+account-generation），不能只改一张字典。
2. **Preferences 已改为设置图标窄分支。** 当前不再启动通用 Scene/Lifecycle/Keyboard/Barrage client；若产品以后需要把 Settings 作为通用小窗目标，应另建 admission 合同。
3. **Barrage 是有意的短时 fail-drop。** 资格撤销、竖屏、窗口替换或 geometry invalidation 会清空当前视觉和队列；暂时没有 host 时保留队列 3 秒并重试。若业务期望旋转后继续显示，应把它改成明确的 TTL/重新准入合同，并新增设备验证，不应只放宽 `cancelAndClear`。
4. **抖音 full-load 的代码恢复已补齐，设备恢复仍未验证。** 当前 full-load 失败后最多 3 次、绑定 process generation 的指数退避；成功 full commit 才清除 retry state，authoritative-empty 仍需要完整成功证据。设备侧是否能在真实 App 私有 load failure 后按预期恢复，仍需 338 实机日志。
5. **当前修复包仍缺完整同候选设备矩阵。** 此前 dirty 334 包已安装并完成 SpringBoard reload，两个主动态库 UUID 与包内 UUID 一致，也采集到了 SpringBoard/QQ/WidgetRenderer 日志；当前本地没有 338 loaded identity 回执。host ambiguity、Barrage 旋转、SmallWindow Scene/Surface、QQ/微信/Douyin route/Back 和 Douyin failure retry 仍未按操作矩阵执行。

## 优化顺序

### P0：保持当前行为的结构收敛（已实施）

- `%ctor` 负责 Scene publisher 的唯一生产启动，Barrage client 保留自身幂等 UI observer，但不再启动 Scene publisher。
- Preferences 在通用 admission 之前直接安装设置图标 hook 并返回。
- diagnostics 使用 `installHooksIfNeeded`/`setNativeRouter` 表达两阶段责任。
- 抽取微信平台专属只读 identity reader。
- 抽取结构化 `MFSceneHostSelectionResult`，让 QuickReply、Scene publisher、Barrage 使用同一 ambiguity/fail-closed 规则。
- 抽取 `MFSmallWindowIdentityValidator`，让 exact token/generation/owner/phase 比较返回统一 typed result。

### P1：补业务恢复合同（代码已实施，设备待验证）

- 为抖音 full-load 失败增加 generation-bound、有界 backoff、成功/失败/authoritative-empty 三态回执；保留当前 prefix 与 final-full 的严格分层。
- 明确 Barrage 的“无 host 保留 3 秒、资格撤销立即清理”是否符合产品预期；若改变，先建立旋转、窗口替换、密集通知的设备矩阵。
- 如果产品确实需要多账号/多 Scene，先写身份和生命周期合同，再改 Registry、transport、Dock、notification lookup 和清理；不要从单 bundle 字典开始局部修补。

### P2：按 ownership 继续演进（338 已完成本轮边界）

当前已经拆出 Scene runtime probe、OwnerHandoff runtime probe、QuickReply value probe、HookCoordinator、Shell geometry/input DTO、SurfaceProbe、Router、WorkerExecution 和 FacadeLookup。后续如确有维护收益，只能在保留 original IMP、generation、Lease、Workspace owner 和回调顺序的前提下继续拆私有 ABI/UIKit mutation；不能把不同平台 ABI 或不同阶段状态机合成一个“通用”实现。

## 本次审计的证据标签

- 源码接线：`Makefile`、filter plist、`Tweak.xm:%ctor`、当前调用链。
- 已修复的旧风险：当前代码和对应 source tests 可见；不等于真机 ABI 已通过。
- 仍存在的结构/业务风险：上表和本节只根据当前源码推导，未宣称设备复现；私有 ABI/UIKit mutation 和多账号/多 Scene 合同仍是后续产品/设备工作。
- 设备：此前 334 包已安装/reload 并核对加载 UUID；当前本地仍缺 338 匹配的新 UUID 回执；完整操作矩阵仍未执行，证据在 `device-access/334-runtime-boundaries-20260918/`。
