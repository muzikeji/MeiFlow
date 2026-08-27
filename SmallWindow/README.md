# MeiFlow 真 App 小窗模块

当前源码候选：**0.8.8-168 / build 808 / schema 68 / iPhone16,1 + iOS 17.1.1 精确运行基线**。167真机已确认全屏→Floating、白条6–9ms视觉关闭、同Scene/process后台热激活→Floating均正常；唯一可见问题是Workspace activation期间全桌面壁纸变黑。旧72代码证明原产品是透明全屏容器加局部启动卡，黑底来自130切换系统Workspace冷启动时新增的单Home-window snapshot fallback。168保留167系统Workspace/Handoff后端，拆出`MFStartupUnderlayShield`与局部launch card：shield按同一WindowScene实际层级组合当前key underlay及其以下窗口，不写私有壁纸类、不使用黑色fallback；局部卡通过统一StartupRoleGeometry覆盖竖竖/竖横/横竖/横横的Lightweight与左右Mini，初始Mini先到最终锚点再对齐卡。完整测试、Final构建和验包通过，完整桌面合成与Mini视觉待真机。方案四“后台Scene直接Floating”只列未来研究，生产继续禁用。产品动作和当前
状态以 [`PROJECT.md`](../docs/PROJECT.md) 为准；长期工作规则见
[`CONSTRAINTS.md`](../docs/CONSTRAINTS.md)，任务见 [`DEVELOPMENT.md`](../docs/DEVELOPMENT.md)，
统一小窗职责见 [`SMALL_WINDOW_ARCHITECTURE.md`](../docs/SMALL_WINDOW_ARCHITECTURE.md)，
失败方向见 [`PITFALLS.md`](../docs/PITFALLS.md)。

## 1. 当前运行模型

```text
Base(Home 或 WorkspaceFull App)
  + Interactive(0..1，唯一可操作主小窗)
  + Mounted(0..1，Mini 或 EdgeHidden)
```

`Freeform` 已从当前产品模型删除。主小窗可顶部移动、双底角等比缩放，底部白条上推
进入左右 Mini、下拉交给 Workspace 全屏。Mini 保持实时内容但禁用 App 输入，只支持
单击成为主小窗、横向跨中线换边、向外贴边隐藏和上推关闭；没有双击全屏和自由停放。
EdgeHidden 点击或向内拖只恢复 Mini。

### 1.1 统一原生 Scene 与展示几何

SmallWindow 只有一条原生托管链：一个目标进程、一个 exact `FBScene`/handle；稳定态一个floating
owner/`_UIScenePresenter`/系统`presentationView`，handoff只允许同一Scene的source/target owner短暂
make-before-break overlap。目标 Scene 的原生 frame 由
`MFSmallWindowNativeSceneGeometry` 从 fixed display 的短/长边与目标 App 方向策略解析，绝不从
当前底层 Workspace 的 `UIScreen.bounds` 照抄；物理显示方向只决定 Panda/rail/Dock/小窗槽位。

`MFSmallWindowPresentationGeometry` 是四种组合共享的纯值内核：竖→竖、竖→横、横→竖、横→横
都以目标 Scene 原生尺寸做一次严格 aspect-fit，App 内容不裁切、不拉伸、不旋转像素。旧
Lightweight、portrait-landscape card 与 landscape-workspace 函数只是职责适配器，最终都调用
该内核。Lightweight、Mini 和 EdgeHidden 共享同一 geometry snapshot 与 UIKit display basis；
角色变化只改变 Shell scale/center/input，不创建第二 Scene、第二 host 或稳定截图。

跨方向冷启动不再使用129的direct FrontBoard factory。Scene确实不存在时，正常Workspace请求先建立
App自己的primary Scene和方向，transition cover遮蔽可见中间态；目标Scene以目标native bounds ready后，
Service先为该exact Scene注册`MFSceneSurfaceHandoffSessionProvider` waiter，再请求Home触发系统原生
owner setter。前台热转与冷启动从这里开始共用同一个PresentationLease、ExecutionLease、Handoff和
SurfaceLease make-before-break提交链，不再先释放source再执行legacy `FBUpdateSceneTransaction`重建
presentationView。整屏cover在exact source release后立即移除，只保留同位置小卡到第一张live layer。
已有唯一系统后台Scene也不再直接创建legacy presenter：系统先热激活同一Scene/process，transition
cover遮蔽中间全屏态，目标native bounds ready后走相同Handoff。该路线不创建第二Scene或冷启新进程。

