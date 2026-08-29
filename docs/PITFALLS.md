# MeiFlow 踩坑与证据档案

更新日期：2026-08-29
当前已验证功能基线：B-001=`0.8.8-7`、B-002=`0.8.8-5`、B-004 第一阶段=`0.8.8-2`、B-007 恢复链=`0.8.8-33`，B-005/B-006 与 Dock 唯一身份/排序/固定合同=`0.8.8-36`。44 已由用户确认独立键盘下沉显示；45/46 的新增几何和宿主对齐未通过；47 的真机日志又证明临时 frame 抢先挂载及截屏后宿主收回未恢复，48 已构建待实机。`0.8.8-42` 已被透明键盘、输入阻断及两次 SpringBoard watchdog 否定。runtime `0.8.8` / build `808`

> 本文从同级历史文件 `../MeiFlow_真机踩坑与技术优化.md` 提取已经有明确症状、日志、源码修复或重复观察支持的坑。它不是功能承诺，也不是私有 API 使用清单。每条都要区分“历史已验证”“当前源码护栏”“仍待当前版本真机复核”。没有证据的新猜测只能进入 `DEVELOPMENT.md`。

## 185：普通全屏App underlay下跨方向Direct已被冷/热双样本否定

- **版本/证据**：`0.8.8-185`，抖音全屏underlay。冷王者为权威零Scene却被选为Direct，App client保持`orientation=1/bounds=393×852`，Host为`852×393`，约13秒后`client-native-orientation-surface-timeout`；Home控制轮走warm Bootstrap并以`orientation=3/bounds=852×393`在1.198秒提交；回抖音全屏后同Scene热开再次走Direct，虽orientation=3但client/Host仍`393×852`，再次超时。raw=`/private/tmp/meiflow-088185-fullscreen-underlay.ceBwIz/idevicesyslog-full.txt`，SHA-256=`8219864e55462be24dc5362365e9131e7ec675df437938f106d9f9618e7ac332`；录屏SHA-256=`f7adafbf1db041546cfee7d674d43c790bf5c9a03d4aaa5d74f40c5f15c76e0e`。
- **错误规则**：把“不能临时提升目标App”为绝对前提，令`frontmostIsHome`成为warm/cold Bootstrap硬门，并让任何普通App underlay跨方向请求回落Direct。该规则保护了underlay连续性，却无法得到一致的原生目标方向Surface。
- **当前规则**：186扩展方案A为underlay-aware Bootstrap。先冻结原underlay exact身份，再正常Workspace激活目标、取得Floating owner、恢复原underlay、确认双向权威后Atomic Reveal。跨方向无法准入Bootstrap时直接失败，禁止旧Direct黑Shellfallback。同方向Direct不变。
- **与close的关系**：close background `route=unavailable/systemLifecycle=0`会放大热Scene方向/画布不一致，但零Scene冷样本已经独立失败，因此close不是本条根因，仍单独处理。

## 181：pass-through Placeholder不等于Home仍是input owner

- **版本/证据**：181两轮BootstrapHandoff均成功；录屏轮点击后约114ms目标App已进入FBS primary，约220ms才出现正确`852×393` source Presenter，约1.557s恢复纯Home，约1.634s Floating commit。
- **反证**：Placeholder根虽然pass-through，但系统primary已经是目标App，Home不可能真实接收外部输入。Placeholder又因`shellDelta=52.980/aligned=0`在全屏和Home阶段显示局部黑块。
- **当前规则**：方案A删除Bootstrap大块Placeholder，并在source Presenter assignment时立即握手/Handoff；它只能缩短primary暴露，不能谎报绝对零。整屏snapshot/cover仍禁止。
- **方案B边界**：绝对保持Home owner需要非primary原生Surface生成；当前无合同，不得用旧Direct/旋转/第二Scene冒充。
- **完整证据**：[`evidence/181_BOOTSTRAP_HANDOFF_ANALYSIS.md`](evidence/181_BOOTSTRAP_HANDOFF_ANALYSIS.md)。

## 180：server Scene横屏不等于后台generic Presenter横屏

- **版本/证据**：`0.8.8-180`第二轮，exact后台王者Scene/handle/process完整；owner transaction把server frame从`393×852`更新到`852×393`且`sameScene/sameProcess/frameMatch=1`。
- **反证**：随后`createPresenterWithIdentifier:`返回的`_UIScenePresentationView`、CALayerHost与App client bounds仍为`393×852`。App interfaceOrientation已经是3，但`hostAspectMatch/clientBoundsMatch=0`；Host从未reveal并在12.43秒后安全中止。
- **禁止误修**：不得把server frame成功解释为native Surface成功；不得只删`clientWindowGeometryReady`门、循环opening refresh、旋转/crop旧Surface或恢复Controller/direct黑壳。历史125已证明refresh真实执行后replacement仍为`393×852`。
- **当前规则**：同方向Direct继续保留；后台跨方向请求必须先回答系统原生source Surface如何产生并在release前交给Floating owner。181只验证system warm activation + pre-armed exact Handoff，真机前不写成功能修复。
- **完整证据**：[`evidence/180_CROSS_ASPECT_BACKGROUND_DIRECT_ANALYSIS.md`](evidence/180_CROSS_ASPECT_BACKGROUND_DIRECT_ANALYSIS.md)。

## 179：App Scene横屏不等于Main Display横屏

- **版本/证据**：`0.8.8-179`，系统日志、最终logarchive及12.445秒录屏。王者cold/hot request overall layout始终orientation 1；`FBSDisplayLayout`为portrait/393×852且王者primary frame同为393×852。App server/client同时为orientation 3/bounds 852×393/angle 90。
- **症状**：王者内容侧转90°显示在竖屏画布；微信系统通知、Dynamic Island和白条保持竖屏。ReplayKit在录屏期锁定竖屏编码，但方向分裂在录屏前的cold/hot启动已经成立，不是录屏制造。
- **错误假设**：看到App Bridge=`landscape/852×393`或Scene server orientation=3，就把整个系统横屏合同写成已满足，随后只调整通知、白条或小窗几何。
- **当前规则**：必须分别验证Main Display overall orientation/bounds/primary frame与App Scene client orientation/bounds。两层不一致时禁止手工旋转系统overlay、交换frame或按bundle特判；先用无近期Workspace证据Hook的180控制包验证正常全屏路径。
- **状态**：方向分裂已验证；具体生产根因未定。179 handle参数类门不匹配，generic/preflight/transaction下游已排除。完整证据见[`evidence/179_MAIN_DISPLAY_ORIENTATION_SPLIT_ANALYSIS.md`](evidence/179_MAIN_DISPLAY_ORIENTATION_SPLIT_ANALYSIS.md)。

## 176/177：selector与ABI存在，不代表目标启动路径调用

- **版本/证据**：`0.8.8-176/177`，iPhone16,1 / iOS 17.1.1。两版启动归档均证明本类direct method、exact ABI和hook predecessor成立；正常冷启动王者同时有MainTransition、FrontBoard Scene、system Presenter/CALayerHost与App Bridge=`852×393`完整证据。
- **错误假设**：只要runtime存在`layoutStateForApplicationTransitionContext:`或`_transactionForTransitionRequest:`，正常Home→App就会经过该方法，可以直接复用它生成或接管横屏layout。
- **反证**：176在完整目标链中调用0；177只有一次发生在目标前约10秒、bundle为空、request token不匹配的调用，真正王者路径调用0。方法存在和某个无关`SBAppToAppWorkspaceTransaction`样本都不能证明目标控制流。
- **当前规则**：先用exact透传hook和同一request token证明真实调用链，再讨论任何mutation。176/177源码作为诊断档案保留，但从178起退出Service主动启动；禁止恢复为业务fallback。177完整时间线与哈希见[`evidence/177_WORKSPACE_TRANSACTION_FACTORY_ANALYSIS.md`](evidence/177_WORKSPACE_TRANSACTION_FACTORY_ANALYSIS.md)。
- **状态**：两条候选入口已否定；系统原生Scene/Surface等比显示总体路线没有因此被否定。

## 168 整屏遮罩与“截图等于可交互底层”谬误

- **版本/证据**：`0.8.8-168`，2026-08-27日志与录屏。冷微信`13:43:16.164`开始，代码记录`coverObscuresWorkspace=1`；`19.368`exact Scene ready，`22.390`以handoff未发布timeout。热微信`25.736`再次进入同一链，`29.234`同样失败。横屏王者`33.043`才有`session-ready/published`。
- **症状**：打开微信期间小窗外不能点击；画面是显示不全的竖长启动内容，不是真实微信Surface。
- **错误假设**：系统Workspace把目标App变为primary后，只要在上面组合完整Home snapshot，就能同时保持Home视觉和Home输入。
- **根因**：snapshot只能复制像素，不能恢复真实Workspace/input owner；168又在`obscuresWorkspace=YES`时把`passThroughBackgroundView`设为nil，使全屏透明根视图直接吞输入。owner-handoff gate还硬编码`sameLandscapeBounds`，所以竖屏微信没有横屏王者的publish条件。
- **当前规则（被186进一步收窄）**：同方向Home/下层App使用`DirectSystemScene`；跨方向使用underlay-aware Bootstrap并在Reveal前恢复真实underlay。Startup Placeholder仍只能位于最终小窗区域、不可交互、外部pass-through；禁止整屏underlay snapshot、黑/白fallback和透明input shield。ExactOwnerHandoff仅用于能力已验证的当前全屏Scene。
- **状态**：错误生产路线和`MFStartupUnderlayShield`已从169源码删除；DirectSystemScene与四方向/Mini待169真机验证。

> 下方“163生产接管边界”保留当时的证据演进。其中“167后必须统一Handoff、禁止direct
> provider”的结论已被168输入与竖屏timeout证据推翻，只能作为历史决策记录；169当前规则
> 以上述168条目和当前架构文档为准。

## 163 生产接管边界

- 证据包可以观察所有App→Home，但生产代码不能对无业务consumer的转场激活新owner。163要求Service先为exact Scene注册waiter；Observer缺少waiter时在target创建前退出。
- 系统`presentationView`不是普通业务View，不得直接覆盖其`transform`。但164证明“无条件原样保留并直接嵌入”同样错误：portrait Home中的fresh View可带quarter-turn display transform。只能由独立Container嵌套wrapper组合实测逆变换，不能猜左右方向。
- 旧`MFSceneSessionProviderIOS17`的background exact复用不能作为前台、冷primary或后台热激活Scene的业务fallback。167生产统一使用独立Handoff Provider；旧ABI只允许留在evidence-only编译边界。
- 删除错误动作不等于删除验证能力：exact ABI、Scene/handle/process identity、contextID、CALayerHost、source owner release和关闭顺序断言继续保留。
- 163实机证明“Surface ready”不等于“source已释放”：`TargetAcquired`是合法等待态，不能直接调用Commit并把false当作错误；必须继续有界等待`SourceReleased`。
- 已被业务Session claim的Handoff不能再由旧seed Presenter replacement路径管理。旧观察路径若继续stop token/deactivate/invalidate，会破坏已经成立的业务owner。
- make-before-break不能用`workspaceFullReleased`判断source owner release；TaskBridge保护会主动阻止Scene进入该generic background状态。必须消费exact owner setter已观察到的source `release-to-nil`。167后不存在不使用Handoff的生产打开路线。
- 冷启动App/Scene/native frame成功不等于source释放后的legacy host会自动刷新。165证据中server Scene已是852×393，而旧presentationView与client window仍为393×852；若refresh又要求client window预先匹配目标方向，就会形成永远不触发的循环门。166规则是冷primary Scene ready后直接进入同Scene make-before-break，不再用这条stale-host重建路线。
- 释放Floating Presenter与ExecutionLease不等于系统自然进入后台。166白条于`11:51:29.550`命中，4–8ms内释放租约和Presenter，但RunningBoard继续持有`FBWorkspace (ForegroundFocal)`并报告`running-active-Visible`；`11:51:31.596`以2.038秒超时，Shell直到`31.599`才detach。167必须视觉先关闭，并使用显式Scene settings transaction；不得恢复“等待自然后台”。
- startup cover只snapshot一个SpringBoard key window时可能保留Widget/图标却丢失独立壁纸层，透明区会露出代码指定的black root。不能简单改透明，否则会暴露中间全屏App。167只枚举/记录underlay window候选；必须先证明壁纸所属window/view与snapshot结果，再组合完整Home冻结画面。
- 旧72的透明pass-through+局部卡视觉本身正确，但它依赖Provider直接调用FBProcessManager/FBSceneManager/FBUpdateSceneTransaction，使Home始终是真实underlay。129真机证明该direct cold factory在竖屏桌面冷开横屏App时不参与系统方向协商，始终提交393×852；不能因为竖竖视觉好就按方向特判恢复双架构。168只复用局部卡职责，Scene acquisition仍统一Workspace/Handoff。

## 1. 证据等级

- **历史已验证**：旧版本/设备有日志、崩溃、录屏或可重复现象；不能自动等价为 `0.8.8-1` 已通过。
- **源码已护栏**：当前代码、源码守卫或离线测试已禁止/保护该方向；仍可能缺当前设备 E2E。
- **当前待真机**：有代码门或诊断字段，但本轮没有目标设备三方证据。
- **已否定方向**：不得以“临时方案”恢复，除非先有新的版本化设备证据并重新讨论。

## 2. 工具与证据采集

### 2.1 `log` 命令解析会误导

- **证据**：历史设备排查中 `type -a log` 命中 zsh builtin，`log stream` 报 `too many arguments`；RootHide 设备路径也不一定有预期的 `/rootfs/usr/bin/log`。
- **坑**：把 Mac shell 中的 `log` 当成设备统一日志 CLI，进而误判“没有日志”。
- **规则**：先执行 `type -a log`；Mac unified log 用绝对路径 `/usr/bin/log`；USB 实时日志按设备工具链选择 `idevicesyslog -u <UDID>`；SSH 后以设备实际路径为准，不猜路径。
- **状态**：历史已验证；纳入 `DEVELOPMENT.md` 的 SSH 采证护栏。

### 2.2 大文件日志不能无条件留在仓库

- **证据**：历史收尾时保留了 crash、关键报告和包哈希，同时清理重复旧包、重复构建上下文和无用中间物。
- **坑**：把所有 raw log、旧 `.deb`、临时解码文件都留在项目中，后续误用旧证据或污染构建上下文。
- **规则**：原始且可能改变结论的文件暂保留并写 manifest；已确认重复/无关中间文件及时删除；不删除唯一原始证据。
- **状态**：当前流程规则；每次设备会话执行。

## 3. Scene、窗口与 owner

### 3.1 方向正确不等于 Scene 坐标正确

- **证据**：历史横屏排查曾同时看到 `UIScreen.bounds=852x393` 和系统 curtain Scene 内容仍为 `393x852`。
- **坑**：以方向 getter、固定旋转或手工 `+90/-90` 推断任意 SpringBoard window 已拥有横屏画布。
- **规则**：Barrage 只用前台 App 既有 host window 的 bounds；SmallWindow 先证明目标 Scene/handle/live surface，再处理几何。
- **状态**：历史已验证；当前源码护栏。

### 3.2 `frame`、transform、windowLevel 不能跨 Scene 抢合成

- **证据**：历史多次调 frame、旋转、fixed coordinate space 和 windowLevel，结果在颠倒、截断、不可见间变化。
- **坑**：用数值几何掩盖没有系统 owner/presenter/surface 的事实。
- **规则**：先通过 Scene/presenter/surface ownership；不以层级数值声明全局显示或输入权。
- **状态**：已否定方向；当前 hard-boundary 测试保留。

### 3.3 私有类存在不代表 selector/ABI 成立

- **证据**：iOS 17.1.1 上 `SBFTouchPassThroughWindow` 存在，但旧资料中的 `initWithScreen:debugName:` 不存在；相近 initializer 也没有证明可覆盖前台 App。
- **坑**：只检查 class 名或 selector 名，不检查类型编码、参数数量、owner、IMP 镜像和设备结果。
- **规则**：每次私有调用前做完整 ABI/owner 检查；任一不符立即负向结果或 fail-closed。
- **状态**：源码/离线护栏；跨 iOS 14–17 待真机。

### 3.4 “拿到 Scene”不等于可见 live surface

- **证据**：历史多次出现 Scene、handle、process 存在但黑屏/白屏；后台 Scene 的 `contentState/layerCount` 也可能为 0。
- **坑**：看到 Scene、presentationView、layer 或 AppSwitcher 卡片就宣称小窗可见。
- **规则**：process/Scene/handle、presenter、host、client live surface、input contract、SurfaceLease 和 Workspace route 必须同一 generation 对齐，才 reveal/commit。
- **状态**：历史已验证；当前源码 gate，真实首帧/热恢复待真机。

### 3.5 owner-less factory、direct activate/deactivate、固定延时 handoff 已否定

- **证据**：历史有 FrontBoard `SIGTRAP`/Safe Mode、owner-less factory 断言和固定 `0.24s` 拆 presenter 的偶现成功/黑屏。
- **坑**：复制 Scene definition、直接写 `FBScene activate/deactivate` 或等待固定毫秒数，把异步 owner 交接当成已完成。
- **规则**：冷态走已核对的 system owner chain；热态复用精确现有 owner；使用 route/token/readiness/generation，不用固定延时宣称成功。
- **状态**：已否定方向；当前 provider/service 已 fail-closed，连续设备交接待真机。

### 3.6 SpringBoard reload 后内存 owner 丢失不等于系统 Scene 消失

- **证据**：历史 `sbreload` 后插件内存 lease 清空，但系统仍保留后台 Scene/handle/process。
- **坑**：把插件 singleton 内存状态当作系统事实，导致重载后无端拒绝已有后台 App。
- **规则**：重新从 main-display scene manager 解析唯一 handle/Scene/process，核对 identifier 和对象同一性后重建记录；不因内存 lease 缺失直接放行或直接拒绝。
- **状态**：源码有重建分支；`0.8.8-1` reload 闭环待真机。

### 3.7 process、Scene、presenter、surface lease、任务卡必须分层

- **证据**：历史观察到 process launch、Scene、presenter、AppSwitcher 卡片和实时 surface 在不同时间成立。
- **坑**：将单层成功写成完整小窗成功，或关闭 presenter 误认为终止 App。
- **规则**：报告分别记录 process/Scene/handle、presenter/view、SurfaceLease、WorkspaceFull、AppSwitcher；只有所有前置合同成立才提交状态。
- **状态**：架构护栏；跨版本设备交接待真机。

### 3.8 第二个前台 App `UIWindow` 会破坏宿主拓扑

- **证据**：历史真实游戏通知到达时连续崩溃、黑屏和视口压缩。
- **坑**：用透明全屏 window 作为普通 App overlay。
- **规则**：Barrage 只往现有 host window 加不可交互 UIView；SmallWindow 的 pass-through window 只在 SpringBoard shell 中使用。
- **状态**：旧路线已否定；当前源码/离线护栏，真实多游戏 E2E 待真机。

### 3.9 `attached` 不等于手势已触发

- **证据**：历史通知下拉 recognizer 已 attach，但系统快捷回复仍抢到手势；旧报告只有 `attached`。
- **坑**：把 recognizer 加到 view 就写成“手势可用”。
- **规则**：旧 `NCNotificationViewController + UIPanGestureRecognizer` 路线永久移除，不以降低阈值猜测优先级。当前只在 `SBNotificationBannerDestination` 的系统 stage transition 中解析通知 bundle；根路由同步准入成功才消费，失败调用原实现。
- **状态**：39 已由用户确认通知下拉可正常打开对应 App Lightweight；微信精确会话仍不在本合同内。

### 3.9.1 不能先执行 notification action 再转小窗

- **风险**：系统 action 可能先把目标 App 交给 Workspace 全屏 owner，随后再开 floating 会形成 owner 竞争；微信还需要独立的通知 action/内部身份才能定位精确聊天。
- **规则**：当前通用通知下拉只传 `sectionIdentifier` 并打开对应 Lightweight，不调用 action、不传正文。微信精确聊天必须在下一阶段先扩展可验证身份合同，再由既有 Scene 内部路由，不能把系统 action 当快捷入口。
- **状态**：39 通知下拉视觉结果已通过，未出现先执行系统 action 导致的全屏抢回；精确 action/身份合同仍待下一阶段。

