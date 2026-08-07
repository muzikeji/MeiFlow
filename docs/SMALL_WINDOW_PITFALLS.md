# MeiFlow 真 App 小窗踩坑记录与永久护栏

更新时间：2026-08-07
适用基线：0.7.49 / iOS 17.1.1 / arm64e / Relaxin RootHide

本文把历史实验中的错误假设、真机证据和永久护栏集中记录。它不是“失败版本列表”，而是后续
修改私有 Scene 合同时必须逐项检查的回归清单。历史 selector 只描述对应系统版本，不构成可调用承诺。

## 一、证据等级

| 等级 | 证据 | 可以得出的结论 | 禁止越界 |
| --- | --- | --- | --- |
| E0 | 二进制字符串、类名、selector存在 | 能力面可能存在 | 不能推断接收者、顺序、权限或参数来源 |
| E1 | 当前设备对象类、ABI、getter/ivar快照 | 当前对象面真实存在 | 不能推断成功写路径 |
| E2 | 对成功第三方路径的被动实参/返回值观察 | 接收者、参数来源和调用顺序成立 | 不能证明MeiFlow主动调用拥有相同所有权 |
| E3 | MeiFlow最小单变量真机实验 | 该最小路径在本机成立 | 不能直接扩展到触摸、键盘或其他App |
| E4 | 打开、交互、关闭、异常和重复测试 | 当前版本功能可进入稳定链 | 仍需按iOS/App版本做adapter回归 |

任何Scene写入至少需要E2闭合其owner合同；会触发SpringBoard的路径必须从E3最小实验开始。

## 二、历史问题、根因与护栏

