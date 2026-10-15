# MeiFlow 业务行为（按代码核对）

核对日期：2026-10-12。本文描述代码**实际**提供的用户能力、规则和限制。与产品预期不一致的地方在每节末尾标“偏差”，详细分析见 [2026-10-12 审查](AUDIT-2026-10-12-CODE-REVIEW.md) §7。

## 1. 适用范围

- 仅 iOS 17.1.1、RootHide、arm64e。其他系统版本上所有进程分支都会直接退出（`MFMeiFlowCurrentOperatingSystemIsSupported`）。
- 不是独立 App，不提供消息发送接口；会话里的输入、发送由原 App 完成。
- 会话相关功能只支持三款 App：微信 `com.tencent.xin`、QQ `com.tencent.mqq`、抖音 `com.ss.iphone.ugc.Aweme`。弹幕来源另含抖音极速版 `com.ss.iphone.ugc.aweme.lite`。小窗本身对所有可启动的已安装 App 开放。

## 2. 功能与入口一览

| 功能 | 用户入口 | 代码入口 |
| --- | --- | --- |
| 打开 App 小窗 | 竖屏：屏幕左右下角斜划（`EdgeGestureEnabled`）；横屏：小熊猫悬浮球（`FloatingOrbEnabled`）；Launcher 快捷栏 / “更多”面板 | `MFSmallWindowLauncherController`、`MFSystemCornerPanGestureRecognizer`、`MFSmallWindowMorePanelController` |
| 全屏 App 缩成 Mini | 竖屏全屏 App 中，从底部 Home 指示条区域（两个底角之间）向左上 / 右上斜划；普通竖直上滑仍回桌面 | `MFFullscreenShrinkGestureRecognizer` → `shrinkFullscreenBundleIdentifier:toMiniAnchorSide:` |
| 通知下拉开小窗 | 在横幅上下拉（`NotificationDownSwipeEnabledV2`） | `SBNotificationBannerDestination` hook → `MFNotificationSmallWindowController` |
| 会话头像 Dock | 微信 / QQ / 抖音的轻量小窗旁 | `MFQuickSessionDockCoordinator` + `MFQuickSessionDockView` |
| 通知弹幕 | 全屏横屏 App 中自动出现 | `Tweak.xm MFLogBulletin` → `MFBarrageController` |
| 小窗内相机 | 自动 | `MFCameraAccessState` + `MFCameraDaemon` |
| 下沉键盘 | 设置开关 `KeyboardExternalizationEnabled` | `MFKeyboardCarrierController` + `MFKeyboardClientRuntime` |
| 小窗内打开其他 App | 在小窗 App 内触发跳转 | `MFNativeApplicationRouter` |
| 诊断日志采集 | 设置页开关 | `meiflow-diagnostics` |

## 3. 设置项

