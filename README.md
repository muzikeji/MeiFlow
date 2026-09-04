# MeiFlow（魅流）

MeiFlow 是面向 RootHide 环境的 iOS 17.1.1 `arm64e` tweak。它不是独立 App，也没有后端服务；主 dylib 注入 SpringBoard 与 UIKit 进程，在同一个包内提供通知弹幕、真实 App Scene 小窗、屏幕级键盘协作，以及微信、QQ、抖音头像 Dock。

本文描述 2026-09-04 当前工作树，而不是 README 历史、旧候选包或 Git `HEAD`。当前 `control` 包序号为 `0.8.8-258`；产品版本、运行报告 build 和报告 schema 仍分别是 `0.8.8`、`808`、`68`。

## 文档入口

- [运行架构](docs/ARCHITECTURE.md)：实际编译入口、进程矩阵、模块关系、调用链和状态所有权。
- [长期约束](docs/CONSTRAINTS.md)：系统范围、私有 ABI、数据、文档、测试和发布边界。
- [当前开发状态](docs/DEVELOPMENT.md)：当前工作树已经确认的缺陷、技术债和验证缺口。
- [踩坑与当前规则](docs/PITFALLS.md)：从历史证据中保留下来的长期规则，不作为当前功能说明。
- [Barrage 模块](Barrage/README.md)、[QuickReply 模块](QuickReply/README.md)、[SmallWindow 模块](SmallWindow/README.md)：模块内导航。

旧候选的逐包计划、一次性规格和完整取证时间线不再保留在当前开发入口；已经进入 Git 的内容仍可从 Git 历史查询。判断当前实现时，不得以历史提交、旧包编号或已删除文档覆盖现有源码和有效配置。

## 支持范围与注入方式

实际包和运行门同时限制环境：

- `TARGET = iphone:clang:latest:17.1`；
- `ARCHS = arm64e`；
- `THEOS_PACKAGE_SCHEME = roothide`；
- 包依赖 `firmware >= 17.1.1` 且 `< 17.1.2`；
- `%ctor` 再通过 `MFRuntimeSupport` 精确要求系统版本 `17.1.1`。

`MeiFlow.plist` 注入：

```text
com.apple.springboard
com.apple.UIKit
com.tencent.mqq.notificationService
```

这是“广注入、窄启动”：dylib 可以进入 UIKit App，同时精确进入 QQ Notification Service；`%ctor` 会按 SpringBoard、普通 App、微信、QQ、抖音和 extension 身份分别启动组件。QuickReply 平台 App 仍验证精确 bundle、process name 并拒绝 extension；QQ extension 分支只启动只读身份探针后立即返回。

## 真实进程拓扑

```text
SpringBoard
  ├─ MFBarrageEventBridge / MFInterprocessBridgeCore server
  ├─ MFQuickReplyTransport legacy server
  │    └─ 启动 MFPlatformQuickReplyTransport 三个平台端点
  ├─ MFQuickSessionDockCoordinator
  ├─ MFKeyboardCarrierController
  ├─ MFNotificationSmallWindowController
  ├─ MFNormalAppLaunchObserver / Launcher / 全屏缩小手势
  └─ MFSmallWindowService root router

普通第三方 UIKit App
  ├─ MFForegroundBarrageClient
  ├─ MFAppSceneStatePublisher
  └─ MFKeyboardClientRuntime + UIKit 键盘转发 hooks

WeChat / com.tencent.xin / WeChat
  └─ MFWeChatQuickReplyProbe
       ├─ MFWeChatSessionInventoryProbe
       ├─ MFWeChatUnreadEventProbe
       ├─ MFWeChatLiveDisplayProducer
       └─ MFWeChatSourceRelativeRouter

QQ / com.tencent.mqq / QQ
  └─ MFPlatformQuickReplyRuntime
       ├─ QQ topology / inventory / avatar / unread
       ├─ QQ live-v2 publication
       └─ QQ C2C / group native activation

QQNotificationService / com.tencent.mqq.notificationService / appex
  ├─ MFQQNotificationServiceIdentityProbe（精确 hook 与 identity producer）
  ├─ MFQQNotificationServiceProtobufProbe（有界格式/三段准入）
  └─ notification identity material/envelope（extension 只读）

Douyin / com.ss.iphone.ugc.Aweme / Aweme
  └─ MFPlatformQuickReplyRuntime
       ├─ global inventory / avatar / unread
       └─ high-level global transfer + return transaction

Preferences
  └─ MeiFlowPrefs：配置、三平台黑名单和 QQ/微信 live 预览
```

