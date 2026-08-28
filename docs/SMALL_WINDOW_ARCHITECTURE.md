# SmallWindow 原生 Scene 架构

状态：`0.8.8-180` 源码候选，runtime build `808`，report schema `68`。

169 由 168 真机日志和旧 72 源码共同约束：保留已经成立的原生 Scene、严格
aspect-fit、SurfaceLease、Mini/EdgeHidden 与 exact owner handoff；删除全屏 Workspace
启动遮罩及 underlay snapshot 路线；需要 Home 或下层 App 继续真实交互的冷/热启动改为
DirectSystemScene acquisition。169竖竖真机进一步证明direct route已选中，但source-less Lease
进入合法`SourceReleased`后被Service的`Prepared`-only gate误拒绝。170由Core统一
target-staging准入，接受合法`Prepared | SourceReleased`，后续Surface readiness和commit合同
不变。170竖竖冷启动已真机通过；竖横证明server frame横屏并不等于App client window横屏。
171已真机证明前台微信source-release-first修复和Main Display/Layout横屏控制差异；其Workspace
open-request Probe未覆盖桌面图标启动。172以exact MainTransition Prepare和front-display会合取得
系统canonical Scene frame/orientation/map证据，但完整对象JSON被统一日志截断。173以紧凑日志和
设备logarchive闭合七点样本：原生横屏权威来自进程启动前的Workspace applicationContext/layoutState，
不是Scene frame或Presentation Context。174新增独立`MFSceneLaunchLayoutContextProbe`，只枚举system
layout builder元数据并读取Direct provider通用context；其余方向仍待验证，不能写成设备功能完成。

`MFSceneOrientationAuthorityProbe`只回答正常系统Scene/display/presentation权威；
`MFSceneLaunchLayoutContextProbe`只回答layout builder ABI和Direct通用context差异。两者均为
evidence plane，不被Router、Provider决策或Presenter读取。175新增独立
`MFWorkspaceApplicationContextBuilderObserver`，只对system `modifyApplicationContext:`做exact
pass-through时序观察，并读取normal front-display后的current Main layout；它不进入Direct provider。
175设备logarchive证明该block阶段只加入target entity，最终layout由后续阶段生成。176新增独立
`MFWorkspaceLayoutStateBuilderObserver`，只观察`layoutStateForApplicationTransitionContext:`的输入、
原返回state与after context同步关系；设备证明正常图标启动从不调用该方法。177新增独立
`MFWorkspaceTransactionFactoryObserver`，只观察`_transactionForTransitionRequest:`是否在返回
transaction时完成request/transaction context的layout population。177设备raw与logarchive证明
目标王者Home→App事务不经过该selector；176/177源码保留但已退出Service主动启动链。178新增
`MFWorkspaceAppActivationTransactionObserver`，只观察App Activation execute/select/set-current三个
相邻边界并按request token对齐。178设备证明成功request在这三个入口之前已完整，同时取得重载后
多次真实图标点击只形成entity-only request的全局症状。179新增
`MFWorkspaceApplicationLaunchPreparationObserver`，只观察Scene-handle resolution、generic execute与
preflight三个更上游边界。179设备证明王者request在generic/preflight前已经是overall portrait，
Main Display保持1/393×852而App Scene/client为3/852×393；handle参数因不是MainWorkspace request被
类门过滤。用户重装并以王者首启仍复现，排除首App顺序。180作为clean control退役174–179所有
Workspace证据入口，仅保留`MFSceneOrientationAuthorityProbe`既有只读方向时间线；源码和测试仍
链接保存，不参与Router或Provider决策。

## 1. 目录与职责

```text
SmallWindow/
  Core/          状态、请求、事务、Registry、SurfaceLease、Route Policy
  Geometry/      四方向 native/display/aspect-fit/Lightweight/Mini 纯值计算
  Scene/         iOS 17 Scene acquisition、Presenter owner、leases、task lifecycle
  Presentation/  Shell、原生 Surface 容器、启动占位、pass-through、键盘载体
  Interaction/   Panda/Launcher、手势、更多面板、通知入口
  Service/       Router、Open、Handoff、Close、Lock Recovery、Readiness、Reporting
```

