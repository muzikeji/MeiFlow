# MeiFlow（魅流）

作者：张小生

MeiFlow 是面向越狱 iPhone 的 Flyme 风格通知弹幕与真 App 小窗项目。最低部署版本为 iOS 14.0；当前端到端真机基线仍是 iPhone 15 Pro、iOS 17.1.1、Relaxin RootHide 和 Sileo。

详细设计和阶段状态：

- [项目架构](docs/ARCHITECTURE.md)
- [实施方案](docs/IMPLEMENTATION_PLAN.md)
- [魅族小窗需求基线](docs/SMALL_WINDOW_REQUIREMENTS.md)
- [小窗真实架构](docs/SMALL_WINDOW_ARCHITECTURE.md)
- [小窗踩坑与永久护栏](docs/SMALL_WINDOW_PITFALLS.md)
- [小窗模块说明](SmallWindow/README.md)

## 当前范围（0.7.49）

- 在 `SpringBoard` 的 `BBServer -publishBulletin:destinations:` 捕获 iOS 已投递通知；原始实现 `%orig` 始终优先。
- 观察微信、抖音、抖音极速版和 QQ；QQ 的当前版本 section ID 样本仍待真机验证。
- 通过有界内存 IPC 将通知送入当前前台 UIKit App，不创建共享消息文件。
- 只向现有横屏 host window 添加不可交互透明 `UIView`；不创建第二个 `UIWindow`，不修改游戏窗口 frame、根控制器或方向。
- 多条消息可并行跟随；支持 1 至 3 条弹道，速度改变时几何调度会预留防追尾距离。
- 字体来自 `preferredFontForTextStyle`，跟随设备当前系统字体与 Dynamic Type。
- 超长内容默认限制为 80 个组合字符和 host 宽度的 68%，保持单行并尾部省略。
- 运行日志不包含通知标题、联系人或正文；0.2.x SpringBoard 窗口、手工旋转、fixed-space 映射和拓扑日志已从编译路径删除。
- 已建立真 App 小窗的请求模型、状态协调器、Scene hosting 协议和应用会话连接器协议。
- 0.7.8闭合了entity initializer四实参及相关性：initializer返回时handle无Scene，TrollOpen完整路径约1秒后让同一handle获得微信`FBScene`。0.7.9随后证明单独复现initializer并等待5秒仍不会创建Scene，因此不能再把0.7.8的异步结果归因于initializer本身。
- 0.7.10真机报告在60秒内捕获3次独立initializer与3个不同entity/handle；对应微信Scene分别在约1.15秒、0.95秒和2.23秒后出现，继续证明缺失的是initializer之后的触发动作。该版启动hook因“所有候选类必须同时存在”的错误门控而全部未安装，因此0次事件不能用于否定任何候选链。
- 0.7.11逐项报告确认transaction initializer真实ABI为`@32@0:8@16@?24`，第二实参是block；但对继承的`begin`再次安装hook破坏了TrollOpen已接管的进程事务链。两份崩溃报告均为`FBProcessManager copyWithZone:`异常，栈中直接出现`MFObservedProcessLaunchTransactionBegin`。
- 0.7.12移除transaction、process manager、UIApplication和Scene工厂上的全部方法替换，只保留0.7.10已真机稳定的owner/initializer/242/243观察；启动候选仅读取类、selector和ABI，不进入调用链。
- 0.7.12 schema 8真机确认微信新Scene仍正常落到同一个entity handle，约0.86秒首次出现，242/243两层均返回成功，且所有危险启动hook均为false；安全恢复基线已通过。
- 0.7.13依据TrollOpen arm64e block descriptor和调用点，把`executionContextProvider`闭合为无参数对象返回block（`@8@?0`）。schema 9真机确认最终`FBScene`、settings、clientSettings和parameters均不实现三个helper，也没有`applicationContext`；因此“从成功Scene向下找provider对象”的方向被否定。
- 0.7.14静态回溯确认TrollOpen启动代码包含`+[UIScreen mainScreen]`、`settings`、`sceneIdentifier`和`mutableCopy`，但寄存器生命期尚不能证明screen派生对象就是provider helper接收者；此前把它写成已闭合来源属于过度结论。该版同步全类方法查找还阻塞了SpringBoard/TrollOpen导航，路径已撤回。
- 0.7.15先完整运行60秒稳定observer，交互期不扫描；结束后才在后台用`class_copyMethodList`枚举六个精确selector的直接定义。真机多次打开/关闭微信小窗正常、无新崩溃；三个execution-context helper唯一合理的SpringBoard直接实现类均为`SBApplicationSceneHandle`，`applicationContext`的SpringBoard直接实现类为`SBWorkspaceTransitionRequest`。
- 0.7.16不新增Hook或getter调用；稳定observer结束后只定向读取`SBApplicationSceneHandle`、`SBDeviceApplicationSceneHandle`、`SBWorkspaceTransitionRequest`、`SBWorkspaceApplicationSceneTransitionContext`、`FBSSceneTransitionContext`和`UIScreen`的相关直接方法、ABI和继承关系。
- 0.7.16真机确认`SBWorkspaceTransitionRequest`直接继承`NSObject`，持有`applicationContext`及
  `_initWithWorkspace:displayConfiguration:`；`SBWorkspaceApplicationSceneTransitionContext`则继承
  `SBWorkspaceTransitionContext`，不是request子类。1次冷initializer后同一handle约0.81秒获得微信Scene，
  随后3组242/243均成功；后台扫描约44ms，无新增崩溃。
