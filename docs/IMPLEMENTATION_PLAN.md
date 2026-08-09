# MeiFlow（魅流）分阶段实施方案

更新日期：2026-08-09

本文件是实施状态的唯一入口。只有完成对应验收项，阶段才能标记为完成。

## 已确认基线

- 设备：iPhone 15 Pro
- 系统：iOS 17.1.1
- 越狱：Relaxin RootHide
- 包管理器：Sileo
- 最低部署版本：iOS 14.0；iOS 14 至 16 尚未完成真机回归
- 微信：8.0.75（8.0.75.33）
- 抖音：39.8.0（398016）
- MeiFlow：0.3.7 弹幕基线已验证；0.7.49 Owner/Scene 冷热态与真实输入已验证；
  0.7.50–0.8.2 的旧 Shell/入口/角色实现保留为历史；当前源码目标为
  **0.8.3 / schema 68**，在 `Base + Interactive + Mounted`、Flyme 3.0 竖屏弧形一笔
  Launcher、统一 App Catalog 和同 Scene 原子角色交换上，新增 typed 四层稳定态硬门
- 微信、抖音真实 `BBBulletin` 捕获已验证
- QQ bundle ID 预留为 `com.tencent.mqq`，尚未在当前设备验证通知样本和应用版本

## 当前里程碑：0.8.3 / schema 68

当前交互只服从 [`FLYME_INTERACTION_CONTRACT.md`](./FLYME_INTERACTION_CONTRACT.md)。
下方 0.8.2 及以前记录只用于保留取证和踩坑，不得反向覆盖当前合同。schema 68 保留
0.8.2 的主挂载角色语义，但强制 Coordinator、Presenter、Registry 和 SurfaceLease 的唯一
typed 稳定态；Mini 独立输入盾与内容禁触；Lightweight `>=0.70` / Mini `=0.34`；
sticky intent、generation/mode 门和失败回滚/fail-closed。通知下拉合同保留但暂不开发，
横屏仍不属于本轮范围。

## 阶段 0：通知链路验证

状态：已完成

- [x] iOS 14.0 最低部署目标、arm64e RootHide 构建
- [x] SpringBoard 注入
- [x] Hook `BBServer -publishBulletin:destinations:`
- [x] 微信通知真机样本
- [x] 抖音通知真机样本
- [x] 保持 `%orig` 原始通知行为

## 阶段 1：弹幕基础层

状态：真机迭代中

### 1A. 代码基础

- [x] 应用注册表，不在 Hook 中硬编码应用显示逻辑
- [x] 不可变通知事件模型
- [x] 主线程弹幕队列
- [x] 有界通知 ID 去重
- [x] 前台 App 现有窗口内的非交互透明覆盖 view
- [x] SpringBoard 到前台 App 的 3 秒内存事件传输
- [x] 前台 App 已有 key/normal window 内的透明 `UIView` 渲染宿主
- [x] 最小 libSandy Mach lookup 权限，不授予消息文件访问
- [x] 3 秒 / 40 条带序号的突发通知内存缓冲
- [x] 同轨独立动画和安全跟随间距
- [x] 无 UIKit 依赖的跟随几何与 lane 选择测试
- [x] 系统字体描述和 Dynamic Type
- [x] 1...3 条弹道的最早可进入 lane allocator
- [x] 可配置字符上限、宽度比例和展示格式
- [x] 原生 PreferenceBundle：1 至 3 弹道、五档速度、白色/彩虹和高度百分比
- [x] 不同速度同轨防追尾起点计算
- [x] 真 App 小窗状态机、Scene hosting 与会话连接器协议骨架

### 1B. 首版显示规则

- [x] 只在横屏显示额外弹幕
- [x] 单行文字从右向左移动
- [x] 微信、抖音、抖音极速版进入已支持列表
- [x] QQ 进入候选列表并明确标记未验证
- [x] 竖屏不添加额外 UI
- [x] 不改变系统原通知

### 1C. 验收

- [x] 本地 Theos 构建通过
- [x] 安装后 SpringBoard 不发生异常 respring（0.3.2）
- [x] 横屏游戏触摸不被覆盖 view 拦截（0.3.2）
- [x] 连续多条通知全部接收，后来消息立即在前一条后跟随，无追尾、无重复（0.3.3）
- [ ] 0.3.5 设置页加载、保存并在下一条弹幕生效
- [x] 0.3.7 三弹道、超快速度、彩虹颜色和 30% 高度真机显示正常
- [ ] 极慢/慢/正常/快三档、不同高度边界和超长文本逐项真机回归
- [ ] 锁屏和设备旋转不会留下残余窗口

## 阶段 2：Flyme 弹幕交互

状态：未开始

- [x] 最多 3 条弹道和最早可进入调度策略
- [x] 弹幕速度和垂直位置设置
- [ ] 弹幕透明度设置
- [ ] 点击区域仅覆盖消息本身，其他触摸穿透
- [ ] 点击后触发统一的“小窗打开”命令
- [ ] 游戏/全屏场景判断，不再仅依赖横屏
- [ ] 锁屏、通知中心、控制中心和录屏隐私处理

验收标准：弹幕与游戏操作不冲突，点击消息能够稳定触发目标应用动作。

## 阶段 3：真 App 小窗技术验证

状态：SW-1 Scene 生命周期只读验证；0.5.6 待真机采集

- [x] 编译无关的窗口状态机与合法转移测试
- [x] `MFSceneHosting` 和 `MFConversationConnector` 协议边界
- [x] 统一 `MFSmallWindowRequest` 请求模型
- [x] 单窗口 `MFSmallWindowCoordinator`、异步取消与失败清理
- [x] 有界读取类、selector 与 type encoding 的 SpringBoard 探针
- [x] 设置页按需采集入口和按目标 bundle ID 的 Scene 发现报告
- [x] Flyme 官方需求与 Scene hosting 架构独立文档

- [x] 运行时确认 `FBScene` 和 `_UISceneLayerHostContainerView` 可用选择器
- [ ] 托管一个已经运行的测试 App 场景
- [ ] 托管微信真实场景
- [ ] 验证点击、滚动、文本输入和系统键盘
- [ ] 验证横竖屏切换和安全区
- [ ] 验证 RunningBoard 保活及释放
- [ ] 关闭小窗后恢复原前台应用状态

停止条件：如果真实场景无法稳定接收触摸或键盘，不进入头像切换开发，先解决场景托管。

## 阶段 4：微信连接器与通知气泡

状态：未开始

### 4A. 只读运行时诊断

- [ ] 记录微信 8.0.75 当前会话控制器的真实类名
- [ ] 记录通知到会话 ID 的映射来源
- [ ] 确认头像加载入口
- [ ] 确认打开指定单聊/群聊的最小调用链
- [ ] 诊断包不修改微信业务状态

### 4B. IPC

- [ ] 定义版本化消息协议
- [ ] 只开放查询最近会话、读取头像、打开会话三类命令
- [ ] 使用最小 libSandy/Mach 权限
- [ ] 超时或连接器不可用时回退到普通打开微信

### 4C. Flyme 通知气泡

- [ ] 小窗底部显示最近 5 个联系人头像
- [ ] 当前联系人有选中态
- [ ] 未读联系人有轻量标记
- [ ] 点击头像在同一个微信场景内切换
- [ ] 超出 5 个联系人进入展开列表

## 阶段 5：QQ 与抖音适配器

状态：未开始

### QQ

- [ ] 确认设备上的 QQ 版本、bundle ID 和通知 section ID
- [ ] 验证 QQ 通知弹幕
- [ ] 独立采集 QQ 会话与头像调用链
- [ ] 实现 `MFQQConnector`

### 抖音

- [ ] 完成普通通知弹幕验证
- [ ] 区分互动通知与私信通知
- [ ] 评估私信是否能提供稳定会话 ID
- [ ] 能力不足时只提供打开抖音，不伪造会话切换

## 阶段 6：安全、设置与发布

状态：未开始

- [x] PreferenceBundle 设置页基础项
- [ ] 按应用开关和能力显示
- [ ] 隐私预览开关
- [ ] 锁屏自动清空内存消息
- [ ] SpringBoard 崩溃熔断和安全模式
- [x] 移除持久诊断文件和统一日志中的标题/正文
- [ ] 卸载时清理缓存与 IPC 服务
- [ ] iOS 17.1.1 完整回归测试
- [ ] iOS 14、15、16 各选择真实设备和对应越狱方案完成兼容回归

## 每次真机迭代规则

1. 本地构建通过后才允许安装。
2. 安装前保留上一版可回退 deb。
3. 一次只启用一个新增能力。
4. 先测试 SpringBoard 空闲状态，再测试普通 App，最后测试横屏游戏。
5. 发生异常 respring 时先取崩溃日志，不连续重试同一构建。
6. 未验证的应用适配器不能标记为“支持”。

## 真机验证记录

### 2026-08-03 / 0.2.0-1+debug

- 安装：成功，iOS 17.1.1 RootHide 路径和 arm64e dylib 正常。
- SpringBoard 注入：成功。
- 微信真实通知：成功捕获两条，正文分别为 `NB横屏测试01`、`NB横屏测试02`。
- 弹幕视觉：失败，两条消息均未看到弹幕。
- 稳定性：测试期间未发生异常 respring。
- 初步边界：通知捕获成功，故障位于横屏判断或 UIKit 覆盖窗口挂载之后的展示链路。
- 后续动作：0.2.1 增加 `UIWindowScene` 横屏判断、scene 绑定窗口以及分支诊断日志。

### 2026-08-03 / 0.2.1-1+debug

- SpringBoard 注入：成功。
- 横屏证据：`UIScreen.mainScreen.bounds` 为 `852x393`。
- 失败原因：代码选中 `SBSystemApertureCurtainWindowScene`，该灵动岛/系统帘幕 scene 的坐标仍为 `393x852`，导致真实横屏被判定为竖屏。
- 附加发现：respring 后系统会再次发布旧 bulletin；其 publication date 早于本次插件加载时间。
- 后续动作：0.2.2 使用真实屏幕宽高判断方向，选择坐标方向与屏幕一致的 scene，并跳过插件加载前已经发布的旧通知事件。

### 2026-08-03 / 0.2.2-1+debug

- 横屏判断：成功，真实屏幕为 `852x393`。
- SpringBoard scenes：三个现有 scene 均为 `393x852`，无法选出横屏 scene。
- 动画调用：进入 `animation-start`，但无 scene 的临时窗口使动画在数毫秒内以 `finished=no` 取消，视觉仍未出现。
- 原生通知：仍由 `%orig` 产生；本插件没有创建第二条系统通知。
- 历史通知：respring 后以 `destinations=2` 重新发布，0.2.3 将其识别为 notification-center-only，不送入弹幕队列。
- 后续动作：参考公开 iOS 17 多窗口实现，在 `SpringBoard applicationDidFinishLaunching:` 阶段预先创建并常驻无 scene 的 passthrough window，使用 `UIWindowLevelAlert - 1`，而不是收到通知时临时创建。

### 2026-08-03 / 0.2.3-1+debug

- 常驻窗口：已在 SpringBoard 启动完成时创建，层级为 `UIWindowLevelAlert - 1`。
- 实时/历史分流：`destinations=398` 的实时微信消息进入弹幕；`destinations=2` 的通知中心重放被跳过。
- 动画：仍在开始约 10ms 后 `finished=no`，弹幕不可见。
- 失败原因：窗口仍为 `scene=(null)`，且没有随设备横屏旋转。
- 后续动作：0.2.4 在 passthrough window 的 `init` 中绑定现有 `UIWindowScene`，监听设备方向，并按公开实现对窗口应用 90°/270° 旋转。

### 2026-08-03 / 0.2.4-1+debug

- scene 绑定：成功，覆盖窗口绑定 `SBSystemApertureWindowScene`。
- 动画生命周期：成功，真机日志为 `animation-complete finished=yes`。
- 弹幕视觉：白色单行文字已经出现并从右向左移动。
- 当前问题：设备处于横屏时，文字仍按所绑定 scene 的竖屏坐标系显示，方向没有转正。
- 失败原因：SpringBoard 中没有收到 `UIDeviceOrientationDidChangeNotification`，因此基于设备方向通知的旋转代码没有执行。
- 后续动作：0.2.5 每次显示前读取 SpringBoard `activeInterfaceOrientation`，以 `_frontMostAppOrientation` 和 `UIScreen._interfaceOrientation` 作为诊断/回退，并直接校正覆盖窗口变换。

### 2026-08-03 / 0.2.5-1+debug

- 横屏旋转：已经执行，弹幕不再保持竖屏文字方向。
- 当前问题一：横屏方向上下颠倒，说明当前设备/scene 组合下的左右角度映射与 0.2.5 相反。
- 当前问题二：窗口 `frame=852x393`，但内容仍按竖屏 `bounds=393x852` 布局；标签起点 `x=417` 直接证明画布只使用了横屏短边，约一半屏幕被裁掉。
- 后续动作：0.2.6 对调横屏左右旋转角度，使用 `UIScreen.bounds=852x393` 计算弹幕轨迹，并关闭竖屏 scene bounds 对子视图的裁剪。

### 2026-08-03 / 0.2.6-1+debug

- 通知链路：正常，实时通知依次进入 `enqueue`、横屏判断和动画完成回调。
- 方向采集：成功，真机返回 `active=3 frontMost=3 screen=3 resolved=3`。
- 弹幕视觉：不可见。
- 失败原因：标签按横屏画布从 `x=876` 起步，但绑定 scene 的硬绘制边界仍为 `393x852`；即使关闭 `clipsToBounds`，内容也无法越过 scene 层裁剪。
- 后续动作：0.2.7 暂时恢复 scene 内布局以独立确认旋转方向，并优先绑定 persistent identifier 为 `com.apple.springboard` 的主 scene，不再随机选择灵动岛 Curtain scene。

### 2026-08-03 / 0.2.7-1+debug

- 插件加载：成功，新 SpringBoard PID 为 `74259`。
- 通知和方向：成功，`active=3 frontMost=3 screen=3 resolved=3`，动画正常完成。
- scene 选择：按计划绑定 `com.apple.springboard` 主 scene。
- 弹幕视觉：不可见。
- 失败原因：SpringBoard 主 scene 位于当前前台 App 的合成层下方；即使窗口级别为 `UIWindowLevelAlert - 1`，也无法跨 scene 覆盖前台 App。
- 后续动作：0.2.8 回到已经证明能覆盖前台 App 的 `SuperHighLevelSystemAperture` scene，保留修正后的旋转角度和 scene 内布局，先独立验证方向与可见性。

### 2026-08-03 / 0.2.8-1+debug

- scene 选择：成功，绑定 `SuperHighLevelSystemAperture`。
- 通知和方向：成功，`NB028 实时` 进入队列，方向值均为 `3`，动画完成。
- 弹幕视觉：不可见。
- 结论：将窗口从原来可见的 `-90°` 改为 `+90°` 后，窗口内容落入该系统合成 scene 的不可见侧；不能通过对调整个窗口角度修正文字倒置。
- 后续动作：0.2.9 恢复已验证可见的窗口角度，只对文字施加 `180°` 校正；动画改用 `center.x`，避免在 label transform 非单位矩阵时修改 `frame`。

### 2026-08-03 / 0.2.9-1+debug

- 窗口可见性：恢复，使用 `-90°` 的高层 Aperture 窗口能够覆盖横屏前台 App。
- 弹幕视觉：文字重新出现。
- 当前问题：内容仍沿竖屏 scene 的 `393` 点短轴移动，因此横屏只显示约一半。
- 明确目标：以用户看到的横屏为基准，文字正向可读，并从横屏右边界外向左穿过完整 `852` 点宽度。
- 后续动作：0.2.10 使用 `UIScreen.coordinateSpace` 定义横屏起终点，通过 `convertPoint:fromCoordinateSpace:` 映射到固定竖屏 scene；用转换后的横屏 X 基向量计算文字角度，不再硬编码文字 180° 旋转。

### 2026-08-03 / 0.2.10-1+debug

- 横屏逻辑轨迹：正确，`screenStart={948,77.88}` 到 `screenEnd={-96,77.88}`，定义了完整的右到左路径。
- 直接 window 转换结果：`localStart.x=-555` 到 `localEnd.x=489`；大部分路径仍越过 scene 的 `0...393` 短轴，因此无法解决裁剪。
- 原因：目标 UIWindow 已经手动旋转，直接把当前屏幕坐标转换到 window 会抵消我们需要的横屏到固定竖屏轴交换。
- 后续动作：0.2.11 先把当前横屏坐标转换到 `UIScreen.fixedCoordinateSpace`，再按固定空间与 scene bounds 的比例映射；完整 852 长轴应落入 scene 的 852 长边。

### 2026-08-03 / 0.2.11-1+debug

- 映射日志：横屏轨迹成功映射为 `localStart={315.12,947.5}` 到 `localEnd={315.12,-95.5}`，完整使用 scene 的 852 长轴。
- 弹幕视觉：能够穿过完整长度，但运动方向仍以竖屏固定参考系为基准；横屏设备上表现为竖屏方向。
- 结论：固定竖屏 system-aperture UIWindow 无法仅靠点转换同时获得真实横屏轴和完整 852 宽度。
- 后续动作：0.2.12 在横屏通知到达时枚举 SpringBoard 所有 `UIWindowScene.windows`，记录真实窗口类、frame/bounds、层级和可见性，寻找系统已经按前台 App 方向布局的横屏覆盖宿主；确认类后再替换自建固定竖屏窗口。

### 2026-08-03 / 0.2.12-1+debug

- 构建与安装：成功，真机已报告当前版本为 `0.2.12-1+debug`。
- 方向复核：`screenBounds=852x393`，`active=3 frontMost=3 screen=3 resolved=3`，再次排除横屏状态获取失败。
- 诊断范围：首次横屏事件枚举所有 SpringBoard scene/window，并检查方向感知、触摸穿透窗口类及初始化选择器是否存在。
- 当前状态：等待重载后的首条横屏实时通知，以取得完整窗口拓扑日志；未依据类名猜测实例化私有窗口。

### 2026-08-03 / 0.2.13-1+debug

- 视觉结果：弹幕出现，但仍以竖屏姿态运动。
- 稳定性：消息触发后 SpringBoard PID 未变化，没有异常重载。
- 原因：0.2.13 按旧系统接口探测 `initWithScreen:debugName:`；iOS 17.1.1 上该选择器不存在，因此安全回退到旧 `NBPassthroughWindow`。

### 2026-08-03 / 0.2.14-1+debug

- 持久快照：`SBFTouchPassThroughWindow` 类存在，但 `initWithScreen:debugName:` 不存在；实际窗口为 `NBPassthroughWindow`，`windowBounds=393x852`。
- 附加证据：窗口在 SpringBoard 启动时提前创建，当时 `screenBounds=393x852`，不应以该快照作为后续横屏画布。
- 运行时探针：设备上的 `SBFTouchPassThroughWindow` 直接声明 `initWithFrame:` 和 `initWithWindowScene:role:debugName:`。
- 后续动作：0.2.15 删除 SpringBoard 启动阶段预创建，第一条横屏通知到达后再用 `initWithFrame:` 和实时 `UIScreen.bounds` 延迟创建系统触摸穿透窗口。

### 2026-08-03 / 0.2.15-1+debug

- 系统窗口结果：失败，`SBFTouchPassThroughWindow -initWithFrame:` 未产生可用方向感知窗口。
- 持久快照：实际回退为 `NBPassthroughWindow`，绑定 `SBSystemApertureCurtainWindowScene`；`windowBounds=393x852`，`screenBounds=852x393`。
- 结论：SpringBoard system-aperture scene 不能提供当前前台 App 的完整横屏画布，停止继续猜测旋转角度。
- 后续动作：0.3.0 将最小 renderer 注入前台 UIKit App；通知仍只在 SpringBoard 捕获，通过短生命周期只读 IPC 传递。

### 2026-08-03 / 0.3.0-1+debug

- 本地状态：arm64e RootHide 包构建通过，包含 SpringBoard/`com.apple.UIKit` 注入过滤器和最小 libSandy Mach lookup 配置。
- 渲染规则：只接受 `UIApplicationStateActive` 且存在 `foregroundActive UIWindowScene` 的进程，窗口直接使用该 Scene 的横屏 `bounds`，文字角度为 0。
- 隐私边界：消息正文只在 SpringBoard 内存保留最多 3 秒；Darwin notification 不携带数据；不创建共享消息文件。
- 诊断：动画开始时只回传进程、bundle、Scene/窗口类型、bounds 和轨迹，不回传消息正文。
- 当前状态：等待安装后彻底重启目标横屏 App，再用真实微信通知验证 `windowBounds=852x393` 及完整右到左轨迹。

### 2026-08-03 / 0.3.0-1+debug 真机结果

- SpringBoard：PID 从 `75088` 更新为 `75234`，`bridge event=published` 证明新版本已加载且真实微信通知成功发布到内存 IPC。
- 前台客户端：WeChat 等 UIKit 进程已加载 `NotificationBridge.dylib`。
- 失败原因：内核明确记录 `deny mach-lookup com.xcode.notificationbridge.ipc`；配置文件存在，但客户端没有调用 `libSandy_applyProfile("NotificationBridge")`，所以权限没有被消费。
- 后续动作：0.3.1 只在确认本进程拥有 active foreground Scene 后应用该 profile，再执行只读 IPC；后台 UIKit 服务不再尝试拉取事件。

### 2026-08-03 / 0.3.1-1+debug 真机结果

- IPC：`libSandy_applyProfile("NotificationBridge")` 已进入王者荣耀进程，客户端能够继续执行 renderer。
- 严重回归：真实消息到达时王者荣耀在 `15:29:45`、`15:30:05`、`15:31:30` 连续三次崩溃，随后由系统/游戏恢复机制重新拉起。
- 崩溃堆栈：`NBForegroundBarrageClient -> NBBarrageController prepareOverlayWindow -> NSDictionary`；异常为插入 nil，其中 `NSStringFromSelector(NULL)` 是直接触发点。
- 视觉回归：新增前台 `UIWindow` 后游戏画面右半屏变黑、左半屏被压缩，已经违反“不改变游戏窗口、分辨率和进程”的基本验收条件。
- 结论：即使修复 nil，也不再继续使用第二个前台 `UIWindow`。

### 2026-08-03 / 0.3.2-1+debug

- 前台 renderer：选择 `foregroundActive UIWindowScene` 中已有的 key window；无 key window 时只回退到可见 normal-level 业务 window。
- 覆盖层：仅执行 `[hostWindow addSubview:overlayView]`；overlay 不使用 Auto Layout、不接收触摸，frame 等于 host window 当前 bounds。
- 禁止项：不创建第二个 `UIWindow`，不修改 host window 的 frame、rootViewController、windowLevel、hidden 或方向声明。
- 横屏约束：host bounds 非横屏时直接丢弃本条事件，不走手工旋转或 fixed-space 回退。
- 生命周期：队列播放完毕后从 host window 移除透明 overlay view。
- 本地验证：arm64e RootHide 构建通过，两份 plist 校验通过。
- 真机结果：用户已确认横屏游戏画面比例正常、游戏不闪退，弹幕按完整横屏从右到左显示。

### 2026-08-03 / 0.3.3-1+debug

- IPC 从“只保留最新一条”改为 SpringBoard 内存有序缓冲：每条分配单调 `bridgeSequence`，最多 40 条，3 秒过期。
- 前台客户端在串行 fetch queue 上提交 `lastSequence`，一次拉取后续全部事件，避免 Darwin 唤醒合并时丢失中间消息。
- renderer 不再使用全局 `animating` 锁串行播放；每条消息立即生成独立线性动画。
- 新标签根据前一个 active item 的开始位置、开始时间和固定速度计算当前位置，在其尾部保持 28pt 间距后起步。
- 所有标签使用 120pt/s 相同速度，因此间距不会缩短；只有 active item 和待调度队列都为空时才移除 overlay view。
- 本地状态：arm64e RootHide 调试包构建通过。
- 真机结果：用户已确认游戏画面正常，多消息跟随效果正常。

### 2026-08-03 / 0.3.4-1+debug

- 删除编译路径中的 `NBPassthroughWindow`、`SBFTouchPassThroughWindow`、SpringBoard Scene/window 拓扑枚举、手工旋转和 fixed-space 映射。
- 保留 `docs/IMPLEMENTATION_PLAN.md` 中的失败证据；非编译 probe 已随项目重命名为 `tools/MFWindowRuntimeProbe.m`，供后续小窗/Scene 研究参考。
- 字体改为从 `preferredFontForTextStyle` 获取，响应当前系统字体描述与 Dynamic Type。
- 新增默认 3 条弹道：逐 lane 计算安全起点，选择起点最靠左（最早可进入）的 lane。
- 超长文本默认限制 80 个组合字符和 host 宽度的 68%，支持 1...3 lane、20...160 字符、35%...80% 宽度和三种展示格式配置。
- 删除 `/var/mobile/Library/NotificationBridge.log` 持久写入以及统一日志中的标题、副标题和正文。
- 日志保留不含正文的过期丢弃、超限丢弃和 IPC 失败累计计数。
- 增加客户端单次启动保护；Apple 系统 App、extension 和无 bundle ID 进程不启动 IPC 客户端。
- 本地状态：纯 C 跟随/lane 几何测试、两份 plist 校验和 arm64e RootHide 构建通过；待真机验收。

### 2026-08-03 / 0.3.5-1+debug

- 项目对外名称改为 MeiFlow（魅流），作者和维护者改为张小生；dylib、Substrate 过滤器与设置 Bundle 使用 MeiFlow 名称。
- Debian package ID、preferences domain 和 Mach service 改为 `com.xcode.meiflow`，libSandy profile 改为 `MeiFlow`；新包声明 `Provides/Conflicts/Replaces: com.xcode.notificationbridge` 接管旧安装。
- 最低部署目标和包依赖调整为 iOS 14.0；仅代表允许构建和安装，当前端到端验证仍只有 iOS 17.1.1/arm64e/RootHide。
- 新增 PreferenceLoader 设置页：默认 1 条、最多 3 条弹道，极慢至超快五档速度，白色/逐字彩虹颜色，以及 5% 至 70% 高度。
- 彩虹文字按组合字符着色，每条消息随机起始色相；仍保留系统 preferred font 与 Dynamic Type。
- lane geometry 记录每条 active item 的实际速度；后续消息更快时增加起始距离，避免跨屏途中追尾。
- 新增 `MFSmallWindowState`、`MFSceneHosting` 和 `MFConversationConnector`，只建立状态与协议边界，未把任何未验证私有选择器编入稳定链路。
- 运行日志前缀改为 `[MeiFlow]`，消息正文仍不进入日志；0.2.x 失败代码仍只保留在历史文档和非编译 probe 中。
- 本地状态：弹幕几何测试、小窗状态机测试、全部 plist lint、MeiFlow tweak、MeiFlowPrefs Bundle、arm64e RootHide 打包均通过；待目标设备验证设置页和视觉行为。

### 2026-08-03 / 0.3.6-1+debug

- 真机证据：设置页面能够加载，高度滑杆会写入 `BarrageHeightPercent`；轨道、速度、颜色没有箭头，设备偏好文件中也不存在对应键。
- 根因：0.3.5 错用了普通 App `Settings.bundle` 风格的 `PSMultiValueSpecifier + values/titles`，当前 PreferenceLoader/Preferences 页面没有为它建立可导航的列表控制器。
- 修复：三项改为 `PSLinkListCell`，明确指定 `PSListItemsController`，并使用 Preferences 框架读取的 `validValues/validTitles`。
- 高度增加独立说明：数值表示第一条弹道中心距屏幕顶部的百分比，5% 靠上、70% 靠下，多轨道靠近安全区时整体上移。
- 本地状态：偏好 plist lint、弹幕几何测试、小窗状态机测试、MeiFlow tweak、MeiFlowPrefs Bundle 和 arm64e RootHide 打包通过；待真机验证四项设置写入和 renderer 读取日志。

### 2026-08-03 / 0.3.7-1+debug

- 真机偏好文件确认已写入 `laneCount=3`、`speed=very-fast`、`color=rainbow`、`height=30.10261`。
- iOS 日志归档确认同一时段王者荣耀 renderer 连续三次仍读取默认 `lanes=1 speed=120 height=16% color=white`；通知捕获、IPC、横屏 host 和动画链路均正常。
- 根因：设置由 Settings/PreferenceLoader 写入全局 domain，而前台沙盒 App 进程通过自己的 `NSUserDefaults` 无法获得该 domain 的值。
- 修复：SpringBoard 在每次目标 bulletin 发布时通过 `CFPreferences` 同步并读取有限配置快照，随现有短生命周期 IPC event 传输；renderer 只消费该快照，不增加游戏的文件读取权限。
- 配置快照只包含轨道、速度、颜色、高度及已有的文本显示规则，不包含任何消息之外的新隐私数据。
- 本地状态：纯逻辑测试、plist lint、MeiFlow tweak、MeiFlowPrefs Bundle 和 arm64e RootHide 打包通过；待真机日志确认 `lanes=3 speed=195 height=30% color=rainbow`。
- 真机结果：三条微信消息分别进入有效 lane，日志确认 `lanes=3 speed=195 height=30% color=rainbow`；`smoba` PID 全程为 `76722`，未发生重启或崩溃。该配置读取问题关闭。

