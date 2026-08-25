# MeiFlow 项目文档（当前事实）

更新日期：2026-08-25
源码版本：`0.8.8` / runtime build `808` / report schema `68`
`0.8.8-44` 已由用户确认独立键盘可下沉显示；45–47 的几何、临时 frame 和系统收回问题由 48 的正式 frame/rebase/重获取边界收窄，仍保留键盘专项真机状态。`0.8.8-42` 已被透明键盘、输入阻断及两次 SpringBoard watchdog 否定。`0.8.8-50` 已由用户确认微信通知下拉直接进入对应会话小窗；`0.8.8-51` 的固定/常用/黑名单与原排序由用户确认无问题。52 的未读实参崩溃由 53 改为已校验内部 username；54 的 Dock 空态由 55 的 CFBoolean 装箱修复；56 的 handle-only delta 由 57 锁定微信事件 ABI，58 改为 MMNewSessionMgr 事件驱动并统一蓝/绿 `2pt`，用户按 A→B 流程确认功能无问题。已验证功能基线：B-001=`0.8.8-7`、B-002=`0.8.8-5`、B-004 第一阶段=`0.8.8-2`、B-007 恢复链=`0.8.8-33`、B-005/B-006 与 Dock 唯一身份/排序/固定合同=`0.8.8-36`
当前设备已安装148。148真机确认正常full-screen presenter有`852×393` presentationView和4个`CALayerHost`；Home owner nil setter前remote=1、setter返回后同对象remote=0，随后弱引用归零，旧presenter复用关闭。小熊猫请求的系统`UIScenePresentationManager`随后成功创建`sceneID:com.tencent.smoba-default` presenter，自动成为prioritized且`liveBinding=1/bindingFailures=none`；但Scene/parameter=`852×393`、host/client=`393×852`，故只剩PresentationContext native geometry未知。149源码候选无条件记录Manager ABI/route decision，读取context已知/枚举method/ivar和值，并记录`sceneID:` presenter root/ApplicationSceneView/CALayerHost transform；不新增setter或frame/owner mutation。完整目标测试和首次Final arm64e编译已通过，尚未安装/取证。113抖音唯一high-level global transfer保持已验收冻结状态。
正式运行基线：iPhone16,1 / iOS 17.1.1（21B91）、arm64e、Theos/RootHide 注入；部署目标为 iOS 17.1，包依赖与 `%ctor` 精确门共同拒绝其他系统版本

> 本文是当前源码的事实基线。结论优先来自可执行入口、调用链、状态机、配置和持久化实现；注释、README 与历史实验只作为辅助。本文中的“已接线”不等于“真机 E2E 已通过”。只有确定性功能完成实机复现、日志/报告/录屏（按需）对时后，才把结果从 `docs/DEVELOPMENT.md` 移入本文。

SmallWindow 149 的当前职责、不变量、生命周期审计和验收矩阵见
[`SMALL_WINDOW_ARCHITECTURE.md`](SMALL_WINDOW_ARCHITECTURE.md)。

## 1. 产品边界与构建形态

MeiFlow 不是独立 App、Web 前端、后端或网络服务，而是注入 SpringBoard、UIKit 普通 App、微信、QQ 与抖音精确版本进程的 Theos tweak。`MeiFlow.plist` 只声明 `com.apple.springboard` 与 `com.apple.UIKit` 注入；`Makefile` 的生产清单将 Barrage、QuickReply、SmallWindow 和 PreferenceLoader 资源编译/打包到同一产品中。`MFRuntimeSupport` 在任何 hook、transport 或 service 启动前精确要求 iOS 17.1.1；不匹配的注入进程记录 `runtime-support/process-skipped` 后直接返回。

真实进程入口在 `Tweak.xm:%ctor`：

```text
SpringBoard
  -> MFBridgeTransport server          通知弹幕 IPC
  -> MFQuickReplyTransport server      独立 QuickReply IPC
  -> MFQuickSessionDockCoordinator     Dock 投影与 ACK 选择
  -> MFKeyboardCarrierController       屏幕级键盘独立承载事务
  -> MFNormalAppLaunchObserver         普通 App 启动只读诊断
  -> MFSmallWindowService              延迟启动的小窗根路由
  -> BBServer                          通知弹幕捕获
  -> SBNotificationBannerDestination  通知下拉小窗入口

普通前台 UIKit App
  -> MFForegroundBarrageClient
  -> MFBarrageController
  -> MFBridgeTransport keyboard client
  -> MFSmallWindowSceneOrientationClient（仅约束为单一横/竖方向族时请求公开 Scene geometry）
  -> UITextEffectsWindow/UIWindowScene/_UIRemoteKeyboards hooks

精确微信进程 com.tencent.xin
  -> MFWeChatQuickReplyProbe（精确版本门与进程编排）
  -> MFQuickReplyTransport client
  -> PassiveNavigation / SessionInventory / UnreadEvent probes
  -> MFWeChatConversationAdapter
  -> MFWeChatExistingSurfaceConnector

精确 QQ / 抖音进程
  -> MFObservedPlatformQuickReplyProbe
  -> MFPlatformQuickReplyTransport client
  -> 当前代完整库存、value rebind、受限头像补齐与平台激活/ACK
```

三条产品链共享注入入口，但跨进程边界并非完全一一独占：Barrage 端口同时承载普通通知
事件、前台状态和键盘 externalization 状态；QuickReply 使用另一受限端口/profile，微信协议
占用 message ID 1，QQ/抖音平台协议占用 100–104。三平台的 generation、nonce、Store、
pending activation 和 native anchor 仍相互隔离。

| 链路 | 输入 | 跨进程边界 | 输出 |
| --- | --- | --- | --- |
| Barrage | BulletinBoard 通知 | `com.xcode.meiflow.ipc` + Darwin 唤醒 | 前台 App 既有 host window 内的不可交互弹幕 |
| SmallWindow | Launcher、通知下拉、手势、设置 | SpringBoard 私有 Scene/Workspace ABI + exact Scene keyboard state | 实时 App shell；44 同级非 key 键盘 carrier；45 共用 scale-relative 交互几何 |
| QuickReply | 微信完整 inventory；QQ/抖音当前代原生会话观察/重绑定；通知唯一身份 | 同一受限 Mach 端口的微信协议与 QQ/抖音保留消息段 + Darwin 命令通知 | 三个平台独立 Store/generation/nonce/anchor/connector；Dock 点击或通知精确会话必须 settled ACK |

仓库没有独立后端、socket、数据库、CoreData 或 NSXPC 调用；跨进程只使用 CFMessagePort/mach name 与 Darwin notification。94不为QQ/抖音启动插件自己的头像`NSURLSession`：QQ调用当前App的ProAvatar memory/path/UIImage completion，抖音把App模型提供的最多4个HTTPS候选交回`AWEIMAvatarUtility`，插件侧只做身份single-flight、全进程并发2、后台取消、App默认占位图过滤、32KiB规范化与批量Store发布。该链不承载通知正文或消息发送。权限依赖包内libSandy profile和RootHide路径，不能把文件存在误判为进程已获权。

