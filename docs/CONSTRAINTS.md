# MeiFlow 长期开发约束

更新日期：2026-10-16
适用范围：源码、配置、测试、文档、构建、设备取证、发布和 Git 操作

本文只保存跨候选持续生效的规则。当前实现见 [ARCHITECTURE.md](ARCHITECTURE.md)（全屏 ↔ 浮窗的连续卡片模型见其 §6.3），当前问题见 [DEVELOPMENT.md](DEVELOPMENT.md)，失败方向见 [PITFALLS.md](PITFALLS.md)。包序号、SHA、临时目录、一次性日志时间线和旧候选状态不得写入本文。

## 1. 事实与证据

### 1.1 代码事实

- 判断当前接线必须从 `control`、`Makefile`、filter/profile plist、`Tweak.xm:%ctor` 和实际调用链开始。
- 文件存在、类存在、selector 字符串存在、测试文件存在或历史文档提及，都不能证明生产代码已编译或启动。
- 注释和文档必须跟随当前代码；不得为了保留旧叙事而解释或改变新代码。
- 当前工作树存在未提交修改时，以工作树为审计对象，并明确区分它与 `HEAD`、tag 和历史包。

### 1.2 运行事实

- 私有 SpringBoard、FrontBoard、UIKit Scene 和 App ABI 是否真正工作，只能由同一候选的设备证据确认。
- 设备结论至少绑定：候选版本、加载进程/二进制身份、操作步骤、连续日志窗口和结果。
- 旧版本的真机通过只能作为历史证据，不能自动证明当前候选。
- 截图只能证明某一帧像素；它不能证明 input owner、Scene owner、路由、后台状态或时间顺序。
- “没有看到错误日志”不是成功证据；先确认采集窗口覆盖操作时间，且目标 dylib 确实加载。

### 1.3 状态用语

统一使用：

| 状态 | 含义 |
| --- | --- |
| 源码接线 | 当前编译链和调用路径存在 |
| 源码复现 | 通过确定状态转移或静态调用链闭合缺陷，但未在设备重放 |
| 聚焦离线通过 | 与本次改动直接相关的纯值/源码合同测试通过 |
| 完整离线通过 | 当轮完整 `tests/run.sh` 退出 0 |
| 构建通过 | 当轮 Final/指定构建命令退出 0 |
| 包结构通过 | control、架构、依赖、payload、签名/UUID 等检查通过 |
| 历史真机 | 旧候选在目标设备观察过 |
| 当前真机通过 | 当前候选按明确矩阵完成设备验收 |
| Fail-closed | 因证据不足主动拒绝；不等于功能已完成 |

不得把一种状态升级描述成另一种状态。

## 2. 系统、构建与包身份

- 正式支持范围是 iOS `16.0–17.x`、RootHide（含 Dopamine RootHide）、`arm64e`（1.0.2 起；真机验证 17.1.1 / 21B91 与 16.0.2 / 20A380）。
- `control` 必须声明 `firmware >= 16.0` 且 `< 18.0`；`MFRuntimeSupport` 同时检查主版本 16 或 17。新增一个系统版本的步骤：先在真机跑 `tools/abi-probe` 得到 `compat/<构建号>/` 的清单与差异表，再按表把差异处分代，最后两台真机各做一轮验收；不得为了某个版本放松合同核对。
- Makefile 的 deployment target 不是运行支持声明，不能单独放宽系统范围。
- 主 tweak 和 Preferences bundle 必须使用相同架构与 RootHide package scheme。
- `build.sh` 必须从当前工作树复制到无空格临时目录构建，不能从残留 `.theos` 或旧包推断成功。
- `Makefile` 必须显式包含所有生产实现；新增 `.m/.c` 若没有进入相应文件组，就不是生产功能。
- Package Version、产品版本、runtime build、report schema 分开管理；增加候选序号不得偷偷修改其他身份。
- 包上传、文件 hash 相同、`dpkg -i` 成功、SpringBoard 重载和业务 E2E 是不同阶段，必须分别核对。

## 3. 注入与启动