## 2. 真实调用链

```text
系统级竖屏底角手势
  -> MFSmallWindowLauncherController
  -> MFSmallWindowAppCatalog
  -> MFSmallWindowService（根路由/角色事务）
  -> MFSmallWindowServiceSupport（无实例状态名称、lease 与诊断支持）
  -> MFSmallWindowSessionRegistry（Interactive + Mounted）
  -> per-bundle MFSmallWindowSessionContext / worker
  -> MFSmallWindowOpenTransaction
  -> MFSceneSurfaceHandoffSessionProvider（前台、冷启动与后台热激活统一 Handoff）
  -> MFSceneSystemBackgroundTransition（白条关闭后的系统后台提交）
  -> MFHostedSceneSession
  -> MFFlymeWindowShellPresenter
  -> MFSmallWindowCoordinator
  -> MFSmallWindowSurfaceLease / MFWorkspaceHandoffTransaction
  -> MFSmallWindowTaskBridge / MFSmallWindowReportStore
```

职责：

- `MFSmallWindowService` 串行执行跨 bundle 的选中、替换、交换和 Workspace owner 交接；
- `MFSmallWindowService` 另持有单一 latest-wins Launcher App 意图：backend busy 时只
  捕获/覆盖用户选择，不修改 Scene；标准队列或锁屏恢复结束后重验安全边界再执行；
- `MFSmallWindowServiceSupport` 承接无实例状态的名称映射、锁屏恢复判定、owner/lease
  快照和诊断压缩；不得持有 Router/Worker/Scene/Presenter 可变状态；
- `MFSmallWindowSessionRegistry` 每 bundle 唯一，只保存一个 Interactive 与一个 Mounted；
- `MFFlymeWindowShellPresenter` 管理可见几何和输入屏蔽，不证明 Scene owner 成功；
- `MFSmallWindowCoordinator` 只接受合法 presentation 转换；
- `MFSceneSurfaceHandoffSessionProvider` 只认领exact Scene waiter对应的已激活handoff，不启动App且无legacy fallback；
- `MFSceneSessionProviderIOS17` 暂只承载尚未迁移的后台/冷启动路径；
- `MFSmallWindowSurfaceLease` 用`Prepared→TargetAcquired→SourceReleased→Commit`表达make-before-break；
- `MFSmallWindowTaskBridge` 只维护系统任务表示，AppLayout/snapshot 不是实时 owner；
- `MFSmallWindowReportStore` 写 schema 68 current/history，报告只取证，不驱动状态。

## 3. 角色规则

### 3.1 主小窗与挂载窗

- `Interactive=A`、`Mounted=B` 时点击 B：B 成为主小窗，A 变为 Mini；
- A 白条上推且 B 已挂载时执行同一原子交换；
- 交换的 UI、owner 与 Registry 必须全成或全不成，禁止半交换；
- 主小窗下拉全屏时 B 继续可见，不执行旧“冻结并隐藏兄弟浮窗”。

### 3.2 选择新 App

| 现有角色 | 新 App D |
| --- | --- |
| 空 | D → Interactive |
| 仅 Interactive=A | A → Mini；D → Interactive |
| 仅 Mounted=B | B 不变；D → Interactive |
| A 主 + B 挂载 | keepalive close A；D → Interactive；B 不变 |

这取代了旧 LRU 泛化淘汰。

### 3.3 当前全屏 App 缩回的产品矩阵

| 现有 floating | 产品结果 |
| --- | --- |
| 空 | 当前全屏 X → Mini；Base=Home |
| 仅 Interactive=A | A → Mini；X → Interactive；Base=Home |
| 仅 Mounted=A | A 不变；X → Interactive；Base=Home |
| Interactive=A + Mounted=B | X 不加入；普通返回 Home；A/B 不变 |

该矩阵由固定的全屏缩 Mini 输入直接调用，不依赖设置开关：竖屏全屏 App 从底部
Home-indicator 中间带斜向上滑，明确进入左/右顶部目标区后，
`MFFullscreenShrinkGestureRecognizer` 才接管系统手势并将当前 App 路由到对应侧 Mini。
普通竖直 Home 上滑保持 `Possible`、不申请 assertion，并继续交给系统；底部左右物理角
仍归独立 Flyme Launcher 所有。`MFFullscreenShrinkGestureGeometry` 及其聚焦单测是这条
固定功能的输入合同，不是可删除的旧诊断入口。

