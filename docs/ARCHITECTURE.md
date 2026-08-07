# MeiFlow（魅流）项目架构

更新日期：2026-08-07

最低部署版本：iOS 14.0

当前真机基线：iPhone 15 Pro、iOS 17.1.1、Relaxin RootHide、Sileo

## 一、项目整体结论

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
| `MFBridgeTransport` | SpringBoard 内存事件服务、Darwin 唤醒和前台客户端只读 Mach 请求 |
| `MFForegroundBarrageClient` | 验证 App/Scene 前台状态，将标准事件交给弹幕控制器 |
| `MFBarrageController` | 选择前台 App 已有 host window，添加不可交互透明 `UIView` 并执行动画 |
| `layout/Library/libSandy/MeiFlow.plist` | 当前开发包以 `AllowedProcesses=*` 放行 Mach lookup；发布前必须收敛为明确调用方 |
| `prefs/` | PreferenceLoader 原生设置 Bundle；保存弹道、速度、颜色和高度 |
| `SmallWindow/` | 真 App 小窗请求、状态协调、iOS 17受管Scene session、Flyme外壳、Scene发现和诊断 |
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
| `MFSmallWindowCoordinator` | SpringBoard | 串行化 ready session 的展示、取消、失败回收和异步关闭 | 0.5.7 session 架构 |
| `MFSceneSessionProviding` | SpringBoard | 建立系统 Scene presenter，返回已激活的 presentation view | 0.7.0 协议实现 |
| `MFHostedSceneSession` | SpringBoard | 持有 presenter/host view，按 deactivate -> invalidate 对称关闭 | 0.7.0 presenter session |
| `MFSceneSessionProviderIOS17` | SpringBoard | 冷态执行request/process/update owner链并保留entity/handle租约；热态严格匹配同一运行中process后，以同一Owner重建完整definition/parameters update再进入presenter | 0.7.49冷态及连续六次热态正常内容通过 |
| `MFSmallWindowFunctionalTestController` | SpringBoard | 长期持有同一provider，驱动微信冷/热8秒小窗、自动关闭和最近6轮报告 | 0.7.49 schema 45连续复用通过 |
| `MFTrollOpenEntityInitializerObserver` | SpringBoard | 保留schema 37最终只读证据，不再承载功能入口 | 0.7.41真机完成 |
| `MFSmallWindowPresenting` | SpringBoard | 缩放系统presentation view并显示Flyme外壳 | 0.7.0外壳 |
| `MFSmallWindowRuntimeCapabilities` | SpringBoard | 采集 Scene host/RunningBoard 类、selector 和 ABI | 0.4.5 验证 |
| `MFSmallWindowSceneDiscovery` | SpringBoard | 从 `FBSceneWorkspace` 选择完整动态 Scene ID，并检查当前 layer | 0.4.7 验证 |
| `MFSmallWindowHostConstructionProbe` | SpringBoard | 对设置 Scene 构造 container 与两个 layer host view，不 attach 并立即释放 | 0.4.7 验证 |
| `MFSmallWindowLifecycleProbe` | SpringBoard | 有界采样 Settings Scene 前台到挂起过程、真实 settings/selector ABI 和 layer/context | 0.5.6 真机完成 |
| `MFSceneTransactionRuntimeProbe` | SpringBoard | 只读采集 TrollOpen 对应 Scene/workspace transaction ABI 和具体对象类型 | 0.5.7 真机完成 |
| `MFSceneLifecycleTransactionExperiment` | 诊断历史 | 0.5.9 initializer 断言崩溃；真实前置条件仍在复查 | 0.5.10 已退出编译链 |
| `MFSceneWorkspaceOwnershipProbe` | SpringBoard | 只读定位 Scene workspace/client、main-display manager、display identity及进程句柄边界 | 0.7.3 schema 2已完成 |
| `MFSmallWindowLifecycleProbe` | SpringBoard | 重放返回桌面条件，逐点采集 legacy、对象身份、PID 与 layer | 0.5.12 真机完成 |
| `MFFrontBoardCodeProbe` | 诊断历史 | 只读快照关键IMP并解析initializer对象链selector | 0.5.15 真机完成，0.6.0退出编译链 |
| `MFSceneHostAdapterIOS17` | 诊断历史 | direct level 0 context host 对照 | 0.5.7 已退出主编译链 |
| `MFFlymeWindowShellPresenter` | SpringBoard | 当前功能测试的非key透明窗口、卡片缩放与对称detach | 0.6.0重新进入主编译链，完整Flyme交互待实现 |
| `MFSceneHosting` | 诊断历史 | 旧同步 prepare/host/activate/release 合同 | 0.5.7 被 session 合同替代 |
| `MFConversationConnector` | 消息 App 适配器 | 为微信、QQ、抖音提供版本化会话查询与打开协议 | 第三阶段协议 |
| `MFConversationStore` | SpringBoard | 最近联系人、未读数、头像缓存和显示顺序 | 第四阶段计划 |

依赖方向必须保持为：系统通知入口 -> 内部事件 -> UI/窗口协调器。消息应用连接器只能通过明确的 IPC 协议提供会话能力，不能直接控制 SpringBoard UI。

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