`Tweak.xm:%ctor` 是唯一进程启动入口；`Makefile` 是当前生产编译集合。仅仅存在于目录中的 `.m`、`.c`、`.inc` 或测试文件，不代表它进入包或在运行时启动。

## 三条核心业务链

### 1. 通知弹幕

```text
BBServer publishBulletin:destinations:
  -> 系统原实现
  -> 目标 section、destination 和加载时间过滤
  -> MFNotificationEvent 值对象
  -> MFBarrageEventBridge
  -> SpringBoard 有界内存队列（最多 40 条、3 秒生命周期）
  -> Darwin notification 只负责唤醒
  -> 前台 App 通过 CFMessagePort 拉取
  -> active UIWindowScene 二次校验
  -> MFBarrageController
  -> 宿主 App 已有 window 中的透明、非交互弹幕
```

Barrage 不持有 SmallWindow Scene，不创建第二个 App `UIWindow`，也不改宿主 root controller 或方向。通知标题和正文只存在于短生命周期事件中，不进入 QuickReply、持久报告或日志。

### 2. 真实 App 小窗

SmallWindow 在 SpringBoard 内采用一个 root router、每 bundle 一个 worker、全局一个 Registry。Registry 最多维护两个 floating record：一个 Interactive（Lightweight）和最多一个 Mounted（Mini 或 EdgeHidden）；新选择只替换 Interactive，不对 Mounted 做通用 LRU。

```text
Launcher / 通知下拉 / 全屏缩小 / 现有角色恢复
  -> MFSmallWindowService root router
  -> latest-wins 与全局 transition gate
  -> MFSmallWindowSessionRegistry selection plan
  -> bundle worker + MFSmallWindowOpenTransaction
  -> owner / underlay / exact Scene 取证
  -> MFSmallWindowOpenRoutePolicy
  -> Scene acquisition 或 owner handoff
  -> HostedSession + 隐藏 Shell
  -> native Surface readiness
  -> underlay 恢复与 source release（Bootstrap 路线）
  -> Atomic Reveal
  -> Lightweight / Mini / EdgeHidden
  -> Registry、SurfaceLease 与报告提交
```

当前 OpenRoute：

| 路线 | 使用条件 | 关键边界 |
| --- | --- | --- |
| `DirectSystemScene` | 同方向，或无需强制跨方向 Bootstrap | 取得/复用真实 system-owned Scene；不是截图或 synthetic Surface |
| `CrossAspectBootstrapHandoff` | 已存在 exact 后台 Scene，且目标与显示跨方向 | 先预登记 consumer，再由正常 Workspace 激活取得原生 source Presenter |
| `CrossAspectColdBootstrapHandoff` | 权威证明目标没有 Scene，且跨方向 | bundle reservation 必须早于冷启动，取得 exact Scene 后才允许 handoff |
| `ExactOwnerHandoff` | 目标已经是当前全屏 owner，且 exact handoff 能力成立 | make-before-break；不是通用冷启动 fallback |
| `Rejected` | owner、underlay、Scene 或 ABI 证据不足 | fail-closed，不退回黑 Shell、截图或猜测式 Direct |

Shell 只负责显示、几何和明确输入区域；Scene Provider 只负责获得 Scene；Coordinator 只负责状态转换；Router 负责全局顺序。关闭时先同步撤销输入和视觉，再异步处理 Scene 后台/保留事务，不能用“隐藏几秒”代替关闭。

### 3. 头像 Dock 与原生会话切换

SpringBoard 对每个平台维护独立 Dock coordinator。三平台共享 Dock View 和投影规则，但不共享 generation、nonce、原生对象、selector 或 route ABI。

