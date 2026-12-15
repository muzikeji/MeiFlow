# MeiFlow 业务行为（按代码核对）

核对日期：2026-11-30，基线 `1.0.4-017`。本文描述代码**实际**提供的用户能力、规则和限制。与产品预期不一致的地方在每节末尾标“偏差”，编号对应 [2026-11-25 审查](AUDIT-2026-11-25-ARCHITECTURE-REVIEW.md) §8（B39–B42）与 2026-10-21 审查 §8（B36–B38；B5–B35 的原始记录见其 §5 与 `git show ae701c7:docs/AUDIT-2026-10-19-ARCHITECTURE-REVIEW.md`）。

## 1. 适用范围

- iOS 16.0–17.x、RootHide、arm64e（1.0.2 起；每个支持的构建号都有 `compat/` 下的合同清单，差异处按方法合同分代；公开 API 的版本差异由构建目标 16.0 在编译期守卫，更高版本的调用必须在 `@available` 内并带低版本路线）。其他系统版本上所有进程分支直接退出（`MFMeiFlowCurrentOperatingSystemIsSupported`）。
- 不是独立 App，不提供消息发送接口；会话里的输入、发送由原 App 完成。
- 会话相关功能只支持三款 App：微信 `com.tencent.xin`、QQ `com.tencent.mqq`、抖音 `com.ss.iphone.ugc.Aweme`。弹幕来源另含抖音极速版 `com.ss.iphone.ugc.aweme.lite`。小窗本身对所有可启动的已安装 App 开放。
- 每个会话平台按当前登录的一个账号处理；进程内换号不会被识别。

## 2. 功能与入口

| 功能 | 用户入口 | 代码入口 |
| --- | --- | --- |
| 打开 App 小窗 | 竖屏：屏幕左右下角斜划（`EdgeGestureEnabled`）；横屏：小熊猫悬浮球（`FloatingOrbEnabled`；图标可在设置里换成 jpg / png / gif 动图，默认小熊猫；锁屏状态变化与方向未解析时会重新评估显示，454；Launcher 窗口锁竖屏、不随 UIKit 旋转，横屏摆放经显示空间转换完成，翻转时小熊猫瞬间换侧、无黑幕，458）；小窗 overlay 窗口以屏幕坐标空间建窗，与显示纵横比不符的过渡尺寸不触发重排，reflow 结果记入会话事件 `display-workspace-reflow`（459）；根视图到显示的映射变化也触发重排（460）；overlay 窗口锁竖屏不随 UIKit 旋转，横屏摆放全部经显示空间换算（461）；键盘载体窗口锁竖屏，显示变化时按显示基向量重摆外置键盘，重摆不成才收起（462/463）；全屏缩回接管画布与交接幕布窗口同样锁竖屏（464）；Launcher 快捷栏 / “更多”面板 | `MFSmallWindowLauncherController`、`MFSystemCornerPanGestureRecognizer`、`MFSmallWindowMorePanelController` |
| “更多”面板 › 功能 | 底角手势 / 小熊猫展开后的“更多” › 功能：微信、QQ、支付宝各有“扫一扫”与“收付款”（目标 App 未安装则不显示；可加入快捷栏） | `MFSmallWindowFunctionCatalog`（链接表）→ `MFSmallWindowLauncherController commitFunctionIdentifier:` → `MFNativeApplicationRouter expectFunctionOpenForTarget:`：SpringBoard 发出的这次打开（3 秒内、仅一次）先把目标 App 开成轻量小窗，再以后台、无动画方式交付链接，App 在小窗内跳到扫一扫 / 收付款页（419 起；此前微信扫一扫直接全屏）。链接为各 App 的非官方链接（2026-10-16 设备确认）：微信扫一扫 `weixin://scanqrcode/`、微信收付款 `weixin://widget/pay`、QQ 扫一扫 `mqqapi://qrcode/scan_qrcode?version=1&src_type=app`、支付宝扫一扫 / 收付款 `alipays://platformapi/startapp?saId=10000007 / 20000056`。QQ 收付款没有可用链接（`mqqapi://wallet/open` 只拉起 QQ）：420 起用 `mqq://` 在小窗打开 QQ，路由器确认交付后 SpringBoard 把发出时间写进 `com.xcode.meiflow.app-shortcut.qq.pay` 的 notify state 再发该 Darwin 通知，小窗里的 QQ 在活跃后（请求发出后最多 10 秒）执行它自己的“收付款”长按快捷操作（`MFAppShortcutPerformer`）；冷启动晚于通知开始监听时，QQ 补读 3 秒内的请求；同一请求只执行一次（421）。图标底色：微信绿、QQ 红、支付宝蓝 |
| 全屏 App 缩成 Mini | 全屏 App（竖屏或横屏）中，从底部 Home 指示条区域（两个底角之间）向左上 / 右上斜划；卡片跟手连续缩到 Mini，普通竖直上滑仍回桌面。开关 `FullscreenShrinkGestureEnabledV2`（默认开）；关闭它或关闭“启用小窗”时识别器不参与竞争，底部手势完全交给系统 | `MFFullscreenShrinkGestureRecognizer` → `MFFullscreenShrinkTakeover` → `shrinkFullscreenBundleIdentifier:toMiniAnchorSide:` |
| 轻量小窗的白条 | 下拉 = 放大为全屏；上推 = 缩成 Mini（左右取决于手指所在半屏）；双击 = 关闭（保留 App 实例）；开启 `OutsideDoubleTapCloseEnabled` 后窗外快速点两下也关闭（1.0.4-001） | `MFSmallWindowShellPresenter` 白条手势 → `Service+FullscreenHandoff` / `RoleInteraction` / `Close` |
| 通知下拉开小窗 | 在横幅上下拉（`NotificationDownSwipeEnabledV2`） | `SBNotificationBannerDestination` hook → `MFNotificationSmallWindowController` |
| 会话头像 Dock | 微信 / QQ / 抖音的轻量小窗旁 | `MFQuickSessionDockCoordinator` + `MFQuickSessionDockView` |
| 通知弹幕 | 横屏全屏 App 中自动出现；点按滚动中的文字打开对应会话的轻量小窗 | `Barrage/MFBarrageSpringBoardPipeline` → `MFBarrageController`；点按 → `MFNotificationSmallWindowController openBarrageBulletin:…` |
| 小窗内相机 | 自动 | `MFCameraAccessState` + `MFCameraDaemon` |
| 悬浮键盘 | 设置开关 `KeyboardExternalizationEnabled` | `MFKeyboardCarrierController` + `MFKeyboardClientRuntime` |
| 小窗内打开其他 App | 在小窗 App 内触发跳转 | `MFNativeApplicationRouter` |
| 诊断日志采集 | 设置页开关 | `meiflow-diagnostics` |
| 使用说明 | 设置页顶部“使用说明”行；装机后第一次打开设置页自动弹出居中翻页卡片（每个说明版本一次，关闭后记为已看） | `prefs/MFUserGuideController`（内容在 `prefs/Resources/UserGuide.plist`，8 页：欢迎、打开小窗、操作小窗、会话 Dock、通知、相机与悬浮键盘、设置项清单、排错与反馈） |

