# QuickReply

更新：2026-11-25（基线 `1.0.4-016`）。为微信、QQ、抖音提供原生会话清单、头像、未读、导航，以及 SpringBoard 端的会话 Dock 与通知身份解析。不提供发送消息接口。

## 进程与组件

2026-10-26 审查 D15 起目录按进程分（每个单元进它经 include 图可达的那一个进程组；进程目录只 import 自己与 `Shared`，`tools/audit_coupling.py` 的 `quickReplyProcessViolations` 为空，守卫 `MFQuickReplyProcessDirectorySourceTests`）：`Shared/`（16 个单元 6,116 行：Transport、平台识别、假名、信封、挑战、能力解析、对象图遍历等三平台与 SpringBoard 共用的值层）、`SpringBoard/`（7 / 1,959：Dock 协调器与视图、投影、交互策略、未读队列、遗留数据清理）、`WeChat/`（15 / 5,450）、`App/`（21 / 5,383：QQ / 抖音运行时与它持有的两个平台适配器 `MFQQQuickReplyAdapter` / `MFDouyinQuickReplyAdapter`（2026-10-26 审查 D6 两步，平台状态是适配器自己的）、hook 协调器、能力探针、“收付款”快捷操作）、`Extension/`（2 / 1,272：QQ 通知扩展身份与 protobuf）。

| 进程 | 平台 | 组件 |
| --- | --- | --- |
| 微信 App | 微信 | `MFWeChatQuickReplyEntry` → `MFWeChatSessionInventory`（清单）、`MFWeChatLiveDisplayProducer` / `ItemBuilder`（live-v2 发布）、`MFWeChatAvatarProvider` / `NicknameProvider`、`MFWeChatUnreadEvents`、`MFWeChatSourceRelativeRouter`（导航）、`MFWeChatStableSessionPseudonym` |
| QQ App | QQ | `MFPlatformQuickReplyRuntime`（与抖音共用一个类）+ `MFPlatformQuickReplyHookCoordinator` + 运行时持有的 `MFQQQuickReplyAdapter`（2026-10-26 审查 D6 两步：编进 `+Topology.inc`、`+Observation.inc`、`+Inventory.inc`、`MFQQAvatarProductionLoader.inc`；类扩展的 25 个属性是它自己的，在 `MFQQQuickReplyAdapter+Private.h`）；1.0.4-014 起清单收录“我的电脑”（chatType 8，按固定 UID 识别，经 QQ 自己的 `FADataLineTransferMgr` 入口打开）；`MFGlobalDockActivationCoordinator`（导航面准备）、`MFQQStableSessionPseudonym`、`MFQQDisplayCapabilityRegistry` |
| 抖音 App | 抖音 | 同一个 `MFPlatformQuickReplyRuntime` + 运行时持有的 `MFDouyinQuickReplyAdapter`（编进 `MFDouyinQuickReplyAdapter.inc` / `+Selection.inc` / `+Live.inc`；类扩展的 25 个属性是它自己的，`MFDouyinQuickReplyAdapter+Private.h`；审查 D6 两步）；live-v2（425 起，会话假名与通知候选 `MFDouyinSessionIdentity`） |
| 三平台 | 各 App | 假名密钥 `MFQuickReplyPseudonymKeyMaterial`（435 起三平台共用一份实现；三平台都存容器内文件；微信 1.0.4-012 起另在自身 standard defaults 留同一条记录，文件被微信的存储清理清掉后依次从该副本、App Group 镜像恢复（撤回 1.0.4-002 按审查 B22 做的迁出，用户决定 2026-11-19）；magic `MFQQKEY1` / `MFPSKEY1` / `MFWXKEY1` 各自沿用） |
| QQ / 微信通知扩展 | QQ / 微信 | `MFQQNotificationServiceIdentity`（`Extension/`）与 `MFWeChatNotificationServiceIdentity`（在 `Shared/`：微信主 App 的本地通知信封也用它的函数）：hook `didReceiveNotificationRequest:`，用主 App 镜像到 App Group 的密钥给通知加身份信封（`MFNotificationIdentityEnvelope` / `MFNotificationIdentityMaterial`，436 起两平台共用，按平台表区分） |
| 微信本地通知 | 微信 | `MFWeChatLocalNotificationIdentityProducer`：主进程 hook `UNUserNotificationCenter addNotificationRequest:`，给微信后台运行时自己发的通知追加同一信封（412） |
| SpringBoard | 三平台 | `MFPlatformQuickReplyTransport`（三个服务端口）、`MFQuickSessionDockCoordinator`（每平台一个）、`MFQuickSessionDockView`、`MFQuickReplyDockProjectionPolicy`、`MFQuickReplyPseudonymPreferences`（固定 / 黑名单，按假名）；`MFQuickReplyRetiredData`（SpringBoard 启动时删除 429 前遗留的明文 Store 目录与按句柄的偏好键） |
| 设置 | QQ / 微信 / 抖音 | `MFQuickReplyPseudonymPreferences`、`MFQQBlacklistLivePreview`（三平台共用） |

