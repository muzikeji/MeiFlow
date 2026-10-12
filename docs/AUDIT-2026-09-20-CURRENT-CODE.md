# 2026-09-20 当前代码架构、重复逻辑与业务偏差审计

> 历史快照：正文“当前工作树”只指 2026-09-20 核对时的状态，版本、未提交修改和验证结果不适用于之后的工作树。2026-09-21 的 341 源码核对已纠正 V2 profile 测试覆盖、动态应用发现、状态写入边界和弹幕链路等口径，见 [`AUDIT-2026-09-21-CODE-ARCHITECTURE.md`](AUDIT-2026-09-21-CODE-ARCHITECTURE.md)。持续更新的当前身份和架构以 [`BASELINE.md`](BASELINE.md)、[`ARCHITECTURE.md`](ARCHITECTURE.md) 为准。原审计结论保留；本工作树未提供下文 device-access 原始材料，因此只保留历史路径，不以失效链接暗示当前证据可读取。

核对对象是当前工作树，不是 `HEAD`、旧候选包或历史文档。生产行为按 `control`、两个 filter plist、`Makefile`、`Tweak.xm:%ctor` 和实际调用链确认；源码文件存在、测试文件存在或类名相似都不等于运行时可达。当前工作树有大量未提交修改，因此 340 包的 SHA/UUID 只能作为历史本地产物身份，不能反向代表这棵工作树。

## 当前真实接线

| 边界 | 代码事实 | 业务含义 |
| --- | --- | --- |
| 包与系统 | `control:1-15` 声明 `0.8.8-340`、`arm64e`、RootHide、iOS 17.1.1 的窄依赖；`Runtime/MFRuntimeSupport.m:3-17` 只接受精确 17.1.1 | deployment target 不能被误读成更宽的运行支持范围 |
| 主 target | `Makefile:3-10,43-100,102-218` 显式编译 Runtime、Barrage、QuickReply、SmallWindow、`Tweak.xm` 和 factory reset | 只有 Makefile 中的实现进入主动态库；`.inc` 由宿主 `.m` 包含，不是独立对象 |
| Camera target | `Makefile:199-216` 和 `MeiFlowCamera.plist` 只把 Foundation/IPC/camera 状态注入 `mediaserverd`；`Runtime/MFCameraDaemon.m:54-70` 只安装相机 hook | Camera 不启动 UIKit、Scene、SmallWindow 或 Dock |
| 主 filter | `MeiFlow.plist` 只允许 SpringBoard、Preferences、UIKit、QQ/微信通知扩展 | `%ctor` 仍需按 bundle/process 窄启动，不能按“已注入”推导功能已启动 |
| `%ctor` | `Tweak.xm:262-327` 先做 OS gate 和 factory-reset；QQ/微信扩展 exact probe 后立即返回；Preferences 只装设置图标 hook；其他 UIKit App 启动 Scene/Lifecycle/Keyboard、Barrage，再按微信/QQ/抖音启动 QuickReply | Preferences 不进入通用 Scene admission；抖音极速版没有 QuickReply 分支，只会进入通用 App/Barrage 分支 |
| SpringBoard | `Tweak.xm:330-361` 注册 camera provider、启动通用 IPC/Barrage server、三平台 QuickReply server、Dock、Keyboard 和诊断；约 2 秒后启动 `MFSmallWindowService` 并绑定 native router | SmallWindow root 是延迟启动的 SpringBoard owner，不是普通 App client |

### 跨进程拓扑

`Runtime/MFInterprocessBridgeCore.m:8,18-24` 使用一个 `com.xcode.meiflow.ipc` CFMessagePort，以 message ID 分隔 Barrage、foreground Scene、keyboard、diagnostic 和 camera 状态。Darwin notification 只负责唤醒/撤销信号，不能当 payload 队列或 ACK。QuickReply 则由 `QuickReply/MFPlatformQuickReplyTransport.m:20-39` 使用三个独立端口：

```text
QQ       → com.xcode.meiflow.quickreply.qq.ipc
Douyin   → com.xcode.meiflow.quickreply.douyin.ipc
WeChat   → com.xcode.meiflow.quickreply.wechat.v2.ipc
```

普通 App 的 Scene publisher 使用 `Runtime/MFSceneHostSelection.h:21-77`；只有一个 active key window 或没有 key 时唯一的 normal fallback 才能通过，多个候选一律 fail-closed。Barrage 在 `Barrage/MFBarrageController.m:256-293,300-361,395-449` 区分两种失败：资格撤销/竖屏/窗口替换清空队列；暂时没有 host 只清视觉并保留队列最多 3 秒。事件只有通过 host/eligibility admission 后才进入 recent 去重集合。