## 3. 设置项

所有设置写入 CFPreferences 域 `com.xcode.meiflow`；设置页每个偏好单元都广播 `com.xcode.meiflow/preferences.changed`。

| 键 | 设置页位置 | 默认 | 读取方 | 生效 |
| --- | --- | --- | --- | --- |
| `BarrageEnabled` | 弹幕通知 › 通知弹幕 | 开 | SpringBoard `MFBarragePreferences`；App 启动时按开关快照决定是否启动弹幕客户端（432） | 下一条通知；关闭时丢弃正在等待补发的通知；关闭后再开启，已在运行的 App 需重开 |
| `BarrageSource.<bundle>` | 弹幕通知 › 弹幕来源 ›（微信 / QQ / 抖音 / 抖音极速版） | 开 | 同上 | 下一条通知；关闭时丢弃该来源正在等待补发的通知 |
| `BarrageDisplayFormat` | 弹幕通知 › 显示内容 | `follow-system`（跟随系统：该 App 关闭“显示预览”时只显示“微信 · 新消息”）；可选 `full`、`sender-only`、`app-only`；旧值 `message-only`、`sender-message`、`app-sender-message` 仍接受 | SpringBoard `MFBarrageComposer` | 下一条发布的弹幕（含补发） |
| `BarrageHideWhenCaptured` | 弹幕通知 › 录屏 / 投屏时隐藏内容 | 开（`UIScreen.isCaptured` 时只显示“App · 新消息”，开始录屏时清掉屏上内容） | App `MFBarrageController` | 立即 |
| `BarrageTapOpenEnabled` | 弹幕通知 › 点按弹幕打开会话 | 开（关闭后覆盖层不拦截任何触摸，SpringBoard 也忽略在途的点按请求） | App `MFBarrageController`（随事件下发）；SpringBoard `MFBarrageSpringBoardPipeline` | 下一条弹幕 |
| `BarrageLaneCount` | 弹幕样式 › 轨道数 | 1（1–3） | App `MFBarrageController` | 下一条通知 |
| `BarrageHeightPercent` | 弹幕样式 › 高度（%） | 16（5–70） | 同上 | 下一条通知 |
| `BarrageMaximumCharacters` | 弹幕样式 › 单条最多字符（2026-10-22 起，B19） | 80（20–160） | SpringBoard 合成时按可见字符截断一次；配置随事件下发 | 下一条发布的弹幕（含补发） |
| `BarrageMaximumWidthRatio` | 弹幕样式 › 最大宽度（2026-10-22 起，B19；页面给 窄 0.40 / 中 0.50 / 默认 0.68 / 宽 0.80） | 0.68（夹在 0.35–0.80） | App `MFBarrageController`（标签宽度上限 = 屏宽 × 比例） | 下一条通知 |
| `BarrageSpeedMode` | 弹幕样式 › 滚动速度 | `normal`（`very-slow` 70 / `slow` 95 / `normal` 120 / `fast` 155 / `very-fast` 195 pt/s） | 同上 | 下一条通知 |
| `BarrageColorMode` | 弹幕样式 › 内容颜色 | `white`（`white` / `rainbow`） | 同上 | 下一条通知 |
| `DiagnosticsVerboseLogging` | 诊断日志 › 详细诊断日志 | 关（逐帧轨迹与证据日志只在开启时输出；决策级日志不受影响） | SpringBoard / 设置：`Runtime/MFVerboseLogging.h`（缓存，`preferences.changed` 时重读）；其他 App：SpringBoard 发布的 App 开关快照（431） | 日志立即；App 内取证 hook 在 App 重开后 |
| `SmallWindowEnabled` | 小窗 › 启用小窗 | 开 | SmallWindowService、Launcher、通知开窗、全屏缩小识别器 | 立即；关闭时关掉全部小窗 |
| `FloatingOrbEnabled` | 小窗 › 横屏图标显示配置 › 显示横屏图标 | 开 | Launcher | 立即 |
| （按钮）更换图标 / 恢复默认小熊猫 | 小窗 › 横屏图标显示配置 | 小熊猫 | Launcher 悬浮球图片（`MFLauncherOrbImageStore`） | 立即（Darwin `com.xcode.meiflow.launcher-orb-image.changed`） |
| `EdgeGestureEnabled` | 小窗 › 竖屏左右下角入口 | 开 | Launcher | 立即 |
| `FullscreenShrinkGestureEnabledV2` | 小窗 › 全屏斜划缩成迷你 | 开 | Launcher `eligibleFullscreenShrinkBundleIdentifier`（触点按下时读取） | 下一次手势 |
| `NotificationDownSwipeEnabledV2` | 小窗 › 通知下拉打开对应 App 小窗 | 开 | `MFNotificationSmallWindowController` | 立即 |
| `OutsideDoubleTapCloseEnabled` | 小窗 › 双击窗外关闭小窗 | 关 | ShellPresenter（建轻量窗系统输入 owner 的目标时读取，处理窗外单击时再读） | 下一次触摸 |
| `KeyboardExternalizationEnabled` | 小窗 › 悬浮键盘 | 关 | `Service+Reporting reconcileKeyboardExternalizationStateForReason:`；App 内 3 个键盘 hook 只在开启时安装（432） | 立即（开启时已在运行的 App 当场补装 hook；关闭后已装的 hook 不起作用） |
| `SmallWindowAppCatalog` | Launcher 快捷栏编辑（不在设置页） | 空（最多 5 项） | `MFSmallWindowAppCatalog` | 立即 |
| `UserGuideSeenVersion` | 无界面：关闭使用说明卡片时写入该版说明的内容版本号 | 未写（= 下次打开设置页自动弹出） | 设置 App `MFRootListController` | 下次打开设置页；说明内容版本升高时再自动弹一次 |
| `SmallWindowGeometry.Global.*` | 拖动 / 缩放小窗时写入 | 默认计划 | ShellPresenter | 下次布局 |