### 3.9.2 键盘不能继承小窗 surface 的整体缩放

- **证据**：39 的 13:17 真机截图中 App 与键盘仍一起限制在 shell 宽度内。设备上保持禁用的 TrollOpenKeyboard arm64e 二进制实际使用 `UIWindowScene._scene.identifier` 做 exact Scene 匹配，并在竖屏返回 external height；39 只检查 `scene.identifier/keyWindow.identifier`，还把竖横屏分支写反。
- **规则**：“下沉键盘”默认关闭，关闭态必须完整返回旧小窗内键盘。开启后外置键盘状态只能由 SpringBoard 的稳定 Lightweight exact bundle/Scene/generation 发布；UIKit 用 `_scene.identifier` 精确匹配并只在竖屏计算 external height。App shell 不因键盘临时上移；独立键盘承载的进入与退出必须由单一事务处理。进入 Mini、全屏、关闭、owner transition 或关闭开关先撤销。
- **新增证据**：40 的 13:37 实时日志显示 SpringBoard active state、微信 exact Scene 接收和 393pt 宽 keyboard frame 回传全部成功，排除偏好、IPC、注入和 Scene 身份。41 重载后的 13:48 日志又显示 `keyboardScreenReferenceSize` 的物理 keyWindow 为 393×852、竖屏 intersection route 命中且结果为 241pt；用户视觉仍为窄键盘，因此“原调用建立旧逻辑尺寸缓存”已被否定。
- **根因边界**：MeiFlow Presenter 会缩放并裁剪整个 Workspace host；只迁移 TrollOpenKeyboard 的 App/UIKit 三处几何 hook，真实键盘 layer host 仍和 surface 一起缩放。保持禁用的 TrollOpenJB 静态二进制还包含 SpringBoard `_UIKeyboardLayerHostView` 的 scene-update/layout 路径及键盘宿主重挂载，之前迁移不完整。
- **42 否定证据**：开启后键盘区域透明、画面无法命中；SpringBoard 于 14:18:32 与 14:19:52 两次 watchdog。第二份 stackshot 精确落在 `+[MFFlymeWindowShellPresenter registerKeyboardLayerHostViewForExternalization:]`。把 `_UIKeyboardLayerHostView` 的 parent/bounds/center 变更放在其 `layoutSubviews` 同步链中会重新触发 layout，最终形成主线程反馈环；“保存后再恢复”不能消除挂载时的递归风险。
- **44 护栏**：不得在 `_UIKeyboardLayerHostView.layoutSubviews` 中重挂载，也不得把键盘直接塞入 App shell。44 的 hook 只在 `%orig` 后弱登记候选，真正 add/restore 在下一主队列循环；carrier 与 App shell 平级，绑定真实键盘宿主的 `UIWindowScene`，保持非 key，只有键盘矩形参与命中。exact state/frame、约束、Scene、锁屏或 Switcher 不满足即 fail-closed。App shell 不上移。只出现 carrier、frame 正确或透明占位都不算成功，必须同时验证画面、输入、恢复和无 watchdog。
- **44 真机结果**：用户重载后确认键盘已经独立下沉显示，后续截图也显示 carrier 内有真实键盘内容；这闭合了 42 的透明占位主症状，但不自动覆盖长期反复恢复、Switcher 和 watchdog 回归。
- **47 生命周期证据**：UIKit 键盘出现时不是只发一个稳定 frame。10:18:01 先到 `{0,814.667,393,37.333}` 临时底部条，carrier 随即以 37pt 高挂载；约 364ms 后 `{0,573.667,393,278.333}` 正式 frame 到达，但 mounted 分支只重对齐旧几何，没有 rebase。截屏又会触发系统 ownership 复核，`_UIKeyboardLayerHostView` 被移回原窗口；47 检测到 `system-reclaimed-host` 后只 teardown，不会异步重新获取。两者是独立缺口，不能用改默认 viewport 掩盖。
- **48 护栏**：首次挂载必须先证明 frame bottom-anchored、宽度和高度足以承载真实按键；临时条只等待，不能创建 carrier。mounted 分支必须消费后续正式 frame 并重算 viewport/native frame/fit scale。系统收回宿主时，先停止旧 carrier，再按同一 exact identity、同一 Scene 和稳定 frame 有界延迟重获取；不得在系统回收回调中同步抢回，也不得无限重试。连续收回最多三轮，挂载稳定 3 秒后才恢复预算。

### 3.9.3 手势热区不能固定在主屏幕坐标

- **规则**：主小窗和键盘的交互热区都从各自可视承载 frame 与当前 scale 计算。顶边本地总高 `40pt`，边线上方、下方各 `20pt`；顶边交互视图即使不再显示蓝色，也必须自身取得窗口命中并直接持有 pan，不能依赖透明根视图。双底角透明命中面只接收沿侧边、底边的 L 形双臂。缩放后 authored 尺寸同步乘 scale，最后才裁剪到承载屏幕。
- **45 新证据**：键盘沿用原父视图中心且以完整 host bounds 当可视 frame，截图中默认键盘宽高过大、右侧越屏，顶部蓝区落到不可见容器上边；主小窗角臂以包含白条间距的 shell maxY 为锚点，横臂随白条而不是 App 内容底角。说明“使用 visual frame”仍必须明确 visual 的产品语义，不能拿透明宿主或 chrome 外框代替。
- **46 护栏**：键盘由独立裁剪 viewport 定义可视 frame，393×852 参考默认约 `{17,530,359,231}`；host 只在 viewport 内按宽度等比适配，pan/scale 不再直接改 host。主小窗角臂单独使用 `contentCardView` 的屏幕 frame，底部白条 action 继续使用 shell frame。共享纯 C 几何同时覆盖双 frame、scale=`1.00/0.70` 和屏幕裁剪。
- **46 新证据与 47 护栏**：46 日志证明 target viewport 正确，但 host 原 transform 已含 App 小窗缩放，继续 `Concat(originalTransform, fitScale)` 会二次缩放；把已经缩放的 window frame 反算成 host 局部坐标后再应用原 transform，也会得到错误中心。47 因此把原 transform 仅用于恢复，外置时按 source window bounds 映射到未变换 host bounds，只施加一次 carrier scale，并在 `%orig layoutSubviews` 后的异步 reconcile 中幂等对齐。App/键盘顶部蓝区均改为真正交互面，关闭透明穿透和内部 pan 竞争。

### 3.10 启动封面不能早于 client layer reveal

- **证据**：历史 process/Scene/presenter 已存在而 client layer 尚未出现，旧 shell 先显示造成白屏/黑壳。
- **坑**：presenter 创建成功就显示封面，或用伪造聊天页面填等待。
- **规则**：shell 先保持透明；presenter 和真实 client surface 同时 ready 才 reveal；超时/失败清理 cover。
- **状态**：源码有 readiness/reveal/generation gate；冷态首帧待真机。

### 3.11 多任务 authority 不能用“窗口出现”代替

- **版本/设备**：`0.8.8-1+debug`，iPhone16,1，iOS 17.1.1 (21B91)，2026-08-13 10:38:45–10:41:00。
- **症状/证据**：系统日志出现 `SBMainSwitcherWindow` 成为 key/application key；同一时间 MeiFlow 多次记录 `observerInstalled=0`、`classifiedTransitionCount=0`、`active=0`、`occluded=0`、`presenters=0`、`applied=0`。原始证据见 `/private/tmp/meiflow-evidence-20260813-repro-103844/raw/idevicesyslog-live.txt`，SHA-256 `18fbf2542a14c7f6bc3e448dd3c2417eb3ce79c57f5a655035f03f7ccb85eed9`。
- **错误假设**：检测到 `SBMainSwitcherWindow` 或 windowLevel=5 就等价于“已进入多任务并已完成小窗遮挡”。
- **当前规则**：必须同时有有效 authority transition、presenter count 和 `applied=1`；仅 window identity/level 是负向或不完整证据。下一步先核对 iOS 17.1.1 的 hook 安装与事件分类，不先调层级数值。
- **状态**：当前设备已复现；根因候选仍在 `DEVELOPMENT.md`，未把 hook 未安装写成唯一根因。
- **新证据（B-001 复现）**：2026-08-13 10:59:23–11:00:50 同一设备再次出现真实 `SBMainSwitcherWindow` key/application key，但 MeiFlow 仍为 `authority.active=0`、`observerInstalled=0`、`authorityResolved=0`、`occluded=0`，presenter overlay alpha/interaction 保持 `1/1`。原始证据 `/private/tmp/meiflow-evidence-20260813-b001-105923/raw/idevicesyslog-live.txt`，SHA-256 `97ce1479972cff04632a750efc196bdfba49c52188bbe1137388589dd375bb29`。这进一步否定“系统窗口已出现即可推断遮挡已完成”，但尚未区分 hook 安装失败、事件分类失败和 observer 入口变化。
- **截图证据边界**：2026-08-13 11:13:20–11:13:43 的截图再次看到 AppSwitcher 中的小窗/dock，但该时间段没有正在采集或可回溯的设备原始日志。截图可以记录症状，不能证明 authority、snapshot 时序或 hook 根因；后续必须先确认 raw relay 已开始写入再复现。
- **新证据（11:19:30 实机截图+日志）**：真实 `SBMainSwitcherWindow` 成为 key 后，MeiFlow 仍保持 `overlayHidden=0`、`overlayAlpha=1`、`overlayInteractionEnabled=1`，authority `active=0`、`observerInstalled=0`；同一窗口内截图仍显示小窗/dock。原始日志 `/private/tmp/meiflow-evidence-20260813-next-111810/raw/idevicesyslog-live.txt`，SHA-256 `8d08ffd7cfeda8e821fdc9e47d4cb7899d5d028fb6d61298dd01498e7a987760`。另需注意：同轮系统 SplashBoard 后续确实生成并写入微信 snapshot，故不能把 B-001 简化成“系统从未刷新 snapshot”。

### 3.12 汇总 hooks 已安装不等于 switcher observer 已安装

- **版本/设备**：`0.8.8-2`，iPhone16,1 / iOS 17.1.1 (21B91)，2026-08-13。
- **直接证据**：SpringBoard reload 后 `12:18:00.290278` 的合同中，front-display/scene/workspace hooks 均 `installed=1`，但 `SBTransitionSwitcherModifierEvent.description` 为 `exactClassImplementation=0`、`types=""`、`installed=0`。两次正式 AppSwitcher（`12:26:44.868–12:26:58.494`、`12:27:04.118–12:27:09.014`）仍为 `observerInstalled=0`、`classifiedTransitionCount=0`、有效 `authorityResolved=0`，截图中小窗继续可见。raw `/private/tmp/meiflow-evidence-b002-n4HnHH/raw/idevicesyslog-live.txt`，SHA-256 `8a9ecaa5d02fd29d983666a733cd3b8aa130a8867bf4f96c05c5fd507548816c`。
- **坑**：用一个汇总 `hooksInstalled` 表示所有独立私有入口都已安装，会永久跳过未安装的 switcher observer；但 `0.8.8-3` 又证明不能进一步猜成“目标类只是晚加载”——类一直存在，缺的是目标类自身的 direct `description`。另一个易错点是把 details 中 raw `resolved=1` 写成 authority 已建立，实际上对外有效 resolved 还要求 `observerInstalled=1`。
- **当前规则/护栏**：每个 authority hook 必须有独立安装状态、精确 class/selector/types/IMP 合同和受控重试；observer 未安装时继续 fail-closed。窗口 identity/key 只作视觉证据，不能直接升级为正向 authority；不得通过改 `windowLevel` 掩盖安装失败。
- **状态**：`0.8.8-3` 已被 `13:25:10–13:25:30` 设备证据否定为有效修复：attempts 7–9 均 `classAvailable=1/exactClassImplementation=0`，症状复现。当前只准入“核实 inherited owner 后发布目标子类局部 override”的 `0.8.8-4`；若 owner 为 `NSObject` 或 ABI 不符继续拒绝，不能 hook 父类或改 windowLevel。
- **后续**：窄方案和下一包验收见 [`DEVELOPMENT.md`](DEVELOPMENT.md) D0.8；B-001 snapshot 合同继续独立。

### 3.13 私有对象的 `description` 被调用不等于稳定生命周期回调

- **版本/设备**：`0.8.8-4`，iPhone16,1 / iOS 17.1.1 (21B91)，2026-08-13。
- **直接证据**：启动时继承 owner 的子类局部 override 通过 post-check，`observerInstalled=1`；`13:45:12` 曾偶发分类并输出 `occluded=1`。但正式复现 `13:45:28` 的 AppSwitcher window 已成为 application key，系统没有调用对应 description，最终 `occluded=0`，截图中小窗仍可见。证据目录 `/private/tmp/meiflow-evidence-b002-0884.9mEwSy`。
- **坑**：把系统日志为了格式化对象而偶发调用的 `description` 当成每次 transition 都必达的业务回调。ABI/override 安装成功只证明可以拦截该方法，不证明系统会在所需时序调用它。
- **规则**：私有 description/builder 只能做诊断旁证；视觉生命周期必须使用每次真实 UI 状态变化都出现、能严格区分类别并有清除事件的信号。`SBMainSwitcherWindow` identity/key 是必要视觉证据，但 B-003 后续证明它不是充分条件；它必须与 semantic AppSwitcher active 同时成立，且不得单独发布成手势/transition 语义 authority。
- **状态**：`0.8.8-4` 行为失败；`0.8.8-5` 的 exact application-key/resign 门在纯 AppSwitcher 样本中通过，但 `0.8.8-36` 的普通全屏 App transition 证明 key-only 合同过宽。历史通过不阻止新证据修正合同，后续由 3.14 接续。

### 3.14 Retained `SBMainSwitcherWindow` 成为 key 不等于目标仍是 AppSwitcher

- **版本/设备**：B-003 `0.8.8-36`，iPhone16,1 / iOS 17.1.1，`18:23:40–18:24:10`。
- **直接证据**：`18:23:52.208` 精确 transition 目标为 `application`，authority=`resolved=1/active=0`；`18:23:52.229` retained `SBMainSwitcherWindow` 仍成为 application key，旧 key-only 门随即把 Launcher/Shell 设为 `alpha=0/input=0`，直到 `18:24:03.950` resign/hidden。`18:23:59` 底角触摸、系统手势 assertion、五项布局与震动全部发生，但 Launcher 仍不可见。关键片段 `/private/tmp/meiflow-evidence-b003-08836-20260814.3a96yi/b003-182340-182410-key.txt`，SHA-256 `1bf95a78ef07985ef16873129eb3d7078c944a6027e57ccb210fc9b66f13b009`。
- **错误假设**：把“精确 window class + application key”当成 AppSwitcher 正向语义；或者看到全屏 App 覆盖小窗就直接归因于跨 Scene compositor/windowLevel 无效。这里 window 实际存在且代码主动把 alpha/input 清零，手势也已经成功。
- **当前规则/护栏**：AppSwitcher 视觉门必须是 `authorityResolved && authorityActive && exactApplicationKeyVisualEvidence`。普通 `application/home-screen` transition 即使 retained switcher window 为 key，也不得隐藏 MeiFlow。真正 AppSwitcher 遮挡时，底角手势必须在 eligibility 阶段拒绝，不能只震动但隐藏 UI。
- **层级规则**：全屏 App 与 FloatingDock 是不同层级；产品合同要求小窗与可见 fan/More 同属 Dock 之上的 MeiFlow 窄层级带。内部使用小偏移保持 fan 控件高于 shell，不把“同一层级”实现成完全相同且依赖插入顺序的数值。CoverSheet、Control Center、LockScreen 和真正 AppSwitcher 继续走独立遮挡合同。
- **状态**：根因和方案已闭合，`0.8.8-37` 源码/离线护栏已完成，等待目标设备验收；没有修改 Scene、owner、SurfaceLease、host 或 key-window 所有权。

### 3.15 锁屏 BOOL 读取失败不等于“明确未锁定”

- **直接证据**：源码复核发现旧通知入口在 `isLocked` selector 缺失、签名不符或调用异常时返回 `NO`，随后把它当作 unlocked 继续尝试消费 banner transition；这与其他 owner/ABI 路径的 fail-closed 约束不一致。
- **坑**：用一个 BOOL 同时表示 locked/unlocked/unresolved，把“读不到”静默折叠成业务允许。
- **规则**：系统安全/所有权类读取使用三态；通知下拉只有明确 `unlocked` 才进入 SmallWindow admission，`unresolved` 和 `locked` 都完整回系统原实现。日志只记录 reason/contract，不记录通知内容。
- **状态**：59 源码已加入 `unresolved/unlocked/locked` 和 source guard；目标设备 locked/unlocked 负路径仍纳入同包验收矩阵。

### 3.16 Backend 事务未完成不等于应丢弃 Launcher 手势

- **版本/设备**：`0.8.8-59`，iPhone16,1 / iOS 17.1.1，2026-08-17 `16:14:42–16:14:46`。
- **直接证据**：close 请求后约 31ms shell 已 detach；之后三次底角触摸均被已安装的全局 recognizer 收到，锁屏、方向、overlay、开关都通过，却因 `inputSuppressedForTransition=1/rejectGate=input-suppressed` 被丢弃。keepalive owner 在约 2.71s 后提交，下一次触摸立即 latched。聚焦日志 SHA-256=`a5e8cb3e79d64b2c455b9b258895bd7ef4f3faefffd3e01de6fdf0110b419f6f`。
- **坑**：用一个 Boolean 同时表达“不能并行变更 Scene owner”和“不能识别用户意图”。Router 已有安全串行队列，但 Launcher 在请求到达 Router 前就丢弃触摸，使入口响应时间被系统 owner 收敛时间绑定，最坏可接近 keepalive 的 5 秒 timeout。锁屏恢复的 0/250/750ms 采样与额外 500ms debounce 也会产生同类体验。
- **规则**：真实锁屏和系统 overlay 继续拒绝；MeiFlow 内部 transaction/recovery 不得阻塞普通 App Launcher 意图。手势/UI 即时反馈，业务提交使用单一 latest-wins intent，完成标准队列和 owner/recovery 后再重验并执行。不得为了“立即打开”并行创建 Scene 或跳过 Registry/SurfaceLease。
- **60 真机修正**：60 已证明手势可在 close 后约 `685ms` latched，且 Launcher 选择能以 `sceneMutation=0` captured；但当前 drain 把 transient CoverSheet/Switcher 直接当永久取消，微信和抖音轮次都没有进入 reopen。另一方面，manual keepalive close 在用户可能反悔前就不可逆地 `deactivate/invalidate` presenter，随后 owner-indeterminate 最长等待 5 秒；即便仅把 cancel 改成 defer，也不能满足同 bundle 立即呈现。
- **解锁修正**：`rawState=0` 后 `0.788s/1.472s` 的手势仍因 outgoing `SBCoverSheetWindow` 被拒，到约 `2.276s` 才 latched。只凭 class/hidden/alpha/windowLevel 不能把“已认证但动画壳仍在”当作真实锁屏。输入准入、视觉遮罩和 Scene mutation 必须是三个状态，不得再次合并成一个 `overlayOccluding` Boolean。
- **61 源码合同**：只对稳定 Lightweight 白条双击增加 5 秒 `manualCloseParked`；同 bundle 精确恢复不调用 Scene Provider，异 bundle/超时/失败仍使用旧 hard-close。pending 只有数据/开关无效或 10 秒 TTL 到期才永久取消，系统瞬态以 generation-bound 100ms 重验。CoverSheet 例外必须同时满足已观测 `locked -> unlocked`、3 秒窗口、无 Switcher/Control Center 且 CoverSheet 尚未 hidden；初始 unlocked 与稳定通知中心不放行。
- **状态**：61 已安装并由三轮目标设备日志证明 `manual-close-parked -> manual-close-parked-restored`，用户确认此前其他问题均消失；该分支通过。新增唯一缺口转入 3.17。

### 3.17 锁屏撤销 remote layer 时不能直接暴露空 host

