# MeiFlow 真 App 小窗架构 v2

更新时间：2026-08-07
当前代码基线：0.7.49 以保留的entity/handle Owner对原Scene执行完整definition/parameters热态更新
真机基线：iPhone 15 Pro / iOS 17.1.1 / Relaxin RootHide / arm64e

## 一、项目整体结论

MeiFlow 不需要整体推倒重来，但小窗的 Scene 托管核心必须替换。

可以原样保留：

- 已真机通过的通知捕获、内存 IPC 和前台 App 弹幕渲染；
- `MFSmallWindowRequest` 的统一请求模型；
- 外层小窗状态机和单窗口约束；
- Flyme 产品需求、应用 connector 分层和会话 ID 不猜测原则。

必须重构：

- 原 `MFSceneHosting` 的同步 `prepare/host/activate/release` 合同；
- 只镜像现有 layer 的 `MFSceneHostAdapterIOS17`；
- 把普通 `_UIContextLayerHostView` 当成完整小窗宿主的路径；
- 把当前只负责测试卡片缩放的 `MFFlymeWindowShellPresenter` 误当成最终Flyme交互控制器；
- 生产路径对 `_workspace/_allScenesByID` 的直接 ivar 扫描。

新架构把“系统 Scene 生命周期”和“Flyme 小窗 UI”完全分开：TrollOpen 只作为 iOS
Scene/workspace transaction、窗口调度和键盘技术边界参考；魅族 Flyme 是 UI、动画和交互
标准。MeiFlow 不复制 TrollOpen 的专有实现，也不采用其扇形菜单或四角交互条。

0.5.6 已证明 direct context host 只是 surface 消费者：Settings Scene 退后台后由 workspace
短暂持有 `ForegroundNonFocal`，随后 layer 被移除并进入 suspended。0.5.7 因此先切换到
session 合同，并采集 TrollOpen 对应的 Scene/workspace transaction ABI；在真机 ABI 确认前
不写 Scene 状态。

0.7.42首次冷态功能测试已显示微信真实小窗、无Safe Mode并在约8秒后自动关闭。第二次未清除微信
App Switcher状态便重复点击时被现存Scene冷态门拒绝；schema 38单槽报告记录的是第二次
`open-failed`并覆盖首轮终态。因此当前架构已经闭合冷态创建/展示/定时关闭，不代表热态复用和稳定重复
打开已经完成。

0.7.43不重新执行冷创建来处理第二次打开。provider从同一个main-display owner枚举external handles：
零个微信Scene走0.7.42冷态链；恰好一个时强校验handle、Scene身份和presenter合同后热态复用；多个时安全
失败。两条分支最终汇合到同一个presenter/session/关闭实现。schema 39真机已证明热态选中与冷态完全相同
的Scene/handle，且presenter/view存在、关闭正常，但热态内容黑屏。0.7.44只读差分确认热态同一process仍
running，但Scene已`foreground=false/contentState=0`、process visibility=1、layers=0；presenter不会恢复
client surface。0.7.45因此只增加identifier-based foreground settings transaction；真机确认它安全恢复
foreground、contentState=1和process visibility=2，但代码等待layer后才创建presenter，循环依赖导致process
五秒后退出。0.7.46在这些前台客户端状态成立后立即创建presenter，但schema 42确认Scene仍无layer并在
0.5秒内失效，process同步停止，因此Presenter不是缺失的Owner。0.7.47保留冷态entity/handle租约，并在
同一性门禁后重放已验证process launch。schema 43确认租约全部匹配，但公共launch transaction因process已经
运行而不调用provider。0.7.48仅在热态跳过该短路封装；确认manager查询的process与Scene clientProcess相同且
running后直接进入foreground transaction，不强制重复launch。schema 44证明该identifier-only transaction
虽然completion，但Scene始终为后台/contentState 0/layers 0，五秒后process停止。0.7.49因此保留同一Owner与
existing process，改用新workspace context重建完整definition/parameters并更新原Scene。layer仍是Presenter后的
观察结果，不是前置门禁。schema 45先确认冷态与一次热态正常内容，随后最近六条连续热态历史全部
`closed/success=true`：相同Scene/handle/entity/PID在每轮开始前已回落后台/0层，并在158–241ms恢复前台/2层。
Owner/Scene连续复用基线由此闭合。