### 2026-08-03 / 0.4.0-1+debug

- 新增 `SMALL_WINDOW_REQUIREMENTS.md`：把 Flyme 7/8 官方确认行为、MeiFlow 产品决定和待真机验证项分开记录。
- 新增 `SMALL_WINDOW_ARCHITECTURE.md`：明确弹幕现有 host 与 SpringBoard 真 Scene host 是两条不同 UI 路径。
- 新增不可变小窗请求模型和单窗口协调器；支持 opening 期间取消、迟到异步回调失效、失败释放及合法状态转移。
- 新增 SpringBoard 只读能力探针：只记录 Scene manager、host container、keyboard layer 与 RunningBoard 类、selector、type encoding，不实例化或调用私有对象。
- PreferenceLoader 入口改用 MeiFlow 自有透明图标，Bundle 内包含 29/58/87 px 三档 PNG。
- 本地状态：纯 C 测试、全部 plist lint、diff check、MeiFlow tweak、MeiFlowPrefs Bundle 和 arm64e RootHide 打包通过；deb 已确认包含三档图标及 arm64e dylib。
- 真机结果：包、过滤器和 dylib 安装正常，SpringBoard PID 稳定且没有发现异常崩溃；探针在构造器阶段输出过早，USB 实时日志在 SpringBoard 重载期间没有捕获到该段启动日志。

### 2026-08-04 / 0.4.1-1+debug

- 只改探针日志时序：`runOnce` 在 SpringBoard 主队列延迟 3 秒采集并输出能力报告，等待 USB syslog 恢复。
- 探针权限和行为不变：不实例化私有类、不调用私有 selector、不创建窗口、不修改 Scene 状态、不申请 RunningBoard assertion。
- 0.3.7 已验证的弹幕代码、设置和 PreferenceLoader 图标不变。
- 本地状态：纯 C 测试、全部 plist lint、diff check 和 arm64e RootHide 构建通过；0.4.1 已上传设备。
- 真机结果：SpringBoard PID 稳定且随后能够输出现有 MeiFlow bulletin 日志；USB syslog 在 `sbreload` 期间断流，3 秒延迟仍早于日志连接恢复，未捕获探针段。

### 2026-08-04 / 0.4.2-1+debug

- 保留 3 秒延迟和统一日志，同时把不含用户数据的能力报告暂存到 `com.xcode.meiflow` 偏好域的 `SmallWindowRuntimeReport`。
- 报告只包含捕获时间、SpringBoard PID、类存在性、selector 存在性与 type encoding；不包含通知、联系人、App 内容或文件路径。
- 该键只用于确定 iOS 17.1.1 adapter，完成诊断后从稳定版代码和偏好文件删除。
- 本地状态：纯 C 测试、全部 plist lint、diff check 和 arm64e RootHide 构建通过。
- 真机结果：报告成功写入并通过 SSH 读取；SpringBoard PID `79221` 与报告 PID 一致。Scene manager、App lookup、Scene host 和 RunningBoard 符号均可用。
- 关键 ABI：`_UISceneLayerHostContainerView -initWithScene:debugDescription:` 为 `@32@0:8@16@24`；旧 `-initWithScene:` 不存在。
- `FBSceneManager -sceneWithIdentifier:` 存在而 `-allScenes` 不存在；`SBSceneManager existingSceneHandleForSceneIdentity:` 在本机是实例方法，不能照搬参考代码的类方法调用。

### 2026-08-04 / 0.4.3-1+debug

- 新增 `MFSmallWindowSceneDiscovery`：通过已确认 ABI 的 `SBMainWorkspace.sceneManager` 和 `SBApplicationController` 查询实际对象类。
- 只扫描名称含 scene/identity/identifier/handle/map/workspace 的对象 ivar，并且只保留键中包含微信、设置或抖音 bundle ID 的候选。
- 候选仅记录类、标识 selector、layer manager 和相关方法 ABI；递归深度与字典扫描数量都有上限。
- 设置页增加“重新采集小窗运行时”，使用 Darwin notification 请求 SpringBoard 原地刷新报告，不再依赖 `sbreload` 日志时序。
- 不创建 `_UISceneLayerHostContainerView`，不修改 Scene settings，不申请 RunningBoard assertion。
- 本地状态：纯 C 测试、全部 plist lint、diff check、tweak、设置 Bundle 和 arm64e RootHide 构建通过。
- 真机结果：设置按钮成功触发新报告，采集时间与 SpringBoard PID 更新；实际 scene manager 是 `FBSceneManager`，它自身只有 `_workspace -> FBSceneWorkspace`，因此首版只扫 manager 直接字典没有匹配项。
- 新证据：`SBApplication -_baseSceneIdentifier` 存在且 ABI 为 `@16@0:8`；`FBSceneManager -sceneWithIdentifier:` 为 `@24@0:8@16`。

### 2026-08-04 / 0.4.4-1+debug

- 对每个目标 `SBApplication` 读取 `_baseSceneIdentifier`，再通过 `sceneWithIdentifier:` 精确查询当前 `FBScene`。
- 同时读取 `FBSceneManager._workspace`，对真实 `FBSceneWorkspace` 做原有的有界目标键扫描。
- 报告增加 base Scene ID、direct Scene、process state class 和内层 workspace 匹配项。
- 仍不创建 host view、窗口、Scene settings 更新或 assertion。
- 本地状态：纯 C 测试、plist lint、diff check、tweak、设置 Bundle 和 arm64e RootHide 构建通过。
- 真机结果：在 SpringBoard PID `79411` 中找到设置、抖音和微信的真实 `FBScene`；三者都带 `FBSceneLayerManager`，SpringBoard 未异常重启。
- 微信本次完整 Scene 标识为 `sceneID:com.tencent.xin-26B239C6-B7D2-47E0-9A64-80C6AF7B0210`，证明不能把 `_baseSceneIdentifier` 直接当成完整 Scene ID，也不能固定拼接 `-default`。
- `FBSceneManager -sceneWithIdentifier:` 使用 base ID 返回空；稳定 adapter 必须从 `FBSceneWorkspace._allScenesByID` 中选择与 bundle ID 匹配的当前完整键。

### 2026-08-04 / 0.4.5-1+debug

- 能力快照增加 `FBSceneLayerManager`、`FBSceneLayer`、`_UISceneLayerHostContainerView` 和 `_UIContextLayerHostView` 的关键候选选择器及 type encoding。
- Scene discovery 在已有目标 `FBScene` 上只读调用 `layerManager.layers`；最多扫描 64 层、最多保留 16 个不含内容的类与方法摘要。
- 目标是确认 layer 集合、`_createHostViewForLayer:`、`hostedLayers` 与 `initWithSceneLayer:` 的真实 iOS 17.1.1 ABI。
- 不调用 host initializer，不创建 view/window，不更新 Scene settings，不申请 RunningBoard assertion。
- 本地状态：弹幕几何测试、小窗状态机测试、全部 plist lint、diff check、MeiFlow tweak、设置 Bundle、arm64e RootHide 签名与打包均通过；deb 已上传设备。
- 真机结果：host container 的 initializer、`scene`、`hostedLayers`、`_createHostViewForLayer:` 以及 context layer host initializer 的 ABI 全部确认。
- 设置 Scene 有 2 个 `FBSceneLayer`；微信 Scene 仍存在但切回设置后 layer 数量为 0。adapter 必须把“Scene 存在”和“当前具备可托管 layer”分开处理。

### 2026-08-04 / 0.4.6-1+debug

- 新增独立设置按钮和 `SmallWindowHostConstructionReport`，不与普通运行时采集混用。
- 只选择带非空 layer 的 `com.apple.Preferences` Scene；严格校验三个关键 ABI 后才调用 host initializer。
- 构造结果只读取返回对象类、Scene 指针是否一致、hosted layer 数量；host 从不加入视图层级，随后立即释放。
- 不测试微信、不创建额外 window、不更新 Scene settings、不申请 RunningBoard assertion。
- 本地状态：弹幕几何测试、小窗状态机测试、plist lint、diff check、tweak、设置 Bundle、arm64e RootHide 签名与打包均通过。
- 真机结果：设置 Scene 有 2 个源 layer；`_UISceneLayerHostContainerView` 构造非空、返回 Scene 指针一致，未加入视图层级，测试后画面和 SpringBoard 正常。
- 初始化后的 `hostedLayers` 为 0，说明只绑定 Scene 不会在当前不可见生命周期中自动创建既有 layer 的 host view。

### 2026-08-04 / 0.4.7-1+debug

- 在 0.4.6 的严格前置条件之上，对最多 8 个设置 Scene layer 调用已确认 ABI 的 `_createHostViewForLayer:`。
- 报告记录每层的类、context ID、Scene ID、level、键盘/键盘代理标记以及返回 host view 类，不读取图层内容。
- 只要任一已检查 layer 没有返回 host view，测试即标记失败；所有 view 和容器不加入层级并立即释放。
- 本地状态：弹幕几何测试、小窗状态机测试、plist lint、diff check、tweak、设置 Bundle、arm64e RootHide 签名与打包均通过。
- 真机结果：设置 Scene 两个 `FBSceneLayer` 分别为 level 0/10，均成功创建 `_UIContextLayerHostView`；没有键盘层，未 attach，测试后画面正常。

### 2026-08-04 / 0.5.0-1+debug

- 新增 `MFSceneHostAdapterIOS17`，只允许当前有 layer 的设置 Scene，并在每次调用前校验已确认 ABI。
- adapter 为每个源 layer 创建并持有 host view，自行维护生命周期，不依赖本机始终为空的 `hostedLayers`。
- 新增 Flyme 9 风格最小 shell：无桌面标题栏、圆角内容卡片、阴影和底部短横条。
- 新增设置页确认入口；原型不可交互、8 秒自动关闭，并把 opening/visible/closed 或错误写入无用户数据报告。
- 不修改 Scene foreground、不申请 RunningBoard、不测试微信、不修改弹幕链路。
- 本地状态：弹幕几何测试、小窗状态机测试、PreferenceLoader plist、diff check、tweak、设置 Bundle、arm64e RootHide 签名与打包均通过；待真机验证可见性、比例和释放。
- 真机结果：可见设置 Scene 与 8 秒释放成功，但 presenter 把 host container 从原生整屏 frame 改成卡片 bounds，原设置画面出现上下黑边跳动，不能进入后续交互阶段。

### 2026-08-04 / 0.5.1-1+debug

- 修复 0.5.0 的双重 Scene 几何冲突：host container 与逐 layer host view 始终保留原生整屏 bounds。
- 小窗只通过外层等比 `CGAffineTransform` 显示完整 Scene，content card 负责裁剪，不再给 host view 设置卡片 frame 或 autoresizing。
- 删除 shell 的缩放入场动画，只保留透明度淡入，避免测试期间动态改变 hosted Scene 的有效显示尺寸。
- 最终报告保留 host 原生 bounds、显示 frame、transform 和 `nativeBoundsPreserved`，便于真机验收后复核。
- level 0/10 两个 layer 保持不变；本轮只验证几何修复，不同时改变图层选择策略。
- 真机结果：小窗内容、原生 bounds 和 8 秒清理正常；视频确认原屏顶部仍出现包含系统状态内容的黑色 surface，在全宽和局部之间跳动。

### 2026-08-04 / 0.5.2-1+debug

- 保持 0.5.1 的窗口、原生 bounds、等比 transform 和清理逻辑不变。
- adapter 严格校验 `FBSceneLayer -level` 的 `d16@0:8` ABI，只选择首个 level 0 App 内容层。
- 排除 level 10 系统叠加层；真机视频表明该层会在屏幕顶部重复合成状态栏高度的黑色 surface。
- 最终报告增加 `hostedLayerPolicy = level-zero-only`，用于确认测试包实际进入新路径。
- 真机三项重测：运行时四组能力全部通过；不可见两层构造/释放通过；可见报告确认 level 0 only 和原生 bounds，但顶部黑条仍存在。
- 设备统一日志确认可见 8 秒期间没有 key-window 切换、状态栏 assertion、Scene foreground 更新或 RunningBoard 操作；level 10 主要根因结论撤回。

### 2026-08-04 / 0.5.3-1+debug

- 新增“显示空壳窗口（8 秒）”：复用同一个 presenter、SpringBoard UIWindow、frame、level、圆角、阴影和自动关闭，但 host 内容为静态 UIView，不创建 `FBScene` 或 context host。
- presenter 增加有界拓扑快照：主 Scene bounds、status bar frame、窗口数量与最多 16 个窗口摘要、overlay key/level/frame、safe area、shell/card/host 几何。
- 空壳与真实 Scene 各自持久化关闭前后快照，并输出 `stage=attached/detaching/detached` 统一日志。
- 本版只增加诊断面，不改变 0.5.2 真实 Scene 路径。
- 真机结果：空壳窗口无黑条，真实 Scene container 有黑条，两项都正常关闭。
- 拓扑与统一日志确认两项的 window count、key、level、frame、safe area、status bar frame、shell/card/host 几何完全一致，唯一关键差异是 host class。

### 2026-08-04 / 0.5.4-1+debug

- 保持 0.5.3 的 SpringBoard UIWindow、外壳、level 0 layer、原生 bounds、transform 和 8 秒关闭不变。
- adapter 不再实例化 `_UISceneLayerHostContainerView`，改用普通 UIView 容器。
- 严格校验 `_UIContextLayerHostView -initWithSceneLayer:` 为 `@24@0:8@16` 后，直接创建 level 0 host view。
- 报告增加 `hostStrategy = direct-context-layer-host-view` 和 host 子视图类列表，用于确认实际路径。
- 真机结果：小窗内容正常、8 秒关闭正常，但顶部黑条仍出现；因此 container 类根因假设撤回。

### 2026-08-04 / 0.5.5-1+debug

- 保持 0.5.4 的 SpringBoard UIWindow、level 0 layer、direct context host、原生 bounds、transform 和关闭流程不变。
- 设置页新增“离开设置后显示 Scene（3+8 秒）”；开始后用户立即返回桌面或进入另一个 App，3 秒后才查找并托管 Settings Scene。
- 持久报告增加 `testMode = background-delayed`、scheduled/firing/open-failed/visible/closed 状态和失败描述。
- 不修改 Scene settings、不申请 RunningBoard assertion；如果后台 Settings Scene 已无活动 layer，则安全失败并记录原因。
- 本轮只验证黑条是否来自同一前台 Scene 的重复呈现，不测试触摸、微信或保活。
- 真机视频与统一日志确认固定延迟在 Settings 离开前台约 2.2 秒前已经 attach，因此没有完成预定单变量验证。
- Settings 后台后依次进入 `notReady`、`Background`、`suspended`，direct host 随之白屏；8 秒后 MeiFlow 正常 detach，SpringBoard PID 未变化且无 crash/exit/kill 证据。

### 2026-08-04 / 0.5.6-1+debug

- 删除 0.5.5 固定三秒延迟的设置入口和请求链，关闭 `SW-TEST-GATE-003`；历史可见原型源码保留作对照，但不再暴露设置按钮。
- 新增 `MFSmallWindowLifecycleProbe`：8 秒、250ms 间隔、最多 32 个样本，记录 Settings Scene/settings/application/layer/context 的真实类、相关 selector ABI 和经过返回类型校验的状态 getter。
- 报告键为 `SmallWindowLifecycleReport`，首次、每 2 秒及结束时增量持久化；采样和方法数均有硬上限。
- 私有对象读取校验参数数量与返回类型，并捕获 Objective-C 异常；报告不包含界面、通知、联系人或聊天内容。
- 报告显式标记 `mutationPolicy=none`、`createsWindow=false`、`createsHostView=false`、`acquiresRunningBoardAssertion=false`。
- `SW-LIFECYCLE-002` 和 `SW-BLACKBAR-001` 尚未修复：0.5.6 的作用是建立后续受控 `ForegroundNonFocal` 与对称 assertion 实现所需的真实运行时证据。

#### 0.5.6 Bug 匹配状态

| Bug | 0.5.5 证据 | 0.5.6 处理 | 状态 |
| --- | --- | --- | --- |
| `SW-TEST-GATE-003` | 固定倒计时不能证明目标已后台 | 删除该入口，改为全过程只读采样 | 代码已修复待真机确认 |
| `SW-LIFECYCLE-002` | Scene suspended 后 live context 白屏 | 采集 settings/assertion/activity/layer 真实状态，不提前写激活逻辑 | 已知，待证据后修复 |
| `SW-BLACKBAR-001` | direct host 仍有顶部黑条 | 0.5.6 不进入可见 host 路径，避免干扰生命周期采集 | 已知，待受控 Scene 状态后复查 |

### 2026-08-04 / 0.5.7-1+debug

- 根据 0.5.6 真机证据和设备已安装 TrollOpen 1.3.7 的静态边界，将生产架构从同步
  `MFSceneHosting` 切换为 `MFSceneSessionProviding -> MFHostedSceneSession`。
- provider 只能返回已经完成系统生命周期激活且 surface ready 的 session；session close
  变为异步合同，必须在 Scene 恢复或销毁后结束。
- `MFSceneHostAdapterIOS17`、`MFFlymeWindowShellPresenter` 和
  `MFSmallWindowVisiblePrototypeController` 当时退出主编译链；0.7.62 又删除前后两者的旧源码，失败证据只保留在文档与 Git 历史中。
- 删除三个历史可见诊断的 Darwin observer，避免隐藏通知重新进入黑条/白屏路径。
- 新增 `MFSceneTransactionRuntimeProbe` 和设置入口，只读采集 `FBSceneManager`、
  `FBUpdateSceneTransaction`、Scene definition/parameters、应用 Scene entity、
  `SBTransientOverlayWindow` 及现有 Settings Scene 具体对象类型与 ABI。
- 报告明确 `mutationPolicy=none`、不创建 Scene/transaction/window、不更新 settings、
  不申请 assertion；真机数据用于 SW-v2.1 的有界 Scene session。

### 2026-08-04 / 0.5.8-1+debug

- 0.5.7 真机报告确认 `FBUpdateSceneTransaction`、`FBSceneManager`、
  `FBSSceneTransitionContext`、现有 Settings `FBScene/clientProcess/layerManager` 的 iOS 17.1.1
  真实 ABI；同时确认 `FBScene` 不提供 `mutableSettings`，正式路径改为
  `scene.settings -> mutableCopy`。
- 新增 `MFSceneLifecycleTransactionExperiment`，只操作现有 Settings Scene，不创建 Scene、
  host view 或 UIWindow，也不修改比例、bounds、方向和 deactivation reasons。
- 设置入口不再使用固定延迟；每 100ms 检查一次 Settings Scene，只有实际进入
  `isBackgrounded=true / isForeground=false` 后才提交事务，最多等待 5 秒。
- 提交前严格校验 mutable settings 的两个 BOOL setter、事务 initializer/begin 和 transition
  context ABI；任一不匹配即写入 `abi-rejected` 并停止。
- 实验只把 `backgrounded` 改为 false、`foreground` 改为 true，保留系统已有
  deactivation reasons，用于验证 `ForegroundNonFocal` 生命周期；250ms 一次、最多 32 点。
- 8 秒后从当时最新 settings 再做 mutable copy，只恢复本次触碰的两个位并提交对称事务；
  不直接申请 RunningBoard assertion。
- 报告键为 `SmallWindowSceneLifecycleTransactionReport`，提交后即增量落盘，即使发生异常也
  能区分 ABI 拒绝、后台门控超时、前台事务失败、采样中和回滚失败。
- 本地弹幕几何/小窗状态测试、PreferenceLoader plist、diff check、tweak、设置 Bundle、
  arm64e RootHide 签名和 deb 打包通过；待真机确认 layer 是否在 8 秒内保持非零、PID 是否
  稳定以及回滚后的 Scene 状态。
- 真机报告在事务前以 `abi-rejected` 安全停止：实际 mutable copy 为
  `UIMutableApplicationSceneSettings`，具备 `setForeground:`，但不暴露
  `setBackgrounded:`。没有进入后台门控、没有创建事务，SpringBoard PID `81565` 和
  Preferences PID `81571` 均未变化。

### 2026-08-04 / 0.5.9-1+debug

- 根据 0.5.8 真机 ABI 和公开 iOS 17 `FBSMutableSceneSettings` 属性关系，把事务写入面缩小
  为 `foreground` 单一状态；`backgrounded` 只作为派生状态读取，不再要求或调用不存在的
  `setBackgrounded:`。
- ABI 门禁会先在未提交给系统的 detached mutable copy 上执行
  `foreground true -> false -> true`，并读取两次 `isBackgrounded`。只有确认两者严格互补
  后才允许进入后台状态门控；该探针不会更新真实 Scene。
- 正向事务和回滚事务都只调用 `setForeground:`。每次提交前都要求 detached settings 的
  `isForeground/isBackgrounded` 已形成预期互补状态，失败即停止。
- 其他边界保持不变：不创建 Scene/window/host，不改几何方向和 deactivation reasons，
  不申请裸 RunningBoard assertion，8 秒后自动回滚。
- 真机 detached copy 验证成功：`setForeground:NO/YES` 时 `isBackgrounded` 自动形成互补状态。
- 返回桌面后，SpringBoard 在创建事务阶段进入 MobileSafety Safe Mode；崩溃栈定位于
  `-[FBUpdateSceneTransaction initWithSceneToUpdate:newSettings:transitionContext:]`，尚未执行
  `begin`。
- 同时刻统一日志给出 FrontBoard 断言：`this transaction only supports legacy scenes`。
  Settings 为现代 `UIApplicationScene`，所以该失败是 API 合同不匹配，不是权限、等待时机或
  foreground 位错误。

### 2026-08-04 / 0.5.10-1+debug

- 从主 tweak 编译链移除 `MFSceneLifecycleTransactionExperiment.m`；0.7.62 再删除该旧源码，0.5.9
  失败证据只保留在文档与 Git 历史中。
- 删除 lifecycle transaction Darwin notification、callback、observer 和设置页写入按钮，
  消除退出 Safe Mode 后误触同一路径的可能。
- 设置页只保留运行时、Scene 事务 ABI、前后台生命周期和不可见宿主等只读/无 attach 诊断；
  0.5.10 不创建、不更新、不激活 Scene。
- SW-v2.1 改为先定位现代 Scene 的 workspace/entity/updater 所有权链。只有取得真机对象类型、
  selector ABI 和调用所有者证据后，才允许设计新的有界生命周期实验。

### 2026-08-04 / 0.5.11-1+debug

- 新增 `MFModernSceneWorkspaceRuntimeProbe` 和独立设置入口，仅操作当前 Settings Scene 的
  只读对象引用，不调用任何 create/update/activate/deactivate/transaction/assertion API。
- 读取 `FBScene._workspace/_client/_clientHandle/_clientProcess/_clientProvider`、identity、
  definition、settings、client settings 和 layer manager 的实际类；对象内容不写入报告。
- 针对 `FBSceneWorkspace`、`FBSWorkspaceScenesClient`、`FBSBasicSceneClientAgent`、
  `FBSceneClientHandle`、`FBSSceneSettingsDiff` 和 scene entity 采集 selector type encoding；
  对运行时未知的 client/provider 类只采集有界方法名和 ABI。
- 新增严格 primitive getter：只在返回类型为 BOOL/int/long long 等已知 ABI 时读取 PID、
  active、valid、legacy、contentState 和 transaction ID；不再把整数 getter 当对象调用。
- 运行时和事务报告增加 `packageVersion`、`reportSchemaVersion`、`generation` 和 `trigger`，
  区分 SpringBoard 注入后自动采集与设置页手动采集。
- 0.5.9 的 `SmallWindowSceneLifecycleTransactionReport` 在 SpringBoard 启动时移动到
  `SmallWindowLegacyTransactionReportArchived`，保留原始证据但不再占用“当前报告”键。
- 稳定弹幕入口、bridge、renderer、配置和游戏 host window 代码均未修改。
- 真机报告成功，SpringBoard PID `81998` 保持运行且无新增崩溃。Settings client process PID
  为 `82030`，Scene 的 `isLegacy` 与 `_isLegacy` 都是 true，active/valid均为true。
- 实际 `_client` 和 `_clientProvider` 都是 `FBWorkspace`，并非存在于运行时的
  `FBSWorkspaceScenesClient`；`_workspace` 为 `FBSceneWorkspace`。
- workspace property delegate 为 `SBSceneManagerCoordinator`，内部 `_delegate` observer
  为 `FBSceneManagerObserver`。0.5.9“现代Scene不支持legacy transaction”的解释被撤回。
- 0.5.9崩溃只证明当时后台查找到并传入的Scene不满足initializer内部legacy合同；尚不清楚
  退后台时是否更换Scene对象、改变legacy状态或缺少transaction所有者上下文。

### 2026-08-04 / 0.5.12-1+debug

- 不恢复0.5.9危险transaction调用，复用已真机稳定的8秒只读生命周期探针重放相同时序。
- 每250ms记录 Scene对象token、`isLegacy/_isLegacy/isActive/isValid`、`_transactionID`、
  settings对象、foreground/backgrounded、client/provider/workspace对象和Settings PID。
- 同时区分 `FBSceneWorkspace.delegate` 的协调器与内部 `_delegate` observer，记录identity
  token、layer manager对象和layer变化，判断前台与后台是否仍为同一所有权图。
- 将0.5.11的 `MFModernSceneWorkspaceRuntimeProbe` 更名为
  `MFSceneWorkspaceOwnershipProbe`，撤回未经真机支持的“现代Scene”命名。
- 仍然不创建/更新/激活Scene，不创建transaction/window/host，不申请assertion；稳定弹幕
  代码不变。
- 真机32个样本确认 Scene token、legacy、client/provider/workspace、layer manager和Settings
  PID全程不变；约2.24秒切换到后台content state，约2.49秒layer由2归零。
- 因此排除Scene选择错误、Scene替换、legacy变化和client/provider替换；0.5.9断言的剩余候选
  是initializer构造所有者、settings/definition参数或transition context合同。

### 2026-08-04 / 0.5.13-1+debug

- 新增 `MFFrontBoardCodeProbe`，只读取方法IMP、镜像路径/基址/偏移、内存区域权限和最多
  2KB机器码；不调用被采集方法。
- 目标包括 `FBUpdateSceneTransaction` 两个initializer、`FBScene isLegacy/_isLegacy`、
  settings更新入口和`FBSceneWorkspace`更新处理入口。
- 设置页新增“采集 FrontBoard 代码快照”；不需要返回桌面，不创建/更新/激活Scene，不创建
  transaction/window/host，不申请assertion。
- 真机回传后在Mac端解码并反汇编，优先定位0.5.9崩溃栈中initializer `+532` 的分支条件；
  在条件明确前不恢复0.5.9执行路径。
- 真机报告状态为`completed`，六个目标方法均完整读取；SpringBoard没有新增崩溃报告。
- 反汇编确认initializer `+532/+0x214`是断言路径末尾的`brk #0`，决定是否进入该路径的是
  `+0x7C`的布尔消息调用与`+0x80`的`tbz w0,#0`。
- `FBScene isLegacy`只是转发调用，`_isLegacy`直接读取对象偏移`0xA9`；initializer的门禁调用
  指向另一个objc消息stub，因此不能把0.5.12的Scene legacy值直接等同于门禁值。
- 当前`FBScene updateSettings:...` IMP位于已安装的AppTool dylib，但0.5.9在update调用前断言，
  AppTool不是该`+532`断言的直接原因，后续真实更新验收仍需记录此互操作风险。

### 2026-08-04 / 0.5.14-1+debug

- 对0.5.13已确认的initializer `+0x7C`、通过门禁后的`+0xBC`以及`FBScene isLegacy`
  首条转发分支，计算真实ARM64 branch target并只读快照64字节。
- 按ARM64 objc selector stub的`adrp x1`、`ldr x1,[x1,#imm]`形态解析selref地址，读取已映射
  selector字符串；不执行目标selector。
- 报告固定记录`+0x214`断点、`+0x7C`门禁调用和`+0x80`条件分支，避免后续再次把崩溃
  偏移误当成检查指令。
