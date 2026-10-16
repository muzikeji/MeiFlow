# MeiFlow 开发计划

更新：2026-10-16，基线 `0.8.8-425`。合并了 2026-10-12 开发计划与产品规划中仍未完成的条目，以及 [2026-10-15 审查](AUDIT-2026-10-15-CODE-REVIEW.md) 的新发现。原则不变：一个包只改一条可验证的行为边界；结构迁移不与全屏视觉 / 时序改动同包；每个包在 [BASELINE](BASELINE.md) 记录 source SHA 与 loaded UUID。

## 当前状态

- 354–386：全屏 ↔ 浮窗改为一张连续卡片（竖屏、横屏同一路径）；开发过程中逐包上机调试，**正式验收矩阵尚未记录在仓库**。
- 387–390：弹幕在 SpringBoard 合成、跟随系统预览、录屏隐藏、洪峰合并、App 同时滚动上限 24；已在目标设备看到合成到 App 开始动画约 7 ms、6 条连发合并为 1 条 + “N 条新消息”、有效“显示预览”读取成功。尚未在设备上观察“显示预览 = 从不”的 App（预期 `previewAllowed=0`）。
- 391：设置页六组 + 弹幕二级页。
- 392–402（提交 `7a76856`）：多层 App 的接管选层（393/394）与接管后键盘（399）已在目标设备验证；详细诊断日志开关（397）；弹幕点按开窗——小窗能打开，会话定位尚未验证通过，402 为此加了 30 秒挑战与查询每秒重发。该提交时完整测试最后一次通过是 401，402 只跑了传输层针对性测试。
- 403：402 的代码 + 文档按代码重写 + 失效测试清理 + 版本号；完整 `tests/run.sh` 在 403 上通过（也是 402 代码首次完整通过）。
- 404–409：审查后的阶段 A 清理与 B1、B2、B11、B12、B14 修复，每包完整离线通过；409 包已由用户确认功能验收通过（见下节）。

## 审查后已提交（404 起）

2026-10-15 用户确认 `0.8.8-409` 包功能验收通过（含 404–409）。同日用户在 `0.8.8-416` 包上确认：通知下拉进入对应会话、下拉后横幅立即收起均通过（含 412–416）；在 `0.8.8-418` 包上确认：“横屏图标显示配置”中更换图标可弹出选图，jpg / png / gif 均可替换，恢复默认小熊猫正常（含 417–418）。2026-10-16 用户在 `0.8.8-420` 包上确认：“更多”面板索引与露出的分组对齐；六个功能（微信 / QQ / 支付宝的扫一扫与收付款）都在小窗中打开并到达对应页，QQ 收付款经 QQ 自己的快捷操作进入；图标为微信绿、QQ 红、支付宝蓝（含 419–420）。同日用户在 `0.8.8-422` 包上确认真机验收通过（含 421–422），并确认弹幕点按进入 QQ 对应会话；抖音弹幕点按出现“已打开应用，暂未定位到会话”，小窗状态下该提示位置偏右；用户在 `0.8.8-423` 包上确认修复通过（抖音弹幕点按进入对应会话，含 423）。同日用户确认 410（报告与诊断中的 `packageVersion`）、411（恢复横屏默认横向位置）、弹幕点按中 App 级汇总只开 App、弹幕以外区域的触摸照常到达游戏，均无问题；404–423 的功能验收至此全部通过。424（通知 → 会话查找收口）同日由用户确认验收通过。425（抖音会话假名化）待验收。验收结论来自用户反馈，未附同包日志对时；下表“验收要点”仍是复测时的检查项。