## 二、项目目录与模块职责

### 现有稳定模块

| 模块 | 进程 | 职责 | 处理决定 |
| --- | --- | --- | --- |
| `BBServer` Hook | SpringBoard | 读取系统已投递通知 | 保留 |
| `MFBridgeTransport` | SpringBoard/前台 App | 有界内存事件和最小 Mach IPC | 保留 |
| `MFForegroundBarrageClient` | 前台 App | 拉取事件并投递弹幕 | 保留 |
| `MFBarrageController` | 前台 App 已有 key window | 横屏弹幕、队列和轨道 | 冻结，不因小窗改动 |
| `MFSmallWindowRequest` | 公共模型 | bundle、会话和入口来源 | 保留并按需扩展 |
| `MFSmallWindowState` | 纯 C | 外层小窗状态转移 | 保留 |

### v2 小窗控制面

| 模块 | 进程 | 职责 | 当前状态 |
| --- | --- | --- | --- |
| `MFSmallWindowCoordinator` | SpringBoard | 单窗口串行化、迟到回调隔离、展示和关闭 | 0.5.7 改为 session provider |
| `MFSceneSessionProviding` | SpringBoard 协议 | 返回已经激活且 surface ready 的 session | 0.5.7 已定义 |
| `MFHostedSceneSession` | SpringBoard 协议 | 持有 Scene、生命周期、host view 和对称关闭 | 0.5.7 已定义 |
| `MFSceneLifecycleTransactionExperiment` | 诊断历史 | 0.5.9 initializer 断言崩溃证据 | 0.5.10 已退出编译链 |
| `MFSceneWorkspaceOwnershipProbe` | SpringBoard | 只读采集 Scene workspace/client、main-display owner、display identity与process/handle候选 | 0.7.3 schema 2 |
| `MFTrollOpenEntityInitializerObserver` | SpringBoard | 保留schema 37最终只读证据，不再承担功能入口 | 0.7.41真机完成；0.7.42设置页不再触发 |
| `MFSmallWindowLifecycleProbe` | SpringBoard | 只读重放0.5.9后台条件并追踪legacy/对象身份 | 0.5.12 真机完成 |
| `MFFrontBoardCodeProbe` | 诊断历史 | 只读快照并解析initializer对象链 | 0.6.0退出编译链 |
| `MFSceneSessionProviderIOS17` | SpringBoard | 冷态执行完整owner链并保留entity/handle租约；热态同租约、同一运行中process执行完整owner-definition update与presenter | 0.7.49冷态及连续六次热态正常内容通过 |
| `MFSmallWindowFunctionalTestController` | SpringBoard | 长期持有同一provider，驱动微信冷/热8秒测试，持久化最新报告及最近6轮终态 | 0.7.49 schema 45连续复用通过 |
| `MFSceneSurfaceProviderIOS17` | SpringBoard | 从受管理 Scene 创建可交互系统 host view | 待实现 |
| `MFFlymeSmallWindowController` | SpringBoard | 外壳、拖动、缩放、贴边、最小化、全屏、关闭 | 待生命周期稳定后实现 |
| `MFSmallWindowInputCoordinator` | SpringBoard/App | 触摸、焦点、键盘 host 与方向同步 | 待单独验收 |
| `MFConversationStore` | SpringBoard 内存 | 最近联系人、未读和选中状态 | 待实现 |
| `MFWeChatConnector` | 微信 | 真实会话 ID、头像和导航 | 待只读采集 |
| `MFQQConnector` | QQ | QQ 独立会话能力 | 后续 |
| `MFAwemeConnector` | 抖音 | 私信能力；不足时只提供 App 小窗 | 后续 |

### 诊断与历史实验