| 阶段 | 真机现象 | 当时错误假设或机制 | 修正与永久护栏 |
| --- | --- | --- | --- |
| 0.2.x | SpringBoard弹幕窗口在横屏被竖屏Scene裁剪 | 旋转view或fixed coordinate space可以突破Scene合成边界 | 弹幕renderer进入前台App已有业务window；永久禁止恢复SpringBoard手工旋转窗口 |
| 0.3.1 | 游戏连续崩溃、画面比例异常 | 在未知前台App中新建第二个`UIWindow`是无副作用的 | 只向已有host window添加不可交互view，不改变window拓扑 |
| 0.5.0–0.5.4 | 内容可见但原Settings顶部黑条跳动 | 改container bounds、排除level 10或替换container类可解决 | 根因是重复消费同一Scene context；外壳几何与Scene所有权必须分离 |
| 0.5.5 | 延迟后白屏，Scene进入`notReady/suspended` | 固定3秒等价于“目标已安全进入后台且surface可用” | 使用状态/对象门禁；固定延迟永远不能作为生命周期就绪条件 |
| 0.5.9 | FrontBoard断言、Safe Mode | `FBUpdateSceneTransaction`的`sceneToUpdate`可传`FBScene`对象 | 真机反汇编确认必须传identifier；所有私有调用先核对参数来源和ABI |
| 0.6.1 | direct activate触发`EXC_BREAKPOINT` | 有selector、通过legacy门禁且成对activate/deactivate就安全 | `FBScene` direct activate/deactivate永久禁止；`@try/@catch`捕获不了`SIGTRAP` |
| 0.6.2–0.6.4 | foreground/content/layer看似成立但仍白屏 | 单个processState、foreground flag或layer存在等于surface ready | readiness必须同时包含系统owner、client连接、presenter和真实渲染surface |
| 0.6.4 | 手工system scene view仍白屏 | 静态地址顺序可证明factory调用者，`hostRequester=nil` | 0.6.8运行时确认host由SpringBoard创建，requester是系统view controller；混淆控制流只作候选 |
| 0.6.5–0.6.7 | host进入window后manager仍为nil | `uiPresentationManager`属于system scene view，先attach再轮询即可 | 运行时确认manager属于`FBScene`；延长轮询不能补齐错误所有权 |
| 0.7.0 | presentation view和关闭稳定，但内容纯黑 | presenter创建成功等于App会发布独立Scene内容 | presenter只解决展示合同；独立Scene的系统创建/进程连接是另一合同 |
| 0.7.1 | SpringBoard主线程在workspace内部`SIGTRAP` | 复制Settings definition/client identity并换UUID可等价于目标App owner创建 | 永久禁止复制无关现存definition/parameters；不能把该失败外推成所有factory输入均不可用 |
| 0.7.2 | 不显示窗口，报告`frontboard-write-blocked` | 无；这是有意安全恢复 | 写入隔离已验收，作为后续版本熔断基线保留 |
| 0.7.3 | main manager/display identity闭合，provider getter为空 | `displayIdentity`在coordinator实例上；provider必须由同名getter返回 | display identity真实接收者是`SBMainDisplaySceneManager`；该manager是provider强候选，最终以initializer第三实参确认 |
| 0.7.4 | 16次TrollOpen `sceneHandle`、0次initializer；多个entity复用同一handle | 成功打开小窗必然现场调用entity initializer | 当前交互链消费既有handle；无initializer事件不是失败数据，不能据此确认第三实参或恢复写入 |
| 0.7.5 | 武装后重载立即Safe Mode | `mainDisplaySceneManager`在构造期仍是纯只读getter | 崩溃栈确认它进入`creatingIfNecessary:`并在manager初始化中SIGTRAP；启动期主动owner getter永久禁止 |
| 0.7.8 | initializer返回时`sceneIfExists=nil`，TrollOpen完整路径约1秒后出现微信Scene | 时间先后足以证明initializer触发Scene创建 | 这里只能证明相关性；必须用MeiFlow单变量实验验证因果 |
| 0.7.9 | 同样四实参构造entity后等待5秒仍无Scene，无Safe Mode | initializer四实参完整就等于owner创建合同完整 | initializer只建立entity/handle；缺少workspace override或process launch触发时，延长轮询不会生效 |
| 0.7.10 | TrollOpen三次创建成功，但启动候选0事件 | 所有候选hook为0等于候选链未调用 | 安装器实际因可选workspace类缺失整组提前返回；先证明hook已安装，才能解释0事件 |
| 0.7.11 | 长按微信后两次`SIGABRT`并进入Safe Mode | 原实现优先、ABI匹配的二次hook不会影响第三方事务 | 栈中直接出现MeiFlow的transaction `begin`旁路，随后`FBProcessManager copyWithZone:`异常；系统启动写链永久禁止叠加hook |
| 0.7.12 | 微信冷创建正常、无Safe Mode，危险hook均为false | 无；这是0.7.11后的安全恢复验收 | 稳定owner/initializer/242/243观察可以保留；启动链只做ABI和静态证据核对 |
| 0.7.13 | 最终Scene/settings/parameters均无helper或`applicationContext` | provider对象在Scene ready后仍可由最终Scene向下找到 | provider捕获的是启动前瞬时对象；成功Scene对象链扫描方向撤回 |
| 0.7.14 | 点击采集后TrollOpen左下角导航无法打开；0.7.14报告未生成 | 在SpringBoard主线程对全部类反复执行`class_getInstanceMethod`仍可视为无副作用只读扫描 | 扫描必须与交互期隔离；禁止在主线程全类查找方法，也不能把“未调用selector”写成完整安全结论 |
| 0.7.15 | 多次打开/关闭微信小窗正常，无新崩溃 | 全类后台扫描仍是确定真实对象身份的必要步骤 | 扫描已闭合直接方法归属：helper在`SBApplicationSceneHandle`，`applicationContext`在`SBWorkspaceTransitionRequest`；下一轮改为6个目标类 |
| 0.7.16 | request/context继承关系闭合，扫描约44ms，无崩溃 | `SBWorkspaceApplicationSceneTransitionContext`可能是request子类 | 它实际继承`SBWorkspaceTransitionContext`；request与application context必须分层建模 |
| 0.7.17 | schema 13完成，约348ms，无崩溃 | request存在initializer/setter即可自行拼装完整上下文 | factory归属`SBWorkspace`/`SBMainWorkspace`且ABI闭合；底层process链存在多插件改写，必须优先走workspace原生owner层 |
| 0.7.18 | schema 14完成、无Safe Mode；request自动填充applicationContext | factory能创建request就等于应继续研究builder/execute | TrollOpen静态引用只把request当applicationContext工厂；没有builder/execute/transaction/activation factory引用，路线改为按helper顺序逐个验证 |
| 0.7.19 | schema 15完成、无Safe Mode；返回context但actions=nil且无Scene | 首个helper返回context就等于产生了完整Scene参数 | context与parameters是两个阶段；nil actions不能被解释为失败，也不能凭空构造actions |
| 0.7.20 | schema 16完成、无Safe Mode；返回FBSMutableSceneParameters且无Scene | parameters对象出现就等于Scene启动参数已被应用 | helper只构造参数对象；没有process launch和Scene写入，参数存在不等于系统消费 |
| 0.7.21 | schema 17完成、无Safe Mode；返回FBMutableProcessExecutionContext且无Scene | process context非nil就等于进程已准备或启动 | 它仍是未消费的可变上下文对象；没有manager launch就不能推断进程状态 |
| 0.7.22 | schema 18完成、无Safe Mode；返回RBSEmbeddedAppProcessIdentity且无Scene | identity对象非nil就等于进程已启动或transaction可直接begin | identity只是未消费的启动身份；后台process状态未单独采集，不能从无Scene外推为绝对无进程活动 |
| 0.7.23 | schema 19完成、无Safe Mode；transaction成立、provider 0次调用且无Scene | initializer成功就等于provider返回/launch/transaction begin合同已成立 | initializer只复制/持有provider；真实provider内部仍会进入特殊ABI的process manager写链 |
| 0.7.24 | schema 20完成、无Safe Mode；manager对象同一、target process为nil且无Scene | manager类和getter ABI存在就等于微信已冷态且可安全launch | 已用对象同一性和processForIdentity真机闭合；仍不授权猜测特殊Vv launch返回 |
| 0.7.25 | schema 21完成、无Safe Mode；三个owner方法代码面完整 | `Vv24@0:8@16`中的`V`代表未知对象返回，可按对象读取；或可以直接调用transaction私有方法 | `V`是`oneway`限定符，真实返回仍为`void`；`_begin`/`_queue_launchProcess:`含内部状态机与断言，只能由系统owner驱动 |
| 0.7.26 | schema 22完成、无Safe Mode；3秒后process注册、无Scene、无可见界面 | manager launch成功就等于Scene启动合同完整 | 它只闭合进程层；Scene创建还依赖provider/transaction之后的系统消费 |
| 0.7.27 | schema 23完成、无Safe Mode；x0非空但启动前未匹配，3秒后process注册且无Scene | 运行时编码是void即可完全忽略调用端x0使用，或未匹配值可以直接当对象探测 | TrollOpen调用点立即retain x0；未知指针只保留为整数地址，不解引用 |
| 0.7.28 | schema 24完成、无Safe Mode；x0不等于延迟process或Scene | 非空x0就是transaction需要的目标进程对象 | x0可能是瞬时内部对象或void实现残留；没有类和owner证据不得解引用或复用 |
| 0.7.29 | schema 25完成、无Safe Mode；五项ivar合同完整闭合 | provider应返回process或Scene | `_executionContext`类型明确为`FBProcessExecutionContext`；`_process`是后续manager生成的独立字段 |
| 0.7.30 | schema 26完成、无Safe Mode；x0精确命中FBProcessExecutionContext，process注册但无Scene | 识别未知x0类必须直接调用Objective-C runtime，或manager返回的是process | VM读取ISA与libobjc mask足以有限分类；provider返回类闭合，process与Scene仍是两个阶段 |
| 0.7.31 | 公共begin正常返回、process注册、Scene仍为空，无Safe Mode | process launch transaction会自动补齐Scene | 进程事务只闭合process owner层；Scene使用独立factory/transaction链 |
| 0.7.32 | Definition完整、factory正常返回nil，无Safe Mode | 正确Definition等于完整factory参数 | TrollOpen还会mutableCopy parameters并设置screen-bounds frame；Definition与parameters必须分别闭合 |
| 0.7.33 | schema 29在factory前停止，无Safe Mode、无自动界面 | 邻近`mutableCopy`与`setFrame:`证明frame属于FBSMutableSceneParameters | 真机ABI确认parameters没有frame/setFrame:；混淆代码中的selector邻近不能替代接收者数据流 |
| 0.7.34 | schema 30闭合frame写回，factory仍正常返回nil，无Safe Mode | 手工得到同样settings最终值即等价于TrollOpen更新合同 | TrollOpen使用`updateSettingsWithBlock:`且同时设置display configuration；最终frame相同不代表输入合同完整 |
| 0.7.35 | schema 31在factory前安全停止；无Safe Mode、无自动界面 | Objective-C对象ABI只有裸`@`一种合法编码 | `displayConfiguration`真实编码为`@\"FBSDisplayConfiguration\"`，setter实参也带类名；这与裸`@`调用约定等价，但旧字符串全等门禁误拒绝 |
| 0.7.36 | settings/definition/factory输入闭合，factory正常返回nil；首次重载曾在`PTSettingsClassStructure`/`NSConcreteMapTable grow`出现一次堆损坏Safe Mode，重装重载及完整schema 32未复现 | 把一次非稳定启动崩溃直接归因Scene链，或把factory nil当失败 | 崩溃栈无MeiFlow Scene帧且采集未启动，保留为环境回归信号；factory nil按TrollOpen后继completion链解释 |
| 0.7.37 | schema 33完成、无Safe Mode、无自动界面；initializer/begin/completion ABI与三个输入ivar闭合 | 根`captureSuccess=true`却沿用旧status写成failed，或ABI闭合后直接跳到begin | status属于诊断状态机Bug，0.7.38纠正；下一变量仅在真实process completion内init，不为update transaction设置completion或begin |
| 0.7.38 | completion一次、initializer正常、process注册、无Scene/Safe Mode/自动界面；三个stored对象均为新快照 | 要求initializer原样持有mutable输入指针 | definition/parameters被固化为不可变对象，transition context也复制；指针不同比语义失败，下一版比较字段合同 |
| 0.7.39 | 三个独立不可变快照语义全部一致，captureSuccess=true；无Safe Mode、自动界面或新crash | 把mutable输入与stored快照指针不同继续当失败，或只看类名不比较字段 | definition三字段、settings display/frame、transition context类/actions逐项闭合后才允许进入begin |
| 0.7.40 | completion主线程一次、begin正常返回，同一handle同步生成同一个FBScene；无Safe Mode、自动界面或新crash | 把TrollOpen控制器的`setPendingSceneTransaction:`误当FrontBoard必需owner参数 | MeiFlow自行强持有transaction即可；系统Scene创建链已闭合 |
| 0.7.41 | completion内Scene身份、legacy、client process与presentation manager合同完整；5秒后Scene/process回收，无Safe Mode或自动界面 | 把最终`captureSuccess=false`等同于completion合同失败，或把Scene短暂存在等同于已建立展示租约 | 分阶段读取：completion合同已通过；延迟回收证明下一步必须在有效窗口内创建presenter并由session强持有owner链 |
| 0.7.42 | 首次冷态真实微信小窗出现、无Safe Mode并约8秒关闭；未清除微信后第二次无窗口，报告为现存Scene冷态门拒绝 | 把第二次覆盖后的`open-failed`误当首轮失败，或绕过门再创建第二个Scene | 冷态功能链已通过；报告必须按request区分多轮。热态只能复用系统owner已有handle/Scene，不得退回owner-less factory、direct activate/destroy或重复冷建 |
| 0.7.43 | 冷态画面正常；热态使用同一Scene/handle、presenter/view存在且正常关闭，但内容黑屏；无Safe Mode | 把“view存在”当成“surface有效”，或因黑屏退回重复冷建/direct activate | presenter只是消费入口；关闭后的client process、settings、layers和surface lease必须分阶段验证，不能从对象身份推导画面有效 |
| 0.7.44 | 热态同一PID仍running，但Scene为contentState 0/background、process visibility 1、layers 0；presenter激活2秒不改变 | 把黑屏归因presentation view，或继续调整窗口外壳 | 根因在presenter上游的client lifecycle；必须先恢复同一Scene surface再展示 |
| 0.7.45 | transaction安全完成并恢复foreground、visibility=2、contentState=1，但等待layer五秒后process退出 | 把layer作为presenter创建前的必要条件 | presenter是展示租约的一部分；前台客户端状态是前置门，layer应在presenter后观察，不能形成循环依赖 |
| 0.7.46 | 热态Presenter出现但黑屏；transaction后Scene为contentState 1/layers 0，并在0.5秒内失效，process同步停止 | Presenter展示租约足以替代冷态entity/process Owner执行链 | 黑屏不是外壳几何问题；必须延续精确Owner租约并验证process执行链，禁止继续调Presenter或盲等layer |
| 0.7.47 | 冷态正常；热态Owner租约全部匹配但无小窗，launch transaction直接completion且provider 0次 | 公共process launch transaction在冷态和已运行进程上会执行相同provider路径 | 已运行process会短路transaction；不能把completion当成provider已执行，必须记录provider/manager实际事件 |
| 0.7.48 | 冷态正常；热态Owner租约、handle、Scene和running process全部相同，但identifier-only transaction completion前后仍为background/contentState 0/layers 0，五秒后process停止 | 只要Owner被持续持有，修改现存Scene settings的foreground位就等于恢复完整客户端生命周期 | completion只证明事务结束；identifier-only update在此链上是无效更新。热态需重建Owner绑定的definition/parameters，不能继续加等待、调Presenter或强制manager launch |
| 0.7.49 | 冷态及连续六次热态均显示正常内容、无Safe Mode并约8秒关闭；六轮热态在158–241ms内将同一Scene/PID从background/contentState 0/layers 0恢复到foreground/contentState 2/layers 2 | 完整definition initializer可在不核对对象身份时安全替换Scene，或视觉成功可代替Owner证据 | completion后handle、identifier、Scene、entity和PID均保持同一；报告同时确认factory/process launch/identifier-only update/direct activation均未调用。每轮开始前均已自然回落后台/0层，连续复用基线通过；关闭的精确收敛耗时可后续只读量化 |

