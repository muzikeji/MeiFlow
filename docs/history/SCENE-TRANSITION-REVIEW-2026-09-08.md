# 小窗生命周期、连续过渡与当前 Bug 核查

基线：当前源码及设备 0.8.8-298；2026-09-08。本文是代码与新证据的分析及下一阶段设计建议，未将建议写成已实现功能。298 仍有间歇黑场，未通过完整体验验收；本次梳理期间没有再改产品代码或安装 299。

## 1. 用户真正需要的行为

全屏、轻量、Mini、贴边之间是同一个应用画面的连续变形。跟手过程中位置和大小持续响应；松手后从当时实际画面继续到目标位置；下一次操作从当前可见姿态接续。过渡期间内容 Surface、底层工作区和必要的执行状态都必须有效。

“线性”按跟手阶段的连续进度理解：位置、缩放、圆角、控制条显隐由同一进度驱动，不能途中跳回默认尺寸再播放另一段动画。松手后允许短距离、连续的吸附收尾。保活不等于永远保持所有隐藏应用前台：正常切换期间保持需要的真实画面，关闭或停入后台后按角色释放。

范围包含：全屏↔Mini/轻量、轻量↔Mini、Mini↔贴边、关闭、转场取消与反向操作、键盘/Dock 输入交接，以及工作区方向和内容方向不同的情况。

## 2. 视频与日志分别证明什么

### 视频

主视频 `51c5f0c00424f7ddffe5f2865a7c6718.mp4`：31.81 秒，592×1280，30fps。前一视频 `1c4990ceb438aa5ad62ca1fb112eaa8c.mp4`：22.92 秒，1280×592，含横竖工作区切换。原文件及分析抽帧保存于 `device-access/transition-review-20260908/`。

对主视频的 9–12、12–15、15–18、24–27 秒区间按每秒 10 帧检查：

- 约 9–12 秒：全屏/系统卡片变化、右上 Mini 出现、Mini 扩成轻量分段发生，缺少贯穿全过程的单一可见轨迹。
- 约 12–15 秒：旧轻量卡片还在，底层另有全屏打开动画与黑色区域；之后全屏画面恢复。可见旧卡片和系统转场同时存在。
- 约 15–18 秒：尺寸先变化、回到接近全屏，再出现黑底上的 Mini；其中还可看到类似启动画面的中间内容。
- 此后黑底持续存在于多个秒级采样，Mini/轻量仍可见，约 25 秒附近桌面重新出现。因此既有短时断裂，也有持续停留；用户明确反馈两种情况都有。

抽帧网格是按行从左到右排列；区间图每格间隔约 0.1 秒。总览末尾填充的空格不是设备黑屏。视频未带可用于精确对齐执行日志的拍摄时间元数据，且不显示完整触点轨迹：不能把每个画面反弹直接归因于某一行代码，也不能声称每帧已与下面的日志一一对应。

### 298 新日志

只取 298 捕获开始后的记录，避免把 history 中残留的 297 事件混入：

- 13:00:32，微信走 exact-owner-handoff；13:00:34 source release 完成。
- 13:00:39，一次回全屏成功完成资源释放：exactIdentityRetained=1，hostDetached=1，executionActive=0，presentationActive=0。说明 298 补的清理接口确实执行过。
- 13:00:46，同一 Scene 的 ownerDisposition=WorkspaceFull，因 retainedSession/exactRetained=1，却选成 direct-system-scene，interactiveUnderlay=1、underlayCaptured=0。这是已经证实的路由不一致。
- 13:00:59，另一轮回全屏请求已返回成功，但未获得 owner adoption；约 13:01:15 到达 15 秒观察上限。
- 该超时的最后快照中，Scene/handle/process 身份仍一致，进程仍运行；Scene 已是 backgrounded=1、foreground=0、contentState=0，进程可见性为 1。任务身份还在，并不代表画面持续可用。