- **版本/设备**：`0.8.8-61`，iPhone16,1 / iOS 17.1.1，2026-08-17 两轮锁屏/解锁。
- **直接证据**：锁定边沿 exact Scene/handle/process 仍稳定且 `contentState=2/layerCount=1`；解锁后同一身份先变 `contentState=0/foreground=0`，约 750ms 后为 `layerCount=0/presenterReady=0`，但 Presenter 仍 `clientSurfaceFrozen=0/hostAlpha=1`。现行保守流程再等 500ms 才 rebind，约 75–128ms 后 replacement host 恢复 `contentState=2/layerCount=1`。两轮黑帧分别约 1.36s/1.38s，用户截图显示 shell 正常、内容区全黑。
- **对照**：最后一轮全屏 App 锁屏/解锁时没有 MeiFlow record/worker/recovery，用户确认解锁后立即可点击。Apple 公开 UIKit 文档允许普通 App 在后台/回前台时使用 UI snapshot，但当前私有日志没有 full-screen layer/readiness 证据，不能断言本轮究竟保持 live layer、快速重建还是短暂使用 snapshot；只能把“用户可交互前已恢复 live foreground”作为产品时延目标。
- **坑**：把“same Scene identity 保持”误等同于“同一个 remote layer 始终有内容”。锁屏可以在不销毁 Scene/handle/process 的前提下清空 layer；只等 rebind 成功会在中间暴露黑 host。反过来直接提前 rebind 会削弱已经验证的稳定解锁/身份门。
- **建议合同**：锁定时在 live layer 尚健康的 exact generation 内冻结最后一帧；快照仅驻内存、不可交互、仍低于 LockScreen。一收到 raw unlocked 且共享锁状态也明确 unlocked，使用 exact witness/generation/lease/readiness-loss 立即 same-Scene rebind，不再把 750ms sample 与 500ms debounce 放在用户可见路径。快照只覆盖目标设备实测约 75–128ms 的 rebind 空档；replacement identity/readiness/live binding 成立后原子恢复 host 与输入。无恢复必要时立即 thaw；身份变化/Scene destroy 清理快照；捕获失败仍立即 rebind；重新锁定不得 reveal；bounded retry 失败不能永久保留可交互静态图。
- **62 源码合同**：锁定 exact witness 成立后先 in-memory freeze；raw/shared unlock 后第一个 authoritative background/content-loss 样本立即 rebind，删除旧 500ms debounce。replacement host 在 snapshot 后保持 hidden，以专用 frozen structural/live binding 验证；ready/contentState 2/layerCount 和 same Scene/handle/process 成立后才 thaw、恢复输入并走原稳定合同。后续样本只在 readiness 尚未切换时 fallback；重锁不 reveal，bounded 失败关闭小窗而不保留可交互假图。
- **状态**：62 源码、更新后的 lock-state guard、43 个离线阶段与 RootHide arm64e 预构建通过；待最终冻结/验包和目标设备连续三轮验证黑帧消失且首次触摸可用。

### 3.18 Exact background Scene 不保证暴露 `mutableSettings`，exact identity 也不等于失败应恢复全屏

- **版本/设备**：`0.8.8-132`，iPhone16,1 / iOS 17.1.1，2026-08-25 `12:32:38–12:33:48`。
- **直接证据**：两次底角手势均提交`com.tencent.smoba`，Router正确得到`decision=existing-background-exact/workspaceLaunchRequired=0`，同Scene/handle/process且无新进程；但三次`exact-background-geometry-request-v132`均为`mutableSettings=""/contractsComplete=0/requestIssued=0`，因此没有进入owner transaction或Presenter。三次abort又都为`restoreFullscreen=1`，随后MeiFlow主动Workspace open王者。raw=`/private/tmp/meiflow-088132-live.cdO0r3/idevicesyslog-full.txt`，SHA-256=`a8d1e3d057e32e3bc51fb9b74ff37ddc0d1052814a8cf3291bb08c3b69011cd8`。
- **错误假设**：认为任何`FBScene`都有可直接取出的`mutableSettings`；或者把“必须复用同一exact Scene”解释成“任何失败都要恢复该App全屏”。前者在目标设备上根本没有receiver，后者把从Home发起的小窗请求错误改成可见全屏App。
- **当前规则/护栏**：打开链不得再从background Scene读取或写`mutableSettings`。目标frame只能进入已经过ABI与readback验证的transition parameter mutable settings，再由`FBUpdateSceneTransaction`提交；completion/lifecycle/Presenter host仍是最终门。失败恢复全屏只取决于`activeRequestStartedFromTargetFullscreen`，不能取决于`exactSceneOnly`。
- **133后续证据**：两次热态input均`parameterFrame=852x393/parameterFrameMatch=1/exactIdentity=1`，但冻结`UIApplicationSceneSettings`不暴露display getter，`parameterDisplayMatch=0`令transaction仍未开始；同一次参数构建在mutable settings阶段已经强制验证display setter/getter同对象，否则函数会返回失败。把冻结对象的缺失getter再当失败，是重复且不可满足的审计门。两次rollback均`startedFromTargetFullscreen=0/restoreFullscreen=0`，保持Home合同实机通过。
- **134决定性证据**：transaction input接受`852x393`，约122ms后同一Scene completion/lifecycle均为`852x393/frameMatch=1`；系统Owner transaction和Home后接管点成立。但completion后约3ms首代Presenter host仍为旧`393x852`，Provider硬门立即销毁，既有opening refresh未获得执行机会。不得把stale首代host再归因于Scene frame、参数或接管点失败。
- **135后续证据**：target Scene、隐藏staging和stale首代host均成立，但App Bridge与Presenter host都保持旧`393x852`；旧refresh先要求`clientWindowGeometryReady`，因此`refreshAttempted=0`直至12秒超时。这证明“先等client target bounds再重建Presenter”是循环门，不是Scene transaction失败。
- **136否定证据**：一次same-Scene replacement已真实执行且exact身份不变，但replacement host仍为`393x852`、layer未换代、App bounds未变化；继续重复Presenter或增加延时没有证据。与此同时App原始系统日志明确收到`frame=852x393`的`FBSSceneSettingsDiff`，因此“client没收到frame”也被否定。
- **状态**：background mutable-settings与Presenter-only两条支路均已停止。144证明nil-requester SceneView仅是背景壳；145只读配套SceneViewController ABI且继续fail-closed。生命周期通过后删除跨方向旧Presenter/refresh逻辑，禁止保底并存；同方向Presenter保留。

### 3.19 全局 UIKit Publisher 的“只读”访问也可能重入 UIKit 初始化锁

- **版本/设备**：`0.8.8-137`，iPhone16,1 / iOS 17.1.1，2026-08-25 `14:40:36–14:42:27`。
- **直接证据**：王者三个进程与小红书一个进程都只输出`bridge event=client-started`，未输出原有
  `foreground-state`或137新增App证据；分别在20/20/20/60秒后被process-launch `0x8BADF00D`终止。
  四份`.ips`主线程一致为`+[UIScreen initialize] -> _UIScreenInitialDisplayConfigurationLoader ->
  _UIApplicationConfigurationLoader dispatch_once`；精确符号化到
  `MFAppSceneStatePublish -> MFAppSceneStatePublisher.start -> MFForegroundBarrageClient.start -> tweak initializer`。
- **根因**：137在Publisher首次同步publish、尚无active window时执行
  `windowScene.screen ?: UIScreen.mainScreen`。application-support线程当时又在等待SpringBoard初始化上下文，
  形成UIKit启动循环等待。`rootViewController.view`还会触发lazy view loading，亦不得放在全局取证路径。
- **规则**：注入所有UIKit App的启动入口只能使用已长期验证的UIApplication/connectedScenes/window value发布；
  禁止同步初始化UIScreen、强制加载root view或读取private client/parameter settings。额外Scene证据必须位于
  SpringBoard小窗事务，或由App fully-active后的显式、目标化请求触发；不得在`%ctor`自动执行。
- **状态**：137已否定。138源码恢复136 Publisher并新增反向门，Final包中不存在137 App marker；待设备安装后
  先以两个普通App验证`client-started -> foreground-state`且无watchdog。

### 3.20 Controller 双画布的正确尺寸不等于真实 App Surface

- **版本/设备**：`0.8.8-147/149`，iPhone16,1 / iOS 17.1.1，149证据窗口
  `2026-08-25 19:46:29–19:48:17 +0800`。
- **直接证据**：正常全屏王者的系统presenter为`852×393`并含同尺寸`CALayerHost`。149小熊猫请求正确识别
  content=`3`、container=`1`、reference=`852×393`，exact Scene owner事务和现有
  `UIScenePresentationManager`均成立；但旧分支随后创建`SBDeviceApplicationSceneViewController`，初始root=
  `393×852`、owned SceneView=`852×393`。附着后owned SceneView回到`393×852`，只有
  `SBApplicationSceneBackgroundView`，`concreteRemoteLayer=0/liveBinding=0`，最终超时关闭。
- **错误假设**：把本地Controller拥有两个方向正确的UIView画布，或`heuristicLive=1`，解释为已经取得目标App的
  remote Surface；再将其作为系统manager路径的跨方向兜底。
- **当前规则**：四场景只允许exact Scene的`UIScenePresentationManager`创建一个presenter/presentationView。
  Controller双画布不得被调用或fallback；真实`CALayerHost/CAContext`、Scene/handle identity和live binding全部成立
  才能reveal。不得用frame、transform、pixel rotation或延时掩盖缺失Surface。
- **150后续证据**：单manager路径已成功创建并prioritize `_UIScenePresenter`，真实
  `CALayerHost/liveBinding=1/bindingFailures=none`成立；Controller调用和fallback均为0。但系统host/client仍按
  container固定为`393×852`，与Scene/parameter `852×393`不匹配。default/actual context没有直接size/frame/
  orientation合同，不能猜setter或以frame/transform补偿。raw=
  `/private/tmp/meiflow-088150-live.lvhaDY/idevicesyslog-full.txt`，SHA-256=
  `0e2affc31466ad1ae741c117c3233315035d720df83a3a5b923c9440b4060129`。
- **151后续证据**：generic presenter的三个context阶段均`hostTransformer=nil/layerPresentationOverrides=nil`，
  `UISceneLayerPresentationContext`只有`transformer:UITransformer`，mutable transformer仅add/remove/replace视觉
  transform；没有reference size/frame/orientation。故“把错误393×852 Surface旋转成横屏”正式关闭。但系统真实
  暴露`UISceneLayerTargetFactory targetForContextID:`与manager `createPresenterForLayerTarget:*`，151没有读取正确
  full-screen `CALayerHost 852×393`的Context ID与Home release生命周期，不能把generic presenter失败扩大为所有
  原生Surface缩放路线。raw=`/private/tmp/meiflow-088151-live.ATrYEU/idevicesyslog-full.txt`，SHA-256=
  `ce2dbcc6eae1599b189390f124a0753303fe8a84c4d7fd762271807a80bf0ec8`。
- **状态**：Controller双画布、generic presenter geometry setter和错误Surface视觉旋转均已否定且不得恢复。152只读
  exact landscape CAContext的多命名getter、Scene layer-manager对应关系及owner release生命周期；不构造target。
  只有唯一、持续有效、明确属于同一Scene/handle/process的`852×393` Context ID成立后，才允许讨论隐藏layer-target
  presenter；否则关闭该剩余原生layer-target方向。
- **152后续证据**：正确王者full-screen `CALayerHost 852×393`唯一`contextId=1073846246`，BackBoard明确映射
  `sceneID:com.tencent.smoba-default/PID 18344`。Home release pre仍有效且remote=1；原setter返回后同presenter/view
  暂存但LayerHost列表空、remote=0，0秒弱引用已nil，此后旧ID不再出现。Scene事务input无layer，completion才产生
  新`contextId=918447463`，它与generic floating `393×852`完全一致。故“Home后再找旧横屏Context”正式关闭；
  “Surface活着时预建target是否能保活Context”尚未验证。raw=
  `/private/tmp/meiflow-088152-live.O2AueR/idevicesyslog-full.txt`，SHA-256=
  `9c71a4bd31be2258384a7a28b77cfd2a0062f9273f5ea192ac796685da7ddf98`。
- **153规则**：只允许在正确full-screen landscape Surface active时，以exact `contextId`调用一次ABI匹配的
  `targetForContextID:`并有界强持有target；不得持有source presenter或创建layer-target presenter。target对象仍在但
  BackBoard/Scene/remote Context消失，只能证明它是值对象，不得将保存的旧整数传给presenter；只有旧Context和remote
  binding跨release持续有效，才准入下一阶段hidden layer-target presenter。
- **153实机结果**：factory确实返回`_UISceneLayerTargetWithContext`，内部`_context`和`matchesLayer:`用于匹配；target
  在Home release、0/0.05/0.25/1秒及30秒边界前一直存在，但原full-screen remote仍`1→0`，旧Context退出
  BackBoard/Scene映射，后续生成新的错误`393×852/contextId=1300481340`。因此“target本身保活Context”已否定。
  raw=`/private/tmp/meiflow-088153-live.H1e9eA/idevicesyslog-full.txt`，SHA-256=
  `2ecfbab97532b46ecd7701a6e3d860cabd620b8b8bfff4bb153bb0de89121719`。
- **154规则**：下一层只创建无priority、未激活的layer-target presenter；它可能是真正申请Surface生命周期的对象。
  创建必须延迟一主队列turn避免owner hook重入；不得activate、modify context、持有source presenter或显示。若创建本身
  自动抢prioritized owner、断言或改变full-screen，应立即关闭该路线；若对象存在但Context仍死亡，说明只有active
  overlap才可能handoff，必须单独做高风险回滚设计。
- **154实机结果**：`createPresenterForLayerTarget:identifier:`确实返回`_UIScenePresenter`和原生`852×393`
  `_UIScenePresentationView`；新对象在Home release、0/0.05/0.25/1秒均持续存活。但原full-screen owner仍同步
  `preRemote=1/postRemote=0`，`contextId=2019777151`从原LayerHost列表消失，王者随后正常进入
  `running-suspended-NotVisible`。所以“正确target/view + inactive presenter强持有”已否定，继续增加持有时间没有
  证据价值。raw=`/private/tmp/meiflow-088154-live.UhFX9F/idevicesyslog-full.txt`，SHA-256=
  `975fce1c61e31f7d5cf3df402866b5ab802a71f03e6d7653b6ba39abac51e211`；focused=
  `/private/tmp/meiflow-088154-live.UhFX9F/focused-owner-retention.txt`，SHA-256=
  `f90068e63058c512ccd71ec5286f35e1967b2fbb1e12d25c095dbb333f45f1d5`。
- **155规则**：下一步只能在原Context尚活的Home Prepare窗口验证active owner overlap。必须每代一次、下一主队列turn、
  全部live identity/Context/ABI门通过才activate；无论正常返回还是调用后异常，只要实际发送过activate，bounded cleanup
  都先deactivate再invalidate。禁止把这条取证路线提前接入业务小窗或恢复generic Scene重建兜底。
- **155实机结果**：Home Prepare=`15:04:06.142`，BackBoard在`15:04:06.166`仅将`contextId=26055615`
  从foreground改为inactive；下一turn gate在`15:04:06.203`得到`uniqueSourceOwner/sourceRemote/exactScene/
  exactLandscapeBounds/三项ABI=1`，唯独`sourceContextPresent=0`，故两次重复Prepare都`gatePassed=0`且
  `activateInvoked=0`。约770ms后的owner release pre又从source LayerHost读到`26055615/I16@0:8`，release post
  才为空。因此“单帧LayerHost数字getter未命中=Surface已死”是假设错误；它是transition层树的瞬时观察，不是稳定
  target identity。raw=`/private/tmp/meiflow-088155-live.LeT2Lh/idevicesyslog-full.txt`，`240442383` bytes /
  `1377636`行，SHA-256=`7162738c00b4ac8d50cd31e1f0f806092d09771069d820644ea64a4e2c8465cf`；
  focused=`/private/tmp/meiflow-088155-live.LeT2Lh/focused-gate-timeline.txt`，`165423` bytes / `1342`行，
  SHA-256=`ad131a5bbf0b06e4fdd1833e5d94d9c2bca9274fb57dbbde8ee2dfe6d7e836fb`。
- **156规则**：先以target自身已观察的`matchesLayer:`谓词与实时LayerHost建立只读时间序列。若数字getter缺失而
  exact target仍唯一match，后续功能gate才可考虑使用matcher；若Prepare后全部不match，则必须寻找更早的系统事务
  接点。156不得发送activate/deactivate，也不得仅凭`sourceRemote=1`放宽准入。
- **156实机结果**：target与matcher ABI均真实存在，但CALayerHost候选类型错误。Prepare同步、下一turn、
  `+10/+25/+50/+100/+250ms`和owner release pre共8次均`matchesLayerInvoked=1`，随后抛同一
  `NSInvalidArgumentException: -[CALayerHost contextID]: unrecognized selector`；因此`matchesLayer=0`不是正常false。
  transition Host的lowercase`contextId=3101713699`，release-pre换回source Host且`contextId=1911003970`，仍因缺少
  大写`contextID`异常；release-post Host为0。说明`UISceneLayerTarget`参数是Scene-layer descriptor/model，不是
  CoreAnimation Host。raw=`/private/tmp/meiflow-088156-live.fuMu8G/idevicesyslog-full.txt`，`158632707` bytes /
  `1018618`行，SHA-256=`ba2cb48ae6b2fe446da97fa774cc66dd339d7f000e6b512985bf72ecec2d568b`；
  focused=`/private/tmp/meiflow-088156-live.fuMu8G/focused-layer-target-match.txt`，`78121` bytes / `523`行，
  SHA-256=`b2e1432b4b13d7afa3c08a776045f25b971b1f7ff2293c11361364e56145537d`。
- **157规则**：matcher候选改为exact `sourcePresenter.scene.layerManager.layers`模型；必须先读取并精确验证大写
  `contextID I16@0:8`，再调用matcher。CALayerHost仅记录小写`contextId`用于模型层与渲染层关联，matcher调用固定为0。
  若Scene layers没有合法candidate，则记录0并停止，不能退回CALayerHost或直接activate。
- **157实机结果**：`FBSceneLayerManager`有两个稳定`FBSceneLayer`。source model token=`0x282197a00`、
  `contextID=4018120400/I16@0:8`，九个采样点均`matchesLayer=1`；aux token=`0x282194c80`、
  `contextID=406648542`，均为false。累计18次matcher、9 true/9 false、0异常。Prepare期间Host是transition
  `contextId=372392590`，release-pre才出现source/aux两个Host，release-post Host=0但两个model和match结果仍存在。
  因此matcher是唯一、稳定的target identity，但不是Surface liveness；后续gate必须同时证明source owner尚未release与
  presentation Host仍存在。raw=`/private/tmp/meiflow-088157-live.v0qund/idevicesyslog-full.txt`，`113845569`
  bytes / `710834`行，SHA-256=`41325ff9a856a6daba5e2ebcad28ec8e4774987398923206df9594262d7e4f8a`；
  focused=`/private/tmp/meiflow-088157-live.v0qund/focused-scene-layer-match.txt`，`102163` bytes / `588`行，
  SHA-256=`423cc39d8e65346b597863d9f51a5be115f5e4eee7bb28994e45eff01e029d81`。
- **158实机反证**：`activate`确实同步触发系统新owner=`0x280221d60`，setter是fresh
  `nil -> retained presenter / assign-presenter`，且新presentationView在0/0.05/0.25秒均有exact source Context Host。
  旧代码却只接受source presenter被`replace-presenter`，把真实assignment误记为`currentOwner=0`，随后主动
  deactivate，才触发target owner release。因此“active失败=系统没有转交owner/没有Surface”是错误结论。
- **159规则**：fresh owner seed不具备generic setter-shadow replace capability，不能伪装成replace；只能用本次pending
  generation、未改setter实参、distinct source/target owner、owner/new-presenter/retained exact Scene、base hook完整及
  exact Context Host联合准入。target先live再观察source release，采用make-before-break；0.25秒target/Host失败或3秒source
  未release才早清理。旧replace-only条件不保留为fallback。