## 三、当前仍未闭合的合同

0.7.8已经确认：

- `+[SBSceneManagerCoordinator mainDisplaySceneManager] -> SBMainDisplaySceneManager`；
- `SBMainDisplaySceneManager -displayIdentity -> FBSDisplayIdentity`；
- entity initializer ABI为`@44@0:8@16B24@28@36`；
- 当前Settings Scene提供`FBApplicationProcess`、PID、`FBSceneClientHandle`和`RBSProcessHandle`；
- `SBMainDisplaySceneManager`方法面包含现有/创建Scene handle的行为。
- initializer实参依次为微信`SBApplication`、`false`、同一个`SBMainDisplaySceneManager`和同一个
  `FBSDisplayIdentity`；返回entity的handle约1秒后获得微信Scene；热分支复用同一handle/Scene。

schema 2的`success=true`只表示Scene与workspace采集成功，不表示owner合同完整；合同状态必须读取
`ownershipCompleteness`并结合被动实参证据，不能把报告顶层success当作写入准入条件。

0.7.12 schema 8进一步确认上述冷创建链在撤除危险hook后仍成立：同一handle约0.86秒后获得微信
`FBScene`，242/243均返回成功，且没有Safe Mode。TrollOpen arm64e静态证据还把启动链收敛为：

