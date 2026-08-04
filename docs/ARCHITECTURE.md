# MeiFlow（魅流）项目架构

更新日期：2026-08-03

最低部署版本：iOS 14.0

当前真机基线：iPhone 15 Pro、iOS 17.1.1、Relaxin RootHide、Sileo

## 一、项目整体结论

MeiFlow 是一个运行在越狱设备上的跨进程插件。通知捕获入口仍只在 SpringBoard 的 `BBServer -publishBulletin:destinations:`；最小弹幕渲染客户端注入前台 UIKit App，并把透明 `UIView` 添加到该 App 已有的横屏 host window。消息采集逻辑不会复制到应用进程，renderer 也不会创建第二个前台 `UIWindow`。

项目最终目标不是制作一个外观相似的静态通知卡片，而是实现两条相互衔接的能力：

1. 在横屏游戏或其他沉浸场景中，以 Flyme 风格的单行弹幕显示消息。
2. 点击通知后托管官方微信、QQ、抖音等应用的真实场景，并以 Flyme 小窗交互呈现；消息应用通过独立连接器提供会话 ID、头像和准确的会话导航。

UI、动效和用户交互以 Flyme 7/8 的气泡通知、小窗模式和通知气泡为依据。iOS 侧权限与进程边界参考设备上已安装的 RootHide 插件以及公开的 iOS 多窗口实现，但不复制第三方专有代码。

## 二、项目目录与模块职责

### 当前目录

| 路径 | 当前职责 |
| --- | --- |
| `Tweak.xm` | Logos 入口；SpringBoard Hook `BBServer`，其他 UIKit 进程只启动弹幕客户端 |
| `MeiFlow.plist` | MobileSubstrate 过滤器；注入 SpringBoard 与当前 UIKit App |
| `MFBridgeTransport` | SpringBoard 内存事件服务、Darwin 唤醒和前台客户端只读 Mach 请求 |
| `MFForegroundBarrageClient` | 验证 App/Scene 前台状态，将标准事件交给弹幕控制器 |
| `MFBarrageController` | 选择前台 App 已有 host window，添加不可交互透明 `UIView` 并执行动画 |
| `layout/Library/libSandy/MeiFlow.plist` | 仅授予客户端查询 `com.xcode.meiflow.ipc` 的 Mach lookup 权限 |
| `prefs/` | PreferenceLoader 原生设置 Bundle；保存弹道、速度、颜色和高度 |
| `SmallWindow/` | 真 App 小窗请求、状态协调、Scene/会话协议和只读运行时能力探针；私有实现尚未启用 |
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
| `MFSmallWindowState` | 纯逻辑模块 | 定义 opening、interactive、minimized、fullscreen、closing 的合法状态转移 | 第二阶段骨架 |
| `MFSmallWindowRequest` | 公共模型 | 统一弹幕、通知按钮、边缘手势和设置测试入口 | 第二阶段基础 |
| `MFSmallWindowCoordinator` | SpringBoard | 串行化单个小窗的准备、激活、取消、失败回收和关闭 | 第二阶段基础 |
| `MFSmallWindowPresenting` | SpringBoard | 隔离 Flyme 外壳，保证 host view 挂载成功后才激活 Scene | 第二阶段协议 |
| `MFSmallWindowRuntimeCapabilities` | SpringBoard | 只读采集 Scene host/RunningBoard 类、selector 和 ABI | 0.4.1 诊断 |
| `MFSceneHosting` | SpringBoard | 未来负责准备、托管、激活和释放真实 App Scene | 第二阶段协议 |
| `MFConversationConnector` | 消息 App 适配器 | 为微信、QQ、抖音提供版本化会话查询与打开协议 | 第三阶段协议 |
| `MFConversationStore` | SpringBoard | 最近联系人、未读数、头像缓存和显示顺序 | 第四阶段计划 |

依赖方向必须保持为：系统通知入口 -> 内部事件 -> UI/窗口协调器。消息应用连接器只能通过明确的 IPC 协议提供会话能力，不能直接控制 SpringBoard UI。

## 三、核心调用链路

### 当前真实链路（0.4.1）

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

### 目标小窗链路

```text
点击弹幕或“小窗打开”
  -> MFSceneHosting 实现找到目标应用 Scene
  -> _UISceneLayerHostContainerView 托管真实 App 图层
  -> RunningBoard assertion 保持目标场景可交互
  -> Flyme 风格小窗外壳负责拖动、缩放、贴边和关闭
```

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
- 处理：SpringBoard 获取目标 App 的 `FBScene`，创建场景图层宿主，并增加后台保活断言。
- 输出：小窗内部是官方 App 的真实页面，不是消息内容的仿制 UI。
- 退出：关闭小窗时释放宿主视图、前台状态和 RunningBoard assertion。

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

第二阶段使用明确状态机：

```text
closed -> opening -> interactive -> minimized -> interactive
interactive -> fullscreen
interactive/fullscreen -> closing -> closed
```

同一时刻首版只允许一个交互小窗，避免多个 App 同时争夺键盘和前台资源。

### 跨进程状态

会话 ID 是跨进程协议中的唯一稳定标识。头像只作为缓存数据，昵称和未读数可以更新；SpringBoard 不直接读取微信或 QQ 数据库。

## 六、注释与真实代码不一致的地方

旧 README 把项目描述为“系统通知观察插件”，这与 0.1.2 的真实代码一致，但已经小于新的项目目标。目标架构文档描述的是分阶段计划，只有在对应模块进入 Makefile 并由入口调用后，才算已实现。

通知捕获、前台 App 已有 host window 覆盖层、完整横屏右到左轨迹、突发有序传输和同轨跟随已在 iOS 17.1.1 目标设备的横屏游戏中验证。0.3.7 进一步验证设置保存、跨进程配置快照、三弹道、超快速度、彩虹文字和 30% 高度；其他速度档、高度边界和超长文本仍需逐项回归。0.4.1 已增加小窗请求模型、状态协调器和启动 3 秒后的只读运行时能力探针，但尚未创建或托管真实 App Scene。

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
- Darwin notification 只是唤醒信号；如果事件突发持续超过 3 秒、超过 40 条或前台客户端长时间卡顿，旧事件会按设计被丢弃。
- MobileSubstrate 仍需按 `com.apple.UIKit` 注入才能覆盖未知的前台游戏；当前构造器已对 Apple 系统 App、extension 和无 bundle ID 进程立即返回，但 dylib 加载面仍广于业务运行面。
- iOS 14.0 是最低部署和安装门槛，不代表 iOS 14 至 16 已完成真机兼容验证；尤其要逐版本核对 BulletinBoard 私有签名与越狱注入方案。

## 九、后续重构或优化建议

1. 先交付只读、非交互的横屏弹幕，确认 UIKit 覆盖窗口不会影响游戏触控。
2. 弹幕稳定后再增加点击与“小窗打开”，不要同时引入场景托管。
3. 从 iOS 17.1.1 开始使用独立技术原型验证 Scene 托管、键盘和后台保活，再按 iOS 14 至 16 的真实运行时分别建立适配层；成功后才并入主入口。
4. 微信连接器先只增加运行时诊断，拿到 8.0.75 的真实会话调用链后再实现导航。
5. IPC 只开放有限命令和有限目录，避免使用通配的文件读写权限。
6. 每个阶段保留独立开关和失败回退，SpringBoard 连续崩溃时自动关闭新功能。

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