## 2. Barrage：通知到前台弹道

真实调用链：

```text
BBServer publishBulletin:destinations:
  -> 过滤 MFAppRegistry 中的 section
  -> MFNotificationEvent（去除系统对象引用）
  -> SpringBoard 有界队列（约 3 秒、最多 40 条、bridgeSequence）
  -> Darwin notification（仅唤醒）
  -> 客户端按 lastSequence 拉取后续事件
  -> MFForegroundBarrageClient（active scene/方向/host window 门）
  -> MFBarrageController
  -> 既有 host window 内透明、不可交互 UIView
```

- `MFBridgeTransport.m` 的服务端按 sequence 提供二进制 plist 事件，过期事件自动清除，不把通知正文落盘；客户端串行拉取队列并回主线程交付。
- 前台客户端只在 active foreground scene、可接受的横屏几何和已有宿主 window 条件满足时绘制；失活调用 `cancelAndClear`。
- `MFBarrageController` 的队列上限为 40，最近 ID 去重上限为 128；`animationGeneration` 使失活后的迟到 completion 不能复活旧动画。
- renderer 复用已有宿主 window，不创建第二个 App `UIWindow`，不旋转宿主、不改变 root controller。
- SpringBoard 侧 profile apply 使用 loader gate，动态加载不应在 transport 状态锁内执行。

## 3. SmallWindow：真 App 小窗

### 3.1 根路由、角色与资源

`MFSmallWindowService` 只在 SpringBoard 运行；`sharedService` 创建根路由，`start` 注册系统观察与 Launcher 输入。它维护：

- 每个 bundle 一个不可换绑 worker、SceneProvider、LaunchRepresentationProvider、SessionContext 和 OpenTransaction；
- bounded report store（current 512 KiB、history 2 MiB、最多 8 条）；
- `MFSmallWindowSessionRegistry` 的硬约束：最多一个 `Interactive`、最多一个 `Mounted`（`Mini`/`EdgeHidden`）；`WorkspaceFull` 是正交的系统 owner 状态，不是第三个 floating role；
- 普通用户 open 采用 latest-wins 合并，只额外保留内部 interactive-replacement replay；close
  请求按 bundle 去重。拒绝、身份不一致、owner/surface 不完整均 fail-closed。

第一阶段行为保持拆分已将无实例状态的 state/presentation 名称映射、锁屏恢复 readiness 判定、process/object token、owner/underlay/SurfaceLease 快照和诊断压缩迁移到 `MFSmallWindowServiceSupport`。当前又把 `MFSmallWindowService` 的方法体按 Router、OwnerResolution、LockRecovery、Handoff、Close、Reporting 拆为同一编译单元的内部职责分片；原 `.m` 保留私有属性、forward declaration、callback 和 include 顺序，因此 class、selector、状态布局、generation gate 与执行顺序不变。源码护栏先展开 `.inc` 再检查完整方法。该阶段改善阅读/修改隔离，不声称已经形成可独立链接的子模块。

`MFObservedPlatformQuickReplyProbe` 同样按 QQ topology/inventory、Douyin selection/adapter、Avatar、Unread、Activation 拆为同编译单元分片。所有 file-static offset、IMP、hook predecessor、App exact-build 门和原生调用仍属于原 translation unit；这一步不合并平台状态，也不改变 transport、Store、snapshot 或 ACK。

路由选择先生成 selection plan，再做 victim 关闭、interactive demote、role exchange 或新 worker admission。异步 completion 必须校验 bundle、record、operationGeneration；迟到回调直接丢弃。

### 3.2 Scene、surface 和 presentation

worker open 从 `SmallWindowEnabled` 和 owner-resolution 单飞门开始，严格解析 `SBSceneManagerCoordinator.mainDisplaySceneManager -> externalApplicationSceneHandles`，要求唯一 `sceneID:<bundle>-`、Scene/handle/clientProcess 对象和可用 ABI。

`MFSceneSessionProviderIOS17` 是适配私有 SpringBoard ABI 的边界层：调用前检查 class、selector、类型编码、参数数量和实现镜像；优先复用唯一现有 handle/Scene，必要时才使用已核对的 conditional entity initializer。生产冷启动由正常 Workspace 建立首个 system-owned Scene；Provider 的 direct cold-create 不在生产 owner-resolution 路由中。目标 App 已有 Scene/handle 时禁止创建第二 Scene。

open 顺序为：

```text
prepare session
  -> attach host
  -> 等待 client layer/live surface readiness
  -> reveal shell
  -> Coordinator 状态提交
  -> Registry/SurfaceLease commit
```

128 将上述链统一为 target-native Scene 模型。`MFSmallWindowNativeSceneGeometry` 只负责从 fixed
display、安装方向策略和 exact existing Scene 解析目标 App 原生 frame；物理底层是横屏还是竖屏
不再改变该 frame。`MFSmallWindowPresentationGeometry` 只负责物理 display slot、Panda/rail/Dock、
严格 aspect-fit content、Lightweight 与 Mini 锚点。由此四种组合共用同一条 owner/provider/
presenter 生命周期：竖→竖、竖→横、横→竖、横→横都只创建或复用一个目标 Scene、一个
Presenter 和一个原生 hostView。App 始终按完整原生尺寸布局，Shell 只让 WindowServer 等比缩放；
不裁切、不非等比拉伸、不旋转 client pixels、不创建第二 Scene。

126 的旧 CrossAspectBootstrap Transaction、专用 SessionContext 状态和 direct cold factory 路由已从
生产源码删除。当前冷态先由正常 Workspace 生成唯一 primary Scene并完成App自身方向协商，在有界
transition cover下绑定其exact Scene/handle/process；Home owner释放后，133从verified transition
parameters构建target-native mutable Scene settings，验证parameter frame/display/identity后立即执行
`FBUpdateSceneTransaction`，再在transaction completion、lifecycle ready和Presenter host三阶段回读。
已有唯一、完整、已释放的系统后台Scene即使没有retained MeiFlow session，也直接走同一exact owner
transaction，不再重复Workspace或读取不存在的background `scene.mutableSettings`。
Lightweight/Mini/EdgeHidden 共享一份 geometry snapshot 和 display basis，Mini 不再使用裸 scale
绕过横屏变换，稳定 Mini/EdgeHidden 也会响应 display 变化。关闭仍是 presenter release + exact
Scene system background，不 kill App、不销毁系统已有 Scene。

