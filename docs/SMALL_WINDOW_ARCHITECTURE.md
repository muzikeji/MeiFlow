# SmallWindow 原生 Scene 架构

状态：`0.8.8-187` 横屏目标 Mini 几何候选，runtime build `808`，report schema `68`。

181真机已证明system warm activation可把同一后台Scene的原生`852×393` Surface交给Floating，
但等待完整Main Display/Bridge导致约1.63秒且目标先全屏。182方案A在系统source Presenter第一次
满足exact Scene/native bounds/unique context/remote Host时由Owner offer；Service先准备Lease和
provider waiter，再授权target owner，TargetAcquired后立即回Home，并删除Bootstrap大块Placeholder。
方案B要求Home保持primary时生成跨方向原生CAContext，当前无验证ABI，只作为未来研究。

182实机进一步证明Surface/owner链约1.1秒内已经成功，但Shell在Bootstrap横屏工作区创建后，
Home恢复竖屏时的reflow被事务状态延迟且没有在事务结束时重放。183把该延迟建模为Presenter
本地pending状态，在transition解除时对同一Shell/Host补做一次幂等reflow；最终Registry合同同时
验证display basis、workspace mode与portrait-landscape card。该修复不创建Scene、不替换Host、
不旋转App像素，也不改变方案A的owner/Surface acquisition。

183录屏证明最终reflow正确但MeiFlow Shell提前可见。184把Reveal升级为独立准入状态机：首层
Surface只进入hidden staging；点击前Home canvas aspect、SourceReleased、同步Home authority、
UIScreen/overlay/root presentation canvas和live layer连续两个样本成立后，Presenter才在alpha0下
准备最终几何，并唯一Reveal。retryable继续走既有有界readiness。系统目标App临时primary仍是
方案A限制；方案B非primary Surface按当前决定搁置。

184真机随后证明热路径首次可见Shell已经是正确最终几何。185不修改该后半段，而在
`SceneAbsent + enumerable zero handle + Home + constrained cross aspect`时新增
`CrossAspectColdBootstrapHandoff`：Registry在Workspace调用前全局预登记唯一bundle consumer；
Owner只提交经过process bundle/Scene identifier/Host aspect ABI门的候选；Service在最多
`initial + 5×40ms`窗口内权威解析唯一Scene/handle/process，一次性绑定既有OpenTransaction，
再把reservation提升为exact waiter。绑定前没有Shell、Coordinator、Direct provider或owner
mutation。该结构已通过离线测试与arm64e编译，但系统第一次冷启动是否直接给出目标方向App
client Surface仍是设备验收门，不能写成已修复。185随后真机证明Home下冷/热Bootstrap均可
得到原生`orientation3/852×393`并唯一Reveal；但抖音全屏underlay控制样本同时证明冷/热请求都因
Home硬门回落Direct，形成`393×852`client/Host和黑Shell timeout。

186把方案A扩展到exact Application underlay：Workspace调用前冻结原underlay
Scene/handle/process；TargetAcquired后恢复该exact App而不是无条件回Home；underlay双样本权威与
target source-owner release会合后才ReleaseSource并进入184 Reveal。跨方向若不能证明Bootstrap
身份则Reject，禁止Direct fallback。方案B、close background和Mini几何不在186混修。

用户随后确认186在Home及全屏App underlay下的冷热启动视觉一致，本轮不继续改该事务。187只收窄
Mini展示几何：物理显示为竖屏且目标Scene为原生横屏时，Mini仍对同一aspect-fit Shell统一缩放，
role scale由通用`0.34`改为`0.45`，缺省中心高度为显示高度`0.12`，右侧锚点继续保留10pt边距；
该组合读写独立`LandscapeMiniCenterYRatio`。标准Mini仍为`0.34/MiniCenterYRatio`，启动占位与
live Shell均消费同一`presentationGeometry.miniRoleScale`。Router、owner、Surface、Lightweight、
EdgeHidden语义和186 Bootstrap事务不变。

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

## 3. 打开链与四条生产路线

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

只用于同方向且目标不是当前全屏owner的请求。它通过`MFIOS17SceneSessionProvider`获得或复用
真实system-owned Scene，不进行Workspace方向Bootstrap。它不是截图、WebView或synthetic
Surface；若HostedSession/live layer/native bounds不完整必须失败。

185实机已证明普通全屏App underlay下的跨方向冷/热目标无法用Direct获得一致的原生
orientation/bounds/Presenter，因此受约束跨方向不得再回落Direct。

### 3.2 CrossAspectBootstrapHandoff

用于Home或exact Application underlay下的exact后台跨方向Scene。Service在系统Workspace激活前
为目标Scene预登记consumer；系统产生目标方向source Presenter后，Owner/Registry先完成
Lease/waiter和Floating target owner。随后`UnderlayHandoff`恢复点击前捕获的Home或exact App，
验证expected underlay和target source release后才进入184 Atomic Reveal。

### 3.3 CrossAspectColdBootstrapHandoff

用于相同underlay条件下的权威零Scene跨方向请求。bundle/open-generation reservation早于系统
冷启动；首个候选必须通过bundle、Scene identifier、native aspect和唯一Scene/handle/process门，
再提升为与warm路线相同的exact waiter。绑定前不创建Shell、Direct provider或第二Scene。

### 3.4 ExactOwnerHandoff

用于目标App本身已经是当前全屏Workspace owner且exact handoff能力已通过。Service先注册exact
consumer，以make-before-break获得目标Presenter/Execution lease，观察source owner release后提交
SurfaceLease。能力不完整时明确失败；不得用跨方向Direct冒充fallback。

### 3.5 Underlay authority

`MFSmallWindowBootstrapUnderlayPolicy`把初始owner分类为Home/Application/Unresolved。Application
只有唯一exact Scene/handle/process时准入。TargetAcquired后只请求一次预期underlay；恢复后仍须
匹配同一三元身份。第三App、预期App期间Home成为owner、身份漂移、恢复拒绝或timeout均保留当前
owner并中止目标。SurfaceReadiness在最终Reveal前还会同步复核expected underlay，防止source
release后owner再次变化。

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
