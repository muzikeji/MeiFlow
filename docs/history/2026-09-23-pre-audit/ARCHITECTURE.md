# 历史快照：原 ARCHITECTURE.md（2026-09-23 整理前）

保留整理前原文；相对链接以原位置解释。本文不作为当前导航或验证结论。

## 349 限定修正与证据边界

349 的横屏最终 reflow 不再让通用 content profile 重新决定物理位置；content geometry 仍决定内容尺寸/方向，默认或保存的位置通过既有横屏恢复路径应用。冷启动在 root 挂载后、壳透明时应用同一计划并恢复偏好，保留 native placeholder 到 live 授权交接。全屏路径原本就检查当前托管 session 的 ready/layerCount；该条件不能描述成已证明原生全屏目标首帧。新增事件边界诊断没有改变业务交接门槛，详细见 [349 记录](RELEASE-0.8.8-349-PRESENTATION-CONTINUITY.md)。下述结构审计和旧候选数字仅属对应历史快照。

**347更新**：四个生产目标、176个唯一编译单元及独立诊断链路见 [当前逐项复核](ARCHITECTURE-REVIEW-0.8.8-347.md)。347使用共享launchd生命周期脚本，默认间距计算与Dock渲染共享头像直径输出；这不等于已封闭Router写权限或消除QuickReply/SmallWindow反向依赖。下文341/344的编号和当时增量作为历史背景阅读。

## 344引入、347沿用的独立诊断边界

当前只保留独立 launchd 采集工具 `meiflow-diagnostics`。设置通过单一 diagnostics IPC 开始/停止，工具启动自己的 `--stream` 子进程读取系统统一日志，原始字节先落盘再建立索引；导出逐文件校验并使用 ZIP64。SpringBoard、App 和 Camera 只发出已有业务日志及只读身份/能力快照，不拥有第二份采集会话。347安装/卸载统一调用共享服务域策略，仍保留UID、PID及版本身份健康确认。原始引入背景见 [344 发布记录](RELEASE-0.8.8-344-DIAGNOSTICS.md)，最新状态见 [347发布](RELEASE-0.8.8-347-LAYOUT-ICONS-INSTALL.md)。下面的341快照按相应业务模块阅读，不覆盖新增诊断服务。

> 342 增量：Settings control IPC 与 source-only 诊断 event IPC、SpringBoard 队列化 Store、分块报告导出已接入；工作区还存在未收敛的独立系统日志守护进程实现，不能描述为已上线的第二套采集服务。准确入口、编译结果和发布阻断见 [诊断采集记录](DIAGNOSTIC-CAPTURE-2026-09-21.md)。

核对日期：2026-09-21。当前工作树候选为 `com.xcode.meiflow` / `0.8.8-341`。基线身份和分层验证见 [`BASELINE.md`](BASELINE.md)，源码统计、解耦缺口、重复逻辑与文档纠错见 [`AUDIT-2026-09-21-CODE-ARCHITECTURE.md`](AUDIT-2026-09-21-CODE-ARCHITECTURE.md)。本文描述当前源码接线；日期审计和旧包记录是历史快照，不反向定义当前实现。

## 编译和注入

`Makefile` 的主 target 是 RootHide `arm64e` tweak，deployment target 17.1；运行时由 [`Runtime/MFRuntimeSupport.m`](../Runtime/MFRuntimeSupport.m) 精确接受 iOS 17.1.1。`MeiFlowCamera` 是独立的 `mediaserverd` target，只复用 Foundation/IPC 状态，不启动 UIKit 小窗客户端。主过滤器见 [`MeiFlow.plist`](../MeiFlow.plist)，媒体过滤器见 [`MeiFlowCamera.plist`](../MeiFlowCamera.plist)。

## `%ctor` 实际分派

