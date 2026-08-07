# MeiFlow 真 App 小窗模块

当前状态（0.7.49）：小窗控制面继续使用
`MFSceneSessionProviding -> MFHostedSceneSession` 合同；0.7.42已恢复单一微信冷态功能入口，并以
TrollOpen冷启动链的已闭合证据为基线。0.7.36已确认正确Scene settings/definition下factory正常返回nil；
0.7.39已确认initializer生成的不可变definition/parameters与transition context副本字段语义完整；当前
0.7.40已确认同一`FBUpdateSceneTransaction`的completion/公共begin会在同一handle上生成微信`FBScene`；
0.7.41进一步确认该Scene身份、legacy、client process和`UIScenePresentationManager`合同完整。0.7.42把这条
owner链迁入正式provider，并在completion有效窗口内创建系统presenter、返回原生presentation view、挂载
Flyme测试外壳，8秒后对称关闭；不调用direct Scene activation或owner-less fallback。
真机首次冷态测试已显示微信真实小窗、无Safe Mode并在约8秒后自动关闭。未从App Switcher清除微信便
第二次点击时，provider检测到现存微信Scene并按设计返回`open-failed`；第二次终态覆盖了首轮schema 38
单槽报告。由此已闭合冷态创建/展示/定时关闭的视觉链，尚未闭合热态Scene复用和多次报告留存。
0.7.43将该拒绝点改为受控双分支：无微信Scene时原样执行已验证冷态链；只有一个现存微信Scene时，验证
handle/identity/workspace/legacy后直接进入同一presenter函数，不执行initializer、process launch或update
transaction；多个匹配Scene立即失败。schema 39真机确认冷态正常、热态选中同一个Scene/handle并成功
创建presenter/view，但第二轮内容黑屏。0.7.44 schema 40进一步确认热态Scene已后台化：同一PID仍运行，
但`contentState=0`、`foreground=false`、process visibility=1且layer为0；presenter激活不会改变这些值。
0.7.45只在这一精确后台状态下提交identifier foreground transaction。真机确认transaction安全完成并恢复
foreground、process visibility=2和contentState=1；但把layer作为presenter前置条件造成循环等待，五秒后
process退出。0.7.46在前台客户端生命周期成立后立即进入原presenter函数，再观察surface/layer；schema 42
证明热态Presenter出现但仍为黑屏，同一Scene始终没有layer并在0.5秒内失效，process同步停止。0.7.47由
长期provider保留冷态entity/handle Owner租约；第二轮严格匹配该租约后，以新workspace application context
重放已验证process launch transaction，再执行identifier foreground transaction与Presenter。它不重复
initializer、不新建Scene、不direct activate。schema 43确认租约全部通过，但公共launch transaction因微信
process已经运行而直接completion，没有调用provider。0.7.48因此仅在热态跳过该短路封装；确认manager查询
得到的process与Scene clientProcess相同且running后，直接进入foreground transaction。它不强制重复process
launch；冷态transaction保持不变。schema 44真机进一步证明Owner和process门全部通过，但identifier-only
transaction完成前后Scene仍为后台、contentState 0、layers 0，五秒后process停止，因此该事务在当前Owner
链上是无效更新。0.7.49改用同一entity/handle和新workspace context重建完整definition/parameters，再以冷态
已验证的owner transition context更新原Scene；不调用Scene factory、process launch或direct activate。
schema 45真机确认冷态与第二次热态均显示正常微信内容、无Safe Mode且约8秒关闭。热态约160ms内把同一
Scene/PID从background、contentState 0、layers 0恢复到foreground、contentState 2、layers 2；handle/entity/
PID和Scene对象全程不变，完整Owner-definition更新合同由此闭合。随后追加五次热态视觉测试均正常；最近
六条schema 45热态历史全部`closed/success=true`，事务耗时158–241ms，每轮开始前Scene均已回落后台/0层，
事务后恢复前台/2层并稳定到关闭。连续复用基线由此通过。
0.7.0 从 `FBScene` 取得 `UIScenePresentationManager` 并按
`createPresenter -> modify appearanceStyle=2 -> activate -> presentationView` 显示时，外壳稳定、无黑条、
关闭稳定，但后台 `Settings-default` 内容纯黑。0.7.1 复制该 Scene definition 后直接调用
`FBSceneManager createSceneWithDefinition:initialParameters:`，真机在 FrontBoard workspace 内触发
`EXC_BREAKPOINT/SIGTRAP`，导致 SpringBoard Safe Mode。0.7.2 已从可执行 provider 中删除直接
create/destroy Scene 代码；schema 10已确认后台门通过后只命中安全拦截，不显示小窗。0.7.3独立只读
ownership probe确认main display对象是`SBMainDisplaySceneManager`，其display identity为
`FBSDisplayIdentity`；manager本身因具备Scene-handle提供方法成为provider强候选，但仍需通过
TrollOpen成功initializer调用的第三个实参最终确认。0.7.4 真机捕获到16次TrollOpen `sceneHandle`
调用、0次initializer；多个entity对象复用同一handle，证明本次打开/缩小/关闭操作走的是既有
handle复用链，不能用它确认initializer四实参。0.7.5在dylib构造期调用
`+[SBSceneManagerCoordinator mainDisplaySceneManager]`，该方法因owner尚未建立而进入
`creatingIfNecessary:`并触发SpringBoard `SIGTRAP`；启动期主动owner读取已永久撤回。0.7.6只在
设置按钮触发后安装ABI为`B36@0:8@16@24B32`的`reuseExistingScene`分支observer。0.7.6在普通
点击后分屏与长按直达两种微信小窗入口中只捕获一组事件：外层242调用内层243，两层收到同一个
`FBScene`和handle，布尔值与返回值均为true。0.7.7用15秒间隔完成归因：10.43秒的分屏转换与
31.92秒的长按直开都命中同一个Scene ID和handle，`sceneIfExists`与传入Scene指针相同；两种入口
共享同一消费层。0.7.8划掉微信后的冷/热报告进一步确认：冷分支四实参是微信`SBApplication`、
`false`、`SBMainDisplaySceneManager`和`FBSDisplayIdentity`；initializer立即返回的handle尚无Scene，
约1秒后同一handle才获得微信Scene。热分支复用该handle/Scene且不再次调用initializer。
0.7.9按这条证据实现最小adapter并继续隔离FrontBoard直接Scene工厂，但真机连续等待5秒时
`sceneIfExists`始终为nil。结论是initializer只建立entity/handle，不负责触发Scene创建；0.7.8中
约1秒后的Scene来自TrollOpen未观察到的后续启动链。0.7.10在60秒内再次捕获3组不同entity/handle
及其后续微信Scene，但候选启动hook因全有或全无门控而全部未安装；0次事件没有否定意义。0.7.11
曾改为逐项安装并记录类/ABI，同时旁路`UIApplication`启动入口和`FBSceneManager`创建入口。真机
0.7.11随后在`FBApplicationProcessLaunchTransaction begin`路径两次崩溃；异常是
`FBProcessManager copyWithZone:`，证明对TrollOpen已接管的系统启动方法叠加hook并不被动。0.7.12
已移除所有系统触发方法替换，只保留稳定owner观察和ABI表面读取；schema 8真机确认正常创建微信
Scene且无Safe Mode。0.7.13 schema 9确认最终Scene对象链不是execution-context helper来源。
0.7.14继续使用同一安全observer，但在SpringBoard主线程同步执行全类方法查找，点击采集后阻塞了
TrollOpen导航，且新报告未进入初始化。0.7.15撤回该时序并通过多次开关小窗真机验收；schema 11确认
三个helper直接定义在`SBApplicationSceneHandle`，`applicationContext`直接定义在
`SBWorkspaceTransitionRequest`。0.7.16进一步确认request与
`SBWorkspaceApplicationSceneTransitionContext`并非继承关系：后者继承`SBWorkspaceTransitionContext`；
request自身提供`_initWithWorkspace:displayConfiguration:`、`applicationContext`及setter。0.7.17
schema 13确认`SBWorkspace`/`SBMainWorkspace`直接实现ABI为`@32@0:8Q16@24`的request factory，
同时确认process底层已被多个第三方插件改写。0.7.18因此不下沉到process launch：只在稳定observer
结束后用`SBMainWorkspace`原生factory创建一个options=0且不执行的request，并读取其workspace、
display configuration、display identity和applicationContext对象合同。schema 14真机确认request自动
持有`SBWorkspaceApplicationSceneTransitionContext`且无Safe Mode。静态引用进一步纠正了路线：
TrollOpen使用request factory取得applicationContext，并未引用builder、execute、transaction或activation
factory。0.7.19因此彻底停用观察Hook，只在60秒后台门后构造冷态entity/handle并调用第一个
`_createApplicationSceneTransitionContextFromContext:entity:`；返回actions只读，不调用
`addActions:`、parameters/process helper、process manager或Scene工厂。schema 15真机确认它返回
`UIApplicationSceneTransitionContext`、`actions=nil`且不创建Scene。0.7.20只新增第二个
`_createParametersFromTransitionContext:entity:`调用；若actions非空会提前终止，不调用
`addActions:`。schema 16真机确认返回`FBSMutableSceneParameters`且仍无Scene。0.7.21只新增同一handle
上的process-execution-context helper；schema 17确认返回`FBMutableProcessExecutionContext`、代码未调用
launch且仍无Scene，后台process状态未单独采集。
0.7.22 schema 18确认identity factory返回`RBSEmbeddedAppProcessIdentity`且不创建Scene；MeiFlow没有
调用显式launch，后台process状态未单独采集。0.7.23只使用返回nil的非启动哨兵provider构造
`FBApplicationProcessLaunchTransaction`，验证initializer是否会复制/持有block而不调用它；不调用
`begin`、process manager或launch入口。schema 19真机确认transaction成立、provider 0次调用且无Scene。
0.7.24先读取`FBProcessManager sharedInstanceIfExists`，只有已存在时才核对`sharedInstance`同一性，
再调用`processForIdentity:`确认微信冷态；schema 20确认合同成立且无Scene。0.7.25只读取manager launch、
transaction `_begin`与`_queue_launchProcess:`的有界实现字节；schema 21确认三段均可读且无Safe Mode。
反汇编纠正`Vv24@0:8@16`为`oneway void`，并确认transaction私有方法是内部状态机。0.7.26因此只调用一次
`FBProcessManager launchProcessWithContext:`，不直接调用`_begin`/`_queue_launchProcess:`或写Scene，
3秒后只读检查目标process与同一handle。schema 22确认process注册成功但无Scene。进一步核对TrollOpen
调用点发现它仍把launch后的x0当Objective-C对象保留；0.7.27只捕获该原始寄存器并与已知活对象比较，
不解引用未知值。schema 23真机确认x0非空且不匹配任何启动前已知对象；3秒后process注册、Scene仍为空。
0.7.28只新增原始x0与该延迟`FBApplicationProcess`/Scene的指针等同性比较，不新增写动作。
schema 24真机确认两项均不匹配，故x0不能提升为目标process/Scene。0.7.29停止manager launch，只读把
transaction `_begin`内provider与provider-return存储位置映射到真实ivar名称、类型和偏移。
schema 25确认provider返回合同是`FBProcessExecutionContext`。0.7.30 schema 26真机确认manager原始x0
    精确命中该类，不是process或Scene；process延迟注册而Scene仍为空。0.7.31据此复刻TrollOpen provider，
    只调用一次launch transaction继承的公共`begin`，不安装Hook或直接调用私有transaction方法。
    schema 27确认process成功注册但同一handle仍无Scene。重新解码TrollOpen调用点后，0.7.1的护栏被精确
    修订为“禁止复制无关现存Scene definition/parameters”：TrollOpen使用handle sceneIdentifier、微信
    process identity、`UIApplicationSceneSpecification`和handle生成的parameters构造新definition。
    0.7.32只按该合同调用一次factory，真机安全返回nil。0.7.33把frame错误归给parameters本体，真机ABI门
    确认该类没有`frame/setFrame:`并在factory前停止。0.7.34闭合settings副本frame写回，但factory仍返回nil。
    继续还原确认TrollOpen实际通过`parameters updateSettingsWithBlock:`取得mutable settings，并在block内同时
    设置screen display configuration与bounds frame。0.7.35复刻该精确入口，真机确认block同步、主线程且
    只进入一次，但display configuration方法带类名的对象编码被旧裸`@`门禁拒绝，factory前安全停止。
    0.7.36只接受该已确认的等价typed-object ABI；真机闭合全部settings与definition合同，factory仍正常返回nil。
    TrollOpen静态链随后在process launch transaction completion内构造并begin独立
    `FBUpdateSceneTransaction`，因此factory nil不能再被当成失败或要求直接返回transaction。0.7.37真机确认
    initializer、`begin`、`setCompletionBlock:`与三个输入ivar合同完整。0.7.38真机确认initializer安全完成，
    但三个ivar保存的是快照/副本而非原指针。0.7.39改为核对definition字段、parameters settings和transition
    context actions的语义一致性；不为update transaction安装completion，也不调用其`begin`。