- 0.7.17继续保持交互期零扫描，结束后定向读取workspace/request context、display configuration、
  process identity/transaction/manager八个类；另在后台全类方法表中只精确匹配
  `createRequestWithOptions:displayConfiguration:`的直接owner与ABI。
- 0.7.17 schema 13真机完成且无Safe Mode：factory直接owner是`SBWorkspace`和`SBMainWorkspace`，ABI为
  `@32@0:8Q16@24`；`SBMainWorkspace`提供`sharedInstanceIfExists`、request创建、builder、执行和事务入口。
  `FBApplicationProcessLaunchTransaction`的initializer仍是`@32@0:8@16@?24`。Crane、AppTool、Choicy等
  已改写更低层process路径，因此MeiFlow不自行拼装或调用`FBProcessManager`启动链。
- 0.7.18只在60秒稳定observer结束后，于SpringBoard主线程调用一次
  `sharedInstanceIfExists -> mainScreen -> displayConfiguration -> createRequest(options=0, displayConfiguration)`，
  随后只读取request的对象getter。它不调用builder/execute、不创建launch transaction、不启动进程、
  不调用entity initializer，也不创建、更新或激活Scene。
- 0.7.18 schema 14真机完成且无Safe Mode：factory在约0.193ms内返回
  `SBMainWorkspaceTransitionRequest`，workspace与display configuration均保持同一对象，
  display identity与main-display owner一致，并自动填充
  `SBWorkspaceApplicationSceneTransitionContext`。TrollOpen arm64e静态调用点只引用request factory与
  `applicationContext`，没有引用request builder、execute、transaction或application-activation factory；
  因此request在参考链中的已证实职责是application-context工厂，而不是待执行transition。
- 0.7.19不安装任何TrollOpen或系统方法观察Hook。点击设置按钮并返回桌面60秒后，它只在Settings后台、
  微信无现存Scene的双门禁下复用0.7.18 request/applicationContext，构造已确认四实参的entity/handle，
  然后只调用`_createApplicationSceneTransitionContextFromContext:entity:`并读取返回context与actions。
  本版不调用`addActions:`、parameters helper、process helper、process manager、request执行或Scene工厂。
- 0.7.19 schema 15真机完成且无Safe Mode：首个helper精确ABI为`@32@0:8@16@24`，返回
  `UIApplicationSceneTransitionContext`；其`actions=nil`，调用前后同一
  `SBDeviceApplicationSceneHandle.sceneIfExists`均为空，整段探针约6.03ms。附近无新增SpringBoard崩溃。
- 0.7.20沿用无Hook、后台和冷态门禁，只新增一次
  `_createParametersFromTransitionContext:entity:`。若首个helper的actions非空会在第二个helper前终止；
  当前已确认的nil-actions路径不会调用`addActions:`，也不会进入process execution或Scene写入。
- 0.7.20 schema 16真机完成且无Safe Mode：第二个helper精确ABI为`@32@0:8@16@24`，返回
  `FBSMutableSceneParameters`；actions仍为空，helper前后同一handle都没有Scene，整段约20.48ms，
  附近没有新增SpringBoard崩溃。