- 仍不创建/更新/激活Scene，不创建transaction/window/host，不申请assertion；稳定弹幕
  链路不变。
- 真机报告成功解析：`+0x7C`为`_isLegacy`，`+0xBC`为
  `_initWithSceneDefinition:parameters:transitionContext:`；`FBScene -isLegacy`首条分支也
  指向同一个`_isLegacy` selector stub。
- 重新核对0.5.9源码，initializer的ABI`@40@0:8@16@24@32`和`objc_msgSend`参数顺序正确，
  没有把scene与settings简单传反；仍需确认门禁接收者在initializer内部如何产生。

### 2026-08-04 / 0.5.15-1+debug

- 在既有只读分支解析上增加initializer `+0x58/+0x68/+0x88/+0x98/+0xA0`五个调用点；
  分别覆盖门禁前对象产生、scene转换、门禁后对象产生、new settings合并和definition产生。
- 与0.5.14相同，只读取branch target、64字节stub和selector引用；不执行目标selector。
- 取得完整selector链后再决定是否存在可安全复用的legacy transaction路径；在此之前不恢复
  0.5.9执行、不实现会更新Scene的adapter。
- 真机完整链为`sharedInstance -> sceneWithIdentifier: -> _isLegacy -> parameters ->
  setSettings: -> definition -> _initWithSceneDefinition:parameters:transitionContext:`。
- 0.5.9传入的是FBScene对象，但initializer内部把该值当identifier调用`sceneWithIdentifier:`；
  返回nil后`_isLegacy`为false并触发断言。根因不是权限、modern Scene或参数寄存器传反。

### 2026-08-04 / 0.6.0-1+debug

- 新增正式`MFSceneSessionProviderIOS17`并进入主编译链；只允许Settings测试请求。
- provider从Scene读取字符串identifier，要求`FBSceneManager sceneWithIdentifier:`返回同一对象，
  再确认`_isLegacy=true`；任一门禁失败不创建transaction。
- 用户返回桌面且Settings真实foreground=false后，复制settings、只写foreground=true，并用
  identifier创建`FBUpdateSceneTransaction`；等待最多4秒恢复level-zero surface。
- surface ready后以`_UIContextLayerHostView`建立native-bounds host，交给现有Flyme外壳；外壳
  允许交互但不成为key window，首轮显示8秒。
- 关闭顺序固定为先detach外壳，再从最新settings复制并恢复原foreground=false，提交对称事务，
  等待750ms后释放Scene、layers、transaction和host引用。
- 新增`MFSmallWindowFunctionalTestController`和设置按钮，报告键为
  `SmallWindowFunctionalSessionReport`；保存opening/visible/closing/closed或失败阶段，不含内容。
- `MFFrontBoardCodeProbe`退出编译链；0.5.9危险实验继续不编译。弹幕链路不变。
- 本地arm64e构建、plist、diff check、弹幕几何和小窗状态测试通过。
- 真机结果：小窗出现、原屏无黑条、8秒外壳自动关闭；SpringBoard PID和launch count不变、
  无新增crash/Safe Mode。level-zero host内容纯白，最终报告为`close-failed` code 13。
- 结论：identifier修复和surface托管成立，但foreground设置事务没有完整恢复App渲染生命周期；
  旧关闭实现也未区分“系统已恢复”“Scene已移除”和“回滚事务失败”。

### 2026-08-04 / 0.6.1-1+debug

- 保留0.6.0已验证的identifier、同一Scene身份和legacy三重门禁，不改弹幕、比例和方向。
- foreground事务提交后调用本机已确认ABI的`FBScene activateWithTransitionContext:`，再等待surface；
  关闭时先detach外壳，调用`deactivateWithTransitionContext:`并轮询实际`isForeground`。
- 系统已恢复原状态或Scene已移除时直接完成关闭；仅在600ms后仍未恢复时提交一次identifier
  回滚事务，最长3秒确认，避免把所有情况立即误报为回滚失败。
- session报告升级为schema 2，持久化Scene/settings对象身份、foreground/backgrounded、
  contentState、transaction ID、layer数、client PID、SBApplication processState和关闭各步骤。
- 只读核对本机TrollOpen 1.3.7：主dylib仅注入SpringBoard，导入
  `FBApplicationProcessLaunchTransaction`、`FBProcessManager`、`SBDeviceApplicationSceneEntity`
  和`FBUpdateSceneTransaction`，但没有导入`RBSAssertion`。因此0.6.1还会枚举真实进程事务ABI；
  只有Scene激活仍不能恢复内容时，0.6.2才按证据实现有界进程启动租约。
- 本地arm64e编译已通过；真机仍需验证真实内容、关闭报告、SpringBoard PID和新crash。
- 真机失败：返回桌面约1–2秒后SpringBoard进入Safe Mode。crash为`EXC_BREAKPOINT/SIGTRAP`，
  faulting frame精确位于`-[FBScene activateWithTransitionContext:completion:] +912`，调用方是
  `MFSceneSessionSendLifecycle`。报告尚停留在`waiting-for-settings-background`，因此host、外壳
  和关闭代码均未执行。结论是直接Scene激活缺少FrontBoard所有者上下文，不能继续调用。

### 2026-08-04 / 0.6.2-1+debug

- 完整删除0.6.1直接`FBScene activate/deactivate`调用，恢复0.6.0已真机确认不崩溃的
  identifier事务和surface等待路径。
- 保留改进后的关闭状态轮询：实际状态已恢复或Scene已移除时成功；只有未恢复时才提交一次
  identifier回滚事务。保留不执行方法的进程事务ABI枚举。
- 本版本首先用于退出Safe Mode并确认SpringBoard稳定；恢复前禁止再次点击小窗测试按钮。
- 真机结果：Safe Mode消失，SpringBoard无新增crash；小窗仍为纯白但8秒自动关闭，最终会话
  `closed/success=true`，关闭结果为`scene-already-removed`。
- 状态证据：Scene settings已foreground、contentState=1且level-zero layer存在；该轮Settings
  `SBApplicationProcessState`为isForeground=false、visibility=1。0.6.3后续证明该快照并非白屏的
  充分解释，不能再把它单独作为直接原因。

### 2026-08-04 / 0.6.3-1+debug

- 保持0.6.2全部生命周期写入、host和关闭行为不变，不调用`FBScene activate/deactivate`，
  不创建进程启动事务、Scene entity或RunningBoard assertion。
- 从本机TrollOpen 1.3.7 arm64e二进制确认静态链路：
  `RBSProcessIdentity identityForEmbeddedApplicationIdentifier:` ->
  `FBApplicationProcessLaunchTransaction initWithProcessIdentity:executionContextProvider:` ->
  `_createProcessExecutionContextFromContext:entity:` -> `FBProcessManager launchProcessWithContext:`。
- 功能会话报告升级schema 3，只读扫描上述关键selector的实际定义类和type encoding，并枚举
  `SBDeviceApplicationSceneEntity/Handle`、`SBSceneLayoutWorkspaceTransaction`、workspace、process
  launch相关方法；扫描结果不含消息、聊天内容或界面图像。
- 本版目标是一次性确定iOS 17.1.1的系统所有者合同。只有实际实现类、context/entity参数来源及
  对称关闭路径均明确后，才在后续版本接入真App前台执行租约。

### 2026-08-05 / 0.6.4-1+debug

- 0.6.3报告确认SpringBoard PID稳定、会话`closed/success=true`、关闭结果
  `scene-already-removed`，无Safe Mode证据；同时processState可报告foreground/visibility=2而
  内容仍纯白，因此撤回“processState=false是白屏直接原因”的定性。
- 对本机TrollOpen 1.3.7 arm64e作只读静态反汇编，确认真实内容宿主链为
  `SBDeviceApplicationSceneEntity -> sceneHandle ->
  newSceneViewWithReferenceSize:contentOrientation:containerOrientation:hostRequester:`；参考实现的两个
  orientation参数相同；当时从混淆静态控制流推断`hostRequester=nil`，该推断已由0.6.8运行时
  `SBDeviceApplicationSceneViewController`实参证据撤回。
- provider改用`initWithApplicationForMainDisplay:generatingNewPrimarySceneIfRequired:NO`复用已验证的
  Settings主Scene，强制核对handle scene identifier/对象身份，再创建系统scene view；session期间
  强持有entity、handle和host，关闭仍沿用已验证的identifier实态恢复流程。
- 不调用0.6.1已证实会触发FrontBoard断言的direct activate/deactivate，不修改目标App比例、方向、
  root controller或游戏窗口，不申请裸RunningBoard assertion。
- 删除0.6.3热路径中的全量Objective-C类扫描；报告schema升级为4，只保留必要ABI与hostDetails。
- 真机验收：Settings内容应不再纯白、无顶部黑条、8秒关闭、SpringBoard不进入Safe Mode；本地
  构建只能证明编译/链接/签名/打包成立，不能代替该真机结果。

### 2026-08-05 / 0.6.5-1+debug

- 0.6.4真机结果：小窗仍纯白、无顶部黑条、8秒关闭正常、无Safe Mode。schema 4报告确认
  system host为`SBDeviceApplicationSceneView`，handle Scene ID/对象匹配且
  `isEffectivelyForeground=true`，但显示时Settings processState已回到后台，最终Scene由系统移除。
- 继续只读反汇编TrollOpen 1.3.7，确认其除entity/handle/system scene view外，还持有
  `UIScenePresentationManager`和`_UIScenePresenter`，调用链为
  `uiPresentationManager -> createPresenterWithIdentifier:`；presenter identifier来自受管Scene ID。
- entity convenience initializer切换为`generatingNewPrimarySceneIfRequired:YES`，与参考实现的“仅在
  需要时生成主Scene”语义一致；仍要求返回handle与当前已验证Settings Scene ID/对象匹配，否则
  不attach并安全回滚。
- system scene view、presentation manager和presenter的getter/factory均要求精确type encoding；
  session共同持有entity、handle、manager、presenter和host。任一合同缺失时不显示白色占位窗口。
- 关闭仍先detach外壳，再按真实Scene状态恢复或等待系统移除，最终释放presenter/manager/handle/entity；
  不调用direct activate/deactivate，不修改比例/方向，不申请裸RunningBoard assertion。
- 报告schema升级为5，新增presentation manager/presenter类、identifier和精确ABI，用于区分
  “presenter合同不存在”“presenter创建失败”和“presenter成立但App仍未发布内容”。

### 2026-08-05 / 0.6.6-1+debug

- 0.6.5真机结果为小窗未出现、无顶部黑条、无Safe Mode，说明attach前精确门禁安全拒绝；但
  functional report只保存coordinator统一错误，provider真实错误仍位于`NSUnderlyingError`而未落盘。
- 保持0.6.5所有Scene/entity/handle/manager/presenter调用、门禁和回滚顺序完全不变，不扩大注入面，
  不新增系统私有调用。
- provider在安全回滚前记录真实错误domain/code/description、failure context、接收者类和实际type
  encoding，并把有界事件及runtime contracts放入error userInfo。
- functional controller递归展开最多四层`NSUnderlyingError`，报告schema升级为6。下一次测试只用于
  确认具体失败合同，不以“未出现窗口”继续猜测receiver或放宽ABI。

### 2026-08-05 / 0.6.7-1+debug

- schema 6确认system host已创建且ABI成立，但host尚未进入`UIWindow`层级时
  `uiPresentationManager`返回nil。
- coordinator改为两阶段打开：先让Flyme外壳以alpha=0透明挂载host，再调用session的有界
  post-attachment handshake；manager/presenter成立后才reveal并进入interactive。
- 握手最多20次、间隔25ms；超时报告host window/superview、receiver、selector和实际ABI，随后
  detach并沿用安全关闭。禁止direct activate/deactivate的规则不变。

### 2026-08-05 / 0.6.8-1+debug

- 0.6.7真机确认system host已进入真实`UIWindow`，但20次有界轮询中manager始终为nil；同时目标
  Settings Scene在约0.5秒内被系统回收。因此不延长轮询，也不再依据静态地址顺序猜调用接收者。
- 新增用户显式开启的TrollOpen运行时对照，采集窗口为30秒、上限48条；只观察
  `newSceneViewWithReferenceSize:...`、`uiPresentationManager`和
  `createPresenterWithIdentifier:`三个已经由静态证据限定的接口。
- hook始终先调用原实现并原样返回，只记录类名、同轮对象关联标记、尺寸、方向、父视图/window和
  调用方镜像；不读取界面内容、聊天数据，不创建/更新/激活/关闭Scene。
- 验收方式：在魅流设置中开始采集后，不运行魅流功能测试，返回桌面并用TrollOpen成功打开一次
  任意App小窗；随后读取`SmallWindowTrollOpenRuntimeReferenceReport`确定真实所有权链。

### 2026-08-05 / 0.6.9-1+debug

- 0.6.8捕获到`TrollOpenJB.dylib`直接调用
  `-[UIScenePresentationManager createPresenterWithIdentifier:]`，返回`_UIScenePresenter`，identifier
  是微信独立Scene ID；未捕获到任何`SBDeviceApplicationSceneView -uiPresentationManager`调用。
- system scene view工厂由SpringBoard调用，`hostRequester`为
  `SBDeviceApplicationSceneViewController`，因此撤回0.6.4以来的`hostRequester=nil`静态推断。
- 对照反汇编中的`scene` Objective-C stub，确认manager查询接收者来自某对象的`scene`属性。0.6.9
  新增`SBDeviceApplicationSceneEntity -sceneHandle`、`SBDeviceApplicationSceneHandle -scene`和
  `FBScene -uiPresentationManager`只读关联记录，并保存返回presenter类中与Scene/host/view/presentation
  有关的最多64个方法签名。
- 本版依旧只读，不运行魅流功能会话。取得准确对象链后，正式provider应删除“手工创建system host并
  从host取manager”的失败链，改为由系统Scene presenter驱动host controller/view生成。

### 2026-08-05 / 0.6.10-1+debug

- 0.6.9采集开始后约1.16秒内，SpringBoard自身`sceneHandle`查询占满48条全局上限，早于用户触发
  TrollOpen；报告只确认`SBDeviceApplicationSceneHandle -> FBScene`，不足以修改正式provider。
- 修正观察器为同一event/caller/receiver/result组合去重；非TrollOpen调用每种事件最多保留3条，
  `callerImage=TrollOpenJB.dylib`的事件标为高优先级，达到总上限时可替换一条非参考事件。
- 不增加任何hook或私有接口调用，采集范围和45秒时限不变；本轮只解决证据被系统噪声挤出的缺陷。

### 2026-08-05 / 0.6.11-1+debug

- 0.6.10已把同一对象链完整关联为
  `SBDeviceApplicationSceneEntity -> SBDeviceApplicationSceneHandle -> FBScene ->
  UIScenePresentationManager -> _UIScenePresenter`，manager由`FBScene`提供，presenter按微信独立Scene ID
  创建；原手工system-host链正式判定为错误架构。
- `_UIScenePresenter`运行时方法面包含`activate`、`presentationView`、`modifyPresentationContext:`、
  `updateHostingStateIfNecessary`、`deactivate`和`invalidate`。0.6.11只读观察这些方法的实际调用顺序、
  调用镜像及`presentationView`返回类/父视图/window，不修改参数或返回值。
- 用户需在45秒内用TrollOpen打开并关闭一次小窗。本轮结束后按观察到的对称生命周期重构正式provider，
  并删除0.6.5–0.6.7从system scene view查询manager的主链逻辑。

### 2026-08-05 / 0.7.0-1+debug

- 0.6.11多次打开/关闭样本确认稳定顺序为
  `createPresenterWithIdentifier: -> modifyPresentationContext: -> activate -> presentationView ->
  deactivate -> invalidate`；静态还原确认context block只设置`appearanceStyle=2`。
- `MFSceneSessionProviderIOS17`已删除手工`SBDeviceApplicationSceneView`工厂、foreground settings
  transaction、surface轮询、挂载后manager握手和回滚轮询。新主链从验证过的`FBScene`直接取得
  `uiPresentationManager`，创建并激活presenter，再返回系统原生presentation view。
- 关闭前由coordinator先detach外壳，session再严格执行`deactivate -> invalidate`；任何打开阶段失败
  也执行相同清理顺序。禁止0.6.1 direct Scene activation的规则不变。
- 删除TrollOpen临时observer源码、设置入口及所有相关全局hook，正式包不再拦截系统Scene类。
  历史只读probe和文档证据保留，用于后续iOS版本adapter，不参与0.7.0小窗主链。
- 功能报告升级为schema 8。真机验收仍是：Settings真实内容、无顶部黑条、8秒关闭、无Safe Mode；
  本地构建只证明源码、arm64e链接、签名和RootHide deb打包成功。

### 2026-08-05 / 0.7.1-1+debug

- 0.7.0真机已确认系统presentation view、Flyme外壳、无黑条和对称关闭均稳定，但
  `Settings-default`在后台始终是纯黑内容；缺口缩小为App渲染的独立Scene，不是外壳或权限。
- TrollOpen 1.3.7静态调用证据确认它调用`FBSSceneIdentity identityForIdentifier:`、
  `FBSMutableSceneDefinition setIdentity:/setClientIdentity:/setSpecification:`以及
  `FBSceneManager createSceneWithDefinition:initialParameters:`；运行时样本中微信使用UUID独立Scene ID。
- provider复制已验证的Settings definition，保留真实client identity和UIKit specification，
  只替换`sceneID:com.apple.Preferences-<UUID>` identity，再通过精确ABI的Scene manager注册。
- 新Scene注册后仍复用0.7.0已验证的`createPresenter -> appearanceStyle=2 -> activate ->
  presentationView`。关闭执行`deactivate -> invalidate -> destroyScene`；打开失败也销毁已创建Scene。
- 不恢复`FBUpdateSceneTransaction`或直接`FBScene activateWithTransitionContext:`，不修改默认Scene
  settings，不触碰已冻结弹幕链路。功能报告升级为schema 9。

### 2026-08-05 / 0.7.2-1+debug

- 0.7.1真机在16:39:28触发SpringBoard崩溃，incident为
  `A7F26421-5CB9-45AF-9453-BD6BB45A460E`。异常为`EXC_BREAKPOINT/SIGTRAP`，触发线程是
  SpringBoard主线程；完整栈为
  `MFSceneSessionCreateIndependentScene -> FBSceneManager createSceneWithDefinition:initialParameters:
  -> FBSceneWorkspace _createSceneWithDefinition:...`。这已排除外壳关闭、动画、顶部黑条和其他插件。
- 根因不是selector或ABI不存在，而是调用方不具备FrontBoard workspace要求的系统所有权与客户端
  前置条件。Objective-C `@try/@catch`无法捕获该trap。复制现有definition/client identity并替换
  Scene identity不等价于TrollOpen使用的完整系统owner链。
- `MFSceneSessionProviderIOS17`已删除直接create/destroy Scene、definition复制、identity替换和
  presentation view创建代码。0.7.2只验证Settings Scene身份及后台门，然后以有界错误记录
  `frontboard-write-blocked`；不显示小窗，不执行FrontBoard写入。功能报告升级为schema 10。
- 后续实现顺序当时固定为：只读确认main-display manager与display identity精确接收者 -> 确认
  启动链process identity和scene handle provider来源 -> 使用系统拥有的
  `SBDeviceApplicationSceneEntity`合同 -> 最后才接入0.7.0已验证的presenter生命周期。任一对象来源
  未确认时必须安全失败，禁止直接调用`FBSceneManager createScene...`作为fallback。
- 0.7.2验收仅为：安装并重载后SpringBoard正常；触发“安全恢复验证”并返回桌面时不显示小窗、
  不进入Safe Mode，报告status为`open-failed`且providerEvents包含`frontboard-write-blocked`。

### 2026-08-05 / 0.7.3-1+debug

- 0.7.2 schema 10真机报告确认后台门在poll 15通过：同一Settings `FBScene`保持
  `legacy=true`并从foreground切换为false，随后准确命中`frontboard-write-blocked`；无小窗、
  无Safe Mode。0.7.2安全恢复验收完成。
- 报告确认scene entity完整initializer ABI为`@44@0:8@16B24@28@36`，同时暴露此前探测错误：
  `displayIdentity`不是`SBSceneManagerCoordinator`实例getter。0.7.3改为先只读调用
  `+[SBSceneManagerCoordinator mainDisplaySceneManager]`，再从其真实返回对象读取
  `displayIdentity`和可能的`sceneHandleProvider`，并保存对象类、精确ABI、受限方法面和相关ivar类型。
- 同轮只读记录Settings application的`processState`、现有Scene的`clientProcess/clientHandle`与
  `RBSProcessHandle`，不调用initializer，不创建Scene/transaction/window/host，不更新或激活Scene，
  不申请assertion。这里的process identity属于启动/连接准备链，不是entity initializer的直接getter输入。
- 0.7.3 schema 2真机报告已完成：class method真实返回`SBMainDisplaySceneManager`；其
  `displayIdentity` getter返回`FBSDisplayIdentity`。`SBApplication -process`不可用，但现有Scene提供
  `FBApplicationProcess`、PID 86200及`FBSceneClientHandle -> RBSProcessHandle`。
- `SBMainDisplaySceneManager`不存在`sceneHandleProvider` getter/ivar，但方法面直接包含
  `existingSceneHandleFor...`和`fetchOrCreateApplicationSceneHandleForRequest:`，因此manager本身是
  provider强候选，不能把getter缺失解释为provider缺失，也不能在未确认前把候选当成实参事实。
- schema 2的`success=true`只代表Scene/workspace采集完成，不代表owner合同完整。下一版报告必须将
  `captureSuccess`与`ownerContractComplete`分开，后者在四实参和回收责任闭合前保持false。
- 下一版只被动观察TrollOpen成功调用
  `initWithApplication:generatingNewPrimarySceneIfRequired:sceneHandleProvider:displayIdentity:`时的四个
  实参类、对象关联、返回entity/handle和调用镜像；observer原样执行原实现，不自行调用initializer，
  不创建/更新/激活/关闭Scene。直接`FBSceneManager createScene...`仍永久禁止。

### 2026-08-05 / 0.7.4-1+debug

- 新增`MFTrollOpenEntityInitializerObserver`，仅在设置页用户确认后安装两个精确ABI hook；采集持续
  30秒，initializer和关联`sceneHandle`事件分别最多16条，超时后hook保持惰性并由下一次respring移除。
- initializer hook严格先执行原实现并返回原结果。报告记录application、BOOL、provider、display
  identity、返回entity、TrollOpen随后读取的handle以及caller image；对象只使用本轮匿名token，不保存
  地址原值、`description`、UI或聊天内容。
- 采集开始时复用0.7.3已验证的只读getter取得main display manager与display identity；报告直接给出
  provider/display identity实参与两个基准对象是否指针同一，从而能判定“manager本身就是provider”。
- `callsSceneEntityInitializer=false`、`callsFrontBoardSceneFactory=false`、`modifiesScene=false`且
  `ownerContractComplete=false`写入原始报告。只有真机日志分析闭合四实参来源后才更新合同状态；本包
  不恢复0.7.1写路径，也不以观察结果自动放开Scene创建。
- 真机报告最终为`completed-no-trollopen-initializer`：30秒内TrollOpen caller命中16次
  `SBDeviceApplicationSceneEntity -sceneHandle`，完整initializer命中0次。最初4次为一个entity/handle
  组合，随后多个entity token共同指向同一handle token；因此这轮实际打开、缩小、关闭是在复用既有
  Scene handle，不是每次交互都新建entity。provider第三实参仍未确认，`ownerContractComplete=false`。
- 操作视频只证明TrollOpen能把微信在全尺寸浮动布局、小窗布局与关闭状态间切换，不证明entity/Scene
  的创建时点。设备实际`floatingSingleWindowMode=0`且`floatingPersistLayoutPositionScale=0`，故其他
  App偶发直接进入小窗不能归因于这两个持久化开关；更可能是运行时existing-handle分支，尚待观察。

### 2026-08-05 / 0.7.5-1+debug

- 静态Objective-C方法表把`TOJBClass012`的
  `TOJBMETHOD242:sceneHandle:reuseExistingScene:`与
  `TOJBMETHOD243:sceneHandle:reuseExistingScene:`精确确认为相同ABI
  `B36@0:8@16@24B32`。这两条方法以request、sceneHandle和`reuseExistingScene`为输入并返回BOOL，
  是区分“既有handle复用”与其他打开分支的最小被动边界。
- 设置按钮不再立即安装hook，只写入一次性armed标记。下一次`sbreload`时SpringBoard先消费并清除
  标记，在90秒窗口内尽早安装entity initializer/sceneHandle observer，并在TrollOpen类注册后安装上述
  两条精确ABI observer。方法出现前最多轮询10秒；ABI不一致时拒绝安装，不做猜测调用。
- 所有observer先执行对应原实现，再记录request标识、匿名对象token、handle、复用BOOL、原返回值、
  caller和线程。事件上限为initializer 16条、sceneHandle 16条、reuse分支32条；超时后惰性转发，
  下次respring移除。
- 报告schema 2分别给出`initializerCaptureSuccess`和`reuseBranchCaptureSuccess`。
  `captureSuccess`只表示至少观察到一类参考事件，`ownerContractComplete`继续固定为false；代码不调用
  initializer、`externalApplicationSceneHandles`、Scene工厂、settings更新、激活、展示或关闭接口。
- 真机在18:57:19启动、18:57:21进入Safe Mode；incident
  `9E1D5E39-7246-427A-BDE9-3DE2C64848F8`为主线程`EXC_BREAKPOINT/SIGTRAP`。完整栈是
  `MeiFlow %ctor -> startListening -> startCapture -> MFCaptureMainDisplayOwnerLocked ->
  +[SBSceneManagerCoordinator mainDisplaySceneManager] -> _sceneManagerForDisplayIdentity:creatingIfNecessary:
  -> SBMainDisplaySceneManager init -> SBFaceContactExpectationManager init`。
- 根因已确认：`mainDisplaySceneManager`在系统稳定后可读，不代表dylib构造期纯只读；owner尚未建立时
  会进入创建路径。armed标记在崩溃前已消费，因此退出Safe Mode后的TrollOpen操作没有安装0.7.5
  reuse hooks，设备保留的仍是0.7.4报告，不能作为0.7.5样本。

### 2026-08-05 / 0.7.6-1+debug

- 删除armed偏好、构造期`startCapture`和Tweak入口中的提前observer调用。SpringBoard正常启动时只由
  `MFSmallWindowRuntimeProbe`注册Darwin请求监听，不调用任何Scene/owner接口。
- 将`MFTrollOpenEntityInitializerObserver.m`收缩为纯交互期reuse observer；initializer、entity
  `sceneHandle`和main-display owner读取代码已从编译单元删除。文件/类名仅为减少调用面改动而保留。
- 设置按钮触发后先同步持久化`installing-reuse-branch-hooks`阶段报告，再对ABI严格等于
  `B36@0:8@16@24B32`的两条TrollOpen方法安装hook；任一ABI不匹配即拒绝安装。
- 采集持续60秒、事件最多32条，只记录request字符串（若本身为NSString）、匿名对象token、传入
  sceneHandle、`reuseExistingScene`、原BOOL返回值、caller和线程。原实现始终先执行。
- schema 3明确写入`performsMainDisplayOwnerLookup=false`、`initializerHookInstalled=false`、
  `callsSceneEntityInitializer=false`、`modifiesScene=false`。本轮唯一目标是判定偶发直接小窗与既有
  handle复用分支，不承担initializer合同采集。
- 真机最终报告`completed-with-reuse-branch`，两个hook首次安装即成功，ABI均严格匹配。用户同轮执行
  “普通点击微信按钮 -> 全尺寸 -> 分屏小窗”和“长按同一按钮 -> 直接小窗”，报告只出现一组事件；
  因0.7.6没有动作标记，不能把该组事件直接归因给某一个入口。
- 外层`TOJBMETHOD242`调用内层`TOJBMETHOD243`：因为两层均在原实现返回后记录，报告顺序为
  `243 -> 242`。两层接收同一`FBScene`、同一`SBDeviceApplicationSceneHandle`，
  `reuseExistingScene=true`且原返回值均为true。这两条方法属于已有Scene/handle的小窗消费层，
  不是Scene owner创建/获取层。

### 2026-08-05 / 0.7.7-1+debug

- 保持0.7.6相同的手动60秒窗口和两个精确ABI hook，不新增系统类hook。
- 将首个对象参数从错误的`request`语义修正为`sceneArgument`。仅在对象getter ABI严格等于
  `@16@0:8`时读取`FBScene -identifier`及handle `-sceneIfExists`，记录两者Scene ID、匿名token和
  指针同一性；不枚举Scene、不读取main-display owner。