0.5.4–0.5.5 的 direct context host、非交互外壳和可见 prototype 已退出主编译链，源码仅
保留作失败证据。0.5.11 真机确认 Settings 前台 `FBScene` 的 `isLegacy/_isLegacy` 均为 true，
client 与 clientProvider 都是 `FBWorkspace`。0.5.12 只读重放确认返回桌面后仍是同一个
legacy Scene、同一个 workspace/client/provider 和同一个 Settings PID；layer 在后台归零。
0.5.13 只读快照已定位 0.5.9 initializer `+532/+0x214` 是断言路径末尾的 `brk #0`，
真正控制该路径的是 `+0x7C` 的 `_isLegacy` 调用和 `+0x80` 的 `tbz`。0.5.15 完整还原为
`sharedInstance -> sceneWithIdentifier: -> _isLegacy -> parameters -> setSettings: -> definition`。
因此0.5.9的根因是把`FBScene`对象误作identifier传入。0.6.0改传字符串后真机无崩溃、
无黑条且能恢复level-zero layer，但host内容纯白，说明仅更新foreground位没有完整恢复App
渲染生命周期；视觉外壳关闭成功，Scene状态回滚未确认。0.6.1在相同三重门禁上增加
`FBScene activate/deactivate`对称生命周期，并记录PID、contentState、settings和surface状态。
真机随后确认直接`activateWithTransitionContext:`会在FrontBoard completion实现内触发
`EXC_BREAKPOINT`并使SpringBoard进入Safe Mode；0.6.2已完整撤销直接activate/deactivate，
恢复0.6.0安全链路，只保留关闭实态轮询和进程事务ABI采集。0.6.2真机确认
SpringBoard稳定、无Safe Mode，8秒关闭最终为`closed/success=true`且系统已先移除Scene；
0.6.3复验中`SBApplicationProcessState`也可能报告foreground/visibility=2而内容仍纯白，说明
该快照存在滞后，不能作为白屏的唯一根因。稳定结论是：手工更新Scene settings虽能恢复layer，
但没有建立系统拥有的Scene host组合关系。0.6.4建立entity/handle/system scene view后仍纯白；
报告确认handle身份正确且effectivelyForeground=true，但显示时目标App processState已回到后台。
0.6.5因此补齐参考实现中的`uiPresentationManager -> createPresenterWithIdentifier:`所有权链。

