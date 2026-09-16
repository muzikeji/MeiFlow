# 小窗方向与视频播放：设计及分阶段验证

状态：当前源码为 294；[290 新实机结果](DEVICE-2026-09-07-290.md)已经确认真正冷启动可打开、方向与比例正常、无短暂全屏、触摸正常。291 根据录屏修正启动卡片与原生 Shell 的重复交接，[291 新实机验收](DEVICE-2026-09-07-291.md)已确认本轮启动移位、突然变宽和灰闪消失。阶段 A 已修正四方向校验并读取[本机系统方向机制](SYSTEM-ORIENTATION-EVIDENCE-2026-09-07.md)；289 已打通已有后台 Scene，290 增加原生进程启动和首次 Scene 初始化。底层 owner 映射、独立参与者生命周期、完整横竖工作区矩阵及运行期双向子场景仍需继续，不能把直接承载或单个冷启动样本标为整体方向重构完成。

292 同步处理[横屏布局和右侧白条](LANDSCAPE-LAYOUT-2026-09-07.md)；这是显示与输入调整，不代表运行期视频方向协商已完成。

## 1. 产品规则

用户已经明确：当前页面同时支持横竖屏时，小窗默认跟随底层工作区；竖屏 App 可以进入横屏子场景，横屏 App 也可以进入竖屏子场景。该规则必须覆盖同一 Scene 的运行期变化，不能按应用名称分类固化。

据此建议以下规则：

- 底层全屏工作区与每个小窗各自拥有方向状态。打开、点击或旋转小窗不能被解释为要求底层 App 旋转或切换。
- 双向页面默认跟随当前底层工作区；只支持一个方向的页面保持其有效方向。
- App/播放器明确请求的方向，在对应页面意图仍有效时优先于“默认跟随”。竖屏页面进入原生横屏播放后，同一逻辑小窗调整为横向；退出后按新页面能力及最新底层方向重新决策。
- 横屏页面进入原生竖屏子场景时按同一规则处理，退出也重新读取能力与当前底层方向，不强制恢复安装声明中的横屏。
- 冷启动和热启动都以“目标应用真实画面首次展示时已经处于小窗”为目标。等待 Scene/Surface 时允许小窗内加载状态，不将先切系统全屏再返回设为普通打开合同；替代获取路径仍须验证。
- 播放器的“全屏”表示占满小窗内容区域，不等于把 App 升为系统全屏。白条下划才属于魅流的显式系统全屏意图。
- 看到横向视频画面、窗口变宽或手机传感器变横，不足以证明整个 App Scene 应当旋转。视频内嵌播放和 App 自行旋转播放器视图需要与原生 Scene 旋转区分。
- Lightweight、Mini、EdgeHidden 仍是原来的三个角色。方向变化不新建角色、不更换会话，也不自动关闭其他窗口。

| 底层工作区 | 当前小窗内容要求 | 目标体验 |
| --- | --- | --- |
| 竖屏 | 竖屏 | 常规竖向小窗 |
| 竖屏 | 仅横屏游戏/原生横屏播放 | 正向横向内容卡片，适配竖屏可用宽度；桌面/底层保持竖屏 |
| 横屏 | 仅竖屏页面 | 正向竖向卡片置于横屏画布；不能把底层带回竖屏 |
| 横屏 | 横屏 | 横向卡片，分别处理 LandscapeLeft 与 LandscapeRight 的安全区和输入 |
| 任意 | 双向普通页面 | 跟随底层，但以该页面当前可用方向为限 |
| 任意 | 竖屏页进入横屏视频，再退出 | 同一小窗竖→横→按退出后页面重新决策；视频、会话、播放进度保持 |
| 任意 | 横屏页进入竖屏子场景，再退出 | 同一小窗横→竖→按退出后页面重新决策；底层方向不被改变 |

## 2. 本次手机事实

设备为 iPhone16,1，iOS 17.1.1 / 21B91，当前安装 `0.8.8-285`；SpringBoard PID 30938，前轮新进程加载身份已与 285 核对。此次读取的是手机实际安装 App 的 Info.plist。

| App | 安装版本 | 安装声明 |
| --- | --- | --- |
| 王者荣耀 | 11.4.10103 | 左/右横屏 |
| 金铲铲之战 | 1.14.34 | 左/右横屏 |
| 微信 | 8.0.76 | 竖屏 |
| QQ | 9.3.55 | 竖屏 |
| 抖音 | 40.2.0 | 竖屏 |
| 汽水音乐 | 20.8.0 | 竖屏 |