- 使用线程局部调用深度标记嵌套关系，预期外层242深度1、内层243深度2；原方法仍先执行。
- 报告升级schema 4，包版本0.7.7。本轮仍使用同一个微信：先执行“普通点击 -> 全尺寸 -> 分屏小窗
  -> 关闭”，等待15秒，再执行“长按微信按钮 -> 直接小窗 -> 关闭”。用event offset区分两个入口，
  再以Scene ID确认事件归属并闭合handle到Scene的消费链。
- 真机报告最终为`completed-with-reuse-branch`，共四条事件。10.43秒与31.92秒各出现一组
  `243(depth=2) -> 242(depth=1)`返回事件，分别对应分屏转换与长按直达。两组均使用同一个微信
  `FBScene`、同一个`SBDeviceApplicationSceneHandle`；`sceneIfExists`与Scene实参指针相同，
  `reuseExistingScene=true`且两层原返回值均为true。因此两种入口共享同一existing-handle消费层。

### 2026-08-05 / 0.7.8-1+debug

- 测试目标从“分屏与长按归因”切换为“冷状态与热状态owner获取对照”。用户先在多任务界面划掉
  微信，点击设置按钮后第一次长按TrollOpen微信按钮并关闭；等待15秒，再长按一次并关闭。
- 保留0.7.7两个reuse hook作为动作锚点，并在SpringBoard稳定、设置按钮触发后安装五个精确ABI
  被动hook：`+[SBSceneManagerCoordinator mainDisplaySceneManager]`、
  `-[SBMainDisplaySceneManager externalApplicationSceneHandles]`、`-displayIdentity`、
  `-[SBDeviceApplicationSceneHandle sceneIfExists]`和完整scene entity initializer。
- 所有hook原实现先执行，只保留`TrollOpenJB.dylib` caller；报告记录匿名对象token、Scene identifier、
  调用镜像偏移、initializer四实参、返回entity/handle以及provider/display与前序返回对象的同一性。
- MeiFlow不主动调用main-display owner、external handles、display identity、initializer或Scene工厂；
  不创建、更新、激活、展示或关闭Scene。报告升级schema 5，`ownerContractComplete`在真机分析前保持false。

### 2026-08-05 / 0.7.9-1+debug

- 0.7.8冷样本闭合四实参：微信`SBApplication`、`false`、同一个`SBMainDisplaySceneManager`和该
  manager返回的`FBSDisplayIdentity`。initializer返回entity/handle时`sceneIfExists=nil`，约1秒后
  同一handle获得微信Scene；热样本直接复用，无第二次initializer。
- `MFSceneSessionProviderIOS17`从0.7.2写入阻断器升级为最小system-owner adapter。它保留Settings
  legacy/background门，先检查external handles中无微信Scene，再调用精确ABI initializer，并对同一
  handle最多轮询5秒。任一类、ABI、bundle或Scene identity不一致即失败，不增加fallback。
- Scene ready后复用0.7.0已真机确认的`uiPresentationManager -> createPresenter ->
  appearanceStyle=2 -> activate -> presentationView`和`deactivate -> invalidate`。仍永久禁用
  `FBSceneManager create/destroy`，且不自行销毁system-owned Scene。
- 功能报告升级schema 11，目标改为微信，成功时显示8秒后自动关闭。0.7.9只验证冷状态画面、
  SpringBoard稳定性和presenter清理；触摸、键盘、热复用和完整owner Scene关闭不在本轮结论范围。
- 冷样本在Scene ready约2秒后还进入TrollOpen内部242/243消费层，参数为`sceneArgument=nil`、
  `reuseExistingScene=false`。0.7.9不复制或主动调用这些混淆方法；若本轮Scene成立但surface未渲染，
  下一步应继续还原其背后的系统消费合同，而不是把TrollOpen专有方法变成MeiFlow依赖。
- 真机结果为`owner-scene-timeout`：Settings后台门、external handle冷状态、四实参ABI、entity和handle
  均成立，但50次/5秒轮询中`sceneIfExists`始终为nil；小窗未出现且无Safe Mode，presenter链未执行。
- 因此撤回“initializer使同一handle约1秒后获得Scene”的因果表述。0.7.8只证明TrollOpen完整路径中
  两件事先后发生，中间仍有workspace override或process launch触发；继续延长轮询没有依据。

### 2026-08-06 / 0.7.10-1+debug

- 从设置页撤下0.7.9功能按钮，保留schema 11实现与失败证据；本版不改变provider或presenter业务链。
- 扩展0.7.8已真机稳定的手动60秒observer，增加六个精确ABI旁路点：微信process identity、
  `FBApplicationProcessLaunchTransaction` initializer/`begin`、`FBProcessManager launchProcessWithContext:`
  以及workspace的`hasOverride...`/`overrideAppSceneEntity...`。
- 观察器先执行原方法，按微信bundle、同一process identity/transaction/entity token关联事件；不调用
  initializer、workspace override、process launch或Scene工厂，不在构造期读取owner。
- 报告升级schema 6，必须回答两个问题：workspace返回的是否为0.7.8 initializer产生的同一entity；
  Scene就绪前真实触发是否为launch transaction/process manager链。只有真机报告闭合后才设计0.7.11
  最小写入实验，不从selector字符串直接推断架构。
- 真机schema 6在60秒内捕获3次完整冷创建：三组不同entity/handle的initializer后，同一微信Scene ID
  分别在约1.15秒、0.95秒和2.23秒后出现，TrollOpen创建/关闭均正常且未发现Safe Mode证据。
- 但六个触发候选hook的安装函数要求`RBSProcessIdentity`、transaction、process manager和workspace
  候选类全部同时存在；任一缺失即提前返回，报告只留下全部`types=unavailable`、`hooksInstalled=false`
  和0事件。该结果只证明观察器未安装，不能用于否定workspace或process launch路径。

### 2026-08-06 / 0.7.11-1+debug

- 保留0.7.10已经稳定的owner、initializer和242/243观察，不改provider、presenter或功能测试链。
- 将触发链安装改为逐类、逐方法、逐ABI独立判定；schema 7为每个候选记录`classAvailable`、真实types和
  `hookInstalled`，可选workspace候选缺失不再阻断其他方法。
- 新增两个最小只读锚点：`UIApplication launchApplicationWithIdentifier:suspended:`以及
  `FBSceneManager createSceneWithDefinition:`/`createSceneWithDefinition:initialParameters:`。仅当真机ABI
  精确匹配时安装，先执行原实现，只记录`TrollOpenJB.dylib`直接调用。
- 本版仍不启动App、不调用entity initializer、不创建/更新/激活/销毁Scene。验收目标是定位initializer
  与同一handle首次出现微信Scene之间的第一个真实触发事件；若仍未命中，依据逐项类/ABI报告缩小范围，
  不再用整组0事件推断架构。
- 真机长按微信后连续产生两份相同SpringBoard崩溃报告（10:58:53、10:59:26）。两份调用栈都从
  TrollOpen `0xfd2e4`进入`MFObservedProcessLaunchTransactionBegin`，再进入
  `BSTransaction begin -> FBApplicationProcessLaunchTransaction _begin/_queue_launchProcess:`，最终抛出
  `-[FBProcessManager copyWithZone:]: unrecognized selector`。
- schema 7在崩溃前确认`initWithProcessIdentity:executionContextProvider:`真实types为
  `@32@0:8@16@?24`，第二实参是block；原来的普通对象预期已纠正。虽然observer先调用原实现，二次替换
  仍改变了TrollOpen既有hook/transaction合同，因此“原实现优先”等于安全旁路的假设撤回。

### 2026-08-06 / 0.7.12-1+debug

- 从安装函数移除process identity、transaction initializer/`begin`、process manager、workspace override、
  UIApplication launch和FBSceneManager create的全部`MSHookMessageEx`调用；0.7.11替换函数仅保留为
  不可达历史代码，运行时不会安装。
- 保留0.7.10已连续真机稳定的owner getter、完整entity initializer及TrollOpen 242/243旁路；启动候选类
  仅通过`class_get*Method`读取selector和ABI，不调用也不替换方法。
- 报告升级schema 8，明确`hookPolicy=surface-inspection-only; no-system-method-replacement`，并记录0.7.11
  冲突护栏。验收只确认长按TrollOpen微信小窗仍正常且无Safe Mode，不把本版作为功能写入实验。
- 后续功能实现以已确认的`process identity + executionContextProvider block + launch transaction`为方向，
  必须先还原block输入/返回合同；不得把`FBProcessManager`对象直接当作provider，也不得再靠叠加系统hook取参。

### 2026-08-06 / 0.7.12 真机结果

- schema 8完整命中微信冷创建：entity initializer四实参仍为微信`SBApplication`、`false`、同一个
  `SBMainDisplaySceneManager`和`FBSDisplayIdentity`；返回handle起初无Scene，约0.86秒后获得微信
  `FBScene`，TrollOpen 242/243两层均返回成功。
- process identity、transaction initializer/`begin`、process manager、UIApplication和Scene工厂的
  `hookInstalled`均为false，报告策略为`surface-inspection-only; no-system-method-replacement`。
- 用户完成长按直达微信小窗并关闭，SpringBoard未进入Safe Mode。0.7.11安全恢复完成；后续不再通过
  叠加系统启动方法hook观察TrollOpen。

### 2026-08-06 / 0.7.13-1+debug

- 静态核对TrollOpen arm64e block descriptor `0x1521e0`，确认execution-context provider签名为
  `@8@?0`：无显式参数并返回对象；invoke位于`TrollOpenJB+0x105200`。
- provider block捕获scene-settings helper接收者、`applicationContext`、
  `SBDeviceApplicationSceneEntity`和`FBProcessManager sharedInstance`；调用顺序为
  `_createProcessExecutionContextFromContext:entity:`后接`launchProcessWithContext:`。
- schema 9沿用0.7.12的稳定owner/initializer/242/243 hook集合，只在TrollOpen返回成功Scene后读取
  `settings`、`clientSettings`、`parameters`、`transitionContext`对象类，以及`applicationContext`和
  三个execution-context helper的方法定义类/ABI。
- 本版不调用helper，不创建provider block或launch transaction，不替换process、transaction、
  UIApplication或Scene工厂方法。验收目标仅是闭合真实helper接收者和context来源；完成前不进入功能写入。
- 为避免临时SSH私钥失效导致真机结果无法回收，仅在60秒采集结束后由持久化串行队列把最终schema 9
  报告镜像到`/var/mobile/Media/Downloads/MeiFlow-0.7.13-schema9-report.plist`；采集中间事件仍只写
  CFPreferences，不增加TrollOpen调用栈内文件I/O。

### 2026-08-07 / 0.7.13 真机结果

- schema 9完整捕获一次微信冷创建：entity initializer后同一handle约0.72秒获得微信`FBScene`，242/243
  均返回成功；所有process、transaction、UIApplication和Scene工厂hook继续为false。
- 最终微信`FBScene`、`UIApplicationSceneSettings`、`UIApplicationSceneClientSettings`和
  `FBSSceneParameters`均不实现三个execution-context helper或`applicationContext`，且Scene没有
  `transitionContext` getter。0.7.13对象层级选择被真机否定，不可继续向最终Scene下钻。
- 本轮采集时段没有新增SpringBoard crash报告。Downloads镜像因RootHide AFC与bootstrap命名空间隔离
  未生成，但CFPreferences报告通过恢复后的USB SSH完整回收。
- 重新拉取同一TrollOpen arm64e二进制后，确认启动代码包含`+[UIScreen mainScreen]`、`settings`、
  `sceneIdentifier`和`mutableCopy`，block `+0x28`来自瞬时对象的`applicationContext`。后续复核发现
  原记录没有完整证明screen派生对象就是block `+0x20`的helper接收者，因此该对象来源降级为待确认；
  三个helper及`FBProcessManager launchProcessWithContext:`的调用顺序证据保留。

### 2026-08-07 / 0.7.14-1+debug

- 报告升级schema 10，撤销0.7.13对最终Scene/settings/clientSettings/parameters的重复getter扫描。
- 采集开始时一次性读取已加载类列表，只检查
  `_createApplicationSceneTransitionContextFromContext:entity:`、
  `_createParametersFromTransitionContext:entity:`、
  `_createProcessExecutionContextFromContext:entity:`、`applicationContext`、`transitionContext`和
  `displayConfiguration`六个selector的直接实例/类方法定义。
- 每个命中项只记录类名、精确ABI、方法作用域、IMP所属镜像/镜像内偏移，以及该类的
  `settings/sceneIdentifier/copy/mutableCopy`方法面；不调用任何被扫描selector。
- 继续沿用0.7.12/0.7.13已稳定的七个owner/initializer/242/243旁路点；不新增系统Hook，不创建
  provider block、launch transaction或Scene。真机目标是闭合两个瞬时捕获对象的真实类归属。

### 2026-08-07 / 0.7.14 真机结果与撤回

- 用户点击采集并返回桌面后，TrollOpen左下角导航无法打开，因而不能滑动或长按进入微信小窗。
- 设备偏好在点击后仍为0.7.13/schema 9、状态`completed-with-entity-initializer-only`；
  `/var/mobile/MeiFlow-0.7.14-schema10-report.plist`不存在，也没有发现对应新崩溃报告。说明0.7.14卡在
  `startCapture`最前面的同步扫描，尚未建立generation、采集窗口或schema 10报告。
- 根因是把“六个selector不被调用”误写成“扫描无副作用”：实现实际在SpringBoard主线程对全部类做
  六轮实例/类方法`class_getInstanceMethod`及继承方法比较，并对命中类继续查询相关方法面。该路径既
  阻塞TrollOpen UI，又可能触发类实现解析；后一种副作用尚无独立证据，不能当作已确认结论。

### 2026-08-07 / 0.7.15-1+debug

- 删除采集入口的同步扫描。按钮触发后先初始化generation和60秒窗口并同步落盘schema 11起始报告，
  随后只运行0.7.12以来已验证的owner/initializer/242/243 observer。
- 60秒交互结束后才把直接方法归属枚举投递到utility后台队列；每个类只调用
  `class_copyMethodList`读取已直接安装的实例/类方法，并按SEL指针匹配六个目标。删除
  `class_getInstanceMethod`、继承方法比较和`settings/sceneIdentifier/copy/mutableCopy`补查。
- schema 11记录`runsOnMainThread=false`、扫描耗时、直接命中数和安全合同；后台枚举结束后才写入
  `completed-*`最终状态并镜像`/var/mobile/MeiFlow-0.7.15-schema11-report.plist`。
- 首要验收不是helper归属，而是点击采集后TrollOpen导航立即可用且长按微信小窗正常、无Safe Mode；
  通过后再使用同一份schema 11报告判断两个瞬时对象的真实实现类。

### 2026-08-07 / 0.7.15 真机结果

- 用户在60秒窗口内多次打开和关闭微信小窗，TrollOpen导航与小窗均正常；schema 11最终状态为
  `completed-with-entity-initializer-only`，捕获2次initializer、6次242/243复用事件，没有新增
  SpringBoard crash或Safe Mode。
- 后台扫描在非主线程完成，耗时约447ms；`classCopyMethodListUsed=true`、
  `classGetInstanceMethodUsed=false`、`selectorInvocationUsed=false`。0.7.14交互阻塞回归关闭。
- `_createApplicationSceneTransitionContextFromContext:entity:`、
  `_createParametersFromTransitionContext:entity:`和
  `_createProcessExecutionContextFromContext:entity:`均只有`SBApplicationSceneHandle`这一项合理的
  SpringBoard直接实现，ABI均为`@32@0:8@16@24`；观察到的entity handle是其子类
  `SBDeviceApplicationSceneHandle`。
- `applicationContext`的SpringBoard直接实现类为`SBWorkspaceTransitionRequest`。TrollOpen二进制还包含
  `SBWorkspaceApplicationSceneTransitionContext`类名，因此下一轮只需读取这组类的直接方法、ABI与继承
  关系；方法归属不能替代实际接收者指针证据。

### 2026-08-07 / 0.7.16-1+debug

- 沿用0.7.15已真机稳定的60秒owner/initializer/242/243 observer，不增加任何系统Hook，不调用
  `mainScreen`、`settings`、`applicationContext`或三个execution-context helper。
- 交互窗口结束后，在utility后台队列通过`objc_lookUpClass`只定位
  `SBApplicationSceneHandle`、`SBDeviceApplicationSceneHandle`、`SBWorkspaceTransitionRequest`、
  `SBWorkspaceApplicationSceneTransitionContext`、`FBSSceneTransitionContext`和`UIScreen`六个类。
- 对六个类只使用`class_copyMethodList`读取与application/context/display/execution/init/launch/process/
  request/scene/settings/transition等关键字相关的直接方法、ABI及IMP镜像，并使用
  `class_getSuperclass`记录最多16层继承关系；不执行全类枚举、不补查继承方法、不调用selector。
- schema 12目标是闭合`SBWorkspaceApplicationSceneTransitionContext`是否继承
  `SBWorkspaceTransitionRequest`及其构造方法面，并明确scene handle/helper边界。即使类关系吻合，也不把
  helper接收者与entity handle的指针身份标记为已确认。

### 2026-08-07 / 0.7.16 真机结果

- schema 12完成，1次冷initializer返回`SBDeviceApplicationSceneHandle`时Scene为空，约0.81秒后同一
  handle获得微信`FBScene`；第一组242/243以`reuseExistingScene=false`成功，后两组以true复用同一
  Scene/handle。用户完成多次小窗开关，未发现新SpringBoard crash或Safe Mode。
- 八项安全字段符合预期：扫描在后台执行、耗时约44ms，未调用selector、未替换方法、未使用
  `class_getInstanceMethod`或全类枚举。
- `SBWorkspaceTransitionRequest`直接继承`NSObject`，提供
  `_initWithWorkspace:displayConfiguration:`（`@32@0:8@16@24`）、`applicationContext`、
  `setApplicationContext:`和`modifyApplicationContext:`。
- `SBWorkspaceApplicationSceneTransitionContext`实际继承`SBWorkspaceTransitionContext`，不是
  `SBWorkspaceTransitionRequest`子类。0.7.16计划中的“可能通过继承取得applicationContext”假设被否定；
  正确模型是request持有application context值对象。
- `UIScreen`直接提供`displayConfiguration`，但没有直接`settings`方法；因此静态链中的`settings`
  必须由后续返回对象接收。该方法面仍不能证明最终helper receiver的指针身份。

### 2026-08-07 / 0.7.17-1+debug

- 保留0.7.16稳定observer；交互期不做任何新增扫描或调用。
- 60秒后定向读取`SBMainWorkspace`、`SBWorkspaceTransitionRequest`、`SBWorkspaceTransitionContext`、
  `SBWorkspaceApplicationSceneTransitionContext`、`FBSDisplayConfiguration`、`RBSProcessIdentity`、
  `FBApplicationProcessLaunchTransaction`和`FBProcessManager`的相关直接方法、ABI、IMP镜像及继承关系。
- 同一后台任务通过`objc_getClassList`与`class_copyMethodList`只精确匹配
  `createRequestWithOptions:displayConfiguration:`一个selector，确定factory直接owner与ABI；不补查
  继承方法、不调用factory或任何process/transaction接口。
- schema 13成功标准：闭合request factory owner、workspace/display输入表面以及process identity、
  transaction、manager的构造/入口ABI。未闭合applicationContext实际值对象来源前，仍不进入功能写入。

### 2026-08-07 / 0.7.17 真机结果

- schema 13最终状态为`completed-with-entity-initializer-only`：捕获1次initializer和3组242/243复用
  事件，用户完成小窗打开/关闭且没有新增SpringBoard crash或Safe Mode。交互结束后的扫描运行在
  非主线程，耗时约348ms；初次拉取时遇到`finishing-background-method-list-enumeration`只是异步扫描
  尚未完成，随后同一报告正常终结，不是卡死。
- `createRequestWithOptions:displayConfiguration:`由`SBWorkspace`和`SBMainWorkspace`直接实现，
  ABI均为`@32@0:8Q16@24`。`SBMainWorkspace`还提供`sharedInstanceIfExists`、
  `createRequestWithOptions:`、`requestTransitionWithOptions:displayConfiguration:builder:`、
  `executeTransitionRequest:`和`transactionForTransitionRequest:`，系统owner层已经具备完整request入口。
- `SBWorkspaceTransitionRequest`直接继承`NSObject`并持有workspace、display configuration、
  display identity与applicationContext；`SBWorkspaceTransitionContext`是另一对象层，不得把两者合并。
- `RBSProcessIdentity +identityForEmbeddedApplicationIdentifier:` ABI为`@24@0:8@16`；
  `FBApplicationProcessLaunchTransaction -initWithProcessIdentity:executionContextProvider:` ABI为
  `@32@0:8@16@?24`。同时真机IMP镜像显示Crane、AppTool与Choicy等插件已改写process bootstrap/create
  路径。MeiFlow若手工进入`FBProcessManager`层，不仅重复系统owner职责，还会叠加未知插件顺序；
  后续路线固定为`SBMainWorkspace`原生request链。

### 2026-08-07 / 0.7.18-1+debug

- 保留0.7.12以来已真机稳定的60秒owner/initializer/242/243 observer；交互窗口内不增加主动调用。
- observer停止后在SpringBoard主线程进行一次单变量E3对象构造：严格核对
  `+[SBMainWorkspace sharedInstanceIfExists]`、`+[UIScreen mainScreen]`、
  `-[UIScreen displayConfiguration]`和
  `-[SBMainWorkspace createRequestWithOptions:displayConfiguration:]`的精确ABI，再以options=0创建一个
  request。调用前同步写入`running-main-thread-request-factory-only`，便于异常时确认最后阶段。
- request返回后只读取精确无参getter：workspace、display configuration、display identity、
  applicationContext和`isMainWorkspaceTransitionRequest`。报告仅记录类与匿名对象token，不记录地址、
  description或用户内容。
- 本版不提供builder，不调用`requestTransition...`、`executeTransitionRequest:`或
  `transactionForTransitionRequest:`；不创建process identity/launch transaction，不调用
  `FBProcessManager`、entity initializer、FrontBoard Scene factory，也不更新、激活或销毁Scene。
- schema 14首要判定是原生factory能否安全返回`SBWorkspaceTransitionRequest`，以及request是否自动持有
  workspace/display/applicationContext。若applicationContext仍为空，下一轮先还原builder block ABI与
  request填充职责，不能据此下沉到process启动链。

### 2026-08-07 / 0.7.18 真机结果

- schema 14最终状态为`completed-request-factory-only`，用户确认无Safe Mode，设备侧没有本轮新增
  SpringBoard crash。request factory在SpringBoard主线程约0.193ms完成。
- factory返回`SBMainWorkspaceTransitionRequest`；request.workspace与factory receiver是同一
  `SBMainWorkspace`，request.displayConfiguration与输入是同一`FBSDisplayConfiguration`，
  displayIdentity与main-display owner观察值一致，`isMainWorkspaceTransitionRequest=true`。
- `applicationContext`自动填充为`SBWorkspaceApplicationSceneTransitionContext`；五个request getter ABI
  均与预期精确匹配。factory调用期间没有执行transition、启动process、调用entity initializer或写Scene。
- TrollOpen arm64e静态引用只有`createRequestWithOptions:`、
  `createRequestWithOptions:displayConfiguration:`和`applicationContext`；没有
  `requestTransition...`、`executeTransitionRequest:`、`transactionForTransitionRequest:`、
  application activation factory或`modifyApplicationContext:`引用。因此0.7.18计划中的“若context为空
  再研究builder”分支不再适用；request在参考链里的已证实职责是applicationContext工厂。

### 2026-08-07 / 0.7.19-1+debug

- schema 15不安装TrollOpen 242/243、owner、initializer、process、UIApplication或Scene factory观察Hook。
  设置按钮只建立generation与60秒延迟；该延迟用于让Settings稳定进入后台，不要求或允许TrollOpen交互。
- 延迟结束后先创建0.7.18已确认的request/applicationContext，再同时验证：Settings仍为同一个legacy
  后台Scene、main-display manager/display identity与request一致、external handles中没有微信Scene。
- 只有全部门禁通过且私有方法ABI精确匹配，才按0.7.8已确认四实参构造
  `SBDeviceApplicationSceneEntity`。要求返回`SBDeviceApplicationSceneHandle`且`sceneIfExists=nil`；否则在
  helper前终止。
- helper调用前同步落盘；随后只调用一次handle上的
  `_createApplicationSceneTransitionContextFromContext:entity:`，读取返回context、`actions`和helper后的
  `sceneIfExists`。成功标准是context非nil且helper未创建Scene。
- 本版不调用`addActions:`、`_createParametersFromTransitionContext:entity:`、
  `_createProcessExecutionContextFromContext:entity:`、`FBProcessManager launchProcessWithContext:`，也不执行
  workspace request、不创建launch transaction、不调用FrontBoard Scene factory。
- 修正报告分类：process-launch Hook的“disabled”是安全策略，不再作为`hook-install-failed`条件；schema 15
  使用`observationStatus=passive-observer-disabled-for-schema15`明确表达未安装观察Hook。

### 2026-08-07 / 0.7.19 真机结果

- schema 15最终状态为`completed-prelaunch-transition-context-helper-only`，用户确认无Safe Mode；采集时间
  附近未发现新增SpringBoard crash报告。observer、initializer和所有系统Hook均未安装。
- Settings后台门成立（legacy=true、foreground=false），external handles共2个且没有微信Scene；request、
  display identity、main-display manager和四实参entity/handle对象身份全部匹配。
- `_createApplicationSceneTransitionContextFromContext:entity:`精确ABI为`@32@0:8@16@24`，返回
  `UIApplicationSceneTransitionContext`。首个helper调用前后同一
  `SBDeviceApplicationSceneHandle.sceneIfExists`均为nil，证明它自身不创建Scene。
- 返回context的`actions`为nil。TrollOpen静态指令确实随后读取`actions`并调用entity的`addActions:`，
  但当前E3输入下没有actions可转移；不能伪造非空actions，也没有必要把`addActions:nil`当成有信息增量。
- request factory、entity initializer和首个helper在同一主线程探针内约6.03ms完成；未执行request、未调用
  parameters/process helper、process manager或FrontBoard Scene factory。

### 2026-08-07 / 0.7.20-1+debug

- schema 16继续不安装任何观察Hook，并保留60秒Settings后台门、微信冷态门、精确ABI与对象身份门禁。
- 重放schema 15已确认链后，只有context非nil、handle仍无Scene且`actions=nil`时才继续；actions非nil会以
  `nonempty-transition-actions-require-separate-transfer-validation`停止，不调用`addActions:`或第二个helper。
- nil-actions路径明确记录`entityAddActionsDecision=skipped-because-transition-actions-nil`，随后只新增一次
  `_createParametersFromTransitionContext:entity:`调用，接收者仍是同一
  `SBDeviceApplicationSceneHandle`，两个实参仍是request的applicationContext与同一entity。
- parameters helper调用前同步落盘；调用后只记录返回对象类/匿名token和同一handle的`sceneIfExists`。
  成功标准是返回对象非nil且未创建Scene。
- 本版继续禁止`addActions:`、`_createProcessExecutionContextFromContext:entity:`、launch transaction、
  `FBProcessManager launchProcessWithContext:`、workspace request执行及任何FrontBoard Scene写入。

### 2026-08-07 / 0.7.20 真机结果

- schema 16最终状态为`completed-transition-parameters-helper-only`，用户确认无Safe Mode；采集时间附近
  未发现新增SpringBoard crash。全部观察Hook仍为false。
- Settings后台门与微信冷态门再次成立；actions仍为nil，报告明确记录
  `entityAddActionsDecision=skipped-because-transition-actions-nil`。
- `_createParametersFromTransitionContext:entity:`精确ABI为`@32@0:8@16@24`，返回
  `FBSMutableSceneParameters`。调用前后同一`SBDeviceApplicationSceneHandle.sceneIfExists`均为nil，
  证明parameters helper只构造参数对象，不会自行创建Scene。
- request/entity/context/parameters整段主线程探针约20.48ms；未调用`addActions:`、process helper、
  process manager、launch transaction或Scene工厂。

### 2026-08-07 / 0.7.21-1+debug

- schema 17继续不安装任何观察Hook，并重放schema 14–16已确认的request、entity、context与parameters
  对象链。只有全部对象非nil、actions仍为空且handle始终无Scene时才进入新增调用。
- TrollOpen provider block静态指令在`+0x105588`从block捕获区读取同一applicationContext/entity，调用
  `_createProcessExecutionContextFromContext:entity:`；随后才从另一捕获槽读取`FBProcessManager`并调用
  `launchProcessWithContext:`。两步可独立隔离。