MeiFlow 最低部署版本是 iOS 14.0。小窗私有接口必须按 iOS 14、15、16、17
分别做运行时能力探测；不以单个版本的类名或选择器替代兼容层。

## 边界

- `MFSmallWindowState`：定义 closed、opening、interactive、minimized、fullscreen 和 closing 及其合法转移。
- `MFSmallWindowRequest`：统一弹幕、通知按钮、边缘手势和设置测试入口，只携带稳定标识。
- `MFSmallWindowCoordinator`：串行化单个 ready session 的展示、失败回收、关闭和状态转移。
- `MFSceneSessionProviding`：封装系统 presenter 创建、激活和 presentation view 获取。
- `MFHostedSceneSession`：持有 active presenter 与 host view，并异步对称关闭。
- `MFSceneSessionProviderIOS17`：正式iOS 17系统Owner adapter；冷态执行完整request/process/update链，热态只在
  同一provider保留的entity/handle租约和existing process精确匹配时，以新workspace context重建完整
  owner-definition transaction，再进入Presenter链。
- `MFTrollOpenEntityInitializerObserver`：0.7.41不安装任何观察Hook；按钮触发60秒后重放后台/冷态门，
  严格验证`updateSettingsWithBlock:`，在系统提供的mutable settings上写入main-screen display configuration与
  frame并回读；display configuration getter/setter只接受裸对象或真机确认的`FBSDisplayConfiguration`限定
  对象编码，然后构造TrollOpen等价新definition并调用一次Scene factory。
  factory返回nil后按已验证provider启动process launch transaction，并在其completion中只初始化一次
  `FBUpdateSceneTransaction`、核对三个存储快照的字段语义；只有全部合同通过，才安装一次只读Scene观察
  completion并调用一次公共`begin`。事务由MeiFlow强持有到延迟观察结束；Scene出现后只读身份反查、
  legacy/settings/client/layers及presentation manager ABI，不调用`createPresenterWithIdentifier:`。