精简事件见 `device-access/transition-review-20260908/current-298-fullscreen-events.json`。这些证据证明当前仍有路由与生命周期问题，但尚不能确定让该次系统 Scene 退后台的全部私有事务时序；不能简单延长超时或把 API 返回成功当成画面就绪。

## 3. 当前实际架构与调用链

| 部分 | 当前职责 | 主要文件 |
| --- | --- | --- |
| 手势识别 | 起点、方向、提交阈值、系统手势竞争 | `MFFullscreenShrinkGestureRecognizer.m`、`MFSystemLightweightGestureRecognizer.m`、`MFSystemMiniGestureRecognizer.m` |
| 入口 | 收到手势结束后发出业务请求 | `MFSmallWindowLauncherController.m` |
| 业务角色 | 排队、容量、替换、目标角色、worker | `MFSmallWindowService+Router.inc`、SessionRegistry、RoleInteraction |
| 原生获取 | 已有 Scene、原生冷启动、source owner handoff | OpenPipeline、ExistingSceneSessionProvider、IOS17SceneSessionProvider、HandoffSessionProvider |
| 资源交接 | native presenter、执行保护、来源跟踪 | SceneOwnerHandoffController、SurfaceHandoff、PresentationLease、ExecutionLease、TaskLifecycleBridge |
| 展示 | Shell 几何、固定时长动画、快照冻结、输入区域 | `MFSmallWindowShellPresenter.m` |
| 回全屏 | 冻结、Workspace 请求、owner 观察、拆旧 Shell | `MFSmallWindowService+FullscreenHandoff.inc`、WorkspaceHandoffTransaction |

当前全屏上划路径：

```text
原生 Home 手势与自定义候选并行
→ 自定义轨迹达到阈值后取得手势所有权
→ Began 只记事件；Changed 不驱动画面
→ Ended 才调用 fullscreenShrinkHandler
→ Router 选择初始角色
→ 查询 owner / 选择 native backend
→ 准备 Scene/presenter 与工作区交接
→ 在隐藏状态把 Shell 放到 Mini 终点
→ 显示/淡入 Shell
```

这条链可以实现“松手后最终出现 Mini”，但没有提供一个由手指连续驱动的全屏到 Mini 画面。

当前轻量回全屏路径：

```text
白条提交全屏意图
→ snapshotViewAfterScreenUpdates:NO
→ 隐藏真实 host、显示冻结快照、关闭 Shell 输入
→ 撤销 Session 保护
→ 发 Workspace 请求
→ 每 50ms 观察 owner，最长约 15 秒
→ 成功后释放旧浮动资源；超时也进入拆除路径
```

这里的冻结画面与系统原生全屏动画是两条分别推进的过程。当前没有统一的可见姿态进度，也没有覆盖全过程的目标画面/底层工作区呈现确认。

## 4. 确认的问题与需要区分的风险

### A. 缓存身份覆盖了原生 owner 事实——确认 Bug，优先修

[OpenPipeline](../../SmallWindow/Service/MFSmallWindowService+OpenPipeline.inc) 143 行附近的 `exactRetainedBackgroundTask` 只验证缓存对象、Scene、handle、process 身份，没有证明后台状态；280 行附近却把它用于排除 WorkspaceFull。

[FullscreenHandoff](../../SmallWindow/Service/MFSmallWindowService+FullscreenHandoff.inc) 成功回全屏后也把 preservedSession 放进 `retainedBackgroundTasks`，所以缓存名与实际角色并不一致。

执行当前生产表达式和实际 OpenRoute 的受控结果：

```text
authoritativeWorkspaceFull=1 cachedIdentity=0 classifiedFullscreen=1 route=exact-owner-handoff
authoritativeWorkspaceFull=1 cachedIdentity=1 classifiedFullscreen=0 route=direct-system-scene
```