- **159实机反证**：source release后1秒target owner和真实Host仍完整，说明owner overlap/handoff已成立；但随后同一Scene
  Logical Deactivate令App PID转Suspended，3秒时owner/view对象仍在而Host/layers归零。因此“target presenter仍current=
  App仍会持续运行/提交Surface”是错误假设。presentation owner与FrontBoard/RunningBoard execution lease必须分开建模。
- **160规则**：先验证最轻的已有TaskBridge background suppression，不凭名称假定其等于RBS assertion。保护必须是exact
  Scene/identifier、token化、有界且与正式session引用安全；source owner仍需正常release。若deactivation reasons已清零且
  App/Host保持到10秒，才采用该性能路线；若仍暂停，再使用129已有正证据的最小`FBUpdateSceneTransaction`，不得同时叠加
  两种保活方式掩盖因果。
- **160热恢复反证**：快速热开到Home仅约1.15秒，仍未进入active；early target context=`1025325218`，Home Prepare
  当前Scene layer与release-pre真实Host=`951895879`，old target matcher真实false且无异常。故“同一Scene期间
  LayerTarget/contextID永久稳定”错误；延长保留期或放宽matcher都会把过期Surface引入active路径。
- **161规则**：active target必须在Home Prepare late-bind当前Scene layer。early target只允许帮助从多个合法layer中唯一
  选择；early零match时只接受单一合法current layer。fresh factory后必须对全部候选唯一matcher=true且命中所选layer，fresh
  presenter才可安装。旧presenter立即invalidate，旧target不得作为fallback；多候选无选择、异常或fresh mismatch一律停止。
- **161实机反证**：fresh target/presenter和系统owner setter都成功，direct样本也有真实Host；但新identifier
  `meiflow-prepare-layer-*`不在通用`relevantApplicationPresenter`分类，setter证据跳过view traversal，使真实owner被误记为
  timeout。因此“新内部identifier只影响日志名称”错误；identifier同时是证据遍历准入合同。
- **162规则**：不增加第二白名单；fresh presenter复用canonical `meiflow-pre-release-layer-`前缀，并增加`prepare`组件与early
  distinct。gate要求canonical/distinct，源码测试禁止旧fresh前缀；owner accepted时必须明确view traversal未跳过且Context Host真实。

## 4. Barrage

### 4.1 Darwin notification 不是消息队列

- **证据**：历史突发消息测试观察到 Darwin 通知可合并/延迟，latest-only 会覆盖中间消息。
- **坑**：把 callback 次数当事件数量，或只保存一条 latest payload。
- **规则**：服务端保留带 sequence 的有界队列；Darwin 只唤醒；客户端按 lastSequence 拉取全部后续；过期后清理且不落盘。
- **状态**：历史已验证；当前 transport 离线边界通过，瞬时 eligibility 漏取仍待设备。

### 4.2 队列不应等待上一条动画完成

- **证据**：旧全局 `animating` 布尔值导致突发通知延迟；改为同轨独立动画后历史行为恢复。
- **坑**：让后续事件等待上一条动画完整结束。
- **规则**：每条标签按速度/理论位置/尾距计算起点；generation 只负责失活清理，不用全局锁堵住队列。
- **状态**：历史已验证；当前纯逻辑/源码检查通过，设备切换待补。

## 5. QuickReply

### 5.1 profile 文件存在不等于进程已 apply

- **证据**：历史 kernel 日志出现 `deny mach-lookup com.xcode.notificationbridge.ipc`，包内虽有 profile，客户端仍找不到 port。
- **坑**：把安装 profile 当作运行时权限。
- **规则**：Barrage client 显式 apply `MeiFlow`；QuickReply 使用 `MeiFlowQuickReply`；记录 apply 结果，不记录“文件存在”作为授权证据。
- **状态**：旧 IPC 问题已修复；当前微信重握手待真机。

### 5.2 Registry 满容量不能永久拒绝新会话

- **证据**：`MFInProcessConversationRegistry` hard maximum 为 32；旧满容量路径会让新会话永远返回 capacity。
- **坑**：满容量时永久拒绝，或无保护集合地随机淘汰。
- **规则**：淘汰优先级为 `Unsupported -> Unknown -> Verified+Ineligible -> Verified+Eligible`；同类按 activation/observed/first sequence 和 opaque token 稳定排序；保护 registry active key 与 adapter published active key；清理所有 native/navigation/avatar/retry 映射；全候选受保护才 fail-closed。
- **状态**：源码/离线测试通过；32 条真实会话压力待真机。

### 5.3 chat-to-chat UIKit rollback 不能证明微信业务状态

- **证据**：历史 `stack=2`/top controller 变化无法证明微信 active conversation；旧 pop + UIKit rollback 已从生产路线移除。
- **坑**：以 UIKit 栈不增长或页面看起来正确，推断私有 conversation 状态已恢复。
- **规则**：只允许精确 current/target CContact、native sequence/weak identity、ABI/IMP/full-hook/settled surface 全部满足的同 surface `chat-push`；一次调用，失败负 ACK；未经设备证据不得写成 chat-replace 已验证。
- **状态**：旧方向已否定；当前 guarded route 待真机。

### 5.4 ACK 只代表 transport/native command ACK

- **证据**：协议将 acknowledged、success、reason、TTL 分开；Dock 仅在 success ACK 后更新 selected。
- **坑**：收到 ACK 就宣称 SmallWindow、Workspace、surface 全局稳定。
- **规则**：ACK 只授权本次 request 的 selected 更新；全局状态必须另核对 generation/lease/owner；超时、负 ACK、旧 generation、晚到 ACK 不改变 selected。
- **状态**：协议边界已护栏；设备联合时序待验证。

### 5.5 generation rebinding 不能把早期空快照当完成，也不能用 Store 伪装成功

- **证据**：53 真机中 shell 于 `13:33:34.377` reveal，`13:33:35.427` 收到 `revision=1/items=0` 后 Dock 从持久视觉闪现转为空；真正的 261 项完整 inventory/rebind 到 `13:33:40.484` 才到。transport 的 261 项链路成功，闪烁发生在 Coordinator 对“完成”的解释和旧视觉引导层。
- **坑**：`rebindComplete` 只代表一次观察可判定，却被当成完整主列表；或者为了掩盖失败继续显示 SpringBoard Store 头像，让 UI 看起来正常但当前进程没有真实锚点。
- **规则**：新 generation、revision 0、空集合、`rebindComplete=false` 或任一项目校验失败都清空 Dock；只有当前进程 `revision>0 && rebindComplete=true && incoming.count>0 && accepted.count==incoming.count` 才发布。控件仅在同一权威投影内按 opaque handle 原地复用，native pointer 永不跨代。
- **状态**：54 的日志证明真实 inventory/rebind 和 Presenter 门均通过，但 live snapshot 的 unread overlay 把 C `&&` 的 `int` 结果直接装箱为 CFNumber，导致 Coordinator 的精确 CFBoolean 门拒绝 261/261 项；55 改为显式 BOOL 后装箱，真机已得到 `incoming/accepted=261/261`、`authoritative=1`、`visible=1`，该断点关闭。

### 5.6 历史 HMAC value-only rebind 不能冒充当前 schema v4

- **历史证据**：早期实现只持久化 stable HMAC、头像和计数/顺序，并固定截断 32 条；它不能恢复新 generation 的 `CContact`、navigation 或 manager。
- **坑**：把早期 HMAC probe 的边界继续写成当前生产 transport/store 合同，便会错误声称 username 不跨进程，或反过来把 HMAC 当作可逆联系人身份。
- **当前规则**：StableIdentityProbe 的原值不离开 probe，只向 Adapter 返回设备本地 keyed HMAC；完整 inventory 的 authenticated rebind 则明确传输内部 `internalUsername/nickname` 和布尔 `hasUnread/unreadStateKnown` 到 SpringBoard-owned schema v4。schema v4 还持久化 `avatarVerified`，旧微信 schema v2/v3 头像按既有同步 provider 迁移为 verified，旧 QQ/抖音头像迁移为 unverified。微信 client snapshot 仍不含身份或 unread 字段，SpringBoard 只在 Dock 投影叠加自身布尔 unread；任何身份原值、具体未读数都不得展示或写日志，native pointer 永不持久化。
- **状态**：旧微信容器 store 已删除；当前 4096 只作异常安全门，正常路径完整枚举主列表。

### 5.7 绿色未读圈不能用打开次数冒充

- **证据**：`0.8.8-51` 真机日志只把 `getUnreadCountInSession:` 钉为返回 `q`、参数 `@,:,@` 的 wrapper forwarding ABI，并没有证明对象实参类型。52 逐项传入 `MMSessionInfo` 后，三个微信 PID 都以 unrecognized selector `length` 在 inventory 内崩溃，证明实现按字符串消费参数。53 因此只在 `m_nsUserName` 得到有界、无控制字符的 exact `NSString` 后调用；SpringBoard bulletin 快路径仍只有唯一身份命中才按 opaque handle 标记。
- **坑**：把 activationCount/最近打开时间解释为最新消息。
- **规则**：`hasUnread` 只来自权威 inventory、唯一通知身份或前台唯一列表根中的同一 exact getter；未知读取不得清除已有状态。前台增量只传当前 generation 的 `opaqueHandle + CFBoolean`，整批认证后一次写盘/刷新；切入新的 selected 会话或精确激活 success ACK 才清除。未固定头像显示与蓝圈同宽的 `2pt` 绿圈；固定头像永久只显示彩虹圈。未读不进入固定/常用/原生排序。
- **状态**：55 真机已证明完整 inventory `261/261`、positiveSessions=38、Dock `accepted=261/visible=1`；56 又证明 handle-only delta 多次 `detected/accepted/completed`，但列表可见门在“会话 A 中 B 来消息”时暂停。57 三轮确认 `p_notifyNewMsg:withNotifyFlag:` 为 `v32@0:8@16q24`/offset 64870864、`OnUnReadCountChange:` 为 `v24@0:8@16`/offset 64941972，owner/image 均为 MMNewSessionMgr/WeChat。58 删除轮询并以两个 contract-gated hook 触发 180ms debounce scan，用户按 A→B、绿圈显示/清除流程确认无问题，本阶段结案。

### 5.7.1 常用计数增长必须回写 SpringBoard Store

- **证据**：微信进程 registry 的 native 激活会增加 `activationCount`，但旧 snapshot 接收路径只更新 SpringBoard 内存快照，没有把增长值写回当时的 schema v2；微信进程重建后 rebind 因而只能恢复旧计数。当前 schema v4 延续单调合并合同。
- **坑**：看到 transport snapshot 中计数增长，就误认为“常用会话”已经跨后台、杀进程或重启持久化。
- **规则**：authenticated snapshot 按 opaque handle 单调合并计数；未知 handle 整批拒绝，旧值不能覆盖新值，无增长不写盘。常用开关只控制投影，不删除计数。
- **状态**：源码、Foundation Store 测试与 arm64e 构建已通过，目标设备的后台/杀微信/整机重启排序仍待验证。

### 5.7.2 Dock 黑名单必须先于所有排序并保留稳定身份

- **证据**：普通 complete inventory replace 会删除暂时不在主列表的记录；若黑名单只保存 opaque handle 而 Store 又删除对应记录，会话再次出现时可能获得新 handle，从而绕过过滤。
- **坑**：只在 UI 数组里移除头像，或把内部 username 复制到普通偏好和日志里做黑名单。
- **规则**：黑名单只持久化 opaque handle，过滤优先于固定、常用和后续未读；complete replace 额外保留黑名单 handle 的 value 记录。Dock 下滑必须纵向锁定并先确认，设置页恢复只删除 opaque handle。固定会话加入黑名单时同步清除固定状态。
- **状态**：源码合同、设置 Bundle 编译与 Store 身份保留测试已通过，真实横向滚动/下滑冲突和设置恢复动画待设备验证。

### 5.8 微信启动 watchdog 与 profile loader 锁竞争

- **证据**：历史 `WeChat-2026-08-12-174823.ips` 与同日报告记录 8.0.75.33 启动约 20 秒后 `FRONTBOARD 0x8BADF00D`；主线程在 probe -> publish snapshot，后台线程同时进行 profile `dlopen`/apply。
- **坑**：在 transport 共享状态锁内同步做 `dlopen/dlsym/libSandy_applyProfile`，并在 probe 构造栈内同步注册首个 snapshot。
- **规则**：动态加载/profile apply 放锁外；Barrage/QuickReply 各自 in-flight guard；首次 snapshot 延后到下一主队列循环；必须用当前包设备启动 watchdog 结果确认修复。
- **状态**：源码修复已编译；当前 `0.8.8-1` 真机未执行。

### 5.9 触控区域可视化通过不等于位置合同已冻结

- **版本/设备**：`0.8.8-2`，iPhone16,1 / iOS 17.1.1 (21B91)。
- **症状/背景**：此前顶部拖动和左右下角缩放区域不可见；第一阶段候选包增加临时蓝色/橙色可视化。
- **直接证据**：用户在 `12:02:00–12:03:30` 反馈顶部拖动、左下角缩放、右下角缩放均无问题；日志 `/private/tmp/meiflow-evidence-b004-KSDjfL/extracted/b004-meiflow-120200-120330.txt`，SHA-256 `dd634610a43dd0922ba23af1d377afd0eee4fc9fa18121676ff6f7180f33c092`，出现各路径 `began/ended`。
- **错误假设**：不能因为可视化和当前动作通过，就认为触控区域的最终位置、尺寸或所有方向的交互体验已经冻结。
- **当前规则/护栏**：保留现有 frame、gesture delegate 和输入 ownership；当前不调整位置。后续精调必须以用户体验和新的最小真机证据为准，不扩展为状态机改动。
- **状态**：第一阶段实机通过；63 按用户确认移除蓝/橙临时填充与描边，保留原 frame、gesture delegate 和输入 ownership，透明视觉待同包确认。
- **后续**：精调需求回到 [`DEVELOPMENT.md`](DEVELOPMENT.md)；不影响 B-002 等独立问题取证。

### 5.10 任务卡存在不等于任务快照内容已刷新

- **版本/设备**：`0.8.8-5`，iPhone16,1 / iOS 17.1.1 (21B91)。
- **直接证据**：`14:12:50–14:13:20` 单变量复现中，同一微信 Scene 在 `14:13:07.956151` 已从 list settled 到 chat；`14:13:14.943815` AppSwitcher 读取同一 Scene 的 snapshot，随后明确 `failed to load snapshot image`，任务卡视觉仍是 list。证据目录 `/private/tmp/meiflow-evidence-b001-0885.MR5wmp`，最小日志 SHA-256 `e76977f6ae759e4a11e4c2649dc6cc394ddbc4a9252ffe44faa3aae144d43c20`。
- **错误假设**：floating commit 时执行过一次 `ensure-switcher-task-exists`、AppLayout 已存在，不能据此宣称后续页面变化会自动刷新任务卡；实时 surface、任务存在性与 SplashBoard snapshot 内容是三个不同合同。
- **当前规则/护栏**：刷新必须是 snapshot-only，禁止顺带创建第二 Scene、添加/重排 AppLayout或修改 B-002 window gate；私有 completion block 签名未证实时保持 nil，不猜调用 ABI。候选失败后停止叠加缓存清理或固定延时。
- **状态**：症状/同 Scene/snapshot load failure 已确认；`0.8.8-6` 已被实机否定，`0.8.8-7` 通过逐步异常隔离和后续 suspend-save 路径完成目标设备验收。
- **后续**：见 [`DEVELOPMENT.md`](DEVELOPMENT.md) D0.9。

### 5.11 一个私有 snapshot 异常不能吞掉全部 fallback

- **版本/设备**：`0.8.8-6`，iPhone16,1 / iOS 17.1.1 (21B91)。
- **直接证据**：`14:35:01.763427` snapshot refresh 中 `contextCreated=1`，随后 `NSInvalidArgumentException`、`snapshotCreated=0`；代码把 foreground/context/context-save/newSnapshot/两个 suspend-save 全放在一个 `@try`，所以 context-save 异常使后续三条 fallback 根本没有执行。系统于 `14:35:01.829528` 继续 load 旧 snapshot 失败。最小证据 SHA-256 `3b91240cc562cdb6a8b6d5bc2b15fa0f9a2f90feba3573564b98db4aadf53810`。
- **错误假设**：selector method encoding 符合对象参数合同，不等于该 selector 在当前 receiver/context 上必然接受调用；一次外层异常也不能写成“所有 snapshot 路径均不可用”。
- **当前规则/护栏**：每个私有调用独立 ABI gate、独立 `@try`、独立 attempted/succeeded/exception 日志；前一步异常只禁用该步，不阻断后续已验证 fallback。不得靠增加延时、清缓存或重复 workspace refresh 掩盖调用异常。
- **状态**：`0.8.8-6` 已否定；`0.8.8-7` 已在 `14:48:00–14:48:45` 目标设备验证：context-save 异常被隔离，`newSnapshot` 与 SBApplication suspend-save 成功，AppSwitcher 从 XB cache 加载 B。
- **后续**：见 [`DEVELOPMENT.md`](DEVELOPMENT.md) D0.9。

### 5.12 持久头像标识不等于新进程可点击会话

