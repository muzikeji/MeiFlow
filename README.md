# MeiFlow（魅流）

作者：张小生

MeiFlow 是面向越狱 iPhone 的 Flyme 风格通知弹幕、真 App 小窗和受限微信会话
快速切换插件。当前源码产品版本为 `0.8.8`（runtime build `808`），报告/产品合同
schema 为 `68`。README 不固定写死 deb 包序号；包序号以实际构建产物的 control
metadata 为准。schema、runtime 版本与包序号是独立字段，schema 68 的设备验收不能
由本地构建自动推断。

当前正式运行基线收窄为 **iOS 17.1.1（21B91）**、arm64e、Relaxin RootHide、
Sileo；部署目标为 iOS 17.1，包依赖和 `%ctor` 运行时门共同拒绝其他系统版本。
当前目标设备为 iPhone 15 Pro（iPhone16,1）。除特别标注外，本文的“已接线”表示
代码和离线测试已形成合同，不表示本轮候选包已经完成真机验收。

## 文档入口

- [长期开发约束](docs/CONSTRAINTS.md)
- [当前项目事实与架构](docs/PROJECT.md)
- [当前运行架构与模块边界](docs/ARCHITECTURE.md)
- [待开发与正在开发](docs/DEVELOPMENT.md)
- [踩坑与证据档案](docs/PITFALLS.md)
- [2026-08-21 历史架构审计（非当前说明）](docs/ARCHITECTURE_AUDIT.md)
- [Barrage 模块说明](Barrage/README.md)
- [QuickReply 与平台 Adapter](QuickReply/README.md)
- [SmallWindow 模块说明](SmallWindow/README.md)

后续开发先遵守 `CONSTRAINTS.md`，再以 `PROJECT.md`、`DEVELOPMENT.md`、
`PITFALLS.md` 三份动态文档为准。上级目录的历史文件只作为取证来源，不是当前开发入口。

## 当前源码拓扑

真实入口在 `Tweak.xm:%ctor`，所有进程先经过 `MFRuntimeSupport` 的精确
iOS 17.1.1 门，再进入以下分支：

```text
SpringBoard
  -> MFBarrageEventBridge              通知弹幕窄接口
  -> MFInterprocessBridgeCore              Runtime 内部有界 port 实现
  -> MFQuickReplyTransport             独立 QuickReply IPC server/profile
  -> MFQuickSessionDockCoordinator     五槽 Dock 投影与点击请求
  -> MFNormalAppLaunchObserver         只读启动诊断
  -> MFSmallWindowService              延迟启动的 SmallWindow 根路由
  -> MFSmallWindowServiceSupport       无实例状态的名称/lease/诊断支持
  -> MFKeyboardCarrierController       开关开启时承载独立键盘小窗
  -> BBServer                           通知弹幕捕获
  -> SBNotificationBannerDestination   通知下拉到对应 App 小窗

非 Apple、非 appex 的第三方 UIKit App
  -> MFForegroundBarrageClient          前台资格、已有 host window 绘制
  -> MFKeyboardClientRuntime            精确 bundle/Scene/generation 键盘状态
  -> UIKit keyboard hooks               开关开启时提供屏幕级键盘逻辑几何

精确微信进程 com.tencent.xin
  -> MFWeChatQuickReplyProbe            精确 bundle/process identity + runtime capability 观察编排
  -> PassiveNavigation/Inventory/Unread 原生观察、完整重绑定与未读事件
  -> MFWeChatConversationAdapter        进程内 value snapshot/弱引用锚点
  -> MFWeChatExistingSurfaceConnector  已有导航 surface 的受限 listPush/chatPush

精确 QQ / 抖音进程
  -> MFPlatformQuickReplyRuntime        公共生命周期与值管道
  -> MFQQQuickReplyAdapter*             QQ 精确 ABI
  -> MFDouyinQuickReplyAdapter*         抖音精确 ABI
  -> MFPlatformQuickReplyTransport      独立 generation/store/snapshot/ACK 状态
```

