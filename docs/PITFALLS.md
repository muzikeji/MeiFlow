# MeiFlow 踩坑与当前规则

更新日期：2026-10-15

本文只保留对当前开发仍有约束力的历史根因。它不是旧版本流水账、当前架构说明或待办列表；当前实现见 [ARCHITECTURE.md](ARCHITECTURE.md)，当前缺陷见 [DEVELOPMENT.md](DEVELOPMENT.md)。完整旧时间线、包哈希和实施计划已于 2026-10-15 移出工作树，按 Git 历史查询（`git show 7f9e8e8:docs/history/<文件>`）；未跟踪证据不假定已进入 Git。

每条由“错误认识 → 已观察后果 → 当前规则”组成。没有当前源码或设备证据支持的新猜测不得加入本文。

## 1. 证据与调试

### 原生 UID 长度与头像缓存不是可用性结论

284 新样本中，一个 7 字符 QQ 群 UID 被两处“至少 8 字符”校验拒绝，导致整批 76 项不可用；抖音目标有原生 URL，但 cache-real 回执取消加载并设置 exhausted。285 将 QQ 原生值检查共用且不猜测最短 UID 长度；抖音缓存用于显示，有原生 URL 时继续独立读取，缓存 ACK 不等于加载结束。成员完整性、ABI 与实际加载结果仍分别验证，见285 记录（`git show 7f9e8e8:docs/history/VALIDATION-2026-09-07-285.md`）。

### 本地调用路线不是系统最终状态

282 新安装后的微信样本中，系统已记录 BackgroundRunning，用户看到小窗正常消失，魅流仍因 route=unavailable 提前报告关闭失败。该分支的 systemLifecycle=0 是默认值，不代表验证后失败。283 将本地 settings 路线与最终后台读回分开，复用 exact identity 和有界生命周期确认；诊断必须标明是否实际执行验证。历史证据见282 设备记录（`git show 7f9e8e8:docs/history/DEVICE-2026-09-07-282.md`）和修正记录（`git show 7f9e8e8:docs/history/VALIDATION-2026-09-07-283.md`）。

### 1.1 文档、类名和 selector 不等于运行路径

- **错误认识**：README 写了、类存在或 selector 能查到，就表示功能正在使用。
- **后果**：历史 probe、未编译 Adapter 和已经退出的路线被反复当作当前生产设计。
- **当前规则**：先检查 Makefile、`%ctor`、调用者和运行门；再判断该方法是否真的执行并消费结果。

### 1.2 “Hook 已安装”不等于目标事件发生

- **错误认识**：method replacement 成功即可证明某个 SpringBoard/App 流程走过该方法。
- **后果**：在错误入口持续加字段和补丁，却没有一次目标 callback。
- **当前规则**：区分 installation、invocation、argument identity、return 和 downstream consumption；每层必须有独立证据。

### 1.3 静态/离线通过不等于私有 E2E

- **错误认识**：源码测试、纯策略单测、编译或包展开通过即可关闭 Scene、触摸、导航问题。
- **后果**：结构合同正确，但设备仍可能因 owner、时序、ABI 或系统手势失败。
- **当前规则**：离线只声明它实际覆盖的边界；私有行为必须绑定当前候选设备证据。

### 1.4 错误信息必须指向真实失败

- **错误认识**：历史候选名可以永久留在测试错误文本和 version gate 中。
- **后果**：`0.8.8-252` 曾因 `0.8.8-200` 断言失败，却提示“191/180 boundary”，浪费定位时间；精确 revision gate 现已移除并有防回归检查。
- **当前规则**：长期行为测试不绑定一次性候选版本；错误文本描述当前断言，而不是产生它的历史任务。

### 1.5 没有连续日志就不能补造时间线

- **错误认识**：事后截图、用户描述或另一个时间段的日志可以拼成同一轮证据。
- **后果**：加载身份、操作和结果可能属于不同进程 generation 或不同候选。
- **当前规则**：采集必须覆盖操作前后；不覆盖就标记证据缺口，不从其他材料推断缺失事件。

### 1.6 USB 实时日志会丢行

- **错误认识**：`idevicesyslog` 管道采到的 `[MeiFlow]` 行就是这段时间的全部日志。
- **后果**：2026-10-14 的多次录屏对照中，本应约 2000 行 / 分钟的窗口只收到 3–34 行；`sbreload` 后采集还会停住。多次分析因此对着空窗口推理。
- **当前规则**：分析前先数该窗口每分钟的 `[MeiFlow]` 行数，只有几十行就判定采集丢失、请用户重做；`sbreload` 后重启采集。需要完整证据时用诊断服务（LoggingSupport）采集。

## 2. 进程、锁与 IPC

### 2.1 广注入必须窄启动

- **错误认识**：`com.apple.UIKit` filter 可以让所有 App 执行相同初始化。
- **后果**：普通 App 可能触发平台私有类扫描、Store、server 或高风险 hook。
- **当前规则**：`%ctor` 先分 SpringBoard/普通 App/平台 App；平台再校验 exact bundle、process 和非 extension。

### 2.2 不能持状态锁调用 loader 或外部运行时

- **错误认识**：在 `@synchronized` 内执行 `dlopen`、`dlsym`、libSandy profile apply 或可能重入的 UIKit 最安全。
- **后果**：微信启动阶段曾出现约 20 秒 watchdog，根因是 profile loader/初始化重入和锁竞争。
- **当前规则**：锁只保护 flags、handles 和内存状态；外部加载/调用在锁外，并用独立 in-flight gate 合并。

### 2.3 Darwin notification 不是消息队列

- **错误认识**：每次 Darwin post 都对应一个可靠 payload。
- **后果**：通知可合并或丢失，客户端无法靠通知次数重建状态。
- **当前规则**：Darwin 只唤醒；真实事件有 sequence、有界缓存、CFMessagePort fetch 和幂等校验。
- **例**：420 的 QQ 收付款请求只靠一次 post，QQ 进程若晚于 post 才注册监听就收不到。421 起 SpringBoard 先把发出时间写进该名字的 notify state（常驻持有 token，否则无人持有时状态会丢），App 注册时补读，并按时间戳在进程内只执行一次。

### 2.4 request 大小和 response 大小必须分别闭合

- **错误认识**：扩大客户端 decode 上限就能修复大型 rebind。
- **后果**：服务端仍按小控制消息上限编码 reply，导致大集合在另一侧失败。
- **当前规则**：每个 op 明确 request/response 各自上限，编码端和解码端同时测试边界。

### 2.5 新旧 transport 不能拆分 producer/consumer

- **错误认识**：显示迁到新通道后，通知、未读或激活可以继续使用旧 Store。
- **后果**：Dock 曾看见新 snapshot，但通知写旧状态、SmallWindow 查旧 handle、旧 client 又没有启动，形成 split-brain；当前 QQ/微信通知已改为 current-generation challenge 路线。
- **当前规则**：一次迁移必须同时核对 client start、server state、snapshot、identity lookup、unread、activation、ACK、设置和测试；旧通道不得隐式 fallback。

### 2.6 系统 notification thread 不等于 App 会话身份

- **错误认识**：SpringBoard 的 `threadIdentifier`、bulletin ID 或 communication notification 外壳必然包含 App 的 peer UIN/username。
- **后果**：QQ 9.3.50.604 中，19 位 thread 与 62 条 current inventory 的 `peerUid/peerUin/contactId` 均不相等；继续做子串或同长度猜测只能造成误路由。
- **当前规则**：先证明 identity 在哪个进程产生。若只存在 Notification Service 原始 payload，就在 exact extension 内转换为不可逆 pseudonym；SpringBoard 不读取原值，不从系统标识猜 App 身份。

### 2.7 Communication intent 存在不等于携带内部 username

- **错误认识**：微信 Notification Service 创建了 `INSendMessageIntent`，SpringBoard 就一定能从 intent 外壳取到与 `internalUsername` 相等的 identity。
- **后果**：8.0.76.36 实机中 5 个外壳 token 对 263 条 current records 连续 `not-found`；即使 inventory 和 route 都 ready，Router 也永远不会被调用。
- **当前规则**：同时核对 intent 构造参数和 extension 原始 userInfo。当前二进制显示 inner `ChatMessageIntentHandler` 从 `userInfo[@"u"]` 取 username、但不把它写入 `conversationIdentifier/contactIdentifier`；修复必须从 exact extension producer 取证，不得继续扩大 SpringBoard 字符串猜测。