- 当前 `MeiFlow.plist` 允许 `SpringBoard + com.apple.Preferences + com.apple.UIKit` 广注入，并精确加入 `com.tencent.mqq.notificationService` 和 `com.tencent.xin.WeChatNotificationServiceExtension`；相机 dylib 由 `MeiFlowCamera.plist` 只注入 `mediaserverd`。`%ctor` 必须维持按进程窄启动；两个 extension 分支均必须在任何普通 App/runtime 启动前返回。
- 普通 UIKit App 只启动 Barrage/Scene/Keyboard client；Preferences 先安装设置图标 hook，再和其他 App 一样启动 Scene/Keyboard client（2026-11-30：设置也能开小窗，悬浮键盘与窗口状态上报对它同样生效；弹幕 client 仍不在 `com.apple.*` 里启动）；任何 App 都不得启动 SpringBoard server 或 SmallWindow Service。
- QuickReply 平台入口必须同时校验 exact bundle、process name 和非 extension。
- QQ/微信通知扩展必须校验 exact bundle、process 和 `.appex`，原始 handler 不重复转发；不得启动 Barrage、Keyboard、SmallWindow 或完整平台 runtime。
- 主 App 是其 notification key material 的唯一 writer，extension 只读取该 material。合法输入下，extension 只在最终 notification content 的副本中追加 version/key ID/32-byte pseudonym；失败原样转发。微信主 App 自己发的本地通知按同一规则处理：在 `addNotificationRequest:` 时用相同 identifier / trigger 的请求副本追加同一信封，已有信封、没有 `u` 或 material 不可用时原样添加。不得把当前实现描述成只读 E0 或旧 dry-run。
- 微信 inner `userInfo[@"u"]` 只进入 notification pseudonym 计算，不能靠字符串长度识别会话。QQ 两段 protobuf、三段普通和至少四段 AV 合同分别处理；不能用 AV 类型推导替代主 QQ 当前 inventory 的 chatType。
- notification HMAC 必须与长期 stable pseudonym 域隔离，SpringBoard 只消费唯一合法 envelope；不得把原始 u/acme/UIN/UID 放入新增 envelope 字段、IPC 或日志。微信 namespace 被观察到后不得退回 generic token；QQ同样只使用合法 envelope。
- 只有 resolver 为 `matched` 且合法 current record ID/受支持会话类型一致时才允许激活；零/多匹配、非法 UUID、未知 record、负 reason 与非空 record 不一致、过期或 generation replacement 必须负终结。最终成功依赖平台原生 settle/ACK，不能以 identity 命中代替。settle 的含义是目标会话页在屏幕上且位于所在导航栈顶层、无覆盖（414 起三家统一，不再要求“恰好是自选的当前可见页”或“栈正好多一层”）；原生跳转已执行但未确认属于“已路由未确认”，不显示失败提示。
- 一个组件 `start` 失败时不得把外层 `started=YES` 当成系统已经可用；需要重试的能力必须有有界、可观察的恢复机制。
- dylib initializer、`+load` 或早期 `%ctor` 不得执行可能重入 UIKit/dyld/libSandy 的无界私有扫描或持锁外部调用。

## 4. 私有 ABI

- 微信、QQ、抖音和 SpringBoard Scene ABI 分别管理；任何平台通过都不授权复制 selector、模型、offset 或 route 到另一平台。
- 生产调用至少校验当前 runtime class、direct owner、type encoding、argument count、implementation image 和 dispatch implementation；具体路线还要验证 receiver、window/scene、栈和调用后状态。
- App version/build 可以作为证据标签，但不能代替 ABI 检查。
- fixed implementation offset 如仍参与生产准入，文档必须明确写出“offset-gated”，不能称为完全 versionless。
- offset 只作 diagnostic 时，不得间接通过另一个 `contract` Boolean重新进入 admission。
- selector/类存在、方法签名正确或 IMP 位于预期 image，只证明调用前条件；成功 ACK 必须等待业务目标 settle。
- 发现新 ABI 前先做只读、有界、无敏感值日志的探针；禁止同时加入生产 fallback。
- 失败路径不得尝试“相似 selector”、猜测参数、KVC 扫描或跨平台复用。

## 5. IPC、数据和隐私