| 键 | 设置页标签 | 默认 | 读取方 | 生效 |
| --- | --- | --- | --- | --- |
| `BarrageLaneCount` | 弹幕样式 › 轨道数 | 1（1–3） | `MFBarrageController` | 下一条通知 |
| `BarrageSpeedMode` | 弹幕样式 › 滚动速度 | normal（70 / 95 / 120 / 155 / 195 pt/s） | 同上 | 下一条通知 |
| `BarrageColorMode` | 弹幕样式 › 内容颜色 | white（white / rainbow） | 同上 | 下一条通知 |
| `BarrageHeightPercent` | 弹幕样式 › 高度（%） | 16（5–70） | 同上 | 下一条通知 |
| `BarrageMaximumCharacters` | 无界面 | 80（20–160） | 同上 | — |
| `BarrageMaximumWidthRatio` | 无界面 | 0.68 | 同上 | — |
| `BarrageDisplayFormat` | 显示内容 | `follow-system`（跟随系统：该 App 关闭“显示预览”时只显示“微信 · 新消息”）；可选 `full`、`sender-only`、`app-only`；旧值 `message-only`、`sender-message` 仍接受 | SpringBoard 合成（`Barrage/MFBarrageComposer`） | 下一条通知 |
| `BarrageEnabled` | 通知弹幕 | 开 | SpringBoard `MFLogBulletin` | 下一条通知 |
| `BarrageSource.<bundle>` | 弹幕来源 › 微信 / QQ / 抖音 / 抖音极速版（二级页） | 开 | 同上 | 下一条通知 |
| `BarrageHideWhenCaptured` | 录屏 / 投屏时隐藏内容 | 开（`UIScreen.isCaptured` 时只显示“App · 新消息”，开始录屏时清掉屏上内容） | App `MFBarrageController` | 立即 |
| `DiagnosticsVerboseLogging` | 详细诊断日志 | 关（逐帧 `shrink-trace`、`presentation-continuity`、`small-window evidence`、`scene-deactivation-suppressed`、`fullscreen-shrink-progress`、App 端 `app-lifecycle-diagnostic` / `window-scene-geometry` 只在开启时输出；决策级日志不受影响） | `Runtime/MFVerboseLogging.h`（各进程缓存，`preferences.changed` 重读） | 立即 |
| `SmallWindowEnabled` | 启用小窗 | 开 | SmallWindowService（11 处检查） | 立即；关闭时关掉全部小窗 |
| `FloatingOrbEnabled` | 横屏显示小熊猫入口 | 开 | Launcher | 立即 |
| `EdgeGestureEnabled` | 竖屏左右下角入口 | 开 | Launcher | 立即 |
| `KeyboardExternalizationEnabled` | 下沉键盘 | 关 | `Service+Reporting reconcileKeyboardExternalizationStateForReason:` | 立即（App 内 hooks 总是安装） |
| `NotificationDownSwipeEnabledV2` | 通知下拉打开对应 App 小窗 | 开 | `MFNotificationSmallWindowController` | 立即 |
| `SmallWindowAppCatalog` | Launcher 快捷栏编辑 | 空（最多 5 项） | `MFSmallWindowAppCatalog` | 立即 |
| `SmallWindowGeometry.Global.*` | 拖动 / 缩放小窗时写入 | 默认计划 | ShellPresenter | 下次布局 |

所有设置写入 CFPreferences 域 `com.xcode.meiflow`，设置页通过 Darwin 通知 `com.xcode.meiflow/preferences.changed` 广播变化。

## 4. 小窗

### 4.1 角色与数量

| 角色 | 全局上限 | 说明 |
| --- | ---: | --- |
| Lightweight（轻量） | 1 | 可交互的主小窗，显示 Dock、白条、缩放角 |
| Mini | 1 | 缩小悬浮；Mini 有唯一的系统级输入 owner，内容区不可触 |
| EdgeHidden（贴边） | 1 | 隐藏在屏幕边缘，点按 / 拖出恢复 |
| WorkspaceFull retained | 不占槽位 | 小窗已放大为系统全屏，记录保留以便再缩回 |

`MFSmallWindowSessionRegistry` 每个 bundle 只有一条记录，浮动记录总数上限 3。同一 App 不能同时开两个小窗；多 Scene 并存不支持。

### 4.2 打开规则

- 目标 App 已在某个角色里：聚焦或恢复它，不新建。
- 已有轻量窗口时打开另一个 App：旧轻量降为 Mini（若已有 Mini，旧 Mini 退出），新 App 成为轻量。Registry 先给出计划，各视图过渡完成后一次性提交。
- 系统忙（全局过渡中、锁屏、App Switcher 打开）时请求排队；Launcher 意图最长保留 10 秒。
- 路线由代码自动选择：已有后台 Scene 直接恢复；没有 Scene 时冷启动并显示系统启动占位；目标正是当前全屏 App 时做“全屏 → 浮窗”交接；方向与当前画布不同时走 bootstrap 交接。
- 打开成功的判定是：准确的 Scene 已挂载、App 上报的前台样本证明内容已按目标方向布局，然后才提交角色。