设置页根页：顶部一行“使用说明”（1.0.3 起），其后六组：弹幕通知、小窗、头像 Dock（会话黑名单 ›）、恢复与重置（恢复横屏默认横向位置、重置所有设置）、诊断日志（采集开关、报告、状态、详细诊断日志）、版本脚注。

偏差：B40（2026-11-25 审查；1.0.4-015 已修复：下发给 App 的点按开关改为“点按开关开且小窗开”）——修复前，关闭“启用小窗”而保留 `BarrageTapOpenEnabled` 时，弹幕文字仍拦截点按、却不打开任何东西：随事件下发给 App 的 `BarrageTapOpenEnabled` 不看 `SmallWindowEnabled`，SpringBoard 收到点按后因小窗关闭直接忽略。B19 的两个键 2026-10-22 起在弹幕样式页“长度”组可调，范围就是两端的夹紧范围。


## 4. 小窗

### 4.1 角色与数量

| 角色 | 全局上限 | 说明 |
| --- | ---: | --- |
| Lightweight（轻量） | 1 | 可交互的主小窗，显示 Dock、白条、缩放角 |
| Mini | 1 | 缩小悬浮；由独立的系统级输入 owner 接管触摸，内容区不可直接操作，点按即恢复（386 起首击生效、不会传给 App） |
| EdgeHidden（贴边） | 1 | 隐藏在屏幕边缘，点按 / 拖出恢复 |
| WorkspaceFull retained | 不占槽位 | 小窗已放大为系统全屏，记录保留以便再缩回 |

每个 bundle 只有一条记录；同一 App 不能同时开两个小窗；多 Scene 并存不支持。

### 4.2 打开规则

- 目标 App 已在某个角色里：聚焦或恢复它，不新建。
- 已有轻量窗口时打开另一个 App：旧轻量降为 Mini（若已有 Mini，旧 Mini 退出，退出时震动一次；2026-10-22 起，B21），新 App 成为轻量。Registry 先给出计划，视图过渡完成后一次性提交。
- 全屏缩小的目标角色恒为 Mini；只在 Mini 槽位已占用时退休旧 Mini。
- 系统忙（全局过渡、待处理队列、场景销毁清理）时请求排队；Launcher 意图最长保留 10 秒。
- 路线由代码自动选择：已有后台 Scene 直接恢复；没有 Scene 时冷启动并显示系统启动占位；目标正是当前全屏 App 时做“全屏 → 浮窗”交接；方向与当前画布不同时走 bootstrap 交接。
- 成功的判定：准确的 Scene 已挂载，App 上报的前台样本证明内容已按目标方向布局，然后才提交角色。只有“直接恢复后台 Scene”与“冷启动且 App 只声明单一方向”两条路线要求这份上报；全屏 → 浮窗交接不要求。
- 没有上报时（2026-11-30）：被关闭插件注入的 App 里没有魅流的 App 端，永远不会上报（1.0.4-016 及以前设置也不运行 App 端）。此时只要宿主尺寸已是目标方向、App 的画面已经在宿主里，先等 1 秒看它是否上报，没有就按画面就绪放行。App 一旦上报，就以上报为准；宿主方向不对时仍必须等上报。此前这类 App 从入口打开会等满 12 秒后放弃，小窗始终不出现，期间其他入口点按只排队。

### 4.3 全屏与浮窗的交接

- 全屏 → Mini：手势开始时先让 App 收起键盘；斜划越过判定后，系统卡片被替身冻结在手指下，整段过程是一张连续卡片；松手后卡片按手指速度滑向 Mini，live 窗口首帧接手。系统 Home 手势已在进行时由 SpringBoard 自己完成回桌面动画。落位后把接管用的单层 presenter 换成标准 presenter：替换期间 Scene 保持前台（442 起；此前复用保活关闭，App 会经历一次后台 / 前台），不再用冻结快照遮挡、旧宿主在壳插入新宿主的同一事务里换掉（446 起，实验：此前替身 + 隐藏宿主让相机预览在第一次角色动画后静止，B26），之后键盘与 Dock 和普通打开的小窗一致；替换失败则关闭该小窗。
- 轻量 → 全屏：先放大 live 内容再交给系统；系统接管期间用 App 静态画面短暂盖住，避免黑帧和状态栏闪现。成功后小窗资源释放、Scene 身份保留。已知残余：激活后 SpringBoard 约 0.5 秒才收起状态栏与 Dock，属系统行为，不处理（2026-10-15 封存）。

### 4.4 关闭、锁屏与 Switcher