SpringBoard 同时启动普通 Barrage transport、QuickReply transport、Dock 和
SmallWindow service；普通非 Apple UIKit App 启动弹幕客户端及受 bundle/Scene/generation
约束的键盘状态客户端。“下沉键盘”默认关闭，关闭时仍使用 App 原有的小窗内键盘；
只有开启后 SpringBoard 才发布 active externalization state。QuickReply 和 Barrage 不共用
端口、profile、缓冲区或 schema。非 17.1.1 进程只记录一次 fail-closed 运行门日志，
不会启动 transport、hook、Launcher 或 SmallWindow service。

Launcher 的 App 意图与 Scene/owner 事务分层：实际 unlocked 且没有系统 overlay 时，
MeiFlow 内部 open/close/handoff/lock recovery 不再阻止底角、Panda、More 或 App 选择；
Router busy 时只保留最新一个用户意图，标准事务完成后重新验证再执行。这样手势立即
反馈，但不会并行创建 Scene 或绕过 Registry/SurfaceLease。固定 Fullscreen→Mini 与直接
URL Function 仍保留不可延迟的 backend transaction gate。

Lightweight、Mini 与 EdgeHidden 的关闭从手势提交起统一进入真实后台事务：停止 floating
保护、恢复 underlay、释放 Presenter，并由 iOS 17 Provider 提交且读回 exact Scene 的
`foreground=NO/backgrounded=YES`。只有 Scene/handle/process 和 lifecycle 核对同时成立才发布
retained provenance；相同 App 重开也只能复用已经确认后台的 exact session。pending Launcher
intent 只对永久无效/10 秒过期取消，锁屏恢复和系统瞬态改为 defer；
`locked -> unlocked` 后的 outgoing CoverSheet 有 3 秒窄输入例外，hidden 后立即撤销，真实
锁屏、通知中心、Control Center 与 AppSwitcher 仍 fail-closed。

已有小窗锁屏时，62 在 exact live layer 尚在的锁定边沿只在内存冻结最后一帧；raw 与
共享锁状态一旦明确 unlocked 且 readiness 已转 background/contentState 0，就立即执行
same-Scene rebind，不再等待旧 500ms debounce。Snapshot 仅遮住目标设备实测约百毫秒的
owner 恢复空档且不可交互；replacement 的 Scene/handle/process、readiness、frozen live
binding 全部通过后才原子显示新 host 并恢复触摸，再用原严格 floating contract 复核。

## 三条真实调用链

### 1. Barrage

```text
BBServer publishBulletin:destinations:
  -> MFNotificationEvent
  -> SpringBoard 有界内存队列（约 3 秒、最多 40 条、bridgeSequence）
  -> Darwin notification（只唤醒）
  -> CFMessagePort 拉取 sequence 之后的事件
  -> 前台 App eligibility / 横屏 host window
  -> MFBarrageController
  -> 现有 host window 内透明、不可交互的弹道 UIView
```

弹幕不创建第二个前台 `UIWindow`，不改宿主窗口 frame/方向，不把事件持久化到
共享消息文件。失活时客户端会清空队列和旧标签并递增 animation generation，迟到
的动画 completion 不能重新显示旧内容。通知正文可以作为短生命周期 IPC 事件传输，
但不应写入诊断日志或持久化存储。

### 2. SmallWindow

```text
Launcher / 设置 / 状态球 / 通知入口
  -> MFSmallWindowService（root router）
  -> 每 bundle 一个不可换绑 worker + session context
  -> selection plan / owner resolution
  -> MFSmallWindowOpenTransaction + SurfaceLease
  -> MFIOS17SceneSessionProvider / hosted Scene
  -> MFSmallWindowCoordinator
  -> MFSmallWindowShellPresenter
  -> live-surface readiness gate
  -> reveal
  -> Registry/lease stable commit
```