- 跨进程控制消息与每次读取分块必须是严格白名单、property-list-safe、有数量和字节上限的值。指定时间段的诊断原始归档不设产品总时长、累计字节、报告数量或导出配额；不能把分块边界误作截断报告总量的许可。
- 不跨进程传递 Objective-C/Swift 原生对象、指针、navigation/controller、manager、Scene owner 或 closure。
- Barrage 可以短暂传输通知标题/正文，但不得写入持久报告、QuickReply、黑名单或日志。
- QuickReply 不传消息正文、URL、草稿、输入内容或原始联系人对象。
- QQ/微信 live-v2 可以传当前显示所需的头像、昵称、stable pseudonym、ordinal、selected、unread 和 activationAvailable；原始 username/UIN/UID 不进入 SpringBoard live snapshot、设置 UI 或日志。
- 三平台（微信、QQ，425 起抖音）的通知只能传平台域隔离的一次性 HMAC token、随机 challenge key 和当前 generation `clientRecordID`；challenge 不持久化，最多 24 个 token、8 个待处理对象、30 秒生命周期（403 起；冷启动的微信约 7 秒才提交窗口），原始 identity 和 token 值不得写日志。冷启动 `not-found` 只能在同 request/TTL/generation 内处理：更高 revision 必须通过服务端类型化 `notificationLookupReady` reply 驱动 App 直接 fetch；同一查询可在命令有效期内每秒重发、最多 8 次（覆盖库存未变与客户端重握手丢命令），不得跨 request、TTL 或 generation 重发。唯一正匹配转换为 activation 时，App 必须只在 ACK 精确包含 `nextCommand=activation` 后清除 lookup active request，并直接 fetch。Darwin 在两条转换中都不得成为唯一投递。`ambiguous`、无效数据、过期或 generation replacement 必须终结。
- QQ/微信头像、昵称和当前 snapshot 不写入长期偏好；长期偏好只保存 pseudonym key ID、一个固定 pseudonym 和黑名单 pseudonym。
- live-v2 opaque handle（微信、QQ，425 起抖音）只在当前 process generation 有效；不得作为跨重启身份。
- 三个平台必须使用独立 endpoint、generation、nonce、pending request 和偏好 namespace。
- request/reply 必须校验 endpoint、protocol、op、bundle/platform、generation、nonce、revision、TTL、数量、字段集合和总字节。
- Darwin notification 只负责唤醒或表示状态可能变化，不能作为消息队列或成功 ACK。键盘关闭必须消费绑定原 owner/request/期限的意图，不能把旧信号作用到最新目标；结果补发不得重复原生操作。
- 状态发送去重应区分最后观察值与当前代的待发/transport 收据。失败耗尽不应吞掉后续真实生命周期事件；空闲不增加心跳，不刷新旧 capturedAt 冒充新样本。
- transport 状态锁只保护内存状态和句柄；`dlopen`、`dlsym`、profile apply、UIKit 或私有调用不得在锁内执行。

## 6. QuickReply 与 Dock

- 可复制 UI 回调必须绑定具体 host 和一次绑定代；将属性清为 nil 不能撤回已复制 block，同对象重新绑定也是新代。有效手动会话选择先终止旧通知意图，再尝试入队；已派发原生调用仍保留串行收束。

- 完整 native membership 与 ready display assets 分离；未知/失败/原始零值不能授权 destructive clear。live-v2 的零长度 NSData avatarData 明确表示资料未就绪，保留当前成员和导航能力；只有 Dock 渲染投影过滤它。非空坏图、缺字段或错误类型仍为无效输入。
- live-v2 unavailable 必须 `rebindComplete=NO` 且空 items；它停用当前操作，保留内部最后有效映射和长期偏好。权威空 `YES+[]` 是另一种状态。
- publication completion 安装当前映射后才恢复 dependent lookup；去重资格必须与最新确认 publication 一致，不能忽略被服务端接受的过期 flight 造成的状态变化。
- 当前 record/handle 目录要有回收合同；客户端成员、服务端当前成员项、在途请求与迟到 reply 必须共同处理。

- 当前按单登录账号使用；没有账户切换检测/隔离，不得把 process generation 或容器 key 说成账户 generation。新增账户能力需另行建立可验证的身份合同。