- 0.7.21重放全部已确认对象工厂后，只新增同一handle上的
  `_createProcessExecutionContextFromContext:entity:`调用。它不会获取或调用`FBProcessManager`，
  不创建process identity/launch transaction，不调用`launchProcessWithContext:`，也不写Scene。
- 0.7.21 schema 17真机完成且无Safe Mode：第三个helper精确ABI为`@32@0:8@16@24`，返回
  `FBMutableProcessExecutionContext`；调用后同一handle仍无Scene，整段约21.99ms，未调用显式launch入口，
  附近没有新增SpringBoard崩溃。这里仅确认代码没有调用launch且没有Scene；微信后台process状态未单独采集。
- 0.7.22 schema 18真机完成且无Safe Mode：identity factory精确ABI为`@24@0:8@16`，返回
  `RBSEmbeddedAppProcessIdentity`且同一handle仍无Scene，整段探针约22.91ms。这里仅证明身份对象工厂
  成立、MeiFlow没有调用显式launch；后台process状态未单独采集。
- 0.7.23只新增`FBApplicationProcessLaunchTransaction` initializer单变量验证。provider是无参数、对象返回、
  意外调用时只计数并返回nil的非启动哨兵block；initializer ABI必须精确为`@32@0:8@16@?24`。
  本版不调用`begin`，不获取`FBProcessManager`，不调用`launchProcessWithContext:`，也不写Scene。
- 0.7.23 schema 19真机完成且无Safe Mode：initializer返回`FBApplicationProcessLaunchTransaction`，
  哨兵provider保持0次调用，同一handle仍无Scene，整段探针约24.35ms。这证明initializer只复制/持有
  provider，不会在构造阶段执行它。
- 0.7.24只读解析现存`FBProcessManager` owner：先调用`sharedInstanceIfExists`，非nil后才调用
  `sharedInstance`并要求对象同一，再用`processForIdentity:`独立检查微信是否仍有注册process。
  本版不调用`launchProcessWithContext:`或transaction `begin`，也不写Scene。
- 0.7.24 schema 20真机完成且无Safe Mode：两个singleton getter返回同一个`FBProcessManager`，
  `processForIdentity:`返回nil，微信确实处于冷态；同一handle仍无Scene，整段探针约26.50ms。
- 0.7.25只读采集`launchProcessWithContext:`、transaction `_begin`与`_queue_launchProcess:`的有界实现
  字节，用于还原特殊`Vv24@0:8@16`编码及provider消费顺序。不调用三个方法，不启动process，不写Scene。
- 0.7.25 schema 21真机完成且无Safe Mode：三个实现片段均完整采集。反汇编确认编码首字节`V`是
  Objective-C `oneway`限定符，实际返回仍为`void`；`_begin`与`_queue_launchProcess:`属于transaction内部
  状态机，不能由MeiFlow直接调用。
- 0.7.26只在全部既有ABI、Settings后台、微信无Scene且`processForIdentity:`为nil的门禁通过后，按
  `void(id, SEL, id)`调用一次系统owner `FBProcessManager launchProcessWithContext:`。它不直接调用
  transaction `begin`、不执行workspace transition request，也不直接写Scene；3秒后只读验收进程与Scene。
- 0.7.26 schema 22真机完成且无Safe Mode：launch立即返回时process仍为空，3秒后注册为真实
  `FBApplicationProcess`，同一handle始终没有Scene，且没有自动出现微信界面。进程启动层至此闭合，
  同时证明manager launch本身不负责Scene创建。
- TrollOpen arm64e真实调用点在`launchProcessWithContext:`后立即执行`objc_retainAutoreleasedReturnValue`，
  与运行时`oneway void`声明不一致。0.7.27重复相同单次launch，只读取原始x0并与当前已知对象指针比较；
  未匹配指针绝不解引用，不直接进入transaction或Scene写链。
- 0.7.27 schema 23真机完成且无Safe Mode、无自动微信界面：原始x0非空，但不匹配任何启动前已知对象；
  3秒后真实`FBApplicationProcess`才注册，同一handle仍无Scene。0.7.28保持相同冷态门、参数和唯一一次
  manager launch，只把原始x0保留到延迟验收，与届时真实process/Scene做地址等同性比较；未知指针仍不解引用。
- 0.7.28 schema 24真机完成且无Safe Mode、无自动微信界面：原始x0既不等于延迟注册的
  `FBApplicationProcess`，也不等于Scene；继续把它当目标进程或Scene的方向被否定。TrollOpen provider静态
  数据流与FrontBoard `_begin`代码又确认provider返回值会写入transaction ivar。0.7.29停止process launch，
  只读解析`_begin`五处ivar-offset全局，并与transaction真实继承链ivar表对应。