- 本版只调用同一`SBDeviceApplicationSceneHandle`上的process-execution-context helper，精确ABI必须为
  `@32@0:8@16@24`。调用前同步落盘，调用后只记录返回对象类/匿名token和`sceneIfExists`。
- 成功标准是process execution context非nil且helper未创建Scene。`callsProcessLaunch`固定为false；不获取
  `FBProcessManager`，不创建process identity/provider block/launch transaction，不调用`launchProcess...`
  或`begin`，也不执行workspace request或FrontBoard Scene写入。

### 2026-08-07 / 0.7.21 真机结果

- schema 17最终状态为`completed-process-execution-context-helper-only`，用户确认无Safe Mode；采集时间
  附近没有新增SpringBoard crash，所有观察Hook仍为false。
- `_createProcessExecutionContextFromContext:entity:`精确ABI为`@32@0:8@16@24`，返回
  `FBMutableProcessExecutionContext`。调用前后同一handle仍无Scene，证明第三个helper没有隐式Scene创建。
- request/entity/context/parameters/process-context整段主线程探针约21.99ms；`callsProcessLaunch=false`且
  没有Scene，未获取`FBProcessManager`，未构造transaction或调用Scene工厂。微信后台process状态未单独
  采集，因此不能把这些字段外推为“绝对没有隐式进程活动”。
- 三个helper至此均闭合为“对象工厂”：`UIApplicationSceneTransitionContext`、
  `FBSMutableSceneParameters`和`FBMutableProcessExecutionContext`。任何一个对象非nil都不能替代系统消费证据。

### 2026-08-07 / 0.7.22-1+debug

- schema 18继续不安装任何观察Hook，并重放schema 14–17全部已确认对象链。只有process execution context
  非nil、actions为空且handle始终无Scene时才进入新增调用。
- 本版只调用`+[RBSProcessIdentity identityForEmbeddedApplicationIdentifier:]`，精确ABI必须为
  `@24@0:8@16`，输入固定为`com.tencent.xin`。返回对象必须属于`RBSProcessIdentity`类族。
- identity factory调用前同步落盘；调用后只记录对象类/匿名token和同一handle的`sceneIfExists`。
  成功标准是identity非nil、类型匹配且没有Scene。
- 不构造或复制execution-context provider block，不初始化`FBApplicationProcessLaunchTransaction`，不获取
  `FBProcessManager`，不调用`launchProcessWithContext:`或`begin`，不执行workspace request或写Scene。

### 2026-08-07 / 0.7.22 真机结果

- schema 18最终状态为`completed-process-identity-factory-only`，用户确认无Safe Mode；采集时间附近没有
  新增SpringBoard crash，所有观察Hook仍为false。
- `+[RBSProcessIdentity identityForEmbeddedApplicationIdentifier:]`精确ABI为`@24@0:8@16`，输入为
  `com.tencent.xin`，返回`RBSEmbeddedAppProcessIdentity`且属于`RBSProcessIdentity`类族。
- 调用前后同一`SBDeviceApplicationSceneHandle.sceneIfExists`均为nil，整段主线程探针约22.91ms；
  `callsProcessLaunch=false`。这里仅证明MeiFlow没有调用显式launch且没有Scene，后台process状态未单独采集。

### 2026-08-07 / 0.7.23-1+debug

- schema 19继续不安装任何观察Hook，并重放schema 14–18全部已确认对象链。只有identity类型匹配、actions
  为空且handle始终无Scene时才进入新增调用。
- 新增一个无参数对象返回block，静态声明签名为`@8@?0`。这是非启动哨兵provider：若initializer意外
  调用它，只增加内存计数并返回nil，不获取process manager，也不构造process execution context。
- 只调用一次`-[FBApplicationProcessLaunchTransaction initWithProcessIdentity:executionContextProvider:]`；
  精确ABI必须为`@32@0:8@16@?24`，第一个实参复用schema 18的identity，第二个实参是哨兵block。
- initializer调用前同步落盘。成功标准是transaction对象类型匹配、provider调用次数为0且同一handle仍
  无Scene。无论结果如何，本版都不调用`begin`、不获取`FBProcessManager`、不调用
  `launchProcessWithContext:`，也不执行workspace request或FrontBoard Scene写入。

### 2026-08-07 / 0.7.23 真机结果

- schema 19最终状态为`completed-launch-transaction-initializer-only`，用户确认无Safe Mode。
- initializer精确ABI为`@32@0:8@16@?24`，返回`FBApplicationProcessLaunchTransaction`；provider对象为
  `__NSMallocBlock__`，initializer阶段调用次数为0，同一handle仍无Scene。
- request/entity/context/parameters/process-context/identity/transaction整段主线程探针约24.35ms；
  `callsTransactionBegin=false`、`callsProcessLaunch=false`。initializer只复制/持有provider，不执行它。
- 重新静态核对TrollOpen arm64e `+0x105588`：block把捕获的applicationContext/entity交给第三个helper，
  随后把返回context传给捕获的`FBProcessManager`并调用`launchProcessWithContext:`。该方法真机运行时编码
  为特殊的`Vv24@0:8@16`，因此不能把它按普通对象返回函数猜测调用。

### 2026-08-07 / 0.7.24-1+debug

- schema 20继续不安装任何观察Hook，并重放schema 14–19全部已确认对象链。只有transaction成立、provider
  0次调用且handle仍无Scene时才进入新增只读边界。
- 先核对`FBProcessManager +sharedInstanceIfExists`、`+sharedInstance`与`-processForIdentity:`的精确ABI；
  调用前同步落盘。先调用ifExists，若为nil立即停止，不调用可能创建singleton的`sharedInstance`。
- ifExists非nil时才调用`sharedInstance`并要求同一对象，再以schema 18 identity调用`processForIdentity:`。
  成功标准是manager类型/对象同一性成立、目标process为nil且handle仍无Scene。
- 本版只读记录`launchProcessWithContext:`运行时编码但不调用它；不调用transaction `begin`、不执行
  workspace request，也不创建、更新、激活或销毁Scene。

### 2026-08-07 / 0.7.24 真机结果

- 只接受`packageVersion=0.7.24`、`reportSchemaVersion=20`的最新报告；用户误点的0.7.23采集不参与本轮
  结论。schema 20最终状态为`completed-process-manager-owner-state-read-only`，用户确认无Safe Mode。
- `sharedInstanceIfExists`与`sharedInstance`均返回同一个`FBProcessManager`；三个只读ABI全部匹配。
  `processForIdentity:`输入schema 18 identity后返回nil，微信确实处于本轮要求的冷态。
- 同一handle仍无Scene，整段主线程探针约26.50ms；`callsProcessLaunch=false`、
  `callsTransactionBegin=false`。process manager owner/state只读合同至此闭合。

### 2026-08-07 / 0.7.25-1+debug

- schema 21继续不安装观察Hook，并重放schema 14–20已确认链。只有manager singleton同一、target process
  为nil且handle始终无Scene时才进入新增只读代码面。
- 对`FBProcessManager launchProcessWithContext:`、`FBApplicationProcessLaunchTransaction _begin`和
  `_queue_launchProcess:`三个明确Method读取当前IMP；ptrauth strip后先用`vm_region_64`确认可读区间，
  分别最多复制1024、768、1024字节，以base64写入诊断报告并记录镜像偏移。
- 本版不调用上述selector，不替换方法、不做全类扫描，不执行launch/`begin`、workspace request或Scene
  写入。采集结果用于还原特殊`Vv24@0:8@16`方法的真实返回和transaction消费provider的顺序。

### 2026-08-07 / 0.7.25 真机结果

- 只接受`packageVersion=0.7.25`、`reportSchemaVersion=21`的报告。最终状态为
  `completed-launch-owner-code-surface-read-only`，用户确认无Safe Mode。
- 三个代码面全部采集成功：manager launch 1024字节、transaction `_begin` 768字节、
  `_queue_launchProcess:` 1024字节，均来自FrontBoard可读执行区。
- Objective-C编码`Vv24@0:8@16`中的首个`V`是`oneway`限定符，实际返回类型仍为`void`，调用签名应为
  `void(id, SEL, id)`。此前把它称为“特殊未知返回”需要纠正。
- `_begin`首个函数边界在约0x130前结束；紧接的代码与单独采集的`_queue_launchProcess:`一致。
  两者读取transaction内部ivar、执行状态分支并包含错误断言路径，证明它们是系统transaction状态机，
  不是MeiFlow应直接调用的首个写入口。
- `FBProcessManager launchProcessWithContext:`自身建立异步工作并以void返回，符合TrollOpen静态链中
  “process execution context -> manager owner”的调用顺序。因此首个写实验上移到manager，不下沉到
  transaction initializer、`_begin`或`_queue_launchProcess:`。

### 2026-08-07 / 0.7.26-1+debug

- schema 22继续不安装任何观察Hook，并重放schema 14–21的全部门禁。Settings必须已进入后台，微信必须
  无现存Scene，manager两个singleton getter必须对象同一，`processForIdentity:`必须为nil。
- `launchProcessWithContext:` ABI必须精确为`Vv24@0:8@16`，IMP非空，process execution context必须来自
  已确认的`SBApplicationSceneHandle` helper。调用前同步落盘，并以generation内布尔门确保最多调用一次。
- 唯一写动作是调用一次`FBProcessManager launchProcessWithContext:`。不直接调用transaction
  `_begin`/`_queue_launchProcess:`，不执行workspace transition request，不调用Scene factory，也不直接
  创建、更新、激活或销毁Scene。
- 调用正常返回后立即记录process/Scene快照；3秒后再只读调用`processForIdentity:`和同一handle的
  `sceneIfExists`。成功与异常状态分开落盘，最终镜像为
  `/var/mobile/MeiFlow-0.7.26-schema22-report.plist`。
- 本轮只回答manager launch能否注册冷态微信process、是否会连带产生Scene。即使process注册成功，仍不
  代表Scene ready、可见hosting或关闭责任已闭合。

### 2026-08-07 / 0.7.26 真机结果

- 只接受`packageVersion=0.7.26`、`reportSchemaVersion=22`。最终状态为
  `completed-process-manager-launch-process-registered-no-scene`，用户确认无Safe Mode且没有自动出现
  微信全屏或小窗界面。
- `launchCallCount=1`且正常返回；立即调用`processForIdentity:`仍为nil，3秒后返回真实
  `FBApplicationProcess`。这证明manager launch是异步进程注册入口，schema 22合同完成。
- 同一`SBDeviceApplicationSceneHandle.sceneIfExists`在立即和3秒后都为nil；没有transaction `begin`、
  request execute或直接Scene写入。必须纠正“process launch成功会自然创建Scene”的假设。
- 重新读取设备已安装`TrollOpenJB 1.3.7` arm64e切片：provider invoke在`+0x105588`构造process context，
  `+0x1055a8`调用`launchProcessWithContext:`后，`+0x1055b0`立即调用
  `objc_retainAutoreleasedReturnValue`。TrollOpen编译期把x0当对象，不能仅凭运行时`Vv`忽略该寄存器。

### 2026-08-07 / 0.7.27-1+debug

- schema 23重放schema 22的相同冷态门、同一process execution context和单次manager launch；不新增第二个
  写动作，不直接调用transaction私有方法、request执行或Scene工厂。
- 唯一变量是把IMP调用返回声明为整数宽度的原始寄存器值，捕获x0后不直接转换为Objective-C对象。
- x0只与本轮仍存活的application、applicationContext、transition context、launch transaction、
  display manager、process context、process identity、process manager、entity、handle和parameters做
  指针等同性比较。若非零且不匹配，报告`unmatched-nonnull`，禁止取class、retain/release或发selector。
- 调用后仍延迟3秒确认process注册和Scene状态。报告新增返回寄存器采集/分类完成字段，最终镜像为
  `/var/mobile/MeiFlow-0.7.27-schema23-report.plist`。
- 只有确认x0的nil/对象角色后，才设计真实execution-context provider；本版不调用transaction `begin`。

### 2026-08-07 / 0.7.27 真机结果

- 只接受`packageVersion=0.7.27`、`reportSchemaVersion=23`。最终状态为
  `completed-process-manager-launch-process-registered-no-scene`；用户确认无Safe Mode且没有自动出现
  微信全屏或小窗界面。
- 唯一一次manager launch正常返回；原始x0捕获成功且非空，但不匹配任何启动前仍存活的已知对象，分类为
  `unmatched-nonnull`。该值没有被解引用、retain/release或发送selector。
- launch立即完成时process仍为nil，3秒后`processForIdentity:`返回真实`FBApplicationProcess`；同一handle
  的Scene在立即和延迟验收中均为nil。schema 23再次确认进程注册与Scene创建是两个阶段。
- 由于process是异步注册，启动前对象集合无法回答x0是否就是尚未登记的process。下一轮只允许延迟地址
  等同性比较，不把未知地址提升为Objective-C对象操作。

### 2026-08-07 / 0.7.28-1+debug

- schema 24保持schema 23的全部冷态门、同一process execution context和唯一一次manager launch；不新增
  第二个写动作，不调用transaction私有方法、request执行或Scene工厂。
- 唯一变量是把原始x0整数地址传入既有3秒延迟验收，并与届时`processForIdentity:`返回的真实process以及
  同一handle的Scene做指针等同性比较，记录`launchReturnMatchesDelayedProcess`和
  `launchReturnMatchesDelayedScene`。
- 若匹配，只更新已知角色分类；无论是否匹配都禁止解引用x0、查询class、retain/release或发送selector。
  最终报告镜像为`/var/mobile/MeiFlow-0.7.28-schema24-report.plist`。
- 本轮只回答TrollOpen调用端x0与异步注册process是否同一；它不证明provider已闭合，也不授权调用
  transaction `begin`或进入Scene写链。

### 2026-08-07 / 0.7.28 真机结果

- 只接受`packageVersion=0.7.28`、`reportSchemaVersion=24`。最终状态为
  `completed-process-manager-launch-process-registered-no-scene`；用户确认无Safe Mode且没有自动出现微信界面。
- `launchReturnMatchesDelayedProcess=false`、`launchReturnMatchesDelayedScene=false`；原始x0仍为
  `unmatched-nonnull`。3秒后真实`FBApplicationProcess`注册，Scene仍为nil。
- 因此必须纠正“x0只是尚未登记的目标process”这一假设。该值可能是FrontBoard瞬时内部对象或void实现
  残留，在取得真实class/owner合同前禁止解引用、retain或作为provider结果复用。
- 重新展开TrollOpen provider arm64e控制流发现两条混淆分支：一条在manager调用后retain并丢弃x0；另一条
  retain后存入返回槽。FrontBoard `_begin`则会调用provider并把返回值写入transaction ivar，下一轮先解析
  该ivar合同，不直接调用provider或transaction。

### 2026-08-07 / 0.7.29-1+debug

- schema 25保持Settings后台、微信无Scene、未开始transaction和process manager只读冷态门，但删除本轮
  manager launch动作；`callsProcessLaunch=false`、`callsTransactionBegin=false`。
- 只读取`FBApplicationProcessLaunchTransaction`及父类的直接ivar表，并解析`_begin`前0xd4字节中的五组
  ADRP+LDRSW：入口两个对象、execution-context provider、provider返回存储和后续存储。
- 每个32位ivar offset通过`vm_read_overwrite`从当前任务只读取得，再按绝对offset对应真实ivar名称、owner
  class和类型；五项必须全部匹配，否则报告partial并停止。禁止全类扫描和未知对象解引用。
- 最终镜像为`/var/mobile/MeiFlow-0.7.29-schema25-report.plist`。本轮只回答provider与provider-return的
  transaction存储语义，不调用provider、transaction `_begin`、workspace request或Scene工厂。

### 2026-08-07 / 0.7.29 真机结果

- 只接受`packageVersion=0.7.29`、`reportSchemaVersion=25`。最终状态为
  `completed-transaction-begin-provider-return-storage-contract-no-launch`；用户确认无Safe Mode且没有自动
  出现微信界面，`callsProcessLaunch=false`、`callsTransactionBegin=false`。
- 五个ADRP+LDRSW引用全部解析：`_processManager` offset 152、`_identity` 160、
  `_executionContextProvider` 176、`_executionContext` 192、`_deathTransaction` 184。
- provider返回目标字段`_executionContext`的静态类型是`FBProcessExecutionContext`；`_process`位于168，
  是后续`_queue_launchProcess:`由manager生成的独立对象。必须纠正provider应返回process的假设。
- `_queue_launchProcess:`静态流还确认它优先读取execution context，缺失时才再次调用provider，随后由
  process manager消费identity/context，最后清空context和provider。

### 2026-08-07 / 0.7.30-1+debug

- schema 26重放全部冷态门和schema 25五项ivar合同后，只执行一次已验收的manager launch；仍不调用
  provider、transaction begin、workspace request或Scene工厂。
- manager返回x0先做data-pointer ptrauth strip，再以`vm_region_64`验证单个word可读；只通过
  `vm_read_overwrite`取得ISA，并读取libobjc导出的class/magic mask解码。
- 解码class只与四个有限候选比较：`FBProcessExecutionContext`、`FBMutableProcessExecutionContext`、
  `FBProcess`、`FBApplicationProcess`。全程记录`callsObjectGetClass=false`、`callsRetainOrRelease=false`、
  `callsSelector=false`；未知或不可读地址只报告失败。
- 3秒后仍只读验收process/Scene。最终镜像为`/var/mobile/MeiFlow-0.7.30-schema26-report.plist`；本轮只回答
  manager x0是否满足transaction的execution-context provider返回类型合同。

### 2026-08-07 / 0.7.30 真机结果

- 只接受`packageVersion=0.7.30`、`reportSchemaVersion=26`。最终状态为
  `completed-process-manager-launch-process-registered-no-scene`；用户确认无Safe Mode且没有自动出现微信界面。
- `launchReturnMemoryClassification.success=true`：对象区域与ISA word可读，libobjc class/magic mask全部读取
  成功，nonpointer-ISA magic匹配；有限候选中只命中`FBProcessExecutionContext`，不命中
  `FBMutableProcessExecutionContext`、`FBProcess`或`FBApplicationProcess`。
- x0不等于启动前任何已知对象，3秒后也不等于注册的`FBApplicationProcess`；这不是矛盾，而是manager把
  mutable输入转换为新的base execution context并作为TrollOpen provider结果交给transaction。
- process延迟注册而同一handle仍无Scene，再次证明manager launch只闭合进程层；创建Scene仍需
  `FBApplicationProcessLaunchTransaction`的公共owner状态机。

### 2026-08-07 / 0.7.31-1+debug

- schema 27保留Settings后台、微信无现存process/Scene、initializer ABI、schema 25五项ivar和schema 26
  execution-context返回类门禁。任何一项不匹配均在写链前停止。
- provider精确复刻TrollOpen已证实的无参序列：同一`SBDeviceApplicationSceneHandle`调用
  `_createProcessExecutionContextFromContext:entity:`，再由同一`FBProcessManager`调用一次
  `launchProcessWithContext:`；只有x0再次通过有限ISA类合同后才桥接为`FBProcessExecutionContext`返回。
- 对已初始化的`FBApplicationProcessLaunchTransaction`只调用一次继承的公共`begin`；禁止直接调用私有
  `_begin`或`_queue_launchProcess:`，也不安装0.7.11式二次Hook。调用前同步落盘，异常路径同步保存。
- 不执行workspace request，不直接调用FrontBoard Scene factory。公共transaction状态机属于本轮唯一新增
  owner写动作，可能真正启动微信并创建Scene；5秒后验收process、同一handle Scene及transaction存活对象。
- 最终镜像为`/var/mobile/MeiFlow-0.7.31-schema27-report.plist`。根`captureSuccess`要求公共begin正常返回、
  provider恰好调用一次、manager返回类合同成立、process注册且Scene出现；若仅process出现则记录部分进展。

### 2026-08-07 / 0.7.31 真机结果与方向纠正

- schema 27完整命中公共`begin`、provider一次调用、manager一次launch及
  `FBProcessExecutionContext`返回类合同；5秒后微信已注册为`FBApplicationProcess`，同一handle仍无Scene。
  用户确认无Safe Mode、无自动微信界面。
- 这闭合了process launch transaction owner层，同时否定“该transaction会自动创建Scene”。缺失层必须
  回到TrollOpen独立Scene factory/transaction链，不能继续在provider或process manager上叠加动作。
- 重新解码TrollOpen arm64e selector/classref：它先为process launch transaction调用
  `setCompletionBlock:`，并在另一路径构造全新`FBSMutableSceneDefinition`：identity来自handle
  `sceneIdentifier`，client identity来自微信process identity，specification来自
  `UIApplicationSceneSpecification`；随后调用`FBSceneManager createSceneWithDefinition:initialParameters:`。
- 因此纠正0.7.1护栏：永久禁止的是复制Settings definition/parameters并换UUID的错误输入，不是把所有
  Scene factory调用一概视为同一路径。正确输入仍必须从单次未begin事务实验开始，不能直接跳到可见小窗。

### 2026-08-07 / 0.7.32-1+debug

- schema 28重放Settings后台、微信无现存Scene、entity/handle、transition parameters及process identity
  合同，但不再构造或begin process launch transaction，也不调用`FBProcessManager`。
- 精确核对`sceneIdentifier`、`definition`、`identityForIdentifier:`、
  `identityForProcessIdentity:`、`specification`、三个setter、`FBSceneManager sharedInstance`和
  `createSceneWithDefinition:initialParameters:` ABI；任一不匹配即在factory前停止。
- setter后通过definition三个getter核对对象同一性。同步落盘checkpoint后，只允许一次Scene factory调用；
  返回对象只记录真实类、有限transaction类族、`begin`与`setCompletionBlock:` ABI。
- 本轮不调用返回transaction的`begin`，不设置completion block，不调用`setPendingSceneTransaction:`，不
  启动微信process、不创建窗口。返回事务保留5秒并确认同一handle仍无Scene。
- 最终镜像为`/var/mobile/MeiFlow-0.7.32-schema28-report.plist`。schema 28成功后，下一版才可设计
  process completion与Scene transaction begin之间的真实owner交接；不得猜测pending receiver。

### 2026-08-07 / 0.7.32 真机结果

- 只接受preferences中的`packageVersion=0.7.32`、`reportSchemaVersion=28`；镜像文件未生成是因为最终状态
  为`completed-scene-factory-probe-failed-before-observation`，有效报告已从preferences严格提取。
- Settings后台门、微信无Scene门、Definition三字段setter/getter对象同一性及所有factory ABI全部通过。
  `sceneIdentifier`是新的微信UUID Scene ID；definition/client identity/specification对象类均正确。
- `callsFrontBoardSceneFactory=true`、调用次数1、`sceneFactoryReturnedNormally=true`，但返回对象为nil；
  没有事务、没有Scene、没有process launch/transaction begin。用户确认无Safe Mode、无自动微信界面。
- 因此0.7.1式错误Definition已排除，当前缺口转为factory initial parameters。TrollOpen直接调用图显示helper
  parameters之后存在`mutableCopy`，并在factory前以`UIScreen.mainScreen.bounds`调用`setFrame:`。

### 2026-08-07 / 0.7.33-1+debug

- schema 29保持0.7.32全部门禁、Definition和单次factory合同，只新增parameters单变量：对helper返回对象
  调用`mutableCopy`，确认仍属于`FBSMutableSceneParameters`类族。
- 精确核对`UIScreen +mainScreen`、`-bounds`以及parameters `-frame`/`-setFrame:` ABI；以本机
  `@encode(CGRect)`生成getter/setter期望编码，任一不匹配即在frame写入和factory前停止。
- 将mutable parameters frame设置为main-screen bounds并回读`CGRectEqualToRect`确认，随后才调用一次factory。
  不加入静态归属尚未闭合的`setDisplayConfiguration:`，继续不安装completion、不设置pending、不begin、
  不启动process或显示窗口。
- 最终镜像为`/var/mobile/MeiFlow-0.7.33-schema29-report.plist`。若factory仍返回nil，下一轮依据报告与静态
  控制流继续定位display configuration/settings归属；不得一次加入多个字段。

### 2026-08-07 / 0.7.33 真机结果

- 只接受preferences中的`packageVersion=0.7.33`、`reportSchemaVersion=29`。用户确认无Safe Mode、无自动
  微信界面；有效报告从preferences提取，镜像文件未生成不影响判定。
- Settings后台门、微信无Scene门及既有entity/helper/process identity链通过，但
  `FBSMutableSceneParameters.frame/setFrame:`均为`unavailable`，`sceneFactoryEntryTypeContractsMatched=false`。
- 探针以`scene-factory-entry-abi-mismatch`在definition/factory前停止：`callsFrontBoardSceneFactory=false`、
  `modifiesScene=false`、无process launch或transaction begin。因此本轮不是“factory再次返回nil”。
- 根因是把混淆方法内相邻的`mutableCopy`与`setFrame:`错误归给同一parameters接收者。结合更早的`settings`
  getter、settings副本寄存器及后续`setSettings:`，真实结构更可能是frame属于mutable settings。

### 2026-08-07 / 0.7.34-1+debug

- schema 30保留全部后台/冷态门、正确Definition与单次未begin factory合同，纠正参数层级为
  `parameters mutableCopy -> settings -> settings mutableCopy -> setFrame: -> parameters setSettings:`。
- 先精确核对parameters的`settings/setSettings:` ABI；取得settings后再核对其`mutableCopy`及实际mutable
  subclass的`frame/setFrame:` CGRect ABI。所有探测只限这些已知selector，不枚举全类方法。
- 只修改本地mutable settings副本，以`UIScreen.mainScreen.bounds`写入并回读；装回parameters后再次读取
  assigned settings frame。两个frame都与bounds一致才允许调用一次Scene factory。
- 仍不安装系统方法Hook、不启动微信process、不设置completion/pending、不begin事务、不显示窗口。最终报告
  为`packageVersion=0.7.34`、`reportSchemaVersion=30`，镜像路径
  `/var/mobile/MeiFlow-0.7.34-schema30-report.plist`。

### 2026-08-07 / 0.7.34 真机结果

- 只接受preferences中的`packageVersion=0.7.34`、`reportSchemaVersion=30`。用户确认无Safe Mode、无自动
  微信界面；有效报告从preferences提取。
- `parameters.settings`为`UIApplicationSceneSettings`，副本为`UIMutableApplicationSceneSettings`；
  `frame/setFrame:` CGRect ABI全部匹配，副本与装回parameters后的frame均为`{{0,0},{393,852}}`。
- `sceneParametersSettingsFrameContractComplete=true`，Definition合同仍通过；factory调用1次、正常返回，
  但结果仍为nil，无Scene、无process launch或transaction begin。
- 静态回溯纠正0.7.34并非TrollOpen精确API：`0x101528`是`updateSettingsWithBlock:`的block invoke，x1为
  mutable settings；block还会把`UIScreen.displayConfiguration`通过`setDisplayConfiguration:`写入。

### 2026-08-07 / 0.7.35-1+debug

- schema 31保留全部后台/冷态门、正确Definition、parameters mutableCopy及单次未begin factory合同。
- parameters必须实现精确ABI `updateSettingsWithBlock: = v24@0:8@?16`；block必须同步、主线程且只调用一次。
- block仅核对并调用mutable settings的`setDisplayConfiguration:`与`setFrame:`，数据分别来自
  `UIScreen.mainScreen.displayConfiguration`和`bounds`；同时通过getter回读对象同一性和CGRect。
- update返回后，再从parameters读取最终settings，重复核对display configuration对象同一与frame；所有合同
  通过后才允许一次factory。仍不安装Hook、不启动process、不设置completion/pending、不begin事务。
- 最终报告为`packageVersion=0.7.35`、`reportSchemaVersion=31`，镜像路径
  `/var/mobile/MeiFlow-0.7.35-schema31-report.plist`。

### 2026-08-07 / 0.7.35 真机结果

- 只接受preferences中的`packageVersion=0.7.35`、`reportSchemaVersion=31`。用户确认无Safe Mode、无自动
  微信界面；有效报告从preferences严格提取。
- 后台/冷态门、entity/helper/process identity链通过；`updateSettingsWithBlock:`同步在主线程调用block一次，
  mutable settings真实类为`UIMutableApplicationSceneSettings`。
- frame getter/setter ABI匹配，但display configuration getter/setter实际编码分别带
  `FBSDisplayConfiguration`返回值/实参类名。0.7.35只接受裸`@`，因此以
  `settings-update-block-entry-abi-mismatch`在Definition和factory前安全停止。
- `callsFrontBoardSceneFactory=false`、`modifiesScene=false`、无process launch或transaction begin。问题属于
  Objective-C typed-object encoding门禁过严，不否定`updateSettingsWithBlock:`方向。

### 2026-08-07 / 0.7.36-1+debug