`MFSmallWindowService` 是对外 facade 和串行事务编排，不再生成启动卡、不直接实现
几何算法，也不负责平台聊天数据。Service 的内部切片只共享同一 Objective-C translation
unit 以保持私有 ABI 调用时序；新增业务职责必须优先进入独立对象，而不是继续扩大切片。

## 2. 稳定态不变量

一个 bundle 的稳定小窗关系为：

```text
one target process
  -> one exact system Scene / handle / clientProcess
  -> one active HostedSceneSession
  -> one live native Surface
  -> one MFSmallWindowShellPresenter
  -> Lightweight | Mini | EdgeHidden
```

Lightweight、Mini、EdgeHidden 是同一 Session/Shell 的展示角色，不创建第二 Scene、第二
host 或长期截图。App 内容必须使用目标 App 的原生 Scene 尺寸，只允许统一等比缩放，禁止
裁切、非等比拉伸和 client-pixel rotation。

## 3. 打开链与两个后端

```text
Launcher / notification / fullscreen-shrink
  -> Router admission + latest-wins intent
  -> exact owner resolution
  -> MFSmallWindowOpenRoutePolicy
  -> Scene session provider
  -> Shell staged attach
  -> native Surface readiness
  -> reveal + input admission
  -> Registry / SurfaceLease commit
```

`MFSmallWindowOpenRoutePolicy` 只允许：

### 3.1 DirectSystemScene

用于 Home→App、下层 App→目标 App、冷启动和 exact background Scene。该路线通过
`MFIOS17SceneSessionProvider` 获得或复用真实 system-owned Scene，但不先把目标 App 提升为
系统全屏 Workspace input owner。只有这条路线能同时满足“启动小窗”和“底层 Home/App 仍
真实可操作”。

它不是截图、WebView 或 synthetic Surface。若 Provider 无法建立原生 HostedSession，打开
事务必须失败并移除局部占位，不得把启动卡当成成功的小窗内容。

### 3.2 ExactOwnerHandoff

用于目标 App 本身已经是当前全屏 Workspace owner，且当前设备的 exact owner handoff 能力
已通过。167 的横屏 Scene→Floating 是当前实机成立基线：Service 先注册 exact consumer，
Scene owner controller 以 make-before-break 获得目标 Presenter/Execution lease，观察 source
owner release 后再提交 SurfaceLease。

169 仍把该能力收窄到已验证的 exact landscape Scene。竖屏或能力不完整时使用
DirectSystemScene；不得让只验证过 852×393 的 handoff gate覆盖 393×852。

## 4. 启动占位与输入

`MFStartupPlaceholderProvider` 只生成局部占位内容；
`MFStartupPlaceholderController` 只拥有占位窗口、角色几何、AppSwitcher 可见性和移除。

硬合同：

- 占位只显示在最终 Lightweight/Mini 可视区域；
- 占位内容 `userInteractionEnabled = NO`；
- `MFPassThroughWindow` 的透明根视图始终是 pass-through background；
- 小窗外触摸交给真实下层 Home/App；
- 不截取壁纸、Home Window 或整屏截图；
- 不存在黑色、白色或整屏透明 input shield fallback；
- 原生 Surface ready 后原位替换；失败立即移除；
- 移除没有额外 0.24 秒延迟。

168 的问题已经由代码和日志证明：`obscuresWorkspace=YES` 时把
`passThroughBackgroundView` 设为 `nil`，同时目标 App 已成为 Workspace primary，所以透明
cover 会吞掉小窗外触摸；underlay snapshot 只能复制像素，不能恢复 Home 的真实输入 owner。
该路线已从生产源码删除。

## 5. 四方向与统一几何

方向由两个正交事实组成：

| display | target App | native content |
| --- | --- | --- |
| portrait | portrait | short × long |
| portrait | landscape | long × short |
| landscape | portrait | short × long |
| landscape | landscape | long × short |

`MFSmallWindowPresentationGeometry` 以 display slot 和 target native size 做一次严格 aspect-fit：

```text
scale = min(slotWidth / nativeWidth,
            availableHeight / nativeHeight)
contentSize = nativeSize * scale
shellHeight = contentHeight + sharedChromeHeight
```