## 4. Shell 输入合同

- Interactive 顶边：本地总高 `40pt`，边线上方、下方各 `20pt`，再乘当前小窗 scale；
  蓝色区域本身取得窗口命中并独占拖动，不再由透明根视图或 App 内容手势仲裁；
- Interactive 左/右底角：各由本地 `64pt` 长、`20pt` 厚的竖臂与横臂组成 L 形圆角热区，
  整体随小窗 scale 缩放，并以对侧上角为锚点等比缩放；主小窗角臂锚定 App 内容底边，
  不再锚定白条下方的 shell 底边；
- Interactive 白条：上推按落点决定左/右 Mini，下拉全屏；中央白条双击与 Mini/EdgeHidden
  关闭使用同一即时后台事务，不再隐藏一个仍处于前台的 Scene，也不存在
  `manualCloseParked`。白条仍为 `48×4pt`，与上方内容、下方头像的本地间距均为 `10pt`；
- Interactive 窗外：触摸穿透给下层 Home/App，不关闭主小窗；
- 锁屏恢复：锁定 exact live generation 时只在内存冻结 content card 最后一帧并撤销输入；
  raw/shared lock 明确 unlocked 且 Scene 已 background/contentState 0 的第一个样本立即
  same-Scene rebind。Replacement 在 snapshot 后保持 hidden，只有同 Scene/handle/process、
  ready/contentState 2/layerCount、frozen structural/live binding 全部成立才原子 thaw 并
  恢复输入；重锁、Scene destroy、身份漂移与有界失败都禁止 reveal；
- Lightweight 键盘：“下沉键盘”默认关闭，关闭时保持 App 原有的小窗内键盘；开启后
  UIKit 只对根路由发布的 exact bundle/Scene/generation 应用物理屏幕键盘参考尺寸，
  并以 `UIWindowScene._scene.identifier` 做精确 Scene 匹配。44 的 SpringBoard hook 仅在
  系统 `layoutSubviews` 完成后登记 `_UIKeyboardLayerHostView`，由下一主队列循环中的独立
  carrier 事务把真实宿主移到其自身 `UIWindowScene` 的非 key 透明窗口；键盘矩形内直接
  命中真实宿主，矩形外穿透。identity、可见帧、锁屏或 Switcher 任一不稳定即恢复原层级；
  App shell 不临时上移。44 已由用户真机确认键盘可独立下沉显示；46 使用屏幕比例标定
  的裁剪 viewport，但真机日志证明它错误继承并再次叠加了 App 小窗 transform。47 改为
  独立、单次 carrier 缩放，原 transform 只供恢复；每次宿主布局后的异步 reconcile 重新
  校正。真机又证明 UIKit 会先给出约 `37pt` 临时 frame，再给出约 `278pt` 正式 frame；
  截屏服务还会把宿主收回系统窗口。48 拒绝用临时条首次挂载、在正式 frame 到达时动态
  重排，并对系统收回执行最多三轮的延迟重获取，稳定 3 秒后才重置预算。键盘顶部同样
  使用上、下各 `20pt` 的真实独占交互面，移动与缩放仍只作用于 viewport；48 待真机；
- Mini：实时画面 + 全面输入屏蔽；tap/pan 由唯一 system-global input owner 接管；
- EdgeHidden：App 内容完全隐藏，只保留独立边缘胶囊；
- 通知中心、控制中心、Switcher 与 LockScreen 只由系统层遮挡并接管输入，不产生新的
  presentation 或 surface freeze，也不写 Registry/Coordinator/几何。Switcher 的系统窗含透明区域，
  因而不能只靠更低 `windowLevel` 保证不可见；其可见期间仅把最终小窗 `UIWindow` 的 alpha/input
  临时关闭，隐藏后精确恢复，原 shell、host、形态、几何和 Mini generation 全程不变。

### 4.1 0.8.8 硬边界（沿用 schema 68 产品合同）