`MFSmallWindowCoordinator` 状态为 `Closed -> Opening -> Lightweight -> Mini/EdgeHidden -> Closing`；`MFFlymeWindowShellPresenter` 在 SpringBoard 主 `UIWindowScene` 中创建透明、非 key 的 overlay window，并把真实 host view 放入 shell/contentCard；它不另造目标 App 的第二 Scene。`MFSmallWindowSurfaceLease` 只允许 `None/Floating/WorkspaceFull` owner，generation 从 Prepared 到 SourceReleased 再 commit/cancel。当前源码把正式位置/比例来源统一为 `SmallWindowGeometry.Global.*`：Lightweight 共用 center/scale，Mini 与侧边小窗共用 Y/side；旧 per-bundle component 只在对应 global component 尚不存在时作为一次升级回退。三态转换与双窗角色交换会在 commit 前重读相应全局 component。

锁屏不会保证 remote layer 与 Scene identity 同寿命：61 真机中 Scene/handle/process 不变，但解锁时 contentState 先变 0、layerCount 随后归零，旧 host alpha 仍为 1，形成约 1.3 秒黑帧。62 在锁定 exact live generation 内用 Presenter 已有 in-memory snapshot 进入 FrozenHandoff；raw/shared lock 明确 unlocked 且 background/content loss 出现的第一个样本立即 same-Scene rebind。replacement host 隐藏在 snapshot 后，只有 exact structural frozen binding、live descendants、ready/contentState 2/layerCount、Scene/handle/process 全成立才 thaw 并恢复输入，再走原 floating contract；用户与两轮日志已确认该链对 Interactive Lightweight 生效。62 Root 当时只从 `focusedRecord` 建立一个 witness，因此双小窗的 Mounted Mini/EdgeHidden 未被覆盖。63 当前源码在 lock sample 0 分别冻结唯一 Interactive 与唯一 Mounted，并按角色有序执行同一 rebind/thaw 合同；该双角色扩展仍待目标设备验证。Snapshot 不是长期 UI 或输入替代；重新锁定、Scene destroy、身份漂移和有界失败均禁止 reveal。

`frame`、`transform`、`windowLevel`、AppSwitcher 卡片、`presentationView` 或单次 Home completion 都不是成功证据。只有 process/Scene/handle、presenter、client live surface、input contract、SurfaceLease 和 Workspace route 在同一 generation 对齐，才允许 reveal/commit。

目标 App 的小窗方向不再从 SpringBoard 当前桌面宽高反推。SpringBoard 通过 runtime-checked
`LSApplicationProxy.bundleURL`（同身份 `LSApplicationWorkspace` 只读回退）读取目标 bundle 的
`UISupportedInterfaceOrientations~iphone` / 基础键；只有声明严格限制为横屏族或竖屏族时，
才用 `UIScreen.fixedCoordinateSpace` 计算 target content size，混合方向或声明不可读时保持
unresolved。该 policy 是布局输入，不再写 FrontBoard `interfaceOrientation`、不再按目标比例
改写 Scene frame，App 进程也不再安装 `requestGeometryUpdate...` 客户端。

117 真机证明 target=`852×393`、App key window=`852×393` 时，初始 system presenter host 仍可为
`393×852`；把这个旧 host 旋转后会保留其内部 portrait 裁剪，形成黑块、局部画面和反向内容。
118 已删除 hosted-surface rotation。`MFForegroundBarrageClient` 仍按 App 内真实 key window 绘制
横屏弹幕，并把同一采样扩展为 exact `_scene.identifier`、公开 `UIWindowScene.interfaceOrientation`、
window bounds 与 geometry generation；SpringBoard trust boundary 严格白名单/新鲜度验证。

受限目标方向与 host 不匹配，但 App window 已达到目标比例时，Service 最多一次调用 Coordinator
的 opening-only `refreshOpeningNativeOrientationSurfaceWithCompletion:`。Session 只释放旧 floating
presenter，并在下一主队列周期从同一 Scene 的 `uiPresentationManager` 创建 replacement；不调用
`MFSceneSessionCommitSystemBackground`，不写 foreground/backgrounded。Coordinator 和 Session
双层回读同一 Scene/handle/application/client process。Provider 已有 layer snapshot 的 `contextID` 作为原生
surface generation；reveal 同时要求 exact client orientation、replacement contextID、replacement
host aspect、display mapping、live binding 和 staged geometry。Presenter 只做 aspect-fit scale，
12 秒仍不闭合则 `client-native-orientation-surface-timeout`。稳定态 `rebindActiveSurfaceWithCompletion:`
仍只供已提交窗口/锁屏恢复使用。这一顺序来自 118 前 TrollOpen 对照
日志中同 Scene 的旧 context `0x6639CD79` 被删除、新 context `0x67D875A4` 提交、随后 UIKit 原生
进入 `landscapeRight(3)` 的实机证据；生产代码不加载或调用 TrollOpen。

### 3.3 Launcher、More 与 Dock

`MFSmallWindowLauncherController` 创建非 key 的 `MFPassThroughWindow`、panda orb 和 transient More panel。横屏 orb 首次点击 reveal、再次点击打开 More；竖屏底角全局 pan 展开 fan menu。Panda 的左右贴边现在要求 SpringBoard 三个已校验方向 getter 对 exact left/right 无冲突，再以 `UIScreen.coordinateSpace` 和 `UIView` 的 `UICoordinateSpace` 双向换算物理屏幕点；中心点回环误差必须不超过 1pt。只得到“横屏”布尔、方向源冲突或坐标空间回环失败时隐藏 Panda，不再把 overlay 本地 X 轴猜成物理左右。More 每次打开都会 reload typed catalog，App/Function 两页支持最多 5 个快捷项、动态应用可见性、A–Z/# 索引、管理态拖拽排序。Function“微信扫一扫”仅向 `weixin://scanqrcode/` 发起系统 URL 打开；system accepted 不等于目标页面已可见。

118 保留 116 的物理横屏工作区，不再使用旧的“两次点击 + 居中 More/横向底部 Dock”呈现。Panda 固定为物理左侧半隐藏入口；单击切换一条竖向可滚动快捷栏，内容固定为最多 5 个已添加 App 加末尾第 6 个省略号。大 Lightweight 使用独立物理槽位，基准 852×393 下 rail=`x36/w40/y5/h383`、shell slot=`x79/w191/y5/h383`。Panda、rail、More、头像 Dock 和 shell 不再按 orientation 枚举各自旋转，而是把物理 display 原点/X轴/Y轴经 UIKit 转入各 overlay，以验证后的统一坐标基呈现。微信/QQ/抖音的 authoritative、renderable Quick Session Dock 出现后，Launcher App 栏隐藏，Presenter 的竖向头像 Dock 原位占用同一 rail；无头像 Dock 的 App 继续保留 App 栏。竖屏 fan、More、横向头像 Dock 保持原合同，微信头像 activation 没有在 118 修改。