| 版本 | 内容 | 验收要点 |
| --- | --- | --- |
| 404 | 阶段 A 清理（弹幕管线移出 `Tweak.xm`、兼容遗留删除、`Makefile` 分组、`RequestSourceFullscreenShrink`），零行为变化 | 弹幕显示 / 合并 / 点按、全屏 → Mini 与 403 一致；报告中全屏缩小来源为 `fullscreen-shrink` |
| 405 | 审查 B2：重置确认文案与分组说明改为与实际一致——不删除诊断日志报告（root 所有、SpringBoard 无权删除），并写明会立即结束正在运行的微信 / QQ / 抖音 | 设置页文案显示正确；重置行为与 404 相同 |
| 406 | 审查 B14：弹幕组新增“点按弹幕打开会话”（`BarrageTapOpenEnabled`，默认开，随事件下发给 App）；关闭时覆盖层不命中任何触摸，SpringBoard 也忽略在途请求 | 关闭后在游戏中点按弹幕文字，触摸直接到达游戏、不开小窗；打开后点按照常开窗 |
| 407 | 审查 B1：SpringBoard 发布相机名单时设置 notify 状态 `com.xcode.meiflow.camera-scope`（可授权为非零）；`mediaserverd` 读到 0 时直接走系统原判断，不再对每个相机客户端发 IPC；非零或读不到时保持原有的实时请求与存活校验；相机 stage 日志改受详细日志开关控制 | 无小窗时打开任意 App 相机，日志中无 `camera-transport-stage` 请求；小窗（轻量 / Mini）里的 App 仍可在非前台使用相机；关闭小窗后立即失去后台相机。注意：相机 dylib 在 `mediaserverd` 重启后才加载新代码 |
| 408 | 审查 B12：QQ / 微信后台通知只在该 App 本次已完成 hello（`hasLiveClientGenerationForBundleIdentifier:`）时遍历通知、登记挑战并排队未读；从未连接的 App 直接跳过，不再每 0.25 秒重试到挑战过期 | QQ / 微信未启动时收通知：日志为 `skipped=no-client-generation`，无重试；App 运行时 Dock 未读点照常 |
| 409 | 审查 B11：小窗组新增“全屏斜划缩成迷你”（`FullscreenShrinkGestureEnabledV2`，默认开）；它或“启用小窗”关闭时，识别器在触点按下时拒绝，不参与竞争（此前“启用小窗”关闭时手势仍可能先接管画面）。测试中的规则 FULLSCREEN-MINI-01 由“固定入口、不提供开关”改为“独立开关 + 跟随总开关，旧诊断键不得恢复” | 关闭任一开关后全屏 App 底部斜划 / 上滑完全是系统行为（含游戏）；重新打开后斜划照常缩成 Mini |
| 410 | 审查 R13：小窗报告与 iOS17 provider 诊断的 `packageVersion` 改为生成的包版本（`MFCandidatePackageVersion`，即 `control` Version）；`MFVersion.h` 只留报告 schema `68` | 报告 plist 的 `packageVersion` 为 `0.8.8-410`，与设置页脚注、`candidateIdentity.packageVersion` 一致 |
| 411 | 审查 B7：“恢复横屏默认横向位置”改为设置页写请求、SpringBoard 执行（`MFLandscapeHorizontalResetRequest`）：无浮动小窗时立即删键；有小窗时待全部关闭后执行，避免打开中的窗口关闭时写回旧位置；结果回显到设置页，待执行请求跨 SpringBoard 重启 | 先开一个横屏轻量小窗再点恢复：提示“将在关闭小窗后恢复”；关闭后重新打开横屏小窗，位置为默认；无小窗时点恢复提示“已恢复” |
| 412 | 设备排查（2026-10-15）：微信后台运行时的新消息由微信进程发本地通知，不经过通知扩展，没有身份信封，下拉只能用通用字段令牌，微信匹配不到会话（“暂未定位到会话”）。微信主进程 hook `UNUserNotificationCenter addNotificationRequest:`，给带 `u` 的本地通知请求追加与扩展相同的信封（`MFWeChatLocalNotificationIdentityProducer`）；没有 `u` 时原样添加，日志记录键名 | 微信在后台时收消息、桌面下拉：日志 `envelopeAttached=1`，SpringBoard `tokens=1`，微信 `resolverMatched=1`，进入会话；微信未运行时照常 |
| 413 | 设备反馈（2026-10-15）：下拉接管后横幅还停留约 1.5 秒才消失。此前只拒绝展开（`completionBlock(NO)`），横幅等自身计时或 App 切到前台才走。现在接管后在下一轮主循环调用横幅位的 `withdrawNotificationRequest:`（先校验签名；不可用时记日志不调用），并一次性记录横幅位可用的 dismiss / revoke / withdraw 方法名 | 桌面下拉微信横幅：横幅立即收起、小窗打开；日志 `banner-withdrawn withdrawn=1`；通知中心里该通知仍在（或随微信已读消失） |
| 414 | 设备排查（2026-10-15，三家共用规则）：下拉进会话的偶发失败不在认会话，而在“确认到达”过严与清单刷新竞态。改为：认会话仍严格；`not-ready` 与“匹配到的会话 SpringBoard 尚未收到”同 `not-found` 一样等下一次清单版本重发；QQ / 抖音按 SpringBoard 下发的句柄 → 记录对照找会话，微信发布期间不清空映射；确认到达为“目标聊天页在屏幕上且是导航栈顶层”，3 秒内每 0.1 秒检查，未就绪先等最多 1.5 秒，目标已打开直接算到达，微信过时返回上下文直接丢弃；激活 TTL 4 → 6 秒；已执行跳转但未确认不再提示“暂未定位到会话” | 新消息到达后立即下拉 QQ / 微信 / 抖音横幅：进入会话且不再出现“进去了却提示未定位”；日志 `qq-production-settle-observed ... settledOnScreen=1`、`activation-handle-recovered`、`notification-lookup-deferred reason=not-ready / record-not-published` 后最终 `conversation-reached` |
| 415 | 设备反馈（2026-10-15）：413 后横幅仍停留约 1.5 秒（日志 `withdrawn=1` 但不生效）。下拉本是系统快捷回复的展开手势，拒绝展开后横幅弹回并重新计时。接管后在下一轮主循环用 BannerKit 撤销该横幅的展示（在横幅位持有的 banner / manager / source 对象上找 `revokePresentablesWithIdentification:reason:options:animated:userInfo:error:` 或 `revokePresentableWithRequestIdentifier:...`，签名完全吻合才调用），未撤销到再 withdraw；每次 SpringBoard 运行的前 3 次下拉以分段短日志记录横幅位 / 横幅 / SBBannerManager 的相关方法与成员名，前 40 次横幅阶段切换记录阶段值 | 下拉后横幅立即收起；日志 `banner-dismissed revoked=1`；若仍 `revoked=0`，看 `notification-banner-runtime` 分段与 `route=` 选下一种方式 |
| 416 | 设备反馈（2026-10-15）：415 后横幅仍停留。415 的分段日志拿到了横幅位的方法表：横幅对象没有 BannerKit 标识、横幅位不持有 `SBBannerManager`，revoke 没有执行；而横幅位自带 `_dismissPresentedBannerAnimated:reason:forceIfSticky:`，被手指拖过的横幅是“粘住”状态（`_isPresentingStickyBanner`），这就是停留的原因。接管后：比对当前呈现的请求就是被下拉的那条，手指仍在拖动时每 50 ms 看一次（最多 1 秒），然后带动画、强制越过粘住收起；revoke / withdraw 留作兜底；运行时诊断每次 SpringBoard 运行只记 1 次 | 桌面下拉微信 / QQ / 抖音横幅：横幅随松手立即收起、小窗打开；日志 `banner-dismissed destination=dismissed sticky=1` |
| 417 | 用户需求（2026-10-15）：横屏小熊猫悬浮球图标可在设置里替换。“小窗”组新增“更换小熊猫图标”（相册 / 文件，jpg / png / gif 动图）与“恢复默认小熊猫”；设置页规范化后存到 `/var/mobile/Library/Preferences/com.xcode.meiflow.launcher-orb.{png,gif}`，SpringBoard 收到通知当场换图，自定义图铺满圆形、gif 循环播放；没有自定义图仍为小熊猫；“重置所有设置”一并删除。同批：GitHub 历史中的设备 UDID、真实微信号、本机用户路径与 SSH 密钥名已改写为占位符（当前文件本就不含） | 设置 › 小窗 › 更换小熊猫图标：选相册 jpg / png / gif 各一次，横屏悬浮球立即换图、gif 动起来；恢复默认后回到小熊猫；“重置所有设置”后也回到小熊猫 |
| 418 | 设备反馈（2026-10-15）：417 点“更换小熊猫图标”没有任何反应。Root.plist 的按钮 action 写的是 `chooseLauncherOrbImage`（无冒号），代码里定义成了 `chooseLauncherOrbImage:`（带参数），Preferences 找不到同名方法就不响应；“恢复默认小熊猫”同理。改为与本页其他按钮一致的无参数方法，按钮用 `buttonAction` 定位；新增 `MFSettingsActionSelectorTests`：设置页所有 plist 的 action / get / set 必须在代码里有完全同名的方法。同包按用户要求把开关和两个按钮收进二级页：“小窗”组只留“横屏图标显示配置”，页内为“显示横屏图标”开关、“更换图标”（带当前图标预览）、“恢复默认小熊猫”（`LauncherOrb.plist` + `MFLauncherOrbSettingsController`） | 设置 › 小窗 › 横屏图标显示配置：开关可隐藏 / 显示悬浮球；点“更换图标”弹出“从相册选择 / 从文件选择”，选图后悬浮球立即换图；“恢复默认小熊猫”弹出确认后还原 |
| 419 | 用户反馈（2026-10-15）：①“更多”面板右侧索引与实际露出的分组差一截：顶部“应用 / 功能”标签栏吸顶盖住了列表，点索引把目标分组标题滚到最顶却正好藏在标签栏下，滑动时又按被盖住的第一个格子决定高亮。现在跳转时把标题放在标签栏下方，高亮按标签栏下沿那一点所在的分组（`MFSmallWindowMoreIndexScrollTargetY` / `SectionAtProbe`）。②“功能”里的扫一扫原先由 SpringBoard 直接打开链接、微信全屏；改为先开轻量小窗再交付链接（`MFNativeApplicationRouter` 一次性“功能直达”预约，复用小窗内打开其他 App 的同一路径），并新增微信收付款、QQ 扫一扫 / 收付款、支付宝扫一扫 / 收付款（`MFSmallWindowFunctionCatalog`，目标 App 未安装不显示） | 点索引“C”后 C 的标题紧贴标签栏下方、滑动时高亮字母与露出的分组一致；六个功能各点一次：目标 App 以小窗打开并停在扫一扫 / 收付款页（QQ 收付款为 QQ 钱包页），不切全屏；日志 `native-app-route stage=received ... reason=springboard-function` → `native-action-issued` |
| 420 | 设备反馈（2026-10-16，419）：索引对齐、微信扫一扫 / 收付款、QQ 扫一扫、支付宝扫一扫 / 收付款均在小窗打开并到达对应页；QQ 收付款只拉起 QQ 小窗、不跳转。QQ 没有公开的收付款链接，但长按图标菜单里有“收付款”（用户确认）：改为 `mqq://` 打开 QQ 小窗，路由器的功能预约新增“已交付”回调，交付后发 Darwin 通知，小窗里的 QQ 执行自己的“收付款”快捷操作（场景代理优先，其次 App 代理）；QQ 进程另记一次版本、长按快捷操作与 URL scheme 诊断。功能图标底色改为微信绿 `#07C160`、QQ 红 `#EB1923`、支付宝蓝 `#1677FF` | 点 QQ 收付款：QQ 小窗打开后进入收付款页；日志 `launcher-function-shortcut-requested openDelivered=1` → `app-shortcut event=performed`；“更多”面板与底角扇形中微信两项为绿、QQ 两项为红、支付宝两项为蓝 |
| 421 | 审查（2026-10-16）：420 的 QQ 收付款请求只靠一次 Darwin 通知（PITFALLS §2.3：Darwin 不是消息队列），QQ 进程若在通知发出后才开始监听（冷启动）就收不到，且只等 QQ 活跃 3 秒。用户冷启动实测通过，按代码加固：SpringBoard 发通知前把发出时间（系统单调时钟毫秒）写进该通知名的 notify state 并常驻持有；QQ 安装监听时补读，3 秒内发出的请求视为本进程的；收到通知时按该时间戳执行，同一请求在进程内只执行一次；等 QQ 活跃的上限改为请求发出后 10 秒。删除 420 的一次性诊断 `MFAppShortcutDiagnostics`（每次 QQ 启动 4 秒后记版本、快捷操作与 URL scheme），改为找不到标题时只记 Info.plist 中的静态快捷操作与动态项个数（动态项标题可能含联系人名，不再记录）。路由器测试补“同一 App 的功能预约被新预约顶替”用例 | 冷 / 热各点 QQ 收付款：小窗进入收付款页；日志 `app-shortcut event=requested trigger=notice`（或冷启动时 `trigger=startup`）→ `event=performed ageMs=…`，每次点按只出现一次 `performed`；QQ 启动后不再出现 `app-shortcut-diagnostic` |
| 422 | 审查（2026-10-16）诊断日志收口（待办 P2“日志门”的一部分，无行为变化）：横幅下拉收起的路径在 416 已确定，删除每次 SpringBoard 启动后首次下拉时的横幅位方法 / 成员表转储（约 10 行分段日志）；横幅阶段日志（每次 SpringBoard 会话最多 40 行）与 QQ 下拉进会话时每 0.1 秒、每个聊天页一行的 `qq-production-settle-observed` 改为只在“详细诊断日志”打开时输出。决策级日志不变（`banner-dismissed`、`activation-deadline`、激活结果） | 详细诊断日志关闭时：下拉横幅后只见 `banner-dismissed`，不再有 `notification-banner-runtime` / `notification-banner-transition`；QQ 下拉进会话不再刷 `qq-production-settle-observed`，进入会话与横幅立即收起照旧。打开开关后两类阶段日志恢复 |
| 423 | 设备反馈（2026-10-16，422）：点按抖音弹幕只打开抖音，提示“已打开应用，暂未定位到会话”；小窗里这条提示偏右。①抖音按通知的 thread 找会话，读法沿用下拉横幅（`notificationRequest.threadIdentifier`），而弹幕保留的是系统通知 `BBBulletin`，字段名是 `threadID`，读不到就只能开 App（QQ / 微信走身份信封遍历，不受影响）。现在 thread 依次读 `threadIdentifier`、`threadID`；弹幕的抖音路径补上后台通知已有的兜底：在通知自身字符串字段里找唯一匹配的会话；新增日志 `barrage-open stage=douyin-identity`。②提示原先加在小窗外壳上按外壳宽度居中；横屏显示竖屏 App 时外壳右侧多一条拖动条，外壳比内容卡片宽，提示偏右约半条拖动条。改为加在内容卡片上、按卡片宽度居中。提示文案改为“请重新打开这条消息重试”（下拉与弹幕共用）。新增 `MFNotificationThreadIdentifierTests`（横幅 / 弹幕两种对象取 thread 的行为测试） | 游戏中点按抖音消息弹幕：小窗进入对应会话；日志 `barrage-open stage=douyin-identity threadPresent=1 uniqueHandle=1` → `request-outcome … exactConversationRouted=1`。故意制造失败（如会话已删）时，提示在内容卡片正中，不压到右侧拖动条；文案为“请重新打开这条消息重试” |
| 424 | 复查建议第 1 项（2026-10-16，审查 D3 的一部分）：下拉、弹幕点按、后台新通知三个入口原先各写一遍“通知 → 会话”的平台分支（抖音那段复制三次，423 的问题就出在其中一处缺兜底）。收成 `MFNotificationConversationLookup`：`MFNotificationConversationReferenceResolve(通知对象, bundle)` 返回带类型的引用（微信 / QQ 一次性挑战、抖音会话句柄、其他 App 无），`MFNotificationConversationReferenceDiscard` 释放挑战；入口只保留各自门槛（后台未读的“App 本次已连接”检查仍在挑战之前）与原有日志。唯一的行为变化：下拉抖音横幅在 thread 查不到时也会在通知字段中找唯一匹配（此前只有弹幕与后台有）；其余路径逐行等价。新增 `run_notification_conversation_lookup.sh`（编译真实查找、遍历、挑战与信封代码，只替换传输层，覆盖横幅 / BBBulletin 两种对象、抖音 thread 与兜底、挑战登记与释放）与 `MFNotificationConversationEntrySourceTests`（三入口只走共用查找，控制器内不再有平台查找）；10 个钉住旧结构的源码 / 切片测试改到新位置 | 微信 / QQ / 抖音各验一次：下拉通知进会话；游戏中点按弹幕进会话；后台收到消息后 Dock 头像出现未读。日志与 423 相同（`challenge-registered`、`event=resolved platform=douyin`、`barrage-open stage=douyin-identity`、`background-bulletin`），抖音下拉的 `resolved` 行多了 `fallbackUniqueMatches` |
| 425 | 复查建议第 2 项（2026-10-16，审查 B3 / D6）：抖音会话改为假名化的 live-v2，SpringBoard 不再保存任何抖音会话数据。设计依据：Dock 只在该 App 的轻量小窗中出现（用户确认），此时抖音一定在运行并会重新发布；未读来自抖音自己清单的原生未读数。①抖音进程：新增通用假名密钥 `MFQuickReplyPseudonymKeyMaterial`（App 自己容器，0700 / 0600，排除备份；QQ / 微信暂不迁移）与 `MFDouyinSessionIdentity`（会话假名 = HMAC(会话 ID, 短 ID)；通知候选 = 19 位短 ID 与进程内身份）；`MFDouyinQuickReplyAdapter+Live.inc` 发布实时清单（不含原始 ID），并在挑战到来时用自己的清单匹配；首屏前缀、全量、权威空清单都各发一次完整 revision。②SpringBoard：实时通道、黑名单预览、挑战登记、客户端发布 / 应答五处平台白名单加入抖音；挑战域 `notification-identity.douyin.v1`；424 的共用查找把抖音改为挑战（令牌 = thread 及其 19 位窗口 + 通用字段，最多 24 个）；小窗服务按挑战激活抖音会话；后台未读与 QQ 相同（App 本次已连接才排队）。③偏好：抖音固定 / 黑名单改按假名（`Douyin.v2` 命名空间），旧的按句柄条目按用户决定直接清空不迁移；设置页黑名单自动走实时预览。旧 Store 与 `sessions-douyin-v1.plist` 不再写入，留待 426 删除。新增 `run_douyin_session_identity.sh`、`run_douyin_live_publication.sh`（真实 `+Live.inc` + 假传输层：不泄露原始 ID、句柄回填、在途合并、过期应答、拒绝不重试、挑战应答），查找测试改为“SpringBoard 令牌 ↔ 抖音匹配”往返（抓到挑战域缺失）。 | 抖音：打开抖音轻量小窗，Dock 出现会话（头像、昵称、未读）；点头像进会话；下拉抖音通知、游戏中点抖音弹幕都进对应会话；冷启动抖音时下拉也能进会话；Dock 固定 / 加入黑名单后重开仍生效，设置页黑名单能显示名字并恢复；QQ / 微信三项回归不变。日志：`douyin-live-display event=publish-completed current=1`、`douyin-tokens-prepared threadPresent=1`、`douyin-notification-identity event=resolution-result resolverMatched=1` |