- Coordinator、Presenter、Registry 和 SurfaceLease 在每个稳定点必须对齐同一
  typed 状态；几何尺寸和位置只是呈现，不得反推业务状态；
- Lightweight 最小可见 scale 固定为 `0.70`，Mini 固定为 `0.34`，两个形态不得重叠；
- Mini 独立输入盾覆盖可见区并拥有 tap/pan，托管 App host 同时显式禁用内容输入；
- Lightweight 白条和 Mini/Edge 手势在越过阈值后锁定 sticky intent，松手前小幅回撤不取消；
- 动画完成和异步回调必须通过 generation/mode 门；任一层校验失败就回滚，
  回滚无法证明时 fail-closed，不提前释放输入或对外声明成功。

## 5. 入口边界

- 竖屏使用左右底角真实圆弧一笔 Launcher；App 圆弧以物理底角为圆心，
  `…` 是弧内独立节点，快捷项按“已添加”顺序从圆弧上端向下排列，左右严格镜像；
  扇形展开层仅比实时 FloatingDock 高 `0.01`，允许图标覆盖 Dock，但仍远低于
  CoverSheet、Control Center 与 LockScreen；MeiFlow 内部 transition/recovery 不阻止
  手势和菜单即时反馈；明确的 `locked -> unlocked` 后只对仍在退场的 CoverSheet 提供
  3 秒窄输入例外，CoverSheet hidden 后立即撤销，真实锁屏、稳定通知中心、Control
  Center、AppSwitcher、方向/设置门仍拒绝；
- `…` 打开最终 More 面板：顶部“已添加”统一控制最多 5 个底角快捷项，管理态支持
  App/Function 加减与长按拖动排序；App 页每次打开动态刷新当前设备可见可启动应用，
  按 A–Z/# 分组，Function 页当前提供需真机烟测的微信“扫一扫”；设置页仍保留三 App
  兼容开关；
- 通知横幅下拉由 `SBNotificationBannerDestination` 系统 stage transition 入口处理：只在
  锁屏状态通过共享 `MFSystemLockState` 明确解析为 `unlocked`、对应
  `sectionIdentifier` 能解析为已安装 App 且
  SmallWindow 根路由同步准入后，打开
  该 App Lightweight 并消费系统 transition；不执行 notification action、不传正文。
  `isLocked` ABI 缺失、签名不符或调用异常均为 `unresolved`，完整回原系统行为；
  微信会在通知对象值图中以候选字符串 exact lookup SpringBoard QuickReply Store；仅
  唯一命中才携带稳定 `opaqueHandle`，并在 Lightweight owner/Registry/SurfaceLease
  稳定提交且 current-generation rebind 完成后请求切到对应会话。失败保持普通微信
  小窗；QQ、抖音精确会话的源码候选已进入当前生产编译链，但 QQ connector 尚未闭合，
  抖音 80 候选仍待目标设备安装验收，均不得写成已验证能力；
- 横屏 panda orb 已进入生产编译链：前台方向族与 exact left/right 必须同时解析且无冲突，
  再通过 `UIScreen.coordinateSpace` 与 overlay 的 `UICoordinateSpace` 双向换算物理左右边，
  中心点回环误差超过 1pt 即隐藏，不再直接把 SpringBoard root bounds 的本地 X 轴当物理
  左右。支持展开/半隐藏、拖动贴边、位置持久化和打开同一 More 面板；源码与离线策略测试
  已覆盖，真机视觉、触摸、横竖屏切换和游戏内手势竞争仍待验证。
- 目标 App 的 `UISupportedInterfaceOrientations` 决定受限 App 的原生 Scene aspect，并通过
  `UIScreen.fixedCoordinateSpace` 的短/长边生成目标 frame；已有混合方向 Scene 优先沿用其真实
  `interfaceOrientation`，冷态无法解析时才回退当前显示 aspect。插件不调用私有
  `setInterfaceOrientation:`，目标 App 自己提交最终方向与客户端 layer。
- 117 的 hosted-surface 90° adapter 已被真机录屏否定并删除：真实 App window 已为
  `852×393`，system presentation host 仍为 `393×852`；旋转旧 host 会连同其内部裁剪边界一起
  旋转，产生黑块、局部画面和反向内容。118 的 App 内 foreground witness 共享弹幕现有 key
  window 采样，并新增 exact Scene、公开 `interfaceOrientation` 与 geometry generation；它只读，
  不请求或强制方向。
