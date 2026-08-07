# TrollOpen 技术参考边界

更新时间：2026-08-07
核对对象：设备已安装 `com.charlieleung.trollopenjb` 1.3.7（arm64e）
核对方式：dpkg 包文件、PreferenceLoader 配置、Mach-O 依赖和符号的只读静态检查

## 一、结论

TrollOpen 是 MeiFlow 在 iOS 上实现真 App 小窗时的技术路线参考，不是产品 UI 参考。
MeiFlow 的窗口外观、入口、动画、贴边、联系人头像条和会话切换仍以 Flyme 小窗为准。

设备上的 TrollOpen 越狱版并非只有扇形快捷启动器。它还包含真实分屏/浮窗能力，主 dylib
只注入 `com.apple.springboard`，并引用 SpringBoard、FrontBoard、FrontBoardServices 和
RunningBoardServices。它因此适合用于核对以下系统边界：

- 目标 App Scene 的创建、复用和更新事务；
- 多窗口调度、前后台保护与 Scene 销毁清理；
- Scene 显示比例、虚拟屏幕和方向；
- 小窗键盘 host、焦点与转发；
- 通知、App 切换器和桌面图标进入分屏的系统入口。

## 二、设备包证据

### 注入边界

`TrollOpenJB.plist` 的过滤器只有：

```text
Bundles = (com.apple.springboard)
```

另有独立的 Camera 和 Keyboard dylib，说明主 Scene/窗口调度与应用侧键盘、相机适配被拆分，
不能把所有能力误认为都在同一个 SpringBoard overlay 中完成。

### 主 dylib 系统依赖

Mach-O 依赖包含：

- `SpringBoard.framework`
- `FrontBoard.framework`
- `FrontBoardServices.framework`
- `RunningBoardServices.framework`
- UIKit、QuartzCore、IOSurface

可核对的导入类/符号包含 `FBSceneManager`、`FBUpdateSceneTransaction`、
`FBSMutableSceneDefinition`、`FBSSceneIdentity`、`FBSSceneClientIdentity`、
`SBSceneManagerCoordinator`、`SBDeviceApplicationSceneEntity`、`FBProcessManager`、
`FBApplicationProcessLaunchTransaction`、`SBWorkspace`、`SBWindowScene` 和
`RBSProcessHandle`。主二进制没有导入`RBSAssertion`，因此不能把其保活简化为“申请一个裸
RunningBoard assertion”。这些符号只能证明系统边界，不等价于已经确认具体调用顺序。

### 分屏配置

`SplitSettings.plist` 明确包含：

- 单窗口模式、在线窗口上限与布局位置/缩放持久化；
- 原始、16:9、4:3、5:3 和自定义 Scene 比例；
- 禁用比例调节、禁用虚拟屏幕；
- 键盘外置、键盘规避和横屏内置键盘；
- 通知横幅点击/长按/下滑进入分屏；
- App 切换器卡片下滑、桌面图标手势进入分屏；
- 小窗缩放、圆角、光晕、拖动、全屏、关闭和贴边关闭。

配置文件同时明确警告：修改比例可能造成黑边、键盘或全屏显示问题。这与 MeiFlow
0.5.0–0.5.5 遇到的黑条、比例和 Scene 生命周期问题属于同一风险域，不能靠提高权限解决。

## 三、与 0.5.6 真机证据的对应关系

MeiFlow 0.5.6 已观察到 Settings Scene 退后台后的顺序：

1. Scene 从 foreground 进入 inactive；
2. workspace 将其移到 background，并短暂持有 `ForegroundNonFocal` assertion；
3. Scene 进入 `notReady`，随后 layer 数量从 2 变为 0；
4. assertion 释放，进程进入 suspended。

这说明 direct `_UIContextLayerHostView` 只是画面消费者，不能独立维持 Scene 生命周期。
TrollOpen 对 `FBUpdateSceneTransaction`、Scene definition、workspace transition 和生命周期
action 的引用，与下一阶段应验证的系统所有者边界吻合。优先级应是 Scene/workspace 事务，
而不是先手工创建一个脱离系统状态机的 RunningBoard assertion。

## 四、允许参考与禁止照搬

允许参考：

- SpringBoard-only 的主控制面；
- Scene 创建、更新、复用和销毁的职责划分；
- workspace 事务驱动 assertion 的思路；
- 键盘单独适配和异常 App 排除机制；
- 通知进入小窗、单窗口调度和对称清理的产品入口边界。

禁止照搬：

- 混淆类和专有方法的实现；
- 未经 ABI 验证的私有 selector；
- 默认强制 Scene 比例或虚拟屏幕；
- 通过永久 foreground、无界 assertion 或吞掉系统后台事务来保活；
- TrollOpen 的扇形菜单、光晕和四角交互条作为 MeiFlow 的视觉方案。

