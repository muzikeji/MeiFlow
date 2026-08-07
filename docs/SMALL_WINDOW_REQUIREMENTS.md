# MeiFlow 魅族小窗需求基线

更新时间：2026-08-07
当前实现基线：0.7.49（schema 45已真机确认同一Owner的完整definition/parameters update可稳定恢复连续六次热态正常微信内容；Owner/Scene生命周期基线通过，交互待实现）
真机基线：iPhone 15 Pro / iOS 17.1.1 / Relaxin RootHide / arm64e

本文只记录已经从用户需求、魅族官方页面和当前项目代码确认的内容。视觉尺寸、
私有类名或系统行为没有证据时，明确标记为待验证，不用猜测补齐。

## 1. 产品目标

MeiFlow 的小窗必须托管目标 App 的真实可交互 Scene。用户看到并操作的是官方微信、
QQ 或抖音页面，不是根据通知标题和正文仿制出来的聊天卡片。

UI、动画与交互参考 Flyme 7/8/9；iOS 侧使用 SpringBoard scene hosting、受控 IPC 和
按应用拆分的 connector。当前已验证的弹幕渲染继续保留在前台 App 的已有 key window，
不得因小窗开发退回旧的 SpringBoard 横屏窗口旋转方案。

## 2. 魅族官方资料确认的交互

详细原型证据与 MeiFlow 映射见
[`FLYME_SMALL_WINDOW_REFERENCE.md`](./FLYME_SMALL_WINDOW_REFERENCE.md)。

### Flyme 7

官方页面将能力描述为“气泡通知 + 小窗模式”：

- 全屏沉浸场景中的微信、QQ、钉钉、TIM 通知以气泡出现。
- 非全屏场景的浮动通知底部提供“小窗打开”。
- 用户可在当前页面打开小窗查看和回复消息。