- 横屏宿主 App 回桌面：显示一转竖屏、前台已不是宿主（桌面或别的 App）时，本次挂载处于或曾处于横屏工作区的小窗立刻保活关闭（453：在卡片飞向桌面时就消失），不会变成桌面上的竖屏轻量小窗；锁屏、路由器过渡中不关，游戏自己转竖屏不关（451 提出、452 粘性标记、453 提前到显示转竖屏，用户决定）。
- 普通关闭：先撤下显示与输入，再按保留策略把 App 送回后台或保留实例；轻量的入口是白条双击；轻量窗外单击由系统输入 owner 接管（不传给下层 App）并把窗缩成迷你；开启“双击窗外关闭小窗”后，窗外 0.4 秒内、相距 ≤18 pt 的两下轻点改为保活关闭，窗外单击缩成迷你延后 0.4 秒执行（第二下到来即取消），迷你 / 贴边窗不受影响（1.0.4-001）；Mini 停在顶部位置时上滑（≥52 pt 或 ≥420 pt/s）关闭，向屏幕外侧拖动则贴边隐藏，拖过屏幕中线换边；窗外触摸穿透给下层，不关闭小窗。
- 锁屏：冻结当前小窗视觉并记录 Scene / handle / 进程“见证”，解锁后核对一致才恢复（已知约 200 ms 解锁过渡闪烁）。
- App Switcher：语义上确实进入 Switcher 时，所有 MeiFlow 表层让位；普通 App 切换不会误隐藏。

### 4.5 位置与尺寸

- 位置、缩放保存在 `SmallWindowGeometry.Global.*`（旧版本按 bundle 保存的键仍可读取作为回退）。每种形态一个位置，与 App 无关：轻量窗一个位置与大小；迷你窗一个位置（左右 + 高度），拖动迷你窗、带方向的缩窗手势或把迷你窗推到贴边时更新；任何 App 变成迷你窗（从轻量缩小、或从贴边恢复）都落在当时存着的这个位置，而不是它自己上次做迷你窗时的位置；贴边胶囊出现在迷你窗被推出屏幕的那一侧、那个高度。窗口只保存自己当前形态的位置：轻量窗不改迷你位置，迷你窗不改轻量位置，贴边窗关闭时什么都不写（1.0.4-013；此前每个窗口记着自己的迷你位置并在每次保存时把全部数值写回，位置实际跟着 App 走）。横屏显示时迷你窗入场固定在顶部（沿用）；竖屏 / 横屏内容、横屏工作区各有自己的一组键（沿用）。
- 轻量缩放下限 0.70；Mini 标准缩放 0.34，竖屏显示横屏原生 App 的 Mini 为 0.45。横屏工作区的缩放上限是工作区槽位（显示区减 5 pt 边距，默认满高、顶部 5 pt），不是安全区（451，审查 B31；此前按安全区封顶成 0.945 并被持久化，452 起没有 `ScaleRevision` 的存储缩放一次性恢复默认）。
- “恢复横屏默认横向位置”只删除横屏工作区两种内容方向的横向位置键，保留大小、纵向、Mini 和竖屏设置。设置页只写请求，由 SpringBoard 执行：没有浮动小窗时立即删除；有轻量 / 迷你 / 贴边小窗时记为待执行，全部关闭后再删除（打开中的窗口关闭时会写回自己的位置，所以必须等它们关闭）。设置页显示桌面的结果：已恢复 / 将在关闭小窗后恢复 / 桌面没有回应；待执行的请求在 SpringBoard 重启后继续（411 起，审查 B7）。


## 5. 会话 Dock