## 五、下一步验证顺序

1. `FBUpdateSceneTransaction initWithSceneToUpdate:...`只能传Scene identifier；0.6.0已证明
   正确字符串参数不再触发0.5.9断言，禁止恢复“传FBScene对象”的旧调用。
2. 0.5.11 已确认 Settings 实际 `FBScene._client/_clientProvider` 都是 `FBWorkspace`，且
   `isLegacy=1`；`FBSWorkspaceScenesClient` 只是存在，并非该Scene的实际client。
3. 0.6.1直接`FBScene activateWithTransitionContext:`已在FrontBoard内部触发断言和Safe Mode，
   该路径永久禁止；0.6.2/0.6.3已恢复安全identifier事务和实态关闭。
4. TrollOpen 1.3.7 arm64e静态调用链曾显示entity、sceneHandle、system scene view与两个相同方向
   参数，但因控制流混淆，不能据地址顺序推断factory的直接调用者或`hostRequester`。0.6.8运行时已
   确认system scene view由SpringBoard创建，`hostRequester`实际是
   `SBDeviceApplicationSceneViewController`；此前`hostRequester=nil`结论撤回。
5. 0.6.8运行时确认TrollOpen直接在`UIScenePresentationManager`上按微信独立Scene ID创建
   `_UIScenePresenter`，且成功链未调用`SBDeviceApplicationSceneView -uiPresentationManager`。
   反汇编中的`scene` stub表明manager来自某个Scene对象，0.6.9继续只读锁定完整对象链。
6. 正式实现必须由Scene presenter驱动系统host controller/view生成，不能继续手工创建host后从host
   查询manager。Flyme外壳与头像条仍完全独立于TrollOpen视觉实现。
7. 0.7.0真机证明后台默认Scene虽能产生系统presentation view，但不保证App渲染表面。
   静态调用点确认TrollOpen包含`identityForIdentifier:`、`setIdentity:`、
   `setClientIdentity:`、`setSpecification:`和`createSceneWithDefinition:initialParameters:`，但不能据此
   把这些调用简化为“复制现有definition并换UUID”。0.7.1这样实现后，真机崩溃栈确认
   `FBSceneManager createSceneWithDefinition:initialParameters:`在workspace内部触发SIGTRAP。
   修正结论：TrollOpen同时出现完整scene entity initializer、process identity启动链、scene handle provider、
   main display scene manager和display identity；entity合同与process启动合同必须分开，以运行时对象链验证，
   selector存在只证明能力面，不证明当前调用者拥有写权限或满足内部断言。
8. 0.7.3只读报告确认`+[SBSceneManagerCoordinator mainDisplaySceneManager]`返回
   `SBMainDisplaySceneManager`，且`displayIdentity`由该对象返回`FBSDisplayIdentity`。该manager
   没有`sceneHandleProvider` getter/ivar，但其真实方法面包含`existingSceneHandleFor...`和
   `fetchOrCreateApplicationSceneHandleForRequest:`，因此“manager对象本身作为provider”是强候选。
   这仍不是实参级确认：下一次只能被动观察TrollOpen成功调用完整entity initializer时的四个实参，
   观察器必须原样调用原实现，不得由MeiFlow自行触发initializer或Scene工厂。
9. 0.7.4将该边界实现为用户触发的30秒观察器：initializer及关联`sceneHandle`均先执行原实现，
   报告使用匿名token并直接标记第三/第四实参与0.7.3 main-display基准对象是否同一。该诊断包只用于
   闭合成功参考路径，不授权恢复任何FrontBoard写入。
10. 0.7.4真机报告在微信打开、全尺寸浮动布局切换到小窗并关闭的操作中，捕获16次由
    `TrollOpenJB.dylib`发起的entity `sceneHandle`读取，但完整initializer为0次。多个不同entity token
    返回同一个handle token，说明这段交互复用既有外部应用Scene handle；initializer更可能位于
    SpringBoard/TrollOpen启动期、首次无handle路径或其他稀有分支，不能再假定每次打开都会调用。
11. 静态方法表进一步确认`TOJBClass012`实现两条
    `TOJBMETHOD242/243:sceneHandle:reuseExistingScene:`，精确ABI均为
    `B36@0:8@16@24B32`。0.7.5因启动期主动读取main-display owner触发SpringBoard断言，未进入
    两条交互hook安装，后续操作没有0.7.5样本。0.7.6改为系统正常启动后由设置按钮旁路这两个方法，
    记录request、传入handle、复用BOOL及原返回值；不观察initializer，也不主动调用
    `mainDisplaySceneManager`、`externalApplicationSceneHandles`或任何Scene写接口。