| 模块 | 用途 | 生产状态 |
| --- | --- | --- |
| `MFSmallWindowSceneDiscovery` | 只读发现当前 Scene、报告运行时对象 | 仅诊断/adapter 受控查找 |
| `MFSmallWindowHostConstructionProbe` | 不可见 layer host 构造证据 | 仅诊断 |
| `MFSmallWindowLifecycleProbe` | 0.5.6 前后台生命周期证据 | 仅诊断 |
| `MFSceneTransactionRuntimeProbe` | 0.5.7 TrollOpen 路线 ABI/对象类型 | 真机完成，保留诊断 |
| `MFSceneLifecycleTransactionExperiment` | 0.5.8 ABI 拒绝；0.5.9 在 legacy-only initializer 内触发 FrontBoard 断言 | 已退出主编译链，源码仅留作失败证据 |
| `MFSceneHostAdapterIOS17` | 0.5.4 direct context host 对照 | 已从主编译链移除 |
| `MFFlymeWindowShellPresenter` | 当前受管session功能测试外壳 | 0.6.0重新进入主编译链；生命周期稳定后由完整Flyme控制器替代 |
| `MFSmallWindowVisiblePrototypeController` | 黑条/白屏历史复现 | 已从主编译链移除 |

## 三、核心调用链路

### 稳定弹幕链路

```text
SpringBoard / BBBulletin
  -> MFNotificationEvent
  -> MFBridgeTransport
  -> 当前前台 App / MFForegroundBarrageClient
  -> App 现有 key window / MFBarrageController
```

小窗不修改这条链路，也不在 SpringBoard 重新绘制弹幕。

### 0.7.9 已否定的 initializer-only 实验链路

```mermaid
flowchart LR
    A["设置安全入口 / 未来产品入口"] --> B["MFSmallWindowRequest"]
    B --> C["MFSmallWindowCoordinator"]
    C --> D["MFSceneSessionProvider"]
    D --> E["验证源 Scene / legacy / 后台门"]
    E --> F["检查external handles中无微信Scene"]
    F --> G["SBMainDisplaySceneManager + FBSDisplayIdentity"]
    G --> H["manager对象本身作为sceneHandleProvider"]
    H --> I0["system-owned scene entity(false)"]
    P["process identity / launch readiness"] -. "独立启动链" .-> I0
    I0 --> W["同一handle有界等待sceneIfExists"]
    W --> I["createPresenter + appearanceStyle=2"]
    I --> J["activate + presentationView"]
    J --> K["MFHostedSceneSession / Flyme shell"]
```

