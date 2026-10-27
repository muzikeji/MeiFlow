# Notification

更新：2026-10-27（基线 `1.0.4-008`）。通知到小窗的入口：下拉通知横幅与弹幕点按如何变成一次“打开这个 App 的这个会话”的请求，以及横幅在开窗后怎样收起。全部代码运行在 SpringBoard；2026-10-21 审查 D3 从 `SmallWindow/Interaction` 搬出（1.0.4-004）。

## 文件

| 文件 | 职责 |
| --- | --- |
| `MFNotificationSmallWindowController` | 下拉手势与弹幕点按的准入：取通知对象图里的 section 与身份、问 QuickReply 的会话查找、经 `MFNotificationWindowOpening` 请求小窗打开；结果回写到通知请求 |
| `MFNotificationConversationLookup` | 通知身份 → 会话句柄的查找（三平台），登记一次性身份挑战，交给 Transport 解析 |
| `MFNotificationIdentityCandidates` | 从通知对象图里取身份候选（QuickReply/Shared 的 `MFNotificationObjectGraph.h` 遍历器 + 本模块的访问块） |
| `MFNotificationBannerDismissal` | 开窗后收起横幅（16 / 17 两代横幅 hook 共用一份策略） |
| `MFNotificationGesturePolicy.h` | 下拉手势的纯判定 |
| `MFNotificationWindowOpening.h` | 本模块对 SmallWindow 的唯一要求：一个能按 bundle / 会话 / 目标（`MFNotificationOpenGoal`）打开小窗并回报结果的对象；由组合根 `MFSmallWindowComposition` 安装 Service 的实现 |

## 依赖

只 import `Runtime/` 与 `QuickReply/Shared`（加一处 `QuickReply/SpringBoard/MFNotificationUnreadQueue.h`）；不 import SmallWindow。SmallWindow 一侧经 `MFSmallWindowService+NotificationOpening` 实现协议；`Tweak.xm` 把横幅与弹幕点按接到控制器。

## 验证入口（项目根运行）

```sh
sh tests/MFNotificationConversationEntrySourceTests.sh
sh tests/MFNotificationObjectGraphWalkerSourceTests.sh
sh tests/MFNotificationBannerDismissSourceTests.sh
sh tests/run.sh
```