12. 0.7.7用15秒间隔得到两组事件：10.43秒对应普通点击后分屏，31.92秒对应长按直达。两组均为
    外层242深度1、内层243深度2，复用同一微信Scene ID与同一handle；`sceneIfExists`与Scene实参
    指针相同。两种入口因此共享existing-handle消费链。
13. 0.7.8不再重复入口测试，而在用户划掉微信后观察冷/热两次长按。它只旁路TrollOpen实际调用的
    `mainDisplaySceneManager`、`externalApplicationSceneHandles`、`displayIdentity`、`sceneIfExists`
    和完整entity initializer，记录返回对象与caller镜像偏移；不主动调用任何owner或Scene工厂接口。
14. 0.7.8冷样本确认完整initializer实参依次为微信`SBApplication`、`false`、此前getter返回的同一个
    `SBMainDisplaySceneManager`和同一个`FBSDisplayIdentity`。entity立即返回同一handle，但
    `sceneIfExists`先为nil，约1秒后变为微信Scene；热样本从external handles找到并直接复用同一
    Scene/handle，不再次调用initializer。0.7.9只实现该冷分支，热复用与owner Scene销毁继续分开验证。
15. 0.7.23 schema 19已主动确认transaction initializer只复制/持有provider，构造阶段不会调用block或创建
    Scene。再次核对arm64e `+0x105588`可见provider先调用第三个helper，再以返回context调用block捕获的
    `FBProcessManager launchProcessWithContext:`；该方法当前运行时编码为`Vv24@0:8@16`。0.7.24已只读确认
    manager singleton对象同一、微信process为nil且无Scene；0.7.25代码面又确认首个`V`是`oneway`限定符，
    返回仍为`void`，而transaction `_begin`/`_queue_launchProcess:`属于内部状态机。0.7.26因此只进入一次
    manager owner入口，不直接调用transaction私有方法。schema 22确认3秒后process注册但无Scene。
16. 重新读取设备上`TrollOpenJB 1.3.7`的arm64e切片：provider invoke在`+0x1055a8`调用
    `launchProcessWithContext:`的objc stub，紧接`+0x1055b0`调用`objc_retainAutoreleasedReturnValue`。
    因而“运行时编码为oneway void”不能推出“TrollOpen忽略x0”；它的编译期原型明确把x0当对象。
    schema 23确认原始x0非空且不匹配启动前已知对象，schema 24又确认它不等于延迟注册的
    `FBApplicationProcess`或Scene。TrollOpen混淆provider中存在“retain后丢弃”和“retain后保存为block返回”
    两条分支；schema 25确认FrontBoard `_begin`把provider返回值存入类型为`FBProcessExecutionContext`的
    `_executionContext`，随后`_queue_launchProcess:`由manager消费并生成独立`_process`。schema 26已通过
    VM读取与ISA mask确认manager x0精确命中`FBProcessExecutionContext`。0.7.31据此复刻同一provider序列，
    并只对自建launch transaction调用一次公共`begin`；不直接调用私有transaction方法。
17. 0.7.31 schema 27真机确认上述公共begin只注册微信process，同一handle仍无Scene。继续解码arm64e
    selector stub后确认`+0xfd2d8`是`setCompletionBlock:`、`+0xfd2e0`是process launch transaction的
    `begin`。Scene侧调用`FBSMutableSceneDefinition definition`后依次执行
    `identityForIdentifier:`/`setIdentity:`、`identityForProcessIdentity:`/`setClientIdentity:`、
    `UIApplicationSceneSpecification specification`/`setSpecification:`，再调用
    `FBSceneManager createSceneWithDefinition:initialParameters:`。这条证据将process transaction与Scene
    transaction明确拆成两层，也解释了复制Settings definition的0.7.1为何不能代表TrollOpen路径。
18. completion block静态流内还出现`setPendingSceneTransaction:`与Scene transaction公共`begin`。后续ObjC
    metadata与setter实现确认pending属性属于TrollOpen自己的`TOJBClass012`控制器，只负责强持有其事务，不是
    FrontBoard initializer的额外owner参数。MeiFlow不得调用该第三方方法；应以自身强引用表达同一生命周期。
19. schema 28真机确认新definition三字段与factory ABI全部正确，但factory正常返回nil。0.7.33曾根据直接
    调用图把`setFrame:`归给helper parameters；schema 29真机确认`FBSMutableSceneParameters`没有
    `frame/setFrame:`，探针在factory前安全停止。进一步还原寄存器来源后，已知selector与对象层级更符合
    `parameters -> settings -> mutableCopy -> setFrame: -> parameters setSettings:`：frame属于settings副本，
    不是parameters本体。0.7.34只在全部ABI与写回frame验证通过时复刻该层级；`setDisplayConfiguration:`、
    completion、pending owner和transaction begin继续隔离。