这些是安装声明，不是每个播放页面的动态合同。App delegate 可以提供运行时支持方向，系统还会结合根控制器/占满窗口的模态控制器进行决策。不能从“Info.plist 只声明竖屏”推出“播放阶段永远不能横屏”。参考 Apple 的[控制器方向规则](https://developer.apple.com/documentation/uikit/uiviewcontroller/supportedinterfaceorientations)及[App delegate 方向规则](https://developer.apple.com/documentation/uikit/uiapplicationdelegate/application(_:supportedinterfaceorientationsfor:))。

本次读取时，最后持久化的 Root 报告生成于 11:50:43，表示当时桌面竖屏、0 个活动小窗；不能将该历史时点的状态当成本次跨方向故障样本。临时新采集没有形成目标跨方向操作样本，已停止。原始基线位于 Git 忽略目录 `device-access/285-orientation-baseline-20260907-115559/`。

随后另开三轮新采集，已记录王者原生打开、小窗对照及金铲铲冷/热启动：稳定状态下底层竖、目标 Scene 横可以同时存在；当前跨方向路径确有 Workspace 激活中转。金铲铲冷启动已经创建横向 Scene，但本地候选 reservation 超时，不能描述成“系统没有启动横屏 App”。详细时点和未决原因见[系统证据第 6 节](SYSTEM-ORIENTATION-EVIDENCE-2026-09-07.md#6-与本轮新设备样本的对照)。

## 3. 当前代码需要重审的合同

### 3.1 安装声明参与了运行期方向裁决

[MFSmallWindowInstalledOrientationPolicy](../../SmallWindow/Geometry/MFSmallWindowInstalledOrientationPolicy.m) 根据 Info.plist 给出 constrained/aspect。它适合作为冷启动提示，却没有运行中 App delegate、页面支持方向和播放器请求的证据。

[ShellPresenter](../../SmallWindow/Presentation/MFSmallWindowShellPresenter.m) 在挂载时保存 targetOrientationPolicy/targetContentSize，后续 reflow 优先继续使用既有非零 targetContentSize。现有逻辑偏向“打开一个固定方向 App”，缺少完整的“同一 Scene 运行中改变内容方向”的事务。

### 3.2 “方向未知”与“横竖都支持”共用了 unresolved aspect

[OrientationGeometry](../../SmallWindow/Geometry/MFSmallWindowOrientationGeometry.c) 在两种支持值相同时都返回 unresolved；NativeSurfaceReadiness 又只对 constrained 目标强制部分方向就绪条件。提案应分别表示支持集合、期望方向、实际方向和当前是否已验证，不能用一个 aspect/constrained 布尔组合同时承担这些语义。

### 3.3 没有按每个 Scene 保存方向事实

[状态桥](../../Runtime/MFInterprocessBridgeCore.m) 使用一个 MFBridgeLatestForegroundState；[App publisher](../../Barrage/MFAppSceneStatePublisher.m) 发布某个当前 window 的方向和尺寸。它适合原先的“最近前台状态”用途，但不能直接作为底层 App 与多个浮动 Scene 的共同方向权威。现有防止无关 inactive 覆盖的检查应保留，不能因此认为已经有 per-Scene 状态表。

### 3.4 主显示方向、视口形状与小窗内容方向相互代用

[Environment](../../SmallWindow/Service/MFSmallWindowEnvironment.m) 汇总三个全局系统方向 getter；[OpenPipeline](../../SmallWindow/Service/MFSmallWindowService+OpenPipeline.inc) 在具体方向未知时用 UIScreen.bounds 的宽高补出 aspect，再决定跨方向 Bootstrap。App publisher 的 landscape 也由 window 宽高推导。宽高形状是几何事实，不能代替完整的界面方向和其所属对象。

### 3.5 跨方向被直接绑定到 Workspace Bootstrap

[OpenRoutePolicy](../../SmallWindow/Core/MFSmallWindowOpenRoutePolicy.c) 将跨方向优先路由到 warm/cold Bootstrap；其余情况还可能直接拒绝。能力判断、Scene 获取方式、方向协商和底层工作区恢复在同一判定链上。必须验证这是否导致目标暂时取得全屏工作区及方向污染，不能在没有新时序的情况下认定全部 Bootstrap 都错误。

### 3.6 几何组件已有可复用部分，但不应继续各自决定方向

DisplayCoordinateMapper、DisplayBasisGeometry、PresentationGeometry、NativeSceneGeometry 和 NativeSurfaceReadiness 均已存在。应保留有意义的 UIKit 坐标测量、纯值几何与 exact identity/lease 检查，统一它们的输入来源。

DisplayBasisGeometry 当前归一化两个轴，表达方向基；它不是包含平移和缩放的完整输入变换。需要结合真实调用点审计，不能把“少了平移”直接认定为该工具函数的 bug。PortraitLandscapeCardGeometry 内还有 852×393 的固定参考值；这个值恰好符合当前手机常见点尺寸比例，不足以解释本机所有故障，但不应成为通用内容尺寸权威。

## 4. 建议的状态归属

| 状态 | 谁提供事实 | 谁使用 |
| --- | --- | --- |
| 物理屏幕坐标、scale、safe area | 当前设备与实际宿主 window/coordinateSpace | 几何映射，不独立决定 App 内容方向 |
| 当前全屏工作区方向 W | 已验证的 Main Workspace owner/Scene；Home 明确处理 | 所有小窗的默认跟随基准 |
| App/页面当前支持集合 A | 优先读取系统收到的精确 Scene client settings 与参与者已处理的能力；目标进程内 UIKit 信息作为必要补证 | 方向策略约束，区分活跃能力与冷启动推测 |
| 当前页面原生方向意图 R | 系统 Scene client settings diff、transition action / 原生 geometry request | 在有效页面代内优先于默认跟随 |
| 系统仲裁结果 | 对应 TRAParticipant 的当前结果、角色关系与目标 Scene settings | 确认跟随/隔离及系统实际决策，不能由本地策略伪造 |
| 实际 Scene 方向和窗口几何 O | 目标 UIWindowScene 的真实读回及原生 Surface 证据 | 确认原生结果，不能由请求是否发出替代 |
| 小窗布局和输入映射 | SpringBoard 内该 Context 的已提交 geometry generation | Shell、Dock、白条、Mini/Edge 与键盘宿主 |

不能把“最近 active 的 App”直接认作底层工作区，因为小窗也可能 active。Workspace 方向读取的首要工作是证明哪个系统 owner/Scene 对象代表真正的全屏工作区；未取得权威对象时应明确 unknown，不能用刚获得焦点的小窗补位。本轮原生样本还证明主 SBWindowScene.interfaceOrientation 可以保持 1，而底层原生 App 和系统覆盖层为方向 3，因此主 SBWindowScene 的该字段也不能单独作为 W。

状态桥应为当前相关 Scene 保留有界记录，以 bundle + process generation + scene identifier 区分。系统参与者另有自己的生命周期：同一 Scene 重新打开可以更换 participant，后续方向请求和回执必须核对参与者代及关联策略，不能长期复用旧 participant 指针。安装声明只是冷启动暂时依据。稳定状态不需要周期心跳；一次旋转完成必须使用与本次请求/页面代对应的新证据。

本机系统已确认有角色跟随、角色隔离、原生请求仲裁和多字段 settings 写回。设计优先核对这些机制与实际工作区/小窗 owner 的关联，再选择适合的接入点；不另造一套依赖 App 画面、全局 getter 多数投票或宽高比例的方向权威。具体私有入口能否用于魅流须经当前方法编码、IMP、身份和生命周期确认，不能由类名存在直接推导。

## 5. 方向决策与视频生命周期

建议优先级：

1. 当前页面发出的有效原生方向意图；已经发生的原生方向变化按实际事实接纳，不用旧安装声明强制改回。
2. 当前页面支持底层方向时，默认跟随最新 W。
3. 不支持 W 时，选择该页面允许的实际/偏好方向；冷启动没有实际状态时才使用安装提示。
4. 请求被系统拒绝或证据矛盾时，保持上一已提交状态并记录原因。新窗口没有已提交状态时有界等待，不能凭交换宽高伪造就绪。

原生意图需要绑定 Scene 和页面/能力代。进入视频横屏后不能在“请求完成、pending 清空”的下一轮立即又被默认跟随拉回竖屏。退出播放、页面能力改变或出现更新的原生请求时撤销旧意图，按最新页面与工作区重新计算，而不是恢复打开小窗时的旧方向。

视频基线要区分两类实现：

- 原生 Scene 真正旋转：镜像 App 请求、等待实际方向/几何读回，再调整小窗；不重复发出同一个原生请求。
- App 只在竖屏 Scene 内旋转播放器视图：不能据视频比例判定 Scene 已横屏。需要先定位真实全屏播放器宿主，必要时单独适配，不能把整个旧 Surface 再旋转一次。

如果播放器创建/切换 UIWindow 或 Scene，必须重新核对所属身份并走明确的 adoption/handoff；不能任选一个 active window。Presenter 因旋转重建与用户主动系统全屏接管也必须分开，不能看到 owner setter 变化就关闭原小窗。

## 6. 一条方向事务完成所有布局

推荐在现有 Context 中增加长期有效的方向状态及独立的方向事务代，不把它塞进一次性的 open readiness 标记。

```mermaid
flowchart LR
    W[底层工作区 W] --> P[方向策略]
    A[页面支持集合 A] --> P
    R[原生页面/视频意图 R] --> P
    P --> N[观察或请求目标 Scene]
    N --> O[实际方向/几何读回]
    O --> S[Surface 与 exact 身份确认]
    S --> G[提交同一代 Shell / Dock / 输入布局]
```

事务次序为：收集同一对象/页面代事实 → 决策 → 请求或观察原生转换 → 验证 Scene/Surface → 生成布局 → 同代提交交互。只在受影响小窗内暂缓不确定的输入；不冻结底层工作区，不取消其他窗口的用户意图。

跨进程的原生旋转不能宣称完全原子。能够统一提交的是 SpringBoard 内 Shell、Dock、白条、命中区及外置键盘相关布局。已发出的原生操作不能靠 generation 撤回；迟到回执按原对象和代隔离，未发出的旧意图可以取消，更新意图按最新值收束。

几何上选定一个固定的主屏幕点坐标空间作为中间基准，明确 Workspace、Overlay、Shell、native content、keyboard 各自坐标空间。完整变换包含位置、缩放、旋转及其逆变换；不能仅凭横屏布尔值交换 x/y。布局沿用实际内容尺寸和等比缩放，宽高变化时保持合理中心/锚点，再按当前可用区钳制。横左/横右分别处理刘海和安全区。

键盘的输入归属来自目标 Scene，显示布局位于工作区画布，几何取实际键盘宿主读回；不能只凭某一个方向枚举旋转整块键盘。视频播放时不应因为播放器全屏而无条件触发系统级 App 全屏。

## 7. 分阶段推进与验收门

### 阶段 A：系统实现、真实对象与有界事实采样

涉及：AppSceneStatePublisher、SceneStateBridge/InterprocessBridgeCore、Environment、现有方向探针。先观察，不改变方向返回值，不主动调用未知私有 selector。

已取得本机系统缓存并追踪支持集合读取、角色跟随/隔离、Scene 请求及 settings 写回。286 已纠正方向枚举上界错误并安装三个系统入口；正在沿这些入口观察运行期精确 Scene、参与者、底层 owner 和方向/角度/解析器。原有从 transition description 提取方向的探针只能作为辅助证据。

系统对象链路建立后，再用视频“竖屏普通页 → 横屏播放 → 退出”和横屏应用内的竖屏子场景触发事件，验证能力变化、原生 requested mask、window/Scene 身份、几何代、Surface 与 owner 变化。App 是触发载体，系统接收的能力、请求和仲裁结果才是判断依据，不再通过遍历各 App 的画面来推导通用合同。

验收门：能够区分设备姿态、底层方向、页面意图、目标 Scene 实际方向和宿主尺寸；能够指出冲突属于哪个对象/哪一代，而不是输出一个含义不明的 landscape。

### 阶段 B：实现独立策略与按 Scene 的状态表

涉及：Core 的产品意图/事实模型，Context，运行时状态桥，以及经验证的系统仲裁接入点。本地策略表达用户的默认跟随、明确子场景请求和生命周期，不覆盖系统有效支持集合或伪造仲裁结果。保留旧接口的必要调用方，将小窗方向消费端迁到精确 Scene 查询，不能直接重定义原 Barrage 的“最近前台”用途。

聚焦用例：单向与双向页面、有效视频意图优先、视频退出后按最新 W 重算、能力未知、左右横屏、旧页面回执、双 Scene 更新交错。相同输入应得到稳定且可解释的方向决定。

### 阶段 C：先证明两 Scene 方向独立，再接视频运行期转换

288 已开始这一阶段的已有 Scene 路径：复制原生 settings，只改变执行状态，用系统事务更新已存在的 Scene，再创建 Presenter；初次显示仍要求原生 layer、客户端方向/几何和输入一致。该路径不创建自己的 TRAArbiter 参与者，尚不证明完整的运行期旋转生命周期。

涉及：Coordinator、Scene Provider/handoff、ShellPresenter、SurfaceReadiness、Context。优先在已有 Scene 上验证：底层竖→横向内容卡片、底层横→竖向内容卡片；目标旋转时底层 owner/方向不得改变。此门不通过，先查后台/系统方向归属，不能用渲染旋转掩盖。

随后接入同一小窗内视频竖→横→退出。只有原生方向和 Surface 证据成立，才提交新的内容尺寸及命中变换。最后再处理冷启动跨方向，因为它比已有 Scene 多了 acquisition/Bootstrap 和底层恢复变量。

### 阶段 D：统一附属布局，收缩旧分支

涉及：PresentationGeometry、DisplayCoordinateMapper、ShellPresenter、Dock hosting、KeyboardCarrier、输入 recognizer。用同一布局代生成白条、头像条、键盘及点击区。

新路径有证据覆盖后，再替换重复的方向判断、固定参考尺寸和以全局 Workspace 中转兜底的普通路径。旧 Bootstrap 是否保留为明确兼容后端，取决于阶段 C 的设备结果；不要在替代路径尚未成立时先删除唯一可用的 Scene 获取路径。

### 最小设备矩阵

| 优先级 | 样本 | 必须同时确认 |
| --- | --- | --- |
| P0 | 纯原生视频竖→横→退出 | 真正旋转的是 Scene 还是播放器 view |
| P0 | 小窗视频竖→横→退出，底层竖 | 同一逻辑小窗、底层不变、画面/触摸一致 |
| P0 | 横屏页进入竖屏子场景再退出 | 使用同一请求/能力机制，无应用名称特例，底层不变 |
| P0 | 底层横，小窗竖（微信） | 底层方向不被带回竖屏；Dock/键盘可操作 |
| P0 | 底层竖，小窗横（横屏游戏） | 正向画面、完整比例、安全区、命中一致 |
| P1 | 底层横，小窗横，左/右横屏 | 方向具体值、安全区、触摸逆变换一致 |
| P1 | 视频过程中旋转底层、随后退出 | 退出按最新底层和新页面计算，不回放旧方向 |
| P1 | 旋转中关闭/收起/贴边，再恢复 | 旧回执不复活窗口，恢复使用当前布局代 |
| P1 | 冷启动与复用已有 Scene | 方向政策相同，获取后端可以不同 |
| P1 | 一个小窗旋转，另一个 Mini/Edge 存在 | 不串 Scene、不抢其他角色、不污染键盘归属 |

每条样本记录窗口/Scene/进程身份及操作时点，并配合实际点击反馈。矩阵分阶段取最小有区分力的样本，不一次穷举所有 App、方向、角色和键盘组合。

## 8. 平台边界与本轮交付

本地 SDK 已核对：requestGeometryUpdateWithPreferences:errorHandler: 和 effectiveGeometry 在 iOS 16 起可用，符合本项目 17.1.1 下限；effectiveGeometry.coordinateSpace 和新的 interfaceOrientationLocked 属性在当前 SDK 中标为 iOS 26，不能用于本项目的无条件实现。iOS 17 可继续使用现有 UIWindowScene/UIScreen 坐标接口及实际 interfaceOrientation 读回。

Apple 将 geometry request 定义为请求，系统决定结果；API 存在不证明越狱宿主内当前 Scene 有权完成独立旋转。参考 [geometry request](https://developer.apple.com/documentation/uikit/uiwindowscene/requestgeometryupdate(_:errorhandler:))、[effective geometry](https://developer.apple.com/documentation/uikit/uiwindowscene/effectivegeometry) 和 [fixed coordinate space](https://developer.apple.com/documentation/uikit/uiscreen/fixedcoordinatespace)。私有 Scene/Workspace 后端仍须阶段 C 的本机实证。

目前已经交付系统取证、设计和 286 首批实现。枚举校验及只读观测已进行本地验证、构建和安装；设备已确认入口生效。后续需用目标 App 新事件建立角色与 owner 关系，再验证直接承载和冷启动获取，不能把这一阶段标成横屏整体问题已解决。