## 3. QuickReply 与 Dock

### 3.1 App version/build 不是 ABI 合同

- **错误认识**：版本号匹配就可以直接调用私有 selector，或不读版本就等于完全 versionless。
- **后果**：相同版本可能有不同 image/实现，固定 offset 仍可能暗中把路线锁到单一 build。
- **当前规则**：明确检查 class、direct owner、types、arguments、image、dispatch；若 offset 仍参与则写明 offset-gated。

### 3.2 一个私有对象实例不等于稳定业务会话

- **错误认识**：联系人/model 指针可作为跨刷新或跨进程身份。
- **后果**：同一会话出现重复头像，旧 weak object 又导致点击失败。
- **当前规则**：App 内用经过验证的业务身份建立 process-local record；跨进程只使用当前 generation handle；长期固定/黑名单使用平台稳定 pseudonym。

### 3.3 Store 视觉不等于当前 App 可激活

- **错误认识**：SpringBoard 有头像和 handle 就能恢复可点击 Dock。
- **后果**：App 重启后原生对象、navigation 和 manager 已失效，但旧头像仍看起来可用。
- **当前规则**：当前 generation 完整 rebind/live snapshot 前清空并禁点；持久数据不冒充当前 App ready。

### 3.4 空或部分 inventory 不能无条件清除真值

- **错误认识**：任意零候选都表示用户账号确实没有会话。
- **后果**：私有 getter/过滤错误会擦除上一轮完整状态。
- **当前规则**：区分权威空集合、合同失败和部分失败；没有单独证明的空账号合同就 fail-closed。

### 3.5 in-flight gate 不能静默丢状态

- **错误认识**：publication 进行中直接 return 即可防并发。
- **后果**：期间到达的最新 inventory、头像或未读永远不发布，除非另一个事件偶然触发。
- **当前规则**：single-flight 必须配 latest-wins pending；completion 后发布最新状态，不排队过时中间态。最终 inventory 必须完整，不代表首屏必须等待全量分页；抖音先发布当前进程已验证的 first-page prefix，final-full 继续独占完整计数和 stale cleanup，两阶段仍由同一个 pending 机制收敛。

### 3.6 ACK 不等于命令已发送

- **错误认识**：transport send 成功、selector 返回或页面对象出现即可正 ACK。
- **后果**：Dock 提前改变蓝圈，实际聊天仍是旧目标或导航栈已经异常。
- **当前规则**：ACK 等待目标身份、navigation、window、scene、stack 和可见状态 settle；超时或任一不符均负 ACK。

### 3.7 ChatList 不是通用 Dock 路由器

- **错误认识**：可以程序化切 Tab、构造 cell、选择 row 或 reset root 来模拟用户点击。
- **后果**：非消息 Tab 闪现列表、返回栈被破坏、离屏 cell 和业务模型不同步。
- **当前规则**：ChatList 只作库存/顺序/头像/手工观察；Dock 使用各平台独立验证的高层原生路线，能力不足就拒绝。

### 3.8 平台私有 ABI 不可互相复制

- **错误认识**：抖音 high-level transfer 成功后可套到 QQ/微信。
- **后果**：相同概念在三个 App 中具有不同 receiver、模型、导航和返回语义。
- **当前规则**：共享值状态机，不共享未经各平台设备证实的 selector/type/offset/route。

### 3.9 固定、常用、未读和原生顺序不能混为一体

- **错误认识**：activation count 可以同时代表“常用”和原生列表顺序。
- **后果**：点击会重排 Dock，固定/黑名单去重出现副本。
- **当前规则**：黑名单先过滤，一个固定项置顶，其他严格保留原生顺序；点击、selected、unread 不排序。

### 3.10 设置页不能把展示数据变成长久身份

- **错误认识**：为恢复黑名单 UI，可以把头像、昵称或 raw username 写入 Preferences。
- **后果**：数据过期、账号串用，并扩大隐私和迁移面。
- **当前规则**：QQ/微信长期只保存 key ID 和 pseudonym；预览临时读取当前 live snapshot。

### 3.11 同名 identity 字段不代表同一通知格式

- **错误认识**：二进制里存在 `QQAVAPNSInfo.fromUin/isGroup`，普通 QQ 好友通知就可以直接读取同名字段。
- **后果**：把 AV 通知至少四段的 `acme` 合同套到两段 protobuf 或三段普通消息，轻则持续 `not-found`，重则把时间戳/route 当成会话身份；历史样本记录过 AV `%10` 规则把好友样本错判为群，本轮未重新运行设备验证。
- **当前规则**：先按 `NotificationService` 实际分支区分两段 protobuf、三段普通样本和至少四段 AV。三段第 0 段只转换为 pseudonym；主 QQ 必须在当前全部 C2C+群 inventory 上唯一匹配并检查 `chatType`。只放行 resolver `matched` 且唯一 `chatType=1/2` 的 record，C2C/群再各走自己的原生 route；所有不一致组合继续 fail-closed。

### 3.12 `rebindComplete` 不代表通知目标已进入 inventory

- **错误认识**：冷启动快照只要有当前 generation、正 revision 和 `rebindComplete=1`，第一次 `not-found` 就是终态。
- **后果**：QQ `0.8.8-252` 在 `revision=1/items=0` 时消费 challenge 并终结 intent；真实 20/62 条 inventory 紧随其后到达，冷启动因而不进入对应会话。
- **当前规则**：`not-found` 在同 request 的 TTL 内只转为“等待更高 revision”；同 revision 不忙轮询，不重建 challenge，不跨 generation。只有更高 revision 到达才重发同一受限 lookup。不能只依赖 Darwin 通知；server reply 必须返回严格 Boolean `notificationLookupReady`，让刚完成 publication 的 App 直接 fetch。

### 3.13 正匹配转入 activation 也不能只靠 Darwin

- **错误认识**：lookup 已经返回唯一 current record，server 再 post 一次 Darwin 就足以可靠交付 activation。
- **后果**：server 虽已把 pending command 原子转换为 activation 并返回 `nextCommand=activation`，App 若忽略该类型化回复，仍可能因 Darwin 唤醒丢失而让同一冷启动请求超时；QQ 某次成功不能把这种时序提升为可靠合同。
- **当前规则**：client 只在 ACK 的 `nextCommand` 精确等于 `activation` 时，先清除 lookup active request，再在同一串行 transport queue 直接 fetch；Darwin 只作冗余唤醒，active request ID 防止重复执行。

### 3.14 到达遍历深度不等于发生截断

- **错误认识**：对象图一到最大深度就应设置 `traversalTruncated=1`。
- **后果**：即使唯一合法 envelope 已在较浅层找到，只要边界处存在一个无子节点叶对象，banner challenge 仍被错误丢弃。
- **当前规则**：深度边界只在仍存在固定白名单可遍历子节点时标记 truncated；无子节点叶对象正常结束。任何真正越界的隐藏 envelope 仍失败关闭。

### 3.15 微信在后台时发的通知不经过通知扩展

- **错误认识**：微信的每条消息通知都经过通知扩展，都带身份信封。
- **后果**：2026-10-15 设备日志：微信被系统回收后收到的消息走推送，扩展附加信封，下拉一次匹配（`tokens=1`）；微信仍在后台时，消息走微信自己的连接，微信进程直接发本地通知，扩展完全不运行，通知没有信封，SpringBoard 退回通用字段令牌（`tokens=4/5`），微信 275 条会话一个也对不上，4 秒后 `timed-out`，小窗显示“暂未定位到会话”。看起来是“偶发”，其实取决于微信当时是否还活着。
- **当前规则**：信封要覆盖通知的两个来源：推送由扩展附加，本地通知由微信主进程在 `addNotificationRequest:` 时附加（412）。

### 3.16 认对了会话，却在“确认到达”和“清单刷新”上误判失败