普通 Launcher App意图与backend Scene事务已分层：Root Router只保存一个latest-wins `pendingLauncherIntent`。60已证明transition中手势/选择可立即captured，瞬态CoverSheet/Switcher改为generation-bound 100ms recheck；永久取消只用于数据/开关无效或10秒TTL到期。61曾用五秒`manualCloseParked`实现同bundle原Presenter秒恢复，但69真机证明这会隐藏UI同时保留App前台和声音，且Mini/EdgeHidden语义不同；70已完整删除该状态及重放分支。当前相同App重开与跨App打开一样，先等待旧Scene真实后台，再走exact retained hot restore/普通owner resolution。Launcher CoverSheet例外仍只在实际`locked -> unlocked`后3秒、无Control Center/Switcher且CoverSheet连续未hidden时成立；视觉层级不提高。锁屏FrozenHandoff属于独立恢复事务，不再与manual close共享“停车”概念。

当前源码把持久小窗与可见 Launcher 控件放在同一个 Dock 之上的窄层级带：目标设备已观测全屏 App level `1`、FloatingDock level `25`；shell base 为 `25.01`，startup 为 `25.02`，Mounted/Edge 为 `25.03`，fan/More/orb 为 `25.05` 或运行时 `dock+0.01` 的更高者。数值不完全相同是为了让 fan/More 控件不被小窗自身遮挡；这些窗口仍不抢 key。真正 AppSwitcher 不是靠继续升高 level 处理，而是必须同时满足 semantic authority active 与精确 switcher application-key 证据后，统一关闭 Launcher/Shell 的 alpha 和输入。该 `0.8.8-37` 源码合同尚待目标设备验收。

`MFFlymeWindowShellPresenter` 内的 `MFQuickSessionDock` 只在 host revealed、非 Mini/EdgeHidden、非 transition/switcher 时显示。Dock 五槽、3 秒长按固定、头像下滑确认拉黑和横向滚动均为 UI 行为；`MFQuickSessionDockCoordinator` 不从持久 Store 直接投影头像：新 generation、空/不完整/部分解码快照直接显示空 Dock，只有当前目标平台进程的非空完整快照才显示并允许交互。点击只发送 opaque handle activation，4 秒 TTL 内收到精确 ACK success 才更新 selected。生产 Coordinator 直接调用纯函数 `MFQuickReplyProjectTransportDockItems`；单一线性顺序仍为：先过滤本平台黑名单，可选的一个本平台固定会话、排除固定后的两个最高 activationCount 常用会话、再按本轮原生顺序补齐，并全局去重。三平台均已接入布尔 `hasUnread`：微信使用版本锁定事件触发，QQ/抖音使用平台 handle-only delta、后台唯一通知身份和成功 ACK 清除；未固定未读头像显示 `2pt` 绿圈，固定头像始终只显示彩虹圈。头像/selected/unread 都不参与排序。“管理小窗应用”Prefs入口及 controller 已移除。

通知下拉不再向`NCNotificationViewController`附加自定义recognizer。`SBNotificationBannerDestination`的系统stage transition hook从request presenter有界解析`sectionIdentifier`；通知、Launcher和底角recognizer共用`MFSystemLockState`的`unresolved/unlocked/locked`三态，只有明确`unlocked`、对应已安装App、开关开启且根路由能同步准入时，才路由对应bundle的Lightweight并以`completion(NO)`消费系统transition。任何平台都不执行notification action、不传正文。微信沿用通知对象值图exact lookup Store；QQ/抖音使用当前平台Store内唯一、已由App库存绑定的通知身份候选，零匹配和多匹配均fail-closed。得到opaque handle后，SmallWindow先提交Lightweight owner/Registry/SurfaceLease，再等待current-generation inventory/rebind和目标handle，最后进入版本锁定connector并以页面getter settled ACK。83已真机证明QQ/抖音存活与冷进程通知可进入对应会话；84修复微信冷进程hook安装时序。超时、旧generation、锚点缺失或负ACK仍退化为普通对应App小窗。

“下沉键盘”默认关闭；关闭时根路由发布 inactive，UIKit hook 返回原结果，保持原有小窗内键盘。开启且稳定 Lightweight commit 后，根路由才通过 Barrage transport 的独立 keyboard state 消息发布 `bundleIdentifier + sceneIdentifier + active + generation + SpringBoard epoch`。普通第三方 UIKit 进程必须让当前 bundle 与 `UIWindowScene._scene.identifier` 同时精确匹配，才调整 `keyboardScreenReferenceSize`、`_referenceBounds` 和 `_UIRemoteKeyboards` intersection：竖屏计算屏幕级 external height，横屏返回零 intersection。41 的日志证明这些逻辑尺寸已为 393pt 屏宽。42 在 `_UIKeyboardLayerHostView.layoutSubviews` 内同步重挂载到 Presenter，造成透明内容、命中阻断和布局反馈环；43 已完整撤销。44 的 `MFKeyboardCarrierController` 改为独立事务：hook 先执行 `%orig`，只弱登记候选；下一主队列循环才创建绑定该键盘宿主自身 `UIWindowScene` 的透明非 key 窗口并移动真实宿主。state/frame identity、宿主 Scene、约束、锁屏或 Switcher 任一不满足即不挂载或恢复原层级。Presenter 不持有任何键盘状态，App shell 始终保持原位；用户已确认 44 键盘可独立下沉。63 增加正式 frame/rebase、system reclaim 首轮 next-main 重获、四边 18pt 圆角和透明交互 guide。64 增加全局 center/scale 和固定 `359×231pt/bottomInset=12pt` viewport，但真机证明抖音内部 host 仍按短 source frame 裁剪，且顶边 pan 搬到透明 root 后失去已有窗外命中。65 对短 source crop 使用 `278.333pt@393×852` 最小原生基线，并恢复透明 interactive guide。66 进一步按全局 bundle+Scene context 隔离外置键盘：唯一目标 context 正常计算，所有其他 bundle 及同 bundle 的其他已确认 Scene 返回零 intersection，只抑制无效布局避让且不调用 `endEditing`；当前 QQ/微信只是复现矩阵，生产代码没有 App 特判，主题、输入法和 App traits 不改，待真机验证。

67–69 的设备结果依次否定 pass-through window、shell root recognizer和shell顶层 UIView三种跨 Scene触摸假设。当前71继承70并固定 system keyboard原生 crop为物理底部 `278.333pt@393×852`；键盘顶边移动只有一个输入 owner：`MFKeyboardCarrierSystemPanGestureRecognizer`通过 `_UISystemGestureManager`注册到主显示，直接从真实 `UITouch.window`转为物理屏坐标，只在 Carrier唯一 top region准入并进入同一个 move/clamp/persist事务。70曾在dylib initializer过早解析mainDisplaySceneManager而Safe Mode；71的start只创建disabled本地recognizer，注册唯一延后到真实键盘host触发的Carrier reconcile。Carrier window不再命中顶边chrome，只保留键盘内容和双底角resize；shell与Mini手势只查询同一区域并yield。在top region外移动三态小窗仍只向exact active Scene请求`endEditing`。该实现不复制TrollOpen完整forwarding或LiveContainer容器专用event-deferring ABI。