```text
process identity
  -> FBApplicationProcessLaunchTransaction(processIdentity, no-arg provider block)
  -> provider block: scene-settings helper(context, entity)
  -> FBProcessManager launchProcessWithContext:
  -> transaction begin / Scene ready
```

其中provider block签名为`@8@?0`，即无显式参数并返回对象；它捕获helper接收者、
`applicationContext`、entity和`FBProcessManager sharedInstance`。0.7.13证明这些对象不属于最终
Scene对象链。静态代码只确认TrollOpen路径包含`+[UIScreen mainScreen]`、`settings`、
`sceneIdentifier`和`mutableCopy`，尚不能证明screen派生对象与block helper接收者是同一对象。
0.7.15运行时方法表进一步确认三个helper直接定义在`SBApplicationSceneHandle`，`applicationContext`
直接定义在`SBWorkspaceTransitionRequest`。0.7.16又确认request与application scene transition context
是独立层；0.7.17闭合了workspace request factory的owner与ABI。0.7.18 schema 14又确认factory返回
`SBMainWorkspaceTransitionRequest`并自动填充`SBWorkspaceApplicationSceneTransitionContext`，workspace、
display configuration和display identity对象合同均成立。TrollOpen arm64e只引用request factory与
`applicationContext` getter，没有引用request builder、execute、transaction或application activation
factory，因此“继续研究完整builder”已从下一步撤回。

仍需确认：