```text
Tweak.xm:%ctor
 ├─ OS 17.1.1 gate + factory-reset preparation
 ├─ QQ/微信通知扩展：安装 exact identity probe 后返回
 ├─ com.apple.Preferences：只安装设置图标 hook 后返回
 ├─ 其他非 SpringBoard UIKit .app：先由 `%ctor` 启动 Scene/Lifecycle/Keyboard client，再按能力启动 Barrage client
 ├─ 微信主进程：MFWeChatQuickReplyProbe
 ├─ QQ/抖音主进程：MFPlatformQuickReplyRuntime，各自 adapter
 └─ SpringBoard：Runtime/Barrage/Platform transport、Dock、Keyboard、诊断
     └─ 延迟约 2 秒启动 MFSmallWindowService(root) 与 native router
```

包中存在一个类或 `.inc` 文件，不等于它会被 `%ctor` 启动；`Makefile` 决定生产编译集合，`Tweak.xm` 决定运行时分支。Preferences 是设置图标专用分支，不进入通用 Scene/Lifecycle/Keyboard admission，也不启动 Barrage。

## SmallWindow 所有权

SmallWindow 目前形成三个组合/存储边界，但变更入口仍未完全封闭：

- `MFSmallWindowRouter` 是唯一 root owner：typed `workersByBundle`、SessionRegistry、open/close/launcher/transition/lock queues、retained tasks 和 generation 都在这里；它不执行 UIKit/private ABI mutation。
- `MFSmallWindowWorker` 绑定一个不可重绑定的 bundle，持有 `MFSmallWindowSessionContext`、Coordinator、Presenter、Scene provider、callback generation，以及 `MFSmallWindowWorkerExecution`。Execution contract 负责 bundle-local identity gate、Presenter binding 和 report command。
- `MFSmallWindowService` 是 façade/cross-boundary coordinator。旧 `.inc` 下标接口通过 `MFSmallWindowFacadeLookup` 投影到 Router typed registry，不再有第二份 `legacyWorkersByBundle` map；`routerMode` 只是无状态兼容 selector，不是存储字段。

`Service/*.inc` 是包含在同一 Service 实现中的跨边界协调代码，不是独立对象或模块。Service 本体和 20 个切片共 14,241 行；Router 与 SessionContext 头文件分别有 60、98 个属性声明。Router 返回公开可变集合，Service 大量直接写 Context，Worker 还公开 Presenter/Coordinator setter。因此当前是“存储集中、部分操作有 typed API”，不是“所有 mutation 已收敛到 WorkerExecution”。`MFSmallWindowIdentityValidator` 提供无副作用的 bundle/Scene/handle/process/generation/owner/phase 结果，各阶段仍有自己的 Registry/Surface/request 门槛。根级 lock witness 使用 typed Worker，但内部 witness 仍依赖 Service façade。

Core 目录也不是完全纯业务层：SessionContext 依赖 UIKit 和 Service 的 Environment，ServiceSupport 依赖具体 Presenter。SmallWindow 直接引用 QuickReply Dock/Transport，DockView 反向引用 SmallWindow 的 AccessoryLayout；这说明共享 contracts 和 UI layout 的归属仍需整理。后续应先收窄可变状态 API，再迁移事务，不把文件拆分误记为依赖解耦。

Router 的 `retainedBackgroundTasks` 只有一份。root Service 与 Worker façade 都投影到同一个 Router map，因此保存 exact background session 后不得再执行“worker 侧第二份 map cleanup”；普通关闭和 identity mismatch 则必须显式清理 canonical entry。

Scene provider 的 `MFSceneSessionRuntimeProbe` 与 OwnerHandoff controller 的 `MFSceneOwnerHandoffRuntimeProbe` 已成为独立编译单元，分别拥有只读 ABI/value observation；`MFSmallWindowSurfaceProbe` 独立拥有 Shell 的 bounded layer/presentation/surface readback，并沿内部 view/layer 路径传播 ancestor visibility；Scene/session 资源、hook predecessor、owner transaction、staging root reveal、UIKit mutation 和异步生命周期仍由原 owner 持有。这样拆的是可验证的 observation ownership，不是把同一组 UIKit 可变状态复制到多个 Presenter。

```text
用户意图
  → Root role plan / request outcome
  → Worker exact Scene/handle/process resolution
  → OpenTransaction / Provider / OwnerHandoff
  → HostedSession + Surface readiness
  → Presenter Shell / VisualTransition
  → Registry stable role commit
```