来源：[Flyme 7 官方页面](https://www.flyme.com/flyme7/)

### Flyme 8

官方页面确认三项与本项目直接相关的行为：

- 屏幕边缘向内滑，主动选择应用并以小窗形态打开。
- “平行小窗”用于在不离开当前阅读/游戏节奏的情况下回复微信。
- 小窗底部可以切换聊天窗口，多个联系人来通知时不必在不同完整页面之间反复跳转。

来源：[Flyme 8 官方页面](https://www.flyme.com/flyme8/index.html)

### 官方素材可确认的 UI

Flyme 8 官方 `notify_wechat@2x` 素材显示：

- 小窗下部保留真实聊天输入区。
- 输入区下方有一行圆形操作/联系人气泡。
- 最左侧是展开或全屏类控制，其后示例画面展示 5 个联系人头像。
- 5 个头像只是该官方演示画面的可见数量，不能据此认定 Flyme 内部存在硬编码上限。

官方素材：
[notify_wechat@2x](https://www-res.flyme.cn/resources/flymeos/v4/flyme8/_next/static/images/views/window/img/notify_wechat@2x-bda7e4145532821ec01b687b4d2f0270.png)

MeiFlow 的产品决定是首屏显示最多 5 个最近联系人，更多联系人进入溢出列表；这一点是
MeiFlow 的设计，不冒充 Flyme 的内部限制。

### Flyme 9

用户指定的魅族官方[小窗模式 3.0 页面](https://mwx-page.meizu.com/xiaocmoshi3.html)
补充确认：整体圆角内容卡片、横屏轻量打开、悬浮小窗、长按尺寸/静音和拖出屏幕贴边
隐藏。MeiFlow 首版实现外壳、尺寸和贴边；静音后置到媒体控制阶段。

## 3. 必须实现的入口

按风险从低到高实施：

1. 设置页“测试小窗”：只用于 Scene host 原型验收，不携带聊天数据。
2. 普通通知的“小窗打开”：SpringBoard 内直接形成统一小窗请求。
3. 点击横屏弹幕：前台 App 通过受控命令 IPC 通知 SpringBoard。
4. 屏幕边缘向内滑：显示允许进入小窗的应用选择器。

首个真 Scene 原型只允许测试 App；微信入口要等触摸、键盘、旋转、保活和清理全部通过。

## 4. 小窗交互需求

- 同一时刻只允许一个可交互小窗。
- 支持打开、拖动、缩放、最小化、恢复、全屏和关闭。
- 小窗内滚动、点击、文本输入和系统键盘必须实际可用。
- 小窗不能修改原前台游戏 window 的 frame、root controller、方向或画面比例。
- 关闭后必须恢复目标 App 原 scene 状态、撤销 assertion、移除 host view 和外壳。
- 用户切回桌面、锁屏、目标 App 退出或 Scene 失效时必须自动清理。
- 私有能力缺失或准备失败时保留当前界面，不自动执行未经用户确认的全屏跳转。

## 5. 微信会话气泡需求

- 始终只托管一个微信 Scene，不为每位联系人创建一个微信实例或一个 scene。
- 底部联系人气泡由 SpringBoard 小窗外壳绘制。
- 微信 connector 在微信进程内提供稳定会话 ID、头像和打开指定会话能力。
- 点击头像后，通过 IPC 让同一个微信 Scene 导航到目标会话。
- 首屏最多 5 个头像；更多联系人进入展开列表。
- 当前联系人有选中态，其他未读联系人有轻量未读标记。
- 系统通知无法稳定提供真实会话 ID 或头像时，不允许根据联系人标题猜数据库键。

微信 8.0.75 的类名、selector、会话 ID 和头像入口必须以当前设备运行时诊断为准。

## 6. 多应用扩展

公共小窗模块只认识：bundle ID、稳定会话 ID、头像数据引用和能力标志，不包含任何应用私有类名。

- `MFWeChatConnector`：微信会话查询、头像和导航。
- `MFQQConnector`：QQ 独立实现，不复用微信私有调用。
- `MFAwemeConnector`：抖音私信能力独立评估；若缺少稳定会话导航，只提供 App 小窗，不伪造会话切换。

## 7. 权限与参考边界

- 通知继续读取 iOS 已投递给 BulletinBoard 的对象，不模拟微信/QQ 通知权限。
- SpringBoard 托管真实 App Scene；应用 connector 只注入对应 App。
- libSandy 只开放明确的 Mach lookup；不能以 `AllowedProcesses = *` 作为最终发布策略。
- 电话助手、灵动通知只用于研究通知注入边界、entitlement、沙箱与 IPC 结构。
- TrollOpen 越狱版用于研究 SpringBoard 内的 Scene 创建/更新、窗口调度、生命周期保护、
  虚拟屏幕与键盘转发边界；魅族 Flyme 仍是 MeiFlow 唯一的产品 UI 与交互参考。
- TrollOpen 当前安装包没有随包源码且类名经过混淆，只把可核对的包配置、系统框架依赖、
  运行时类/selector 和真机行为作为证据，不复制其专有实现。
- 可研究无明确许可证开源项目的调用结构和运行时探测方法，但不复制代码。

## 8. 当前未确认、禁止猜测的细节

- 键盘 layer 是否需要单独 host，以及焦点转移顺序。
- RunningBoard assertion 的最小 attribute 集合和释放顺序。
- Flyme 小窗精确圆角、阴影、初始比例、贴边阈值和每段动画时长。
- 微信 8.0.75 的会话导航私有类和 selector。

已经由 0.4.4–0.4.7 真机确认：`FBSceneWorkspace._allScenesByID` 的完整动态 Scene ID、
`_UISceneLayerHostContainerView -initWithScene:debugDescription:` ABI，以及
`FBSceneLayer -> _UIContextLayerHostView` 的不可见构造路径。

这些项目必须由真机探针或可核对的官方素材补齐，再进入稳定链路。

## 9. 分阶段验收

### SW-0：能力与不可见构造探针（0.4.4–0.4.7，已完成）

- SpringBoard 和游戏 PID 均稳定。
- 日志只报告类、selector、type encoding 和能力汇总。
- 构造对象不加入视图层级，不改变任何 App scene 状态。
- 设置 Scene 的两个 layer 都能生成 `_UIContextLayerHostView`，释放后画面正常。

### SW-1：测试 App 真 Scene

- 0.5.0 已显示真实设置 Scene，但把 host view 改成卡片 bounds 后导致原屏幕黑边跳动。
- 0.5.1 保留原生 Scene bounds 后小窗与清理正常，但原屏顶部状态栏黑色 surface 仍跳动。
- 0.5.2 只托管 level 0 App 内容层并排除 level 10 系统叠加层；当前只验收画面、原屏稳定和清理。
- 0.5.2 真机仍出现顶部黑条；持久报告和统一日志确认没有 key-window、状态栏 assertion、Scene foreground 或 RunningBoard 状态变化。
- 0.5.3 增加相同 UIWindow 的静态空壳测试，用一个变量区分 UIWindow surface 与重复 Scene context。
- 0.5.3 真机确认空壳无黑条、`_UISceneLayerHostContainerView` 有黑条，窗口拓扑完全一致。
- 0.5.4 保持同一 level 0 layer 与窗口外壳，改用普通 UIView + 直接 `_UIContextLayerHostView`。
- 0.5.4 真机确认内容与关闭正常但黑条仍存在；0.5.5 保持宿主实现不变，只延迟到用户离开设置后再托管同一 Scene。
- 0.5.5 日志确认 attach 早于真实退后台，随后 Scene `notReady/suspended` 导致白屏；没有 SpringBoard 或 Settings 崩溃证据。
- 0.5.6 删除无效延迟入口，只采集前台到挂起阶段的真实类、selector ABI、状态 getter 与 layer/context，不创建任何可见窗口。
- 0.5.9 真机确认 `FBUpdateSceneTransaction initWithSceneToUpdate:...` 对当时传入的后台 Scene
  触发 FrontBoard 的 legacy-only 断言并进入 Safe Mode；不能据此单独认定 Settings 是现代Scene。
- 0.5.10 删除该实验的编译入口、observer 和设置按钮并完成真机恢复；无新增崩溃。
- 0.5.11 真机确认 Settings 前台 `FBScene isLegacy=1`，client/provider 都是 `FBWorkspace`；
  此结果推翻旧“现代Scene导致崩溃”的解释，但不证明0.5.9调用已经安全。
- 0.5.12 只读重放确认后台仍是同一个legacy Scene、同一个所有权图和Settings PID，只有
  transaction/content state与layer数量按生命周期变化。
- 0.5.13 只读采集FrontBoard方法实现供Mac端反汇编，不调用方法、不构造transaction。
- 0.5.13 已确认崩溃偏移`+0x214`是断言断点，真实布尔门禁调用在`+0x7C`；同时发现
  `FBScene updateSettings:...`当前IMP被AppTool插件替换，但0.5.9在调用update前已断言，
  因此AppTool不是该断言的直接触发者。
- 0.5.14 只读解析`+0x7C`目标stub及selector引用，不执行目标selector。
- 0.5.14 真机确认该selector为`_isLegacy`，且与`FBScene -isLegacy`的转发目标完全一致；
  0.5.9调用点的类型和参数顺序复查未发现传反。
- 0.5.15 只读解析门禁前两次对象产生调用，以及门禁后的parameters、settings合并和
  scene definition调用，确认`_isLegacy`的实际接收者来源。
- 0.5.15 真机确认对象链为`sharedInstance -> sceneWithIdentifier: -> _isLegacy -> parameters
  -> setSettings: -> definition`；旧实现传FBScene而非identifier字符串是Safe Mode直接根因。
- 0.6.0已确认只传`scene.identifier`可避免旧断言并恢复surface，但内容纯白、关闭状态未确认。
- 0.6.1直接activate在FrontBoard内触发断言并已撤销；0.6.2不得调用FBScene直接激活/停用，
  关闭时只读取实际settings状态，必要时才恢复原foreground位；
  不测试微信、不改变比例/方向、不申请裸RunningBoard assertion。
- 0.7.0确认系统presentation view、Flyme测试外壳和`deactivate -> invalidate`稳定，但后台
  `Settings-default`内容纯黑；presenter成立不等于App已发布可渲染surface。
- 0.7.1复制Settings Scene definition并换UUID后调用`FBSceneManager createScene...`，在
  `FBSceneWorkspace _createSceneWithDefinition:...`触发SpringBoard `SIGTRAP`；永久禁止的是“复制无关现存
  definition/parameters”的错误输入路径。TrollOpen使用新handle的sceneIdentifier、目标process identity、
  `UIApplicationSceneSpecification`及handle生成parameters，不能把两条路径合并成“所有factory均禁止”。
- 0.7.2 schema 10确认后台门通过后只命中`frontboard-write-blocked`，无Scene写入、无窗口、无Safe Mode。
- 0.7.3 schema 2确认main-display对象为`SBMainDisplaySceneManager`、display identity为
  `FBSDisplayIdentity`。manager本身具备Scene-handle提供方法，是provider强候选；必须以成功
  initializer调用的第三个实参确认，不能要求或臆造同名getter。process identity属于启动链，
  不是scene entity initializer的直接输入。
- 0.7.4真机在TrollOpen打开、缩小和关闭微信期间捕获16次`sceneHandle`、0次initializer，且多个
  entity复用同一handle；因此“每次打开都现场构造entity”已撤回，provider仍是强候选且
  `ownerContractComplete=false`。
- 0.7.5在构造期调用`mainDisplaySceneManager`进入`creatingIfNecessary:`并触发SpringBoard
  `SIGTRAP`；启动期主动owner getter和armed重启采集已撤回。
- 0.7.6只在SpringBoard正常启动后由设置按钮开启60秒精确ABI `reuseExistingScene`观察。原调用
  原样放行，不读取owner/initializer，不保存地址或界面内容，不由MeiFlow枚举或写Scene。
- 0.7.6测试同时执行普通点击后分屏与长按直达两种微信小窗入口，只捕获一组事件：外层242调用
  内层243，两层收到同一个`FBScene`和handle，`reuseExistingScene=true`且返回成功。
- 0.7.7用15秒间隔完成动作归因：10.43秒与31.92秒分别出现一组242→243事件，两组Scene ID均为
  同一个`sceneID:com.tencent.xin-...`，handle token相同，`sceneIfExists`与传入Scene指针相同。
  因此分屏转换与长按直达共享既有Scene/handle消费层，不是两个不同Scene创建方案。
- 0.7.8改测划掉微信后的冷状态长按与第二次热状态长按。设置按钮后才按精确ABI旁路TrollOpen调用
  的main-display manager、external handles、display identity、`sceneIfExists`和完整entity initializer；
  所有hook原实现先执行，MeiFlow不主动读取owner或调用initializer/Scene工厂。
- 0.7.8报告确认冷分支initializer四实参为微信`SBApplication`、`false`、
  `SBMainDisplaySceneManager`和该manager返回的`FBSDisplayIdentity`；返回时handle尚无Scene，约1秒后
  同一handle获得微信Scene。热分支复用该handle/Scene，不再次调用initializer。
- 0.7.9只开放冷分支E3实验：Settings后台门通过后确认external handles中没有微信Scene，再按四实参
  构造entity并有界等待同一handle。失败时不fallback到直接Scene工厂；关闭只回收presenter包装，
  system-owned Scene的最终销毁责任继续等待真机证据。
- 0.7.9真机最终为`owner-scene-timeout`，没有进入presenter；initializer四实参只是entity/handle
  创建合同，不包含Scene启动触发。0.7.17已把正确owner入口收敛到`SBMainWorkspace`原生request
  factory。0.7.18 schema 14确认options=0且不执行的request自动填充
  `SBWorkspaceApplicationSceneTransitionContext`，workspace/display对象身份与输入一致且无Safe Mode。
  TrollOpen静态引用表明request只用于取得`applicationContext`，不是被执行的transition。0.7.19只在
  无微信Scene的冷态门下调用handle的第一个application-scene transition-context helper；不转移actions、
  不调用parameters/process helper或Scene写入。schema 15确认其返回
  `UIApplicationSceneTransitionContext`、actions为空且不创建Scene。0.7.20只新增第二个parameters helper，
  schema 16确认返回`FBSMutableSceneParameters`且仍无Scene。0.7.21只新增同一handle上的
  process-execution-context helper，schema 17确认返回`FBMutableProcessExecutionContext`、代码未调用launch且
  没有Scene；后台process状态未单独采集。
  0.7.22确认process identity factory返回`RBSEmbeddedAppProcessIdentity`且不创建Scene；0.7.23只以
  返回nil的非启动哨兵provider初始化launch transaction，不调用`begin`、process manager或真实launch。
  schema 19确认transaction成立、provider 0次调用且无Scene。0.7.24只读确认现存process manager singleton
  并用`processForIdentity:`检查微信冷态；schema 20确认manager对象同一、target process为nil且无Scene。
  0.7.25只读取得三个launch owner方法并确认`Vv`是`oneway void`、transaction私有方法属于内部状态机。
  0.7.26只调用一次`FBProcessManager launchProcessWithContext:`，不直接调用`begin`、不执行request、
  不直接写Scene；3秒后只读检查process与同一handle。
  schema 22确认3秒后注册`FBApplicationProcess`但无Scene、无可见微信界面。0.7.27保持同一次数和参数，
  只捕获原始x0并与启动前已知对象比较；schema 23确认它非空但未匹配，3秒后process注册且仍无Scene。
  0.7.28只把该整数地址与延迟真实process/Scene比较，未知指针不解引用。transaction provider、Scene ready
  和关闭仍未开放。schema 24确认两项均不匹配；0.7.29停止manager launch，只读映射`_begin`中的provider
  block与provider返回值存储ivar。schema 25确认返回值类型为`FBProcessExecutionContext`；schema 26又
  确认manager x0精确命中该类。0.7.31复刻真实provider并只调用一次公共transaction `begin`，真机确认
  process注册但Scene仍为空。0.7.32按TrollOpen真实三字段构造新definition并只取得Scene factory返回事务；
  不安装completion block、不begin事务、不启动process。
  在Scene ready和关闭责任闭合前，仍不开放可见小窗入口。
- 真实 App 画面出现在 SpringBoard 小窗宿主中。
- 点击、滚动、键盘、旋转全部可用。
- 前台游戏画面比例、触摸和 PID 不变化。
- 关闭后无残留 host view、foreground 标记或 assertion。

### SW-2：微信基础小窗

- 微信真实页面可在小窗内完整交互和回复。
- 首版只打开微信当前/默认页面，不猜会话导航。

### SW-3：微信 connector 与会话气泡

- 真实会话 ID、头像和导航链路已在微信 8.0.75 验证。
- 点击不同头像只切换同一个微信 scene 的会话。

### SW-4：Flyme 入口与多应用

- 通知按钮、弹幕点击和边缘手势统一进入同一请求模型。
- QQ、抖音使用独立 connector 和独立能力声明。