- workspace override是否返回initializer产生的同一个entity；
- provider block中helper接收者是否就是initializer返回entity的`SBDeviceApplicationSceneHandle`，以及
  `SBWorkspaceApplicationSceneTransitionContext`的真实构造ABI；
- 冷分支Scene ready后TrollOpen内部242/243消费层对应的系统职责；
- 系统owner关闭新Scene的真实入口和完成条件。

## 四、0.7.4–0.7.27 观察与单变量验证护栏

0.7.4 已证明交互期handle复用；0.7.5证明启动期主动owner读取不安全。0.7.6只允许SpringBoard
正常启动后由设置按钮开启、时间和条数有上限的被动observer：

1. 观察TrollOpen调用完整entity initializer；observer先原样执行原实现。
2. 只记录四个实参的类、稳定对象关联标记、目标bundle、返回entity/handle类和caller image。
3. 不记录对象`description`、界面内容、聊天数据或地址原值。
4. 不由MeiFlow调用initializer，不调用`FBSceneManager create/destroy`，不更新Scene settings。
5. 不同时运行MeiFlow功能测试，避免把自身调用混入参考样本。
6. 任一对象来源未闭合时维持0.7.2写入熔断，不增加fallback。
7. 报告把`captureSuccess`与`ownerContractComplete`分开，后者在四实参和回收责任闭合前固定为false。
8. 禁止armed/respring采集；hook只在按钮触发后60秒采集，窗口外惰性转发，并由下一次respring移除。
9. TrollOpen两条`reuseExistingScene`方法只在运行时ABI与静态方法表确认的
   `B36@0:8@16@24B32`完全一致时安装；observer先执行原实现，不主动枚举handle。
10. 0.7.8系统方法hook只允许在设置按钮触发后安装，且仅记录`TrollOpenJB.dylib` caller；所有原实现
    优先执行。禁止把“安装hook”改成dylib构造期主动调用`mainDisplaySceneManager`。
11. 候选hook必须逐类、逐方法、逐ABI安装；可选workspace类缺失不得阻断process identity、launch
    transaction、UIApplication或Scene工厂观察，也不得把“0事件”解释成“该链未调用”。
12. `FBSceneManager createScene...`只允许读取方法面和ABI，不再安装旁路；0.7.1已证明MeiFlow主动调用
    同一工厂会触发workspace断言，0.7.11又证明观察hook也可能改变第三方调用链。
13. 0.7.11证明“先调用原实现”的方法替换仍可能改变多插件hook顺序。禁止再hook
    `FBApplicationProcessLaunchTransaction begin`、`FBProcessManager launchProcessWithContext:`、
    `UIApplication launchApplicationWithIdentifier:suspended:`或`FBSceneManager createScene...`。
14. transaction initializer的真机ABI是`@32@0:8@16@?24`，第二实参必须是block。将其写成普通对象
    不只是报告误差，会让事务在复制execution context provider时向错误对象发送`copyWithZone:`。
15. 0.7.13只允许从TrollOpen已经返回的成功Scene读取`settings`、`clientSettings`、`parameters`、
    `transitionContext`及其精确无参对象getter；只记录候选helper的方法归属和ABI。禁止调用任何helper，
    禁止创建provider block或launch transaction，禁止用“selector存在”替代真实接收者证据。
16. 0.7.14已证明“无selector调用”并不等于“无运行时副作用”：同步全类
    `class_getInstanceMethod`扫描发生在报告初始化之前，点击后旧schema 9仍未被替换，TrollOpen导航随即
    失效。永久禁止在SpringBoard主线程做全类方法查找，也禁止在TrollOpen交互窗口内扫描运行时。
17. 0.7.15只允许在60秒observer结束后，从后台通过`objc_getClassList`和`class_copyMethodList`读取每个类
    已直接安装的方法表，再用`dladdr`记录IMP镜像。不得使用`class_getInstanceMethod`补查继承方法，不得
    调用`displayConfiguration`、`transitionContext`、`applicationContext`或三个helper。
18. 0.7.16取消全类枚举，只通过`objc_lookUpClass`定位6个明确候选，再用`class_copyMethodList`读取
    相关直接方法和`class_getSuperclass`读取继承关系。不得因类继承关系或selector共现推断对象指针相同。
19. 0.7.17只允许在交互窗口结束后枚举八个目标类，并在全类直接方法表中精确匹配
    `createRequestWithOptions:displayConfiguration:`一个selector。不得调用factory、workspace、process
    identity、transaction或manager方法。
20. 0.7.18把主动面限制为稳定observer结束后的单次workspace request构造：必须先核对
    `sharedInstanceIfExists`、`mainScreen`、`displayConfiguration`和factory的精确ABI，使用options=0，
    同步落盘`about-to-call-request-factory-only`后才调用。只允许读取request的workspace、display
    configuration、display identity、applicationContext和main-workspace标记；禁止builder、execute、
    requestTransition、launch transaction、process manager、entity initializer及任何Scene写入。
21. 0.7.19是主动单变量实验，禁止安装owner/initializer/242/243及process观察Hook。只允许在60秒后
    同时通过Settings后台门和微信无现存Scene门，再按已确认四实参构造entity/handle；必须确认
    `sceneIfExists=nil`并同步写入checkpoint后，才调用一次
    `_createApplicationSceneTransitionContextFromContext:entity:`。返回context/actions只读；禁止
    `addActions:`、`_createParametersFromTransitionContext:entity:`、process execution helper、
    `FBProcessManager`、request执行或FrontBoard Scene工厂。报告状态不得再把“策略性禁用Hook”误记为
    `hook-install-failed`。