- 受限目标方向与初始 host 不匹配时，Service 等 App window 达到目标比例后，最多一次执行
  opening-only same-Scene presenter refresh：仅 deactivate/invalidate 旧 floating presenter，下一
  主队列周期从同一 Scene 创建 replacement presenter；不调用稳定态 `preserveApplicationTask`，
  不提交 system background，不写 foreground/backgrounded。同 Scene/handle/application/process、
  replacement layer contextID、App 原生 interfaceOrientation、replacement host aspect 与 live
  binding 全闭合后才 reveal。Presenter 对
  client surface 只做 aspect-fit scale，生产路径不再旋转 client pixels；12 秒仍不闭合则
  `client-native-orientation-surface-timeout` fail-closed。稳定态锁屏/Surface 恢复仍使用原 rebind，
  两条事务不可互换。
- 竖屏物理屏承载横屏 App 时使用 portrait slot policy，红框只作为约 380pt 宽度和位置参考；
  内容高度严格由目标原生宽高比推导，再追加共享白条 chrome，不为固定高度增加 letterbox，
  不允许裁切或拉伸。Panda、App rail、More、头像 Dock 与 shell 不再把
  `LandscapeLeft/Right` 枚举硬编码成正负 90°；全部通过 UIKit 转换物理 X/Y 基向量后共用同一
  display-to-overlay 变换，映射不闭合就隐藏/不 reveal。
- 物理横屏使用统一 landscape slot policy：Panda 半隐藏、5 App + 省略号竖栏、固定大窗槽；有
  renderable 头像 Dock 时同槽原位替换为竖向 Dock。Mini 的左右锚点、持久 Y 和 Shell transform
  同样经物理显示坐标转换；稳定 Mini/EdgeHidden 遇到方向变化会应用新 snapshot，只有真实拖动、
  handoff/freeze 或 Dock 过渡期间才延迟提交。

## 6. 永久 owner 护栏

- 同 bundle 唯一 process/Scene/handle/任务卡；
- 同 App 唯一实时 Surface owner；
- owner transfer 成功前不拆 source presenter，live binding 成立前不 reveal；
- Home completion、route、frontmost、AppLayout 或 snapshot 单项都不是成功证据；
- close 只撤 floating presentation并保留后台任务，失败必须回滚原稳定角色；
- 迟到回调必须通过 exact context、generation 和 record 身份门。

## 7. schema 68 真机门

1. 竖屏底角在 Home 和普通 App 全屏均可一笔选择，且无 Safe Mode；
2. 主小窗移动、双底角缩放、白条左右 Mini、下拉全屏、白条双击关闭全部成立，
   窗外点击穿透且不关闭；
3. Mini 实时不可操作，单击/换边/EdgeHidden/上推关闭成立，无双击全屏；
4. A/B 原子交换和四种新 App admission 结果一致；
5. 主小窗全屏后 Mounted 保持可见；
6. 关闭后二开保持原页面、唯一系统任务，无黑/白壳；
7. schema 68 日志与同步录屏能够证明四层 typed 稳定态、角色 commit 与 owner commit 对齐；
8. 真机证明 Mini 内容不可操作但输入盾的单击/拖动可用，Lightweight 与 Mini 尺寸不混淆；
9. 阈值后小幅回撤仍执行 sticky intent，失败路径只能回滚或 fail-closed，不出现半稳定态。
10. 任意可启动 App 的通知下拉只产生对应 Lightweight，不先拉起全屏 App；44 独立键盘
    下沉主链已通过，46 的键盘 viewport 移动/缩放与新版主小窗热区另行验收，且不得移动
    App shell。
    微信精确聊天另行验收。

## 8. 文档边界

模块细节以源码为准；项目事实、任务状态、长期约束和已证实坑分别维护在
[`PROJECT.md`](../docs/PROJECT.md)、[`DEVELOPMENT.md`](../docs/DEVELOPMENT.md)、
[`CONSTRAINTS.md`](../docs/CONSTRAINTS.md) 和 [`PITFALLS.md`](../docs/PITFALLS.md)。

历史中的独立 Freeform、Mini 双击全屏/自由移动、第三 App LRU 和全屏兄弟
FrozenHidden 均已废止，不得反向影响当前发行版。