- `MFSmallWindowPresenting`：隔离 Flyme 外壳；只接收provider已激活并确认surface ready的host view。
- `MFSceneHosting`：0.5.x 旧诊断合同，不再进入生产路径。
- `MFSmallWindowRuntimeCapabilities`：只读取类、selector 和 type encoding，形成当前系统能力快照。
- `MFSmallWindowRuntimeProbe`：SpringBoard 每次加载只执行一次，只写不含用户数据的能力日志。
- `MFFrontBoardCodeProbe`：0.5.13–0.5.15只读诊断历史，源码保留但已退出编译链。
- `MFConversationConnector`：由微信、QQ、抖音等独立适配器实现，只提供最近会话与打开稳定会话 ID。
- 小窗外壳和头像条属于 SpringBoard UI，不得读取微信/QQ 数据库或包含应用私有类名。

0.4.5 已确认 Scene/layer/host ABI，0.4.6 已确认不可见 host container 构造成功。0.4.7 继续通过容器工厂为设置 Scene 的实际 layer 创建不可见 host view，区分内容层与键盘层后立即释放；不加入视图层级、不测试微信、不创建窗口或 assertion。

0.5.0 增加 `MFSceneHostAdapterIOS17`、`MFFlymeWindowShellPresenter` 和
`MFSmallWindowVisiblePrototypeController`。只在设置页确认后显示设置 Scene 的非交互圆角
卡片，8 秒自动关闭；用于验证可见性、比例、窗口层级和释放，不代表触摸/键盘已经完成。