三平台共用部分：`MFQuickReplyPlatform`（bundle / 进程识别）、`MFNotificationObjectGraph.h`（通知对象图的 7 个基础子节点 selector，SpringBoard 侧三处遍历共用，2026-10-21 审查 R29）、`MFQuickReplyLiveDisplayState`、`MFABIContractMetadata` / `MFABICapabilityResolver` / `MFPlatformNativeAccess`（私有 ABI 能力门控）、`MFNotificationIdentityChallenge`、`MFQuickReplyVisibleSurface`。

## 协议：live-v2

三平台都只用 live-v2（微信、QQ 起初即是，抖音 425 起）。App → SpringBoard 发布假名 + 当前代 handle + 头像 + revision，每个 revision 是完整替换；SpringBoard 只在内存中保存，不持久化任何会话，偏好按假名 keyID 存。抖音冷启动先发容器内的上次清单，之后每页合并、只在列表全部加载后移除（426，`MFDouyinInventoryCache`，只在抖音自己的容器里）。

429 删除了旧的 records 协议：消息 101（明文身份 + 昵称 + 头像整表发布）、SpringBoard 端 `MFQuickReplySpringBoardStore`（`sessions-douyin-v1.plist`）、按句柄的 Dock 固定 / 黑名单（`MFQuickReplyDockPreferences`）、`MFInProcessConversationRegistry` 与 `activationCount`。设备上 429 前留下的目录与偏好键由 `MFQuickReplyRemoveRetiredSpringBoardData` 在 SpringBoard 启动时删除。

## 关键规则

- Dock：黑名单 → 1 个固定项 → 原生顺序，可见 5 个；未读不参与排序（点击次数 429 起不再记录）。只在该 App 的轻量小窗显示。
- 点击会话 = SpringBoard 下发激活命令，App 原生导航后 ACK；带 processGeneration、nonce、TTL。
- 通知下拉、弹幕点按与后台未读：三平台都用一次性身份挑战（30 秒，覆盖冷启动；App 回答“未找到”时每秒重发查询、最多 8 次）。抖音的令牌来自通知 thread 及其 19 位短 ID 窗口与通用字段，抖音进程用会话的短 ID 匹配（425 起；此前 SpringBoard 用明文身份比对 thread）。
- 未读归 App：通知打的未读标记要等 App 确认，10 秒内没有确认即撤回，小窗里正开着的会话不打标记（2026-11-30）。清单 / 未读的发布只在“App 在前台且没有 Dock 宿主”时暂缓，宿主挂上或 App 退到后台时补发。
- 每平台单账号；processGeneration 是进程级 UUID，不感知进程内换号。
- 微信首次清单枚举不在启动窗口内：进程仍在启动（Inactive）时等 did-become-active，一直不激活的启动用 6 秒 × 5 轮回退（438，审查 B24）。

## 已知结构问题