- **显示条件**：只在微信 / QQ / 抖音的**轻量**小窗旁显示；Mini、贴边、全屏过渡、冻结或横屏 Launcher 展开时隐藏。Dock 快照在小窗落位之后才应用。
- **内容来源**：App 进程内读取原生会话列表与头像，经平台端口发布到 SpringBoard。微信的 Dock 与微信消息列表一致：隐藏的、折叠进“折叠的聊天”的、折叠进“服务号”盒子的会话都不显示，盒子本身那一行与列表里其余各行（含服务通知、微信团队等）照常显示（设备校准 2026-11-19：会话管理器报告 284 条，消息列表 216 条，差的 68 条全部是盒子里的服务号）。三平台都用 live-v2（假名 + revision，只在 SpringBoard 内存中，不落盘；抖音 425 起，此前用 records 协议并由 SpringBoard 明文落盘，该协议 429 删除）。Dock 只在该 App 的轻量小窗中出现，此时 App 正在运行并会重新发布，所以 SpringBoard 重启后不需要任何持久化。抖音自己先只加载约 20 个会话：426 起抖音进程把上次的会话清单（两个 ID、跳转类型、昵称、头像、未读）存在抖音自己的容器里（`MeiFlowQuickReplyIdentity/douyin-inventory-v1.plist`，0600、不进备份、绑定假名密钥、“重置所有设置”删除，从不发给 SpringBoard），冷启动时先发布这份清单，Dock 立即完整、头像可点；之后抖音每加载一页就合并进来（读不懂的单个会话跳过，不再整份放弃），只有抖音报告列表已全部加载时才移除已不存在的会话。
- **与列表的对应（设备核对 2026-11-20，只取计数）**：抖音消息列表 152 行，其中 148 行是真实会话（133 单聊 + 15 群聊），Dock 全部收录；另外 4 行不是会话（系统 / 官方入口类，没有会话 ID），不进 Dock。QQ 消息列表 81 行全部显示，Dock 收录单聊、群聊 68 行和“我的电脑”（chatType 8）共 69 行；频道类 6 行（chatType 16）、服务号类 3 行（103）、临时会话（100）、游戏消息盒（116）、关联账号（131）各 1 行共 12 行不收录：它们各自的打开入口没有验证过（PITFALLS 3.7 不允许用选中列表行代替），用户决定暂不做。Dock 的成员只来自列表自己的行，不会出现列表没有而 Dock 有的会话。
- **QQ“我的电脑”**（1.0.4-014，设备取证 2026-11-20，QQ 9.3.86）：没有 QQ 号（列表行的号码是 0），用它固定的 UID 做身份；列表数据里没有名称和头像，名称用“我的电脑”，头像用 QQ 安装包自带的图标文件 `resource/Default/friendlist/conversation_PC_avatar@2x.png`（1.0.4-016，即列表里的蓝底白色显示器；014–015 是本地自绘），文件不存在时显示占位。点头像走 QQ 自己的入口 `[[FADataLineTransferMgr initWithUid:] pushDatalineAIO]`：已打开别的聊天时先回到列表再打开，栈不叠加；它开在用户当前所在的 Tab 上、不切 Tab，所以消息 Tab 不在前台时点它会被拒绝（不做任何切换）。打开后的页面是普通聊天页的子类，蓝圈与确认回执按“类型 8 + UID”匹配。不为它声明通知路由。
- **没有头像的会话**：App 还拿不到头像的会话（抖音：合成头像只存在于可见列表单元格里的群聊，设备上 15 个群里有 4 个）照样占一个 Dock 槽位，显示灰底加名称首字的占位头像，真实头像到了再替换（1.0.4-014；此前 SpringBoard 把没有头像的成员整个不显示）。
- **头像更新**：抖音会话记住自己头像对应的图片（App 给出的第一个头像地址的文件名，随 `douyin-inventory-v1.plist` 保存）；列表给出另一张图片时后台加载，加载期间保留旧头像，成功后替换，失败则保留旧头像且不再重复尝试同一张图片（1.0.4-014；此前头像一旦取到就不再更新，冷启动还会从缓存恢复旧头像）。QQ 每次清单都重新读取头像文件。
- **排序**：先去掉黑名单 → 最多 1 个固定项置顶 → 其余保持 App 原生顺序并去重；未读不参与排序，点击次数不记录（429 起）。竖屏可见 5 个，可横向滚动；横屏竖排在 Launcher 栏上，槽位不小于 44 pt、最多 8 个（450 起，此前按栏宽算为 7 个），可纵向滚动。
- **点击**：发命令让原 App 导航到该会话，等待 App ACK；SpringBoard 只负责小窗与命令，不代发消息。
- **手势**：长按头像 3 秒 = 固定到首位（替换已有固定项），再次长按取消；向 Dock 外侧拖动头像并确认 = 加入黑名单；确认弹窗跟随屏幕方向（2026-12-15，此前横屏下弹窗是竖着的）。
- **黑名单管理**：设置 › 会话黑名单，按平台列出，可单独或全部恢复；按各 App 自持假名密钥（keyID）绑定，换账号不串用；抖音 425 起同样按假名（此前按 opaque handle，旧条目清空不迁移；429 起 SpringBoard 启动时删除这些旧键）。被隐藏会话的名字与头像经 SpringBoard 会话端口实时取得，App 未运行时显示“会话资料未就绪”；头像一律裁成圆形，与 Dock 一致（449 起，此前圆角方形会露出 QQ / 抖音快照的黑角，B30）。
- **未读**：以 App 自己报告的为准（App 内未读事件 → 清单或未读增量）。SpringBoard 收到该 App 的新通知时，先给匹配到的会话打一个待确认的标记，绿圈立即出现；之后 App 报告该会话未读，它就成为 App 的未读，由 App 的下一次报告清除；用户从 Dock 点进该会话或 App 进程换代时标记清除；App 在 10 秒内没有确认，标记撤回到 App 最后报告的状态（2026-11-30，三平台相同；此前没人确认的标记一直留到用户从 Dock 点进该会话）。小窗里正开着的会话收到通知不打标记。头像外圈三选一：固定的只显示彩虹圈（有未读也不显示绿圈）；当前打开的会话显示蓝圈；其余有未读的显示绿圈。打开一个有未读的会话时立即变蓝，不等未读清零（三平台共用同一个 Dock 视图）。
- **同步状态**：新的 App 进程代际完成重绑前，Dock 保留旧头像但不可点。微信冷启动时首次会话清单在微信成为前台（did-become-active）后才枚举（438 起，此前是进程启动后 0.35 秒），Dock 因此在小窗落位后、而不是启动过程中出现。

已解决：`activationCount`（B6）与抖音明文 Store（B3）在 429 全链路删除；设备上 429 前留下的 `MeiFlowQuickReplySpringBoard/` 目录与按句柄的固定 / 黑名单键由 SpringBoard 启动时删除。

425–429 抖音黑名单页取不到名字和头像（预览客户端缺抖音端口、profile 不允许设置 App），430 修复（B16）。

产品决定（2026-10-19 确认）：固定会话 = 长按头像 3 秒（B20）。B21（2026-10-22 用户裁决）：已有轻量 + Mini 时再打开第三个 App，旧 Mini 退出时震动一次（中等力度 `UIImpactFeedbackGenerator`，在 Router 关掉旧 Mini 之前），不给横幅、不给找回槽位；全屏缩小顶掉已有 Mini 走同一处，同样震动一次。

偏差（2026-11-25 审查）：B39（1.0.4-015 已修复：SpringBoard 没有该平台的 Dock 宿主时不建图，三个 App 也不再为列表 / 未读事件枚举与发布，宿主挂上后补发一次。2026-11-30 收窄为只在 App 处于前台、没有宿主时（即全屏使用时）暂缓：App 在后台时随事件发布，前台期间暂缓的内容在它退到后台时补发，所以 Dock 出现时显示的是 App 最近一次知道的状态；只有从全屏直接缩成小窗时（App 没有退到过后台）仍是先显示上一次发布的内容，随后刷新一次。收窄的原因见 PITFALLS 7.36：没有宿主就不发布，通知打的未读标记等不到 App 的确认）——修复前，Dock 只在轻量小窗旁出现，但三个 App 里的会话清单 hook、枚举与整份发布不看“启用小窗”，也不看当前有没有小窗在用：微信全屏使用时每条新消息（180 ms 合并后）都触发一次全量枚举与整份发布（连头像），SpringBoard 一侧微信的 Dock 协调器开机即启动，没有宿主时也为每个快照的每个头像建图（QQ / 抖音的协调器在第一次挂到小窗时才启动）。B42（1.0.4-015 已改为“把头像往 Dock 外侧拖动并确认可隐藏会话”）——设置页“头像 Dock”分组原写“向下滑动并确认可隐藏会话”，横屏竖排 Dock 的隐藏方向是横向。