0.5.1 修复首轮可见测试暴露的双重几何布局：特殊 Scene host container 不再被改成
卡片 frame，始终保留原生整屏 bounds；卡片仅通过外层 transform 等比显示并裁剪。

0.5.2 根据首轮视频只托管 level 0 App 内容层。复验确认顶部黑条仍存在，因此“level 10
是主要根因”的假设已撤回；level 10 仍不进入当前内容小窗，但不能用它解释本次黑条。

0.5.3 根据三项新报告和统一日志增加空壳 A/B 测试。空壳复用完全相同的 SpringBoard
UIWindow、外壳、尺寸、层级和关闭流程，但只显示静态 UIView；窗口拓扑、status bar frame、
safe area、host 几何和关闭前后 window 数量均写入有界报告并输出统一日志。

0.5.3 真机确认空壳无黑条、Scene container 有黑条，且两者除 host class 外拓扑完全一致。
0.5.4 因此用普通 UIView 作为容器，并通过已确认 ABI 的
`_UIContextLayerHostView -initWithSceneLayer:` 直接托管同一个 level 0 layer。

0.5.4 真机确认直接 context host 的内容与关闭均正常，但顶部黑条仍出现，因此
`_UISceneLayerHostContainerView` 不是根因。0.5.5 的固定三秒延迟在 Settings 实际离开
前台之前已经 attach，随后 Scene 进入 `notReady/suspended`，host 变成白色；插件和
SpringBoard 都正常完成清理，没有进程崩溃。

0.5.6 删除无效的固定延迟设置入口，新增 `MFSmallWindowLifecycleProbe`。它在 8 秒内
最多采样 32 次 Settings Scene、settings、application 和 layer/context 状态，每 2 秒增量
写入一次有界报告；不创建 UIWindow/host view，不修改 Scene，不申请 RunningBoard。

## 0.6.5 系统 Scene presentation 内容宿主

1. 继续要求identifier/同一对象/legacy三重门禁；禁止调用0.6.1已证实崩溃的Scene直接activate。
2. 0.6.3一次性运行时采集确认entity initializer、sceneHandle getter和system host factory的精确ABI。
3. TrollOpen arm64e静态调用链确认实际宿主为entity -> sceneHandle ->
   `newSceneViewWithReferenceSize:contentOrientation:containerOrientation:hostRequester:`。
4. 0.6.4只建立system scene view仍纯白；0.6.5当时将initializer改为“仅在需要时生成primary Scene”，
   并以验证过的scene identifier创建presenter。当时根据混淆静态控制流推断`hostRequester=nil`，
   后续0.6.8运行时已推翻：真实host由SpringBoard创建，requester为`SBDeviceApplicationSceneViewController`。