13:00:46 的原始记录同时给出 frontmostBundleIdentifier=com.tencent.xin、frontmostResolutionState=application、targetSceneForeground=1、targetSceneSafelyNotForeground=0；不是仅凭枚举名称推断全屏。这与上述受控结果一致。应先按权威 owner 分类，再用缓存帮助复用身份；后台状态必须单独读回。不能用“本地持有了任务”推翻“系统当前由它全屏显示”。错误 generic 路线还可能进入非 exact 的启动占位分支，已运行 App 的角色切换不应再出现冷启动表示。

### B. 没有连续的全屏手势画面驱动——确认设计缺口

[Launcher](../../SmallWindow/Interaction/MFSmallWindowLauncherController.m) 2086 行附近：Began 只记录，Changed 直接返回，Ended 才发请求。

[FullscreenShrink recognizer](../../SmallWindow/Interaction/MFFullscreenShrinkGestureRecognizer.m) 418 行附近，也只在状态还是 Began 时设置一次 Changed，尚不具备为连续画面驱动持续发出 Changed action 的完整路径。

[Presenter](../../SmallWindow/Presentation/MFSmallWindowShellPresenter.m) 的初始 Mini 则先隐藏并摆到最终锚点，再 reveal；reveal、Mini/轻量转换、贴边恢复各有独立时长的动画。调整某个 spring 时长无法弥补手势进度没有连到画面的缺口。

### C. “租约还在”与“保护仍生效”脱节——确认实现不一致

[TaskLifecycleBridge](../../SmallWindow/Scene/MFSceneTaskLifecycleBridge.m) 的 `beginProtectingSceneObject:` 和 `beginProtectingSession:` 都写同一组 protectedObjects / protectedSceneIdentifiers。`stopProtectingSession:` 无条件移除这些项，不检查同一 Scene 是否还有其他 token；相反，`stopProtectingSceneLeaseToken:` 会检查其他租约和 Session。

执行实际生产方法的结果：

```text
before: tokenPresent=1 sessionCount=1 effectiveProtection=1
after stopSession: tokenPresent=1 sessionCount=0 effectiveProtection=0
```

`MFSceneExecutionLease` 包装的是这套 TaskBridge 保护，并不是独立的系统进程执行断言。其 active 字段能仍为 true，而 hook 实际查询已不保护。回全屏本来就要允许系统接管，但这种“隐式一起撤销”让执行、渲染、暂停保护和持有身份混为一谈。需要明确有效保护模式和引用计数；不能简单把所有保护永久打开来阻拦系统 Workspace。

### D. 接管完成与画面完成未合并——确认缺口

[WorkspaceHandoffTransaction](../../SmallWindow/Scene/MFWorkspaceHandoffTransaction.m) 139、424 行附近，核对 exact Scene/handle/process、前台/可见性、Workspace 路由事件及前台切换，并要求连续样本。这些身份检查应保留。

但它没有确认目标原生 presentation 的最终显示几何、可呈现内容及底层工作区画面已准备好。身份/生命周期通过不能自动作为旧视觉载体可以删除的唯一条件；反过来，动画播完也不能代替系统 owner 提交。

[Environment](../../SmallWindow/Service/MFSmallWindowEnvironment.m) 923 行附近实际发的是 `LSApplicationWorkspace.openApplicationWithBundleID:`，请求参数是 bundle，并不携带手势进度、画面姿态或 exact Scene 选择；后面的 exact Scene 是事后验证。当前 ABI 可调用不等于已经取得可交互的全屏转场合同。对已运行且被浮动承载的 Scene，应验证系统请求是否真的触发接管，而不是只接受“打开应用”的请求。

目标画面的可靠呈现回执/等价证据必须针对本机系统进一步验证，不能凭空编造一个私有 selector，也不能仅用 CALayer 数量或黑色像素比例判断内容就绪。

### E. 超时中止复用了“接管成功后”的释放流程——确认恢复合同不完整