- schema 32保留0.7.35全部后台/冷态、调用次数、主线程、frame、对象同一性、Definition及单次factory门禁。
- 只对`displayConfiguration`与`setDisplayConfiguration:`接受两组精确编码：裸对象ABI，或schema 31真机确认的
  `FBSDisplayConfiguration`类限定对象ABI；不做全局编码归一化，不放宽其他方法。
- 所有settings写入和两次回读通过后才允许一次Scene factory；仍不安装Hook、不启动process、不设置
  completion/pending、不begin事务。
- 最终报告为`packageVersion=0.7.36`、`reportSchemaVersion=32`，镜像路径
  `/var/mobile/MeiFlow-0.7.36-schema32-report.plist`。

### 2026-08-07 / 0.7.36 真机结果与owner链纠正

- schema 32完整命中后台/冷态门；`updateSettingsWithBlock:`同步、主线程、一次调用，display configuration与
  frame在block和最终settings两次回读均一致，Definition三字段合同完整。
- Scene factory只调用一次并正常返回nil；没有立即Scene、process launch或transaction begin，用户确认无自动
  微信界面。factory nil提升为已观察中间态，不再作为输入失败或“缺少更多settings字段”的证据。
- TrollOpen arm64e静态链确认process launch transaction先安装completion并begin；completion内构造
  `FBUpdateSceneTransaction initWithSceneDefinition:parameters:transitionContext:`，再安装completion并begin。
  后继owner因此是显式update transaction，而不是factory同步返回值。
- 第一次安装重载出现一次`PTSettingsClassStructure`路径堆损坏Safe Mode；当时schema 32未启动且栈中没有MeiFlow
  Scene帧。重装后的第二次重载和完整采集未复现。当前按“非稳定启动环境信号、待后续重载监控”保留，不归因
  Scene factory，也不宣称已彻底排除。

### 2026-08-07 / 0.7.37-1+debug

- schema 33保持schema 32全部后台/冷态、settings、Definition与单次factory门禁，不新增process或Scene写动作。
- factory正常返回nil后，仅以`objc_lookUpClass`和定向runtime查询读取`FBUpdateSceneTransaction`的
  `initWithSceneDefinition:parameters:transitionContext:`、`begin`、`setCompletionBlock:`真实ABI及类层级ivar表。
- 明确记录`initializerInvoked=false`、`completionBlockInstalled=false`、`beginInvoked=false`；不alloc/init
  transaction，不启动微信process，不执行process launch completion，也不创建窗口。
- 最终报告为`packageVersion=0.7.37`、`reportSchemaVersion=33`，镜像路径
  `/var/mobile/MeiFlow-0.7.37-schema33-report.plist`。只有runtime合同闭合后，下一版才可讨论在已验证process
  launch completion中构造但不begin update transaction的单变量实验。

### 2026-08-07 / 0.7.37 真机结果

- schema 33根`captureSuccess=true`，用户确认无Safe Mode、无自动微信界面，采集时间段没有新增SpringBoard
  crash。settings、Definition、factory nil中间态均再次稳定复现。
- `FBUpdateSceneTransaction`存在，initializer精确ABI为`@40@0:8@16@24@32`，公共`begin`为`v16@0:8`，
  `setCompletionBlock:`为`v24@0:8@?16`；真实ivar包含并区分`_definition/_parameters/_transitionContext`。
- 根status仍显示`completed-scene-factory-probe-failed-before-observation`与captureSuccess矛盾。原因是结束状态机仍
  只把factory同步返回transaction识别为pending；这是报告Bug，不影响嵌套合同，0.7.38一并修正。

### 2026-08-07 / 0.7.38-1+debug

- schema 34复用schema 32的factory输入和schema 27已真机通过的process launch transaction provider/begin链。
  factory nil后不提前初始化update transaction，而是给自建process transaction安装一次TrollOpen等价completion。
- completion捕获同一definition、同一mutable parameters与同一application scene transition context；只调用一次
  `FBUpdateSceneTransaction initWithSceneDefinition:parameters:transitionContext:`，随后通过三个真实ivar核对对象
  同一性，并确认initializer本身没有产生Scene。
- update transaction不安装completion、不调用`begin`；本轮唯一新增私有调用是其initializer。process transaction
  begin与manager launch属于schema 27已验证动作，因此微信process会启动，但正常情况下不会自动出现界面。
- completion异步报告使用合并写入，避免主线程begin返回后的旧probe覆盖completion字段。结束状态按process launch
  observation pending判定，不再沿用factory同步返回transaction的旧条件。
- 最终报告为`packageVersion=0.7.38`、`reportSchemaVersion=34`，镜像路径
  `/var/mobile/MeiFlow-0.7.38-schema34-report.plist`。

### 2026-08-07 / 0.7.38 真机结果与快照语义纠正

- 用户确认无Safe Mode、无自动微信界面，采集后没有新增SpringBoard crash。process launch transaction
  completion恰好一次且在主线程，provider/manager launch合同成立，5秒后微信process正常注册且Scene仍为空。
- `FBUpdateSceneTransaction` initializer正常返回且对象类型正确；没有给它设置completion、没有调用begin、
  initializer本身没有产生Scene。异步completion字段成功保留，MF-SW-036状态覆盖修复通过。
- `captureSuccess=false`唯一原因是`updateSceneTransactionStoredInputsMatch=false`。对象证据显示这不是坏参数：
  mutable definition/parameters分别变成新的不可变`FBSSceneDefinition/FBSSceneParameters`，transition context也
  被复制为同类新对象。initializer采用快照语义，原指针同一性门禁错误。

### 2026-08-07 / 0.7.39-1+debug

- schema 35保持0.7.38全部owner调用和update transaction“不安装completion、不begin”隔离边界，不新增写动作。
- initializer返回后同时保留输入与stored快照，核对definition的identity/clientIdentity/specification对象、
  parameters settings的displayConfiguration与frame、transition context的运行时类与actions。
- 当前设备已观测到三个stored对象均为新快照，因此明确要求对象不同、基类正确且上述稳定字段语义一致；继续记录
  指针同一性但不再把false当失败。
- 最终报告为`packageVersion=0.7.39`、`reportSchemaVersion=35`，镜像路径
  `/var/mobile/MeiFlow-0.7.39-schema35-report.plist`。只有快照合同完整后，下一版才讨论update transaction自己的
  completion和公共`begin`。

### 2026-08-07 / 0.7.39 真机结果

- schema 35根`captureSuccess=true`，用户确认无Safe Mode、无自动微信界面；采集时段没有新增SpringBoard
  crash，设备安装版本为`0.7.39-1+debug`。
- 三个stored对象都是与mutable输入不同的不可变快照，definition三字段、parameters settings的
  displayConfiguration/frame、transition context类/actions全部语义一致；frame两侧均为`393x852`。
- 0.7.38的指针同一性失败已确认为诊断标准错误而非initializer参数错误，MF-SW-037可以关闭。

### 2026-08-07 / 0.7.40-1+debug

- schema 36保持0.7.39全部后台/冷态、factory、process launch completion、update initializer与快照语义门禁。
- TrollOpen静态链确认同一update transaction receiver先安装nested completion，再调用公共`begin`；其
  `setPendingSceneTransaction:`属于第三方控制器自身强引用，不是FrontBoard参数。MeiFlow只使用自己的强引用，
  不调用TrollOpen类或方法。
- 快照合同全部通过后，安装一个只读取同一handle `sceneIfExists`并计数的completion，再对该transaction公共
  `begin`一次；分别在completion安装前、begin前和begin返回后同步持久化检查点。
- 本轮不创建presenter/窗口，不调用Scene activation/deactivation，不处理关闭或非空actions。最终报告为
  `packageVersion=0.7.40`、`reportSchemaVersion=36`，镜像路径
  `/var/mobile/MeiFlow-0.7.40-schema36-report.plist`。

### 2026-08-07 / 0.7.40 真机结果

- schema 36根`captureSuccess=true`；用户确认无Safe Mode、无自动微信界面，采集时段没有新增SpringBoard
  crash，设备安装版本为`0.7.40-1+debug`。
- update completion安装成功、主线程恰好进入一次，公共begin正常返回。completion、begin返回后和5秒延迟
  观察均指向同一个`FBScene object-032`；同一个`FBUpdateSceneTransaction object-028`保持到延迟观察，微信
  `FBApplicationProcess object-033`同时注册。
- update transaction begin至此已证明是缺失的Scene创建触发；没有自动界面不是失败，而是本版刻意没有创建
  presenter/窗口。MF-SW-038可以关闭，下一边界转为“MeiFlow生成的Scene是否具备presentation manager合同”。

### 2026-08-07 / 0.7.41-1+debug

- schema 37完整保留0.7.40已验证owner写链，不增加新的Scene写动作。
- update completion拿到微信Scene后，只读`identifier/_isLegacy/settings/clientSettings/parameters/clientProcess/
  layerManager.layers/uiPresentationManager`，并用`FBSceneManager sceneWithIdentifier:`反查对象身份。
- presentation manager必须为`UIScenePresentationManager`或其子类，且
  `createPresenterWithIdentifier:` ABI精确为`@24@0:8@16`；明确记录`callsCreatePresenter=false`。
- 本轮不创建`_UIScenePresenter`、不调用modify/activate/presentationView、不创建窗口。最终报告为
  `packageVersion=0.7.41`、`reportSchemaVersion=37`，镜像路径
  `/var/mobile/MeiFlow-0.7.41-schema37-report.plist`。合同闭合后不再继续扩张诊断模块，而是把已验证owner链
  提取进`MFSceneSessionProviderIOS17`并接回现有coordinator/presenter生命周期。

### 2026-08-07 / 0.7.41 真机结果

- schema 37在update completion内取得微信`FBScene object-032`，identifier反查仍是同一对象；
  `_isLegacy=true`、`settings.isForeground=true`，`clientProcess=FBApplicationProcess`。
- `uiPresentationManager=UIScenePresentationManager`，`createPresenterWithIdentifier:` ABI精确为
  `@24@0:8@16`，`scenePresentationReadOnlyContractComplete=true`，且`callsCreatePresenter=false`。
- 5秒延迟观察时目标process与Scene已被系统回收，因此根status为
  `completed-transaction-begin-no-process-no-scene`、`captureSuccess=false`。这不是completion合同失败，而是
  本版没有创建presenter/窗口形成后续持有关系；用户确认无Safe Mode、无自动微信界面。

### 2026-08-07 / 0.7.42-1+debug

- 停止扩张`MFTrollOpenEntityInitializerObserver`。把schema 36/37已经主动验证的
  `SBMainWorkspace request -> application context -> entity/handle helpers -> RBSProcessIdentity ->
  FBProcessManager launch -> FBApplicationProcessLaunchTransaction completion -> FBUpdateSceneTransaction begin`
  主链迁入正式`MFSceneSessionProviderIOS17`。
- Scene只在update transaction completion中消费，并要求identifier前缀、`FBSceneManager`反查对象同一、
  `_isLegacy=true`。随后复用0.7.0和TrollOpen生命周期样本已验证的
  `uiPresentationManager -> createPresenter -> appearanceStyle=2 -> activate -> presentationView`。
- `MFHostedSceneSessionIOS17`在整个8秒测试期间强持有request、entity/handle、process identity、两个
  transaction及presenter；coordinator先detach Flyme外壳，session再执行`deactivate -> invalidate`，不调用
  direct Scene activation、destroy Scene或owner-less fallback。
- 功能报告升级schema 38，终态镜像路径为`/var/mobile/MeiFlow-0.7.42-schema38-report.plist`。本轮真机验收
  只判断Safe Mode、微信画面是否出现、全屏/小窗形态、8秒自动关闭及报告错误链；触摸和键盘不在本轮范围。

### 2026-08-07 / 0.7.42真机结果

- 首次在微信冷态执行成功：未进入Safe Mode，出现官方微信真实画面的小窗，并在约8秒后自动关闭。由此
  E3冷态创建、presenter展示和定时对称关闭的视觉链成立。
- 用户随后未从App Switcher清除微信便第二次点击测试；本次没有出现小窗。最终schema 38报告记录
  `status=open-failed`、`externalHandlesClass=__NSSetI`和现存微信Scene，并命中
  `The 0.7.42 functional test only enables the verified cold owner branch`。这是代码在
  `existingTargetSceneIdentifier`门上的预期拒绝，不是否定首轮视觉结果。
- 当前报告只保存一个终态，第二次失败会覆盖第一次成功报告。因此不能用现存plist回推首轮内部事件；
  下一版应按request identifier保留有界历史或独立报告，并把“热态复用现存handle/Scene”作为独立路径，
  不允许绕过owner门重新冷建第二个微信Scene。
- 0.7.42当前结论：冷态真实小窗最小目标达到；重复打开/热态复用尚未实现，E4稳定重复验收未完成。

### 2026-08-07 / 0.7.43-1+debug

- 冷态路径保持0.7.42字节级调用顺序和门禁不变。`externalApplicationSceneHandles`无微信Scene时才进入
  display identity、entity initializer、process launch和update Scene transaction。
- 新增热态复用：遍历完main-display owner的全部external handles，只允许一个Scene ID前缀匹配
  `sceneID:com.tencent.xin-`。要求handle为`SBDeviceApplicationSceneHandle`、`sceneIfExists` ABI为
  `@16@0:8`；随后复用统一的Scene ID/workspace反查/legacy/presenter验证和session关闭逻辑。
- 热态分支明确记录`callsEntityInitializer=false`、`callsProcessLaunch=false`、
  `callsUpdateSceneTransaction=false`。发现多个微信Scene时按ambiguous owner失败，不猜选、不重新冷建。
- 功能报告升级schema 39。最新状态继续写`SmallWindowFunctionalSessionReport`，每个终态同时按
  request ID追加到`SmallWindowFunctionalSessionReportHistory`，去重并限制最近6轮；从而第二次测试不再
  抹去第一轮的终态证据。
- 真机验收分两轮：先划掉微信验证冷态打开/8秒关闭；随后不划掉微信再次点击，验证热态打开/8秒关闭。
  两轮均需无Safe Mode，报告中分别出现`sceneAcquisitionMode=cold-create`和`hot-reuse`。

### 2026-08-07 / 0.7.43 真机结果

- 两轮都未出现Safe Mode，均创建`UIScenePresentationManager -> _UIScenePresenter ->
  _UIScenePresentationView`并约8秒关闭。冷态显示正常微信内容，热态窗口出现但内容黑屏。
- schema 39历史证明两轮使用完全相同的微信Scene identifier、Scene token和
  `SBDeviceApplicationSceneHandle` token；热态明确没有调用entity initializer、process launch或update
  Scene transaction。因此选错Scene、重复冷建、host bounds为空和presenter缺失均已排除。
- 黑屏边界收敛为：首次`deactivate -> invalidate`后系统owner仍保留Scene/handle，但第二个presenter没有
  恢复可显示内容surface。当前证据不足以判断是client process、Scene settings/lifecycle、layers还是更上层
  surface lease，禁止直接猜写入或再次调用已知危险的`FBScene activate/deactivate`。

### 2026-08-07 / 0.7.44-1+debug

- 冷/热owner选择、Scene写入、presenter创建和`deactivate -> invalidate`关闭顺序保持0.7.43不变。
- schema 40为每轮session保存只读目标生命周期快照：presenter创建前、激活后立即、0.5秒、2秒、关闭前、
  deactivate后和invalidate后。每个快照记录SBApplication、FBScene、settings/clientSettings、clientProcess、
  layerManager/layers及handle/manager对象同一性。
- 观察仅调用已存在的零参数getter，报告明确`callsSceneMutation=false`；不创建第二个Scene，不调用process
  launch、update transaction、direct Scene activation/destroy，也不引入TrollOpen私有控制器调用。
- 真机仍执行先冷态、后不清微信的热态两轮。通过schema 40同字段差分确定下一版唯一生命周期变量；本版不以
  热态黑屏消失为验收目标。

### 2026-08-07 / 0.7.44 真机结果

- 两轮均无Safe Mode并约8秒关闭；冷态为正常微信内容，热态仍为黑屏。
- 冷/热两轮的Scene identifier、Scene token、handle token、SBApplication token、client process token和PID
  完全相同。热态不是选错对象或新进程失败。
- 冷态presenter前为`contentState=2`、settings foreground、process foreground/visibility=2且1个level-zero
  layer；2秒后为2个layer。首次关闭同步阶段这些状态仍保持，随后系统异步后台化。
- 第二轮热态presenter前已经是`contentState=0`、settings backgrounded、process仍running但
  foreground=false/visibility=1、layer count=0；presenter激活后0.5秒、2秒直到关闭均不改变。MF-SW-041
  根因由“未知surface lease”收敛为“热态分支缺少presenter上游的existing-Scene前台客户端事务”。

### 2026-08-07 / 0.7.45-1+debug

- 冷态0.7.42 owner链保持不变。热态只有在唯一现存微信Scene、同一handle、legacy、同一运行中client process、
  `foreground=false/backgrounded=true`合同成立时才进入恢复事务。
- 从现有Scene复制settings，只调用精确ABI `setForeground:YES`；以完整Scene identifier、更新后settings和
  `+[FBSSceneTransitionContext transitionContext]`构造
  `FBUpdateSceneTransaction initWithSceneToUpdate:newSettings:transitionContext:`。该identifier调用形态已在
  0.6.0证明不会触发0.5.9的initializer断言。
- transaction completion后最多5秒等待同一Scene同时满足settings foreground、process running/foreground/
  visibility=2、contentState=2和layer count>0，才调用既有presenter函数；否则安全`open-failed`并保留状态。
- 不调用entity initializer/process launch/update-definition transaction，不创建第二个Scene，不调用
  0.6.1已触发Safe Mode的direct `FBScene activate/deactivate`，关闭链仍为presenter
  `deactivate -> invalidate`。

### 2026-08-07 / 0.7.45 真机结果

- 冷态正常微信内容并约8秒关闭；热态没有出现小窗；全程无Safe Mode。
- 热态identifier transaction约0.13秒完成。completion时同一client process为running/foreground、
  visibility=2，settings foreground/backgrounded=false，contentState从0升至1；证明transaction和前台客户端
  恢复有效，并非ABI失败或系统拒绝。
- 唯一未满足项是layer count仍为0。0.7.45把`contentState=2 + layer>0`作为创建presenter前置条件，等待五秒
  未创建展示租约；随后process变running=false/visibility=0、Scene失效。该门禁顺序与0.7.41“无presenter会被
  系统回收”的证据冲突，确认为新增MF-SW-042循环依赖。

### 2026-08-07 / 0.7.46-1+debug

- 不增加任何系统写动作，完整保留0.7.45 identifier foreground transaction与所有身份/ABI/后台门禁。
- readiness拆为两层：presenter前要求settings foreground、process running/foreground/visibility=2及
  contentState>=1；presenter后由现有立即、0.5秒、2秒快照观察contentState=2和layer恢复。
- transaction completion一旦达到前台客户端门，立即调用既有统一presenter函数；不再轮询等待尚未由展示
  租约促成的layer。若前台客户端门本身未达到，仍最多五秒安全失败。
- 本轮判断第二次小窗是否出现、内容正常或黑屏、8秒关闭和schema 42的presenter后layer变化；仍不验证触摸。

### 2026-08-07 / 0.7.46 真机结果

- 冷态与热态均无Safe Mode、均出现小窗并约8秒关闭；冷态内容正常，第二次热态为黑屏。
- schema 42两轮使用同一Scene identifier、Scene token、handle token、process token和PID。冷态Presenter前
  已是`contentState=2`、settings foreground、process foreground/visibility=2、layer count=1；0.5秒后仍
  有1层，2秒后为2层。
- 热态identifier transaction完成时同一Scene仅到`contentState=1`，process为running/foreground/
  visibility=2但layer count始终为0。Presenter立即创建后状态没有继续提升；0.5秒快照已变为Scene invalid、
  handle无法解析、process stopped/foreground=false/visibility=0，2秒及关闭前均未恢复。
- 因此MF-SW-042“先等layer再建Presenter”的循环虽已移除，但Presenter租约不能替代冷态entity/process
  Owner执行链。热态黑屏不是外壳、frame或PresentationView类型问题，新增MF-SW-043：冷态owner对象随首个
  session/provider释放，第二轮只有identifier settings事务，没有可持续的process执行Owner。

### 2026-08-07 / 0.7.47-1+debug

- `MFSmallWindowFunctionalTestController`改为长期持有同一个`MFSceneSessionProviderIOS17`，不再为每次点击
  新建provider。冷态Presenter成功后，provider保留精确的SBApplication、main-display manager、display
  identity、`SBDeviceApplicationSceneEntity`和`SBDeviceApplicationSceneHandle`租约。
- 热态仍先从main-display external handles选择唯一微信Scene，但新增严格租约门：Scene ID、SBApplication、
  manager、handle指针及`entity.sceneHandle`必须全部与首轮冷态相同。没有本provider冷态租约、外部TrollOpen
  Scene或任一对象变更都会`open-failed`；不重新调用entity initializer，不创建第二个Scene。
- 租约通过后，用新的`SBMainWorkspace` request/application context和同一entity/handle构造process execution
  context，重放已在冷态验证的公共`FBApplicationProcessLaunchTransaction`与
  `FBProcessManager launchProcessWithContext:`。completion后才进入0.7.45 identifier foreground transaction，
  随后按0.7.46前台客户端门创建Presenter。
- 新增`hot-owner-process-launch-ready/issued/completed`事件和process completion生命周期快照；功能报告升级
  schema 43，镜像路径为`/var/mobile/MeiFlow-0.7.47-schema43-report.plist`与history文件。
- 本轮仍不调用direct `FBScene activate/deactivate`、不destroy Scene、不执行update-definition transaction。
  真机验收仍为先划掉微信执行冷态，再不划掉微信执行热态；观察Safe Mode、两轮内容、8秒关闭，以及热态
  process launch后是否恢复`contentState=2/layer>0`并在0.5/2秒保持有效。

### 2026-08-07 / 0.7.47 真机结果

- 冷态正常微信内容、约8秒关闭且无Safe Mode；第二次热态没有出现小窗，也没有进入Safe Mode。
- schema 43确认长期provider与Owner租约设计成立：第二轮通过唯一Scene选择，Scene ID、SBApplication、
  main-display manager、handle指针和`entity.sceneHandle`全部匹配首轮冷态租约；新的workspace application
  context、process identity、process manager和现存微信client process同一性门也全部通过。
- 热态成功构造`FBApplicationProcessLaunchTransaction`并收到completion，但没有
  `hot-owner-process-launch-issued`事件。错误明确为
  `The hot-reuse process launch completed without the verified returned execution context.`；说明已运行process
  使transaction直接完成，execution-context provider调用次数为0。
- 修正MF-SW-043的子原因：Owner租约没有失败，失败的是把冷态公共launch transaction错误套到已运行process。
  transaction completion只能表示其状态机结束，不能证明provider或manager owner入口已经执行。

### 2026-08-07 / 0.7.48-1+debug

- 保留0.7.47长期provider、冷态entity/handle租约和所有严格同一性门。冷态路径仍使用已经真机通过的
  `FBApplicationProcessLaunchTransaction`，不作改动。
- 热态不再构造或begin会短路的launch transaction，也不调用其私有`_begin/_queue_launchProcess:`。租约、
  process identity、manager singleton以及`processForIdentity`与Scene `clientProcess`对象同一且running全部
  通过后，将其作为系统existing-process分支直接进入既有identifier foreground transaction和Presenter链。
- 本轮不调用`FBProcessManager launchProcessWithContext:`，避免把只在冷态验证过的manager入口强制用于运行中
  process。新增`hot-owner-existing-process-ready`事件与`hot-owner-existing-process-accepted`快照，明确记录
  transaction/manager launch均未调用。
- 功能报告升级schema 44，镜像路径为`/var/mobile/MeiFlow-0.7.48-schema44-report.plist`和history文件。
  真机仍先冷态建立租约，再不清微信执行热态；重点观察持续持有entity Owner后Scene/process/layer是否有效。

- 真机schema 44已确认：冷态正常画面并约8秒关闭；热态Owner lease、handle、Scene和existing process全部
  精确匹配，且`processForIdentity == scene.clientProcess`、process running。但identifier-only
  `initWithSceneToUpdate:newSettings:transitionContext:`完成前后Scene均为
  `contentState=0/foreground=false/background=true/layers=0`，process仍为visibility 1；五秒后process停止。
  因此该事务是当前Owner链上的有效completion/无效状态更新，不再沿此方向增加等待或Presenter补丁。

### 2026-08-07 / 0.7.49-1+debug

- 保留0.7.48已闭合的Owner lease、唯一Scene和同一existing-process门，删除热态identifier-only transaction
  执行路径。
- 热态从`SBMainWorkspace`创建新request，要求request与`SBMainDisplaySceneManager`仍指向租约中的同一
  display identity；只调用保留handle上已验证的application transition context和parameters helper。
- 使用相同handle Scene ID、相同process identity和新parameters重建完整`FBSMutableSceneDefinition`及
  mutable parameters，调用冷态已验证的
  `FBUpdateSceneTransaction initWithSceneDefinition:parameters:transitionContext:`。
- completion后必须由保留handle与Scene manager反查到原Scene对象才进入生命周期轮询；不调用Scene factory、
  process launch、direct Scene activation，也不允许生成第二个Scene。
- 功能报告升级schema 45，镜像路径为`/var/mobile/MeiFlow-0.7.49-schema45-report.plist`和history文件。
  真机仍以一次冷态、一次不清微信的热态完成对照，重点判定完整Owner definition update能否恢复正常内容。

- schema 45真机验收通过：冷态与热态均显示正常微信内容、无Safe Mode并约8秒关闭。两轮使用相同
  Scene ID、Scene对象、handle、entity和PID 9232；热态事务从begin到completion约158ms，完成时已从
  `background/contentState=0/layers=0/visibility=1`恢复为
  `foreground/contentState=2/layers=2/visibility=2`，并保持到0.5秒、2秒和关闭前。
- `callsSceneFactory=false`、`callsProcessLaunch=false`、`callsIdentifierOnlyUpdate=false`和
  `callsDirectSceneActivation=false`全部由报告确认。MF-SW-045可关闭；下一阶段先验证连续第三次热复用和
  presenter关闭后的延迟资源收敛，再进入触摸/键盘与手动交互。

- 用户随后追加连续五次热态操作，视觉内容与约8秒关闭全部正常；最近六条schema 45热态历史均为
  `closed/success=true`。六轮始终使用相同Scene ID、Scene token、handle、entity和PID 9232；每轮事务前均为
  `background/contentState=0/layers=0/visibility=1`，158–241ms后恢复
  `foreground/contentState=2/layers=2/visibility=2`并保持到关闭。
- 由此关闭MF-SW-046的“连续复用失败”风险；当前只剩关闭后精确回落耗时未量化，该观察项降为P2且不阻塞
  下一需求。0.7.49作为真App小窗Owner/Scene生命周期稳定提交点，后续需求另起版本讨论和实现。

### 2026-08-07 / 0.7.50-1+debug

- 架构整理：将弹幕的 registry、event、transport、foreground client、controller 和 geometry 迁入
  `Barrage/`；`SmallWindow/` 只负责 Scene、小窗状态、入口和控制面。Makefile 与纯 C 测试引用同步迁移。
- 新增长驻 `MFSmallWindowService`。所有入口只提交 `MFSmallWindowRequestSource`，service 独占同一个长期
  `MFSceneSessionProviderIOS17`；继续沿用 0.7.49 的 Owner/handle 冷热态合同，不允许第二条 Scene fallback。
- 新增 `MFPassThroughWindow`，launcher 和小窗 overlay 的根背景命中返回 nil；只有状态球、底角热区、
  外壳控制和真实 presentation view 接收触摸。
- 新增 `MFSmallWindowLauncherController`：一个可拖动、贴边、持久位置的 MeiFlow 状态球；左/右底角
  `22x58pt` 明确内上滑后显示单个微信图标，滑中并松手才提交请求。小窗活跃时入口暂时隐藏。
- 新增 `MFNotificationSmallWindowController`：挂载通知 short-look view，普通点击保持 `%orig`；只有精确解析
  `com.tencent.xin` 且下滑距离/方向/速度通过时提交请求，1秒去重，私有对象链不匹配则无副作用失败。
- `MFFlymeWindowShellPresenter` 从8秒测试卡片升级为生产外壳：拖动、双指缩放、最小化、恢复、贴边、
  全屏过渡、关闭、方向变化夹取和geometry持久化；窗口不成为 key window。
- `MFSmallWindowCoordinator` 增加 `EdgeHidden` 和 presenter action 合同，并在任何 UI 动作前验证状态转移；
  service 对重复 close、锁屏清理和全屏延迟回调做 coordinator 身份/状态门禁。