- **错误认识**：只要匹配严格、确认严格，失败提示就是可信的。
- **后果**：2026-10-15 设备日志：QQ 匹配成功、跳转已执行、80 毫秒后目标聊天页已出现且会话标识吻合，但确认要求“恰好等于自选的当前可见页”（QQ 的聊天页套在容器里），只在跳转后和 2 秒期限两点检查，结果判 `settle-failed` 并在已打开的会话上提示“暂未定位到会话”。另有两处竞态：微信每次清单发布开始就清空句柄映射与身份记录，期间的查询得到 `not-ready`、命令得到 `unknown-session`，且 SpringBoard 把 `not-ready` 当作失败终结；QQ / 抖音只在发布确认且清单未变时才采用新句柄，新消息到达后立即下拉会落进空档。
- **当前规则**（414）：认会话保持严格；可随下一次清单版本改变的回答一律等待重发；确认到达以“目标聊天页在屏幕上且是导航栈顶层”为准，3 秒内持续检查，未就绪先等待；发布期间保留已接受的映射；已执行跳转但未确认的不提示。

### 3.17 拒绝快捷回复展开后，横幅会留在原位

- **错误认识**：在 `shouldTransitionToStage:` 里回答 NO 就等于横幅消失。
- **后果**：下拉是系统“展开为快捷回复”的手势；回答 NO 只是拒绝展开，横幅弹回并按“刚被操作过”重新计时，约 1.5 秒后才走（用户在未装 MeiFlow 时下拉会直接看到快捷回复，可对照）。413 只调横幅位的 `withdrawNotificationRequest:`，日志 `withdrawn=1` 但横幅照旧停留，说明该接口不收起正在显示的横幅。
- **当前规则**：拒绝展开后须让横幅位收起被下拉的那条横幅，并强制越过“粘住”（416：`_dismissPresentedBannerAnimated:reason:forceIfSticky:`，精确签名校验、比对当前呈现的请求、等手指松开）。415 的 BannerKit revoke 在 iOS 17.1.1 上用不上：横幅对象 `NCNotificationShortLookViewController` 没有 requester / request 标识，横幅位也不持有 `SBBannerManager`。设备日志确认下拉请求的阶段是 `notificationViewController.presentingStage.longLook`，上滑划掉横幅不经过这个入口。取证期间运行时可用的方法与成员名以有界分段日志记录（单行长日志容易被采集丢失）；路径确定后 422 删除了这份转储，横幅阶段日志只在详细诊断日志打开时输出。

### 3.18 设置页按钮的 action 必须和方法名逐字一致

- **错误认识**：plist 写 `action = foo`，代码里写 `- (void)foo:(PSSpecifier *)specifier` 也能被调用。
- **后果**：417 的“更换小熊猫图标 / 恢复默认小熊猫”点了没有任何反应：`foo` 与 `foo:` 是两个不同的选择子，Preferences 找不到就静默忽略，不报错也不崩溃；源码测试只查了“方法存在”。
- **当前规则**：本页按钮一律用无参数方法、plist 不带冒号；`MFSettingsActionSelectorTests` 校验所有 plist 的 action / get / set 都有完全同名的方法。

### 3.19 弹幕保留的通知对象和下拉的横幅对象不是同一种

- **错误认识**：从通知取会话线索的函数，对下拉的横幅（`requestPresenter` → `NCNotificationRequest`）和弹幕保留的通知（`BBBulletin`）都适用。
- **后果**：422 上点按抖音弹幕只打开抖音，提示“暂未定位到会话”：抖音按 thread 找会话，读的是 `threadIdentifier`，`BBBulletin` 上同一个值叫 `threadID`，读不到就退成只开 App。QQ / 微信走身份信封的通用遍历，所以只有抖音出问题。
- **当前规则**：取通知字段时同时考虑这两种对象（423：先 `threadIdentifier` 再 `threadID`），并保留与后台通知相同的兜底匹配；新增入口时用 `BBBulletin` 形状的假对象做行为测试（`MFNotificationThreadIdentifierTests`）。

### 3.20 平台能力散在多处白名单里，加一个平台要逐处放开

- **错误认识**：服务端接受了抖音的实时清单，抖音就用上了整套 live-v2 与挑战链路。
- **后果**：425 开发中，抖音需要放开的平台判断分散在 7 处：服务端实时发布、黑名单预览、挑战登记，客户端发布与应答，挑战域（`MFNotificationChallengeDomain`），以及小窗服务的“按挑战激活”（`MFSmallWindowBundleUsesLiveNotificationChallenge`）。挑战域漏了，抖音就生成不出令牌；小窗那处漏了，挑战 ID 会被当成句柄去查。两处都不会崩溃，只会表现为“暂未定位到会话”。
- **当前规则**：加平台或改平台能力时，按“只认微信 / QQ”的写法全仓搜一遍；用跨两端的往返测试锁住（SpringBoard 生成令牌 → App 端匹配，`run_notification_conversation_lookup.sh`），这比单元测试更容易抓到漏掉的白名单。

### 3.21 持久化兜底会掩盖“全有或全无”的加载缺陷

- **错误认识**：抖音 425 前 Dock 能显示全部会话，说明它的全量加载是可靠的。
- **后果**：425 去掉 SpringBoard 的明文 Store 后，冷启动的抖音 Dock 只剩约 20 个。抖音自己先只加载首屏；全量提交要求计数完全对齐、分页耗尽、每个会话都读得懂，任何一项不满足就整份放弃。这个缺陷一直存在，只是被 Store 里的历史全集挡住了。
- **当前规则**：去掉一层持久化前，先确认它挡住了什么。清单类数据应逐项合并、只在来源明确“已全部加载”时删除，不要整份放弃；需要冷启动立即完整时，在数据所属的进程内缓存（426：抖音容器内的 `MFDouyinInventoryCache`），不要回到 SpringBoard 落盘。

## 4. Scene、Surface 与窗口

### 4.1 App 启动、Scene foreground 和 live Surface 是三件事

- **错误认识**：进程存在或 Scene foreground 就能提交小窗。
- **后果**：Shell 已显示，但 host 里仍是启动卡、空层或旧 remote layer。
- **当前规则**：Scene acquisition、HostedSession、client layer readiness、owner authority 和 Shell reveal 分别验证。

### 4.2 第二个 App `UIWindow` 不能承载跨进程 Scene

- **错误认识**：在目标 App 创建额外 window 可以做全局悬浮内容。
- **后果**：破坏宿主 Scene/window 拓扑、key window、键盘和触摸。
- **当前规则**：App 侧 Barrage 只用已有 window；真实 App 小窗由 SpringBoard 承载 system-owned Scene。

### 4.3 截图不等于真实 underlay

- **错误认识**：全屏 Home/App 截图可以保持下面仍可交互。
- **后果**：像素看似正确，但真实 Workspace/input owner 已改变，透明根视图还可能吞触摸。
- **当前规则**：通过 Scene acquisition/underlay restoration 保持真实 owner；启动占位仅限小窗卡片且不可交互。

### 4.4 方向正确不等于坐标和 owner 正确

- **错误认识**：拿到一个横屏 bounds 就可以让所有 Scene、Shell 和手势共用。
- **后果**：client、host、display basis 属于不同坐标系，出现二次旋转、裁剪或命中偏移。
- **当前规则**：分别记录 physical display、target native Scene、host 和 Shell；只在明确边界做坐标映射。

### 4.5 跨方向 Direct 不是安全 fallback

- **错误认识**：warm/cold Bootstrap 失败后回到 Direct 至少能显示。
- **后果**：目标 App 仍保持旧 native orientation，Shell 黑屏或 Surface readiness 超时。
- **当前规则**：禁止在强制跨方向合同失败后回落泛用 Direct。当前原生 DirectExistingScene/DirectColdScene 有独立的 exact identity、underlay、方向及 settings 合同，成立时可优先选用；旧 Bootstrap 失败不授权这些原生路线，旧“只能 Bootstrap”也不再是全局约束。

### 4.6 consumer/reservation 必须早于 Workspace 激活

- **错误认识**：等 App 已经全屏后再查 source Presenter 也来得及。
- **后果**：关键 assignment 发生在观察者安装之前，之后只能看到结果，拿不到可交接 source。
- **当前规则**：warm 预登记 exact consumer，cold 预登记 bundle reservation；随后才允许正常 Workspace launch。

### 4.7 make-before-break 必须等待 target 和 source 会合