QQ / 抖音共用一个运行时类（本体 1,230 行 + 共享管线 4 个 `.inc` 1,692 行；类扩展在 `MFPlatformQuickReplyRuntime+Private.h`，65 个 `@property`，全是共享状态；平台切片 2026-10-26 审查 D6 两步起编进运行时持有的 `MFQQQuickReplyAdapter`（4 个 `.inc` 1,615 行，25 个属性）与 `MFDouyinQuickReplyAdapter`（3 个 `.inc` 2,463 行，25 个属性），切片读自己的状态 `self.<名字>`、读运行时 `self.runtime.<名字>` 221 处、调用运行时 `[self.runtime …]` 37 处，运行时与共享管线读平台状态 `self.qqAdapter.<名字>` / `self.douyinAdapter.<名字>` 58 处、调平台方法 20 处；`observeControllerDidAppear:` 按平台各一份，运行时按 `platformIdentifier` 分派）；通知会话逻辑 2026-10-26 起住在顶层 `Notification/`（审查 D3）；后台新通知只在该 App 本次 SpringBoard 会话已连接（完成 hello）时登记一次性挑战并排队未读解析，从未连接的 App 直接跳过（408 起，三平台相同）；QQ / 抖音的 live 发布 434 起共用 `MFQuickReplyLivePublication.inc`；本目录 2026-10-26 起按进程分成五个子目录（审查 D15；此前平铺 131 个文件、混合五种进程角色）——见 2026-10-21 审查 §6–§7。2026-11-25 审查新登记与处理（1.0.4-015）：三个 App 里的清单 hook、枚举与整份发布不看“启用小窗”、也不看有没有小窗在用（B39）——SpringBoard 一侧已改：没有 Dock 宿主时快照原样暂存、不建图，三平台的协调器都在第一次挂载时启动；App 一侧按需发布：SpringBoard 用 notify 状态发布“该平台有没有 Dock 宿主”（`Shared/MFQuickReplyDockDemand`），没有宿主时微信的列表 / 未读事件只置脏标记（`requestRefreshForSessionEvent:`），QQ / 抖音变化后的清单在 `submitLiveDisplayItems:` 处暂缓，宿主挂上后各补发一次；启动、回到前台、新连接的首次发布与撤回不受影响。真机取数（微信 217 个会话）：一次枚举 + 发布占微信主线程 381 ms、SpringBoard 主线程 100 ms、1.19 MB（详细日志下的 `attempt-cost` 与 `live-display-server event=served`）。Transport 服务端入口已拆成 63 行的分派 + 8 个 `+serve…Request:state:` 方法（D24），客户端与服务端已分开：`MFPlatformQuickReplyTransport.m` 是 SpringBoard 服务端，`MFPlatformQuickReplyTransportClient.m` 是 App 客户端，共用 `MFPlatformQuickReplyTransportWire.h`。IMP 剥离与“找直接实现者”已改用 `MFPrivateABI.h`（R31）；微信入口启动时的能力快照只在详细日志打开时计算（F18）——见 [2026-11-25 审查 §6–§12](../docs/AUDIT-2026-11-25-ARCHITECTURE-REVIEW.md)。

## 名字与职责

2026-10-22 起生产组件不再带 Probe 的名字（旧名 → 新名的映射见 2026-10-21 审查后记；`MFWeChatQuickReplyEntry` 等几个类的单例方法仍叫 `sharedProbe`，日志标签仍是 `quick-reply-probe`）：`MFWeChatSessionInventory`（微信会话清单）、`MFWeChatUnreadEvents`（未读）、`MFWeChatQuickReplyEntry`（微信入口）、`MF{QQ,WeChat}NotificationServiceIdentity` 与 `MFQQNotificationServiceProtobuf`（通知扩展写信封）、`MFQuickReplyRuntimeValues`（取值策略）——删了功能就断。真正的开发期取证只有 `MFPlatformConversationABIDiagnosticProbe`（428 起只在详细模式运行）与 `MFQQRemoteNotificationRoute` 的两个取证 hook（431 起同样只在详细模式安装；它的基础路由 hook 是生产的，QQ 单聊激活经它调用，`isBasicRouteInstalled` 被路由就绪判断读取）。`MFAppShortcutPerformer` 与会话无关：它在 QQ 进程里执行“更多”面板“收付款”的快捷操作，并引用 `Runtime/MFSmallWindowFunctionCatalog.h`（功能目录 2026-10-22 按审查 D13 搬到 Runtime，QuickReply 不再 import SmallWindow）。
