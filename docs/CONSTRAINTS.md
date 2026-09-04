# MeiFlow 长期开发约束

更新日期：2026-09-03
适用范围：源码、配置、测试、文档、构建、设备取证、发布和 Git 操作

本文只保存跨候选持续生效的规则。当前实现见 [ARCHITECTURE.md](ARCHITECTURE.md)，当前问题见 [DEVELOPMENT.md](DEVELOPMENT.md)，失败方向见 [PITFALLS.md](PITFALLS.md)。包序号、SHA、临时目录、一次性日志时间线和旧候选状态不得写入本文。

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

- 正式支持范围是 iOS `17.1.1`、RootHide、`arm64e`。
- `control` 必须继续声明 `firmware >= 17.1.1` 且 `< 17.1.2`；`MFRuntimeSupport` 同时精确检查 `17.1.1`。
- Makefile 的 deployment target 不是运行支持声明，不能单独放宽系统范围。
- 主 tweak 和 Preferences bundle 必须使用相同架构与 RootHide package scheme。
- `build.sh` 必须从当前工作树复制到无空格临时目录构建，不能从残留 `.theos` 或旧包推断成功。
- `Makefile` 必须显式包含所有生产实现；新增 `.m/.c` 若没有进入相应文件组，就不是生产功能。
- Package Version、产品版本、runtime build、report schema 分开管理；增加候选序号不得偷偷修改其他身份。
- 包上传、文件 hash 相同、`dpkg -i` 成功、SpringBoard 重载和业务 E2E 是不同阶段，必须分别核对。

## 3. 注入与启动

- 当前 filter 允许 `SpringBoard + com.apple.UIKit` 广注入，并精确加入 `com.tencent.mqq.notificationService` 和 `com.tencent.xin.WeChatNotificationServiceExtension`。`%ctor` 必须维持按进程窄启动；两个 extension 分支均必须在任何普通 App/runtime 启动前返回。
- 普通 App 只启动 Barrage/Scene/Keyboard client；不得启动 SpringBoard server 或 SmallWindow Service。
- QuickReply 平台入口必须同时校验 exact bundle、process name 和非 extension。
- QQ Notification Service 必须同时校验 exact bundle、`QQNotificationService` process 和 `.appex`；E0/E0.1 只允许只读 payload/`acme` shape probe，禁止启动 App/SpringBoard 运行时、修改 notification 或写共享 identity。
- 微信 8.0.76.36 Notification Service 的 outer `NotificationService` 和 inner `ChatMessageIntentHandler` 合同只来自当前 UUID/SHA 二进制。255 E0 只允许精确 bundle/process/`.appex` 门和值无关、有界 inner 只读探针；原 content/userInfo/handler 必须原样转发一次。设备已确认好友 `userInfo[@"u"]` 为长度 19、群聊为长度 20 的非空无控制字符字符串；长度本身不得用于识别会话，原值只允许进入 notification pseudonym 计算。
- 微信 256 E1a 中主微信是 `group.com.tencent.xin` material 唯一 writer，extension 只读；`wxnp1` notification HMAC 必须与长期 stable pseudonym 域隔离。最终 content 只能在副本增加 exact version/key ID/32-byte pseudonym，原 `u` 不得进入 envelope、IPC 或日志。SpringBoard 观察到微信 namespace 后禁止 generic fallback。好友与群聊冷启动样本均已在 263 条 current records 中唯一匹配。
- 微信 257 E1b 只允许合法 current UUID 与 resolver `matched` 的一致组合返回原 `clientRecordID` 和 `activationAllowed=1`。零/多匹配、非法 UUID、无效 challenge、未知 record、record/reason 不一致、过期或 generation replacement 必须负终结；不得恢复 dry-run 与 activation 双 policy、长度识别或通用 token fallback。最终成功仍取决于 SourceRelativeRouter 的 contact/navigation/window/scene/stack/top settle，不能以 resolver 命中代替 route ACK。
- QQ `acme` 的两段 protobuf、三段普通样本和至少四段 AV 合同必须分开；不得把 AV `%10` 群规则或两段 protobuf 字段套到三段消息。
- QQ E1a 只允许主 QQ 把现有 key/key ID 镜像到 app group；extension 只能读取。最终 content 只能在副本中增加 version/key ID/32-byte pseudonym 三项，原始 `acme` 分量不得进入新增字段、IPC 或日志。
- extension native recent list 已在 QQ 前台刷新后证实为空，相关读取已删除，不能通过 `getListReload` 恢复。QQ 好友/群聊都必须由主 QQ 当前 live inventory 的全类型唯一匹配和 `chatType` 判定完成。
- 只有在 resolver reason 精确为 `matched`、record ID 仍属于当前 inventory 且对应 `chatType=1/2` 时才可返回 `clientRecordID`。C2C/group 必须走分立的已验证原生 route，settle 同时比对 `chatType + peerUIN`；多匹配、未知 record、reason/record 组合不一致和跨类型碰撞全部负 ACK。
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