0.7.0真机已证明presenter外壳、无黑条和8秒关闭稳定，但复用后台
`Settings-default` 时内容纯黑。0.7.1错误地把TrollOpen静态出现的Scene工厂调用简化为
“复制definition并换UUID identity”，忽略了system owner、process identity、client provider和
display identity前置条件。真机崩溃栈确认`FBSceneManager createSceneWithDefinition:`进入
`FBSceneWorkspace _createSceneWithDefinition:...`后直接SIGTRAP。0.7.2因此不创建presentation
view，也不执行任何Scene写入。0.7.3进一步确认class method返回`SBMainDisplaySceneManager`，
`displayIdentity`由该对象返回`FBSDisplayIdentity`。该manager的方法面直接包含
`existingSceneHandleFor...`和`fetchOrCreateApplicationSceneHandleForRequest:`，因此本身是
scene-handle provider强候选；“没有同名getter”不能当作缺少provider。0.7.4真机交互期捕获16次
TrollOpen `sceneHandle`调用、0次initializer，且多个entity复用同一handle，说明当前视频操作消费的是
既有外部应用Scene handle。0.7.5尝试把观察窗口移到SpringBoard启动早期，却因主动调用
`mainDisplaySceneManager`触发系统owner创建断言；该方向已撤回。0.7.6只在系统正常启动后以精确ABI
`B36@0:8@16@24B32`观察两条`reuseExistingScene`交互分支。0.7.6在“普通点击后分屏”和“长按直达”
两种微信小窗操作中只捕获一组事件，参数是同一个`FBScene`和handle，布尔值/返回值均为true；外层
242调用内层243，但缺少动作标记。0.7.7用15秒间隔完成归因：10.43秒的普通点击后分屏与31.92秒
的长按直达都复用同一微信Scene ID、同一handle，且`handle.sceneIfExists`精确回指传入Scene；两种
入口共享同一个existing-handle消费层。0.7.8因此不再重复入口归因，而在用户划掉微信后比较冷/热
两次长按，只旁路TrollOpen实际调用的owner链。报告确认冷分支四实参为微信`SBApplication`、
`false`、`SBMainDisplaySceneManager`和`FBSDisplayIdentity`；initializer返回时同一handle无Scene，
TrollOpen完整路径约1秒后才获得微信Scene。0.7.9据此实现冷状态E3实验，但连续等待5秒仍无Scene，
证明initializer-only路径不包含创建触发，并继续永久禁用直接FrontBoard Scene工厂。
冷样本随后还以`sceneArgument=nil/reuseExistingScene=false`进入TrollOpen内部242/243消费层。
0.7.10报告再次捕获3次initializer到Scene出现的完整时序，但其process/workspace hook要求所有候选类
同时存在；workspace候选缺失会使整组不安装，因此0事件结论无效。0.7.11逐项结果确认transaction
initializer第二实参ABI为block（`@?`），但对继承的`begin`叠加hook后两次在
`FBApplicationProcessLaunchTransaction _queue_launchProcess:`崩溃，具体异常为
`FBProcessManager copyWithZone:`。0.7.12因此不再替换任何process、UIApplication或Scene工厂方法，
只保留ABI表面与已稳定owner事件；schema 8真机确认微信Scene仍由同一个entity handle在约0.86秒后
获得，242/243均成功，且没有Safe Mode。随后对TrollOpen arm64e block descriptor和invoke静态链的
核对确认`executionContextProvider`是无显式参数、返回对象的block（`@8@?0`）：block依次调用
`_createProcessExecutionContextFromContext:entity:`和`FBProcessManager launchProcessWithContext:`。
0.7.13只在成功Scene对象链上读取helper接收者、方法定义类及`applicationContext`来源；schema 9真机
确认微信`FBScene`、`UIApplicationSceneSettings`、`UIApplicationSceneClientSettings`和
`FBSSceneParameters`都不实现三个helper或`applicationContext`，`transitionContext`也不存在。
静态代码确认TrollOpen路径出现`+[UIScreen mainScreen]`、`settings`、`sceneIdentifier`和
`mutableCopy`，但寄存器生命期尚不足以证明screen派生对象就是helper接收者；此前把该来源写成已闭合
属于过度结论。`applicationContext`仍来自启动前瞬时transition-context对象。0.7.14不再扫描最终Scene，但把
全类`class_getInstanceMethod`查找同步放在SpringBoard主线程，点击后阻塞TrollOpen导航且报告未初始化。
0.7.15把扫描移到60秒交互结束之后的后台队列，并只用`class_copyMethodList`枚举已直接安装的方法；
真机多次打开/关闭小窗正常，且三个helper直接实现类收敛到`SBApplicationSceneHandle`、
`applicationContext`直接实现类收敛到`SBWorkspaceTransitionRequest`。0.7.16只对6个候选类读取相关
直接方法、ABI和继承关系。真机确认`SBWorkspaceApplicationSceneTransitionContext`继承的是
`SBWorkspaceTransitionContext`而非request；request提供`_initWithWorkspace:displayConfiguration:`和
`applicationContext`读写接口。0.7.17 schema 13确认factory由`SBWorkspace`与`SBMainWorkspace`直接
实现，ABI为`@32@0:8Q16@24`；`SBMainWorkspace`同时提供builder、执行与transaction入口。
`FBApplicationProcessLaunchTransaction`的initializer为`@32@0:8@16@?24`，而更低层process创建路径
已经被Crane、AppTool、Choicy等插件改写，因此MeiFlow不得手工拼装或进入该层。0.7.18只在60秒
交互窗口结束后调用`sharedInstanceIfExists`、`mainScreen`、`displayConfiguration`和一次options=0的
request factory，读取生成request的workspace/display/applicationContext合同；不执行transition，
不构造launch transaction，也不调用Scene factory。schema 14真机确认request自动填充
`SBWorkspaceApplicationSceneTransitionContext`且全程无Safe Mode；静态引用确认TrollOpen只取
`applicationContext`，没有引用request builder/execute/transaction/activation factory。0.7.19据此不再
观察TrollOpen交互，而是在冷态门禁下只调用handle的第一个application-scene transition-context helper；
schema 15确认它返回`UIApplicationSceneTransitionContext`、actions为空且不创建Scene。0.7.20重放该
已确认链，仅在actions仍为空时跳过`addActions:`并调用第二个transition-parameters helper；process/Scene
链继续禁止。schema 16确认第二个helper返回`FBSMutableSceneParameters`且仍无Scene。0.7.21只新增同一
handle上的process-execution-context helper；schema 17确认返回`FBMutableProcessExecutionContext`、代码未
调用显式launch且没有Scene，后台process状态未单独采集。0.7.22又确认identity factory返回
`RBSEmbeddedAppProcessIdentity`且没有Scene。0.7.23又确认launch transaction成立、哨兵provider 0次调用且
没有Scene。0.7.24只读确认现存`FBProcessManager` singleton并通过`processForIdentity:`独立检查微信冷态；
schema 20确认两个getter对象同一、target process为nil且无Scene。0.7.25 schema 21又确认manager launch、
transaction `_begin`与`_queue_launchProcess:`三段实现可读且无Safe Mode。反汇编证明`Vv`是`oneway void`，
`_begin`/`_queue_launchProcess:`属于内部状态机。0.7.26只调用一次manager launch；schema 22确认3秒后
注册`FBApplicationProcess`但无Scene。TrollOpen调用点却把launch后的x0当对象保留，说明运行时声明与调用端
合同仍有一层差异。schema 23确认x0非空但不匹配启动前已知对象，schema 24又确认它不等于3秒后注册的
`FBApplicationProcess`或Scene。schema 25确认provider返回值实际写入类型为`FBProcessExecutionContext`的
`_executionContext`。0.7.30 schema 26真机进一步确认manager x0精确命中`FBProcessExecutionContext`，
而非mutable context、process或Scene；3秒后process注册但Scene仍为空。0.7.31因此只新增真实provider与
继承的公共`begin`调用，由`BSTransaction`状态机进入私有`_begin`，MeiFlow本身不直接调用私有方法。
Scene ready与关闭责任仍分别验收，不能因process已注册而合并。
presenter阶段暂不执行。