通知下拉不再向通知视图附加自定义 pan。SpringBoard 在系统 banner stage transition
入口读取通知 `sectionIdentifier`，确认对应已安装 App 且根路由可同步准入后，直接路由
Lightweight 并以 `completion(NO)` 消费本次系统 transition；失败则完整回到系统原实现。
这一步不会先执行 notification action，也不传通知正文。微信通知会在有限深度的
`NCNotificationRequest.context.userInfo` 值图中，仅以候选字符串对 SpringBoard
QuickReply Store 做 exact lookup；唯一命中才转换为现有头像 Dock 使用的稳定
`opaqueHandle`。小窗 owner、Registry、SurfaceLease 稳定提交且微信 current-generation
rebind 完成后，才通过既有 QuickReply transport 请求切到通知对应会话。零命中、歧义、
超时或负 ACK 都保持普通微信 Lightweight，不猜测身份，也不执行系统 notification
action。

QQ/抖音的源码候选沿用同一顺序，但不复用微信状态：QQ 对通知对象图中的候选值与本平台
Store 的 `peerUid/peerUin` 做 exact 唯一匹配，抖音才使用 banner `threadIdentifier` 与本平台
Store 做唯一匹配；随后先提交 Lightweight，再等待该 App 当前 generation 的会话
value/native anchor 重绑定，之后调用版本锁定的原生 connector，
并用页面 getter 验证目标后 ACK。零匹配、多匹配、锚点缺失、connector 异常或 settled
身份不一致都只保留普通对应 App Lightweight。正常点击通知仍由系统/App 处理，魅流不会
执行或模拟 notification action。79真机证明平台IPC/Store/Dock发布已恢复，同时否定QQ
thread包含peerUin和两个旧connector候选；抖音确认AWEIMChatModel。80接入抖音已访问
sessionId row、QQ真实cell头像观察和微信式QQ通知对象图匹配，仍不能按微信`0.8.8-50`
的已验证等级描述。

稳定 floating 角色只有一个 `Interactive`（可操作主小窗）和一个 `Mounted`（`Mini`
或 `EdgeHidden`）。同一 App 只允许一个 process、Scene、handle、presenter 和实时
surface owner；`WorkspaceFull` 是正交的系统 owner，不是第三个 floating 槽。
Coordinator、Presenter、SessionRegistry 和 SurfaceLease 必须在每个稳定点共同证明
同一 typed 状态，不能用 frame、alpha、layer 数或任务卡单独猜成功。