- **错误认识**：拿到 target 就可以立即释放 source，或恢复 underlay 就可以 Reveal。
- **后果**：短暂全屏、黑帧、Home/App owner 抖动或 remote layer 被系统收回。
- **当前规则**：target acquired、expected underlay stable、source release 和 client layer ready 同属一个 transaction gate。

### 4.8 启动占位不能冒充成功

- **错误认识**：只要卡片里有 App 图标/快照，等待多久都算小窗已开。
- **后果**：真实 Surface 已失败，用户仍看到不可交互假内容。
- **当前规则**：占位与 stable session 分离；失败或 timeout 立即移除，报告真实失败。

### 4.9 input region 必须跟最终几何

- **错误认识**：手势热区可以固定在主屏幕坐标，或移除可视 debug 层就等于移除 hit area。
- **后果**：旋转、Mini、EdgeHidden 或键盘状态下命中偏移，透明区域仍截获触摸。
- **当前规则**：视觉 frame、交互 frame 和 system-global recognizer 都从当前 display/presentation geometry 计算并单独撤销。

### 4.10 关闭视觉和后台事务分离

- **错误认识**：隐藏五秒后再处理 App，等价于立即关闭且可恢复。
- **后果**：App 继续前台运行、音频继续、下一 intent 被 transition gate 卡住。
- **当前规则**：先同步 detach 视觉/输入，再有界提交系统后台或 retained task；入口可以安全排队但不能丢弃。

### 4.11 key window 不等于 AppSwitcher authority

- **错误认识**：看到 `SBMainSwitcherWindow` key/visible 即可隐藏或恢复所有 Shell。
- **后果**：retained window 或短暂 key 变化导致 Launcher/小窗错误隐藏。
- **当前规则**：key/visible 只是旁证；结合真实 switcher state、transition、front-display 和当前 presenter 身份。

### 4.12 锁屏状态未知不能 fail-open

- **错误认识**：私有锁屏 getter 缺失/异常可以按“未锁定”处理。
- **后果**：通知下拉、Launcher 或输入可能在锁屏状态接管。
- **当前规则**：锁状态为 unlocked/locked/unresolved 三态，只有明确 unlocked 才允许新交互。

### 4.13 SpringBoard 里的几个“看起来可用”的信号并不可用

- **错误认识**：可以用 `UIDevice.currentDevice.orientation`、SpringBoard 主 Scene 的 `statusBarManager.statusBarHidden`，或 `SBFloatingDockWindow` 是否可见，判断显示方向、状态栏和 Dock 是否已收起。
- **后果**：2026-10-14 调试 376–386 时逐一试过，均失败：SpringBoard 内的 `UIDevice` 方向恒为竖屏；全屏 App 隐藏状态栏时 `statusBarHidden` 也不变；`SBFloatingDockWindow`（level 25，内容视图是全屏 `SBFTouchPassThroughView`）在全屏 App 下始终 `hidden=NO alpha=1`。另：MeiFlow 的无动画全屏激活后，SpringBoard 约 0.5 秒才收起状态栏和 Dock，用帘幕盖住这么久会让 App 帧停住；`sbreload` 后首次激活约 1 秒；推迟系统手势的游戏中第一次上滑只显示 Home 条，此时没有进行中的系统 Home 手势。
- **当前规则**：方向用 MeiFlow 自己观察到的横屏主显示方向（`MFLastLandscapeMainDisplayInterfaceOrientation`）或缩小手势的 `sourceRotation`；“系统 chrome 是否收起”目前没有可用信号，帘幕保持短；Full → Mini 只有在系统手势确实在进行时才续接 Home（`MFFullscreenShrinkTakeover systemGestureInFlight`），否则自己请求回桌面。

### 4.14 Scene 交接目标要在同一次前台会话内取

- **错误认识**：早先捕获的 layer target 或系统宿主的 context，可以在之后的交接中直接匹配 `FBSceneLayer.contextID`。
- **后果**：App 每次回前台都会重建窗口 context，早期目标很少再匹配；系统宿主的 context 只在同一次前台会话内等于某一层。整 Scene presenter（`createPresenterWithIdentifier:`）能激活，但收不到 `_UIScenePresenterOwner` 赋值（约 0.56 秒超时）；该版本的 `_UIScenePresenter` 也没有 `layerTarget`。
- **当前规则**：多层 App 走基础层的单层 presenter（活宿主正在显示的层 → level 最低的层 → 第一层）；目标在交接当下从当前 Scene 读取。

## 5. 键盘

### 5.1 键盘不能继承 App 卡片整体 transform

- **错误认识**：把 keyboard host 放进 App content view 后一起缩放即可。
- **后果**：键盘发生二次缩放、偏移和错误命中。
- **当前规则**：键盘 carrier 使用独立屏幕 viewport 和一次 scale，原 transform 只用于恢复。

### 5.2 第一帧 keyboard host 不一定是正式 frame

- **错误认识**：首次看到的几十点底部条就是最终键盘。
- **后果**：carrier 挂载临时 host，后续正式 frame 到达后仍使用旧几何。
- **当前规则**：frame、host identity、Scene/generation 和稳定尺寸共同决定挂载；系统收回后只做有界重获。

### 5.3 正确目标不代表其他 Scene 不会避让

- **错误认识**：只要 carrier 显示在目标小窗，其他 App 就不会收到键盘几何影响。
- **后果**：非目标 Scene 仍执行 UIKit keyboard avoidance。
- **当前规则**：App client 只在 exact bundle/Scene/generation 下改写屏幕参考和 intersection；其他 Scene 返回原值。

## 6. 构建、测试与发布

### 6.1 旧构建产物不能证明当前工作树

- **错误认识**：`packages/` 有一个新文件或 `.theos` 时间较新即可交付。
- **后果**：包内容来自旧源码，control、UUID 或 dylib 不匹配。
- **当前规则**：从当前工作树的无空格临时副本构建，展开包核对 control、架构、依赖、payload 和二进制身份。

### 6.2 上传、安装、重载和运行是四个阶段

- **错误认识**：SCP 成功或执行过 `dpkg -i` 就表示新 dylib 已运行。
- **后果**：设备仍加载旧包/旧进程，采集结果被误归给新候选。
- **当前规则**：分别核对远端文件、已安装版本、SpringBoard 新 PID/加载身份和业务日志。

### 6.3 源码字符串测试不能代替集成关系

- **错误认识**：只要新 API 和旧 API 字符串都存在，迁移就完整。
- **后果**：notification source test 通过，但 producer 和 consumer 实际使用不同 transport。
- **当前规则**：跨组件迁移测试必须验证配对和禁止分支，而不只是分别 `grep` 某个符号。

### 6.4 不为“保留历史”编译不可达代码

- **错误认识**：把旧 observer/probe 留在 Makefile 最安全，即使从不启动。
- **后果**：二进制、测试和架构阅读持续携带失效路线。
- **当前规则**：历史由 Git 和精简 PITFALLS 保存；确认无生产调用者后，用独立变更删除编译项和对应历史测试。

## 7. 历次审查形成的规则

### 7.1 去重状态必须与发送结果区分

`MFAppSceneStatePublisher` 先记录本地样本，再异步向 bridge 发送。profile 正在申请、port 不存在或发送失败时，该样本可能从未到达服务端；后续相同样本却被去重。待发状态、已接受状态和已看到状态不是一回事。恢复机制应有界并保留最新样本，不能用重启 App 代替交付合同。

### 7.2 屏蔽迟到回调不等于取消外部动作

Workspace 请求在串行队列等待时，generation 可以先失效。只在调用返回后比 generation，仍会执行过期系统动作。发送前需统一仲裁；已经发出的私有调用不能靠本地 generation 撤回。258 审查曾在 rollback 和 close 发现此缺口；259 将可选恢复接入发送前 gate，见当前业务合同。

### 7.3 单批上限与进程累计上限分别建模

每个 snapshot 只有一条会话，仍可经长期更替耗尽累计 registry 的 4096 槽位。客户端 key/record 与服务端 record/handle 的回收必须共同考虑 revision、在途 activation 和迟到 reply，不能只删除一侧字典。

### 7.4 空列表不是一种单一状态

冷启动未就绪、读取失败、完整枚举后确实为空、全部隐藏是不同状态。禁止把意外空值直接清库，也不能永久保留旧快照并继续宣称它是当前有效 inventory。应分别定义权威空更新与不可用状态。