### 关闭链路

```text
用户关闭 / Scene 失效 / 锁屏 / 目标进程退出
  -> coordinator: interactive -> closing
  -> shell 停止新输入并 detach
  -> session 调用 presenter deactivate
  -> session 调用 presenter invalidate
  -> 由系统 owner 关闭或回收其拥有的 Scene（合同确认后实现）
  -> 释放 host、键盘、焦点、观察者和临时会话数据
  -> closing -> closed
```

关闭 completion 只能在 Scene 恢复/销毁完成后返回，不能同步清空对象后立即允许下一次打开。

### 会话头像切换

```text
系统通知元数据
  -> MFConversationStore 更新最近联系人
  -> Flyme 小窗底部头像条
  -> 点击头像
  -> 应用专属 connector IPC
  -> 同一个目标 App Scene 导航到稳定会话 ID
```

头像条不会创建多个微信 Scene；首屏最多 5 个联系人只是 MeiFlow 的产品决定。

## 四、关键业务流程详解

### 打开

1. Router 校验来源、bundle、请求年龄和应用白名单。
2. coordinator 在 `closed` 接受请求并进入 `opening`。
3. provider 查询 `SBApplication`、`SBMainDisplaySceneManager` 和 `FBSDisplayIdentity`；同一 App 最多存在一个 MeiFlow session。
4. 只有成功参考路径的四个 initializer 实参已被动确认后，才允许由 system-owner adapter 构造 application scene entity；不得臆造 `sceneHandleProvider` getter。
5. entity 返回后核对 scene handle、bundle、scene identifier和目标process连接状态；process identity属于启动准备链，不冒充initializer直接输入。
6. 从`FBScene.uiPresentationManager`创建identifier对应的presenter。
7. 通过`modifyPresentationContext:`设置`appearanceStyle=2`，然后调用`activate`。
8. 取得系统`presentationView`；任一步失败都按已确认的对称责任清理。
9. coordinator 把 ready session 交给 Flyme shell并进入 `interactive`。

### 最小化、贴边和全屏