22. 0.7.20必须先重放schema 15并确认首个helper返回context、actions仍为nil、handle仍无Scene。
    actions非nil时不得调用`addActions:`或第二个helper；actions为nil时明确跳过`addActions:nil`，只允许
    调用一次精确ABI的`_createParametersFromTransitionContext:entity:`。调用前同步落盘，调用后只读取
    返回对象与`sceneIfExists`；process execution helper、launch transaction、process manager和Scene写入
    继续禁止。
23. 0.7.21必须先确认schema 16的`FBSMutableSceneParameters`非nil且handle仍无Scene，再以同一个
    `SBDeviceApplicationSceneHandle`、request applicationContext和entity调用一次
    `_createProcessExecutionContextFromContext:entity:`。调用前同步落盘，调用后只记录返回对象与
    `sceneIfExists`。禁止获取`FBProcessManager sharedInstance`、构造provider block/process identity/launch
    transaction、调用`launchProcessWithContext:`或`begin`，也禁止Scene factory与workspace写入。
24. 0.7.22必须先重放schema 17并确认`FBMutableProcessExecutionContext`非nil、handle仍无Scene，才允许
    调用一次`+[RBSProcessIdentity identityForEmbeddedApplicationIdentifier:]`，ABI必须精确为
    `@24@0:8@16`且输入固定为微信bundle ID。调用前同步落盘，调用后只记录返回类/匿名token与
    `sceneIfExists`。禁止构造或复制provider block、初始化launch transaction、获取process manager、调用
    `launchProcessWithContext:`/`begin`、执行workspace request或写Scene。
25. 0.7.23必须先重放schema 18并确认identity属于`RBSProcessIdentity`类族、handle仍无Scene。只允许构造
    一个签名为`@8@?0`、无参数对象返回的非启动哨兵provider；若被意外调用，它只计数并返回nil。transaction
    initializer ABI必须精确为`@32@0:8@16@?24`，调用前同步落盘。成功标准是返回
    `FBApplicationProcessLaunchTransaction`类族对象、provider调用次数为0且仍无Scene。禁止调用`begin`、
    获取/调用`FBProcessManager`、调用`launchProcessWithContext:`、执行workspace request或写Scene。
26. 0.7.24必须先重放schema 19并确认transaction成立、哨兵provider 0次调用且handle仍无Scene。只允许
    读取`FBProcessManager +sharedInstanceIfExists`、`+sharedInstance`与`-processForIdentity:`，ABI依次必须为
    `@16@0:8`、`@16@0:8`和`@24@0:8@16`。若ifExists为nil则禁止调用可能创建实例的sharedInstance；
    非nil时两个getter必须返回同一对象。`processForIdentity:`输入复用schema 18 identity，返回非nil表示
    微信并非本次实验要求的冷态，必须停止。禁止调用`launchProcessWithContext:`、`begin`或任何Scene写入。
27. 0.7.25必须先重放schema 20并确认两个manager getter对象同一、`processForIdentity:`为nil且handle仍
    无Scene。只允许对三个明确Method的IMP做ptrauth strip、可读VM区间核对和有界字节复制：
    `FBProcessManager launchProcessWithContext:`最多1024字节，transaction `_begin`最多768字节，
    `_queue_launchProcess:`最多1024字节。禁止执行selector、替换方法、全类扫描、launch、`begin`或Scene写入。
28. 0.7.26必须先重放schema 21并再次通过Settings后台、微信无Scene、manager singleton同一及
    `processForIdentity:`为nil的冷态门。`Vv24@0:8@16`只允许解释为`oneway void`，以
    `void(id, SEL, id)`且第三实参为已确认`FBMutableProcessExecutionContext`的方式调用manager一次。
    调用前同步落盘并用generation阻止重复；禁止直接调用transaction `_begin`/`_queue_launchProcess:`、
    执行workspace request或直接写Scene。调用返回后只允许延迟读取`processForIdentity:`和同一handle。
29. 0.7.27必须先重放schema 22同一单次launch合同。调用端返回类型只改为整数宽度的原始x0捕获，调用
    参数、次数和所有冷态门保持不变。捕获值只允许和当前仍存活的application/context/entity/handle/
    process identity/manager等对象做指针等同性比较；非零且未匹配时不得调用`object_getClass`、retain、
    release或任何selector。仍禁止直接transaction `begin`、request执行及Scene写入。
30. 0.7.28必须重放schema 23的同一门禁、参数和唯一一次manager launch。原始x0只允许以整数地址跨越
    3秒延迟，并与`processForIdentity:`届时返回的真实process及同一handle的Scene做指针等同性比较。
    比较本身不授权对x0调用`object_getClass`、retain/release或selector；仍禁止新增launch、直接
    transaction `begin`、request执行及Scene写入。
31. 0.7.29不得再次调用manager launch。只允许读取`FBApplicationProcessLaunchTransaction`及父类的直接
    ivar表、`_begin`前0xd4字节和五个由ADRP+LDRSW引用的32位ivar-offset全局；禁止全类扫描、provider
    调用、transaction `_begin`、request执行或Scene写入。任何未匹配偏移必须报告partial并停止。
