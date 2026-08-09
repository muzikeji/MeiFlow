# MeiFlow（魅流）项目架构

更新日期：2026-08-09

最低部署版本：iOS 14.0

当前真机基线：iPhone 15 Pro、iOS 17.1.1、Relaxin RootHide、Sileo

## 一、项目整体结论

### 0.8.3 当前架构：typed 四层稳定态 + Base/Interactive/Mounted

当前产品层以 [`FLYME_INTERACTION_CONTRACT.md`](./FLYME_INTERACTION_CONTRACT.md) 为唯一
真源。系统只维护 `Base`（Home 或一个 Workspace 全屏 App）、唯一 `Interactive` 主小窗和
唯一 `Mounted` 槽（Mini 或 EdgeHidden）。独立 `Freeform` 已删除；打开后的主小窗本身就是
Flyme 5.0 的可操作形态。

主小窗顶部整条移动、左右底角对角等比缩放、底部白条上推进入左右 Mini、下拉把同一
Scene 交给 Workspace 全屏；中央白条双击执行 keepalive close。窗外点击穿透给下层
Home/App，不关闭主小窗。Mini 保持实时画面但完全屏蔽 App 输入，只支持单击成为主窗、
跨中线换边、向外 EdgeHidden 和上推 keepalive close；没有双击全屏和自由停放。
EdgeHidden 只恢复 Mini。

Registry 从泛化“两 record + LRU”收敛为两个有名角色。`Interactive=A + Mounted=B` 时，
点击 B 或 A 白条上推执行 A/B 原子交换。新 App 在 Mounted 为空时先把旧主降为 Mini；
两槽满时只替换旧主并保留 Mounted。主小窗下拉全屏时 Mounted 继续显示，不再执行旧
`FrozenHidden` 兄弟冻结/隐藏策略。

底层继续按 bundle 使用不可换绑的 session context、`OpenTransaction`、`AppTaskIdentity`、
`SurfaceLease` 和 Workspace/Presenter 交接，保证同一 process、Scene、handle、系统任务卡
与唯一实时 owner。AppLayout/snapshot 只是任务表示。角色 UI 成功后才原子 commit Registry；
失败必须恢复交换前状态。

0.8.3 将“稳定态”收紧为唯一 typed 四层合同：Coordinator state、Presenter
mode/input contract、Registry role 与 SurfaceLease owner/phase 必须在同一稳定点一致。
几何不得反推状态；Lightweight scale 不小于 `0.70`，Mini 为 `0.34`。Mini 使用
独立输入盾接管 Shell 手势并显式禁用 App host 内容触摸。白条、Mini 和 Edge 手势采用
sticky intent；迟到回调受 generation/mode 门保护。任一层失配就回滚，不能证明回滚则
fail-closed，禁止伪 Mini、半交换和提前释放输入。

竖屏 Launcher 保持左右镜像的真实圆弧一笔选择并与 App Catalog 共用数据源：右底角
More 位于近左低位并向右上展开，左底角精确镜像。通知下拉
合同保留但暂不开发；横屏 0.8.3 仍不处理。`MFFullscreenShrinkGestureGeometry` 只是默认关闭
的诊断几何，尚未接生产系统手势与完整 owner 事务，不能宣称全屏缩 Mini 已闭合。

通知中心、控制中心、真实锁屏和 AppSwitcher 都只遮挡视觉并接管输入，不得写
Coordinator/Registry/SurfaceLease/几何。SpringBoard 的 Switcher ZStack band 不是
`UIWindowLevel`；AppSwitcher 出现时从可见 `SBMainSwitcherWindow` 读取真实 `windowLevel`，
临时下压稳定小窗层级，退出后恢复默认层级。

以上是 0.8.3 / schema 68 源码目标，必须以真机报告、统一日志和同步录屏验收。

### 历史：0.8.2 / schema 67 主挂载双角色架构

0.8.2 建立 `Base + Interactive + Mounted`、A/B 原子交换、满槽仅替换主窗与
主窗全屏时 Mounted 保持可见的架构。schema 67 对角色与 owner 做取证，但尚未
强制四层 typed 稳定态、Mini 独立输入盾、`0.70/0.34` 尺寸分界和 sticky intent。

### 历史：0.8.1 / schema 66 旧双会话方案

0.8.1 使用独立 Freeform、Mini 双击/自由移动、第三 App LRU 与全屏兄弟 FrozenHidden。
这些结论已被 0.8.2 产品合同废止，并由 0.8.3 硬边界继续约束；后续历史章节只作 ABI 与问题取证，不定义当前交互。

### 0.7.65 历史架构：唯一事务、OwnerResume 与 LiveSurfaceBinding

0.7.64 真机证据表明，`AppTaskIdentity`、Scene lifecycle owner、Workspace presentation owner、
floating presenter 和 Switcher snapshot 不能合并成一个“Scene 已存在”状态。0.7.65 将生产路径拆为：

```text
OpenTransaction(token/generation)
  -> Underlay owner release
  -> exact AppTaskIdentity validation
  -> existing Scene OwnerResume(FBUpdateSceneTransaction)
  -> floating presenter activation
  -> LiveSurfaceBinding validation
  -> SurfaceLease commit + reveal

CloseTransaction
  -> freeze last live frame
  -> restore A or Home
  -> exact target lifecycle Background/Released
  -> snapshot-only
  -> floating presenter close + task retained
```

`FBUpdateSceneTransaction` 在这里不是创建第二 Scene，而是让仍在运行的同一 process/Scene/handle 从真实
Background 恢复 client foreground lifecycle；省略它会得到 presenter 壳但没有实时 Surface。显示门不再把
Scene 的 layerCount 当作 presentation owner 证明，而是检查 expected presenter、presentationView、Shell host
和 client surface 的对象/层级绑定，同时用 Workspace route/front-display 观测排除系统重新抢占。

Switcher 的“任务存在”“排序到前面”“保存 suspend snapshot”被拆成策略。普通浮窗提交最多确保任务存在；
关闭只允许 snapshot-only；只有明确的用户 Switcher 排序动作才允许 `_addAppLayoutToFront:`。报告写入也有
稳定路径和成功/失败确认。该 schema 63 基线已由 0.7.66 取代。

### 0.7.64 主体架构：唯一任务身份、单 SurfaceOwner 与独立 underlay

0.7.64 不再把“B 是否是同一 App 任务”、“B 当前由谁呈现”和“B 小窗下面显示什么”
压进一个状态。三个正交状态面为：

```text
AppTaskIdentity       = process + FBScene + SceneHandle
SurfaceOwner          = WorkspaceFull | MeiFlowFloating | None
UnderlayPolicy        = PreserveCurrentApp | Home
SwitcherRepresentation = AppLayout + suspend snapshot（派生表示，不是任务身份）
```