### SmallWindow 的实际所有权

`SmallWindow/Service/MFSmallWindowRouter.h:33-140` 与 `MFSmallWindowRouter.m:12-164` 持有 typed `workersByBundle`、SessionRegistry、全局 open/close/launcher/transition/lock 队列、retained background tasks 和 generation；`MFSmallWindowWorker.h:18-41` 明确一个 Worker 绑定一个 bundle 且不可重绑定。`MFSmallWindowSessionRegistry.m:104-113,127-161,203-211,339-377` 以 `recordsByBundle` 为 canonical map，浮动角色最多三个，但同一 bundle 只有一条 Session 记录。

`MFSmallWindowService.m:874-933` 把旧 `workersByBundle` 和 `retainedBackgroundTasks` 属性投影到 Router；它是兼容 façade，不是第二份 map。`Service/*.inc` 仍由 `MFSmallWindowService.m:1152-1176` 拼入一个大型编译单元，Router/Worker 边界已存在，但 façade 仍保留很多转发属性和旧 selector。

Direct Cold 的 placeholder、Surface readiness、Presenter mutation 和 Workspace owner 是不同门槛；同一 bundle 的多 Scene、多账号并存没有现役合同。`processGeneration` 只描述 App 进程代际，不能代表账号代际。

### QuickReply 的实际业务

微信由 `MFWeChatQuickReplyProbe`/`MFWeChatLiveDisplayProducer` 启动，QQ/抖音由 `MFPlatformQuickReplyRuntime:start` 启动（`QuickReply/MFWeChatQuickReplyProbe.m`、`QuickReply/MFPlatformQuickReplyRuntime.m:1872-1951`）。三者共享 Dock 展示协议，但 identity、inventory、unread、Store 和 native route 分开。QQ/微信使用 live-v2；抖音保留 legacy Store，并由 `MFDouyinInventoryRefreshPolicy` 以 requested/active/committed revision 管理 full refresh 和 authoritative-empty。

当前 QuickReply 的用户可见能力是会话头像 Dock、未读、固定/黑名单和进入原生会话；它没有文本编辑或消息发送入口。通知小窗对 QQ/微信使用 challenge + current live-v2，对抖音使用 current opaque handle + legacy Store（`SmallWindow/Interaction/MFNotificationSmallWindowController.m:234-310,349-445`）。抖音极速版只在 `Barrage/MFAppRegistry.m:3-22` 中作为通知来源存在，未进入 QuickReply 平台枚举。

### Camera 与 Preferences

Camera server 通过 `MFCameraAccessState` 从 SpringBoard 当前有效范围读取状态（`Runtime/MFCameraAccessState.m:28-57`），不把旧 plist 或历史文件当成授权。Preferences 在 `Tweak.xm:300-303` 只安装 `MFSettingsIconHooks` 后返回，不启动通用 Scene/Lifecycle/Keyboard/Barrage client。

## 重复逻辑与当前偏差