三种 floating形态的关闭现在从用户手势提交开始完全一致。61引入的五秒 `manualCloseParked`、Presenter park/restore协议、Coordinator子状态与Router parked-intent重放已删除；Lightweight不再隐藏一个仍前台运行的App。72又删除 `pollKeepAliveCloseForSession` 的 `100×50ms` 被动 owner扫描：所有形态执行 `stopProtectingSession -> underlay Workspace request -> closePreservingApplicationTask` 后，由 iOS17 Provider在 exact FBScene mutable settings上提交 main-display-preserving的 `foreground=NO/backgrounded=YES` 系统更新。只有 setter、readback、Scene identifier、client process以及Service的一次 exact lifecycle核对都成立，才发布 retained provenance并 drain最新意图。Provider提交被拒绝时记录`scene-background stage=rejected`并进入既有不可恢复关闭终态；提交成功但完整lifecycle核对失败时记录`closed-keepalive-system-background-rejected-failed-closed`并清除retained。两者都不等待5秒、不伪造hot task。关闭/切换期间普通open/focus/fullscreen-shrink采用单一latest-wins用户意图，interactive replacement内部重放独立保留，删除重复点击结束后批量回放。相同App重开仍必须使用真实后台确认后的`retained-background-exact` hot restore。启动首帧、全屏handoff与WorkspaceFull→Floating门禁保留。72已通过源码、全量离线测试与构建验包，系统后台时序、音频停止和三态真机矩阵待目标设备确认。

稳定态性能当前以事件驱动为准。生产 Surface timeline 在 open 未提交时仍每 50ms 有界采样、提交后保留一个 committed 样本即停止；非终态 root index 使用 50ms 单飞合并，stable/terminal 立即写。128 删除普通 UIKit App 的永久 1 秒 foreground heartbeat，只在 App/Scene active、deactive/background、key-window 和方向/尺寸语义变化时发送；相同 Scene/bounds/orientation 不再产生 IPC。SmallWindow 的 client witness 以 exact bundle+Scene、active、方向、bounds 和系统 Scene readiness 联合判真，不再把两秒时间戳新鲜度当唯一存活依据。真实 energy/CPU 改善仍待 128 同设备测量，不能由静态代码直接量化。

全屏缩 Mini 是无设置开关的固定竖屏输入：`MFFullscreenShrinkGestureRecognizer` 只在底部 Home-indicator 中间带建立候选，普通竖直 Home 上滑保持 `Possible` 并透传；只有斜向轨迹明确进入左/右顶部目标区后才申请系统手势 assertion，并调用 `shrinkFullscreenBundleIdentifier:toMiniAnchorSide:` 进入四格角色矩阵。Mini 仍是高于 Lightweight 的 Mounted 角色。63 源码允许 Mini 在安全区内二维跟手，释放后吸附最近左/右边并保留、持久化 Y；只有手势从精确左右上角开始时，上滑 52pt 才关闭，其他高度的上滑用于移动。向外越过当前侧仍切到 EdgeHidden（产品文案称“侧边小窗”），恢复时沿用同一高度；该交互待真机验证。

## 4. QuickReply：微信、QQ与抖音受限会话切换

### 4.1 接入白名单与快照

微信 Transport 只接受精确：`com.tencent.xin`、进程 `WeChat`、version `8.0.75`、build `8.0.75.33`。QQ/抖音由各自平台 adapter 的精确 bundle/process/version/build 门控制；其他版本必须被拒绝，不能因“看起来相近”放宽。

`MFWeChatConversationAdapter` 启动时生成 `processGeneration`，进程内 registry 保存当前代 weak native anchors；首次 snapshot 延后到下一主队列循环，避免注入构造/dyld 重入。长期记录由 SpringBoard-owned schema v4 持有，以内部 `internalUsername` 去重并保存 stable opaque handle、内部 nickname、头像 bytes、计数、顺序、布尔 unread 和 `avatarVerified`；schema v2/v3 可受限读取，旧微信头像按既有同步 provider 迁移为 verified，旧 QQ/抖音头像迁移为 unverified。UI 不展示 username/nickname，也不采集微信号、正文、URL、草稿、具体未读数或 native pointer。目标设备已按 `exact MMSessionInfo && !isHidden && !isInChatBox` 完整枚举主列表，`isChatSession`、kind、brand 只作诊断。authenticated rebind 输入明确包含 `clientRecordID/internalUsername/nickname/avatarData/activationCount/hasUnread/unreadStateKnown`；微信 client snapshot 则严格不带姓名、username 或 unread，SpringBoard 在 Dock 投影前叠加自身状态。精确 StableIdentityProbe 只向 Adapter 暴露设备本地 keyed HMAC，用于合并 replacement `CContact`，不等同于 rebind 的内部身份传输。`4096` 是异常 ABI/count 的 fail-closed 安全门，不是产品展示上限。

### 4.2 Transport 与 ACK

QuickReply 使用独立 CFMessagePort `com.xcode.meiflow.quickreply.ipc`。hello 必须校验 bundle/version/build、UUID generation、clientNonce；snapshot 必须 authenticated envelope、revision 单调、单头像不超过 32 KiB，并带 `serverNonce/clientNonce/processGeneration/rebindComplete`。`unread-update` 只接受当前认证 generation 的非空、handle 唯一、精确 CFBoolean 增量；任一 handle 不在当前 authoritative snapshot 时整批拒绝，成功后 Store 最多写一次并只 republish 一次。会话项使用共享 `4096` 异常安全门，聚合头像/wire/file 另有字节保护；activation 有 0.5–8 秒 TTL、单飞约束和 opaque handle 存在性检查。旧 generation、未知 handle、超时和负 ACK 不得改变 selected。

`libSandy` profile `MeiFlowQuickReply` 允许精确 bundle `com.tencent.xin`、`com.tencent.mqq` 和 `com.ss.iphone.ugc.Aweme` 访问 quickreply mach name；Transport 再按精确 process/version/build 和独立 generation/nonce 分派微信与平台协议。动态加载/profile apply 在 transport 锁外并受 in-flight guard 保护。Barrage 不得复用该端口或 profile。

### 4.3 Native activation

`MFWeChatQuickReplyProbe` 只做 capability inventory 和 passive navigation observer，不主动调用候选私有 selector。`MFWeChatExistingSurfaceConnector` 的 list→chat 在既有 list root 上执行已验证短参数 native Push；chat→chat 则先在 `UIView performWithoutAnimation` 中执行 `popToRootViewControllerAnimated:NO`，要求恰好弹出当前 chat、恢复同一 list root 且 window/scene 不变，再通过同一 list manager proxy 执行短 Push。两条路径都必须通过 ABI、full-hook、IMP image/offset、native sequence 和约 0.45 秒 settled 检查；失败返回负 ACK，不做猜测式回滚或伪造页面。