### 4.3 关闭、全屏与锁屏

- 普通关闭：撤下显示与输入，按保留策略把 App 送回后台或保留实例。
- 放大为全屏：先放大 live 内容再交给系统；成功后小窗资源释放，Scene 身份保留，后续可以用斜划手势缩回 Mini。
- 锁屏：冻结当前小窗视觉并记录 Scene / handle / 进程“见证”，解锁后核对一致才恢复。
- App Switcher 打开时所有 MeiFlow 表层让位（视觉遮挡）。

### 4.4 位置与尺寸

- 位置、缩放保存在 `SmallWindowGeometry.Global.*`（旧版本按 bundle 保存的键仍可读取作为回退）。
- 轻量缩放下限 0.70；Mini 标准缩放 0.34，竖屏显示横屏原生 App 的 Mini 为 0.45。
- 设置页“恢复横屏默认横向位置”只删除横屏工作区两种内容方向的横向位置键，保留大小、纵向、Mini 和竖屏设置；要求用户先关闭所有小窗（代码不校验）。

偏差：横向位置恢复在设置进程里直接改 SpringBoard 使用中的键，窗口未关时可能被写回（审查 B7）。

## 5. 会话 Dock

- **显示条件**：只在微信 / QQ / 抖音的**轻量**小窗中显示；Mini、贴边、全屏过渡、冻结或横屏 Launcher 展开时隐藏。
- **内容来源**：App 进程内读取原生会话列表与头像，经平台端口发布到 SpringBoard。微信、QQ 用 live-v2（假名 + revision）；抖音用旧 records 协议。
- **排序**：先去掉黑名单 → 最多 1 个固定项置顶 → 其余保持 App 原生顺序并去重；未读、点击次数不参与排序。可见位 5 个。
- **点击**：发命令让原 App 导航到该会话，等待 App ACK；SpringBoard 只负责小窗与命令，不代发消息。
- **手势**：长按头像 = 固定（替换已有固定项）；拖动头像 = 加入黑名单（弹出确认）。
- **黑名单管理**：设置 → 会话黑名单，按平台列出；QQ / 微信黑名单按当前账号的假名密钥（keyID）绑定，换账号后不串用；抖音按 opaque handle 保存。
- **未读**：来自 App 内未读事件，以及 SpringBoard 收到新通知时的标记。
- **账号**：每平台按当前登录的一个账号处理；进程内换号不会被识别为新代。

偏差：`activationCount` 在 App、传输和抖音 Store 中都被维护但从不使用（审查 B6）；抖音会话的原始标识、昵称和头像由 SpringBoard 明文落盘，QQ / 微信不落盘（审查 B3）。

## 6. 通知下拉开小窗

1. 只响应横幅上的下拉手势，且要求：小窗开关、下拉开关均开启，设备已解锁；同一通知 1 秒内只受理一次。
2. 微信 / QQ：从通知对象中遍历出身份候选，生成有时效（30 秒；冷启动的微信约 7 秒才提交窗口、库存更晚就绪，12 秒曾在定位前过期）的身份挑战；下发给 App 的会话查询若被回答"未找到"，不再只等库存版本更新，而是在命令有效期内每秒重发一次（最多 8 次），覆盖库存未变与客户端重握手丢命令两种情形；抖音：用通知 thread id 查当前 opaque handle；其他 App：只打开 App 小窗。
3. 受理后吞掉系统的下拉动作（不再展开通知），打开对应 App 小窗；小窗提交后再让 App 导航到具体会话（激活 TTL 4 秒，最多重试 48 次、间隔 0.25 秒）。
4. 定位不到会话时，小窗内提示“已打开应用，暂未定位到会话。请重新下拉通知重试。”