| 发现 | 证据 | 分类 | 影响 | 建议 |
| --- | --- | --- | --- | --- |
| 旧 WeChat QuickReply profile 仍在 layout 和 340 deb 中，但当前 Transport 使用 WeChat V2 端口 | 当前端口见 `MFPlatformQuickReplyTransport.m:20-25`；旧资源为 `layout/Library/libSandy/MeiFlowQuickReply.plist`；340 data archive 仍包含该文件；`tests/run.sh:189,232` 运行的两个 source test 仍断言旧 `com.xcode.meiflow.quickreply.ipc`（`MFPlatformQuickReplyProductionSourceTests.sh:31,313-316`、`MFQuickReplyIntegrationSourceTests.sh:37,550-563`） | **实接线与测试/资源不一致** | 旧 profile 没有当前 listener，却会随包发布；完整测试绿色也不能证明 V2 profile 已被验证 | P0：先把 V2 profile 纳入唯一 current assertion；确认无消费者后移出 layout/包，或明确标记 retired 并让测试不再把它当生产契约 |
| `MFInProcessConversationRegistry.m` 和兼容 eligibility API 仍进入 Makefile，但当前 Dock 走 live-v2/legacy transport projection | `Makefile:78-86`；`MFQuickReplyDockProjectionPolicy.h:3-12`；生产 Dock 只调用 `MFQuickReplyProject*`（`MFQuickSessionDockCoordinator.m:585-597`）；旧 `MFWeChatConversationAdapter.m` 不在 Makefile | **编译但不承载当前 owner** | 二进制和阅读路径继续携带旧 Registry，维护者容易把它误认为现行会话 owner | P1：确认无生产符号依赖后移出主 target；历史测试单独编译，README 明确 retired/dead source |
| QQ route probe 的 source-list 与生产 caller 不完全相同 | `Makefile:74-78` 编译 `MFQQHighLevelRouteMetadataProbe.m`、`MFQQHighLevelRoutePassiveProbe.m`、`MFQQRemoteNotificationRoutePassiveProbe.m`；当前调用链只导入/启动 RemoteNotification probe（`MFPlatformQuickReplyRuntime.m:18,455-463,1407-1411,1860-1861`），HighLevel Metadata/Passive 两个实现没有生产 caller | **历史文档失真 + 编译但未接线** | 维护者可能把编译集合误认为运行能力，或误删仍影响 route readiness 的 RemoteNotification probe | P0：在当前文档分成“compiled/no caller”和“compiled/production-admitted”两类；历史快照加冻结说明 |
| retained task 在同一路径显式操作 façade 和 Router 两个属性 | `MFSmallWindowService+OpenPipeline.inc:1124-1128`、`MFSmallWindowService+Close.inc:108-113`；但 `MFSmallWindowService.m:899-903` 证明两者最终都是 Router map | **幂等但易误读** | 当前通常不会双删，但未来 façade getter 改变会复现双 map/部分清理风险 | P1：增加 Router 的 exact retain/remove API；业务路径只调用一次，并加 source guard 禁止成对操作两个属性 |
| bundle identifier 在多个模块重复硬编码 | `MFQuickReplyPlatform.m:3-8` 有规范映射，但 `MFQuickSessionDockCoordinator.m:31-42,149-154`、`MFQuickReplySpringBoardStore.m:238-249`、`MFQuickReplyDockPreferences.m:31-38`、`MFSmallWindowService.m:82-85`、`MFNotificationSmallWindowController.m:19-22`、`MFAppRegistry.m:7-12` 各自维护子集 | **可共享值重复，能力不能合并** | 新增/变更 bundle（尤其抖音极速版）容易让 QuickReply、SmallWindow、Barrage 口径漂移 | P2：建立只读 capability catalog；显式区分 QuickReply、Barrage、Notification、SmallWindow 能力，不用一个“supported”布尔替代平台边界 |
| `MFShouldStartForegroundClient` 重新包裹 `MFShouldStartApplicationSceneClient` | `Tweak.xm:85-89` 与 `Runtime/MFAppClientPolicy.h:7-11` | **低风险重复判断** | 入口含义分裂后可能出现 Scene client 与 Barrage client 口径不同 | P2：保留独立命名但统一到一个 admission result，锁定 Preferences/Apple/extension 行为 |
| 偏好/Store 源文件同时编进主 tweak 和 Preferences bundle | 根 `Makefile:81-85,92-100`；`prefs/Makefile:7-10` 同时编译 `MFQuickReplySpringBoardStore.m`、Dock/Pseudonym Preferences、QQ blacklist preview | **跨 target 合法但 schema 漂移风险** | 两个进程隔离是有意的，但默认值、版本迁移和 key schema 没有单一 parity 入口 | P2：抽 Foundation-only schema/policy 常量或增加 source parity test；不要直接合并 UIKit/RootHide runtime |
| 微信 identity reader 仍有一次 signature introspection 微重复 | 当前 reader 已集中，历史审计记录了 producer/route 只剩 helper 级重复 | **低风险技术债** | 主要是重复反射成本，不是业务状态混合 | P2：只缓存无状态 selector/shape 结果；不合并 producer、inventory、route 状态 |
| QQ Global Dock activation 自己选择前台窗口 | `MFGlobalDockActivationCoordinator.m:50-79` 在没有 key window 时按枚举顺序保留 candidate；统一 `MFSceneHostSelection.h:25-77` 则对多个 fallback fail-closed | **host 选择规则分叉** | 多 Scene 或导航 controller 脱离当前 host 时可能把路由送到错误窗口 | P1：复用结构化 host selection，同时保留 tab/navigation containment 校验；增加多 Scene fixture |
| QQ remote notification passive probe 也有自己的 host chooser | `MFQQRemoteNotificationRoutePassiveProbe.m:103-128` 枚举 connected scenes，遇到第一个 key 或第一个 visible fallback 就返回；它的 `basicRouteInstalled` 会在 `MFPlatformQuickReplyRuntime.m:454-463` 参与 route readiness，但 hook 日志标注 observer-only、没有路由 mutation | **生产诊断路径的 host 规则分叉** | 当前文档把所有 QuickReply 路径描述成完全共用 fail-closed 规则，实际 QQ 被动 settled evidence 仍可能按枚举顺序取样 | P1：把被动 evidence 也统一到 `MFSceneHostSelectionResult`，或明确它只做 observer-only 诊断；补多 Scene/无 key 设备矩阵 |
| Camera scope 同时写文件和 live IPC | `MFCameraAccessState.m:31-42` 写 `/var/mobile/...camera-state.plist`，但 `readState:46-49` 永远走 `MFInterprocessBridgeCore`；`ownerIsAlive:50-57` 只接受 0.5 秒内的 server receipt | **非权威死数据** | 排障或第三方可能误把旧文件当当前授权；写入还会留下不必要的 scope 记录 | P1：确认文件只需诊断后移除持久写或明确 diagnostic-only；设备核对 RootHide 文件视图与 IPC 权威一致性 |
| Barrage 失去资格后恢复不会主动 fetch | `MFInterprocessBridgeCore.m:1140-1166,1237-1253` 的 Darwin callback 只做 event wake/revoke；false→true 没有显式 fetch；server 在无 render permission 时会推进 sequence 丢弃旧事件 | **业务语义未显式化** | 资格撤销后很快恢复横屏时，TTL 内旧通知可能不会重播 | P1：若产品要恢复即补发，增加 false→true fetch/wake；若有意 fail-drop，在业务合同中写明并补设备矩阵 |
| App catalog 的默认候选只有三个 App 且默认 quick items 为空 | `MFSmallWindowAppCatalog.m:161-177,248-250` 只内置微信/抖音/QQ，默认选择为空 | **文档容易扩大能力范围** | “通用 admission”不等于 Launcher 默认目录能发现所有可安装 App；用户可能以为任意 App 都在 Launcher | P0：在用户文档写清默认目录覆盖与通用原生请求是两条路径；需要扩大目录时再定义枚举/安全准入 |
| Douyin notification admission 先接受旧 Store handle，再等待当前 snapshot rebind | `MFSmallWindowService.m:109-133`、`MFSmallWindowService+Router.inc:975-1054,1140-1175`；旧 handle 可通过 `recordExistsForOpaqueHandle`，当前 generation/revision 不满足时最多重试后 timeout | **业务体验偏差** | 通知可先打开 App 小窗，随后因当前会话未重绑而 activation timeout；这不是“已精确到当前会话” | P1：把 App window admission 与 conversation goal 分开；若产品要求点击即精确会话，必须只接受 current-generation publication |
| IPC profile 对通用 foreground payload 的 sender 约束待设备确认 | `layout/Library/libSandy/MeiFlow.plist:5-18` 允许 `*` lookup；`MFInterprocessBridgeCore.m:157-200` 主要校验 bundle/scene/geometry/time/generation，未在该层绑定 sender PID/签名 | **待验证的信任边界** | 若 profile wildcard 在设备上允许非预期进程访问，伪造 foreground/geometry 可能影响 readiness；当前不能直接称为已证实漏洞 | P1：在设备上核对 profile semantics；若需强化，按 message family 增加 sender identity/nonce，不把所有 payload 粗暴合并成一个验证器 |