- 最小化只改变 shell presentation，不销毁 Scene session。
- 拖出屏幕后进入贴边气泡，保留同一个 session。
- 长时间贴边后的保活策略必须可配置并有明确超时，不能永久持有无界 assertion。
- 全屏不是简单放大 host；必须交回系统 workspace，完成转场后销毁 MeiFlow shell/session 包装。

### 键盘

- 小窗生命周期稳定后再接入键盘。
- 键盘 host、焦点 Scene 和方向分别记录所有权。
- 键盘关闭、App 切换、锁屏和 session close 必须走同一清理入口。
- TrollOpen 的独立 Keyboard dylib 证明键盘属于单独适配边界，不证明其实现可复制。

## 五、数据流与状态流分析

### 外层小窗状态

```text
closed -> opening -> interactive -> minimized -> interactive
                              \-> fullscreen
opening / interactive / minimized / fullscreen -> closing -> closed
```

### Scene session 内部阶段

```text
preparing -> activating -> waitingForSurface -> ready -> closing -> closed
```

任意准备阶段都可以进入 `failed -> closing -> closed`。外层只有在 session 为 `ready` 时才
进入 `interactive`。

### 单一状态所有者

- coordinator：当前请求和外层 presentation state；
- session：Scene/transaction/原 settings/创建或复用标记/host view；
- shell：frame、scale、贴边、动画和手势；
- input coordinator：焦点、键盘和输入观察者；
- conversation store：当前 App 的联系人顺序、选中和未读；
- connector：App 私有导航，不持有 SpringBoard UIWindow 或 Scene transaction。

shell、connector 和通知 Hook 不得直接修改 Scene settings。

## 六、文档与真实代码不一致的地方

1. 旧文档把 `MFSceneHostAdapterIOS17` 描述成生产 adapter；实际只允许 Settings，
   `activateHostedScene...` 是 no-op，并只创建 direct context host。
2. 旧文档写“host 挂载后再从host查询manager”；0.6.7真机已经否定。0.6.11证明manager属于
   `FBScene`，presenter必须在外壳attach前完成激活并返回presentation view。
3. `minimize/restore/fullscreen` 当前 coordinator 只改变枚举，没有驱动 UI 或 workspace；
   在对应控制器实现前不能标记为功能完成。
4. 旧可见 prototype 源码仍在仓库，但 0.5.7 已从 Makefile 和 Darwin observer 主链路移除。

## 七、当前架构的优点

- 弹幕和小窗运行时完全分离，小窗失败不会影响已验证的游戏弹幕。
- session 合同要求 provider 在返回前完成生命周期和 surface 准备，消除旧同步 no-op 激活。
- 关闭变成异步合同，能够等待 workspace 对称恢复或销毁。
- TrollOpen 的系统技术证据和 Flyme 产品交互证据被明确分层。
- 私有 API 将集中在版本 adapter；shell 和 connector 不包含 Scene selector。

## 八、当前架构风险点

1. 0.7.1首次创建独立Settings Scene，必须真机验证目标App是否接受、是否产生真实内容以及
   销毁后SpringBoard是否稳定；本地构建不能证明私有API运行时行为。
2. 不支持多Scene的App可能拒绝独立Scene；adapter必须安全失败，不得回退到直接修改默认Scene。
3. `ForegroundNonFocal` 能保持 surface 不代表触摸、键盘和方向自动正确。
4. TrollOpen 的设置明确警告强制比例/虚拟屏幕可能产生黑边和键盘问题；MeiFlow 默认禁用。
5. SpringBoard overlay、Scene focus 和键盘任一清理遗漏都可能导致 respring、输入失效或耗电。
6. iOS 14 是部署下限，不代表 iOS 14–16 已验证；每个大版本必须使用独立 adapter。

## 九、迁移与完整功能实施顺序

### SW-v2.0：架构切换（0.5.7）

- session/provider 合同进入主编译链；
- 旧 direct host、非交互 shell 和可见 prototype 退出主编译链；
- 只读采集 TrollOpen 对应 transaction 类、selector、ABI 和具体对象类型。

验收：SpringBoard/游戏画面正常，报告明确 `mutationPolicy=none`。

### SW-v2.1：Scene workspace 所有权与后台身份

- 0.5.11 已只读采集 Settings 的 workspace、client、provider、identity 和 client process；
- 0.5.12 已确认返回桌面期间 Scene、legacy、workspace/client/provider 和 PID 保持不变，
  transaction ID 变化且 layer 由 2 归零；