同一 bundle 在一轮转换中必须继续指向同一 process、Scene 和 handle，并且同时只能有一个
实时 surface owner。`targetOwner` 只是 transfer intent；在确认 source 释放前不能 commit。
generation 门使迟到回调不能破坏新会话。如果 source 释放之后 target 又失败，状态必须
fail closed 到 `None`，不得宣称未观察到的旧 surface 已复活。

Flyme 非对称产品合同是：

```text
A WorkspaceFull + B MeiFlowFloating
  -> B 小窗下层保留 A

B MeiFlowFloating -> B WorkspaceFull
  -> A 进入后台，B 仍是同一 process/Scene/handle

B WorkspaceFull -> B MeiFlowFloating
  -> underlay = Home，不自动拉回 A
```

Home 因此是被确认的产品 underlay 转换，但 `_returnToHomeScreenWithCompletion:` 的方法返回/回调
不是 Workspace owner 退场证据。`full -> small` 要先唯一解析目标 Scene/handle/process，请求
Home，再等目标离开 frontmost 且原身份的后台生命周期连续两次成立，才能释放
`WorkspaceFull` 并进入 presentation-only。该路径不得触发 cold create、entity/process launch、
Scene update 或第二个 B Scene；新 presenter 还要重新比较三对象同一性。首个 client layer 未就绪
时保留 Home，不 reveal 黑壳。

`small -> full` 的 LaunchServices open 移出 SpringBoard main queue，避免 0.7.63 证据中约 10 秒的
主线程阻塞。只有 exact Workspace route/frontmost、唯一且同一 Scene/handle/process 和完整前台
生命周期连续两次成立，才 release floating source 并 commit `WorkspaceFull`。成功后仅做
keep-alive detach 的不可逆 cleanup，绝不 reactivate 退场 presenter。exact demotion 就绪时，
TaskBridge 禁止 AppLayout move-front，避免 Switcher 表示反过来抢占实时 owner。

报告存储也从旧 CFPreferences 大字典拆出：专用串行队列保证顺序，原子替换 current plist，
只把 terminal 请求追加到有条数/字节上限的 history，同时记录截断与写入错误；升级清理旧
CFPreferences 大键。schema 62 是待真机验证的实现目标，不是已完成声明。

### 0.7.63 历史架构：Flyme presentation 与 TrollOpen 系统 owner 机制分层

当前生产链固定为：Flyme 决定视觉状态、手势和动画；TrollOpen 的静态/真机证据决定 iOS App process、Scene
handle、`_UIScenePresenter`、Switcher AppLayout/snapshot 与 Workspace route 的底层合同。两层通过
`MFSmallWindowRequest`、`MFHostedSceneSession` 和显式 handoff transaction 相连，不再用视觉状态反推
FrontBoard 写操作。

```text
System Pan / 状态球 / 通知入口
  -> MFSmallWindowService
  -> MFSceneSessionProviderIOS17
  -> App + process + SceneHandle + FBScene
  -> _UIScenePresenter.presentationView
  -> MFFlymeWindowShellPresenter

系统任务侧：SceneHandle.displayItemRepresentation + _windowScene
  -> SBMainSwitcherControllerCoordinator AppLayout
  -> _UIScenePresenter snapshot -> SBApplication persistence

全屏交接：MFWorkspaceRouteObserver
  -> MFWorkspaceHandoffTransaction
  -> owner evidence complete
  -> detach Flyme shell + floating presenter only
```

0.7.63 的启动表示由系统 `XBApplicationDataStore` 的 launch compatibility/interface 模型读取目标 App
LaunchScreen，并在主线程离屏渲染；这只是冷态 representation 层，不触发 App open、process launch 或 Scene
factory。系统 App 图标只作为失败 fallback。

小窗转全屏不再先把 shell 放大全屏，也不再把 Workspace 方法同步返回当完成。transaction 必须观察到匹配
route、front-display 变化、唯一 external handle、同一 Scene/handle/clientProcess 与完整前台状态，连续两次
满足才执行 keep-alive detach；超时恢复 TaskBridge protection 并保持小窗。反方向“目标 App 已全屏再切同
App 小窗”已删除 Home request，但系统 full surface 的无 Home 退场 selector 尚未闭合，因此当前明确
fail-closed，不写伪成功日志。

Switcher 目前只闭合 SceneHandle 原生 display item/windowScene、已有 layout move-front、新 layout add、
presenter snapshot owner，以及 `frontDisplayDidChange:` / `_didDestroyScene:` 只读边沿。进入/取消/点任务/强杀
四路径的状态识别仍需 schema 61 真机时间线，尚未接入 UI freeze/rebind。

### 0.7.57 主体架构：可重建的进程内 Owner lease

sbreload 会清空任何 Objective-C 强引用 store，但不会保证系统 App Scene 同时销毁。schema 54 已确认现存
后台微信 Scene、handle 和 process 都有效，而状态球/底角请求在 provider 的无 record 门被拒绝。因此
`MFApplicationLifecycleStore` 不能继续被当作“Scene 是否属于系统”的事实来源，它只是可重建的执行凭证。

0.7.57 的恢复顺序是：系统外部 handle/Scene 作为事实 → 四实参 entity initializer 重建 Owner 包装 →
handle/Scene/identifier 三重对象同一性 → 写入有界 store → 执行既有 owner-definition resume。验证失败不会
降级到 LS 全屏 open、Scene factory、process launch 或 direct activation。schema 55 记录每个门。

### 0.7.56 主体架构：Owner 生命周期不动，首帧呈现与边缘输入解耦

schema 53 的当前事实是：微信和抖音冷态请求都进入真实系统 App/Scene/presentation 链；黑屏发生在 host
外壳已经显示而客户端 layer 尚未出现的窗口。0.7.56 没有以普通 `LSApplicationWorkspace` open 替换
Owner adapter，也没有为某个 App 拼冷启动页，而是在现有链上增加两个明确边界：

1. coordinator 可以完成 session/presenter 附着，但 shell 保持透明；readiness 出现第一个 client layer 后
   由 service 单独授权 reveal；
2. Flyme 边缘手势由 SpringBoard overlay 根坐标系的固定物理区域拥有，真实 App host 只负责 App 自身输入。

该拆分使 App 的冷启动、热态和页面状态继续归 App/Scene 所有，魅流只决定同一真实 host 何时可见及如何
改变 presentation。schema 54 是这一边界的真机证据面。

### 0.7.55 主体架构：bundle 生命周期与 presentation 分离

0.7.54 真机已经闭合微信和抖音的正常冷/热启动公共规律。0.7.55 因此不再保留微信专用生命周期核心：

```text
入口 -> MFSmallWindowRequest(bundleID)
     -> MFSceneSessionProviderIOS17
     -> MFApplicationLifecycleStore[bundleID]
     -> App/process/handle/Scene/presentation manager
     -> MFHostedSceneSession
     -> MFFlymeWindowShellPresenter
```