- **版本/设备**：`0.8.8-7`，iPhone16,1 / iOS 17.1.1 (21B91)，`15:10:00–15:11:00`。
- **直接证据**：新微信 generation 的首 snapshot 为 `items=0`；用户分别进入 A、B 后才逐个恢复为 1、2 项。当前 store 只保留不可逆 device-local keyed HMAC、头像和计数；adapter 只有拿到新进程 `CContact` 后才能重新计算 HMAC、匹配记录并建立 weak native anchor。
- **存储归属证据**：`WCPureExtension.dylib` 在 `12:04:03` 和 `13:47:00` 两次把现有 HMAC key 与 `sessions-v1.plist` 识别为 unknown file 并删除。只调整文件名、重建文件或继续写微信 `Application Support` 都不能满足关机/杀后台后的常保留合同；密钥与 value-only 快照必须由 SpringBoard/MeiFlow 所有。
- **错误假设**：磁盘中已有稳定 HMAC 和头像，不代表可以由 HMAC 反向得到微信用户名、`CContact`、navigation 或 manager；SpringBoard 继续显示旧头像也不代表点击应发送给新 generation。
- **当前规则/护栏**：持久视觉与当前进程激活必须分状态；未完成自动重绑定时保持可见但禁点。不得记录消息/联系人显示名，不得凭猜测持久化明文用户名，也不得把旧 native pointer/handle 跨 generation 使用。
- **状态**：B-006 产品合同已确定；`0.8.8-23` 已在两个新 generation 通过 259 项持久视觉/CContact 重绑（B-006-A），但两代均为 `navigationAnchors=0/managerAnchors=0/rebindComplete=0`，所以 Coordinator 与 Dock View 主动禁点（B-006-B 未关闭）。B-005 chat→chat 只在用户原生导航已补齐上下文后才会进入 connector，并另行失败于 `topChanged=0/settle-failed`。
- **ABI 阶段边界**：`0.8.8-8` 已在 exact WeChat build 上三次证明 `getService:`、`GetSessionCount`、`GetSessionAtIndex:` 的 types/owner/image/offset 一致，但全程 `privateInvocation=0`。方法存在不等于 receiver、manager 和索引对象合同已经成立；下一候选只允许一次、主线程、最多 32 项的只读返回类型验证，仍不得发布可点击 Dock。
- **索引对象实机证据**：`0.8.8-15` 在 `17:16:48.044651` 通过 exact proxy forwarding 返回 `reportedCount=258`，bounded 32 项全部为 `MMSessionInfo`、零 `CContact`、零异常。故“GetSessionAtIndex: 直接给 CContact”已被设备否定；后续必须先盘点 `MMSessionInfo` 的真实 ABI，再讨论映射，不能把对象类名或 HMAC 当原生锚点。
- **MMSessionInfo 映射证据**：`0.8.8-16` 在 `17:31:58` 证明 direct `m_contact` getter 的返回声明为 `CContact`，并同时证明 `m_nsUserName` 为 `NSString` getter；本轮只读 ABI 元数据、未调用 getter。`m_nsUserName` 只能归类为 `internalUsername`，不是用户昵称，也不是本阶段要获取的用户微信号；未来可能展示的 `nickname` 必须从 exact `CContact` 独立取证。最终内部合同为 `internalUsername + nickname`，当前 Dock 均不展示；任何原值都不能写入微信容器或日志。下一步仍需 getter/昵称 ABI 实机合同后才改 IPC/持久化 schema。
- **值合同与昵称候选证据**：`0.8.8-17` 在 `17:52:21` 对 32 个样本得到 32 个 exact `CContact` 与 32 个非空 internal username `NSString`，零异常；同时完整 metadata scan 定位 `CBaseContact.m_nsNickName` types=`@16@0:8`、WeChat offset=`13279536` 及 `NSString` property。本轮未调用昵称 getter，故只准入下一候选的窄值验证，不能把 selector 名称本身当作产品昵称已验证。数据入口已经足够开始 SpringBoard-owned 实际功能，不再继续纯枚举包。
- **实际开发仍需分层**：自动 enumeration 能建立 target `CContact`，却不会天然产生 `navigationController/MMMsgLogicManager`。现有激活入口三者缺一即拒绝，而 navigation/manager 只在原生 Push hook 中被动捕获；因此“历史头像恢复”“当前代 contact 已重绑”“列表态可点击”必须三段验收。只迁移 plist、只显示旧头像或把 `rebindComplete` 提前置真，都不能关闭 B-006。
- **不迁移旧头像**：用户明确允许 `0.8.8-18` 首次安装时旧头像一次性丢弃。不得为旧微信容器 store/key 增加迁移或兼容分支；从空的 SpringBoard-owned schema 开始，能减少 key 失配、重复 handle 和双写竞争。只有 18 以后重新建立的数据进入关机/杀进程常驻验收。
- **`0.8.8-18` 当时实现状态**：当时旧 HMAC/store 已从 adapter 和生产编译列表移除；schema v2 由 SpringBoard 独占，authenticated rebind 负责 `internalUsername -> stable opaqueHandle`，昵称只在内部存储，UI 不展示且不采集微信号。后来 StableIdentityProbe 以“probe 内原值、Adapter 仅见 keyed HMAC”的窄边界重新接入，用于 replacement `CContact` 去重，不改变 schema v2 rebind。`18:36:50–18:38:00` 两次杀微信后的自动头像/CContact 重绑已通过真机；这只关闭当时第一阶段，不等于 B-006 点击或整机重启合同已解决。
- **固定 32 条不是“微信全部可见会话”**：`0.8.8-18` 真机第一代 `reportedCount=258/sampledCount=32`，只证明前 32 条中有 26 个合格对象；它无法证明列表后面的可见会话，也无法清理离开列表的历史记录。必须遍历 reported set；19/20 曾继续套用 `isChatSession` 与 kind/brand 资格门，20 的 259 条实机分布证明这仍不是产品要求的完整主列表。最终准入合同已改为 `exact MMSessionInfo && !isHidden && !isInChatBox`，之后读取必需 internalUsername、可选 contact/nickname/avatar。取消的是产品条数截断，不取消 `4096` 异常 count、单头像、聚合 wire/file 字节保护。
- **完整集合必须是 replace，不是 append**：只把 store 上限调大并继续 upsert，会让已隐藏/移出列表的旧头像永久残留。每代成功枚举必须原子替换持久集合；相同 internalUsername 保留 handle/count，不在本代完整集合中的记录删除。枚举/传输失败时保持旧集合并继续禁点，不提交半集合。
- **方法名不能代替产品语义，空集合不能清库**：`0.8.8-19` 把 `isInChatBox=YES` 猜成“在主列表”，两代真实数据却一致为 `258=87 non-chat + 171 isInChatBox=NO`，正向条件得到零候选。更严重的是 inventory、transport 和 store 把零候选当有效完整集合，导致持久头像约 6 秒后被清空。规则：私有布尔 selector 必须以值分布/界面对时校准；`reportedCount>0` 的零覆盖必须 fail-closed，adapter/transport 不接受空 rebind，禁止空 replace 擦除最后完整 store。
- **未展示的可选字段不能阻断整个 Dock**：`0.8.8-20` 已正确得到 171 条 exact contact/username，头像失败为 0，却因唯一一条 nickname 不可用而把 170 条成功记录全部判为 projection-incomplete。当前 UI 不展示 nickname，它只能是可选内部字段，不能参与会话身份、列表存在性或头像准入；否则单一非关键字段会制造全局空 Dock。
- **“全部主列表会话”不能继续套聊天/品牌资格门**：20 的 259 条 exact session-info 中，88 条只因 `isChatSession=NO` 在读取 contact 前被排除；现有 kind/brand 还会继续排除公众号/服务号。用户已确认镜像主列表，准入只允许结构条件 `exact MMSessionInfo && !isHidden && !isInChatBox`，会话类型只作诊断元数据，不作显示资格。未验证的 88 条 contact/avatar 必须在 21 用有界计数验证；获取不到 exact contact/avatar 时使用统一占位视觉，但不得伪造 native activation anchor。
- **新坑：自动 CContact 不等于自动激活**：枚举可建立 target CContact，但列表态仍没有经过 exact Push hook 验证的 navigation/manager。当 `rebindComplete=0` 时，Coordinator 发布 `interactionEnabled=0`，Dock View 禁用 control 且 tap/pin 直接返回；这是已核对的当前代码效果。不得为了让头像“看起来可点”提前设置 `firstNativeObservationComplete`，也不得让 adapter 用 nil/猜测 manager 进入 connector；必须先取得 list-root navigation 和 exact manager 的设备合同。
- **后续**：见 [`DEVELOPMENT.md`](DEVELOPMENT.md) D0.10。

### 5.13 删除日志路径不等于采集进程已经退出

- **版本/设备**：B-006 `0.8.8-14 -> 0.8.8-15` 取证切换，2026-08-13。
- **直接证据**：旧 `idevicesyslog` PID `12767` 在表面停止后仍运行约 12 分钟，继续持有并写入 `.../b006-08814.../raw/idevicesyslog-live.txt`，核对时文件已增长到 `524899107` bytes。新一轮开始前通过进程与打开文件句柄检查发现，发送 INT 后确认进程退出，并删除这份明确无用的 raw。
- **坑**：只看采集工具调用返回或对路径执行删除，不能证明 writer 已退出；若进程仍持有已 unlink 的文件描述符，磁盘空间仍会被占用且不可从目录大小直接发现。
- **当前规则/护栏**：每轮结束必须同时验证采集 session 退出、`ps` 无对应 `idevicesyslog`、必要时 `lsof` 无 raw 写句柄；然后才做 hash/最小提取/删除。下一轮启动前再次执行进程检查，禁止并存两个 relay。
- **状态**：当前流程已修正；`0.8.8-15` 本轮 collector 正常退出，65MB raw 提取后删除，仅保留 1840-byte 最小证据和 manifest。

### 5.14 大请求允许通过不等于大响应能完成服务端编码和客户端解码

- **版本/设备**：B-006 `0.8.8-21`，iPhone16,1 / iOS 17.1.1，`10:37:20–10:37:50`。
- **直接证据**：微信完整提交 259 条，SpringBoard 已 `requested=259/mapped=259/persisted=259`；客户端随后 `stage=decode status=-1`，adapter 得到 `mapped=0/rebound=0/targetContactAnchors=0`。代码中 rebind 请求允许 18 MiB，但公共 client sender 无条件用 16 KiB 控制上限解码所有响应。
- **坑**：只扩大 request/wire/store 上限并验证 server accepted，会漏掉返回的一对一 mappings 同样随条数增长；界面可从 SpringBoard store 显示头像，又会掩盖微信端实际没有 native anchor。
- **`0.8.8-22` 反证**：22 只扩大 client reply decode；`10:56:30–10:57:00` 用户看到头像持续显示，但 server/client/adapter 仍重复 21 的 `259 -> decode=-1 -> 0 anchors`。源码复核发现 server 通用 `MFQuickReplyCreateReply` 同样用 16 KiB 编码所有 reply，说明传输上限必须同时覆盖服务端编码和客户端解码，修一半不能形成闭环。
- **规则**：请求、服务端响应编码和客户端响应解码必须分别声明上限。hello/snapshot/fetch/ack 和错误响应继续 16 KiB；只有经过 authenticated exact schema 和总量保护的 rebind mappings success response 在 server/client 两端都使用 18 MiB。验收必须核对 server mapped、client mapped/rebound 和 target anchors 一致，不能只看头像。
- **状态**：`0.8.8-23` 已在两次新微信 generation 中通过 259 项 server/client/rebound/target anchor 对齐，证明双边 response 上限闭环。该结论不包含 navigation/manager 或点击；`0.8.8-24` 已完成首次列表态窄诊断，证明 manager wrapper/签名成立，而 navigation 位于 `MainTabBarViewController` 的内部容器层级，Dock 仍未解禁，也未直接改 B-005 connector。

### 5.15 window root 不是 navigation 不等于列表页没有 navigation

- **版本/设备**：B-006-B `0.8.8-24`，exact WeChat 8.0.75.33，`12:00:00–12:00:30`。
- **直接证据**：唯一 active/key/visible window 的 `rootViewController` 为 `MainTabBarViewController`；它本身不是 `UINavigationController`，`root.navigationController=nil`，所以浅层探针得到 `navigationPresent=0/listRootCandidate=0`。同一时刻会话列表实际可见，且 259 项 inventory/rebind 正常。
- **坑**：只检查 `window.rootViewController` 或 `root.navigationController` 会把 tab/container 架构误判为“没有 navigation”。让用户点进会话虽然能触发旧 Push observation 并补锚点，却会掩盖产品要求的列表态自动激活缺口。
- **规则**：下一步只允许沿现有 UIKit containment 有界遍历 `presented/selected/visible/children`，记录类、层级、同一性、navigation stack 和 list-root 证据；必须去重并限制深度/节点数，禁止私有 selector、KVC、地址、身份/内容读取和 navigation mutation。只有唯一 settled list-root navigation 被设备证明后，才讨论持有弱引用与激活。
- **manager 并行证据**：exact `MMContext -getService:(MMMsgLogicManager)` 返回 `MMServiceWrapper>NSProxy`；short/full Push 签名均匹配、无异常，但它不是 exact `MMMsgLogicManager`。当前 connector 只接受 exact manager 并直调其已验证 IMP，不能把 wrapper 强塞进该路径。若后续使用 wrapper，必须单独设计 NSProxy forwarding 合同，不能复用 direct IMP。
- **状态**：根因断点已收窄但 B-006-B 未关闭；`0.8.8-25` 已在 7 个 controller、未截断的遍历中取得唯一 list-root candidate：`root.selected=StatusBarMonitorNavigationController`，同 window、stack=1、first=top=列表类。下一候选可进入 list→chat 窄行为；不需要用户手动进入会话，也不得把 B-005 chat→chat 混入。

### 5.16 NSProxy 有目标方法签名不等于可以复用真实 manager 的 IMP

- **版本/设备**：B-006-B `0.8.8-24/25`，exact WeChat 8.0.75.33，iPhone16,1 / iOS 17.1.1。
- **直接证据**：`MMContext -getService:(MMMsgLogicManager)` 返回 exact `MMServiceWrapper>NSProxy`；wrapper 的 short/full Push `NSMethodSignature` 与目标调用 ABI 完全匹配，但 runtime class 不是 `MMMsgLogicManager`。同时 25 已取得唯一 settled list navigation。
- **坑**：把 wrapper 作为 `self` 传给从 `MMMsgLogicManager` 取出的 direct IMP，会绕开 NSProxy 的 `methodSignatureForSelector:/forwardInvocation:` 合同；即使参数 ABI 相同，也不能证明对象布局、状态或调用入口相同。反过来，仅因 proxy 返回签名也不能直接放开聊天态替换。
- **当前规则/护栏**：`0.8.8-26` 保留原 direct manager 路线；仅 list→chat 可使用 wrapper，并在调用前再次验证 exact wrapper class、methodSignature IMP image/offset、short/full signature、full-hook 和 settled list surface。实际调用只能用 ordinary `objc_msgSend` 进入 NSProxy forwarding；chat→chat 继续要求 exact manager，不在本版修改。
- **状态**：`0.8.8-26` 已在 `12:44:25–12:45:00` 完成 list→A、返回列表、list→B 两次 exact sequence/target/settled/ACK 闭环，用户确认头像自动出现、正确会话与蓝环；B-006 已结案。该成功只固化 list→chat proxy 合同，不授权 B-005 在 chat→chat 复用 proxy 或短 Push。

### 5.17 full-hook 观察到目标联系人不等于聊天页已经切换

- **版本/设备**：B-005 `0.8.8-7`，exact WeChat 8.0.75.33，iPhone16,1 / iOS 17.1.1，`15:10:49–15:10:50`。
- **直接证据**：聊天 B 点头像 A 后，点击、IPC、current/target anchor、direct manager、short/six ABI、单次短 Push 与目标 full-hook sequence 全部成立；但调用前后和 450ms 后均为 stack=2、同一 top token，用户页面未切换，最终负 ACK `settle-failed`。
- **坑**：把 `targetObserved=1` 或原生方法正常 return 当成 active chat 已切换；或者为了让 ACK 变绿删除 `topChanged/settled`。
- **27 新证据与方向切换**：短 Push 的 full forwarding 已经携带 `reuse=1`，但仍未切换页面；因此“改调六参数并传 `reuse=YES`”同样是已否定方向。27 同时钉死 chat top `GetContact` getter 合同，且三次 runtime scan 一致证明高层 `OpenMsgWindow...` 的 exact ABI/owner/offset。
- **28 新证据**：两次 B→A 均通过 current `GetContact`、Open ABI 和 full-hook preflight，但调用边界后没有 full navigation sequence，`targetObserved=0`，页面未切换并负 ACK。方法存在、ABI/offset 精确和 preflight 全绿仍不证明该入口在当前 chat surface 上可用。
- **29 定案**：`openCallAttempted=1/returned=1/threwException=0`，full sequence 保持 `1→1`、`targetObserved=0`。因此 exact Open(reuse=YES) 是正常 no-op，不是异常；方法存在、ABI 和正常返回都不能作为行为有效证据。
- **原生路线证据**：微信快捷回复的 full Push 前，栈已从 chat 的 2 恢复为 list root 的 1；随后以 animated=0/reuse=0 和通知专属 message/dictionary/completion Push 新 chat，最终 stack=2/new top。用户确认前端未呈现中间列表，而是旧聊天直接打开目标聊天。
- **30 短程通过证据**：`13:42:40–13:43:30` 首次 list→chat 后连续 4 次 chat→chat 均按 UIKit 无动画 root-reset + B-006 exact list proxy short Push 执行；每次 root reset 都精确弹出一个旧 chat、保持 same root/window/scene，Push 后得到 new chat top，settled getter/target/sequence 全匹配并成功 ACK。用户确认前端直接切换、无中间列表视觉。该结论只固化 route，不再表述为无限耐久已结案。

### 5.18 UIKit/微信可能为同一联系人返回不同 `CContact` 对象

- **版本/设备**：B-005 `0.8.8-30`，exact WeChat 8.0.75.33，iPhone16,1 / iOS 17.1.1，`13:52:30–13:52:47`。
- **直接证据**：sequence 13 已完成 root-reset 与 proxy Push；new chat top、target full-hook、sequence 和 top change 都成立，但 settled `GetContact` 与 weak target 仅指针不等，导致 `topContactMatches=0/settle-failed`。其后 adapter 没有推进 active key，连续点击在 connector 前 `native-failed`。
- **循环补证**：`14:24:12` 一次性 rebind 声称 259 个 target anchors，最初三个目标可用；`14:24:21` 再次发生 pointer-only settled 误判。聚焦窗口 38 次 activation 中有 6 次成功、1 次 settle-failed、31 次 native-failed，但 connector preflight 总共只有 7 次，故 31 次失败都在 adapter/connector 边界之前。回列表后一个目标仍失败，另一个 list-push 成功，之后 chat-push 也出现成功目标。因此“过一会恢复”不是全局 Dock timer，而是不同目标 weak contact anchor 的生存状态不同；transport、按钮和 pending gate 不是本轮根因。
- **31 目标级定界**：`15:01:00–15:02:05` 共 17 次 activation 全部进入 transport 并收到 ACK。5 次目标 weak `CContact` 仍在时全部进入 Connector 并成功；12 次失败中 record/handle/avatar/navigation/logic manager/current contact/activation context 全在，只有目标 contact 为 nil，且均在 Adapter 返回、Connector 未进入。由此确认至少存在“单目标 weak anchor 释放”的局部失效，不得把所有现象统一解释成 Dock 被禁用；current contact、navigation/manager 或 generation 丢失仍可能形成另一种批量/全局失效。
- **代理误用坑**：31 的 12 次重解析均 `signatureContract=0/invoked=0`。源码确认 `GetSessionByUserName:` exact owner 是 `MMNewSessionMgr`，而旧诊断却对用于 Push 的 `MMMsgLogicManager` proxy 查询；所以“重解析失败”不能证明目标不存在，只证明调用了错误服务代理。Push manager 和 session lookup manager 必须分别取证、分别弱持有，不能因二者都是 `MMServiceWrapper>NSProxy` 就视作同一对象。
- **坑**：把 Objective-C 对象指针同一性当作联系人业务身份，或在视觉/栈已经切换后仍让一次 pointer mismatch 永久污染 adapter active state。
- **规则**：pointer 只作快路径；语义 fallback 必须来自 exact、版本锁定的 stable internal identity，并只记录“合同成立/是否相等”，不得记录原始 username、昵称或微信号。稳定身份只替代“对象地址必须相同”这一错误条件，不得删除 settled/sequence/top、same Scene/window/root、native target observation 或成功 ACK 门；合同/身份读取不成立时继续 fail closed。
- **状态**：耐久性回归已取证；用户授权把 B-006 当前 generation contact-anchor/active-key 层与 B-005 联合处理。B-006 的持久 store、全列表、transport、Dock 视觉和 list→chat 仅在现有证据仍成立时保持；新证据若否定其中任一合同，立即重新打开对应部分，不以“曾通过”阻止修正。33/34 已依次证明正确 SessionManager 能重取 exact contact、target 局部应用可以恢复真实切换，而 current 结果被丢弃会继续在 Connector 前失败；因此旧的“target-only + pointer-only”拆分方向已被 34 证据取代。
- **33 定案：重解析成功但结果被代码丢弃**：`16:14:25–16:15:25` 的 12 次 missing-target 查询均通过正确 `MMNewSessionMgr GetSessionByUserName:`、exact `MMSessionInfo.m_contact` 并返回 exact `CContact`；紧接着 Adapter 仍记录 `resultApplied=0`，用旧 nil target 得到 `connectorInvoked=0`。同窗口 4 次成功 replacement 后都出现 `currentContactStillPresent=0`，与“使用过的 A/B/C 依次失效、尚存 weak contact 的新目标仍能成功”一致。根因是弱所有权与只诊断不应用的重解析代码冲突，不是把 weak map 改 strong 的理由。
- **新增规则**：私有 native contact 继续 weak 存储，避免跨微信生命周期长期持有；当 target 或 current weak value 缺失时，只能通过已验证 internal username + 正确 SessionManager exact ABI 分别重新取得，并把 exact 返回值强持有到本次 activation completion。应用后必须重新计算两侧 admission，且不写回 map、不持久化、不记录或展示原始身份。
- **34 实机定案**：`16:57:03.804` 的 missing target 在 `targetResultApplied=1` 后进入 Connector并完成成功切换，证明 target-only 局部应用本身正确；该次完成后旧 current weak contact 已释放。随后 target/current 查询都继续成功，但 current 固定 `resultApplied=0`，15 次点击均以 `currentAnchorVerified=0` 在 Connector 前失败。当前 weak 对象会随原生页面替换释放，因此 target/current 必须按一次 activation 对称处理，不能继续把 current 当作永久可用前提。
- **35 实机定案**：源码对称应用/局部保活 target/current，并把 current-top 与 settled-target 的 pure pointer 条件改为 pointer 或 exact stable identity；历史 passive previous-contact pointer 退为诊断。连续切换已由目标设备证明 Connector settled 与 ACK success 可持续完成。35 后续出现的重复头像/副本不可点来自 Adapter 更上游的新 key 分配，不能回退本节已验证的 Connector 等价判断。