新微信 generation 的自动会话枚举、bounded UIKit containment inventory 和 exact manager proxy 共同建立 target `CContact`、唯一 list-root navigation 与 manager context；进程启动约 `350ms` 后开始，未就绪时每 `400ms` 有界重试，最多 6 次，只有三者完整才发布 `rebindComplete=1`。未完成时 Coordinator 清空当前 Dock 并禁止 tap/pin，不以 SpringBoard Store 旧头像伪装成功；完成后 list→chat 走已验证的 NSProxy forwarding，chat→chat 走无动画 root-reset 后同一路径。target/current weak contact 缺失时只在本次 activation 内 exact 重解析并局部保活，不写回 weak map或持久化 native object。

当前合同明确：

- nickname/internalUsername 只通过 authenticated rebind 进入 SpringBoard 受保护数据层，当前 UI snapshot 不包含也不展示这些字段；正文路径不接入；
- Dock 点击只发送 opaque handle，激活走独立 command/ACK 与 ExistingSurfaceConnector；
- `completion 当前实证为` 只表示观测到的调用栈信息，不能授权复用；
- `parameterReuseAuthorized=0`，未取得新的业务证据前不得改为 1。

## 5. 配置与持久化

PreferenceLoader 入口为 `layout/Library/PreferenceLoader/Preferences/MeiFlowPrefs.plist`，Root controller 读取 `prefs/Resources/Root.plist`。设置域统一为 `com.xcode.meiflow` CFPreferences：

- 弹幕 lane、speed、color、height；
- `SmallWindowEnabled`、`FloatingOrbEnabled`、`EdgeGestureEnabled`；
- `NotificationDownSwipeEnabledV2`（默认开启；不继承旧 hard-off 开关值，系统 banner transition 准入失败则回原实现）；
- typed app/function catalog（schema 2、最多 5 项、revision + Darwin notify）；
- `SmallWindowGeometry.Global.*` 保存全局小窗 geometry；旧 per-bundle component 只在对应全局值不存在时迁移一次。

诊断报告写入 `/var/mobile/Library/Preferences/com.xcode.meiflow.production-report.plist` 及 bounded history；普通 App 启动对照报告另写 `/var/mobile/MeiFlow-0.8.8-launch-contrast-report.plist`。QuickReply 长期 store 由 SpringBoard 独占，位于 `/private/var/mobile/Library/Application Support/MeiFlowQuickReplySpringBoard/`：微信使用 `sessions-v2.plist`，QQ 使用 `sessions-qq-v1.plist`，抖音使用 `sessions-douyin-v1.plist`。三者当前均写 schema v4，目录 0700、文件 0600、atomic write/file protection/no-backup；旧微信容器 HMAC/v1 不迁移、不读取、不双写。

## 6. 当前证据状态

### 已由源码/离线检查支持

- 注入分流、Barrage/keyboard 共享 bridge 与独立 QuickReply 端口/profile 的真实边界；
- Barrage 有界 sequence 拉取、失活清理和动画 generation；
- SmallWindow typed role、SurfaceLease、owner/surface/reveal 门；
- 通知 bundle 同步 admission、无 system action 边界、keyboard state whitelist/epoch/generation 与 exact Scene 源码守卫；
- QuickReply exact build allowlist、nonce/generation/revision/TTL/ACK、UI snapshot 与 authenticated rebind 的分层字段边界；
- More 空白长按判空、Dock opaque handle 原地 reconcile、rebind 禁点门。
- iOS 17.1.1 精确运行门、通知锁屏三态 fail-closed、生产 Dock 唯一纯策略接线、`MFSmallWindowServiceSupport` 无状态拆分，以及两个超大实现文件的同编译单元职责分片。
- Launcher App 意图即时捕获、latest-wins pending intent、Router/lock-recovery 后安全 drain，以及 `MFSystemLockState` 共享三态边界。
- 轻量小窗与键盘 carrier 共用 authored 几何边界：顶边本地总高 `40pt`，左右底角为本地 `64pt × 20pt` L 形区并乘当前 scale。主小窗继续使用自身 UIKit 交互面；键盘顶边只有一个 `_UISystemGestureManager` 主显示级 recognizer，Carrier window 不再持有本地 top pan，Shell 与 Mini 在该区域明确 yield。正式 frame 准入/rebase、首轮 ownership 重获取和有界 fallback 由源码守卫覆盖。
- 72 之后的三态统一 close 状态机：underlay restoration 与 Floating Presenter release 分离，Provider 对 exact Scene mutable settings 提交并读回 `foreground=NO/backgrounded=YES`；Scene/handle/process 和 lifecycle 核对成立后才发布 retained task并 drain，不再使用五秒 parked 或 `100×50ms` 被动 owner poll。

### 当前设备证据（iPhone16,1 / iOS 17.1.1，2026-08-13 至 2026-08-18）