32. 0.7.30必须先重放schema 25并确认五项ivar合同；随后只允许一次已验收manager launch。原始x0先做
    ptrauth strip，再用`vm_region_64`和`vm_read_overwrite`读取一个ISA word；类地址只能通过libobjc导出的
    isa class/magic mask解码，并与`FBProcessExecutionContext`、`FBMutableProcessExecutionContext`、
    `FBProcess`、`FBApplicationProcess`四个有限Class指针比较。禁止`object_getClass`、retain/release、
    selector、provider调用、transaction begin或Scene写入。
33. 0.7.31必须先确认schema 26的有限ISA分类精确命中`FBProcessExecutionContext`，再以同一handle、
    applicationContext和entity创建真实无参provider。provider只允许一次helper和一次manager launch，
    x0再次通过同一类合同后才可返回。只对已初始化transaction调用一次继承的公共`begin`；禁止安装任何
    系统方法Hook、直接调用私有`_begin`/`_queue_launchProcess:`、执行workspace request或直接Scene factory。
    begin前同步落盘；5秒后必须把process注册与同一handle Scene分别报告，不得把其中一项代替另一项。
34. 0.7.32必须使用新handle的`sceneIdentifier`、同一微信`processIdentity`和
    `UIApplicationSceneSpecification`构造全新`FBSMutableSceneDefinition`，并复用handle helper生成的
    `FBSMutableSceneParameters`。setter后必须通过getter对象同一性复核，factory前同步落盘且全局只允许
    一次调用。返回事务只允许读取类、`begin`/`setCompletionBlock:` ABI并保留5秒；禁止安装completion、
    调用`setPendingSceneTransaction:`、begin任何transaction、启动process或显示窗口。
35. 0.7.33保留了schema 28正确Definition，但把`frame/setFrame:`错误归给helper parameters本体。真机
    schema 29确认`FBSMutableSceneParameters`只有`mutableCopy`，没有frame getter/setter；严格ABI门在factory
    前停止。这证明“同一混淆方法中selector相邻”不足以确认接收者，必须同时还原对象层级。
36. 0.7.34只允许`parameters mutableCopy -> settings -> settings mutableCopy -> setFrame: -> parameters
    setSettings:`这一条纠正链。parameters的`settings/setSettings:`、settings副本的`frame/setFrame:`与CGRect
    ABI必须逐项精确匹配，写回后必须从parameters再次取得settings并核对frame。任何不匹配都在factory前停止；
    禁止同时加入`setDisplayConfiguration:`、completion、pending owner或transaction begin。
37. schema 30确认上述手工frame链结果正确，但factory仍返回nil。进一步确认`0x101528`是
    `updateSettingsWithBlock:`的block invoke：x0为block、x1为系统提供的mutable settings，capture `+0x20`
    来自`UIScreen.displayConfiguration`，capture `+0x38`起是bounds；block的唯一Objective-C写调用为
    `setDisplayConfiguration:`与`setFrame:`。0.7.35必须走该原生update入口，block只允许同步调用一次且必须在
    主线程；两个字段写入和parameters最终settings回读都通过后才允许单次factory。completion/pending/begin
    继续禁止。
38. schema 31确认`updateSettingsWithBlock:`同步在主线程调用一次，mutable settings类为
    `UIMutableApplicationSceneSettings`。其display configuration getter/setter的runtime encoding包含
    `FBSDisplayConfiguration`类限定名；旧门禁将它与裸`@`错误判为不同调用ABI并在factory前停止。0.7.36只允许
    这两个selector接受裸对象或该精确类限定对象编码；禁止改成删除限定名后全局比较、忽略参数偏移或放宽其他
    方法合同。
39. schema 32确认所有settings与Definition合同完整，factory一次调用且正常返回nil。结合TrollOpen静态链，
    Scene侧真正的transaction是在process launch transaction completion内通过
    `FBUpdateSceneTransaction initWithSceneDefinition:parameters:transitionContext:`构造；禁止继续要求factory
    同步返回transaction，也禁止因nil重复增加parameters字段或猜测pending receiver。
40. 0.7.36首次安装重载曾在SpringBoard启动约2.7秒后出现一次`NSConcreteMapTable grow`/`free_small_botch`
    堆损坏，fault queue为`UISApplicationSupportService`，栈落在`PTSettingsClassStructure`，且当时preferences仍是
    schema 31、采集链尚未执行。重装后重载稳定，schema 32完整运行且无新崩溃。该事件不得伪装成已定位的
    MeiFlow Scene Bug，也不能据一次未复现就宣称彻底排除；后续每版继续记录重载结果并按新crash timestamp复查。
41. schema 33确认`FBUpdateSceneTransaction` initializer精确ABI为`@40@0:8@16@24@32`，`begin`为
    `v16@0:8`，completion setter为`v24@0:8@?16`；ivar表直接包含`_definition`、`_parameters`和
    `_transitionContext`。根`captureSuccess=true`但status写成failed，是结束逻辑仍只接受factory同步返回transaction
    的诊断状态机Bug，不影响嵌套合同；0.7.38必须改按process transaction observation pending判定。