微信 / QQ 的通知扩展在收到推送时把身份信封写入 App Group，App 用它解析 SpringBoard 发来的挑战；SpringBoard 本身不读取聊天内容。

## 7. 通知弹幕

- 来源：微信、QQ、抖音、抖音极速版的通知（`Barrage/MFAppRegistry.m`），只进通知中心（`destinations == 2`）的和插件加载前发布的通知不显示；总开关或该来源关闭时不发布。
- 文本在 SpringBoard 合成：按 `BarrageDisplayFormat` 与该 App 的“显示预览”（iOS 17.1.1：`BBServer _sectionInfoForSectionID:effective:` 取有效 section info 后读 `showsMessagePreview`，日志 `previewRoute` 记录读法与 `contentPreviewSetting` 数值；不可读时视为允许）生成一行 `displayLine`，另附只含应用名的 `privateLine`；标题与正文本身不经 IPC 下发。偏好在 SpringBoard 缓存（`MFBarragePreferences`），收到 `com.xcode.meiflow/preferences.changed` 再重读，不再每条通知同步读取。
- 显示位置：当前前台 App 自己的窗口上方的覆盖层，只在 SpringBoard 判定为系统全屏、横屏、非小窗、非过渡时绘制；资格撤销时立即清空。
- 洪峰合并（SpringBoard，`Barrage/MFBarrageCoalescer`）：同一 App 同一发送者（通知标题；群聊即群名）2.5 秒内只发布第一条，其余吸收；窗口结束时补发一条汇总“App 名 · 发送者 · N 条新消息”（仅一条时直接显示该条原文），汇总本身也算一次发布，下一条再等一个窗口。同一 App 在 2.5 秒内已发布 4 条后，新的发送者并入 App 级汇总“App 名 · N 条新消息”，待最早那条发布离开窗口时补发。汇总遵守当时的显示格式与预览许可；关闭总开关或该来源后待发的汇总作废。
- 队列（App）：最多 40 条排队、24 条同时滚动（3 轨 × 8）；到达后最多再等 3 秒，没有宿主窗口时保留 3 秒；128 条事件 id 去重。
- 文本：默认跟随系统，允许预览时为“App 名 · 发送者：内容”，截断到 80 个字符；录屏 / 投屏时 App 端改显示 `privateLine`。

- 点按弹幕（`Barrage/MFBarrageController` → `MFInterprocessBridgeCore` 消息 8 → `Tweak.xm` → `MFNotificationSmallWindowController openBarrageBulletin:`）：覆盖层只在滚动中的文字上响应点按（按呈现层位置判定），其余触摸原样到达 App；App 只上报事件 id、来源与自身 bundle，SpringBoard 校验 payload 大小、时效与该 bundle 的弹幕资格后，取回为该弹幕保留的通知（最多 64 条、120 秒），按与通知下拉相同的一次性身份质询打开所属 App 的轻量小窗并定位会话（微信 / QQ / 抖音；App 级汇总只开 App），请求来源记为 `barrage`，系统通知 action 不执行。

偏差：拉取方只能自报 bundle，SpringBoard 无法核验调用进程身份（资格判定以前台 App 为准）。

## 8. 相机

处于轻量或 Mini（以及打开过程中 30 秒内）的小窗 App，在设备解锁、小窗开关开启、Switcher 未遮挡时，可以在“非前台”状态下继续使用相机。贴边隐藏和全屏保留状态不在名单内。最多同时 3 个 bundle。

偏差：`mediaserverd` 中的检查对所有相机客户端都同步询问 SpringBoard（审查 B1）。

## 9. 下沉键盘

开启后，只对处于稳定轻量状态、Scene 已就绪、无过渡的小窗生效：键盘从小窗缩放中剥离，以物理屏幕尺寸显示在同一 Scene 的独立窗口里；拖动小窗会先收起键盘。关闭时 App 使用原生键盘行为。