`MFApplicationLifecycleStore` 是容量 6 的每 bundle LRU，只保存 MeiFlow 需要的 Owner 引用；淘汰不会销毁系统
Scene。冷态、前台采用和 retained-owner 热恢复全部从 request bundle 解析。微信、QQ、抖音会话 connector
继续是 presentation 之上的可选能力，不参与 App 启动。

启动表示由独立 `MFLaunchRepresentationProvider` 提供。当前使用系统 App 图标 fallback；service 在 presenter
建立后继续实时读取 session 的 `presentationReadiness`，只有 `contentState=2 && layerCount>0` 才淡出表示，
避免 manager 已存在而客户端 surface 尚未到达时暴露黑屏。

此前无 retained Owner 时同步 `LSApplicationWorkspace openApplicationWithBundleID:` 恢复后台 Scene 的路径
已删除。0.7.55 在该状态只落 schema 53 并安全失败，因为普通 App open 不是小窗 Owner transition。此缺口是
下一轮唯一优先补齐的系统所有权合同；direct FrontBoard Scene 激活/工厂仍禁止。

### 0.7.54 架构核对历史：先取得正常 App 启动合同，再抽象全 App 核心

最终产品边界已经明确：所有已安装 App 都应能以正常系统启动语义进入小窗；微信、QQ、抖音只在通用小窗
之上增加会话头像/快捷导航连接器。冷态小窗不是另一套“造 Scene”产品，热态也不应重启进程；小窗与全屏
是同一 App 生命周期上的两种 presentation。

当前 `MFSmallWindowRequest`、coordinator、hosted session 和 presenter 协议具备通用形状，但
`MFSceneSessionProviderIOS17`、service、launcher 与通知入口仍写死微信。直接删除 bundle ID 门禁会把一个
只在微信上验证过的私有 Owner 链误当成系统通用启动合同，因此 0.7.54 只新增只读观察面：

```text
设置武装一次
  -> 立即回桌面
  -> 用户正常点击 App 图标冷启动 / 返回桌面 / 再点击热恢复
  -> MFNormalAppLaunchObserver 轮询系统只读状态
  -> schema 52 记录 App -> process -> handle/Scene -> layer/presentation 的状态变化
```

TrollOpen 的 LaunchImage/snapshot、presentation manager、resume 与 fullscreen handoff 静态链用于解释系统
轨迹，不能替代系统轨迹，更不能成为运行依赖。0.7.54 不调用 App open、process launch、Scene factory、
update 或 activate，也不安装私有方法 Hook；0.7.53 正式链保持不变。

### 0.7.53 当前源码事实：生命周期与呈现解耦

0.7.52 schema 50 真机历史显示，设置入口成功而底角/状态球立即失败。原因不是入口 UI，而是 provider
仍要求一个 Settings Scene 存在并进入后台；sbreload 后又把进程内 Owner lease 当作系统现有微信 Scene 的
采用门。0.7.53 删除了这两个生产依赖，当前调用链为：

```text
设置测试 / 左底角 / 右底角 / 状态球 / 微信通知
  -> MFSmallWindowService
  -> MFSceneSessionProviderIOS17 解析 SBMainDisplaySceneManager 的微信 Scene
     -> 0 个：cold-create（已验证的系统 Owner 冷启动）
     -> 1 个且前台：adopt-existing-foreground
     -> 1 个且后台：system workspace resume -> 校验仍为同一 Scene -> adopt
  -> system UIScenePresentationManager presenter
  -> MFFlymeWindowShellPresenter
```

微信进程、handle 和 `FBScene` 构成 App 生命周期；`interactive/minimized/edgeHidden/fullscreen` 只描述
魅流 presentation。小窗转全屏先让系统 workspace 接管同一 Scene，再关闭 presenter；全屏转小窗重新解析
并采用系统现有 Scene。Settings 不在链路中，Owner lease 只优化魅流自己创建的 Scene，不是资格证明。
schema 51 记录解析分支、对象 token、系统恢复/全屏耗时和完整 provider 错误。该设计已通过离线编译，
冷/后台/前台和双向转换仍需 0.7.53 真机闭合。

### 0.7.52 源码事实与真机纠正

0.7.49 的 Owner/Scene 冷热态合同保持不变。0.7.50 把它包进长驻生产服务；真机确认设置、状态球、
左右底角入口、真实内容、拖动和 pass-through 成立。0.7.51 真机进一步通过上角最小化/恢复、两个下角
锚点缩放和底边上下动作，但通知仍被系统快捷回复抢占；全屏虽最终成功，却先暴露桌面并等待约
10–11 秒；冷态则等待后直接显示微信主页，漏掉启动阶段。0.7.52 不改变 Owner 创建合同，只修正 shell、
通知触摸宿主和 Scene 展示/交接时序：

```text
设置按钮 / 左右底角 / MeiFlow 状态球 / 微信通知下滑
  -> MFSmallWindowService
  -> MFSmallWindowRequest
  -> MFSmallWindowCoordinator
  -> 长驻 MFSceneSessionProviderIOS17
  -> MFFlymeWindowShellPresenter
  -> MFPassThroughWindow
```

`MFFlymeWindowShellPresenter` 的 bounds 现在就是内容 bounds；整条上边、底边中点和两下角使用互斥透明
命中区，不再绘制横条、箭头或斜线。窗口状态按 `interactive -> minimized -> edgeHidden` 两级挂载，
点击逐级返回。通知 recognizer 绑定 `NCNotificationViewController.view`，并显式让关联系统 pan 等待
MeiFlow pan 失败。冷态 update begin 后尽早取得同一 Scene 的 presentation manager；全屏则保持现有
Scene/presenter 可见，先交给系统 workspace open route，再对称关闭小窗 presenter。仍禁止 direct
`FBScene activate/deactivate`；旧 `MFTrollOpenEntityInitializerObserver` 已在 0.7.62 从源码、设置与启动链删除。

MeiFlow 是一个运行在越狱设备上的跨进程插件。通知捕获入口仍只在 SpringBoard 的 `BBServer -publishBulletin:destinations:`；最小弹幕渲染客户端注入前台 UIKit App，并把透明 `UIView` 添加到该 App 已有的横屏 host window。消息采集逻辑不会复制到应用进程，renderer 也不会创建第二个前台 `UIWindow`。

项目最终目标不是制作一个外观相似的静态通知卡片，而是实现两条相互衔接的能力：

1. 在横屏游戏或其他沉浸场景中，以 Flyme 风格的单行弹幕显示消息。
2. 点击通知后托管官方微信、QQ、抖音等应用的真实场景，并以 Flyme 小窗交互呈现；消息应用通过独立连接器提供会话 ID、头像和准确的会话导航。