### 有意不能合并的逻辑

以下重复是边界，而不是应当删除的重复：QQ/微信/抖音私有 ABI、native route、live-v2 与 legacy Store、通知 identity envelope、SmallWindow 不同 owner 阶段的可变状态。可以共享的只有 property-list 归一化、纯值 validator、expiry/generation 比较和 `MFSceneHostSelectionResult`；共享后仍必须保留 platform/capability gate。

## 业务场景偏离与产品取舍

1. **多账号/多 Scene 不是当前能力。** `recordsByBundle` 和 `Worker` 都按 bundle 单例；QuickReply 也按每 App 单账号处理。若真实业务要同时承载同一 App 的多个 Scene 或账号，必须把 identity 升级为 bundle + scene + account-generation，并贯穿 Registry、transport、Dock、通知 challenge、native route、retained cleanup 和设置黑名单，不能只把字典 key 改成复合字符串。
2. **QuickReply 名称比实际能力宽。** 当前是 Dock/未读/原生跳转，不是“快捷回复输入框”。如果产品要发送文字，需要新增消息内容、编辑态、发送 ACK、失败重试、隐私和平台 ABI 合同，不能复用现有 activation handle。
3. **通知平台能力不对称。** QQ/微信扩展有 exact identity probe；抖音走主 App Store/handle；抖音极速版只有 Barrage。业务若要求四个平台都支持通知下拉进入会话，需要先补平台身份和 extension/主 App 证据，不能只扩 `MFAppRegistry`。
4. **Barrage 是短时 fail-drop。** 资格撤销、竖屏、窗口替换和 geometry invalidation 会清空当前队列；只有无 host 的短暂窗口保留 3 秒。若预期旋转或切换回来仍显示旧通知，应先定义 TTL/重新准入产品规则，再做设备验证。
5. **多 Scene host 选择默认拒绝歧义。** `MFSceneHostSelection` 不按 connectedScenes 枚举顺序猜 host。这个安全边界适合避免错投，但多窗口业务若需要“按目标 Scene 选择”还缺请求携带 Scene identity 的产品合同。
6. **当前本地证据不能代表设备行为。** 340 的源码/离线/构建/包身份与同候选 loaded UUID、私有 ABI、Surface 首帧、方向/输入、route/Back、Barrage 旋转和多 Scene E2E 是不同证据层；当前不能把旧 334 设备日志升级为 340 通过。