- 所有跨进程数据必须是严格白名单、property-list-safe、有数量和字节上限的值。
- 不跨进程传递 Objective-C/Swift 原生对象、指针、navigation/controller、manager、Scene owner 或 closure。
- Barrage 可以短暂传输通知标题/正文，但不得写入持久报告、QuickReply、黑名单或日志。
- QuickReply 不传消息正文、URL、草稿、输入内容或原始联系人对象。
- QQ/微信 live-v2 可以传当前显示所需的头像、昵称、stable pseudonym、ordinal、selected、unread 和 activationAvailable；原始 username/UIN/UID 不进入 SpringBoard live snapshot、设置 UI 或日志。
- QQ/微信通知只能传平台域隔离的一次性 HMAC token、随机 challenge key 和当前 generation `clientRecordID`；challenge 不持久化，最多 24 个 token、8 个待处理对象、12 秒生命周期，原始 identity 和 token 值不得写日志。冷启动 `not-found` 只能在同 request/TTL/generation 内等待严格更高 revision；同 revision 不得重复派发，更高 revision 必须通过服务端类型化 `notificationLookupReady` reply 驱动 App 直接 fetch。唯一正匹配转换为 activation 时，App 必须只在 ACK 精确包含 `nextCommand=activation` 后清除 lookup active request，并直接 fetch。Darwin 在两条转换中都不得成为唯一投递。`ambiguous`、无效数据、过期或 generation replacement 必须终结。
- QQ/微信头像、昵称和当前 snapshot 不写入长期偏好；长期偏好只保存 pseudonym key ID、一个固定 pseudonym 和黑名单 pseudonym。
- opaque handle 只在当前 process generation 有效；不得作为跨重启身份。
- 三个平台必须使用独立 endpoint、generation、nonce、pending request 和偏好 namespace。
- request/reply 必须校验 endpoint、protocol、op、bundle/platform、generation、nonce、revision、TTL、数量、字段集合和总字节。
- Darwin notification 只负责唤醒或表示状态可能变化，不能作为消息队列或成功 ACK。
- transport 状态锁只保护内存状态和句柄；`dlopen`、`dlsym`、profile apply、UIKit 或私有调用不得在锁内执行。

## 6. QuickReply 与 Dock