[FullscreenHandoff](../../SmallWindow/Service/MFSmallWindowService+FullscreenHandoff.inc) 312 行附近，owner 尚未确认时也调用 `closeAfterWorkspaceCommitWithCompletion:`。当前实现倾向于避免旧浮动 owner 重新出现，但缺少“恢复到哪一个可操作稳定状态”的完整结果。

298 超时样本确实处于 Scene 后台、contentState=0；此时销毁旧载体不能证明新画面可用。应拆开成功提交后的清理和失败恢复。恢复时按当前权威 owner 决定保留/恢复哪一方，不能无条件重新激活旧 App，也不能无条件丢掉两边。

### F. 全屏缩小的目标角色随容量分支改变——确认业务行为，需要统一

[Router](../../SmallWindow/Service/MFSmallWindowService+Router.inc) 439 行附近：

| 已有轻量 | 已有 Mini | 当前行为 |
| --- | --- | --- |
| 无 | 无 | 设置目标的 initial Mini |
| 有 | 无 | 旧轻量变 Mini，目标按普通打开处理 |
| 无 | 有 | 目标按普通打开处理 |
| 有 | 有 | 拒绝，保持当前全屏 |

这不能保证“上划这个 App，就是把这个 App 变 Mini”。设计应把 targetRole=Mini 作为明确意图，再统一处理占位冲突。建议按统一置换策略将旧 Mini 停回后台；若选择维持容量拒绝，则必须在可见接管前拒绝并连续回到源画面，不能中途换成轻量角色。

### G. 原生资源仍混在单例观察器中——跨 Scene 生命周期风险

SceneOwnerHandoffController 同时维护观察数据和一套全局 retainedLayerTarget / retainedLayerPresenter / activeSceneSurfaceHandoff，创建另一个来源时有 replaced presenter 的停止保护、deactivate、invalidate 路径。与 Registry 支持多个独立浮动 Scene 的模型并不对称。

应把准备及已 claimed 的资源归入对应 Scene/request，观察器负责提供事实，不直接释放别的业务会话资源。当前源码存在值得检查的跨 Scene 替换路径；本轮没有做 A/B 双会话实机复现，不把它直接说成当前每次黑场的已证实原因。

### H. 转场中的再次操作可能从模型终点起步——连续性风险

轻量/Mini 动画允许交互；Mini 拖动已有读取实际 presentation frame 的处理，但顶部拖动和角缩放仍会读取 model center/currentScale。动画尚未结束时，model 已是终点，用户看见的画面还在途中。新操作若从 model 起步就可能跳位。

统一动画驱动应从当前 presentation pose 与速度接续，并停止旧驱动；持久化只写用户最终稳定布局，不把过渡姿态写进偏好。

## 5. 推荐的设计

保留已经有效的 Router、SessionContext、Registry、原生 Scene providers、角色几何与平台隔离。新增/提炼的重点是每次请求的转场协调与同一画面的视觉驱动，而不是另建一个全局大状态机。

### 三个相互配合的控制面

1. **业务与原生事实**：请求的源/目标角色、exact Scene 身份、当前 Workspace owner、请求 generation。缓存仅提供可复用身份。
2. **画面进度**：当前可见位置、缩放、圆角、透明度、控件显隐。所有同时属于该次切换的画面使用同一个进度 p。
3. **资源与输入**：哪些租约仍有效、哪些系统生命周期动作被允许、源/目标/底层画面是否可用、当前触摸归谁。

```mermaid
flowchart LR
    I[手势或点击：明确目标角色] --> T[每个 Scene 的转场对象]
    T --> V[一个视觉驱动：跟手进度与当前可见姿态]
    T --> N[原生交接：准备与 owner 事实]
    T --> R[资源与输入：有效保护和独占权]
    V --> G{目标画面 + 底层工作区 + 原生 owner + 输入均就绪}
    N --> G
    R --> G
    G --> C[提交稳定角色，再释放旧载体]
    G -->|失败或被新意图打断| B[按当前权威事实恢复稳定态]
```