- USB/SSH 连接、SpringBoard 注入、微信 `8.0.75.33` 精确白名单、QuickReply hello/profile apply 已在 iPhone16,1 / iOS 17.1.1 上观察到。
- B-002 已在 `0.8.8-5`、`14:03:30–14:04:10` 完成目标设备验收：精确 `SBMainSwitcherWindow` 成为 application key 后，小窗 presenter 的 overlay 进入 `alpha=0/input=0`；该 window resign/hidden 后恢复 `alpha=1/input=1`，用户确认多任务中隐藏、回桌面恢复。此处只是可逆的视觉门控；window identity 不发布成 transition 语义 authority，也不改变 Scene、Registry、surface、任务卡或 `windowLevel`。
- B-001 已在 `0.8.8-7`、`14:48:00–14:48:45` 完成目标设备验收：同一微信 Scene 从会话列表 A settled 到聊天 B 后，精确 AppSwitcher window 触发 snapshot-only refresh；私有 context-save 异常被独立隔离，`newSnapshot` 与 `SBApplication saveSuspendSnapshot:forSceneHandle:` 成功，任务卡首次显示 B；退出后小窗恢复且 B 可交互。该路径不创建第二 Scene、不增删/重排 AppLayout，也不改变 B-002 视觉门控。
- B-006 已在 `0.8.8-26`、`12:44:25–12:45:00` 完成目标设备验收：新微信 generation 自动投影 259 项并建立 `navigationAnchor=1/managerAnchor=1/rebindComplete=1`；从列表点击 A、返回列表再点击 B，两次均在同一 list-root navigation 通过 `MMServiceWrapper` 的 normal NSProxy forwarding，得到 exact target sequence、stack 1→2、top changed、same root/window/scene 和成功 ACK。用户确认头像自动出现、两次进入正确会话且蓝环正常。该已验证能力不包含 chat→chat。
- B-005 已在 `0.8.8-30`、`13:42:40–13:43:30` 完成目标设备验收：首次 list→chat 成功，随后连续 4 次 chat→chat 均在同一无动画事务中完成 `stack 2→root list 1→new chat 2`；每次都保持 same root/window/scene，产生新 chat top，settled `GetContact` 与目标匹配、sequence 匹配并收到成功 ACK。用户确认视觉上为当前会话直接切到目标会话，无中间列表闪烁。该实现没有伪造微信通知路线中的 `CMessageWrap`、extraInfo 或 completion。
- B-005 的上述短程路线在 `0.8.8-30` 曾暴露 pointer-only 耐久性回归；35 已以 target/current 对称重解析和 Connector stable identity 闭合该断点，36 又关闭了更上游 replacement `CContact` 生成重复 key/handle 的问题。该段现作为历史证据保留，不再是当前打开项。
- `14:24:12–14:25:55` 的补充循环历史上证明失效不在 Dock 触摸或 pending timeout，而在 generation-local weak contact 生命周期；35/36 已依次关闭 activation 重解析与 session-key 唯一性断点。
- B-007 的 existing-Scene owner-resume 首先在 `0.8.8-33`、`16:07:00–16:08:00` 证明同一 Scene/handle/process 可恢复，新 session lease 替换旧 lease且无 UIKit assertion；当时仍有约 `200ms` 视觉空档。`0.8.8-62` 又在两轮 Lightweight 锁屏中闭合 lock-edge freeze、raw unlock sample 0 即时 rebind、replacement live 后 thaw，用户确认不再黑屏且立即可交互。62 只恢复单个 `focusedRecord`，双小窗 Mounted Mini 黑屏仍由用户截图复现；因此当前已验证范围是 Interactive Lightweight，63 的 Interactive + Mounted 批量恢复仍待真机。
- `0.8.8-31` 在 `15:01:00–15:02:05` 的 B-005/B-006 联合证据显示：17 次点击均到达 transport 并收到 ACK；12 次失败都保留 record/handle/avatar/navigation/logic manager/current contact/context，唯独目标 generation-local weak `CContact` 已释放，另外 5 次目标 contact 仍在时 Connector 全部成功。当前源码因此把 `MMNewSessionMgr` 的 contact-resolution proxy 与 `MMMsgLogicManager` 的 Push proxy 分开；`0.8.8-32` 仅通过 exact `GetSessionByUserName:`/`MMSessionInfo.m_contact` 做只读对照，结果不写回、不改变导航、ACK 或 active key。该项仍是待设备证据的诊断能力，不是耐久性修复。
- `0.8.8-33` 在 `16:14:25–16:15:25` 闭合了上述只读对照：完整 `259` 项 current-generation inventory 正常，5 次 live weak target 进入 Connector；4 次成功 chat replacement 后旧 current contact 立即变为 nil。随后 12 个 missing target 均由正确 SessionManager 精确重新取得 `MMSessionInfo.m_contact -> CContact`，但 Adapter 明确 `resultApplied=0`，仍以旧 nil target 在 Connector 前拒绝并负 ACK。根因是 weak native anchor 生命周期与“重解析只记布尔、丢弃对象”的代码组合；不是 Dock、IPC、完整列表、generation 或全局 navigation/manager 失效。下一候选只允许把 exact 重解析目标作为单次 activation 的局部强引用并重算准入，不把 native 对象写回 weak map或持久化。
- `0.8.8-34` 的 `16:56:40–16:57:30` 真机结果证明 target 侧修复有效：一个 missing target 经 exact SessionManager 重解析后实际进入 Connector，并完成 root-reset、new chat、settled 与成功 ACK。随后 15 次失败并非 Dock/IPC/全列表失效，而是成功切换后旧 current weak contact 已释放；34 虽能把 target/current 都精确查回，却固定丢弃 current 结果，导致 `currentAnchorVerified=0`、Connector 未进入。34 因此是有效的中间证据版本，不是联合修复完成版本。
- `0.8.8-35` 已在目标设备证明 missing target/current 对称重解析与 Connector stable identity fallback 能持续完成真实切换和成功 ACK；same root/window/scene、stack、top changed、sequence 和 native target observation 门均保留。`17:26:00–17:27:30` 的后续窗口另行证明 Adapter 的 object-instance→key 仍会分叉：完整 259 项重绑后出现 7 个新 registry record、同一业务头像重复且副本不可点。36 只处理这一更上游的 session-key 唯一性与 Dock 投影，不回改 35 的 Connector。
- `0.8.8-36` 在 `18:05:00–18:07:00` 完成最终联合验收：两次微信 generation 均重绑 `259/259`；24 次 activation 全部 settled/ACK success；24 次 conversation observation 全部 `created=0/recordCount=259`，无重复 key、无失败 ACK。用户同时确认唯一头像、固定首位彩虹圈、常用/原生顺序、连续会话切换和杀微信重开后的固定/点击均正常。因此 B-005、B-006 与 Dock 排序/固定产品合同结案。
- `0.8.8-50` 在 2026-08-17 `11:24:44–11:25:00` 完成微信通知精确会话验收：current-generation 自动重绑 `261/261`，通知对象有界探针得到 `uniqueMatches=1`，SmallWindow admission 记录 `exactConversationRequested=1/systemActionExecuted=0`；稳定小窗提交后首次尝试即以 4 秒 TTL 入队，目标 contact 被 exact 重解析，Connector settled，SpringBoard 收到 `acknowledged=1/success=1/reason=completed/exactConversationRouted=1`。用户确认通知下拉直接进入对应会话的小窗；全链路未记录内部身份、opaque handle、昵称或正文，且没有先执行系统 notification action。
- B-004 在 `12:02:00–12:03:30` 通过旧区域的第一阶段目标设备验收：顶部拖动、左下角缩放和右下角缩放均有用户成功反馈。45 的新区域经截图证明底角锚点偏下；46 虽改为 App 内容底边，但上方蓝区因透明窗口穿透、下方蓝区与 App pan 竞争而偶发拖动失败。47 把 App/键盘顶部统一改为上、下各 `20pt` 的独占交互面，必须重新真机验收。
- `0.8.8-47` 已在 2026-08-17 完成键盘生命周期日志取证：37pt 临时 frame 抢先挂载，278pt 正式 frame 未触发 rebase；截屏服务收回 `_UIKeyboardLayerHostView` 后 carrier 只恢复、不重新挂载。本轮未出现 SpringBoard watchdog。48 已在源码与离线测试中覆盖这两个断点，尚未形成目标设备结果。
- `0.8.8-68` 在 2026-08-18 证明固定原生键盘crop与抖音外置视觉已进入正确路径，但中央重叠区从未产生`shell-overlap-proxy`；抖音小窗视觉关闭后App Scene仍保持foreground heartbeat并继续播放声音，随后微信被错误retained/owner分类并以全屏结束。69增加background gate后，用户仍观察到Lightweight关闭后声音持续数秒且中央顶边不动；代码核对确认旧五秒Parked才是关闭未开始的直接原因，本地shell sibling也不具备跨Scene事件owner。70已完成对应源码、全量离线测试与验包，尚无目标设备结果。
- `0.8.8-73` 设备基线在 `2026-08-18 14:03:42–14:08:52` 确认 QQ `9.3.35.609` 与抖音 `399017` 的通知下滑都能进入正确 App Lightweight，但两者均为 `exactConversationRequested=0/exactConversationRouted=0`。这证明通用通知→App 小窗入口已覆盖两个 bundle，不证明会话身份提取、头像 Dock 或 App 内精确激活；这些能力仍未进入生产链。
- `0.8.8-74` 真机完成 QQ/抖音全屏与 Lightweight 的列表→A→列表→B。QQ稳定使用 `QQRecentController` 与 C2C/Group AIO chat controller；抖音稳定使用 AWEIM MessageTab/ChatList 与 MessageBase/MessageList controller，关键会话 getter ABI 已取得。QQ三次通知结构诊断成功；抖音首条通知因诊断 nil matcher 的percent-decode分支空调用导致SpringBoard SIGSEGV，74已否定。页面ABI已足够，后续包不再运行页面observer；这仍不等于生产Dock/激活已实现。
- `0.8.8-75` 已在同一SpringBoard PID内完成抖音通知 A/B/A：`notificationRequest.threadIdentifier` 长度均为22，匿名指纹为A=`19d9…97c7`、B=`6892…2afb`、A=`19d9…97c7`；category/defaultAction恒定，publisher/record/bulletin ID逐条变化。由此确认系统侧抖音精确会话键为 `NCNotificationRequest.threadIdentifier`。75三轮无新SpringBoard crash，修复了74的nil matcher路径；App侧identity getter与生产映射仍未实现。
- `0.8.8-76` 真机确认抖音`AWEIMMessageListViewController -msg_conversationID`返回33字符NSString，`-msg_conversationShortID`返回NSNumber；QQ单聊/群聊共享父类`NTAIOChat.NTAIOChatViewController -getAIOChatContext`，ABI=`@16@0:8`、QQ offset=`134031840`。三者调用/元数据均无异常，SpringBoard PID不变。76的一次性共享HMAC准备因与keyboard client的libSandy apply竞争而`ready=0`，且仅bulletin没有banner thread，因此没有完成跨进程identity equality；生产Dock/激活仍未接线。
- 用户在卸载MeiFlow后确认QQ/抖音桌面通知正常点击仍能进入对应会话；当前源码也没有普通tap/defaultAction hook，只消费banner down-swipe。因此普通点击精确会话是App/系统原生能力，MeiFlow产品只需补“同通知向下滑时以Lightweight进入同一会话”，且生产不得依赖模拟系统点击。