- 三平台只共享平台无关的值模型、transport 机制、Dock View 和纯投影策略；原生库存和激活归各平台。
- QQ/微信 live-v2 snapshot 必须来自当前 App generation；SpringBoard 持久数据不能恢复为可点击当前头像。
- 完整 snapshot 必须整体校验；任一 item 的 shape、Boolean、头像、handle、pseudonym 或 ordinal 无效时不得部分伪装成功。
- in-flight publication 必须是 single-flight + pending replacement；新状态不能静默丢弃。
- 微信 inventory 完成必须同时区分 identity mapping 与 display asset readiness。contact/avatar 暂未 ready 只能驱动有界、generation-bound recovery；不得删除 native membership、伪造头像或依赖永久 timer。notification lookup 的 confirmed available empty/in-flight 可以等待更高 revision，never-ready 和 confirmed unavailable 不得伪装为 authoritative empty。
- 抖音会话来源（426 修订，原规则“只来自当前进程 first-page、整份校验”让冷启动的 Dock 只剩约 20 个）：冷启动先从抖音自己容器内的上次清单恢复（不经 SpringBoard，绑定假名密钥）；之后每加载一页都把当前 base-array 中能读懂的会话逐个合并（读不懂的跳过，不再整份放弃），合并不移除任何会话；只有完整计数对齐且分页 exhausted 的 final-full，或抖音报告列表已全部加载（base 与 refactor 都无更多）时，才移除缺失的会话。不得调用未知 manager create/setup 或导航消息页。各次发布共用同一 publication single-flight/pending。
- 抖音首次 full commit 后的 native inventory update 仍必须推进平台专属 refresh revision。steady refresh 禁止发布 prefix 半成品；in-flight 更新必须使旧 completion 失效，确定空集合必须依赖历史 full-commit 证据。
- 目标页面 settle 后才能正 ACK；timeout、generation replacement、未知 handle、合同不完整和返回栈异常都负 ACK。“未知 handle”只在 SpringBoard 下发的句柄 → 记录对照里也找不到当前会话时成立；清单发布进行中不得清空已接受的句柄映射。
- 投影顺序固定为：平台黑名单过滤 → 一个固定项置顶 → 其余原生顺序 → 去重。
- activation count、点击次数、selected 和 unread 不参与排序。
- 固定和黑名单一律按 pseudonym（App 自持密钥的 HMAC）保存，三平台相同；抖音 425 前按 Store handle 保存的旧条目按用户决定直接清空，不迁移；429 起 SpringBoard 启动时删除这些旧键与 `MeiFlowQuickReplySpringBoard/` 目录，代码中不再有按句柄的偏好或会话 Store。
- Dock coordinator、通知下拉和后台通知未读必须查询同一个当前生产 transport；禁止新旧 transport split-brain。
- QQ/微信通知必须先打开并稳定真实 SmallWindow Surface，再等待当前 `processGeneration + revision>0 + rebindComplete`；该三项只是可开始 lookup，不能把空/部分 inventory 上的 `not-found` 误当终态。通知到达时不存在的 handle 不得提前猜测或跨 generation 保存。
- 没有当前 live generation 时（三平台相同），后台通知未读失败关闭，不启动 App 只为制造 Dock 状态；429 起不再有可回退的 Store。
- 未读只有一个所有者：App。SpringBoard 从通知推断的未读是提示，必须单独记账，并且有不依赖 App 的撤回路径（期限）；App 的清单确认、未读增量与激活 ACK 都结清提示。提示不得打在小窗里正开着的会话上，也不得把 App 已报告的未读变成会被撤回的状态；撤回时回到 App 最后报告的值，不回到更旧的清单。
- 给 App 的发布加条件之前，先列出谁在等这次发布。清单 / 未读只能在“App 在前台且没有 Dock 宿主”时暂缓，暂缓的内容必须在宿主挂上或 App 退到后台时补发；后台的 App 不暂缓。
- 微信路由不 reset tab/root、不程序化选择列表行、不构造聊天 controller；抖音和 QQ 也只能调用各自已验证的原生入口。

## 7. SmallWindow