- 0.7.29 schema 25真机完成且无Safe Mode、无自动微信界面：五项全部解析成功。provider存入
  `_executionContextProvider`，返回值存入类型为`FBProcessExecutionContext`的`_executionContext`；入口还
  读取`_processManager`/`_identity`，随后建立`_deathTransaction`。0.7.30重复一次已验收manager launch，
  但只用安全VM读取和libobjc导出mask判断原始x0是否为execution-context类，不直接操作该对象。
- 0.7.30 schema 26真机完成且无Safe Mode、无自动微信界面：原始x0的对象区域与ISA均可读，libobjc
  nonpointer-ISA magic匹配，有限候选中只命中`FBProcessExecutionContext`；不命中mutable context、
  `FBProcess`或`FBApplicationProcess`。3秒后process注册、Scene仍为空，provider返回类型合同至此闭合。
- 0.7.31进入最小真实owner写链：复刻TrollOpen无参provider的helper → manager序列，把schema 26已验证的
  x0作为execution context返回，然后只对同一个`FBApplicationProcessLaunchTransaction`调用一次继承的
  公共`begin`。不安装任何系统方法Hook，不直接调用私有`_begin`/`_queue_launchProcess:`，不执行workspace
  request，也不直接调用Scene factory；5秒后分别验收process和同一handle的Scene。
- 0.7.31 schema 27真机确认公共launch transaction正常begin，provider只调用一次且微信process在5秒内
  注册为`FBApplicationProcess`；同一handle仍没有Scene，且无Safe Mode、无自动微信界面。进程owner层闭合，
  缺口收敛到独立Scene transaction链。
- TrollOpen arm64e静态调用链确认它不是复制现存Settings definition：它用handle的`sceneIdentifier`、微信
  `processIdentity`和`UIApplicationSceneSpecification`构造全新的`FBSMutableSceneDefinition`，随后调用
  `FBSceneManager createSceneWithDefinition:initialParameters:`取得独立事务；process launch transaction在
  `begin`前还安装completion block，回调再接管并begin Scene事务。
- 0.7.32只隔离验证factory返回层：按上述真实三字段构造新definition，复用已验证的
  `FBSMutableSceneParameters`，调用一次Scene factory并保留返回事务5秒，但不安装completion block、
  不begin任何事务、不启动微信process。成功标准是factory正常返回事务、同一handle仍无Scene。
- 0.7.32 schema 28真机确认Definition三字段、getter对象同一性及全部factory ABI成立，factory正常返回、
  无Safe Mode且无自动界面，但返回值为nil。
- 0.7.33 schema 29真机确认`FBSMutableSceneParameters`存在`mutableCopy`，但没有`frame/setFrame:`；严格ABI门
  在factory前停止，因此本轮的“parameters本体持有frame”判断被否定。没有Safe Mode，也没有自动微信界面。
- 0.7.34 schema 30真机闭合`UIApplicationSceneSettings -> UIMutableApplicationSceneSettings`与frame写回；
  两次回读都是`393×852`，factory调用1次且正常返回，但结果仍为nil，无Safe Mode、无自动微信界面。
- 进一步反汇编确认`0x101528`是`updateSettingsWithBlock:`的block invoke：第二实参是系统提供的mutable
  settings，block只设置`UIScreen.displayConfiguration`和bounds frame。0.7.35改为复刻这一精确入口与两个
  字段；正确Definition、factory单次调用和“不begin”合同不变，仍不加入completion或pending owner动作。
- 0.7.35 schema 31真机确认block同步、主线程且只进入一次；实际getter/setter编码包含
  `FBSDisplayConfiguration`类名，旧门禁只接受裸`@`，因此在任何factory写入前安全停止。
- 0.7.36 schema 32只允许display configuration方法同时接受裸对象编码与上述带类名的等价对象编码；frame、
  回读对象同一性、单次factory和不begin门禁全部保持不变。
- 0.7.36 schema 32真机确认Scene settings、display configuration/frame回读、Definition与factory输入全部闭合；
  factory调用一次且正常返回nil，没有Scene、process launch、transaction begin或自动微信界面。该nil结果现改判为
  TrollOpen后续owner交接前的已观察中间态，不再要求factory直接返回transaction。
