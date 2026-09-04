# MeiFlow 踩坑与当前规则

更新日期：2026-09-03

本文只保留对当前开发仍有约束力的历史根因。它不是旧版本流水账、当前架构说明或待办列表；当前实现见 [ARCHITECTURE.md](ARCHITECTURE.md)，当前缺陷见 [DEVELOPMENT.md](DEVELOPMENT.md)。完整旧时间线、包哈希和实施计划从 Git 历史查询。

每条由“错误认识 → 已观察后果 → 当前规则”组成。没有当前源码或设备证据支持的新猜测不得加入本文。

## 1. 证据与调试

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
- **当前规则**：single-flight 必须配 latest-wins pending；completion 后发布最新状态，不排队过时中间态。257 设备受控暂停证明第二次 inventory 可在前一 revision completion 前进入 pending，并在恢复后作为更高 revision 被 SpringBoard `changed=1` 接受。最终 inventory 必须完整，不代表首屏必须等待全量分页；258 抖音只先发布当前进程已验证的 first-page prefix，final-full 继续独占完整计数和 stale cleanup，两阶段仍由同一个 pending 机制收敛。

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
- **后果**：把 AV 通知至少四段的 `acme` 合同套到两段 protobuf 或三段普通消息，轻则持续 `not-found`，重则把时间戳/route 当成会话身份；本轮已实证 AV `%10` 规则会把好友样本错判为群。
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
- **当前规则**：强制跨方向只能进入已证明 Bootstrap；条件不足明确拒绝。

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

## 7. 新踩坑登记格式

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
