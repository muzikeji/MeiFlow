# MeiFlow（魅流）分阶段实施方案

更新日期：2026-08-03

本文件是实施状态的唯一入口。只有完成对应验收项，阶段才能标记为完成。

## 已确认基线

- 设备：iPhone 15 Pro
- 系统：iOS 17.1.1
- 越狱：Relaxin RootHide
- 包管理器：Sileo
- 最低部署版本：iOS 14.0；iOS 14 至 16 尚未完成真机回归
- 微信：8.0.75（8.0.75.33）
- 抖音：39.8.0（398016）
- MeiFlow：0.3.7 已在目标横屏游戏验证设置保存、跨进程配置、三弹道、超快速度、彩虹颜色和 30% 高度；0.4.1 已完成小窗控制面和延迟只读运行时探针，等待真机符号日志
- 微信、抖音真实 `BBBulletin` 捕获已验证
- QQ bundle ID 预留为 `com.tencent.mqq`，尚未在当前设备验证通知样本和应用版本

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

状态：0.4.1 延迟只读运行时探针待真机验证

- [x] 编译无关的窗口状态机与合法转移测试
- [x] `MFSceneHosting` 和 `MFConversationConnector` 协议边界
- [x] 统一 `MFSmallWindowRequest` 请求模型
- [x] 单窗口 `MFSmallWindowCoordinator`、异步取消与失败清理
- [x] 有界读取类、selector 与 type encoding 的 SpringBoard 探针
- [x] Flyme 官方需求与 Scene hosting 架构独立文档

- [ ] 运行时确认 `FBScene` 和 `_UISceneLayerHostContainerView` 可用选择器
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
- 本地状态：纯 C 测试、全部 plist lint、diff check 和 arm64e RootHide 构建通过；0.4.1 已上传设备，待真机日志验收。