### 5.19 Shell 仍在不等于同一 Scene 的客户端 Surface 仍可用

- **版本/设备**：B-007 `0.8.8-30/31/32`，iPhone16,1 / iOS 17.1.1；基线 `13:50:00–13:52:00`，状态采样 `14:51:00–14:52:00`，32 行为复现 `15:40:00–15:40:50`。
- **直接证据**：锁屏前同一微信 PID/Scene content ready、shell reveal/owner commit；31 确认稳定解锁后 exact session/Scene/handle 不变，但 Scene 被降为 Background/not-ready/layer=0且进程仍存活。32 的 recovery admission 全部通过，旧 presenter deactive 后却在用相同 identifier 创建 replacement presenter时触发 `UIScenePresentationManager createPresenterWithIdentifier:priority:` assertion，恢复 `success=0`；这与用户观察到内容闪现约 `200ms` 后黑屏精确一致。
- **坑**：看到 overlay shell 仍挂载就认为 hosted client layer 仍有效；或把黑屏直接解释为进程被杀，继而重启 App/创建第二 Scene。
- **规则**：锁屏恢复必须分别验证 PID、Scene/handle、session presenter、host window 和 readiness。不能在旧 presenter 标识仍存活时直接创建同标识 replacement presenter。正确的窄边界是先通过旧 session 的 keepalive/invalidate 合同释放 floating presenter，再让现有 provider 对同一 hot owner 执行 existing-Scene owner-definition/foreground transaction；新 session lease 可以变化，但 Scene 对象、handle 对象、application 对象、client process、Registry 与 SurfaceLease 必须保持一致。通知抖动、身份变化、已自行恢复或 ABI 缺失均不得动作。
- **状态**：31 闭合 lockstate 语义和 readiness 断点；32 真机否定 presenter-only rebind；33 的 existing-Scene owner-resume 已在 `16:07:00–16:08:00` 得到 `success=1`、exact Scene/handle 与 foreground/ready/layer=1，并由用户确认最终正常可交互，本阶段通过。解锁约 `200ms` 黑屏/闪烁是已知残余，当前不继续调整。32/33 key 证据与 manifest 均保留；对应大体量 raw/宽筛选已删除。

### 5.20 Native 对象实例与 opaque handle 都不能单独代表业务会话

- **版本/设备**：`0.8.8-35`，exact WeChat 8.0.75.33，iPhone16,1 / iOS 17.1.1，`17:26:00–17:27:30`。
- **直接证据**：完整重绑后 registry 为 259 项；重复操作 A/B 时出现 7 次 `created=1`，同一进程最高增长至 263。38 次 activation 中 33 次成功、5 次失败，用户确认重复出现的后部头像无法再次点击；失败副本进入 `pre-invocation-contract`。focused 与 manifest 保留于 `/private/tmp/meiflow-evidence-b005b006-08835-20260814.6mlRrL`。
- **坑**：`NSMapTable<CContact*, key>` 只能证明当前对象实例见过；微信可为同一联系人返回新的 `CContact`。而 UI 按 opaque handle 去重也只能合并同一个 key，不能合并两个不同 UUID handle 对应的同一业务身份。排序层去重无法补救身份层分叉。
- **规则**：exact stable identity 必须先在 Adapter 内合并 replacement object，再分配/复用 session key。StableIdentityProbe 读取的原值不得离开 probe；完整 inventory 的 internalUsername/nickname 只允许经 authenticated rebind 进入 SpringBoard 受保护 store，不得进入 UI 或日志，微信号不采集。全量 rebind 与增量 observation 必须共享稳定映射。Coordinator 仍需在“固定、常用、原生顺序”所有角色上用一个 seen 集合全局去重，避免晋升项在尾部二次出现。
- **状态**：35 根因已闭合；36 在两个微信 generation、24 次 activation 中验证 `created=0/recordCount=259`、settled/ACK 全成功，并由用户确认唯一头像、固定彩虹圈、排序及重开持久性。该坑已关闭，禁止退回对象实例分配 key 或分角色局部去重。

### 5.21 单测通过不代表生产正在调用被测策略

- **直接证据**：59 前 `MFQuickReplyDockProjectionPolicy` 有完整 pin/frequent/activity 单测，但 `MFQuickReplyProjectLinearDockKeys` 没有生产调用者；SpringBoard `MFQuickSessionDockCoordinator` 自己维护另一套 blacklist/pin/frequent/native-order comparator。
- **坑**：看到策略文件和测试均为绿色，就把生产排序当作已由该测试覆盖。两套实现当前相近，不代表后续不会漂移。
- **规则**：生产 Coordinator 只负责把已验证 transport item 交给纯策略并渲染；排序/过滤/去重只能在 `MFQuickReplyProjectTransportDockItems` 中实现。源码守卫禁止 Coordinator 再出现 `sortedArrayUsingComparator:`。
- **状态**：59 已接线生产纯策略并新增 transport-item 排序单测；待同包真机确认 51 的既有视觉顺序保持。

### 5.22 单个 `focusedRecord` 恢复成功不代表双小窗全部恢复

- **版本/设备**：`0.8.8-62`，iPhone16,1 / iOS 17.1.1，2026-08-17。
- **直接证据**：两轮 Lightweight 锁屏日志均闭合 `visual-freeze-captured -> immediateFromRawUnlock=1 -> client-surface-rebound -> visual-freeze-thawed -> recovery-completed success=1`，用户确认主轻量窗无黑帧、立即可点击。随后用户在双小窗状态复现 Mounted Mini 解锁后纯黑，截图 `c0723c69ce64a6a2e14c3dc7226089d6.jpg` 显示主 Lightweight 内容正常、右上 Mini 内容区全黑。源码同时证明 62 的锁屏入口只从 `sessionRegistry.focusedRecord` 取一个 record，并把全局 singular witness 绑定给它；Presenter/Coordinator 虽接受 Mini/EdgeHidden 状态，但第二个 Mounted record 从未进入 freeze/rebind 事务。
- **证据边界**：62 raw `/private/tmp/meiflow-evidence-08862-20260817.5evLpX/idevicesyslog-live.txt` 在 `18:24:09` 结束，大小 `579635666` bytes、SHA-256=`072d1cecd62e7c7000f5a6a51c188ebe2acd8cf1def0bc0373fab85a065cf520`，不含 `18:31` 截图时段。因此 Mini 的同时间行为不能伪造成日志结论；根因由用户可复现现象与当前 singular source path 共同定界，63 仍需用角色日志验证。
- **坑**：看到状态枚举、Presenter 和 contract validator 都包含 Lightweight/Mini/EdgeHidden，就认为入口会自动覆盖三态；或者只验证 focused 主窗成功便关闭整个锁屏任务。
- **规则**：最多一个 Interactive 与最多一个 Mounted 必须分别取得 exact record/worker/context/coordinator/session/generation/Scene/handle/process witness。锁定时二者各自 freeze；解锁时可有序复用同一 same-Scene rebind，但每个角色必须独立记录原 presentation、live binding、thaw 与稳定合同。一个角色失败只能 fail-close 自身，不能把另一个角色的成功当作替代证据。
- **状态**：63 已加入 Interactive + Mounted 有序 witness 源码和 source guard；Mini/侧边小窗目标设备验证待完成。

### 5.23 有界重获不应把首轮可恢复空档固定成 350ms

- **版本/设备**：`0.8.8-62`，同一份 `18:16` 真机 raw。
- **直接证据**：第一次键盘宿主被系统收回于 `18:16:38.370069`，现有代码到 `18:16:38.730563` 才记录 reacquire scheduled，`.733667` mounted，空档约 `363ms`；第二次为 `18:16:41.376296 -> .742628 -> .747854`，约 `372ms`。两次均与 `MFKeyboardCarrierInitialReacquireDelay=0.35` 精确一致，而 identity/Scene/frame 在首轮检查时可继续成立。用户视觉观察为下沉键盘瞬间回到小窗内、随后再次下沉。
- **坑**：把“有界、非轮询”误写成“第一轮也必须延迟”。退避适合首轮条件尚未恢复，不适合已经具备 exact mountability 的正常系统 reclaim。
- **规则**：首轮只排到下一个主线程周期并立即重验 exact state/Scene/frame；成立就重新挂载。只有首轮不成立才进入 350ms、700ms 有界 fallback；连续收回预算、3 秒稳定重置和 fail-closed 约束不变。
- **状态**：63 源码已实现 `mode=immediate-next-main/delayMs=0` 与后续 bounded fallback，待真机确认不再闪回。

### 5.24 功能开关全局不等于几何状态全局

- **版本/设备**：`0.8.8-63`，iPhone16,1 / iOS 17.1.1，2026-08-17 19:36 截图与设备 preferences。
- **直接证据**：下沉键盘 state/Scene/host 路径对微信和抖音都可进入，但每次 mount 固定重置 `currentScale=1/carrierGeometryUserAdjusted=NO`，用户调整从未写盘。小窗则明确保存 `SmallWindowGeometry.<bundle>.*`；设备值中微信/抖音/QQ 的 center/scale 各不相同。由此出现微信调整后再次弹键盘重置，以及 A 小窗调整后 B 继续使用自己的旧位置。
- **坑**：把一个全局开关、一个 SpringBoard singleton 或一个通用 hook 误写成“所有调用方共享同一产品状态”。如果 center/scale 仍按 host lifetime 或 bundle 保存，体验仍然是分裂的。
- **规则**：键盘 geometry 只能由 SpringBoard carrier 的单一全局 key 持有；任何 App 的 move/resize 都更新同一份。小窗正式写入只能使用 `SmallWindowGeometry.Global.*`，旧 per-bundle 只允许在 global component 缺失时做一次迁移回退。Lightweight、Mini、侧边和双窗角色交换都必须在进入目标状态前消费最新对应 component。
- **状态**：64 源码与 source guard 已实现，待目标设备跨微信/抖音/QQ和重复触发验证。

### 5.25 固定 carrier 外框不等于固定内部键盘，移除可视化不能移除命中面

- **直接证据**：用户确认 21:08 视频来自已安装重载的 64。抖音外置键盘仍只显示候选栏和三排，说明固定 `231pt` 透明 viewport 并没有改变内部 host 的短 source crop。红线区域在蓝色 guide 可见时能移动，删除可视化并把 guide 设为不可交互、将 pan 挪到透明 non-key root 后不能移动，说明真机 window event selection 需要真实可命中的顶边子视图。
- **坑**：只固定外层 frame，却继续用 App-specific source frame 对齐真实 keyboard host；或者为了隐藏调试色同时改变 `userInteractionEnabled` 与 recognizer owner，再以静态 hit-test 推理替代真机结果。
- **规则**：reported frame 继续负责正式键盘、贴底和 identity admission；短 source crop 必须扩展到已验证的系统原生高度，更高模式不得缩短。可视化和命中拓扑分离：guide 可以完全透明，但经真机证明需要命中时必须保持 interactive，并直接持有对应 recognizer。不得强制 `keyboardAppearance`、修改输入法 traits 或用 App bundle 特判尺寸。
- **状态**：64 真机失败；65 恢复透明 interactive guide，并增加 `278.333pt@393×852` 最小原生 source crop，待真机。

### 5.26 输入目标正确不代表非目标 Scene 不会做键盘避让

- **直接证据**：QQ Lightweight + 微信 Mini 时，外置键盘输入正确进入 QQ，但微信会话同时上移；交换为微信 Lightweight + QQ Mini 不复现。代码中目标 Scene 才进入外置高度分支，但所有 `sceneMatched=NO` 都返回 `%orig`，因此保留旧第一响应者的微信仍会消费全局系统键盘 intersection。
- **坑**：只验证字符进入哪个 App，就宣称双窗键盘隔离完整；或者用 `endEditing` 修视觉，顺带破坏 Mini 的输入状态、草稿和后续角色恢复。
- **规则**：外置状态 active 时，任何非目标 bundle 或同 bundle 的其他已确认 Scene 都必须返回零 intersection，抑制外来键盘布局占位；这是全局 context policy，只改变 avoidance，不改变 responder。inactive、身份不完整或 Scene 无法确认时继续调用原系统实现，目标 context 仍要求 exact bundle+Scene。
- **状态**：66 源码实现 `intersection-non-target-suppressed` 并由 source guard 禁止 `endEditing:YES`，待双向角色真机验证。

### 5.27 已捕获的 intent、最终键盘内容和透明输入优先必须分别证明

- **实时证据**：66 日志中 QQ/抖音第一次 Launcher intent 都已 captured，却分别被旧窗口约 5 秒 owner poll 阻塞；抖音 exact keyboard state 正常，只发布 `77.333pt` 的早期 visible frame，完整 `318.667pt` 只在 hide 出现；carrier `45` 高于小窗 `25.01`，但重叠中央没有任何 top-drag 事件，未覆盖区才成功。
- **坑**：把“手势捕获”当成“用户立即看到结果”；把固定 carrier 外框当成“最终 keyboard frame 一定到达”；把更高 window level 当成透明区域必然拥有 hit-test。
- **规则**：被不同 Launcher intent supersede 的 manual close 可在 exact Presenter release 后释放前台 router，owner background observation 不得继续阻塞新 App；keyboard admission 继续拒绝临时条，但必须消费 DidShow/DidChange 的最终 frame；重叠窗口必须在同一已验证 top region 上显式让出输入，不能复制几何或扩大整窗穿透。
- **状态**：67 源码分别实现 reason-gated fast close、最终系统通知补帧与 `MFPassThroughWindow` 精确 priority pass-through，待同机验收。

### 5.28 最小 crop、窗口穿透和按入口加速都不是全局合同

- **67 真机证据**：抖音正式 `320.333pt` frame 已 mounted，却因 normalization 只设最小值而把底排裁出固定 viewport；中央重叠触摸没有任何 `priority-pass-through`，说明本地 UIWindow hit-test 不在 Hosted Scene 获胜路径；Mini 上滑关闭仍等完整 owner timeout，说明只识别 manual-close reason 没覆盖统一 close 事务；fast close 后 retained task 又被旧 foreground/lifecycle 证据误判 WorkspaceFull。
- **坑**：把“至少达到参考高度”误写成“所有 App 内容相同”；在没进入的窗口回调中继续调 level/alpha；按 Lightweight/Mini/侧边分别加速；只保存 session 却不把 retained provenance纳入 owner classification，也不在外部全屏启动时撤销。
- **规则**：正式 system keyboard 使用唯一物理底部 native slice；重叠触摸必须由实际获胜输入树中的 proxy recognizer转入 carrier 单一事务；keepalive supersede 是与 presentation state 正交的 close 状态并对同异 bundle一致；retained exact task 是独立 hot-owner disposition，同时必须有外部 Workspace invalidation。
- **状态**：68 源码落实固定 crop、shell proxy precedence、exact dismissal、generic keepalive supersede 与 retained hot restore，待同机矩阵验收。

### 5.29 Presenter 消失不等于 App 已后台，根 recognizer 存在不等于 Hosted Scene 会把触摸交给它

- **68 真机证据**：抖音小窗双击关闭后，shell 已于 `11:26:59.286` detach且微信 intent 于 `.299` drain，但抖音 foreground heartbeat 继续到 `11:27:04.214`，用户同时听到声音；进程约 `04.725` 才 inactive。微信这次 open 又在 `04.705` 以 `home-underlay-owner-release-timeout` 结束并呈现全屏。键盘中央重叠测试则没有任何 `shell-overlap-proxy`，只有非重叠位置的 carrier drag；root proxy 被其他 pan依赖后还降低了小窗手势响应。
- **坑**：把 Floating Presenter 的 `deactivate/invalidate/detach` 当成系统 App Scene 的 foreground/background transition；或者在 shell root 增加 recognizer后，只凭代码存在就认为 Hosted Scene 中央区域一定把 hit-test交给 root。前者会保留音频、污染 retained provenance并误导下一次 owner classification，后者会在未命中的 recognizer上制造 failure dependency延迟。
- **规则**：视觉 ownership 与 App lifecycle必须分层。关闭先请求恢复真实 underlay，只有 exact Scene/handle/process 的完整 lifecycle连续证明后台，才允许 retained hot restore和 Router unlock；未知状态不得发布 retained provenance。跨 Scene触摸不能从本地 UIView层级推断，必须先证明 recognizer所属的系统事件域。
- **状态**：69 的 background gate保留，但真机证明本地顶层 sibling仍拿不到中央触摸；同时 Lightweight根本先进入旧 Parked而没有即时启动该 gate。69 被70取代。

### 5.30 隐藏五秒不是“可逆关闭”，而是保留前台 App

- **直接证据**：69 安装后 Lightweight双击视觉立即消失，但声音仍持续数秒。实际源码在 `manual-control` 时优先进入 `manualCloseParked`：overlay alpha/input被撤销，App/Scene/Presenter/Floating lease保持不变，五秒后才 `beginKeepAliveClose`。Mini和EdgeHidden不走该分支，所以三种形态关闭语义不同。
- **坑**：用“同 Scene秒恢复”掩盖关闭事务尚未开始，再把残留声音归因给系统后台过慢；或者保留 Parked同时继续调 owner poll、Home request和launcher timeout。
- **规则**：产品的关闭手势必须当场提交唯一关闭事务。保活含义是 Scene进入系统后台后仍可 exact hot restore，不是把透明前台 Scene停放几秒。Lightweight、Mini、EdgeHidden不得按形态或 reason分叉。
- **状态**：70 删除 Parked常量、状态、Presenter协议、Router恢复/重放及全部业务分支；源码守卫反向禁止这些字符串恢复，待设备验证音频停止时序。

### 5.31 更高 window level或顶层 UIView不能夺取另一 Hosted Scene的事件

- **直接证据**：67 pass-through window、68 shell root recognizer、69 shell最上层动态 hit-test sibling在中央重叠区依次没有触发。TrollOpen二进制存在独立 `KeyboardForwardingBridge/keyboardFocus/_keyboardScene/_keyboardPreferredHostIdentity`；LiveContainer公开研究则显示 iOS 17键盘由 SpringBoard keyboard-focus visibility graph、Scene hosting event-deferring和RunningBoard visibility endowment仲裁。
- **坑**：继续在不同 UIWindow/UIView之间调整 level、subview顺序、`pointInside:`或failure dependency，并把代码存在误当成跨 Scene事件所有权已经改变。
- **规则**：业务只需要顶边移动时，使用已验证的 `_UISystemGestureManager`主显示 recognizer作为唯一 owner，比复制完整键盘 forwarding ABI更窄。它必须按屏幕坐标精确准入 Carrier既有 top region；Carrier window、本地 shell和Mini不得保留第二个顶边 pan。若主显示 recognizer仍收不到触摸，才升级为完整 Scene event-deferring/forwarding方案。
- **状态**：70 已改为 `MFKeyboardCarrierSystemPanGestureRecognizer`，并删除 Carrier本地 top pan和shell proxy；待设备验证中央触点的 accepted count与移动结果。

### 5.32 系统显示手势可用不等于能在 dylib initializer 中解析主显示 manager

- **直接证据**：70重载后两次SpringBoard crash均在启动约2秒内发生，主线程为`MFRegisterSystemGlobalGestureRecognizer -> MFMainDisplayIdentity -> mainDisplaySceneManager -> SBMainDisplaySceneManager init -> SBFaceContactExpectationManager`，以`EXC_BREAKPOINT/SIGTRAP`终止。Mini同一注册API历史可用，因为它在Presenter出现后才调用，而不是initializer。
- **坑**：看到注册helper已有真机基线，就在新的singleton `start`里立即调用；这会把“API合同正确”和“SpringBoard依赖图已完成初始化”混为一谈。
- **规则**：constructor/start只能创建本地对象、监听通知，不能主动解析或创建SB主显示SceneManager。显示identity、system gesture manager等只能在真实业务state/host到达后的main-queue reconcile中延迟获取；源码测试必须检查调用位置而不只检查selector存在。
- **状态**：71将recognizer初始化为disabled，注册唯一移到Carrier reconcile，并加入反向源码守卫；待重载验证Safe Mode消失。