UI、动效和用户交互以 Flyme 7/8 的气泡通知、头像条以及 Flyme 9 的小窗外壳、悬浮与贴边状态为依据。iOS 侧权限与进程边界参考设备上已安装的 RootHide 插件以及公开的 iOS 多窗口实现，但不复制第三方专有代码。需求追踪见 `PRODUCT_REQUIREMENTS_TRACEABILITY.md`，官方原型证据见 `FLYME_SMALL_WINDOW_REFERENCE.md`。

## 二、项目目录与模块职责

### 当前目录

| 路径 | 当前职责 |
| --- | --- |
| `Tweak.xm` | Logos 入口；SpringBoard Hook `BBServer`，其他 UIKit 进程只启动弹幕客户端 |
| `MeiFlow.plist` | MobileSubstrate 过滤器；注入 SpringBoard 与当前 UIKit App |
| `Barrage/` | 弹幕应用注册、事件模型、内存传输、前台客户端、渲染和纯几何算法 |
| `layout/Library/libSandy/MeiFlow.plist` | 当前开发包以 `AllowedProcesses=*` 放行 Mach lookup；发布前必须收敛为明确调用方 |
| `prefs/` | PreferenceLoader 原生设置 Bundle；保存弹道、速度、颜色和高度 |
| `SmallWindow/` | 真 App 小窗请求、长驻服务、四入口、状态协调、iOS 17受管Scene session、Flyme外壳和诊断 |
| `SmallWindow/MFNormalAppLaunchObserver.*` | 用户武装的45秒只读正常App冷/热启动状态观察；0.7.64/schema 62，不参与生产启动 |
| `Makefile` | iOS 14.0 最低部署版本、arm64e、RootHide 构建配置 |
| `build.sh` | 将项目复制到无空格临时目录后调用 Theos 构建 |
| `control` | Debian 包元数据 |
| `docs/ARCHITECTURE.md` | 当前架构、目标架构、数据流和风险边界 |
| `docs/IMPLEMENTATION_PLAN.md` | 分阶段实施顺序、验收标准和回退要求 |

### 目标模块

| 模块 | 所属进程 | 职责 | 状态 |
| --- | --- | --- | --- |
| `MFAppRegistry` | SpringBoard | 维护应用 section ID、名称和适配能力，避免把微信逻辑写死 | 第一阶段 |
| `MFNotificationEvent` | SpringBoard | 将 `BBBulletin` 转为项目内部不可变事件 | 第一阶段 |
| `MFBridgeTransport` | SpringBoard / 前台 UIKit App | 传递带单调序号的短生命周期通知事件，不使用共享消息文件 | 第一阶段 |
| `MFForegroundBarrageClient` | 前台 UIKit App | 只在 `foregroundActive` Scene 中接收并显示事件 | 第一阶段 |
| `MFBarrageController` | 前台 UIKit App | 选择现有 host window、系统字体、1 至 3 弹道调度、颜色/速度/高度偏好、去重和显示生命周期 | 第一阶段 |
| `MFBarrageGeometry` | 前台 UIKit App | 无 UIKit 依赖的同轨安全起点与最早 lane 选择算法 | 第一阶段 |
| `MFSmallWindowState` | 纯逻辑模块 | 定义 Lightweight/Mini/EdgeHidden 与 Workspace owner 边界的合法转移 | schema 68 typed 硬门 |
| `MFSmallWindowRequest` | 公共模型 | 统一系统 Launcher/App Catalog 提交的 bundle 请求与来源元数据 | 第二阶段基础 |
| `MFSmallWindowCoordinator` | SpringBoard | 串行化 ready session 的展示、取消、失败回收和异步关闭 | 0.5.7 session 架构 |
| `MFSceneSessionProviding` | SpringBoard | 建立系统 Scene presenter，返回已激活的 presentation view | 0.7.0 协议实现 |
| `MFHostedSceneSession` | SpringBoard | 持有 presenter/host view，按 deactivate -> invalidate 对称关闭 | 0.7.0 presenter session |
| `MFSceneSessionProviderIOS17` | SpringBoard | 冷态执行request/process/update owner链并保留entity/handle租约；热态严格匹配同一运行中process后，以同一Owner重建完整definition/parameters update再进入presenter | 0.7.49冷态及连续六次热态正常内容通过 |
| `MFSmallWindowPresenting` | SpringBoard | 缩放系统presentation view并显示Flyme外壳 | 0.7.0外壳 |
| `MFSmallWindowService` | SpringBoard | 根路由；按 bundle worker/context 编排 Interactive/Mounted、原子交换、关闭与全屏交接 | schema 68 四层稳定态验证 |
| `MFSmallWindowSessionRegistry` | SpringBoard | 每 bundle 唯一、唯一 Interactive、唯一 Mounted 与原子角色 commit | schema 68 typed 角色硬门 |
| `MFSmallWindowLauncherController` | SpringBoard | 竖屏真实圆弧一笔 Launcher、更多面板与默认关闭的全屏缩回诊断门 | schema 68 待真机；横屏非本轮 |
| `MFNotificationSmallWindowController` | SpringBoard | 历史通知手势取证；通知下拉合同保留但本轮不接通 | 延后独立取证 |
| `MFPassThroughWindow` | SpringBoard | 仅命中真实交互子视图，透明背景触摸穿透 | 0.7.50真机无普通触摸异常 |
| `MFSmallWindowInteractionGeometry` | 纯 C | Shell 白条/底角阈值与诊断几何；Launcher 使用其独立圆弧几何 | schema 68 sticky intent 离线测试 |
| `MFFlymeWindowShellPresenter` | SpringBoard | Lightweight/Mini/EdgeHidden typed mode、主窗控制区与独立 Mini 输入盾 | schema 68 硬边界 |
| `MFConversationConnector` | 消息 App 适配器 | 为微信、QQ、抖音提供版本化会话查询与打开协议 | 第三阶段协议 |
| `MFConversationStore` | SpringBoard | 最近联系人、未读数、头像缓存和显示顺序 | 第四阶段计划 |

依赖方向必须保持为：系统通知入口 -> 内部事件 -> UI/窗口协调器。消息应用连接器只能通过明确的 IPC 协议提供会话能力，不能直接控制 SpringBoard UI。

0.7.62 已删除 0.4.x–0.7.49 的历史 Runtime/Scene/Host/Owner 探针、独立 Functional Controller 和旧同步 Host adapter 源码；它们不再出现在设置页、SpringBoard 启动链或 Makefile。历史结论只保留在实施记录中，不能重新作为生产入口接回。

## 三、核心调用链路

### 当前真实弹幕链路（0.7.9未修改）