以上来自 258 的离线复现，259 的对应源码修复与正向回归另见验证记录；未宣称设备已复现或验证修复。

### 7.5 不同消息路径可以改写同一份远端状态

抖音全量 publication 和 unread delta 各自正确去重，不能推出两者交错也正确。全量的退避重试可能在较新增量之后重放旧快照；增量也会使更早的全量确认失去去重资格。270 用共享在途准入覆盖整个发送/重试生命周期，并把原生已知值与交付 dirty 分开。测试必须交错两条真实 producer 方法，包括无变化重扫和新原生已读，不能只单测 ACK。

### 7.6 连接恢复同时影响认证、映射和去重证据

缓存 nonce 有效格式不表示服务端仍认识它。270 的 hello 由就绪、前台和明确 session-invalid 事件触发；连接变化同时使旧确认、handle 和旧 completion 失效。微信还撤销旧排队库存再原生重读。首次连接已经在途的发布必须保留资格，不能用恢复逻辑打断首批通知映射。离线尝试有界，不以周期心跳掩盖缓存失效问题。强制 hello 暂时失败时保留原认证 tuple，不以清空 nonce 的方式让既有 ACK 失去认证。

以上 270 规则有当前生产方法的受控复现与回归；真实 App/SpringBoard 重启和唤醒时序仍需设备验收。

### 7.7 返回重试回执，不重新执行已处理批次

客户端单飞只能约束客户端的两条发布路径。服务端在两次尝试之间还会接收通知或 ACK。271 为抖音 legacy publication 冻结逻辑 revision；同批只返回原 mapping，不重写 Store 或广播旧 snapshot。下一批可以更新，过旧/分歧回放不能更新。不要把服务端 snapshot revision 当作客户端批次编号。

### 7.8 相同值的新事件与无效新意图分别判断

未读本来就是 YES，新的正未读仍可能晚于一个在途 activation；不能因为显示值不变，就让迟到 ACK 把新消息清掉。271 的命令标记与显示是否需要广播分开。相反，新的用户请求如果 target、capability、库存或 challenge 期限不成立，就不能先取消已经受理的后台工作。

### 7.9 测试结果必须回到真实入口核对

QQ/微信的已解析未读 API 能处理一个更新，不代表 bulletin 在忙碌时一定能完成 lookup。271 已记录单槽即时尝试的接线边界；跨通道首次投递的采样先后也不由 publicationRevision 证明。真实 server/Store 测试、本机调用片段和设备通知链分别陈述。

### 7.10 连接正确性覆盖执行前与结果返回

一个命令领取时有效，不表示它排到主队列时仍属于当前服务端。272 在执行前和 ACK 链绑定捕获的 nonce；已执行的动作保持占用至回调，不能通过提前释放本地槽来伪造取消。原有主队列 TTL 检查不应被重复登记为新发现。

### 7.11 UI 结果过时，不等于资源清理也应跳过

准备 challenge 后可能没有入队或受理；八槽池会被这些条目占满，阻止后续有效通知。272 让拒绝和终态配对清理。旧 terminal callback 在 UI generation 检查之前释放自己的 prepared entry，消费后的命令材料保持独立。

### 7.12 事件游标和期限必须跨完整交付链

进程内 sequence 不能直接跨服务端重启比较。272 的弹幕请求/回执携带服务端 UUID，旧队列批次在已知连接变化后失效。服务端筛选时未过期，不代表主队列执行时仍有效；原期限保留到逐项交付，队列延迟不续期。

### 7.13 收据不能替代接收端的新采样请求

客户端曾成功发送过相同几何，不意味着重建后的服务端仍保存它。273 在服务端启动和 App 激活时请求新采样，保留普通事件去重；没有给旧样本修改时间再重发，也没有把 CFMessagePort 成功当作 Scene readiness。

### 7.14 每个可能阻塞的发送前边界都要重查

profile 返回后做过检查，不能覆盖之后的端口查找。273 复现了查找期间新样本到达和旧样本超过 1.5 秒期限，当前在端口获取后重新读取最新待发数据并检查原预算；端口释放与 IPC 仍在状态锁之外。

### 7.15 owner 状态读取失败需要有界恢复

键盘状态只拉取一次，临时失败就可能长时间保留旧外置 owner。273 合并等待期内的请求并最多读取四次；服务端启动和 App 激活可刷新，耗尽后停止等下一事件。新重试每次读当前状态，不重放失败时捕获的旧 owner，也不把未知强制变为 inactive。

### 7.16 排队关闭需要原实例，Closing 不等于能重新开始关闭

入队时验证过当前 worker，不能证明出队时仍是同一个。274 让关闭保存 record/context 标识；相同 bundle 新实例不继承旧关闭。已处于 Closing 的 coordinator 会直接返回，队列不能先领取新的 router slot 再进入这条无完成回调的路径。

### 7.17 UI 发布也是外部调用边界

pending snapshot 会调用宿主并触发布局/可见性工作。274 在这些调用后重查宿主与目标，提交代确保旧返回不清新 pending。弹窗也必须保留原 guarded handler，不能在确认时动态取得后来绑定的权限。

### 7.18 可见性应提交最终布局结果

想显示不等于已经能显示。273 的 Dock 会先报告可见，再因映射/几何失败隐藏，Launcher 却继续压住 App rail。274 将可见性变更放到结果确定后，失败和恢复均有联动回归。

### 7.19 展示更新不等于待执行命令已经撤销

275 修正两处遗漏：抖音 legacy 新列表已经移除目标，服务端却仍保存旧 activation；Dock 偏好已隐藏目标，未派发命令却未取消。库存能力由服务端统一复核，用户 Dock 黑名单由 Coordinator 重载时撤销自己的请求，两者不能混为一套名单。已经派发的原生操作保持占用至 ACK/TTL，不能把本地取消描述为撤回系统调用。

### 7.20 取消已存在的恢复，还要阻止迟到清理再次创建恢复

276 的失败对照覆盖两个时间窗口：旧恢复已排队时，新角色/关闭必须取消其 gate；旧 Presenter 仍在释放时，新意图可能先进入队列，稍后的恢复入口必须再次判断。取消回调可能同步完成旧报告并触发 drain，必须先写入替代角色或关闭请求，之后不再覆盖已推进状态。原全屏恢复与 bootstrap 底层恢复遵循相同规则，保留一次终态清理，不能将已发出 Workspace 调用描述为已撤回。

### 7.21 永久 owner 退出不能只等待最终清理报告

277 的旧实现对照证明：已接受外部接管后，迟到导航回执仍能输出 exactConversationRouted=1，因为通知 generation/字段还保留。接管和精确 Scene 销毁必须在永久退出被确认时就调用既有通知终结方法，不把异步 Presenter 清理完成当作撤销命令和结果归属的唯一时点。外部接管是 superseded，Scene 销毁是 failed；transport 对已 fetch 命令的 ACK 接受，不等于已结束的业务请求重新成功。

### 7.22 全屏请求的回调失效不能代替调用前取消

278 的清除事务和观察超时对照均证明：旧全屏 block 仍在 workspaceOpenQueue 中时，仅丢弃之后的返回不能阻止它调用系统打开 App。队列执行前必须取得同一次 handoff 的 gate；Context 清除/替换以及超时/已接管决策都取消未派发资格。取消应在决定不再需要调用时发生，不能等异步 Presenter 清理完成；已发出的调用仍只能隔离旧返回。

### 7.23 展示相同不能跳过原生对象重新绑定

279 的 Contact 和 manager 独立替换对照均证明：相同 items 使旧 unchanged 分支提前返回，实际 command handler 继续向私有路由传递旧对象。已确认 mapping 可以复用，但其对应的当前 Contact 和 manager 必须刷新。将映射校验抽成同一个函数供完成回调/本地刷新使用，避免两个分支对完整性与唯一性的规则分化；不能为刷新指针而重复发送全部头像。

### 7.24 完成标记不能同时代表多轮库存重试

280 对照复现了旧最后一次重试结束新轮次，以及启动定时器与前台刷新重复枚举。仅把 invocationFinished 重置为 NO 不会使旧 dispatch_after 失效；定时回调还必须携带刷新轮次。新事件经合并真正开始后推进轮次，旧回调在调用探测前返回，当前轮次仍按六次预算和事件恢复规则执行。