### 5.33 Presenter 后台枚举不能替代系统 Scene 后台提交，也不能为提速删除首帧门禁

- **直接证据**：71真机中shell从关闭手势到detach只有`19–63ms`，但五个轮次的Router都因exact owner没有自行变成`workspaceFullReleased`而等待`5.21–5.37s`；新App intent在中途已经captured。相反，已真实后台的retained Scene二次打开只需约`335–388ms`。同一轮双窗测试还在旧关闭结束后约100ms内回放了7次重复`focused-existing`，证明慢路径由被动owner等待与请求积压共同放大。
- **坑**：把wrapper `MFHostedSceneSessionPhaseBackgrounded`当作FBScene系统状态；或者为了消除5秒等待直接提前释放Router、缩短timeout乃至删除启动首帧/Surface门禁。前者仍会让音频和process visibility停在前台，后者会重新引入黑屏、错误全屏、双owner或不可交互空壳。
- **规则**：关闭必须主动提交exact系统Scene settings transaction，并在completion后只做一次身份与生命周期核对；不得用递归poll推动本来没有发生的状态变化。关闭期间用户激活意图采用latest-wins，不能把每次重复触摸都作为独立业务事务。首帧live binding、全屏handoff和Workspace owner检查属于不同安全边界，除非取得等价系统事件证据，否则不得随关闭poll一起删除。
- **状态**：72在Provider内ABI-gated写入并回读`foreground=NO/backgrounded=YES`，删除keepalive recurring poll和8项用户backlog；静态、全量离线测试与arm64e验包通过，尚未上传/安装/真机验证。

### 5.34 Freshness heartbeat、打开诊断和持久报告不应在稳定后继续制造UI工作

- **直接证据**：71约325秒日志中foreground state有589次，绝大多数是相同bundle的`active=yes/portrait/393×852`；每次都导致SpringBoard notification和Launcher frontmost/orientation refresh。ReportStore generation同期达到1060。每个open另启动最多120次、每50ms一次的完整session diagnostic、surface binding和shell snapshot；hot restore约400ms已提交后仍继续到6秒。
- **坑**：为减少日志直接停止heartbeat会让两秒freshness失效；只在ReportStore后台队列丢写可能破坏terminal顺序；按固定时间砍timeline会丢失真正慢启动的失败证据。性能优化不能靠删除判真依据。
- **规则**：heartbeat transport与时间戳继续更新，只把时间戳变化从UI语义变化中分离；非终态root index在主线程生成前合并，explicit stable/terminal必须能取消旧块并立即持久化；timeline以真实OpenTransaction committed为停止事件，未提交路径保留原6秒上限和采样频率。
- **状态**：73实现三项行为保持型收窄并新增源码/纯函数守卫；本地全量测试与验包通过，实际SpringBoard CPU、写入generation和timeline样本数待真机对照。

### 5.35 通知打开正确 App 不等于取得精确会话，静态类名不等于可调用 ABI

- **直接证据**：`0.8.8-73` 的 `14:06:03.023` QQ 与 `14:08:13.015` 抖音通知下滑均进入正确 Lightweight，但日志都明确 `exactConversationRequested=0/exactConversationRouted=0`。系统通知可观察到稳定 thread/category 结构；目标 App 二进制也能静态找到 AIO/AWEIM 列表、聊天、头像、未读相关类和 selector 名，但尚无运行时 receiver、type encoding、调用时机、返回对象或导航完成证据。
- **坑**：把 bundle 级小窗打开写成“通知精确会话已支持”；或者看到 `jump/open/enterConversation` 等 selector 字符串后直接 `objc_msgSend`、复用微信单例 transport/store、将系统 thread identifier 当作 App 内业务身份。这会把三个独立问题——通知身份、App 当前代会话模型、导航 connector——混成一次未经验证的私有调用。
- **规则**：先按精确 App version/build fail-closed，第一包只观察公共 UIKit 页面/列表类和 Objective-C 方法元数据，以及 value-free 通知 schema；拿到稳定 receiver/ABI 后，第二包最多增加一个只读 getter。只有身份、头像、未读、当前代 native anchor、导航完成和 ACK 均有独立证据后，才平台化 transport/store/Dock 并实现 connector。每个平台必须命名隔离 generation、nonce、持久文件和偏好键，不能共用微信单全局状态。
- **状态**：74 页面 ABI 已完成真机取证，但抖音通知诊断崩溃使该包整体否定；75 只保留抖音通知安全取证。QQ/抖音生产能力仍未实现。

### 5.36 Nullable matcher的首个分支安全不等于所有解码分支安全

- **直接证据**：74对QQ三次schema成功；抖音首条通知使SpringBoard在`com.apple.bulletinboard.bbserverqueue`以`EXC_BAD_ACCESS 0x10/SIGSEGV`退出。Crash栈直接命中`MFWeChatNotificationIdentityDiagnostic +1256`。源码中raw candidate使用`matcher == nil ? nil : matcher(candidate)`，但percent-decoded candidate仍无条件执行`matcher(decoded)`；抖音编码值进入该分支，空block调用即为0x10访问。
- **坑**：看到API参数已标`_Nullable`、入口已有一次nil判断或QQ样本成功，就认为整个深层遍历对nil安全；多分支字符串规范化很容易绕过入口保护。
- **规则**：nullable callback必须在任何规范化/重试前建立一次支配所有调用点的早返回；测试必须使用会触发二次路径的percent-encoded值，不能只传普通字符串。诊断callback为空时只允许计数/schema，不进行decode、match或handle生成。
- **状态**：75将nil matcher早返回移到decode之前并新增可执行崩溃回归；三条真实抖音通知中SpringBoard始终为同一PID且无新crash，修复通过。74不得继续安装或复现。

### 5.37 一次性profile请求和bulletin本身都不足以完成跨进程通知身份对照

- **直接证据**：76中QQ/Aweme先由keyboard client异步调用libSandy apply；getter probe同时调用时看到全局`profileApplying`便返回，之后虽然profile日志`result=0`，两App仍固定`fingerprint-scope ready=0`。同轮SpringBoard只有`source=bulletin`，没有`source=banner`；前者对象图不含`NCNotificationRequest.threadIdentifier`。因此App getter有类型/长度但无HMAC，通知有bulletin但无thread，两边不能比较。
- **坑**：把“profile最终成功”当成所有并发client请求都已重试成功；或者认为BBBulletin与NCNotificationRequest暴露相同会话字段。禁止下滑虽然减少行为，却同时删除了唯一含threadIdentifier的banner入口。
- **规则**：共享profile状态为app进程级资源，诊断准备遇到applying必须在profile完成后有界重试；不能永久记失败。通知identity测试必须明确区分publish bulletin与用户banner transition：thread只在后者取证。测试文档必须与实际字段owner一致。
- **状态**：76锁定了getter/返回类型与QQ context入口但identity equality未完成；77只补profile有界重试、NSNumber ShortID、QQ context/peer getter与banner thread内存关系比较，不重复完整页面矩阵。当前待真机。

### 5.38 原生通知点击偶尔精确不等于插件可以依赖系统 action

- **直接证据**：77 的同一轮新日志中，抖音 banner `threadIdentifier` 固定 22 字符，页面 `conversationID` 为 33 字符、`conversationShortID` 为 19 字符；QQ thread 固定 19 字符，页面 `peerUid` 为 24/9 字符、`peerUin` 为 10/9 字符。同一 HMAC 域的 thread 与聚合页面 ID 指纹不相等。用户又确认另一台设备上 QQ 普通通知点击并不总能进入对应会话。
- **坑**：把某台设备上原生点击成功当成跨设备产品合同，或在 floating owner 提交前/后模拟系统 notification action。前者依赖 App/系统版本的偶然行为，后者可能重新取得 Workspace 全屏 owner。
- **规则**：QQ/抖音必须复制微信的分层业务合同，而不是复制系统点击：通知只解析并唯一绑定本平台 Store opaque handle；先提交 Lightweight，再等 current-generation native anchors；最后调用 App 内版本锁定 connector，并由页面 getter settled ACK。thread 只允许使用 77 已证明的长度和紧凑身份组成：QQ 19→9/10 `peerUin`、抖音 22→19 `conversationShortID`；零/多匹配 fail-closed 为普通 App 小窗。
- **状态**：78 已把该合同接入源码并关闭 74–77 诊断探针的生产启动；完整离线测试通过，真机 connector、冷启动重绑定、头像完整率和通知 ACK 待验证。

### 5.39 profile 文件正确不等于 dlsym 符号正确，selector 存在不等于 App 真走该路径

- **直接证据**：78 真机中 QQ/抖音 exact version 与 hook 均 `complete=1`，页面会话也能识别；两边却固定 `libsandy-profile result=-1/mappings=0`，SpringBoard 没有 hello/publish/snapshot。源码中平台 transport 使用 `dlsym(..., "SandyApplyProfile")`，而已长期运行的 Bridge/微信 QuickReply 均使用设备真实导出 `libSandy_applyProfile`。同轮 QQ `nativeAnchor=0/connectorAnchor=0` 且没有 list-service hook，抖音 `chatList=20/40` 但 `accepted=0`。
- **坑**：只检查 profile plist allowlist、Mach name 和 App exact gate，就认为 IPC 已获权；或只凭类/selector/types/offset 存在，把未被 App 当前业务调用的私有方法当成生产 connector。前者会让所有上层功能同时表现为空，后者修完 IPC 后仍只能显示不可点击会话。
- **规则**：libSandy loader必须复用已经设备验证的 RootHide路径和真实符号，并对启动并发做有界重试；验收要求 hello/publish/mapping/snapshot 四层同时出现。私有 connector 还必须证明 App 自身真实调用、receiver/argument/current generation anchor、导航后 settled identity 和 ACK，不能由 metadata 直接升级。
- **状态**：79修复真实symbol并加入最多4次hello/publish重试；QQ只观察实际`QQRecentController pushViewController:animated:`，抖音只观察`viewModel/cellViewModels`模型拓扑，均不提前改变导航。待真机。

### 5.40 Dock点击到达不等于connector可用，列表模型存在不等于身份getter命名一致

- **直接证据**：79中QQ/抖音IPC、Store、snapshot和Dock均恢复；QQ 8次、抖音7次点击全部`activation-enqueued -> client-ack accepted=1`，但15次均`success=0/not-ready`。QQ没有list-service或RecentController push事件，页面记录始终`nativeAnchor=0/connectorAnchor=0`；蓝色Q是代码placeholder。抖音手动页面为`nativeAnchor=1/connectorAnchor=1`，通知`uniqueHandle=1`，但chatList 20项全部identity解析失败。
- **坑**：把“头像控件点了没换页”归因于UI hit-test，或为了让抖音立即可点直接重放旧indexPath。前者会在正确的Dock/IPC层浪费修改，后者在列表重排时可能打开错误会话。另一个坑是由19字符QQ thread长度猜它包含peerUin；79在Store已有记录时仍`uniqueHandle=0`，该规则已被否定。
- **规则**：点击问题必须分为UI/transport/preflight/native/settled/ACK六层；已有负ACK说明UI和transport正常。抖音只能把用户实际选择的exact AWEIMChatModel.sessionId与settled页面identity验证关联后，按sessionId唯一重查当前row。QQ必须从当前NTMsgList UICollectionView实际delegate selection取头像/model/route；通知身份复用微信对象图exact lookup，不再猜thread编码。
- **状态**：80真机已确认QQ真实cell头像、QQ通知对象图unique handle和抖音A/B sessionId关系门；所有点击均到达App并返回负ACK，因此Dock触控层被排除。QQ仍缺native connector；抖音的下一根因为5.41的容器层级门。

### 5.41 容器子控制器不是navigation stack成员

- **直接证据**：80中抖音A/B的selected `AWEIMChatModel.sessionId` 都与settled `conversationID` exact相等，但所有Dock/通知激活都在 `douyin-row-resolved` 之前 `not-ready`。74的同版本容器日志反复显示：列表态navigation stack只含 `AWEIMMessageTabRootViewController`，`AWEIMChatListViewController` 是该root的child；聊天态stack才是root + `AWEIMMessageBaseViewController`。当前80源码却要求 `[navigation.viewControllers containsObject:listController]` 并调用 `popToViewController:listController`。
- **坑**：只因为页面在同一navigation的可见容器中，就把child controller当作stack成员。这会让身份、row和selection ABI全部正确时仍在前置门fail-closed，并容易被误判为Dock触控或row解析故障。
- **规则**：分开验证“navigation stack路由”与“public child containment”。当App真实结构是container root + child list时，聊天页只允许pop到exact root；然后重新确认child list/table属于同一window/scene，再执行row唯一解析与App原selection。不允许pop到child，不允许用设置top controller或伪造stack弥补。
- **状态**：81真机证明child containment方向正确，但列表/聊天/通知三次都固定在更前面的 `object_getClass(root)==expected` 门失败，仍未进入row解析；82保留root/child/window/scene合同并改为最多3层runtime superclass回到exact base。

### 5.42 包内selector存在仍不够，必须把当前数据源、身份与App真实selection闭合

- **直接证据**：81中QQ的旧RecentContactService/list及RecentController push仍没有业务调用，手动点row14却稳定进入真实 `NTMsgListViewDeprecated collectionView:didSelectItemAtIndexPath:`。设备QQ包进一步证明 `QQRecentController.msgListViewPart` 可取得 `NTMsgListViewPartDeprecated.sessionRawData/sessionIndexMap/view`，raw元素为带 `chatType/peerUid/int64 peerUin/peerName/avatarPath` 的 `OCRecentContactInfo`。设备AwemeCore则证明 `AWEIMChatModel.conversation` 返回 `TIMXOConversation`，精确身份getter名为 `identifier/shortID`；81 generic selector列表漏掉 `identifier`，所以20条全部accepted=0。当前对象同时存在KVO/runtime subclass，业务 `-class` 与 `object_getClass` 不总相等。
- **坑**：看到旧service selector存在就继续保留hook/activation依赖；只用可见cell构建Dock；把primitive `peerUin` 当对象getter；或要求 `object_getClass(x)==baseClass` 才承认当前对象。这些都会分别造成冷启空Dock、手动后单条、身份全拒绝或动态子类误拒绝。
- **规则**：私有App适配必须闭合四件事：当前页面公开getter取得当前列表容器；当前容器的完整raw和index map；raw元素的版本锁定身份/头像ABI；App自身已观察到的真实selection入口。每次激活必须从当前raw/map唯一重查row，聊天态只允许回到已证明root，再调用原selection并settled ACK。动态子类只能在有界superclass链回到exact base时准入；未知map shape、重复身份/row或本地头像失败不得放宽identity/connector门。
- **状态**：82已按该规则接线，并删除旧QQ service/list/jump/push常量、hook、pending状态和81两平台大规模metadata扫描；全量离线测试与final包审计通过，真机功能待验收。

### 5.43 UI列表成功不等于进程库存成功，固定settle时间也不等于原生路由失败

- **直接证据**：82中QQ在当前列表得到`raw=76/accepted=66/uniqueRows=66`后没有任何server publish或completion，失败边界位于client同步`MFPlatformNormalizeRecords`；此前没有字段级reason，继续改QQ列表/connector不会触及断点。抖音首次私信列表`reported=20/accepted=0`，手动进入A返回后才变为`reported=40/accepted=39`并发布；冷进程通知只有hello，没有current-generation inventory/handle，最终落主页。39条model的同步头像数为0，离屏项使用占位；A的真头像又会在programmatic进入聊天页时被无条件占位upsert覆盖。抖音Dock前两次点击未成功，但相同row/selection路径后续成功，区别只是固定`0.75s`检查早于页面出现。
- **坑**：把“列表已枚举”当成“transport已发布”；为了冷启动Dock要求用户先进入私信页；把高层App路由替换成模拟通知点击；允许占位图作为普通新值覆盖真头像；或用一个经验固定延迟决定原生navigation成功/失败。这些做法分别会掩盖值域拒绝、制造页面依赖、混淆系统action所有权、产生头像闪回和虚假负ACK。
- **规则**：每个平台必须区分进程级库存、页面级可见列表和原生路由。QQ在adapter与transport之间共享字符串/头像/布尔合同，并对同步拒绝只记录无值reason。抖音库存从App自然维护的global chat manager只读获取，不主动调用`loadSessions`；ChatList存在时优先使用已验证selection，不存在时使用App已锁定的conversation transfer。头像状态必须显式区分placeholder/real，只有真头像可以覆盖占位。完成判定由目标页面identity事件推进，超时只作为有界最终终态。
- **状态**：83源码已按上述架构实现并通过全量离线测试、arm64e final构建和验包；QQ字段规范化是否闭合66条、抖音global chatDict是否在自然冷启动时完整、双路由及冷进程通知仍待同包真机。

### 5.44 无序库存不能用点击次数补序，冷启动Hook不能晚于库存ready

- **直接证据**：83真机中QQ已完整发布66条，抖音普通主页已完整发布20条，但两平台Dock均与App列表顺序不一致。源码直接显示平台session先来自`NSDictionary.allValues`，随后`publishSessions`按`activationCount`降序和随机`clientRecordID UUID`排序；因此点击、头像异步完成和进程重启都会改变相对顺序。抖音20条只有8条远端头像成功，源码只取`AWEURLModel.URLList`第一项且失败静默。微信冷进程通知则在inventory/rebind完成后先消费，约312ms后固定5秒导航Hook才`install-finished`，负ACK当时明确`fullHookAdmission=0`。
- **坑**：用“最近点击/常用”替代App原生会话顺序；直接枚举Dictionary并给随机UUID作tie-break；每补一张头像就重建记录；只尝试头像URLList第一个CDN；或假设固定启动延迟一定早于另一个独立inventory重试链。这些做法会把排序策略、内容更新和冷启动ready三个不同维度互相污染。
- **规则**：平台库存必须先取得App原生序号，再把有序数组交给唯一Dock投影；常用会话只允许由该投影占用既有可选槽，不得反向重排原生库存。头像补齐只能更新同一身份/record/handle/order，CDN候选有界串行回退且失败只记无值分类。冷启动原生connector必须在下一主线程周期安装，class/method尚未加载时只做有界准备；ABI不匹配继续fail-closed。notification-ready不得由固定时间猜测。
- **状态**：84已按QQ index map row、抖音`TIMXOConversation.sortOrder`/真实ChatList row、最多4个头像候选及微信立即/有界Hook安装实现，源码commit=`ad436c549b18066ba754677c1eb01f44d70f282d`，待同包真机。

### 5.45 头像真假不是点击资格，per-host并发也不是全局资源上限

- **直接证据**：84中QQ始终`raw=76/accepted=66/localAvatar=0`且无任何QQ avatar success/failure，但占位会话仍可通过current index-map进入，证明头像只属视觉数据。抖音所有点击都先`row-resolved found=1`并调用selection，却成功/失败并存，真头像和占位头像均可能落入任一结果；源码只按`sessionId`匹配并对离屏row直接调用本应来自已实例化cell的用户selection。抖音冷global为20，随后ChatList从20扩到166并错误以`accepted=161/complete=1`发布；整轮11个头像成功、2个`too-large`、14次全量publication。`HTTPMaximumConnectionsPerHost=4`无法约束多个CDN host，且`dataTaskWithURL`在响应完成后才按1MiB拒绝。
- **坑**：把placeholder当成不可点击标志；看到`found=1`就认为完整身份和App route都成立；部分列表边枚举边写session，最后仍宣称完整；用per-host连接数冒充全进程并发；新进程placeholder覆盖Store旧真头像后每次启动重新下载；每完成一张头像就重发完整161条。
- **规则**：视觉质量与current-generation native binding分离。ChatList必须两阶段`accepted==reported`后原子提交；激活优先重验完整identity，getter不可用时只复用current process唯一既有sessionId。selection只用于已实例化cell，离屏row走App高层route。wire携带placeholder质量，Store real优先；远端补缺在Store mapping之后、全进程最多2条，后台取消；头像更新批量publication并跳过相同快照。严格原生顺序为默认，常用槽只在用户显式开启时加入。
- **状态**：85源码commit=`016f585d51a105dd77a888953c952ad271e1b452`已实现上述护栏，待目标设备验证抖音`existingSessionID`能否补齐84缺失的5条model，以及离屏高层route成功率。