- 三平台只共享平台无关的值模型、transport 机制、Dock View 和纯投影策略；原生库存和激活归各平台。
- QQ/微信 live-v2 snapshot 必须来自当前 App generation；SpringBoard 持久数据不能恢复为可点击当前头像。
- 完整 snapshot 必须整体校验；任一 item 的 shape、Boolean、头像、handle、pseudonym 或 ordinal 无效时不得部分伪装成功。
- in-flight publication 必须是 single-flight + pending replacement；新状态不能静默丢弃。
- 抖音 current-prefix 只能来自当前进程已完成 first-page 的 exact base-array native models，并逐项通过现有 identity/conversation/transfer 合同；不得从旧 Store 构造 session，不得调用未知 manager create/setup 或导航消息页。prefix 禁止清理缺失项；只有完整计数对齐且分页 exhausted 的 final-full 可以清理并收敛全部会话。两阶段必须共用同一 publication single-flight/pending。
- 目标页面 settle 后才能正 ACK；timeout、generation replacement、未知 handle、合同不完整和返回栈异常都负 ACK。
- 投影顺序固定为：平台黑名单过滤 → 一个固定项置顶 → 其余原生顺序 → 去重。
- activation count、点击次数、selected 和 unread 不参与排序。
- 固定和黑名单必须使用当前平台正确的稳定身份：QQ/微信用 pseudonym，抖音 legacy 路线使用其现有 Store 身份。
- Dock coordinator、通知下拉和后台通知未读必须查询同一个当前生产 transport；禁止新旧 transport split-brain。
- QQ/微信通知必须先打开并稳定真实 SmallWindow Surface，再等待当前 `processGeneration + revision>0 + rebindComplete`；该三项只是可开始 lookup，不能把空/部分 inventory 上的 `not-found` 误当终态。通知到达时不存在的 handle 不得提前猜测或跨 generation 保存。
- 没有当前 QQ/微信 live generation 时，后台通知未读失败关闭，不启动 App 只为制造 Dock 状态，也不回退 legacy Store。
- 微信路由不 reset tab/root、不程序化选择列表行、不构造聊天 controller；抖音和 QQ 也只能调用各自已验证的原生入口。

## 7. SmallWindow

- SmallWindow 只承载真实 system-owned App Scene 和真实 remote client Surface。
- Scene acquisition、owner handoff、Surface readiness、Shell presentation、输入区域、Registry 和报告分别负责，不得用一个“ready”Boolean合并。
- 生产 Registry 最多一个 Interactive 与一个 Mounted；Mounted 不参与通用 LRU。
- 跨方向请求只能进入已证明的 warm/cold Bootstrap 或明确拒绝；不能回落 Direct 黑 Shell。
- Bootstrap 的 consumer/reservation 必须早于 Workspace 激活；target、underlay、source release 和 Atomic Reveal 必须使用同一事务 generation。
- 启动占位只允许覆盖最终小窗卡片、不可交互；它不能截图 Home、遮住整屏或冒充 live Surface。
- App 保持自己的原生 Scene bounds；Shell 只做 aspect-fit 和角色几何，不旋转或重排 App 内部布局。
- `MFPassThroughWindow` 在明确交互区域外必须返回 `nil`；不可用透明全屏根视图吞掉底层输入。
- 键盘使用独立 viewport、generation 和 exact Scene identity；不能继承整张 App 卡片 transform。
- AppSwitcher、锁屏和系统 owner 变化必须撤销对应视觉/输入，但不能仅凭 key window 或窗口可见性猜测 authority。
- 关闭先同步撤销视觉和输入，再执行异步 Scene 后台/保留事务；不得用固定延时隐藏代替关闭。
- 失败不得杀 App、销毁无法证明归属的系统 Scene、恢复黑 Shell或无条件拉起全屏 App。

## 8. 测试

- 缺陷修复先建立最小失败用例，再做单一修复，最后运行相关测试。
- 纯策略优先使用 C/Foundation 单测；私有调用链使用源码结构测试和设备证据组合。
- 稳定行为测试不得硬编码一次性 `control` 候选版本、package hash 或临时路径。
- 源码字符串测试只能保护局部结构；跨文件 transport、owner 和生命周期一致性必须有集成断言。
- 不把同一个失败脚本重复运行多次；先读首个错误并定位根因。
- 文档或纯注释改动只需链接/格式/事实核对和必要聚焦测试，不默认运行完整构建。
- 发布候选在测试入口健康后运行一次完整 `tests/run.sh`、`git diff --check`、Final 构建和包审计。
- 完整离线通过不等于目标设备 E2E。

## 9. 文档

当前文档只保留四种职责：

| 文件 | 内容 |
| --- | --- |
| `README.md` | 项目入口和快速事实 |
| `ARCHITECTURE.md` | 当前实际实现 |
| `CONSTRAINTS.md` | 长期不变量 |
| `DEVELOPMENT.md` | 当前未解决事项 |
| `PITFALLS.md` | 可复用的历史根因和禁止路线 |

模块 README 只解释本模块文件与边界。已经实施的设计、完成/否定的计划、逐包验证记录和完整 raw 时间线由 Git 历史承担，不继续留在当前导航中。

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