- TrollOpen arm64e静态链确认：process launch transaction先安装completion并begin；completion内再构造
  `FBUpdateSceneTransaction initWithSceneDefinition:parameters:transitionContext:`、安装其completion并继续begin。
  0.7.37因此只读核对这一后续transaction的类、initializer、begin、completion ABI与ivar布局，不分配或调用它。
- 0.7.37 schema 33真机确认上述initializer ABI精确为`@40@0:8@16@24@32`，`begin`为`v16@0:8`，
  completion setter为`v24@0:8@?16`；真实ivar明确保存definition、parameters与transition context。本轮无
  Safe Mode、无自动微信界面、无新增SpringBoard crash。根报告旧status与`captureSuccess=true`矛盾仅是诊断
  状态文字沿用旧分支，0.7.38已纠正。
- 0.7.38复用0.7.31已验证的process launch transaction，在它自己的completion里只初始化一次
  `FBUpdateSceneTransaction`并核对三个ivar对象同一性；不会给update transaction安装completion，也不会begin。
- 0.7.38 schema 34真机确认process completion恰好一次、update initializer正常返回、微信process注册且无Scene；
  三个stored对象分别变为`FBSSceneDefinition`、`FBSSceneParameters`和新的transition context，说明initializer
  保存的是快照/不可变副本而非原指针。旧对象同一性标准误报失败。0.7.39只把验收改为definition字段、settings
  display configuration/frame与transition context actions的语义一致性，不增加写动作。
- 0.7.39 schema 35真机确认三份stored快照均为独立不可变对象，definition三字段、parameters settings的
  display configuration/frame以及transition context类/actions全部语义一致；`captureSuccess=true`，无
  Safe Mode、无自动微信界面、无新增SpringBoard crash。0.7.40因此按TrollOpen静态顺序，在同一update
  transaction上安装一次观察completion并调用一次公共`begin`，不接入presenter或窗口。
- 0.7.40 schema 36真机确认同一`FBUpdateSceneTransaction`的completion只进入一次且在主线程，公共begin
  正常返回；completion、begin返回后及5秒后均为同一个微信`FBScene`，process同时注册。根
  `captureSuccess=true`，无Safe Mode、无自动微信界面或新增SpringBoard crash。0.7.41只读验证该Scene能否
  进入既有`FBScene -> UIScenePresentationManager`链，不创建presenter。
- 0.7.41 schema 37真机确认update completion内的新微信Scene可按identifier反查为同一对象，`legacy=true`、
  `foreground=true`、`clientProcess=FBApplicationProcess`，并返回`UIScenePresentationManager`；
  `createPresenterWithIdentifier:` ABI为`@24@0:8@16`。5秒后Scene/process被系统回收，说明Scene创建成功但尚无
  presenter持有关系；根`captureSuccess=false`来自旧延迟存活门，不否定completion时合同。无Safe Mode、无自动界面。
- 0.7.42停止扩张诊断observer，把完整request/process/update transaction owner链迁入正式
  `MFSceneSessionProviderIOS17`；Scene completion内复用0.7.0已验证的presenter、Flyme测试外壳和
  `deactivate -> invalidate`关闭路径，首次验证真实微信画面8秒展示。
- 0.7.42真机首次冷态测试已通过：无Safe Mode，微信以小窗形态出现，并在约8秒后自动关闭。随后未从
  App Switcher清除微信便第二次点击时没有显示；schema 38记录`open-failed`、现存微信Scene及
  `verified cold owner branch`拒绝原因。该报告属于第二次热态尝试并覆盖了首轮报告，因此首轮视觉验收
  与持久报告并不矛盾。当前版本只闭合冷态创建与关闭，热态复用仍待实现。
- 0.7.43保留0.7.42冷态链；若main-display owner中恰好存在一个微信Scene，则要求handle类型/
  `sceneIfExists` ABI、Scene ID前缀、workspace反查对象同一、legacy和presenter合同全部通过后，只复用该
  Scene创建新presenter。热态分支不会调用entity initializer、process launch或update Scene transaction；
  多个微信Scene会安全失败。schema 39真机确认冷态画面正常，第二次热态仍复用完全相同的Scene和handle，
  presenter/view也创建成功且两轮均约8秒关闭；但热态view内容为黑屏。