5. session期间共同强持有entity、handle、presentation manager、presenter和host；任一精确ABI或对象
   不成立时直接失败并安全回滚，不显示一个明知无效的白色小窗。
6. 0.6.3约10万类的全量运行时扫描已从热路径删除，报告只保留本次调用所需的有界ABI和宿主结果。
7. 本轮只验收真实内容、无顶部黑条、8秒关闭和无Safe Mode；通过后再进入触摸、键盘和Flyme交互。

0.6.5真机安全失败：小窗未attach、无黑条、无Safe Mode，但coordinator统一错误覆盖了provider
真实失败点。0.6.6不新增任何Scene或presenter调用，只把provider事件、failure context、接收者类、
实际type encoding和递归`NSUnderlyingError`写入schema 6报告，用一次测试确定准确合同偏差。

0.6.6 schema 6确认system host创建成功，但它尚未进入`UIWindow`时
`uiPresentationManager`返回nil。0.6.7把宿主流程拆成两阶段：Flyme外壳先以alpha=0透明挂载host，
session再做最多0.5秒的有界manager/presenter握手；成功后才reveal，失败则先detach再安全回滚。

0.6.7真机显示host虽已进入真实window，manager仍持续为nil且目标Scene在握手期间消失。0.6.8不再
调整功能链，改为用户触发的30秒TrollOpen只读运行时对照。`MFTrollOpenRuntimeObserver`只记录三个
已限定接口的接收者/返回对象关系、几何、方向与调用镜像，最多48条；所有hook先执行原实现并保持
返回值不变。采集时不得同时运行魅流小窗测试，以免混入自身调用。

0.6.8真机证明manager不属于system scene view，且system host由带有
`SBDeviceApplicationSceneViewController` requester的SpringBoard链创建。0.6.9延长单次采集至45秒，
只读补齐entity/handle/FBScene/manager/presenter对象关联和presenter相关方法面，为删除0.6.5–0.6.7
错误的手工host链提供运行时依据。

0.6.10/0.6.11多次真机操作最终确认打开顺序为
`createPresenterWithIdentifier: -> modifyPresentationContext: -> activate -> presentationView`，
其中context只设置`appearanceStyle=2`；关闭顺序稳定为`deactivate -> invalidate`。
0.7.0据此删除手工system scene view、前后台settings事务、surface轮询、挂载后manager握手和
TrollOpen临时全局hook。历史只读probe与文档证据保留，不再进入正式小窗调用链。
0.7.0真机验收为“小窗出现、纯黑、无顶部黑条、8秒关闭、无Safe Mode”，定位到
后台默认Scene没有App渲染表面。0.7.1试图只替换Scene创建/销毁边界，但崩溃报告
`A7F26421-5CB9-45AF-9453-BD6BB45A460E`确认直接Scene注册会在
`FBSceneWorkspace _createSceneWithDefinition:...`触发SIGTRAP。该路径永久禁止。
后续只能从系统 owner 建立process identity、scene entity、scene handle provider和display identity，
由SpringBoard拥有的链路决定是否创建新Scene；静态出现某个selector不等于具备可直接调用的前置条件。

0.7.3进一步把两类合同拆开：entity initializer的直接对象参数是application、scene-handle provider和
display identity，另有一个BOOL；process identity属于目标进程启动/连接准备链。当前main-display manager
已确认并是provider强候选，但不得为它虚构`sceneHandleProvider` getter。0.7.4证明交互期主要消费
既有entity/handle，并未闭合initializer合同。0.7.6已把这组参数纠正为`FBScene`和sceneHandle；
0.7.7进一步确认分屏转换与长按直达都复用同一个微信Scene/handle。0.7.8只在SpringBoard稳定后
被动观察冷启动owner获取与完整initializer，不再把消费层事件误当成创建证据。

0.7.8真机结果闭合了initializer输入与完整TrollOpen路径中的异步时序：第三实参与main-display
manager对象相同，第四实参与其display identity相同，BOOL为false；同一handle约1秒后从nil变为
微信Scene。0.7.9只开放冷状态单变量实验后，handle等待5秒仍为nil，证明前述时序不能归因为
initializer。0.7.10因观察器安装门错误未采到触发链；0.7.11的系统方法hook又与TrollOpen事务链
冲突。0.7.12先恢复不替换系统触发方法的安全基线；后续依据真实block ABI和静态调用点设计独立
system-owner transaction，不再以叠加hook作为观察手段。