### 7.25 批量恢复也必须消费失败结果

281 的当前 Preferences 控制器中，live 单条恢复已有失败提示，但 live 恢复全部忽略返回值并清空预览，抖音恢复失败也静默返回。统一批量结果分支并共用错误提示后，只有接口报告成功才进入列表/预览清理。不能把按钮点击或函数返回当作持久化成功，也不能由调用方保留界面推导出底层写入已回滚。

### 7.26 异步预览必须对应当前黑名单集合

282 对照证明：先请求 A/B 预览，再恢复 A，迟到 A/B 会因包含非当前黑名单项而被严格行生成器整体拒绝，B 的单条恢复行也随之消失。应在控制器按当前成员过滤，再执行原严格校验；不能放宽协议校验或仅修改页脚数字。请求中收到的新刷新要保留，完成时重读平台/key/成员，并防止 reloadSpecifiers 重入后的重复续读。

### 7.27 视觉重排不能吞掉业务事务的完成权

301 当前分支的受控复现表明：全屏放大动画中发生显示 bounds 变化，VisualTransition 停止时清除旧 completion，新动画以 nil completion 收束，Service 的 Workspace 请求续作不再执行。驱动层“取消后不调用旧 block”本身合理，调用者却必须把原业务意图接到下一视觉段或明确终结。事务结果/期限应独立持有，重排只更新姿态；301 缺陷见审计 A01（`git show 7f9e8e8:docs/history/AUDIT-2026-09-08.md`）；302 由事务准备期限/就绪检查取代动画 completion 的业务所有权，详见302（`git show 7f9e8e8:docs/history/VALIDATION-2026-09-08-302.md`）。

### 7.28 重置请求被清除不代表所有自有数据都已清理

301 持久重置的受控失败样本为 completed=0、残留缓存仍在、pending=0。清 domain 会一起清掉 pending，而后续删除可能失败。必须区分发起、重载和清理完成，以一次 reset 的明确结果和可重试项目收束；301 失败反馈未闭环，见审计 A04（`git show 7f9e8e8:docs/history/AUDIT-2026-09-08.md`）；302 已加入同 ID 部分失败/重试和设置页结果。该复现仅在临时目录和独立测试偏好域执行，不是设备重置验收。

### 7.29 只挂在“下一个事件”上的清理，最后一批永远不清

- **错误认识**：状态在下一次入队 / 补发时顺手清理就够了。
- **后果**：1.0.4-011 前，弹幕合并器只在补发时清理发送者状态，一直直发的来源一条也不清（500 个发送者后仍是 500 个条目）；点按回查表只在登记下一条弹幕时清理过期通知，最后一批（最多 64 条通知对象）一直留在 SpringBoard 内存里。两处都不崩溃、不落盘，只是不释放。
- **当前规则**：带期限的状态要有自己的定时清理，定时器只在还有状态时存在；测试里用真实定时器核对“没有后续事件时也会释放”（`MFBarrageComposerTests` 的 idle release、`MFBarrageSpringBoardPipelineTests` 的 recall expiry），期限用编译期宏缩短（`MF_BARRAGE_RECENT_BULLETIN_SECONDS`）。
- **设备验证状态**：未上机；离线只证明对象被释放。

### 7.30 App 容器里的文件不归我们管：微信会清掉它不认识的目录

- **版本与范围**：1.0.4-003 至 1.0.4-011，微信假名密钥 `Library/Application Support/MeiFlowQuickReplyIdentity/wechat-pseudonym-material-v1.bin`。
- **直接证据**（iPhone 15 Pro，微信 8.0.80.34，2026-11-19）：密钥 14:51:18 生成；14:55:22 微信的磁盘扫描在 `Library/WechatPrivate/DiskUsageScan/FolderWrapCache` 里把该目录记为 0 个文件，同一秒建了 `tmp/DiskScanTrash/2026-11-19_14`；下一次启动（16:08:56）重新生成密钥，SpringBoard 随即清空固定项与黑名单。QQ、抖音同一套代码，密钥未动。
- **错误认识**：放进 App 自己的容器、排除备份，就是稳妥的持久化。
- **根因**：未抓到删除那一刻的日志；微信主程序里有按路径规则“should delete / move to trash and delete”的扫描器，时间与记录都对得上。
- **当前规则**：宿主 App 容器里的文件随时可能被宿主清理。不能丢的记录要在宿主清理不到的地方留副本（微信：自身 standard defaults + App Group 镜像），读取顺序固定、只有全部缺失才新建；加一种存放位置前先确认“重置所有设置”也会删它。
- **自动验证**：`sh tests/run_wechat_stable_session_pseudonym.sh`（文件被删、整个目录被删、只剩镜像、三处全空）。
- **设备验证状态**：修复未上机；待验：固定一个头像 → 等微信下一次扫描或手动删掉密钥文件 → 重开微信，彩虹圈仍在，日志 `wechat-pseudonym-material event=loaded origin=copy`。

### 7.31 采集里没有某行日志，不等于那件事没发生

- **版本与范围**：1.0.4-011 诊断采集，2026-11-19 排查抖音键盘直角。
- **错误认识**：采集到的日志里没有 `keyboard-externalization … active=1 bundle=抖音`，所以 SpringBoard 没有为抖音打开悬浮键盘。
- **直接证据**：抖音冷启动的 10 秒里，采集到的行数从每秒两千多掉到 256–512（128 的整数倍），SpringBoard 每秒只剩个位数行，而同一时段的会话历史记着完整的开窗事件；`sequenceGaps=0` 只统计采集器自己的序号。截图上抖音键盘的下边两角与微信是同一条 28 pt 圆弧，说明外置与客户端圆角都在工作。
- **当前规则**：用“没有某行”下结论前，先核对该时段每秒行数与同一时段的会话历史；能用屏幕像素或持久化状态交叉验证的，先交叉验证。
- **设备验证状态**：不涉及。

### 7.32 不要裁剪 UIKit 自己的键盘视图

- **版本与范围**：1.0.4-012，`Runtime/MFKeyboardClientRuntime.m` 给附属栏占位正下方的视图加上边圆角并 `masksToBounds`。
- **直接证据**：用户截图（2026-11-19，抖音评论框）键盘上边两角变圆，但底部一条被裁掉、下边两角成直角。UIKit 日志里该视图（`_UIKBCompatInputView`）高 241 pt，键盘本身高 278 pt：键盘画在这个视图的 bounds 之外。
- **错误认识**：键盘画在承载它的视图范围内，给这个视图加 `masksToBounds` 只影响圆角。
- **当前规则**：圆角与裁剪只加在 MeiFlow 一直在处理的那一层（`UIInputSetHostView`）上；需要从中间某个高度开始的圆角时，给这一层加遮罩（上边圆角、下边不封口），不改它的任何子视图。离线用例只能验证我们设置了什么，验证不了 UIKit 在视图范围外画了什么；涉及 UIKit 私有视图的改动先在真机上看一眼再发包。
- **自动验证**：`sh tests/MFKeyboardInputSetCornerTests.sh`（键盘自己的图层不被改动，遮罩向下不封口）。
- **设备验证状态**：1.0.4-012 的裁剪由用户截图确认；1.0.4-013 的遮罩未上机。

### 7.33 “全局保存”不等于“全局生效”：对象自己记着的值会盖过它

- **版本与范围**：至 1.0.4-012，`MFSmallWindowShellPresenter` 的迷你 / 贴边位置。存储键一直是全局的（`SmallWindowGeometry.Global.MiniCenterYRatio` / `MiniOnLeft`），用户看到的却是位置跟着 App 走。
- **根因**（源码）：每个 presenter 在挂载时读一次全局值，之后变成迷你窗时用的是自己内存里上次的 `compactCenter`；并且 `persistGeometry` 每次把这个 presenter 的全部数值（轻量位置 + 自己记着的迷你位置）一起写回，于是拖动 A 的轻量窗会用 A 的旧迷你位置覆盖 B 刚拖好的迷你位置，拖动迷你窗也会覆盖轻量位置。
- **当前规则**：共享的位置在“进入该形态”的那一刻重新读取；一个对象只写它当前所处形态的数值。给共享状态加新字段时，同时回答两个问题：谁在什么时候读、谁有资格写。
- **自动验证**：`sh tests/MFSmallWindowFormPositionTests.sh`（三个 presenter 共用一份存储，走真实的缩小 / 贴边 / 恢复 / 保存代码）。
- **设备验证状态**：未上机。