42. TrollOpen completion的三个捕获来源已由寄存器确认：factory同一definition在block `+0x20`、同一mutable
    parameters在`+0x28`、application scene transition context在`+0x30`。0.7.38只允许在已验证process launch
    transaction completion内调用一次update initializer并以ivar对象同一性验收；禁止把initializer提前到factory
    返回点，禁止为update transaction安装completion或调用`begin`。completion可能异步，写报告时必须合并而不是
    用主线程旧快照覆盖completion字段。
43. schema 34确认completion恰好一次且在主线程，update initializer正常返回`FBUpdateSceneTransaction`，没有
    Scene；5秒后微信process注册。`_definition`从`FBSMutableSceneDefinition`变为新的`FBSSceneDefinition`，
    `_parameters`从`FBSMutableSceneParameters`变为新的`FBSSceneParameters`，`_transitionContext`也为同类新对象。
    这是initializer建立不可变快照的直接证据，旧`storedInputsMatch`指针门禁属于诊断Bug。0.7.39不得简单删除
    验收，而要比较definition identity/clientIdentity/specification、settings displayConfiguration/frame和
    transition context class/actions；在语义合同闭合前继续禁止update completion和`begin`。
44. schema 35确认上述三组快照语义全部一致且对象确实各自独立，`captureSuccess=true`；用户确认无Safe Mode、
    无自动微信界面，采集时段无新增SpringBoard crash。静态链又确认completion setter与公共begin作用于同一
    update transaction；`setPendingSceneTransaction:`则是TrollOpen控制器自己的强引用属性。0.7.40不得调用
    第三方pending setter，也不得把completion和begin拆成缺少回调的实验；只允许自持有transaction、安装
    观察completion后begin一次，presenter/窗口/activation/关闭继续隔离。
45. schema 36确认update completion主线程一次、公共begin正常返回，并在同一handle同步产生稳定微信`FBScene`；
    process同时注册，用户确认无Safe Mode和自动界面，且无新crash。没有自动界面正是未创建presenter的预期，
    不能据此否定Scene创建成功；反过来也不能从`FBScene != nil`直接推断presentation manager/client/surface均已
    ready。0.7.41先只读闭合这些边界，完成后应停止继续扩张诊断observer，把owner链提取到正式session provider。

0.7.9的E3实验已在`owner-scene-timeout`结束，证明四实参合同并不包含Scene创建触发。0.7.10恢复为
只读E2观察：仍只允许SpringBoard正常启动后由设置按钮安装、60秒有界、原实现优先，并按微信
application/process identity和已观察transaction对象过滤。其真机报告暴露了“候选类全有或全无”的
安装缺陷，因此0次启动事件作废。0.7.11进一步证明系统启动写链不能通过二次hook观察；两份崩溃栈均
直接经过`MFObservedProcessLaunchTransactionBegin`，随后以`FBProcessManager copyWithZone:`异常终止。
0.7.12撤销这些方法替换，仅保留ABI表面扫描，并已通过一次冷创建无Safe Mode验收。0.7.13继续使用
相同hook集合，但最终Scene扫描已被真机否定。0.7.14在采集开始前同步扫描全部类，导致报告初始化未执行
且TrollOpen导航失效；该实现已撤回。0.7.15先完成稳定observer，60秒后才在后台枚举直接方法表，并已
通过多次微信小窗开关真机验收。0.7.16进一步缩小为6个目标类。
schema 12确认request与application scene transition context属于两个独立层级；schema 13进一步闭合
workspace request factory及process ABI，并暴露多插件共同改写底层process链。0.7.18只验证原生factory
是否自动填充request对象合同，schema 14已确认成立。0.7.19又确认第一个application-scene context helper
返回`UIApplicationSceneTransitionContext`但actions为空且不创建Scene。0.7.20只把第二个parameters helper
提升为E3最小实验，schema 16确认返回`FBSMutableSceneParameters`且不创建Scene。0.7.21只把
process-execution-context helper提升为E3；报告闭合前不得构造provider block、处理非空actions、调用
process manager/launch、workspace override、直接Scene工厂或未经验证的热分支fallback。schema 17已确认
第三个helper返回`FBMutableProcessExecutionContext`且不创建Scene；0.7.22又确认process identity factory返回
`RBSEmbeddedAppProcessIdentity`且没有Scene。0.7.23确认transaction initializer会复制/持有provider但不调用
它。0.7.24先闭合process manager singleton与冷态process只读基线；`launchProcessWithContext:`的特殊
`Vv24@0:8@16`返回/副作用、`begin`和Scene ready仍继续隔离。schema 20已确认manager对象同一、target
process为nil且无Scene；0.7.25代码快照已把首个写入口收敛到manager，而不是transaction私有方法。
0.7.26已确认manager一次launch会注册微信process但不会连带产生Scene。0.7.27确认TrollOpen调用端实际
继续使用的x0非空且不匹配启动前对象；schema 24进一步确认它不是延迟process或Scene。0.7.29只读解析
transaction如何保存provider返回值；schema 25已确认其类型为`FBProcessExecutionContext`，schema 26又
确认manager x0满足该类型合同。schema 27又确认公共launch transaction只能注册process，不能创建Scene。
静态调用点随后闭合了TrollOpen的新definition构造、Scene factory返回事务以及process completion block的
分层顺序。0.7.32因此只开放正确参数的单次factory返回验证；返回事务的completion/pending/begin仍禁止。