全屏 → 迷你接管用的单层 presenter（`_UISceneLayerTargetWithContext`）不会被 UIKit 挂上键盘宿主层，因此接管得到的小窗里键盘永远不显示（Dock 打开的小窗走标准 presenter，正常）。小窗落位后（`workerDidCommitFloatingPresentation:`），worker 在冻结快照后用 `MFExistingSceneSessionProvider` 为同一 Scene / handle / 进程重建标准整 Scene presenter 并替换宿主视图（`MFSmallWindowCoordinator replaceActiveSessionUsingProvider:`，与锁屏恢复同一套 keep-alive 关闭 + 重新准备流程），每次打开只尝试一次，失败则关闭该小窗。

全屏 → 迷你手势开始时，SpringBoard 先让该 App 收起键盘（无论下沉键盘开关）：键盘宿主绑定在全屏呈现上，接管后不再显示而 App 仍认为键盘在，之后在小窗里点输入框会重新弹出。该请求带 `scope=fullscreen-shrink`，只校验精确 bundle 与时效，不需要下沉键盘会话（`MFKeyboardStateBridge requestDismissalForBundleIdentifier:`）；App 端取命令时在 2 秒有效期内最多重试 5 次，因为手势期间桌面主线程繁忙。兜底：小窗里 App 上报键盘可见而载体找不到任何键盘宿主（键盘窗口早于接管创建），载体对同一代键盘状态只发一次收起请求，下一次点输入框会重建键盘层与宿主。

## 10. 小窗内打开其他 App

小窗里的 App 发起打开另一 App（分享、跳转、URL）时，`MFNativeApplicationRouter` 拦截系统的应用切换请求：来源是可见浮窗（或可识别的浮窗候选）且宿主接受时，目标也在浮窗中打开，并记录“来源 → 目标”关系，目标 App 返回来源时按原角色恢复（来源一直全屏时以后台动作回调，不再触发一次启动动画）；其他情况原样交给系统。

## 11. 重置

“重置所有设置”（需确认）：清空偏好域，删除 `com.xcode.meiflow.*.plist`、QuickReply 身份 / 诊断 / SpringBoard 存储目录、各 App 容器里的 MeiFlow 文件和 App Group 身份信封，重载桌面；微信、QQ、抖音收到通知后清理自身 defaults 并立即退出进程。

偏差：确认文案说会清除诊断记录，但诊断服务的报告目录 `/var/mobile/Library/Logs/MeiFlowDiagnostics` 不在清理范围（审查 B2）。

## 12. 诊断日志

- 开关打开后，`meiflow-diagnostics` 通过 LoggingSupport 采集**全部进程**的统一日志与 MeiFlow 事件，离开设置页不停止；关闭时排空尾部并归档。
- 报告列表、导出（分块读取后在设置侧生成 ZIP64）、删除都在设置页完成。
- 无时长 / 字节 / 数量配额，不自动删除，不自动上传，不录屏录音。原始日志可能包含其他 App 的个人信息，分享前需要用户自行检查。
- 服务以 root 常驻（`KeepAlive`），未开启采集时只空转。

偏差：无上限采集缺少提醒（审查 B5）。

## 13. 本地数据与隐私

| 数据 | 存放 | 含个人信息 |
| --- | --- | --- |
| 设置、小窗位置、快捷栏 | CFPreferences `com.xcode.meiflow` | 否 |
| QQ / 微信 Dock 偏好 | 假名偏好（按 keyID） | 仅假名 |
| 抖音会话缓存 | `MeiFlowQuickReplySpringBoard/sessions-douyin-v1.plist` | 是：内部用户名、昵称、头像 |
| 通知身份信封 | QQ / 微信 App Group | 加密信封 |
| 小窗操作报告 | `com.xcode.meiflow.production-*.plist` | bundle id 与状态，无聊天内容 |
| 诊断报告 | `Logs/MeiFlowDiagnostics` | 可能含任意进程日志 |