### 7.34 QQ 的打开入口各有各的导航行为：先在设备上试四种状态

- **版本与范围**：QQ 9.3.86（iPhone 15 Pro，iOS 17.1.1），2026-11-20，给 Dock 收录“我的电脑”时取证。
- **直接证据**（临时探针：被动记录 `pushViewController:`，再由触发文件调用候选入口，只记类名与布尔值，已卸载）：
  - 列表行的点击都从 `-[NTMsgListViewDeprecated collectionView:didSelectItemAtIndexPath:]` 进入各自的 Swift ViewModel / 事件处理类：我的电脑 → `DataLineAIOChat.DataLineAIOChatViewController`；频道 → `GuildNewHomeViewController`；服务号 → `PublicAccountTempAIO.PublicAccountAIOChatViewController`（`NTMsgListOfficialAccountUniversalSessionEventDefaultHandler onSelect:dataModel:`）；游戏消息盒 → `QQGameMsgAndContactsViewController`（`+[QMsgBoxService openGameMsgBoxWithTabType:…]`）；关联账号 → `QQMulAccountsAssistantVC`（`NTMsgListSideAccountHelperSessionEventHandler`）。
  - `[[FADataLineTransferMgr initWithUid:<我的电脑的 UID>] pushDatalineAIO]`：列表在前时压入“我的电脑”；别的聊天在前时先回到列表再压入（栈仍是“列表 > 我的电脑”）；已打开时重新压入一个；**联系人 Tab 在前时压入的是联系人 Tab 的导航栈，不切 Tab**。
  - “我的电脑”聊天页的 `getAIOChatContext`：chatType 8，peerUid 是 24 个字符的常量（等于列表行的 peerUid），peerUin 是 4 个字符的常量；列表行的 peerUin 是 0。
- **错误认识**：同一类“高层入口”的导航行为都一样，可以套用单聊 / 群聊那套“切到消息 Tab、记住原 Tab、回到列表时切回去”的流程。
- **当前规则**：新入口先在设备上试列表在前、聊天在前、目标已打开、其他 Tab 在前四种状态，再决定接入方式。不切 Tab 的入口不能进入“记住原 Tab”的流程（否则用户下次回到消息 Tab 会被切走），消息 Tab 不在前台时直接拒绝。入口按“类 + 选择子 + 类型编码”准入，形状变了就不调用。
- **未验证的候选**（其余 12 行要做时用）：`+[QMsgBoxService openGameMsgBox]`、`+[RemoteNotificationJumpManager jumpToAccountsAssistantVCWithBindUin:originType:]`、`+[GuildSubscribeJumpHelper openGuildInMessageTab:animated:]`、`+[RemoteNotificationCommonUtil jumpToAIOVC:originType:]`（服务号 / 临时会话）。
- **自动验证**：`sh tests/MFQQMyComputerDockTests.sh`。
- **设备验证状态**：入口本身已在设备上试过；MeiFlow 接入后的整条链路（Dock 点击 → 打开 → 蓝圈）未上机。

### 7.35 换锁对象时，类方法里的 `@synchronized (self)` 是同一把锁的另一种写法

- **版本与范围**：1.0.4-006 至 1.0.4-014，`Runtime/MFInterprocessBridgeCore.m`（2026-10-26 的“D4 第三步”，`afd1e52`）。
- **复现步骤**：`sh tests/MFBridgeCoreLockFamilyTests.sh`（真实单元 + ThreadSanitizer）。在 `afd1e52` 至 `9c83d06` 的代码上，前台状态信箱与键盘状态两个场景都报数据竞争；不带 sanitizer 连续发布 20,000 次，12 轮里 8 轮段错误。
- **直接证据**：ThreadSanitizer 报告里同一个属性的读与写各持有一把不同的锁——静态函数锁族状态对象，类方法锁类对象。
- **错误认识**：把 `@synchronized (MFInterprocessBridgeCore.class)` 全部换成族对象，就完成了“按族分锁”。
- **根因**：类方法里的 `@synchronized (self)` 锁的也是类对象，只是字面不同；按文本替换漏掉了这 21 块，同一份状态从此分属两把锁。
- **当前规则**：换锁对象前先列出这把锁的全部写法（`X.class`、类方法里的 `self`、`[self class]`），一次改完；核对时看“这个状态对象的每一次访问持有哪把锁”，不是数替换了多少处。并发改动要有跑在真实单元上的 ThreadSanitizer 测试，文本守卫只能防止写法回退。
- **自动验证**：`sh tests/MFBridgeCoreLockFamilyTests.sh`。
- **设备验证状态**：修复后的测试包已装机，SpringBoard 稳定；开窗就绪、悬浮键盘等逐项验收未做。

### 7.36 提示写进了所有者的状态位，就要有不靠所有者的撤回路径

- **版本与范围**：1.0.4-015 至 1.0.4-016 常见，此前只在窄竞态里出现（标记本身 408 起就有）。`QuickReply/Shared/MFPlatformQuickReplyTransport.m` 的未读覆盖表、三个 App 的清单发布。
- **复现步骤**：`sh tests/MFNotificationUnreadHintTests.sh`（真实服务端单元，13 个场景）。在 `99aaaed`（1.0.4-016）的代码上 8 个失败：通知打出的未读标记在 App 不发布“未读”时一直留着，小窗里正开着的会话也会被打上。
- **直接证据**：用户报告（微信，1.0.4-016，2026-11-27）：消息已读，Dock 头像仍是绿圈，从 Dock 点进该会话后消失；有时有新消息却没有绿圈；偶发。源码：覆盖表里的“未读”只在四种情况下移除——App 之后发布过一次“未读”、清单报告该会话被选中且已读、激活 ACK、进程换代；App 只在清单与它上一次发布的不同时才发布。旧采集（2026-11-25，会话 `E001FBF2`）里微信在后台存活并回答了未读查询。没有取到 016 上的设备日志。
- **错误认识**：（1）App 之后总会发布一次“未读”，把通知打的标记接过去；（2）没有 Dock 宿主时 App 不发布，后果只是 Dock 晚一拍刷新。
- **根因**：通知标记与 App 的未读共用一个状态位，标记的撤回完全依赖 App 的下一次发布。按需发布（审查 B39）让没有宿主的 App 不再为未读事件发布：后台的微信收到消息时标记打上了，确认没有；用户全屏读掉消息后，清单与上一次发布的相同，什么都不发，标记无人撤回。QQ 走同一条路；抖音的未读增量不受暂缓，只剩窄竞态。
- **当前规则**：提示方写入所有者的状态时记下“这是提示”，并给它一条不依赖所有者的撤回路径（期限）；所有者的任何一次写入都结清提示。给发布加开关时逐个列出“谁在等这次发布”，不能只看界面此刻是否可见。CONSTRAINTS §6。
- **自动验证**：`sh tests/MFNotificationUnreadHintTests.sh`、`sh tests/MFWeChatInventoryRoundTests.sh dock-demand-background`、`sh tests/run_qq_live_publication_epoch.sh`、`sh tests/MFQuickReplyDockDemandTests.sh`。
- **设备验证状态**：测试包 2026-11-30 装机，用户确认未读圈正常（未附日志对时）。“有新消息却没有绿圈”没有单独复现，只有源码层面的解释（DEVELOPMENT“Dock 未读圈与 App 不一致”）。

### 7.37 等对方进程上报的门，要先确认对方一定会上报