- 0.7.44 schema 40确认热态黑屏前后仍是同一微信PID、Scene和handle，但Scene已从冷态
  `contentState=2/foreground=true/visibility=2/layers=1~2`降为
  `contentState=0/foreground=false/visibility=1/layers=0`；新presenter激活2秒仍不会恢复这些状态。
- 0.7.45 identifier transaction在约0.13秒后安全完成：同一process恢复running/foreground/visibility=2，
  settings变foreground且`contentState=1`，没有Safe Mode。但代码错误要求layer先出现才创建presenter，
  形成循环依赖；等待5秒后process退出、Scene失效，热态没有显示。
- 0.7.46把门禁拆为“presenter前客户端生命周期”和“presenter后surface”两层。前者达到后立即创建
  presenter，再用既有0.5/2秒快照观察layer与真实内容；不增加新的系统写调用。
- 0.7.46 schema 42真机确认第二次确实出现黑屏小窗，但同一Scene在foreground transaction后始终为
  `contentState=1/layers=0`，并在Presenter创建后0.5秒内失效，process也从foreground/visibility=2变为
  stopped/visibility=0。根因不是外壳或Presenter几何，而是冷态entity/handle Owner执行租约未延续。
- 0.7.47让功能控制器长期持有同一个provider。冷态成功后保留精确entity/handle Owner租约；热态必须
  同时匹配Scene ID、SBApplication、main-display manager、entity和handle，才以新workspace context重放
  已验证process launch transaction，随后继续identifier foreground transaction与Presenter。仍不创建第二个
  Scene，也不调用direct `FBScene activate/deactivate`。
- 0.7.47 schema 43确认Owner租约和所有同一性门均通过，但`FBApplicationProcessLaunchTransaction`发现微信
  process已运行后直接完成，没有调用execution-context provider，因此第二轮安全`open-failed`且没有小窗。
- 0.7.48移除热态这层会短路的transaction；在相同租约和`processForIdentity == scene.clientProcess`且running
  门禁后，接受系统existing-process分支并直接进入原foreground transaction与Presenter。它不会强制重复manager
  launch；冷态仍保留公共launch transaction不变。
- 0.7.48 schema 44真机确认Owner租约、existing process与Scene client process完全一致，但
  `initWithSceneToUpdate:newSettings:transitionContext:`完成前后Scene始终为
  `contentState=0/foreground=false/background=true/layers=0`，process仍为running/visibility=1；五秒后
  process停止。identifier-only update在这条Owner链上是无效更新，不再作为恢复方案。
- 0.7.49热态改用同一个保留的entity/handle，以新main-workspace application context重建完整
  Scene definition、parameters和owner transition context，再调用冷态已验证的
  `initWithSceneDefinition:parameters:transitionContext:`更新原Scene。完成后必须仍由同一handle和identifier
  反查到原对象；不调用Scene factory、process launch或direct Scene activation。
- 0.7.49 schema 45真机冷/热两轮均通过：同一微信Scene、handle、entity和PID 9232全程保持不变；热态完整
  Owner-definition transaction约160ms内将Scene从`background/contentState=0/layers=0/visibility=1`恢复到
  `foreground/contentState=2/layers=2/visibility=2`，正常微信内容随后显示并约8秒关闭。无Safe Mode，且报告
  明确记录Scene factory、process launch、identifier-only update和direct activation均未调用。
- 随后连续五次追加热态视觉测试全部正常；schema 45最近六条热态历史也全部为`closed/success=true`。六轮
  始终复用同一Scene、handle、entity和PID 9232，每轮开始前均已自然回落到background/contentState 0/layers 0，
  完整事务在158–241ms内恢复foreground/contentState 2/layers 2并稳定至关闭。重复打开与关闭后再次复用基线通过。

目标应用 section ID：

- 微信：`com.tencent.xin`
- 抖音：`com.ss.iphone.ugc.Aweme`
- 抖音极速版：`com.ss.iphone.ugc.aweme.lite`
- QQ（候选、未验证）：`com.tencent.mqq`

## 设置页面

安装后在系统“设置”中进入“魅流 MeiFlow”。当前可配置：

| 配置 | 默认值 | 范围 |
| --- | --- | --- |
| 弹幕轨道数 | 1 条 | 1、2、3 条 |
| 滚动速度 | 正常 | 极慢、慢、正常、快、超快 |
| 内容颜色 | 纯白色 | 纯白色、彩虹渐变 |
| 弹幕高度 | 16% | 屏幕高度的 5% 至 70% |