## 优化顺序和验收门槛

### P0：先修文档、测试与资源口径

- 以 `MFPlatformQuickReplyTransport.m:20-25` 的三个端口和 `MeiFlowQuickReplyWeChatV2.plist` 为唯一 current QuickReply profile 事实。
- 把旧 `MeiFlowQuickReply.plist` 标成 retired 或在确认无消费者后移出包；更新两个旧 source test，避免“旧端口断言通过”掩盖 V2 未覆盖。
- 更新历史 338 审计中关于 PassiveProbe 的例子，明确 `MFQQHighLevelRoute*` 只是当前 Makefile 编译集合中的无 caller 实现，`MFQQRemoteNotificationRoutePassiveProbe` 才是 Runtime 导入并参与 readiness 的生产路径。

验收：`rg` 能区分 current/retired profile；`tests/run.sh` 中相关测试只检查 current endpoint；包内容不再无说明地携带旧 profile。

### P1：收敛真实 owner，保持行为不变

- 用 Router exact API 统一 retained task 的写入/删除和 identity 校验，禁止同一业务路径同时访问 façade 与 Router 属性。
- 确认 `MFInProcessConversationRegistry`、旧 WeChat adapter 和旧 `MFQuickReplyTransport` 的生产符号依赖；无依赖后移出主 target，历史测试改为显式离线 fixture。
- 为单 bundle/单账号限制补一条显式 source/behavior contract，避免未来把 `processGeneration` 当成账号切换。

验收：Router/Worker/Service ownership tests 通过；`Makefile` 不再编译确认 retired 的旧 owner；retained task 每条路径只有一个 canonical mutation。

### P2：只抽无状态策略，避免跨平台大重构

- 建立 capability catalog，集中 bundle/process/QuickReply/Barrage/Notification/SmallWindow 能力位；先用当前 literals 做 parity fixture。
- 抽 Foundation-only preference/Store schema，主 tweak 与 Preferences 只共享值规则，不共享 UIKit/RootHide 生命周期。
- 缓存微信 selector/signature 形状检查；不要合并 producer/inventory/route 的 mutable state，也不要统一 QQ/微信/抖音 ABI。

验收：纯值测试覆盖现有结果；生产调用顺序、original IMP 转发、generation、nonce、owner 和日志语义不变，再决定是否进入设备候选。

## 证据边界

本审计的“当前接线”来自工作树源代码和 Makefile/filter 关系；它没有宣称私有 ABI 已在设备上工作。`tests/run.sh` 的绿色只说明当前 runner 中的 source/fixture 合同通过，尤其在旧 profile 断言仍存在时，不能推导 current V2 profile 或设备 libSandy 连接已通过。设备验收必须绑定同一候选包、加载 UUID、操作步骤、连续日志窗口和结果。

## 2026-09-20 实机版本与微信 ABI 补充