当前产品合同还明确：窗外触摸穿透给下层，**不关闭主 floating presentation**；白条
双击才是 keepalive close。Mini 内容实时但由 SpringBoard 主显示级单一全局 recognizer
接管 tap/pan，不能
把 Mini 当成缩小的 Lightweight。竖屏全屏 App 的底部斜向上滑是固定输入：识别器先
保持 `Possible` 让普通 Home 上滑继续透传，只有轨迹明确进入左/右顶部目标区后才接管，
并把同一前台 App 路由为对应侧 Mini。通知下拉已在 39 的目标设备视觉测试中通过；
39 的键盘仍缩在小窗内。40 修正 exact `_scene.identifier` 与竖屏 intersection，并新增
默认关闭的“下沉键盘”开关；40 实时日志证明状态/Scene/frame 链完整。41 又证明 UIKit
逻辑几何已经是物理屏幕宽度，但真实键盘 layer host 仍随 Workspace surface 一起缩放，
因此只改 App/UIKit 三处几何 hook 不足以改变视觉。42 随后尝试在
`_UIKeyboardLayerHostView.layoutSubviews` 内把真实键盘宿主移入 Presenter overlay，真机出现
透明键盘、输入阻断，并在 14:18:32 与 14:19:52 两次触发 SpringBoard watchdog；该路线已
否定。43 安全回退同时移除宿主重挂载和小窗临时上移，只保留默认关闭的设置、精确
Scene 状态及 App 侧几何 hook。44 新增与 App shell 平级的
`MFKeyboardCarrierController`：`_UIKeyboardLayerHostView` 的 hook 只在 `%orig` 后登记
候选，真正挂载延后到下一主队列循环；承载窗使用键盘宿主自己的 `UIWindowScene`，保持
非 key，窗外穿透且只有 App 回传的键盘矩形参与命中。隐藏键盘、bundle/Scene/generation
变化、Mini/Edge/全屏、锁屏、Switcher 或关闭设置都会恢复原父层级并销毁承载窗；App
shell 始终不移动。44 已由用户真机确认键盘可独立下沉显示。45 为主小窗和键盘增加了
按各自 scale 计算的顶边/L 形底角交互区，并把白条上下间距改为 `10pt`；真机随后证明
45 的键盘仍沿用原宿主中心和完整透明外框，导致默认承载过大、右侧越屏且顶部移动区
不可见，主小窗横向角臂也误跟随 shell 白条底边。46 把键盘真实宿主放进独立裁剪
viewport：393×852 参考屏默认约为 `{17,530,359,231}`，移动和缩放只作用于 viewport。
46 真机日志证明目标 viewport 正确，但键盘 host 已带 App 小窗 transform，代码再次拼接
缩放后造成内容二次缩小并右移。47 外置期间丢弃该 transform，仅保存供收起恢复，并在
异步布局 reconcile 中重新校正宿主；真机随后暴露两段生命周期：UIKit 先发布约
`393×37pt` 的底部临时条，再发布约 `393×278pt` 的正式键盘 frame，而 47 在第一段就挂载
且未消费第二段；截屏时系统又会收回 `_UIKeyboardLayerHostView`，47 恢复 carrier 后没有
重新获取。48 因此只在 bottom-anchored 且达到最小展示高度的 frame 上首次挂载，已挂载
期间消费正式 frame 并重算 viewport/host；系统收回宿主后采用有界异步重获取，最多三轮，
连续稳定 3 秒才重置预算。主小窗角臂仍以 App 内容底边为锚点；两类窗口的
顶部区均为本地总高 `40pt`（边线上方、下方各 `20pt`）并由真实交互面独占拖动，随当前
scale 缩放。左右底角仍由
`64pt × 20pt` 的竖/横双臂组成 L 形热区，App shell 不因键盘移动。

64 将键盘外层固定为 `359×231pt`、底距 `12pt` 并增加全局 center/scale，
但用户手动安装后的真机视频证明：抖音内部 host 仍按短 source frame 裁成三排，且顶部
pan 改挂透明 root 后丢失蓝色 guide 版本可用的窗外命中。65 保持外层与全局几何不变，
把短 source crop 扩展到 iOS 17.1.1 已验证的 `278.333pt@393×852` 原生高度；顶部 guide
继续完全透明、无描边，但恢复 interactive 并直接持有 pan。QQ/微信 exact 输入路由不改。
66 再按全局 bundle+Scene context 隔离系统键盘占位：active keyboard state 的唯一目标
正常计算，所有其他 bundle 及同 bundle 的其他已确认 Scene 返回零 intersection；当前
QQ/微信只是首个复现矩阵，生产逻辑没有 App 特判，也不调用 `endEditing` 或清空输入状态。
67–69 的真机结果依次否定 pass-through window、shell root recognizer和shell顶层 UIView
三种中央重叠触摸方案。71继承70并保持键盘 source crop和全局几何不变，顶边移动改为项目既有
`_UISystemGestureManager`主显示 recognizer：它从真实触摸窗口转换物理屏坐标，只在 Carrier
唯一 top region准入并直接执行 Carrier单一 move/clamp/persist事务。Carrier window不再有
本地 top pan，shell也不再有 keyboard proxy；Mini与普通 shell手势在该区域明确 yield。
top region之外移动三态任一小窗，仍只向 exact active bundle+Scene请求关闭键盘。70曾因
initializer过早创建mainDisplaySceneManager进入Safe Mode；71只在真实键盘host的Carrier
reconcile阶段延迟注册，启动期不访问主显示manager。