- 全屏 handoff 仅在 `LSApplicationWorkspace defaultWorkspace/openApplicationWithBundleID:` 精确 ABI 匹配时
  调用；不匹配时留在小窗，不猜测私有调用。
- 生产 Makefile 移除 `MFTrollOpenEntityInitializerObserver`，runtime probe 不再启动它或自动采集；
  0.7.50 预期在用户关闭 TrollOpen 后独立运行。
- 修复 PreferenceLoader 头像路径，并生成高对比 MF 品牌图供设置列表和状态球共用；增加小窗、状态球、
  底角和通知入口四个设置开关。
- 新增 schema 46 生产操作报告，偏好键为 `SmallWindowProductionReport`，并镜像到
  `/var/mobile/MeiFlow-0.7.50-production-report.plist`；最近 12 个终态另存
  `/var/mobile/MeiFlow-0.7.50-production-history.plist`。只记录入口、状态动作和错误，不记录通知内容。
- 本地验收：弹幕 geometry 测试、small-window 状态机测试、arm64e Debug 编译和 deb 打包通过。
- 真机未完成：头像显示、sbreload Safe Mode、普通触摸穿透、四入口冷/热态、通知普通点击、拖动/缩放/
  最小化/贴边/旋转/全屏/关闭。结果按 `docs/BUG_AUDIT_STATUS.md` 逐项回填；本地编译不得写成真机完成。

- 0.7.50 真机结果：无 Safe Mode；设置头像、状态球显示/拖动、设置/状态球/左右底角入口、真实微信内容、
  上边拖动、全屏和普通桌面/App/通知触摸均正常。微信通知下滑进入系统快捷回复，没有
  `notification-action` 请求；按钮/双指模型不符合需求，缩放、最小化和贴边均未通过。

### 2026-08-07 / 0.7.51-1+debug

- 保持 0.7.49 Owner/handle/Scene provider 与 0.7.50 service/launcher 不变，只修复已由真机证明失败的
  shell interaction 和 notification gesture ownership。
- `MFFlymeWindowShellPresenter` 移除关闭/最小化/全屏按钮与 pinch。上边 pan 自由移动，释放到左右上角
  最小化；下边中点下滑全屏、上滑关闭；左右下角单指等比缩放并分别固定对侧上角；拖出左右边缘贴边。
- 新增 `MFSmallWindowInteractionGeometry` 纯 C 边界：锚点投影缩放、上角落区和底部上下动作都可离线测试，
  UIKit presenter 只应用函数结果。
- `MFNotificationSmallWindowController` 改由 `NCNotificationViewController` 提供已加载 look view 与真实
  `notificationRequest.sectionIdentifier`；只有精确微信且初始方向向下时 begin，并让系统 pan 等待 MeiFlow
  失败。识别成功取消系统快捷回复触摸；普通点击、非微信和非下滑方向不取得手势。
- 新增 `NotificationSmallWindowGestureReport` schema 47，记录 attach/方向门/阈值/trigger，不记录标题、联系人
  或正文。生产操作报告升级 schema 48。
- 全屏 handoff 不再把私有 API 的 false 返回直接写成视觉失败：ABI 调用已发出且无异常即记 handoff，原始
  返回值仍保留在 details；最终以用户目视和 session 清理共同验收。
- 修复 minimized/edge-hidden 状态把 compact center 写入正常 geometry 的风险；只持久化 `normalCenter`。
- 报告权威来源校正为 CFPreferences 的 `SmallWindowProductionReport`、
  `SmallWindowProductionReportHistory` 和 `NotificationSmallWindowGestureReport`；`/var/mobile` 文件只是
  best-effort 镜像。
- 0.7.51 真机结果：无 Safe Mode；上边拖动、左上/右上最小化与恢复、左右下角对角锚点缩放、下边
  下滑全屏/上滑关闭通过。顶部/底部可见标记需要移除；下角命中略偏内。最小化可恢复，但尚未实现
  “一级挂载继续向边缘拖成二级隐藏”。全屏最终成功但先回桌面并等待约10–11秒。通知仍进入系统
  快捷回复；schema 47 只有 `attached`，没有 `should-begin/triggered`，因此通知优先级修复未成立。

### 2026-08-08 / 0.7.52-1+debug

- 不修改0.7.49的entity/handle/process/update Owner合同，不调用direct `FBScene activate/deactivate`，不猜
  新appearance style。只修正0.7.51已由真机证实的外壳、通知宿主和展示/交接时序。
- shell bounds改为真实内容bounds，移除顶部横条、底部横条/箭头和下角斜线；四个pan直接挂在shell，
  delegate按整条顶部36pt、底部中点和两个56pt视觉下角做互斥透明命中。对角缩放的固定点因此就是
  内容真实上角，不再包含额外chrome高度。
- 状态固定为`interactive -> minimized -> edgeHidden`：上角释放只进入一级挂载；一级挂载向所在边缘
  继续拖动才进入二级隐藏。二级点击先回一级，一级再点击回interactive，复用同一session。
- 通知pan从`NCNotificationShortLookView`改绑`NCNotificationViewController.view`；沿look-view、宿主、
  有限祖先/子树收集已有系统pan，并显式调用`systemPan requireGestureRecognizerToFail:meiFlowPan`。
  schema 49记录宿主类、系统pan类/数量、方向门和trigger，历史保留24条且不含通知正文。
- 只读静态核对本机TrollOpen 1.3.7 arm64e：其全屏路径也引用
  `LSApplicationWorkspace openApplicationWithBundleID:`，但同时持有`pendingFullscreenLaunchBundleID`、
  open-route配对与`preserveSceneForResume`语义。由此纠正“LS open本身必然错误”的过度结论：0.7.51
  的实错是先`deactivate/invalidate`再open。0.7.52保持当前Scene/presenter可见，先发系统workspace open，
  记录前后Scene token和调用耗时，0.24秒后才对称关闭小窗presenter。
- 冷态update transaction `begin`后若handle同步得到Scene，则以20ms间隔只读检查精确
  `uiPresentationManager/createPresenterWithIdentifier:`合同；manager一旦可用立即进入0.7.49既有
  presenter链，update completion仍作后备。该路径不伪造微信主页，目标是让真实启动阶段自然可见。
- 报告升级：生产schema 50、通知schema 49；权威来源仍为CFPreferences。真机必须确认无Safe Mode、
  两级挂载、无可见控件、通知不再快捷回复、冷启动阶段可见及全屏无桌面闪现/耗时显著收敛。

### 2026-08-08 / 0.7.54-1+debug

- 目标不是立刻放开微信 bundle ID 门禁，而是采集系统正常点击 App 的冷/热启动合同，防止把微信专用 Owner
  创建链误抽象成全 App 架构。
- 新增 `MFNormalAppLaunchObserver`：设置武装后45秒、50ms只读轮询微信/抖音/QQ的 App、process、
  handle/Scene、layer、presentation manager 和 SpringBoard 窗口状态；只保存状态变化。
- 明确所有写边界为否：不调用 App open、process launch、entity initializer、Scene factory/update/activation，
  不安装启动方法 Hook；0.7.53 正式小窗路径不变。
- TrollOpen 仅用于核对 LaunchImage/snapshot、Scene presenter、resume 与 fullscreen handoff 的静态顺序，
  不复制控制器，不作为运行依赖。
- 本地验收：三组纯逻辑测试、arm64e tweak/prefs 编译、打包和 plist 校验。
- 真机验收：先从多任务结束目标 App；分别武装并正常点击微信、抖音完成冷启动→回桌面→热恢复；45秒后
  读取 schema 52 历史。无 Safe Mode 且两类 App 的公共阶段闭合后，才进入通用 lifecycle adapter 方案讨论。

### 2026-08-08 / 0.7.53-1+debug

- 以 0.7.52 schema 50 历史纠正架构：设置入口成功而底角/状态球立即失败，证明 Settings Scene 后台门仍在
  生产 provider 中。删除该门，所有入口直接进入目标 App 系统 Scene 解析。
- 把 App 生命周期与呈现拆成两个状态域。`SBMainDisplaySceneManager` 的唯一微信 handle/Scene 是事实来源：
  零个走已验证 `cold-create`；前台 Scene 走 `adopt-existing-foreground`；后台 Scene 通过精确
  `LSApplicationWorkspace openApplicationWithBundleID:` 恢复、确认 handle/Scene 未替换后采用。
- retained Owner lease 不再是采用系统 Scene 的资格门。它只保留 0.7.49 魅流冷创建后的完整 owner-definition
  热态优化；sbreload 后 lease 丢失不影响正常全屏/后台微信转小窗。
- 抽出 `MFSmallWindowEnvironment` 的系统 workspace 精确 ABI，后台恢复与小窗→全屏共用，避免两套签名漂移。
- 请求开始即显示 pass-through 启动封面，只使用系统微信图标，不伪造聊天内容；真实 host ready、失败、关闭和
  8秒保护超时均清理。
- 小窗→全屏继续执行 workspace-open-before-presenter-close；全屏→小窗由统一入口重新采用现有系统 Scene。
  二者必须在真机证明页面状态与 Scene token 保持，不能只按“最终出现微信”判定成功。
- 生产报告升级 schema 51：记录 cold/adopt/resume 分支、session/Scene/handle/entity token、系统恢复和全屏
  调用耗时、provider 事件及有界错误链；不记录通知正文。
- 本地验收：三组纯逻辑测试、arm64e Debug 构建、plist 与 deb 元数据校验。真机顺序为：sbreload 后不打开
  设置冷态→小窗转全屏→全屏转小窗→连续五次→关闭后后台再开→再次 sbreload 后复用。任何 Safe Mode、
  桌面/全屏闪帧或状态丢失均保留 schema 51 后再分析，不恢复 direct FrontBoard 写入。

### 2026-08-08 / 0.7.55-1+debug

- 依据 schema 52 的微信/抖音正常冷/热轨迹，把 service/provider/启动表示/全屏 handoff 改为 request bundle
  驱动；不再保留微信专用生命周期核心。
- 新增容量 6 的 `MFApplicationLifecycleStore`，按 bundle 保存 application、main-display manager、display
  identity、entity、handle 和 Scene ID。LRU 淘汰不销毁系统 Scene，并有独立 Objective-C 测试。
- 新增 `MFLaunchRepresentationProvider`。当前只提供系统 App 图标 fallback；service 不在 presenter 返回时
  隐藏，而是轮询 session 实时 readiness，只有 `contentState=2 && layerCount>0` 才交叉淡出。
- 移除无 Owner record 后台 Scene 的同步 LS open fallback。该分支写
  `existing-background-owner-contract-required` 后安全失败，作为下一轮 Owner transition 单变量起点。
- 设置页增加微信、抖音、QQ测试目标选择；三者使用同一个生产 adapter。状态球/底角暂时仍默认微信。
- 报告升级 schema 53，记录目标 bundle、representation、生命周期 store、Scene/handle token 和 surface 门；
  不记录 App 内容。
- 本地验收：四组测试、arm64e Debug 构建和 plist 校验通过。真机先测微信冷/热，再测抖音冷/热，最后
  sbreload 后复现后台无 record 分支；此轮不测试全屏 handoff 和通知手势。

### 2026-08-08 / 0.7.56-1+debug

- 依据 0.7.55 schema 53，不改 Owner/process/handle/Scene 私有协议：两种 App 冷态都已进入真实系统链，
  中间黑屏定位为 shell 早于 client layer 可见。
- `MFFlymeWindowShellPresenter` 增加 client-layer reveal 授权。coordinator 可先完成透明附着；service 轮询
  `presenterReady && layerCount>0` 后才显示真实 host，继续用 `contentState=2` 记录完整 interactive-ready。
- `MFLaunchRepresentationProvider` 在系统 icon 不可用时返回 nil，不再生成空深色卡片；可用过渡窗口层级高于
  staged shell，只在 real host reveal 后淡出。
- 顶边、底边和左右下角从 transformed shell 移到 overlay 根坐标层；根据 shell 最终视觉 frame 计算固定
  52pt/64pt 物理区域，并向内容外扩 18pt。真实 App host 不再持有 Flyme 边缘 recognizer。
- 扩展 `MFSmallWindowInteractionGeometry` 与纯 C 测试，覆盖普通/贴屏/非法视觉 frame；schema 54 记录
  first-layer、reveal、命中 frame 以及 top/bottom/resize 的每次动作。
- 真机严格按冷态首帧→顶部移动→左/右下角缩放→底边上滑关闭→第二次热态的顺序。只有报告出现关闭终态
  后才把第二轮解释为热态；通知下滑和后台无 record Owner transition 不混入本轮。

### 2026-08-08 / 0.7.57-1+debug

- schema 54 已确认状态球/底角请求进入 service，失败点唯一落在 sbreload 后现存后台 Scene 缺少内存 Owner
  record；撤销“0.7.56 可直接从重载后入口验收”的错误测试前提。
- 在该精确分支调用已闭合 ABI 的 `SBDeviceApplicationSceneEntity` 四实参 initializer，保持
  `generatingNewPrimarySceneIfRequired=NO`；该阶段不调用 factory、process launch、transaction 或 activation。
- 只在新 entity 返回的 handle 与系统现存 handle 指针相同、`sceneIfExists` 与 Scene 指针相同、identifier
  相同时建立 per-bundle record；否则保留旧安全失败。
- 身份通过后复用 0.7.49 已验证的 existing-process + owner-definition transaction，不增加第二套后台恢复。
- 报告升级 schema 55。真机只做一次 sbreload 后状态球打开，先判断 Owner 重建门和 Safe Mode；通过后再测
  shell 手势，禁止在首轮混入通知/全屏。

### 2026-08-08 / 0.7.58-1+debug

- 根据用户对 0.7.57 首次冷态现象的纠正，撤回“白色启动层先闪现”的描述；真实现象是微信内容先出帧，
  随后同一小窗持续白屏，关闭后第二次及后续启动恢复正常。
- 暂停 transaction、Presenter、启动入口和全屏 handoff 的行为修改。0.7.58 明确标记
  `businessLogicBaseline=0.7.57-unchanged`，只扩大诊断面。
- `MFNormalAppLaunchObserver` schema 56 每 50ms 只读比较 SpringBoard window/view 几何和 presentation layer，
  同时记录微信 process、Scene、layer token/context；用于分别采集正常图标冷启动与魅流小窗冷启动。
- production schema 56 在 host 建立后额外保留 6 秒 Surface 时间线，包含 Scene/handle、readiness、client
  layer、host shallow CALayer tree、shell 和 startup cover 可见性。不读取 App 内容、不安装 Hook、不增加写调用。
- 真机必须提供两轮录屏并等待每轮 45 秒观察完成。证据闭合后再选择唯一修复点，避免依据口头现象猜测。
# 2026-08-08 / 0.7.59：系统全局路由与同 Scene 双向 Workspace 交接

- 产品状态真源更新为 `Closed / Launcher / Lightweight / Freeform / Mini / EdgeHidden / Fullscreen`；
  旧 `interactive/minimized` 只保留为源码兼容名，分别映射 `Freeform/Mini`。
- 左右底角 recognizer 不再递归查找 `FBSystemGestureView`。启动后只在
  `_UISystemGestureManager.sharedInstance`、`addGestureRecognizer:toDisplayWithIdentity:` 与
  `SBMainDisplaySceneManager.displayIdentity` ABI 全部成立时注册；失败继续保留桌面窄条 fallback 并写报告。
- 小窗转全屏：外壳完成视觉扩展后冻结真实 surface，调用系统 Workspace open；只有
  `SBMainWorkspace` 的 trusted/untrusted open route 对同一 bundle 返回、且 Scene/handle token 均未变化，
  才撤销 presenter。4 秒无匹配路由、API 拒绝、异常或身份变化都恢复原小窗。
- 全屏转小窗：入口前记录系统 frontmost App；若目标 App 本身全屏，provider 先 adopt 同一 Scene，首个实时
  surface 就绪后冻结最后一帧，调用 `_returnToHomeScreenWithCompletion:`，再只重建同一 Scene 的 system
  presentation lease。Scene/handle 变化时停止，不创建替代 Scene。
- `MFHostedSceneSessionIOS17` 新增同 Scene presentation rebind：旧 presenter 先 deactivate，新 presenter
  成功 activate 后才 invalidate 旧 presenter；失败则重新 activate 旧 presenter。
- schema 57 必须记录 system gesture manager/display contract、workspace origin、open route will/returned、
  双向 Scene/handle 同一性、rebind 与回滚。源码/离线测试通过不等于真机闭合。

真机验收顺序：

1. sbreload 后不打开设置，在任意普通 App 内分别测试左、右下角全局入口；桌面也各测一次。
2. A 全屏时打开微信小窗，确认 A 保持在下层、微信不意外全屏。
3. 微信全屏且停在非首页时，用底角入口选择微信，确认同一页面直接转小窗。
4. 小窗底边下滑全屏，确认不闪桌面、不重启、不丢页面；随后再次转小窗。
5. 每一步确认 Safe Mode、黑/白窗与输入状态，并回收 0.7.59 production report/history。

# 2026-08-08 / 0.7.61：TrollOpen 系统任务桥重构

- 0.7.60 真机确认真实微信 surface 可长期保持，但全屏 App 内底角无法唤醒、下滑全屏卡住、多任务进入/退出
  均黑、关闭后无标准后台任务。重新核对 TrollOpenJB 1.3.7，确认魅流只实现了 App/Scene 与 Presenter 中段，
  漏掉系统全局 Pan、Workspace Scene 保护、Switcher AppLayout/suspend snapshot 和 open-route pair。
- 本版当时把 TrollOpen 输入误判成“左右普通 Pan + 宽高各 20% 的四分之一椭圆”。后续寄存器流、方法面和
  ARC 配置核对已推翻该假设：真实合同是单个自定义 Pan 子类、touch-down 锁存左右、`touch.window` 坐标判区，
  当前设备样本为 `R=74.85799pt` 四分之一圆。0.7.61 的 20% 只能保留为失败历史，不能再作为验收规格。
- 新增 `MFSmallWindowTaskBridge`：按运行时 ABI 门安装 Workspace transaction 与 Scene deactivation 钩子，
  只保护当前浮窗 Scene；用 `SBDisplayItem + SBMainSwitcherControllerCoordinator` 同步同一 Scene 的 AppLayout。
  任何编码/对象合同不完整都跳过并进入 schema 59，不调用猜测签名。
- 新增 `CloseKeepAlive`：普通关闭先同步 Switcher，再撤浮窗 presenter并保留 App/process/Scene/handle owner；
  下次请求通过系统现存 handle 热复用。错误关闭继续完整清理。
- 双向 Workspace 交接移除 `snapshotViewAfterScreenUpdates:`、固定0.24秒和同 Scene presenter重建。全屏 Scene
  转小窗由 task bridge 在 return-home transaction 中保护实时 presenter；小窗转全屏先发系统 open，等待匹配
  route returned 后再撤浮窗 presentation。
- `externalApplicationSceneHandles` 瞬态非枚举结果改为最多5次、每次40ms的有界重读。Surface timeline 不再
  每50ms递归保存 CALayer 树，减少主线程写盘对卡顿测量的污染。
- 本版原定的“左右 20% 弧区”真机门已经作废；其余 Workspace、Switcher 和同 Scene/handle 目标转入
  0.7.62/schema 60 按纠正后的输入与 snapshot owner 合同重新验收。

# 2026-08-08 / 0.7.62：单一系统 Pan、竞争复位与 Presenter snapshot owner

状态：源码目标与文档合同已更新，**待真机验证**。不得把编译通过、报告字段存在或设置页显示当成已生效。

本版变更：

- 全局入口只创建一个 `MFSystemCornerPanGestureRecognizer` 并注册到
  `_UISystemGestureManager addGestureRecognizer:toDisplayWithIdentity:`。它是自定义
  `UIPanGestureRecognizer` 子类，不是普通基类实例，也不是左右各一只 recognizer。
- recognizer 在 `shouldReceiveTouch:` 的 touch-down 阶段读取 `touch.window` 中的点，再转换到主显示坐标；
  命中后锁存 side/start/current/translation，整段手势不再根据 overlay view 重新猜侧边。
- 当前真机 TrollOpen ARC 配置样本为左右底角半径 `74.85799pt` 的四分之一圆。0.7.61 的固定 20% 椭圆永久
  撤回；调试弧线、fallback 区域和实际 hit-test 共用同一半径及四分之一圆公式。该半径仍是当前设备样本，
  跨设备配置读取/标定以后续证据为准。
- 竞争合同只在 recognizer 已 active 时生效：`canBePreventedByGestureRecognizer:` 返回 `NO`，
  `canPreventGestureRecognizer:` 返回 `YES`；非 active 时调用 UIKit 默认实现。接受 touch-down 后，按 ABI 门
  从 `SBSystemGestureManager.mainDisplayManager` 临时申请系统手势禁用 assertion；`reset`、取消/早退、析构和
  2.5 秒 watchdog 都会使其失效。ABI 不完整只记录，不猜签名。
- suspend snapshot owner 改为活动 `_UIScenePresenter`：Scene handle 先标记 foreground-once，presenter 接收
  `newSnapshotContext/newSnapshot`，对应 `SBApplication` 再保存 context/snapshot。禁止继续向 `FBScene`
  发送这两个 selector。
- 底边产品合同不变：上滑关闭小窗并保留系统任务语义；下滑把同一 Scene 交给全屏 Workspace。不得用附件中
  “上推进入 Mini/Freeform”的建议替换该方向。
- 启动表示仍未闭合。`MFLaunchRepresentationProvider` 当前只有系统 App 图标级安全过渡；官方 LaunchImage、
  snapshot 表示、冷/热选择与撤场时机必须另行取证，0.7.62 不宣称启动动画已和正常点击一致。
- 生产报告升级 schema 60，目标镜像为 `/var/mobile/MeiFlow-0.7.62-production-report.plist` 与
  `/var/mobile/MeiFlow-0.7.62-production-history.plist`。必须记录 recognizer 动态类、单实例注册、touch window/
  display 坐标路由、锁存侧、`R=74.85799pt`、竞争计数、assertion ABI/获取/释放、snapshot receiver/返回值、
  Workspace route 与 Scene/handle 同一性。

真机验收门（全部通过前保持“待真机验证”）：

1. 连续安装并 `sbreload` 3 次，3/3 不进入 Safe Mode，不自动打开目标 App，不留下 active assertion。
2. 临时调试弧必须与真实命中几何重合：左右两侧分别在半径内、边界附近和半径外各起手 3 次；半径内/边界
   6/6 能进入 recognizer，半径外 6/6 不进入。报告中的显示坐标、side、radius 与视频起点一致。
3. 桌面、微信全屏、抖音全屏三个宿主分别对左/右入口各执行 5 次；每个宿主 10/10 进入 fan selector，普通
   App 内容滚动、点击和 Home 手势在未命中弧区时 10/10 保持系统行为。
4. 每侧各完成 5 次、取消 5 次。active 报告必须出现拒绝被阻止/允许阻止竞争者的计数；每次结束后
   `assertionActive=false` 且 recognizer 已 `reset`。不得依赖 2.5 秒 watchdog 才恢复；watchdog 命中即失败。
5. 微信小窗底边上滑关闭 5 次：5/5 关闭，关闭后系统多任务仍有同一微信任务卡；报告中的 Scene/handle token
   与关闭前一致，不得把关闭解释成终止 App。
6. 微信小窗底边下滑全屏 5 次：5/5 由同一 Scene 切到同一页面全屏，无桌面闪现、黑/白窗或数秒不可点击；
   route returned 前不得撤 presenter，Scene/handle 任一变化都必须回滚而非创建替代 Scene。
7. 进入/退出系统多任务各 5 次：卡片不得黑屏；snapshot 报告接收者必须是活动 `_UIScenePresenter`，绝不能
   是 `FBScene`。若 context/snapshot selector ABI 不完整，必须安全失败并保留原任务，不能发送猜测消息。
8. 冷态启动分别录制微信、抖音各 3 次并与正常点击对照。若仍只有图标过渡或直接跳主页，结论写“启动表示
   未闭合”；不得因小窗最终有内容就把官方启动画面判为通过。
9. 回收 schema 60 当前报告及 history 后，逐项对照视频时间线。任何关键字段缺失、Safe Mode、黑/白窗、
   手势未复位或同一性失败都阻止把版本标成稳定基线。

# 2026-08-08 / 0.7.63：LaunchInterface、原生 AppLayout 与证据化 Workspace 交接

## 本轮纠偏结论

- 旧小窗→全屏先调用 `prepareHostViewForFullscreen...`，会在 owner adoption 前把 overlay 放大全屏并隐藏控制
  区；随后等待最多 4 秒 route，形成确定性的不可触摸窗口。该顺序已删除。
- trusted/untrusted open 方法同步返回只表示原方法结束。旧代码随后普通 close 会 deactivate/invalidate
  floating presenter并清空 Scene/handle/entity，与系统刚开始接管的 presentation 竞争。
- 全屏同 App→小窗旧路径显式调用 `_returnToHomeScreenWithCompletion:`，桌面闪现是设计结果；before/after
  又从同一个强持有 session 读取 token，所谓 sameScene 只证明本地指针没变。Home API 与伪成功事件已删除。
- TrollOpen reverse source/target pair 只在反向系统 open 后关闭原浮窗且 keepalive，不负责同 App full
  Workspace surface→small presenter 的退场，source==target 还会被跳过。该方向必须 fail-closed 取证。

## 已实现源码面

1. 系统 LaunchInterface：`XBApplicationDataStore -> XBApplicationLaunchCompatibilityInfo -> XBLaunchInterface ->
   UIStoryboard/UINib`；主线程、结构 ABI、目标 bundle path/identifier 与异常门全部通过才离屏渲染。cache
   有 64 项/64MiB 上限，失败只回退真实系统 icon，不绘制伪 App 内容。
2. TaskBridge AppLayout 使用 SceneHandle：先取 `displayItemRepresentation`，fallback 才构造 `SBDisplayItem`；
   带 windowScene 的 add 只能传 `sceneHandle._windowScene`。已有 layout move-front，新增失败才走 active display
   switcher fallback。
3. ABI-gated lifecycle observation：`SpringBoard frontDisplayDidChange:` 与
   `SBDeviceApplicationSceneHandle _didDestroyScene:` 均先调用原实现，再只读投递 token；diagnostics 只读采样
   `_activeDisplaySwitcherController`，对象存在不等于 Switcher 可见。
4. `MFWorkspaceRouteObserver` 对 generic/trusted/untrusted 三个 selector 仅在 runtime 为 `void + 5 object args`
   时安装；记录 request/options/payload/activation/origin/result class/token 与 source/target，严格
   will-handle→original→returned，不改 flags、不 open App、不判完成。
5. `MFWorkspaceHandoffTransaction` 保存 generation、方向、初始 source、预期 Scene/handle/clientProcess、
   baseline/current ownership、route 和 front-display delta。小窗→全屏时 shell 保持原尺寸和交互，临时停止
   TaskBridge protection；只有 source/target、front-display、唯一 external handle、同一三 token、foreground、
   backgrounded、contentState 完整证据连续两次成立才 keep-alive detach。失败恢复 protection并保留小窗。
6. 全屏同 App→小窗不发 Home、不普通 close、不写 owner success；保持 live floating presentation并记录
   `fullscreen-to-small-owner-transfer-deferred`，等待主 Workspace surface 的真实退场证据。

## schema 61 真机门

1. 安装/sbreload 无 Safe Mode；普通 App open、Home、控制中心和锁屏不回归。
2. 冷态微信小窗显示真实 LaunchInterface，随后无黑/白桥接进入 client surface；失败必须记录精确 fallback。
3. 关闭后任务卡优先 `displayItemSource=scene-handle-display-item`，`windowSceneToken` 非空；重复同步走
   existing-layout move-front，不产生重复卡片。
4. 小窗→全屏不得先出现不可触摸 overlay或回桌面；成功必须有 route、front-display、same Scene/handle/process、
   externalMatchCount=1、foreground=true、backgrounded=false、contentState=2，且 ownerAdopted 后才 shellDetached。
   证据不足则 5 秒后仍保留可交互小窗。
5. 分别执行进入多任务后取消、点微信卡、点其他任务、上划强杀；本包只采集 frontDisplay、active-controller、
   scene destroy 与 AppLayout/snapshot 时间线，不把常驻对象猜成 Switcher entry，也不启用 UIKit freeze。
6. 从微信本身全屏触发微信小窗时不得出现 Home；本轮允许 owner transfer deferred，但 Scene/handle/process
   不得重建。该方向在 Workspace surface 退场证据闭合前不判通过。

# 历史：2026-08-08 / 0.7.64 单 SurfaceOwner 与 Flyme 非对称 underlay