| 平台 | 当前显示通道 | 长期偏好身份 | 激活路线 |
| --- | --- | --- | --- |
| 微信 | `MFPlatformQuickReplyTransport` live-v2，Store-free 当前快照 | WeChat container 生成的 stable-session pseudonym；SpringBoard 只持久化固定/黑名单 pseudonym | 当前可见 navigation 上调用 `PushOtherBaseMsgControllerByContact:navigationController:animated:`，验证目标 chat，支持嵌套路由压平并由原生 Back 返回原 source |
| QQ | `MFPlatformQuickReplyTransport` live-v2，Store-free 当前快照 | QQ 独立 stable-session pseudonym；只持久化固定/黑名单 pseudonym | C2C 与群聊各自使用已验证的 QQ 原生高层路线 |
| 抖音 | `MFPlatformQuickReplyTransport` legacy Store snapshot | SpringBoard Store opaque handle | App 全局 high-level transfer、settle、连续会话压平和返回事务 |

live-v2 每项包含：

```text
opaqueHandle（SpringBoard 生成）
stableSessionPseudonym
ordinal
avatarData
nickname
selected
hasUnread
activationAvailable
```

原始 username、peer identity、消息正文、URL、草稿和原生对象不进入 SpringBoard live-v2 snapshot。头像、昵称和当前 snapshot 不写入 QQ/微信长期偏好；只持久化绑定的 pseudonym key ID、一个固定 pseudonym 和黑名单 pseudonym 集合。

投影顺序统一为：平台黑名单过滤 → 一个可选固定项置顶 → 其余当前原生顺序。点击次数、未读和当前选中状态不参与排序。Dock 一屏五个槽位，但可横向访问完整投影。

## 当前实现状态

本轮已按当前代码闭合三个缺陷，详情见 [当前开发状态](docs/DEVELOPMENT.md)：

1. QQ/微信 notification identity consumer 改为一次性 token；SmallWindow 先打开真实 Surface，再等待当前 generation snapshot，App 只有唯一匹配当前 `clientRecordID` 后才绑定 handle 并原生激活；
2. QQ/微信 notification unread、record existence、snapshot 和 activation 已统一到 platform live-v2，旧微信 transport 不再作为通知 fallback；
3. 微信完整 inventory publication 已加入单槽 latest-wins 和 stale completion ownership，并完成一次受控设备 in-flight 交错验证；
4. 9 处与源码合同无关的精确 `control` revision 判断已经删除，并增加防回归测试。

QQ `0.8.8-254` 已完成冷启动好友与热进程群通知设备闭环。好友样本从 `revision=1/items=0` 的 `not-found` 开始，随 21/62 条更高 revision 两次由 `notificationLookupReady=1` 驱动 App 直接 fetch，最终唯一命中 C2C、调用 `commonutil-c2c`、按 `chatType=1 + peerUIN` settle，SpringBoard 终态为 `acknowledged=1/success=1/exactConversationRouted=1`。群样本的 background unread 和下拉 lookup 都唯一命中 `matchedGroup=1/activationAllowed=1`，通过 `groupremote-group`、`chatType=2 + peerUIN` settle 并得到同样正 ACK。旧未编译 QQ route 和已编译被动 probe 无 invocation，不得写成本次成功路径。微信 E1b 已在 257 完成好友/群冷启动设备闭环。抖音 Dock 延迟已定位为 manager/first-page readiness 后仍等待全量分页才首次 publication，并非头像下载慢；258 current-prefix + final-full 已完成设备验证，真实头像首显从 257 的 11.83 秒提前到日志 6.94 秒、用户体感约 8 秒。