### 5.46 页面分页方法没有receiver时，selector/ABI正确也不会加载首页全库存

- **直接证据**：93设备日志`/private/tmp/meiflow-08893-live.xNIjy8/idevicesyslog-full.txt`中，抖音首页先由`IESIMChatDataManager.loadSessions`得到20条；随后十次`douyin-headless-pagination-start`全部为`controllerCount=0/initialCount=0/loadMoreContract=0`，用户等待30秒且始终停首页，Dock仍约20条。`AWEIMChatListViewController -loadMoreDataIfNeedWithCompletion:`的selector/types/offset静态上均正确，但首页根本没有该controller实例，所以实际调用次数为0。相同日志的QQ诊断在调用前即为`wrapperClass=0`，对应源码短类名`KernelServiceWrapper`，而当前QQ Mach-O真实Swift类是`_TtC26KernelServiceWrapperModule20KernelServiceWrapper`。抖音单头像诊断又得到`setImageCount=3/completionCalled=0/timeout=1/finalDiffersFromFirst=0`。
- **坑**：看到类和selector存在就假定运行时一定有receiver；为“无UI加载”反复扫描window/controller树；把Swift模块类名缩短成源码显示名；或把原生loader的第一次`setImage:`、最终completion分别无条件当真图/必达终态。这些错误分别造成零调用、无效重试、合同前置拒绝和占位图污染。
- **当前规则/护栏**：无UI全库存必须由首页已存在的库存owner执行。当前Aweme 39.9.0使用同一个`IESIMChatDataManager`的`hasMore`与`loadRemainSessionsWithCompletion:`；首批20条不得在remaining终态前宣称完整或先发布成目标库存。QQ普通C2C/Group只使用91已观察的ProAvatar identity/type/size/shape与当前Mach-O精确方法；特殊会话必须等原生hook给出完整参数，不猜。抖音头像用App自身`defaultAvatarPlaceholder`作阶段图负门；不等已证明不回调的completion，不恢复插件批量URLSession。所有加载保持身份single-flight、全进程并发上限、后台取消和批量publication。
- **状态**：93的retained ChatList分页、错误Kernel短类名和头像completion等待方向已否定并从94生产移除。94静态ABI、完整回归、final构建及验包通过；manager remaining是否在目标设备一次得到约161、QQ全局ProAvatar completion覆盖率和抖音占位过滤效果仍待真机。

### 5.47 本地remaining不是远端全量，页面首屏也不是全局库存所有者

- **直接证据**：94设备日志`/private/tmp/meiflow-08894-live.cMuV4n/idevicesyslog-full.txt`中，`IESIMChatDataManager.loadRemainSessionsWithCompletion:`从20到67后正常completion，但首页13次Dock均`routeModelPresent=0/routeEligibilityKnown=0/ready=0`。进入私信列表时首屏raw/eligible=`20/19`，当前代码随即把global records从67替换为19；滚动后才按`39→58→67→78→98→117→118→136→156→161`恢复。最终App列表raw166、真实会话161、verified155。QQ同轮已从verified30经36次memory/path/completion更新到66/67且三次激活成功，因此不能把抖音库存故障再泛化成公共Dock、头像或触控问题。
- **坑**：把名字中的`loadRemainSessions`理解为“拉完所有远端”；用当前ChatList的`currentIdentities`删除全局manager库存；看到列表存在就禁止首屏外目标回退高层route；或为了让首页可点而手工new并填充`AWEIMChatModel`。这些做法分别造成67假全量、进列表回落19、任意页面首屏外不可点和未经App业务规则验证的伪model。
- **当前规则/护栏**：库存分三层但只有manager全局层拥有存在性与顺序：`loadSessions`首批、`loadRemainSessions`本地缓存、`hasMoreRemote + continueFetchPullWithCompletion:`远端页。只有remote明确false才提交完整当代snapshot；中间页、异常、超时和有界页数耗尽均不发布。ChatList只给同identity补`AWEIMChatModel/indexPath/avatar`，不得删除或重排已有global session。点击优先当前唯一row；无row或无列表时把真实`TIMXOConversation`交给App exact `AWEIMCoreConversationUtil.awe_convertToChatModel:`，完整验证identity/type/isFromIMSDK后才走高层transfer。插件不预转换全量model、不周期轮询、不模拟滚动。
- **状态**：95源码commit=`fd321c9eaebb9cef95caef83be9e5d379916b50e`和final包已实现上述合同，专项/完整测试、arm64e final构建与验包通过；manager远端completion实际页数、首页转换route及列表overlay仍待95真机。

### 5.48 `hasMoreRemote=1`不等于同一global pull方法可重复推进列表cursor

- **直接证据**：95设备日志`/private/tmp/meiflow-08895-live.CfXO6y/idevicesyslog-full.txt`中，本地remaining本轮20→20；随后`continueFetchPullWithCompletion:` page0仍20、page1到67，page2–15全部`countBefore/After=67/67`、`grew=0`、`sourceEvents=0`、completion立即返回，`hasMoreRemote`始终1。终端`pages=16/boundedStop=1/finalCount=67`，atomic门未发布，用户45秒无Dock。无Aweme/SpringBoard crash或watchdog；这不是等待不足。
- **坑**：把一个全局IM pull触发器当作列表分页cursor；看到completion就立即发下一次；把`hasMoreRemote`当作当前selector可重复调用的充分条件；或通过增加页数/固定sleep掩盖无进展。completion与列表数据更新不是同一个所有权事件，重复空调用只制造开销。
- **当前规则/护栏**：真实列表页必须由消息列表data-controller同时拥有`chatCount/hasMore/hasMoreRemoteChat/loadRemainingChatListWithCompletion:`。在确认首页能取得同一receiver前，只允许单次诊断：exact refactor controller唯一、读取前后计数/布尔并调用一次load；不循环、不Store、不navigation。固定延时、manager remote重试和partial publish均禁止。
- **状态**：95 manager remote方向已否定并从96源码反向禁止。96真机已经证明单条Conversation转换完整通过，但共享factory未满足旧NSArray准入，单次load没有执行；该返回形状断点由97继续。

### 5.49 复数factory名称不证明返回NSArray，已闭合诊断不应重复运行

- **直接证据**：96设备上`AWEIMChatListDataControllerManager.sharedIntance`成功，97扩展形状后同一首页得到`candidatePresent=0/candidateClass=nil`，但通用getter仍合并合同失败、异常和正常nil。98第二轮最终得到`factoryMethodPresent/ReceiverMatches/TypesMatch/ImageMatch/OffsetMatch/Contract/Invoked=1`、实际offset=`283840316`、`factoryThrew=0/factoryReturned=0`，直接证明当前首页exact调用正常返回nil。相同设备中单条Conversation转换已得到`conversionContract/invoked/returned/identity/fromIM/type=1`，这条ABI也无需再次诊断。
- **坑**：根据`createBaseChildDataControllers`的复数命名直接强转NSArray；在没有返回形状证据时递归遍历任意wrapper、KVC字段或字典key；为了“多拿一点日志”重复运行已经闭合且可能有业务副作用的转换/导航诊断。方法名只描述意图，不构成Objective-C返回容器合同。
- **规则**：无参数factory路线关闭；不得增加延时、attempt、容器类型、KVC或手工`alloc/init`来绕过正常nil。下一证据只能来自App自然装配：观察ChatList exact `set/getChatListDataController`、实际controller class、dependency和weak生命周期；manager的identity查询只核对ABI，不读取/调用identity，不调用load。已经闭合的Conversation转换和factory one-shot诊断都从运行路径删除。
- **状态**：98已完成并否定无参数factory；99源码commit=`ab05fec`、tag=`meiflow-0.8.8-99-code`改为App原生binding/weak-retention metadata-only观察，旧factory实现和二进制日志字符串已删除。99待目标设备进入一次私信列表取得真实controller绑定，不是全量功能包。

### 5.50 类上存在controller属性不等于当前功能分支使用该属性

- **直接证据**：99设备中抖音PID=`35873`完成20→67并真实进入私信列表，`douyin-list-refresh-drained ready=1`出现3轮；`setChatListDataController:`的exact types/image/offset、原IMP和hook后IMP均已进入`hook-install complete=1`，但setter事件始终0，getter fallback也未得到对象，所以binding/retention都为0。列表仍正常刷新，证明数据来自另一owner，不能把“类元数据存在属性”外推为运行时使用。
- **坑**：看到getter/setter和ivar就假定页面通过该属性装配；在setter不调用后继续hook init/dealloc或强持有nil候选；把没有建立weak receiver误写成“receiver在8秒后释放”。这些都会把未启用的兼容属性当成当前架构。
- **规则**：页面属性路径关闭。当前代码和元数据共同指向`AWEIMBaseDataController.sharedInstance`：它直接拥有主/子controller、chatArray/chatDict、`hasMoreChat`和`loadRemainingChatListWithCompletion:`，而ChatList load-more也显式检查`BaseDataContorller`。下一步只读单例对象图；不调用create/setup/load，不再观察ChatList属性。
- **状态**：100真机已闭合Base singleton与exact Refactor receiver；99 hook/weak-retention和二进制字符串均已删除。Base array/dict=20而Refactor count=67，三层hasMore和依赖/load合同完整；下一步由101单次调用Base高层load。

### 5.51 Base外层20与Refactor内层67是不同状态面，调用应走Base协调层

- **直接证据**：100首页事件中Base exact singleton返回，`chatArray/chatDict=20/20`，其`chatDataController`却是exact Refactor且`chatCount=67`；Base `hasMoreChat=1/firstPageFinished=1`，Refactor `hasMore=1/hasMoreRemote=1/manager=1/config=1`。静态反汇编进一步证明Base `hasMoreChat`询问`mainChatDatasource`，Base load调用`mainChatDatasource acquireChatsWithReason:2 callback:`并向外回传BOOL hasMore。
- **坑**：只看Base 20就认为receiver没同步；只看Refactor 67就绕过Base直接调用Refactor load；或把同名`loadRemaining...`当作同一语义。Base是高层协调器，Refactor是主数据层，数量面不同不等于对象错误。
- **规则**：首次行为验证必须调用Base高层方法一次，完整前置同时验证Base首屏/hasMore、Refactor exact/依赖/hasMoreRemote及两层load合同。completion按BOOL接收；前后同时测Base array/dict、global manager和Refactor count。首次单页结论闭合前禁止page loop、Store、Dock和navigation。
- **状态**：101源码commit=`26a3fa8`、tag=`meiflow-0.8.8-101-code`及有效真机日志已完成单页验证：Base 20→40，Refactor/global保持67，completion hasMore=1。该方法和BOOL ABI闭合，但全量分页尚未闭合。

### 5.52 completion hasMore不等于所有状态面已经增长，分页必须逐页以真实进度为门

- **直接证据**：101有效重采中Base高层调用约`18.18ms`完成并返回`hasMore=1`；Base array/dict从`20/20`增长到`40/40`，而global dictionary和Refactor count都保持`67/67`，Base/Refactor/remote三层hasMore仍为1。一次completion只证明本页App协调调用结束，不能证明全局库存同步或会话全集已加载。
- **坑**：看到`hasMore=1`就无界递归；只监控Refactor 67而把Base 20→40误判为零进度；以固定sleep或目标161驱动下一页；并行发多个load；在诊断同时发布partial Dock。这些都会引入请求风暴、发热、乱序或把用户观察数量写成协议常量。
- **规则**：分页只能走同一Base公开协调层，严格单飞；App completion后同时比较Base array/dict、global和Refactor四个计数，任一增长才允许下一页。零增长、明确hasMore false、页超时、总超时或安全页数上限任一满足即停止。只用有界`dispatch_after`做超时，不设周期timer，不创建/初始化controller，不读identity、不发布Store/Dock、不导航。
- **状态**：102源码commit=`72fb58f`、tag=`meiflow-0.8.8-102-code`和目标设备首页日志已闭合：8页约3994ms，Base 20→166、global/Refactor 20→161，第8页由App返回hasMore=0；没有超时、零进度、页上限或目标崩溃。103源码commit=`b61fe17`、tag=`meiflow-0.8.8-103-code`删除旧manager partial路线，把同一有界状态机升级为完整成功后一次性发布；待真机功能验收。

### 5.53 Base最终166是页面聚合模型，不等于161条可发布会话

- **直接证据**：102首页terminal得到Base array/dict=`166/166`、global/refactor=`161/161`。独立的92同版本真实ChatList日志又精确得到`reported=166/eligible=161/excluded=5/eligibilityUnknown=0/fullIdentity=161/duplicates=0`；剩余161均为`isFromIMSDK`模型，5项不是具体会话入口。两轮证据从不同路径得到同一166→161关系。
- **坑**：直接发布Base 166会把互动/推荐等非会话聚合项混入Dock；只发布global dictionary虽数量为161，却丢失142条model层直接头像源和现成route model；硬编码161则会在会话增删后误判。
- **规则**：Base仅是加载owner和最终原生有序模型源。正式提交必须动态要求`eligible Base models == global count == Refactor count > 0`，逐条闭合`isFromIMSDK/sessionId/conversation identity/conversationType/transfer ABI`后再原子publish。任一未知、重复、数量不齐或路由合同失败都保留旧Store；不发布partial，也不导航。页面变化只能补锚点、头像和顺序，不能以可见行替换完整库存。
- **状态**：103已编码上述动态等式、失败保旧Store和页面无关route model，包内不存在数字161常量；待目标设备验证首页完整Dock和任意页面点击。

### 5.54 App模型会话类型不等于高层transfer参数，weak model也不是跨页面路由合同

- **直接证据**：103首页完整publish后74次激活只有9次成功。43次`modelType=100/serviceType=0`均通过route eligibility却立即completion `NSError/-1`；9次成功均为`modelType=0`。另22次routeModel为nil而not-ready，代码中`nativeAnchor`是weak。当前AwemeCore offset`0x1F27FBCC`又直接证明参数只分支0/1，0分支调用`oneToOneChatPeerIDOfSessionID:`；103却传TIM的1/2。用户同时确认离开A返回首页蓝圈不清，日志显示每次成功settled和conversation-observed各发布一次。
- **坑**：把`TIMXOConversation.type`直接当transfer enum；为避免weak释放而强持有全部App model；把“首次验证过route model”丢弃后要求每次重新拿到对象；只在ChatList出现时清selected；在页面observer与settled两处都累计活跃度。前者导致群聊全失败，强持有会破坏App生命周期，后两项造成蓝圈陈旧、常用排序翻倍和整批IPC。
- **规则**：当前精确版本只接受`model0/service0/TIM1→transfer0`与`model100/service0/TIM2→transfer1`，其他组合fail-closed；完整commit保存值级验证结果，不强留App对象。selected必须由当前可见聊天surface唯一决定，离开聊天即清、歧义不改；Dock成功仅settled累计一次，手动selection独立累计，observer不得重复。
- **状态**：104源码commit=`c57760d`、tag=`meiflow-0.8.8-104-code`已实现并通过离线测试/验包，待设备验证type100、cached route、蓝圈清理和单次publish。

## 6. 构建与发布

### 6.1 构建上下文会混入旧产物

- **证据**：历史脚本曾把 `.git`、`.theos`、旧 `packages` 带入临时构建上下文；后续 `build.sh` 改为隔离临时目录并排除这些路径。
- **坑**：测试人员装到旧包，或产物/源码混杂导致版本判断错误。
- **规则**：发布前确认 `packages/` 当前只保留明确候选包；使用 `ar` + 对应 `tar` 检查 control metadata；记录文件名、Version、Architecture、SHA-256。无 `dpkg-deb` 时不能把工具缺失误判为包损坏。
- **状态**：0.8.8 本地构建护栏；设备安装/签名信任仍待实机。

### 6.2 上传成功并完成 sbreload 不等于目标版本已经安装

- **版本/设备**：B-006 `0.8.8-21` 首次测试，iPhone16,1 / iOS 17.1.1，2026-08-14。
- **直接证据**：`/var/mobile/meiflow-0.8.8-21.deb` 与 Mac 候选包大小、SHA-256 和 control `Version=0.8.8-21` 均一致，用户也在 `10:27:40` 报告已重载；但测试后 dpkg 仍报告 `0.8.8-20`。设备实际 dylib UUID 为 `CDB12DC6-0A16-3F28-B268-FF60808F1542`，与 20 一致而非 21 的 `C9ED1C53-F252-377D-9735-DB761EFF3801`；运行日志也仍是 20 的 `visibleChatFilter=1` 合同。
- **坑**：只核对上传包哈希，或只听到“已重载”，会把旧二进制现象错误归因给新代码。文件修改时间也不可靠：本次旧 dylib 的时间被刷新，但 UUID、字符串合同和 dpkg 版本仍证明它是 20。
- **规则**：每次功能测试前必须同时核对候选 deb control、dpkg 已安装版本、实际注入 dylib 身份或该版唯一日志字段。三者不一致时停止业务分析，先重新安装同一包；不得因此修改代码或递增版本。
- **状态**：21 首轮样本判为安装无效；保留 3091-byte 最小证据，133MB raw 已删除，等待重新安装 21。

### 6.3 第三方实现只能作历史对照

- **证据**：历史 TrollOpen 静态调用点曾帮助确认 owner/Scene 顺序，但复制 selector、安装启动 hook 或全类扫描曾导致 Safe Mode、导航阻断和错误中间态。
- **坑**：把第三方反汇编或 GitHub 代码当作当前 iOS 的通用可调用合同。
- **规则**：外部资料只能形成候选假设；必须用当前设备 ABI、日志和最小复现交叉核对；生产 provider 不依赖 TrollOpen 或未经确认的第三方 runtime。
- **状态**：运行依赖已移除；跨 iOS 版本 owner 合同待真机。

### 6.4 Deployment target 不是私有 ABI 运行支持声明

- **直接证据**：旧工程声明 `TARGET=...:14.0`、`firmware >=14.0`，但生产只有 `MFSceneSessionProviderIOS17`，没有 iOS 14/15/16 Provider、版本分派或相应设备证据。把 target 提升到 17.1 后，编译器还立即暴露三个 iOS 15 deprecation-as-error，证明构建上下文本身会改变可见诊断。
- **坑**：能以较低 deployment target 编译或安装，就宣称系统版本受支持；或者在没有目标 ABI 证据时临时拼兼容 Provider。
- **规则**：当前正式基线固定为 iOS 17.1.1（21B91），包依赖和 `%ctor` 双门 fail-closed。恢复其他系统支持必须有独立 Provider/ABI、负路径和真机矩阵。旧 UIButton inset 语义本轮只做最窄 warning suppression，不借机重写视觉行为。
- **状态**：59 本地运行门单测与 RootHide arm64e final 构建通过；非 17.1.1 真机负路径不作为安装测试范围。

## 7. 不得恢复的方向

- 前台 App 第二个 Barrage `UIWindow`；
- Darwin latest-only 事件承载；
- owner-less Scene factory、direct `FBScene activate/deactivate`、固定延时 handoff；
- 仅靠 class 存在、frame、transform、windowLevel、AppSwitcher 卡片或单个 Home 回执宣称 owner/可见；
- chat-to-chat 没有业务证据时恢复 pop + UIKit rollback；
- 把 Adapter-local keyed HMAC 当作可逆身份或无条件联系人/会话恢复；
- 把 transport ACK 写成 SmallWindow 全局稳定；
- 把打开次数伪造成绿色未读；
- 在没有新证据时把旧包、旧版本或同级历史文档当作当前发布基线。

## 8. 新踩坑登记模板

```markdown
### P-xxxx 标题
- 版本/设备：
- 症状：
- 直接证据：日志/报告/录屏路径、关键行、时间、SHA-256
- 错误假设：
- 根因（仅在证据足够时填写）：
- 当前规则/护栏：
- 状态：历史已验证 / 源码已护栏 / 当前待真机 / 已否定方向
- 后续：DEVELOPMENT 或 PROJECT 的链接
```