彩虹模式会为每条消息随机选择起始色相，并按组合字符从左到右铺开一轮色相渐变。多弹道靠近底部安全区时会整体上移。

当前源码、类和函数统一使用 `MF` 前缀；Debian 包 ID、preferences domain 和 Mach service 使用 `com.xcode.meiflow`，libSandy profile 使用 `MeiFlow`。新包通过 `Provides/Conflicts/Replaces` 声明接管旧 `com.xcode.notificationbridge`，历史诊断文档中的旧名称不做伪造性重写。

## 构建与安装

项目位于含空格的 iCloud 路径，`build.sh` 会复制到无空格的临时目录后执行 Theos 构建，并把 deb 放回 `packages/`：

```sh
./build.sh
```

发布构建：

```sh
./build.sh FINALPACKAGE=1
```

构建目标为 `iphone:clang:latest:14.0`、`arm64e` 和 RootHide scheme。脚本需要新版 ldid：

```sh
brew install ldid-procursus
```

0.7.49 真机功能包安装命令：

```sh
sudo dpkg -r com.xcode.notificationbridge 2>/dev/null || true
sudo dpkg -i /var/mobile/MeiFlow-0.7.49.deb && sudo sbreload
```

安装后等待SpringBoard稳定，在多任务界面彻底划掉微信。进入“设置 → 魅流 MeiFlow”，点击
“测试 0.7.49 微信 Owner definition 热态恢复（8 秒）”并立即返回桌面；等待首次小窗自动关闭。随后不要划掉微信，
重新进入设置点击同一按钮并再次返回桌面。第一次建立冷态Owner租约；第二次只有在同一Scene/handle/entity
租约与同一运行中process完整匹配后，才以新workspace context执行完整owner-definition update和Presenter。

功能结果写入偏好键`SmallWindowFunctionalSessionReport`，终态同时尝试镜像到
`/var/mobile/MeiFlow-0.7.49-schema45-report.plist`；最近6轮终态另存偏好键
`SmallWindowFunctionalSessionReportHistory`并尝试镜像至
`/var/mobile/MeiFlow-0.7.49-schema45-history.plist`。任一ABI、对象身份、唯一性或presenter合同不匹配时立即
`open-failed`并保留错误链；禁止无owner Scene factory、direct Scene activation或destroy fallback。

## 日志与验收

设备端 zsh 的 `log` 可能是 shell builtin，建议在 Mac 端通过 USB 查看不含正文的统一日志：

```sh
idevicesyslog -u <UDID> | grep --line-buffered '\[MeiFlow\]'
```

最低版本设置为 iOS 14.0 只表示编译目标和安装依赖允许 iOS 14 及以上；目前只在 iOS 17.1.1/arm64e/RootHide 完成端到端验证。iOS 14 至 16、其他越狱方案和其他 CPU 架构仍需逐版本构建与真机回归。

## 已知边界

- 普通 App 的 `UNUserNotificationCenter` 权限不能读取微信或抖音通知；MeiFlow 读取的是系统已经交给 BulletinBoard 的对象。
- 用户关闭通知预览时，系统对象可能只包含脱敏文本。
- `BulletinBoard`、Scene hosting 和 RunningBoard 都属于私有边界，小版本变化可能改变运行时类和方法。
- 当前弹幕不可点击；0.7.42已真机验证微信冷态真实小窗画面与约8秒自动关闭；0.7.46已证明Presenter不能
  独自维持热态进程与Scene。0.7.47确认Owner租约有效但launch transaction会对运行中process短路；0.7.48又
  确认identifier-only update在保留Owner后仍不会恢复客户端生命周期。0.7.49已真机闭合冷态及连续六次热态
  的正常内容恢复与再次复用。关闭后的精确收敛耗时尚未量化，但不再阻塞下一阶段。触摸、键盘、
  方向、手动关闭、联系人头像条和会话切换仍未进入
  稳定运行链路。
- PreferenceBundle 已在 0.3.6 修复选择与保存；0.3.7 由 SpringBoard 读取配置快照并随既有 IPC 交给前台 renderer，避免沙盒 App 无法读取其他 preferences domain。
- 0.3.7 已在 iOS 17.1.1 王者荣耀中真机确认 `3 条 / 超快 / 彩虹 / 30%` 生效，三条突发消息分配至有效弹道且游戏进程未重启。