建议每个转场至少绑定：transitionID、Scene/handle/process 身份、sourceRole/targetRole、generation、方向基准版本、source/target/current pose、source/target 租约、实际有效保护状态、owner/画面/输入准备状态。

### 连续画面的规则

- 全屏上划的候选阶段即可为 exact source 准备必要对象；普通 Home 意图不应被提前抢走。真正认领 Mini 手势时必须已有可接续的画面。
- 认领时从当前真实可见姿态接续，不假定画面还在完整全屏位置；认领后由一个驱动控制，不让系统 Home 动画和另一段自定义缩小动画互相覆盖。
- 跟手阶段 p 连续变化，位置与缩放由同一 p 求值。内容保持原生比例，不能为了线性轨迹拉伸宽高。可用 `center(p)=lerp(sourceVisibleCenter,targetCenter,p)`、`scale(p)=lerp(sourceScale,targetScale,p)` 表达；宽高都由 native content size 乘同一个 scale，方向通过独立且版本化的基准变换处理。这里的 source 是当前可见姿态，不是 model layer 中已经写入的终点。
- 松手后从当前姿态继续吸附，不能重新隐藏再在 Mini 锚点淡入。Mini↔轻量也使用同一存活的 Surface。
- 正常路径保持真实内容存活；冻结快照不再是轻量回全屏的默认主路径。若某个系统重绑定阶段必须临时保留最后一帧，需要明确而短暂的使用范围和恢复终点，不能把它当作持续保活。
- 源画面、目标画面、底层 Home/App 工作区都需要考虑。只有 Mini 本身显示正常而底层是黑底，同样属于失败。
- 中断、反向、第二根手指、App 切换、锁屏及方向变化要有明确的取消或接续规则；旧 callback 不能修改新转场。已发出的系统调用不能靠 generation 宣称取消，沿用现有 issuance gate 和串行收尾。

## 6. 所有状态的业务规则

| 转换 | 应有的视觉过程 | 生命周期要求 |
| --- | --- | --- |
| 全屏→Mini | 原画面跟随手势连续缩到指定侧；松手吸附 | 原生 source 仍有效时准备 target，工作区接管与视觉提交协调 |
| Mini→轻量 | 从 Mini 当前姿态连续展开 | 同一 Scene/Surface，不重新启动 App |
| 轻量→Mini | 从当前姿态沿白条对应方向缩小 | 同一 Surface；目标角色固定为 Mini |
| 轻量→全屏 | 当前真实画面连续扩展到原生全屏 | 目标原生显示已准备好才撤旧浮动载体 |
| Mini→贴边 | 当前画面连续收进对应边缘 | 动画结束后才降低/停放不再可见的内容资源 |
| 贴边→Mini | 从边缘接续拉出 | 开始展示内容前确保实际 Surface 可用，不能先拉出空壳 |
| 关闭 | 完成可见收回并立即撤销该窗口输入 | 当前 Workspace 保持；后台提交与回全屏清理是不同合同 |
| 中断/反向 | 从当前看见的位置接续或退回稳定态 | 取消未发出动作；已发出动作按原身份完成并禁止过期回写 |

转场期间内容触摸不能同时归属两个 owner。管理手势只归一个转场对象；键盘与 Dock 按目标角色交接，不成为保活标志，也不能在过渡几何错误时拦截底层触摸。

## 7. 横竖屏设计

继续区分物理工作区方向、App 原生内容方向、展示角色，不能靠 App 包名或单个宽高比较替代系统方向合同。

- 竖屏工作区的竖向内容：下方白条。
- 竖屏工作区的横向内容：横向比例的小窗，下方白条。
- 横屏工作区的竖向内容：竖向比例的小窗，右侧白条。
- 横屏工作区的横向内容：横向比例的小窗，下方白条。
- 内容方向变化应来自当前页面的原生方向/geometry 请求，不能永久缓存最初打开时的 App 方向。视频播放进入横屏、退出播放恢复竖屏也要纳入后续矩阵。
- 转场期间方向基准可能变化，尤其全屏横屏 App 退到竖屏 Home。应给该次转场固定且版本化的参考坐标，逐帧转换到当前显示空间；基准变化时明确重基或取消，不能把旧坐标直接当新屏幕坐标。