状态：源码目标与文档合同已更新，**schema 62 待真机验证**。不得把离线测试、arm64e 构建、
Home completion、Workspace open 返回或报告字段存在写成双向交接已完成。

## 本轮纠偏

- Flyme 合同是非对称的：A 全屏 + B 小窗保留 A；B 小窗→全屏时 A 退后台；B 全屏→B 小窗时
  underlay 回 Home，不自动恢复 A。B 全程只有一个 process/Scene/handle。
- 0.7.63 把 Home 一概当成伪交接是产品层纠偏过度。0.7.64 允许 Home 作为 underlay 转换，但仍明确
  `completionIsOwnerEvidence=false`；owner 只由 external Scene/handle/process、frontmost/route 和 lifecycle 证据决定。
- Switcher AppLayout/snapshot 是派生表示，不是 AppTaskIdentity 或 SurfaceOwner。

## 实现合同

1. `MFSmallWindowSurfaceLease` 将 owner 建模为 `None/MeiFlowFloating/WorkspaceFull`，underlay 独立为
   `PreserveCurrentApp/Home`。transfer 必须 `Prepared -> SourceReleased -> CommitTarget`，generation 拒绝迟到回调。
2. `full -> small`：先唯一解析 exact Scene/handle/process，再请求 Home。目标离开 frontmost 且原身份后台
   lifecycle 连续两次成立后才 release Workspace source；之后只走 presentation-only，禁止 cold/entity/
   process/update。新 host 再验 exact identity，真实首帧未到就留 Home 且不露黑壳。
3. `small -> full`：LaunchServices open 离开 SpringBoard main queue。exact route/frontmost/唯一同一
   Scene-handle-process/前台 lifecycle 连续两次成立后，才 release floating 并 commit Workspace。
4. 成功 cleanup 是不可逆的 preserve-task detach，绝不 reactivate 退场 presenter；source 释放前失败才可回原小窗。
5. exact demotion/transfer ready 时禁止 TaskBridge 的 AppLayout move-front，防止任务表示反向抢占实时 surface。
6. 生产 current/history 报告改为专用串行队列上的有界原子 plist；terminal 去重、字节/条数上限、
   截断与错误诊断必须可观测，并清理旧 CFPreferences 大键。

## schema 62 第 7/9 步真机门

7. A 全屏时打开 B 小窗，再把 B 切全屏，最后从 B 全屏收回 B 小窗。第一段保留 A，第二段 A 退后台，
   第三段 Home 为 underlay；B 全程同一 process/Scene/handle，无黑壳、第二任务和数秒无法触摸。
9. 取回 schema 62 current/history 和同步录屏，逐段核对 exact identity、连续两次 lifecycle、
   `sourceReleased -> targetCommitted`。确认 Home completion 没有被写成 owner success、TaskBridge 没有 move-front
   抢占、cleanup 后没有 reactivate，旧 CFPreferences 大报告键已清理。

# 历史：2026-08-08 / 0.7.65 OwnerResume、LiveSurfaceBinding 与关闭 owner 闭环

状态：源码、离线状态测试与 arm64e 构建已完成，**schema 63 待真机验证**。0.7.64 录像与统一日志已证明
黑壳不是微信聊天页特性，也不是第二个微信进程；同一 PID/Scene 被 Workspace 与 floating presenter 的两个
container 争抢，旧 readiness 又在错误 owner 下放行了空壳。

## 本轮架构修正

1. `MFSmallWindowOpenTransaction` 统一拥有 request token、generation 与
   `PreparingUnderlay -> WaitingWorkspaceRelease -> PreparingPresenter -> WaitingSurface -> Committed` 状态。
   同目标重复提交合并，异目标拒绝；任何 Home/owner/presenter 迟到回调都不能替换当前事务。
2. `full -> small` 在 exact Scene/handle/clientProcess 已后台释放后，不再执行 presenter-only 热复用；使用同一
   lifecycle owner record 和 `FBUpdateSceneTransaction` 恢复 client foreground lifecycle。严禁 process launch、
   第二 Scene、bundle 级冷启动或以 AppLayout 唤醒前台。
3. reveal 必须同时满足 Scene readiness 与 `LiveSurfaceBinding`：expected presenter 的 presentationView 正是
   session host，host 正在当前 Shell/window 中，且存在真实可见 client descendant。WaitingSurface 期间一旦
   route/front-display 表明 Workspace 重获目标，立即撤壳并恢复系统全屏。
4. `small -> full` 先冻结最后一帧，Workspace 对同一 AppTaskIdentity 的 adoption 成立后再执行不可逆 floating
   cleanup；旧 presenter 不得重新 activate。冻结帧只覆盖转场，不是交互 surface。
5. 底边上滑关闭先停止 lifecycle protection并恢复原 A 或 Home；同一 Scene/handle 连续两次达到
   `workspaceFullReleased` 后，只保存 snapshot，再关闭 floating presenter并保留任务。已有 AppLayout 不再
   move-front，因此不能制造 Home 可见但目标仍 Foreground/Focal 的 headless 状态。
6. TaskBridge 明确拆分 `SnapshotOnly / EnsureSwitcherTaskExists / ExplicitSwitcherOrder`。只有用户明确要求
   改变 Switcher 排序时才可调用 `_addAppLayoutToFront:`。
7. production current/history 使用稳定 Preferences 路径；enqueue、current/history 写成功与失败均可观测。

## schema 63 固定真机门

1. TrollOpen 关闭；安装和 sbreload 后不打开设置、不点采集，确认无 Safe Mode。
2. A=抖音全屏、B=微信可辨认聊天页；底角打开 B 小窗，A 保持下层，B 可滚动点击且无黑/白壳。
3. B 小窗下滑全屏：同一页面连续，Workspace 接管期间最多显示最后一帧，无 Dock 二次启动、黑壳或数秒不可点。
4. B 全屏再次选 B：underlay 为 Home，仍是同一 PID/Scene/handle；owner resume 后才 reveal，不能先显示空壳。
5. B 小窗上滑关闭后等待两秒立即重开；入口必须可用，不进入 headless foreground，不需要杀后台。
6. 连续关闭/重开至少三次；重复手势不得重置 generation，任何失败都回到 B 全屏或保持现有 live 小窗。
7. 最终 B 小窗转全屏后进入 Switcher：只允许一个微信任务卡，卡片对应当前页面；AppLayout 不得成为第二 owner。
8. 回收 schema 63 current/history、统一日志和录屏，对齐 OpenTransaction、OwnerResume、LiveSurfaceBinding、
   SurfaceLease、close-owner-release 和 report write；缺任何一项都不把 0.7.65 提升为稳定基线。

# 2026-08-08 / 0.7.66：Flyme 12.4 小窗模式 5.0 展示、统一 App Catalog 与方向入口

状态：**源码目标与文档合同更新中，schema 64 待真机验证**。不得把 plist lint、离线测试、
arm64e 构建、图标可见或一次成功操作写成 Flyme 交互已经完成。

## 本轮产品纠偏

1. `FLYME_INTERACTION_CONTRACT.md` 成为唯一产品交互真源。0.7.50–0.7.65 的整条顶部移动、
   左右下角对角缩放、拖到上角最小化、底边上滑关闭和竖屏 MF 状态球全部降为历史。
2. 打开后的默认形态改为 `Lightweight`。底部中央白色指示条轻微向上进入
   `Freeform`，向下把同一 App task 交给 Workspace 全屏，窗外首次点击关闭并消费触摸。
3. `Freeform` 只允许顶部操控条移动、底部白色指示条等比缩放；窗外触摸穿透到底层
   App；顶部操控条 `…` 菜单明确提供全屏、Mini、关闭。没有官方证据的“继续上滑必然
   Mini”不进入验收。
4. `Mini` 单击回 Freeform、双击同 Scene 全屏；自由拖动时横向越过左/右物理边缘进入
   `EdgeHidden`，纵向越过上/下物理边缘执行 keepalive close。EdgeHidden 完全隐藏 App
   内容，只显示独立半透明灰色竖胶囊与浅色竖线；点击胶囊/向内拖只恢复 Mini。
5. 最终基线是 Flyme 12.4 小窗模式 5.0。Flyme 9 小窗 3.0 只保留为 EdgeHidden 与旧
   手势的历史证据；公开资料没有证明白条左右分区选择上角、精确 alpha/阈值或 Android
   任务保留方式，这些不得写成官方合同。

## Launcher 与 App Catalog

1. 新增 `MFSmallWindowAppCatalog` 作为正式 Launcher 唯一数据源，首批已知 App 为微信、
   抖音、QQ；快捷列表允许为空、保持排序并去重。
2. 设置页临时管理入口和 SpringBoard AppPicker 读写同一 preference domain，并通过
   Darwin 通知同步。`SmallWindowTestBundleIdentifier` 只属于开发诊断。
3. 竖屏只启用左右底角系统手势；连续滑动显示系统真实 App 图标，最靠物理角固定蓝色
   `…`。`…` 打开白色“更多应用”面板，普通点击可不加入快捷栏而临时小窗打开。
4. 横屏完全禁用底角，改为魅族旧版游戏助手风格小熊猫圆球；熊猫可拖动、左右贴边、
   持久化位置，单击打开与竖屏 `…` 相同的 AppPicker。
5. 旋转时原子切换入口，熊猫和底角不可同时可见或可交互；受限系统界面默认 fail-closed。

## Scene、owner 与关闭护栏

1. 继续保持唯一 process/Scene/handle 与唯一实时 Surface owner；目标模型将 Launcher、
   presentation、transaction 和 task owner 拆成四个正交状态面。0.7.66 Coordinator 仍保留
   兼容生命周期枚举，不能宣称彻底拆分已经完成。
2. reveal 仍要求 exact presenter、presentationView、Shell host 和真实可见 client surface
   属于同一绑定；不能由 activate、layerCount、Home completion 或 AppLayout 代替。
3. 关闭链先停止保护并释放 floating presenter，再观察同一 Scene/handle 的后台归属；
   成功后只保存 snapshot/任务表示，不调用 AppLayout move-front 冒充 owner 交接。
4. 后台归属超时、Home 失败或身份不一致时恢复同一个 App 的 Workspace 全屏，并连续验证
   exact task identity；禁止恢复黑壳或建立第二 Scene。
5. OpenTransaction 的 terminal 报告入队后必须复位 `Idle`；关闭后立即二开不得再命中
   上一轮的 `rejected-committed`。

## schema 64 固定真机门

1. TrollOpen 关闭；安装并 sbreload 后不打开设置，确认无 Safe Mode 且正式入口可直接使用。
2. 竖屏桌面、微信、抖音、QQ 全屏内，左右底角各连续 10 次；图标、高亮和真实命中一致，
   取消后 Home、返回、控制中心手势立即恢复。
3. 横屏只显示熊猫，竖屏只显示底角；旋转 10 次无双入口、幽灵 window 或 assertion 泄漏。
4. 快捷栏显示微信/抖音/QQ 和蓝色 `…`；更多面板可临时打开 App；设置管理后 Launcher
   即时同步，快捷列表为空时仍保留 `…`。
5. Lightweight：底部白色指示条可见，上滑 Freeform、下滑同页全屏、窗外点击关闭且
   不穿透，各连续 5 次。
6. Freeform：顶部操控条移动、底部白色指示条缩放、窗外操作下层 App、菜单
   全屏/Mini/关闭，各连续 5 次。
7. Mini：单击、双击、自由拖动、横向物理边缘 EdgeHidden、纵向物理边缘 keepalive
   close，各连续 5 次。
8. EdgeHidden：App 内容完全隐藏，只显示独立半透明灰色竖胶囊和浅色竖线；点击/向内
   拖只恢复 Mini，各连续 5 次。
9. 微信、抖音、QQ 全过程保持唯一 process/Scene/handle，Switcher 只有一张对应当前页面的任务卡。
10. 关闭后两秒内立即二开至少 5 轮；入口不能消失，不需要划后台，报告不得出现上一轮
   terminal transaction 拒绝。
11. 回收 schema 64 current/history、统一日志和同步录屏，对齐 Launcher、AppCatalog、
    OpenTransaction、SurfaceLease、LiveSurfaceBinding、Workspace handoff、close-owner-release
    和 report write。缺任一关键证据都不提升为稳定基线。

# 2026-08-08 / 0.8.1：Flyme 扇形、assertion watchdog 与 owner 三态

状态：**三项定点修复已进入源码基线，schema 65 待真机验证**。0.8.1 继承 0.7.66 的
Flyme 12.4 小窗模式 5.0 状态、App Catalog、方向互斥和单任务/单 Surface owner 合同；
不重新设计 Shell，也不把本地测试或静态 ABI 结果写成设备完成。

## 三项修复

1. `BUG-LAUNCHER-001`：竖屏左右底角菜单从无界斜竖链改为紧凑、左右镜像的 Flyme
   扇形。蓝色 `…` 固定在近物理角端；快捷 App 只在有界角区间内按实际数量分配；视觉、
   高亮和 release 命中必须消费同一份几何输出。
2. `BUG-LAUNCHER-002`：系统手势 assertion watchdog 只兜底系统丢失终止事件。
   `Began/Changed` 每次刷新最后活动时间，合法连续滑动即使绝对超过 2.5 秒也不能被取消；
   Ended/Cancelled/Failed/reset/dealloc 仍必须对称释放 assertion。
3. `BUG-OWNER-003`：owner 前置读取从布尔值拆为三态。frontmost 区分
   app/home-nil/unresolved；handles 区分 enumerable/getter-success-nil/unavailable。
   只有 selector 精确 ABI、调用无异常且 `nil` 经有界复核保持稳定时，才允许进入
   Provider cold/existing；异常、ABI 不匹配、unresolved 或复核变化继续 fail-closed。

## schema 65 固定真机门

1. TrollOpen 关闭；安装并 sbreload 后不打开设置，确认无 Safe Mode，正式入口直接可用。
2. 竖屏桌面、微信、抖音、QQ 全屏内，左右底角各连续 10 次；左右扇形严格镜像，蓝色
   `…` 靠近物理角，所有 App 图标、高亮与命中区均限制在同一有界角区间。
3. 快捷 App 数量分别测试 0、1、2、3；空列表仍保留 `…`，其他数量在有界角区间均匀
   分配，不退回无界斜竖链，也不出现视觉与实际命中错位。
4. 左右两侧各至少一次保持合法拖动超过 2.5 秒并持续产生 `Began/Changed`；watchdog
   不得取消。松手、取消和模拟丢失终止事件后 assertion 均及时释放，Home/返回手势恢复。
5. 分别覆盖 frontmost app、Home-nil、unresolved，以及 handles enumerable、
   getter-success-nil、unavailable。报告必须记录原始分类、ABI、异常状态、复核次数与终态；
   只有精确 ABI、无异常 nil 的有界稳定复核可进入 Provider，其他分支全部安全停止。
6. 对微信、抖音、QQ 分别覆盖 cold/existing；任何放行都必须保持唯一 process/Scene/handle
   与唯一实时 Surface owner，不 reveal 黑壳、不创建第二任务。
7. Lightweight 与 Freeform 都必须显示短白色底部指示条；Lightweight 白条轻微上滑进入
   Freeform、下滑全屏，Freeform 白条拖动缩放，不能误实现为左右挂角分区。
8. Mini 横向越过物理边缘进入 EdgeHidden、纵向越过物理边缘执行 keepalive close；
   EdgeHidden 必须完全隐藏 App 内容，仅显示独立半透明灰色竖胶囊和浅色竖线，点击/向内
   拖只恢复 Mini。
9. 继续回归 AppPicker、横屏熊猫、关闭后二开和 Switcher 单任务卡，确认三项修复未改变
   0.7.66 产品状态语义。
10. 回收 schema 65 current/history、统一日志和同步录屏，对齐 Launcher geometry、assertion
   watchdog、frontmost/handles 三态、Provider 分支、OpenTransaction、SurfaceLease、
   LiveSurfaceBinding、Workspace handoff、close-owner-release 与 report write。缺任一关键证据
   都不把 0.8.1 提升为稳定基线。

# 2026-08-08 / 0.8.1 schema 66：圆弧一笔 Launcher、两阶段熊猫与双会话控制面

状态：**源码、离线测试与 arm64e 构建目标已更新，schema 66 待真机验证**。上一节
schema 65 保留为历史修复记录，但其中“Flyme 9 只作历史”“Mini 纵向 keepalive close”、
单击熊猫和单浮窗验收已经被本节取代，不再定义当前产品。

## 本轮冻结合同

1. presentation 采用 Flyme 12.4 小窗模式 5.0；竖屏 Launcher 采用 Flyme 9 小窗 3.0
   底角弧形单笔入口。两者职责分离。
2. Launcher 使用真实圆弧，蓝色 `…` 在近角端；视觉、磁吸和最终提交 frame 同源。
   手势严格一笔完成，未命中松手立即取消，不允许保留菜单后二次点击。
3. 横屏方向由前台 App 的活动 `UIWindowScene` 与 host bounds 通过 Bridge 上报。信号
   缺失、过期或 bundle/bounds 不一致时关闭入口。熊猫默认半藏且约 50% 透明，第一次
   点击展开，第二次打开 AppPicker；拖动松手吸边并重新半藏。
4. Freeform 白条继续向上越过阈值并触发一次触觉反馈后进入 Mini；Mini 纵向越界只
   回弹，横向物理边缘进入 EdgeHidden。Lightweight 下滑全屏、Mini 双击全屏和 Mini
   横向贴边隐藏继续保留。
5. 通知向下拖动打开小窗的产品合同保留，但本轮不安装新通知 Hook、不与系统快捷回复
   竞争；普通通知点击保持 iOS 原生全屏。

## 双会话实现

1. `MFSmallWindowService` 是 root router，按 bundle 创建不可换绑的 worker 与
   `MFSmallWindowSessionContext`。每个 context 持有自己的 coordinator、presenter、
   OpenTransaction、SurfaceLease 和 generation。
2. `MFSmallWindowSessionRegistry` 最多容纳两个不同 bundle 的 floating record；同一 bundle
   唯一，且最多一个 record 处于 Lightweight/Freeform 大窗态。
3. 再次选择已有 bundle 时聚焦并恢复同一会话，不创建第二任务。打开第二 App 前先把
   当前大窗安全降为 Mini；失败时拒绝新会话。
4. 两个 slot 已满后选择第三 App：先对最久未聚焦 record 完成 keepalive close，成功移除
   后才 admission；关闭失败时保留旧会话并拒绝新 App。
5. B 小窗转 Workspace 全屏时，兄弟 floating session 冻结并隐藏但不销毁；B 从全屏
   收回时 underlay 固定为 Home，B 的 LiveSurfaceBinding 成立后再恢复仍有效兄弟。
6. Shell 回调必须捕获 exact context、callback generation 与 coordinator，执行前复核
   Registry record 和 worker map；跨 bundle 系统 owner 写入由 root 串行。

## schema 66 固定真机门

1. TrollOpen 关闭；安装并 sbreload 后不打开设置，无 Safe Mode，正式入口直接可用。
2. 桌面、微信/抖音/QQ 全屏内左右底角各 10 次；真实圆弧左右镜像，一笔命中提交，
   未命中无二次菜单，视觉/磁吸/提交 frame 一致。
3. 横屏游戏内只显示半藏熊猫；第一次点击展开、第二次打开面板；拖动换边与横竖旋转
   各 10 次无双入口、幽灵窗口或错误方向。
4. Lightweight 白条上滑 Freeform、下滑全屏；Freeform 顶部移动、白条缩放及继续上推
   Mini；Mini 单击/双击/自由拖动、纵向回弹和横向 EdgeHidden 全部成立。
5. A 全屏打开 B、B 大窗时打开 C、再次选择 B，验证两个 floating slot、单大窗与已有
   会话聚焦；每个 App 只有一个 process/Scene/handle 与一张 Switcher 卡片。
6. 两 slot 满后选择第三 App，验证 LRU keepalive close 成功后才 admission；失败注入必须
   保留旧会话并拒绝第三 App。
7. B 转全屏时兄弟浮窗隐藏但不销毁；B 全屏再次收回时 underlay 为 Home，B 原页面和
   兄弟会话按 owner 证据恢复，无黑/白壳或第二任务。
8. 关闭后二开、锁屏、Home、控制中心和系统多任务完整回归；通知下拉不计入本轮通过项，
   普通通知点击不得回归。
9. 回收 schema 66 current/history、统一日志和录屏，对齐 Launcher geometry、方向 Bridge、
   Registry、per-bundle context/generation、OpenTransaction、SurfaceLease、Workspace handoff、
   LRU close、兄弟 freeze/restore 与 report write。缺任一关键证据都不提升为稳定基线。

# 2026-08-09 / 0.8.2 schema 67：主窗/挂载双角色与原子交换

状态：**按用户冻结合同重构中，待离线测试、arm64e 构建与真机验证**。本节取代上方
schema 66 的当前产品裁决；上方独立 Freeform、Mini 双击/自由移动、第三 App LRU 和
全屏兄弟 FrozenHidden 只保留为历史。

## 冻结合同

1. 产品角色固定为 `Base + Interactive + Mounted`。Base 是 Home/系统全屏 App；
   Interactive 是唯一可操作主小窗；Mounted 唯一且只能是 Mini/EdgeHidden。
2. 删除独立 Freeform。主小窗整条顶部移动、左右底角对角缩放、白条向上按左右落点
   进入 Mini、向下同页全屏、窗外 keepalive close。
3. Mini 保持实时 Surface 但完整屏蔽 App 输入；单击成为主窗、横拖过中线换边、向外
   EdgeHidden、上推 close。删除双击全屏与自由停放。EdgeHidden 只恢复 Mini。
4. `Interactive=A + Mounted=B` 时点击 B 或 A 白条上推执行 A/B 原子交换；UI、owner 与
   Registry 必须全成或全不成。
5. 新 D：空槽时 D→主；仅 A 主时 A→Mini、D→主；仅 B 挂载时 B 保持、D→主；两槽
   满时只 close A presentation、D→主、B 保持。删除泛化 LRU。
6. 主小窗下拉全屏时 Mounted 保持显示；系统多任务 freeze 独立处理，不再用
   FrozenHidden 隐藏全屏兄弟。
7. 通知下拉合同保留但暂不开发；横屏问题本轮不处理。

## 实现顺序

- [ ] State/Coordinator/Presenting 删除独立 Freeform，补充主窗恢复入口；
- [ ] Shell 完成顶边移动、底角缩放、白条左右 Mini/下拉 full 与 Mini 输入盾；
- [ ] Registry 改为 named Interactive/Mounted records与原子 exchange；
- [ ] Service 完成已有 App、四种新 App、交换和 rollback 路由；
- [ ] 删除产品路径中的全屏兄弟 FrozenHidden；
- [ ] 关闭链只撤目标 presentation并保留 task，terminal 后回 Idle；
- [ ] 报告升级 schema 67，记录角色 before/plan/UI/commit/rollback；
- [ ] 文档、设置、包版本同步 0.8.2 / schema 67。

## 全屏缩 Mini 诊断门

`MFFullscreenShrinkGestureGeometry` 和 `FullscreenShrinkGestureEnabled` 只用于单变量真机诊断。
设置项必须位于“开发诊断”，默认 `NO`。默认关闭时不会安装/启用该专用全局动作，也不能
宣称全屏缩 Mini 已生产闭合。

开启后只验证以下矩阵与 Home 回归：

| floating before | 当前全屏 X 的预期结果 |
| --- | --- |
| empty | X → Mini；Base=Home |
| Interactive A | A → Mini；X → Interactive；Base=Home |
| Mounted A | A 保持；X → Interactive；Base=Home |
| Interactive A + Mounted B | X 普通回 Home；A/B 不变 |

任一轨迹未命中、方向不成立、系统手势竞争失败、identity/owner 不确定时必须放弃，不得吞
原生 Home 手势；失败不能留下半完成角色或第二 Scene。

## schema 67 固定真机门

1. 默认保持 `FullscreenShrinkGestureEnabled=NO`，安装并 sbreload 后无 Safe Mode；
2. Home 和微信/抖音/QQ 全屏内左右底角一笔 Launcher 均稳定；
3. 主小窗移动、双底角缩放、白条左右 Mini、下拉 full、窗外 close 全部成立；
4. Mini 实时不可操作，单击/换边/Edge/上推 close 成立，双击不全屏且不可自由停放；
5. A/B 原子交换连续验证，失败注入不允许半交换；
6. 新 App 四种准入矩阵成立，满槽只替换主、Mounted 不被 LRU 淘汰；
7. 主小窗下拉全屏后 Mounted 仍显示，Base C 在 A/B 交换中不被重启；
8. 开启 `FullscreenShrinkGestureEnabled` 的独立诊断轮次中，四格矩阵与 Home 手势回退
   分别验证；测试完成后重新关闭；
9. 每 App 唯一 process/Scene/handle/任务卡/实时 owner，关闭后二开不丢页；
10. schema 67 current/history、统一日志和同步录屏对齐角色事务、LiveSurfaceBinding、
    Workspace handoff、close 与 rollback。缺任一项都不提升为稳定基线。

# 2026-08-09 / 0.8.3 schema 68：typed 稳定态与 Mini 输入硬边界

状态：**源码实现、离线测试与 arm64e 构建已完成，继续执行 schema 68 真机验收**。
上一节 0.8.2 / schema 67 保留为角色模型与 A/B 交换的历史基线；本节不改已冻结产品
语义，只消除“缩小 Lightweight 当 Mini”、输入泄漏和跨层半状态。

## schema 68 实现顺序

- [x] State/Coordinator 只保留 `Closed/Opening/Lightweight/Mini/EdgeHidden/Closing`，删除死的
  Launcher/Fullscreen 可见态；
- [x] Presenter 公开 typed presentation mode 和 input contract；Mini system-global 唯一输入
  owner 与内容禁触必须同步成立；
- [x] Registry 对 `None + workspaceFullRetained`、Interactive、Mounted/Mini 和 Mounted/EdgeHidden
  补稳定态 invariant；
- [x] Service 在角色 commit、交换、Mini/Edge、Workspace full 和关闭终态统一验证
  Coordinator + Presenter + Registry + SurfaceLease；
- [x] Lightweight scale 下限固定 `0.70`，Mini 固定 `0.34`，几何不得伪造状态；
- [x] 白条、Mini 和 Edge pan 越阈值后锁定 sticky intent；恢复动画与迟到回调加
  generation/mode 门；
- [x] 删除 Lightweight 全屏窗外关闭层，窗外点击穿透；中央白条双击执行 keepalive close，
  上/下滑继续分别进入 Mini/WorkspaceFull；
- [x] NC/CC/Lock/AppSwitcher 仅做视觉遮挡；Switcher 从可见 `SBMainSwitcherWindow` 读取真实
  `windowLevel` 临时下压稳定层，不能把 ZStack band `5` 当 `UIWindowLevel`，且不得写业务状态或几何；
- [x] Launcher 方向固定为右底角 More 近左低位、弧线向右上，左底角精确镜像；
- [x] 所有快捷成功路径改为完整稳定态验证；失败先回滚，回滚无法证明则
  fail-closed，不释放错误输入或上报伪成功；
- [x] 报告、设置、文档与包版本同步 0.8.3 / schema 68；横屏保持出本轮。

## schema 68 固定真机门

1. 默认 `FullscreenShrinkGestureEnabled=NO`；安装并 sbreload 后不打开设置，无 Safe Mode；
2. 主小窗顶边移动、底角缩放、白条上推/下拉/双击关闭不回归；窗外点击穿透且不关闭，
   scale 从不低于 `0.70`；
3. Mini 可见 scale 为 `0.34`；真实内容持续更新但任何点击/滚动无法透传，单击、
   换边、EdgeHidden 和上推只由独立输入盾处理；
4. A/B 交换、主窗上推和新 App 满槽替换在每个稳定点都对齐 Coordinator、
   Presenter mode/input、Registry role 和 SurfaceLease owner/phase；
5. 白条或 Mini/Edge pan 越过阈值后小幅回撤再松手，仍执行已锁定意图；
6. 连续快速点击、拖动、交换与关闭时，迟到动画回调不能破坏后续 generation/mode；
7. 故障注入只得到完整回滚或 fail-closed；不允许半交换、伪 Mini、内容输入泄漏、
   错误 Registry role 或双 owner；
8. schema 68 current/history、统一日志与同步录屏必须对齐上述每一个 commit/回滚；
   横屏不作为本轮完成项。
9. NC/CC/Lock/AppSwitcher 覆盖前后角色、Scene 和几何不变，Switcher 可见时小窗低于真实
   `SBMainSwitcherWindow.windowLevel`；左右 Launcher 展开方向符合精确镜像合同。