```text
iOS 通知到达
  -> BBServer publishBulletin:destinations:
  -> 原始系统实现 %orig
  -> MFLogBulletin
  -> 按 section ID 过滤
  -> MFNotificationEvent 标准化
  -> MFBridgeTransport 分配单调 bridgeSequence
  -> SpringBoard 内存保存最多 3 秒 / 40 条
  -> Darwin notification 唤醒已注入的 UIKit 客户端
  -> 前台客户端通过串行 CFMessagePort 请求拉取 lastSequence 之后的全部事件
  -> 验证 UIApplicationStateActive 与 foregroundActive UIWindowScene
  -> MFBarrageController 选择该 Scene 已有的 key/normal host window
  -> 添加不参与布局、不可交互的透明 UIView
  -> 根据 1...3 条弹道的尾部位置选择最早可进入 lane
  -> 每条消息立即创建独立动画
  -> 按设置使用白色或彩虹单行文字，从 Scene 右边界移动到左边界
```

### 已实现并完成核心真机验收的弹幕链路

```text
BBBulletin
  -> MFAppRegistry 判断是否支持
  -> MFNotificationEvent 标准化
  -> SpringBoard 内存 IPC
  -> 前台 App 客户端验证 active 横屏 Scene
  -> MFBarrageController 去重并排队
  -> 前台 App 已有 host window 内的透明覆盖 view
  -> 单行消息从右向左运动
```

### 当前 system-owner 微信功能链路

```text
0.7.2安全恢复（历史已验收）
  -> 验证同一 Settings legacy FBScene
  -> 等待真实后台门
  -> 记录 frontboard-write-blocked
  -> 返回有界 open-failed；不创建 Scene/presenter/window

0.7.3 Owner 采集按钮
  -> 读取 Settings FBScene/workspace/client/clientHandle/clientProcess
  -> +[SBSceneManagerCoordinator mainDisplaySceneManager]
  -> SBMainDisplaySceneManager.displayIdentity -> FBSDisplayIdentity
  -> 记录 Scene-handle 方法面、RBSProcessHandle 和 entity initializer ABI
  -> 持久化 schema 2；mutationPolicy=none

0.7.4 交互期报告（已完成）
  -> TrollOpen caller命中16次entity.sceneHandle，initializer命中0次
  -> 多个entity token复用同一个handle token
  -> 结论：本次打开/缩小/关闭消费既有Scene handle，未闭合entity构造合同

0.7.5 启动观察（已撤回）
  -> 构造期mainDisplaySceneManager进入creatingIfNecessary
  -> SBFaceContactExpectationManager初始化断言；SpringBoard SIGTRAP

0.7.6 交互期复用分支观察
  -> SpringBoard正常启动时只注册Darwin请求监听
  -> 设置按钮触发后先同步写入阶段报告
  -> 精确ABI旁路TOJBClass012的两条reuseExistingScene分支60秒
  -> 记录request/handle/复用布尔值/原返回值；原实现始终优先
  -> 持久化schema 3；不读取owner、不观察initializer、不枚举或写Scene

0.7.7 Scene身份链观察
  -> 复用相同两个TrollOpen hook与60秒窗口
  -> 精确ABI读取FBScene.identifier和handle.sceneIfExists
  -> 记录Scene ID、同一性及242外层/243内层调用深度
  -> 持久化schema 4；不新增系统hook或Scene写入

0.7.8 冷/热owner链观察
  -> 0.7.7确认分屏转换与长按直达都复用同一微信Scene/handle
  -> 划掉微信后比较第一次冷状态长按与第二次热状态长按
  -> 只旁路TrollOpen实际调用的owner getters、sceneIfExists和完整entity initializer
  -> 记录匿名对象token与TrollOpen镜像偏移；原实现优先，不主动调用owner或Scene工厂
  -> 持久化schema 5；不放开任何Scene写入

0.7.9 微信冷状态功能实验
  -> Settings同一legacy Scene真实进入后台
  -> mainDisplaySceneManager.externalApplicationSceneHandles确认无微信Scene
  -> WeChat SBApplication + false + 同一main manager + 同一display identity
  -> SBDeviceApplicationSceneEntity -> sceneHandle
  -> 对同一handle有界轮询sceneIfExists，拒绝直接FBSceneManager工厂
  -> 验证微信Scene ID与FBSceneManager对象同一性
  -> uiPresentationManager -> createPresenter -> appearanceStyle=2
  -> activate -> presentationView -> Flyme测试外壳
  -> 8秒后detach -> deactivate -> invalidate；不自行destroy system-owned Scene

0.7.9 真机结果与0.7.10–0.7.17合同收敛
  -> initializer-only等待5秒仍无Scene，未进入presenter；证明缺少initializer后的系统触发
  -> 0.7.11叠加process transaction begin hook导致FBProcessManager copyWithZone异常，路径撤回
  -> 0.7.12恢复稳定observer；0.7.15确认execution-context helper属于SBApplicationSceneHandle
  -> 0.7.16确认request与application scene transition context是独立对象层
  -> 0.7.17确认SBWorkspace/SBMainWorkspace原生request factory及ABI

0.7.18 request factory-only对象验证
  -> 先完成60秒稳定observer并停止记录
  -> SBMainWorkspace.sharedInstanceIfExists
  -> UIScreen.mainScreen.displayConfiguration
  -> createRequest(options=0, displayConfiguration)
  -> 只读workspace/displayIdentity/applicationContext等getter
  -> 不提供builder、不执行transition、不启动process、不创建或修改Scene

0.7.18 schema 14真机结论与0.7.19单变量验证
  -> request为SBMainWorkspaceTransitionRequest，自动持有SBWorkspaceApplicationSceneTransitionContext
  -> workspace/display configuration保持factory输入对象，display identity匹配main-display owner
  -> TrollOpen静态调用只从request读取applicationContext，不引用builder/execute/transaction
  -> 0.7.19关闭全部观察Hook，60秒后验证Settings后台且微信无现存Scene
  -> 复用已确认四实参构造entity/handle，要求sceneIfExists仍为空
  -> 只调用_createApplicationSceneTransitionContextFromContext:entity:
  -> 只读返回context/actions；不addActions、不构造parameters、不启动process、不写Scene

0.7.19 schema 15真机结论与0.7.20单变量验证
  -> 首个helper返回UIApplicationSceneTransitionContext，actions=nil
  -> helper前后同一SBDeviceApplicationSceneHandle均无Scene，无Safe Mode
  -> 0.7.20重放已确认链；actions非nil则提前终止
  -> actions=nil时跳过addActions，只调用_createParametersFromTransitionContext:entity:
  -> 只读返回parameters与sceneIfExists；不进入process execution或Scene写入

0.7.20 schema 16真机结论与0.7.21单变量验证
  -> 第二个helper返回FBSMutableSceneParameters，handle仍无Scene
  -> provider block捕获同一handle、applicationContext、entity和FBProcessManager
  -> 0.7.21只调用_createProcessExecutionContextFromContext:entity:
  -> 不获取FBProcessManager、不创建transaction、不调用launchProcessWithContext:、不写Scene

0.7.21 schema 17真机结论与0.7.22–0.7.23单变量验证
  -> 第三个helper返回FBMutableProcessExecutionContext，handle仍无Scene；MeiFlow未调用显式launch
  -> 0.7.22只调用RBSProcessIdentity identityForEmbeddedApplicationIdentifier:
  -> 返回RBSEmbeddedAppProcessIdentity，handle仍无Scene
  -> 0.7.23只以非启动哨兵provider调用launch transaction initializer
  -> transaction成立、provider 0次调用且无Scene
  -> 0.7.24只读解析现存FBProcessManager singleton并调用processForIdentity:
  -> 两个singleton getter对象同一、微信process为nil且无Scene
  -> 0.7.25只读采集launchProcessWithContext:、_begin、_queue_launchProcess:实现字节
  -> schema 21反汇编确认Vv为oneway void，transaction私有方法属于内部状态机
  -> 0.7.26只调用一次FBProcessManager launchProcessWithContext:
  -> 3秒后只读检查processForIdentity:与同一handle的sceneIfExists
  -> schema 22确认FBApplicationProcess已注册但Scene仍为空
  -> 0.7.27只捕获launch后的原始x0并与已知活对象做指针比较
  -> schema 23确认x0非空但不匹配启动前已知对象，3秒后process注册且无Scene
  -> 0.7.28只比较原始x0与3秒后真实process/Scene的地址
  -> schema 24确认两者均不匹配，x0不能当作目标process/Scene
  -> 0.7.29不再launch，只读解析_begin五个ivar-offset全局和transaction继承链ivar表
  -> schema 25确认provider返回写入FBProcessExecutionContext类型的_executionContext
  -> 0.7.30单次launch后只用VM读取/ISA mask比较x0的有限类身份
  -> schema 26确认x0精确命中FBProcessExecutionContext，process注册但无Scene
  -> 0.7.31复刻TrollOpen provider并只调用一次继承的公共transaction begin
  -> 5秒后分别验收process与同一handle Scene；不执行request或直接Scene factory
```