- admission、真实窗口提交和确切会话到达是不同阶段；原 request ID/goal 必须贯穿队列、替换和结果。AppWindow 与 ConversationWindow 不可因缺少身份静默互换。
- 另一个进程的上报不能是放行的唯一条件：App 端不是每个 App 里都有（关闭注入的 App 里没有；1.0.4-016 及以前设置也不启动它）。等 App 上报的门必须有“上报缺席时按 SpringBoard 自己看得到的证据放行”的路径；已有的上报仍是权威，不得被缺席规则覆盖。
- 必要 release 与可选旧 underlay/fullscreen 恢复分开；新用户意图只取消尚未发出的可选动作，已经发出的动作不得声称已撤回。
- 成功关闭 replacement victim 不是目标请求的终态；只允许当前 exact request/bundle 的内部重放继续。
- Dock attach/detach 由明确的 worker 集成点负责，状态 property setter 不启动跨业务单例。
- overlay 窗口锁竖屏（461）；UIKit 在这个窗口里弹出的控制器按窗口方向布局。弹出后必须把它的 presentation 容器转到显示基并取显示尺寸（`alignPresentedControllerWithDisplayForReason:`），显示变化时重做。

- SmallWindow 只承载真实 system-owned App Scene 和真实 remote client Surface。
- Scene acquisition、owner handoff、Surface readiness、Shell presentation、输入区域、Registry 和报告分别负责，不得用一个“ready”Boolean合并。Coordinator 进入 Lightweight 不等于 open transaction 已 commit。
- 生产 Registry 的 Lightweight、Mini、EdgeHidden 各最多一个，可三者共存；贴边不参与自动降级/恢复，轻量与迷你通过全局意图计划交换或替换。
- 同向/跨向请求先按当前原生 existing/cold 能力及 exact identity/underlay/方向合同选路；旧 warm/cold Bootstrap 保留独立准入。强制跨方向合同不完整时必须拒绝，不回落泛用 Direct 黑 Shell，也不能用旧“只能 Bootstrap”规则否定已验证原生路线。
- Bootstrap 的 consumer/reservation 必须早于 Workspace 激活；target、underlay、source release 和 Atomic Reveal 必须使用同一事务 generation。
- 启动占位只允许覆盖最终小窗卡片、不可交互；它不能截图 Home、遮住整屏或冒充 live Surface。
- 已有 App 内容保持原生 Scene 几何；现有 Scene 恢复和首次 Scene 初始化各自按已核实合同处理 settings。Shell 只做 aspect-fit、显示基准转换和角色几何，不以变形/重排 App 内部内容解决方向问题。
- `MFPassThroughWindow` 在明确交互区域外返回 `nil`；轻量系统 recognizer 独立消费窗外首个触摸序列，小白条首击即拥有输入。不得用透明全屏根视图或截图实现。原生内容、其他控件、键盘和系统界面各自拥有输入。
- Lightweight 和 Mini 的输入 owner 必须分开：Lightweight 依赖 lightweight/bottom-double-tap owner 并要求 Mini target 为空；MiniShield 才要求 Mini owner armed。不得用一个角色的 owner 证明另一个角色稳定。
- client Surface evidence 必须传播内部 UIView/CALayer 祖先的 hidden/alpha/opacity；staging root reveal 仍由外层 Presenter 合同负责。不得让隐藏容器下的 remote layer 证明 live，也不得因 root 尚在预热而提前否决内部 Surface。
- 键盘使用独立 viewport、generation 和 exact Scene identity；不能继承整张 App 卡片 transform。
- AppSwitcher、锁屏和系统 owner 变化必须撤销对应视觉/输入，但不能仅凭 key window 或窗口可见性猜测 authority。
- 普通关闭先同步撤销视觉和输入，再执行异步 Scene 后台/保留事务；保持当前 Workspace，不打开历史 underlay 或 Home，不用固定延时隐藏代替关闭。已确认 Workspace 全屏接管的清理是另一合同：不再背景化或销毁已被系统接管的 Scene；浮窗显示权释放和外壳撤下按受控视觉提交协调，不能把普通关闭顺序强套到该路径。
- retained background task 只有 Router canonical map 一份；Worker façade 不拥有第二份存储。保存 exact retained session 后不得执行迁移前的 worker-side duplicate delete，普通关闭和 identity mismatch 仍必须清理 canonical entry。
- 失败不得杀 App、销毁无法证明归属的系统 Scene、恢复黑 Shell或无条件拉起全屏 App。