Lightweight、Mini、EdgeHidden 的关闭也从手势提交开始统一。旧 Lightweight
`manualCloseParked`会隐藏UI却把App Scene留在前台五秒，现已连同Presenter park/restore、
Coordinator子状态和Router parked replay全部删除。三种形态现在立即执行解除保护、恢复真实
underlay、释放Floating Presenter并确认exact Scene/handle/process后台；只有连续后台正证据
成立才发布 retained并drain下一意图，未知状态仍fail-closed。同App重开走真实后台后的exact
hot restore，不再靠透明前台停车。71已通过完整离线回归和arm64e验包，真机音频与中央拖动
矩阵待安装后确认。

64 将键盘与小窗的位置从“调用方/宿主生命周期”统一为产品级全局状态。键盘不再用 App
上报的逻辑 intersection 改写 carrier 大小，固定采用参考 `359×231pt`、底部 `12pt`，移动/
缩放后保存全局 center/scale，任意 App 和再次弹出都恢复；顶边和双底角 pan 统一由 carrier
root 持有并按原热区准入，不修改系统深浅色或输入法。小窗正式写入改为
`SmallWindowGeometry.Global.*`：所有 App 共用 Lightweight center/scale，Mini 与侧边小窗
共用 Y/side；旧 per-bundle 值只在首次没有 global component 时迁移一次。

### 3. Quick Session Dock

以下版本仅是历史行为/ABI 证据样本，不是当前支持版本，也不是生产准入条件：

```text
bundle  com.tencent.xin
version 8.0.75
build   8.0.75.33
process WeChat
```