重新通过 USB InstallationProxy 查询的设备是 `<device-udid>`（iPhone16,1，iOS 17.1.1），当前安装的 `com.tencent.xin` 是 **8.0.78 / 8.0.78.34**。此前 `device-access/baseline-20260907-101838/WeChat-Info.plist` 中的 8.0.76.36 只代表 9 月 7 日的历史采集，不能继续当作当前设备版本。当时查询原文路径为 `device-access/live-20260920-120620/current-wechat-install-info.txt`，完整 InstallationProxy plist 路径为 `device-access/current-device-20260920-1238/wechat-installation.txt`；原始文件不在本工作树中。

设备 crash report 的 `usedImages` 还确认了当前 8.0.78 主 Mach-O：UUID `9CD58B8E-B7AB-3487-ADBD-2AC0AA16A5DE`、大小 `492716032`；同一安装的进程报告列出了 `GMLite-90786a3f84f28c65-MiYou.dylib`。因此“MiYou 一定没有加载”不是已证实的根因。当前 12:09 日志实际证实的是：`MMServiceCenter +defaultCenter` 没有直接 class method；`MMContext -getService:`、`MMServiceWrapper`、`MMNewSessionMgr` 的 owner/type/image 仍匹配；历史 offset 整体变化但被代码标为 diagnostic-only；`CContact m_nsNickName` 的实现已落在 WeChat，旧 descriptor 对 MiYou 的 image 约束因此单独失败。当时分析路径为 `device-access/live-20260920-120620/analysis.md`，原始文件不在本工作树中。

这次设备服务最初只提供了安装元数据和 crash report；恢复临时 Device Access 后，已经通过 root SSH 直接导出当前 8.0.78 的 `WeChat.app/WeChat`。导出 Mach-O UUID 为 `9CD58B8E-B7AB-3487-ADBD-2AC0AA16A5DE`，文件大小 `567459632`，SHA256 为 `ae00a8b3bce882404a2e8b9568a17ef4cbed10a2a9d2572c604500ef45503423`。ObjC 方法表确认主 WeChat 自身没有 `MMServiceCenter +defaultCenter`，但 `MMContext +activeUserContext`、`MMContextManager +defaultManager/-activeUserContext` 等 app-owned context 入口存在。新的候选已安装并在 8.0.78 实机上命中 `MMContext +activeUserContext`：inventory 268 条、头像编码 268 条、SpringBoard `incoming=268`，过渡结束后 Dock `visible=1`。工作区的 `WeChat_8069_官替_赞助版_v911.ipa` 仍只作为 8.0.69.33 历史参考。旧 `defaultCenter` descriptor 保留，生产选择按运行时 capability，不按微信版本号；没有可靠 context/session manager 时仍 fail-closed。

## 键盘承载裁切根因

当前设备日志把截图中的“键盘内容比承载大、底部下沉被裁掉”量化出来了：`MFKeyboardCarrierResolvedGeometry` 的 `nativeKeyboardFrame` 是 `393×278.333`，但旧 `physicalTarget`/viewport 是 `359×231`，`hostFitScale=0.9135`。按宽度缩放后 native 内容高度实际为 `278.333×359/393=254.254`，比旧 viewport 高 `23.254pt`；而 carrier 明确设置了 `viewportView.clipsToBounds=YES`，所以底部输入行/麦克风必然被截断。历史实机日志路径为 `device-access/296-keyboard-chrome-20260908-121152/live.log` 第 3924–3925 行，原始文件不在本工作树中。

当前代码按两种运行态处理这一个业务场景：`MFKeyboardCarrierNormalizedSourceFrame` 以 `278.333pt` native crop 为下限，底部功能区被其他插件隐藏、系统只报告短帧时补回完整基线；系统恢复语言/发送/麦克风功能区、报告出约 `316pt` 长帧时保留实际高度，不再压回基线。`MFKeyboardCarrierDefaultVisualFrame` 和横屏 `MFKeyboardCarrierVisualFrameForReference` 再按实际 source height 与 viewport width 的统一比例推导承载，因此 316pt 会得到约 `288.662pt` 的 target，`hostFitScale=359/393` 时 source 与 viewport 高度一致。相关回归测试同时覆盖短帧、300/316/320.333pt 长帧和 portrait/landscape physical target；旧的 `231pt` 固定高度已不再参与生产几何。

候选包 `0.8.8-341` 已从当前工作树构建，主 tweak UUID 为 `85216237-94E5-3333-8CFC-A57A1CDD439C`，并通过临时 root SSH 安装到设备；设备 `dpkg` 状态为 `install ok installed`。离线几何/键盘边界测试已通过，底部功能区完整显示和被隐藏两种形态仍需在设备上分别打开小窗键盘确认。
