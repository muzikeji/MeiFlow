# Barrage

更新：2026-10-12。把微信、QQ、抖音、抖音极速版的通知，以弹幕形式绘制在当前全屏横屏 App 的窗口上。

```text
SpringBoard  BBServer publishBulletin（Tweak.xm hook）
  ├─ MFNotificationSmallWindowController observePublishedBulletin   ← 会话未读，属于 QuickReply / SmallWindow
  └─ MFLogBulletin：过滤来源 / 仅通知中心 / 加载前 → 读取弹幕偏好 → MFBarrageEventBridge publishEvent
        → 全局 IPC 缓冲（40 条，3 秒）+ Darwin barrage-event
App          MFForegroundBarrageClient 拉取 → 检查前台活跃 + SpringBoard 资格
        → MFBarrageController 在该 App 现有窗口加不可交互覆盖层绘制
资格         SpringBoard：MFSmallWindowService allowsFullscreenBarrageForBundleIdentifier（系统全屏、横屏、非小窗、非过渡）
             撤销时 Darwin barrage-revoke.<bundle> → 客户端立即清空
```

| 文件 | 职责 |
| --- | --- |
| `MFAppRegistry` | 4 个来源 bundle 与显示名 |
| `MFNotificationEvent` | 事件值对象 |
| `MFBarrageEventBridge` | 对 `MFInterprocessBridgeCore` 的弹幕封装；**也负责启动 SpringBoard 全局 IPC 服务** |
| `MFForegroundBarrageClient` | App 端接收与资格判断 |
| `MFBarrageController` | 队列、轨道（1–3）、速度、颜色、截断、绘制 |
| `MFBarrageGeometry` | 轨道与动画几何（纯 C） |
| `MFAppSceneStatePublisher` | **与弹幕无关**：App → SpringBoard 的 Scene / 几何 / 内容布局上报，供小窗使用 |

设置键与规则见 [BUSINESS-CONTRACTS §7](../docs/BUSINESS-CONTRACTS.md)。已知问题：弹幕不可点击、不遵循系统预览设置与录屏状态、每条通知同步读偏好、3 个设置键无界面——见 [审查 B4、B4b、B8、§4](../docs/AUDIT-2026-10-12-CODE-REVIEW.md)。

```sh
sh tests/MFBarrageBridgeDeliveryTests.sh
sh tests/MFBarrageHostLifecycleTests.sh
```