`MFSmallWindowStartupRoleGeometry` 把同一快照映射为 Lightweight、MiniLeft、MiniRight；
`MFSmallWindowShellPresenter` 的稳定角色也消费同一 display basis。横屏显示中的竖向小窗是
“竖屏 App 原生内容等比缩小后放在横屏左侧槽位”，不是旋转后的横向内容。

白条在 Shell 局部坐标定义。display basis 决定它在物理屏幕中的边：竖屏工作区位于内容
下方；横屏竖小窗映射到内容物理右侧。不得用放大 hit-test 覆盖 App 内容来修正方向。

## 6. Scene 与 Presentation 边界

| 组件 | 唯一职责 |
| --- | --- |
| `MFIOS17SceneSessionProvider` | system App/Scene/handle/process/Presenter 私有 ABI 与 HostedSession |
| `MFSceneOwnerHandoffController` | 有能力门的 exact owner handoff；名称明确表示会产生业务 mutation |
| `MFSceneSurfaceHandoff*` | exact consumer、PresentationLease、ExecutionLease 的一次性会合与逆序释放 |
| `MFSceneTaskLifecycleBridge` | 系统任务/snapshot/switcher 生命周期；不创建 Presenter |
| `MFSceneSurfaceContainerView` | 承载系统 presentationView 并做实测 display-transform 归一化 |
| `MFSmallWindowShellPresenter` | 可见 Shell、角色几何和明确 input regions；不解析 owner |
| `MFSmallWindowCoordinator` | HostedSession 与 Presenter 的合法状态转换 |

“进程运行”“Scene 已获得”“Presenter 已创建”“第一张 live client layer 可见”是四个不同
状态。任何前序成功都不得代替后续 readiness。

## 7. 关闭链

关闭视觉与系统生命周期分开：

1. 同步撤销 input owner；
2. 立即 detach Shell/host，不能留下黑卡等待后台结果；
3. 结束 ExecutionLease；
4. Presenter deactivate/invalidate；
5. 有界提交/读取 exact Scene background lifecycle；
6. 只有 Scene/handle/process/lifecycle 一致时才发布 retained provenance。

普通关闭不 kill App、不销毁 system Scene。系统 background transaction 当前在部分 Scene 上仍
可能返回 unavailable；该结果必须保留为真机验证边界，不能用“视觉已消失”冒充生命周期完成。

## 8. Mini 与角色交换

运行模型：

```text
Base(Home 或 WorkspaceFull)
  + Interactive(0..1)
  + Mounted(0..1: Mini 或 EdgeHidden)
```

- 同一 bundle 不允许两个 floating Surface；
- 点击 Mounted 与 Interactive 交换时，Registry、Presenter、input 和 Mini anchor 必须原子提交；
- Mini 禁用 App 内容输入，只保留系统级移动/恢复/关闭合同；
- Lightweight 与 Mini 共用 native aspect、display basis 和全局几何偏好；
- 初始 Mini 在占位与 live Shell 中必须使用同一个左右锚点。

## 9. 当前证据与待验收项

168 真机已确认：

- 全屏 underlay cover 导致小窗外不能操作；
- 微信冷/热启动均到达 exact Scene ready，但 owner handoff未发布并 timeout，录屏中看到的是
  启动卡而非实时微信 Surface；
- 横屏王者存在 `session-ready/published` 成功样本；
- 另一横屏 App 出现 `no-exact-scene-consumer`，handoff会合仍有时序边界；
- 显式 background transaction 并非所有 Scene 都可用。

169 源码已完成：

- 删除整屏 underlay shield 和 Workspace cold/warm activation生产状态机；
- 增加显式 OpenRoute Policy；
- 恢复真实底层输入的 DirectSystemScene 路线；
- 局部 Startup Placeholder 独立对象化；
- Service 职责切片、Scene/Presentation/Core/Geometry/Interaction/Service 目录重整；
- 全量离线测试及 arm64e Release 编译通过。

仍需真机验证：

- 竖→竖、竖→横、横→竖、横→横的冷/热打开；
- 每种组合的 Lightweight、MiniLeft、MiniRight；
- 小窗外 Home/下层 App 触摸；
- App 内容完整、正向、可滚动；
- 白条位置与即时关闭；
- 头像 Dock/Panda/rail 物理方向；
- 关闭后的 exact Scene 生命周期及再次唤醒。

离线测试、Release 构建和包审计不等于这些真机结论。