## 待办（按优先级）

| 编号 | 内容 | 来源 | 验收 |
| --- | --- | --- | --- |
| P0 | 全屏 ↔ 浮窗正式验收：竖屏 / 横屏 App、推迟系统手势的游戏（首次上滑只显示 Home 条）、`sbreload` 后首次激活（约 1 秒）、普通 App 连续多次 | 354–386 | 同包 loaded UUID；录屏逐帧无回弹 / 黑帧；输入正常；Mini ↔ 轻量无回归 |
| P0 | 横屏轻量小窗验收（弹幕点按开窗依赖它） | 产品决定 2026-10-14 | 横屏全屏 App 中打开、拖动、缩放、Dock、关闭全部正常 |
| P1 | 下拉进会话已由用户在 416 确认；继续观察抖音与冷启动的长尾情况（新消息到达瞬间下拉） | 设备 2026-10-15 | 日志 `wechat-local-notification-identity event=add-request envelopeAttached=1`，下拉时 `tokens=1`、`resolverMatched=1`；冷 / 热各连续 5 次进入会话 |
| P1 | 弹幕：在“显示预览 = 从不”的 App 上确认只显示应用名 | 387–390 | 日志 `previewAllowed=0`，屏上为“App · 新消息” |
| P2 | 阶段 B 测试改造：101 个文本切片测试改为链接真实编译单元；67 个 grep 测试只留护栏；测试名与 reason 去掉候选号 | 审查 §9-B | 每个测试标注层级；`run.sh` 覆盖全部保留脚本 |
| P2 | 日志门继续收口：403 已把 49 处逐帧 / 证据日志改为 `MFVerboseLog`，常开 `NSLog` 还有 661 处（含相机、IPC、每次打开应用的 JSON 日志） | 审查 B10 | 默认配置下诊断采集中 MeiFlow 行数明显下降，决策级事件保留 |
| P2 | Router `detachWorker:` 在 Router 先释放时的引用环；retained map 带身份的 take / remove 接口 | 2026-09-23 ARCH353 审查 A05 / A06（`git show 7f9e8e8:docs/AUDIT-2026-09-23-ARCH353.md`） | Router 先释放、同 bundle 重注册、迟到 close、WorkspaceFull retained 均有用例 |
| P3 | 拆 `MFSmallWindowEnvironment` 为系统适配 / 偏好 / 遮挡状态 | 审查 D2 | 只移动不改逻辑；Scene / Presentation / Core / Interaction 不再 import `Service/` |
| P3 | worker 模式独立为 `MFSmallWindowBundleSession`，删除 `routerMode` / facade；Router 改命令接口；SessionRecord 不再持有运行时对象 | 审查 D1 | 每迁移一类事务一个包；三条回归路径 |
| P3 | Full → Mini 过渡对象化（一个对象拥有 InteractiveShrink / Takeover / Continuation / Curtain 的单次生命周期） | 审查 D9 | 全屏 ↔ 浮窗验收矩阵不回归 |
| P3 | Runtime IPC handler 注册 + `MFRuntimeServer`；单一 Workspace hook 多处订阅 | 审查 D4、R5 | 消息域互不引用静态状态 |
| P4 | QuickReply：`MFConversationRouting` 协议收回通知会话逻辑（424 已先把三个入口的查找收成 `MFNotificationConversationLookup`；425 抖音已迁 live-v2 + 假名，426 删除旧 Store 与 `activationCount`）；QQ / 抖音适配器拆类；抖音迁 live-v2 + 假名并退役 Store；合并 QQ / 微信身份公共实现 | 审查 D3、D6、B3、R4、R6、R7 | 三平台 Dock、通知下拉、黑名单回归；设备上不再有 `MeiFlowQuickReplySpringBoard/` 明文数据 |
| P5 | Dock 产品决定：保持“1 固定 + 原生顺序”并删除 `activationCount` 全链路，或按“App 内打开次数（防抖、衰减）”设计常用区并扩到 3 个固定位 | 审查 B6、2026-10-12 规划 | 决定写入 CONSTRAINTS §6 后再实现 |
| P5 | Dock 空态：同步中 / 暂不支持此版本 / 无会话 / 全部已隐藏 / 同步超时；App → SpringBoard 的能力上报 | 2026-10-12 规划 | 用户提示与实际状态一致 |
| P5 | 诊断：超过 2 小时或 1 GB 提醒并可一键停止；服务按端口按需启动 | 审查 B5 | 未采集时不常驻 |
| P5 | 下沉键盘与弹幕客户端按开关决定是否安装 App 内 hook | 审查 B9 | 关闭时新启动的 App 不再安装键盘 hook |
| P5 | 设置页状态卡（版本、系统支持、各平台连接 / 适配状态） | 2026-10-12 规划 | 失败时显示“状态不可用”，不阻塞设置页 |

