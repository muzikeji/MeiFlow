# Barrage

更新：2026-10-15（基线 `0.8.8-403`）。把微信、QQ、抖音、抖音极速版的通知，以弹幕形式绘制在当前全屏横屏 App 的窗口上。

```text
SpringBoard  BBServer publishBulletin（Tweak.xm hook）
  ├─ MFNotificationSmallWindowController observePublishedBulletin   ← 会话未读，属于 QuickReply / SmallWindow
  └─ MFLogBulletin：过滤来源 / 总开关 / 仅通知中心 / 加载前 → MFBarragePreferences（缓存）→ MFBarrageComposer 合成一行
        → MFBarrageCoalescer 洪峰合并（同发送者 2.5 s 一条，窗口结束补“N 条新消息”）→ MFBarrageEventBridge publishEvent
        → 全局 IPC 缓冲（40 条，3 秒）+ Darwin barrage-event
App          MFForegroundBarrageClient 拉取 → 检查前台活跃 + SpringBoard 资格
        → MFBarrageController 在该 App 现有窗口加覆盖层绘制（只在滚动文字上可点按）
资格         SpringBoard：MFSmallWindowService allowsFullscreenBarrageForBundleIdentifier（系统全屏、横屏、非小窗、非过渡）
             撤销时 Darwin barrage-revoke.<bundle> → 客户端立即清空
```

| 文件 | 职责 |
| --- | --- |
| `MFAppRegistry` | 4 个来源 bundle 与显示名 |
| `MFBarrageComposer` | 纯 Foundation：显示格式 × 系统预览 → 一行文本；只含应用名的一行 |
| `MFBarragePreferences` | SpringBoard 端偏好缓存，`preferences.changed` 时重读 |
| `MFBarrageCoalescer` | 纯 Foundation：按发送者 / 按 App 的洪峰合并，窗口结束时回调发布汇总 |
| `MFNotificationEvent` | 事件值对象 |
| `MFBarrageEventBridge` | 对 `MFInterprocessBridgeCore` 的弹幕封装；**也负责启动 SpringBoard 全局 IPC 服务** |
| `MFForegroundBarrageClient` | App 端接收与资格判断 |
| `MFBarrageController` | 队列、轨道（1–3）、速度、颜色、截断、绘制 |
| `MFBarrageGeometry` | 轨道与动画几何（纯 C） |
| `MFAppSceneStatePublisher` | **与弹幕无关**：App → SpringBoard 的 Scene / 几何 / 内容布局上报，供小窗使用 |

点按弹幕：App 端 `MFBarrageController` 命中滚动文字 → `MFBarrageEventBridge requestOpenForEventIdentifier:sectionIdentifier:`（IPC 消息 8，只带事件 id / 来源 / 自身 bundle）→ SpringBoard 校验弹幕资格 → `Tweak.xm` 从保留表（64 条、120 秒）取回通知 → `MFNotificationSmallWindowController openBarrageBulletin:…` 打开轻量小窗并定位会话。

SpringBoard 端的过滤、预览许可读取（`MFBulletinSectionShowsPreview`）、合成调用、洪峰准入、汇总发布与点按用的通知保留表目前写在 `Tweak.xm`（`MFLogBulletin`、`MFPublishBarrageSummary`、`MFBarrageRememberBulletin`），不在本目录。

设置键与规则见 [BUSINESS-CONTRACTS §7](../docs/BUSINESS-CONTRACTS.md)。已知问题（[审查](../docs/AUDIT-2026-10-15-CODE-REVIEW.md) D8、R17、B4）：SpringBoard 管线应移出 `Tweak.xm`；App 端仍保留“旧 SpringBoard 未下发 `displayLine`”时自行拼接标题 / 正文的兼容路径，最大字数也在两端各截断一次；点按开窗没有独立开关（B14）。

```sh
sh tests/MFBarrageComposerTests.sh
sh tests/MFBarrageBridgeDeliveryTests.sh
sh tests/MFBarrageHostLifecycleTests.sh
```
