# Barrage

Barrage 负责“系统通知 → 当前系统全屏横屏 App 的单行弹幕”。同目录的 `MFAppSceneStatePublisher` 只向 SpringBoard 发布活跃 Scene 和窗口几何样本，不拥有 Scene，也不管理小窗。

## 入口和调用链

```text
Tweak.xm:%ctor
  → MFForegroundBarrageClient（第三方 UIKit App）
  → MFNotificationEventBridge / MFAppSceneStatePublisher
  → com.xcode.meiflow.ipc（通用 CFMessagePort）
  → SpringBoard Barrage server
  → MFNotificationSmallWindowController
  → 横屏全屏宿主的已有 window
```

`MFAppRegistry` 定义通知 section 和来源能力，`MFNotificationEvent` 负责文本规范化，`MFBarrageEventBridge` 负责短时事件队列，`MFBarrageController` 负责准入、去重、动画和宿主生命周期，`MFBarrageGeometry` 负责纯几何计算。Runtime、Scene、Keyboard 和 Camera 状态也使用同一个底层 port，以 message ID 和状态域隔离；QuickReply 的三个平台端口完全独立。

## 当前合同

- 来源为微信、QQ、抖音和抖音极速版；来源列表只决定通知过滤，不限制通用 SmallWindow 的 App catalog。
- SpringBoard 同时核对前台 App、系统显示方向、稳定 Workspace 全屏归属、结构化 `MFSceneHostSelectionResult` 和布局。Lightweight、Mini、EdgeHidden、转场、竖屏或资格不明时不渲染；host ambiguity 会 fail-closed。
- 事件和 Scene 样本都受 generation、capturedAt、接收新鲜度和有界期限约束。bridge 只保留最新待发样本；无端口或短暂发送失败会在期限内补发，不产生闲置心跳。
- 当前宿主失去横屏资格、转为竖屏、窗口替换或布局失效时执行 `cancelAndClear`，这是 fail-drop 语义；短暂没有 host 时执行视觉清理但保留队列最多 3 秒并重试，超时后丢弃。`prepareForegroundOverlayView` 可能同步清队列，因此 display drain 在准备后必须重新确认捕获事件仍是当前 head；TTL 也必须在创建 label/分配 lane/启动动画之前检查。过期 head 被移除后继续处理 successor。事件只有通过 host/eligibility admission 后才记入 recent 去重集合。它不承诺无限期旋转后补播。去重、准入和清理的业务边界见 [`../docs/BUSINESS-CONTRACTS.md`](../docs/BUSINESS-CONTRACTS.md) 与 [`../docs/ARCHITECTURE.md`](../docs/ARCHITECTURE.md)。

## 文件导航和验证

生产接线由根目录 `Makefile`、`Tweak.xm` 和下列实现共同决定：`MFForegroundBarrageClient.m`、`MFBarrageEventBridge.m`、`MFBarrageController.m`、`MFAppSceneStatePublisher.m`、`MFNotificationEvent.m`、`MFAppRegistry.m`、`MFBarrageGeometry.c`。目录中未编译的旧文件不属于当前入口。

```sh
sh tests/MFBarrageBridgeDeliveryTests.sh
sh tests/MFBarrageHostLifecycleTests.sh
sh tests/MFSceneStateDeliveryTests.sh
sh tests/run.sh
```

这些检查覆盖源码接线和受控边界；不证明设备上的 libSandy 授权、Darwin 通知、跨进程端口或 UIKit/私有 Scene 行为。