固定坐标、手势进度和 native host 变换的实际控制点，需要按本机 21B91 框架能力核对。几何动画可以实现，不代表真实跨 owner 渲染已经得到保证。

## 8. 路线选择与实施顺序

可选路线：

- **继续松手后打开、拼接固定动画**：改动较小，可以修复局部错误；无法覆盖本次明确的跟手连续目标。
- **推荐：每 Scene 的统一转场协调 + 单一视觉进度驱动**：复用已有原生获取能力和角色几何，重新明确事实、资源和提交边界；可以为所有角色建立同一套连续性规则。
- **更深接入原生 Home/AppSwitcher 交互动画**：视觉可能更贴合系统，但依赖具体私有实现，需要先验证稳定的控制点及兼容范围，不能凭名称或旧版本文档直接接入。

推荐按以下顺序实施，避免把所有变化混进一个无法定位的包：

1. **修正事实和角色**：当前 owner 优先于缓存；保留身份与后台状态分开；手势目标角色固定；占位冲突使用统一策略。先证明连续往返不会因缓存改变 native route。
2. **收敛保活与资源所有权**：按 Scene/租约计数，区分“持有”“当前有效保护”“允许 Workspace 接管”；observer 不越过业务 Session 释放资源；成功提交和失败恢复分开。
3. **核对原生呈现控制点**：验证目标显示与底层工作区的就绪证据、可在何时取得连续 Surface、如何与原生 Home 进度衔接。使用 exact 身份和系统方法体/ABI，不猜 selector。
4. **先做一个完整跟手原型路径**：竖屏微信全屏→Mini→轻量→全屏，包含取消、反向、停留和第二轮。目标是同一 Surface 连续运行，不是动画模型单独好看。
5. **将稳定角色切换迁入同一驱动**：保留已有尺寸、白条方向和吸附规则，替换散落的重新摆位/淡入/冻结逻辑；重用有效的几何函数。
6. **覆盖方向和多 Scene**：竖屏 Home 上横向内容、横屏 underlay 下两种内容、页面内部方向变化、A/B 角色占位、键盘、锁屏和系统切换。

不需要推倒冷启动、QQ/微信/抖音会话适配等已验证模块。已运行 App 的角色切换与真正无 Scene 的冷启动必须保持不同入口，防止把启动占位混进热切换。

## 9. 验收不能只看“最后到了哪个状态”

每条路径同时记录：原生身份、source/target/underlay 可用性、实际有效保护、可见姿态 p、输入 owner、最终提交/恢复、资源释放。用统一 transitionID 把它们连起来。

- 全程没有框架自身制造的空壳、黑底工作区或启动占位插入。
- 跟手阶段没有默认位置回跳；连续操作从实际可见姿态接续。
- 系统接管后触摸正确，旧载体不残留；失败有可操作的稳定终点。
- 第二轮和停留之后仍可切换，不依赖一次性缓存或短计时窗口。
- 多个 Scene 的资源互不误释放；关闭/后台不无限保活。
- 性能按本机实际显示节奏测量。当前录像 30fps 不能证明设备 60/120Hz 帧耗时；反射、层遍历、快照和高频日志是需要测量的热点，尚不能把全部卡顿归因于某一项。

## 10. 当前交付状态

本轮已完成两个视频的分段抽帧、298 新日志筛选、实际路由表达式与保护方法的受控复现，以及上述代码/业务/设计分析。证据和 probe 源码在 `device-access/transition-review-20260908/`。

手机仍为 298，间歇黑场尚未修复，横屏的完整连续动画也未重新验收。此文提出的是下一阶段统一方案，不能把 297/298 局部修正或先前“正常”的单项反馈扩大成全部状态已完成。
