# QuickReply

更新：2026-10-12。为微信、QQ、抖音提供原生会话清单、头像、未读、导航，以及 SpringBoard 端的会话 Dock 与通知身份解析。不提供发送消息接口。

## 进程与组件

| 进程 | 平台 | 组件 |
| --- | --- | --- |
| 微信 App | 微信 | `MFWeChatQuickReplyProbe` → `MFWeChatSessionInventoryProbe`（清单）、`MFWeChatLiveDisplayProducer` / `ItemBuilder`（live-v2 发布）、`MFWeChatAvatarProvider` / `NicknameProvider`、`MFWeChatUnreadEventProbe`、`MFWeChatSourceRelativeRouter`（导航）、`MFWeChatStableSessionPseudonym` |
| QQ App | QQ | `MFPlatformQuickReplyRuntime`（与抖音共用一个类）+ `MFPlatformQuickReplyHookCoordinator` + `.inc`：`MFQQQuickReplyAdapter+Inventory/Topology`、`MFQQAvatarProductionLoader`；`MFGlobalDockActivationCoordinator`（导航面准备）、`MFQQStableSessionPseudonym`、`MFQQDisplayCapabilityRegistry` |
| 抖音 App | 抖音 | 同一个 `MFPlatformQuickReplyRuntime` + `MFDouyinQuickReplyAdapter(.inc / +Selection.inc)`；旧 records 协议 |
| QQ / 微信通知扩展 | QQ / 微信 | `MF{QQ,WeChat}NotificationServiceIdentityProbe`：hook `didReceiveNotificationRequest:`，把身份信封写入 App Group |
| SpringBoard | 三平台 | `MFPlatformQuickReplyTransport`（三个服务端口）、`MFQuickSessionDockCoordinator`（每平台一个）、`MFQuickSessionDockView`、`MFQuickReplyDockProjectionPolicy`、`MFQuickReplySpringBoardStore`（仅抖音实际使用）、`MFQuickReplyDockPreferences`（handle 版）/ `MFQuickReplyPseudonymPreferences`（假名版） |
| 设置 | QQ / 微信 / 抖音 | 编译了 Store、两套偏好、`MFQQBlacklistLivePreview`（实际 QQ / 微信共用） |

三平台共用部分：`MFQuickReplyPlatform`（bundle / 进程识别）、`MFInProcessConversationRegistry`、`MFQuickReplyLiveDisplayState`、`MFABIContractMetadata` / `MFABICapabilityResolver` / `MFPlatformNativeAccess`（私有 ABI 能力门控）、`MFNotificationIdentityChallenge`、`MFQuickReplyVisibleSurface`。

## 两代协议

| | live-v2（微信、QQ） | records（抖音） |
| --- | --- | --- |
| App → SpringBoard | 假名 + 当前代 handle + 头像 + revision | 原始 identity + 昵称 + 头像 |
| SpringBoard 持久化 | 不持久化会话；偏好按假名 keyID | `sessions-douyin-v1.plist` 明文落盘 |
| 成员收敛 | 每次 revision 全量 | prefix / final-full / authoritative-empty |

## 关键规则

- Dock：黑名单 → 1 个固定项 → 原生顺序，可见 5 个；未读和点击次数不参与排序。只在该 App 的轻量小窗显示。
- 点击会话 = SpringBoard 下发激活命令，App 原生导航后 ACK；带 processGeneration、nonce、TTL。
- 通知下拉：微信 / QQ 用一次性身份挑战（30 秒，覆盖冷启动），抖音用 thread id → handle。
- 每平台单账号；processGeneration 是进程级 UUID，不感知进程内换号。

## 非生产文件

2026-10-12 已删除：20 个未编译的 `.m/.c` 及其头文件（旧 `MFQuickReplyTransport`、`MFWeChatConversationAdapter`、各类 Passive / Metadata 探针）、未被 include 的 `MFQQAvatarViewControlledSpike.inc`、编译了却无人调用的 `MFQQHighLevelRoute*Probe`，以及对应的旧测试。需要时可从 git 历史找回。记录见 [审查 §11](../docs/AUDIT-2026-10-12-CODE-REVIEW.md)。

## 已知结构问题

QQ / 抖音共用一个 158 属性的运行时类、两代协议与两套偏好并存、QQ / 微信身份实现高度相似、通知身份逻辑落在 SmallWindow——见 [审查 D3、D6、R4–R7、B3](../docs/AUDIT-2026-10-12-CODE-REVIEW.md)。