## 6. 通知下拉开小窗

1. 只响应横幅上的下拉手势，且要求：小窗开关、下拉开关均开启，设备已解锁；同一条通知 1 秒内只受理一次（失败后可立即重试）。
2. 三平台都从通知对象中取出身份候选，生成一次性身份挑战（30 秒，覆盖冷启动的微信约 7 秒才提交窗口、库存更晚就绪的情况），由 App 在自己的清单中匹配。微信 / QQ 的候选来自通知扩展写入的身份信封（微信没有信封时退回通用字段）；抖音的候选来自通知 thread 及其 19 位短 ID 窗口与通用字段（下拉的横幅读通知请求的 `threadIdentifier`，点按弹幕与后台通知保留的系统通知 `BBBulletin` 读 `threadID`），抖音进程用会话的短 ID 匹配（425 起；此前 SpringBoard 用明文身份直接比对）。三处共用 `MFNotificationConversationLookup`；其他 App：只打开 App 小窗。认会话必须唯一精确匹配（不放宽）。App 回答“未找到”或“未就绪”（正处在两次清单发布之间），以及匹配到的会话 SpringBoard 尚未收到时，都等下一次清单版本再重发同一查询（每秒最多 8 次，命令有效期内），不判失败（414 起）。
3. 受理后吞掉系统的下拉动作：下拉本来会把横幅展开成系统快捷回复，MeiFlow 拒绝这次展开（不展开、不执行通知动作），横幅因此弹回原位并重新计时，约 1.5 秒才走。416 起在下一轮主循环（手指仍拖着横幅时等松手，最多 1 秒）由横幅位收起这条横幅：`_dismissPresentedBannerAnimated:YES reason:… forceIfSticky:YES`，只收被下拉的那一条（当前呈现的请求与被下拉的通知一致），签名完全吻合才调用。拿不到该接口时依次退回 BannerKit 撤销与 `withdrawNotificationRequest:`（413 / 415 的做法，设备上对已显示的横幅无效）。打开对应 App 的轻量小窗；小窗提交后再让 App 导航到具体会话（激活 TTL 6 秒，最多重试 48 次、间隔 0.25 秒）。
4. 到达确认（三家同一规则，414 起）：目标会话的聊天页在屏幕上、位于所在导航栈顶层且上面没有盖别的页面，即算到达；3 秒内每 0.1 秒检查一次。App 场景尚未就绪时先等待（最多 1.5 秒）再判断；目标会话本来就开着时直接算到达。微信的栈结构不符合“正好多一层”时仍算到达，只是不保留返回上下文；过时的返回上下文直接丢弃。清单发布进行中时，App 保留上一版句柄映射，并按 SpringBoard 下发的句柄 → 记录对照找会话。
5. 只有认不出会话（身份不可用、过期、零 / 多匹配）或跳转根本没执行时，小窗内提示“已打开应用，暂未定位到会话。请重新打开这条消息重试。”（下拉与弹幕共用，423 前写“请重新下拉通知重试”）。提示放在 App 内容卡片上居中：横屏显示竖屏 App 时拖动条在卡片右侧，外壳比卡片宽，423 前按外壳居中而偏右；原生跳转已执行但未在期限内确认（`settle-failed` / `settle-timeout`）只记日志、不提示。

微信 / QQ 的通知扩展在收到推送时，用主 App 镜像到 App Group 的密钥副本给通知内容追加身份信封（`userInfo` 里的版本、keyID 与 32 字节假名；扩展对 App Group 只读），SpringBoard 把信封里的假名做成一次性挑战的令牌，App 在自己的清单里匹配；SpringBoard 不读取聊天内容。微信在后台运行时，新消息走它自己的连接，由微信进程发本地通知，不经过通知扩展；412 起微信主进程在添加本地通知请求时追加同一信封（`userInfo["u"]` 的假名，`MFWeChatLocalNotificationIdentityProducer`），没有 `u` 时原样添加并记录键名。此前这类通知只能退回通用字段令牌，微信匹配不到会话，表现为“已打开应用，暂未定位到会话”。

产品决定（2026-10-19 确认，B18）：下拉开窗对**所有** App 的横幅生效（入口只检查触发类型、两个开关与解锁，不看 App），受理后系统的“下拉展开 / 快捷回复”对该 App 不再出现；非三平台 App 打开普通小窗，只有微信 / QQ / 抖音进入对应会话。

后台通知未读：三平台只在该 App 本次 SpringBoard 会话中已连接过（已完成 hello）时登记挑战并排队未读解析；从未连接的 App 直接跳过，它启动后由自己的会话清单带出未读（408 起）。解析到的会话得到的是待 App 确认的标记，规则见 §5“未读”（2026-11-30）。下拉或点按弹幕时会为同一条通知重新遍历并登记一个新的一次性挑战：挑战在查询入队时即被删除（一次性，CONSTRAINTS §5），发布时登记的挑战通常已被未读查询用掉；复用它需要放宽一次性或在 SpringBoard 保留原始身份材料，2026-10-15 评估后不做。

## 7. 通知弹幕