当前 `0.8.8-190` 设备证据环境为微信 `8.0.76 / 8.0.76.36`；该版本信息只作诊断证据，
不代表 Dock 或 route 已恢复。生产准入只使用 exact bundle/process identity 与各 capability
对应的 runtime contract，App version/build 不参与准入。详见[版本无关架构规格](docs/superpowers/specs/2026-08-29-versionless-dock-and-launcher-isolation-design.md#6-versionless-平台准入)
与 [190 observer-only 证据](docs/evidence/190_VERSIONLESS_CAPABILITY_SHADOW_ANALYSIS.md)。

微信进程生成新的 `processGeneration`，通过独立 CFMessagePort 和
`MeiFlowQuickReply` profile 完成 client/server nonce 握手。SpringBoard 接收的快照包含
`processGeneration`、`revision`、`rebindComplete`，以及每项：

```text
opaqueHandle, avatarData, activationCount,
firstObservedSequence, selected
```

会话管理器按实际 reported count 完整枚举主列表；`4096` 是损坏 ABI/count 的
fail-closed 安全上限，不是候选池或 UI 展示上限。Dock 同时显示五个槽位，并通过横向
滚动访问完整投影。单头像上限为 32 KiB，聚合头像、IPC 与持久文件另有独立字节保护。

身份数据分成两条边界：精确 `MFWeChatStableIdentityProbe` 在微信进程内读取版本锁定的
`m_nsUsrName`，只向 Adapter 返回设备本地 keyed HMAC，用于合并 replacement `CContact`
实例；该探针取得的原值不离开调用。完整 inventory 的 authenticated `rebind` 则明确把
`clientRecordID/internalUsername/nickname/avatarData/activationCount/hasUnread/unreadStateKnown`
传给 SpringBoard，由 schema v4 store 以 `internalUsername` 去重并分配稳定 opaque handle，
同时持久化 App-native 头像是否已验证的 `avatarVerified`；旧 schema v2/v3 只用于受限迁移。
微信 client snapshot 仍只有
`opaqueHandle/avatarData/activationCount/firstObservedSequence/selected`；SpringBoard 在交给
Dock 前只叠加自身持久化的布尔 `hasUnread`，不含姓名、username、未读数值、正文、URL、
草稿或发送内容；原始身份也不得写日志或展示。

native anchor、navigation、manager、selected 和平台证据仍只在当前 process generation
有效。新代际、`rebindComplete=false`、`revision=0`、空集合或任一头像解码失败都会立即
清空 Dock 并保持禁点；SpringBoard 长期 store 不直接投影旧头像。只有当前目标平台进程产生
`revision>0 && rebindComplete=true` 的非空完整快照，且全部项目通过本地校验，Dock 才
一次性显示并恢复交互。SpringBoard 长期 store 不保存联系人对象或私有指针。

微信完整 inventory 不再固定等待 6 秒：进程启动后约 `350ms` 开始，私有合同、身份集合
或唯一 list-root activation context 尚未就绪时每 `400ms` 重试，最多 6 次。该机制只提前
当前进程的真实枚举；重试耗尽时 Dock 保持空白，不回退到持久 Store 视觉。

authenticated snapshot 中增大的 `activationCount` 会按 opaque handle 单调回写 schema v4；
计数不随微信进程重建而回退。当前 Dock 投影顺序为：黑名单过滤、单个固定会话、可选的
最多 2 个常用会话、原生列表剩余顺序，并做全局去重。“显示常用会话”默认关闭，以原生
列表作为默认顺序；用户显式开启后才插入最多两个常用头像。再次关闭只停用常用排序，
不清空计数。头像向下滑采用纵向方向锁，确认后只把 opaque handle 写入
黑名单；设置中的“会话黑名单”先选择微信/QQ/抖音，三个页面均按自己的 Store/偏好键
恢复 handle。完整 inventory replace 会保留被拉黑 handle 的
值记录，避免会话暂时离开列表后以新 handle 绕过黑名单。内部 username 不进入黑名单
偏好、界面或日志。

未读状态有三个受限 producer：微信完整 inventory 仅在
`getUnreadCountInSession:` 的已验证代理签名精确匹配时，以已校验内部 username 读取非负
计数并只传布尔 `hasUnread`；SpringBoard 收到微信 bulletin 时复用有限对象图 identity
probe，只有唯一映射到现有 opaque handle 才立即标记；微信前台由版本锁定、ABI/owner/
image/offset 全匹配的 `MMNewSessionMgr p_notifyNewMsg:withNotifyFlag:` 与
`OnUnReadCountChange:` 在原实现返回后只触发 180ms debounce，再复用同一精确 getter。
相对本轮 rebind 基线发生变化的 `opaqueHandle + CFBoolean` 通过 authenticated
`unread-update` 发送。SpringBoard 整批验证当前 generation/nonce/handle 后一次写 Store、
一次 republish。未知读取保留原状态；真正
切入另一个 selected 会话或精确激活成功 ACK 后清除。未固定头像用与蓝圈同宽的 `2pt`
绿色圈表示未读；固定头像任何状态都只显示彩虹圈。未读不参与固定/常用/原生顺序计算。

真实快速切换链为：

```text
微信 native 导航观察
  -> 进程内 registry/value snapshot
  -> 独立 transport（generation + nonce + revision + rebindComplete）
  -> Dock 点击 opaque handle
  -> 微信 connector preflight
  -> exact list-root -> native push / guarded chat-push
  -> settled surface 检查
  -> 一次性 ACK / 负 ACK / TTL
```

启动时序护栏：QuickReply/Barrage 的 `dlopen`、`dlsym` 和 `libSandy_applyProfile` 均在独立
loader gate 下执行，不持有 transport 状态锁；WeChat 首次快照注册延后到下一次主队列循环，
避免注入构造阶段与 profile loader 互相阻塞。该修复已编译进当前包，设备启动稳定性仍需实机确认。

生产 connector 的 list→chat 走已验证的短参数 native Push。chat→chat 在同一主线程无
动画事务中先执行 `popToRootViewControllerAnimated:NO`，并严格验证只弹出当前 chat、栈
回到同一 list root、window 与 scene 不变；随后通过同一个 list manager proxy 执行短
Push。约 0.45 秒后还必须验证栈为 2、top 为新 chat、同 root/window/scene、目标身份与
native sequence 一致，才返回成功 ACK。任何一步失败都返回负 ACK，且不做猜测式 UIKit
回滚。

## 当前未接线或故意受限

- 微信继续使用原 `MFQuickReplyTransport`/`sessions-v2.plist`；QQ 与抖音使用新的
  `MFPlatformQuickReplyTransport`，分别落到 `sessions-qq-v1.plist` 和
  `sessions-douyin-v1.plist`。三者不共享 generation、nonce、pending activation、native
  anchor、固定项或黑名单；只共用 Dock View 和纯排序策略。
- 旧微信容器 `MFQuickReplyPersistentStore` 已删除；生产持久化只使用 SpringBoard-owned
  `MFQuickReplySpringBoardStore` schema v4（可读取 schema v2/v3；旧微信头像按既有同步
  provider 迁移为 verified，旧 QQ/抖音头像迁移为 unverified）。新
  generation 仍必须重新绑定 native
  object/navigation/manager，不能从磁盘恢复 native object 或 pointer。
- message activity/latest-message source、正文同步、消息发送均未接入。三平台都只把原生
  未读状态折叠为布尔 `hasUnread`；具体未读数量不传输、不持久化、不显示。QQ/抖音通过
  平台隔离的 handle-only delta、后台唯一通知身份和成功 ACK 清除接入同一 `2pt` 绿圈。
  `0.8.8-52` 因把
  `MMSessionInfo` 误传给 `getUnreadCountInSession:` 已被真机连续崩溃否定；53 改为只在
  内部 `username` 通过字符串边界校验后调用该 selector，真机已完成 261 项读取和 rebind、
  未再出现该崩溃；55 已确认 Dock 和启动绿圈。58 的微信事件驱动 handle-only 增量未读
  与 `2pt` 绿圈已由用户按 A→B 流程确认可用。
- QQ/抖音 adapter 当前按精确 App build 锁定。QQ 继续从
  `QQRecentController.msgListViewPart -> sessionRawData/sessionIndexMap -> OCRecentContactInfo`
  建立当前代库存，以当前 index map 唯一重查原生 row，并在公共 UIKit surface 准备完成后调用
  已验证的真实 collection selection。抖音库存来自 App 全局/完整会话 owner，头像只走 App 自身
  ProAvatar/AWEIMAvatarUtility 或精确 cell provider；插件保留的通用 `NSURLSession` 分支不属于
  当前 QQ/抖音生产调用链。113 已删除抖音 Dock 的程序化列表导航、row materialize、root-reset
  和 fallback，所有 Dock 命令统一调用 App 的 high-level global transfer；ChatList 只负责库存、
  头像、顺序和手动点击观察。来源 controller 先规范化为 navigation top，单飞门、目标页面
  settled、连续会话栈压平和来源页返回清理共同决定 ACK。用户已确认 113 真机验收结束；该
  结论不改变微信/QQ 现有 connector，也不授权复制抖音私有 ABI。
- 通知下拉按通知所属 bundle 打开对应 App Lightweight；微信是已验证精确会话基线，
  QQ/抖音在 78–83 中完成 Store handle→current generation connector 路由。84删除微信导航Hook
  固定5秒延迟，改为主线程下一周期立即安装、class/method未就绪时最多12次×200ms有界准备；exact ABI
  不匹配仍fail-closed。任何平台都不会先执行系统 notification action。锁屏读取采用
  `unresolved/unlocked/locked` 三态；只有明确
  `unlocked` 才允许消费系统 banner transition，ABI 缺失或异常完整回原实现。
- 历史第三方机制证据只保留在同级踩坑汇总；当前运行时不依赖第三方小窗实现。

## 证据等级

| 标记 | 含义 |
| --- | --- |
| 源码接线 | 入口、调用链和失败边界在当前编译链中存在 |
| 离线通过 | `./tests/run.sh` 的单元/静态/边界测试通过 |
| 历史真机 | 旧版本在目标设备观察过，不能替代 0.8.8 E2E |
| 待真机 | 需要同一轮设备日志、录屏和报告对时 |
| Fail-closed | 代码主动拒绝未证明的 ABI、身份或状态，不应表述成缺陷缺口已解决 |

## 构建、测试与安装

在项目目录执行：

```sh
./tests/run.sh
git diff --check
./build.sh
```

`build.sh` 要求同级 `theos-roothide`（或 `THEOS_ROOTHIDE`）和现代 `ldid-procursus`
（或 `LDID_BINARY`）。构建目标是 `arm64e`、iOS 17.1，Theos package scheme 为
`roothide`。产品版本由 `control`/`MFVersion.h` 共同定义为 `0.8.8`；实际部署文件名以
`packages/` 中经过审计的唯一候选为准。当前 P1A observer-only 候选是
`packages/com.xcode.meiflow_0.8.8-190_iphoneos-arm64e.deb`：`798654` bytes，
SHA-256=`45313137e705ca2f66f11f6601b529300dabd672ecf1bde08b4ce2b1a626261f`。没有
`dpkg-deb` 时可以用 `ar` 和对应 `tar` 检查 control/data 成员；这只能验证包结构，不能
证明设备安装、SpringBoard 重载或业务 E2E。

设备部署不能在 Mac 本机直接运行 `dpkg`/`sbreload`，也不能以“上传成功”代替设备端核验。
唯一当前 USB 通道是同一 UDID 的 `iproxy -u <device-udid> 2222:22`，并通过
专用 SSH alias `meiflow-iphone` 使用密钥认证。每轮先复用已核实的 `2222` 监听、以
`ssh meiflow-iphone -o BatchMode=yes` 确认远端 UID 为 `0`，再上传、设备端核验、**单独**
安装、核验已安装状态、**单独**重载 SpringBoard，并用 `launchctl` 读取新 PID。

完整的可复制命令、连续性门和禁止项见 [`docs/CONSTRAINTS.md`](docs/CONSTRAINTS.md)
第 1.1–1.2 节；P1A 的场景采集顺序另见
[`Task 6`](docs/superpowers/plans/2026-08-29-p1a-versionless-capability-shadow-evidence-implementation.md#task-6-install-and-capture-190-device-shadow-evidence)。不得只凭上传成功、
`dpkg -i` 或重载完成宣称功能通过。该 canonical 流程由 Terminal B 输出可直接粘贴到
Terminal C 的证据路径 assignment，并把 `capture_started_at`、`capture_stopped_at`、最终
bytes/lines/tail/SHA 和 `sealed_at` 保留在同一 manifest。

P1A 只记录 capability shadow；它不恢复 Dock、route、publication、eligibility 或 activation。
P1B 为 **HOLD / STOP**，必须等待用户审阅 190 证据后另行授权。

## 维护规则

更新文档时按以下优先级核对：当前源码与有效配置 > 本轮真机报告/录屏 > 离线测试 >
注释与 README > 历史实验假设。任何文档若把“源码接线”写成“真机通过”，或把
`MFConversationStore`、`chatReplace`、窗外点击关闭等旧叙事写成当前事实，都应立即修正。
生产 Dock 排序只允许由 `MFQuickReplyProjectTransportDockItems` 实现；Coordinator
不得保留第二套 comparator/排序循环。当前 `MFPlatformQuickReplyRuntime` 已按
QQ/抖音/头像/未读/激活拆为同编译单元内部职责分片；`MFSmallWindowService` 已按
Router/OwnerResolution/LockRecovery/Handoff/Close/Reporting 拆为同编译单元内部职责分片。
原 `.m` 保留私有状态与组合顺序，源码护栏先展开 `.inc` 再检查；后续若升级为独立 category/
对象，仍必须逐阶段保持 selector、状态布局、调用顺序和真机基线。
跨模块的真机症状、根因和后续护栏统一汇总到
[`docs/PITFALLS.md`](docs/PITFALLS.md)；当前治理结论和迁移边界见
[`docs/ARCHITECTURE_AUDIT.md`](docs/ARCHITECTURE_AUDIT.md)。