0.7.3 没有 `sceneHandleProvider` getter。0.7.8已通过成功冷状态调用确认第三实参就是
`SBMainDisplaySceneManager`对象本身，第四实参就是该manager返回的`FBSDisplayIdentity`。
`process identity` 属于进程启动/连接准备链，不是 entity initializer 的直接 getter 参数。
0.7.4 已证明当前交互路径没有现场调用initializer，故不能用这轮handle事件确认第三实参。
0.7.5证明“运行期安全getter”不能外推为“构造期安全getter”。0.7.6继续保持
`ownerContractComplete=false`。0.7.7已用时间间隔确认分屏转换与长按直达都会消费同一个微信
FBScene/handle，闭合了消费层身份。0.7.8冷分支进一步闭合initializer四实参与异步handle时序：
返回时`sceneIfExists=nil`，约1秒后同一handle获得微信Scene；热分支直接复用且不再次初始化。
0.7.9只把这段已闭合的冷分支提升为E3最小实验，但真机在`owner-scene-timeout`结束，证明initializer
不负责触发Scene创建。0.7.10–0.7.17随后把缺口收敛到`SBMainWorkspace`原生request层，并确认不能
下沉到已被多个插件改写的process启动链。0.7.18已确认原生factory安全产生未执行request并自动填充
applicationContext；TrollOpen静态引用证明该request的当前已知职责是context工厂，不是待执行transition。
0.7.19–0.7.21已依次确认context、parameters与process-execution-context三个对象工厂，均不创建Scene；
第三个返回`FBMutableProcessExecutionContext`，代码未调用launch且没有Scene；后台process状态未单独采集。
0.7.22已确认process identity factory返回`RBSEmbeddedAppProcessIdentity`且没有Scene；0.7.23确认
launch transaction initializer创建对象、哨兵provider 0次调用且没有Scene。0.7.24只读确认process manager
singleton与微信冷态。0.7.25代码面已纠正`Vv24@0:8@16`为`oneway void`，并证明transaction私有方法
含内部状态与重入断言，不属于MeiFlow直接入口。0.7.26把系统owner
`FBProcessManager launchProcessWithContext:`提升为首个单次写实验。schema 22确认它只闭合process注册，
不创建Scene。TrollOpen调用点又暴露编译期对象返回与运行时`oneway void`的差异；schema 23确认x0为
启动前未匹配的非空值；schema 24又确认它不是3秒后注册的`FBApplicationProcess`或Scene。0.7.29据此
停止扩大错误的process假设；schema 25确认transaction要求`FBProcessExecutionContext`。0.7.30 schema 26
真机确认manager x0精确属于该类，且process虽延迟注册、Scene仍未创建。0.7.31据此复刻provider并只调用
一次继承的公共`begin`，由系统transaction状态机负责私有`_begin`/`_queue_launchProcess:`；MeiFlow不安装
二次Hook、不执行workspace request，也不直接调用Scene factory。Scene ready与关闭责任仍分别闭合。

### 目标会话切换链路

```text
收到消息
  -> 应用连接器解析稳定会话 ID 和头像
  -> 受控 IPC 传给 MFConversationStore
  -> 小窗底部显示最近联系人头像
  -> 点击头像
  -> IPC 发送“打开会话”指令
  -> 对应应用连接器在同一个 App 场景内切换会话
```

## 四、关键业务流程详解

### 1. Flyme 风格弹幕

- 触发：目标应用通知由 `BBServer` 发布。
- 输入：section ID、bulletin ID、标题、正文和时间。
- 分支：第一阶段只在横屏显示弹幕；竖屏继续保留系统原通知，不额外覆盖。
- 展示：单行文字从屏幕右侧进入，从左侧离开。默认 1 条、最多 3 条弹道；同 lane 后续消息在前一条尾部保持 28pt 间距。若新消息速度更快，调度器会增加起始距离，避免追尾。
- 字体：使用 `preferredFontForTextStyle:UIFontTextStyleSubheadline`，保留当前系统字体描述并增加 semibold weight，同时响应 Dynamic Type。
- 偏好：速度支持极慢、慢、正常、快、超快；颜色支持纯白与每条消息随机起始色相的逐字彩虹；首条弹道高度支持屏幕高度 5% 至 70%。
- 长文本：默认最多 80 个字符、最大宽度为 host 的 68%，使用组合字符边界截断并追加省略号。
- 失败处理：无法创建覆盖窗口时只记录错误，不阻断 `%orig`，因此系统通知仍正常工作。

### 2. 真 App 小窗