- **来源**：微信、QQ、抖音、抖音极速版（`Barrage/MFAppRegistry.m`）；总开关或该来源关闭时不发布；只进通知中心（`destinations == 2`）的和插件加载前发布的通知不显示。
- **显示位置**：当前前台 App 自己窗口上方的覆盖层，只在 SpringBoard 判定为系统全屏、横屏、非小窗、非过渡时绘制；资格撤销时立即清空。竖屏 App 不显示（产品决定）。
- **文本**：SpringBoard 按 `BarrageDisplayFormat` 与该 App 的“显示预览”（`BBServer _sectionInfoForSectionID:effective:` → `showsMessagePreview`，不可读时视为允许）合成一行，默认“App 名 · 发送者：内容”。默认保留最多 80 个可见字符，超出才追加省略号；组合表情算一个字符。另附不含发送者和正文的一行供录屏时使用。标题与正文不作为独立字段经 IPC 下发。
- **洪峰合并**（`MFBarrageCoalescer`）：同一 App 同一发送者（通知标题；群聊即群名）2.5 秒内只发布第一条，其余吸收；窗口结束补发“App 名 · 发送者 · N 条新消息”（仅吸收一条时显示该条）。同一 App 2.5 秒内已发布 4 条后，新的发送者并入 App 级汇总。合并状态（发送者名、最后发布时间、待发通知）只在 SpringBoard 内存里，发送者最后一次发布 60 秒后由定时清扫释放（最迟约 2 分钟）。
- **补发**：单条与多条都按补发时的显示格式、字数上限合成。总开关或某来源一关闭（SpringBoard 重读偏好时），对应范围内等待补发的通知即被丢弃，等待期间关闭再开启也不会补发关闭前收到的通知；补发时仍再查一次开关。在“跟随系统”模式，待发通知中有一条不允许预览，或该 App 最近一次读到的预览许可是不允许，就只显示应用名和新消息提示。将要显示内容的补发，先回到通知服务发布该通知时所在的队列，重读该 App 的“显示预览”；已关闭就只显示应用名和新消息提示。0.5 秒内没有读到时，沿用收到通知时的许可。
- **队列**（App）：最多 40 条排队、24 条同时滚动（3 轨 × 8）；到达后最多再等 3 秒，没有宿主窗口时保留 3 秒；128 个事件 id 去重。
- **事件标识**：普通通知沿用系统 `bulletinID`；缺失时给通知对象分配标识，重复发布同一对象时复用。每条补发独立分配标识；同一 App 同一毫秒的不同弹幕不再因时间相同而互相覆盖。
- **点按**：覆盖层只在滚动中的文字上响应点按（按呈现层位置判定），其余触摸原样到达 App。App 只上报事件 id、来源与自身 bundle；SpringBoard 校验载荷大小（≤2 KB）、时效（10 秒）与该 bundle 的弹幕资格后，取回为该弹幕保留的通知（最多 64 条、120 秒，只在内存；到期由定时器释放，不等下一条弹幕），按与通知下拉相同的一次性身份挑战打开所属 App 的轻量小窗并定位会话（微信 / QQ / 抖音；App 级汇总的计数行只打开 App，只吸收一条而显示该条原文时仍定位该会话），请求来源记为 `barrage`，系统通知动作不执行。要求设备已解锁、小窗开关与 `BarrageTapOpenEnabled` 开启（406 起，审查 B14）；关闭后所有触摸都交给当前 App。

偏差：拉取方只能自报 bundle，SpringBoard 以前台资格为准，无法核验调用进程身份（B17，维持）。B41（2026-11-25 审查；1.0.4-015 已修复：前台 App 没有弹幕资格时事件不进缓冲、不发 Darwin 通知，合并与合成照常）——修复前，没有任何 App 具备弹幕资格时（桌面、竖屏 App、小窗内），四个来源的每条通知仍走完读取预览许可、合并、合成、保留、发布的整条管线，前台 App 拉取后得到“不可显示”。B40 见 §3。

## 8. 相机

处于轻量或 Mini（以及打开过程中 30 秒内）的小窗 App，在设备解锁、小窗开关开启、Switcher 未遮挡时，可以在“非前台”状态下继续使用相机。贴边隐藏和全屏保留状态不在名单内；但全屏保留的 App 在它缩回小窗的打开事务进行中（30 秒内）按“打开中”授权（448，审查 B26）：mediaserverd 在 App 离开全屏布局那一刻、浮窗提交之前就询问后台相机权限，空名单会让它停掉相机会话且此后不再重评。最多同时 3 个 bundle。

没有小窗时（SpringBoard 发布的名单为空或功能关闭），`mediaserverd` 只读一个 notify 状态值就交还系统原判断，不再向 SpringBoard 发请求；有小窗时仍每次实时询问，SpringBoard 不在则不授权（407 起，审查 B1）。437 起：实时询问没有回复（SpringBoard 主线程停顿超过 0.1 秒）时，只要 notify 提示里的名单代数仍等于上一次成功回复的代数、且那个 SpringBoard 进程仍存在，就沿用上一次的授权；名单一变（新代数或 0）、提示不可读、SpringBoard 消失，立即回到原判断（审查 B23）。

## 9. 悬浮键盘

对所有能开小窗的 App 生效，包括设置（2026-11-30；此前设置进程不启动魅流的 App 端，它的小窗里键盘不悬浮）。开启后，只对处于稳定轻量状态、Scene 已就绪、无过渡的小窗生效：键盘从小窗缩放中剥离，以物理屏幕尺寸显示在同一 Scene 的独立窗口里；拖动小窗会先收起键盘。过渡期间（开关别的窗、全屏往返）键盘先回到小窗内，过渡结束、目标重新发布后 App 补发当前键盘 frame，键盘再次外置（444，B28）。关闭时 App 使用原生键盘行为。外置键盘四角为圆角；输入框带附属栏（如抖音评论框的表情栏）时，附属栏仍画在小窗里，键盘自己的上边两角同样是圆角（做法是给整个输入集合加一个从附属栏下沿开始、上边圆角、下边不封口的遮罩，不裁剪键盘自己的视图；1.0.4-012 裁了键盘视图，把键盘底部裁掉了，1.0.4-013 改正，未上机）。外置键盘的位置竖屏、横屏各存一组（`KeyboardCarrierGeometry.Global.*` / `.Landscape.*`），与 App 无关；纵向按键盘下沿定位（`BottomYRatio`，1.0.4-013），所以带附属栏的键盘（输入集合更高、顶部是透明带）与不带的落在同一高度，键盘高度变化时下沿不动；旧版本存的中心位置在第一次显示键盘时换算成下沿。Apple 的 UI 服务进程不装 Scene / 键盘客户端（444，B27）。
载体窗口锁竖屏、不随 UIKit 旋转；显示方向或显示 bounds 变化（横屏 180° 翻转、竖屏小窗切到横屏 App）时载体按新的显示基向量重摆已外置的键盘，用户可继续输入；只有重摆不能进行时才自动收起（App 侧收键盘命令），由用户再点输入框唤起（462 收起规则，463 退为兜底）。