- **版本与范围**：`direct-existing-scene` 与 `direct-cold-scene` 两条开窗路线上自有“几何见证”起就存在；1.0.2-004 在 iOS 16.0.2 上已遇到一次（微信在 RootHide 的 App 黑名单里），当时记为“未做”。`SmallWindow/Service/MFSmallWindowBundleSession+SurfaceReadiness.inc`。
- **复现步骤**：`tests/run.sh` 里的 `MFSmallWindowNativeSurfaceReadinessTests`（策略单元）。设备：设置在后台时，从横屏入口点设置。
- **直接证据**：设备采集 `C6A4F13D`（2026-11-30 15:38:31，1.0.4-016）与当次的开窗记录：设置的两个图层在请求后 0.3 秒内就在宿主里（presenter 就绪），系统也把设置记为前台；见证里的样本一直是底下那个游戏的（设置从未上报），12.4 秒后 `client-native-orientation-surface-timeout`。同一会话里设置全屏使用 13 秒，SpringBoard 同样没有收到它的任何样本。一分钟后同一个设置经 `exact-owner-handoff`（全屏缩成小窗）70 毫秒就显示。
- **错误认识**：（1）每个能开小窗的 App 里都有 MeiFlow 的 App 端；（2）横屏开不了、竖屏开得了，所以是方向的问题。
- **根因**：`Tweak.xm` 对设置只装图标 hook 就返回，`MFAppSceneStatePublisher` 不启动；见证只认目标 Scene 自己的上报，所以永远不成立。看起来与方向有关，是因为两次试的是两条路线：从入口恢复后台 Scene 要求见证，全屏缩成小窗不要求。
- **当前规则**：CONSTRAINTS §7。排查“某个方向 / 某个 App 不行”时先看开窗记录里的 `ownerDecision`，同一条路线才可比。同日起设置也启动 App 端（悬浮键盘要它），会自己上报；缺席规则继续服务于关闭注入的 App。
- **自动验证**：`MFSmallWindowNativeSurfaceReadinessTests`（由 `tests/run.sh` 编译运行）、`sh tests/MFSmallWindowOrientationSourceTests.sh`。
- **设备验证状态**：2026-11-30（iPhone 15 Pro，17.1.1）：只含缺席规则的测试包上，设置冷启动（竖屏）两次、恢复后台 Scene（横屏）一次，0.47 / 0.39 / 0.07 秒显示并记到放行事件；设置启动 App 端之后（1.0.4-017 的代码）两次开窗由设置自己的上报就绪（0.36 / 0.08 秒）；用户确认设置小窗正常。缺席规则在 1.0.4-017 上没有再被触发的设备记录（需要一个关闭了注入的 App）。

### 7.38 锁竖屏的窗口里，UIKit 弹出的控制器按窗口方向布局

- **版本与范围**：461（overlay 窗口锁竖屏）起至 1.0.4-017。`SmallWindow/Presentation/MFSmallWindowShellPresenter.m` 的黑名单确认，SpringBoard 侧唯一由 UIKit 弹出的控制器。
- **复现步骤**：横屏 App 之上开微信 / QQ / 抖音的轻量小窗，把 Dock 里的头像往外拖，确认弹窗是竖着的。`sh tests/MFDockHostIntentTests.sh`（`alert-` 场景）、`sh tests/MFOverlayWindowOrientationLockSourceTests.sh`。
- **直接证据**：用户报告（2026-12-15，1.0.4-017）：竖屏正常，横屏下弹窗仍是竖屏方向。设备记录（测试包，同日 17:25，微信轻量小窗，显示方向 3）：弹窗的容器 `UITransitionView` 原变换是单位矩阵；转为 `[0, 1, -1, 0]` 后在显示坐标里是 `{{0, 0}, {852, 393}}`，弹窗视图的 x 轴在显示坐标里是 `{1, 0}`。
- **错误认识**：壳体按显示基摆放，所以这个窗口里的东西横屏下都是正的。
- **根因**：壳体、Dock、白条是自己按显示基变换的子视图；`presentViewController:` 弹出的控制器由 UIKit 放进窗口下的一个过渡容器，按窗口自己的方向布局，没有人给它变换。
- **当前规则**：CONSTRAINTS §7。`presentViewController:` 返回时容器还没有就位（设备上两次都是在过渡的 alongside 回调里才转成功），不能只在调用后立即处理。
- **自动验证**：上面两个脚本（改前失败）。
- **设备验证状态**：测试包 2026-12-15 装机，用户确认横屏下弹窗跟随屏幕方向、竖屏不变；设备记录见上。弹窗打开期间显示翻转 180° 没有设备记录；iOS 16 未测。

### RootHide 的 SSH 路径不等于 SpringBoard 的可执行路径

302 的手机样本报告重置 `spawn-2`，系统原始根没有 `/usr/bin/sbreload`，越狱 SSH 则能看到该路径。必须像其他 RootHide 资源一样使用 `jbroot()` 解析，不能用 SSH 中 command -v 成功代替 SpringBoard 的可执行路径验证。303 同时让失败在当前设置页可见；路径受控检查不等于设备已实际重载。

### 默认数值计算通过，不代表初始布局和拖动链通过

303 的受控旧代码对照发现未绑定 root/window 时校正并持久化位置、上边界裁掉移动区、root/window 触摸坐标混用，以及动画起点替代已提交目标被保存。默认值测试必须连接实际读取、布局校正、输入及保存链；不要再次只验证 C 函数传入理想参数得到的矩形。

### 新版 Logos 展开 `%orig]` 会丢掉右方括号

- **错误认识**：Theos 的子模块跟最新版即可，构建行为不变。
- **后果**：2026-10-16 本地检出被误删后重装 roothide/Theos，`vendor/logos` 到了 `777925d`（2026-06-29，“支持 `%orig` 多行 block 参数”），把 `Tweak.xm` 中 `[X fooUsingOriginal:%orig]` 展开成少了 `]` 的调用，两处报 `expected ']'`。
- **当前规则**：本机 Theos 放在 `../theos-roothide`（`build.sh` 默认位置，不在仓库里，删仓库不会连带删除）；`vendor/logos` 固定在 `a623700`，不要 `git submodule update --remote`。正确构建：208 个编译行（429 起 204 个），只有 5 条 ld 过时选项警告。

### macOS 夹具里链接真实传输单元，要让测试进程像客户进程

- **版本与范围**：1.0.4-007，`tests/fixtures/MFPlatformTransportHarness.h` 与 4 个 Transport 客户端测试（`MFPlatformAcknowledgementTests`、`MFPlatformCommandConnectionTests`、`MFPlatformCommandDrainTests`、`MFPlatformConnectionRecoveryTests`）、`MFKeyboardFrameTransportTests`。
- **错误认识**：把生产 `.m` 整个 `#import` 进夹具、再把 `MFPlatformClientSend` 换成桩，就是“链接真实单元”。
- **后果**：`MFPlatformQuickReplyTransport` 从主 bundle 的 `CFBundleIdentifier` 与进程名判定自己是哪个客户端，命令行测试二进制两者都没有，`+startClientWithProcessGeneration:` 直接返回 NO；夹具只好自己赋静态量、自己写握手桩，测的就不是真实握手与认证元组。
- **当前规则**：只换 CoreFoundation 的端口原语——先 `#define CFMessagePortCreateRemote` / `CFMessagePortSendRequest` 再 `#import` 单元（弹幕桥测试 `MFBarrageBridgeDeliveryTests` 同一做法），SpringBoard 一侧由测试的一个 block 扮演，请求照样经过单元自己的编码、上限、hello 与回复解码；测试二进制命名为进程名（`QQ`），并用 `-sectcreate __TEXT __info_plist` 嵌入 `tests/fixtures/MFPlatformTransportHost.plist`，单元自己的配置与启动入口就走得通；夹具只写一个静态量（沙盒 profile 视为已应用，libSandy 不在 macOS）。`#import` 一个 `.m` 时 clang 把它当头文件审计，`-Wnullability-completeness` 会在单元自己的构建里从不出现的地方报错，夹具用 `#pragma clang diagnostic ignored` 包住那一行 `#import`。
- **自动验证**：`sh tests/MFPlatformConnectionRecoveryTests.sh`；去掉 `MFPlatformClientCommandCanExecute` 的 nonce 比较，或让失败的 hello 清掉 server nonce，`MFPlatformCommandConnectionTests` / `MFPlatformConnectionRecoveryTests` 报红。
- **设备验证状态**：不涉及设备。

## 8. 新踩坑登记格式

只有当问题有当前价值时才增加：

```text
标题
- 版本与范围
- 复现步骤
- 直接证据
- 错误认识
- 根因（未确认时明确写未确认）
- 当前规则
- 自动验证
- 设备验证状态
```

不要复制完整日志、逐包历史或已经能从 Git 恢复的实施计划。