- 触发：点击弹幕、通知上的“小窗打开”，或后续边缘呼出入口。
- 输入：目标应用 bundle ID，以及可选的会话 ID。
- 处理：SpringBoard 通过受管理的 Scene/workspace transaction 创建或复用目标 App Scene，
  等待真实 surface 就绪后再交给 Flyme 外壳。只有系统事务证据证明仍不足时，才评估与
  Scene session 对称绑定的额外 assertion，不先创建裸 RunningBoard assertion。
- 输出：小窗内部是官方 App 的真实页面，不是消息内容的仿制 UI。
- 退出：关闭小窗时先停止输入和展示，再由 session 对称恢复或销毁 Scene，最后释放 host。

### 3. 联系人头像切换

- 小窗始终只托管一个消息 App 场景，不为每个联系人启动一个实例。
- SpringBoard 管理头像条和未读状态。
- 微信、QQ 等连接器分别负责把稳定会话 ID 转为应用内部导航动作。
- 首版建议显示最近 5 个联系人；“5 个”是本项目的首版交互约束，不宣称是 Flyme 的内部上限。

### 4. 多应用扩展

应用分为三个能力等级：

1. `notification`：能够捕获并显示弹幕。
2. `window`：能够托管真实应用场景。
3. `conversation`：连接器能够提供头像与准确会话切换。

QQ 等后续应用通过注册新描述和独立连接器扩展，不能在公共控制器中加入应用私有类名。

## 五、数据流与状态流分析

### 通知事件

内部事件至少包含：

- `eventIdentifier`
- `sectionIdentifier`
- `appDisplayName`
- `title`
- `message`
- `date`

事件在 SpringBoard 内存中短暂存在。正式版本默认不持久化消息正文，不上传任何通知或会话数据。

### 弹幕状态

`MFBarrageController` 拥有：

- 待调度事件队列（上限 40）。
- 正在移动的 `MFActiveBarrageItem` 列表，每项保留起终点、宽度、速度和开始时间。
- 每个 active item 的 lane index，用于按弹道查找最后一条消息。
- 有界的最近 bulletin ID 集合，用于避免重复发布。
- 一个挂在前台 App 已有 host window 上的不可交互透明 view。

所有 UIKit 状态只允许在主线程修改。

`MFBridgeTransport` 在 SpringBoard 中维护一个最多 40 条、3 秒过期的内存缓冲。客户端保留
`MFBridgeClientLastSequence`，串行拉取并一次交付所有更新序号，避免多个 Darwin 唤醒并发时覆盖或重复。

### 小窗状态

当前不把产品角色与 owner/transaction 压进同一个状态机：

```text
Base         = Home | WorkspaceFull(App)
Interactive  = 0..1
Mounted      = 0..1 (Mini | EdgeHidden)
Owner        = None | WorkspaceFull | MeiFlowFloating | Transferring
Transaction  = Idle | Opening | Closing
```

同一时刻只有 Interactive 可以把输入交给 App；Mini 实时但输入由 Shell 屏蔽。A/B 在
Interactive 与 Mounted 间的交换必须原子提交，不能由两个独立枚举写入拼成结果。

### 跨进程状态

会话 ID 是跨进程协议中的唯一稳定标识。头像只作为缓存数据，昵称和未读数可以更新；SpringBoard 不直接读取微信或 QQ 数据库。

## 六、注释与真实代码不一致的地方

旧 README 把项目描述为“系统通知观察插件”，这与 0.1.2 的真实代码一致，但已经小于新的项目目标。目标架构文档描述的是分阶段计划，只有在对应模块进入 Makefile 并由入口调用后，才算已实现。

通知捕获、前台 App 已有 host window 覆盖层、完整横屏右到左轨迹、突发有序传输和同轨跟随已在 iOS 17.1.1 目标设备的横屏游戏中验证。0.3.7 进一步验证设置保存、跨进程配置快照、三弹道、超快速度、彩虹文字和 30% 高度。0.4.5 已确认 Scene/layer/host ABI；0.4.6 只验证设置 Scene 的不可见 host container 构造与释放，尚未创建可见小窗或托管微信。

0.4.7 进一步确认设置 Scene 的 level 0 与 level 10 两个 `FBSceneLayer` 都能生成
`_UIContextLayerHostView`，并在未 attach 的情况下安全释放。`hostedLayers` 在手工构造后仍
为空，因此正式 adapter 必须自己维护 layer→host view 生命周期。

0.5.0 已按该结论实现 `MFSceneHostAdapterIOS17` 和 `MFFlymeWindowShellPresenter`：只允许
当前设置 Scene，adapter 自己持有逐 layer host view；外壳不可交互、不成为 key window、
不修改 Scene settings 或 RunningBoard 状态，并在 8 秒后清理。编译与离线测试已通过，
真机已确认能够显示和关闭，但把 host 改成卡片 bounds 会让原设置画面出现黑边跳动。
0.5.1 因此保持 Scene host 原生 bounds，只在外层等比 transform，等待真机复验。

0.5.1 真机视频确认顶部黑色区域包含系统状态内容，并在全宽与局部之间跳动。0.5.2 保持
几何不变、只选择 level 0 后黑条仍存在，因此 level 10 主要根因结论撤回。0.5.3 增加相同
UIWindow 的静态空壳 A/B，用持久拓扑与统一日志区分窗口 surface 和重复 Scene context。

0.5.3 真机确认静态空壳无黑条、Scene container 有黑条，且窗口、状态栏与几何参数完全
一致。0.5.4 因此保留同一 level 0 layer，绕过 `_UISceneLayerHostContainerView`，直接以
`_UIContextLayerHostView -initWithSceneLayer:` 构造内容宿主。

0.5.4 真机确认 direct context host 的内容和清理正常，但顶部黑条仍存在，说明 container
类不是根因。0.5.5 的固定延迟在 Settings 真正离开前台之前已经 attach，因此没有完成
前台/后台单变量验证；随后系统把 Scene 置为 `notReady/suspended`，live context 白屏。

0.5.6 不再尝试可见 host，只采集系统真实生命周期。其数据用于确定如何让游戏保持
`UserInteractiveFocal`、目标小窗维持有界 `ForegroundNonFocal`，以及 RunningBoard
assertion 的获取与对称释放边界；在这些 ABI 与状态值确认前不写修改路径。

## 七、当前架构的优点

- Hook 先调用 `%orig`，通知观察失败不会阻断系统发布。
- 过滤发生在 SpringBoard 的系统通知入口，不要求每个应用都授予普通通知读取权限。
- 最低部署目标已经固定为 iOS 14.0；当前构建架构仍为 arm64e、RootHide。
- 微信 8.0.75 和抖音 39.8.0 的通知捕获已经在目标设备验证。
- 0.3.2 在王者荣耀中验证了不改变游戏画面比例、横屏轨迹和前台进程稳定性。
- 目标架构把系统 UI 与应用私有会话逻辑分离，便于后续增加 QQ。

## 八、当前架构的风险点