## 10. 小窗内打开其他 App

小窗里的 App 发起打开另一 App（分享、跳转、URL）时，`MFNativeApplicationRouter` 拦截系统的应用切换请求：来源是可见浮窗（或可识别的浮窗候选）且宿主接受时，目标也在浮窗中打开，并记录“来源 → 目标”关系，目标 App 返回来源时按原角色恢复；其他情况原样交给系统。

## 11. 重置

“重置所有设置”（需确认）：清空偏好域，删除 `com.xcode.meiflow.*.plist`、QuickReply 身份 / 诊断 / SpringBoard 存储目录、各 App 容器里的 MeiFlow 文件和 App Group 身份信封，重载桌面；微信、QQ、抖音收到通知后清理自身 defaults 并立即退出进程。部分失败会在设置页提示，可再次重置。

小熊猫显示裁决记录 `com.xcode.meiflow.launcher-visibility.plist`（最近 120 条，454 起）随 `com.xcode.meiflow.*.plist` 一起清理。诊断服务的报告目录 `/var/mobile/Library/Logs/MeiFlowDiagnostics`（root 所有、0700）不在清理范围，确认文案与分组说明都写明这一点，报告可在“诊断日志报告”中单独删除；文案也写明正在运行的三款 App 会被立即结束（405 起，审查 B2）。

## 12. 诊断日志

- 开关打开后，`meiflow-diagnostics` 通过 LoggingSupport 采集**全部进程**的统一日志与 MeiFlow 事件，离开设置页不停止；关闭时排空尾部并归档。
- 报告列表、导出（分块读取后在设置侧生成 ZIP64）、删除都在设置页完成。
- 无时长 / 字节 / 数量配额，不自动删除，不自动上传，不录屏录音。原始日志可能包含其他 App 的个人信息，分享前需要用户自行检查。
- 服务以 root 按需启动（launchd `MachServices` 持有端口），未采集且 60 秒无请求即退出；采集超过 2 小时或 1 GB 时设置页提醒并可一键停止，仍不设配额（2026-10-22 审查 B5，未上机）。
- 开发期取证只在“详细诊断日志”打开时运行（431 起；此前常开，B15）：第三方 App 内的相机 start/stop 与 openURL hook、12 种生命周期 / 相机通知的窗口快照与 IPC 消息 6 脉冲（改开关后 App 需重开），SpringBoard 的私有类清单 `com.xcode.meiflow.presentation-abi.plist`（关闭时删除）、方向与启动布局取证。

偏差：无（B5 的提醒与按需启动已于 2026-10-22 改在工作树，待上机验收）。

## 13. 本地数据与隐私

| 数据 | 存放 | 含个人信息 |
| --- | --- | --- |
| 设置、小窗位置、快捷栏 | CFPreferences `com.xcode.meiflow` | 否 |
| 三平台 Dock 偏好 | 假名偏好（按 keyID） | 仅假名。各 App 自持假名密钥：三平台都在容器内 `MeiFlowQuickReplyIdentity/{qq,douyin,wechat}-pseudonym-material-v1.bin`（0600、排除备份）；微信另在自身 standard defaults 留同一条记录：微信自己的存储清理会清空容器里的密钥目录（设备 2026-11-19），文件不在时先从 defaults 那份、再从 App Group 里的通知身份镜像恢复同一把密钥，三处都没有才新建；“重置所有设置”三处一并删除。代价是密钥重新随 App 数据进备份（撤回审查 B22 的迁出，用户决定 2026-11-19） |
| 抖音会话缓存（SpringBoard） | 无。429 前的 `MeiFlowQuickReplySpringBoard/sessions-douyin-v1.plist` 由 SpringBoard 启动时删除 | — |
| 抖音会话清单（抖音容器内） | 抖音容器 `Library/Application Support/MeiFlowQuickReplyIdentity/douyin-inventory-v1.plist` | 是：会话 ID、昵称、头像、未读，只在抖音进程内读写（426 起）；“重置所有设置”删除 |
| 通知身份密钥副本 | QQ / 微信 App Group `meiflow-{qq,wechat}-notification-identity-v1.bin`（主 App 写，通知扩展只读） | 假名密钥，不含聊天内容 |
| 通知身份信封 | 通知内容的 `userInfo`（版本、keyID、32 字节假名），随该条通知存在 | 仅假名 |
| 小窗操作报告 | `com.xcode.meiflow.production-*.plist` | bundle id 与状态，无聊天内容 |
| 诊断报告 | `Logs/MeiFlowDiagnostics` | 可能含任意进程日志 |
| 私有类清单 | `/var/mobile/Library/Preferences/com.xcode.meiflow.presentation-abi.plist`（详细诊断日志打开时每次 SpringBoard 启动写） | 否 |
| App 生命周期诊断 | 只进系统日志（窗口类名、尺寸、场景状态） | 否；不含页面内容 |
| 弹幕 | 不落盘；跨进程只传合成后的一行 | 视显示格式而定 |
| 横屏悬浮球自定义图标 | `/var/mobile/Library/Preferences/com.xcode.meiflow.launcher-orb.{png,gif}`（设置页选图后缩到 174 px；静态图存 png，gif 保留动画、最多 48 帧；“重置所有设置”会删除） | 用户自选图片 |