微信 `8.0.76 (8.0.76.36)` 的 E1a 前冷启动样本已证明原失败点在 identity，不是 route：SpringBoard 从通知外壳生成 5 个 token，微信发布 263 条 current records 且 `routeReady=1`，revision 1/2 都返回 `not-found`，最终 request timeout，`MFWeChatSourceRelativeRouter` 未调用。当前 Notification Service extension UUID 为 `D4CDCC27-E8EC-3EFB-B611-50839FBBA061`、SHA-256 为 `2dd2d2d57268a3ca22ea6386b15c922e9bddd7aac31c6226b5ab023ab4db4e23`。二进制证明 `NotificationService -didReceiveNotificationRequest:withContentHandler:` 会调用 `ChatMessageIntentHandler +handleNotificationContent:userInfo:contentHandler:`，后者从 inner `userInfo[@"u"]` 读取 username；该值没有进入可被 SpringBoard 消费的 intent `conversationIdentifier/contactIdentifier`。255 E0 好友样本已确认 exact extension、outer/inner ABI 和只读 hook 全部准入；inner userInfo 为 17 项字典，`u/url/id/t/nst` 均存在且为非空无控制字符字符串，其中 `u` 长度 19。原 content/userInfo/handler 原样转发一次，`notificationMutated=0/sharedStateWritten=0`；SpringBoard 仍只生成原有 4 个外壳 token。E0 只证明运行形状，不以字符串长度推断会话身份。

256 E1a 已完成好友与群聊两条真正冷启动设备 dry-run。主微信作为唯一 writer 把现有 key/key ID 镜像到 `group.com.tencent.xin`，extension 只读；`u` 使用与长期 stable pseudonym 域隔离的 `wxnp1` HMAC，最终 content 副本只增加 version/keyID/32-byte pseudonym。两条样本中 SpringBoard 都得到 `wechatEnvelopePresent=1/envelopeCount=1/validEnvelopeCount=1/genericFallback=0`，冷启动主微信都发布 263 条 current records，随后以单个 challenge token 唯一命中当前会话，得到 `resolverMatched=1/dryRunMatched=1`。好友 `u` 长度 19，群聊 `u` 长度 20；二者都按 E1a 合同返回 nil record ID、`reason=not-ready/activationAllowed=0`，没有调用 Router。E1a 已证明 notification `u` 能分别唯一映射当前好友和群会话，但尚未实现生产激活与精确会话 settle。

257 E1b 已把不可激活的 dry-run policy 替换为单一 production activation policy：仅合法 current UUID 与 resolver `matched` 的一致组合返回原 `clientRecordID`、`reason=matched/activationAllowed=1`；零/多匹配、无效 challenge、无效或不一致 record 继续负终结。lookup ACK 若精确返回 `nextCommand=activation`，App 在清除 active lookup 后直接 fetch 下一命令，Darwin 仅保留辅助唤醒。extension 仍只修改 final content 副本，并已移除误导性的 `observerOnly/dryRun` 日志。13 项相邻聚焦测试、arm64e 编译与包体检查通过。257 好友和群聊两条真正冷启动设备样本均从新 generation 的 revision 0 等到 263 条 revision 1 current records；好友 `u` 长度 19、群聊长度 20，二者都唯一命中并得到 `activationAllowed=1/activationCommandReady=1`。两条 SourceRelativeRouter preflight、唯一 native push、contact/navigation/window/scene/stack/top settle 均全部通过，终态均为 `acknowledged=1/success=1/exactConversationRouted=1`；视觉分别进入对应好友和群聊。微信通知精确会话 Bug 已在 257 闭环。

微信 publication 的受控设备交错也已在 257 通过：revision 10 提交后暂停 SpringBoard 4 秒，第二次 `notify-new-msg` 的 inventory/rebind 在 revision 10 completion 前到达，因此进入 latest-wins pending；恢复后 revision 10 先以一个 changed 和两个 idempotent retry 收敛，随后 pending 被 drain 为 revision 11，SpringBoard 接受 `changed=1/idempotent=0`，App completion 为 `accepted=1/current=1`。未复现丢更新或旧 completion 清错新 flight，因此不再修改微信代码。

258 抖音只调整首次 inventory publication 时机：当当前进程 first-page base array 非空且每个 native model 的 identity、conversation type、transfer type 均通过现有合同，就先发布 current-prefix；若 preflight 时 base array 仍为空，则在首个 page completion 后尝试。prefix 不清理未加载后页，final-full 继续要求全局/refactor 精确计数一致、完全 exhausted，并独占 stale-session 清理。两阶段共用现有 `publishInFlight/publishPending`，不强制创建 manager、不读取旧 Store 生成 native session、不改 high-level route。7 项相邻聚焦测试、arm64e 编译和包体检查通过。258 真冷启动中，current-prefix 在请求后 6.94 秒发布 19 个当前会话、18 个立即命中真实头像缓存；final-full 在 12.27 秒收敛为当次动态的 165 个会话，完整计数、exhausted、cleanup 和 completion 均成功。用户体感约 8 秒看到真实头像，随后点击正确进入会话；点击发生在 final-full 后，因此不把它写成 prefix 阶段点击证明。