Lightweight、Mini、EdgeHidden 是独立角色，各自最多一个；Registry 的浮动记录总上限由实现限制为 3。底层记录按 bundle key 保存，因此同一 App 当前只能有一个 Session/浮窗记录，不能表达多 Scene 或多账号并存。WorkspaceFull retained 不占浮动槽位。计划、视觉状态、系统 owner、Surface readiness 和业务会话到达是不同事实，不能互相替代。

Direct Cold 的启动占位不是 MeiFlow 自绘卡片。`MFIOS17SceneSessionProvider` 使用目标 Scene handle 建立临时 `SBSceneView`，请求其 SpringBoard placeholder provider 返回 UIView；临时 SceneView 在进程发射前失效，返回的 View 禁止交互并由 Shell 暂时承载。系统 provider 内部使用 LaunchScreen 表示还是其他恢复表示不由本项目决定，文档不能写死。若 interface orientation 与物理 display 尚未形成稳定 basis，但 Direct Cold、物理 display 横屏、UIKit display→root mapping 可解析且 landscape geometry 有效，Presenter 只为视觉壳体采用 provisional landscape workspace；portrait-local root canvas 本身不是否决理由，Surface/input/owner 的稳定合同仍不放宽。

## 当前动画接线

轻量白条由 [`MFSystemLightweightGestureRecognizer`](../SmallWindow/Interaction/MFSystemLightweightGestureRecognizer.m) 负责触点归属和方向候选；[`MFSmallWindowShellPresenter.m`](../SmallWindow/Presentation/MFSmallWindowShellPresenter.m) 负责 source/target pose、动态行程、tracking progress、释放判定和 driver 接续；Root/worker 负责最终角色提交。Lightweight 的稳定输入合同要求 lightweight/bottom-double-tap owner 且 Mini target 为空，不要求 Mini owner；MiniShield 才要求 Mini owner。历史动画诊断见[动画合同](history/ANIMATION-DIAGNOSTICS-2026-09-11.md)，不覆盖当前候选的设备验收边界。

FullscreenShrink 使用独立 recognizer、`MFSmallWindowInteractiveShrink` 和相同的 VisualTransition 进度域；手势输入不直接决定 Registry 角色，Service 仍需核对当前 bundle、generation 和 owner。

`MFSmallWindowVisualTransition` 是可接续的单一 pose writer。手指拖动期间写 tracking pose，释放后用有符号速度 spring settle；系统 Workspace animator 没有在当前代码中被复制或直接接管。全屏交接还会读取当前 activeSession 的 presentationReadiness 后再清理浮动 host；此读数不是系统目标 Surface 首帧已呈现的证明。

进入 Mini 与已经处于 Mini 后的自由拖动是两种几何语义。横屏 Lightweight→Mini、初始 Mini 和白条预览使用同一个 top-entry target，物理 Y 为安全区顶部加 Mini 半高和 12 pt；pending/persisted/current side 仍决定左或右。通用 `compactCenterForLeft:preferredPhysicalY:` 继续保留已有 Mini 的 Y。Router 在四个既有 Mini 回滚点显式设置一次性 `RestoreExistingMini` disposition，Presenter 同步消费并清除，因此取消、拖动、Edge 恢复和失败回滚不会被错误吸回顶部，之后的普通 fresh entry 仍回到上角。

## QuickReply、Barrage 和媒体

弹幕数据方向为 SpringBoard 的 BBServer → MFBarrageEventBridge/Runtime server → IPC 拉取 → 前台 App 的 MFForegroundBarrageClient → MFBarrageController → 该 App 现有 window。Scene publisher 是反向几何上报，NotificationSmallWindowController 是通知观察的并行消费者，不是弹幕渲染下游。系统全屏资格由 SpringBoard 决定，UIKit host 选择和绘制在前台 App 内完成。