### 当前仍未由目标设备完整覆盖的边界

- iOS 17.1.1 之外的系统版本属于正式不支持范围并由运行门拒绝；微信 8.0.75.33 之外的应用版本仍由 QuickReply exact-build 门拒绝；
- 固定会话与完整 Dock 在整机重启后的长期持久性；当前已验证的是杀微信后的新 generation；
- 71 的系统显示级键盘顶边中央/左右拖动已经用户确认并冻结；长期反复收起/恢复、Switcher 和跨后续候选无 watchdog 仍作为联合回归，不再作为当前开发项；
- 主小窗透明顶边与 L 形双底角、全局几何、键盘圆角/间距已由用户阶段性确认无问题，但尚未在同一最终候选上形成完整自动化真机矩阵；
- 72 的三态系统 Scene 后台提交/即时二次启动，以及 73 的 CPU、报告 generation、timeline 样本数下降，仍需用当前设备量化，不能只由离线测试外推；
- Lightweight、Mini、侧边小窗（源码 `EdgeHidden`）在锁屏、双角色交换和 Workspace handoff 下的同包联合回归；
- Barrage 在前台瞬时切换和突发通知下是否漏取事件；
- QQ/抖音的独立 Store、完整库存、App-native 头像、handle-only 未读、后台唯一通知身份和成功 ACK 清除均已进入当前生产代码；108 已由用户确认两个平台 Dock/新消息通知恢复。微信/QQ 仍使用各自既有 reveal/selection connector；抖音 113 已把所有 Dock 命令统一为 App high-level global transfer，并由用户确认验收结束。该状态不代表 App 更新后兼容，三个 exact build 门仍必须 fail-closed。

B-003 已在 `0.8.8-36` 的 `18:23:40–18:24:10` 完成隔离取证：普通 Home→Aweme application transition 中 retained `SBMainSwitcherWindow` 虽成为 key，semantic authority 明确 `active=0`；旧 key-only 门仍把已 reveal 的 shell/fan 同时隐藏。它不是已证实的跨 Scene compositor 失败。`0.8.8-37` 已按“统一 above-Dock 层级带 + semantic+key 双证据门”完成源码改动但尚未真机验收。B-007 的 same-Scene owner-resume 与 62 Lightweight 无黑帧恢复已经通过；Mini/侧边双角色覆盖仍在 63 待验收。B-005/B-006 与 36 的 Dock 产品合同均已通过。B-004 的蓝/橙调试触控可视化已在 63 源码移除，命中几何保持；该视觉清理与 Mini 新拖动仍不得在真机前写成已验证。

目标设备上的 `0.8.8-18` 已在两次杀微信后，无需进入任何会话便自动生成头像并建立当前 generation `CContact` 锚点；navigation/manager 仍为 0，因此禁点符合安全合同。`0.8.8-19` 取消固定 32 条时把 `isInChatBox` 语义方向写反，并允许零集合替换，真机已确认会清空持久头像。`0.8.8-20` 的四层空集合保护已由 `10:06:50–10:07:30` 日志确认生效，但单条 nickname 缺失和聊天/品牌准入仍使 Dock 保持为空，因此 20 也不能写成 B-006 已通过。

`0.8.8-21` 已确认 259 条完整主列表准入和 SpringBoard 持久视觉；22/23 依次闭合 rebind 大响应的 client/server 边界，23 在两次新 generation 完成 259 项 mapping/rebound/target anchor。24/25 取得 exact wrapper 与唯一 list navigation；26 最终闭合 navigation/manager、Dock 点击、两次 list→chat 和 ACK。因此 B-006 的当前实现是目标设备已验证事实；整机重启后的更长期耐久性仍可作为独立回归，不阻塞 B-006 功能结案。

## 7. 文档流转规则

1. 新需求、假设、待验证项只进入 [`DEVELOPMENT.md`](DEVELOPMENT.md)。
2. 有明确症状和日志证据的错误方向进入 [`PITFALLS.md`](PITFALLS.md)，并注明版本、设备、证据路径和验证状态。
3. 功能在目标设备上稳定复现并通过最小验收后，才把“当前行为”和“已验证”更新到本文。
4. 三份文档冲突时，以实际源码和最新设备证据为准；先修文档冲突，再继续开发。历史同级文件不再作为开发入口。
