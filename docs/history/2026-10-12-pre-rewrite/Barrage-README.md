# Barrage

核对日期：2026-09-23。负责系统通知在当前获准的系统全屏横屏 App 中绘制弹幕；同目录 Scene publisher 是反向状态上报，不是弹幕下游。

```text
SpringBoard BBServer
 ├─ NotificationSmallWindowController：独立通知小窗消费者
 └─ MFLogBulletin → MFBarrageEventBridge → 通用 IPC 队列
      → App 内 MFForegroundBarrageClient → MFBarrageController
      → 该 App 已有的 UIWindow

App MFAppSceneStatePublisher → SpringBoard 的 Scene/几何状态桥
```

来源由 `MFAppRegistry.m` 定义：微信、QQ、抖音、抖音极速版。该名单不限制通用 SmallWindow 发现，也不为抖音极速版提供 QuickReply 会话功能。

SpringBoard 决定系统全屏资格，App 内负责 UIKit host 选择与绘制；两端校验不能互相代替。小窗、转场、资格失效、竖屏、宿主歧义时不渲染。短暂无 host 最多保留有时效事件并重试，不承诺无限补播；资格撤销与临时无 host 的清理语义不同。

Runtime 共用端口按 message ID 分隔各域，通知标题正文仅服务本次弹幕，不作为会话长期身份。设备完整日志可能包含第三方信息，不能据此宣称日志没有隐私风险。

维护入口（项目根运行）：

```sh
sh tests/MFBarrageBridgeDeliveryTests.sh
sh tests/MFBarrageHostLifecycleTests.sh
sh tests/MFSceneStateDeliveryTests.sh
```

源码接线与设备验证分开；其他模块边界见 [架构](../docs/ARCHITECTURE.md) 和 [业务合同](../docs/BUSINESS-CONTRACTS.md)。