- Runtime、Barrage、Scene 和 Keyboard 共用 `com.xcode.meiflow.ipc` 底层 CFMessagePort，以 message ID 和状态域隔离；PlatformQuickReplyTransport 才是按平台分开的端口组。
- 微信、QQ、抖音共用 Dock 显示外壳，但各自的 inventory、identity、unread、native route 和空列表语义保持隔离。
- `processGeneration` 只表示当前 App 进程代际；源码没有现役多账号切换隔离合同。
- QuickReply visible-surface、Scene publisher、Barrage 共用 `Runtime/MFSceneHostSelection.h` 的结构化 `MFSceneHostSelectionResult`；结果同时携带 Scene/window identity、key/fallback 计数、ambiguity 和失败原因。多个 active key window 或（没有唯一 key 时）多个 normal fallback 统一 fail-closed，不按枚举顺序猜测。QQ remote-notification passive probe 与 GlobalDock activation 仍有自己的被动/导航 surface chooser，不能把它们描述成已经完全共用该规则。
- Barrage 只在系统确认的目标 App 全屏横屏资格成立时渲染，不创建第二个 App window。
- `MeiFlowCamera` 从 SpringBoard 当前有效范围读取相机资格；不以文件存在或旧缓存代替实时状态。
- Barrage 在资格撤销、竖屏、窗口替换或 geometry invalidation 时 fail-drop 并清空队列；暂时没有 host 时只清视觉、保留事件最多 3 秒并重试，超时后丢弃。这不是无限期的旋转后重试。
- 微信 identity 读取集中在 `MFWeChatIdentityReader.h`；inventory 把 native membership 与 display readiness 分开，contact/avatar 暂未 ready 时内部保留 metadata-only membership 并继续有界 generation-bound 启动轮次。`avatarUnavailableCount > 0` 会使 display projection 判定为未就绪并驱动 inventory retry，但 Producer 仍可提交 metadata-only items，activation 能力仍由 native route readiness 决定；约 3 秒 retention/invalidate 只针对 invalid native candidates。通知 lookup 的 in-flight/confirmed-empty 返回 `not-found` 等待更高 revision，never-ready/confirmed-unavailable 仍返回 `not-ready`。
- 抖音 `MFDouyinInventoryRefreshPolicy` 以 requested/active/committed revision 管理 bootstrap 后的稳态全量刷新。native update 不再因首次 full success 被忽略；steady refresh 不发布 prefix 半成品，只有 final-full 或具备历史 full-commit 证据的 authoritative-empty 才收敛 Store。
- QuickReply 的 `MFQuickReplyRuntimeValueProbe` 独立编译 identity/string/URL 归一化、头像视觉细节/编码、占位图等无状态策略；`MFPlatformQuickReplyHookCoordinator` 独占 hook/original IMP/admission，`MFPlatformQuickReplyRuntime` 只保留私有 ABI reader 和 QQ/抖音 session/pipeline mutable state。
- Shell 的 `MFSmallWindowSurfaceProbe` 独立编译 token、layer snapshot、presentationView ABI 读取、可见几何和 client-surface evidence；Presenter 仍是唯一的 window/gesture/transition mutation owner。
- SpringBoard diagnostics 使用 `installHooksIfNeeded` 表达两阶段、可重试的 hook 安装；`setNativeRouter` 只负责绑定 router，不再用一个含义宽泛的 `start` 名称代表两个阶段。

模块职责和源码入口见 [`SmallWindow/README.md`](../SmallWindow/README.md)、[`QuickReply/README.md`](../QuickReply/README.md)、[`Barrage/README.md`](../Barrage/README.md)。

## 当前限制

本轮 341 工作树的 `bash tests/run.sh` 退出 0；本轮未重新打包、验包或验证设备。旧 340 构建/工具链结论和旧设备回执仅是历史证据，见 [`BASELINE.md`](BASELINE.md)。完整 runner 已包含微信 V2 profile 静态断言，同时仍混有旧 Transport/profile 测试，不能把绿色结果等同于生产拓扑已纯净或设备端口已可达。

Launcher 的 AppCatalog 有三项初始元数据，但 MorePanel 实际调用 QuickItemProvider 动态枚举安装应用并过滤 SpringBoard 可见图标；默认 quick items 为空不等于没有可用 App。单 bundle Session、单账号平台合同、多 Scene 宿主分歧，以及横屏首帧、方向输入、跨 App 返回等设备矩阵仍须分别确认。
