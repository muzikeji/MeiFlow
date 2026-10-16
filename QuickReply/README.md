# QuickReply

更新：2026-10-15（基线 `0.8.8-404`）。为微信、QQ、抖音提供原生会话清单、头像、未读、导航，以及 SpringBoard 端的会话 Dock 与通知身份解析。不提供发送消息接口。

## 进程与组件

| 进程 | 平台 | 组件 |
| --- | --- | --- |
| 微信 App | 微信 | `MFWeChatQuickReplyProbe` → `MFWeChatSessionInventoryProbe`（清单）、`MFWeChatLiveDisplayProducer` / `ItemBuilder`（live-v2 发布）、`MFWeChatAvatarProvider` / `NicknameProvider`、`MFWeChatUnreadEventProbe`、`MFWeChatSourceRelativeRouter`（导航）、`MFWeChatStableSessionPseudonym` |
| QQ App | QQ | `MFPlatformQuickReplyRuntime`（与抖音共用一个类）+ `MFPlatformQuickReplyHookCoordinator` + `.inc`：`MFQQQuickReplyAdapter+Inventory/Topology`、`MFQQAvatarProductionLoader`；`MFGlobalDockActivationCoordinator`（导航面准备）、`MFQQStableSessionPseudonym`、`MFQQDisplayCapabilityRegistry` |
| 抖音 App | 抖音 | 同一个 `MFPlatformQuickReplyRuntime` + `MFDouyinQuickReplyAdapter(.inc / +Selection.inc / +Live.inc)`；live-v2（425 起，假名密钥 `MFQuickReplyPseudonymKeyMaterial`，会话假名与通知候选 `MFDouyinSessionIdentity`） |
| QQ / 微信通知扩展 | QQ / 微信 | `MF{QQ,WeChat}NotificationServiceIdentityProbe`：hook `didReceiveNotificationRequest:`，把身份信封写入 App Group |
| 微信本地通知 | 微信 | `MFWeChatLocalNotificationIdentityProducer`：主进程 hook `UNUserNotificationCenter addNotificationRequest:`，给微信后台运行时自己发的通知追加同一信封（412） |
| SpringBoard | 三平台 | `MFPlatformQuickReplyTransport`（三个服务端口）、`MFQuickSessionDockCoordinator`（每平台一个）、`MFQuickSessionDockView`、`MFQuickReplyDockProjectionPolicy`、`MFQuickReplySpringBoardStore`（仅抖音实际使用）、`MFQuickReplyDockPreferences`（handle 版）/ `MFQuickReplyPseudonymPreferences`（假名版） |
| 设置 | QQ / 微信 / 抖音 | 编译了 Store（427 删除）、两套偏好、`MFQQBlacklistLivePreview`（三平台共用） |

三平台共用部分：`MFQuickReplyPlatform`（bundle / 进程识别）、`MFInProcessConversationRegistry`、`MFQuickReplyLiveDisplayState`、`MFABIContractMetadata` / `MFABICapabilityResolver` / `MFPlatformNativeAccess`（私有 ABI 能力门控）、`MFNotificationIdentityChallenge`、`MFQuickReplyVisibleSurface`。

## 两代协议

| | live-v2（微信、QQ，425 起抖音） | records（抖音 425 前，427 删除） |
| --- | --- | --- |
| App → SpringBoard | 假名 + 当前代 handle + 头像 + revision | 原始 identity + 昵称 + 头像 |
| SpringBoard 持久化 | 不持久化会话；偏好按假名 keyID | `sessions-douyin-v1.plist` 明文落盘 |
| 成员收敛 | 每次 revision 全量。抖音：冷启动先发容器内的上次清单，之后每页合并、只在列表全部加载后移除（426，`MFDouyinInventoryCache`） | prefix / final-full / authoritative-empty |

## 关键规则

- Dock：黑名单 → 1 个固定项 → 原生顺序，可见 5 个；未读和点击次数不参与排序。只在该 App 的轻量小窗显示。
- 点击会话 = SpringBoard 下发激活命令，App 原生导航后 ACK；带 processGeneration、nonce、TTL。
- 通知下拉、弹幕点按与后台未读：三平台都用一次性身份挑战（30 秒，覆盖冷启动；App 回答“未找到”时每秒重发查询、最多 8 次）。抖音的令牌来自通知 thread 及其 19 位短 ID 窗口与通用字段，抖音进程用会话的短 ID 匹配（425 起；此前 SpringBoard 用明文身份比对 thread）。
- 每平台单账号；processGeneration 是进程级 UUID，不感知进程内换号。

## 遗留与死分支

- `MFQuickReplySpringBoardStore` 只接受抖音 `sessions-douyin-v1.plist`，425 起抖音不再写入，426 连同文件删除；微信 / QQ 走 live-v2，`storeForPlatformBundleIdentifier:` 对它们返回 nil。设备上旧版本留下的 `sessions-v2.plist`、`sessions-qq-v1.plist` 不再被读取。
- `activationCount` 在 App、Transport、Store 中维护（66 处），排序从不使用。

## 已知结构问题

QQ / 抖音共用一个 158 属性的运行时类；两代协议与两套偏好并存；QQ / 微信通知身份 Envelope / Material 成对实现（8 行窗口重复 131 / 116 处）；通知会话逻辑落在 `SmallWindow/Interaction/MFNotificationSmallWindowController`；每条 QQ / 微信通知都会登记一次身份挑战并排队未读解析（App 未运行时在挑战有效期内反复重试）——见 [审查 §6–§8](../docs/AUDIT-2026-10-15-CODE-REVIEW.md)。