- SpringBoard UI 崩溃会触发 respring，任何窗口功能都必须分阶段启用。
- `BBServer`、`FBScene` 和场景宿主均为私有接口，系统小版本可能改变签名。
- 真小窗的主要风险是触摸、键盘、旋转、前后台状态和进程保活，而不是窗口外框绘制。
- 微信、QQ、抖音连接器依赖准确的应用版本，升级后需要重新验证运行时类和选择器。
- 通知正文和联系人头像包含隐私数据，诊断日志必须可控且默认不落盘。
- 第三方插件过滤器只能证明注入边界，不能证明具体私有类或实现可以直接复用。
- selector、getter 或对象存在只达到“能力面证据”；未经成功路径实参/调用顺序观察，不能据此主动调用私有写接口。
- 0.7.3 已关闭 main-display manager 与 display identity 两个节点，但 scene-handle provider 仍是强候选而非已确认参数；不得把 getter 不存在误写成 provider 缺失。
- schema 2顶层`success`只代表Scene/workspace采集成功，不代表owner合同完整；0.7.4虽捕获既有handle复用，`ownerContractComplete`仍为false。
- 当前 libSandy profile 使用 `AllowedProcesses=*`，且通知 IPC 返回标题/正文；发布前必须增加调用方身份校验并收窄 profile。
- Darwin notification 只是唤醒信号；如果事件突发持续超过 3 秒、超过 40 条或前台客户端长时间卡顿，旧事件会按设计被丢弃。
- MobileSubstrate 仍需按 `com.apple.UIKit` 注入才能覆盖未知的前台游戏；当前构造器已对 Apple 系统 App、extension 和无 bundle ID 进程立即返回，但 dylib 加载面仍广于业务运行面。
- iOS 14.0 是最低部署和安装门槛，不代表 iOS 14 至 16 已完成真机兼容验证；尤其要逐版本核对 BulletinBoard 私有签名与越狱注入方案。

## 九、后续重构或优化建议

1. 保持已经真机通过的弹幕路径冻结，后续只做回归，不再修改其窗口架构。
2. 用0.7.8冷/热对照闭合TrollOpen的main-display manager、external handles、display identity与initializer四实参；不自行发起owner getter、initializer或Scene工厂调用。
3. 四个实参、返回 entity/handle 和清理责任全部闭合后，才设计由system-owner adapter发起的最小实验；触摸、键盘和 Flyme 外壳继续后置。
4. 从 iOS 17.1.1 开始建立版本 adapter；iOS 14 至 16 按真实运行时分别验证，不能只按版本号切 selector。
5. 微信连接器先只增加运行时诊断，拿到 8.0.75 的真实会话调用链后再实现导航。
6. IPC 只开放有限命令和有限目录，避免通配进程权限，并验证 Mach 调用方身份。
7. 每个阶段保留独立开关和失败回退，SpringBoard 连续崩溃时自动关闭新功能。历史错误与永久禁用路径见 `SMALL_WINDOW_PITFALLS.md`。

## 十、横屏弹幕渲染宿主决策

真机迭代已经确认 `UIScreen.bounds`、`UIApplication.activeInterfaceOrientation`、
`SpringBoard._frontMostAppOrientation` 与 `UIScreen._interfaceOrientation` 能正确返回
当前前台 App 的横屏方向。当前裁剪并不是方向判断失败，而是覆盖窗口绑定到
`SBSystemApertureCurtainWindowScene` 后，该 scene 的内容坐标仍固定为 `393x852`；
scene 合成边界会裁掉窗口外内容，视图变换和关闭 `clipsToBounds` 都不能绕过它。

后续按以下顺序验证渲染宿主：

1. 运行时确认 `SBFTouchPassThroughWindow`、`SBFWindow`、`SBWindow`、
   `SBTransientOverlayWindow` 等 SpringBoard 窗口类和初始化方法在 iOS 17.1.1 上
   是否存在。
2. 优先使用能根据 SpringBoard 前台 App 方向自动布局的系统触摸穿透窗口；根控制器
   声明支持横竖屏，弹幕轨迹只使用宿主窗口自己的 `bounds`，删除手工窗口旋转和
   `fixedCoordinateSpace` 映射。
3. 若系统窗口不能同时满足“覆盖前台 App”和“获得横屏 bounds”，则把最小弹幕
   renderer 注入当前前台 App 进程，通过只读 IPC 接收标准化通知事件。该 renderer
   直接加入前台 App 的横屏业务 window，因此与视频播放器弹幕使用相同的坐标边界。
4. 前台 App 注入是回退方案：需要增加目标进程过滤、进程切换同步和崩溃隔离，不能
   把消息采集逻辑复制进每个前台 App。

0.2.15 真机验证后已结束 SpringBoard 系统窗口路线：
`SBFTouchPassThroughWindow -initWithFrame:` 在目标系统运行时不能产生可用窗口，实际仍
回退到绑定 `SBSystemApertureCurtainWindowScene` 的 `NBPassthroughWindow`，其
`windowBounds=393x852`，而物理横屏为 `screenBounds=852x393`。0.3.0 因此采用第 3 项：
SpringBoard 只发布短生命周期内存事件。0.3.1 曾在前台 App 中创建第二个 `UIWindow`，
真机导致王者荣耀连续崩溃并出现画面比例异常，因此该实现已经废弃。0.3.2 只在游戏
已有 host window 内添加透明 view，直接使用该 view 的横屏 bounds，不再使用手工
`+/-90` 度旋转或 fixed-space 映射，也不改变游戏 window 拓扑。

视频弹幕库可以借鉴轨迹、限流、触摸透传和 `CADisplayLink` 驱动，但不能解决跨 scene
窗口归属；它们的 renderer 本来就被添加到播放器已正确旋转的业务 view 中。

## 参考依据

- [Flyme 7 气泡通知与小窗模式](https://www.flyme.com/flyme7/)
- [Flyme 8 应用小窗、平行小窗与通知气泡](https://www.flyme.com/flyme8/index.html)
- [Flyme 8 官方通知气泡 UI 素材](https://www-res.flyme.cn/resources/flymeos/v4/flyme8/_next/static/images/views/window/img/notify_wechat@2x-bda7e4145532821ec01b687b4d2f0270.png)
- [MilkyWayReborn iOS 多窗口公开实现](https://github.com/34306/MilkyWayReborn)
- [Apple UIScreen coordinateSpace](https://developer.apple.com/documentation/uikit/uiscreen/coordinatespace)
- [Apple UICoordinateSpace](https://developer.apple.com/documentation/uikit/uicoordinatespace)
- [BarrageRenderer iOS 弹幕渲染器](https://github.com/unash/BarrageRenderer)
- [DanmakuFlameMaster Android 弹幕引擎](https://github.com/bilibili/DanmakuFlameMaster)