## 设置与 IPC

PreferenceLoader 页面由 `prefs/Resources/Root.plist` 定义，当前包括：

- 弹幕轨道、速度、颜色和高度；
- SmallWindow 总开关、横屏 Panda 入口、竖屏底角入口；
- 默认关闭的屏幕级键盘下沉；
- 通知下拉打开所属 App 的 Lightweight；
- 微信、QQ、抖音会话黑名单；
- 有界的开发取证入口。

IPC/profile 分工：

| profile / port | 允许进程 | 数据用途 |
| --- | --- | --- |
| `MeiFlow.plist` / `com.xcode.meiflow.ipc` | UIKit App | Barrage、Scene 状态、键盘状态 |
| `MeiFlowQuickReply.plist` / `com.xcode.meiflow.quickreply.ipc` | 微信 | 旧微信 Store transport；当前 Dock 不使用 |
| `MeiFlowQuickReplyWeChatV2.plist` / `...wechat.v2.ipc` | 微信、Preferences | 微信 live-v2、激活和黑名单预览 |
| `MeiFlowQuickReplyQQ.plist` / `...qq.ipc` | QQ、Preferences | QQ live-v2、激活和黑名单预览 |
| `MeiFlowQuickReplyDouyin.plist` / `...douyin.ipc` | 抖音 | 抖音 snapshot、未读和激活 |

Darwin notification 只表示“可能有新状态”，真正的数据通过有界 CFMessagePort request/reply 获取。任何通道都必须校验精确 endpoint、进程 generation、nonce、schema、数量、字节和 TTL。

## 构建与验证

`build.sh` 会把当前项目复制到无空格临时目录，使用相邻的 `theos-roothide` 和现代 `ldid` 构建，再把生成包复制回 `packages/`：

```sh
./build.sh
```

可通过环境变量覆盖依赖位置：

```sh
THEOS_ROOTHIDE=/absolute/path/to/theos-roothide \
LDID_BINARY=/absolute/path/to/ldid \
./build.sh FINALPACKAGE=1
```

测试入口仍是：

```sh
./tests/run.sh
```

精确 `control` revision 测试硬编码已经移除；完整入口本轮已启动一次，但在既有 `MFResponsibilitySliceSourceTests.sh` 停止：当前 `MFPlatformQuickReplyRuntime.m` 仍高于 `<3000` 行架构护栏。notification revision-retry、QQ 群策略、微信 E0/E1a/E1b 和抖音 current-prefix/final-full 相关聚焦测试均已通过；`build.sh` 已生成并验查 `0.8.8-258-1+debug` RootHide `arm64e` 包，SHA-256 为 `ab312a4a4e09ba09bbf4ad517303b0bceea43c90b1df2c124dbf46be18014d5d`。三个依赖已缺失 218/219/220 历史 `.deb` 的 baseline 脚本不能作为当前回归结论；也不能据聚焦通过宣称全量测试通过。

本地测试、源码字符串检查、编译和包结构只能证明对应边界。SpringBoard/FrontBoard 私有 Scene、真实 Surface、触摸、方向、键盘、App 原生 ABI 和返回行为必须由同一候选的目标设备日志与视觉操作验证。

## 维护规则

- 当前编译入口、有效配置、实际调用链和状态机决定“代码正在做什么”；文档和注释不能反向定义实现。
- 真机行为结论必须来自同一候选、连续日志和明确操作；旧版本真机结论只能证明历史样本。
- 不把一个平台的私有 selector、类型或路线复制到另一个平台。
- 不用截图、透明遮罩、第二 App `UIWindow` 或延时隐藏伪装真实 Scene、真实输入或真实关闭。
- 修复缺陷前先建立可复现路径和单一根因；不要在同一候选混入无关重构。
- 当前文档只维护稳定事实、长期约束、当前问题和长期踩坑；逐包流水账由 Git 历史承担。