- 0.5.13 已反汇编确认 initializer `+532/+0x214` 是断言末尾，门禁为 `+0x7C` 的
  布尔消息调用和 `+0x80` 的 `tbz w0,#0`；
- 0.5.14 已确认门禁selector是`_isLegacy`，与`FBScene -isLegacy`转发目标相同；
- 0.5.15 确认initializer先调用`sceneWithIdentifier:`；0.5.9错误传入FBScene导致查询nil。
- 0.6.0正式provider改传`scene.identifier`，真机确认不再崩溃、无黑条且surface可恢复；
- 0.6.0内容纯白且关闭报告为`close-failed`，因此只更新foreground位不是完整session；
- 0.6.1调用`FBScene activateWithTransitionContext:`后，FrontBoard内部completion版本`+912`
  触发`EXC_BREAKPOINT/SIGTRAP`；方法存在和ABI匹配不代表调用所有者合同成立。
- 0.6.2撤销直接activate/deactivate，保留关闭实态轮询；下一条功能路线改为先确认
  `FBApplicationProcessLaunchTransaction`真实initializer和系统所有者，不再直接调用Scene激活。

验收：目标 Scene 在测试期间 layer 不归零，关闭后状态与进程恢复，SpringBoard PID 不变。

0.5.8 证明实际 mutable settings 没有 `setBackgrounded:` 并被 ABI 门禁安全拒绝。0.5.9 在
detached copy 上证明 `backgrounded` 是 `foreground` 的派生状态，但提交前就在
`FBUpdateSceneTransaction` initializer 内触发 FrontBoard 断言：该 transaction 只支持 legacy
scene。0.5.10 删除按钮、Darwin observer 和编译入口；禁止在合同未确认前恢复该失败路径。

0.5.10 的只读报告已确认本机真实对象链为
`SBMainWorkspace -> FBSceneManager -> FBSceneWorkspace -> FBScene`，Scene 内含
`UIApplicationSceneSettings`、`FBApplicationProcess` 和 `FBSceneLayerManager`。
0.5.11 进一步确认前台 Scene `isLegacy=1`、`_isLegacy=1`、client/clientProvider 都是
`FBWorkspace`，Settings PID 为 `82030`。`FBSWorkspaceScenesClient` 类虽然存在，但不是该
Scene 的实际 client/provider。workspace property delegate 为 `SBSceneManagerCoordinator`，
内部 observer 为 `FBSceneManagerObserver`。因此旧“现代 Scene”定性撤回。

0.5.12 不恢复 transaction，只在和0.5.9相同的返回桌面时序下只读采样。32个样本中 Scene、
legacy、client/provider/workspace、layer manager 与 Settings PID 都保持不变；约2.24秒时
content state 和前后台状态切换，约2.49秒时 layer 从2归零。0.5.13 因此停止继续猜测生命周期，
并确认断言由`_isLegacy`消息结果触发。0.5.14证明该stub与`FBScene -isLegacy`的转发目标相同；
0.5.15最终确认接收者来自`sceneWithIdentifier:`。0.6.0完成正确identifier事务并安全显示host，
但纯白证明还缺Scene/App渲染激活。0.6.1尝试直接Scene生命周期后被FrontBoard断言否决；
0.6.2先恢复安全链路，再把下一步限制为系统所有者创建的进程启动/Scene事务。

0.6.2真机确认白屏状态并非缺少layer：Scene settings为foreground、contentState=1且
level-zero layer存在。0.6.3随后观察到`SBApplicationProcessState`可以变为foreground/visibility=2
而host仍纯白，因此processState快照不是充分条件；稳定缺口是系统拥有的Scene host组合关系。

0.6.3不新增生命周期写操作。它根据TrollOpen 1.3.7 arm64e静态调用链，扫描
`_createProcessExecutionContextFromContext:entity:`、Scene entity/handle、workspace transaction
及process launch transaction在iOS 17.1.1上的实际定义类和ABI，为下一版建立准确适配边界。