20. schema 30确认settings副本与parameters最终frame均为main-screen bounds，但factory仍正常返回nil。
    继续还原`0x101528`函数入口确认它遵循block invoke ABI：x0是block对象，x1是
    `UIMutableApplicationSceneSettings`；block从capture `+0x20`读取此前由`UIScreen -displayConfiguration`
    得到的对象，从capture `+0x38`读取bounds，并只调用`setDisplayConfiguration:`与`setFrame:`。调用方先在
    `FBSMutableSceneParameters`上执行`updateSettingsWithBlock:`。因此0.7.35改为复刻该精确API和数据源，
    不再以手工`settings mutableCopy/setSettings:`替代参考路径。
21. schema 31确认该update block同步、主线程且只进入一次；真机mutable settings上的
    `displayConfiguration`编码为`@\"FBSDisplayConfiguration\"16@0:8`，setter编码为
    `v24@0:8@\"FBSDisplayConfiguration\"16`。这两个带类名对象编码与裸对象调用约定相同；0.7.35因字符串
    全等校验过严在factory前停止。0.7.36只对这两个selector接受裸对象或上述精确限定编码，不改变数据流、
    Definition、factory次数或transaction隔离边界。
22. schema 32确认settings、Definition和factory输入全部成立，factory调用一次、正常返回nil且未立即产生Scene。
    这不能再解释为factory失败：TrollOpen `+0xfd2d8/+0xfd2e0`对process launch transaction依次调用
    `setCompletionBlock:`与`begin`；其completion invoke位于`+0x105b64`，内部引用的真实类是
    `FBUpdateSceneTransaction`，initializer selector为
    `initWithSceneDefinition:parameters:transitionContext:`，四个对象实参依次为receiver、definition、parameters、
    transition context。completion随后给该update transaction安装completion并在后续控制流调用`begin`。
    因此真实owner交接是“factory副作用/状态准备 -> process launch completion -> update transaction”，而不是
    “factory同步返回Scene transaction”。0.7.37只读验证该后继类的runtime ABI和ivar表，不调用initializer。
23. schema 33真机确认`FBUpdateSceneTransaction` initializer为`@40@0:8@16@24@32`，`begin`为
    `v16@0:8`，completion setter为`v24@0:8@?16`；ivar表直接证明三个参数分别保存到`_definition`、
    `_parameters`、`_transitionContext`。重新核对外层block构造：factory的definition与parameters分别写入
    completion block `+0x20/+0x28`，外层状态`+0xb0`的application scene transition context写入`+0x30`；
    completion invoke再从这三个位置装载x2/x3/x4。0.7.38按该时序只执行initializer，不执行update begin。
24. schema 34真机确认process completion只进入一次、update initializer正常返回且没有Scene。三个ivar不原样
    持有mutable输入：definition和parameters分别成为新的不可变`FBSSceneDefinition/FBSSceneParameters`，
    transition context也成为同类新对象。该结果与snapshot initializer语义一致，不能用指针同一性判失败。
    0.7.39继续读取快照内部稳定字段并与输入比较，仍不安装update completion或调用`begin`。
25. schema 35真机确认三个stored对象均为独立不可变快照，definition的identity/clientIdentity/specification、
    parameters settings的displayConfiguration/frame、transition context的运行时类/actions全部与输入语义一致。
    TrollOpen静态代码在同一`x22` receiver上先于`+0x10655c`安装completion，再于`+0x1061f4`调用公共begin。
    0.7.40只复刻该耦合事务单元：MeiFlow自行强持有transaction，completion只观察同一handle的Scene；不调用
    `setPendingSceneTransaction:`，不接presenter、窗口、activation或关闭链。
26. schema 36真机确认上述update completion主线程只进入一次，公共begin正常返回，并在同一entity handle上
    同步产生一个稳定`FBScene`；5秒后仍为同一Scene，微信process已注册且没有自动界面。这闭合了Scene创建链，
    但不自动证明该Scene已具备presentation manager。0.7.41只读核对
    `FBScene -> UIScenePresentationManager`、identifier反查、legacy/client/layers与presenter factory ABI；禁止
    在该合同闭合前调用`createPresenterWithIdentifier:`。
27. schema 37真机确认completion中的微信Scene可按identifier反查为同一对象，`_isLegacy=true`、
    `settings.isForeground=true`、client process已连接，presentation manager为
    `UIScenePresentationManager`且factory ABI为`@24@0:8@16`。5秒后Scene/process因无presenter持有被回收；
    0.7.42因此在同一completion有效窗口内接入已由0.6.11/0.7.0验证的presenter生命周期，不再增加observer。