## 不做

- 全屏激活后状态栏与 Dock 约 0.5 秒才收起：用户确认是系统自身行为，2026-10-15 封存，不再找“系统 chrome 已收起”信号（已知残余见 BUSINESS-CONTRACTS §4.3）。
- 小窗相机约 2 秒停帧：来自 2026-09-21（0.8.8-341）的遗留排查，媒体服务当时把小窗客户端判为后台；2026-10-15 用户在 416 上未复现，关闭。再出现时按 `git show 7f9e8e8:docs/CAMERA-BLACKSCREEN-2026-09-21.md` 的采集方法重开。
- 不让下拉 / 点按弹幕复用通知发布时登记的身份挑战（审查 B12 余项，2026-10-15 评估）：挑战一次性、入队即删，发布时的挑战通常已被未读查询用掉；复用要么放宽一次性，要么在 SpringBoard 保留原始身份材料，换来的只是每次用户操作少一次 ≤28 个节点的对象图遍历。
- 不把三平台原生 ABI 合成一个通用状态机。
- 不把 Mini ↔ 轻量、全屏 ↔ 浮窗、普通关闭合成一个事务。
- 不靠改 `.inc` 文件名或搬目录宣称解耦完成。
- 不把弹幕扩展到竖屏 App（产品决定 2026-10-14）。