0.6.4删除上述约10万类的全量运行时扫描，保留有界ABI快照，并接入已由TrollOpen静态反汇编
确认的`SBDeviceApplicationSceneEntity -> sceneHandle -> system scene view`内容宿主。它只复用
当前已验证的Settings主Scene，不生成新primary Scene，不直接activate/deactivate；entity、handle
与host在session期间一起持有，并继续沿用0.6.2已真机验证的identifier事务和实态关闭。

0.6.4真机报告显示system host确为`SBDeviceApplicationSceneView`，handle Scene ID/对象匹配且
`isEffectivelyForeground=true`，但内容仍纯白，显示时目标App processState已回到后台。进一步
反汇编确认参考实现还持有`UIScenePresentationManager`和`_UIScenePresenter`，并调用
`uiPresentationManager -> createPresenterWithIdentifier:`。0.6.5接入该presenter所有权链，同时把
entity改为`generatingNewPrimarySceneIfRequired:YES`；所有调用均有精确ABI和nil门禁，关闭不调用
direct activate/deactivate。

0.6.5真机未attach小窗且无Safe Mode，证明安全门禁生效；但coordinator的统一错误只保留
`NSUnderlyingError`而设置报告未展开它，导致真实provider失败点丢失。0.6.6保持相同系统调用面，
仅把provider事件、runtime contracts、failure context和最多四层错误链写入有界schema 6报告。

0.6.6进一步确认失败不是ABI或权限：`SBDeviceApplicationSceneView`已创建，但在进入window层级前
`uiPresentationManager=nil`。0.6.7据此采用post-attachment handshake：外壳先透明挂载，session
在真实window/superview成立后有界获取manager并创建presenter，成功后才显示。该顺序不恢复直接
activate/deactivate，也不让白色占位窗口先暴露给用户。

0.6.7真机进一步否定“只需先挂入window”的假设：system host已处于真实`UIWindow`，但连续20次
`uiPresentationManager`仍为nil，且等待期间Settings Scene被系统回收。继续延长等待无法补齐Scene
所有权。0.6.8因此暂停功能性写入，新增一次性TrollOpen运行时对照：仅在用户明确开启后的30秒内，
观察system scene view工厂、presentation manager getter和presenter factory的真实接收者、返回对象、
方向参数及调用镜像。所有hook均先执行原实现，不修改返回值，最多记录48条且不读取界面或聊天内容。

0.6.8真机捕获到TrollOpen直接在`UIScenePresentationManager`上创建微信Scene ID对应的
`_UIScenePresenter`；成功过程没有对`SBDeviceApplicationSceneView`调用manager getter。同时系统
scene view由SpringBoard创建，`hostRequester`为`SBDeviceApplicationSceneViewController`，撤回此前
“hostRequester=nil”和“manager来自scene view”的静态推断。反汇编进一步确认参考实现先取得某对象的
`scene`，再判断该Scene是否响应`uiPresentationManager`。0.6.9只读补采entity、handle、FBScene、
manager、presenter关联与presenter相关方法面，仍不执行任何生命周期写入。

### SW-v2.2：可见、不可交互 surface

- 在受管理 session 上创建 host；
- 只验证内容、黑条、比例和清理；
- 不修改 Scene 比例和虚拟屏幕。

### SW-v2.3：触摸与 Flyme 外壳

- 使用 SpringBoard 方向感知 overlay；
- 点击、滚动、拖动、缩放、贴边、最小化、全屏和关闭；
- 游戏窗口 frame、root controller、方向和触摸保持不变。

### SW-v2.4：键盘

- 焦点和键盘单独适配；
- 输入、旋转、收起、切 App 和清理全部通过。

### SW-v2.5：微信与联系人头像条

- 先托管微信真实页面；
- 再只读采集当前微信版本的会话 ID、头像和导航对象；
- 同一个微信 Scene 内切换会话，首屏最多 5 个头像。

### SW-v2.6：完整入口和多应用

- 通知“小窗打开”、弹幕点击、边缘呼出；
- QQ、抖音独立 connector；
- iOS 14–16 分版本 adapter 和真机矩阵。

完整功能的验收标准不是“出现一个窗口”，而是：真实 App 内容、触摸、键盘、方向、拖动、
缩放、贴边、全屏、关闭、微信会话切换和对称资源释放全部在目标真机通过。