- 全屏缩小的目标角色由用户意图确定，当前为 Mini；空位只影响旧槽位退休，不把目标改为轻量。
- 全屏缩小有独立开关 `FullscreenShrinkGestureEnabledV2`（默认开），并跟随 `SmallWindowEnabled`；两者在触点按下时由目标 provider 判定，任一关闭时识别器不得参与与系统 Home 手势的竞争。默认关闭的旧诊断键 `FullscreenShrinkGestureEnabled` 不得恢复（规则 FULLSCREEN-MINI-01，409 改写）。
- 视觉段重排/取消与业务事务终结分别管理；不得因替换动画 block 而丢失系统请求或永远占住 Root/input。当前实现缺口见 DEVELOPMENT，不把规则视为已完成证明。
- 恢复默认只清魅流自有数据，区分请求、重新加载和清理完成；部分失败必须可观察，不能用成功日志掩盖残留。

## 8. 测试

- 缺陷修复先建立最小失败用例，再做单一修复，最后运行相关测试。
- 纯策略优先使用 C/Foundation 单测；私有调用链使用源码结构测试和设备证据组合。
- 稳定行为测试不得硬编码一次性 `control` 候选版本、package hash 或临时路径。
- 源码字符串测试只能保护局部结构；跨文件 transport、owner 和生命周期一致性必须有集成断言。
- 失败后先读首个错误并定位根因；修正测试或复现条件后才重跑。整套入口被早期失败阻塞时，可以独立执行后续检查，但必须保留原入口失败结论，不能把诊断性续跑称为全套通过。
- 审查复现脚本可以把“故障成功复现”定义为退出 0，但必须在脚本/文档明确说明，不能混入产品通过统计。
- 文档或纯注释改动只需链接/格式/事实核对和必要聚焦测试，不默认运行完整构建。
- 发布候选在测试入口健康后运行一次完整 `tests/run.sh`、`git diff --check`、Final 构建和包审计。
- `tests/run.sh` 是当前发布门槛；未被引用的历史/诊断 source script 不自动代表当前生产合同。发现旧脚本仍要求退役文件进入 Makefile 时，应先核对当前接线并修正文档/测试归属，不得为通过文本断言恢复已退役生产路径。
- 完整离线通过不等于目标设备 E2E。

## 9. 文档

当前文档职责：

| 文件 | 内容 |
| --- | --- |
| `README.md` | 项目入口和快速事实 |
| `docs/ARCHITECTURE.md` | 当前实际实现 |
| `docs/BUSINESS-CONTRACTS.md` | 用户可见行为、设置键、隐私数据 |
| `docs/CONSTRAINTS.md` | 长期不变量 |
| `docs/DEVELOPMENT.md` | 当前未解决事项与待验收项 |
| `docs/PITFALLS.md` | 可复用的历史根因和禁止路线 |
| `docs/BASELINE.md` | 可复算的身份与统计 |
| `docs/AUDIT-YYYY-MM-DD-*.md` | 有明确基线的审查；新审查取代旧审查，旧审查从工作树删除 |

模块 README 只解释本模块文件与边界。逐包记录只在 `docs/HISTORY.md` 每包一行（2026-10-22 起，从 DEVELOPMENT 搬出）；排查流水和 raw 时间线不再单独成文：结论进 PITFALLS / DEVELOPMENT，过程留在提交说明里。2026-10-15 已把此前的历史文件移出工作树（可由 Git 恢复）。不能假设未跟踪的设备证据已由 Git 保存，删除前须核对引用和可恢复性。

更新文档时必须：

- 移除旧候选的“当前”“等待”“下一步”等时态；
- 不保留失效链接；
- 不把 historical/diagnostic 类写成当前生产 owner；
- 不把源代码存在写成运行时启动；
- 不把源码接线写成真机通过；
- 当前缺陷必须进入 `DEVELOPMENT.md`，不能藏在历史流水账中。

## 10. Git、文件与外部操作

- 未提交和未跟踪内容默认属于用户；除非目标精确且已获授权，不 reset、checkout、clean 或覆盖。
- 删除前先解析精确目标和引用。被 Git 跟踪的文件可由历史恢复；未跟踪文件删除前必须明确告知不可由 Git 恢复。
- 不删除源码、测试、依赖、包或设备文件来完成文档清理。
- 不自动 commit、tag、push、上传、安装、重载或写设备，除非用户明确要求对应动作。
- 构建临时目录使用 `mktemp`，只清理本轮明确创建的路径。
- 不在源码、文档、日志、命令输出或记忆中保存密码、私钥、账号内容、2FA、token 或其他凭据。
